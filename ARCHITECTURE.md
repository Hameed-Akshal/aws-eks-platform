# Repository Architecture

This document explains the repository shape, dependency flow, and live-resource ownership.
Operational commands belong in `CONTRIBUTING.md`; tool descriptions belong in `tools.md`; current
work belongs in `nextsteps.md`.

## Repository Shape

```mermaid
flowchart TB
  repo[terraform-eks-main] --> infra[terraform/]
  repo --> app[apps/]
  repo --> helm[helm/app]
  repo --> k8s[kubernetes/]
  repo --> workflows[.github/workflows/]
  repo --> docs[Documentation]
  infra --> modules[Reusable modules]
  infra --> live[Terragrunt environments]
  modules --> aws[AWS and EKS]
  modules --> cluster[Helm/Kubernetes]
  live --> envs[dev / stage / prod]
  app --> ecr[ECR images]
  helm --> workloads[Live color-app]
  k8s --> policies[Validation and Kyverno policies]
```

## Infrastructure Flow

```mermaid
flowchart LR
  values[env.hcl] --> wiring[_envcommon wiring]
  wiring --> vpc[01 VPC]
  vpc --> eks[02 EKS]
  eks --> access[04 EKS access]
  eks --> nodes[03 node group]
  nodes --> addons[05 add-ons]
  addons --> platform[06 platform]
  platform --> autoscaler[07 autoscaler]
  addons --> observability[10 observability]
  vpc --> msk[11 optional MSK]
  ecr[08 ECR]:::independent
  security[12 account security]:::account
  classDef independent fill:#eef,stroke:#668;
  classDef account fill:#fee,stroke:#a66;
```

See `README.md` for the complete module catalog and `tools.md` for add-on responsibilities.

## Application Delivery

```mermaid
sequenceDiagram
  participant Dev as Developer
  participant PR as Pull Request
  participant Build as Docker workflow
  participant ECR as ECR
  participant Verify as Cosign/SBOM verification
  participant Helm as Helm workflow
  participant EKS as EKS
  Dev->>PR: Change app/chart
  PR->>Build: Build, test, scan
  Build->>ECR: Push Git SHA image
  Build->>ECR: Sign and attest SPDX SBOM
  Helm->>ECR: Resolve tag to digest
  Helm->>Verify: Verify signature and attestation
  Verify-->>Helm: Approved digest
  Helm->>EKS: Deploy repository@sha256:digest
  EKS-->>Helm: Rollout health
```

Helm is the only supported live `color-app` owner. Raw Kubernetes manifests are reference and
validation files only. See `CONTRIBUTING.md` for deployment commands.

## Environment Promotion

```mermaid
flowchart LR
  pr[Pull request] --> checks[Checks, plans, policy]
  checks --> merge[Merge main]
  merge --> dev[Dev]
  dev --> stage{Stage approval}
  stage --> stageapply[Stage]
  stageapply --> prod{Production approval}
  prod --> prodapply[Production]
```

| Environment | EKS API | Runner |
|---|---|---|
| Dev | Public, CIDR-restricted test endpoint | GitHub-hosted `ubuntu-latest` |
| Stage | Private-only | `self-hosted`, `linux`, `eks-private` |
| Prod | Private-only | `self-hosted`, `linux`, `eks-private` |

Dev requires runtime `EKS_PUBLIC_ACCESS_CIDRS_DEV`; `203.0.113.0/26` is documentation-only and
must be replaced with a routable approved CIDR.

## Runtime Verification

```mermaid
flowchart TB
  runner[Runner] --> plan[Terragrunt plan]
  runner --> policy[Plan policy]
  runner --> runtime[Runtime verification]
  runtime --> kyverno[Kyverno]
  runtime --> helmcheck[Helm and rollout]
  runtime --> mskcheck[Optional MSK]
  runtime --> velero[Optional Velero]
  runtime --> security[Account security services]
```

See `CONTRIBUTING.md` for the workflow reference and `nextsteps.md` for runtime blockers.

## Security Ownership

Security controls are enforced through Terraform preconditions, CI scanners, Cosign/Kyverno,
private environment boundaries, and documented exceptions. See `AGENTS.md`, `tools.md`, and
`.checkov-exceptions.md` for the authoritative rules and exceptions.

## Change Flow

1. Define the owner and desired state.
2. Decide whether the component is environment-specific or account-level.
3. Add a reusable module only when needed.
4. Wire it through `_envcommon` and environment units.
5. Add plan, policy, verification, and rollback paths.
6. Disable new account-level services until ownership and prerequisites are confirmed.

See `nextsteps.md` for the ticket-style execution board.

## Proposed experiment boundaries

In the [planned lab](ROADMAP.md#cloud-native-learning-path), k6 sends requests
to a dedicated test endpoint. Istio controls routing and mTLS. Kiali reads mesh
telemetry. Cilium enforces the selected network policy and Hubble observes flows.
Kiali and Hubble sit outside the application request path. Chaos Mesh introduces
a bounded fault only after the baseline is recorded.

Keep the existing Helm release and ingress independent. Test CNI changes in a
separate cluster because a namespace cannot isolate changes to node networking.
