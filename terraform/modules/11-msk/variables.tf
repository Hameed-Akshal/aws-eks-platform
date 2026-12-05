variable "cluster_name" {
  description = "Name of the MSK cluster."
  type        = string
}

variable "vpc_id" {
  description = "VPC in which the MSK brokers are deployed."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for MSK broker placement, one per AZ."
  type        = list(string)

  validation {
    condition     = length(var.private_subnet_ids) >= 2 && length(var.private_subnet_ids) == var.number_of_broker_nodes
    error_message = "Provide one private subnet per MSK broker, with at least two subnets."
  }
}

variable "vpc_cidr" {
  description = "VPC CIDR allowed to reach the broker security group."
  type        = string
}

variable "kafka_version" {
  description = "Apache Kafka version supported by Amazon MSK."
  type        = string
  default     = "3.5.1"
}

variable "number_of_broker_nodes" {
  description = "Number of MSK brokers. Must match private_subnet_ids length."
  type        = number
  default     = 2

  validation {
    condition     = var.number_of_broker_nodes >= 2 && var.number_of_broker_nodes % 2 == 0
    error_message = "MSK broker count must be an even number of at least two for this two-AZ topology."
  }
}

variable "broker_instance_type" {
  description = "MSK broker instance type."
  type        = string
  default     = "kafka.t3.small"
}

variable "broker_ebs_volume_size" {
  description = "EBS volume size in GiB per broker."
  type        = number
  default     = 100
}

variable "topic_partitions" {
  description = "Default partition count documented for the application topic."
  type        = number
  default     = 6
}

variable "topic_replication_factor" {
  description = "Default replication factor documented for the application topic."
  type        = number
  default     = 2
}

variable "topic_retention_ms" {
  description = "Default topic retention in milliseconds."
  type        = number
  default     = 604800000
}

variable "scram_username" {
  description = "SCRAM username stored in Secrets Manager."
  type        = string
  sensitive   = true

  validation {
    condition     = trimspace(var.scram_username) != ""
    error_message = "scram_username must be supplied when MSK is enabled."
  }
}

variable "scram_password" {
  description = "SCRAM password stored in Secrets Manager."
  type        = string
  sensitive   = true

  validation {
    condition     = trimspace(var.scram_password) != ""
    error_message = "scram_password must be supplied when MSK is enabled."
  }
}

variable "log_retention_in_days" {
  description = "CloudWatch retention for MSK broker logs."
  type        = number
  default     = 365
}

variable "tags" {
  description = "Tags applied to MSK resources."
  type        = map(string)
  default     = {}
}
