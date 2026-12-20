# Platform Helm releases: metrics-server, ingress-nginx, ArgoCD.
# Depends on EKS (for the provider), node group, and core add-ons.
locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("terragrunt.hcl"))}/../modules/06-platform"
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

dependency "addons" {
  config_path                             = "${get_original_terragrunt_dir()}/../addons"
  mock_outputs                            = {}
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init"]
  skip_outputs                            = true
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
EOF
}

inputs = {
  metrics_server_version = local.env.metrics_server_version
  ingress_nginx_version  = local.env.ingress_nginx_version
  argocd_version         = local.env.argocd_version
  acm_certificate_arn    = local.env.acm_certificate_arn
  argocd_domain          = local.env.argocd_domain

  # Optional Helm-based tools (default off; set in env.hcl to enable).
  enable_keda    = lookup(local.env, "enable_keda", false)
  enable_kyverno = lookup(local.env, "enable_kyverno", false)

  enable_falco          = lookup(local.env, "enable_falco", false)
  enable_trivy_operator = lookup(local.env, "enable_trivy_operator", false)
  enable_opencost       = lookup(local.env, "enable_opencost", false)
  opencost_prometheus_url = lookup(local.env, "opencost_prometheus_url",
  "http://kube-prometheus-stack-prometheus.kube-prometheus-stack.svc:9090")

  enable_nginx_metrics = lookup(local.env, "enable_nginx_metrics", false)

}
