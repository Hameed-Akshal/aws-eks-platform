# Amazon MSK cluster in the environment VPC.
locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  tags = merge({
    Environment = local.env.environment
    ManagedBy   = "terraform"
    Cluster     = "${local.env.environment}-${local.env.eks_name}"
  }, lookup(local.env, "tags", {}))
}

terraform {
  source = "${dirname(find_in_parent_folders("terragrunt.hcl"))}/../modules/11-msk"
}

skip = !lookup(local.env, "enable_msk", false)

dependency "vpc" {
  config_path = "${get_original_terragrunt_dir()}/../vpc"

  mock_outputs = {
    vpc_id             = "vpc-mock"
    private_subnet_ids = ["subnet-mock-a", "subnet-mock-b"]
  }

  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

inputs = {
  cluster_name       = "${local.env.environment}-${local.env.msk_cluster_name}"
  vpc_id             = dependency.vpc.outputs.vpc_id
  vpc_cidr           = local.env.vpc_cidr
  private_subnet_ids = dependency.vpc.outputs.private_subnet_ids

  kafka_version          = local.env.msk_kafka_version
  number_of_broker_nodes = local.env.msk_number_of_broker_nodes
  broker_instance_type   = local.env.msk_broker_instance_type
  broker_ebs_volume_size = local.env.msk_broker_ebs_volume_size
  topic_partitions         = local.env.msk_topic_partitions
  topic_replication_factor = local.env.msk_topic_replication_factor
  topic_retention_ms       = local.env.msk_topic_retention_ms
  log_retention_in_days    = local.env.msk_log_retention_in_days

  # Credentials must be supplied by the CI secret store or local environment.
  scram_username = get_env("MSK_SCRAM_USERNAME", "")
  scram_password = get_env("MSK_SCRAM_PASSWORD", "")
  tags           = local.tags
}
