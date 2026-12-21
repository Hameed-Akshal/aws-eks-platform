# Platform Work Tickets

Single source of truth for repository implementation, runtime validation, blockers, and deferred decisions.

## Implementation without AWS

Follow the [ten-step implementation order](ROADMAP.md#implementation-order-without-an-aws-account),
starting with the [Kind lab](labs/kind/README.md). Its smoke test verifies all three color paths. Step 2 uses the [local GitOps lab](labs/gitops/README.md) to verify the same paths through one Argo CD Application. Step 3 uses the [Rollouts lab](labs/rollouts/README.md) and its [Spec Kit acceptance criteria](specs/003-argo-rollouts/spec.md) to verify promotion and abort. Step 4 uses the [Gateway API lab](labs/gateway/README.md) to verify routing through one HTTP listener. Step 5 adds [manifest and Kind CIS checks](labs/security/README.md). Use the local acceptance checks to record progress.

## Active and blocked

Open work comes first. A merged code change does not close a separate runtime-validation ticket.

| ID | Status | Priority | Scope | Description | Dependencies / Acceptance | Verification |
|---|---|---|---|---|---|---|
| DOC-001 | `[IN REVIEW]` | Medium | `ONBOARDING.md`, `CONTRIBUTING.md` | Keep first-day guidance in Onboarding; centralize operational procedures in Contributing. | Confirm current workflow inputs, triggers, and approval requirements. | Compare documented examples against workflow YAML; check Markdown links. |
| DATA-004 | `[IN PROGRESS]` | High | [PR #6](https://github.com/Hameed-Akshal/aws-eks-platform/pull/6) | Review opt-in storage, MSK rotation and GuardDuty controls. | Confirm AWS owners and destinations before activation. | Inspect a non-production plan and verify actual delivery, enrollment and rotation separately. |
| SEC-002 | `[BLOCKED]` | Critical | EKS endpoint, runner network | Dev uses a CIDR-restricted public endpoint; stage/prod remain private-only. | Dev runtime CIDR is documented as `203.0.113.0/26` but must be replaced with a routable approved CIDR; stage/prod require VPC runner with DNS and `eks-private` labels. | `aws eks describe-cluster`; `kubectl get nodes`. |
| SEC-003 | `[BLOCKED]` | Critical | GitHub IAM/OIDC | Separate plan, apply, ECR, deploy, and destroy roles. | IAM roles and GitHub secrets provisioned; negative permission tests pass. | IAM simulation and workflow runs. |
| SEC-004 | `[BLOCKED]` | Critical | Helm deployment workflow | Fixed environment mapping, approval gates, digest deployment, Helm-only ownership. | Private runner and GitHub Environments available. | Manual deploy, invalid input rejection, rollback. |
| SEC-005 | `[BLOCKED]` | High | Velero/Loki/Tempo S3 | Protect production storage and verify restore. | Stage/prod force deletion disabled; restore window approved. | `backup-restore-verify.yml`; S3 inspection. |
| SEC-006 | `[BLOCKED]` | High | Kyverno/Cosign | Enforce image signatures, SBOMs, immutable tags, probes, resources, and non-root pods. | Kyverno, private runner, AWS identity, and GitHub Environment available. | `policy-deploy.yml`; admission tests. |
| SEC-007 | `[BLOCKED]` | High | Grafana/Prometheus ingress | Keep monitoring private until SSO or approved source restrictions exist. | Approved IdP or network access design. | HTTP/authentication tests. |
| SEC-008 | `[BLOCKED]` | High | EKS access entries | Remove implicit creator admin and verify explicit runtime admin ARNs. | `EKS_ADMIN_ACCESS_ARNS_<ENV>`, private runner, admin identity. | EKS access inspection and auth tests. |
| COST-001 | `[BLOCKED]` | Medium | Dev environment | Reduce dev add-ons and resource footprint. | Private runner and dev plan/apply access. | Plan, pod usage, apply-duration comparison. |
| SEC-010 | `[BLOCKED]` | Medium | Trivy/tfsec/Checkov/Kyverno | Enforce fixable image/IaC findings with reviewed exceptions. | CI execution and exception ownership. | Vulnerable fixtures, exceptions, admission tests. |
| OPS-001 | `[BLOCKED]` | Critical | `runner/linux/`, `.github/private-runner-bootstrap.md`, `runner/linux/ec2-setup.md`, `EKS_PUBLIC_ACCESS_CIDRS_DEV`, WarpBuild | Dev uses public GitHub runners; stage/prod may use EC2 or WarpBuild private Linux runners. | Runtime dev CIDR allowlist; private runner VPC routing, private DNS, tools, scoped IAM, restricted runner group, and labels. | EC2/WarpBuild preflight, dev public tests, and private stage/prod checks. |
| OPS-002 | `[BLOCKED]` | High | Runtime workflows | Verify EKS, Helm, Kyverno, MSK, Velero, and security services without applying infrastructure. | Private runner, AWS roles, environments, enabled services. | `runtime-verify.yml`, `backup-restore-verify.yml`, `msk-verify.yml`, `security-services-verify.yml`. |
| OPS-003 | `[BLOCKED]` | High | `12-security-services` | Roll out Config, conformance pack, GuardDuty, and Security Hub stage-first. | Account ownership confirmed; Config bucket/role available. | `security-services-verify.yml`. |
| DATA-001 | `[BLOCKED]` | High | `11-msk` | Enable and test private MSK TLS/SCRAM connectivity. | `enable_msk`, credentials, sizing, topic/group requirements, private runner. | `msk-verify.yml`. |
| DATA-002 | `[DEFERRED]` | High | MSK SCRAM secret | Activate and test MSK-compatible credential rotation. | Approved rotation Lambda and client refresh plan. | Rotation and client reconnect test. |
| DATA-003 | `[DEFERRED]` | High | Loki/Tempo/access-log/Config S3 | Activate and verify replication and event notifications. | Approved DR region, replication IAM, and event consumer. | Replication and notification tests. |

## Local policy verification

Roadmap step 6 checks expected Kyverno admissions and denials with [CLI fixtures and server dry runs](labs/kyverno/README.md).

## Local telemetry verification

Roadmap step 7 verifies all three colors’ server spans and HTTP metrics in the [Kind collector lab](labs/otel/README.md).

## Local synthetic availability

Roadmap step 8 exercises probe results and Sloth error budgets in the [Blackbox lab](labs/blackbox/README.md).

## Local developer portal verification

Roadmap step 9 checks the single color app component and runs the generated starter service from the [Backstage lab](labs/backstage/README.md).

## Local self-service verification

Roadmap step 10 verifies a requester can create, update and delete a ConfigMap through the [Crossplane API lab](labs/crossplane/README.md).

## Planned experiments

Follow the [roadmap](ROADMAP.md#cloud-native-learning-path) in order. Each ticket
requires an isolated target and a named operator before live execution.

| Ticket | Status | Deliverable | Acceptance evidence |
|---|---|---|---|
| LAB-001 | Implemented, live run pending | [Grafana k6 baseline](labs/k6/README.md) | Loopback page checks and early-stop tests passed. Capture a dev report and confirm traffic returns to baseline. |
| LOG-001 | Implemented, runtime checks pending | [Loki and Elastic trial](docs/logging-backends.md) | Four modes tested offline. Measure live delivery, cost and rollback in stage. |
| LAB-002 | Implemented, live run pending | [Istio and Kiali](terraform/modules/16-istio-kiali/README.md) | Verified mTLS, measured traffic split and successful route rollback. |
| LAB-003 | Implemented, live run pending | [Cilium and Hubble](terraform/modules/17-cilium-hubble/README.md) | Record VPC pod addresses, DNS, HTTP and matching forwarded and policy-dropped flows. Verify recovery after recreation. |
| LAB-004 | Implemented, live run pending | [Chaos Mesh](terraform/modules/18-chaos-mesh/README.md) recovery drill | Collect before/during/after k6 reports, alert timing, two ready replicas and verified cleanup on disposable dev EKS. |

### LOG-001 rollout

1. Confirm CloudWatch collection and verify the selected mode in each plan.
2. Verify the ECK operator, Elasticsearch storage, Kibana access and snapshot
   restore. Add Logstash only for transformations the collector cannot handle.
3. Route sanitized logs with Fluent Bit. Test all four modes, destination
   failure and independent Tempo access. Preserve existing storage on switches.
4. Run the [stage comparison](docs/logging-backends.md#how-to-compare-in-stage)
   and verify both destinations before the protected production rollout.

## Verification Status

| Check | Result |
|---|---|
| Terraform formatting | Passed with `terraform fmt -check -recursive`. |
| Selected module validation | Passed after provider initialization for VPC, EKS, MSK, and security-services modules. |
| Checkov | [PR #6 at ce37295](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50531859213/job/155919943450) passed with zero findings and zero parsing errors. This measures source definitions only. |
| Gitleaks | [PR #6 at ce37295](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50531859261) passed the history scan. |
| Terragrunt plan/apply | Pending an authorized AWS account, OIDC role and approved dev runner CIDRs. See [deployment prerequisites](docs/aws-prerequisites.md). |
| tfsec | [PR #6 at 88b7375](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50596207100/job/156120708907) recorded 36 passing checks and 7 ignored evaluations under the [Flow Logs exception](.tfsec-exclusions.md). |
| Helm runtime validation | Blocked: Helm/private runner/cluster access unavailable locally. |
| AWS account verification | Pending AWS account access. Verify the account and role before initializing live state. |

## Exception Register

[Checkov](.checkov-exceptions.md) has no active exceptions. The
[tfsec register](.tfsec-exclusions.md) records the Flow Logs exception,
owner, expiry and review steps.

## New Ticket Template

| Field | Required content |
|---|---|
| ID | Stable ticket identifier, such as `SEC-013`. |
| Status | `[PENDING]`, `[NEXT]`, `[IN PROGRESS]`, `[BLOCKED]`, `[DONE]`, or `[DEFERRED]`. |
| Priority | Critical, High, Medium, or Low. |
| Scope | Files, modules, environments, or external systems. |
| Description | Desired outcome. |
| Dependencies | Decisions, credentials, services, or earlier tickets. |
| Acceptance | Measurable completion conditions. |
| Verification | Commands, workflows, plans, or runtime tests. |

## Change Log

| Date | Change | Reason |
|---|---|---|
| 2026-12-04 | Converted nextsteps to a ticket table | Make status, dependencies, and verification compact and scannable |
| 2026-12-19 | Split active and completed tickets; backfilled verified GitHub work | Surface next actions without confusing merged code with pending rollout |

## Done

Completed repository or configuration work, with verification and any remaining runtime limits.

| ID | Status | Priority | Scope | Description | Dependencies / Acceptance | Verification |
|---|---|---|---|---|---|---|
| SEC-001 | `[DONE]` | Critical | `.opencode/server.lock.json`, `.gitignore` | Remove local OpenCode credential material. | Lock file removed; future lock state ignored. | `git ls-files`; `git check-ignore`. |
| SEC-009 | `[DONE]` | High | Kubernetes RBAC | Removed unused manual RBAC templates; access is managed through EKS access entries. | No manual RBAC template ownership remains. | EKS access-entry review. |
| SUPPLY-001 | `[DONE]` | High | GitHub Actions/Helm | SHA-pin actions; verify Cosign/SBOM; deploy ECR digests. | Workflow and chart changes implemented. | SHA scan and manual Helm workflow. |
| SUPPLY-002 | `[DONE]` | High | Dependency workflow | Block high-severity dependency changes. | Dependency review action configured. | `dependency-review.yml`. |
| CLEAN-001 | `[DONE]` | Medium | Repository structure | Removed unused Argo CD examples/image-updater, manual RBAC templates, and LocalStack harness. | Core Helm/Terraform/security paths retained. | Stale-reference scan and Terraform formatting. |
| PLAN-001 | `[DONE]` | High | `policy/`, Terraform policy workflow | Evaluate machine-readable plans with Conftest. | Rego policies and plan JSON workflow implemented. | `terraform-policy.yml`; uploaded plan artifacts. |
| OBS-001 | `[DONE]` | Medium | Prometheus/MSK dashboards | Add color-app SLO and generic MSK broker alerts/dashboard. | kube-prometheus-stack and metrics available; topic/group thresholds remain pending. | PrometheusRule and Grafana validation. |
| SEC-011 | `[DONE]` | High | Secret scanning | Scan repository/history with Gitleaks. | Synthetic examples only; real secrets remain blocking. | `secret-scan.yml`. |
| SEC-012 | `[DONE]` | High | AWS security services | Add opt-in GuardDuty, Security Hub, AWS Config, and conformance pack module owned by `admin`. | Disabled by default; Config bucket/role created or supplied when enabled. | Offline module validation; private-runner AWS verification pending. |
| OPS-004 | `[DONE]` | High | `main` branch protection | Require PRs for changes to `main`; block bypasses, force pushes, and deletion. | Repository rule verified; no change to other branch targets. | [Main PR-only ruleset](https://github.com/Hameed-Akshal/aws-eks-platform/settings/rules/29980745). |
| CI-001 | `[DONE]` | High | GitHub Actions dependency lock | Fix workflow startup: generate the official lockfile and pin a Trivy release with a resolvable setup dependency. | No pin bypass; official lockfile validation passed for 19 workflows. | [PR #5](https://github.com/Hameed-Akshal/aws-eks-platform/pull/5) merged; live drift execution not verified here. |
| CI-002 | `[DONE]` | High | Docker and Dependency Review | Refresh and patch the unprivileged NGINX images; restore Dependency Review by enabling the Dependency Graph. | Green image build and scan for all colors; scanner remains blocking. | [PR #5 checks](https://github.com/Hameed-Akshal/aws-eks-platform/pull/5/checks). |
| CI-003 | `[DONE]` | Medium | PR regression checks | Add the offline Helm digest/tag smoke test; report unchanged Checkov debt on non-Terraform PRs while keeping Terraform-changing PRs and main strict. | Smoke checks and baseline regression tests passed; unresolved Terraform findings remain separate. | [PR #5 CI](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50490600164). |
