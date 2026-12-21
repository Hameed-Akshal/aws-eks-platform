#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

cluster=color-app-otel
case "${1:-}" in
  down) exec bash labs/kind/lab.sh otel-down ;;
  up) ;;
  *) echo "Usage: bash labs/otel/lab.sh {up|down}" >&2; exit 2 ;;
esac

clusters=$(kind get clusters)
if grep -Fxq "$cluster" <<< "$clusters"; then
  echo "The telemetry cluster already exists. Run down before starting a fresh capture." >&2
  exit 1
fi

scratch=$(mktemp -d)
trap 'rm -r "$scratch"' EXIT
export KUBECONFIG="$scratch/kubeconfig"
bash labs/kind/lab.sh otel-prepare "$(git rev-parse HEAD)"
kind get kubeconfig --name "$cluster" > "$KUBECONFIG"
docker build --tag color-otel-proxy:kind-local labs/otel/proxy
kind load docker-image color-otel-proxy:kind-local --name "$cluster"
kubectl apply -f labs/otel/collector.yaml
kubectl -n otel-local rollout status deployment/otel-collector --timeout=180s

helm upgrade --install color-app-local helm/app --namespace default \
  -f labs/kind/values.yaml --set "imageTag=$(git rev-parse HEAD)" \
  --set telemetry.enabled=true --wait --timeout 180s
bash labs/kind/lab.sh otel-smoke

collect=(kubectl -n otel-local exec deployment/otel-collector -c report-reader --)
for ((attempt=0; attempt<25; attempt++)); do
  if "${collect[@]}" cat /reports/traces.json > "$scratch/traces.json" 2>/dev/null &&
    "${collect[@]}" cat /reports/metrics.json > "$scratch/metrics.json" 2>/dev/null &&
    python3 labs/otel/verify.py "$scratch/traces.json" "$scratch/metrics.json"; then
    exit 0
  fi
  sleep 2
done
kubectl -n otel-local logs deployment/otel-collector -c collector --tail=50 >&2
echo "Collector evidence incomplete" >&2
exit 1
