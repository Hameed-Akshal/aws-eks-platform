#!/usr/bin/env bash
set -euo pipefail

[[ "$(kubectl config current-context)" == kind-color-app-gateway ]]
scratch=$2
control=(kubectl -n envoy-gateway-system)
app=(kubectl -n color-app-local)
selector='gateway.envoyproxy.io/owning-gateway-name=color-gateway,gateway.envoyproxy.io/owning-gateway-namespace=color-app-local'

case "$1" in
  install)
    curl -fsSL --retry 2 --max-time 120 \
      https://github.com/envoyproxy/gateway/releases/download/v1.10.1/install.yaml \
      -o "$scratch/envoy-install.yaml"
    (
      cd "$scratch"
      echo "fee298f4b50aecf1e61a356ca89df7efa12b07e897ed1e1a86f57e9fbe0ffb70  envoy-install.yaml" | shasum -a 256 -c -
    )
    kubectl apply --server-side -f "$scratch/envoy-install.yaml"
    "${control[@]}" rollout status deployment/envoy-gateway --timeout=180s
    kubectl apply -f labs/gateway/gateway-class.yaml
    kubectl wait gatewayclass/color-local --for=condition=Accepted --timeout=120s
    exit 0
    ;;
  smoke) ;;
  *) exit 2 ;;
esac

"${app[@]}" wait gateway/color-gateway --for=condition=Programmed --timeout=180s
for condition in Accepted ResolvedRefs; do
  "${app[@]}" wait httproute/color-routes --timeout=120s \
    --for="jsonpath={.status.parents[0].conditions[?(@.type==\"$condition\")].status}=True"
done

service=$("${control[@]}" get service -l "$selector" -o name)
[[ "$service" =~ ^service/[a-z0-9-]+$ ]]
[[ "$("${control[@]}" get "$service" -o jsonpath='{.spec.type}')" == ClusterIP ]]
"${control[@]}" wait pod -l "$selector" --for=condition=Ready --timeout=120s
"${control[@]}" port-forward --address 127.0.0.1 "$service" :80 > "$scratch/gateway-forward.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true' EXIT
port=
for ((attempt=0; attempt<40; attempt++)); do
  port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) ->.*/\1/p' "$scratch/gateway-forward.log")
  [[ -n "$port" ]] && break
  kill -0 "$pid" 2>/dev/null || break
  sleep 0.25
done
if [[ -z "$port" ]]; then
  cat "$scratch/gateway-forward.log" >&2
  exit 1
fi

request() {
  curl --noproxy '*' --silent --show-error --max-time 10 -H "Host: $1" \
    --output "$scratch/gateway-response" --write-out '%{http_code}' "http://127.0.0.1:$port$2"
}

for color in green red yellow; do
  status=$(request colors.local "/$color/index.html")
  [[ "$status" == 200 ]] || { echo "$color returned HTTP $status" >&2; exit 1; }
  cmp "apps/$color/index.html" "$scratch/gateway-response"
  echo "$color routed to the expected backend"
done
[[ "$(request colors.local /unmapped)" == 404 ]]
[[ "$(request other.local /green/index.html)" == 404 ]]
echo "Gateway routing and rejection checks passed"
