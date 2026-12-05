variable "autoscaler" {
  description = "karpenter | cluster-autoscaler | none."
  type        = string
}

variable "cluster_name" {
  type = string
}

variable "cluster_endpoint" {
  type = string
}

variable "region" {
  type = string
}

variable "karpenter_version" {
  type    = string
  default = "1.0.8"
}

variable "cluster_autoscaler_version" {
  type    = string
  default = "9.43.2"
}

variable "karpenter_node_instance_families" {
  type    = list(string)
  default = ["t3", "t3a", "m6i", "m6a"]
}

variable "tags" {
  type    = map(string)
  default = {}
}
