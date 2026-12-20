# 14 · Elastic on EKS

[Environment settings](../../../docs/logging-backends.md#environment-plan) select
this module for `elastic` and `both`. The first Helm release installs Elastic
Cloud on Kubernetes (ECK) 3.3.1. A second local chart submits Elasticsearch,
Kibana and optional Logstash resources to that operator. Its post-install and
post-upgrade Job waits for HTTPS, then applies index and snapshot policies.

## Before the first plan and rollout

1. Confirm the target cluster and EBS CSI driver, node capacity and permissions.
   A three-node cluster requests 6 GiB of memory for Elasticsearch alone.
   Budget for Kibana, ECK, buffers, replicas and retained disks as well.
2. Check for another ECK installation. Set `manage_eck_operator = false` in
   env.hcl **before first use** to use an existing compatible operator. It
   must watch `elastic-logs`. Never install two operators over the same resources.
   Operator CRDs are cluster-wide.
3. Prepare namespace `elastic-logs` and sync the secrets below using the
   environment's secret manager. Store each user in a distinct Secret of type
   `kubernetes.io/basic-auth` with keys `username`, `password` and `roles`.
   Use a unique non-reserved username and put the exact role name in `roles`.
   Do not put passwords in Helm values, env.hcl, Git or Terraform state.
4. Verify the environment allows the [forwarder's host log mounts](../15-log-forwarding/README.md).
   Review the rendered plan in stage first. A missing Secret can prevent ECK
   reconciliation or cause the lifecycle hook to time out.

| Secret | Role | Required when |
|---|---|---|
| `platform-lifecycle` | `platform_lifecycle` | Always. Applies templates and index lifecycle management (ILM). Enabling snapshots adds cluster management privileges for repository registration. |
| `platform-writer` | `platform_writer` | Direct ingestion. Can create documents under `logstash-platform-*`. |
| `platform-metrics` | `platform_metrics` | Prometheus enabled. Read-only cluster monitoring for the exporter. |

ECK reads the [file realm](https://www.elastic.co/docs/deploy-manage/users-roles/cluster-or-deployment-auth/file-based)
users and the chart's role definitions. Kibana users need separate access.
The exporter reads a private argument file from a memory-backed volume. Its
init container URL-encodes the login for a fixed Elasticsearch endpoint.
The exporter expands the file internally. Its health probes check `/healthz`
on port 9114. Verify Elasticsearch connectivity separately via Prometheus.

After rotating credentials, wait for ECK to reconcile and roll the affected
exporter Deployment or forwarder DaemonSet to regenerate its files. Drain
forwarder buffers before a rollout. Rerun the lifecycle hook on a reviewed
chart upgrade.

## Storage and retention

The default StorageClass uses encrypted gp3 EBS volumes with reclaim policy
`Retain`. To reuse an existing class, set `elastic_storage_class` to its name
and confirm its encryption and retention settings. `elastic_volume_gib` is
per node. The default cluster has three nodes. The index template requests
one replica when more than one node exists. A daily index receives a delete
policy based on `elastic_retention_days`. ILM uses index age, not event time.
Review existing indices separately before adopting this naming prefix.

ECK keeps claims when the cluster resource is deleted. Scaling down can
delete claims. Inspect volume changes, ownership and backups before changing
node count, storage class or routing. Retained volumes still incur charges.

## Optional S3 backups

Define `elastic_snapshot` in the target env.hcl with `bucket`, `region`,
`prefix` and `role_arn`. Use an existing private bucket, a unique prefix
per cluster and an IRSA role scoped to the repository objects and required
bucket and KMS operations. The role trust must match the cluster OIDC issuer,
audience `sts.amazonaws.com` and subject
`system:serviceaccount:elastic-logs:platform-snapshots`.
The projected token stays under the Elasticsearch configuration directory.
See [ECK snapshots](https://www.elastic.co/docs/deploy-manage/tools/snapshot-and-restore/cloud-on-k8s).

The hook registers repository `platform-logs` and schedules `platform-daily`
at 01:30 UTC for application indices only. It keeps at least two snapshots
and expires older snapshots after 30 days. No repository is configured by
default. Removing this input does not unregister a repository or delete
snapshots. Retire the SLM policy deliberately before revoking access.

In Kibana Dev Tools, check health and confirm the policy after deployment.

```text
GET _cluster/health
GET _ilm/policy/platform-logs
GET logstash-platform-*/_ilm/explain
```

For snapshot-enabled clusters, verify the repository, run a test snapshot
and restore a named index under a new name on an isolated recovery cluster.
Never give two clusters write access to the same repository prefix.

```text
POST _snapshot/platform-logs/_verify
PUT _slm/policy/platform-daily/_execute
GET _snapshot/platform-logs/_all
```

## Access and monitoring

Kibana uses a private ClusterIP with ECK TLS. For local access use an authorized
cluster context, forward `svc/platform-kb-http` on port 5601 and use the
ECK certificate trust chain and matching DNS name. Create a Kibana data view
for `logstash-platform-*` using `@timestamp`. Check the Prometheus target
`platform-elastic-exporter` and the `elasticsearch_cluster_health_status` metric.
A Helm success alone does not verify a healthy cluster or successful ingest.
