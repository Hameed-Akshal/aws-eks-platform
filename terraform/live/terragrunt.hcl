# Root Terragrunt configuration.
# Every unit (live/<env>/<component>) includes this file. It wires up:
#   * S3 remote state (one state file per unit, per-env bucket + lock table)
#   * a generated AWS provider (region + default tags)
#
# Component inputs are mapped per-component in live/_envcommon/<component>.hcl.
# Terragrunt will auto-create the state bucket and DynamoDB lock table if they
# do not already exist.

locals {
  account_vars = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  env_vars     = read_terragrunt_config(find_in_parent_folders("env.hcl"))

  account_id  = local.account_vars.locals.account_id
  environment = local.env_vars.locals.environment
  region      = local.env_vars.locals.region

  state_bucket = "tfstate-${local.account_id}-${local.region}"
  lock_table   = "tf-locks-${local.account_id}"
}

remote_state "s3" {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }

  config = {
    bucket         = local.state_bucket
    key            = "${path_relative_to_include()}/terraform.tfstate"
    region         = local.region
    encrypt        = true
    dynamodb_table = local.lock_table
  }
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOF
provider "aws" {
  region = "${local.region}"

  default_tags {
    tags = {
      Environment = "${local.environment}"
      ManagedBy   = "terragrunt"
    }
  }
}
EOF
}
