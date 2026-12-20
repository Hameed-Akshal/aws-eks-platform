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

[Specification](../../specs/006-kyverno-policy-tests/spec.md) ·
[Plan](../../specs/006-kyverno-policy-tests/plan.md) ·
[Tasks](../../specs/006-kyverno-policy-tests/tasks.md)
