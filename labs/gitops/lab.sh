#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
cluster=color-app-gitops
lab_mode=gitops
rollouts=false
gateway=false
case "${2:-}" in
  --rollouts) cluster=color-app-rollouts; lab_mode=rollouts; rollouts=true ;;
  --gateway) cluster=color-app-gateway; lab_mode=gateway; gateway=true ;;
  "") ;;
  *) echo "Expected --rollouts or --gateway" >&2; exit 2 ;;
esac
[[ $# -le 2 ]] || exit 2
case "${1:-}" in
  down) exec bash labs/kind/lab.sh "$lab_mode-down" ;;
  up) ;;
  *) echo "Usage: bash labs/gitops/lab.sh {up|down} [--rollouts|--gateway]" >&2; exit 2 ;;
esac

revision=$(git rev-parse HEAD)
repo=${GITOPS_REPO_URL:-https://github.com/Hameed-Akshal/aws-eks-platform.git}
if [[ ! "$repo" =~ ^https://github\.com/[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+\.git$ ]]; then
  echo "Expected an HTTPS GitHub repository URL ending in .git" >&2
  exit 2
fi
if ! git diff --quiet HEAD -- apps helm/app labs/kind/values.yaml argocd/local/bootstrap; then
  echo "Commit and publish changes to inputs before starting a GitOps sync" >&2
  exit 1
fi

scratch=$(mktemp -d)
trap 'rm -r "$scratch"' EXIT
bash labs/kind/lab.sh "$lab_mode-prepare" "$revision"
export KUBECONFIG="$scratch/kubeconfig"
kind get kubeconfig --name "$cluster" > "$KUBECONFIG"
if "$rollouts"; then
  bash labs/rollouts/drill.sh install "$scratch" "$revision"
elif "$gateway"; then
  bash labs/gateway/check.sh install "$scratch"
fi

curl --fail --silent --show-error --location --max-time 60 \
  https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.7/manifests/install.yaml \
  --output "$scratch/install.yaml"
(
  cd "$scratch"
  echo "d66136c93d0bb5af563e5dc784dfdf1276e13a2e2dbcd559454c84ebebcfbb04  install.yaml" | shasum -a 256 -c -
)
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl apply --server-side -n argocd -f "$scratch/install.yaml"
kubectl -n argocd rollout status deployment/argocd-applicationset-controller --timeout=180s

# Use the in-cluster API and a repository pinned to the same commit as the images.
cat <<MANIFEST | kubectl apply -f -
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: local-platform
  namespace: argocd
spec:
  project: default
  source:
    repoURL: "$repo"
    targetRevision: "$revision"
    path: argocd/local/bootstrap
    helm:
      parameters:
        - name: repoURL
          value: "$repo"
        - name: revision
          value: "$revision"
          forceString: true
        - name: rolloutsEnabled
          value: "$rollouts"
        - name: greenImageTag
          value: "$revision"
          forceString: true
        - name: gatewayEnabled
          value: "$gateway"
  destination:
    server: https://kubernetes.default.svc
    namespace: argocd
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
MANIFEST

for ((attempt=0; attempt<90; attempt++)); do
  ready=true
  for app in local-platform local-color-app; do
    state=$(kubectl -n argocd get "application/$app" --ignore-not-found \
      -o jsonpath='{.status.sync.revision}/{.status.sync.status}/{.status.health.status}')
    if [[ "$state" != "$revision/Synced/Healthy" ]]; then
      ready=false
    fi
  done
  if "$ready"; then
    apps=$(kubectl -n argocd get applications -o name | sort)
    [[ "$apps" == "$(printf '%s\n' application.argoproj.io/local-color-app application.argoproj.io/local-platform)" ]]
    bash labs/kind/lab.sh "$lab_mode-smoke"
    if "$rollouts"; then
      bash labs/rollouts/drill.sh exercise "$scratch" "$revision"
    elif "$gateway"; then
      bash labs/gateway/check.sh smoke "$scratch"
    fi
    exit 0
  fi
  sleep 4
done

kubectl -n argocd get application,applicationset,pods -o wide >&2
kubectl -n argocd get application -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.conditions}{"\n"}{end}' >&2
exit 1
