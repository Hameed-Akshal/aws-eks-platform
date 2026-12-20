# Local Kubernetes with Kind

Use this lab to deploy the three color apps on Docker-backed Kubernetes.
It uses the repository Dockerfiles and application Helm chart and needs
no AWS credentials.

## Prerequisites

Start Docker and install kubectl, Helm 3 and Kind v0.31.0.
See the [Kind installation guide](https://kind.sigs.k8s.io/docs/user/quick-start/#installation).
The image builds need network access to upstream image and package registries.

## Run the lab

From the repository root, create the single-node `color-app-local` cluster,
build and load the three local images, and test each Service.

```sh
bash labs/kind/lab.sh up
```

Run it again after editing an app. It reloads the images and restarts the
deployments. Use `bash labs/kind/lab.sh smoke` to test an existing deployment
against the current source files. The smoke test uses short-lived loopback
port-forwards and checks HTTP 200 and the exact HTML for each color. The
script uses a temporary kubeconfig for this named cluster.

The local values use one replica per color and keep restricted Pod Security
enabled. Ingress, HPA, PDB, topology spread and NetworkPolicy are disabled
in this overlay. This exercise checks Services and app content. Gateway API
routing and network-policy enforcement have separate roadmap steps.

When finished, delete the lab cluster and its Kubernetes resources.

```sh
bash labs/kind/lab.sh down
```

The three Docker images remain cached locally. GitHub Actions runs the same
smoke test on a fresh runner and deletes the cluster afterward.

[Implementation order](../../ROADMAP.md#implementation-order-without-an-aws-account)
