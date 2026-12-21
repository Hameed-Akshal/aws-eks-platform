#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

cluster=color-app-crossplane
case "${1:-}" in
  down) exec kind delete cluster --name "$cluster" ;;
  up) ;;
  *) echo "Usage: bash labs/crossplane/lab.sh {up|down}" >&2; exit 2 ;;
esac

clusters=$(kind get clusters)
if grep -Fxq "$cluster" <<< "$clusters"; then
  echo "The Crossplane lab cluster already exists. Use down before running a fresh drill." >&2
  exit 1
fi

scratch=$(mktemp -d)
trap 'rm -r "$scratch"' EXIT
export KUBECONFIG="$scratch/kubeconfig"

chart="$scratch/crossplane.tgz"
curl -fsSL --retry 2 --max-time 120 https://charts.crossplane.io/stable/crossplane-2.5.0.tgz -o "$chart"
printf '%s  %s\n' bba8762b21d33c766fb32f23a18c4af34fabeeb59e90a8e7f2a3f3c55ca1e882 "$chart" | shasum -a 256 -c -
kind create cluster --name "$cluster" --kubeconfig "$KUBECONFIG" --wait 120s
helm upgrade --install crossplane "$chart" -n crossplane-system --create-namespace --wait --timeout 240s
kubectl apply -f labs/crossplane/function.yaml
kubectl wait function/function-patch-and-transform --for=condition=Healthy --timeout=180s
kubectl apply -f labs/crossplane/api.yaml -f labs/crossplane/developer.yaml
kubectl wait xrd/configmaprequests.platform.example.org --for=condition=Established --timeout=120s
kubectl wait crd/configmaprequests.platform.example.org --for=condition=Established --timeout=120s

admin=(kubectl -n configmap-lab)
requester=("${admin[@]}" --as=system:serviceaccount:configmap-lab:requester)
request=configmaprequest/color-settings
configmap=configmap/color-settings

"${requester[@]}" auth can-i create configmaprequests.platform.example.org --quiet
if "${requester[@]}" auth can-i create configmaps --quiet; then
  echo "The requester unexpectedly has direct ConfigMap write access" >&2
  exit 1
fi
"${requester[@]}" create -f labs/crossplane/request.yaml
"${requester[@]}" wait "$request" --for=condition=Ready --timeout=120s
"${admin[@]}" wait "$configmap" --for='jsonpath={.data.message}=initial color settings' --timeout=60s
request_uid=$("${requester[@]}" get "$request" -o jsonpath='{.metadata.uid}')
[[ -n "$request_uid" ]]
[[ "$("${admin[@]}" get "$configmap" -o jsonpath='{.metadata.ownerReferences[?(@.controller==true)].uid}')" == "$request_uid" ]]
configmap_uid=$("${admin[@]}" get "$configmap" -o jsonpath='{.metadata.uid}')
[[ -n "$configmap_uid" ]]
echo "Create passed: Crossplane owns the ConfigMap and set its requested value"

"${requester[@]}" patch "$request" --type=merge -p '{"spec":{"message":"updated color settings"}}'
"${admin[@]}" wait "$configmap" --for='jsonpath={.data.message}=updated color settings' --timeout=120s
[[ "$("${admin[@]}" get "$configmap" -o jsonpath='{.metadata.uid}')" == "$configmap_uid" ]]
echo "Update passed: Crossplane reconciled the same ConfigMap"

"${requester[@]}" delete "$request" --wait=true --timeout=120s
"${admin[@]}" wait "$configmap" --for=delete --timeout=120s
[[ -z "$("${admin[@]}" get "$configmap" --ignore-not-found -o name)" ]]
echo "Delete passed: the ConfigMap was removed with its request"
