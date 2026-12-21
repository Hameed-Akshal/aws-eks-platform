#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

cluster=color-app-keycloak
namespace=monitoring-auth
clusters=$(kind get clusters)
if grep -Fxq "$cluster" <<< "$clusters"; then
  echo "Cluster $cluster already exists. Remove it before running a fresh lab." >&2
  exit 1
fi

umask 077
scratch=$(mktemp -d)
export KUBECONFIG="$scratch/kubeconfig"
grafana_forward=
keycloak_forward=
cluster_created=false

cleanup() {
  local status=$?
  trap - EXIT
  if [[ $status != 0 ]]; then
    for log in "$scratch/"*.log; do
      if [[ -f "$log" ]]; then cat "$log" >&2; fi
    done
  fi
  if [[ -n "$grafana_forward" ]]; then kill "$grafana_forward" 2>/dev/null || true; fi
  if [[ -n "$keycloak_forward" ]]; then kill "$keycloak_forward" 2>/dev/null || true; fi
  if [[ $cluster_created == true ]]; then
    kind delete cluster --name "$cluster" || status=1
  fi
  rm -r "$scratch"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

python3 labs/keycloak/fixture.py seed "$scratch"
if kind create cluster --name "$cluster" --kubeconfig "$KUBECONFIG" --wait 120s; then
  cluster_created=true
else
  exit 1
fi
kubectl create namespace "$namespace"
monitoring=(kubectl -n "$namespace")
"${monitoring[@]}" create secret generic keycloak-realm --from-file="$scratch/monitoring-realm.json"
"${monitoring[@]}" create secret generic grafana-oauth --from-file="client=$scratch/client" --from-file="admin=$scratch/admin"
"${monitoring[@]}" apply -f labs/keycloak/stack.yaml -f labs/keycloak/port-forward-rbac.yaml \
  -f labs/keycloak/prometheus.yaml
"${monitoring[@]}" rollout status deploy/keycloak --timeout=300s
"${monitoring[@]}" rollout status deploy/grafana --timeout=180s
"${monitoring[@]}" rollout status deploy/prometheus --timeout=180s
"${monitoring[@]}" get services,ingresses,pods -o json >"$scratch/network.json"
kubectl api-resources --api-group=gateway.networking.k8s.io -o name >"$scratch/gateway-resources"

# Use the same service discovery access for both identities so the negative
# request reaches the API server's pod port-forward authorization check.
operator=("${monitoring[@]}" --as="system:serviceaccount:$namespace:monitoring-operator")
observer=("${monitoring[@]}" --as="system:serviceaccount:$namespace:monitoring-observer")
forward=(port-forward --address 127.0.0.1 service/grafana 13000:3000)
python3 - "${observer[@]}" "${forward[@]}" <<'EOF'
import subprocess
import sys

try:
    denied = subprocess.run(sys.argv[1:], capture_output=True, text=True, timeout=15)
except subprocess.TimeoutExpired as exc:
    raise SystemExit("Unprivileged observer unexpectedly kept a port forward open") from exc
if denied.returncode == 0 or not all(
    marker in denied.stderr.lower() for marker in ("forbidden", "monitoring-observer", 'resource "pods/portforward"')
):
    raise SystemExit(f"Expected an RBAC denial for pods/portforward. kubectl said: {denied.stderr}")
print("Kubernetes RBAC denied the observer's Grafana port forward")
EOF

"${monitoring[@]}" port-forward --address 127.0.0.1 service/keycloak 18080:8080 >"$scratch/keycloak.log" 2>&1 &
keycloak_forward=$!
"${operator[@]}" "${forward[@]}" >"$scratch/grafana.log" 2>&1 &
grafana_forward=$!
for attempt in {1..30}; do
  kill -0 "$keycloak_forward" "$grafana_forward"
  if grep -Fxq 'Forwarding from 127.0.0.1:18080 -> 8080' "$scratch/keycloak.log" &&
     [[ "$(grep '^Forwarding from ' "$scratch/grafana.log")" == 'Forwarding from 127.0.0.1:13000 -> 3000' ]]; then
    python3 labs/keycloak/fixture.py verify "$scratch"
    echo "Kubernetes RBAC allowed the operator to serve Grafana traffic on 127.0.0.1 only"
    exit 0
  fi
  sleep 1
done
echo "Timed out waiting for loopback port forwards" >&2
exit 1
