# REPL-Driven Development with cl-mcp

Use this workflow to explore, experiment, persist, and verify Lisp code in
cl-skills. Work in the same cl-mcp session when an operation depends on a
system or an object already loaded in its REPL.

## Prepare the session

1. Call `fs-set-project-root` with the server-visible absolute path of the
   checkout. Set the root again when reconnecting to a new session.
2. Load `cl-skills` with `load-system`. Use the ASDF source registry or
   register the checkout's `cl-skills.asd` if the system is undiscoverable.
3. Read the relevant part of the [design](../docs/cl-skills-design.md) and the
   existing definitions before making changes.

## Explore and experiment

| Task | cl-mcp tool |
| --- | --- |
| Find definitions in source | `clgrep-search` |
| Read a definition in context | `lisp-read-file`, with a collapsed view followed by a name filter |
| Find definitions or callers in the loaded system | `code-describe` or `code-find-references` |
| Check a small expression | `repl-eval`, with the appropriate package or qualified symbols |
| Inspect an object returned by evaluation | `inspect-object`, using the result object ID |
| Inspect a macro expansion | `lisp-macroexpand` |

Use the Lisp-aware tools for Lisp source. Prefer short REPL expressions
whose result shows the behavior under investigation. Use the result preview
or print controls to bound large output. A REPL definition lives in the
current image and is useful for experiments. Save changes to source so a
fresh image can load them.

## Persist and verify

- Use `lisp-edit-form` to insert or replace a complete definition, and
  `lisp-patch-form` for a targeted change to an existing definition.
- Reload the changed system with `load-system` before checking the saved
  behavior. If a package-inferred subsystem is stale, reload that subsystem
  or use `clear_fasls` when a rebuild is needed.
- Run `run-tests` with `{"system":"cl-skills/tests"}`. Use `test` or `tests`
  to target a named Rove test when iterating. Check the reported tests and
  the verdict. An empty run calls for checking the system and test selection.
- If the worker is replaced, reload the systems and obtain fresh object
  IDs. If cl-mcp is unavailable, the [README](../README.md) gives the
  standalone load and test commands.

For changes involving contracts or properties, follow the
[cl-spec workflow](cl-spec-driven-development.md) as well.
