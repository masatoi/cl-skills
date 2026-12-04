# Repository Guidelines

Start with the [conceptual design](docs/cl-skills-design.md) to identify the
component responsible for the work and the behavior to verify. Read the
[cl-skills system prompt](prompts/cl-skills-system.md) for the agent workflow
and its task-specific prompts.

## Project Structure

- The core is an ASDF `package-inferred-system`. Put implementation files
  under `src/` and name their packages after their paths. For example,
  `src/registry.lisp` defines `cl-skills/src/registry`. Declare dependencies
  with explicit `:import-from` clauses.
- Re-export the public API from `cl-skills/main` in `main.lisp`. Its package
  nickname is `cl-skills`.
- Mirror the source layout under `tests/` for Rove tests and register each
  test file under `:components` in the `cl-skills/tests` ASDF system.
  Put contracts and properties under `specs/`.
- Keep the core usable with Common Lisp and ASDF. The cl-mcp development
  tools, the example libraries, and the opt-in cl-spec checks have their
  own roles and dependencies.

## Development and Verification

1. Set the current checkout as the cl-mcp project root with
   `fs-set-project-root` and its absolute path.
2. Load `cl-skills` with `load-system`. Inspect Lisp definitions with
   `clgrep-search` or `lisp-read-file` and try small expressions with
   `repl-eval`.
3. Persist Lisp changes with `lisp-edit-form` or `lisp-patch-form`, then
   reload the affected code.
4. Run `run-tests` with `{"system":"cl-skills/tests"}` and check which tests
   ran and how they ended. For a standalone Lisp process, use the
   [README](README.md).

The [REPL development prompt](prompts/repl-driven-development.md) describes
tool selection and verification. Read the
[Common Lisp expert prompt](prompts/common-lisp-expert.md) before implementing
or reviewing Lisp code. Use the
[cl-spec development prompt](prompts/cl-spec-driven-development.md) when
working with contracts, properties, or their verification evidence.

## Style

Use lowercase Lisp names, two-space indentation, and public docstrings for
functions, macros, and classes. Use `cl` in each package's `:use` list and
import external symbols explicitly.

Write code and documentation outside `docs/` in English by default. Preserve
the language of test inputs, catalog data, and recorded experiment evidence
where it matters to the behavior being checked.
