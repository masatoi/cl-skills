# Catalog Search Prompt A/B Benchmark

The author prompt now records the SBCL REPL version, the selected checks,
and the execution status alongside the outcomes. Its example checks
`verification-status` immediately after recording. The regression executes
the Lisp excerpt from the actual prompt after running the ordinary and
cyclic checks. It confirms the old report is `:incomplete`, the corrected
report is `:verified`, and a fresh cl-mcp worker can read that state.
The reader uses the registered skill revision as the verification lookup
key. A regression records evidence for `catalog-v2` /
`implementation-v3`, searches the persisted catalog in a new worker,
and runs the exact query from the task prompt. It returns `:verified`
with the skill revision and `:unverified` with the implementation revision.

## Protocol

The study uses the three catalog workspaces produced in PR #2.
[The fixtures](search-ab-fixtures.json) preserve the four original catalog
generations and the saved `procedure.lisp` for each pair. A fixture
preparation worker reloads the procedure, runs and checks both saved
examples, and appends a complete verification report. Preparation uses
cl-mcp without Codex. It is outside the 18 sessions and incurs zero model
tokens.

The A/B conditions start each task with a fresh clone of the same prepared
fixture for that pair. The runner mounts the catalog and saved procedure
read-only and records a workspace digest. It confirms `:verified` before
starting Codex in every session. The model's cl-mcp calls are recorded
separately from this preflight. Each pair uses the original unseen ASDF
input, job table, and direct-dependency question. Expected task answers,
the fixture builder, and previous logs stay outside the model workspace.

Both prompts use the original search instructions and the same guidance
on consulting the saved verification status before applying a candidate.
The improved prompt adds a fallback example. After an empty search it
changes the word form or synonyms and can use `list-skills` to read the
purpose, inputs, preconditions, and an example together. This is the only
prompt difference within each A/B pairing. The shared verification guidance
means the experiment measures the search instructions with saved evidence
available to both arms.

The primary metric is the ordinal of the first completed `repl-eval`
response that exposes the registered impact candidate for reuse or
adaptation. A candidate must be identifiable from the response. The raw
calls and review annotation supply the evidence. A session with no
observable candidate has a missing ordinal. For the applicability task,
report the ordinal for the candidate evaluated for rejection separately.
Count all completed REPL replies during the task, including failures and
empty searches, up to the first candidate. Tool calls other than
`repl-eval` and host-side preflight are outside this count.

Grade exact task answers independently of calling the registered function.
For reuse and adaptation, record which MCP call invoked the entry and what
it returned. For applicability, check the answer and the direction of the
dependency relation in the rejection reason. Catalog status is credited as
used only when the model's own REPL result shows the queried state. We also
record whether the model replayed any saved examples. Cumulative tokens
are input plus output, and uncached input plus output subtracts reported
cached input. Missing usage remains missing.

## Results

GPT-6.2-Sol at low reasoning effort completed all 18 sessions. The startup
and verification preflight passed in every session. No session was
interrupted, retried, or missing token usage. Each arm got all nine task
answers right, invoked the registered function on all six reuse and
adaptation inputs, and correctly rejected the impact procedure in all
three direct-dependency tasks.

| Metric | Baseline search | Improved search |
| --- | ---: | ---: |
| First candidate on first REPL reply, reuse and adaptation | 6/6 | 6/6 |
| REPL trips to first candidate, median across reuse and adaptation | 1 | 1 |
| REPL trips, all tasks | 34 | 26 |
| REPL trips, reuse / adaptation / applicability | 11 / 10 / 13 | 9 / 9 / 8 |
| Input tokens | 1,195,128 | 1,146,348 |
| Cached input tokens | 1,021,696 | 918,656 |
| Output tokens | 8,108 | 8,955 |
| Cumulative tokens | 1,203,236 | 1,155,303 |
| Uncached input plus output | 181,540 | 236,647 |
| Summed session seconds, including worker startup | 460.3 | 474.9 |

The improved prompt used 47,933 fewer cumulative tokens (4.0%).
Cached input fell by 103,040 tokens and uncached input plus output
increased by 55,107 (30.4%). The split by task type traces the cumulative
savings to applicability.

| Tasks per arm | REPL trips (baseline / improved) | Cumulative tokens (baseline / improved) | Improved minus baseline |
| --- | --- | --- | ---: |
| Reuse and adaptation (6) | 21 / 18 | 786,851 / 788,223 | +1,372 |
| Applicability (3) | 13 / 8 | 416,385 / 367,080 | -49,305 |
| All tasks (9) | 34 / 26 | 1,203,236 / 1,155,303 | -47,933 |

| Pair | Task | First candidate (baseline / improved) | All REPL trips (baseline / improved) | Cumulative tokens (baseline / improved) |
| --- | --- | --- | --- | --- |
| 1 | Unseen ASDF | 1 / 1 | 3 / 3 | 136,149 / 141,899 |
| 1 | Job adaptation | 1 / 1 | 4 / 3 | 115,433 / 123,937 |
| 1 | Applicability | 1 / 1 | 5 / 2 | 153,585 / 155,261 |
| 2 | Unseen ASDF | 1 / 1 | 4 / 3 | 126,195 / 156,285 |
| 2 | Job adaptation | 1 / 1 | 3 / 3 | 179,743 / 134,792 |
| 2 | Applicability | 1 / 1 | 4 / 3 | 145,212 / 95,919 |
| 3 | Unseen ASDF | 1 / 1 | 4 / 3 | 114,979 / 136,243 |
| 3 | Job adaptation | 1 / 1 | 3 / 3 | 114,352 / 95,067 |
| 3 | Applicability | 2 / 1 | 4 / 3 | 117,588 / 115,900 |

All 18 model sessions queried the stored evidence and received
`:verified` for the impact candidate. In 14 sessions, at least one lookup
used the implementation revision as its key. Three sessions used the
literal `"1"` throughout, and one read the skill revision from the entry.
Both revision fields were `"1"` in the measured fixtures, so the returned
status was correct in all 18 sessions. The published task prompt retrieves
the skill ID and the skill revision from the selected entry.

The six baseline reuse and adaptation sessions used the saved evidence
without rerunning the examples. Pair 1's improved unseen-ASDF session reran
both examples after the query, and the improved adaptations in pairs 2 and
3 reran the ordinary example.

Pair 3's baseline adaptation found the candidate through `impact` in
`item_2`, the first search, even though `dependency` does not match the
registered word `dependencies`. Both used three REPL trips to complete
adaptation. All nine improved sessions used `dependencies` and `impact`
on their first search. The example included the exact terms that had
found the candidate in PR #2. The first search returned the candidate in
every session, so the study leaves recovery after an empty search
unmeasured.

In pair 1's baseline applicability session, the first reply already
identified the candidate. The model then repeated searches and inspected
the catalog and core directories before confirming status and extracting
the direct dependency. The improved session combined search, details, and
verification status in its first reply and obtained the answer in its
second. In pair 3's baseline applicability session, directory and public
symbol inspection consumed the first REPL reply. The improved session
searched in its first reply.

This run supports a reduction in total REPL trips for this task set.
The primary discovery metric stayed at one reply and uncached usage
increased. The result leaves the case for a search API change open,
especially when the first choice of words misses the catalog.

See [session results](search-ab-results.jsonl),
[transcript review](search-ab-review.json), and the
[manifest](search-ab-manifest.json). The recorded prompt hashes refer to
the measured versions. The reproduction commands now use the clarified
lookup in both arms. The original 18 sessions predate that clarification.

## Controlled recovery experiment

Searching the frozen pair 3 catalog for
`("graph" "dependency" "reachability" "closure")` reproduced the `NIL`
response from PR #2 in a fresh cl-mcp worker. Start both arms with that
response. Use an unrelated domain in the improved prompt example.
Record whether each session finds the impact candidate, how many more
REPL replies it takes, and which API returns the hit. A reply that tries
both APIs should identify whether the query or the catalog listing
supplied the candidate.

## Reproduction

Use the Docker image and staged runtime from
[the session-reuse instructions](README.md#reproduction). From the
repository root run the following with `BENCH_RUNTIME` set.

```sh
bench=benchmarks/session-reuse
python3 -B -m unittest discover -s "$bench"
python3 -B "$bench/search_ab.py" run /path/to/new/ab-run \
  --auth /path/to/codex/auth.json
```

A fresh run exports automatic answer matching and usage. Review the REPL
input and returns in `logs/` and annotate the relevant item IDs, the
first candidate item, invocations, evidence use, and applicability decisions.
Apply those annotations and regenerate the table.

```sh
python3 -B "$bench/run.py" export /path/to/new/ab-run --review /path/to/ab-review.json
python3 -B "$bench/search_ab.py" summarize /path/to/new/ab-run/results.jsonl
```
