from collections import Counter
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase
from unittest.mock import patch

import checkov_gate


class StrictGateTests(TestCase):
    def run_gate(self, findings, errors):
        env = {"CHECKOV": "checkov", "GITHUB_EVENT_NAME": "pull_request",
               "GITHUB_BASE_REF": "main", "BASE_SHA": "base"}
        with patch.dict("os.environ", env), \
                patch.object(checkov_gate, "scan", return_value=(findings, errors)), \
                patch.object(checkov_gate, "terraform_tree", side_effect=["old", "new"]):
            return checkov_gate.main()

    def test_previously_deferred_finding_blocks_terraform_change(self):
        finding = ("terraform", "/modules/05-addons/main.tf", "aws_s3_bucket.velero", "CKV_AWS_18")
        self.assertEqual(self.run_gate(Counter({finding: 1}), Counter()), 1)

    def test_parse_error_blocks_terraform_change(self):
        self.assertEqual(self.run_gate(Counter(), Counter(terraform=1)), 1)

    def test_clean_scan_passes(self):
        self.assertEqual(self.run_gate(Counter(), Counter()), 0)

    def test_missing_helm_results_block_even_if_terraform_passes(self):
        with TemporaryDirectory() as temp:
            root = Path(temp)
            for name in ("stack", "agent"):
                chart = root / "modules" / name / "chart"
                chart.mkdir(parents=True)
                (chart / "Chart.yaml").touch()
            reports = [{"check_type": "terraform"}]
            with self.assertRaisesRegex(RuntimeError, "modules/agent/chart"):
                checkov_gate.verify_chart_coverage(root, reports)
            results = {"passed_checks": [{"file_path": "/modules/agent/chart/templates/agent.yaml"}]}
            reports.append({"check_type": "helm", "results": results})
            with self.assertRaisesRegex(RuntimeError, "modules/stack/chart"):
                checkov_gate.verify_chart_coverage(root, reports)
            results["failed_checks"] = [{"file_path": "/modules/stack/chart/stack/templates/job.yaml"}]
            checkov_gate.verify_chart_coverage(root, reports)
