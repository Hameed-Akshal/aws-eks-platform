# Platform status and roadmap

Updated 9 December 2026. This is the source of truth for what is in the repository, what has been verified, and what to do next. For how to contribute, see [CONTRIBUTING](../CONTRIBUTING.md).

## Current stack

| Area | In the repo | What is not yet proven |
| --- | --- | --- |
| Infrastructure | OpenTofu, Terragrunt, VPC, EKS, access entries, managed nodes, S3-backed state | Clean sandbox bootstrap, state recovery, and private-runner access |
| Delivery | GitHub Actions, ECR, Cosign, Helm, Kyverno | Green CI; signed dev deployment, rollback, and environment approval enforcement |
| Platform add-ons | Prometheus/Grafana, optional Loki, Tempo, OpenTelemetry, Velero and MSK | Workload logs through Loki, on-call routing, restore drill, and optional MSK validation |
| Network edge | Existing ingress-nginx and AWS Load Balancer Controller integration | Supported ingress replacement and staged cutover |

See the [add-on catalog](../tools.md) and [architecture](../ARCHITECTURE.md) for component details.

## Next, in order

1. **Restore CI.** [Post-merge CI](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/48366905873) still rejects the Actions lockfile at line 4. Regenerate it with the official tool, review action pins, and confirm a lint and secret scan actually start and pass.
2. **Prove one dev release.** Use a sandbox, confirm scoped IAM/OIDC and runner network access, deploy signed digests, smoke-test routes, and roll back. Wait for that evidence before enabling production delivery.
3. **Establish promotion controls.** Protect `main` and the stage/production environments. Test final-revision code-owner review, deny unapproved deployment, and confirm both environments stay off public PR runners. Keep plan details private.
4. **Replace retired ingress-nginx.** Test the existing AWS Load Balancer Controller path and evaluate Gateway API where supported. Validate DNS, TLS, and routes before removing the old controller.
5. **Verify operations.** Run backup/restore and test one alert end to end. Add a workload log pipeline if those logs are required. Keep Kafka and the other optional services off until there is a real use case.

## Defer until there is a clear need

Multi-region recovery, a service mesh, a developer portal, and self-service infrastructure add cost and maintenance. Revisit them when an actual requirement, owner, and acceptance test exist. For this repo, a repeatable dev release and an evidenced rollback are better proof than a longer tool list.

See the [exception register](../.checkov-exceptions.md) for security owners, compensating controls, and review dates.

<details>
<summary>Historical verification and backlog</summary>

These are historical records from the previous tracker and idea list, not current verification or commitments. Where they differ from the sections above, use the current status and priorities.

| ID | Status | Priority | Scope | Description | Dependencies / Acceptance | Verification |
|---|---|---|---|---|---|---|
| SEC-001 | `[DONE]` | Critical | `.opencode/server.lock.json`, `.gitignore` | Remove local OpenCode credential material. | Lock file removed; future lock state ignored. | `git ls-files`; `git check-ignore`. |
| SEC-002 | `[BLOCKED]` | Critical | EKS endpoint, runner network | Dev uses a CIDR-restricted public endpoint; stage/prod remain private-only. | Dev runtime CIDR is documented as `203.0.113.0/26` but must be replaced with a routable approved CIDR; stage/prod require VPC runner with DNS and `eks-private` labels. | `aws eks describe-cluster`; `kubectl get nodes`. |
| SEC-003 | `[BLOCKED]` | Critical | GitHub IAM/OIDC | Separate plan, apply, ECR, deploy, and destroy roles. | IAM roles and GitHub secrets provisioned; negative permission tests pass. | IAM simulation and workflow runs. |
| SEC-004 | `[BLOCKED]` | Critical | Helm deployment workflow | Fixed environment mapping, approval gates, digest deployment, Helm-only ownership. | Private runner and GitHub Environments available. | Manual deploy, invalid input rejection, rollback. |
| SEC-005 | `[BLOCKED]` | High | Velero/Loki/Tempo S3 | Protect production storage and verify restore. | Stage/prod force deletion disabled; restore window approved. | `backup-restore-verify.yml`; S3 inspection. |
| SEC-006 | `[BLOCKED]` | High | Kyverno/Cosign | Enforce image signatures, SBOMs, immutable tags, probes, resources, and non-root pods. | Kyverno, private runner, AWS identity, and GitHub Environment available. | `policy-deploy.yml`; admission tests. |
| SEC-007 | `[BLOCKED]` | High | Grafana/Prometheus ingress | Keep monitoring private until SSO or approved source restrictions exist. | Approved IdP or network access design. | HTTP/authentication tests. |
| SEC-008 | `[BLOCKED]` | High | EKS access entries | Remove implicit creator admin and verify explicit runtime admin ARNs. | `EKS_ADMIN_ACCESS_ARNS_<ENV>`, private runner, admin identity. | EKS access inspection and auth tests. |
| SEC-009 | `[DONE]` | High | Kubernetes RBAC | Removed unused manual RBAC templates; access is managed through EKS access entries. | No manual RBAC template ownership remains. | EKS access-entry review. |
| COST-001 | `[BLOCKED]` | Medium | Dev environment | Reduce dev add-ons and resource footprint. | Private runner and dev plan/apply access. | Plan, pod usage, apply-duration comparison. |
| SEC-010 | `[BLOCKED]` | Medium | Trivy/tfsec/Checkov/Kyverno | Enforce fixable image/IaC findings with reviewed exceptions. | CI execution and exception ownership. | Vulnerable fixtures, exceptions, admission tests. |
| SUPPLY-001 | `[DONE]` | High | GitHub Actions/Helm | SHA-pin actions; verify Cosign/SBOM; deploy ECR digests. | Workflow and chart changes implemented. | SHA scan and manual Helm workflow. |
| SUPPLY-002 | `[DONE]` | High | Dependency workflow | Block high-severity dependency changes. | Dependency review action configured. | `dependency-review.yml`. |
| CLEAN-001 | `[DONE]` | Medium | Repository structure | Removed unused Argo CD examples/image-updater, manual RBAC templates, and LocalStack harness. | Core Helm/Terraform/security paths retained. | Stale-reference scan and Terraform formatting. |
| OPS-001 | `[BLOCKED]` | Critical | `runner/linux/`, `.github/private-runner-bootstrap.md`, `runner/linux/ec2-setup.md`, `EKS_PUBLIC_ACCESS_CIDRS_DEV`, WarpBuild | Dev uses public GitHub runners; stage/prod may use EC2 or WarpBuild private Linux runners. | Runtime dev CIDR allowlist; private runner VPC routing, private DNS, tools, scoped IAM, restricted runner group, and labels. | EC2/WarpBuild preflight, dev public tests, and private stage/prod checks. |
| OPS-002 | `[BLOCKED]` | High | Runtime workflows | Verify EKS, Helm, Kyverno, MSK, Velero, and security services without applying infrastructure. | Private runner, AWS roles, environments, enabled services. | `runtime-verify.yml`, `backup-restore-verify.yml`, `msk-verify.yml`, `security-services-verify.yml`. |
| OPS-003 | `[BLOCKED]` | High | `12-security-services` | Roll out Config, conformance pack, GuardDuty, and Security Hub stage-first. | Account ownership confirmed; Config bucket/role available. | `security-services-verify.yml`. |
| DATA-001 | `[BLOCKED]` | High | `11-msk` | Enable and test private MSK TLS/SCRAM connectivity. | `enable_msk`, credentials, sizing, topic/group requirements, private runner. | `msk-verify.yml`. |
| DATA-002 | `[DEFERRED]` | High | MSK SCRAM secret | Add tested MSK-compatible credential rotation. | Approved rotation Lambda/service. Review `2027-01-31`; exception `CKV2_AWS_57`. | Rotation and client reconnect test. |
| DATA-003 | `[DEFERRED]` | High | Loki/Tempo/access-log/Config S3 | Add cross-region replication and event notifications. | Approved DR region, replication IAM, and event consumer. Review `2027-01-31`; exceptions `CKV_AWS_144`, `CKV2_AWS_62`. | Replication and notification tests. |
| PLAN-001 | `[DONE]` | High | `policy/`, Terraform policy workflow | Evaluate machine-readable plans with Conftest. | Rego policies and plan JSON workflow implemented. | `terraform-policy.yml`; previous plan artifact path (removed in the current workflow). |
| OBS-001 | `[DONE]` | Medium | Prometheus/MSK dashboards | Add color-app SLO and generic MSK broker alerts/dashboard. | kube-prometheus-stack and metrics available; topic/group thresholds remain pending. | PrometheusRule and Grafana validation. |
| SEC-011 | `[DONE]` | High | Secret scanning | Scan repository/history with Gitleaks. | Synthetic examples only; real secrets remain blocking. | `secret-scan.yml`. |
| SEC-012 | `[DONE]` | High | AWS security services | Add opt-in GuardDuty, Security Hub, AWS Config, and conformance pack module owned by `admin`. | Disabled by default; Config bucket/role created or supplied when enabled. | Offline module validation; private-runner AWS verification pending. |

## Verification Status

| Check | Result |
|---|---|
| Terraform formatting | Passed with `terraform fmt -check -recursive`. |
| Selected module validation | Passed after provider initialization for VPC, EKS, MSK, and security-services modules. |
| Checkov | 158 passed; remaining findings are classified in `.checkov-exceptions.md`. |
| Terragrunt plan/apply | Blocked: Terragrunt, private runner, and AWS credentials unavailable locally. |
| tfsec | Blocked: tool unavailable locally. |
| Helm runtime validation | Blocked: Helm/private runner/cluster access unavailable locally. |
| AWS account verification | Blocked: AWS credentials unavailable locally. |

## Resilience / DR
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
- **SLOs + error budgets** (Sloth generates the Prometheus rules).
- **Synthetic/blackbox** probes for public endpoints.
- Prometheus **long-term storage** (Thanos / Mimir).
- **Dashboards-as-code** via the Terraform `grafana` provider.
- In-app **OpenTelemetry instrumentation** (the app currently emits no traces/metrics).
- Grafana OnCall / incident management; link `runbook_url` in every alert.

## Delivery / platform engineering
- Full **GitOps**: app-of-apps + **ApplicationSets** per environment remains future work.
- **Preview environments per PR** (ephemeral namespaces).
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

</details>
