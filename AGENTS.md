# AGENTS.md

## Overview

This repository provisions and operates an Amazon EKS platform on AWS with OpenTofu and
Terragrunt. It also builds and deploys a small three-color nginx application (`green`, `red`,
and `yellow`) to ECR and EKS.

The repository is GitHub Actions driven:

- Pull requests validate infrastructure and manifests, build/test/scan application images, and
  report cost or security findings where configured. AWS-backed plans only run via manual dispatch from `main`.
- Merges to `main` apply infrastructure to `dev` only. Stage and prod require separate approved promotion PRs and manual dispatch.
- Application images are pushed with immutable Git SHA tags, keylessly signed with Cosign, and
  given an SBOM attestation. The application is deployed automatically to `dev`; stage and prod
  promotion is manual.

Read `ONBOARDING.md` for the mental model, `README.md` for provisioning and architecture,
`CONTRIBUTING.md` for the runbook, and `tools.md` for the add-on catalog.

## Commands

### Required toolchain

The documented local versions are OpenTofu 1.8.x, Terragrunt 0.67.x, AWS CLI v2, kubectl 1.35.x,
Helm 3.16.x, and Docker. CI pins OpenTofu `1.8.8`, Terragrunt `0.67.16`, Helm `3.16.2`, and
kubectl `1.35.0` in the relevant workflows.

### Infrastructure checks

Run module formatting and validation before opening a PR:

```bash
cd terraform/modules
for m in */; do (cd "$m" && terraform fmt -recursive && terraform init -backend=false && terraform validate); done
```

Plan one environment end to end without changing resources:

```bash
cd terraform/live/dev
terragrunt run-all plan
```

Apply an environment only when an infrastructure change has been reviewed:

```bash
cd terraform/live/<env>
terragrunt run-all apply
```

Apply a single affected unit when the change is intentionally scoped to that component:

```bash
cd terraform/live/<env>/<component>
terragrunt apply
```

Destroy is deliberate and manual only:

```bash
cd terraform/live/<env>
terragrunt run-all destroy
```

### Helm and manifest checks

Lint and render the application chart:

```bash
helm lint helm/app
helm template color-app helm/app --set imageTag=ci
```

Deploy the chart locally or from a controlled deployment context:

```bash
helm upgrade --install color-app helm/app \
  --namespace color-app --create-namespace \
  --set imageTag=<git-sha> --wait --atomic
```

The raw-manifest path substitutes the image tag for validation only:

```bash
sed "s|__IMAGE_TAG__|<git-sha>|g" kubernetes/color-app.yaml > /tmp/color-app.rendered.yaml
kubeconform -strict -ignore-missing-schemas /tmp/color-app.rendered.yaml
```

CI validates rendered Helm and Kubernetes YAML with `helm lint`, `helm template`, and
`kubeconform -strict -ignore-missing-schemas`.

### Color app load tests

Run `python3 labs/k6/run.py` for a local baseline and
`python3 -B -m unittest discover -s labs/k6 -v` for the regression suite.
Use k6 v2.4.0. CI uses only loopback. See `labs/k6/README.md` before live runs.

### Image build and verification

Each app image is built from `apps/<color>/` and serves its color path on port 8080. CI tests
`http://localhost:8080/<color>/index.html`, scans with Trivy, and pushes only on a merge to
`main`. Use a Git SHA, never `latest`, for deployments.

For AWS access to a cluster:

```bash
aws eks update-kubeconfig --name <environment>-demo --region <region>
kubectl get nodes
kubectl -n color-app get pods,svc,ingress
```

## Architecture

### Repository areas

- `terraform/modules/01-vpc` creates the VPC, subnets, gateways, routes, and discovery tags.
- `terraform/modules/02-eks` creates the EKS control plane, IAM, OIDC provider, logging, and
  encryption configuration.
- `terraform/modules/03-node-group` creates the baseline managed worker group.
- `terraform/modules/04-eks-access` manages EKS access entries for administrators and optional
  read-only access.
- `terraform/modules/05-addons` installs core EKS add-ons and toggleable AWS-integrated tools.
- `terraform/modules/06-platform` installs platform Helm releases such as metrics-server,
  ingress-nginx, Argo CD, and optional platform tools.
- `terraform/modules/07-autoscaler` installs either Karpenter or Cluster Autoscaler, selected by
  the environment value `autoscaler`.
- `terraform/modules/08-ecr` creates immutable, scan-on-push repositories for the color images.
- `terraform/modules/10-observability` provisions Loki, Tempo, OpenTelemetry, S3-backed storage,
  dashboards, and alerting integrations when enabled.
- `terraform/modules/14-elastic-stack` manages ECK and Elastic services.
- `terraform/modules/18-chaos-mesh` owns LAB-004. Keep it off by default. Never inject faults from CI or Terraform.
- `terraform/modules/17-cilium-hubble` targets disposable EKS only. Keep its units under `terraform/labs` outside live run-all.
- `terraform/modules/16-istio-kiali` owns LAB-002. Keep it off by default and isolated from color-app.
- `terraform/modules/15-log-forwarding` routes color-app logs using Fluent Bit.
  Read `docs/logging-backends.md` before changing the environment selector.
- `terraform/live` contains Terragrunt orchestration and one stateful unit per component and
  environment.
- `apps/` contains the three static nginx application images.
- `helm/app` is the preferred application deployment chart.
- `kubernetes/` contains the raw-manifest equivalent, RBAC, and Kyverno policies.
- `.github/workflows/` defines infrastructure, image, chart, manifest, drift, and destroy
  automation.

### Terragrunt flow

Environment values live in `terraform/live/<env>/env.hcl`. Component wiring lives in
`terraform/live/_envcommon/<component>.hcl`; thin units under `terraform/live/<env>/<component>/`
include that wiring. Values flow in one direction:

```text
env.hcl -> _envcommon/<component>.hcl -> terraform/modules/<component>
```

The normal dependency order is:

```text
vpc -> eks -> node-group -> addons -> platform -> autoscaler
              |       \-> observability
              |-> eks-access
ecr (independent)
```

Each unit has a separate S3 state key. The root `terraform/live/terragrunt.hcl` generates the AWS
provider and encrypted S3 backend, using a per-account/region state bucket and a DynamoDB lock
table.

### Delivery paths

There are two supported application deployment representations:

- Helm (`helm/app`) is the only supported live deployment path and is used by `app-deploy.yml` and `helm.yml`.
- Raw manifests (`kubernetes/color-app.yaml`) are validation/reference examples only; CI does not
  apply them.

Do not treat both as independent desired states for the same cluster without understanding the
overlap: both manage the `color-app` namespace and color deployments.

## Conventions

- Keep pull requests scoped to one concern, such as one module, one environment change, or one
  application change.
- Run `terraform fmt -recursive`; CI fails on unformatted HCL.
- Keep reusable infrastructure in a numbered module with `versions.tf`, `variables.tf`, `main.tf`,
  and `outputs.tf` as applicable. A module should address one concern and should not contain
  environment-specific values.
- Add module dependencies and input mapping in `_envcommon`, then add a thin unit under each
  environment that should use the module.
- Add new environment inputs to the relevant `env.hcl` files and document new toggles.
- Use Terragrunt `dependency` blocks for ordering and outputs. Preserve `mock_outputs` support for
  `validate`, `plan`, and `init` where a unit needs upstream outputs.
- Keep chart values configurable; CI supplies the image tag with `--set imageTag=<git-sha>`.
- Preserve the application’s non-root, port-8080, probes, resource requests/limits, HPA, PDB,
  topology spread, namespace Pod Security Standard, and NetworkPolicy defaults unless the change
  explicitly addresses those behaviors.
- Use immutable image tags based on the commit SHA. Do not introduce `:latest` or mutable release
  tags.
- Describe affected environments, expected plan changes, and blast radius in PRs.
- Do not add tests or tooling that the repository does not currently use as if they were required:
  `terraform test`, Terratest, Helm unit tests, and Conftest/OPA plan gates are listed as future
  additions, not current CI requirements.

## Security

- Never commit secrets, state, `*.tfvars`, `.terragrunt-cache`, or generated backend/provider files.
  The `.gitignore` covers the Terraform/Terragrunt state and cache patterns.
- `env.hcl` is committed configuration, not a secret store. Alerting and Grafana secrets are read
  from environment variables such as `SLACK_WEBHOOK_URL`, `PAGERDUTY_ROUTING_KEY`,
  `GRAFANA_ADMIN_PASSWORD`, and `GRAFANA_SSO_CLIENT_SECRET`.
- Prefer External Secrets Operator backed by AWS Secrets Manager for application/runtime secrets.
- AWS authentication in GitHub Actions uses OIDC role assumption. Do not add static AWS keys to
  workflows or repository files.
- Keep the EKS API private-only. Cluster-facing CI must use VPC-connected self-hosted runners;
  do not re-enable public API access as a workaround for missing runner connectivity.
- Use explicit IAM ARNs in `admin_access_entries`; do not grant the account `:root` principal.
- EKS cluster creator permissions are not bootstrapped automatically; manage administrators
  through the explicit `04-eks-access` access entries and verify them before cluster creation.
- Workload AWS access should use EKS Pod Identity or IRSA with scoped permissions, not node-wide
  credentials.
- ECR repositories are configured immutable with scan-on-push and lifecycle cleanup. CI blocks
  fixable high and critical Trivy findings; `.trivyignore` is reserved for approved, time-bounded
  exceptions with owner, ticket, reason, and expiration metadata.
- CI signs pushed images with keyless Cosign and attaches an SPDX SBOM. The Kyverno baseline
  policies under `kubernetes/policies/` are scoped to `color-app` and applied in `Enforce` mode
  through the approval-gated policy deployment workflow.
- GitHub Actions must be pinned to immutable commit SHAs. Keep the release tag in a trailing
  comment for Dependabot and human review; do not use mutable action tags in workflow code.
- Terraform security checks (`tfsec`, Checkov) are blocking in CI. Exceptions must be narrowly
  scoped, documented with owner/ticket/reason/expiration, and reviewed in the same pull request.
- The application namespace has restricted Pod Security labels and a default-deny ingress policy,
  with ingress allowed from `ingress-nginx` and same-namespace pods. Review NetworkPolicy changes
  carefully because they affect reachability.
- Destructive operations are not commit-triggered. Use the manually dispatched destroy workflow or
  an explicitly reviewed local command.

## Boundaries

- Do not put environment-specific values in reusable modules. Put values in `env.hcl` and map them
  through `_envcommon`.
- Do not edit generated `backend.tf`, `provider.tf`, or other Terragrunt-generated files as source
  changes; edit the generating Terragrunt configuration instead.
- Do not bypass the dependency graph by applying cluster-facing units before VPC/EKS dependencies
  exist. If a plan reports missing outputs, apply the parents or run the environment-level
  `run-all` command.
- Do not change AWS account, region, CIDRs, endpoint allowlists, EKS version, domains, or ACM ARNs
  without reviewing all affected environments and the resulting plan.
- Do not install both Karpenter and Cluster Autoscaler for one environment. The `autoscaler` input
  selects exactly one of `karpenter`, `cluster-autoscaler`, or `none`.
- Do not mix Helm and raw-manifest deployment paths casually; they overlap on the same color app
  resources.
- Do not assume optional add-ons are enabled everywhere. Their `enable_*` flags are environment
  specific, and the affected unit is `addons`, `platform`, or `observability` depending on the tool.
- Do not claim the repository implements roadmap items such as multi-region DR, service mesh,
  Gateway API, WAF, full policy enforcement, or per-workflow least-privilege roles. These are
  explicitly listed as not yet implemented in `ROADMAP.md`.
- Do not make direct production changes when a GitHub Actions promotion or approval path exists;
  Git is the intended source of truth.

## References

- `ONBOARDING.md`: first-day workflow, mental model, environment promotion, and recipes.
- `README.md`: architecture diagrams, layout, prerequisites, provisioning, operations, and
  environment toggles.
- `CONTRIBUTING.md`: PR workflow, CI scenarios, module/environment/add-on procedures, secrets,
  troubleshooting, and review checklist.
- `tools.md`: descriptions and enablement flags for AWS, Kubernetes, observability, policy, and
  delivery tools.
- `ROADMAP.md`: proposed experiments and shipped baselines. Track the Loki/Elastic trial under LOG-001 and k6, Istio/Kiali,
  Cilium/Hubble and Chaos Mesh under LAB-001 through LAB-004 in `nextsteps.md`.
  Keep design, implementation and live validation status separate.
- `terraform/live/terragrunt.hcl`: remote state and generated AWS provider behavior.
- `terraform/live/_envcommon/`: component sources, dependencies, provider wiring, and input maps.
- `terraform/live/{dev,stage,prod}/env.hcl`: environment-specific values and feature toggles.
- `.github/workflows/`: authoritative workflow triggers, tool versions, promotion gates, and
  deployment commands.
- `helm/app/`: preferred color-app chart and secure workload defaults.
- `kubernetes/policies/`: Kyverno baseline and image-verification policies.
