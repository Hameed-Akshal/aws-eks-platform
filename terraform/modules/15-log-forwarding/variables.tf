variable "logging_backend" {
  type     = string
  default  = "none"
  nullable = false
  validation {
    condition     = contains(["none", "loki", "elastic", "both"], var.logging_backend)
    error_message = "Use none, loki, elastic or both."
  }
}

variable "enable_logstash" {
  type    = bool
  default = false
}

variable "enabled" {
  description = "Permit this collector after reviewing existing node log collectors."
  type        = bool
  default     = true
}

variable "monitor" {
  description = "Install a ServiceMonitor when Prometheus Operator is available."
  type        = bool
  default     = false
}
