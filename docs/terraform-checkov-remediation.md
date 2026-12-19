# Enabling the optional AWS controls

Checkov evaluates Terraform resource definitions. A clean source scan does
not establish that the controls are active in AWS. The defaults add no
resources. Use a separate reviewed plan for each environment. Supply the
following inputs to the owning module through environment-scoped Terraform
variables (prefix the names with `TF_VAR_`). Use JSON for maps. Persist the
same inputs for subsequent plans and applies. Removing an input after
activation can destroy the corresponding configuration.

| Input | Scope | Check |
|---|---|---|
| `velero_bucket_controls` | 05-addons, key `velero` | CKV2_AWS_62, CKV_AWS_144, CKV_AWS_18 |
| `observability_bucket_controls` | 10-observability, keys `loki`, `tempo`, `access_logs` | CKV2_AWS_62, CKV_AWS_144 |
| `config_bucket_controls` | 12-security-services, key `config` for the module-created bucket only | CKV2_AWS_62, CKV_AWS_144, CKV_AWS_18 |
| `scram_rotation_lambda_arn` | 11-msk | CKV2_AWS_57 |
| `guardduty_delegated_admin_id` | 12-security-services | CKV2_AWS_3 |

## Storage rollout

Only enabled source buckets receive controls. For example, after approving
the regional EventBridge audience, set `TF_VAR_observability_bucket_controls`
to `{"loki":{"eventbridge":true}}` to enable only Loki events. Inventory and
preserve existing rules before enabling any notification. S3 replaces the
whole notification configuration. Import existing resources and reconcile
the plan first. Never manage the same settings through module 13 as well.

- For replication, add a `replication` object under each approved bucket key.
  Provide `destination_bucket`, `destination_kms_key_arn`, and `role_arn`.
  Set `versioning_and_permissions_confirmed` to true only after confirming
  versioning on both sides, residency, costs, role trust, KMS grants and bucket
  permissions. The rule covers all prefixes, including KMS-encrypted objects.
  It excludes delete markers and does not backfill existing data.
- For Velero and Config, set `access_log_bucket` to a separate same-account,
  same-region SSE-S3 sink. Restrict log delivery by source account, bucket ARN
  and the prefix `s3-access/<source-bucket>/`.
- Test a synthetic event, a new encrypted replica and log delivery. Verify
  restore access before production rollout.

## Account and credential controls

Set the GuardDuty input only in one authorized regional delegated admin stack
with the detector enabled. Verify delegation independently. The account check
guards against using the wrong credentials. Enrollment applies to NEW accounts.
Do not replace an existing ALL policy. Check existing members separately.

Supply an approved same-account, same-region MSK rotation Lambda with invoke
permission, KMS access and a tested client refresh path. The schedule is 30
days with immediate rotation disabled. Test the rotation workflow, client
reconnects, rollback and the next Terraform plan in non-production. Keep
bootstrap credentials stable to avoid writing a stale secret version.
