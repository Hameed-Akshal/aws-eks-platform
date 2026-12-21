# Keycloak and Grafana on Kind

This disposable lab exercises [SEC-007](../../nextsteps.md#active-and-blocked)
using real Grafana sign-in through Keycloak. It uses local containers and
generated test identities. No AWS account, cloud IdP or browser setup is
required.

## Run the lab

Install Docker, Kind v0.31.0, kubectl and Python 3. Start Docker and leave
ports 13000 and 18080 free on loopback. Run from the repository root.

```bash
bash labs/keycloak/lab.sh
```

The script creates the `color-app-keycloak` cluster, imports a disposable
realm and waits for Keycloak, Grafana and Prometheus. Keycloak and Grafana use
ClusterIP Services and temporary loopback port forwards. Grafana exchanges the
authorization code over the cluster network and maps Keycloak groups to
Grafana roles. The client requires PKCE. The script removes both forwards,
the cluster and the temporary credentials on exit. After a forced
interruption, remove a leftover cluster with
`kind delete cluster --name color-app-keycloak`.

## Kubernetes operator access

The lab impersonates two ServiceAccounts in the monitoring namespace.
Both can discover the Grafana Service and its pods. Only the operator
can create `pods/portforward`. The script requires a Kubernetes RBAC
denial for the observer's real port-forward request, then verifies the
operator's forward listens only on `127.0.0.1:13000` and serves the
Grafana requests used below. These identities exercise Kubernetes access
separately from the Keycloak accounts used to sign in to Grafana.

## Prometheus API isolation

Prometheus scrapes itself and is available through a ClusterIP Service.
Grafana uses an internal data source URL and the Viewer queries a real
`up` sample through Grafana's server-side proxy. An anonymous request
through that proxy returns HTTP 401. The lab checks that the Prometheus
admin and lifecycle flags are disabled.

The verification inventories the disposable namespace's Services,
Ingresses and Pods for external routes, node ports and host ports. The
cluster has no Gateway API resources and the script starts no Prometheus
port forward. Together these checks establish the lab's external access
boundary. [Grafana Prometheus data source](https://grafana.com/docs/grafana/latest/datasources/prometheus/configure/) ·
[Prometheus security model](https://prometheus.io/docs/operating/security/)

## Expected results

| Identity | Verified outcome |
|---|---|
| Editor | Grafana maps the Keycloak group to Editor and allows creating and editing the shared dashboard. |
| Viewer | Grafana maps the group to Viewer. Reading the shared dashboard succeeds and attempts to create or edit dashboards return HTTP 403. |
| User outside the approved groups | Keycloak authenticates the user and issues an authorization code. Grafana rejects the session. |
| Anonymous client | Grafana returns HTTP 401 for user and dashboard API requests. |

The verifier reads and edits the shared dashboard through Grafana's
[Dashboard HTTP API](https://grafana.com/docs/grafana/latest/developer-resources/api-reference/http-api/dashboard/).
On the pinned Grafana version, the legacy `/api/dashboards/uid/…` GET
returned HTTP 403 for the same Viewer and dashboard. The current API
returned HTTP 200 for the read and rejected the Viewer edit. The Editor
submits the same edit successfully, and the Viewer can read the result.

This lab uses Keycloak development mode and loopback HTTP. For shared
environments, use the [monitoring access guide](../../docs/monitoring-access.md)
for private DNS, TLS, real IdP approval and network acceptance checks.
