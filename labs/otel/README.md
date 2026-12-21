# OpenTelemetry traces and metrics on Kind

This AWS-free lab serves the three original color pages and captures
OpenTelemetry application telemetry in a local collector. The existing Helm
chart enables instrumentation only when the lab sets `telemetry.enabled=true`.

Each color Pod contains nginx and a Python request handler. The Service
routes HTTP through the handler, which fetches the page from nginx over
localhost and sends OTLP over HTTP to the collector's ClusterIP Service.

| Signal | What the lab verifies |
|---|---|
| Server span | A trace and span ID, request method, route and HTTP 200 status |
| `color.http.requests` | A positive request count with the same route and HTTP status |
| `color.http.duration` | A duration histogram with at least one observation for that route and status |

The three service identities are `color-app-green`, `color-app-red` and
`color-app-yellow`. Health checks do not contribute. The lab records one
application server span per request. nginx remains a static backend.

## Run locally

Start Docker and install the tools from the [Kind lab](../kind/README.md),
plus Python 3 for verification. From the repository root run

```sh
bash labs/otel/lab.sh up
```

The script creates `color-app-otel`, verifies all three HTTP responses,
then waits for the collector's JSON files to contain both signals from each
color. GitHub Actions runs the same verification.

Inspect the collector before cleanup with a temporary kubeconfig.

```sh
config=$(mktemp)
kind get kubeconfig --name color-app-otel > "$config"
kubectl --kubeconfig "$config" -n otel-local exec deploy/otel-collector -c report-reader -- cat /reports/traces.json
kubectl --kubeconfig "$config" -n otel-local exec deploy/otel-collector -c report-reader -- cat /reports/metrics.json
rm "$config"
```

The files are temporary and stored on a bounded volume. Delete the cluster
with `bash labs/otel/lab.sh down`. CI cleans up on exit. For a new capture,
remove the existing lab cluster first.

[Specification](../../specs/007-otel-instrumentation/spec.md) ·
[Plan](../../specs/007-otel-instrumentation/plan.md) ·
[Tasks](../../specs/007-otel-instrumentation/tasks.md)
