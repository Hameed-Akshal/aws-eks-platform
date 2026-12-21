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
realm and waits for both services. Keycloak and Grafana use ClusterIP
Services and temporary loopback port forwards. Grafana exchanges the
authorization code over the cluster network and maps Keycloak groups to
Grafana roles. The client requires PKCE. The script removes both forwards,
the cluster and the temporary credentials on exit. After a forced
interruption, remove a leftover cluster with
`kind delete cluster --name color-app-keycloak`.

## Expected results

| Identity | Verified outcome |
|---|---|
| Editor | Grafana maps the Keycloak group to Editor and allows saving a dashboard. |
| Viewer | Grafana maps the group to Viewer. A dashboard creation attempt returns HTTP 403. |
| User outside the approved groups | Keycloak authenticates the user and issues an authorization code. Grafana rejects the session. |
| Anonymous client | Grafana returns HTTP 401 for user and dashboard API requests. |

This lab uses Keycloak development mode and loopback HTTP. For shared
environments, use the [monitoring access guide](../../docs/monitoring-access.md)
for private DNS, TLS, real IdP approval and network acceptance checks.
