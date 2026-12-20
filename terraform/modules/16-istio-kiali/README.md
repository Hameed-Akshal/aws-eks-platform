# LAB-002 · Istio and Kiali

Use this lab to answer two questions. How much latency does enrollment add
to the same three requests? Does the observed traffic match the configured
split while the proxy connections use mutual TLS?

## Choose the environment

| Environment | Default | When enabled |
|---|---|---|
| Dev | off | Start here on a dedicated test cluster. Kiali is selected for mesh mode. |
| Stage | off | Repeat only on an isolated cluster during an agreed test window. |
| Prod | off | Active modes fail the plan. No lab workloads or dashboard. |

Edit one [environment file](../../live/dev/env.hcl) at a time. The
[Terragrunt unit](../../live/_envcommon/istio-kiali.hcl) loads the tracked
color pages. It has its own state. Apply each change from that environment's
`istio-kiali` directory after reviewing the plan.

| `mesh_lab_mode` | What runs |
|---|---|
| `off` | No managed releases or lab namespace. Switching back removes the lab. |
| `baseline` | Istio base and istiod plus four unmeshed nginx pods. The client sends /split to green. |
| `mesh` | The same pods roll with Envoy. Strict mTLS, a client identity policy and weighted routing take effect. |

`mesh_weights` takes whole percentages totaling 100. The default is green 70,
red 20 and yellow 10. Set `mesh_kiali = false` to omit the dashboard.
Kiali requires `enable_kube_prometheus_stack = true`. With monitoring enabled
a PodMonitor scrapes Envoy on port 15090. Check the Prometheus release
label and namespace if you customized the add-on.

## Before enabling

- Verify the AWS account and `kubectl config current-context`. Use a disposable
  EKS cluster with the node group and add-ons ready. Check compatibility with
  Istio 1.32.2 and Kiali 2.36.1 and allow registry access.
- The base chart installs cluster-wide CRDs and istiod registers webhooks.
  Use a cluster without an existing Istio installation, Kiali or a shared
  `istio-system` or `mesh-lab` namespace. Discovery is limited to those two
  namespaces. No gateway, ingress, DNS or VPC CNI changes are required.
- Confirm admission allows Istio's init container to configure networking
  (NET_ADMIN and NET_RAW). Stop if blocked. Keep the application's restricted
  security settings intact. Confirm NetworkPolicy enforcement and capacity
  for four sidecars. Use the default cluster.local trust domain and DNS suffix.
- Agree on a traffic budget and stop threshold. Never point the tunnel at
  production. This measures a port-forward and lab proxy as well as the mesh.
  Keep results separate from the application SLO.

## Run and compare

1. Set `mesh_lab_mode = "baseline"`. From the repository root run the following
   for dev. Repeat the plan and apply after each later edit.

   ```sh
   (cd terraform/live/dev/istio-kiali && terragrunt plan && terragrunt apply)
   kubectl -n mesh-lab get pods
   kubectl -n mesh-lab port-forward deploy/mesh-client 18080:8080
   ```

2. In another terminal run the [k6 runner](../../../labs/k6/README.md).
   Confirm all three titles and HTTP statuses pass.

   ```sh
   python3 labs/k6/run.py --mesh-lab --report /tmp/before.json
   ```

3. Stop the tunnel. Set `mesh_lab_mode = "mesh"` and apply. Wait for all
   four deployments to roll and verify the proxies are synchronized with
   `istioctl proxy-status`. Restart the same tunnel. Keep the first run's
   settings unchanged. Run the separate split test only within budget.

   ```sh
   python3 labs/k6/run.py --mesh-lab --report /tmp/after.json
   python3 labs/k6/run.py --mesh-lab --split --rate 10 --seconds 60 --report /tmp/split.json
   ```

   Compare p95, failures and throughput before and after. The split test
   counts valid page titles. Compare the observed percentages to 70/20/10
   over multiple runs. Sampling varies and a passing k6 result checks errors
   and latency only. Stop on failures or unexpected impact.

4. Run `kubectl -n istio-system port-forward svc/kiali 20001:20001`.
   Open [Kiali](http://127.0.0.1:20001/kiali/) with an approved short-lived
   Kubernetes token for a viewer with access to the lab. Keep tokens out of
   files and logs. Select `mesh-lab` in the graph and inspect the three edges
   from mesh-client. Kiali uses token login, view-only mode and namespace
   selectors. Its chart also reads cluster metadata.

5. Check Prometheus targets and run this query over a window containing only
   the split run. Allow two scrapes before reading it.

   ```promql
   sum by (destination_workload, connection_security_policy) (
     increase(istio_requests_total{reporter="destination",destination_workload_namespace="mesh-lab",source_workload="mesh-client"}[5m])
   )
   ```

   Expect `mutual_tls` on every backend. Missing samples do not prove encryption.
   Compare shares with k6. Prometheus extrapolates counts across the window.
   Record the results in [next steps](../../../nextsteps.md).

## Roll back

Set `mesh_weights = { green = 100, red = 0, yellow = 0 }` and apply.
Repeat the split test and confirm only green. Switch to `baseline` and apply.
Restart the tunnel after the rollout, verify one container per pod and repeat
the three-path test. Verify the original color ingress independently.
Stop both tunnels, restore the default weights and apply `off`. Review
remaining CRDs and the Helm-created system namespace before retiring the
cluster. Never delete shared resources. Disabling this unit removes data in
its dedicated lab namespace.
