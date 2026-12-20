locals {
  active = contains(["elastic", "both"], var.logging_backend)
  settings = {
    monitor       = var.monitor
    nodes         = var.node_count
    volumeGiB     = var.volume_gib
    storageClass  = var.storage_class
    logstash      = var.enable_logstash
    retentionDays = var.retention_days
    snapshot      = var.snapshot
  }
}

resource "helm_release" "operator" {
  count            = local.active && var.manage_operator ? 1 : 0
  name             = "platform-eck"
  namespace        = "elastic-system"
  create_namespace = true
  repository       = "https://helm.elastic.co"
  chart            = "eck-operator"
  version          = "3.3.1"
  wait             = true
  timeout          = 600
}

resource "helm_release" "stack" {
  count            = local.active ? 1 : 0
  name             = "platform-logging"
  namespace        = "elastic-logs"
  create_namespace = true
  chart            = "${path.module}/chart"
  values           = [yamlencode(local.settings)]
  # A local chart has no repository revision. Track template-only changes too.
  description   = sha256(join("", [for f in sort(tolist(fileset(path.module, "chart/**"))) : filesha256("${path.module}/${f}")]))
  timeout       = 1200
  wait          = true
  wait_for_jobs = true
  depends_on    = [helm_release.operator]
}
