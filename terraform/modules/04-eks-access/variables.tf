variable "cluster_name" {
  description = "EKS cluster name."
  type        = string
}

variable "cluster_arn" {
  description = "EKS cluster ARN used to scope read-only AWS API permissions."
  type        = string
}

variable "admin_access_entries" {
  description = "IAM principal ARNs granted EKS cluster-admin (no :root)."
  type        = list(string)
  default     = []

  validation {
    condition     = length(var.admin_access_entries) > 0 && alltrue([for arn in var.admin_access_entries : startswith(arn, "arn:aws:iam::") && !endswith(arn, ":root")])
    error_message = "At least one explicit non-root IAM principal ARN is required for EKS administration."
  }
}

variable "developer_role_arn" {
  description = "Optional existing IAM role granted read-only Kubernetes access. Empty to skip."
  type        = string
  default     = ""
}

variable "developer_kubernetes_group" {
  description = "Kubernetes group assigned to the optional read-only developer."
  type        = string
  default     = ""
}

variable "tags" {
  description = "Base tags."
  type        = map(string)
  default     = {}
}
