# Managed node group. Depends on EKS (cluster) and VPC (subnets).
locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  tags = merge({
    Environment = local.env.environment
    ManagedBy   = "terraform"
    Cluster     = "${local.env.environment}-${local.env.eks_name}"
  }, lookup(local.env, "tags", {}))
}

terraform {
  source = "${dirname(find_in_parent_folders("terragrunt.hcl"))}/../modules/03-node-group"
}

dependency "vpc" {
  config_path                             = "${get_original_terragrunt_dir()}/../vpc"
  mock_outputs                            = { private_subnet_ids = ["subnet-mock-a", "subnet-mock-b"] }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

dependency "eks" {
  config_path                             = "${get_original_terragrunt_dir()}/../eks"
  mock_outputs                            = { cluster_name = "${local.env.environment}-${local.env.eks_name}" }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

inputs = {
  cluster_name   = dependency.eks.outputs.cluster_name
  subnet_ids     = dependency.vpc.outputs.private_subnet_ids
  eks_version    = local.env.eks_version
  capacity_type  = local.env.node_capacity_type
  instance_types = local.env.node_instance_types
  desired_size   = local.env.node_desired_size
  min_size       = local.env.node_min_size
  max_size       = local.env.node_max_size
  tags           = local.tags
}
