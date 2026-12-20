# EKS Upgrade Readiness report

The manual **PR deployment smoke** workflow and PR checks render a sample
readiness report in the Actions summary. It uses synthetic data only and has no
AWS role, cluster connection, upgrade command, or write permissions.

The CLI can also read exports captured separately by an operator with
`eks:DescribeCluster` and `eks:ListInsights` permissions on the approved dev
cluster. Do not put live exports in this repository. The CLI paginates by default.

```sh
aws eks describe-cluster --name "$CLUSTER" --region "$AWS_REGION" --output json > cluster.json
aws eks list-insights --cluster-name "$CLUSTER" --region "$AWS_REGION" --output json > insights.json
python3 tools/eks-readiness/report.py --cluster cluster.json --insights insights.json --target 1.36
```

Choose the next Kubernetes minor version, not a fixed target for every cluster.
Only matching Upgrade Readiness insights count. Errors block the report;
warnings, unknown/stale timestamps, or a non-active cluster require review.
An empty result is insufficient evidence. The 48-hour freshness limit is a
local reporting guard, not an AWS cutoff. A passing report still requires a
review of nodes, add-ons, workloads and rollback steps.

Run fixture tests with `python3 -m unittest discover -s tools/eks-readiness`.

Source: [Amazon EKS cluster insights](https://docs.aws.amazon.com/eks/latest/userguide/cluster-insights.html).

## Networking checks

Before LAB-002 or [LAB-003](../terraform/modules/17-cilium-hubble/README.md), record Kubernetes, node kernel, VPC CNI,
mesh and network agent versions for the candidate upgrade. Verify the
combination in a disposable cluster with DNS, mTLS and policy tests. The
current sample report does not perform these checks.
