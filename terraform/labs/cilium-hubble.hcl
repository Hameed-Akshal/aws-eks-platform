# Separate from live so normal run-all cannot install or remove a CNI.
locals {
  root    = "${get_original_terragrunt_dir()}/../../.."
  name    = basename(dirname(get_original_terragrunt_dir()))
  env     = read_terragrunt_config("${local.root}/live/${local.name}/env.hcl").locals
  account = read_terragrunt_config("${local.root}/live/account.hcl").locals.account_id
}

terraform {
  before_hook "check_disposable_target" {
    commands = local.env.network_lab_mode == "off" ? [] : ["apply"]
    execute  = ["python3", "${local.root}/modules/17-cilium-hubble/verify.py", local.name, "--region", local.env.region, "--preflight"]
  }
  source = "${local.root}/modules/17-cilium-hubble"
}

remote_state {
  backend = "s3"
  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }
  config = {
    bucket         = "tfstate-${local.account}-${local.env.region}"
    key            = "labs/${local.name}/cilium-hubble/terraform.tfstate"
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
  mode             = local.env.network_lab_mode
  enable_ui        = local.env.network_lab_ui
}
