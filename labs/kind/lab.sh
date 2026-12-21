#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
cluster=color-app-local
namespace=color-app-local
colors=(green red yellow)

mode=${1:-}
tag=kind-local
case "$mode" in
  gitops-*) cluster=color-app-gitops ;;
  rollouts-*) cluster=color-app-rollouts ;;
  gateway-*) cluster=color-app-gateway ;;
  otel-*) cluster=color-app-otel ;;
  slo-*) cluster=color-app-slo ;;
esac
case "$mode" in
  down|gitops-down|rollouts-down|gateway-down|otel-down|slo-down) kind delete cluster --name "$cluster"; exit ;;
  up|smoke|gitops-smoke|rollouts-smoke|gateway-smoke|otel-smoke|slo-smoke) ;;
  gitops-prepare|rollouts-prepare|gateway-prepare|otel-prepare|slo-prepare)
    tag=${2:-}
    [[ "$tag" =~ ^[0-9a-f]{40}$ ]] || { echo "Expected a Git commit SHA" >&2; exit 2; }
    ;;
  *) echo "Usage: bash labs/kind/lab.sh {up|smoke|down}" >&2; exit 2 ;;
esac

scratch=$(mktemp -d)
forward_pid=
stop_forward() {
  if [[ -n "$forward_pid" ]]; then
    kill "$forward_pid" 2>/dev/null || true
    wait "$forward_pid" 2>/dev/null || true
    forward_pid=
  fi
}
cleanup() {
  stop_forward
  rm -r "$scratch"
}
trap cleanup EXIT
export KUBECONFIG="$scratch/kubeconfig"

clusters=$(kind get clusters)
if ! grep -Fxq "$cluster" <<< "$clusters"; then
  if [[ "$mode" == *smoke ]]; then
    echo "Create the lab with bash labs/kind/lab.sh up first." >&2
    exit 1
  fi
  kind create cluster --name "$cluster" --kubeconfig "$KUBECONFIG" --wait 120s
else
  kind get kubeconfig --name "$cluster" > "$KUBECONFIG"
fi

if [[ "$mode" == up || "$mode" == *-prepare ]]; then
  images=()
  for color in "${colors[@]}"; do
    image="color-app-${color}:$tag"
    docker build --tag "$image" "apps/$color"
    images+=("$image")
  done
  kind load docker-image "${images[@]}" --name "$cluster"
  [[ "$mode" == up ]] || exit 0
  helm upgrade --install color-app-local helm/app --namespace default \
    --values labs/kind/values.yaml --wait --timeout 180s
  # Reload local tags even when the rendered pod template is unchanged.
  for color in "${colors[@]}"; do
    kubectl -n "$namespace" rollout restart "deployment/$color-app"
  done
fi

for color in "${colors[@]}"; do
  if [[ "$mode" != rollouts-smoke || "$color" != green ]]; then
    kubectl -n "$namespace" rollout status "deployment/$color-app" --timeout=120s
  fi
  kubectl -n "$namespace" port-forward --address 127.0.0.1 "service/$color-service" :80 \
    > "$scratch/forward.log" 2>&1 &
  forward_pid=$!
  port=
  for ((attempt=0; attempt<40; attempt++)); do
    port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) ->.*/\1/p' "$scratch/forward.log")
    [[ -n "$port" ]] && break
    kill -0 "$forward_pid" 2>/dev/null || break
    sleep 0.25
  done
  if [[ -z "$port" ]]; then
    cat "$scratch/forward.log" >&2
    exit 1
  fi
  status=$(curl --noproxy '*' --silent --show-error --max-time 10 \
    --output "$scratch/page" --write-out '%{http_code}' "http://127.0.0.1:$port/$color/index.html")
  [[ "$status" == 200 ]]
  cmp "apps/$color/index.html" "$scratch/page"
  echo "$color passed HTTP and content checks"
  stop_forward
done
