"""Read-only upstream release report. Never modify refs, pins or deployments."""
from concurrent.futures import ThreadPoolExecutor
from functools import lru_cache
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from inventory import inventory


def get(url):
    headers = {"User-Agent": "eks-platform-release-check"}
    if url.startswith("https://api.github.com/") and os.getenv("GH_TOKEN"):
        headers["Authorization"] = "Bearer " + os.environ["GH_TOKEN"]
    with urlopen(Request(url, headers=headers), timeout=20) as response:
        return json.load(response)


def version(tag):
    clean = re.sub(r"^(?:release-|curl-|jq-|kustomize/v|v)", "", tag).replace("_", ".")
    if re.fullmatch(r"\d+\.\d+(?:\.\d+)?", clean):
        return tuple(map(int, clean.split(".")))
    return ()


def helm_index(host):
    # Use Helm's own parser and version ordering in a fresh cache per repository.
    with tempfile.TemporaryDirectory() as folder:
        env = {"HOME": folder, "PATH": os.environ["PATH"]}

        def helm(*args):
            return subprocess.run(["helm", *args], check=True, text=True, env=env,
                                  timeout=100, capture_output=True).stdout

        helm("repo", "add", "upstream", "https://" + host)
        return {row["name"].split("/", 1)[1]: row["version"]
                for row in json.loads(helm("search", "repo", "upstream/", "-o", "json"))}


@lru_cache(None)
def latest(source):
    if source == "kubernetes-sigs/kustomize":
        releases = get("https://api.github.com/repos/kubernetes-sigs/kustomize/releases?per_page=50")
        return max((r["tag_name"] for r in releases if r["tag_name"].startswith("kustomize/v")
                    and not r["prerelease"] and version(r["tag_name"])), key=version)
    if source.startswith("tf:"):
        return get("https://registry.terraform.io/v1/providers/" + source[3:])["version"]
    if source.startswith("pypi:"):
        return get(f"https://pypi.org/pypi/{source[5:]}/json")["info"]["version"]
    api = "https://api.github.com/repos/" + source
    try:
        tag = get(api + "/releases/latest")["tag_name"]
        if version(tag):
            return tag
    except HTTPError as exc:
        if exc.code != 404:
            raise
    tags = get(api + "/tags?per_page=100")
    return max((t["name"] for t in tags if version(t["name"])), key=version)


def compare(tool, tag):
    target = version(tag)
    if not target:
        raise ValueError("No stable version found")
    if not tool.pins:
        return "Review · " + tool.note
    if all(re.fullmatch("[0-9a-f]{40}", pin) for pin in tool.pins):
        sha = get(f"https://api.github.com/repos/{tool.source}/commits/{tag}")["sha"]
        return "Matches" if set(tool.pins) == {sha} else "Review · release SHA differs"
    current = [version(pin) for pin in tool.pins]
    if not all(current):
        raise ValueError("Unsupported pin")
    if any(pin < target[:len(pin)] for pin in current):
        return "Newer upstream"
    if any(pin > target[:len(pin)] for pin in current):
        return "Review · ahead of upstream"
    return "Matches"


ERRORS = (URLError, OSError, ValueError, KeyError, subprocess.SubprocessError, TypeError)


def scan(tools):
    repos = sorted({t.source.split(":")[1] for t in tools if t.source.startswith("helm:")})
    indexes = {}

    def fetch(host):
        try:
            indexes[host] = helm_index(host)
        except ERRORS as exc:
            print(host, type(exc).__name__)

    def check(tool):
        try:
            if tool.source.startswith("helm:"):
                _, host, chart = tool.source.split(":")
                tag = indexes[host][chart]
            else:
                tag = latest(tool.source)
            return tool, tag, compare(tool, tag)
        except ERRORS as exc:
            print(tool.name, type(exc).__name__, getattr(exc, "code", ""))
            return tool, "unavailable", "Lookup failed"

    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(fetch, repos))
        return list(pool.map(check, tools))


def report(rows):
    newer = sum(status == "Newer upstream" for _, _, status in rows)
    failed = sum(status == "Lookup failed" for _, _, status in rows)
    lines = ["## Platform updates", "",
             f"Checked {len(rows)} components. {newer} have newer upstream versions. {failed} lookups failed.", "",
             "Upstream candidates only. Check EKS/MSK compatibility, image variants and digests before upgrading.",
             "Matches compares version pins at their configured precision. Review inherited versions separately.",
             "", "| Maintenance branch | Component | Repository pins | Upstream | Result |",
             "|---|---|---|---|---|"]
    for tool, tag, status in sorted(rows, key=lambda r: (r[0].branch, r[0].name)):
        pins = ", ".join(tool.pins) or "—"
        src = tool.source
        if src.startswith("helm:"):
            url = "https://" + src.split(":")[1] + "/index.yaml"
        elif src.startswith("tf:"):
            url = "https://registry.terraform.io/providers/" + src[3:]
        elif src.startswith("pypi:"):
            url = "https://pypi.org/project/" + src[5:]
        else:
            url = "https://github.com/" + src + "/releases"
        lines.append(f"| `{tool.branch}` | [{tool.name}]({url}) | {pins} | {tag} | {status} |")
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    rows = scan(list(inventory().values()))
    markdown = report(rows)
    print(markdown)
    if os.getenv("GITHUB_STEP_SUMMARY"):
        Path(os.environ["GITHUB_STEP_SUMMARY"]).write_text(markdown)
    if any(status == "Lookup failed" for _, _, status in rows):
        raise SystemExit("Incomplete report. Review failed lookups in the summary and rerun.")
