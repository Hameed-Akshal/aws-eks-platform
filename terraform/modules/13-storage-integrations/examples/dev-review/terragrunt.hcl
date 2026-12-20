locals {
  # Review-only example; deliberately not referenced from terraform/live.
  dev = read_terragrunt_config("${get_terragrunt_dir()}/../../../../live/dev/env.hcl").locals
}

inputs = {
  source_region      = lookup(local.dev, "s3_bucket_region", local.dev.region)
  replication_region = local.dev.s3_replication_region
}
