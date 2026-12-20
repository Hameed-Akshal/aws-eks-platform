# kubernetes/

Raw-manifest reference and policy files for the color app. Helm is the supported live
deployment path for `color-app`; do not apply these manifests alongside the Helm release.

```bash
aws eks update-kubeconfig --name <env>-demo --region us-east-2
# Validate locally; do not apply these files to a cluster managed by Helm:
sed "s|__IMAGE_TAG__|<git-sha>|g" color-app.yaml > /tmp/color-app.rendered.yaml
kubeconform -strict -ignore-missing-schemas /tmp/color-app.rendered.yaml
```

Manual RBAC templates were removed during cleanup. Kubernetes access is managed through explicit
EKS access entries and the supported Helm deployment path.

## [Isolated routing exercise](../terraform/modules/16-istio-kiali/README.md)

For [Istio and Kiali](../ROADMAP.md#cloud-native-learning-path), trace the three path mappings in
[color-app.yaml](color-app.yaml). Check response content for each color before
testing a weighted route. Keep experimental routes in the lab namespace
and leave the Helm-managed ingress unchanged.

## Following a container log

Use the color app as the source for the [logging exercise](../docs/logging-backends.md).
Start by identifying the pod, container and timestamp. The Fluent Bit collector
attaches namespace and workload metadata before routing the line.
Adding a Service or an Ingress alone does not ship container logs.

## Network policy exercise

The [flow lab](../terraform/modules/17-cilium-hubble/README.md) has its own server and two clients on disposable EKS. Leave the color-app policies unchanged. Compare the two clients’ DNS answers, HTTP outcomes and flow verdicts.

## Recovery drill

The [Chaos Mesh lab](../terraform/modules/18-chaos-mesh/README.md) serves copies of the color pages on two disposable replicas. The normal color-app namespace and ingress are outside the fault selector.
