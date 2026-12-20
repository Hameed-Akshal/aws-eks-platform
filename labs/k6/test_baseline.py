"""Exercise real k6 against loopback only, including the negative paths."""
import contextlib
import io
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import run


class Limits(unittest.TestCase):
    def test_mesh_restrictions(self):
        with patch.dict(os.environ, {"CI": "true"}), contextlib.redirect_stderr(io.StringIO()):
            for flags in (["--mesh-lab"], ["--split"], ["--chaos-lab"], ["--chaos-lab", "--split"]):
                with self.assertRaises(SystemExit):
                    run.parse(flags)

    def test_split_rollback(self):
        args = run.parse(["--seconds", "3"])
        args.split = True
        with run.fixture({"/split": (200, b"<title>Green</title>")}) as url, tempfile.TemporaryDirectory() as tmp:
            result = run.report(args, *run.run(args, url, Path(tmp)))
        self.assertTrue(result["passed"])
        self.assertEqual(result["observed"], {"green": result["requests"], "red": 0, "yellow": 0})

    def test_bounds(self):
        for option, value in [("--rate", "0"), ("--rate", "31"), ("--seconds", "121"),
                              ("--p95-ms", "0"), ("--error-percent", "11"),
                              ("--environment", "prod"), ("--confirm-host", "dev.example.org")]:
            with self.subTest(option=option, value=value), contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit):
                    run.parse([option, value])

    def test_target_confirmation_and_ci(self):
        with patch.dict(os.environ, {"LAB_DEV_HOST": "dev.example.org"}, clear=True):
            self.assertEqual(run.target("dev", "dev.example.org"), "https://dev.example.org")
            for value in ("elsewhere.example.org", "", None):
                with self.assertRaises(ValueError):
                    run.target("dev", value)
            for bad in ("host/path", "bad.example.org:8443", "user@dev.example.org", "127.0.0.1"):
                os.environ["LAB_STAGE_HOST"] = bad
                with self.assertRaises(ValueError):
                    run.target("stage", bad)
            os.environ["CI"] = "true"
            with self.assertRaises(ValueError):
                run.target("dev", "dev.example.org")

    def test_missing_color_is_not_a_pass(self):
        data = {"metrics": {"dropped_iterations": {"values": {"count": 0}}},
                "state": {"testRunDurationMs": 0}}
        summary = run.report(run.parse([]), 0, data)
        self.assertFalse(summary["passed"])
        self.assertIsNone(summary["colors"]["green"]["p95_ms"])


class Loopback(unittest.TestCase):
    def baseline(self, pages=None, seconds=3):
        args = run.parse(["--rate", "6", "--seconds", str(seconds)])
        with tempfile.TemporaryDirectory() as tmp, run.fixture(pages) as origin:
            code, data = run.run(args, origin, Path(tmp))
        return run.report(args, code, data)

    def test_real_pages(self):
        result = self.baseline()
        self.assertTrue(result["passed"], result)
        self.assertLessEqual(result["requests"], 18)
        for row in result["colors"].values():
            self.assertGreater(row["requests"], 0)
            self.assertEqual(row["failure_percent"], 0)
            self.assertGreater(row["rps"], 0)
            self.assertLess(row["p95_ms"], result["p95_limit_ms"])

    def test_wrong_page_redirect_and_outage_abort(self):
        result = self.baseline({"/green/index.html": (200, b"<title>Red</title>"),
                                "/red/index.html": (302, b""),
                                "/yellow/index.html": (503, b"")}, seconds=15)
        self.assertFalse(result["passed"])
        self.assertNotEqual(result["k6_exit_code"], 0)
        self.assertLess(result["elapsed_ms"], 15000)
        self.assertGreater(result["colors"]["green"]["content_errors"], 0)
        for color in ("red", "yellow"):
            self.assertGreater(result["colors"][color]["http_errors"], 0)


if __name__ == "__main__":
    unittest.main()
