variable "cluster_name" {
  description = "EKS cluster name."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnets for the node group."
  type        = list(string)
}

variable "eks_version" {
  description = "Kubernetes version for the node group."
  type        = string
}

variable "capacity_type" {
  description = "ON_DEMAND or SPOT."
  type        = string
}

variable "instance_types" {
  description = "Instance types."
  type        = list(string)
}

variable "desired_size" {
  type = number
}

variable "min_size" {
  type = number
}

variable "max_size" {
  type = number
}

variable "tags" {
  description = "Base tags."
  type        = map(string)
  default     = {}
}
