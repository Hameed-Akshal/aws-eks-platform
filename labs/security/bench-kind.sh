#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

export KIND_EXPERIMENTAL_PROVIDER=docker
cluster=color-app-cis
node="$cluster-control-plane"
clusters=$(kind get clusters)
if grep -Fxq "$cluster" <<< "$clusters"; then
  echo "The dedicated CIS cluster already exists. Remove it before starting a fresh audit." >&2
  exit 1
fi

scratch=$(mktemp -d)
cleanup() {
  kind delete cluster --name "$cluster"
  rm -r "$scratch"
}
trap cleanup EXIT
kind create cluster --name "$cluster" --kubeconfig "$scratch/kubeconfig" --wait 120s
[[ "$(docker inspect --format '{{ index .Config.Labels "io.x-k8s.kind.cluster" }}' "$node")" == "$cluster" ]]

version=0.17.0
case "$(docker exec "$node" uname -m)" in
  x86_64) arch=amd64; digest=6cdba6e4a191beca209270b4ff8d4f49405a865532b648f29c3b97ab110567ff ;;
  aarch64) arch=arm64; digest=e711180a24be81e69dc6f18ca3f8ebeac2614b78696ffe26887d923b66a232c0 ;;
  *) echo "Unsupported kube-bench node platform" >&2; exit 2 ;;
esac
archive="$scratch/kube-bench.tar.gz"
curl -fsSL --retry 2 --max-time 120 \
  "https://github.com/aquasecurity/kube-bench/releases/download/v$version/kube-bench_${version}_linux_$arch.tar.gz" \
  -o "$archive"
printf '%s  %s\n' "$digest" "$archive" | shasum -a 256 -c -
tar -xzf "$archive" -C "$scratch" kube-bench cfg

docker exec "$node" mkdir -p /opt/kube-bench-lab
docker cp "$scratch/kube-bench" "$node:/opt/kube-bench-lab/kube-bench"
docker cp "$scratch/cfg" "$node:/opt/kube-bench-lab/cfg"
kubernetes_version=$(docker exec "$node" kubelet --version)
[[ "$kubernetes_version" =~ ^Kubernetes[[:space:]]v([0-9]+\.[0-9]+)\. ]]
minor=${BASH_REMATCH[1]}
echo "Scanning $kubernetes_version on the dedicated Kind control-plane node"

mkdir -p labs/security/results
report=labs/security/results/kube-bench-kind.json
rm -f "$report"
docker exec "$node" /opt/kube-bench-lab/kube-bench run \
  --config-dir /opt/kube-bench-lab/cfg --config /opt/kube-bench-lab/cfg/config.yaml \
  --version "$minor" --targets master,controlplane,etcd,node,policies --json --exit-code 0 > "$scratch/bench.json"
python3 labs/security/summarize.py kube-bench "$scratch/bench.json" "$kubernetes_version"
cp "$scratch/bench.json" "$report"
