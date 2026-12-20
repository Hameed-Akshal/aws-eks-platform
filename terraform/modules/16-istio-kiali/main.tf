locals {
  active = var.mode != "off"
  mesh   = var.mode == "mesh"
  discovery = [{ matchExpressions = [{
    key      = "kubernetes.io/metadata.name"
    operator = "In"
    values   = ["mesh-lab", "istio-system"]
  }] }]
  repository    = "oci://ghcr.io/istio/release/charts"
  istio_version = "1.32.2"
}

# Keep the control plane stable during baseline -> mesh -> baseline.
resource "helm_release" "base" {
  count            = local.active ? 1 : 0
  name             = "istio-base"
  namespace        = "istio-system"
  create_namespace = true
  repository       = local.repository
  chart            = "base"
  version          = local.istio_version
  atomic           = true
  lifecycle {
    precondition {
      condition     = contains(["dev", "stage"], var.environment)
      error_message = "LAB-002 requires dev or isolated stage."
    }
    precondition {
      condition     = !local.mesh || !var.kiali || var.monitor
      error_message = "Enable kube-prometheus-stack or disable mesh_kiali."
    }
  }
}

resource "helm_release" "istiod" {
  count      = local.active ? 1 : 0
  depends_on = [helm_release.base]
  name       = "istiod"
  namespace  = "istio-system"
  repository = local.repository
  chart      = "istiod"
  version    = local.istio_version
  atomic     = true
  values     = [yamlencode({ meshConfig = { discoverySelectors = local.discovery } })]
}

resource "helm_release" "kiali" {
  count      = local.mesh && var.kiali ? 1 : 0
  depends_on = [helm_release.istiod, kubernetes_namespace_v1.lab]
  name       = "kiali"
  namespace  = "istio-system"
  repository = "https://kiali.org/helm-charts"
  chart      = "kiali-server"
  version    = "2.36.1"
  atomic     = true
  values = [yamlencode({
    auth = { strategy = "token" }
    deployment = {
      view_only_mode      = true
      cluster_wide_access = false
      discovery_selectors = { default = local.discovery }
      ingress             = { enabled = false }
      service_type        = "ClusterIP"
    }
    external_services = {
      prometheus = { url = "http://kube-prometheus-stack-prometheus.kube-prometheus-stack.svc:9090" }
      grafana    = { enabled = false }
      tracing    = { enabled = false }
    }
  })]
}

resource "kubernetes_namespace_v1" "lab" {
  count      = local.active ? 1 : 0
  depends_on = [helm_release.istiod]
  metadata {
    name   = "mesh-lab"
    labels = { "istio-injection" = local.mesh ? "enabled" : "disabled" }
  }
}

resource "helm_release" "lab" {
  count     = local.active ? 1 : 0
  name      = "mesh-lab"
  namespace = kubernetes_namespace_v1.lab[0].metadata[0].name
  chart     = "${path.module}/chart"
  atomic    = true
  # Include template changes even when the chart version stays the same.
  values = [yamlencode({
    mesh     = local.mesh
    monitor  = local.mesh && var.monitor
    weights  = var.weights
    pages    = var.pages
    revision = sha256(join("", [for f in fileset(path.module, "chart/**") : filesha256("${path.module}/${f}")]))
  })]
}
