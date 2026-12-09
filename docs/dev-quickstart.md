# Set up AWS dev

Use a disposable AWS sandbox. The [Docker demo](../README.md#try-the-app-locally) is the quickest way to see the app without an AWS account. This guide exercises the AWS platform, not the GitHub promotion workflows.

> **Cost warning:** Applying the plan can create an EKS control plane, EC2 nodes, NAT gateway, load balancers, and storage or logging resources. These can incur charges until removed. Review your account and region, have a cleanup plan, and never try this with production credentials.

## 1. Set up a sandbox

- Install AWS CLI v2, OpenTofu `1.8.x`, Terragrunt `0.67.x`, and kubectl compatible with your EKS control plane, plus Helm and Docker if you intend to deploy the demo. Match the authoritative [Kubernetes version-skew guidance](https://kubernetes.io/releases/version-skew-policy/), not an older tool version in a setup note.
- Use an approved AWS role and verify the account with `aws sts get-caller-identity`. Use temporary credentials or AWS SSO.
- Adapt [terraform/live/account.hcl](../terraform/live/account.hcl) and [dev/env.hcl](../terraform/live/dev/env.hcl) to your sandbox account, region, and networking. The checked-in account and domains are examples of this repo's configuration, not portable defaults. Check the region in both the AWS CLI and Terragrunt configuration.
- Use [.env.example](../.env.example) as an inventory. Set a real approved source CIDR in `EKS_PUBLIC_ACCESS_CIDRS_DEV` for public endpoint access; the example CIDR is documentation-only. The normal Terragrunt plan/apply path validates that a value is supplied. Never use a wildcard CIDR. Set `EKS_ADMIN_ACCESS_ARNS_DEV` to approved IAM **role ARNs**; cluster creator admin is disabled. Keep credentials and real private settings out of Git.
- Confirm the [state backend configuration](../terraform/live/terragrunt.hcl), including its S3 bucket and lock table, before initializing. Initialization can bootstrap state resources if they do not exist and the role has permission. If you enable a private-only API, use a runner with VPC access.

## 2. Plan before provisioning

From the repo root:

```bash
aws sts get-caller-identity
cd terraform/live/dev
terragrunt run-all init
terragrunt run-all plan
```

Review planned IAM, networking, account IDs and resources that cost money. On a clean account, a multi-unit plan may depend on mock or not-yet-created outputs. Do not treat that output as a live validation of later units. If a downstream unit cannot plan yet, review and apply approved dependencies first, then replan that unit. Do not upload raw plan JSON to a public PR.

## 3. Apply and verify dev deliberately

For an approved sandbox only, apply the reviewed scope via the [runbook](../CONTRIBUTING.md). Keep the apply interactive and never use unattended auto-approval for a first deployment.

Once the cluster is up, confirm the CLI is pointed at **dev** before running read-only checks. Pass your chosen cluster name and region; the repository configuration names dev `dev-demo` by default.

```bash
aws eks update-kubeconfig --name dev-demo --region us-east-2
kubectl config current-context
kubectl get nodes
kubectl get pods -A
```

For the image and Helm flow, use the [operator guide](operations.md) once CI is working. A successful local Docker run is not proof that image signing, cluster access, or Helm deployment works in AWS.

## 4. Clean up the sandbox

Review the dev destroy plan for the sandbox account and confirm with its owner before execution. Use the [destroy runbook](../CONTRIBUTING.md#destroying), not a shared or production environment. Load balancers, retained ECR images, persistent volumes, backups, and the state bucket or lock table may require separate handling. Verify the account has no unexpected billable resources after teardown; do not delete shared state or backups.
