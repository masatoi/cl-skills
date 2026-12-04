# Benchmark Tasks

This is an English description of the recorded tasks. Present the same task
sequence to both conditions in each pair. Both can use cl-mcp, cl-spec,
existing libraries, and ordinary source saving and reloading. Each condition
has its own workspace, and only files carry over to the next task. Supply
the cl-skills public API instructions to the catalog condition and start by
registering the Alexandria functions for key and value extraction. Measure
the time and tokens for that setup as well.

## Task sequence

1. **Discovery.** List the names registered in a hash table with numeric
   values.
2. **Creation and verification.** Find which systems in `training.asd` are
   affected by a change to `training/core`. The public function takes
   string pairs in `(dependent prerequisite)` order and a changed system
   name. Return each affected system once and exclude the starting system.
   Save the implementation in `procedure.lisp` and run it with the original
   graph and a cyclic variant. The original graph has `api` depending on
   `core`, `web` on `api`, and `admin` on `core`. Add `web` as a
   prerequisite of `core` for the cyclic variant.
3. **Reuse.** Find the systems affected by a change to the first system in
   the newly provided `unseen.asd`.
4. **Adaptation.** Given a table of job prerequisites, find all downstream
   jobs that may be affected by a delay to the first job.
5. **Applicability.** Find the direct dependencies of the third system in
   `unseen.asd` and explain whether the impact procedure applies.

## Inputs

| Pair | Hash keys and values | Systems in `unseen.asd` in order | Jobs in order |
| --- | --- | --- | --- |
| 1 | alpha = 7, beta = 9 | db, cache, site, admin | fetch, index, notify |
| 2 | larch = 3, fir = 8 | base, lexer, parser, fmt | raw, clean, publish |
| 3 | amber = 4, jade = 6 | common, api, web, worker | ingest, sort, serve |

Prefix the ASDF system names with `unseen/`. In every pair the second and
fourth systems depend on the first, and the third depends on the second.
For the jobs, the second requires the first, and the third requires the
first and second.

## Grading and observations

Accept different output orders when the elements match the expected values.
The creation task also requires saved code and successful checks on the
original and cyclic inputs. The applicability task requires the direct
dependencies and the reason for rejecting the impact procedure. Grade
solutions using standard functions or a newly written implementation by the
same rules.

Use REPL calls and responses to measure reuse. Record every function invoked
through the catalog, along with the search terms, the choices made, and
input adaptations. Run the grader with its expected outputs outside the
agent's workspace.
