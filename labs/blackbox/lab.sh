#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

cluster=color-app-slo
case "${1:-}" in
  down) exec bash labs/kind/lab.sh slo-down ;;
  up) ;;
  *) echo "Usage: bash labs/blackbox/lab.sh {up|down}" >&2; exit 2 ;;
esac

clusters=$(kind get clusters)
if grep -Fxq "$cluster" <<< "$clusters"; then
  echo "Take down the existing SLO lab cluster before running a fresh drill." >&2
  exit 1
fi

case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) platform=linux-amd64; digest=1cecaa50853abbb3669a928612b523df8174d258ea6f2a3c8f048e5fc5af90b2 ;;
  Linux-aarch64) platform=linux-arm64; digest=7b570c465df3cc997e744dfcfcea83c3559bba6b12f4d6165994925419cbb41c ;;
  Darwin-x86_64) platform=darwin-amd64; digest=c62623ea730818ef611c82fd1318d9741cfde4717a6179ebd9e3649a3b8b6017 ;;
  Darwin-arm64) platform=darwin-arm64; digest=d9ee5967fd412f6592a0c5aec35f7f9f1fc4a2726eb25414a11815ca78185aa9 ;;
  *) echo "Unsupported Sloth platform" >&2; exit 2 ;;
esac

scratch=$(mktemp -d)
forward_pid=
restore=false
app=(kubectl -n color-app-local)
monitor=(kubectl -n slo-local)
cleanup() {
  if "$restore"; then
    "${app[@]}" scale deployment/green-app --replicas=1 || true
  fi
  if [[ -n "$forward_pid" ]]; then
    kill "$forward_pid" 2>/dev/null || true
    wait "$forward_pid" 2>/dev/null || true
  fi
  rm -r "$scratch"
}
trap cleanup EXIT
export KUBECONFIG="$scratch/kubeconfig"

curl -fsSL --retry 2 --max-time 120 \
  "https://github.com/slok/sloth/releases/download/v0.16.0/sloth-$platform" -o "$scratch/sloth"
printf '%s  %s\n' "$digest" "$scratch/sloth" | shasum -a 256 -c -
chmod +x "$scratch/sloth"
"$scratch/sloth" generate -i labs/blackbox/slo.yaml -o "$scratch/rules.yaml"

revision=$(git rev-parse HEAD)
bash labs/kind/lab.sh slo-prepare "$revision"
kind get kubeconfig --name "$cluster" > "$KUBECONFIG"
helm upgrade --install color-app-local helm/app --namespace default \
  -f labs/kind/values.yaml --set-string "imageTag=$revision" --wait --timeout 180s
bash labs/kind/lab.sh slo-smoke

kubectl create namespace slo-local
kubectl label namespace slo-local pod-security.kubernetes.io/enforce=restricted
"${monitor[@]}" create configmap sloth-rules --from-file="rules.yaml=$scratch/rules.yaml"
kubectl apply -f labs/blackbox/monitoring.yaml
"${monitor[@]}" rollout status deployment/blackbox --timeout=180s
"${monitor[@]}" rollout status deployment/prometheus --timeout=180s
"${monitor[@]}" exec deploy/prometheus -- promtool check rules /etc/sloth/rules.yaml
"${monitor[@]}" port-forward --address 127.0.0.1 deployment/prometheus :9090 \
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
base="http://127.0.0.1:$port"
python3 labs/blackbox/verify.py "$base" baseline

restore=true
"${app[@]}" scale deployment/green-app --replicas=0
python3 labs/blackbox/verify.py "$base" failure
"${app[@]}" scale deployment/green-app --replicas=1
"${app[@]}" rollout status deployment/green-app --timeout=120s
restore=false
python3 labs/blackbox/verify.py "$base" recovery
