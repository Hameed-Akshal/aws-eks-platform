# Terraform EKS Platform

Use the [maintenance branch directory](docs/maintenance-branches.md) to choose a branch, find merged changes and revert one PR.

**Production-oriented Amazon EKS platform for immutable workloads, secure delivery, and repeatable
environment promotion.** Managed with **OpenTofu + Terragrunt**, delivered with GitHub Actions,
and demonstrated by a small three-color application in Amazon ECR.

[Architecture](ARCHITECTURE.md) · [Onboarding](ONBOARDING.md) · [Contributing](CONTRIBUTING.md) ·
[Tools](tools.md) · [Work tickets](nextsteps.md) · [Roadmap](ROADMAP.md)

## Local Kubernetes

Deploy and test the three color apps on a Docker-backed cluster without AWS.
See the [Kind lab](labs/kind/README.md). The [local GitOps lab](labs/gitops/README.md) deploys the same chart through Argo CD. The [Rollouts lab](labs/rollouts/README.md) exercises canary promotion and abort on a separate Kind cluster. The [Gateway API lab](labs/gateway/README.md) routes the three colors through one HTTP listener.

## Local Kubernetes security checks

Run Kubescape against the default, local, Rollouts and Gateway Helm renders.
Run kube-bench against a disposable Kind node to review applicable CIS checks.
GitHub Actions publishes findings in the job summary. Both tools work without
AWS. See the [local security runbook](labs/security/README.md).

## Local application telemetry

The [OpenTelemetry lab](labs/otel/README.md) captures traces and metrics from
all three colors on Kind. CI verifies the collector receives both signals for
each color and checks that the pages still match their originals.

## Local availability objectives

The [Blackbox and Sloth lab](labs/blackbox/README.md) probes all three colors and verifies per-color error budgets through a fault and recovery on Kind.

## Local developer portal

The [Backstage lab](labs/backstage/README.md) registers one catalog component for all three colors and tests a starter HTTP service template without AWS.

## Local self-service infrastructure

The [Crossplane lab](labs/crossplane/README.md) exposes a ConfigMap request API on Kind and verifies creation, update and deletion without AWS.

The [Keycloak lab](labs/keycloak/README.md) exercises Grafana Viewer and Editor access, out-of-group denial and anonymous denial on Kind.

## No AWS account yet?

**AWS deployment is off by default.** Leave the repository variable
`AWS_DEPLOYMENT_ENABLED` set to `false` to keep cloud jobs skipped while CI
runs. Read [how to enable AWS workflows](docs/aws-prerequisites.md#enable-aws-workflows)
before switching it on.

Start with [local checks that run without AWS](docs/aws-prerequisites.md#work-without-aws).
Live Terragrunt plans, deployments and EKS tests require an authorized account.
Complete the [AWS setup checklist](docs/aws-prerequisites.md) before provisioning.

## New to the logging stack?

Start with [one example error](docs/logging-backends.md) and the
[architecture diagrams](ARCHITECTURE.md#application-logging). Loki helps
you look up logs by app and time in Grafana. Elastic adds indexed field
search through Kibana. Stage and production select both destinations. Dev disables
additional application log forwarding by default.

## Run your first performance check

With Python 3.9+ and k6 v2.4.0 on PATH, run `python3 labs/k6/run.py`.
The [k6 lab](labs/k6/README.md) serves the three pages on loopback and reports
throughput, p95 latency and failures for each color. It needs no EKS access.

The optional mesh lab defaults to `off` everywhere. Dev and isolated stage
can compare `baseline` with `mesh`. Production rejects both active modes.

The [network lab](terraform/modules/17-cilium-hubble/README.md) uses a separate
disposable EKS cluster. Set `network_lab_mode` to `cilium` for policy or
`hubble` for flow visibility. All environments default to `off`. Production
blocks activation. Run the dedicated lab unit separately from live deployments.

For [LAB-004](terraform/modules/18-chaos-mesh/README.md), preview a ten-second
single-replica interruption with `python3 -B labs/chaos/drill.py`. No AWS
account is needed for the preview. The lab is off by default in every environment.

**Learning path** — Grafana k6, the Loki and Elastic comparison,
[Istio and Kiali](terraform/modules/16-istio-kiali/README.md), [Cilium and Hubble](terraform/modules/17-cilium-hubble/README.md), then [Chaos Mesh](terraform/modules/18-chaos-mesh/README.md). See the
[roadmap](ROADMAP.md#cloud-native-learning-path) for rollout criteria.
Before rollout, review the [Elastic prerequisites](terraform/modules/14-elastic-stack/README.md)
and [Fluent Bit routing](terraform/modules/15-log-forwarding/README.md).

```text
Pull request -> plan / security checks -> review -> merge
             -> AWS opt-in -> dev automation -> stage approval -> production approval
```

## Highlights

- Multi-environment EKS platform: `dev`, `stage`, `prod`
- VPC, private subnets, NAT, VPC endpoints, flow logs, and default-deny VPC security group
- EKS Secrets encryption, OIDC, explicit EKS access entries, and managed nodes
- Helm platform services: ingress-nginx, Argo CD, metrics-server, autoscaling, and policies
- Immutable ECR repositories with image scanning, Cosign signatures, SBOM attestations, and digest deployment
- Optional Amazon MSK with TLS/SCRAM, KMS encryption, broker logs, and connectivity verification
- Optional Loki, Tempo, OpenTelemetry, Velero, GuardDuty, Security Hub, and AWS Config
- Blocking Trivy, tfsec, Checkov, dependency review, Gitleaks, Kyverno, and Terraform plan policies

The [Kyverno lab](labs/kyverno/README.md) tests baseline policy decisions on disposable Kind without AWS.

## Install / Operate

### Local prerequisites

```text
OpenTofu 1.8.x · Terragrunt 0.67.x · AWS CLI v2 · Helm 3.16.x · kubectl 1.35.x · Docker
```

Copy the single environment inventory and replace synthetic values:

```bash
cp .env.example .env
```

### Plan dev

Complete the [AWS prerequisites](docs/aws-prerequisites.md) first.
Verify the active account and export the approved dev runner CIDRs before initialization.

```bash
cd terraform/live/dev
terragrunt run-all init
terragrunt run-all plan
```

### Deploy an image

```bash
gh workflow run helm.yml \
  -f environment=dev \
  -f image_tag=<40-character-git-sha>
```

Deployments verify Cosign signatures and SPDX SBOM attestations, resolve ECR digests, and deploy
exact `repository@sha256:digest` references.

## Architecture

```mermaid
flowchart TB
  dev([Developer]) --> pr[Pull request]
  pr --> checks[Plans + security + dependency checks]
  checks --> merge[Merge main]
  merge --> devapply[Dev apply/deploy]
  devapply --> stage{Stage approval}
  stage --> prod{Production approval}

  subgraph aws[AWS account and region]
    state[(S3 state + lock table)]
    ecr[(Immutable ECR)]
    subgraph vpc[VPC]
      public[Public subnets\nNLB/NAT edge]
      private[Private subnets\nEKS/MSK/workloads]
      eks[EKS\nDev public CIDR test\nStage/prod private-only]
      platform[Helm platform]
      app[color-app]
      msk[Optional MSK]
    end
  end

  checks --> state
  merge --> ecr
  devapply --> eks
  stage --> eks
  prod --> eks
  ecr --> app
  platform --> app
  private --> msk
```

Detailed dependency, ownership, and verification diagrams are in [ARCHITECTURE.md](ARCHITECTURE.md).

## Environments

| Environment | Purpose | EKS API | Runner | Promotion |
|---|---|---|---|---|
| `dev` | Fast iteration and public-runner testing | Public, CIDR-restricted | GitHub-hosted `ubuntu-latest` | Automatic when enabled |
| `stage` | Production-like validation | Private-only | `self-hosted`, `linux`, `eks-private` | Required approval |
| `prod` | Production | Private-only | `self-hosted`, `linux`, `eks-private` | Required approval |

Dev requires a real approved runtime CIDR:

```bash
EKS_PUBLIC_ACCESS_CIDRS_DEV=<routable-approved-cidr>
```

`203.0.113.0/26` in `.env.example` is documentation-only RFC 5737 space and must be replaced.
Never use `0.0.0.0/0`.

## Repository Layout

```text
terraform/modules/       Reusable AWS/Kubernetes modules
terraform/live/           Terragrunt environments and state units
terraform/labs/           Separate disposable networking and recovery labs
apps/                     Green/red/yellow Docker image sources
helm/app/                 Supported live application Helm chart
kubernetes/               Validation/reference manifests and policies
policy/                   Terraform plan Rego policies
runner/linux/             EC2/WarpBuild private runner setup and dry run
.github/workflows/        CI, delivery, policy, and runtime verification
```

## Delivery Workflows

| Workflow | Purpose |
|---|---|
| `terragrunt-plan.yml` | Manual plans from `main` for all environments |
| `terraform-policy.yml` | Manual Conftest plan checks on `main`, without raw plan uploads |
| `terragrunt-apply.yml` | Opt-in dev apply; stage/prod manually dispatched after an approved promotion PR |
| `docker.yml` | Build, test, scan, push, sign, and SBOM-attest images |
| `app-deploy.yml` | Opt-in digest-verified dev deployment |
| `helm.yml` | Environment-gated digest-verified Helm deployment |
| `policy-deploy.yml` | Environment-gated Kyverno policy deployment |
| `runtime-verify.yml` | EKS, Helm, rollout, and policy verification |
| `backup-restore-verify.yml` | Stage/prod Velero backup and restore test |
| `msk-verify.yml` | MSK SCRAM topic produce/consume test |
| `security-services-verify.yml` | Config, GuardDuty, and Security Hub verification |
| `secret-scan.yml` | Gitleaks repository/history scan |
| `dependency-review.yml` | High-severity dependency review |

All workflow actions are pinned to commit SHAs. The inventory is maintained in
[`.github/workflows/actions.lock`](.github/workflows/actions.lock).

## Tool update coverage

The [coverage table](tools.md#update-checker-coverage) lists the tools and GitHub Actions checked for upstream releases, their maintenance branches and the checks that require live environment access.

## Security Model

- Dev public EKS access is CIDR-restricted; stage/prod are private-only.
- Cluster-facing stage/prod jobs require a VPC-connected Linux runner.
- EKS creator admin is disabled; administrator ARNs are supplied at runtime.
- EKS Secrets are encrypted with a dedicated rotating KMS key.
- ECR tags are immutable and deployments use verified digests.
- Kyverno baseline policies are enforced for `color-app`.
- Trivy blocks fixable `HIGH` and `CRITICAL` image findings.
- tfsec and Checkov are blocking CI checks.
- Gitleaks scans repository content and history.
- Exceptions are scoped, owned, time-bounded, and documented.

## Documentation Map

| Document | Use it for |
|---|---|
| [ARCHITECTURE.md](ARCHITECTURE.md) | Structure, ownership, and diagrams |
| [ONBOARDING.md](ONBOARDING.md) | First-day mental model and change flow |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Commands, runbook, CI, and troubleshooting |
| [tools.md](tools.md) | Add-on and platform catalog |
| [runner/linux/ec2-setup.md](runner/linux/ec2-setup.md) | EC2 private runner setup |
| [runner/linux/README.md](runner/linux/README.md) | Linux/WarpBuild runner requirements |
| [nextsteps.md](nextsteps.md) | Ticket-style work board and blockers |
| [Logging guide](docs/logging-backends.md) | Compare Loki and Elastic, see the environment plan and try example queries |
| [ROADMAP.md](ROADMAP.md) | Future initiatives |
| [.checkov-exceptions.md](.checkov-exceptions.md) | Approved security design deferrals |

## Notes

- Real AWS plans/applies require credentials and the correct runner network.
- Local AWS API emulation is intentionally not included; use real AWS for platform verification.
- EKS, MSK, Velero, GuardDuty, Security Hub, AWS Config, private DNS, and runner behavior require
  real AWS/GitHub environments.
- S3 replication, S3 event notifications, and MSK SCRAM rotation remain deferred design items.

Use `nextsteps.md` for the current execution order. Do not apply stage/prod cluster-facing units
from a public laptop; use the approved private runner path.
