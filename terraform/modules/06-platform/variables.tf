variable "metrics_server_version" {
  type = string
}

variable "ingress_nginx_version" {
  type = string
}

variable "argocd_version" {
  type = string
}

variable "acm_certificate_arn" {
  description = "ACM cert ARN for the ingress-nginx NLB TLS listener. Empty to skip."
  type        = string
  default     = ""
}

variable "argocd_domain" {
  description = "Hostname for the ArgoCD ingress."
  type        = string
  default     = ""
}

variable "enable_nginx_metrics" {
  description = "Enable ingress-nginx Prometheus metrics + ServiceMonitor (needs Prometheus Operator CRDs)."
  type        = bool
  default     = false
}

variable "nginx_metrics_release_label" {
  description = "release label the Prometheus Operator uses to select ServiceMonitors."
  type        = string
  default     = "kube-prometheus-stack"
}

# ---- Optional Helm-based platform tools (default off) ----
variable "enable_keda" {
  description = "Install KEDA (event-driven autoscaling)."
  type        = bool
  default     = false
}

variable "keda_version" {
  description = "KEDA Helm chart version."
  type        = string
  default     = "2.15.1"
}

variable "enable_kyverno" {
  description = "Install Kyverno (policy engine)."
  type        = bool
  default     = false
}

variable "kyverno_version" {
  description = "Kyverno Helm chart version."
  type        = string
  default     = "3.2.6"
}

variable "enable_falco" {
  description = "Install Falco (runtime security)."
  type        = bool
  default     = false
}

variable "falco_version" {
  description = "Falco Helm chart version."
  type        = string
  default     = "4.9.0"
}

variable "enable_trivy_operator" {
  description = "Install Trivy Operator (in-cluster vulnerability scanning)."
  type        = bool
  default     = false
}

variable "trivy_operator_version" {
  description = "Trivy Operator Helm chart version."
  type        = string
  default     = "0.24.1"
}

variable "enable_opencost" {
  description = "Install OpenCost (cost monitoring)."
  type        = bool
  default     = false
}

variable "opencost_version" {
  description = "OpenCost Helm chart version."
  type        = string
  default     = "1.42.0"
}

variable "opencost_prometheus_url" {
  description = "Prometheus URL OpenCost queries (must match the installed kube-prometheus-stack)."
  type        = string
  default     = "http://kube-prometheus-stack-prometheus.kube-prometheus-stack.svc:9090"
}
