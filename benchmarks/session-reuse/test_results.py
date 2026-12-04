"""Regression checks for benchmark evidence collection."""

import json
import tempfile
import unittest
from pathlib import Path

from run import collect, cumulative, make_graph


class ResultsTests(unittest.TestCase):
    def test_failed_turn_with_answer_is_not_scored(self):
        with tempfile.TemporaryDirectory() as temporary:
            work = Path(temporary)
            log = work / "events.jsonl"
            events = [
                {"type": "worker.startup", "status": "passed"},
                {"type": "item.completed", "item": {
                    "type": "agent_message",
                    "text": json.dumps({"answer": ["alpha", "beta"]}),
                }},
                {"type": "turn.failed", "error": {"message": "model request failed"}},
            ]
            log.write_text("".join(json.dumps(event) + "\n" for event in events))
            row = collect(log, "discover", 1, work, code=0)
        self.assertEqual(row["status"], "failed")
        self.assertIsNone(row["solved"])
        self.assertIsNone(row["tokens"])

    def test_cumulative_usage_includes_cache_once_and_preserves_missing(self):
        self.assertEqual(cumulative({
            "input_tokens": 100, "cached_input_tokens": 90, "output_tokens": 10,
        }), 110)
        self.assertIsNone(cumulative(None))
        self.assertIsNone(cumulative({"input_tokens": 100}))

    def test_new_fixture_does_not_follow_existing_symlink(self):
        with tempfile.TemporaryDirectory() as temporary:
            host = Path(temporary)
            work = host / "work"
            work.mkdir()
            other_file = host / "private"
            other_file.write_text("host-only")
            unseen = work / "unseen.asd"
            unseen.symlink_to(other_file)
            make_graph(unseen, "unseen", ["a", "b"])
            self.assertFalse(unseen.is_symlink())
            self.assertIn(':depends-on ("unseen/a")', unseen.read_text())
            self.assertEqual(other_file.read_text(), "host-only")


if __name__ == "__main__":
    unittest.main()
