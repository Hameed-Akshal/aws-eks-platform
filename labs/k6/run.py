"""Run a bounded LAB-001 test without inheriting k6 overrides or proxy settings."""
import argparse
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from threading import Thread

HERE = Path(__file__).resolve().parent
COLORS = ("green", "red", "yellow")


@contextmanager
def fixture(pages=None):
    """Serve only the three tracked HTML pages on an ephemeral loopback port."""
    if pages is None:
        pages = {f"/{c}/index.html": (200, (HERE.parents[1] / "apps" / c / "index.html").read_bytes())
                 for c in COLORS}

    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def do_GET(self):
            code, body = pages.get(self.path, (404, b""))
            self.send_response(code)
            self.send_header("Content-Type", "text/html")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, *args):
            pass

    with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield f"http://127.0.0.1:{server.server_port}"
        finally:
            server.shutdown()
            thread.join()


def target(environment, confirmation):
    if os.environ.get("CI") or os.environ.get("GITHUB_ACTIONS"):
        raise ValueError("CI permits only the loopback fixture")
    if environment not in ("dev", "stage"):
        raise ValueError("Only dev and stage lab targets are supported")
    name = f"LAB_{environment.upper()}_HOST"
    host = os.environ.get(name, "")
    if not host or host != confirmation:
        raise ValueError(f"Set {name} and confirm the same hostname with --confirm-host")
    if len(host) > 253 or not re.fullmatch(r"(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}", host):
        raise ValueError("Use a plain lowercase DNS hostname without port, path or credentials")
    return "https://" + host


def run(args, origin, directory):
    binary = shutil.which("k6")
    if not binary:
        raise SystemExit("Install k6 v2.4.0 and put it on PATH")
    env = dict(PATH=os.environ["PATH"], HOME=str(directory), K6_NO_USAGE_REPORT="true",
               LAB_SPLIT=str(args.split).lower(), LAB_ENV=args.environment, LAB_ORIGIN=origin, LAB_CONFIRM_HOST=args.confirm_host or "",
               LAB_RPS=str(args.rate), LAB_SECONDS=str(args.seconds),
               LAB_P95_MS=str(args.p95_ms), LAB_ERROR_PERCENT=str(args.error_percent))
    result = subprocess.run([binary, "run", "--quiet", str(HERE / "baseline.js")],
                            cwd=directory, env=env, timeout=args.seconds + 20)
    raw = directory / "summary.json"
    if not raw.exists():
        raise SystemExit(result.returncode or 1)
    return result.returncode, json.loads(raw.read_text())


def parse(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--environment", choices=["local", "dev", "stage"], default="local")
    parser.add_argument("--confirm-host")
    parser.add_argument("--rate", type=int, default=3, help="total requests/second (1-30)")
    parser.add_argument("--seconds", type=int, default=10, help="test duration (3-120 seconds)")
    parser.add_argument("--p95-ms", type=int, default=500)
    parser.add_argument("--error-percent", type=int, default=5)
    parser.add_argument("--report", type=Path, help="save the per-color JSON report here")
    tunnel = parser.add_mutually_exclusive_group()
    tunnel.add_argument("--chaos-lab", action="store_true", help="LAB-004 proxy on 127.0.0.1:18081")
    tunnel.add_argument("--mesh-lab", action="store_true", help="use the mesh-client port-forward on 127.0.0.1:18080")
    parser.add_argument("--split", action="store_true", help="measure the dedicated LAB-002 route")
    args = parser.parse_args(argv)
    if args.split and not args.mesh_lab:
        parser.error("--split requires --mesh-lab")
    if (args.mesh_lab or args.chaos_lab) and (args.environment != "local" or os.environ.get("CI") or os.environ.get("GITHUB_ACTIONS")):
        parser.error("lab port-forward requires local mode outside CI")
    for key, minimum, maximum in (("rate", 1, 30), ("seconds", 3, 120),
                                  ("p95_ms", 1, 3000), ("error_percent", 1, 10)):
        if not minimum <= getattr(args, key) <= maximum:
            parser.error(f"{key} must be between {minimum} and {maximum}")
    if args.environment == "local" and args.confirm_host:
        parser.error("Use --confirm-host only for a dev or stage lab")
    return args


def report(args, code, data):
    metrics = data["metrics"]
    rows = {}
    for color in (("split",) if args.split else COLORS):
        def values(metric):
            return metrics.get(f"{color}_{metric}", {}).get("values", {})

        count = values("requests").get("count", 0)
        rows[color] = {
            "requests": count,
            "rps": values("requests").get("rate", 0),
            "p95_ms": values("latency_ms").get("p(95)") if count else None,
            "failure_percent": 100 * values("failed")["rate"] if count else None,
            **{key: values(key).get("count", 0)
               for key in ("transport_errors", "http_errors", "content_errors")},
        }
    dropped = metrics["dropped_iterations"]["values"]["count"]
    total = sum(row["requests"] for row in rows.values())
    passed = (code == 0 and dropped == 0 and 0 < total <= args.rate * args.seconds
              and all(row["requests"] > 0 for row in rows.values()))
    hits = {c: metrics.get(f"{c}_hits", {}).get("values", {}).get("count", 0)
            for c in COLORS} if args.split else {}
    target_name = "chaos-lab" if args.chaos_lab else "mesh-lab" if args.mesh_lab else args.environment
    return dict(environment=target_name, observed=hits, requests=total, target_rps=args.rate, duration_seconds=args.seconds,
                elapsed_ms=data["state"]["testRunDurationMs"], p95_limit_ms=args.p95_ms,
                error_limit_percent=args.error_percent, dropped_iterations=dropped,
                k6_exit_code=code, passed=passed, colors=rows)


def display(summary):
    def number(value):
        return "N/A" if value is None else f"{value:.2f}"

    outcome = "Passed" if summary["passed"] else "Failed"
    print(f"### k6 {summary['environment']} baseline — {outcome}\n")
    print(f"Target {summary['target_rps']} requests/s for {summary['duration_seconds']} s. "
          f"Completed {summary['requests']} requests. Dropped iterations {summary['dropped_iterations']}.\n")
    if summary["observed"]:
        valid = sum(summary["observed"].values())
        for color, count in summary["observed"].items():
            print(f"{color} {count} of {valid} valid responses ({100 * count / max(valid, 1):.1f}%)")
    print("| Color | Requests | Req/s | p95 ms | Failed % | Transport | HTTP | Wrong page |")
    print("|---|---:|---:|---:|---:|---:|---:|---:|")
    for color, row in summary["colors"].items():
        print(f"| {color} | {row['requests']} | {number(row['rps'])} | {number(row['p95_ms'])} "
              f"| {number(row['failure_percent'])} | {row['transport_errors']} "
              f"| {row['http_errors']} | {row['content_errors']} |")


def main():
    args = parse()
    with tempfile.TemporaryDirectory(prefix="color-k6-") as tmp:
        if args.chaos_lab:
            code, data = run(args, "http://127.0.0.1:18081", Path(tmp))
        elif args.mesh_lab:
            code, data = run(args, "http://127.0.0.1:18080", Path(tmp))
        elif args.environment == "local":
            with fixture() as origin:
                code, data = run(args, origin, Path(tmp))
        else:
            try:
                origin = target(args.environment, args.confirm_host)
            except ValueError as error:
                raise SystemExit(str(error)) from error
            code, data = run(args, origin, Path(tmp))
    summary = report(args, code, data)
    display(summary)
    if args.report:
        args.report.write_text(json.dumps(summary, indent=2) + "\n")
    return 0 if summary["passed"] else (code or 1)


if __name__ == "__main__":
    raise SystemExit(main())
