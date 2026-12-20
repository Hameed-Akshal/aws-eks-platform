# AWS deployment prerequisites

**An AWS account is required for live infrastructure.** If you do not have
one yet, start with the local checks below. Leave AWS roles and access
allowlists unset until you have real, approved values.

## Work without AWS

From the repository root, run whichever checks match your installed tools.
Python 3 runs the sample tests. Terraform checks formatting. Helm 3 renders
the application locally.

```sh
python3 -B -m unittest discover -s tools/eks-readiness
python3 -B tools/updates/test_updates.py
python3 -B labs/chaos/test_drill.py
terraform fmt -check -recursive terraform
helm lint helm/app
helm template color-app helm/app --set imageTag=dev > /dev/null
```

With Docker running, you can also deploy the app using the [Kind lab](../labs/kind/README.md).

You can also run the [k6 loopback exercise](../labs/k6/README.md) and
review the [weekly update report](maintenance-branches.md#weekly-update-report).
These checks do not create AWS resources or verify a live deployment.

## Enable AWS workflows

AWS jobs default to **skipped**. In GitHub open **Settings → Secrets and
variables → Actions → Variables**. Use a repository variable named
`AWS_DEPLOYMENT_ENABLED`. Keep it set to `false` while working without AWS.
An unset value also skips AWS jobs. Check inherited organization variables
before removing an explicit repository override.

| Setting | What runs |
|---|---|
| `false` or unset | Applicable PR checks, local image builds and scans, offline smoke tests, dependency checks and release reports |
| `true` | Also permits cloud jobs under their existing triggers, approvals and branch restrictions |

The switch covers Terragrunt plan, apply and destroy, plan policy, drift,
ECR publishing, app and Helm deployments, policy deployment, runtime
verification, MSK, security services and backup/restore verification.
A workflow can appear in Actions with skipped jobs. A skipped job provides
no evidence of AWS authentication or deployment.

Complete the checklist below before enabling **any** cloud jobs. Then set
the repository variable to `true` for future runs. This also enables
eligible automatic dev deployments on subsequent merges. Stage and prod
still require promotion approvals. Restore `false` to stop future AWS jobs.
Review queued and running jobs separately. The switch does not tear down
resources or prevent local commands from accessing AWS.

While working without an account, skip live Terragrunt initialization,
planning and applying. They use S3 state and DynamoDB locking.

## Before the first dev deployment

1. Obtain access to an AWS account authorized for this lab. Confirm who
   owns costs and cleanup. Review expected EKS, node, NAT and storage costs
   and set a budget before provisioning.
2. Compare your account ID with [account.hcl](../terraform/live/account.hcl)
   and the region with [dev/env.hcl](../terraform/live/dev/env.hcl).
   Review account-specific ARNs, ECR references, domains and state names.
   Treat existing values as configuration to verify. Never deploy to an
   account just because its ID appears in the repository.
3. For local work, install AWS CLI v2 and authenticate with a short-lived
   session. Run `aws sts get-caller-identity` and verify the account and
   role before using Terragrunt. Confirm access to the configured state
   bucket and lock table or permission to bootstrap them.
4. For GitHub Actions, configure AWS IAM OIDC trust for this repository's
   dev environment and a least-privilege dev apply role. Follow the
   [GitHub AWS OIDC guide](https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-aws).
   Local sign-in does not authenticate a GitHub runner.
5. Confirm the runner has an approved route to the EKS API. For public
   dev access, use verified runner egress CIDRs. If the runner has no
   predictable approved address, arrange stable egress or a connected
   runner before applying. Never widen access to `0.0.0.0/0`.

## GitHub configuration

In **Settings → Environments → dev**, configure these environment secrets
for the [dev apply workflow](../.github/workflows/terragrunt-apply.yml).

| Name | Required value |
|---|---|
| `AWS_REGION` | Region matching dev configuration, currently `us-east-2` |
| `AWS_DEV_APPLY_ROLE` | ARN of the approved dev OIDC role in the verified account |
| `EKS_PUBLIC_ACCESS_CIDRS_DEV` | Approved public IPv4 CIDRs for runner egress, separated by commas without spaces |

The [dev apply fix](https://github.com/Hameed-Akshal/aws-eks-platform/pull/22)
adds input validation and forwards the CIDRs to Terragrunt. Verify that
wiring is present on the revision you run. Copying `.env.example` does
not populate GitHub secrets. Its role ARN and example CIDR are placeholders.

The separate [manual plan workflow](../.github/workflows/terragrunt-plan.yml)
uses `AWS_PLAN_ROLE` and `AWS_REGION` outside the dev environment. Provide
them at repository or authorized organization scope. It targets all three
environments and needs [private runners](../.github/private-runner-bootstrap.md)
for stage and prod. Confirm dev CIDR forwarding before running it.

For the first dev plan, export the approved `EKS_PUBLIC_ACCESS_CIDRS_DEV`
in your authenticated local shell and follow [Plan dev](../README.md#plan-dev).
Review the target, costs, changes and rollback plan before approving a merge.
Verify the actual **Apply dev** result separately from PR checks.
