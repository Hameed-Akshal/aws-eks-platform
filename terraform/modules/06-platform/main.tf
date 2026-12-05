# metrics-server: required by HPA and by cluster-autoscaler.
resource "helm_release" "metrics_server" {
  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  namespace  = "kube-system"
  version    = var.metrics_server_version

  values = [file("${path.module}/values/metrics-server.yaml")]
}

# ingress-nginx behind an AWS NLB (TLS terminated at the LB via ACM).
resource "helm_release" "ingress_nginx" {
  name             = "ingress-nginx"
  repository       = "https://kubernetes.github.io/ingress-nginx"
  chart            = "ingress-nginx"
  namespace        = "ingress-nginx"
  create_namespace = true
  version          = var.ingress_nginx_version

  values = [file("${path.module}/values/nginx.yaml")]

  set = concat(
    var.acm_certificate_arn != "" ? [
      {
        name  = "controller.service.annotations.service\\.beta\\.kubernetes\\.io/aws-load-balancer-ssl-cert"
        value = var.acm_certificate_arn
        type  = "string"
      }
    ] : [],
    var.enable_nginx_metrics ? [
      { name = "controller.metrics.enabled", value = "true" },
      { name = "controller.metrics.serviceMonitor.enabled", value = "true" },
      { name = "controller.metrics.serviceMonitor.additionalLabels.release", value = var.nginx_metrics_release_label },
    ] : [],
  )
}

# ArgoCD, exposed through the nginx ingress.
resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  namespace        = "argocd"
  create_namespace = true
  version          = var.argocd_version

  values = [templatefile("${path.module}/values/argocd.yaml.tftpl", {
    argocd_domain       = var.argocd_domain
    acm_certificate_arn = var.acm_certificate_arn
  })]

  depends_on = [helm_release.ingress_nginx]
}

# KEDA: event-driven autoscaling (scales workloads on queues, cron, Prometheus, etc.)
resource "helm_release" "keda" {
  count = var.enable_keda ? 1 : 0

  name             = "keda"
  repository       = "https://kedacore.github.io/charts"
  chart            = "keda"
  namespace        = "keda"
  create_namespace = true
  version          = var.keda_version
}

# Kyverno: Kubernetes-native policy engine (validate/mutate/generate, image verify).
resource "helm_release" "kyverno" {
  count = var.enable_kyverno ? 1 : 0

  name             = "kyverno"
  repository       = "https://kyverno.github.io/kyverno/"
  chart            = "kyverno"
  namespace        = "kyverno"
  create_namespace = true
  version          = var.kyverno_version
}

# Falco: runtime threat detection (modern eBPF driver, no kernel module build).
resource "helm_release" "falco" {
  count = var.enable_falco ? 1 : 0

  name             = "falco"
  repository       = "https://falcosecurity.github.io/charts"
  chart            = "falco"
  namespace        = "falco"
  create_namespace = true
  version          = var.falco_version

  values = [yamlencode({
    driver = { kind = "modern_ebpf" }
    falcosidekick = {
      enabled = true
      webui   = { enabled = true }
    }
  })]
}

# Trivy Operator: continuous in-cluster vulnerability & config scanning.
resource "helm_release" "trivy_operator" {
  count = var.enable_trivy_operator ? 1 : 0

  name             = "trivy-operator"
  repository       = "https://aquasecurity.github.io/helm-charts/"
  chart            = "trivy-operator"
  namespace        = "trivy-system"
  create_namespace = true
  version          = var.trivy_operator_version

  values = [yamlencode({
    trivy = { ignoreUnfixed = true }
  })]
}

# OpenCost: Kubernetes cost monitoring (queries the Prometheus from kube-prometheus-stack).
resource "helm_release" "opencost" {
  count = var.enable_opencost ? 1 : 0

  name             = "opencost"
  repository       = "https://opencost.github.io/opencost-helm-chart"
  chart            = "opencost"
  namespace        = "opencost"
  create_namespace = true
  version          = var.opencost_version

  values = [yamlencode({
    opencost = {
      prometheus = {
        internal = { enabled = false }
        external = {
          enabled = true
          url     = var.opencost_prometheus_url
        }
      }
    }
  })]
}
