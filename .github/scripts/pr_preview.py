"""Render and validate a Helm preview contract. Never interact with a cluster."""
import os
import re
import subprocess
import sys
from collections import Counter

COLORS = ("green", "red", "yellow")
EXPECTED = Counter(
    [("Deployment", f"{color}-app") for color in COLORS]
    + [("Service", f"{color}-service") for color in COLORS]
    + [("NetworkPolicy", "default-deny-ingress"), ("NetworkPolicy", "allow-ingress-nginx")]
)


def render(number):
    if not re.fullmatch(r"[1-9][0-9]{0,14}", number):
        raise ValueError("Expected a positive GitHub pull request number")
    namespace = f"pr-{number}"
    args = ["helm", "template", namespace, "helm/app", "--namespace", namespace]
    for key, value in {
        "namespace": namespace,
        "networkPolicy.ingressNamespace": namespace,
        "imageTag": "preview-not-deployable",
        **{f"{color}.image.repository": f"registry.invalid/pr-preview/{color}" for color in COLORS},
    }.items():
        args.extend(("--set-string", f"{key}={value}"))
    for setting in (
        "ingress.enabled=false", "serviceMonitor.enabled=false", "autoscaling.enabled=false",
        "pdb.enabled=false", "topologySpread.enabled=false", "networkPolicy.enabled=true", "replicaCount=1",
    ):
        args.extend(("--set", setting))
    return namespace, subprocess.check_output(
        args, text=True, env={**os.environ, "KUBECONFIG": os.devnull}
    )


def field(block, name, indent=0):
    matches = re.findall(
        rf"(?m)^{(' ' * indent)}{name}: *([^\s#]+) *$", block
    )
    if len(matches) != 1:
        raise ValueError(f"Expected exactly one {name} field")
    return matches[0].strip('"')


def validate(namespace, manifest):
    actual = Counter()
    for doc in re.split(r"(?m)^--- *$", manifest):
        if not doc.strip():
            continue
        kind = field(doc, "kind")
        metadata = re.search(r"(?m)^metadata: *\n((?: +[^\n]*\n)+)", doc)
        if metadata is None:
            raise ValueError(f"No metadata on {kind}")
        name = field(metadata.group(1), "name", 2)
        if kind == "Namespace":
            if name != namespace or actual[(kind, name)]:
                raise ValueError(f"Unexpected namespace: {name}")
            actual[(kind, name)] += 1
            continue
        if field(metadata.group(1), "namespace", 2) != namespace:
            raise ValueError(f"{kind}/{name} rendered outside {namespace}")
        if kind == "Service" and field(doc, "type", 2) != "ClusterIP":
            raise ValueError(f"{name} is not an internal service")
        if kind == "Deployment":
            color = name.removesuffix("-app")
            if re.findall(r'(?m)^ +image: "([^"]+)" *$', doc) != [
                f"registry.invalid/pr-preview/{color}:preview-not-deployable"
            ] or field(doc, "replicas", 2) != "1":
                raise ValueError(f"{name} did not use the preview image and replica count")
        actual[(kind, name)] += 1
    actual.pop(("Namespace", namespace), None)
    if actual != EXPECTED:
        raise ValueError(f"Unexpected resources in offline preview: {dict(actual)}")


def main():
    if len(sys.argv) != 2:
        raise SystemExit("Usage: pr_preview.py PR_NUMBER")
    namespace, manifest = render(sys.argv[1])
    validate(namespace, manifest)
    print("### PR preview contract (render only)")
    print(f"- Namespace: `{namespace}`")
    print("- Three single-replica deployments, three ClusterIP services, and two network policies.")
    print("- No ingress, cluster credentials, or deployment. Images use non-deployable placeholders.")


if __name__ == "__main__":
    main()
