# Kyverno policy tests without AWS

Test the four [baseline policies](../../kubernetes/policies/baseline-policies.yaml)
against synthetic Pods. The fixture suite checks a compliant Pod, one
violation per policy, and a Pod in another namespace.

| Rule | Negative fixture |
|---|---|
| Image tag | Explicit latest tag |
| Resource requests and limits | Omitted resources |
| Probes | Missing liveness probe |
| Non-root | Explicit container runAsNonRoot false |

Run from the repository root. Both scripts fetch checksum-verified Kyverno
1.19.2 artifacts. The CLI test needs no cluster. The admission check also
needs Docker, Kind and kubectl.

```sh
bash labs/kyverno/verify.sh offline
bash labs/kyverno/verify.sh admission
```

The admission test creates a fresh Kind cluster, installs Kyverno and uses
server-side dry runs. It checks the expected policy name on each rejection
and deletes its cluster on exit. It leaves an existing cluster with the
same name alone. CI runs both modes.

The tests exercise the legacy baseline ClusterPolicy resources. Kyverno
1.20 removed execution of those resource types, so upgrade only after
migrating the policies and fixtures. The ECR/Cosign image verification
policy requires separate live validation.

## Local image provenance (SEC-006)

Use Docker, Kind, kubectl, Python 3, Cosign 2.6.6 and Crane 0.22.1.
Leave TCP port 15000 free on loopback, then run from the repository root.

```sh
bash labs/kyverno/verify.sh provenance
```

The lab creates an isolated Kind cluster and starts a ClusterIP OCI
registry with a temporary loopback forward. It generates a disposable
Cosign key pair, pushes three fixture images, and attaches signatures and
signed SPDX 2.3 SBOM attestations to the selected image digests. Kyverno
verifies the evidence against the generated public key.

| Image evidence | Expected server-side dry run |
|---|---|
| Valid signature and signed SPDX SBOM | Admitted |
| Valid signature only | Denied by the SPDX attestation rule |
| Signed SPDX SBOM only | Denied by the image signature rule |

The fixture images are evaluated at admission and are never scheduled.
The loopback forward, private key and Kind cluster are removed when the
lab exits. The disposable registry uses HTTP and the signing key is
local. The [ECR policy](../../kubernetes/policies/verify-images.yaml) uses
GitHub's keyless identity and requires separate live verification.
[Kyverno image verification](https://release-1-19-0.kyverno.io/docs/policy-types/cluster-policy/verify-images/overview/)

[Specification](../../specs/006-kyverno-policy-tests/spec.md) ·
[Plan](../../specs/006-kyverno-policy-tests/plan.md) ·
[Tasks](../../specs/006-kyverno-policy-tests/tasks.md)
