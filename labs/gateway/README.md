# Gateway API on local Kind

Use one HTTP listener to reach green, red and yellow. The parent Argo CD
Application still generates one `local-color-app` Application. Its chart now
renders the Gateway and HTTPRoute when the local Gateway option is enabled.

| Request with Host colors.local | Backend |
|---|---|
| `/green/index.html` | `green-service:80` |
| `/red/index.html` | `red-service:80` |
| `/yellow/index.html` | `yellow-service:80` |

The bootstrap installs Envoy Gateway 1.10.1 and configures a ClusterIP proxy.
The lab does not use cloud load balancers or a DNS record. Request paths
are forwarded unchanged. An unmatched hostname or path returns HTTP 404.

## Run and verify

Start Docker and follow the [local GitOps prerequisites](../gitops/README.md).
Check out a published commit containing the lab, then run from the repository root.

```sh
bash labs/gitops/lab.sh up --gateway
```

The script creates the dedicated `color-app-gateway` cluster and verifies
both Argo CD Applications sync at the checked-out commit. It then waits for
the Gateway to be Programmed and the HTTPRoute to be accepted with resolved
references. The test uses a temporary loopback port-forward to one listener
and compares each response with its source file. It also checks both 404s.

To inspect routing status, use a temporary kubeconfig.

```sh
config=$(mktemp)
kind get kubeconfig --name color-app-gateway > "$config"
kubectl --kubeconfig "$config" -n color-app-local get gateway,httproute
rm "$config"
```

When finished, delete this lab cluster with
`bash labs/gitops/lab.sh down --gateway`. CI does this on exit.

[Feature specification](../../specs/004-gateway-api/spec.md) ·
[Plan](../../specs/004-gateway-api/plan.md) · [Tasks](../../specs/004-gateway-api/tasks.md)
