# LAB-004 · Chaos Mesh recovery drill

Can the color pages keep serving traffic while one of two disposable replicas
is unavailable? The lab uses the [Chaos Mesh Pod Failure experiment](https://chaos-mesh.org/docs/simulate-pod-chaos-on-kubernetes/)
for ten seconds and measures HTTP failures, latency and readiness recovery.

## Start without AWS

Run these commands from the repository root with Python 3 and Helm 3.

```sh
python3 -B labs/chaos/drill.py
python3 -B labs/chaos/test_drill.py
helm template recovery terraform/modules/18-chaos-mesh/chart -n chaos-lab --set ready=true
```

The first command prints the proposed PodChaos object. The tests simulate
cluster responses. Rendering the chart creates no experiment. Do not pipe
the preview into kubectl. Stop here if you have no AWS account.

## Pick one environment

| Environment file | Dedicated EKS cluster | Default | Intended use |
|---|---|---|---|
| [Dev](../../live/dev/env.hcl) | dev-lab-004 | off | First rehearsal |
| [Stage](../../live/stage/env.hcl) | stage-lab-004 | off | Repeat only after documented dev recovery |
| [Prod](../../live/prod/env.hcl) | None | off | Active modes fail planning |

Edit `chaos_lab_mode` in one file. The [lab unit](../../labs/chaos-mesh.hcl)
has separate state under `labs/<environment>/chaos-mesh/` and runs outside
live run-all. It expects an existing disposable cluster.

| Mode | Resources |
|---|---|
| `off` | No cluster lookup or resources on an empty stack |
| `baseline` | Restricted chaos-lab namespace, one client, two targets, a private Service and network policies |
| `ready` | Baseline plus Chaos Mesh 2.8.10, a namespace Role and admission rules. No fault starts on apply. |

## Prepare for a live drill

1. Complete the [AWS prerequisites](../../../docs/aws-prerequisites.md).
   Use a fresh disposable EKS cluster in the configured account in us-east-2
   with the exact name above and EKS tag `DisposableLab=LAB-004`. Use
   Kubernetes 1.35 with ValidatingAdmissionPolicy enabled, Linux containerd
   nodes and enforced NetworkPolicy. Label dedicated test nodes `lab-004=true`.
   Never relabel a shared cluster, runner, production node or platform service.
2. Review the blast radius. The chart installs CRDs, admission webhooks,
   cluster RBAC and a privileged daemon with containerd access on labeled
   nodes. The controller targets chaos-lab only. The dashboard and DNS
   server are disabled. Use a cluster without an existing Chaos Mesh
   installation. Keep the controller and test workload off CI runners.
3. Install AWS CLI, kubectl, Terragrunt, OpenTofu and k6 v2.4.0. Confirm
   AWS identity and kubectl context. An administrator installs the lab.
   Map only approved test operators to the Kubernetes group
   `lab-004-operators`. Confirm an independent stop operator can delete
   PodChaos. Reserve local TCP port 18081 and agree on a test window.
4. Set `chaos_lab_mode = "baseline"`. From the repository root review
   and apply the dev plan. Use the corresponding stage path for stage.

   ```sh
   (cd terraform/labs/dev/chaos-mesh && terragrunt plan && terragrunt apply)
   kubectl -n chaos-lab get pods -o wide
   kubectl -n chaos-lab port-forward deployment/client 18081:8080
   ```

   From another terminal run `python3 labs/k6/run.py --chaos-lab`.
   Require three successful color checks and two ready target pods.
   Stop the tunnel. Switch to `ready`, repeat plan and apply, and check
   `kubectl -n chaos-system get pods` with the installer identity.
   Verify the policy binding and operator access before starting.

## Run once and observe

Keep the stop command below available in a second terminal on the same
verified context. The operator must monitor the entire drill. Replace
the operator name with the person responsible for stopping the test.

```sh
python3 -B labs/chaos/drill.py --run dev --confirm-cluster dev-lab-004 --stop-operator "operator-name"
```

The runner checks the cluster name, endpoint and tag, opens its own loopback
tunnel to the client, and requires a clean baseline. The client routes
through the Service so the tunnel survives a target failure. A server dry
run must reject an invalid duration and accept the exact proposed fault.
The only allowed target has both labels `app=target` and `experiment=lab-004`
in chaos-lab. The fixed fault name prevents overlapping runs.

Traffic is capped at three requests per second for 10 seconds before,
30 seconds during and 10 seconds after the drill. The existing k6 gates
include p95 below 500 ms and errors below 5%. The controller requests a
10-second interruption. The runner observes for at most 22 seconds before
cleanup, subject to API timeouts. Stop on loss of both replicas, a failed
load check, unexpected scope or any impact outside the lab.

## Stop and verify

Press Ctrl+C to stop the runner. The runner attempts deletion after a
successful create, including on failure. If interrupted, disconnected or
unsure whether creation succeeded, the stop operator should immediately run

```sh
kubectl -n chaos-lab delete podchaos replica-check --ignore-not-found --timeout=15s
kubectl -n chaos-lab get podchaos
kubectl -n chaos-lab get pods -o wide
```

Require no remaining experiment and both targets ready. Repeat the baseline
port-forward and k6 test after any abort. If recovery stalls, keep the
controller running for reconciliation. Do not remove finalizers or uninstall
the controller while a fault is active. Retire the disposable cluster if
recovery cannot be verified.

The printed evidence directory holds baseline, during and after JSON
reports plus a UTC timeline. Record the following in [next steps](../../../nextsteps.md).

| Evidence | What to record |
|---|---|
| Traffic | Requests, errors and p95 per color for each phase |
| Interruption | Creation time, first observed readiness loss and time to two ready replicas |
| Alerting | Local ALERT and CLEAR times. Record independent monitoring delivery and resolution separately, or mark them unverified. |
| Recovery | Empty experiment list, two healthy targets and successful final HTTP checks |

A local readiness alert does not verify paging. A missed interruption,
missing report or failed recovery leaves the exercise incomplete.

## Remove the lab

After recovery, change to `baseline` and apply to remove controller resources
and operator access. Review `terragrunt plan -destroy` and run
`terragrunt destroy` in the dedicated lab unit **before setting off**.
Off disconnects the providers. Review retained CRDs and the system namespace,
reset the mode to off and retire the disposable cluster through its original
provisioning process. Never use the normal live environment destroy workflow.
