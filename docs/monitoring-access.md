# Grafana and Prometheus access

## Current configuration

Dev, stage and prod set `enable_monitoring_ingress` and
`enable_grafana_sso` to `false`. The
[add-ons module](../terraform/modules/05-addons/main.tf) renders an ingress
when the monitoring toggle and a hostname are set. The HTTPS redirect
annotation alone supplies neither a certificate nor access control. Grafana's
optional Generic OAuth settings apply to Grafana. Prometheus has its own
HTTP API and needs a separate access boundary.

## Operator access

Use an authorized Kubernetes context reachable from your workstation or
approved private access path. Discover the stack's services and ports before
forwarding. Choose one service and run its forward in a dedicated terminal.
Use the Grafana service port for Grafana, which is often 80, and verify the
Prometheus service port, which is usually 9090.

```bash
kubectl --context "$MONITORING_CONTEXT" -n "$MONITORING_NAMESPACE" get services
kubectl --context "$MONITORING_CONTEXT" -n "$MONITORING_NAMESPACE" auth can-i create pods --subresource=portforward
kubectl --context "$MONITORING_CONTEXT" -n "$MONITORING_NAMESPACE" port-forward --address 127.0.0.1 "service/${GRAFANA_SERVICE}" "3000:${GRAFANA_SERVICE_PORT}"
kubectl --context "$MONITORING_CONTEXT" -n "$MONITORING_NAMESPACE" port-forward --address 127.0.0.1 "service/${PROMETHEUS_SERVICE}" "9090:${PROMETHEUS_SERVICE_PORT}"
```

Open Grafana at `http://127.0.0.1:3000` and sign in with an approved account.
Use `http://127.0.0.1:9090` for operator troubleshooting, then stop the forward.
Access to the port-forward subresource grants a direct path to pods, so
scope the grant to authorized operators and the monitoring namespace.
[Kubernetes port forwarding and RBAC](https://kubernetes.io/docs/tasks/access-application-cluster/port-forward-access-application-cluster/)

## Proposed shared access

Use Grafana as the dashboard entry point behind private DNS, TLS and an
approved identity provider. Map approved IdP groups to Grafana roles with
Viewer as the ordinary dashboard role. Disable anonymous access, restrict
login with `allowed_groups` and `groups_attribute_path`, and use strict
role mapping to reject users without a mapped role. Review the callback URL, group claims and
break-glass access before enabling ingress. Keep Prometheus on its
internal Service for data sources and approved operators. If direct shared
Prometheus access becomes necessary, review a separate authenticated
private route and keep its administrative and lifecycle endpoints disabled.
[Grafana Generic OAuth](https://grafana.com/docs/grafana/latest/setup-grafana/configure-access/configure-authentication/generic-oauth/) ·
[Prometheus security model](https://prometheus.io/docs/operating/security/)

## Acceptance checks

The [Keycloak lab](../labs/keycloak/README.md) exercises the Grafana sign-in
and role cases on disposable Kind. The Viewer can read the shared lab
dashboard and cannot edit it. The Editor can create and edit dashboards.
Repeat the checks with the approved IdP and real dashboard folders.

| Check | Prepare or exercise without AWS | Verify in the approved target |
|---|---|---|
| Private defaults | Inspect the environment toggles and rendered values. Confirm there are no monitoring ingresses or externally exposed monitoring Services in the candidate manifests. | Check live Ingress and Service objects, private DNS and load balancer visibility. An unapproved network cannot connect to either endpoint. |
| Operator access | Run the [Kind RBAC check](../labs/keycloak/README.md#kubernetes-operator-access). It exercises an operator forward on IPv4 loopback and requires a Kubernetes authorization denial for the observer. | Repeat with real operator identities and confirm access requires an approved path to the cluster API. |
| Grafana sign-in and roles | With a disposable IdP, exercise a Viewer, an operator with an explicitly granted role, an authenticated user outside the approved groups, and an unauthenticated browser. The Viewer can read dashboards and cannot edit them. The other cases match the role or denial expected. | Repeat with the approved IdP, real group claims and private hostname. Check the certificate, HTTP-to-HTTPS redirect and callback over TLS. |
| Prometheus API | Run the [Kind Prometheus isolation check](../labs/keycloak/README.md#prometheus-api-isolation). It verifies a Grafana query, rejects an anonymous proxy request, checks for external endpoints and confirms the admin and lifecycle flags are disabled. | Confirm Grafana can query Prometheus and unapproved clients cannot reach its UI or API directly. |

No IdP or network design is approved in this change. Record the approved
identities, network path and redacted positive and negative test outcomes
in [SEC-007](../nextsteps.md#active-and-blocked) before enabling ingress.
