# EKS access entries (admins + optional read-only developer). Depends on EKS.
locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  environment_suffix = upper(local.env.environment)
  admin_access_arns  = compact(split(",", get_env("EKS_ADMIN_ACCESS_ARNS_${local.environment_suffix}", "")))
  developer_role     = get_env("EKS_DEVELOPER_ROLE_ARN_${local.environment_suffix}", "")
  viewer_group       = get_env("EKS_VIEWER_GROUP_${local.environment_suffix}", "")
  tags = merge({
    Environment = local.env.environment
    ManagedBy   = "terraform"
    Cluster     = "${local.env.environment}-${local.env.eks_name}"
  }, lookup(local.env, "tags", {}))
}

terraform {
  source = "${dirname(find_in_parent_folders("terragrunt.hcl"))}/../modules/04-eks-access"
}

dependency "eks" {
  config_path                             = "${get_original_terragrunt_dir()}/../eks"
  mock_outputs                            = {
    cluster_name = "${local.env.environment}-${local.env.eks_name}"
    cluster_arn  = "arn:aws:eks:${local.env.region}:000000000000:cluster/mock"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

inputs = {
  cluster_name         = dependency.eks.outputs.cluster_name
  cluster_arn          = dependency.eks.outputs.cluster_arn
  admin_access_entries = local.admin_access_arns
  developer_role_arn   = local.developer_role
  developer_kubernetes_group = local.viewer_group
  tags                 = local.tags
}
