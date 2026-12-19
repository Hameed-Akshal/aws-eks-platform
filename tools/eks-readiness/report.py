"""Produce a conservative Markdown report from EKS CLI JSON. No AWS calls."""
import argparse
from datetime import datetime, timedelta, timezone
import html
import json
from pathlib import Path
import re

CATEGORY = "UPGRADE_READINESS"
PRIORITY = {"ERROR": 0, "UNKNOWN": 1, "WARNING": 2, "PASSING": 3}


def version(value):
    if not isinstance(value, str) or not re.fullmatch(r"1\.[0-9]{1,3}", value):
        raise ValueError("Expected a Kubernetes minor version such as 1.36")
    return int(value.split(".")[1])


def timestamp(value):
    if not isinstance(value, str):
        raise ValueError("Expected an ISO timestamp")
    value = datetime.fromisoformat(value.replace("Z", "+00:00"))
    if value.tzinfo is None:
        raise ValueError("Expected timestamp with an explicit timezone")
    return value.astimezone(timezone.utc)


def freshness(value, now):
    try:
        delta = now - timestamp(value)
    except ValueError:
        return "Unknown"
    if delta < timedelta(0):
        return "Unknown"
    return "Stale" if delta > timedelta(hours=48) else "Current"


def text(value):
    # Keep CLI data inside a single plain-text Markdown table cell.
    raw = " ".join(str(value or "—").split())
    return html.escape(raw, quote=False).replace("|", "&#124;").replace("`", "&#96;").replace("[", "&#91;").replace("]", "&#93;")


def report(cluster_doc, insights_doc, target, now, sample=False):
    cluster = cluster_doc["cluster"]
    current = cluster["version"]
    if version(target) != version(current) + 1:
        raise ValueError("Target must be exactly one minor version above the current cluster")
    source = "SAMPLE DATA — not evidence about any live cluster" if sample else "AWS CLI export (not a live query)"
    entries = insights_doc["insights"]
    if not isinstance(entries, list):
        raise ValueError("Expected the ListInsights insights array")
    if insights_doc.get("nextToken") or insights_doc.get("NextToken"):
        raise ValueError("Incomplete ListInsights export: collect all pages first")
    checks = []
    for item in entries:
        if item.get("category") != CATEGORY or item.get("kubernetesVersion") != target:
            continue
        state = item.get("insightStatus") or {}
        status = state.get("status")
        status = status if status in PRIORITY else "UNKNOWN"
        checked = item.get("lastRefreshTime")
        checks.append((status, freshness(checked, now), item.get("name"), checked, state.get("reason") or item.get("description")))
    checks.sort(key=lambda row: (PRIORITY[row[0]], str(row[2])))
    if any(status == "ERROR" for status, *_ in checks):
        verdict, action = "BLOCKED", "Resolve ERROR findings and recheck with fresh evidence."
    elif cluster.get("status") != "ACTIVE":
        verdict, action = "REVIEW REQUIRED", "Verify the cluster is ACTIVE before assessing an upgrade."
    elif not checks:
        verdict, action = "INSUFFICIENT DATA", "Collect target-version upgrade insights; do not treat an empty scan as a pass."
    elif any(status != "PASSING" or fresh != "Current" for status, fresh, *_ in checks):
        verdict, action = "REVIEW REQUIRED", "Review warnings, unknown states, and stale or missing refresh times."
    else:
        verdict, action = "INSIGHTS PASSING", "Validate nodes, add-ons, workload compatibility and rollback separately before approving an upgrade."
    lines = [
        "# EKS upgrade readiness", "",
        f"**Source:** {source}", "",
        f"**Cluster:** {text(cluster['name'])} | **Version:** {text(current)} → {text(target)}", "",
        f"**Result:** {verdict} | **Matching insights:** {len(checks)}", "",
        f"**Next action:** {action}", "",
        "This report is advisory. It does not approve or execute an upgrade.", "",
        "| Status | Freshness | Check | Refreshed UTC | Evidence |",
        "| --- | --- | --- | --- | --- |",
    ]
    for status, fresh, name, checked, reason in checks:
        try:
            checked = timestamp(checked).isoformat()
        except ValueError:
            checked = "Unknown"
        lines.append("| " + " | ".join(map(text, (status, fresh, name, checked, reason))) + " |")
    if not checks:
        lines.append("| — | — | No matching upgrade insight | — | — |")
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cluster", type=Path, required=True)
    parser.add_argument("--insights", type=Path, required=True)
    parser.add_argument("--target", required=True)
    parser.add_argument("--sample", action="store_true")
    parser.add_argument("--as-of", help="Override the report clock for reproducible sample data")
    args = parser.parse_args()
    if args.as_of and not args.sample:
        parser.error("--as-of requires --sample")
    try:
        now = timestamp(args.as_of) if args.as_of else datetime.now(timezone.utc)
        print(report(json.loads(args.cluster.read_text()), json.loads(args.insights.read_text()),
                     args.target, now, args.sample))
    except (KeyError, ValueError, TypeError, AttributeError, OSError) as exc:
        parser.exit(2, f"Cannot build readiness report: {exc}\n")


if __name__ == "__main__":
    main()
