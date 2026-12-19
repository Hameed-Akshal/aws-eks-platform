# Terraform security follow-up: PR #6

Latest integrated module scan: **14 findings, 0 parsing errors**. The findings
below apply to existing Terraform configurations. Adding the standalone storage
integration module does not resolve them: nothing under `terraform/live`
calls it. The [approved exceptions](../.checkov-exceptions.md) keep these 14 findings visible through January 31, 2027. They do not implement the controls. Do not merge to clear a
dashboard: changes under `terraform/**` queue the repository's dev apply.

| Check | Scope | Required decision or prerequisite |
| --- | --- | --- |
| `CKV2_AWS_62` (5) | Velero, Loki, Tempo, S3 access logs, AWS Config | Approve S3 event consumers, object-key metadata audience, and filters. Inventory existing bucket notifications before taking ownership of the complete bucket notification configuration. |
| `CKV_AWS_144` (5) | Same buckets | Approve replica region, account, residency, retention and cost. Use a versioned destination, scoped S3 replication role, region-local replica KMS key, and bucket/key policies. Decide separately whether old objects need backfill. |
| `CKV_AWS_18` (2) | Velero and AWS Config | Approve a same-account, same-region SSE-S3 access log sink and restrict its delivery policy to the source buckets and account. Do not use the source bucket as its own sink. Review existing observability logging separately: the current sink is configured for SSE-KMS. |
| `CKV2_AWS_3` (1) | GuardDuty | The Organizations owner should confirm the delegated admin, regional detectors, and enrollment policy. Make those changes in the owner stack, not the EKS workload stack. |
| `CKV2_AWS_57` (1) | MSK SCRAM secret | Approve the rotation Lambda and IAM/KMS permissions, rotation cadence, client credential refresh, and rollback. Exercise reconnects in non-production before turning on rotation. |

## Review sequence

1. Plan the standalone S3 module with an approved non-production source and
   pre-provisioned destinations. Verify bucket ownership and import existing
   notification, replication, or logging configuration before assuming control.
2. Do not share real ARNs, account numbers, or secrets in this public
   repository. Supply environment-specific inputs through the approved
   configuration channel. Have the storage owners review cost and data flow.
3. Once approved, wire one dev source in a separate reviewable change. Test a
   synthetic event, replicated object, and access log delivery as applicable.
   Do not enable replication of old data or deletions by default.
4. For production, validate backup and restore and confirm data residency
   before enabling any new storage flow. Handle GuardDuty and MSK under their
   respective owners. Keep the original checks visible until controls exist.

References: [S3 replication requirements](https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication-requirements.html),
[S3 access logging](https://docs.aws.amazon.com/AmazonS3/latest/userguide/enable-server-access-logging.html),
[GuardDuty delegated administration](https://docs.aws.amazon.com/guardduty/latest/ug/delegated-admin-designate.html),
[MSK credential rotation](https://docs.aws.amazon.com/msk/latest/developerguide/msk-password-rotation.html).
