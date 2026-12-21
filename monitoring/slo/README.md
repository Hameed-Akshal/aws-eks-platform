# Color app availability SLO (proposal)

Trial objective: **99.9% of observed ingress requests are non-5xx** in a rolling
30-day window. This is a request-based SLO, not a promise that the app is up
99.9% of the time. It excludes interruptions invisible to the ingress counter;
keep the existing availability checks. The threshold is a proposal, not an SLA.

- **Budget:** 0.1% failed requests (100 failures for every 100,000 requests).
  A remaining-budget ratio of 1 is full, 0 is exhausted, and a negative number
  shows overspend. Missing or zero traffic is **no data**, not 100% availability.
- **Fast burn:** both the 5-minute and 1-hour error ratios exceed 1.44%.
- **Slow burn:** both the 30-minute and 6-hour ratios exceed 0.60%.
  Before configuring Alertmanager, route fast before slow to avoid duplicate pages.
- **Dashboard:** graph `1 - color_app:slo:error_ratio_30d` and
  `color_app:slo:error_budget_remaining_ratio_30d`, with request volume alongside.
  Treat partial history as provisional.

Check the ingress 5xx split, recent deployments, downstream services, and volume
when an alert fires. On missing data, check scraping and ingress traffic first.
Before turning this on in dev, validate metric labels, scrape history and request
volume; tune low-traffic behavior and decide how to replace the old 5xx warning
without duplicate notifications. These standalone rules are **not loaded** by
the stack. No Grafana, alert routing, or Terraform deployment change is included.

From this directory:

```sh
promtool check rules color-app.rules.yml
promtool test rules color-app.test.yml
```

## Synthetic traffic and recovery drills

The [Blackbox and Sloth lab](../../labs/blackbox/README.md) measures per-color synthetic availability on Kind and keeps its recording rules separate from this ingress SLO.

For live [k6 runs](../../labs/k6/README.md) and [recovery drills](../../ROADMAP.md#cloud-native-learning-path), use a dedicated lab host or namespace that
can be distinguished in the actual ingress metrics. Verify the SLO query
excludes it before generating traffic. A client tag alone cannot filter the
ingress counter. Report k6 transport errors, content mismatches and p95
latency separately from the 30-day non-5xx objective.

## Comparing log destinations

During the [stage logging trial](../../docs/logging-backends.md#how-to-compare-in-stage),
a single request can generate several log lines and each line can be copied
to two stores. Keep the ingress request counter as the SLO denominator.
Compare delivery by unique event ID within each backend. Never add the two
log counts together to estimate traffic.
