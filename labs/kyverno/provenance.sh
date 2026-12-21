#!/usr/bin/env bash
# Invoked by verify.sh with the disposable cluster's kubeconfig.
set -euo pipefail
scratch=$1
if [[ "${KUBECONFIG:-}" != "$scratch/kubeconfig" ||
      "$(kubectl config current-context)" != kind-color-app-provenance ]]; then
  echo "Run this fixture through verify.sh provenance on its disposable Kind cluster." >&2
  exit 1
fi
registry_port=15000
host_registry="127.0.0.1:$registry_port"
cluster_registry="registry.image-provenance.svc.cluster.local:5000"
namespace=image-provenance
forward=
cleanup() {
  if [[ -n "$forward" ]]; then kill "$forward" 2>/dev/null || true; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

kubectl create namespace "$namespace"
kubectl -n "$namespace" apply -f labs/kyverno/registry.yaml
kubectl -n "$namespace" rollout status deploy/registry --timeout=180s
kubectl -n "$namespace" port-forward --address 127.0.0.1 service/registry "$registry_port:5000" >"$scratch/registry.log" 2>&1 &
forward=$!
for ((attempt = 1; ; attempt++)); do
  if ! kill -0 "$forward" 2>/dev/null || ((attempt == 30)); then
    cat "$scratch/registry.log" >&2
    exit 1
  fi
  if grep -Fxq "Forwarding from 127.0.0.1:$registry_port -> 5000" "$scratch/registry.log"; then
    break
  fi
  sleep 1
done

# Generate a disposable signing key. Cosign stores the signatures and
# attestations in the local registry, with no external transparency service.
umask 077
export COSIGN_PASSWORD
COSIGN_PASSWORD=$(python3 -c 'import secrets; print(secrets.token_urlsafe(32))')
cosign generate-key-pair --output-key-prefix "$scratch/cosign"
for fixture in signed-and-attested signed-only attested-only; do
  printf '%s\n' "$fixture" > "$scratch/fixture"
  tar -C "$scratch" -cf "$scratch/layer.tar" fixture
  tag="$host_registry/$fixture:test"
  crane append --insecure --new_layer "$scratch/layer.tar" --new_tag "$tag"
  digest=$(crane digest --insecure "$tag")
  printf '%s\n' "$digest" > "$scratch/$fixture.digest"
  if [[ "$fixture" != attested-only ]]; then
    cosign sign --yes --key "$scratch/cosign.key" --tlog-upload=false --allow-insecure-registry "$host_registry/$fixture@$digest"
  fi
  if [[ "$fixture" != signed-only ]]; then
    python3 - "$fixture" > "$scratch/sbom.json" <<'PY'
import json
import sys

fixture = sys.argv[1]
print(json.dumps({
    "spdxVersion": "SPDX-2.3",
    "dataLicense": "CC0-1.0",
    "SPDXID": "SPDXRef-DOCUMENT",
    "name": fixture,
    "documentNamespace": f"https://example.test/spdx/{fixture}",
    "creationInfo": {"created": "2026-01-01T00:00:00Z", "creators": ["Tool: kind-provenance-lab"]},
    "packages": [{
        "name": fixture, "SPDXID": "SPDXRef-Fixture", "downloadLocation": "NOASSERTION",
        "filesAnalyzed": False, "copyrightText": "NOASSERTION",
    }],
    "relationships": [{
        "spdxElementId": "SPDXRef-DOCUMENT", "relationshipType": "DESCRIBES",
        "relatedSpdxElement": "SPDXRef-Fixture",
    }],
}))
PY
    cosign attest --yes --key "$scratch/cosign.key" --tlog-upload=false --allow-insecure-registry \
      --type spdxjson --predicate "$scratch/sbom.json" "$host_registry/$fixture@$digest"
  fi
done

# Test the signature and SPDX requirements separately, so each negative
# case must be attributed to the rule for its missing evidence.
python3 - "$scratch/cosign.pub" "$cluster_registry" "$namespace" > "$scratch/policy.json" <<'PY'
import json
from pathlib import Path
import sys

public_key, registry, namespace = sys.argv[1:]
trust = [{"entries": [{"keys": {
    "publicKeys": Path(public_key).read_text(),
    "rekor": {"ignoreTlog": True},
}}]}]


def rule(name, evidence):
    return {
        "name": name,
        "match": {"any": [{"resources": {"kinds": ["Pod"], "namespaces": [namespace]}}]},
        "verifyImages": [{
            "imageReferences": [f"{registry}/*"],
            "imageRegistryCredentials": {"allowInsecureRegistry": True},
            "required": True,
            "verifyDigest": True,
            "mutateDigest": False,
            **evidence,
        }],
    }


print(json.dumps({
    "apiVersion": "kyverno.io/v1",
    "kind": "ClusterPolicy",
    "metadata": {"name": "local-image-provenance"},
    "spec": {
        "background": False,
        "failurePolicy": "Fail",
        "validationFailureAction": "Enforce",
        "rules": [
            rule("require-local-signature", {"attestors": trust}),
            rule("require-local-spdx", {
                "attestations": [{"type": "https://spdx.dev/Document", "attestors": trust}],
            }),
        ],
    },
}))
PY
apply_policy "$scratch/policy.json"
kubectl wait clusterpolicy/local-image-provenance --for=condition=Ready --timeout=120s

admit() {
  local fixture=$1 digest
  digest=$(cat "$scratch/$fixture.digest")
  kubectl -n "$namespace" run "$fixture" --image="$cluster_registry/$fixture@$digest" --dry-run=server
}
reject() {
  local fixture=$1 rule=$2 other_rule=$3
  if admit "$fixture" > "$scratch/admission.log" 2>&1; then
    echo "Unexpected admission of $fixture" >&2
    return 1
  fi
  if ! grep -Fq "$rule:" "$scratch/admission.log" ||
     grep -Fq "$other_rule:" "$scratch/admission.log"; then
    cat "$scratch/admission.log" >&2
    return 1
  fi
  echo "$fixture denied by $rule"
}
reject signed-only require-local-spdx require-local-signature
reject attested-only require-local-signature require-local-spdx
admit signed-and-attested
echo "Kyverno admitted the signed image with a signed SPDX attestation"
