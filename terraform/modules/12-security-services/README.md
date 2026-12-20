# AWS Config delivery bucket encryption

AWS Config remains opt-in. This module does not create a KMS key or change
key ownership. When this module creates the S3 delivery bucket, supply
`AWS_CONFIG_KMS_KEY_ARN_<ENV>` (for example, `AWS_CONFIG_KMS_KEY_ARN_STAGE`)
before enabling AWS Config. Use an enabled symmetric customer-managed key in
the bucket's Region. For an externally managed bucket, omitting the input
leaves its existing delivery configuration unchanged.

Before enabling delivery, have the bucket and key owners review the
[AWS Config S3 policy](https://docs.aws.amazon.com/config/latest/developerguide/s3-bucket-policy.html)
and [KMS policy](https://docs.aws.amazon.com/config/latest/developerguide/s3-kms-key-policy.html).
This module does not add a delivery bucket policy or change an existing key
policy. Confirm permissions and a successful test delivery in a non-production
account before rolling out. This setting covers new deliveries and does not
rewrite previously stored objects. Reusing a key avoids provisioning another
KMS key, but KMS request and S3 storage charges can still apply.
