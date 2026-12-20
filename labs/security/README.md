# Local Kubernetes security checks

These checks need no AWS credentials. CI runs them and includes the findings
in the job logs and summary.

| Tool | What it checks |
|---|---|
| Kubescape 4.0.23 | NSA framework findings from the rendered Helm chart in default, local, Rollouts and Gateway profiles |
| kube-bench 0.17.0 | CIS sections 1–5 inside a single disposable Kind control-plane node, using the profile mapped to its Kubernetes version |

Both tools report findings. CI fails for scanner errors or incomplete
reports. A green job confirms the scan ran successfully. Review failed
controls, warnings and informational checks before drawing conclusions.
Kubescape evaluates resource kinds supported by the selected framework. Its
reported resource count can be smaller than the Helm render, especially for
Rollout and Gateway API resources.

## Run locally

Use Helm 3, Python 3, curl and shasum. For kube-bench, start Docker and install
Kind v0.31.0. Run from the root of the checkout.

```sh
bash labs/security/scan-manifests.sh
bash labs/security/bench-kind.sh
```

The scripts verify release digests and save JSON under
`labs/security/results/`. Kubescape fetches current public framework data
and scans local files. It does not submit results. kube-bench runs inside
the `color-app-cis` node container and does not mount workstation paths into
a Kubernetes Pod. The script deletes the cluster when it exits and refuses
to reuse an existing cluster with the same name.

## Interpret the CIS report

| Result | How to read it |
|---|---|
| Pass | The node configuration met the automated check. |
| Fail | The check failed or the scanner could not verify a scored requirement. Review the evidence. |
| Warn | The check needs manual review or could not verify a non-scored requirement. |
| Info | An informational result. Review it where relevant to the lab. |

Sections cover the control plane (1), etcd (2), control-plane configuration
(3), node configuration (4), and Kubernetes policy guidance (5).
The one Kind node runs both control-plane and worker components. It does
not cover separate worker hosts, cloud IAM and networking, or managed EKS
control-plane settings. Where the Kubernetes version selects CIS 2.0,
the results refer to the generic Kubernetes profile for that version.

[Feature specification](../../specs/005-kubernetes-security/spec.md) ·
[Plan](../../specs/005-kubernetes-security/plan.md) ·
[Kubescape scanning](https://kubescape.io/docs/scanning/) ·
[kube-bench documentation](https://github.com/aquasecurity/kube-bench/blob/main/docs/running.md)
