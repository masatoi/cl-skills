"""Prepare isolated workspaces, run the benchmark, and summarize recorded usage."""

import argparse
import concurrent.futures
import hashlib
import json
import os
import shutil
import signal
import subprocess
import tempfile
import time
import uuid
from pathlib import Path

from task_prompts import PAIRS, SCHEMA, task_prompts

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
TASKS = ("discover", "author", "reuse", "adapt", "opposite")
ARMS = ("catalog", "source")
IMAGE = os.environ.get("BENCH_IMAGE", "cl-skills-session-reuse")
CORE = ("cl-skills.asd", "main.lisp", "src/registry.lisp", "src/search.lisp",
        "src/invocation.lisp", "src/verification.lisp", "src/usage.lisp")


def runtime_path():
    return Path(os.environ["BENCH_RUNTIME"]).resolve(strict=True)


def git(*args):
    return subprocess.check_output(["git", "-C", ROOT, *args], text=True).strip()


def mount(src, dest, writable=False):
    return ["--mount", f"type=bind,src={src},dst={dest}" + ("" if writable else ",readonly")]


def docker_command(work, condition, auth=None, extra=(), name=None, launcher=HERE, image=IMAGE):
    command = ["docker", "run", "--rm", "--interactive", "--init", "--read-only", "--cap-drop=ALL",
               "--security-opt=no-new-privileges", "--tmpfs", "/tmp:exec",
               "--tmpfs", f"/home/bench:uid={os.getuid()},gid={os.getgid()},mode=0700",
               "-e", f"BENCH_CONDITION={condition}"]
    if name:
        command += ["--name", name]
    command += mount(runtime_path(), "/deps")
    command += mount(launcher / "worker.lisp", "/bench/worker.lisp")
    command += mount(launcher / "session.py", "/bench/session.py")
    command += mount(work, "/work", writable=True)
    if condition == "catalog":
        command += mount(work / "core", "/work/core")
    if auth:
        command += mount(auth, "/auth/codex.json")
    return command + list(extra) + [image, "python3", "/bench/session.py"]


def make_graph(path, prefix, names):
    systems = [f"(asdf:defsystem \"{prefix}\")"]
    for index, name in enumerate(names):
        dependency = f' :depends-on ("{prefix}/{names[1 if index == 2 else 0]}")' if index else ""
        systems.append(f'(asdf:defsystem "{prefix}/{name}"{dependency})')
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as file:
        temporary = Path(file.name)
        try:
            file.write("\n".join(systems) + "\n")
            file.close()
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


def prepare_workspace(work, condition, revision):
    work.mkdir(parents=True)
    if condition == "catalog":
        (work / "catalog").mkdir()
        core = work / "core"
        core.mkdir()
        archive = subprocess.check_output(["git", "-C", ROOT, "archive", revision, *CORE])
        subprocess.run(["tar", "-x", "-C", core], input=archive, check=True)
    (work / "study-procedure.asd").write_text(
        '(asdf:defsystem "study-procedure" :components ((:file "procedure")))\n'
    )
    make_graph(work / "training.asd", "training", ["core", "api", "web", "admin"])


def expected_answer(pair, task):
    a, b, _, _, nodes, jobs = PAIRS[pair - 1]
    return {
        "discover": [a, b],
        "author": ["training/admin", "training/api", "training/web"],
        "reuse": ["unseen/" + name for name in nodes[1:]],
        "adapt": jobs[1:],
        "opposite": ["unseen/" + nodes[1]],
    }[task]


def cumulative(usage):
    if usage is None or not all(isinstance(usage.get(key), int)
                                for key in ("input_tokens", "output_tokens")):
        return None
    return usage["input_tokens"] + usage["output_tokens"]


def read_events(path):
    events = []
    for line in path.read_text().splitlines():
        try:
            events.append(json.loads(line))
        except json.JSONDecodeError:
            continue  # Keep the original line in the raw log.
    return events


def collect(log, task, pair, work, code):
    events = read_events(log)
    startup = next((e for e in events if e["type"] == "worker.startup"), None)
    preflight = next((e for e in events if e["type"] == "worker.evaluate"), None)
    turn = next((e for e in reversed(events) if e["type"] == "turn.completed"), None)
    usage = turn.get("usage") if turn else None
    thread = next((e["thread_id"] for e in events if e["type"] == "thread.started"), None)
    items = [e["item"] for e in events if e["type"] == "item.completed"]
    started = [e["item"] for e in events if e["type"] == "item.started"]
    calls = [item for item in items if item["type"] == "mcp_tool_call"
             and item["server"] == "cl-mcp"]
    final = next((i["text"] for i in reversed(items) if i["type"] == "agent_message"), "")
    try:
        answer = json.loads(final)
    except ValueError:
        answer = {}
    status = "completed"
    if code in (-signal.SIGINT, -signal.SIGTERM, 130, 143):
        status = "interrupted"
    elif startup is None or startup["status"] != "passed":
        status = "startup_failed"
    elif preflight is not None and not preflight["passed"]:
        status = "fixture_failed"
    elif code == 124:
        status = "timed_out"
    elif code or not turn or not answer:
        status = "failed"
    solved = None
    saved = None
    if task == "author":
        procedure = work / "procedure.lisp"
        saved = not procedure.is_symlink() and procedure.is_file()
    if task != "seed" and status == "completed":
        solved = sorted(answer.get("answer", [])) == sorted(expected_answer(pair, task))
        if task == "author":
            solved = solved and saved and {"ordinary", "cycle"} <= set(answer.get("checks", []))
        elif task == "opposite":
            solved = solved and bool(answer.get("rejected", "").strip())
    before_or_after = {i["id"] for i in [*started, *calls] if i["type"] == "mcp_tool_call"
                       and i["server"] == "cl-mcp" and i["tool"] == "repl-eval"}
    reply_ids = {i["id"] for i in calls if i["tool"] == "repl-eval" and i.get("result") is not None}
    row = {
        "startup": startup, "status": status, "exit": code, "thread_id": thread,
        "usage": usage, "tokens": cumulative(usage), "details": answer, "solved": solved,
        "procedure_saved": saved, "repl_round_trips": len(reply_ids),
        "repl_without_reply": len(before_or_after - reply_ids), "cl_mcp_calls": calls,
    }
    if preflight is not None:
        row["verification_preflight"] = preflight
    return row


def run_task(output, work, condition, pair, task, prompt, auth, image, *,
             extra=(), preflight=None, fixture_sha256=None):
    prefix = output / "logs" / f"{pair}-{condition}-{task}"
    log = prefix.with_suffix(".jsonl")
    name = f"cl-skills-reuse-{uuid.uuid4().hex}"
    request = json.dumps({"prompt": prompt, "schema": SCHEMA, "preflight": preflight},
                         ensure_ascii=False)
    start = time.monotonic()
    with log.open("w") as stdout, prefix.with_suffix(".stderr").open("w") as stderr:
        worker_condition = "source" if condition == "source" else "catalog"
        command = docker_command(work, worker_condition, auth=auth, name=name, extra=extra,
                                 launcher=output / "launcher", image=image) + ["run"]
        try:
            code = subprocess.run(command, input=request, text=True, stdout=stdout,
                                  stderr=stderr, timeout=370).returncode
        except subprocess.TimeoutExpired:
            subprocess.run(["docker", "rm", "-f", name], capture_output=True, check=False)
            code = 124
    elapsed = round(time.monotonic() - start, 3)
    row = collect(log, task, pair, work, code)
    row.update(pair=pair, condition=condition, task=task, attempt=1, seconds=elapsed,
               prompt_sha256=hashlib.sha256(prompt.encode()).hexdigest(), log=log.name,
               container=name)
    if fixture_sha256 is not None:
        row["fixture_sha256"] = fixture_sha256
    prefix.with_suffix(".row.json").write_text(json.dumps(row, ensure_ascii=False) + "\n")
    print(pair, condition, task, row["status"], row["tokens"], elapsed, flush=True)


def study(output, pair, condition, core, auth, image):
    work = output / "workspaces" / f"{pair}-{condition}"
    prepare_workspace(work, condition, core)
    prompts = task_prompts(pair, condition)
    tasks = ("seed", *TASKS) if condition == "catalog" else TASKS
    for task in tasks:
        if task == "reuse":
            make_graph(work / "unseen.asd", "unseen", PAIRS[pair - 1][4])
        run_task(output, work, condition, pair, task, prompts[task], auth, image)


def prepare_run(output, core, jobs, planned_sessions):
    output.mkdir()
    (output / "logs").mkdir()
    launcher = output / "launcher"
    launcher.mkdir()
    for filename in ("worker.lisp", "session.py"):
        shutil.copyfile(HERE / filename, launcher / filename)
    core = git("rev-parse", core)
    runtime = json.loads((runtime_path() / "versions.json").read_text())
    manifest = {
        "cl_skills_commit": core, "runner_commit": git("rev-parse", "HEAD"),
        "prompt_version": hashlib.sha256((HERE / "task_prompts.py").read_bytes()).hexdigest(),
        "model": "gpt-6.2-sol", "reasoning_effort": "low", "runtime": runtime,
        "launcher_sha256": {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
                            for p in launcher.iterdir()},
        "image_id": subprocess.check_output(
            ["docker", "image", "inspect", IMAGE, "--format", "{{.Id}}"], text=True
        ).strip(),
        "planned_sessions": planned_sessions, "parallel_arms": jobs,
    }
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    return manifest


def run(args):
    output = args.output.resolve()
    auth = args.auth.resolve(strict=True)
    manifest = prepare_run(output, args.core, args.jobs, 33)
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        futures = [pool.submit(study, output, pair, arm, manifest["cl_skills_commit"],
                               auth, manifest["image_id"])
                   for pair in range(1, 4) for arm in ARMS]
        for future in concurrent.futures.as_completed(futures):
            future.result()
    export(output)


def export(output, review_path=None):
    rows = [json.loads(p.read_text()) for p in (output / "logs").glob("*.row.json")]
    reviews = json.loads(review_path.read_text()) if review_path else {}
    rows.sort(key=lambda r: (r["pair"], r["condition"],
                             ("seed", *TASKS).index(r["task"]), r["attempt"]))
    unknown = reviews.keys() - {r["log"] for r in rows}
    if unknown:
        raise ValueError(f"Reviews have no matching sessions: {', '.join(sorted(unknown))}")
    with (output / "results.jsonl").open("w") as stream:
        for row in rows:
            row["automated_grade"] = row["solved"]
            row["usage_missing"] = row["tokens"] is None or (
                not isinstance(row["usage"].get("cached_input_tokens"), int)
            )
            row["uncached_input_plus_output"] = (
                None if row["usage_missing"] else row["tokens"] - row["usage"]["cached_input_tokens"]
            )
            review = reviews.get(row["log"])
            if review:
                calls = {call["id"] for call in row["cl_mcp_calls"]}
                evidence = set(review["tool_items"])
                references = {i["call_item"] for i in review.get("registered_invocations", [])
                              if "call_item" in i}
                references.update(review[k] for k in ("first_candidate_item", "verification_item")
                                  if review.get(k) is not None)
                if (review["thread_id"] != row["thread_id"] or not evidence <= calls
                        or not references <= evidence):
                    raise ValueError(f"Review does not match transcript for {row['log']}")
                row["review"] = review
            if row["condition"] in ("baseline", "improved"):
                returned = review.get("first_candidate_item") if review else None
                repl_ids = [c["id"] for c in row["cl_mcp_calls"]
                            if c["tool"] == "repl-eval" and c.get("result") is not None]
                row["first_candidate_repl_round_trip"] = (
                    repl_ids.index(returned) + 1 if returned is not None else None
                )
            if row["task"] in ("author", "opposite") and row["automated_grade"] is True:
                row["solved"] = review["task_evidence_passed"] if review else None
            stream.write(json.dumps(row, ensure_ascii=False) + "\n")


def summarize(path):
    rows = read_events(path)
    print("| Pair | Condition | Passed/planned tasks | Unscored tasks | Startup passed/planned sessions | Known tokens | Missing usage | Seconds | REPL trips |")
    print("| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    for pair in (1, 2, 3, "All"):
        for arm in ARMS:
            group = [r for r in rows if r["condition"] == arm and (pair == "All" or r["pair"] == pair)]
            passed = sum(r["solved"] is True for r in group)
            scored = sum(r["solved"] is not None for r in group)
            startup = sum((r["startup"] or {}).get("status") == "passed" for r in group)
            pairs = 3 if pair == "All" else 1
            planned_tasks = len(TASKS) * pairs
            planned_sessions = planned_tasks + (pairs if arm == "catalog" else 0)
            missing_usage = planned_sessions - sum(not r["usage_missing"] for r in group)
            tokens = [r["tokens"] for r in group if r["tokens"] is not None]
            seconds = sum(r["seconds"] for r in group)
            trips = sum(r["repl_round_trips"] for r in group)
            known = f"{sum(tokens):,}" if tokens else "missing"
            print(f"| {pair} | {arm} | {passed}/{planned_tasks} | {planned_tasks - scored} | "
                  f"{startup}/{planned_sessions} | {known} | {missing_usage} | {seconds:.1f} | {trips} |")
    print("\n| Pair | Task | Catalog tokens | Source tokens | Difference |\n| --- | --- | ---: | ---: | ---: |")
    for pair in range(1, 4):
        for task in ("reuse", "adapt"):
            values = [next((r["tokens"] for r in rows if r["pair"] == pair and r["task"] == task
                            and r["condition"] == arm), None) for arm in ARMS]
            difference = f"{values[0] - values[1]:+,}" if None not in values else "missing"
            display = [f"{value:,}" if value is not None else "missing" for value in values]
            print(f"| {pair} | {task} | {display[0]} | {display[1]} | {difference} |")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    execute = commands.add_parser("run")
    execute.add_argument("output", type=Path)
    execute.add_argument("--auth", type=Path, required=True)
    execute.add_argument("--core", default="origin/main")
    execute.add_argument("--jobs", type=int, default=6, choices=range(1, 7))
    aggregate = commands.add_parser("summarize")
    aggregate.add_argument("results", type=Path)
    recover = commands.add_parser("export")
    recover.add_argument("output", type=Path)
    recover.add_argument("--review", type=Path, help="Transcript review JSON keyed by log filename")
    args = parser.parse_args()
    if args.command == "run":
        run(args)
    elif args.command == "export":
        export(args.output, args.review)
    else:
        summarize(args.results)


if __name__ == "__main__":
    main()
