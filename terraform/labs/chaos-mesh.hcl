# Separate from live so normal run-all cannot install fault injection tools.
locals {
  root    = "${get_original_terragrunt_dir()}/../../.."
  name    = basename(dirname(get_original_terragrunt_dir()))
  env     = read_terragrunt_config("${local.root}/live/${local.name}/env.hcl").locals
  account = read_terragrunt_config("${local.root}/live/account.hcl").locals.account_id
}

terraform {
  source = "${local.root}/modules/18-chaos-mesh"
}

remote_state {
  backend = "s3"
  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }
  config = {
    bucket         = "tfstate-${local.account}-${local.env.region}"
    key            = "labs/${local.name}/chaos-mesh/terraform.tfstate"
    region         = local.env.region
    encrypt        = true
    dynamodb_table = "tf-locks-${local.account}"
  }
}

inputs = {
  account_id       = local.account
  region           = local.env.region
  environment      = local.name
  platform_cluster = "${local.env.environment}-${local.env.eks_name}"
  mode             = local.env.chaos_lab_mode
  pages = {
    for color in ["green", "red", "yellow"] :
    color => file("${local.root}/../apps/${color}/index.html")
  }
}
