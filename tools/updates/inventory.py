"""Read version pins from the repository. No deployed-state assumptions."""
from dataclasses import dataclass
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]


@dataclass(frozen=True)
class Tool:
    name: str
    source: str
    pins: tuple = ()
    note: str = "managed or inherited"

    @property
    def branch(self):
        return "updates/" + scope(self.name)


# Chart versions and application versions have independent release cycles.
CHARTS = {
    "metrics_server": ("metrics-server", "kubernetes-sigs.github.io/metrics-server"),
    "ingress_nginx": ("ingress-nginx", "kubernetes.github.io/ingress-nginx"),
    "argocd": ("argo-cd", "argoproj.github.io/argo-helm"),
    "keda": ("keda", "kedacore.github.io/charts"),
    "kyverno": ("kyverno", "kyverno.github.io/kyverno"),
    "falco": ("falco", "falcosecurity.github.io/charts"),
    "trivy_operator": ("trivy-operator", "aquasecurity.github.io/helm-charts"),
    "opencost": ("opencost", "opencost.github.io/opencost-helm-chart"),
    "cluster_autoscaler": ("cluster-autoscaler", "kubernetes.github.io/autoscaler"),
    "loki": ("loki", "grafana.github.io/helm-charts"),
    "tempo": ("tempo", "grafana.github.io/helm-charts"),
    "otel_collector": ("opentelemetry-collector", "open-telemetry.github.io/opentelemetry-helm-charts"),
}

# Track upstream releases separately where no exact version is stored here.
MANAGED = {
    "vpc-cni": "aws/amazon-vpc-cni-k8s", "coredns": "coredns/coredns",
    "ebs-csi": "kubernetes-sigs/aws-ebs-csi-driver", "kube-proxy": "kubernetes/kubernetes",
    "kustomize": "kubernetes-sigs/kustomize",
    "jq": "jqlang/jq", "opa": "open-policy-agent/opa",
    "grafana": "grafana/grafana", "prometheus": "prometheus/prometheus", "alertmanager": "prometheus/alertmanager",
    "cosign": "sigstore/cosign", "tflint": "terraform-linters/tflint", "tfsec": "aquasecurity/tfsec",
    "gitleaks": "gitleaks/gitleaks", "trivy": "aquasecurity/trivy", "infracost": "infracost/infracost",
    "docker": "moby/moby", "buildx": "docker/buildx", "aws-cli": "aws/aws-cli",
    "hubble-cli": "cilium/hubble", "cilium-cli": "cilium/cilium-cli",
}


def inventory():
    files = {p: p.read_text() for pattern in (
        ".github/workflows/*.yml", ".github/workflows/*.yaml", "terraform/live/*/env.hcl",
        "terraform/modules/*/*.tf", "terraform/modules/*/.terraform.lock.hcl",
        "terraform/modules/*/chart/**/*.yaml", "apps/*/Dockerfile",
    ) for p in ROOT.glob(pattern)}
    workflows = "\n".join(v for p, v in files.items() if "workflows" in p.parts)
    infra = "\n".join(v for p, v in files.items() if p.suffix in (".tf", ".hcl"))
    all_text = "\n".join(files.values())
    tools = {}

    def add(name, source, pins=(), note="managed or inherited"):
        name = name.lower().replace("_", "-").replace("/", "-")
        if name in tools or not re.fullmatch(r"[a-z0-9][a-z0-9-]*", name):
            raise ValueError(f"Duplicate or invalid tool id {name}")
        tools[name] = Tool(name, source, tuple(sorted(set(pins))), note)

    def pinned(name, source, pattern, text=workflows):
        pins = re.findall(pattern, text, re.M)
        if not pins:
            raise ValueError(f"Missing expected pin for {name}. Update the inventory.")
        add(name, source, pins)

    def variable(key):
        return re.findall(rf'(?:\b{key}_version\s*=|variable "{key}_version"\s*\{{[^}}]*?default\s*=)\s*"([\d.]+)"', infra)

    for key, (chart, repo) in CHARTS.items():
        versions = variable(key)
        if not versions:
            raise ValueError(f"Missing chart pin for {key}")
        add(key, f"helm:{repo}:{chart}", versions)
    for key, repo in (("eks", "kubernetes/kubernetes"), ("msk_kafka", "apache/kafka"),
                      ("karpenter", "aws/karpenter-provider-aws")):
        add(key, repo, variable(key))
    for chart, repo in (("chaos-mesh", "charts.chaos-mesh.org"), ("cilium", "helm.cilium.io"), ("kiali-server", "kiali.org/helm-charts"),
                        ("eck-operator", "helm.elastic.co")):
        if chart == "cilium" and not (ROOT / "terraform/modules/17-cilium-hubble/main.tf").exists():
            continue
        pinned(chart, f"helm:{repo}:{chart}", rf'chart\s*=\s*"{chart}"\s+version\s*=\s*"([\d.]+)"', infra)
    pinned("istio", "istio/istio", r'istio_version\s*=\s*"([\d.]+)"', infra)
    pinned("elastic-stack", "elastic/elasticsearch", r'appVersion: "([\d.]+)"',
           (ROOT / "terraform/modules/14-elastic-stack/chart/Chart.yaml").read_text())
    for name, repo, pattern in [
        ("opentofu", "opentofu/opentofu", r'TOFU_VERSION: "([\d.]+)"'),
        ("terragrunt", "gruntwork-io/terragrunt", r'TG_VERSION: "([\d.]+)"'),
        ("terraform", "hashicorp/terraform", r'hashicorp/terraform:([\d.]+)'),
        ("helm", "helm/helm", r'setup-helm@[^\n]+\s+with:\s+version: v([\d.]+)'),
        ("kubectl", "kubernetes/kubernetes", r'setup-kubectl@[^\n]+\s+with:\s+version: v([\d.]+)'),
        ("conftest", "open-policy-agent/conftest", r'(?:CONFTEST_VERSION: |version=)"([\d.]+)"'),
        ("velero-cli", "vmware-tanzu/velero", r'version="v([\d.]+)"'),
        ("checkov", "pypi:checkov", r'checkov==([\d.]+)'),
    ]:
        pinned(name, repo, pattern)
    for repo in ("grafana/k6", "rhysd/actionlint", "yannh/kubeconform"):
        pinned(repo.split("/")[1], repo, re.escape(repo) + r"/releases/download/v([\d.]+)/")
    for name, repo, script in (
        ("kubescape", "kubescape/kubescape", "scan-manifests.sh"),
        ("kube-bench", "aquasecurity/kube-bench", "bench-kind.sh"),
    ):
        pinned(name, repo, r"^version=([\d.]+)$", (ROOT / "labs/security" / script).read_text())
    actions = {}
    for ref in re.findall(r'^\s*(?:- )?uses:\s*([^\n]+)', workflows, re.M):
        if ref.startswith("./"):
            continue
        match = re.fullmatch(r'([\w.-]+/[\w.-]+)(?:/[^@]+)?@[a-f0-9]{40}\s+#\s*v?([\d.]+)\s*', ref)
        if not match:
            raise ValueError("Action needs a SHA and release annotation: " + ref)
        repo, version = match.groups()
        actions.setdefault(repo, []).append(version)
    for repo, pins in actions.items():
        add("action-" + repo, repo, pins)
    for provider in set(re.findall(r'source\s*=\s*"([\w-]+/[\w-]+)"', infra)):
        pins = re.findall(rf'provider "registry.terraform.io/{provider}"\s*\{{\s*version\s*=\s*"([\d.]+)"', infra)
        add("provider-" + provider, "tf:" + provider, pins, "constraint only")
    for repo, sha in set(re.findall(r'git::https://github.com/([^"]+?)\.git[^"]*?ref=([a-f0-9]{40})', infra)):
        add(repo.split("/")[1], repo, [sha])
    for image, source in {
        "nginx-unprivileged": "nginx/nginx", "curl": "curl/curl", "fluent-bit": "fluent/fluent-bit",
        "elasticsearch-exporter": "prometheus-community/elasticsearch_exporter", "python": "python/cpython",
    }.items():
        pinned(image, source, rf'/{image}:v?([\d.]+)[^@\s]*@sha256:', all_text)
    for name, source in MANAGED.items():
        add(name, source)
    # Chart defaults from main.tf at the exact git ref in module 05.
    # Refuse to reuse stale defaults after a module upgrade.
    if tools["terraform-aws-eks-blueprints-addons"].pins != ("47c4a913f5a45dc9d43ae537891398814064c9db",):
        raise ValueError("Refresh inherited chart defaults for the new EKS Blueprints ref")
    for chart, host, pin in [
        ("vpa", "charts.fairwinds.com/stable", "1.7.5"),
        ("argo-rollouts", "argoproj.github.io/argo-helm", "2.34.3"),
        ("aws-load-balancer-controller", "aws.github.io/eks-charts", "1.7.1"),
        ("cert-manager", "charts.jetstack.io", "v1.14.3"),
        ("external-dns", "kubernetes-sigs.github.io/external-dns", "1.14.3"),
        ("external-secrets", "charts.external-secrets.io", "0.9.13"),
        ("gatekeeper", "open-policy-agent.github.io/gatekeeper/charts", "3.15.0"),
        ("kube-prometheus-stack", "prometheus-community.github.io/helm-charts", "48.2.3"),
        ("velero", "vmware-tanzu.github.io/helm-charts", "3.2.0"),
    ]:
        add(chart, f"helm:{host}:{chart}", [pin])
    add("pod-identity-agent", "aws/eks-pod-identity-agent", note="EKS managed")
    known_charts = {tool.source.split(":")[-1] for tool in tools.values() if tool.source.startswith("helm:")}
    known_charts.update({"karpenter", "istiod", "base"})
    missing = set(re.findall(r'^\s*chart\s*=\s*"([a-z0-9-]+)"', infra, re.M)) - known_charts
    if missing:
        raise ValueError(f"Register new Helm charts and their maintenance areas: {sorted(missing)}")
    return tools


# Match the change owner, including CLI versions distinct from chart versions.
OWNERS = {
    "terraform/02-eks": "eks",
    "terraform/05-addons": "vpc-cni coredns ebs-csi kube-proxy external-secrets cert-manager gatekeeper argo-rollouts external-dns aws-load-balancer-controller grafana prometheus alertmanager kube-prometheus-stack vpa pod-identity-agent velero terraform-aws-eks-blueprints-addons",
    "terraform/06-platform": "metrics-server ingress-nginx argocd keda kyverno falco trivy-operator opencost",
    "terraform/07-autoscaler": "cluster-autoscaler karpenter terraform-aws-eks",
    "terraform/10-observability": "loki tempo otel-collector",
    "terraform/11-msk": "msk-kafka",
    "terraform/14-elastic-stack": "eck-operator elastic-stack elasticsearch-exporter",
    "terraform/15-log-forwarding": "fluent-bit",
    "terraform/16-istio-kiali": "istio kiali-server",
    "terraform/17-cilium-hubble": "cilium hubble-cli cilium-cli",
    "terraform/18-chaos-mesh": "chaos-mesh",
    "terraform/shared": "terraform opentofu terragrunt",
    "apps": "nginx-unprivileged",
    "labs/k6": "k6",
    "policy": "conftest opa",
    "tools": "python curl",
    "runner": "aws-cli jq",
    "kubernetes": "kustomize",
    "ci": "helm kubectl velero-cli checkov actionlint kubeconform cosign tflint tfsec gitleaks trivy infracost docker buildx kubescape kube-bench",
}


def scope(name):
    if name.startswith("action-"):
        return "ci"
    if name.startswith("provider-"):
        return "terraform/shared"
    owners = [area for area, names in OWNERS.items() if name in names.split()]
    if len(owners) != 1:
        raise ValueError(f"Assign one owner to {name}")
    return owners[0]
