# Linux Private GitHub Runner

See [`ec2-setup.md`](ec2-setup.md) for the complete EC2 host, network, IAM, registration, and
validation procedure.

Stage/prod cluster-facing workflows require a Linux self-hosted runner with labels:

```text
self-hosted, linux, eks-private
```

WarpBuild is supported when its private networking mode provides the required AWS VPC routing
and private DNS. The provider does not replace the networking requirement.

## Host Requirements

- Linux x86_64 host in a private subnet or approved connected runner VPC
- Private DNS resolution and routing to the EKS private endpoint
- HTTPS egress to GitHub and required AWS APIs
- No inbound internet access
- SSM or another approved management path

Install the documented toolchain:

- AWS CLI v2
- OpenTofu 1.8.x
- Terragrunt 0.67.x
- Helm 3.16.x
- kubectl 1.35.x
- jq, Kafka CLI tools, and Velero CLI

## Dry Run

The preflight script only inspects the host. It does not install software, register a runner,
assume an AWS role, or change the host:

```bash
chmod +x runner/linux/preflight.sh
./runner/linux/preflight.sh
```

## GitHub Registration

1. Open repository or organization **Settings -> Actions -> Runners -> New self-hosted runner**.
2. Select Linux/x64 and follow GitHub's current download/checksum instructions.
3. Use a short-lived registration token; never commit or persist it in this repository.
4. Configure labels exactly: `self-hosted`, `linux`, `eks-private`.
5. Install the runner as a service using GitHub's generated `svc.sh` instructions.
6. Use a restricted runner group if organization policy requires it.

## AWS and Network

Prefer an EC2 instance profile or another approved short-lived credential mechanism. Do not store
AWS access keys on the runner. The scoped workflow roles must provide only the operations required
by each workflow.

The runner must reach the private EKS API and AWS STS, EKS, ECR, CloudWatch Logs, Secrets Manager,
MSK, and S3 endpoints over approved private/NAT paths.

### WarpBuild Checklist

- Use WarpBuild private VPC-connected mode.
- Confirm private DNS resolution for the EKS endpoint.
- Confirm HTTPS routes/security groups to EKS and required AWS APIs.
- Configure labels exactly: `self-hosted`, `linux`, `eks-private`.
- Use approved short-lived AWS role/OIDC access; never static AWS keys.
- Restrict the runner group to this repository and approved environments.
- Run `preflight.sh` before enabling cluster-facing workflows.

Validate after setup:

```bash
aws sts get-caller-identity
aws eks describe-cluster --name dev-demo --region "$AWS_REGION"
kubectl get nodes
```

## Workflow Order

Run these after the runner is online:

1. `terragrunt-plan.yml`
2. `terraform-policy.yml`
3. `runtime-verify.yml`
4. `security-services-verify.yml`
5. `backup-restore-verify.yml` for stage/prod
6. `msk-verify.yml` only where MSK is enabled

Do not enable production apply/deploy until plan and runtime verification succeed in dev/stage.

## Future lab diagnostics

For [private lab endpoints](../../ROADMAP.md#cloud-native-learning-path), record DNS resolution, TLS trust and
reachability separately from application latency. A saturated runner can
distort k6 results. Use a separate, resource-limited load generator.
