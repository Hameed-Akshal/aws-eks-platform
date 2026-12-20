# Where to make an update

Choose the branch by the files and behavior you need to change. For example,
an Istio upgrade belongs on `updates/terraform/16-istio-kiali`. A change to
the standalone color app manifest belongs on `updates/kubernetes`. An
onboarding correction belongs on `updates/docs`.

Keep **one independently reversible change per PR**. A maintenance branch
can be reused after its previous PR merges. GitHub adds new commits to
any open PR from the same branch, so finish that review before starting
another unrelated change there.

## Branch directory

| Branch | Scope |
|---|---|
| `updates/docs` | All documentation-only fixes, guides, diagrams and roadmap edits |
| `updates/kubernetes` | Raw manifests, Kubernetes policies, Kustomize overlays and labs/color-app |
| `updates/helm` | Application Helm chart, templates and values |
| `updates/apps` | Color pages, application Dockerfiles and base images |
| `updates/ci` | GitHub Actions, action lockfile, CI scripts and the update report |
| `updates/monitoring` | SLO rules, alerts and monitoring fixtures |
| `updates/policy` | Terraform plan policy and Conftest rules |
| `updates/security` | Repository scanning configuration and reviewed exceptions |
| `updates/runner` | Runner setup and preflight tools |
| `updates/labs/k6` | k6 scripts, tests and their matching CI version |
| `updates/tools` | Shared utilities and cross-module helper images |
| `updates/terraform/shared` | Common Terragrunt configuration, providers, Terraform and OpenTofu |

Use the module branch for its Terraform, associated chart, tests and
module-specific Terragrunt inputs. Separate unrelated environment edits
even when they touch the same env.hcl.

| Branch | Module |
|---|---|
| `updates/terraform/01-vpc` | VPC and flow logs |
| `updates/terraform/02-eks` | EKS control plane and Kubernetes version |
| `updates/terraform/03-node-group` | Managed nodes |
| `updates/terraform/04-eks-access` | Cluster access |
| `updates/terraform/05-addons` | EKS Blueprints, core add-ons and kube-prometheus-stack |
| `updates/terraform/06-platform` | Argo CD, ingress, metrics, KEDA and platform charts |
| `updates/terraform/07-autoscaler` | Karpenter and Cluster Autoscaler |
| `updates/terraform/08-ecr` | Image repositories |
| `updates/terraform/10-observability` | Loki, Tempo and OpenTelemetry |
| `updates/terraform/11-msk` | Kafka and MSK |
| `updates/terraform/12-security-services` | AWS security services |
| `updates/terraform/13-storage-integrations` | Storage integrations |
| `updates/terraform/14-elastic-stack` | ECK, Elasticsearch, Logstash and Kibana |
| `updates/terraform/15-log-forwarding` | Fluent Bit |
| `updates/terraform/16-istio-kiali` | Istio and Kiali |
| `updates/terraform/17-cilium-hubble` | Cilium and Hubble on disposable EKS |
| `updates/terraform/18-chaos-mesh` | Chaos Mesh and the disposable recovery drill |

There is no tracked module 09. The module 17 branch starts at the
`feat/cilium-hubble` implementation. Merge that feature first and verify
the diff against main before opening a follow-up maintenance PR.

## Start from current main

Use a clean checkout. First check GitHub for an open PR or unpublished
work on the chosen branch. Example for Kubernetes manifests:

```sh
git fetch origin --prune
git switch updates/kubernetes
git log --oneline origin/main..HEAD
git merge --ff-only origin/main
git diff --stat origin/main...HEAD
```

If the branch has been deleted after a merge, recreate it from the latest
main using `git switch --no-track -c updates/kubernetes origin/main`.
If fast-forward fails, inspect the history with the branch owner. A squash
merge can leave the previous commits on the maintenance branch. Recreate
the merged branch from main only after confirming no work would be lost.
Never force-push over someone else's edits.

After testing, push the branch and open a PR to main. Use a title such as
`kubernetes: adjust color app readiness probe` or
`tf/16-istio-kiali: upgrade the Kiali chart`. Include the old and new
versions, affected environments, validation and rollback steps. Link any
separate docs PR. Keep only the files needed for this change in the diff.
Dependabot and feature branches keep their own PR history.

## Find and revert one change

In GitHub Pull requests, search with one of these filters.

- `is:pr is:merged head:updates/terraform/16-istio-kiali`
- `is:pr is:merged head:updates/kubernetes`
- `is:pr is:merged head:updates/docs`

Open the matching merged PR and inspect **Files changed**. Use **Revert**
to propose a new PR for that merge and rerun its checks. Review later
dependencies and Terraform plans first. Reverting Git history alone does
not restore data or undo a deployed cluster migration. Use the component
recovery procedure where needed.

## Weekly update report

Find your component in the [tool coverage table](../tools.md#update-checker-coverage) or the [GitHub Actions inventory](../tools.md#github-actions-inventory). Each row identifies the branch for the fix.

After the CI change merges into main, open **Actions → Platform update
report**. It runs Mondays at 05:23 UTC (10:53 IST) and supports **Run
workflow**. The run summary groups components by maintenance branch.
Pull requests touching the inventory run offline tests. A push to
`updates/ci` changing the checker also runs the live comparison.

- **Newer upstream** means at least one recorded pin trails upstream.
  Confirm AWS support, chart compatibility, checksums and immutable digests.
- **Matches** compares the configured precision. A minor pin cannot tell
  you which patch is deployed.
- **Review** flags managed versions, ranges and release SHAs that need
  inspection. Check the running environment before choosing an upgrade.
- **Lookup failed** leaves the other results visible and fails the run
  so missing information is easy to spot.

The report reads repository files and public release metadata. It does
not read AWS state, modify code, open PRs or deploy anything. Image checks
compare upstream software versions. Rebuilt images with unchanged tags
require separate digest review. Keep Dependabot enabled. When adding a
tool, update `tools/updates/inventory.py` and its branch mapping on the CI
branch. Review inherited chart defaults whenever EKS Blueprints changes.
