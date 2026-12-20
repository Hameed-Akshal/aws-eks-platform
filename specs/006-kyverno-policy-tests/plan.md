# Implementation plan · Kyverno policy tests

Follow the Specify CLI 1.5.1 spec, plan and tasks structure. Test the existing
`ClusterPolicy` resources directly with the checksum-verified Kyverno 1.19.2
CLI. Kyverno 1.20 removes execution of those legacy policy types. Migration
to CEL policies has separate scope.

Use the same fixtures in a fresh Kind cluster and test admission with server
dry runs. Require the expected Kyverno policy name in each denial. Fix the
probe presence check that the valid fixture exposed. Keep signature
verification against ECR outside the account-free exercise.
