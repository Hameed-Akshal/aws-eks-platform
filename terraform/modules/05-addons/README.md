# Velero backup encryption

The Velero S3 bucket uses SSE-KMS. If `storage_kms_key_arn` is configured,
the module reuses that key; otherwise, enabling Velero creates a rotating key
protected against Terraform deletion. If Velero is disabled, no key or bucket
is created. A previously created key must be deliberately retained or
migrated before disabling Velero or switching keys, so existing backups remain
readable.

The Velero IRSA role gets `kms:GenerateDataKey` and `kms:Decrypt` only for the
backup key, via S3, with encryption context limited to this bucket or its
`backups/` objects. An externally owned KMS key must also permit this role in
its key policy. The default encryption change affects new writes and does not
rewrite or re-encrypt existing backups.

Before a stage or production rollout, review the plan for unexpected
replacements, approve recurring KMS charges if a new key is needed, and confirm
a non-production backup and restore of both new and pre-existing objects.
Do not delete or disable any key needed by retained backups.

Cross-region replication, access logging, and bucket events still require
approved destinations, retention, key policies, and routing. They are not
enabled by this change.
