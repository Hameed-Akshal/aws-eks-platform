output "elasticsearch_url" {
  value = local.active ? "https://platform-es-http.elastic-logs.svc:9200" : null
}
output "kibana_url" {
  value = local.active ? "https://platform-kb-http.elastic-logs.svc:5601" : null
}
