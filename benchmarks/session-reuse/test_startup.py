"""Integration tests for the same cl-mcp process used in measured sessions."""

import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from run import docker_command, prepare_workspace


class StartupTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.work = Path(temporary.name) / "work"
        prepare_workspace(self.work, "catalog", "HEAD")
        self.shadow = Path(temporary.name) / "shadow"
        self.shadow.mkdir()
        (self.shadow / "cl-skills.asd").write_text('(asdf:defsystem "cl-skills")\n')

    def probe(self, condition, expected=None):
        extra = ["--mount", f"type=bind,src={self.shadow},dst=/shadow,readonly",
                 "-e", "CL_SOURCE_REGISTRY=/shadow//"]
        if expected:
            extra += ["-e", f"BENCH_EXPECTED_ASD={expected}"]
        result = subprocess.run(
            docker_command(self.work, condition, extra=extra) + ["probe"],
            text=True, capture_output=True, timeout=120,
        )
        events = [json.loads(line) for line in result.stdout.splitlines()]
        self.assertTrue(events, result.stderr)
        return result.returncode, events

    def test_experiment_checkout_wins_and_repl_uses_verified_process(self):
        code, (startup, probe) = self.probe("catalog")
        self.assertEqual(code, 0)
        self.assertEqual(startup["actual_asd"], "/work/core/cl-skills.asd")
        self.assertEqual(startup["actual_asd"], startup["expected_asd"])
        self.assertEqual({entry["status"] for entry in startup["api"].values()}, {"external"})
        self.assertTrue(all(entry["fboundp"] for entry in startup["api"].values()))
        self.assertTrue(probe["result"].startswith(f"({startup['pid']} "), probe)
        self.assertIn(startup["actual_asd"], probe["result"])
        self.assertIn("/deps/quicklisp/", probe["result"])

    def test_wrong_source_stops_before_tools_or_task(self):
        code, (startup,) = self.probe("catalog", "/shadow/cl-skills.asd")
        self.assertNotEqual(code, 0)
        self.assertEqual(startup["status"], "failed")
        self.assertEqual(startup["expected_asd"], "/shadow/cl-skills.asd")
        self.assertEqual(startup["actual_asd"], "/work/core/cl-skills.asd")

    def test_missing_export_stops_before_tools_or_task(self):
        (self.work / "core" / "cl-skills.asd").write_text(
            '(asdf:defsystem "cl-skills")\n(defpackage #:cl-skills (:use #:cl))\n'
        )
        code, (startup,) = self.probe("catalog")
        self.assertNotEqual(code, 0)
        self.assertEqual(startup["status"], "failed")
        self.assertEqual(startup["actual_asd"], startup["expected_asd"])
        self.assertEqual(len(startup["api"]), 3)
        self.assertTrue(all(not entry["fboundp"] for entry in startup["api"].values()))

    def test_control_can_save_and_reload_code_without_loading_catalog(self):
        prepare_workspace(self.work.parent / "control", "source", "HEAD")
        self.work = self.work.parent / "control"
        code, (startup, probe) = self.probe("source")
        self.assertEqual(code, 0)
        self.assertIsNone(startup["actual_asd"])
        self.assertIsNone(startup["api"])
        self.assertTrue(probe["result"].startswith(f"({startup['pid']} "), probe)
        self.assertTrue(probe["saved_and_reloaded"])


if __name__ == "__main__":
    unittest.main()
