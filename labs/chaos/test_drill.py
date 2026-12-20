"""Offline tests. No kubeconfig, AWS access or fault injection."""
from contextlib import nullcontext
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch

import drill


class Drill(unittest.TestCase):
    def test_cluster_guard(self):
        cluster = dict(name="dev-lab-004", endpoint="lab", status="ACTIVE", tags={"DisposableLab": "LAB-004"})
        drill.check_target("dev-lab-004", cluster, "lab")
        for name, endpoint, tags in [("prod-lab-004", "lab", cluster["tags"]),
                                     ("dev-lab-004", "shared", cluster["tags"]),
                                     ("dev-lab-004", "lab", {})]:
            with self.assertRaises(SystemExit):
                drill.check_target(name, dict(cluster, name=name, tags=tags), endpoint)

    def test_scope(self):
        obj = drill.experiment()
        drill.validate_fault(obj)
        for changes in [{"selector": {"namespaces": ["kube-system"]}}, {"mode": "all"},
                        {"duration": "1h"}, {"remoteCluster": "prod"}, {"action": "pod-kill"}]:
            with self.assertRaises(ValueError):
                drill.validate_fault(dict(obj, spec={**obj["spec"], **changes}))

    def test_ci_cannot_inject(self):
        with patch.dict(drill.os.environ, {"CI": "true"}), patch.object(drill.sys, "argv", [
                "drill.py", "--run", "dev", "--confirm-cluster", "dev-lab-004", "--stop-operator", "test"
        ]), patch.object(drill, "execute") as command, patch.object(drill.sys, "stderr"):
            with self.assertRaises(SystemExit):
                drill.main()
            command.assert_not_called()

    def simulate(self, counts, guard=True):
        states = iter(counts)
        self.commands = []

        def fake(*args, body=None):
            self.commands.append(args[:2])
            if args[:2] == ("get", "pods"):
                n = next(states)
                return json.dumps({"items": [{"metadata": {}, "status": {"conditions": [
                    {"type": "Ready", "status": str(i < n)}]}} for i in range(2)]})
            if args[:2] == ("get", "podchaos"):
                return '{"items":[]}'
            return body

        proc = Mock()
        proc.poll.return_value = None
        proc.wait.return_value = 0
        denial = Mock(returncode=1 if guard else 0, stderr="Only the ten-second LAB-004")
        with tempfile.TemporaryDirectory() as tmp, patch.object(drill, "execute", fake), \
                patch.object(drill, "child", return_value=nullcontext(proc)), \
                patch.object(drill.subprocess, "run", return_value=denial), patch.object(drill.time, "sleep"):
            for phase in ("baseline", "after"):
                (Path(tmp) / (phase + ".json")).write_text('{"colors":{"green":{"failure_percent":0}}}')
            drill.drill([], Path(tmp), "test")
            return (Path(tmp) / "timeline.log").read_text()

    def test_recovery(self):
        log = self.simulate([2, 2, 2, 1, 2, 2])
        for event in ("ALERT", "CLEAR", "experiment absent", "after traffic passed"):
            self.assertIn(event, log)

    def test_abort_still_deletes(self):
        with self.assertRaises(SystemExit):
            self.simulate([2, 2, 2, 0])
        self.assertIn(("delete", "podchaos"), self.commands)

    def test_missing_guard(self):
        with self.assertRaises(SystemExit):
            self.simulate([2, 2], guard=False)
        self.assertNotIn(("create", "-f"), self.commands)


if __name__ == "__main__":
    unittest.main()
