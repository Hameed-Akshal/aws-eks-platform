"""Exercise the scanner CLIs using disposable inputs without deploying resources."""

import hashlib
import io
import json
import os
from pathlib import Path
import re
import subprocess
import tarfile
from tempfile import TemporaryDirectory
from unittest import TestCase, main

ROOT = Path(__file__).resolve().parents[2]
TFSEC_RULE = "aws-iam-no-policy-wildcards"
FLOW_LOGS = "aws_iam_role_policy.flow_logs[0]"
EXTRA_POLICY = "aws_iam_role_policy.fixture[0]"
CHECKOV_RULE = "CKV_AWS_3"
TRIVY_EXCEPTION = "CVE-2021-23337"
TRIVY_UNRELATED = "CVE-2021-44906"

def add_tar_entry(archive, name, content):
    entry = tarfile.TarInfo(name)
    entry.size = len(content)
    archive.addfile(entry, io.BytesIO(content))


def write_fixture_image(path):
    """Create a Docker archive containing only package metadata."""
    layer = io.BytesIO()
    with tarfile.open(fileobj=layer, mode="w") as archive:
        for name, version in (("lodash", "4.17.20"), ("minimist", "1.2.5")):
            package = {"name": name, "version": version}
            add_tar_entry(archive, f"app/node_modules/{name}/package.json", json.dumps(package).encode())
    layer_bytes = layer.getvalue()
    config = {
        "architecture": "amd64",
        "os": "linux",
        "rootfs": {"type": "layers", "diff_ids": ["sha256:" + hashlib.sha256(layer_bytes).hexdigest()]},
    }
    manifest = [{"Config": "config.json", "RepoTags": ["sec-010-fixture:ci"], "Layers": ["layer.tar"]}]
    with tarfile.open(path, mode="w") as archive:
        add_tar_entry(archive, "manifest.json", json.dumps(manifest).encode())
        add_tar_entry(archive, "config.json", json.dumps(config).encode())
        add_tar_entry(archive, "layer.tar", layer_bytes)


class ScannerGateTests(TestCase):
    def setUp(self):
        work = TemporaryDirectory(prefix="sec-010-")
        self.addCleanup(work.cleanup)
        self.work = Path(work.name)

    def scan(self, tool, args, expected_status, env=None):
        executable = os.environ.get(tool.upper(), tool)
        result = subprocess.run(
            [executable, *args], cwd=self.work, env=env,
            capture_output=True, text=True, timeout=120, check=False,
        )
        self.assertEqual(result.returncode, expected_status, result.stderr + result.stdout)
        return json.loads(result.stdout)

    def test_trivy_fixable_findings_and_exception_expiry(self):
        image = self.work / "fixture.tar"
        write_fixture_image(image)
        cache_dir = Path(os.environ["TRIVY_CACHE_DIR"]).resolve()
        args = [
            "image", "--input", str(image), "--cache-dir", str(cache_dir),
            "--offline-scan", "--skip-db-update", "--skip-java-db-update",
            "--scanners", "vuln", "--severity", "HIGH,CRITICAL", "--ignore-unfixed",
            "--exit-code", "1", "--format", "json",
        ]

        def findings(ignorefile):
            report = self.scan("trivy", [*args, "--ignorefile", str(ignorefile)], 1)
            vulnerabilities = [
                item for result in report["Results"] for item in result.get("Vulnerabilities", [])
            ]
            for item in vulnerabilities:
                self.assertIn(item["Severity"], {"HIGH", "CRITICAL"})
                self.assertTrue(item["FixedVersion"])
            return {(item["PkgName"], item["VulnerabilityID"]) for item in vulnerabilities}

        checked_in_ignore = ROOT / ".trivyignore"
        baseline = findings(checked_in_ignore)
        exception = ("lodash", TRIVY_EXCEPTION)
        self.assertIn(exception, baseline)
        self.assertIn(("minimist", TRIVY_UNRELATED), baseline)
        temporary_ignore = self.work / ".trivyignore"
        original = checked_in_ignore.read_text().rstrip()
        temporary_ignore.write_text(f"{original}\n# Synthetic fixture only\n{TRIVY_EXCEPTION} exp:2099-01-01\n")
        self.assertEqual(findings(temporary_ignore), baseline - {exception})
        temporary_ignore.write_text(f"{original}\n{TRIVY_EXCEPTION} exp:2000-01-01\n")
        self.assertEqual(findings(temporary_ignore), baseline)

    def test_tfsec_flow_logs_exception_is_resource_scoped(self):
        module = ROOT / "terraform/modules/01-vpc"
        for source in module.glob("*.tf"):
            (self.work / source.name).write_text(source.read_text())

        main_tf = self.work / "main.tf"
        content = main_tf.read_text()
        directive = re.search(
            rf"^#tfsec:ignore:{TFSEC_RULE}:exp:(\d{{4}}-\d{{2}}-\d{{2}})\n"
            r'resource "aws_iam_role_policy" "flow_logs" \{', content, re.MULTILINE,
        )
        self.assertIsNotNone(directive)
        self.assertIn(directive[1], (ROOT / ".tfsec-exclusions.md").read_text())
        resource_start = content.index('resource "aws_iam_role_policy" "flow_logs"', directive.start())
        resource_end = content.index("\n}", resource_start) + len("\n}")
        sibling = content[resource_start:resource_end].replace('"flow_logs" {', '"fixture" {', 1)
        (self.work / "fixture.tf").write_text(sibling + "\n")
        args = ["--filter-results", TFSEC_RULE, "--format", "json", "."]

        def resources(*extra):
            report = self.scan("tfsec", [*extra, *args], 1)
            self.assertEqual({item["long_id"] for item in report["results"]}, {TFSEC_RULE})
            return {item["resource"] for item in report["results"]}

        self.assertEqual(resources("--no-ignores"), {FLOW_LOGS, EXTRA_POLICY})
        self.assertEqual(resources(), {EXTRA_POLICY})
        start, end = directive.span(1)
        main_tf.write_text(content[:start] + "2000-01-01" + content[end:])
        self.assertEqual(resources(), {FLOW_LOGS, EXTRA_POLICY})

    def test_checkov_inline_exception_leaves_unrelated_volume_blocking(self):
        target = self.work / "fixture.tf"

        def volume(name, encrypted, comment=""):
            return (
                f'resource "aws_ebs_volume" "{name}" {{\n'
                f"{comment}  availability_zone = \"us-east-1a\"\n"
                f"  encrypted = {encrypted}\n"
                "}\n"
            )

        args = ["-f", str(target), "--framework", "terraform", "--check", CHECKOV_RULE,
                "--compact", "--output", "json"]
        env = {key: value for key, value in os.environ.items() if key != "BC_API_KEY"}
        env["CHECKOV_SKIP_DOWNLOAD"] = "true"

        def scan_volume(expected_status):
            report = self.scan("checkov", args, expected_status, env)
            self.assertEqual(report["summary"]["parsing_errors"], 0)
            counts = {}
            for result in ("passed", "failed", "skipped"):
                checks = report["results"][f"{result}_checks"]
                self.assertTrue(all(check["check_id"] == CHECKOV_RULE for check in checks))
                counts[result] = {check["resource"] for check in checks}
            return counts

        first = "aws_ebs_volume.fixture"
        second = "aws_ebs_volume.control"
        target.write_text(volume("fixture", "false") + volume("control", "false"))
        self.assertEqual(scan_volume(1), {"passed": set(), "failed": {first, second}, "skipped": set()})
        skip = f"  #checkov:skip={CHECKOV_RULE}: Synthetic SEC-010 fixture only\n"
        target.write_text(volume("fixture", "false", skip) + volume("control", "false"))
        self.assertEqual(scan_volume(1), {"passed": set(), "failed": {second}, "skipped": {first}})
        target.write_text(volume("fixture", "true") + volume("control", "true"))
        self.assertEqual(scan_volume(0), {"passed": {first, second}, "failed": set(), "skipped": set()})


if __name__ == "__main__":
    main()
