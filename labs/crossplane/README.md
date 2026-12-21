# Crossplane self-service ConfigMaps on Kind

Use this lab to request a Kubernetes ConfigMap without giving the requester
direct write access to ConfigMaps. It uses Crossplane 2.5.0 to compose native
Kubernetes resources. No cloud provider or AWS account is required.

| Resource | Role |
|---|---|
| `ConfigMapRequest` | Namespaced API with a required `spec.message` string of 1–256 characters |
| `local-configmap` Composition | Copies the request name and message into a ConfigMap in the same namespace |
| `requester` ServiceAccount | Creates, updates and deletes requests through a namespace Role |

## Verify the lifecycle

Start Docker and install the tools from the [Kind lab](../kind/README.md).
From the repository root run

```sh
bash labs/crossplane/lab.sh up
```

The script creates `color-app-crossplane`, verifies the Crossplane chart
checksum, and installs a digest-pinned pipeline function. It uses a
temporary kubeconfig and refuses to reuse an existing lab cluster.

The drill impersonates the requester and verifies these outcomes.

1. **Create** produces an owned ConfigMap with the initial message.
2. **Update** changes the message and preserves the ConfigMap UID.
3. **Delete** removes the request and its ConfigMap.

The lab administrator inspects the ConfigMap. The requester can mutate
only requests through the supplied Role. CI runs the same drill and removes
its cluster on exit.

To inspect the API after the drill, create a temporary kubeconfig and
query the generated resource definition.

```sh
config=$(mktemp)
kind get kubeconfig --name color-app-crossplane > "$config"
kubectl --kubeconfig "$config" get crd configmaprequests.platform.example.org
rm "$config"
```

Remove the disposable cluster with `bash labs/crossplane/lab.sh down`.

[Spec](../../specs/010-crossplane/spec.md) ·
[Plan](../../specs/010-crossplane/plan.md) ·
[Tasks](../../specs/010-crossplane/tasks.md)
