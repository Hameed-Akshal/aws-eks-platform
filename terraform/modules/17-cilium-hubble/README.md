# LAB-003 · Cilium and Hubble on disposable EKS

Use this lab to see why one HTTP client reaches a Service and another times
out. Cilium enforces the Kubernetes NetworkPolicy. Hubble shows the verdict
for each source pod, destination pod and port.

**Use a fresh disposable cluster.** Cilium changes networking on every node.
This module installs software on an existing test cluster. It does not
provision that cluster. Never repurpose a shared cluster by tagging it.
Keep runners, Istio, application data and production workloads elsewhere.

## Choose the target

| Settings file | Required EKS name | Default | Intended use |
|---|---|---|---|
| [Dev](../../live/dev/env.hcl) | dev-lab-003 | off | First experiment |
| [Stage](../../live/stage/env.hcl) | stage-lab-003 | off | Repeat after dev recovery |
| [Prod](../../live/prod/env.hcl) | None | off | Active modes rejected |

Change only the selected environment's settings. The [lab units](../../labs)
are separate from live run-all and have their own state key under
`labs/<environment>/cilium-hubble/`. Use the existing account and regional
state backend. Set `network_lab_ui = false` unless explicitly testing the UI.

| network_lab_mode | Result |
|---|---|
| off | No cluster lookup or releases on a fresh stack |
| cilium | Install Cilium 1.20.6 and the flow-lab workloads and policies |
| hubble | Also enable agent telemetry and Hubble Relay. Optional UI with network_lab_ui enabled |

## What changes on the nodes

The [AWS VPC CNI chaining configuration](https://docs.cilium.io/en/stable/installation/cni-chaining-aws-cni/)
keeps aws-node responsible for ENIs and VPC pod addresses. AWS retains SNAT
and kube-proxy retains Service translation. Cilium runs second with native
routing, nonexclusive CNI configuration and IPv4 masquerading disabled.
It enforces L3/L4 policy on selected pods. The lab disables Cilium's L7
proxy and Envoy. There is no Istio injection or application ingress change.
Chaining here does not establish compatibility with Istio. Validate that
combination separately before any shared rollout.

The flow-lab namespace enforces restricted Pod Security. Its clients have
no inbound access. Only the allowed client can connect to server on TCP
8080. Hubble observes network decisions. The separate HTTP check confirms
the response. Flow metadata can be sensitive. Relay uses mutual TLS to
agents. Relay and UI are ClusterIP services with ingress policies in
kube-system. Use only local port-forwards for client access.

## Prepare and run

1. Prepare a disposable IPv4 EKS cluster in the configured AWS account and
   region with the exact name above and EKS cluster tag `DisposableLab=LAB-003`.
   Use two or more compatible Linux EC2 nodes with eBPF support, a working
   AWS VPC CNI, kube-proxy and CoreDNS. Verify subnet IP capacity, image
   access and node connectivity including Hubble peer TCP 4244. Do not
   expose this port publicly. Use no other network policy engine. Check the
   aws-node configuration for AWS policy enforcement before proceeding.
   Provision a fresh lab with it disabled if necessary.
2. Record the [upgrade readiness details](../../../docs/eks-upgrade-readiness.md),
   existing policies, pod IPs, DNS resolution and a known successful HTTP
   Service request. Save the original cluster creation configuration.
   Stop if the baseline is unhealthy. Install AWS CLI, kubectl, Terraform,
   Terragrunt and the Cilium and Hubble CLIs. In a dedicated terminal use
   a separate kubeconfig. These examples assume dev in us-east-2.

   ```sh
   export KUBECONFIG="$(mktemp -d)/lab-config"
   aws eks update-kubeconfig --name dev-lab-003 --region us-east-2
   kubectl get nodes -o wide
   kubectl get pods -A -o wide
   kubectl get networkpolicy -A
   python3 terraform/modules/17-cilium-hubble/verify.py dev --region us-east-2 --preflight
   ```

3. Set `network_lab_mode = "cilium"` in dev. From the repository root run
   the commands below. Review the plan before approving. Expect two Helm
   releases and one namespace. The apply hook verifies the endpoint, cluster
   tag, readiness of aws-node and kube-proxy and checks for an AWS policy
   agent. Use the same AWS identity for Terraform and the CLI.

   ```sh
   (cd terraform/labs/dev/cilium-hubble && terragrunt plan && terragrunt apply)
   cilium status --wait
   kubectl -n flow-lab get pods -o wide
   kubectl -n flow-lab get ciliumendpoints
   ```

   Pods created before chaining may lack a Cilium endpoint. Recreate only
   disposable test workloads if needed. Check all three lab endpoints and
   compare IPs, DNS and Service routing with the baseline before continuing.
4. Switch to `network_lab_mode = "hubble"`. Optionally set
   `network_lab_ui = true`. Repeat the plan, apply and status checks. Wait
   for Relay and confirm its pod and any UI pod have Cilium endpoints.
   Start the tunnel in the same terminal.

   ```sh
   kubectl -n kube-system port-forward svc/hubble-relay 4245:80
   ```

5. In a second terminal use the same temporary KUBECONFIG path and AWS
   profile. Run these commands from the repository root with clocks synced.

   ```sh
   hubble status --server 127.0.0.1:4245
   python3 terraform/modules/17-cilium-hubble/verify.py dev --region us-east-2
   ```

   The verifier checks both DNS answers, HTTP 200 from allowed, a bounded
   curl timeout from denied and matching recent FORWARDED and policy
   DROPPED flows. Missing evidence fails the test. For the optional UI run
   `kubectl -n kube-system port-forward svc/hubble-ui 12000:80` and select
   flow-lab at [localhost](http://127.0.0.1:12000). Record versions, IPs,
   verdicts and recovery results in [next steps](../../../nextsteps.md).

## Stop and recover

Stop on DNS failures, missing addresses, broken Service routing or any
unexpected access. End tunnels and preserve only the necessary evidence.
With a healthy API and **the active mode still selected**, review
`terragrunt plan -destroy` then run `terragrunt destroy` in the dedicated
lab unit. Changing to off first disconnects the providers. Uninstalling a
chart alone cannot restore node networking. Retire the disposable nodes
and cluster using the original provisioning workflow. If networking is
broken, prioritize cluster recreation and reconcile only the dedicated
lab state with its owner. Never remove CNI files manually on shared nodes.

Reset mode to off and UI to false. Recreate the disposable cluster from
the original AWS VPC CNI configuration and repeat IP, DNS and Service
checks before declaring recovery. Retire unused test infrastructure.
