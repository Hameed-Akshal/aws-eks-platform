# Feature specification · Kyverno policy tests

## User story

As a platform contributor, I can test baseline policy changes before
deploying them to EKS and see that the admission webhook denies the intended
violations on a disposable Kind cluster.

## Acceptance criteria

- Each baseline rule passes a compliant Pod, rejects its intended violation
  and skips a Pod in a different namespace in the CLI fixtures.
- The admission webhook accepts the compliant and out-of-scope fixtures.
  It rejects the four violating fixtures for their expected policy names.
- Dry-run requests create no test Pods. The Kind test needs no AWS account.
