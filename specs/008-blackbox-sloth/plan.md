# Implementation plan · Synthetic availability on Kind

Follow the Spec Kit 1.5.1 spec, plan and tasks templates initialized for
this feature in a temporary workspace.

Use a dedicated Kind cluster with the existing color Helm release. Install
checksum-verified Sloth to generate Prometheus recording rules from the
local SLO specification. Deploy digest-pinned Blackbox Exporter and
Prometheus as ClusterIP workloads. Scrape one HTTP 200 probe per color
and scope SLO calculations to the synthetic job and color labels.

Check the generated rules with promtool. Use fixed fixtures for healthy,
failed and missing samples. In CI, assert baseline, failure and recovery
against the live Prometheus API through a loopback port-forward.
