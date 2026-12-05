# Contributing & Runbook

How to work in this repo: the PR workflow, adding modules/environments, enabling
add-ons, handling secrets, and troubleshooting. See [README.md](README.md) for
architecture and [tools.md](tools.md) for the tool catalog.

---

## 1. Workflow (how changes ship)

```
branch ──► edit ──► PR ──► CI plan/build ──► review ──► merge to main ──► CI apply/deploy
```

- **All changes go through a PR.** Direct pushes to `main` should be disabled via branch
  protection (require PR + passing checks + review).
- On PR:
  - `terraform/**` → `terragrunt-plan` posts a `run-all plan` per environment.
  - `apps/**` → `docker` builds + tests images (no push).
- On merge to `main`:
  - `terragrunt-apply` applies **dev** automatically, then **stage** and **prod** pause for
    approval (GitHub Environments).
  - `docker` pushes + signs images (`:<git-sha>`).
  - `app-deploy` deploys dev automatically; manual `helm` deploys stage/prod after approval.

### Local checks before opening a PR

```bash
# format + validate every module
cd terraform/modules
for m in */; do (cd "$m" && terraform fmt -recursive && terraform init -backend=false && terraform validate); done

# plan an environment end-to-end
cd terraform/live/dev && terragrunt run-all plan

# render helm chart
helm template color-app helm/app --set imageTag=dev
```

### CI scenarios (what runs when)

**1. Initial provisioning / any `terraform/**` change**
- PR → `terragrunt-plan` posts a `run-all plan` for dev/stage/prod; `ci-checks` runs
  fmt/tflint/tfsec/Checkov; `infracost` posts a cost delta (if `INFRACOST_API_KEY` set).
- Merge to main → `terragrunt-apply`: **dev auto → stage approval → prod approval**.

**2. App update (`apps/**`)**
- PR → `docker` builds + tests + Trivy-scans images (no push).
- Merge to main → `docker` pushes `:<git-sha>`, **signs** (Cosign) and **attests an SBOM**;
  then `app-deploy` auto-deploys to **dev**. Stage/prod are promoted manually (below).

**3. Manifest/chart update (`helm/**` or `kubernetes/**`)**
- PR → `ci-checks` runs `helm lint` + `kubeconform`.
   - Merge to main → Helm deploys the app; raw manifests remain validation/reference files.

**4. Manual execution (Actions tab → Run workflow, or `gh workflow run`)**
```bash
gh workflow run helm.yml -f environment=prod -f image_tag=<git-sha>   # promote to prod
gh workflow run helm.yml -f environment=stage -f image_tag=<git-sha>
gh workflow run terragrunt-destroy.yml -f environment=dev -f confirm=destroy
gh workflow run drift.yml                                                     # on-demand drift
```

**5. Scheduled**
- `drift.yml` runs `run-all plan -detailed-exitcode` nightly across all envs to surface drift.

### CI workflow reference

| Workflow | Trigger | Purpose |
|---|---|---|
| `terragrunt-plan` | PR `terraform/**` | plan all envs, comment |
| `terragrunt-apply` | push main `terraform/**` | apply dev→stage→prod (gated) |
| `terragrunt-destroy` | manual | teardown (typed confirm) |
| `ci-checks` | PR | fmt, tflint, tfsec, Checkov, helm lint, kubeconform |
| `infracost` | PR `terraform/**` | cost estimate (needs `INFRACOST_API_KEY`) |
| `drift` | schedule / manual | nightly drift detection |
| `docker` | PR/push `apps/**` | build, test, scan, push, sign, SBOM-attest |
| `app-deploy` | after `docker` on main | auto-deploy to dev |
| `helm` | manual | deploy app to a selected, approval-gated environment |
| `policy-deploy` | manual, environment-gated | render and enforce the Kyverno Cosign image policy |
| `runtime-verify` | manual, environment-gated | verify private EKS access and platform/application health |
| `policy-syntax` | PR `policy/**` | validate Conftest Terraform plan policies |
| `terraform-policy` | PR `terraform/**` | generate plan JSON and enforce Conftest guardrails |
| `dependency-review` | PR dependency changes | block high-severity dependency vulnerabilities |
| `backup-restore-verify` | manual, stage/prod-gated | create, delete, and restore a temporary Velero backup |
| `msk-verify` | manual, environment-gated | produce/consume a temporary authenticated Kafka message |
| `security-services-verify` | manual, stage/prod-gated | verify Config, GuardDuty, and Security Hub state |

---

## 2. Commit & PR conventions


- Keep PRs scoped to one concern (one module, one env change, one app).
- Run `terraform fmt -recursive` — CI fails on unformatted HCL.
- PR description should state: what changed, which environments are affected, and the
  expected plan (paste the key diff).
- Never commit secrets, `*.tfvars`, state files, or `.terragrunt-cache` (already in
  `.gitignore`).

---

## 3. Adding a new module

1. Create `terraform/modules/NN-<name>/` with `versions.tf`, `variables.tf`, `main.tf`,
   `outputs.tf`. Declare only the providers it uses.
2. Create `terraform/live/_envcommon/<name>.hcl`:
   - `terraform { source = "${get_parent_terragrunt_dir()}/../modules/NN-<name>" }`
   - `dependency` blocks (with `mock_outputs` for plan) for anything it consumes.
   - If it talks to the cluster, add a `generate "k8s_providers"` block (copy from
     `platform.hcl`/`observability.hcl`).
   - `inputs = { ... }` mapping env values + dependency outputs.
3. Add a unit per environment: `terraform/live/<env>/<name>/terragrunt.hcl` (copy an existing
   6-line include).
4. Add any new keys to `live/<env>/env.hcl`.
5. `terraform validate` the module; `terragrunt plan` the unit.

> Rule of thumb: **one concern per module**, values flow `env.hcl → _envcommon → module`.

---

## 4. Adding / changing an environment

1. Copy `live/dev/` to `live/<newenv>/` (keep the per-component unit folders).
2. Edit `live/<newenv>/env.hcl` (unique `environment`, non-overlapping CIDRs, region, domain).
3. If it needs approval gating, create a matching GitHub Environment and add it to
   `terragrunt-apply.yml`.

---

## 5. Enabling an add-on

Most tools are a single toggle in `live/<env>/env.hcl` (default off). See the table in
[README §8](README.md) / [tools.md](tools.md).

Dev intentionally keeps a minimal add-on profile. Enable observability, backup, policy, and
cost tooling in stage/prod unless a dev change specifically needs to exercise that component.

```hcl
# live/prod/env.hcl
enable_cert_manager = true
enable_loki         = true
```

Then apply just the affected unit:

```bash
cd terraform/live/prod/addons        && terragrunt apply   # blueprints-based tools
cd terraform/live/prod/platform      && terragrunt apply   # KEDA/Kyverno/Falco/Trivy/OpenCost/nginx metrics
cd terraform/live/prod/observability && terragrunt apply   # Loki/Tempo/OTel/dashboards/alerts
```

---

## 6. Secrets handling

**Never put secrets in `env.hcl` (it is committed).** Secrets are read from environment
variables via Terragrunt `get_env`:

Use the single root `.env.example` as the complete variable inventory. Its sections are
segregated by repository area: GitHub Actions, Terraform/OpenTofu, Helm, Argo CD, Kubernetes,
apps, and MSK/runtime integration. Copy it to a local `.env`, replace the fake sample values,
and export only the variables needed by the command being run. The real `.env` file is ignored
and must never be committed.

| Secret | Env var | Used by |
|---|---|---|
| Slack webhook | `SLACK_WEBHOOK_URL` | Alertmanager |
| PagerDuty key | `PAGERDUTY_ROUTING_KEY` | Alertmanager |
| Grafana admin password | `GRAFANA_ADMIN_PASSWORD` | Grafana |
| Grafana SSO secret | `GRAFANA_SSO_CLIENT_SECRET` | Grafana SSO |
| MSK SCRAM username | `MSK_SCRAM_USERNAME` | Amazon MSK |
| MSK SCRAM password | `MSK_SCRAM_PASSWORD` | Amazon MSK |

```bash
export SLACK_WEBHOOK_URL="https://hooks.slack.com/services/..."
export GRAFANA_ADMIN_PASSWORD="$(openssl rand -base64 24)"
cd terraform/live/prod/addons && terragrunt apply
```

In CI, inject these as GitHub Secrets and export them in the apply job. For app secrets,
prefer **External Secrets Operator** (`enable_external_secrets`) backed by AWS Secrets Manager.
For MSK, enable the environment's `enable_msk` flag only after the SCRAM credentials are
available to the MSK Terragrunt unit.

---

## 7. Image signing

`docker.yml` keyless-signs images with Cosign. To enforce in-cluster:

1. Ensure `enable_kyverno = true` in the target environment.
2. Configure `AWS_ACCOUNT_ID`, `AWS_REGION`, and the scoped `AWS_DEPLOY_ROLE` GitHub secret.
3. Run `policy-deploy.yml` for the target environment. The workflow renders the exact GitHub
   repository identity and ECR registry values before applying the enforced policy.

Verify a signature locally:

```bash
cosign verify <ACCOUNT>.dkr.ecr.<REGION>.amazonaws.com/green@<digest> \
  --certificate-identity-regexp "https://github.com/<ORG>/<REPO>/.*" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

---

## 8. Troubleshooting

| Symptom | Likely cause / fix |
|---|---|
| `terragrunt plan` errors on missing dependency outputs | First apply runs with `mock_outputs`; run `run-all apply` so parents exist, or apply `vpc`/`eks` first. |
| Cluster-facing unit (`addons`/`platform`/`observability`) can't reach the API | Dev requires `EKS_PUBLIC_ACCESS_CIDRS_DEV`; stage/prod require a runner labeled `self-hosted`, `linux`, `eks-private` with VPC routing. |
| `ImagePullBackOff` on the color app | Image tag not in ECR, or `AWS_ACCOUNT_ID` ≠ the account in manifests/values. Push the SHA tag first. |
| ServiceMonitor/PrometheusRule not scraped | kube-prometheus-stack not installed, or label/namespace mismatch (we set `ruleSelectorNilUsesHelmValues=false`). |
| Grafana has no Loki/Tempo data | Set `enable_grafana_observability_datasources=true` and ensure Loki/Tempo are up in the `observability` namespace. |
| Karpenter not launching nodes | Check subnet/SG `karpenter.sh/discovery` tags and the NodePool/EC2NodeClass in the `autoscaler` unit. |
| Alertmanager not notifying | `enable_alertmanager_routing=true` and the relevant `*_URL`/`*_KEY` env var exported at apply time. |
| `terraform apply` rejects EKS version | The pinned `eks_version` isn't offered in the region; bump/lower it in `env.hcl`. |

### Destroying

```bash
# manual only — via Actions (terragrunt-destroy.yml) or:
cd terraform/live/<env> && terragrunt run-all destroy
```

Stage and production set `storage_force_destroy = false` for Velero, Loki, and Tempo buckets.
Their data must be retained or explicitly handled before a destroy can complete. Confirm the
required backup retention and perform a restore test before changing those settings.

Grafana and Prometheus ingress is disabled by default. Use a private access path or port-forward
for operations; do not enable monitoring ingress until authentication or approved source CIDRs
are configured.

---

## 9. Review checklist

- [ ] `terraform fmt` clean, modules `validate`
- [ ] `terragrunt run-all plan` reviewed for the target env(s)
- [ ] No secrets / state / tfvars committed
- [ ] New inputs added to all relevant `env.hcl` and documented
- [ ] Image tags are immutable (`:<git-sha>`), never `:latest`
- [ ] Blast radius understood (which env applies on merge)

---

## 10. Recommended repo/org settings (configure in GitHub, not code)

- **Branch protection** on `main`: require PR, passing `ci-checks` + `terragrunt-plan`, ≥1
  review, and disallow direct pushes / force-pushes.
- **Environments**: `dev` (auto), `stage` + `production` (required reviewers, optional wait
  timer) — these gate `terragrunt-apply` and `app-deploy`.
- **Private EKS runner**: provide a self-hosted runner labeled `eks-private` with VPC routing,
  DNS resolution, AWS CLI, OpenTofu, Terragrunt, Helm, and kubectl. Cluster-facing workflows
  no longer run on GitHub-hosted runners. Follow [`.github/private-runner-bootstrap.md`](.github/private-runner-bootstrap.md)
  for the network, software, IAM, and preflight requirements.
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
- **Secret scanning**: `secret-scan.yml` runs Gitleaks on pull requests, pushes to `main`, and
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

## 11. Further additions (not yet wired)

- `terraform test` / Terratest for modules; `helm unittest` for the chart
- Conftest/OPA policy gate on the plan JSON
- Argo Rollouts canary gates for full progressive delivery
- Slack/PagerDuty CI notifications on apply success/failure
- `dorny/paths-filter` to plan only the changed environment
