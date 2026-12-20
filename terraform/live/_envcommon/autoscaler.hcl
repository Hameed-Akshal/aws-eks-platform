# Node autoscaler (Karpenter or cluster-autoscaler, per env.autoscaler).
# Depends on EKS, node group, and platform (metrics-server).
locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  tags = merge({
    Environment = local.env.environment
    ManagedBy   = "terraform"
    Cluster     = "${local.env.environment}-${local.env.eks_name}"
  }, lookup(local.env, "tags", {}))
}

terraform {
  source = "${dirname(find_in_parent_folders("terragrunt.hcl"))}/../modules/07-autoscaler"
}

dependency "eks" {
  config_path = "${get_original_terragrunt_dir()}/../eks"
  mock_outputs = {
    cluster_name                       = "${local.env.environment}-${local.env.eks_name}"
    cluster_endpoint                   = "https://mock.eks.amazonaws.com"
    cluster_certificate_authority_data = "bW9jaw=="
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

dependency "node_group" {
  config_path                             = "${get_original_terragrunt_dir()}/../node-group"
  mock_outputs                            = { node_group_name = "general" }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

dependency "platform" {
  config_path                             = "${get_original_terragrunt_dir()}/../platform"
  mock_outputs                            = { metrics_server_release = "metrics-server" }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
}

generate "k8s_providers" {
  path      = "k8s_providers.tf"
  if_exists = "overwrite"
  contents  = <<EOF
data "aws_eks_cluster_auth" "this" {
  name = "${dependency.eks.outputs.cluster_name}"
}

provider "helm" {
  kubernetes = {
    host                   = "${dependency.eks.outputs.cluster_endpoint}"
    cluster_ca_certificate = base64decode("${dependency.eks.outputs.cluster_certificate_authority_data}")
    token                  = data.aws_eks_cluster_auth.this.token
  }
}

provider "kubectl" {
  host                   = "${dependency.eks.outputs.cluster_endpoint}"
  cluster_ca_certificate = base64decode("${dependency.eks.outputs.cluster_certificate_authority_data}")
  token                  = data.aws_eks_cluster_auth.this.token
  load_config_file       = false
}
EOF
}

inputs = {
  autoscaler                       = local.env.autoscaler
  cluster_name                     = dependency.eks.outputs.cluster_name
  cluster_endpoint                 = dependency.eks.outputs.cluster_endpoint
  region                           = local.env.region
  karpenter_version                = local.env.karpenter_version
  cluster_autoscaler_version       = local.env.cluster_autoscaler_version
  karpenter_node_instance_families = local.env.karpenter_node_instance_families
  tags                             = local.tags
}
