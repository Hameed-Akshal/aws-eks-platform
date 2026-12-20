locals {
  active = var.enabled && var.logging_backend != "none"
  settings = {
    loki     = contains(["loki", "both"], var.logging_backend)
    elastic  = contains(["elastic", "both"], var.logging_backend)
    logstash = var.enable_logstash
    monitor  = var.monitor
  }
}

resource "helm_release" "forwarder" {
  count            = local.active ? 1 : 0
  name             = "platform-forwarder"
  namespace        = "elastic-logs"
  create_namespace = true
  chart            = "${path.module}/chart"
  description      = sha256(join("", [for f in sort(tolist(fileset(path.module, "chart/**"))) : filesha256("${path.module}/${f}")]))
  values           = [yamlencode(local.settings)]
  atomic           = true
  timeout          = 600
  lifecycle {
    precondition {
      condition     = !var.enable_logstash || local.settings.elastic
      error_message = "Logstash requires an Elastic destination."
    }
  }
}
