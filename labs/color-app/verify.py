"""Render both Kustomize profiles offline and check their workload contracts."""

import subprocess
from pathlib import Path

import yaml


def verify(profile, replicas):
    directory = Path(__file__).resolve().parent / profile
    rendered = subprocess.check_output(["kubectl", "kustomize", str(directory)])
    objects = list(yaml.safe_load_all(rendered))
    namespace = f"colors-{profile}"
    resources = {}
    for obj in objects:
        kind, meta = obj["kind"], obj["metadata"]
        if kind == "Namespace":
            assert meta["name"] == namespace
            assert meta["labels"]["pod-security.kubernetes.io/enforce"] == "restricted"
        else:
            assert meta["namespace"] == namespace
        assert kind != "Ingress"
        resources[kind, meta["name"]] = obj.get("spec", {})

    assert ("Namespace", namespace) in resources
    assert resources["NetworkPolicy", "local-http"]["podSelector"] == {}
    for color in ("green", "red", "yellow"):
        name = f"{color}-app"
        deployment = resources["Deployment", name]
        template = deployment["template"]
        selector = resources["Service", f"{color}-service"]["selector"]
        assert selector == deployment["selector"]["matchLabels"] == {"app": name}
        assert selector.items() <= template["metadata"]["labels"].items()
        assert deployment["replicas"] == replicas
        assert template["spec"]["automountServiceAccountToken"] is False
        if profile == "resilient":
            budget = resources["PodDisruptionBudget", name]
            assert budget["selector"]["matchLabels"] == selector
            assert budget["maxUnavailable"] == 1
            spread = template["spec"]["topologySpreadConstraints"][0]
            assert spread["matchLabelKeys"] == ["app"]
            assert spread["labelSelector"]["matchLabels"].items() <= template["metadata"]["labels"].items()
        else:
            assert ("PodDisruptionBudget", name) not in resources
    print(f"{namespace} passed ({len(objects)} objects, {3 * replicas} desired pods)")


if __name__ == "__main__":
    verify("preview", 1)
    verify("resilient", 3)
