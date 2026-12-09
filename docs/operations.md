# Operate the platform

This guide is for maintainers with approved AWS and GitHub access. Start with the [dev quickstart](dev-quickstart.md) if you are setting up a sandbox for the first time.

## Restore CI first

The [platform status](platform-status.md) records remaining work. GitHub still rejects the current [Actions lockfile](../.github/workflows/actions.lock); a pushed commit alone does not mean scans ran. Follow the [official lockfile workflow](https://github.com/github/gh-actions-lock) and review regenerated dependencies before enabling workflows. The CI recovery changes are on `main`, but the post-merge runs still failed before jobs started. Do not treat merged code as a successful deployment.

## Separate validation from deployment

| Activity | Where it belongs |
| --- | --- |
| Syntax, policy syntax, dependency review, and local build or scan | A hosted runner without AWS credentials or private network access |
| Cloud-backed plan and policy evaluation | A trusted ref and read-scoped AWS role; do not publish raw plans in a public repository |
| Dev delivery | A trusted main-branch deployment path using dedicated dev roles |
| Stage and production | A reviewed promotion, protected GitHub Environment, and VPC-connected runner |

Before enabling privileged workflows, configure protected branches and GitHub Environments, verify AWS OIDC trust and role scope, and separate public PR runs from runners that can reach private networks. For stage and production, see the [private-runner setup](../runner/linux/README.md) and [EC2 setup](../runner/linux/ec2-setup.md). A `CODEOWNERS` file alone does not require an approval; enable code-owner reviews in the branch ruleset.

## Deploy and roll back the app

Use [`helm.yml`](../.github/workflows/helm.yml) for controlled promotion. Stage/prod dispatch requires the merged promotion PR number and an image tag matching that PR’s release marker. See the [promotion playbook](../.github/promotions/README.md). The app uses Git-SHA tags for discovery and verifies signatures and attestations before deploying image digests. Helm owns the live release; the raw Kubernetes manifests are for reference and validation.

1. Verify the signed image and deployment target before dispatching.
2. Watch the rollout and smoke-test the color routes.
3. Record the reviewed commit and digests. For an app rollback, redeploy the last known-good signed release using the same approval path. An app rollback does not reverse infrastructure changes.

## Find the playbook

- [Delivery workflows, troubleshooting, and teardown](../CONTRIBUTING.md#8-troubleshooting)
- [Security exception register and open verification work](platform-status.md)
- [Add-on ownership and operating choices](../tools.md)
