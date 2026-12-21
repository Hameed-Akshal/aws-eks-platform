# Contributing & Runbook

Use [one maintenance branch per area](docs/maintenance-branches.md) and one reversible change per PR. Documentation-only changes use `updates/docs`.

How to work in this repo: the PR workflow, adding modules/environments, enabling
add-ons, handling secrets, and troubleshooting. See [README.md](README.md) for
architecture and [tools.md](tools.md) for the tool catalog.

---

When adding or removing a dependency, check the [update inventory](tools.md#update-checker-coverage). Keep the checker and its branch mapping on `updates/ci` and the matching catalog edits on `updates/docs`. Link the two PRs.

## 1. Workflow (how changes ship)

```
branch ──► edit ──► PR ──► CI checks/build ──► review ──► merge to main ──► optional AWS deployment
```

- **All changes go through a PR.** Direct pushes to `main` should be disabled via branch
  protection (require PR + passing checks + review).
- On PR:
  - `terraform/**` runs credential-free checks. AWS plans require separate setup.
  - `apps/**` triggers Docker builds, tests and image scans.
- On merge to `main` with `AWS_DEPLOYMENT_ENABLED=true`:
  - Terraform changes trigger **dev** apply automatically. Stage and prod require separate promotions.
  - `docker` pushes + signs images (`:<git-sha>`).
  - `app-deploy` deploys dev automatically; manual `helm` deploys stage/prod after approval.

### Local checks before opening a PR

Use the [local security checks](labs/security/README.md) to review rendered manifests and Kind node configuration. CI summarizes results and flags scanner or report errors.

The [Argo Rollouts Spec Kit pilot](specs/003-argo-rollouts/spec.md) records feature acceptance criteria alongside its implementation plan and tasks.

Run the [Kind smoke test](labs/kind/README.md) when changing the application chart or images. For changes to the local Argo CD configuration, use the [GitOps smoke test](labs/gitops/README.md) with a published commit.

Start at the repository root. [Local checks without AWS](docs/aws-prerequisites.md#work-without-aws)
are available before account setup. Complete the [AWS prerequisites](docs/aws-prerequisites.md)
before running a live plan or enabling AWS deployment.

```bash
# format + validate every module
for m in terraform/modules/*/main.tf; do (cd "$(dirname "$m")" && terraform fmt -check -recursive && terraform init -backend=false && terraform validate); done

# render helm chart
helm template color-app helm/app --set imageTag=dev
```

### CI scenarios (what runs when)

Cloud steps below assume [AWS opt-in](docs/aws-prerequisites.md#enable-aws-workflows).
Keep the variable false for account-free development. When editing workflows,
run `ruby .github/scripts/check_aws_gate.rb` to check the job conditions.
Keep credential-free tests independent of the switch.

**Terraform changes.** Terraform paths trigger credential-free CI and may trigger an
Infracost comment when configured. A qualifying push to `main` applies dev with AWS
enabled. For a live plan or OPA assessment, dispatch the corresponding workflow from
`main`.

**App and manifest changes.** Docker builds, tests and scans app changes on PRs. A
qualifying push to `main` with AWS enabled publishes, signs and attests the images.
The successful Docker release can trigger dev deployment. Helm and raw Kubernetes
changes get validation. To roll out a chart-only change, dispatch Helm with an
existing release SHA after merging.

**Documentation-only changes.** A PR targeting `main` runs secret scanning and the
offline deployment smoke check. The CI selector reports that no validation jobs
apply. Feature-branch pushes can still trigger separate workflows, including
secret scanning.

The CI selector uses the PR diff or the files changed by a push to `main`.
Terraform, workflow, manifest and local lab checks each run for their own inputs.
Shared inputs such as the app chart also select the labs that use them. Changes
to the CI workflow or selector run the full set to verify routing. The
[selector](.github/scripts/ci_paths.py) lists the paths each job uses.

### CI workflow reference

| Workflow | Trigger | Purpose |
|---|---|---|
| [ci-checks](.github/workflows/ci-checks.yml) | PRs and pushes to `main` | Select credential-free checks by changed paths |
| [dependency-review](.github/workflows/dependency-review.yml) | PRs matching dependency or workflow files | Dependency review |
| [docker](.github/workflows/docker.yml) | PRs and pushes to `main` matching app or Docker workflow paths | Build, test and scan. Publish, sign and attest on eligible AWS-enabled main runs |
| [secret-scan](.github/workflows/secret-scan.yml) | Any push, any PR, weekly or manual | Scan for secrets with Gitleaks |
| [policy-syntax](.github/workflows/policy-syntax.yml) | Any push, PRs matching policy paths or workflow file, or manual | Check Conftest policy syntax |
| [pr-deployment-smoke](.github/workflows/pr-deployment-smoke.yml) | PRs targeting `main` or manual | Check the offline Helm image contract on PRs |
| [infracost](.github/workflows/infracost.yml) | PRs matching Terraform paths | Estimate cost changes when configured |
| [tool-updates](.github/workflows/tool-updates.yml) | Weekly, manual, or changes matching update inventory and configured paths | Report tool updates |
| [terragrunt-plan](.github/workflows/terragrunt-plan.yml) | Manual from `main` | Plan all environments |
| [terraform-policy](.github/workflows/terraform-policy.yml) | Manual from `main` | Evaluate plan policy for all environments |
| [terragrunt-apply](.github/workflows/terragrunt-apply.yml) | Terraform push to `main` for dev, manual promotion for stage or prod | Apply infrastructure |
| [terragrunt-destroy](.github/workflows/terragrunt-destroy.yml) | Manual from `main` for dev | Destroy dev after typed confirmation |
| [drift](.github/workflows/drift.yml) | Daily at 07:00 UTC or manual | Detect drift across environments |
| [app-deploy](.github/workflows/app-deploy.yml) | After a successful Docker release on `main` | Deploy to dev |
| [helm](.github/workflows/helm.yml) | Manual from `main` | Deploy images to the selected environment |
| [policy-deploy](.github/workflows/policy-deploy.yml) | Manual from `main` | Deploy baseline Kyverno policies and the Cosign image rule |
| [runtime-verify](.github/workflows/runtime-verify.yml) | Manual from `main` | Verify cluster and app health |
| [msk-verify](.github/workflows/msk-verify.yml) | Manual from `main` | Verify MSK runtime |
| [backup-restore-verify](.github/workflows/backup-restore-verify.yml) | Manual from `main` for stage or prod | Verify backup and restore |
| [security-services-verify](.github/workflows/security-services-verify.yml) | Manual from `main` for stage or prod | Verify AWS security services |

## Manual AWS workflows

Complete the [AWS prerequisites](docs/aws-prerequisites.md) and enable the
[AWS workflow gate](docs/aws-prerequisites.md#enable-aws-workflows) before
dispatching. Use an authenticated GitHub CLI at the repository root.

```bash
gh workflow run terragrunt-plan.yml --ref main
gh workflow run terraform-policy.yml --ref main
gh workflow run drift.yml --ref main
```

For dev, set `IMAGE_TAG` to the full 40-character SHA of an existing signed
release. The same command can redeploy a previous signed dev release.

```bash
gh workflow run helm.yml --ref main -f environment=dev -f image_tag="${IMAGE_TAG:?Set IMAGE_TAG}"
```

For stage and prod, follow the [protected promotion procedure](.github/promotions/README.md).
The promotion PR must update the correct marker and carry the repository
owner's approval on its final revision. Dispatch from `main` while its head
equals the promotion PR's merge SHA. For an app release or rollback, the
marker must contain the exact SHA you pass as `image_tag`. The image SHA
identifies a published release and can differ from the promotion merge SHA.
Use a separate merged promotion PR for each environment and scope.

```bash
gh workflow run terragrunt-apply.yml --ref main -f environment=stage -f promotion_pr="${INFRA_PR:?Set INFRA_PR}"
gh workflow run helm.yml --ref main -f environment=stage -f promotion_pr="${APP_PR:?Set APP_PR}" -f image_tag="${IMAGE_TAG:?Set IMAGE_TAG}"
```

Use `environment=prod` for a production promotion. The jobs use the GitHub
Environment named `production` and honor its configured reviewers. Dev
cluster-facing workflows use GitHub-hosted runners and a CIDR-restricted
public endpoint. Stage and production use [private EKS runners](.github/private-runner-bootstrap.md).

The verification workflows use the `environment` input. For
`runtime-verify.yml`, both `verify_msk` and `verify_velero` default to `false`.
Enable either check only if that add-on is deployed in the target environment.

### Destroying dev

Review the dev teardown and backups before dispatching. The workflow job
requires `environment=dev` and `confirm=destroy`.

```bash
gh workflow run terragrunt-destroy.yml --ref main -f environment=dev -f confirm=destroy
```

Stage and production set `storage_force_destroy = false` for Velero, Loki
and Tempo buckets. Follow the required retention and restore procedure
before changing these settings.

## Troubleshooting

| Symptom | What to check |
|---|---|
| AWS job skipped | Check the workflow event, branch and `AWS_DEPLOYMENT_ENABLED` setting. |
| Protected promotion failed | Check the marker, owner approval on the final revision and whether main still points to the promotion merge SHA. |
| Image pull failed | Confirm the release tag exists in ECR and the workload uses the expected image reference and account. |
| ServiceMonitor/PrometheusRule not scraped | kube-prometheus-stack not installed, or label/namespace mismatch (we set `ruleSelectorNilUsesHelmValues=false`). |
| Grafana shows no logs | Check the selected time range and Loki data source. Verify the pod emitted a marker and a log forwarder sent it to Loki. See the [logging guide](docs/logging-backends.md). |
| Grafana shows no traces | Check Tempo, the Grafana data source, application instrumentation and the collector trace pipeline. |
| Karpenter not launching nodes | Check subnet/SG `karpenter.sh/discovery` tags and the NodePool/EC2NodeClass in the `autoscaler` unit. |
| Alertmanager not notifying | `enable_alertmanager_routing=true` and the relevant `*_URL`/`*_KEY` env var exported at apply time. |
| `terraform apply` rejects EKS version | The pinned `eks_version` isn't offered in the region; bump/lower it in `env.hcl`. |

Grafana and Prometheus ingress is disabled by default. Use a private access path or port-forward
for operations; do not enable monitoring ingress until authentication or approved source CIDRs
are configured.

---

## Review checklist

- [ ] `terraform fmt` clean, modules `validate`
- [ ] AWS plan reviewed for infrastructure changes that will deploy to a live environment
- [ ] No secrets / state / tfvars committed
- [ ] New inputs added to all relevant `env.hcl` and documented
- [ ] Image tags are immutable (`:<git-sha>`), never `:latest`
- [ ] Blast radius understood (which env applies on merge)

---

## Recommended GitHub settings

- **Branch protection** on `main`: require PR, passing applicable `ci-checks`, ≥1
  review, and disallow direct pushes / force-pushes.
- **Environments**. Configure required reviewers for `stage` and `production`.
  Set the rules for the automated `dev` environment separately.
- **Private EKS runner**. Follow the [private runner bootstrap](.github/private-runner-bootstrap.md)
  for network, software, IAM and preflight requirements.
- **Runner mode**: dev cluster-facing workflows use `ubuntu-latest` against the dev
  CIDR-restricted public EKS endpoint. The example CIDR is `203.0.113.0/26` documentation space;
  replace it with a routable approved CIDR before use. Stage/prod always use `self-hosted`,
  `linux`, `eks-private`. Set `EKS_PUBLIC_ACCESS_CIDRS_DEV` at runtime; `0.0.0.0/0` is rejected.
- **WarpBuild**: private WarpBuild runners are supported for stage/prod after VPC routing,
  private DNS, runner labels, restricted runner groups, and short-lived AWS role access are
  confirmed. See `runner/linux/README.md`.
- **EKS access**: cluster creator administrator permissions are disabled. Confirm the explicit
  `EKS_ADMIN_ACCESS_ARNS_<ENV>` principal ARNs can authenticate before applying a new cluster.
  Set `EKS_DEVELOPER_ROLE_ARN_<ENV>` and `EKS_VIEWER_GROUP_<ENV>` only when an existing IAM role
  should receive read-only access. Render the RBAC reference templates with the corresponding
  `EKS_ADMIN_GROUP_<ENV>` and `EKS_VIEWER_GROUP_<ENV>` values before controlled use.
- **Kubernetes RBAC**: the application admin and viewer bindings are namespace-scoped to
  `color-app`; application admins do not receive secret or node permissions.
- **Container security**: Docker CI blocks fixable `HIGH` and `CRITICAL` Trivy findings. Additions to
  `.trivyignore` require an owner, ticket, reason, expiration date, and review in the same PR.
- **Terraform security**: tfsec and Checkov block CI findings. Use `.tfsec-exclusions.md` and
  `.checkov-exceptions.md` to document narrowly scoped, time-bounded exceptions; do not bypass
  checks broadly.
- **Secret scanning**: `secret-scan.yml` runs Gitleaks on pull requests, pushes, manual runs, and
  weekly history scans. `.env.example` contains synthetic values only; never allowlist real
  credentials, Terraform state, generated files, or local OpenCode state. Rotate any exposed
  credential before resolving the finding.
- **GitHub Actions supply chain**: workflow actions are pinned to immutable commit SHAs with the
  upstream release tag retained in a comment. Dependabot updates must preserve SHA pinning.
  `.github/workflows/actions.lock` inventories the pinned action commits.
- **Account security services**: do not enable `security-services` until AWS central security
  ownership confirms GuardDuty, Security Hub, and Config are not managed elsewhere. AWS Config
  can create a protected bucket and recorder role when the existing-value inputs are empty, or use
  approved existing values. The repository owner is configured as `admin`.
- **AWS Config rollout**: enable Config in stage first, export the approved stage bucket and role,
  review `terraform/live/stage/security-services` with Terragrunt, and only then consider prod.
  Enable the conformance pack only after recorder and delivery-channel validation.
- **Image supply chain**: manual Helm deployments verify Cosign signatures and SPDX SBOM
  attestations for all three color images, resolve their ECR digests, and deploy exact
  `repository@sha256:digest` references before changing the cluster.
- **OIDC least privilege**: configure separate `AWS_PLAN_ROLE`, environment-specific apply
  roles, `AWS_ECR_PUSH_ROLE`, deployment roles, and `AWS_DESTROY_ROLE`. Restrict each role's
  trust policy by repository, branch, workflow, and GitHub Environment where supported.
- **Action pinning**: Dependabot (`.github/dependabot.yml`) keeps actions/charts/images
  current; for stricter supply chain, pin actions to commit SHAs.
- **Secrets**: scoped AWS roles, `AWS_REGION`, `AWS_ACCOUNT_ID` (required); `INFRACOST_API_KEY`
  (optional); app/runtime secrets via External Secrets, alert secrets via env vars.

## k6 baseline checks

After changing a color page or the [load test](labs/k6/README.md), run:

```sh
python3 -B -m unittest discover -s labs/k6 -v
python3 labs/k6/run.py
```

CI verifies the k6 v2.4.0 archive checksum and runs only loopback tests.
The Actions summary shows each color separately. Check the exit status,
dropped iterations and all three rows. Keep remote targets and credentials
out of PR inputs. Live evidence belongs in a separate dev or stage review.

## Kyverno policy checks

Run the [offline fixtures and Kind admission checks](labs/kyverno/README.md) when changing baseline policies.

Use the [OpenTelemetry smoke test](labs/otel/README.md) to verify signal delivery when changing local instrumentation.

## Experiment review

For each [roadmap experiment](ROADMAP.md#cloud-native-learning-path), include
the ticket, target environment, scoped permissions, version pins, resource cost,
stop condition and rollback steps. Verify the disabled configuration preserves
existing resources. Keep offline validation separate from any approved dev run.
Attach redacted before-and-after measurements and record what recovered.
Never run a load or fault test from an untrusted PR against a shared endpoint.

## Reviewing a logging change

Read the [environment settings](docs/logging-backends.md#environment-plan)
first. For a routing change, render every backend mode and reject
unknown values. Review the plan for bucket, volume or key deletion. Check that
disabling Loki preserves Tempo access and removes only Loki-specific alerts.
Test with synthetic records, redact samples before sharing and attach the
stage comparison and rollback evidence before proposing a production switch.

### Offline logging tests

From the repository root, use Terraform with mock-provider support, Helm 3,
Terragrunt 0.67.16, Python 3, PyYAML and jsonschema. The Terragrunt test
replaces remote state and external dependencies in a temporary copy.

```sh
python3 terraform/tests/logging_routes.py
for module in terraform/modules/14-elastic-stack terraform/modules/15-log-forwarding; do
  terraform -chdir="$module" init -backend=false
  terraform -chdir="$module" validate
  terraform -chdir="$module" test
  helm lint "$module/chart"
done
chart_dir=$(mktemp -d)
helm pull eck-operator --repo https://helm.elastic.co --version 3.3.1 --untar --untardir "$chart_dir"
ECK_CHART="$chart_dir/eck-operator" python3 terraform/modules/15-log-forwarding/tests/render.py
```

Rendering checks the ECK schemas and installed routes. Confirm real log
delivery, image availability, certificate trust and snapshot recovery in stage.

## Mesh lab checks

Follow the [Istio and Kiali](terraform/modules/16-istio-kiali/README.md) isolation rules. Run `python3 terraform/tests/logging_routes.py` with Terragrunt on PATH. From module 16 run `terraform init -backend=false` and `terraform test` with Terraform 1.7+ for mock providers. CI renders both chart modes. Validate Istio resources separately with `helm template mesh-lab chart --set mesh=true,monitor=true | istioctl validate -f -`.

## Network lab checks

Run `python3 terraform/tests/network_lab.py` with Terragrunt on PATH. From module 17 run `terraform init -backend=false`, `terraform test` with Terraform 1.7+ and `python3 -B tests/test_verdicts.py`. CI checks the probe manifests and verdict parser offline. Follow the [Cilium and Hubble](terraform/modules/17-cilium-hubble/README.md) guide for live testing and recovery.

## Recovery lab checks

Run `python3 -B labs/chaos/test_drill.py` and `python3 terraform/tests/chaos_lab.py` with Terragrunt on PATH. From module 18 run `terraform init -backend=false` and `terraform test` with Terraform 1.7+. Render both chart modes. Keep live injection outside CI and follow the [Chaos Mesh](terraform/modules/18-chaos-mesh/README.md) stop procedure.
