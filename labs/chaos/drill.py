"""LAB-004. Preview by default. Only an explicit, confirmed run can create PodChaos."""
import argparse
from contextlib import contextmanager
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[2]
NAME = "replica-check"
LAB = "chaos-lab"


def experiment():
    return {"apiVersion": "chaos-mesh.org/v1alpha1", "kind": "PodChaos",
            "metadata": {"name": NAME, "namespace": LAB},
            "spec": {"action": "pod-failure", "mode": "one", "duration": "10s",
                     "selector": {"namespaces": [LAB],
                                  "labelSelectors": {"app": "target", "experiment": "lab-004"}}}}


def check_target(name, cluster, endpoint):
    if (name not in ("dev-lab-004", "stage-lab-004") or cluster["name"] != name
            or cluster["status"] != "ACTIVE" or cluster["endpoint"] != endpoint
            or cluster.get("tags", {}).get("DisposableLab") != "LAB-004"):
        raise SystemExit("Require a matching, active, tagged disposable LAB-004 cluster")


def validate_fault(obj):
    expected = experiment()
    if (obj.get("kind") != "PodChaos" or obj.get("apiVersion") != expected["apiVersion"]
            or obj["metadata"].get("namespace") != LAB or obj["metadata"].get("name") != NAME
            or obj.get("spec") != expected["spec"]):
        raise ValueError("Expected only the fixed LAB-004 target, selector, action and duration")


def execute(*cmd, body=None):
    return subprocess.run(cmd, input=body, check=True, stdout=subprocess.PIPE,
                          text=True, timeout=12).stdout.strip()


@contextmanager
def child(cmd):
    proc = subprocess.Popen(cmd, start_new_session=True)
    try:
        yield proc
    finally:
        if proc.poll() is None:
            os.killpg(proc.pid, signal.SIGTERM)
            proc.wait(timeout=5)


def drill(k, folder, operator):
    def record(event):
        line = datetime.now(timezone.utc).isoformat() + " " + event
        print(line, flush=True)
        with (folder / "timeline.log").open("a") as log:
            print(line, file=log)

    def ready():
        result = json.loads(execute(*k, "get", "pods", "-l", "app=target,experiment=lab-004", "-o", "json"))
        pods = result["items"]
        if len(pods) != 2 or any(p["metadata"].get("deletionTimestamp") for p in pods):
            raise SystemExit("Expected exactly two stable targets")
        return sum(any(c["type"] == "Ready" and c["status"] == "True"
                       for c in p["status"].get("conditions", [])) for p in pods)

    def load(phase, seconds):
        return [sys.executable, str(ROOT / "labs/k6/run.py"), "--chaos-lab", "--rate", "3",
                "--seconds", str(seconds), "--report", str(folder / (phase + ".json"))]

    def healthy(phase):
        if ready() != 2:
            raise SystemExit("Both targets must be ready")
        with child(load(phase, 10)) as test:
            if test.wait(timeout=30):
                raise SystemExit(f"{phase} traffic check failed")
        result = json.loads((folder / (phase + ".json")).read_text())
        if any(row["failure_percent"] for row in result["colors"].values()):
            raise SystemExit(f"{phase} traffic had errors")
        record(phase + " traffic passed")

    record("stop operator " + operator)
    healthy("baseline")
    if ready() != 2 or json.loads(execute(*k, "get", "podchaos", "-o", "json"))["items"]:
        raise SystemExit("Unhealthy baseline or active experiment")
    body = json.dumps(experiment())
    # Require a live admission guard. A dry run cannot persist the negative probe.
    probe = experiment()
    probe["spec"]["duration"] = "11s"
    result = subprocess.run([*k, "create", "--dry-run=server", "-f", "-"], text=True,
                            input=json.dumps(probe), capture_output=True, timeout=12)
    if result.returncode == 0 or "Only the ten-second LAB-004" not in result.stderr:
        raise SystemExit("Admission guard not verified")
    validate_fault(json.loads(execute(*k, "create", "--dry-run=server", "-o", "json", "-f", "-", body=body)))
    with child(load("during", 30)) as test:
        time.sleep(4)
        if test.poll() is not None or ready() != 2:
            raise SystemExit("Load or target failed before injection")
        started = time.monotonic()
        down = None
        recovered = False
        created = False
        try:
            execute(*k, "create", "-f", "-", body=body)
            created = True
            record("PodChaos created")
            while time.monotonic() - started < 22:
                count = ready()
                if count == 0 or test.poll() is not None:
                    raise SystemExit("Abort: lost both replicas or load stopped")
                if count == 1 and down is None:
                    down = time.monotonic()
                    record("ALERT one replica unavailable")
                if count == 2 and down is not None:
                    recovered = True
                    record(f"CLEAR both replicas ready after {time.monotonic() - down:.1f}s")
                    break
                time.sleep(1)
        finally:
            if created:
                execute(*k, "delete", "podchaos", NAME, "--ignore-not-found", "--timeout=8s")
                record("experiment absent")
        if test.wait(timeout=35):
            raise SystemExit("During-fault k6 thresholds failed. Inspect the report and verify recovery.")
    healthy("after")
    if not recovered:
        raise SystemExit("Could not verify a one-replica interruption and recovery inside the window")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run", choices=["dev", "stage"])
    parser.add_argument("--confirm-cluster")
    parser.add_argument("--stop-operator")
    args = parser.parse_args()
    if not args.run:
        print(json.dumps(experiment(), indent=2))
        return
    name = args.run + "-lab-004"
    if (args.confirm_cluster != name or not (args.stop_operator or "").strip()
            or os.getenv("CI") or os.getenv("GITHUB_ACTIONS")):
        parser.error("Confirm the disposable cluster and name a stop operator outside CI")
    context = execute("kubectl", "config", "current-context")
    endpoint = execute("kubectl", "--context", context, "config", "view", "--minify",
                       "-o", "jsonpath={.clusters[0].cluster.server}")
    cluster = json.loads(execute("aws", "eks", "describe-cluster", "--name", name, "--region",
                                 "us-east-2", "--output", "json"))["cluster"]
    check_target(name, cluster, endpoint)
    k = ["kubectl", "--context", context, "--server", endpoint, "-n", LAB]
    folder = Path(tempfile.mkdtemp(prefix="lab-004-"))
    print("Evidence directory", folder, flush=True)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    with child([*k, "port-forward", "--address", "127.0.0.1", "deployment/client", "18081:8080"]) as tunnel:
        time.sleep(3)
        if tunnel.poll() is not None:
            raise SystemExit("Cannot open dedicated client tunnel")
        drill(k, folder, args.stop_operator)


if __name__ == "__main__":
    main()
