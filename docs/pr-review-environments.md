# PR review environments

Phase 1 is an **offline Helm render check** in PR deployment smoke. It does
not create a namespace, publish an image, deploy workloads, or expose a URL.
A successful check posts the expected namespace and resource counts in the
Actions summary. Run the same check locally from the repository root:

```sh
python3 .github/scripts/pr_preview.py 42
```

The chart renders in `pr-42` with one replica per color, internal services,
no Ingress, and placeholder images on `registry.invalid`. Do not apply
this output to a cluster. The check has no AWS credentials, OIDC permission,
or Kubernetes context and is suitable for pull requests from forks.

## Next phase: one live dev pilot

1. Require an approved dev environment and same-repository PRs for live deploys.
   Keep PR rendering separate from the trusted rollout; do not use
   `pull_request_target` to run untrusted PR code with credentials.
2. Bootstrap a restricted execution identity, quota, limits, and network policy
   for preview namespaces. Confirm dev's network policy enforcement.
   Use immutable scan-passing image digests and authenticated preview access.
3. Close or merge triggers a trusted, idempotent cleanup of the owned
   `pr-<number>` namespace. Verify ownership labels and add a bounded TTL
   fallback before enabling automatic previews.
4. Demonstrate isolation and cleanup with two simultaneous PRs before rollout.
   No stage or production access.

## Load testing boundary

The [k6 baseline](../labs/k6/README.md) runs against loopback in CI. A live test needs a dedicated approved host. An offline
render produces no test URL. If previews become live, bind tests to the
specific preview, stop traffic before cleanup and reject arbitrary PR URLs.
