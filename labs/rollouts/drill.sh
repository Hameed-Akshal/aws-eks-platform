#!/usr/bin/env bash
set -euo pipefail

scratch=$2
revision=$3
namespace=color-app-local
base=https://github.com/argoproj/argo-rollouts/releases/download/v1.11.0
# This helper runs only with the isolated kubeconfig supplied by the GitOps lab.
[[ "$(kubectl config current-context)" == kind-color-app-rollouts ]]
k=(kubectl -n "$namespace")

fetch() {
  local artifact=$1 output=$2 digest=$3
  curl -fsSL --retry 2 --max-time 60 "$base/$artifact" -o "$output"
  printf '%s  %s\n' "$digest" "$output" | shasum -a 256 -c -
}

if [[ "$1" == install ]]; then
  fetch install.yaml "$scratch/rollouts.yaml" 8ba1b15e22b4d1a38b12893af295fa803a925ac456aac8dda97f7149fdddcffc
  kubectl create namespace argo-rollouts --dry-run=client -o yaml | kubectl apply -f -
  kubectl -n argo-rollouts apply --server-side -f "$scratch/rollouts.yaml"
  kubectl -n argo-rollouts rollout status deployment/argo-rollouts --timeout=180s
  case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) platform=linux-amd64; sha=92df089d553c103842471212928b4f041619f0e6efbe86ebdf3f53298b6f41c6 ;;
    Linux-aarch64) platform=linux-arm64; sha=e8eabd941bf3322368b94421afcfbedd4a1ea54330e242759a5d0ecc60892d7a ;;
    Darwin-x86_64) platform=darwin-amd64; sha=b3ae6b20e854c74c4f28c36f50c749641e1cf8251a72fb643565b01df2170f4d ;;
    Darwin-arm64) platform=darwin-arm64; sha=2236936c9ea0fd2137eb904c97ad6756815b25b6f6c13244935fd04179f86df6 ;;
    *) echo "Unsupported Rollouts CLI platform" >&2; exit 2 ;;
  esac
  fetch "kubectl-argo-rollouts-$platform" "$scratch/rollouts" "$sha"
  chmod +x "$scratch/rollouts"
  exit 0
fi
[[ "$1" == exercise ]]
cli=("$scratch/rollouts" -n "$namespace")

set_tag() {
  kubectl -n argocd patch application local-platform --type=json -p "[
    {\"op\":\"test\",\"path\":\"/spec/source/helm/parameters/3/name\",\"value\":\"greenImageTag\"},
    {\"op\":\"replace\",\"path\":\"/spec/source/helm/parameters/3/value\",\"value\":\"$1\"}
  ]"
  "${k[@]}" wait rollout/green-app --timeout=180s \
    --for="jsonpath={.spec.template.spec.containers[0].image}=color-app-green:$1"
}

check_page() (
  local service=$1 expected=$2 port status
  "${k[@]}" port-forward --address 127.0.0.1 "service/$service" :80 > "$scratch/rollouts-forward.log" 2>&1 &
  local pid=$!
  trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true' EXIT
  for ((attempt=0; attempt<40; attempt++)); do
    port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) ->.*/\1/p' "$scratch/rollouts-forward.log")
    if [[ -n "$port" ]]; then
      status=$(curl --noproxy '*' -s --max-time 3 -o "$scratch/green-response" \
        -w '%{http_code}' "http://127.0.0.1:$port/green/index.html") || status=
      if [[ "$status" == 200 ]] && cmp -s "$expected" "$scratch/green-response"; then
        echo "$service served the expected page"
        exit 0
      fi
    fi
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.5
  done
  cat "$scratch/rollouts-forward.log" >&2
  echo "$service did not serve the expected page" >&2
  exit 1
)

candidate() {
  local name=$1 tag="$revision-$1" context="$scratch/$1"
  mkdir -p "$context"
  cp apps/green/Dockerfile apps/green/index.html "$context/"
  printf '\n<!-- Rollouts lab candidate %s -->\n' "$name" >> "$context/index.html"
  docker build --tag "color-app-green:$tag" "$context"
  kind load docker-image "color-app-green:$tag" --name color-app-rollouts
  set_tag "$tag"
  "${k[@]}" wait rollout/green-app --timeout=120s \
    --for='jsonpath={.status.pauseConditions[0].reason}=CanaryPauseStep'
  check_page green-canary "$context/index.html"
}

candidate promote
check_page green-service apps/green/index.html
"${cli[@]}" promote green-app
"${cli[@]}" status green-app --timeout 120s
check_page green-service "$scratch/promote/index.html"
stable=$("${k[@]}" get rollout green-app -o jsonpath='{.status.stableRS}')
[[ -n "$stable" ]]

candidate abort
check_page green-service "$scratch/promote/index.html"
"${cli[@]}" abort green-app
"${k[@]}" wait rollout/green-app --timeout=90s --for='jsonpath={.status.abort}=true'
[[ "$("${k[@]}" get rollout green-app -o jsonpath='{.status.stableRS}')" == "$stable" ]]
check_page green-service "$scratch/promote/index.html"

set_tag "$revision-promote"
"${cli[@]}" status green-app --timeout 120s
kubectl -n argocd wait application/local-color-app --timeout=120s \
  --for='jsonpath={.status.sync.status}=Synced' --for='jsonpath={.status.health.status}=Healthy'
check_page green-service "$scratch/promote/index.html"
echo "Canary promotion, abort and recovery passed"
