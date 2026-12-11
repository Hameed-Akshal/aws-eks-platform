"""Validate alert metadata and local runbook references without cluster credentials."""

import re
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
RULES = ROOT / "terraform/modules/10-observability/rules/loki-rules.yaml"
PREFIX = "https://github.com/Hameed-Akshal/aws-eks-platform/blob/main/"
RUNBOOK = re.compile(r"(docs/runbooks/[a-z0-9][a-z0-9/-]*\.md)#([a-z0-9-]+)")


class UniqueKeysLoader(yaml.SafeLoader):
    def construct_mapping(self, node, deep=False):
        mapping = {}
        for key_node, value_node in node.value:
            key = self.construct_object(key_node, deep=deep)
            if not isinstance(key, str) or key in mapping:
                raise ValueError(f"duplicate or non-string YAML key: {key!r}")
            mapping[key] = self.construct_object(value_node, deep=deep)
        return mapping


def check(condition, message):
    if not condition:
        raise ValueError(message)


def nonempty(value):
    return isinstance(value, str) and bool(value.strip())


def validate(file=RULES, root=ROOT):
    data = yaml.load(file.read_text(encoding="utf-8"), Loader=UniqueKeysLoader)
    groups = data.get("groups") if isinstance(data, dict) else None
    check(isinstance(groups, list) and groups, "expected nonempty groups")
    group_names, alerts = set(), set()
    for group in groups:
        check(isinstance(group, dict), "group must be a mapping")
        group_name = group.get("name")
        check(nonempty(group_name) and group_name not in group_names, "missing or duplicate group name")
        group_names.add(group_name)
        rules = group.get("rules")
        check(isinstance(rules, list) and rules, f"{group_name}: expected nonempty rules")
        for rule in rules:
            check(isinstance(rule, dict), f"{group_name}: rule must be a mapping")
            name = rule.get("alert")
            check(nonempty(name) and name not in alerts, f"{group_name}: missing or duplicate alert name")
            alerts.add(name)
            check(nonempty(rule.get("expr")), f"{name}: missing LogQL expression")
            labels = rule.get("labels")
            check(isinstance(labels, dict) and nonempty(labels.get("severity")), f"{name}: missing severity")
            annotations = rule.get("annotations")
            check(isinstance(annotations, dict), f"{name}: missing annotations")
            for key in ("summary", "description"):
                check(nonempty(annotations.get(key)), f"{name}: missing {key}")
            url = annotations.get("runbook_url")
            match = RUNBOOK.fullmatch(url.removeprefix(PREFIX)) if isinstance(url, str) and url.startswith(PREFIX) else None
            check(match is not None, f"{name}: expected a link to a runbook on main")
            path, anchor = match.groups()
            anchor_line = f'<a id="{anchor}"></a>'
            runbook = (root / path).resolve()
            check(runbook.is_relative_to(root.resolve()), f"{name}: runbook leaves repository")
            lines = runbook.read_text(encoding="utf-8").splitlines() if runbook.is_file() else []
            check(anchor_line in lines, f"{name}: missing {path}#{anchor}")
    return len(alerts)


if __name__ == "__main__":
    try:
        print(f"Validated {validate()} Loki alert definitions and runbook references")
    except (OSError, ValueError, yaml.YAMLError) as exc:
        print(f"Loki rule validation failed: {exc}", file=sys.stderr)
        sys.exit(1)
