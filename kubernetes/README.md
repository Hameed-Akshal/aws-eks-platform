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
