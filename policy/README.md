# Terraform Plan Policy

`terraform_plan.rego` contains organization guardrails for Terraform/OpenTofu plan JSON.

Current rules reject plans that:

- Enable public EKS API access outside the approved dev test profile
- Allow `0.0.0.0/0` security-group ingress
- Enable S3 `force_destroy`
- Use mutable ECR image tags
- Omit EKS Secrets encryption
- Disable VPC DNS support

## Local Usage

Convert a plan to JSON before evaluating it:

```bash
tofu show -json tfplan > /tmp/tfplan.json
conftest test /tmp/tfplan.json --policy policy
```

`terraform-policy.yml` generates machine-readable plan JSON for each environment, evaluates every
generated plan with Conftest, and uploads the JSON artifacts. The human-readable Terragrunt plan
comment remains useful for review but is not a substitute for policy evaluation.
