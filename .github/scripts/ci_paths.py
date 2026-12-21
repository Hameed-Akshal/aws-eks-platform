"""Route CI jobs using the complete Git diff for the triggering event."""

import json
import os
from pathlib import Path
import subprocess


APP_RUNTIME = ("apps/", "helm/app/", "labs/kind/")
GITOPS_RUNTIME = (*APP_RUNTIME, "argocd/local/", "labs/gitops/")
CI_ROUTER = (
    ".github/workflows/ci-checks.yml",
    ".github/scripts/ci_paths.py",
    ".github/scripts/test_ci_paths.py",
)
ROUTES = {
    "workflow": (".github/workflows/", ".github/scripts/", ".github/actionlint.yaml"),
    "terraform": ("terraform/", ".tflint.hcl", ".github/scripts/checkov_gate.py"),
    "manifests": (
        "helm/app/", "kubernetes/", "labs/chaos/",
        "terraform/modules/16-istio-kiali/chart/",
        "terraform/modules/17-cilium-hubble/chart/",
        "terraform/modules/17-cilium-hubble/tests/test_verdicts.py",
        "terraform/modules/18-chaos-mesh/chart/",
    ),
    "kind": APP_RUNTIME,
    "rollouts": (*GITOPS_RUNTIME, "labs/rollouts/"),
    "security": ("helm/app/", "labs/kind/values.yaml", "labs/security/"),
    "gateway": (*GITOPS_RUNTIME, "labs/gateway/"),
    "kyverno": ("kubernetes/policies/", "labs/kyverno/"),
    "otel": (*APP_RUNTIME, "labs/otel/"),
    "blackbox": (*APP_RUNTIME, "labs/blackbox/"),
    "crossplane": ("labs/crossplane/",),
    "keycloak": ("labs/keycloak/",),
    "k6": ("labs/k6/", *(f"apps/{color}/index.html" for color in ("green", "red", "yellow"))),
}


def matching_routes(paths):
    paths = {path for path in paths if not path.lower().endswith(".md")}
    if paths.intersection(CI_ROUTER):
        return set(ROUTES)
    return {
        route for route, patterns in ROUTES.items()
        if any(
            path.startswith(pattern) if pattern.endswith("/") else path == pattern
            for path in paths for pattern in patterns
        )
    }


def changed_paths(event):
    if "pull_request" in event:
        pr = event["pull_request"]
        revision = f'{pr["base"]["sha"]}...{pr["head"]["sha"]}'
    else:
        revision = f'{event["before"]}..{event["after"]}'
    changed = subprocess.check_output(
        ["git", "diff", "--no-renames", "--name-only", "-z", revision, "--"],
    )
    return {os.fsdecode(path) for path in changed.split(b"\x00") if path}


def main():
    event = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text())
    try:
        selected = matching_routes(changed_paths(event))
    except subprocess.CalledProcessError:
        # For example, the previous commit might be unavailable after a force push.
        print("::warning::Git diff unavailable. Running every CI check.")
        selected = set(ROUTES)
    with Path(os.environ["GITHUB_OUTPUT"]).open("a") as output:
        for route in ROUTES:
            print(f"{route}={str(route in selected).lower()}", file=output)
    print("Selected checks:", ", ".join(sorted(selected)) or "none")


if __name__ == "__main__":
    main()
