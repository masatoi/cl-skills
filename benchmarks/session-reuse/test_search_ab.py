"""Tests for the shared verification example and the search A/B setup."""

import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from run import IMAGE, docker_command, export, mount, prepare_workspace, read_events
from search_ab import FIXTURES, prepare_fixture, stage_task, verification_probe
from task_prompts import (SEARCH_FALLBACK, STUDY_ENVIRONMENT, search_prompt, task_prompts,
                          verification_example, verification_lookup_example)


class SearchABTests(unittest.TestCase):
    def test_search_is_the_only_prompt_difference(self):
        for pair in range(1, 4):
            for task in ("reuse", "adapt", "opposite"):
                with self.subTest(pair=pair, task=task):
                    baseline = search_prompt(pair, task, "baseline")
                    improved = search_prompt(pair, task, "improved")
                    self.assertNotIn(SEARCH_FALLBACK, baseline)
                    self.assertEqual(improved.replace(SEARCH_FALLBACK, ""), baseline)
                    self.assertIn(verification_lookup_example(), baseline)
        self.assertIn(verification_example(), task_prompts(1, "catalog")["author"])

    def test_author_example_persists_verified_status_in_a_fresh_worker(self):
        with tempfile.TemporaryDirectory() as temporary:
            work = Path(temporary)
            fixture = json.loads(FIXTURES.read_text())["3"]
            source = work / "seed"
            evidence = prepare_fixture(source, fixture, "HEAD", IMAGE)
            self.assertIn(":incomplete", evidence["before"])
            self.assertIn(":verified", evidence["after"])
            self.assertIn('"ordinary" "cycle"', evidence["after"])
            first = work / "baseline"
            second = work / "improved"
            mounts = stage_task(source, first, 3)
            stage_task(source, second, 3)
            self.assertEqual(
                {p.relative_to(first): p.read_bytes() for p in first.rglob("*") if p.is_file()},
                {p.relative_to(second): p.read_bytes() for p in second.rglob("*") if p.is_file()},
            )
            result = subprocess.run(
                docker_command(first, "catalog", extra=mounts) + ["evaluate"],
                input=json.dumps(verification_probe(fixture)), capture_output=True, text=True,
                timeout=150, check=True,
            )
            startup, observation = (json.loads(line) for line in result.stdout.splitlines())
            self.assertEqual(startup["status"], "passed")
            self.assertTrue(observation["passed"])
            self.assertIn(":verified", observation["result"])

    def test_distinct_revisions_are_recorded_and_looked_up_in_fresh_workers(self):
        with tempfile.TemporaryDirectory() as temporary:
            work = Path(temporary) / "work"
            prepare_workspace(work, "catalog", "HEAD")
            example = verification_example()
            code = f'''(let* ((directory #p"/work/catalog/") (id "different-revisions")
       (revision "catalog-v2")
       (checks '((:kind :example :name "ordinary") (:kind :example :name "cycle"))))
  (cl-skills:register-skill
   directory (cl-skills:make-skill
              :id id :revision revision :implementation-revision "implementation-v3"
              :purpose "Return a copy of a list." :keywords '("copy")
              :inputs '("list") :output "list" :boundary-behavior "Preserves NIL."
              :side-effects "None." :origin "test" :checks checks
              :system "asdf" :package "COMMON-LISP" :symbol "COPY-LIST"))
  (assert (equal (copy-list '(1 2)) '(1 2)))
  (assert (equal (copy-list '((1 2) (2 1))) '((1 2) (2 1))))
  {example}
  "verified")'''
            result = subprocess.run(
                docker_command(work, "catalog") + ["evaluate"],
                input=json.dumps({"code": code, "expected": '"verified"'}),
                capture_output=True, text=True, timeout=150,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            lookup = f'''(let* ((catalog #p"/work/catalog/")
       (environment-id "{STUDY_ENVIRONMENT}")
       (skill (first (cl-skills:search-skills catalog '("copy")))))
  (assert (equal (list (cl-skills:skill-revision skill)
                       (cl-skills:skill-implementation-revision skill))
                 '("catalog-v2" "implementation-v3")))
  (format nil "~(~s~)"
          (list {verification_lookup_example()}
                (cl-skills:verification-status catalog (cl-skills:skill-id skill)
                                               (cl-skills:skill-implementation-revision skill)
                                               environment-id))))'''
            catalog_mount = mount(work / "catalog", "/work/catalog")
            fresh = subprocess.run(
                docker_command(work, "catalog", extra=catalog_mount) + ["evaluate"],
                input=json.dumps({"code": lookup, "expected": '"(:verified :unverified)"'}),
                capture_output=True, text=True, timeout=150,
            )
            self.assertEqual(fresh.returncode, 0, fresh.stdout + fresh.stderr)

    def test_first_candidate_counts_repl_replies_and_preserves_missing(self):
        with tempfile.TemporaryDirectory() as temporary:
            work = Path(temporary)
            logs = work / "logs"
            logs.mkdir()
            row = {"pair": 1, "condition": "baseline", "task": "reuse", "attempt": 1,
                   "log": "1-baseline-reuse.jsonl", "thread_id": "example",
                   "solved": True, "tokens": 110,
                   "usage": {"input_tokens": 100, "cached_input_tokens": 90, "output_tokens": 10},
                   "cl_mcp_calls": [{"id": "root", "tool": "fs-set-project-root"},
                                    {"id": "no-reply", "tool": "repl-eval", "result": None},
                                    {"id": "empty", "tool": "repl-eval", "result": {}},
                                    {"id": "load", "tool": "load-system"},
                                    {"id": "hit", "tool": "repl-eval", "result": {}}]}
            (logs / "1-baseline-reuse.row.json").write_text(json.dumps(row))
            export(work)
            self.assertIsNone(read_events(work / "results.jsonl")[0]["first_candidate_repl_round_trip"])
            review = work / "review.json"
            review.write_text(json.dumps({row["log"]: {
                "thread_id": "example", "tool_items": ["hit"], "first_candidate_item": "hit",
            }}))
            export(work, review)
            result = read_events(work / "results.jsonl")[0]
            self.assertEqual(result["first_candidate_repl_round_trip"], 2)
            self.assertEqual(result["uncached_input_plus_output"], 20)


if __name__ == "__main__":
    unittest.main()
