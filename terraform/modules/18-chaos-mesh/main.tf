locals {
  name    = "${var.environment}-lab-004"
  enabled = var.mode != "off"
  ready   = var.mode == "ready"
}

resource "kubernetes_namespace_v1" "lab" {
  count      = local.enabled ? 1 : 0
  depends_on = [data.aws_eks_cluster.lab]
  metadata {
    name = "chaos-lab"
    labels = {
      "istio-injection"                    = "disabled"
      "pod-security.kubernetes.io/enforce" = "restricted"
    }
  }
}

resource "helm_release" "controller" {
  count            = local.ready ? 1 : 0
  depends_on       = [kubernetes_namespace_v1.lab]
  name             = "chaos-mesh"
  namespace        = "chaos-system"
  create_namespace = true
  repository       = "https://charts.chaos-mesh.org"
  chart            = "chaos-mesh"
  version          = "2.8.10"
  atomic           = true
  timeout          = 600
  values           = [file("${path.module}/controller.yaml")]
}

# Fault objects have a separate, short lifecycle and are never Terraform resources.
resource "helm_release" "lab" {
  count      = local.enabled ? 1 : 0
  depends_on = [helm_release.controller]
  name       = "recovery"
  namespace  = kubernetes_namespace_v1.lab[0].metadata[0].name
  chart      = "${path.module}/chart"
  atomic     = true
  values = [yamlencode({
    ready    = local.ready
    pages    = var.pages
    revision = sha256(join("", [for f in fileset(path.module, "chart/**") : filesha256("${path.module}/${f}")]))
  })]
}
