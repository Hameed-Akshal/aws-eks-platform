# Implementation plan · Local Gateway API

This spec, plan and task list follow the templates initialized with
[Spec Kit 1.5.1](https://github.com/github/spec-kit/tree/v1.5.1) for this feature.

Use Envoy Gateway 1.10.1 in a dedicated Kind cluster. Install the pinned
controller and API definitions before bootstrapping GitOps. Configure a
GatewayClass with a ClusterIP proxy using EnvoyProxy. Keep controller
installation in the lab bootstrap.

The existing parent and ApplicationSet pass a local Gateway flag to the
color app Helm chart. Render one Gateway and one HTTPRoute with a prefix
match per color. Cross-namespace references are unnecessary.

CI uses a separate job to wait for Gateway and route conditions and check
the response through a loopback port-forward. The existing Rollouts drill
continues to run in its own cluster.
