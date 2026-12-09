# AWS EKS Platform

A reference platform for building Amazon EKS with OpenTofu and Terragrunt and shipping signed container images with GitHub Actions.

| Start here | What you get |
| --- | --- |
| [Try the app locally](#try-the-app-locally) | Run the green demo with Docker. No AWS account or credentials. |
| [Set up AWS dev](docs/dev-quickstart.md) | Configure a sandbox account, plan the platform, verify it, and clean up. |
| [Understand the architecture](ARCHITECTURE.md) | See how infrastructure, image delivery, and private environments fit together. |

## How it fits together

```mermaid
flowchart LR
  Config["Terragrunt environment config"] --> Infra["OpenTofu modules"]
  Infra --> EKS["Amazon EKS"]
  Code["App source"] --> CI["GitHub Actions: build, scan, sign"]
  CI --> ECR["Amazon ECR: immutable images"]
  ECR --> App["Helm release on EKS"]
  EKS --> App
```

The repo includes reusable modules, three environment configurations, and a color demo app. The EKS design includes explicit access entries, encrypted state and secrets, and digest-based image deployment. Observability, backups, and Kafka are documented separately in the [platform catalog](tools.md).

## Try the app locally

From the root of a fresh checkout, with Docker running:

```bash
docker build -t eks-color-demo:local apps/green
docker run --rm -p 127.0.0.1:8080:8080 eks-color-demo:local
```

Open [localhost:8080/green/index.html](http://localhost:8080/green/index.html). You should see the green demo page. Press **Ctrl+C** to stop and remove the container. This tests the app image, not EKS, and creates no AWS resources.

## Operate or contribute

- [Onboarding](ONBOARDING.md): find the right file and make a first contribution.
- [Operator guide](docs/operations.md): private runners, CI recovery, promotion, and troubleshooting.
- [Contributing](CONTRIBUTING.md): development checks, secrets, and review checklist.
- [Platform status and roadmap](docs/platform-status.md): what is in use, what is verified, and what to do next.

**Current status:** Treat this as production-oriented reference code. The [platform status](docs/platform-status.md) lists what still needs testing. Do not enable production delivery until CI, isolated runner access, a dev deployment, and rollback have been verified.
