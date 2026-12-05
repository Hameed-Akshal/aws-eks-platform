variable "repositories" {
  description = "ECR repository names to create."
  type        = list(string)
}

variable "image_tag_mutability" {
  description = "IMMUTABLE or MUTABLE."
  type        = string
  default     = "IMMUTABLE"
}

variable "tags" {
  description = "Base tags."
  type        = map(string)
  default     = {}
}

variable "kms_key_arn" {
  description = "Optional customer-managed KMS key ARN for ECR encryption."
  type        = string
  default     = ""
}
