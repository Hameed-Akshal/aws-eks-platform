# EC2 Private Runner Setup

This guide covers a Linux EC2 host for stage/prod GitHub Actions. It is documentation-first
because account, VPC, AMI, runner group, and registration-token values are organization-specific.

## Required Decisions

```text
AWS account: <account-id>
AWS region: <region>
VPC ID: <vpc-id>
Private subnet ID: <private-subnet-id>
Security group ID: <runner-security-group-id>
Approved Linux AMI ID: <ami-id>
Instance type: <instance-type>
GitHub repository: <org>/<repo>
Runner group: <restricted-runner-group>
```

Use a private subnet, no public IP, IMDSv2, encrypted root volume, SSM administration, and no
inbound internet access.

## Network and IAM

Permit HTTPS egress to GitHub and required AWS APIs, private DNS/routing to EKS, and no public
SSH. Use an instance profile with `AmazonSSMManagedInstanceCore` and host-only permissions; do
not install static AWS keys. Workflows assume scoped roles:

```text
AWS_PLAN_ROLE, AWS_DEV_APPLY_ROLE, AWS_STAGE_APPLY_ROLE,
AWS_PROD_APPLY_ROLE, AWS_DEPLOY_ROLE, AWS_DESTROY_ROLE
```

## Install and Register

Install AWS CLI v2, OpenTofu 1.8.x, Terragrunt 0.67.x, Helm 3.16.x, kubectl 1.35.x, jq, Conftest,
Cosign, Kafka CLI tools, and Velero CLI. Run the dry-run preflight:

```bash
chmod +x runner/linux/preflight.sh
./runner/linux/preflight.sh
```

Register through GitHub **Settings -> Actions -> Runners -> New self-hosted runner**, select Linux
x64, use a short-lived token, and apply labels:

```text
self-hosted, linux, eks-private
```

Install the runner service using GitHub's generated `svc.sh` commands. Never commit or persist the
registration token.

## Validation

```bash
aws sts get-caller-identity
aws eks describe-cluster --name stage-demo --region "$AWS_REGION"
kubectl get nodes
terragrunt --version
helm version --short
kubectl version --client
```

After [enabling AWS workflows](../../docs/aws-prerequisites.md#enable-aws-workflows), run workflows in order: `terragrunt-plan.yml`, `terraform-policy.yml`, `runtime-verify.yml`,
`security-services-verify.yml`, `backup-restore-verify.yml`, and `msk-verify.yml` when MSK is enabled.

## Network experiment isolation

Keep the EC2 runner outside the [Cilium evaluation cluster](../../ROADMAP.md#cloud-native-learning-path). Preserve
an independent management path during rollback. No additional inbound
ports, instance permissions or fault injection agents are needed for this roadmap.
