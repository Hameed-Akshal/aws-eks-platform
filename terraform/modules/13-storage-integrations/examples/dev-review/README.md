# Dev-only S3 pilot (review; not connected)

This example is not called by Terragrunt or any live environment. The default
input is null and the plan should be empty. It is not evidence that the open
Checkov findings are fixed. Do not run apply during review.

## Design

- **Source:** one new, otherwise unused `pr6-dev-*` bucket in the repository's
  dev `region`. Keep public access blocked and versioning enabled.
  Use a single synthetic probe object under `pr6-dev-probe/`; do not use app
  data, backups, or existing Loki, Tempo, Velero, or AWS Config buckets.
- **Replica:** another versioned `pr6-dev-*` bucket in a region approved by the
  dev owner (`s3_replication_region`). Use a customer-managed key in that region and a source-account
  replication role scoped to the probe prefix and the relevant keys. Existing
  objects and delete markers are not replicated by this pilot.
- **Logs:** a separate `pr6-dev-*` bucket in the dev account and source region,
  with SSE-S3 and the source-account/source-bucket-restricted S3 logging delivery
  policy. Review retention before creating the fixtures.
- **Events:** approve the existing default EventBridge bus rules and a dev-only
  event target before enabling notification. EventBridge gets notifications
  for the bucket, so put only synthetic test data in it. Do not overwrite an
  existing notification, logging, or replication configuration.

The example manages only the opt-in integrations. It does not create the
buckets, key, IAM role, destination policy, event route, or consumer.

## Region settings

The review-only Terragrunt wrapper reads `region` and `s3_replication_region`
from [the dev environment config](../../../../live/dev/env.hcl). Add an
optional `s3_bucket_region` override there only if the source bucket is in a
different region from the rest of the environment. Neither the
reusable module nor the pilot root sets region defaults. If running Terraform
directly instead of Terragrunt, supply both inputs from the same dev config.
Do not store real bucket/account inputs in this public repository.

## Review gates

1. With no `pilot` input, validate and confirm the mock plan does not manage
   any configuration. With approved inputs, review a dev-only plan from this
   directory (never from a live Terragrunt stack). The provider restricts the
   requested account. Confirm no production or app resources are in the plan.
2. After separate approval to provision and apply, put one synthetic object in
   `pr6-dev-probe/`. Confirm it arrives encrypted at the destination, the
   approved event target receives a matching event, and access log records arrive
   under `pr6-dev-pilot/`. Logging delivery is best-effort, not instant.
3. Review KMS, delivery, replica transfer/storage charges and log retention
   before applying. Record evidence and an owner-approved cleanup plan for both
   regions. Supply real values outside this public repo.

This does not change GuardDuty or MSK. See
[the Checkov rollout checklist](../../../../../docs/terraform-checkov-remediation.md)
for those prerequisites.
