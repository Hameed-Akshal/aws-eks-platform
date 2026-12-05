output "metrics_server_release" {
  description = "metrics-server release name (for downstream depends_on)."
  value       = helm_release.metrics_server.name
}
