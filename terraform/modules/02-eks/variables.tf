variable "cluster_name" {
  description = "Full EKS cluster name."
  type        = string
}

variable "eks_version" {
  description = "EKS Kubernetes version."
  type        = string
}

variable "subnet_ids" {
  description = "Subnets (private) the control plane ENIs are placed in."
  type        = list(string)
}

variable "endpoint_public_access" {
  description = "Enable the public API endpoint."
  type        = bool
}

variable "endpoint_private_access" {
  description = "Enable the private API endpoint."
  type        = bool
}

variable "public_access_cidrs" {
  description = "CIDR allowlist for the public API endpoint."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for cidr in var.public_access_cidrs : cidr != "0.0.0.0/0"])
    error_message = "Public EKS API access must never allow 0.0.0.0/0."
  }
}

variable "enabled_log_types" {
  description = "Control-plane log types shipped to CloudWatch."
  type        = list(string)
  default     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

  validation {
    condition     = length(var.enabled_log_types) > 0
    error_message = "At least one EKS control-plane log type must be enabled."
  }
}

variable "tags" {
  description = "Base tags."
  type        = map(string)
  default     = {}
}
