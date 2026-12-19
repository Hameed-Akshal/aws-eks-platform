# Roadmap

Larger initiatives that are **not yet implemented** (they're multi-week projects that need
design decisions, external dependencies, or org buy-in). The bounded security/resilience/cost
baselines are already in the codebase — see [tools.md](tools.md) and `env.hcl` toggles.

## Resilience / DR

- **EKS upgrade readiness:** [sample report and read-only export workflow](docs/eks-upgrade-readiness.md). Live dev integration remains a follow-up.
- Second-region **disaster recovery** + Route53 failover; cross-region state/backup replication.
- **Cluster upgrade strategy**: blue/green node rotation, surge upgrades, tested rollback.
- Dedicated **system vs application node pools** (taints/tolerations), Bottlerocket OS.
- PDBs + `topologySpread` for critical add-ons (app-level already done).

## Security
- **NetworkPolicies everywhere** (default-deny per namespace) or **Cilium + Hubble** for eBPF
  policy + flow visibility (app namespace already has policies).
- **GuardDuty EKS protection**, Security Hub, AWS Config conformance packs.
- **AWS WAF** on the public load balancer.
- Enforce **Cosign verify** (flip the Kyverno policy from Audit to Enforce) + SLSA provenance.
- kube-bench / Kubescape CIS compliance scanning in CI.
- Secret rotation, SOPS for any at-rest secrets, per-workflow **least-privilege CI roles**.

## Networking / mesh
- **Service mesh** (Istio / Linkerd / Cilium) for mTLS, traffic shifting, mesh telemetry.
- **Gateway API** migration from Ingress.
- Private hosted zones / split-horizon DNS; private-only API endpoint + bastion/VPN.

## Observability / SRE
- **SLOs + error budgets:** [Color app offline trial](monitoring/slo/README.md). Verify live metrics and routing before rollout; consider Sloth when onboarding more services.
- **Synthetic/blackbox** probes for public endpoints.
- Prometheus **long-term storage** (Thanos / Mimir).
- **Dashboards-as-code** via the Terraform `grafana` provider.
- In-app **OpenTelemetry instrumentation** (the app currently emits no traces/metrics).
- Grafana OnCall / incident management; link `runbook_url` in every alert.

## Delivery / platform engineering
- Full **GitOps**: app-of-apps + **ApplicationSets** per environment remains future work.
- **Preview environments per PR** (ephemeral namespaces). Phase 1 is the [offline render contract](docs/pr-review-environments.md); live dev rollout and cleanup are not enabled.
- **Backstage** internal developer portal + software templates.
- **Crossplane** for self-service infrastructure from Kubernetes.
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
