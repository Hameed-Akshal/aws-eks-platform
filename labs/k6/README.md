# LAB-001 · Grafana k6 color app baseline

Can the app serve the right page at a steady rate? The test requests
`/green/index.html`, `/red/index.html` and `/yellow/index.html` in rotation.
Each response must have HTTP status 200 and an HTML title matching its color,
ignoring case. A green request that returns the red page fails even with a 200.

## Start locally

Install [Grafana k6 v2.4.0](https://github.com/grafana/k6/releases/tag/v2.4.0)
and Python 3.9 or newer. Make sure `k6 version` works. From the repository root:

```sh
python3 labs/k6/run.py
```

The runner serves only the three tracked HTML files on a temporary loopback
port and closes it after the run. No Docker, cluster, Grafana account or AWS
credentials are needed. This checks page content and the test harness.
It cannot measure EKS, ingress, nginx or public network performance.

To keep a JSON report and run the regression suite:

```sh
mkdir -p labs/k6/results
python3 labs/k6/run.py --rate 6 --seconds 15 --report labs/k6/results/local.json
python3 -B -m unittest discover -s labs/k6 -v
```

The negative test deliberately triggers a k6 threshold error. The suite
expects an early exit for wrong content, redirects and HTTP failures.
The CI checks workflow runs the loopback suite and prints the normal baseline
in the Actions summary. It takes no endpoint inputs.

## Read the results

| Column | Meaning |
|---|---|
| Requests and Req/s | Completed attempts and measured throughput for one color. The configured rate is shared by all three colors. |
| p95 ms | 95% of measured request durations were at or below this value. k6 request duration excludes connection setup. |
| Failed % | Percentage of attempts that failed a status or content check. Each failed attempt counts once. |
| Transport | No HTTP response, for example a timeout or TLS error. |
| HTTP | A response other than 200. Redirects are never followed. |
| Wrong page | A 200 with a missing or mismatched title. |
| Dropped iterations | k6 could not start the requested work. Inspect generator resources before blaming the app. |

For example, 6 requests/s for 15 seconds schedules at most 90 requests,
about 30 per color. Compare runs with the same target, generator location,
rate and duration. Small samples are useful for smoke testing only.

| Option | Default | Allowed range |
|---|---:|---:|
| `--rate` | 3 requests/s total | 1–30 |
| `--seconds` | 10 | 3–120 |
| `--p95-ms` | 500 | 1–3000 |
| `--error-percent` | 5 | 1–10 |

The [constant arrival rate](https://grafana.com/docs/k6/latest/using-k6/scenarios/executors/constant-arrival-rate/)
scenario uses at most 30 virtual users. Request timeout is three seconds.
At most 3,600 attempts are allowed in one run. After a two-second warm-up
for threshold evaluation, an aggregate or per-color error rate at or above
the limit triggers an early stop on the next evaluation. Each color must
have samples and a p95 strictly below the limit. Any dropped iteration,
threshold failure or missing color produces a nonzero exit. These starting
thresholds are lab settings, separate from the [availability SLO](../../monitoring/slo/README.md).

## Run against an approved lab

1. Use a dedicated dev or stage ingress serving all three paths. Confirm
   ownership, available capacity, the test window and stop limits. Verify that
   synthetic traffic is excluded from the real ingress SLO. A client header
   alone cannot exclude traffic from the ingress request counter.
2. Use a separate trusted generator with DNS access and a valid HTTPS trust
   chain. Set `LAB_DEV_HOST` or `LAB_STAGE_HOST` to a bare hostname. Confirm
   that same host on the command line. Replace the placeholder below with the
   approved lab host. Never supply credentials, paths or ports.
3. Record pre-test traffic, latency and error rate. Begin with the default
   rate. Stop with Ctrl+C if real traffic is affected.

```sh
export LAB_DEV_HOST=colors.dev.example.invalid
python3 labs/k6/run.py --environment dev --confirm-host colors.dev.example.invalid
```

For stage, use `--environment stage`, `LAB_STAGE_HOST` and the approved stage
hostname. CI rejects remote mode. There is no production option. Host
confirmation protects against typos but does not verify cluster identity.
The runner launches k6 with a minimal environment so shell proxy settings,
k6 overrides and cloud credentials are not inherited.

4. Check that traffic and alerts return to baseline after the run. Compare
   client results with Grafana ingress charts for the same host and time
   range. Look for the `color-app-k6/LAB-001` user agent or the
   `X-Synthetic-Test: LAB-001` header if logged. Compare log delivery separately
   using the [logging guide](../../docs/logging-backends.md#how-to-compare-in-stage).
   Record the commit, environment, UTC window, limits, report and recovery
   observation in the review. Do not attach credentials or response bodies.

## LAB-002

Follow the [mesh runbook](../../terraform/modules/16-istio-kiali/README.md). Use `--mesh-lab` for the three paths through the fixed loopback tunnel on port 18080. Add `--split` to count returned titles on /split. Both require a manually verified dev or stage tunnel outside CI. The runner cannot identify the cluster behind a tunnel.

## LAB-004

Use `--chaos-lab` only with the [recovery lab](../../terraform/modules/18-chaos-mesh/README.md) client on 127.0.0.1 port 18081. The flag only measures traffic. The manual drill manages the experiment and three reports. CI rejects cluster tunnels.
