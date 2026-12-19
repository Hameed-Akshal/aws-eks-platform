# Private Runner Bootstrap

The Linux setup guide and dry-run preflight are in
[`runner/linux/README.md`](../runner/linux/README.md) and
[`runner/linux/preflight.sh`](../runner/linux/preflight.sh).
The complete EC2 setup is [`runner/linux/ec2-setup.md`](../runner/linux/ec2-setup.md).

WarpBuild may provide the Linux runner when private VPC connectivity, private DNS, restricted
runner groups, required labels, and short-lived AWS access are configured. Confirm those
capabilities before using it for stage/prod workflows.

## Runner Mode Toggle

Dev cluster-facing workflows use `ubuntu-latest` against the dev CIDR-restricted public endpoint.
The example `203.0.113.0/26` is documentation-only RFC 5737 space and will not route; replace it
with an approved routable CIDR. Stage/prod workflows always use `self-hosted`, `linux`, `eks-private`.
Set `EKS_PUBLIC_ACCESS_CIDRS_DEV` at runtime; never use `0.0.0.0/0`. Backup/restore verification
remains private-only because it targets stage/prod.

Cluster-facing workflows require a GitHub Actions self-hosted runner with these labels:

```text
self-hosted, linux, eks-private
```

## Required Network Placement

- Place the runner in an environment private subnet or an approved connected runner VPC.
- Permit private DNS resolution and HTTPS access to the EKS private endpoint.
- Permit outbound HTTPS through the environment NAT gateway or approved VPC endpoints.
- Do not expose the runner to inbound internet traffic.
- Keep SSH/admin access through SSM, a bastion, or an approved management path.

## Required Runner Software

- AWS CLI v2
- OpenTofu 1.8.x
- Terragrunt 0.67.x
- Helm 3.16.x
- kubectl 1.35.x
- kubeconform
- Cosign
- Kafka CLI tools for MSK validation
- Velero CLI for backup/restore validation

## Required GitHub Configuration

- Register the runner at the repository or organization level.
- Apply labels exactly: `linux` and `eks-private`.
- Place the runner in a restricted runner group if the organization uses runner groups.
- Do not put long-lived GitHub registration tokens in this repository.
- Configure the runner service to start automatically and update it through the approved patching process.

## Required AWS Configuration

- Allow the runner to assume the scoped workflow roles used by the workflows.
- Allow `eks:DescribeCluster` and EKS authentication for the intended environment.
- Allow only the specific Terraform, deployment, policy, and validation actions needed by each workflow role.
- Use SSM or another approved mechanism for runner administration instead of static SSH keys.

## Preflight Checks

Run these checks on the runner before enabling the workflows:

```bash
aws sts get-caller-identity
aws eks describe-cluster --name dev-demo --region "$AWS_REGION"
kubectl get nodes
terragrunt --version
tofu version
helm version --short
kubectl version --client
```

Then verify the runner is visible in GitHub with all required labels and run the plan workflow before enabling apply/deploy jobs.

After the runner is available, use `runtime-verify.yml` with the appropriate GitHub Environment.
The workflow is read-only except for generating a local kubeconfig and verifies AWS identity,
private endpoint access, nodes, Helm ownership, application rollouts, Kyverno enforcement, and
optionally MSK/Velero metadata.

## Security Constraints

- Do not switch cluster-facing jobs back to `ubuntu-latest` while EKS endpoints are private-only.
- Do not add a public EKS endpoint as a workaround for missing runner connectivity.
- Do not store AWS keys, GitHub registration tokens, kubeconfigs, or application credentials in the repository.
Use `backup-restore-verify.yml` only for stage/prod after confirming the Velero restore window.
It creates a temporary namespace, backs it up, deletes it, restores it, verifies the workload
and ConfigMap, and cleans up the backup and namespace. The runner role needs the same EKS access
as deployment verification; Velero Pod Identity needs access to the configured backup bucket.

## Experiment access

The [lab roadmap](../ROADMAP.md#cloud-native-learning-path) adds no runner labels or permissions. For a future
private test endpoint, verify DNS and connectivity from a trusted workload
before enabling traffic. Keep load generation off the deployment runner.
