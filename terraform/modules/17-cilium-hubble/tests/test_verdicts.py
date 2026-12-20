"""Validate the evidence required from Hubble without sending traffic."""
import json
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from verify import evidence


class Verdicts(unittest.TestCase):
    def setUp(self):
        self.flow = {
            "source": {"pod_name": "denied-a"}, "destination": {"pod_name": "server-b"},
            "l4": {"TCP": {"destination_port": 8080}},
            "verdict": "DROPPED", "drop_reason_desc": "POLICY_DENIED",
        }

    def matches(self, verdict="DROPPED"):
        return evidence(json.dumps({"flow": self.flow}), "denied-a", "server-b", verdict)

    def test_policy_drop(self):
        self.assertTrue(self.matches())
        self.flow["drop_reason_desc"] = "INVALID_SOURCE_IP"
        self.assertFalse(self.matches())

    def test_forward(self):
        self.flow["verdict"] = "FORWARDED"
        self.assertTrue(self.matches("FORWARDED"))
        self.assertFalse(self.matches())

    def test_unrelated_traffic(self):
        for key in ("source", "destination", "l4"):
            with self.subTest(key=key):
                original = self.flow.pop(key)
                self.assertFalse(self.matches())
                self.flow[key] = original

    def test_no_evidence(self):
        self.assertFalse(evidence("", "denied-a", "server-b", "DROPPED"))


if __name__ == "__main__":
    unittest.main()
