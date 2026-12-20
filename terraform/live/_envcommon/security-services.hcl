# Account-level AWS security services. These are opt-in because organizations
# commonly manage them centrally outside application infrastructure repositories.
locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  tags = merge({
    Environment = local.env.environment
    ManagedBy   = "terraform"
  }, lookup(local.env, "tags", {}))
}

terraform {
  source = "${dirname(find_in_parent_folders("terragrunt.hcl"))}/../modules/12-security-services"
}

skip = !lookup(local.env, "enable_security_services", false)

inputs = {
  region             = local.env.region
  owner              = lookup(local.env, "security_services_owner", "admin")
  enable_guardduty   = lookup(local.env, "enable_guardduty", false)
  enable_securityhub = lookup(local.env, "enable_securityhub", false)
  enable_config      = lookup(local.env, "enable_config", false)
  enable_config_conformance_pack = lookup(local.env, "enable_config_conformance_pack", false)
  config_bucket_name = get_env("AWS_CONFIG_BUCKET_${upper(local.env.environment)}", "")
  config_kms_key_arn = get_env("AWS_CONFIG_KMS_KEY_ARN_${upper(local.env.environment)}", "")
  config_role_arn    = get_env("AWS_CONFIG_ROLE_ARN_${upper(local.env.environment)}", "")
  tags               = local.tags
}
