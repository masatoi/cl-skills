# Common Lisp Expert

Use these rules when implementing or reviewing Common Lisp code in
cl-skills. Begin with the behavior and invariants in the
[conceptual design](../docs/cl-skills-design.md).

## Packages and interfaces

- Use lowercase Lisp names, two-space indentation, and blank lines between
  top-level forms. Use conventional names for predicates (`-p`), special
  variables (`*name*`), and constants (`+name+`).
- Put source in packages named after their files, use `cl`, and declare
  dependencies with explicit `:import-from` clauses so ASDF can infer them.
- Re-export intentional public API additions from `cl-skills/main`. Write
  docstrings for public functions, macros, and classes. Describe relevant
  conditions, side effects, and return values.
- Use Common Lisp and ASDF for the core. Load application libraries with
  the selected skill or example system. Keep cl-spec dependencies in the
  opt-in specification system.

## Correctness and verification

- Use the existing catalog representations and public APIs when they
  express the intended behavior. Keep the content of a registered skill
  revision stable. Store verification and usage history against the
  corresponding revision.
- When changing persistence, check stored data, interrupted writes, and
  failure behavior. Use specific conditions for external failures and
  assertions for internal invariants. Treat persisted values as data.
- Check the behavior through the public API used by callers. Add a focused
  Rove regression test when the existing tests miss the changed behavior.
  Place it in the matching file under `tests/` and register new test files
  in the ASDF system `cl-skills/tests`.

Use the [REPL workflow](repl-driven-development.md) to check saved code and
the [cl-spec workflow](cl-spec-driven-development.md) for changes covered
by executable contracts or properties.
