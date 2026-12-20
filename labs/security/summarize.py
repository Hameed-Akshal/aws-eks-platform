"""Validate scanner output and show report-only findings in CI."""
import json
import os
import sys
from pathlib import Path


def kubescape(report):
    if not report.get("results"):
        raise ValueError("Kubescape returned no resource results")
    controls = report["summaryDetails"]["controls"]
    if not controls:
        raise ValueError("Kubescape returned no controls")
    lines = [f"Evaluated {len(report['results'])} resources against {len(controls)} controls."]
    for control_id, control in sorted(controls.items()):
        failed = control["ResourceCounters"]["failedResources"]
        if failed:
            lines.append(f"- {control_id} · {control['name']} · {failed} failing resources")
    return lines


def kube_bench(report):
    controls = report.get("Controls", [])
    ids = {str(control["id"]) for control in controls}
    if not {"1", "2", "3", "4", "5"}.issubset(ids):
        raise ValueError(f"Expected CIS sections 1 through 5, got {sorted(ids)}")
    lines = ["| CIS section | Pass | Fail | Warn | Info |", "|---|---:|---:|---:|---:|"]
    findings = []
    for control in controls:
        checks = [check for group in control["tests"] for check in group["results"]]
        if not checks:
            raise ValueError(f"No checks returned for CIS section {control['id']}")
        counts = [sum(check["status"].upper() == status for check in checks)
                  for status in ("PASS", "FAIL", "WARN", "INFO")]
        lines.append(f"| {control['id']} {control['text']} | " + " | ".join(map(str, counts)) + " |")
        for check in checks:
            status = check["status"].upper()
            if status != "PASS":
                findings.append(f"- {status} · {check['test_number']} · {check['test_desc']}")
    return lines + ["", "Checks requiring review"] + findings


def main():
    tool, path, profile = sys.argv[1:]
    report = json.loads(Path(path).read_text())
    lines = {"kubescape": kubescape, "kube-bench": kube_bench}[tool](report)
    output = "\n".join([f"### {tool} · {profile}", "", *lines, ""])
    print(output)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write(output + "\n")


if __name__ == "__main__":
    main()
