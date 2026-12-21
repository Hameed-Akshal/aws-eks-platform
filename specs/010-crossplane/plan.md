# Implementation plan · Local self-service ConfigMap API

Use the Spec Kit 1.5.1 spec, plan and tasks templates initialized in a
temporary workspace.

On disposable Kind, install Crossplane 2.5.0 and the pinned patch-and-transform
function. An enforced Composition converts the request name and validated
message to a native ConfigMap in the request namespace. Crossplane owns the
ConfigMap lifecycle. The lab uses Kubernetes resources and needs no cloud provider.

Bind a lab ServiceAccount to a namespaced request-only Role. The drill
impersonates this identity for writes and uses the lab administrator to
verify the ConfigMap owner, content, unchanged UID on update and deletion.
