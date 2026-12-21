#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

version=1.19.2
base="https://github.com/kyverno/kyverno/releases/download/v$version"
scratch=$(mktemp -d)
cluster=color-app-kyverno
created=false
cleanup() {
  if "$created"; then
    kind delete cluster --name "$cluster"
  fi
  rm -r "$scratch"
}
trap cleanup EXIT

fetch() {
  local artifact=$1 digest=$2
  curl -fsSL --retry 2 --max-time 120 "$base/$artifact" -o "$scratch/$artifact"
  printf '%s  %s\n' "$digest" "$scratch/$artifact" | shasum -a 256 -c -
}

apply_policy() {
  local attempt
  # Pod readiness can precede the API server reaching the webhook Service.
  for ((attempt = 1; ; attempt++)); do
    if kubectl apply -f "$1" > "$scratch/policy-apply.log" 2>&1; then
      cat "$scratch/policy-apply.log"
      break
    fi
    cat "$scratch/policy-apply.log" >&2
    if ((attempt == 12)) ||
      ! grep -Eq '^Error from server .*failed calling webhook "mutate-policy\.kyverno\.svc".*connection refused' "$scratch/policy-apply.log" ||
      grep '^Error' "$scratch/policy-apply.log" | grep -qvE '^Error from server .*failed calling webhook "mutate-policy\.kyverno\.svc".*connection refused'; then
      exit 1
    fi
    sleep 2
  done
}

case "${1:-}" in
  offline)
    case "$(uname -s)-$(uname -m)" in
      Linux-x86_64) platform=linux_x86_64; digest=357eaf1df8bc24ddd5a73979fadeaae6a032e8710f11af264229756e4956bf4a ;;
      Linux-aarch64) platform=linux_arm64; digest=250f2a02f143d5c6425e686b13c130d3a3ba7372dba6a7210d599d1b0dd12e92 ;;
      Darwin-arm64) platform=darwin_arm64; digest=7915c03c613c22363a100adb3da8d06f2e2626d9d21a98b97f921795ffdc536f ;;
      Darwin-x86_64) platform=darwin_x86_64; digest=b645654ab8e65bd4aa64de9228e274b388bab19b3404a4e9af70174b3d5ad230 ;;
      *) echo "Unsupported Kyverno CLI platform" >&2; exit 2 ;;
    esac
    archive="kyverno-cli_v${version}_$platform.tar.gz"
    fetch "$archive" "$digest"
    tar -xzf "$scratch/$archive" -C "$scratch" kyverno
    KUBECONFIG="$scratch/no-cluster" "$scratch/kyverno" test labs/kyverno/fixtures
    ;;
  admission|provenance)
    if [[ "$1" == provenance ]]; then
      cluster=color-app-provenance
      command -v cosign >/dev/null
      command -v crane >/dev/null
    fi
    clusters=$(kind get clusters)
    if grep -Fxq "$cluster" <<< "$clusters"; then
      echo "The dedicated Kyverno cluster already exists." >&2
      exit 1
    fi
    fetch install.yaml 4f785937dc7fe49a0731108b15def1538923c73d9236255bc69d94d498037969
    created=true
    export KUBECONFIG="$scratch/kubeconfig"
    kind create cluster --name "$cluster" --kubeconfig "$KUBECONFIG" --wait 120s
    kubectl apply --server-side -f "$scratch/install.yaml"
    kubectl -n kyverno rollout status deployment/kyverno-admission-controller --timeout=240s
    if [[ "$1" == provenance ]]; then
      export -f apply_policy
      bash labs/kyverno/provenance.sh "$scratch"
      exit 0
    fi
    kubectl create namespace color-app
    kubectl create namespace color-app-other
    apply_policy kubernetes/policies/baseline-policies.yaml
    kubectl wait clusterpolicy --all --for=condition=Ready --timeout=120s

    fixtures=labs/kyverno/fixtures
    kubectl create --dry-run=server -f "$fixtures/compliant.json"
    kubectl create --dry-run=server -f "$fixtures/outside-namespace.json"

    rejected() {
      local fixture=$1 policy=$2
      if kubectl create --dry-run=server -f "$fixtures/$fixture.json" > "$scratch/admission.log" 2>&1; then
        echo "Unexpected admission of $fixture" >&2
        return 1
      fi
      if ! grep -Fq "$policy" "$scratch/admission.log"; then
        cat "$scratch/admission.log" >&2
        return 1
      fi
      echo "$fixture denied by $policy"
    }

    rejected latest-image disallow-latest-tag
    rejected missing-resources require-resource-limits
    rejected missing-probes require-probes
    rejected root-container require-run-as-nonroot
    ;;
  *) echo "Usage: bash labs/kyverno/verify.sh {offline|admission|provenance}" >&2; exit 2 ;;
esac
