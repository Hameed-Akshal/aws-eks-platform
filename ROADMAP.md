# Roadmap

## Implementation order without an AWS account

Follow this sequence while `AWS_DEPLOYMENT_ENABLED` is set to `false`.
Use Kind and offline CI to validate each step. Record results in
[work tickets](nextsteps.md). Keep AWS runtime verification open until
the relevant checks have run on EKS.

| Order | Deliverable | Local acceptance check |
|---|---|---|
| 1 | [Kind local Kubernetes platform](labs/kind/README.md) | Build and load all three images, deploy the Helm chart and verify the color paths in the Kind smoke test. |
| 2 | [Argo CD ApplicationSets and App of Apps](labs/gitops/README.md) | Verify the parent syncs one generated app containing all three colors on Kind. |
| 3 | [Argo Rollouts and Spec Kit pilot](labs/rollouts/README.md) | Promote a green canary, abort a separate candidate and verify the stable Service on Kind. |
| 4 | [Gateway API and HTTPRoute](labs/gateway/README.md) | Verify all three paths through one Kind gateway and check that unmatched requests return HTTP 404. |
| 5 | [Kubescape and kube-bench](labs/security/README.md) | Review CI findings from four Helm renders and the generic CIS benchmark on a disposable Kind node. |
| 6 | [Kyverno policy testing](labs/kyverno/README.md) | Run positive and negative policy fixtures in CI and verify representative admission decisions locally. |
| 7 | [OpenTelemetry instrumentation](labs/otel/README.md) | Verify server spans, request counts and latency histograms from all three colors in a local collector on Kind. |
| 8 | [Blackbox Exporter and Sloth](labs/blackbox/README.md) | Verify all three probes, then isolate green budget burn and observe probe recovery on Kind. |
| 9 | [Backstage catalog and starter template](labs/backstage/README.md) | Find one component for all three colors, dry-run the template and check the generated service health. |
| 10 | [Crossplane self-service ConfigMaps](labs/crossplane/README.md) | Verify that a namespaced request creates, updates and removes a ConfigMap on Kind. |

For SEC-007, use the [Keycloak lab](labs/keycloak/README.md) to exercise Grafana role mapping and denied access on Kind.

Adapt existing labs to local Kubernetes where useful. Use separate disposable
clusters for Cilium and Chaos Mesh exercises. Track EKS-specific results
under the existing lab tickets.

## Cloud-native learning path

The k6 runner, logging modules, mesh, networking and recovery labs are implemented.
Live mesh, policy and recovery verification remain pending. Start with local
pages before testing an isolated dev workload. Keep each
experiment independently optional and disabled by default. Record results in
the [work tickets](nextsteps.md) before moving to the next phase.

| Order | Experiment | Evidence to collect | Stop and restore |
|---|---|---|---|
| LAB-001 | [Grafana k6 baseline](labs/k6/README.md) | For each color path, check the body and status, then record throughput, p95 latency and failure rate under a fixed request rate. | Stop the generator at the agreed time or error limit. Verify traffic returns to baseline. |
| LOG-001 | [Loki and Elastic comparison](docs/logging-backends.md) | Replay the k6 baseline in stage. Compare delivery, query latency, recovery and cost at equal retention. | Drain queues and restore the last healthy configuration if either destination fails. |
| LAB-002 | [Istio and Kiali](terraform/modules/16-istio-kiali/README.md) | Compare the same k6 run before and after mesh enrollment. Confirm mTLS and compare observed request counts with a proposed 70/20/10 split. | Restore the original route, remove lab enrollment and verify all three paths. |
| LAB-003 | [Cilium and Hubble](terraform/modules/17-cilium-hubble/README.md) | On a disposable cluster, test an allowed HTTP request and a denied connection. Match each verdict to its source and destination. | Stop if DNS, pod IP allocation or service routing regresses. Recreate the test cluster from the known-good configuration. |
| LAB-004 | [Chaos Mesh](terraform/modules/18-chaos-mesh/README.md) | With a capped k6 run, interrupt one disposable replica and record errors, alert timing and time to recovery. | Abort on unexpected impact, remove the experiment and verify replica health and traffic recovery. |

### Design decisions before deployment

- **Load** — start at 3 requests/s total for 10 seconds. Confirm a dedicated dev host,
  time window and error threshold before running outside loopback.
  Keep synthetic measurements separate from the [availability SLO](monitoring/slo/README.md).
- **Logging** — use one environment selector for `none`, `loki`, `elastic` or
  `both`. Dev uses `none`. Stage and production use `both`.
  Verify retention, cost, restores and delivery in stage before promotion.
- **Routing** — the current paths select different applications. Use a dedicated
  lab route with a common response contract or explicit path rewrites before
  weighting green, red and yellow. Give one controller ownership of its weights.
- **Networking** — document the AWS VPC CNI mode, IP allocation, existing network
  policy enforcement and Istio compatibility. Review the migration and rollback
  plan before changing any shared node networking.
- **Fault injection** — restrict permissions and selectors to the lab namespace,
  assign a stop operator and set a hard deadline. Exclude platform services,
  runners and production. Require a successful recovery drill before expanding scope.

See the [tool catalog](tools.md#planned-cloud-native-tools) for what each tool
contributes and the [review checklist](CONTRIBUTING.md#experiment-review) for PR evidence.

## Resilience / DR

- **EKS upgrade readiness:** [sample report and read-only export workflow](docs/eks-upgrade-readiness.md). Live dev integration remains a follow-up.
- Second-region **disaster recovery** + Route53 failover; cross-region state/backup replication.
- **Cluster upgrade strategy**: blue/green node rotation, surge upgrades, tested rollback.
- Dedicated **system vs application node pools** (taints/tolerations), Bottlerocket OS.
- PDBs + `topologySpread` for critical add-ons (app-level already done).

## Security
- Extend namespace network policies after validating enforcement and flow visibility in LAB-003.
- **GuardDuty EKS protection**, Security Hub, AWS Config conformance packs.
- **AWS WAF** on the public load balancer.
- Enforce **Cosign verify** (flip the Kyverno policy from Audit to Enforce) + SLSA provenance.
- kube-bench / Kubescape CIS compliance scanning in CI.
- [Kyverno policy testing](labs/kyverno/README.md) covers offline fixtures and admission on disposable Kind.
- Secret rotation, SOPS for any at-rest secrets, per-workflow **least-privilege CI roles**.

## Networking / mesh
- Evaluate the LAB-002 results before adopting Istio beyond the lab namespace.
- **Gateway API** migration from Ingress.
- Private hosted zones / split-horizon DNS; private-only API endpoint + bastion/VPN.

## Observability / SRE
- **SLOs + error budgets:** [Color app offline trial](monitoring/slo/README.md). Verify live metrics and routing before rollout; consider Sloth when onboarding more services.
- **Synthetic/blackbox** probes for public endpoints.
- Prometheus **long-term storage** (Thanos / Mimir).
- **Dashboards-as-code** via the Terraform `grafana` provider.
- Extend [local OpenTelemetry instrumentation](labs/otel/README.md) to live workloads and validate exporter connectivity.
- Grafana OnCall / incident management; link `runbook_url` in every alert.

## Delivery / platform engineering
- Full **GitOps**: app-of-apps + **ApplicationSets** per environment remains future work.
- **Preview environments per PR** (ephemeral namespaces). Phase 1 is the [offline render contract](docs/pr-review-environments.md); live dev rollout and cleanup are not enabled.
- Extend the [local Backstage portal](labs/backstage/README.md) with production authentication and additional templates when needed.
- Extend the [local Crossplane API](labs/crossplane/README.md) when additional self-service resources are needed.
- Developer namespaces with `ResourceQuota` / `LimitRange` and golden-path charts.

## Cost
- OpenCost/Kubecost **budgets + alerts**, AWS Budgets + anomaly detection.
- Compute Savings Plans; Goldilocks UI for rightsizing.

## IaC robustness
- Pin module sources to **exact tags**; `terraform test` / **Terratest** for modules.
- **Conftest/OPA** gate on the plan JSON; `kyverno test` suite in CI.
- `prevent_destroy` on truly-critical resources (note: conflicts with the destroy workflow —
  use with care).

---

### Already shipped as baselines (not roadmap)
EKS KMS secret encryption · VPC endpoints · S3 lifecycle on log/trace/backup buckets ·
app HPA/PDB/topologySpread · Pod Security Standards (restricted) · default-deny NetworkPolicy ·
Kyverno baseline policy pack (Audit) · Cosign signing + SBOM attest ·
full observability (metrics/logs/traces + dashboards + metric & log alerts → Slack/PagerDuty).
