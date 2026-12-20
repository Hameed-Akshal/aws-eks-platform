# Feature specification · Local Kubernetes security checks

## User story

As a platform contributor, I can inspect Kubernetes manifest findings and
Kind node benchmark results before I have access to an AWS account.

## Requirements

- Scan the rendered application chart in default, local, Rollouts and
  Gateway modes using Kubescape.
- Run kube-bench on a dedicated, disposable Kind control-plane node.
- Report findings without hiding known lab deviations or claiming EKS
  compliance. Fail CI if scanners cannot run or return incomplete results.

## Acceptance criteria

1. CI runs Kubescape on all four renders and summarizes failed controls.
2. kube-bench reports the control plane, etcd, node and policy sections for
   the Kubernetes version used by the Kind node.
3. Reports distinguish pass, fail, warning and informational findings.
4. The Kind cluster is removed on exit and local JSON reports remain available.
