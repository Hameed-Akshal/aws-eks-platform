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
  merge --> gate{AWS_DEPLOYMENT_ENABLED}
  gate -->|false or unset| skip[Skip cloud jobs]
  gate -->|true| dev[Dev]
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

## Grafana k6 test paths

The [LAB-001 runner](labs/k6/README.md) selects one target per run. The local
server reads the same HTML files as the Docker builds. Only an explicit lab
run traverses ingress and the Kubernetes Services. Both paths check the
expected color title and HTTP status. Results stay on the generator.

```mermaid
flowchart LR
  Runner[Python runner] --> K[k6 fixed arrival rate]
  K -->|Local or CI| Loop[Loopback HTML fixture]
  K -->|Confirmed dev or stage host| Ingress[HTTPS lab ingress]
  Ingress --> Services[Color Services]
  Services --> Pods[nginx pods]
  K --> Report[Per-color table and optional JSON]
```

## Isolated mesh lab

[Module 16](terraform/modules/16-istio-kiali/README.md) copies the tracked pages
into a separate namespace. The existing ingress keeps its three routes.

```mermaid
flowchart LR
  K[k6 on loopback] -->|port-forward| C[mesh-client]
  C -->|direct color paths| D[Matching color service]
  C -->|/split| V[Client Envoy routes by VirtualService]
  V -->|70%| G[Green]
  V -->|20%| R[Red]
  V -->|10%| Y[Yellow]
  P[Prometheus] -->|scrapes| E[Envoy metrics]
  UI[Kiali] -->|queries| P
```

In baseline mode the client proxies directly and /split returns green.
In mesh mode the client sidecar owns the weights. Destination rules use
mutual TLS and backends allow only the client service account. The tunnel
terminates at the client. Kiali stays private and outside the request path.

## Disposable EKS networking lab

[Module 17](terraform/modules/17-cilium-hubble/README.md) runs outside the
live environment graph. AWS VPC CNI allocates pod IPs. Cilium attaches
eBPF policy enforcement during pod creation. kube-proxy handles Services.

```mermaid
flowchart LR
  A[Allowed pod] --> S[Server Service]
  D[Denied pod] --> S
  S --> P[Cilium ingress policy]
  P -->|Allowed identity| B[nginx on TCP 8080]
  P -->|Denied identity| X[Drop]
  P -. verdicts .-> H[Hubble agents]
  H -. mTLS .-> R[Relay]
  R -.-> V[Local CLI or optional UI]
```

Use cilium mode for policy enforcement and hubble mode to correlate the
two HTTP outcomes with flow records. The lab excludes mesh sidecars to
keep the results independent from Istio authorization.

## Disposable recovery lab

[Module 18](terraform/modules/18-chaos-mesh/README.md) runs independently
of the mesh and networking labs. The operator starts one experiment after
the client and both target replicas pass their baseline checks.

```mermaid
flowchart LR
  K[k6 on loopback] --> C[Client proxy]
  C --> S[Private target Service]
  S --> A[Target replica A]
  S --> B[Target replica B]
  O[Named operator] --> G[Admission policy]
  G --> M[Chaos Mesh controller]
  M -. one selected replica for 10 seconds .-> A
  R[Readiness observer] --> T[UTC timeline and k6 reports]
```

The selected replica varies. The client stays outside the fault selector.
No fault object is created by Terraform or CI. Installation requires a
disposable cluster because the upstream chart includes a privileged daemon.

Keep the existing Helm release and ingress independent. Test CNI changes in a
separate cluster because a namespace cannot isolate changes to node networking.

## Application logging

### What is configured today

[Module 10](terraform/modules/10-observability/main.tf) defines Loki with S3
storage and optional dashboards. The [OpenTelemetry configuration](terraform/modules/10-observability/values/otel-collector.yaml.tftpl)
exports **traces** to Tempo. It does not define a pod-log pipeline to Loki.
[Module 05](terraform/modules/05-addons/main.tf) also declares the Amazon
CloudWatch Observability add-on. Verify actual collection and permissions in
each cluster before rollout. [Module 14](terraform/modules/14-elastic-stack/README.md)
manages ECK resources. [Module 15](terraform/modules/15-log-forwarding/README.md)
depends on modules 10 and 14. The diagrams show the configured design, not live state.

### Loki architecture

Use this route when the team usually begins with a service and time window.
Fluent Bit reads color-app container logs on Linux nodes. Grafana queries Loki and
Loki reads its stored data from S3.

```mermaid
flowchart LR
  Pods[Pod logs] --> F[Fluent Bit]
  F -->|Redacted events| L[Loki]
  L -->|Store log data| S[(Amazon S3)]
  G[Grafana Explore] -->|LogQL query| L
```

### Elastic architecture

Use this route when searching mapped fields across services is the priority.
Elastic Cloud on Kubernetes (ECK) manages Elasticsearch and Kibana.
Logstash is an optional processing step. Choose one ingestion path per event.
The dashed lines show operator management, separate from log delivery.

```mermaid
flowchart LR
  P[Color app logs] --> F[Fluent Bit]
  F -->|Simple JSON| E[Elasticsearch]
  F -->|Needs processing| LS[Logstash]
  LS --> E
  E --> V[(Persistent volumes)]
  E -->|Optional snapshots| S[(Amazon S3)]
  K[Kibana Discover] -->|Search| E
  O[ECK operator] -.-> E
  O -.-> K
```

### Stage and production dual routing

In `both` mode, Fluent Bit filters once and routes to both outputs.
Each destination has a 400 MB queue limit. Test shared memory and disk limits
because a stalled output can still affect the other path.

```mermaid
flowchart LR
  A[Same test events] --> B[Fluent Bit]
  B --> C[Loki output]
  B --> D[Elastic output]
  C --> L[Loki]
  D --> E[Elasticsearch]
  G[Grafana] --> L
  K[Kibana] --> E
```

[Choose a backend and compare results](docs/logging-backends.md).
The selector controls application log routing and backend releases. Metrics and traces
retain their existing lifecycle.
