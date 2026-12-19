import json
from pathlib import Path
import unittest

from report import report, timestamp

HERE = Path(__file__).parent
NOW = timestamp("2026-12-19T12:00:00Z")


class ReportTests(unittest.TestCase):
    def setUp(self):
        self.cluster = json.loads((HERE / "sample-cluster.json").read_text())
        self.data = json.loads((HERE / "sample-insights.json").read_text())

    def test_sample_reports_blocker_and_staleness(self):
        result = report(self.cluster, self.data, "1.36", NOW, sample=True)
        self.assertIn("**Result:** BLOCKED", result)
        self.assertIn("UNKNOWN | Stale", result)
        self.assertIn("SAMPLE DATA", result)

    def test_passing_fresh_insights_are_not_approval(self):
        self.data["insights"] = [self.data["insights"][1]]
        result = report(self.cluster, self.data, "1.36", NOW)
        self.assertIn("**Result:** INSIGHTS PASSING", result)
        self.assertIn("does not approve", result)

    def test_empty_and_unrelated_insights_are_not_ready(self):
        other = self.data["insights"][1]
        other["kubernetesVersion"] = "1.37"
        self.data["insights"] = [other]
        self.assertIn("INSUFFICIENT DATA", report(self.cluster, self.data, "1.36", NOW))

    def test_stale_missing_and_future_timestamps_cannot_pass(self):
        entry = self.data["insights"][1]
        self.data["insights"] = [entry]
        for date in (None, "2026-12-01T08:00:00Z", "2026-12-20T12:00:00Z"):
            with self.subTest(date=date):
                entry["lastRefreshTime"] = date
                self.assertIn("REVIEW REQUIRED", report(self.cluster, self.data, "1.36", NOW))

    def test_warning_and_nonactive_cluster_cannot_pass(self):
        entry = self.data["insights"][1]
        self.data["insights"] = [entry]
        entry["insightStatus"]["status"] = "WARNING"
        self.assertIn("REVIEW REQUIRED", report(self.cluster, self.data, "1.36", NOW))
        entry["insightStatus"]["status"] = "PASSING"
        self.cluster["cluster"]["status"] = "UPDATING"
        self.assertIn("REVIEW REQUIRED", report(self.cluster, self.data, "1.36", NOW))

    def test_reject_invalid_target_and_incomplete_exports(self):
        with self.assertRaises(ValueError):
            report(self.cluster, self.data, "1.37", NOW)
        self.data["nextToken"] = "incomplete"
        with self.assertRaises(ValueError):
            report(self.cluster, self.data, "1.36", NOW)

    def test_markdown_and_html_cannot_inject_table_markup(self):
        self.data["insights"][0]["name"] = "a|b\n<script>"
        result = report(self.cluster, self.data, "1.36", NOW)
        self.assertIn("a&#124;b &lt;script&gt;", result)
