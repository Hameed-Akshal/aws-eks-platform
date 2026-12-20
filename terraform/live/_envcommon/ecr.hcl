# ECR repositories (no cluster dependency).
locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  tags = merge({
    Environment = local.env.environment
    ManagedBy   = "terraform"
    Cluster     = "${local.env.environment}-${local.env.eks_name}"
  }, lookup(local.env, "tags", {}))
}

terraform {
  source = "${dirname(find_in_parent_folders("terragrunt.hcl"))}/../modules/08-ecr"
}

inputs = {
  repositories         = local.env.ecr_repositories
  image_tag_mutability = local.env.ecr_image_tag_mutability
  kms_key_arn          = lookup(local.env, "ecr_kms_key_arn", "")
  tags                 = local.tags
}
