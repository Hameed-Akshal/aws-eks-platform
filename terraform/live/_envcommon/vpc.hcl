# VPC component (no dependencies).
locals {
  env          = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  cluster_name = "${local.env.environment}-${local.env.eks_name}"
  tags = merge({
    Environment = local.env.environment
    ManagedBy   = "terraform"
    Cluster     = "${local.env.environment}-${local.env.eks_name}"
  }, lookup(local.env, "tags", {}))
}

terraform {
  source = "${dirname(find_in_parent_folders("terragrunt.hcl"))}/../modules/01-vpc"
}

inputs = {
  cluster_name         = local.cluster_name
  tags                 = local.tags
  region               = local.env.region
  availability_zones   = local.env.availability_zones
  vpc_cidr             = local.env.vpc_cidr
  private_subnet_cidrs = local.env.private_subnet_cidrs
  public_subnet_cidrs  = local.env.public_subnet_cidrs
  single_nat_gateway   = local.env.single_nat_gateway
  enable_vpc_endpoints = lookup(local.env, "enable_vpc_endpoints", true)
  enable_vpc_flow_logs  = lookup(local.env, "enable_vpc_flow_logs", true)
  vpc_flow_log_retention_in_days = lookup(local.env, "vpc_flow_log_retention_in_days", 365)
}
