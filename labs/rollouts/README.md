# Argo Rollouts on local Kind

This lab extends the [local GitOps setup](../gitops/README.md) on a separate
cluster named `color-app-rollouts`. The parent still generates one
`local-color-app` Application for all three colors. Green uses Argo Rollouts
1.11.0. Red and yellow keep their Deployments.

## Run the exercise

Start Docker and install the GitOps lab prerequisites. Check out a published
commit containing this lab. From the repository root run

```sh
bash labs/gitops/lab.sh up --rollouts
```

The lab installs the controller and a matching CLI from checksum-verified
release artifacts. It starts with the original pages, then builds two green
candidates with distinct HTML markers. The runner updates the parent
Application's image parameter, which Argo CD passes through the ApplicationSet
to the existing child Application.

| Check | Expected behavior |
|---|---|
| First candidate pauses | The canary Service serves candidate HTML and the stable Service serves the original HTML. |
| Promote | The stable Service switches to the first candidate. |
| Second candidate pauses | The canary Service serves the second candidate and the stable Service continues serving the first. |
| Abort and recover | The stable ReplicaSet stays the same. The stable Service continues serving the first candidate. Reapplying its tag returns the app to Synced and Healthy. |

This basic canary uses replica counts and two ClusterIP Services. It does
not measure a percentage of user traffic. CI checks exact page content
through loopback port-forwards and requires every assertion to pass.

Use a fresh cluster for a repeatable drill. The local runner leaves the
cluster available for inspection. CI removes it automatically.

```sh
bash labs/gitops/lab.sh down --rollouts
```

See the [Spec Kit pilot](../../specs/003-argo-rollouts/spec.md) for the
acceptance criteria, [plan](../../specs/003-argo-rollouts/plan.md) and
[tasks](../../specs/003-argo-rollouts/tasks.md).
