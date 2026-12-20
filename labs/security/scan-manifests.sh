#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

version=4.0.23
case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) platform=linux_amd64; digest=f45a23693afc143b0930bc8980c392f575fb9f833e17322ea8ba6e90aa4083b2 ;;
  Linux-aarch64) platform=linux_arm64; digest=566daed2ffb4526d3f871432f0782be2e4a2a63aad051169daca7a6276aeffaf ;;
  Darwin-arm64) platform=darwin_arm64; digest=bc7cb899df58bc9c8bf20d2f64f8f3f576e16328cbfe682e5ccb0b25fccbda59 ;;
  Darwin-x86_64) platform=darwin_amd64; digest=07cf552eee77faf692a27c0e6e34a5c9ac8a0269f361387c97372589fd9b67da ;;
  *) echo "Unsupported Kubescape platform" >&2; exit 2 ;;
esac

scratch=$(mktemp -d)
trap 'rm -r "$scratch"' EXIT
mkdir -p labs/security/results
# An empty kubeconfig isolates the file scan from the user's current cluster.
export KUBECONFIG="$scratch/no-cluster"
binary="$scratch/kubescape"
curl -fsSL --retry 2 --max-time 180 \
  "https://github.com/kubescape/kubescape/releases/download/v$version/kubescape_${version}_$platform" \
  -o "$binary"
printf '%s  %s\n' "$digest" "$binary" | shasum -a 256 -c -
chmod +x "$binary"

for profile in default local rollouts gateway; do
  args=(--set imageTag=security-scan)
  if [[ "$profile" != default ]]; then
    args+=(-f labs/kind/values.yaml)
  fi
  case "$profile" in
    rollouts) args+=(--set rollouts.enabled=true) ;;
    gateway) args+=(--set gateway.enabled=true) ;;
  esac
  manifest="$scratch/$profile.yaml"
  report="labs/security/results/kubescape-$profile.json"
  rm -f "$report"
  helm template color-app helm/app "${args[@]}" > "$manifest"
  "$binary" scan framework nsa "$manifest" --format json --output "$report" --compliance-threshold 0
  python3 labs/security/summarize.py kubescape "$report" "$profile"
done
