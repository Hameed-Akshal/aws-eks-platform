# EKS control plane. Depends on VPC for subnet IDs.
locals {
  env          = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  cluster_name = "${local.env.environment}-${local.env.eks_name}"
  public_access_cidrs = local.env.cluster_endpoint_public_access ? compact(split(",", get_env("EKS_PUBLIC_ACCESS_CIDRS_${upper(local.env.environment)}", ""))) : []
  public_access_error = local.env.cluster_endpoint_public_access && length(local.public_access_cidrs) == 0 ? "EKS_PUBLIC_ACCESS_CIDRS_${upper(local.env.environment)} must be set when public EKS access is enabled." : ""
  tags = merge({
    Environment = local.env.environment
    ManagedBy   = "terraform"
    Cluster     = "${local.env.environment}-${local.env.eks_name}"
  }, lookup(local.env, "tags", {}))
}

terraform {
  source = "${dirname(find_in_parent_folders("terragrunt.hcl"))}/../modules/02-eks"

  before_hook "validate_public_access" {
    commands = ["plan", "apply"]
    execute  = ["bash", "-c", "test -z '${local.public_access_error}' || (echo '${local.public_access_error}' >&2; exit 1)"]
  }
}

dependency "vpc" {
  config_path = "${get_original_terragrunt_dir()}/../vpc"

  mock_outputs = {
    private_subnet_ids = ["subnet-mock-a", "subnet-mock-b"]
    public_subnet_ids  = ["subnet-mock-c", "subnet-mock-d"]
    vpc_id             = "vpc-mock"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

inputs = {
  cluster_name            = local.cluster_name
  eks_version             = local.env.eks_version
  subnet_ids              = dependency.vpc.outputs.private_subnet_ids
  endpoint_public_access  = local.env.cluster_endpoint_public_access
  endpoint_private_access = local.env.cluster_endpoint_private_access
  public_access_cidrs     = local.public_access_cidrs
  enabled_log_types       = local.env.cluster_enabled_log_types
  tags                    = local.tags
}
