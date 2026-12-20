# Implementation plan · Local Argo Rollouts

Use the [Spec Kit](https://github.com/github/spec-kit/tree/v1.5.1) specification,
plan and tasks templates for this feature. The pilot was initialized with
Specify CLI 1.5.1 in a temporary workspace. Keep the feature artifacts here.

## Design

Reuse the Kind image builder and the Argo CD parent, ApplicationSet and child
Application. Add an opt-in chart value to render green as a basic Rollout with
stable and canary Services. The parent passes a green image tag through the
ApplicationSet. The test changes this lab parameter to drive each revision
through Argo CD. Let Argo Rollouts own the Service hash selectors.

Install the pinned Rollouts controller before creating the Argo CD parent.
The runner presents distinct HTML for each candidate, checks the stable and
canary Services over loopback port-forwards, and deletes the dedicated cluster
at CI exit. Use an indefinite pause and explicit promote and abort commands.
This demo measures Service routing to ReplicaSets. It has no traffic router.

## Verification

Render the regular and Rollouts variants. Run the existing Kind checks and
the full promotion and abort exercise in GitHub Actions. Record runtime
results from the PR. Existing AWS workflows remain disabled by repository
configuration.
