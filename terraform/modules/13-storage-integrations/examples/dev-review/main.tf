terraform {
  required_version = ">= 1.7"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0, < 7.0"
    }
  }
}

locals {
  # This is the repository's dev region; never call this from terraform/live.
  source_region = "us-east-2"
  pilot         = var.pilot
}

provider "aws" {
  region              = local.source_region
  allowed_account_ids = local.pilot == null ? null : [local.pilot.account_id]
}

module "pilot" {
  source = "../.."

  sources = local.pilot == null ? {} : {
    (local.pilot.source_bucket) = {
      region      = local.source_region
      account_id  = local.pilot.account_id
      eventbridge = true
      access_logging = {
        target_bucket                        = local.pilot.access_log_bucket
        target_prefix                        = "pr6-dev-pilot/"
        delivery_policy_and_sse_s3_confirmed = local.pilot.access_log_delivery_confirmed
      }
      replication = {
        destination_bucket                     = local.pilot.replica_bucket
        destination_region                     = local.pilot.replica_region
        destination_kms_key_arn                = local.pilot.replica_kms_key_arn
        role_arn                               = local.pilot.replication_role_arn
        prefix                                 = "pr6-dev-probe/"
        source_and_target_versioning_confirmed = local.pilot.source_and_target_versioning_confirmed
      }
    }
  }
}
