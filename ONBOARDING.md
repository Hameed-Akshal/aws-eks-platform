# Onboarding — start here

Start here to run the color app locally, open a first PR, and understand how
this repo deploys to AWS after an operator enables cloud workflows.

| Doc | Read it for |
|---|---|
| **ONBOARDING.md** (this) | The mental model + how a change flows end-to-end |
| [README.md](README.md) | Architecture diagrams, provisioning steps, example data |
| [CONTRIBUTING.md](CONTRIBUTING.md) | PR workflow, CI scenarios, runbook, troubleshooting |
| [tools.md](tools.md) | What each tool/add-on is and why it's here |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Repository structure, ownership, and Mermaid flow diagrams |

---

## Choose your starting point

Start with the [Kind lab](labs/kind/README.md) to deploy the three colors on
your workstation. The [AWS-free roadmap](ROADMAP.md#implementation-order-without-an-aws-account)
links to the local GitOps, security, observability and platform labs.

For live EKS work, complete the [AWS deployment prerequisites](docs/aws-prerequisites.md)
and use the [manual AWS workflow runbook](CONTRIBUTING.md#manual-aws-workflows).

## Preview a recovery drill

Run `python3 -B labs/chaos/drill.py` locally. Find the namespace, two
labels, replica count mode and duration in the preview. Follow the
[Chaos Mesh lab](terraform/modules/18-chaos-mesh/README.md) for offline tests
and the separate live procedure. No AWS account is needed for this step.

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

Propose repository changes through a PR. GitHub Actions checks the change,
and reviewers decide when it is ready to merge. AWS workflows require
`AWS_DEPLOYMENT_ENABLED=true`. With the gate off, local and credential-free
checks stay available.

```mermaid
flowchart LR
  edit[Edit and open a PR] --> checks[CI and review]
  checks --> merge[Merge to main]
  merge --> mainci[Main branch checks]
  merge --> gate{AWS enabled and trigger matched}
  gate --> dev[Dev apply or image deployment]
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

Terragrunt applies the dev units in dependency order. The [AWS runbook](CONTRIBUTING.md#manual-aws-workflows) explains when to plan and deploy.

> Values flow in one direction: **`env.hcl` → `_envcommon/<component>.hcl` → module**.

---

## 3. A change's journey

| Change | Checks before merge | Eligible deployment after merge |
|---|---|---|
| Terraform under `terraform/**` | Format, lint and security checks. Infracost can post an estimate when configured. | Dev apply after a push to `main` with AWS enabled. |
| App code or a Dockerfile under `apps/**` | Docker builds, tests and image scans. | Publish, sign and attest the three images. A successful release workflow can trigger dev deploy when AWS is enabled. |
| Helm or Kubernetes manifests | Helm rendering, manifest validation and applicable Kind checks. | Dispatch the relevant deploy workflow when needed. |
| Markdown only | Secret scan and offline PR deployment smoke on PRs to `main`. Push checks may also run. | No deployment trigger for documentation paths. |

An AWS-backed plan is a trusted manual run on `main`. Stage and production
deployments require separate promotions. See the [workflow reference](CONTRIBUTING.md#ci-workflow-reference)
for triggers and the [AWS runbook](CONTRIBUTING.md#manual-aws-workflows) for commands.

## 4. Your first day

1. Clone the repository and read the [architecture overview](ARCHITECTURE.md).
2. Install Docker, Kind, Helm and kubectl for the [local Kubernetes lab](labs/kind/README.md).
3. Run the Kind lab and verify that green, red and yellow serve their expected pages.
4. Start with the [account-free checks](docs/aws-prerequisites.md#work-without-aws).
   Leave `AWS_DEPLOYMENT_ENABLED` false until you have authorized AWS access.

## 5. "I want to…" recipes

- **Change a color page.** Edit `apps/<color>/index.html`, run the [Kind smoke test](labs/kind/README.md) and open a PR.
- **Change infrastructure or enable an add-on.** Update the matching environment inputs or module. Review [CI scenarios](CONTRIBUTING.md#ci-scenarios-what-runs-when) and the [tool catalog](tools.md).
- **Add a module or environment.** Follow the module and environment conventions in [AGENTS.md](AGENTS.md) and the [branch guide](docs/maintenance-branches.md).
- **Deploy, promote, roll back or destroy.** Use the [manual AWS workflow runbook](CONTRIBUTING.md#manual-aws-workflows).
- **Investigate a failed pipeline or pod.** Start with the [troubleshooting table](CONTRIBUTING.md#troubleshooting).

## 6. Environments & promotion

| Env | Purpose | Infrastructure release | Typical config |
|---|---|---|---|
| **dev** | fast iteration | automatic when enabled | spot nodes, 1 NAT, minimal platform add-ons |
| **stage** | prod-like validation | manual promotion | on-demand, HA NAT, some add-ons on |
| **prod** | production | manual promotion | HA, all add-ons on, real domains/certs |

A change flows from dev through stage to prod. Stage and prod dispatches use
a merged promotion PR and the configured environment reviewers. The workflow
input is `prod` and the GitHub Environment is `production`. See the
[protected promotion procedure](.github/promotions/README.md).

The dev EKS API is public but CIDR-restricted for GitHub-hosted runner testing. Stage and prod
remain private-only; their cluster-facing GitHub Actions jobs must run on a self-hosted runner
labeled `self-hosted`, `linux`, and `eks-private` with VPC connectivity.

---

## 7. Secrets — the one rule

**Never commit secrets.** `env.hcl` is in Git, so it only holds non-secret config. Secrets
(Slack webhook, PagerDuty key, Grafana password/SSO) are read from **environment variables**
at apply time, and app/runtime secrets come from **AWS Secrets Manager** via External Secrets.
See [AWS workflow setup](docs/aws-prerequisites.md#github-configuration) for GitHub secrets.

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

## 9. Your first PR

Choose a small documentation correction and use the docs maintenance branch
described in the [branch guide](docs/maintenance-branches.md).
After editing, inspect the diff, commit and push the branch, then open the PR
with `gh pr create --base main --head updates/docs`.

Use `gh pr checks` or the PR Checks tab to see which workflows ran. Review
any push runs separately under Actions. The CI workflow selects checks by
changed paths on PRs and pushes to `main`. A Markdown-only PR targeting
`main` runs the CI selector, Secret Scan and PR Deployment Smoke. The CI
selector skips the validation jobs for Markdown-only changes.

## 10. Sequence diagrams per scenario

```mermaid
sequenceDiagram
  actor You
  participant GH as GitHub Actions
  participant AWS
  You->>GH: Open PR
  GH->>GH: Run applicable credential-free checks
  You->>GH: Review and merge
  alt AWS enabled and dev trigger matches
    GH->>AWS: Apply dev or publish and deploy images
  end
  opt Promote to stage or prod
    You->>GH: Merge an approved promotion PR and dispatch from main
    GH->>GH: Verify promotion marker, approval and merge SHA
    GH-->>You: Request configured environment approval
    GH->>AWS: Deploy to the selected environment
  end
```

## 11. EKS provisioning flow (what `apply` builds, in order)

```mermaid
flowchart TB
  start([terragrunt run-all apply]) --> state[(create S3 state + DynamoDB lock)]
  state --> vpc[01 VPC: subnets, IGW, NAT, routes]
  vpc --> eks[02 EKS: control plane, IAM, OIDC]
  eks --> ng[03 Node group]
  eks --> acc[04 EKS access entries]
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

- Follow the [AWS-free roadmap](ROADMAP.md#implementation-order-without-an-aws-account) and record local verification evidence.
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
