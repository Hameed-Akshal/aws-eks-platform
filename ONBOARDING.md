# Onboarding

## Your first 15 minutes

1. Run the [local color app](README.md#try-the-app-locally). You do not need AWS access to start.
2. Read the [architecture diagrams](ARCHITECTURE.md) to see how configuration, infrastructure, images, and Helm relate.
3. Pick a small change and use the [contributor checklist](CONTRIBUTING.md#9-review-checklist). Do not use an AWS capacity or configuration change just to test opening a PR.

## Find the file to change

| Change | Start here |
| --- | --- |
| Dev, stage, or production settings | [terraform/live](terraform/live) and the environment's `env.hcl` |
| Shared wiring | [terraform/live/_envcommon](terraform/live/_envcommon) |
| Reusable infrastructure | [terraform/modules](terraform/modules) |
| Color app or image | [apps](apps) |
| Live application resources | [helm/app](helm/app) |
| Kubernetes policy or reference manifest | [kubernetes](kubernetes) |
| How a change runs in CI | [.github/workflows](.github/workflows) |

A **module** is reusable infrastructure. A Terragrunt **unit** instantiates it in one environment, with its own state. The environment's **`env.hcl`** supplies values; **`_envcommon`** maps those values and dependencies into modules. Keep secrets out of all of these files.

## Where to go next

- [Set up AWS dev](docs/dev-quickstart.md) for a sandbox.
- [Operate the platform](docs/operations.md) for private runners, promotion, and rollback.
- [Platform catalog](tools.md) to decide which add-ons are appropriate.
