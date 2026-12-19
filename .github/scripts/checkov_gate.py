"""Keep unchanged Terraform debt visible without blocking unrelated PRs."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from collections import Counter
from datetime import datetime, timezone


# PR #6, platform-team. See .checkov-exceptions.md for scope and remediation.
EXPIRES_AT = datetime.fromisoformat("2027-02-01T00:00:00+00:00")
DEFERRALS = Counter()


def defer(module, resource, *checks):
    for check in checks:
        DEFERRALS[("terraform", f"/modules/{module}/main.tf", resource, check)] = 1


storage_checks = ("CKV_AWS_144", "CKV2_AWS_62")
for bucket in ("loki", "tempo", "access_logs[0]"):
    defer("10-observability", f"aws_s3_bucket.{bucket}", *storage_checks)
defer("05-addons", "aws_s3_bucket.velero", *storage_checks, "CKV_AWS_18")
defer("12-security-services", "aws_s3_bucket.config", *storage_checks, "CKV_AWS_18")
defer("12-security-services", "aws_guardduty_detector.this", "CKV2_AWS_3")
defer("11-msk", "aws_secretsmanager_secret.scram", "CKV2_AWS_57")


def blocking_findings(findings, now):
    if now >= EXPIRES_AT:
        return findings
    return findings - DEFERRALS


def git(*args):
    return subprocess.check_output(["git", *args], text=True).strip()


def terraform_tree(ref):
    try:
        return git("rev-parse", "--verify", "--quiet", "--end-of-options", f"{ref}:terraform")
    except subprocess.CalledProcessError:
        return None


def scan(directory, checkov):
    process = subprocess.run(
        [checkov, "-d", str(directory), "--quiet", "--compact", "--output", "json"],
        cwd=directory, stdout=subprocess.PIPE, text=True, check=False, timeout=240,
    )
    if process.returncode not in (0, 1):
        raise RuntimeError(f"Checkov execution failed with code {process.returncode}")
    loaded = json.loads(process.stdout)
    reports = loaded if isinstance(loaded, list) else [loaded]
    if not reports or not any(report.get("check_type") == "terraform" for report in reports):
        raise RuntimeError("Checkov did not report a Terraform scan")
    findings = Counter()
    parsing_errors = Counter()
    scanned = 0
    for report in reports:
        summary = report["summary"]
        results = report["results"]
        failed = results["failed_checks"]
        if len(failed) != summary["failed"]:
            raise RuntimeError("Checkov findings do not match its summary")
        scanned += summary["passed"] + summary["failed"]
        for item in failed:
            findings[(report["check_type"], item["file_path"], item["resource"], item["check_id"])] += 1
        parsing_errors[report["check_type"]] += summary["parsing_errors"]
    if not scanned:
        raise RuntimeError("Checkov did not evaluate any checks")
    if process.returncode == 1 and not findings and not any(parsing_errors.values()):
        raise RuntimeError("Checkov exited unsuccessfully without findings")
    return findings, parsing_errors


def report(findings, parsing_errors):
    for (framework, path, resource, check_id), count in sorted(findings.items()):
        print(f"{check_id} ({framework}): {path} {resource} [x{count}]")
    for framework, count in sorted(parsing_errors.items()):
        if count:
            print(f"{framework}: {count} parsing error(s)")
    print(f"{sum(findings.values())} findings; {sum(parsing_errors.values())} parsing errors.")


def main():
    workspace = Path.cwd()
    checkov = os.environ["CHECKOV"]
    base = os.environ.get("BASE_SHA", "")
    head_findings, head_parse = scan(workspace / "terraform", checkov)
    now = datetime.now(timezone.utc)
    blocking = blocking_findings(head_findings, now)
    deferred = head_findings - blocking
    if deferred:
        print("::warning::Approved deferrals through 2027-01-31 UTC (PR #6):")
        report(deferred, Counter())
    print("Findings outside active deferrals:")
    report(blocking, head_parse)
    if now >= EXPIRES_AT and head_findings & DEFERRALS:
        print("::error::Checkov deferrals expired. Resolve the reported controls.")
        return 1
    if not blocking and not any(head_parse.values()):
        return 0
    if (
        os.environ.get("GITHUB_EVENT_NAME") != "pull_request"
        or os.environ.get("GITHUB_BASE_REF") != "main"
    ):
        print("Strict scan: this is not a PR into main.")
        return 1
    base_tree = terraform_tree(base) if base else None
    head_tree = terraform_tree("HEAD")
    if not base_tree or not head_tree:
        print("::warning::Strict Checkov scan: Terraform baseline could not be verified.")
        return 1
    if base_tree != head_tree:
        print("Strict scan: Terraform changed.")
        return 1
    with tempfile.TemporaryDirectory(prefix="checkov-base-") as temp:
        checkout = Path(temp) / "base"
        subprocess.run(["git", "worktree", "add", "--detach", str(checkout), base], check=True)
        try:
            base_findings, base_parse = scan(checkout / "terraform", checkov)
        finally:
            subprocess.run(["git", "worktree", "remove", str(checkout)], check=True)
    if blocking - blocking_findings(base_findings, now) or head_parse - base_parse:
        print("New Checkov findings or parsing errors relative to the PR base.")
        return 1
    print("::warning::Checkov findings and parsing errors are unchanged from the base commit. Review the full report above.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
