"""Prepare isolated workspaces, run the benchmark, and summarize recorded usage."""

import argparse
import concurrent.futures
import hashlib
import json
import os
import subprocess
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


def docker_command(work, condition, auth=None, extra=(), name=None):
    command = ["docker", "run", "--rm", "--interactive", "--init", "--read-only", "--cap-drop=ALL",
               "--security-opt=no-new-privileges", "--tmpfs", "/tmp:exec",
               "--tmpfs", f"/home/bench:uid={os.getuid()},gid={os.getgid()},mode=0700",
               "-e", f"BENCH_CONDITION={condition}"]
    if name:
        command += ["--name", name]
    command += mount(runtime_path(), "/deps")
    command += mount(HERE / "worker.lisp", "/bench/worker.lisp")
    command += mount(HERE / "session.py", "/bench/session.py")
    command += mount(work, "/work", writable=True)
    if auth:
        command += mount(auth, "/auth/codex.json")
    return command + list(extra) + [IMAGE, "python3", "/bench/session.py"]


def make_graph(path, prefix, names):
    systems = [f"(asdf:defsystem \"{prefix}\")"]
    for index, name in enumerate(names):
        dependency = f' :depends-on ("{prefix}/{names[1 if index == 2 else 0]}")' if index else ""
        systems.append(f'(asdf:defsystem "{prefix}/{name}"{dependency})')
    path.write_text("\n".join(systems) + "\n")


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
    usage = next((e.get("usage") for e in reversed(events) if e["type"] == "turn.completed"), None)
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
    if startup is None or startup["status"] != "passed":
        status = "startup_failed"
    elif code == 124:
        status = "timed_out"
    elif code or not answer:
        status = "failed"
    solved = None
    saved = None
    if task == "author":
        saved = (work / "procedure.lisp").is_file()
    if task != "seed" and status == "completed":
        solved = sorted(answer.get("answer", [])) == sorted(expected_answer(pair, task))
        if task == "author":
            solved = solved and saved and {"ordinary", "cycle"} <= set(answer.get("checks", []))
        elif task == "opposite":
            solved = solved and bool(answer.get("rejected", "").strip())
    before_or_after = {i["id"] for i in [*started, *calls] if i["type"] == "mcp_tool_call"
                       and i["server"] == "cl-mcp" and i["tool"] == "repl-eval"}
    reply_ids = {i["id"] for i in calls if i["tool"] == "repl-eval"}
    return {
        "startup": startup, "status": status, "exit": code, "thread_id": thread,
        "usage": usage, "tokens": cumulative(usage), "details": answer, "solved": solved,
        "procedure_saved": saved, "repl_round_trips": len(reply_ids),
        "repl_without_reply": len(before_or_after - reply_ids), "cl_mcp_calls": calls,
    }


def run_task(output, work, condition, pair, task, prompt, auth):
    prefix = output / "logs" / f"{pair}-{condition}-{task}"
    log = prefix.with_suffix(".jsonl")
    name = f"cl-skills-reuse-{uuid.uuid4().hex}"
    request = json.dumps({"prompt": prompt, "schema": SCHEMA}, ensure_ascii=False)
    start = time.monotonic()
    with log.open("w") as stdout, prefix.with_suffix(".stderr").open("w") as stderr:
        command = docker_command(work, condition, auth=auth, name=name) + ["run"]
        try:
            code = subprocess.run(command, input=request, text=True, stdout=stdout,
                                  stderr=stderr, timeout=370).returncode
        except subprocess.TimeoutExpired:
            subprocess.run(["docker", "rm", "-f", name], capture_output=True, check=False)
            code = 124
    elapsed = round(time.monotonic() - start, 3)
    row = collect(log, task, pair, work, code)
    row.update(pair=pair, condition=condition, task=task, attempt=1, seconds=elapsed,
               prompt_sha256=hashlib.sha256(prompt.encode()).hexdigest(), log=log.name)
    prefix.with_suffix(".row.json").write_text(json.dumps(row, ensure_ascii=False) + "\n")
    print(pair, condition, task, row["status"], row["tokens"], elapsed, flush=True)


def study(output, pair, condition, core, auth):
    work = output / "workspaces" / f"{pair}-{condition}"
    prepare_workspace(work, condition, core)
    prompts = task_prompts(pair, condition)
    tasks = ("seed", *TASKS) if condition == "catalog" else TASKS
    for task in tasks:
        if task == "reuse":
            make_graph(work / "unseen.asd", "unseen", PAIRS[pair - 1][4])
        run_task(output, work, condition, pair, task, prompts[task], auth)


def run(args):
    output = args.output.resolve()
    output.mkdir()
    (output / "logs").mkdir()
    auth = args.auth.resolve(strict=True)
    core = git("rev-parse", args.core)
    runtime = json.loads((runtime_path() / "versions.json").read_text())
    manifest = {
        "cl_skills_commit": core, "runner_commit": git("rev-parse", "HEAD"),
        "prompt_version": hashlib.sha256((HERE / "task_prompts.py").read_bytes()).hexdigest(),
        "model": "gpt-6.2-sol", "reasoning_effort": "low", "runtime": runtime,
        "image_id": subprocess.check_output(
            ["docker", "image", "inspect", IMAGE, "--format", "{{.Id}}"], text=True
        ).strip(),
        "planned_sessions": 33, "parallel_arms": args.jobs,
    }
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        futures = [pool.submit(study, output, pair, arm, core, auth)
                   for pair in range(1, 4) for arm in ARMS]
        for future in concurrent.futures.as_completed(futures):
            future.result()
    export(output)


def export(output):
    rows = [json.loads(p.read_text()) for p in (output / "logs").glob("*.row.json")]
    rows.sort(key=lambda r: (r["pair"], ARMS.index(r["condition"]),
                             ("seed", *TASKS).index(r["task"]), r["attempt"]))
    with (output / "results.jsonl").open("w") as stream:
        for row in rows:
            stream.write(json.dumps(row, ensure_ascii=False) + "\n")


def summarize(path):
    rows = read_events(path)
    print("| Pair | Condition | Passed/scored | Startup passed/planned | Known tokens | Missing usage | Seconds | REPL trips |")
    print("| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |")
    for pair in (1, 2, 3, "All"):
        for arm in ARMS:
            group = [r for r in rows if r["condition"] == arm and (pair == "All" or r["pair"] == pair)]
            passed = sum(r["solved"] is True for r in group)
            scored = sum(r["solved"] is not None for r in group)
            startup = sum((r["startup"] or {}).get("status") == "passed" for r in group)
            planned = (6 if arm == "catalog" else 5) * (3 if pair == "All" else 1)
            tokens = [r["tokens"] for r in group if r["tokens"] is not None]
            seconds = sum(r["seconds"] for r in group)
            trips = sum(r["repl_round_trips"] for r in group)
            known = f"{sum(tokens):,}" if tokens else "missing"
            print(f"| {pair} | {arm} | {passed}/{scored} | {startup}/{planned} | {known} | "
                  f"{planned - len(tokens)} | {seconds:.1f} | {trips} |")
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
    args = parser.parse_args()
    if args.command == "run":
        run(args)
    elif args.command == "export":
        export(args.output)
    else:
        summarize(args.results)


if __name__ == "__main__":
    main()
