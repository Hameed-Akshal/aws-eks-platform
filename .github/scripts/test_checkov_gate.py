from collections import Counter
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
