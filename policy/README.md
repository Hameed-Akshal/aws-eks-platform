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

## Lab controls

The current plan rules do not bound k6 request rates, validate Istio route
weights or limit Chaos Mesh selectors. The [recovery lab](../terraform/modules/18-chaos-mesh/README.md) uses a Kubernetes admission policy and a fixed runner selector. For all [experiments](../ROADMAP.md#cloud-native-learning-path),
review rendered Kubernetes resources and test limits separately. Include a
negative test that rejects selectors outside the lab namespace.
