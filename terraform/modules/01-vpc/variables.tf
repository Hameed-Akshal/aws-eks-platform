variable "cluster_name" {
  description = "Full EKS cluster name, used in resource names and discovery tags."
  type        = string
}

variable "tags" {
  description = "Base tags applied to all resources."
  type        = map(string)
  default     = {}
}

variable "availability_zones" {
  description = "Exactly two AZs."
  type        = list(string)
}

variable "vpc_cidr" {
  description = "VPC CIDR block."
  type        = string
}

variable "private_subnet_cidrs" {
  description = "Two private subnet CIDRs (one per AZ)."
  type        = list(string)
}

variable "public_subnet_cidrs" {
  description = "Two public subnet CIDRs (one per AZ)."
  type        = list(string)
}

variable "single_nat_gateway" {
  description = "One shared NAT (cheap, non-HA) vs one per AZ (HA)."
  type        = bool
  default     = false
}

variable "region" {
  description = "AWS region (for VPC endpoint service names)."
  type        = string
  default     = "us-east-2"
}

variable "enable_vpc_endpoints" {
  description = "Create S3 gateway + ECR/STS/logs/EC2 interface endpoints (reduces NAT egress)."
  type        = bool
  default     = true
}

variable "enable_vpc_flow_logs" {
  description = "Enable VPC flow logs to an encrypted CloudWatch log group."
  type        = bool
  default     = true
}

variable "vpc_flow_log_retention_in_days" {
  description = "CloudWatch retention for VPC flow logs."
  type        = number
  default     = 365
}
