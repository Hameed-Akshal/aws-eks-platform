# Feature specification · Local self-service ConfigMap API

## User story

As a developer, I can submit a namespaced ConfigMapRequest, change its
message, and remove the request. Crossplane manages the resulting ConfigMap
without an AWS account.

## Acceptance criteria

- A requester can create, patch and delete ConfigMapRequests in the lab
  namespace. Direct ConfigMap creation is denied to that identity.
- Creation produces an owned ConfigMap with the requested message.
- Updating the request changes the message in the existing ConfigMap.
- Deleting the request removes its ConfigMap.
- The drill runs on disposable Kind with a separate temporary kubeconfig.
