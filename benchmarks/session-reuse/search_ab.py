"""Compare two catalog search prompts on identical verified fixtures."""

import argparse
import concurrent.futures
import hashlib
import json
import shutil
import statistics
import subprocess
import uuid
from pathlib import Path

from run import (HERE, docker_command, export, make_graph, mount, prepare_run,
                 prepare_workspace, read_events, run_task)
from task_prompts import PAIRS, STUDY_ENVIRONMENT, search_prompt, verification_example

FIXTURES = HERE / "search-ab-fixtures.json"
ARMS = ("baseline", "improved")
TASKS = ("reuse", "adapt", "opposite")
CORE = "c6af62d8aa17782bdb2939b6bbef5ebbb16fbd6b"
FIXTURE_ORIGIN = "47e78a4281971404d8e060e4755f587dff00ccac"


def verification_probe(fixture):
    skill_id = json.dumps(fixture["id"])
    revision = json.dumps(fixture["revision"])
    return {
        "code": f'(format nil "~(~s~)" (cl-skills:verification-status '
                f'#p"/work/catalog/" {skill_id} {revision} "{STUDY_ENVIRONMENT}"))',
        "expected": '":verified"',
    }


def prepare_fixture(work, fixture, core, image, launcher=HERE):
    prepare_workspace(work, "catalog", core)
    (work / "procedure.lisp").write_text(fixture["procedure"], encoding="utf-8")
    for filename, content in fixture["catalog"].items():
        (work / "catalog" / filename).write_text(content, encoding="utf-8")
    # Check the old report, execute both examples, and evaluate the exact
    # record-and-assert example interpolated into the author prompt.
    request = {
        "code": f'''(asdf:load-system "study-procedure")
(let* ((directory #p"/work/catalog/")
       (id {json.dumps(fixture["id"])})
       (revision {json.dumps(fixture["revision"])})
       (skill (cl-skills:find-skill directory id revision))
       (function (cl-skills:resolve-skill-function skill))
       (before (cl-skills:verification-status directory id revision "{STUDY_ENVIRONMENT}"))
       (*read-eval* nil)
       (checks (loop for example in (cl-skills:skill-examples skill)
                     for actual = (apply function (read-from-string (getf example :input)))
                     do (assert (equal actual (read-from-string (getf example :output))))
                     collect (getf example :name))))
  (assert (equal checks '("ordinary" "cycle")))
  (assert (eq before :incomplete))
  (format t "before ~(~s~)~%" before)
  {verification_example()}
  (format t "after ~(~s~) ~s~%"
          (cl-skills:verification-status directory id revision "{STUDY_ENVIRONMENT}") checks)
  "verification fixture ready")''',
        "expected": '"verification fixture ready"',
    }
    name = f"cl-skills-fixture-{uuid.uuid4().hex}"
    command = docker_command(work, "catalog", name=name, image=image, launcher=launcher)
    try:
        result = subprocess.run(command + ["evaluate"], input=json.dumps(request),
                                capture_output=True, text=True, timeout=150)
    except subprocess.TimeoutExpired:
        subprocess.run(["docker", "rm", "-f", name], capture_output=True, check=False)
        raise
    if result.returncode:
        raise RuntimeError(f"Fixture {fixture['id']} failed:\n{result.stdout}\n{result.stderr}")
    startup, evaluation = (json.loads(line) for line in result.stdout.splitlines())
    lines = evaluation["result"].splitlines()
    return {
        "startup": startup, "evaluation": evaluation,
        "before": next(line for line in lines if line.startswith("before ")),
        "after": next(line for line in lines if line.startswith("after ")),
    }


def stage_task(source, work, pair):
    shutil.copytree(source, work)
    make_graph(work / "unseen.asd", "unseen", PAIRS[pair - 1][4])
    return mount(work / "catalog", "/work/catalog") + mount(work / "procedure.lisp", "/work/procedure.lisp")


def fixture_digest(work):
    files = sorted(p for p in work.rglob("*") if p.is_file())
    checksums = {p.relative_to(work).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
                 for p in files}
    return hashlib.sha256(json.dumps(checksums, sort_keys=True).encode()).hexdigest()


def run_arm(output, pair, arm, fixture, source, auth, image):
    for task in TASKS:
        work = output / "workspaces" / f"{pair}-{arm}-{task}"
        readonly = stage_task(source, work, pair)
        run_task(output, work, arm, pair, task, search_prompt(pair, task, arm), auth, image,
                 extra=readonly, preflight=verification_probe(fixture),
                 fixture_sha256=fixture_digest(work))


def run(args):
    output = args.output.resolve()
    auth = args.auth.resolve(strict=True)
    manifest = prepare_run(output, CORE, args.jobs, 18)
    image = manifest["image_id"]
    fixtures = json.loads(FIXTURES.read_text())
    sources = {pair: output / "fixtures" / str(pair) for pair in range(1, 4)}
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        preparations = {
            pair: pool.submit(prepare_fixture, sources[pair], fixtures[str(pair)],
                              CORE, image, output / "launcher")
            for pair in sources
        }
        manifest.update(
            fixture_origin_commit=FIXTURE_ORIGIN,
            fixture_input_sha256=hashlib.sha256(FIXTURES.read_bytes()).hexdigest(),
            prepared_fixtures={pair: {**future.result(), "sha256": fixture_digest(sources[pair])}
                               for pair, future in preparations.items()},
        )
        (output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
        print("Prepared 3 shared :verified fixtures; starting 18 fresh sessions", flush=True)
        futures = [
            pool.submit(run_arm, output, pair, arm, fixtures[str(pair)], sources[pair], auth, image)
            for pair in sources for arm in ARMS
        ]
        for future in concurrent.futures.as_completed(futures):
            future.result()
    export(output)


def summarize(path):
    rows = read_events(path)
    print("| Arm | Candidate observed (reuse/adapt) | First candidate median REPL trips | Passed | "
          "Confirmed reuse/adaptation | Correct rejections | REPL trips | Cumulative tokens | "
          "Cached input | Uncached input + output |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    missing_usage = {}
    for arm in ARMS:
        group = [r for r in rows if r["condition"] == arm]
        usage_tasks = [r for r in group if r["task"] in ("reuse", "adapt")]
        ordinal = [r["first_candidate_repl_round_trip"] for r in usage_tasks
                   if r.get("first_candidate_repl_round_trip") is not None]
        passed = sum(r["solved"] is True for r in group)
        calls = sum(bool(r.get("review", {}).get("registered_invocations")) for r in usage_tasks)
        rejections = sum(r["task"] == "opposite" and r["solved"] is True for r in group)
        trips = sum(r["repl_round_trips"] for r in group)
        tokens = sum(r["tokens"] or 0 for r in group)
        cached = sum((r["usage"] or {}).get("cached_input_tokens") or 0 for r in group)
        uncached = sum(r.get("uncached_input_plus_output") or 0 for r in group)
        median = statistics.median(ordinal) if ordinal else "missing"
        print(f"| {arm} | {len(ordinal)}/6 | {median} | {passed}/9 | {calls}/6 | {rejections}/3 | "
              f"{trips} | {tokens:,} | {cached:,} | {uncached:,} |")
        missing_usage[arm] = 9 - sum(not r["usage_missing"] for r in group)
    for arm, missing in missing_usage.items():
        if missing:
            print(f"\nUsage missing in {missing}/9 {arm} sessions. Totals are partial.")
    print("\n| Pair | Task | First candidate (baseline / improved) | Total REPL trips "
          "(baseline / improved) | Cumulative tokens (baseline / improved) |")
    print("| --- | --- | --- | --- | --- |")
    by_task = {(r["pair"], r["condition"], r["task"]): r for r in rows}
    for pair in range(1, 4):
        for task in TASKS:
            matched = [by_task.get((pair, arm, task), {}) for arm in ARMS]
            values = []
            for key in ("first_candidate_repl_round_trip", "repl_round_trips", "tokens"):
                values.append(" / ".join(f"{r[key]:,}" if r.get(key) is not None else "missing"
                                         for r in matched))
            print(f"| {pair} | {task} | {' | '.join(values)} |")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    execute = commands.add_parser("run")
    execute.add_argument("output", type=Path)
    execute.add_argument("--auth", type=Path, required=True)
    execute.add_argument("--jobs", type=int, default=6, choices=range(1, 7))
    aggregate = commands.add_parser("summarize")
    aggregate.add_argument("results", type=Path)
    args = parser.parse_args()
    if args.command == "run":
        run(args)
    else:
        summarize(args.results)
