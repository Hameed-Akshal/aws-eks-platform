# Tools & Add-ons

See [update checker coverage](#update-checker-coverage) for the tools, GitHub Actions and maintenance branches in the weekly report.

Every tool/add-on used in this platform, grouped by area. "Toggle" = the `env.hcl`
variable that enables it (optional add-ons default off).

---

## IaC & delivery

### OpenTofu
Open-source Terraform fork that executes the HCL in `terraform/modules/`. Plans and applies
all AWS + Kubernetes resources. Chosen over Terraform for its open licence and native support
in the Terragrunt GitHub Action.

### Terragrunt
Thin wrapper around OpenTofu that keeps the config DRY. It generates the S3 backend and AWS
provider, manages one state file per unit, and wires inter-module ordering with `dependency`
blocks (`run-all`). All environments (dev/stage/prod) reuse the same modules.

### GitHub Actions
CI/CD engine. Authenticates to AWS via OIDC (no static keys), runs `terragrunt plan` on PRs
and gated `apply` on merge, builds/signs images, and deploys the app. Environment protection
rules enforce manual approval for stage/prod.

### ArgoCD
GitOps continuous delivery controller. Watches Git and reconciles Kubernetes manifests/Helm
charts into the cluster. Exposed through ingress-nginx; Helm is the live application owner.

### Cosign (Sigstore)
Signs container images keylessly during CI using the GitHub OIDC identity (Fulcio + Rekor).
No long-lived keys. Combined with the Kyverno `verifyImages` policy to ensure only
CI-built, signed images run in the cluster.

---

## AWS platform

### Amazon VPC
The network foundation: two private + two public subnets across two AZs, with internet and
NAT gateways. NAT is single (cost) or one-per-AZ (HA) via `single_nat_gateway`. Subnets carry
the Kubernetes/Karpenter discovery tags.

VPC flow logs are enabled to a KMS-encrypted CloudWatch log group with 365-day retention.
The default VPC security group is explicitly deny-all; platform resources use dedicated groups.
Public subnet public-IP assignment is intentional for the NLB/NAT edge only; private subnets are
used for EKS nodes, workloads, and MSK brokers.

Loki and Tempo S3 storage uses customer-managed KMS keys and S3 bucket keys. Velero remains
SSE-S3 by default until an environment-specific backup KMS key is configured.
Stage and production enable S3 access logging to a protected access-log bucket. Cross-region
replication and event notifications are intentionally deferred until an approved DR/consumer
design exists; the time-bounded Checkov deferrals are documented in `.checkov-exceptions.md`.
MSK SCRAM rotation is similarly deferred until a tested rotation Lambda/service is approved.
MSK observability includes under-replicated partition and offline partition alerts plus a Grafana
dashboard. Consumer-lag and topic-specific thresholds remain pending application topic/group definitions.

### Amazon EKS
Managed Kubernetes control plane (v1.35). Private-only API endpoint, control-plane audit
logging, OIDC provider for IRSA, and EKS Pod Identity for workload IAM. Cluster-facing CI
jobs require VPC-connected self-hosted runners.

GuardDuty, Security Hub, and AWS Config are account-level controls. The optional
`12-security-services` module is disabled by default to avoid conflicts with centrally managed
security services. For this repository, the configured owner is `admin`.

### EKS Managed Node Group
The baseline worker pool (ON_DEMAND, min size ≥ 1) that always runs system/critical pods.
Karpenter or Cluster Autoscaler then scales additional capacity on top of it.

### Amazon ECR
Private container registry for the green/red/yellow images. Repositories are IMMUTABLE with
scan-on-push, AES256 encryption, and a lifecycle policy that prunes old/untagged images.

### Amazon MSK
Optional private Apache Kafka cluster deployed into the environment's private subnets. The
module uses TLS client encryption with SASL/SCRAM authentication, KMS encryption at rest,
CloudWatch broker logs, and Prometheus broker exporters. Enable it with `enable_msk` in the
environment configuration. SCRAM credentials must be supplied through
`MSK_SCRAM_USERNAME` and `MSK_SCRAM_PASSWORD`; they must never be committed to HCL, tfvars,
or client configuration files.

Velero, Loki, and Tempo storage is S3-backed. Stage and production enable bucket versioning
and disable forced deletion of non-empty buckets; validate restore procedures before changing
retention or destroy behavior.

Grafana and Prometheus are not publicly exposed by default. Enable monitoring ingress only after
an approved SSO or network-source restriction is configured.

### Core EKS add-ons
`vpc-cni` (pod networking), `coredns` (cluster DNS), `kube-proxy` (service routing),
`aws-ebs-csi-driver` (block storage), `eks-pod-identity-agent` (workload IAM), and
`amazon-cloudwatch-observability` (metrics/logs to CloudWatch). Managed as EKS add-ons.

---

## Autoscaling

### Karpenter
Just-in-time node autoscaler that provisions right-sized EC2 instances directly from pending
pods (no node groups/ASGs). Uses an EC2NodeClass (AL2023) + NodePool, discovers subnets/SGs by
tag, and consolidates underutilized nodes. Default `autoscaler` choice.

### Cluster Autoscaler
Alternative node autoscaler that scales the managed node group's ASG up/down based on pending
pods. Selected by setting `autoscaler = "cluster-autoscaler"`. Exactly one autoscaler runs per
environment.

### metrics-server
Aggregates CPU/memory usage from kubelets and serves the Kubernetes Metrics API. Required by
HPAs and the Cluster Autoscaler. Installed as part of the platform.

### KEDA
Event-driven autoscaler. Scales workloads (including to/from zero) based on external signals
like SQS depth, Kafka lag, cron, or Prometheus queries — complementing node-level autoscaling.
**Toggle:** `enable_keda`.

### Vertical Pod Autoscaler (VPA)
Recommends (and optionally applies) right-sized CPU/memory requests/limits for workloads,
reducing over/under-provisioning. **Toggle:** `enable_vpa`.

---

## Ingress, DNS & certificates

### ingress-nginx
The L7 ingress controller, fronted by an AWS NLB with TLS terminated via an ACM certificate.
Routes HTTP(S) to the color app, ArgoCD, and (optionally) Grafana/Prometheus.

### AWS Load Balancer Controller
Manages AWS ALBs/NLBs from Kubernetes Ingress/Service objects. Wired to the provisioned VPC
(`vpc_id`). Optional — the default ingress path uses ingress-nginx. **Toggle:**
`enable_aws_load_balancer_controller`.

### ExternalDNS
Automatically creates/updates Route53 DNS records from Ingress/Service hosts. Its IAM is
scoped to the hosted-zone ARN resolved at apply time. **Toggle:** `enable_external_dns`
(+ `external_dns_zone_name`).

### cert-manager
Automates issuance and renewal of TLS certificates (e.g. Let's Encrypt/ACME) as Kubernetes
Secrets, for use by ingresses. **Toggle:** `enable_cert_manager`.

---

## Observability

### kube-prometheus-stack
Bundles Prometheus (metrics + alert rules), Grafana (dashboards), and Alertmanager
(notification routing), plus node-exporter and kube-state-metrics. Ships a rich set of default
Kubernetes dashboards. **Toggle:** `enable_kube_prometheus_stack`.

### Grafana
Visualization layer (part of kube-prometheus-stack). Pre-wired with Prometheus, and with Loki
+ Tempo data sources and custom log/trace dashboards when the observability stack is enabled.
Optionally exposed via ingress.

### Alertmanager
Routes and de-duplicates Prometheus alerts to receivers. Configured here with Slack and/or
PagerDuty routes (secrets injected via env vars). **Toggle:** `enable_alertmanager_routing`.

### Prometheus alert rules (baseline)
A curated set of `PrometheusRule`s covering node CPU/memory saturation, pod crash-looping,
PVC near-full (warning/critical), node NotReady, and cert-manager certificate expiry. Gives
Alertmanager something meaningful to route. **Toggle:** `enable_custom_alert_rules`.

### Grafana admin & SSO
The Grafana admin password is injected from an env var (`GRAFANA_ADMIN_PASSWORD`) into the
chart-managed Secret — never committed. Optional OIDC/OAuth single sign-on
(`generic_oauth`) is configured from env/IdP values. **Toggle:** `enable_grafana_sso`.

### Keycloak

The [local Kind lab](labs/keycloak/README.md) uses a disposable Keycloak realm
to test Grafana sign-in, Viewer and Editor permissions, and denied sessions.
The [monitoring access guide](docs/monitoring-access.md) covers the proposed
private access design for shared environments.

### Grafana Loki
Horizontally-scalable log aggregation, S3-backed (bucket + IAM + Pod Identity provisioned by
Terraform). Queried from Grafana for log exploration. Its ruler can evaluate LogQL alert rules
(e.g. error-rate, logging-stopped) and forward to Alertmanager. **Toggles:** `enable_loki`,
`enable_loki_alerts`.

### Grafana Tempo
Distributed tracing backend, S3-backed, receiving OTLP spans. Lets you jump from logs/metrics
to traces in Grafana. **Toggle:** `enable_tempo`.

### OpenTelemetry Collector
Vendor-neutral telemetry pipeline that receives OTLP from applications and exports traces to
Tempo (extensible to metrics/logs). **Toggle:** `enable_otel_collector`.

---

## Security, policy & supply chain

### OPA Gatekeeper
Admission-control policy engine (Rego-based) that enforces organizational constraints (e.g.
required labels, disallowed configs) on Kubernetes resources. **Toggle:** `enable_gatekeeper`.

### Kyverno
Kubernetes-native policy engine (YAML, not Rego) for validate/mutate/generate rules and image
signature verification. Used here to enforce that color-app images are Cosign-signed.
**Toggle:** `enable_kyverno`.

### Falco
Runtime security / threat detection. Uses a modern eBPF probe to watch syscalls and flag
suspicious container behavior in real time; alerts surface via Falcosidekick. **Toggle:**
`enable_falco`.

### Trivy Operator
Continuously scans running workloads and images for vulnerabilities and misconfigurations,
publishing results as Kubernetes CRs. Complements ECR scan-on-push. **Toggle:**
`enable_trivy_operator`.

### External Secrets Operator
Syncs secrets from AWS Secrets Manager / SSM Parameter Store into Kubernetes Secrets using
workload IAM, so secrets never live in Git. **Toggle:** `enable_external_secrets`.

### EKS Pod Identity / IRSA
AWS-native mechanisms that grant pods scoped IAM permissions (no node-wide credentials). Used
by Karpenter, Cluster Autoscaler, Loki, Tempo, and other platform services.

---

## Delivery, cost & resilience

### Argo Rollouts
Progressive-delivery controller for canary and blue-green deployments with automated analysis
and rollback — a natural fit with ArgoCD for the color app. **Toggle:** `enable_argo_rollouts`.

### Velero
Backup and disaster recovery for cluster state and persistent volumes, stored in a dedicated
S3 bucket (created by Terraform). Enables scheduled backups and restores. **Toggle:**
`enable_velero`.

### OpenCost
Real-time Kubernetes cost monitoring and allocation (per namespace/workload), querying
Prometheus for usage. Helps attribute and optimize spend. **Toggle:** `enable_opencost`.

Live application image promotion is handled by the Helm workflows with Cosign/SBOM verification
and digest deployment. Argo CD image-updater is not part of the current repository setup.

---

## Security & resilience baselines (always on)

### EKS Secrets encryption (KMS)
Kubernetes Secrets are encrypted at rest in etcd using a dedicated, rotating KMS key
(envelope encryption) with a dedicated rotating KMS key. This protection is mandatory in the
EKS module and is not configurable off.

### VPC endpoints
S3 gateway + ECR/STS/CloudWatch-Logs/EC2 interface endpoints keep image pulls and API traffic
on the AWS backbone instead of the NAT gateway — lower cost and smaller attack surface.

### Pod Security Standards + NetworkPolicy
The app namespace is labeled `pod-security.kubernetes.io/enforce: restricted`, and ships a
default-deny NetworkPolicy plus an allow-rule for ingress-nginx — baseline workload isolation.

### HPA / PDB / topology spread
The color app auto-scales on CPU (HPA), keeps a minimum available replica during disruptions
(PodDisruptionBudget), and spreads replicas across zones/nodes (topologySpreadConstraints).

### Application SLO alerts
The platform alert rules include color-app availability and ingress 5xx-rate alerts in addition
to node, pod, PVC, and certificate alerts. The rules assume kube-state-metrics and ingress-nginx
metrics are scraped by kube-prometheus-stack. Alert annotations include a runbook URL that must
be replaced with the repository's operational runbook location.

### Kyverno baseline policies
A policy pack (`kubernetes/policies/`) covers no `:latest` tags, required resource limits,
required probes, run-as-non-root, and Cosign signature verification. Baseline policies are
scoped to `color-app` and applied in Enforce mode through the approval-gated `policy-deploy.yml`
workflow.

Trivy blocks fixable high and critical image vulnerabilities in CI. `.trivyignore` is an exception file,
not a blanket bypass; every entry requires an owner, ticket, reason, and expiration date.

tfsec and Checkov block Terraform security findings in CI. Their exception process is documented
in `.tfsec-exclusions.md` and `.checkov-exceptions.md`.

### S3 lifecycle
Loki/Tempo/Velero buckets get lifecycle rules (abort stale multipart uploads, expire
non-current versions); ECR repos prune old/untagged images.

### Kustomize

The [offline color-app lab](labs/color-app/README.md) uses kubectl to render
preview and resilient overlays from the raw Kubernetes manifests. Practice
patching replicas, checking Service selectors, spreading pods across hosts
and limiting voluntary disruptions without provisioning AWS resources.

## Grafana k6

The [color app runner](labs/k6/README.md) drives the same three paths at
a fixed aggregate rate. Run it locally or use a confirmed dev or stage
lab. CI runs against temporary loopback pages. k6 runs outside the cluster
and requires no Terraform toggle.

## Planned cloud-native tools

[Istio and Kiali](terraform/modules/16-istio-kiali/README.md) use `mesh_lab_mode`, `mesh_weights` and `mesh_kiali` in each environment. [Cilium and Hubble](terraform/modules/17-cilium-hubble/README.md) use `network_lab_mode` and `network_lab_ui` on disposable clusters. [Chaos Mesh](terraform/modules/18-chaos-mesh/README.md) uses `chaos_lab_mode` with `off`, `baseline` and `ready`. Starting a fault requires a separate manual command. Follow the
[roadmap](ROADMAP.md#cloud-native-learning-path) for sequence and exit criteria.

| Tool | What to practice | What to compare |
|---|---|---|
| Istio | Configure service identity, mTLS and weighted routes. | Request success and latency before and after enrollment. |
| Kiali | Inspect mesh traffic graphs and routing configuration. | Observed service edges against intended destinations. |
| Cilium | Evaluate eBPF networking and policy enforcement on EKS. | DNS, pod addressing and isolation against the VPC CNI baseline. |
| Hubble | Observe flow verdicts and dropped connections. | Network decisions against application failures. |
| Chaos Mesh | Run a time-limited fault against a selected lab replica. | Recovery time and alert behavior against a healthy run. |

## Logging tools

The [logging guide](docs/logging-backends.md) explains the environment selector and
both routes. ELK means Elasticsearch, Logstash and Kibana.

| Component | Job | When to use it |
|---|---|---|
| [Fluent Bit](https://docs.fluentbit.io/manual/concepts/data-pipeline/router) | Read, filter and route container logs. | Send to one or both destinations after checking existing collectors. |
| [Elastic Cloud on Kubernetes](https://www.elastic.co/docs/deploy-manage/deploy/cloud-on-k8s) | Manage Elastic resources through Kubernetes. | When operating the Elastic stack on EKS. |
| Elasticsearch | Store and search indexed fields. | When cross-service field searches justify indexing costs. |
| Logstash | Parse and transform complex records. | When simple collector filters are insufficient. |
| Kibana | Explore indexed events and build dashboards. | When the team needs Elastic search and analysis workflows. |
| [Index lifecycle management](https://www.elastic.co/docs/manage-data/lifecycle/index-lifecycle-management) | Rotate and retire Elasticsearch indices. | Set retention according to the data policy and measured volume. |

Elastic APM and an MSK ingestion buffer remain separate future options.
Neither is a prerequisite for comparing application logs.

## Update checker coverage

The [first full report](https://github.com/Hameed-Akshal/aws-eks-platform/actions/runs/50633476927)
checked **88 entries** across 73 tools, charts, images, modules and providers
plus 15 GitHub Actions. It found 38 newer upstream versions, 24 matching
pins and 26 entries requiring review. All lookups succeeded. These counts
describe that run. Check the latest **Platform update report** for current versions.

### Tools and technologies by maintenance branch

Use the branch in the last column for a fix. A tool can appear in more than
one role. For example, the Velero chart and the CLI used by CI have separate
versions and owners.

| Area | Components checked | Maintenance branch |
|---|---|---|
| Application image | NGINX Unprivileged | `updates/apps` |
| IaC tooling | Terraform, OpenTofu, Terragrunt | `updates/terraform/shared` |
| Terraform providers | AWS, TLS, Helm, Kubernetes, gavinbunney/kubectl | `updates/terraform/shared` |
| Kubernetes version | Amazon EKS Kubernetes minor version | `updates/terraform/02-eks` |
| Core EKS add-ons | AWS VPC CNI, CoreDNS, kube-proxy, EBS CSI Driver, EKS Pod Identity Agent | `updates/terraform/05-addons` |
| Add-on module | AWS EKS Blueprints Addons | `updates/terraform/05-addons` |
| Ingress and certificates | AWS Load Balancer Controller, ExternalDNS, cert-manager | `updates/terraform/05-addons` |
| Policy and secrets | OPA Gatekeeper, External Secrets Operator | `updates/terraform/05-addons` |
| Monitoring | kube-prometheus-stack, Prometheus, Alertmanager, Grafana | `updates/terraform/05-addons` |
| Delivery, scaling and backup | Argo Rollouts, Vertical Pod Autoscaler, Velero chart | `updates/terraform/05-addons` |
| Platform services | Argo CD, ingress-nginx, Metrics Server, KEDA | `updates/terraform/06-platform` |
| Security and cost | Kyverno, Falco, Trivy Operator, OpenCost | `updates/terraform/06-platform` |
| Node autoscaling | Karpenter, Cluster Autoscaler, Terraform AWS EKS module | `updates/terraform/07-autoscaler` |
| Telemetry | Grafana Loki, Grafana Tempo, OpenTelemetry Collector | `updates/terraform/10-observability` |
| Streaming | Apache Kafka version configured for Amazon MSK | `updates/terraform/11-msk` |
| Elastic observability | ECK Operator, Elastic Stack (Elasticsearch, Kibana and Logstash), Elasticsearch Exporter | `updates/terraform/14-elastic-stack` |
| Log forwarding | Fluent Bit | `updates/terraform/15-log-forwarding` |
| Service mesh | Istio, Kiali Server | `updates/terraform/16-istio-kiali` |
| Networking clients | Cilium CLI, Hubble CLI | `updates/terraform/17-cilium-hubble` |
| Kubernetes manifests | Kustomize | `updates/kubernetes` |
| Load testing | Grafana k6 | `updates/labs/k6` |
| Policy testing | Conftest, Open Policy Agent | `updates/policy` |
| Runner utilities | AWS CLI, jq | `updates/runner` |
| Shared utilities | Python, curl | `updates/tools` |
| CI deployment tools | Helm CLI, kubectl, Velero CLI | `updates/ci` |
| CI validation | actionlint, kubeconform, TFLint, Checkov, tfsec | `updates/ci` |
| CI security and cost | Cosign, Gitleaks, Trivy, Infracost | `updates/ci` |
| Container builds | Docker, Buildx | `updates/ci` |

The Elastic Stack uses one shared version for Elasticsearch, Kibana and
Logstash. The first report included both networking CLIs. The Cilium Helm
chart becomes a separate check when module 17 is present in the scanned
revision. Hubble Relay and UI ship with that chart. The checker also tracks
the Chaos Mesh chart from module 18 under `updates/terraform/18-chaos-mesh`.
Neither chart was in the original 88-entry report.

### GitHub Actions inventory

All 15 action dependencies below use `updates/ci`. The checker reads the
release comment alongside each commit SHA. Keep both in sync with the
action lockfile when upgrading.

| Area | Actions |
|---|---|
| Repository and dependency review | `actions/checkout`, `actions/dependency-review-action` |
| Security scanning | `aquasecurity/tfsec-action`, `aquasecurity/trivy-action`, `gitleaks/gitleaks-action` |
| AWS authentication | `aws-actions/amazon-ecr-login`, `aws-actions/configure-aws-credentials` |
| Kubernetes tooling | `azure/setup-helm`, `azure/setup-kubectl` |
| Container builds | `docker/build-push-action`, `docker/setup-buildx-action` |
| Infrastructure, cost and signing | `gruntwork-io/terragrunt-action`, `infracost/actions/setup`, `sigstore/cosign-installer`, `terraform-linters/setup-tflint` |

### What needs manual verification

- Compare EKS and MSK candidates with AWS support in the target region.
  Check installed add-ons, node AMIs and kernel versions separately.
- Inspect versions inherited from managed services or provider constraints.
  The checker reads repository files and upstream metadata without querying a cluster.
- Verify image variants and digests, including rebuilds under the same tag.
  Test compatibility and rollback before applying an upgrade.

See the [weekly report guide](docs/maintenance-branches.md#weekly-update-report)
for the schedule, result labels and how to choose a PR scope.
