"""Check resource identity, route, status and measurements in collector OTLP JSON."""
import json
import sys
from pathlib import Path

COLORS = ("green", "red", "yellow")


def attributes(obj):
    return {entry["key"]: next(iter(entry["value"].values()))
            for entry in obj.get("attributes", [])}


def batches(path, group):
    for line in Path(path).read_text().splitlines():
        yield from json.loads(line).get(group, [])


def service_color(batch):
    resource = attributes(batch["resource"])
    color = resource.get("color")
    if color in COLORS and resource.get("service.name") == f"color-app-{color}":
        return color
    return None


def successful_request(obj, color):
    values = attributes(obj)
    return (
        values.get("http.route") == f"/{color}/index.html"
        and values.get("http.request.method") == "GET"
        and str(values.get("http.response.status_code")) == "200"
    )


def main(traces_path, metrics_path):
    spans = set()
    counts = set()
    durations = set()
    for batch in batches(traces_path, "resourceSpans"):
        color = service_color(batch)
        if color and any(
            span.get("traceId") and span.get("spanId")
            and span.get("kind") in (2, "SPAN_KIND_SERVER")
            and successful_request(span, color)
            for scope in batch["scopeSpans"] for span in scope["spans"]
        ):
            spans.add(color)

    for batch in batches(metrics_path, "resourceMetrics"):
        color = service_color(batch)
        if not color:
            continue
        for scope in batch["scopeMetrics"]:
            for metric in scope["metrics"]:
                if metric["name"] == "color.http.requests":
                    points = metric.get("sum", {}).get("dataPoints", [])
                    if any(successful_request(p, color) and int(p.get("asInt", 0)) > 0 for p in points):
                        counts.add(color)
                elif metric["name"] == "color.http.duration":
                    points = metric.get("histogram", {}).get("dataPoints", [])
                    if any(successful_request(p, color) and int(p["count"]) > 0 for p in points):
                        durations.add(color)

    expected = set(COLORS)
    missing = {signal: sorted(expected - found) for signal, found in
               (("spans", spans), ("request counts", counts), ("durations", durations))
               if found != expected}
    if missing:
        raise SystemExit(f"Waiting for collector evidence: {missing}")
    print("Collector received HTTP server spans, request counts and durations for green, red and yellow")


if __name__ == "__main__":
    main(*sys.argv[1:])
