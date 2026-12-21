# Onboarding — start here

Welcome! This guide gets a new engineer from "I just cloned the repo" to confidently
making changes. Read this first, then dip into the others as needed.

| Doc | Read it for |
|---|---|
| **ONBOARDING.md** (this) | The mental model + how a change flows end-to-end |
| [README.md](README.md) | Architecture diagrams, provisioning steps, example data |
| [CONTRIBUTING.md](CONTRIBUTING.md) | PR workflow, CI scenarios, runbook, troubleshooting |
| [tools.md](tools.md) | What each tool/add-on is and why it's here |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Repository structure, ownership, and Mermaid flow diagrams |

---

## Choose your starting point

Use the [Kind lab](labs/kind/README.md) for a first local Kubernetes deployment. Continue with the [local Argo CD lab](labs/gitops/README.md) to sync all three colors from Git. The [Rollouts lab](labs/rollouts/README.md) then uses the same Application to rehearse promotion and abort. Use the [Gateway API lab](labs/gateway/README.md) to route all three colors through one local listener.

- **Without an AWS account**, run the [local checks](docs/aws-prerequisites.md#work-without-aws)
  and explore the sample data. Stop before the live provisioning exercise.
- **With an authorized AWS account**, verify the [deployment prerequisites](docs/aws-prerequisites.md)
  before running a plan or merging an infrastructure change.

## Preview a recovery drill

Run `python3 -B labs/chaos/drill.py` locally. Find the namespace, two
labels, replica count mode and duration in the preview. Follow the
[Chaos Mesh lab](terraform/modules/18-chaos-mesh/README.md) for offline tests
and the separate live procedure. No AWS account is needed for this step.

Review the [local security runbook](labs/security/README.md) for manifest and Kind CIS checks without AWS.

Use the [OpenTelemetry lab](labs/otel/README.md) to follow a color request into the local collector as a trace and metrics.

Use the [Blackbox and Sloth lab](labs/blackbox/README.md) to see how a failed local probe spends one color’s budget.

Use the [local Backstage portal](labs/backstage/README.md) to find the color app and try its starter service template.

Use the [Crossplane lab](labs/crossplane/README.md) to request and reconcile a ConfigMap on a disposable Kind cluster.

## Finding the right monitoring tool

| Question | Start here |
|---|---|
| How many requests failed? | Prometheus metrics in Grafana |
| What did a pod write when it failed? | Grafana Explore and Loki, where logs are being delivered |
| Where did one request spend its time? | Tempo, if the service emits traces |
| How would I find an ID across many services? | Kibana Discover in the Elastic stack |

Follow [one example log line](docs/logging-backends.md#what-happens-to-one-log-line)
before changing any settings. A dashboard can exist even when no collector
sends logs to it.

## 1. The 60-second mental model

This repo builds and runs an **Amazon EKS (Kubernetes) platform** on AWS, plus a tiny
demo "color app". Two halves:

1. **Infrastructure** (`terraform/`) — the AWS cluster and everything in it, described as
   code and applied with **Terragrunt + OpenTofu**.
2. **Application** (`apps/`, `helm/`, `kubernetes/`) — container images built to **ECR** and
   deployed through Helm. Raw manifests are validated as reference examples but are not
   applied by CI.

**Nothing is changed by hand.** You edit files, open a **Pull Request**, and **GitHub Actions**
plans/builds. When the PR is merged, Actions applies the change. Humans approve the risky
steps (stage/prod). This is "GitOps": Git is the source of truth.

```mermaid
flowchart LR
  you([You]) -->|edit + PR| git[GitHub]
  git -->|plan / build / checks| review{Review & approve}
  review -->|merge| apply[GitHub Actions applies]
  apply --> aws[(AWS / EKS)]
```

---

## 2. Three ideas that explain the whole `terraform/` folder

**a) Modules = reusable building blocks.** `terraform/modules/01-vpc`, `02-eks`, … each do
**one job**. They don't know about environments; they take inputs and create AWS/K8s resources.

**b) Environments = values, not code.** `terraform/live/dev|stage|prod/env.hcl` hold the
*values* for each environment (CIDRs, sizes, domains, feature toggles). Same modules,
different numbers.

**c) Terragrunt wires them together.** For each environment there's one tiny **unit** per
module (`live/dev/eks/terragrunt.hcl`, …). Terragrunt reads the env values, feeds them to the
module, stores a **separate state file** per unit, and runs them in the right order using
`dependency` blocks:

```
vpc → eks → node-group → addons → platform → autoscaler
                    └→ observability
eks → eks-access,  ecr (standalone)
```

So "deploy dev" = `cd terraform/live/dev && terragrunt run-all apply`, and Terragrunt figures
out the order.

> Values flow in one direction: **`env.hcl` → `_envcommon/<component>.hcl` → module**.

---

## 3. A change's journey (read this twice)

Cloud steps below require [AWS workflow opt-in](docs/aws-prerequisites.md#enable-aws-workflows).
Leave `AWS_DEPLOYMENT_ENABLED=false` to run the account-free checks only.

### Infrastructure change (e.g. bump node size, enable an add-on)
1. Branch, edit `terraform/live/<env>/env.hcl` (or a module), push, open a **PR**.
2. CI runs automatically:
   - `ci-checks` → format/lint/security scans. `infracost` → cost delta.
3. An authorized maintainer reviews a plan from a trusted checkout and approved runner when needed, then approves the PR. The cloud-backed workflow is manual on `main`, not a public PR check.
4. `terragrunt-apply` applies **dev automatically**. Stage/prod require an approved promotion PR, a manual dispatch, and their configured GitHub Environment approval.

### Application change (e.g. edit the app, ship a new version)
1. Edit `apps/green/` (etc.), push, open a **PR**.
2. `docker` **builds, tests, and scans** the image (no push yet).
3. Merge to main → `docker` **pushes** the image to ECR tagged with the git commit SHA,
   **signs** it (Cosign), and attaches an **SBOM**.
4. `app-deploy` then **auto-deploys to dev**. To promote to stage/prod, run the deploy
   workflow **manually** with that image tag (see recipes).

> Why two steps for apps? Building an image and deciding *where* to run it are separate
> concerns. After AWS opt-in, dev is automatic and stage/prod require approval.

The full CI/CD picture (triggers, jobs, approvals) is the **sequence diagram in
[README §1](README.md)** and the **table in [CONTRIBUTING §CI scenarios](CONTRIBUTING.md)**.

---

## 4. Your first day

1. **Get tooling** (versions in [README §4](README.md)): `opentofu`, `terragrunt`, `awscli`,
   `kubectl`, `helm`, `docker`.
2. **Get read access** to AWS (an IAM user/role) and run:
   ```bash
   aws eks update-kubeconfig --name dev-demo --region <region>
   kubectl get nodes
   kubectl get pods -A
   ```
3. **Explore safely** — a plan never changes anything:
   ```bash
   cd terraform/live/dev
   terragrunt run-all plan        # see what exists / would change
   ```
4. **Read** `README.md` (architecture) and skim `tools.md`.

---

## 5. "I want to…" recipes

**…change the app's content / version**
Edit `apps/<color>/index.html` (or Dockerfile) → PR → merge. Image builds + auto-deploys to
dev. Promote:
```bash
gh workflow run helm.yml -f cluster_name=prod-demo -f image_tag=<git-sha>
```

**…change an infra value (size, CIDR, version)**
Edit `terraform/live/<env>/env.hcl` → PR (review the plan) → merge → approve the env apply.

**…enable an add-on (Loki, cert-manager, …)**
Flip its `enable_*` toggle in `env.hcl` → PR → merge → approve. Then it's applied by the
relevant unit (`addons` / `platform` / `observability`). See the toggle list in
[README §8](README.md).

**…add a brand-new tool or environment**
Follow [CONTRIBUTING §3/§4](CONTRIBUTING.md) (new module / new environment).

**…roll back the app**
Re-run the deploy workflow with a previous image tag:
```bash
gh workflow run helm.yml -f cluster_name=prod-demo -f image_tag=<older-sha>
```

**…tear down an environment** (manual, deliberate)
```bash
gh workflow run terragrunt-destroy.yml -f environment=dev -f confirm=destroy
```

**…debug a failed pipeline or pod**
See the troubleshooting table in [CONTRIBUTING §8](CONTRIBUTING.md).

---

## 6. Environments & promotion

| Env | Purpose | Apply on merge | Typical config |
|---|---|---|---|
| **dev** | fast iteration | automatic when enabled | spot nodes, 1 NAT, minimal platform add-ons |
| **stage** | prod-like validation | needs approval | on-demand, HA NAT, some add-ons on |
| **prod** | production | needs approval | HA, all add-ons on, real domains/certs |

A change flows **dev → stage → prod**; higher environments require explicit human approval.

The dev EKS API is public but CIDR-restricted for GitHub-hosted runner testing. Stage and prod
remain private-only; their cluster-facing GitHub Actions jobs must run on a self-hosted runner
labeled `self-hosted`, `linux`, and `eks-private` with VPC connectivity.

---

## 7. Secrets — the one rule

**Never commit secrets.** `env.hcl` is in Git, so it only holds non-secret config. Secrets
(Slack webhook, PagerDuty key, Grafana password/SSO) are read from **environment variables**
at apply time, and app/runtime secrets come from **AWS Secrets Manager** via External Secrets.
Details: [CONTRIBUTING §6](CONTRIBUTING.md).

---

## 8. Glossary

- **OpenTofu** — runs the Terraform code (open-source Terraform).
- **Terragrunt** — orchestrates OpenTofu across modules/environments (state, order, DRY).
- **Module** — a reusable unit of infra (`terraform/modules/NN-*`).
- **Unit** — one module instance for one environment (`terraform/live/<env>/<comp>`), with its
  own state file.
- **`env.hcl`** — all input values for an environment.
- **`dependency`** — how one unit consumes another's outputs (sets apply order).
- **OIDC** — how GitHub Actions gets short-lived AWS credentials (no stored keys).
- **ECR** — AWS's private container registry.
- **Helm chart** — packaged Kubernetes manifests (the color app lives in `helm/app`).
- **Add-on / toggle** — optional platform tool enabled via an `enable_*` flag in `env.hcl`.

---

## 9. Hello-world: your first PR (worked example)

This **dev-only** exercise requires an authorized AWS account for the plan, merge and live verification steps.

**1) Branch and make a one-line change**
```bash
git checkout -b chore/bump-dev-nodes
# in terraform/live/dev/env.hcl change:  node_max_size = 5  ->  node_max_size = 6
```

**2) Open the PR**
```bash
git commit -am "dev: raise node_max_size to 6"
git push -u origin chore/bump-dev-nodes
# open the PR in GitHub
```

**3) Check the PR**

Review the credential-free CI results. AWS-backed plans are a separate
step. Follow the [AWS checklist](docs/aws-prerequisites.md) before proceeding.

**4) Review and merge**

Review the dev plan and obtain approval before merging. Increasing the
node limit can increase costs if the cluster scales up.

**5) What happens after merge**

A Terraform change on main runs **Apply dev** only when `AWS_DEPLOYMENT_ENABLED=true`. Confirm that it succeeds
before testing the cluster. Stage and production require separate promotion
PRs and manual dispatch.

**6) Confirm**
```bash
aws eks update-kubeconfig --name dev-demo --region us-east-2
kubectl get nodes
```

That's the entire loop: **edit → PR → plan → review → merge → apply**. Everything else is a
bigger version of this.

---

## 10. Sequence diagrams per scenario

### Infrastructure change
```mermaid
sequenceDiagram
  actor You
  participant GH as GitHub
  participant CI as Actions
  participant AWS
  You->>GH: push branch + open PR (terraform/**)
  CI->>AWS: terragrunt run-all plan (OIDC)
  CI-->>GH: plan comment + ci-checks + infracost
  You->>GH: review plan, approve, merge
  CI->>AWS: apply dev (auto)
  CI-->>You: wait for stage approval
  You->>CI: approve stage
  CI->>AWS: apply stage
  CI-->>You: wait for prod approval
  You->>CI: approve prod
  CI->>AWS: apply prod
```

### Application change
```mermaid
sequenceDiagram
  actor You
  participant GH as GitHub
  participant CI as Actions
  participant ECR
  participant EKS
  You->>GH: edit apps/** + open PR
  CI->>CI: docker build + test + Trivy scan (no push)
  You->>GH: merge to main
  CI->>ECR: push image :<git-sha> + Cosign sign + SBOM attest
  CI->>EKS: app-deploy -> helm upgrade (DEV, auto)
  Note over You,EKS: Promote to stage/prod = manual helm.yml dispatch
```

### Manual promotion / ops
```mermaid
sequenceDiagram
  actor You
  participant GH as Actions
  participant EKS
  You->>GH: Run workflow helm.yml (cluster=prod-demo, image_tag=<sha>)
  GH->>EKS: helm upgrade --install color-app (prod)
  You->>GH: (teardown) Run terragrunt-destroy (env, confirm=destroy)
```

---

## 11. EKS provisioning flow (what `apply` builds, in order)

```mermaid
flowchart TB
  start([terragrunt run-all apply]) --> state[(create S3 state + DynamoDB lock)]
  state --> vpc[01 VPC: subnets, IGW, NAT, routes]
  vpc --> eks[02 EKS: control plane, IAM, OIDC]
  eks --> ng[03 Node group]
  eks --> acc[04 EKS access entries]
  eks --> iu[09 Image-updater IAM]
  ng --> addons[05 Core add-ons + optional tools]
  addons --> plat[06 Platform: nginx, ArgoCD, metrics, KEDA, Kyverno, Falco, Trivy, OpenCost]
  plat --> autosc[07 Autoscaler: Karpenter / CA]
  addons --> obs[10 Observability: Loki, Tempo, OTel, dashboards, alerts]
  ecr[08 ECR repos]:::indep
  classDef indep fill:#eee,stroke:#999,stroke-dasharray:4;
```

> This renders as an image on GitHub. To export a PNG/SVG, paste the block into
> https://mermaid.live or run `mmdc` (mermaid-cli).

---

## 12. Where to go next

- Make a **tiny dev-only PR** (e.g. bump `node_max_size` in `dev/env.hcl`) and watch the static checks.
- Read [CONTRIBUTING.md](CONTRIBUTING.md) end-to-end before your first infra change.
- Ask: *which environment does my change apply to on merge?* (That's your blast radius.)

## Practice with the color app

For the logging lab, start with the [environment table](docs/logging-backends.md#environment-plan)
and compare the same event in Grafana and Kibana. For [LAB-001](labs/k6/README.md), install k6 v2.4.0 and run
`python3 labs/k6/run.py` from the repository root. Check that all three rows
show zero failures. This measures local files served over HTTP. Next, trace
`/green/index.html` from the Helm ingress to its Service and pod. Repeat for
red and yellow. Write down which response content proves each route is correct.
Then sketch where k6 would measure latency, Kiali would show a service edge
and Hubble would show a denied flow. This exercise needs no AWS access.

When ready for an isolated dev cluster, follow the [Istio and Kiali](terraform/modules/16-istio-kiali/README.md) runbook. Start with baseline and save the k6 report before enabling sidecars.

For [Cilium and Hubble](terraform/modules/17-cilium-hubble/README.md), first read the diagram in [Architecture](ARCHITECTURE.md#disposable-eks-networking-lab). Predict which client can reach port 8080. Use only a separate tagged disposable cluster for the live exercise.
