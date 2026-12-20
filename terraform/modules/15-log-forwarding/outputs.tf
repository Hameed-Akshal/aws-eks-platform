output "destinations" {
  value = local.active ? compact([local.settings.loki ? "loki" : "", local.settings.elastic ? (var.enable_logstash ? "logstash" : "elasticsearch") : ""]) : []
}
