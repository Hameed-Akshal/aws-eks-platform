variable "cluster_name" {
  type = string
}

variable "cluster_endpoint" {
  type = string
}

variable "cluster_version" {
  type = string
}

variable "oidc_provider_arn" {
  type = string
}

variable "pod_identity_addon_version" {
  description = "eks-pod-identity-agent addon version. Empty = most_recent."
  type        = string
  default     = ""
}

variable "tags" {
  type    = map(string)
  default = {}
}

# ---- Optional platform add-ons (default off) ----
variable "enable_external_secrets" {
  description = "Install External Secrets Operator."
  type        = bool
  default     = false
}

variable "enable_cert_manager" {
  description = "Install cert-manager."
  type        = bool
  default     = false
}

variable "enable_kube_prometheus_stack" {
  description = "Install kube-prometheus-stack (Prometheus/Grafana/Alertmanager)."
  type        = bool
  default     = false
}

variable "enable_gatekeeper" {
  description = "Install OPA Gatekeeper (policy engine)."
  type        = bool
  default     = false
}

variable "enable_external_dns" {
  description = "Install ExternalDNS (manages Route53 records)."
  type        = bool
  default     = false
}

variable "enable_aws_load_balancer_controller" {
  description = "Install the AWS Load Balancer Controller (ALB/NLB ingress)."
  type        = bool
  default     = false
}

variable "vpc_id" {
  description = "VPC ID (required by the AWS Load Balancer Controller). Sourced from the vpc unit."
  type        = string
  default     = ""
}

variable "external_dns_zone_name" {
  description = "Public Route53 hosted-zone name ExternalDNS manages (e.g. example.com). Looked up at apply time."
  type        = string
  default     = ""
}

variable "enable_argo_rollouts" {
  description = "Install Argo Rollouts (progressive delivery)."
  type        = bool
  default     = false
}

variable "enable_vpa" {
  description = "Install the Vertical Pod Autoscaler."
  type        = bool
  default     = false
}

variable "enable_velero" {
  description = "Install Velero and create its S3 backup bucket."
  type        = bool
  default     = false
}

variable "storage_force_destroy" {
  description = "Allow Terraform to delete non-empty Velero storage. Keep false for production."
  type        = bool
  default     = true
}

variable "storage_kms_key_arn" {
  description = "Existing same-region KMS key ARN for Velero. If empty and Velero is enabled, this module creates a protected, rotating key. External key policies must allow the Velero IAM role."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.storage_kms_key_arn == "" || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[A-Za-z0-9-]+$", var.storage_kms_key_arn))
    error_message = "storage_kms_key_arn must be a KMS key ARN (not an alias) or empty."
  }
}

variable "enable_grafana_observability_datasources" {
  description = "Add Loki + Tempo data sources to the kube-prometheus-stack Grafana."
  type        = bool
  default     = false
}

variable "observability_namespace" {
  description = "Namespace where Loki/Tempo run (for Grafana data source URLs)."
  type        = string
  default     = "observability"
}

variable "enable_monitoring_ingress" {
  description = "Expose Grafana/Prometheus via ingress-nginx."
  type        = bool
  default     = false
}

variable "grafana_domain" {
  description = "Hostname for the Grafana ingress."
  type        = string
  default     = ""
}

variable "prometheus_domain" {
  description = "Hostname for the Prometheus ingress."
  type        = string
  default     = ""
}

variable "monitoring_ingress_class" {
  description = "Ingress class for Grafana/Prometheus."
  type        = string
  default     = "nginx"
}

variable "enable_alertmanager_routing" {
  description = "Configure Alertmanager routes/receivers for Slack and/or PagerDuty."
  type        = bool
  default     = false
}

variable "slack_webhook_url" {
  description = "Slack incoming webhook URL (inject via TF_VAR / env, do not commit)."
  type        = string
  default     = ""
  sensitive   = true
}

variable "slack_channel" {
  description = "Slack channel for alerts."
  type        = string
  default     = "#alerts"
}

variable "pagerduty_routing_key" {
  description = "PagerDuty Events API v2 routing key (inject via TF_VAR / env, do not commit)."
  type        = string
  default     = ""
  sensitive   = true
}

variable "enable_custom_alert_rules" {
  description = "Install a baseline set of platform PrometheusRules (node/pod/PVC/cert alerts)."
  type        = bool
  default     = false
}

# ---- Grafana admin + SSO ----
variable "grafana_admin_password" {
  description = "Grafana admin password (inject via env, do not commit). Empty = chart default."
  type        = string
  default     = ""
  sensitive   = true
}

variable "enable_grafana_sso" {
  description = "Enable Grafana OIDC/OAuth SSO (generic_oauth)."
  type        = bool
  default     = false
}

variable "grafana_sso_name" {
  type    = string
  default = "OAuth"
}

variable "grafana_sso_client_id" {
  type    = string
  default = ""
}

variable "grafana_sso_client_secret" {
  type      = string
  default   = ""
  sensitive = true
}

variable "grafana_sso_auth_url" {
  type    = string
  default = ""
}

variable "grafana_sso_token_url" {
  type    = string
  default = ""
}

variable "grafana_sso_api_url" {
  type    = string
  default = ""
}

variable "grafana_sso_scopes" {
  type    = string
  default = "openid email profile"
}

variable "grafana_sso_allowed_domains" {
  type    = string
  default = ""
}

variable "grafana_loki_enabled" {
  type    = bool
  default = true
}
variable "grafana_tempo_enabled" {
  type    = bool
  default = true
}
