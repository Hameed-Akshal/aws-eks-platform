# Local Argo CD GitOps with Kind

This lab uses Argo CD 3.6.7 on a dedicated Kind cluster named
`color-app-gitops`. It builds the color images locally and syncs their Helm
chart from Git. AWS credentials and ECR are unnecessary.

| Argo CD resource | Role |
|---|---|
| `local-platform` Application | Bootstrap parent. Syncs the Helm chart containing the project and ApplicationSet. |
| `local-color-app` ApplicationSet | Generates one Application from the local environment entry. |
| `local-color-app` Application | Deploys green, red and yellow together using the existing application chart. |
| `local-color-app` AppProject | Limits the child Application to the selected repository and local app namespace. |

The bootstrap parent uses Argo CD's default project to manage resources in
`argocd`. Use this setup only with a disposable Kind cluster and a trusted
published revision.

## Run and verify

Install the tools from the [Kind lab](../kind/README.md) and start Docker.
Check out a commit containing this lab that is published to the repository.
For a public fork, set `GITOPS_REPO_URL` to its HTTPS clone URL ending in
`.git`. From the repository root run

```sh
bash labs/gitops/lab.sh up
```

The script builds images tagged with the checked-out commit SHA and loads
them into Kind. It verifies the Argo CD install manifest checksum, bootstraps
the parent and waits for both Applications to become Synced and Healthy at
that exact revision. It also checks that there is exactly one generated
Application and verifies HTTP 200 and exact page content for all three
colors through their Services. CI runs the same checks.

To inspect resources without changing your active kubeconfig, run

```sh
kind get kubeconfig --name color-app-gitops > /tmp/color-app-gitops.kubeconfig
kubectl --kubeconfig /tmp/color-app-gitops.kubeconfig -n argocd get applications,applicationsets
```

To test an update, publish a new commit, check it out, then rerun the lab.
Each invocation uses the checked-out SHA for source and image versions.
Delete the disposable cluster with `bash labs/gitops/lab.sh down` when finished.

## Canary exercise

Use the separate [Argo Rollouts lab](../rollouts/README.md) to promote and
abort a green canary while preserving the single generated Application.

## Gateway API exercise

Run `bash labs/gitops/lab.sh up --gateway` to verify all three color paths
through one HTTPRoute and one Application on a separate Kind cluster.
See the [Gateway API runbook](../gateway/README.md) for inspection and cleanup.
