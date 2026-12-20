# 15 · Color app log forwarding

One Fluent Bit DaemonSet runs on Linux nodes. It reads only matching green,
red and yellow container filenames in the `color-app` namespace. The current
filter assigns the color as `app` and `service`, removes query strings, masks
lines matching a small set of sensitive terms and extracts simple request IDs.
These filters cannot guarantee removal of every secret or personal identifier.
Review actual nginx log content and CloudWatch collection before enabling
production traffic.

The agent reads node log directories through read-only host mounts. It runs
as UID and GID 10001 with all capabilities dropped, a read-only root filesystem
and no service account token. The buffer volume uses fsGroup 10001. Check
that this identity can traverse the log directories and read the target logs
on each node image, including after rotation. If needed, provision scoped
read ACLs in the node configuration. Never make all node logs world-readable.
Verify a fresh test record reaches both destinations.

The ingress policy allows only Prometheus pods labeled
`app.kubernetes.io/name=prometheus` in `kube-prometheus-stack` to reach TCP 2020.
With monitoring disabled, the policy denies incoming traffic. Confirm that
the cluster network plugin enforces NetworkPolicy and check scrape health.

Restrict modifications to this workload. A restricted
Pod Security namespace will reject hostPath volumes. Do not relax the
application namespace to make the agent run.

## Routes

| Mode | Delivery |
|---|---|
| `none` | No new DaemonSet |
| `loki` | Internal Loki HTTP push on port 3100 |
| `elastic` | HTTPS to Elasticsearch or mTLS to Logstash |
| `both` | Loki plus exactly one Elastic output |

Set `enable_log_forwarding = false` to pause this release without removing the
backends. The Loki endpoint currently uses plain HTTP inside the cluster.
Restrict access and assess transport requirements before production rollout.
The direct Elasticsearch output uses the [writer Secret](../14-elastic-stack/README.md)
and ECK public trust certificate. Daily indices use the prefix `logstash-platform-`.

For direct Elasticsearch delivery, the init container reads the mounted
`platform-writer` username and password and writes a mode 0600 configuration
to a memory-backed volume. Generate single-line credentials using letters,
digits or `_.+/@%:=,!~-` without trailing newlines. Other characters cause
startup to fail to prevent configuration injection. Use high-entropy URL-safe
random passwords. After rotation, drain the queues and roll the DaemonSet.
Loki-only and Logstash routes do not mount the writer credentials.

## Optional Logstash

Set `enable_logstash = true` only with an Elastic destination. Provision
`platform-logstash-server` and `platform-logstash-client` in `elastic-logs` first.
Both need `tls.crt`, `tls.key` and `ca.crt` for mutual TLS. Use a dedicated
client trust chain and an unencrypted PKCS#8 server key. The server certificate
must cover `platform-ls-ingest.elastic-logs.svc`. ECK manages the second
connection from Logstash to Elasticsearch. Verify Logstash is ready and
drain queued events before moving between direct and Logstash routes.

## Failure behavior and verification

Each output retries with a 400 MB filesystem queue limit. The two queues
share a 1 GiB emptyDir. Old chunks can be discarded at the limit. The tail
database and buffers survive a container restart but disappear on pod
replacement. New files are tailed from the end. Do not rely on this path
for lossless delivery or audit retention.

Check DaemonSet readiness and the Prometheus target `platform-forwarder`.
Use the [stage comparison](../../../docs/logging-backends.md#how-to-compare-in-stage)
to check both destinations, retries, missing events and duplicate IDs. If a
destination fails, restore it and drain buffers before restarting the agent.
