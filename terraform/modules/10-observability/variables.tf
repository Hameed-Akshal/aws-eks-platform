variable "cluster_name" {
  description = "EKS cluster name (for Pod Identity associations)."
  type        = string
}

variable "region" {
  description = "AWS region (for S3 storage config)."
  type        = string
}

variable "namespace" {
  description = "Namespace for the observability stack."
  type        = string
  default     = "observability"
}

variable "enable_loki" {
  description = "Install Grafana Loki (logs) with S3 storage."
  type        = bool
  default     = false
}

variable "storage_force_destroy" {
  description = "Allow Terraform to delete non-empty Loki/Tempo buckets. Keep false for production."
  type        = bool
  default     = true
}

variable "storage_versioning_enabled" {
  description = "Enable S3 versioning for Loki and Tempo buckets."
  type        = bool
  default     = false
}

variable "storage_access_logging_enabled" {
  description = "Enable S3 server access logging for Loki and Tempo buckets."
  type        = bool
  default     = false
}

variable "loki_version" {
  description = "Loki Helm chart version."
  type        = string
  default     = "6.6.3"
}

variable "enable_tempo" {
  description = "Install Grafana Tempo (traces) with S3 storage."
  type        = bool
  default     = false
}

variable "tempo_version" {
  description = "Tempo Helm chart version."
  type        = string
  default     = "1.10.3"
}

variable "enable_otel_collector" {
  description = "Install the OpenTelemetry Collector."
  type        = bool
  default     = false
}

variable "otel_collector_version" {
  description = "opentelemetry-collector Helm chart version."
  type        = string
  default     = "0.108.0"
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "enable_dashboards" {
  description = "Create Loki/Tempo Grafana dashboard ConfigMaps (picked up by the Grafana sidecar)."
  type        = bool
  default     = false
}

variable "enable_loki_alerts" {
  description = "Configure the Loki ruler to evaluate LogQL alert rules and send to Alertmanager."
  type        = bool
  default     = false
}

variable "alertmanager_url" {
  description = "Alertmanager URL the Loki ruler sends alerts to."
  type        = string
  default     = "http://kube-prometheus-stack-alertmanager.kube-prometheus-stack.svc:9093"
}

variable "retain_loki_storage" {
  description = "Keep S3, encryption and access logs when stopping Loki during a migration."
  type        = bool
  default     = false
}
