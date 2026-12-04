# Cross-Session Reuse Benchmark

The comparison used GPT-6.2-Sol with low reasoning effort. It evaluated three
pairs of conditions, each with five tasks. The catalog condition included
one initial session to register existing functions for each pair. Each task
ran in a fresh Codex session. Both conditions could save and reload source
and use cl-mcp, cl-spec, and existing libraries. The implementation under
test was `e584cce`. See [tasks and inputs](tasks.md) and the
[observations and log excerpts](results.jsonl).

## Results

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

## Reproduction

Use an independent working directory for each pair and condition. Both
conditions start with `training.asd` and `study-procedure.asd`, which
declares `procedure.lisp` as a source file. Add `unseen.asd` for task 3.
Include the cl-skills core and an empty catalog location in the catalog
condition. Keep example implementations and grader locations outside the
task prompt.

Use `codex exec --ephemeral --json` for each fresh session and record
`turn.completed.usage` and elapsed time. Collect the output, checks run,
search terms, candidates selected or rejected, functions invoked, and
input adaptations. Confirm actual calls from cl-mcp REPL input and output
and record them independently of the task verdict. Treat runs with
unavailable token usage as missing observations.
