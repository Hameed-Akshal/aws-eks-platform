# Implementation plan · Local Kubernetes security checks

Use the spec, plan and tasks templates from Specify CLI 1.5.1 initialized
in a temporary workspace. Keep the feature artifacts beside the roadmap.

Download pinned Kubescape and kube-bench binaries and verify their checksums.
Render one manifest file per Helm profile and run Kubescape's NSA framework
with an empty kubeconfig. Use the upstream framework distributed at scan time.

Create a fresh Docker-backed Kind cluster and run kube-bench inside the
control-plane node container. Use the version reported by its kubelet to
select the packaged CIS profile. Validate the JSON before summarizing it.

Run both scripts in GitHub Actions. CI checks scanner execution and report
coverage. Existing security gates continue handling enforcement.
