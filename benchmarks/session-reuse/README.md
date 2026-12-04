# Cross-Session Reuse Benchmark

The benchmark compares catalog reuse with ordinary source saving and
reloading on three pairs of five tasks. The catalog condition adds one
Alexandria registration session per pair. Both conditions use fresh
Codex sessions and can use cl-mcp, cl-spec, and existing libraries.
See [tasks and inputs](tasks.md) and the [search prompt A/B study](search-ab.md).

## Startup-verified rerun

All 33 sessions ran with GPT-6.2-Sol at low effort. The catalog worker
resolved `/work/core/cl-skills.asd` and exposed all three required functions
in 18/18 sessions. Startup passed in 15/15 source sessions. There were no
interrupted, failed, timed-out, or retried sessions and no missing usage.
This includes the three registration sessions, which are timed and counted
for tokens but excluded from the task pass rate.

| Pair | Tasks passed (catalog / source) | Cumulative tokens (catalog / source) | Elapsed seconds (catalog / source) | REPL round trips (catalog / source) |
| --- | --- | --- | --- | --- |
| 1 | 5/5 / 5/5 | 795,017 / 403,616 | 286.8 / 199.1 | 16 / 7 |
| 2 | 5/5 / 4/5 | 722,110 / 421,899 | 289.9 / 195.6 | 16 / 7 |
| 3 | 5/5 / 4/5 | 868,334 / 408,029 | 311.6 / 238.8 | 20 / 6 |
| Total | 15/15 / 13/15 | 2,385,461 / 1,233,544 | 888.3 / 633.4 | 52 / 20 |

The catalog used 1,151,917 more tokens (+93.4%), including 429,200 for
initial registration. It used 2,368,307 input tokens, of which 1,957,504
were cached, and 17,154 output tokens. The source condition used 1,225,180
input tokens, of which 856,832 were cached, and 8,364 output tokens.
Summed worker startup took 325.0 seconds for catalog sessions and 275.5
seconds for source sessions. Across both conditions the log records 136
completed cl-mcp calls, including 72 `repl-eval` calls.

| Pair | Task | Catalog tokens | Source tokens | Catalog minus source | REPL round trips (catalog / source) |
| --- | --- | ---: | ---: | ---: | --- |
| 1 | Unseen ASDF | 155,097 | 72,340 | +82,757 | 4 / 1 |
| 1 | Job adaptation | 131,802 | 71,880 | +59,922 | 2 / 1 |
| 2 | Unseen ASDF | 153,351 | 72,306 | +81,045 | 5 / 1 |
| 2 | Job adaptation | 112,998 | 71,920 | +41,078 | 3 / 1 |
| 3 | Unseen ASDF | 115,479 | 72,128 | +43,351 | 2 / 1 |
| 3 | Job adaptation | 236,405 | 53,556 | +182,849 | 8 / 1 |

All six catalog reuse and adaptation sessions resolved the registered
`STUDY-PROCEDURE:AFFECTED-SYSTEMS` and called it on the task input. The
logged returns match the expected sets in all six. All six author sessions
saved and loaded a public procedure and ran it on the original and cyclic
graphs. The source arms used freshly written REPL expressions in the six
reuse and adaptation tasks. In pairs 2 and 3 the source reuse answers
included the changed system itself. All six applicability sessions
answered with the direct prerequisite and rejected the impact procedure
because it follows dependents and includes transitive impact.

### What the extra round trips did

- In pair 2's catalog reuse session, `item_2` searched for the candidate,
  `item_3` inspected its registration, and `item_4` retrieved its
  examples and preconditions. After loading the procedure, `item_6`
  inspected the new ASDF definitions and `item_7` reran the ordinary
  and cyclic examples before calling the resolved function on the new
  graph. Pair 3 retrieved the candidate metadata with its first search
  and combined example checks with the task call in its second REPL trip.
- In pair 3's catalog job adaptation, `item_2` through `item_6` went
  from empty searches to inspecting the catalog directory and files.
  Searching with `dependencies` and `impact` found the candidate in
  `item_7`. Passing job rows directly in `item_9` produced an argument
  shape error. In `item_10`, converting each prerequisite to a
  `(dependent prerequisite)` pair returned `serve` and `sort` and
  checked both saved examples. The source condition computed the same
  answer in one REPL trip.
- Registration retries occurred within the seed sessions after Lisp
  compilation or metadata type errors. The registration rows include
  those REPL calls and their usage. The worker startup passed before
  these sessions began.

[New session results](results-rerun.jsonl) include startup evidence,
usage, status, and cl-mcp arguments and responses. The
[review annotations](rerun-review.json) identify the calls used to confirm
the grades. The [manifest](rerun-manifest.json) records the measured
commits, dependencies, model, and prompt version. The measured workspaces
used writable core copies. After the run all three copies were checked
against the pinned Git tree and all input fixture paths were verified to
be regular files. The published runner mounts the core read-only and
installs the unseen fixture with an atomic replacement.

## Original run

The original implementation was `e584cce`. Its session data are in
[results.jsonl](results.jsonl).

| Pair | Passed (with / without catalog) | Cumulative tokens (with / without) | Elapsed seconds (with / without) |
| --- | --- | --- | --- |
| 1 | 5/5 / 5/5 | 2,064,587 / 752,353 | 365.9 / 165.3 |
| 2 | 5/5 / 4/5 | 1,982,212 / 745,535 | 350.4 / 140.7 |
| 3 | 5/5 / 5/5 | 2,161,768 / 761,644 | 364.6 / 133.0 |
| Total | 15/15 / 14/15 | 6,208,567 / 2,259,532 | 1,080.9 / 439.0 |

Token totals combine reported input and output tokens. The input count
already includes cached input, and reasoning tokens are part of the output
count. Elapsed times sum individual sessions, including sessions that ran
in parallel. The totals omit interrupted runs with the earlier approval
configuration.

REPL logs confirmed a registered function was called in all six reuse and
adaptation tasks in the catalog condition. The sole failure without the
catalog occurred on the unseen ASDF input in pair 2. It included the
changed system itself in the list of affected systems.

| Pair | Catalog setup and ASDF procedure creation (tokens) | Unseen ASDF (with minus without) | Job adaptation (with minus without) |
| --- | --- | --- | --- |
| 1 | 757,154 | +211,513 | +336,662 |
| 2 | 812,049 | +106,321 | +159,089 |
| 3 | 666,953 | +345,175 | +367,282 |

The catalog condition used more cumulative tokens throughout each pair's
task sequence. Loading the catalog, searching, reading registrations and
verification evidence, and resolving functions required multiple REPL
calls. Some sessions without the catalog solved the task with a short
expression that skipped searching for saved procedures.

## Startup diagnosis

In pair 1's original catalog reuse session, call 4 found
`/home/wiz/cl-skills/cl-skills.asd` and an empty public package. Explicitly
loading the study copy left the original source selected in call 5. Call 8
cleared both `cl-skills` and `cl-skills/main`, set the ASDF source registry
to the study's core and workspace with inherited configuration disabled,
and loaded the study copy. Call 11 resolved and invoked
`STUDY-PROCEDURE:AFFECTED-SYSTEMS` on the unseen graph and returned
`unseen/admin`, `unseen/cache`, and `unseen/site`. See the pair 1
`catalog/reuse` row in [the original JSONL](results.jsonl).

## Reproduction

Prerequisites are Docker on Linux, Python 3, Git, an installed Quicklisp
distribution dated `2024-10-12`, and Codex CLI `0.174.0` with working
GPT-6.2-Sol access. Supply the native Codex binary from the package's
`vendor/*/bin/` directory, alongside `codex-code-mode-host`. Supply a
Codex CLI auth file for the account running the benchmark. The dependency
checkouts must contain the revisions pinned in
[prepare_runtime.py](prepare_runtime.py). Quicklisp software needed by
cl-mcp, cl-spec, and Alexandria must already be installed in the supplied
dist. The runner stages the installed releases for that dist and omits
Quicklisp local projects and host Lisp init files.

From the repository root, with `BENCH_RUNTIME` pointing to a new directory,
run these commands. The results directory must also be new.

```sh
bench=benchmarks/session-reuse
docker build -t cl-skills-session-reuse \
  --build-arg BENCH_UID="$(id -u)" --build-arg BENCH_GID="$(id -g)" \
  -f "$bench/Dockerfile" "$bench"

export BENCH_RUNTIME=/path/to/new/runtime
python3 -B "$bench/prepare_runtime.py" "$BENCH_RUNTIME" \
  /path/to/cl-mcp /path/to/cl-spec /path/to/quicklisp /path/to/bin/codex
python3 -B -m unittest discover -s "$bench"

python3 -B "$bench/run.py" run /path/to/new/run \
  --auth /path/to/codex/auth.json --core c6af62d8aa17782bdb2939b6bbef5ebbb16fbd6b
python3 -B "$bench/run.py" summarize /path/to/new/run/results.jsonl
```

The host creates six workspaces. Each session gets a fresh Docker container
and a fresh Codex thread. The only writable project mount is that pair and
condition's `/work`. The history, expected values, grading code, and other
workspaces are outside the container. Task 3 adds `unseen.asd` to its own
workspace. Both conditions can save and load `procedure.lisp`. The catalog
condition additionally has the core files copied from the pinned Git tree.
The published runner mounts that core directory read-only.

One SBCL process per container runs cl-mcp in-process over loopback HTTP.
It configures ASDF before accepting tool calls and keeps the Quicklisp
distribution searcher available. In the catalog condition it compares
canonical ASDF paths before and after loading and checks all three public
function bindings. Codex starts after the worker writes a passing startup
record. The regression tests use that same MCP endpoint to check which
process serves REPL requests and exercise shadowing, failure before task
start, and source persistence.

The [Japanese task prompts](task_prompts.py) and output schema come from
the original runner. The workspace path was standardized to `/work` and the
catalog preamble now says the library is already loaded. This run uses
SBCL 2.5.10 instead of the original Roswell startup and starts Codex with a
clean configuration in both conditions. The manifest records the runner
and cl-skills commits, prompt SHA-256, model, reasoning effort, dependency
versions, and the Docker image ID. The published runner also pins the Docker
image by ID at launch and snapshots and hashes both worker startup scripts. Each session records the rendered prompt
hash. These environment changes also affect comparisons against the original
run. The catalog and source arms share the new environment.

The host keeps the Codex event stream, stderr, and per-session summary in
`logs/`. Rebuild the combined JSONL with `python3 -B "$bench/run.py" export
/path/to/new/run`. Inspect the MCP arguments and responses in the JSONL
for actual calls, ordinary/cycle checks, and rejection decisions. Author and
applicability answers need transcript review in addition to automatic answer
matching. Apply review annotations with `export RUN --review REVIEW.json`.
The review file is keyed by log filename. Each entry identifies the Codex
thread and the MCP item IDs used as evidence. For author and applicability
tasks, `task_evidence_passed` records whether the observed checks or
rejection met the task criteria. For reuse and adaptation,
`registered_invocations` lists the catalog ID and revision, entry point,
call item, and returned task result independently of the answer verdict.

A REPL
round trip is a completed cl-mcp `repl-eval` call. Other cl-mcp tools and
REPL requests with no reply are also recorded. Elapsed session time includes
container and worker startup. The worker startup time is recorded
separately. The runner gives Codex 230 seconds per session and records
timeouts, errors, and missing usage. The run starts with attempt 1 for every
task. To investigate an interrupted batch, use `export` on its existing
output before starting another batch in a new directory.

Cumulative tokens are reported input plus output. Cached input is part of
input, and reasoning tokens are part of output. The elapsed totals sum
per-session durations while arms run concurrently.

## Next change

Add a worked example to the catalog prompt showing how to broaden a
domain-specific search after the first miss and return the candidate's
preconditions and examples in the same call. Pair 3's job adaptation
spent five REPL calls on empty searches and catalog inspection before
finding the candidate with `dependencies` and `impact`. Pair 3's unseen
ASDF session already demonstrated the shorter metadata retrieval path.
