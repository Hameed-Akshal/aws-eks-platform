# Choosing Loki, Elastic or both

**Start with the question you need to answer.** If you usually know which
service failed and when, try Loki first. If you need to search many services
by fields such as request ID, error code or customer tier, benchmark Elastic.
If you are unsure, send the same sanitized sample to both in stage and compare.

**Status** — this is a design for future work. The repository has Loki
configuration. The backend selector, new forwarder and Elastic resources are
planned. Editing an example below will not install them.

## What happens to one log line?

Imagine the green app writes this example to standard output.

```json
{"service":"green","level":"error","status":503,"request_id":"demo-42","message":"upstream unavailable"}
```

A **collector** reads the line. A **backend** stores it and answers queries.
A **viewer** is where you search. A Kubernetes **namespace** groups workloads.
A **label** is a short field, such as the app name, used to narrow the search.

| Step | Loki path | Elastic path |
|---|---|---|
| Collect | Fluent Bit reads, filters and enriches the event. | The same collector sends a second copy during comparison. |
| Process | Keep a few stable labels such as namespace and app. Leave request IDs in the JSON body. | Logstash parses and normalizes fields when needed. Simple JSON can go directly to Elasticsearch. |
| Store | Loki indexes labels and stores compressed log data in S3 in this design. | Elasticsearch indexes selected fields on persistent volumes. S3 snapshots provide a separate recovery copy. |
| Investigate | In Grafana Explore, select green and a time window, then filter the log body. | In Kibana Discover, search the mapped request ID across services. |

With the sample field names, try these equivalent filters on the same time window.
Actual labels and mappings must match the collector configuration.

**Grafana Explore with LogQL**

```logql
{app="green"} | json | request_id="demo-42"
```

**Kibana Discover with Kibana Query Language (KQL)**

```text
service: "green" and request_id: "demo-42"
```

For the second example, map both fields as exact-match keywords. In Loki, a
unique label per request would create too many streams. See the
[Loki label guide](https://grafana.com/docs/loki/latest/get-started/labels/).

## Which backend fits?

| Decision | Favor Loki | Favor Elastic |
|---|---|---|
| Common question | What errors appeared in one app during a deployment? | Which services reported a particular ID or combination of fields? |
| Search pattern | Narrow by time and labels, then inspect the matching lines. | Search indexed fields across workloads and aggregate results. |
| Team workflow | Engineers already use Grafana for metrics and traces. | Investigators rely on Kibana and structured search. |
| Operating work | Manage labels, object storage, retention and query capacity. | Manage mappings, shards, persistent disks, replicas, lifecycle policies and restores. |
| Cost to measure | Include S3 requests, retention, compute and broad scans. | Include indexing CPU, memory, disk, replicas, snapshots and any paid features. |

Neither backend wins on cost or speed for every workload. Pick the simplest
option that meets the team's search, recovery, privacy and budget requirements.
Use both temporarily for a comparison or migration. Two permanent copies need
a distinct business reason, an owner and a retention policy for each.

## Environment plan

The current column describes version-controlled settings, not a live cluster check.
The proposed modes cover application logs only. Prometheus metrics, Tempo traces,
CloudWatch and VPC Flow Logs have their own settings.

| Environment | Current configuration | Proposed mode | Why |
|---|---|---|---|
| [Dev](../terraform/live/dev/env.hcl) | Loki, Tempo and the collector disabled | `none` normally, `loki` for a lab | Keep the idle footprint small. Enable a short-lived practice target when needed. |
| [Stage](../terraform/live/stage/env.hcl) | Loki, Tempo and the collector enabled | `both` during a bounded comparison | Send identical events to both and measure the trade-offs. Return to one destination afterwards. |
| [Production](../terraform/live/prod/env.hcl) | Loki, Tempo and the collector enabled | Keep `loki` until review | Choose `elastic` only if the stage results justify migration and recovery has been tested. |

## Proposed configuration contract

One future setting in each environment's env.hcl selects the log destinations.
The table describes the intended behavior once the modules exist.

| logging_backend | Send to Loki | Send to Elasticsearch | Typical use |
|---|---|---|---|
| `none` | No | No | No additional application log destination |
| `loki` | Yes | No | Grafana troubleshooting |
| `elastic` | No | Yes | Indexed investigation with Kibana |
| `both` | Yes | Yes | Time-limited comparison or migration |

For example, the **future** stage setting would be:

```hcl
logging_backend = "both"
```

Derive destination flags from this value and reject unknown modes. During
migration, preserve existing `enable_loki` behavior when the selector is absent.
Reject conflicting inputs. Keep Tempo data sources independent of Loki, and
only provision Loki alerts when Loki is selected. A routing change must not
automatically delete historical log stores.

## How to compare in stage

1. Agree on a test window, spend limit, acceptable delivery delay, query latency
   and maximum missing events. Record the current Loki baseline first.
2. Inventory existing collectors, including the CloudWatch add-on. Choose one
   owner for each input and destination. Redact secrets before creating copies.
   Use encrypted connections, private viewers and separate write and read roles.
3. Emit a known number of synthetic events with unique IDs. Use k6 to produce
   repeatable traffic. Count emitted log events separately from HTTP requests.
4. Run the same searches on both backends. Measure the 95th percentile (p95),
   the time within which 95% of queries finish. Include a service search, an
   ID lookup and a broad text search. Use the same time range and repeat count.
5. Pause one test destination. Verify the other continues receiving events.
   Check queue limits, dropped records and duplicates after recovery. Restore a
   snapshot into an isolated target and retrieve a known record.
6. Record the decision, owner and review date. Remove the extra output after
   the trial. Keep historical data until retention and rollback needs are met.

| Measurement | Loki | Elastic |
|---|---|---|
| Unique IDs received / emitted, duplicates | Pending | Pending |
| p95 ingestion delay and query time per search | Pending | Pending |
| CPU, memory and stored bytes per GB ingested | Pending | Pending |
| Estimated monthly cost at the same retention | Pending | Pending |
| Restore time and recovered sample IDs | Pending | Pending |

**Rollback** — if delivery, privacy, cost or recovery checks fail, stop test
traffic, route new events back to the last working destination, drain queued
events safely and verify a fresh marker in Grafana. Keep the prior dashboards
and alerts available until replacements have been verified.

See the [architecture diagrams](../ARCHITECTURE.md#application-logging),
[implementation tickets](../nextsteps.md#planned-experiments) and
[proposed tools](../tools.md#proposed-logging-tools).
