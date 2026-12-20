locals {
  name    = "${var.environment}-lab-003"
  enabled = var.mode != "off"
  hubble  = var.mode == "hubble"
}

resource "helm_release" "cilium" {
  count      = local.enabled ? 1 : 0
  depends_on = [data.aws_eks_cluster.lab]
  name       = "cilium"
  namespace  = "kube-system"
  repository = "https://helm.cilium.io/"
  chart      = "cilium"
  version    = "1.20.6"
  wait       = true
  timeout    = 900
  values = [file("${path.module}/cilium.yaml"), yamlencode({
    cluster = { name = local.name }
    hubble = {
      enabled = local.hubble
      relay   = { enabled = local.hubble }
      ui      = { enabled = var.enable_ui }
    }
  })]
}

resource "kubernetes_namespace_v1" "lab" {
  count      = local.enabled ? 1 : 0
  depends_on = [helm_release.cilium]
  metadata {
    name = "flow-lab"
    labels = {
      "istio-injection"                    = "disabled"
      "pod-security.kubernetes.io/enforce" = "restricted"
    }
  }
}

resource "helm_release" "probes" {
  count     = local.enabled ? 1 : 0
  name      = "flow-lab"
  namespace = kubernetes_namespace_v1.lab[0].metadata[0].name
  chart     = "${path.module}/chart"
  atomic    = true
  values = [yamlencode({
    revision = sha256(join("", [for f in fileset(path.module, "chart/**") : filesha256("${path.module}/${f}")]))
    hubble   = local.hubble
    ui       = var.enable_ui
  })]
}
