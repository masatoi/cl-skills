# Contract-Driven Development with cl-spec

Use this prompt with the [REPL workflow](repl-driven-development.md) and
[Common Lisp guidelines](common-lisp-expert.md) when working on contracts,
properties, or catalog verification evidence.

## Prepare and establish a baseline

1. Set the project root and use a single cl-mcp session. When its optional
   `cl-spec` tool group is enabled, load `cl-spec/check-it` and the relevant
   application and specification systems there. For the impact example,
   load `cl-skills/example-specs`, which loads the target and cl-spec
   backend as dependencies.
2. Use `spec-symbol` to see what is registered for the target and
   `spec-describe` to read the relevant declaration. Preserve the contract
   during a bug fix or refactoring. If the task changes the requirements,
   update the corresponding declaration and explain the changed guarantee.
3. Run the Function Spec and its related Properties separately where they
   exist. Take a baseline with the relevant Rove tests as well.

| `spec-check` selector | Check selection | Budget argument |
| --- | --- | --- |
| `function` | One Function Spec | `trials` |
| `symbol` | Properties associated with a symbol | `profile` |
| `property` | One Property, useful for replay | `profile` |

Use exactly one selector per call. Use fully qualified Lisp names such as
`cl-skills/src/examples/affected-nodes:affected-nodes`. A group that is
disabled is different from a worker with the group enabled and the backend
unloaded. If the MCP spec tools are unavailable, use the documented public
cl-spec API in `repl-eval` when the backend is available.

## Change, reload, and replay

- Save the implementation change, then reload the affected implementation
  and specification systems before running acceptance checks.
- Replay a failing Function Spec or individual Property with its reported
  budget, decimal-string seed, and definition digest when available. Use
  the tool's replay arguments for that result. Confirm definition identity
  and report unavailable replay evidence explicitly.
- After replay, widen the check to relevant declarations with new seeds
  and run the relevant Rove tests. Inspect each result's outcome, effective
  trials, case coverage, and verification gaps. A successful tool call alone
  establishes that a report was returned.

## Record skill verification

When recording evidence for a catalog revision, use one `run-id` for its
required checks against the same implementation revision and environment.
Keep the separate calls and their evidence together with
`record-verification`. Preserve explicit failures even when no
counterexample was returned. Preserve reasons for incomplete evidence, such
as an interrupted check, an unavailable required digest, or missing trial
or case coverage. Use `verification-status` for that revision and
environment when reporting the catalog result.

The [session reuse guide](../docs/session-reuse.md) shows the evidence
format and the separate Function Spec and Property calls.
