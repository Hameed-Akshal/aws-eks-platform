import unittest
from unittest.mock import patch
from urllib.error import URLError

from inventory import Tool, inventory
from check import compare, report, scan, version


class Updates(unittest.TestCase):
    def test_numeric_order_and_stable_only(self):
        self.assertGreater(version("v1.10.0"), version("v1.9.9"))
        self.assertFalse(version("v2.0.0-rc1"))
        self.assertEqual(version("curl-8_18_0"), (8, 18, 0))

    def test_multiple_environments_and_minor_pins(self):
        self.assertEqual(compare(Tool("eks", "", ("1.35",)), "v1.35.4"), "Matches")
        self.assertEqual(compare(Tool("eks", "", ("1.34", "1.35")), "v1.35.4"), "Newer upstream")

    def test_inventory(self):
        tools = inventory()
        for tool in tools.values():
            self.assertTrue(tool.branch.startswith("updates/"))
        self.assertEqual(tools["istio"].branch, "updates/terraform/16-istio-kiali")
        self.assertEqual(tools["action-actions-checkout"].branch, "updates/ci")
        self.assertEqual(tools["chaos-mesh"].branch, "updates/terraform/18-chaos-mesh")
        self.assertIn("provider-hashicorp-aws", tools)
        self.assertTrue(tools["helm"].pins)

    @patch("check.get", return_value={"sha": "a" * 40})
    def test_commit_pin(self, _):
        self.assertEqual(compare(Tool("karpenter", "x/y", ("a" * 40,)), "v1.0.0"), "Matches")

    @patch("check.helm_index", return_value={"loki": "7.0.0"})
    @patch("check.latest", side_effect=URLError("offline"))
    def test_failure_keeps_other_results(self, _, __):
        rows = scan([Tool("loki", "helm:repo:loki", ("6.0.0",)), Tool("helm", "helm/helm")])
        self.assertIn("Newer upstream", report(rows))
        self.assertIn("Lookup failed", report(rows))
        self.assertIn("updates/terraform/10-observability", report(rows))


if __name__ == "__main__":
    unittest.main()
