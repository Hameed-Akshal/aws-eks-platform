# Platform Work Tickets

Single source of truth for repository implementation, runtime validation, blockers, and deferred decisions.

## Implementation without AWS

Follow the [ten-step implementation order](ROADMAP.md#implementation-order-without-an-aws-account)
and use the linked lab guides to reproduce the checks. The Kind results below
come from [the post-merge CI run for PR #37](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50757065246)
at `8d12a66`. The [PR #38 merge](https://github.com/Hameed-Akshal/aws-eks-platform/pull/38/files)
changed only documentation. Backstage was also verified on a workstation at
`3dd49d3`. All ten checks ran without an AWS account.

| Step | Lab | Acceptance evidence |
|---|---|---|
| 1 | [Kind](labs/kind/README.md) | HTTP 200 and expected page content for green, red and yellow after a local Helm install. [CI job](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50757065246/job/156627124452) |
| 2 | [Argo CD GitOps](labs/gitops/README.md) | The App of Apps and the single generated color-app Application synced to the expected commit and became healthy. All three pages passed HTTP checks. [CI job](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50757065246/job/156627124452) |
| 3 | [Argo Rollouts](labs/rollouts/README.md) | Promoted the first green canary and aborted a second. The stable Service still returned the promoted version. [CI job](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50757065246/job/156627124452) |
| 4 | [Gateway API](labs/gateway/README.md) | One HTTP listener routed all three colors with the expected response bodies. Unmatched requests returned 404. [CI job](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50757065246/job/156627124215) |
| 5 | [Kubescape and kube-bench](labs/security/README.md) | Kubescape scanned four rendered Helm profiles and kube-bench produced a CIS report for a disposable Kind node. These jobs validate scan execution and report generation. [CI job](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50757065246/job/156627124713) |
| 6 | [Kyverno](labs/kyverno/README.md) | Offline fixtures passed. Kind admission accepted compliant and out-of-scope requests and denied four invalid requests by the expected rules. [CI job](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50757065246/job/156627124508) |
| 7 | [OpenTelemetry](labs/otel/README.md) | The local collector received server spans, request counts and duration histograms for each color. [CI job](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50757065246/job/156627124590) |
| 8 | [Blackbox Exporter and Sloth](labs/blackbox/README.md) | All probes started healthy with full budgets. A green-only outage exhausted its budget while red and yellow stayed healthy. Green recovered and the budget window retained the recent failures. [CI job](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50757065246/job/156627124726) |
| 9 | [Backstage](labs/backstage/README.md) | Local `node verify.mjs` found one catalog Component with all three color tags. A Scaffolder dry run rendered the starter and its generated service returned HTTP 200 with the expected `/healthz` response. [Original PR verification](https://github.com/Hameed-Akshal/aws-eks-platform/pull/36) |
| 10 | [Crossplane](labs/crossplane/README.md) | Created a ConfigMap through the self-service API, updated its data, and verified that deleting the request removed the ConfigMap. [CI job](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50757065246/job/156627124491) |

## Active and blocked

Open work comes first. A merged code change does not close a separate runtime-validation ticket.

| ID | Status | Priority | Scope | Description | Dependencies / Acceptance | Verification |
|---|---|---|---|---|---|---|
| DATA-004 | `[IN PROGRESS]` | High | [PR #6](https://github.com/Hameed-Akshal/aws-eks-platform/pull/6) | Review opt-in storage, MSK rotation and GuardDuty controls. | Confirm AWS owners and destinations before activation. | Inspect a non-production plan and verify actual delivery, enrollment and rotation separately. |
| SEC-002 | `[BLOCKED]` | Critical | EKS endpoint, runner network | Dev uses a CIDR-restricted public endpoint; stage/prod remain private-only. | Dev runtime CIDR is documented as `203.0.113.0/26` but must be replaced with a routable approved CIDR; stage/prod require VPC runner with DNS and `eks-private` labels. | `aws eks describe-cluster`; `kubectl get nodes`. |
| SEC-003 | `[BLOCKED]` | Critical | GitHub IAM/OIDC | Separate plan, apply, ECR, deploy, and destroy roles. | IAM roles and GitHub secrets provisioned; negative permission tests pass. | IAM simulation and workflow runs. |
| SEC-004 | `[BLOCKED]` | Critical | Helm deployment workflow | Fixed environment mapping, approval gates, digest deployment, Helm-only ownership. | Private runner and GitHub Environments available. | Manual deploy, invalid input rejection, rollback. |
| SEC-005 | `[BLOCKED]` | High | Velero/Loki/Tempo S3 | Protect production storage and verify restore. | Stage/prod force deletion disabled; restore window approved. | `backup-restore-verify.yml`; S3 inspection. |
| SEC-006 | `[IN REVIEW]` | High | Kyverno/Cosign image provenance and pod policies | The [local registry lab](labs/kyverno/README.md#local-image-provenance-sec-006) verified signature and signed SPDX SBOM enforcement without AWS. The existing Kind lab covers baseline pod policies. | EKS rollout needs Kyverno, ECR, a private runner, AWS identity and a GitHub Environment. | Kind admitted the image with both proofs and denied each incomplete fixture by its matching rule. Repeat the checks with ECR and the approved GitHub keyless identity in the target environment. |
| SEC-007 | `[IN REVIEW]` | High | Grafana and Prometheus access | [Access design and acceptance checks](docs/monitoring-access.md) drafted without AWS. Keep monitoring private by default. | Approve the IdP, roles and network path before enabling ingress. Live verification requires an approved target. | [Keycloak on Kind](labs/keycloak/README.md) passed shared dashboard reads for Viewer and confirmed Viewer creates and edits return HTTP 403. Editor creation and edits, out-of-group denial and anonymous denial also passed. [Kind RBAC](labs/keycloak/README.md#kubernetes-operator-access) verified the operator served Grafana on IPv4 loopback and Kubernetes denied the observer on `pods/portforward`. [Kind Prometheus isolation](labs/keycloak/README.md#prometheus-api-isolation) verified an internal Grafana query, anonymous proxy denial, disabled admin and lifecycle flags, and no external endpoint. Repeat with real operator identities and verify dashboard folders, private services, TLS and Prometheus API isolation in the approved target. |
| SEC-008 | `[BLOCKED]` | High | EKS access entries | Remove implicit creator admin and verify explicit runtime admin ARNs. | `EKS_ADMIN_ACCESS_ARNS_<ENV>`, private runner, admin identity. | EKS access inspection and auth tests. |
| COST-001 | `[BLOCKED]` | Medium | Dev environment | Reduce dev add-ons and resource footprint. | Private runner and dev plan/apply access. | Plan, pod usage, apply-duration comparison. |
| SEC-013 | `[BLOCKED]` | Medium | Dev VPC Flow Logs to CloudWatch | Verify live delivery from a newly created dev network interface to the pre-created log group. | Platform-team. Needs authorized dev AWS access and permission to inspect flow-log delivery and CloudWatch records. Reassess the exception by January 31, 2027. | Confirm successful delivery status and find a record for the new interface in the expected log group. Record the result in the [exception review](#sec-010-vpc-flow-logs-exception-review). |
| OPS-001 | `[BLOCKED]` | Critical | `runner/linux/`, `.github/private-runner-bootstrap.md`, `runner/linux/ec2-setup.md`, `EKS_PUBLIC_ACCESS_CIDRS_DEV`, WarpBuild | Dev uses public GitHub runners; stage/prod may use EC2 or WarpBuild private Linux runners. | Runtime dev CIDR allowlist; private runner VPC routing, private DNS, tools, scoped IAM, restricted runner group, and labels. | EC2/WarpBuild preflight, dev public tests, and private stage/prod checks. |
| OPS-002 | `[BLOCKED]` | High | Runtime workflows | Verify EKS, Helm, Kyverno, MSK, Velero, and security services without applying infrastructure. | Private runner, AWS roles, environments, enabled services. | `runtime-verify.yml`, `backup-restore-verify.yml`, `msk-verify.yml`, `security-services-verify.yml`. |
| OPS-003 | `[BLOCKED]` | High | `12-security-services` | Roll out Config, conformance pack, GuardDuty, and Security Hub stage-first. | Account ownership confirmed; Config bucket/role available. | `security-services-verify.yml`. |
| DATA-001 | `[BLOCKED]` | High | `11-msk` | Enable and test private MSK TLS/SCRAM connectivity. | `enable_msk`, credentials, sizing, topic/group requirements, private runner. | `msk-verify.yml`. |
| DATA-002 | `[DEFERRED]` | High | MSK SCRAM secret | Activate and test MSK-compatible credential rotation. | Approved rotation Lambda and client refresh plan. | Rotation and client reconnect test. |
| DATA-003 | `[DEFERRED]` | High | Loki/Tempo/access-log/Config S3 | Activate and verify replication and event notifications. | Approved DR region, replication IAM, and event consumer. | Replication and notification tests. |

## SEC-010 VPC Flow Logs exception review

**Owner decision.** The repository owner approved retaining the existing resource-level
`aws-iam-no-policy-wildcards` exception for `aws_iam_role_policy.flow_logs[0]`
through its current expiry on **2027-02-01**. Platform-team owns the
[exception register entry](.tfsec-exclusions.md#vpc-flow-logs-delivery).
The review recommends no change to the policy or expiry.

| Permission | Review finding |
|---|---|
| `logs:CreateLogStream`, `logs:PutLogEvents` | CloudWatch authorizes these actions at stream scope. Flow Logs uses dynamically named streams, so the policy matches streams within the one configured log group. |
| `logs:DescribeLogStreams` | CloudWatch authorizes this action at log-group scope. The trailing `:*` is part of the IAM form of that named group's ARN. |
| `logs:DescribeLogGroups` | CloudWatch provides no resource-level scope for this action. The wildcard permits listing log-group metadata in the configured region and is the broadest remaining permission. |

Only the VPC Flow Logs service can assume the role, and the trust
policy restricts the source account and regional Flow Logs ARN. Terraform
creates the destination log group first. AWS's example delivery policy
also includes `logs:CreateLogGroup`, which this role omits. Verify in dev
that delivery to the pre-created group works for a new network interface
before reassessing the exception by January 31, 2027.
[AWS delivery role guidance](https://docs.aws.amazon.com/vpc/latest/userguide/flow-logs-iam-role.html) ·
[CloudWatch Logs action scopes](https://docs.aws.amazon.com/service-authorization/latest/reference/list_logs.html) ·
[Log group ARN formats](https://docs.aws.amazon.com/AmazonCloudWatchLogs/latest/APIReference/API_LogGroup.html)

**Evidence without AWS.** tfsec 1.28.14 reproduced three findings on the
expected resource with ignores disabled. The [scope and expiry regression](labs/security/README.md#scanner-exception-regression-checks)
confirmed the exception leaves an unexcepted sibling blocking and expiry
restores the original findings. Both [Terraform mock plan tests](terraform/modules/01-vpc/tests/flow_logs_iam.tftest.hcl)
passed. These checks verify the configured policy and scanner behavior.
SEC-010 covers the completed AWS-free review. SEC-013 tracks live delivery
verification once dev AWS access is available.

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
| DOC-001 | `[DONE]` | Medium | [Onboarding](ONBOARDING.md), [Contributing](CONTRIBUTING.md) | Keep first-day guidance in Onboarding and centralize operational procedures in Contributing. | Documented workflow triggers, dispatch inputs, AWS opt-in and promotion approvals. | Verified local links and anchors, all 20 workflow references and seven dispatch examples. [PR #38](https://github.com/Hameed-Akshal/aws-eks-platform/pull/38) merged. |
| SEC-001 | `[DONE]` | Critical | `.opencode/server.lock.json`, `.gitignore` | Remove local OpenCode credential material. | Lock file removed; future lock state ignored. | `git ls-files`; `git check-ignore`. |
| SEC-009 | `[DONE]` | High | Kubernetes RBAC | Removed unused manual RBAC templates; access is managed through EKS access entries. | No manual RBAC template ownership remains. | EKS access-entry review. |
| SUPPLY-001 | `[DONE]` | High | GitHub Actions/Helm | SHA-pin actions; verify Cosign/SBOM; deploy ECR digests. | Workflow and chart changes implemented. | SHA scan and manual Helm workflow. |
| SUPPLY-002 | `[DONE]` | High | Dependency workflow | Block high-severity dependency changes. | Dependency review action configured. | `dependency-review.yml`. |
| CLEAN-001 | `[DONE]` | Medium | Repository structure | Removed unused Argo CD examples/image-updater, manual RBAC templates, and LocalStack harness. | Core Helm/Terraform/security paths retained. | Stale-reference scan and Terraform formatting. |
| PLAN-001 | `[DONE]` | High | `policy/`, Terraform policy workflow | Evaluate machine-readable plans with Conftest. | Rego policies and plan JSON workflow implemented. | `terraform-policy.yml`; uploaded plan artifacts. |
| OBS-001 | `[DONE]` | Medium | Prometheus/MSK dashboards | Add color-app SLO and generic MSK broker alerts/dashboard. | kube-prometheus-stack and metrics available; topic/group thresholds remain pending. | PrometheusRule and Grafana validation. |
| SEC-010 | `[DONE]` | Medium | Trivy/tfsec/Checkov/Kyverno | Verified scanner blocking and exception scope without AWS. | Repository owner approved retaining the [Flow Logs exception](#sec-010-vpc-flow-logs-exception-review) through its existing February 1, 2027 expiry. SEC-013 tracks live delivery. | [Scanner fixtures](labs/security/README.md#scanner-exception-regression-checks), Checkov gate tests, Kind Kyverno admission checks and both Flow Logs Terraform mock tests passed. Review documented in [PR #41](https://github.com/Hameed-Akshal/aws-eks-platform/pull/41). |
| SEC-011 | `[DONE]` | High | Secret scanning | Scan repository/history with Gitleaks. | Synthetic examples only; real secrets remain blocking. | `secret-scan.yml`. |
| SEC-012 | `[DONE]` | High | AWS security services | Add opt-in GuardDuty, Security Hub, AWS Config, and conformance pack module owned by `admin`. | Disabled by default; Config bucket/role created or supplied when enabled. | Offline module validation; private-runner AWS verification pending. |
| OPS-004 | `[DONE]` | High | `main` branch protection | Require PRs for changes to `main`; block bypasses, force pushes, and deletion. | Repository rule verified; no change to other branch targets. | [Main PR-only ruleset](https://github.com/Hameed-Akshal/aws-eks-platform/settings/rules/29980745). |
| CI-001 | `[DONE]` | High | GitHub Actions dependency lock | Fix workflow startup: generate the official lockfile and pin a Trivy release with a resolvable setup dependency. | No pin bypass; official lockfile validation passed for 19 workflows. | [PR #5](https://github.com/Hameed-Akshal/aws-eks-platform/pull/5) merged; live drift execution not verified here. |
| CI-002 | `[DONE]` | High | Docker and Dependency Review | Refresh and patch the unprivileged NGINX images; restore Dependency Review by enabling the Dependency Graph. | Green image build and scan for all colors; scanner remains blocking. | [PR #5 checks](https://github.com/Hameed-Akshal/aws-eks-platform/pull/5/checks). |
| CI-003 | `[DONE]` | Medium | PR regression checks | Add the offline Helm digest/tag smoke test; report unchanged Checkov debt on non-Terraform PRs while keeping Terraform-changing PRs and main strict. | Smoke checks and baseline regression tests passed; unresolved Terraform findings remain separate. | [PR #5 CI](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50490600164). |
| CI-004 | `[DONE]` | Medium | [CI checks](.github/workflows/ci-checks.yml) | Select validation jobs by changed paths on PRs and pushes to main. | Routing merged in [PR #43](https://github.com/Hameed-Akshal/aws-eks-platform/pull/43). | All three GitHub Actions test PRs passed. [Docs only](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50775868431) ran the selector and skipped 11 jobs. [Terraform only](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50775876895) ran the selector and Terraform lint and security, skipping 10. [Kyverno lab only](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50775884884) ran the selector and Kyverno fixtures and Kind admission, skipping 10. All three PRs were closed without merging. Separate workflows use their own triggers. |
