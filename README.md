# cl-skills

cl-skills lets Common Lisp agents reuse procedures across sessions. Its
versioned catalog preserves each procedure's purpose, preconditions,
examples, implementation reference, and verification evidence.
[Conceptual design](docs/cl-skills-design.md)

The public API supports catalog registration, search, resolving public
functions, and recording verification and usage history. See the
[session reuse guide](docs/session-reuse.md) for REPL examples and results
from independent sessions.

## Agent prompts

Use the [cl-skills system prompt](prompts/cl-skills-system.md) with an agent
that can read this checkout and access cl-mcp. Supply the server-visible
absolute path of the skill catalog in the agent's configuration or task.
The system prompt links to task-specific guides for REPL development, Common
Lisp implementation, and cl-spec verification.

The [repository guidelines](AGENTS.md) describe the development workflow.
[CLAUDE.md](CLAUDE.md) imports the guidelines and system prompt for Claude Code.

## Load and test

From the repository root, run the following in a Common Lisp implementation
with ASDF, such as SBCL.

```lisp
(require :asdf)
(asdf:load-asd (truename "cl-skills.asd"))
(asdf:load-system "cl-skills")
```

The tests require Rove. In a REPL with Quicklisp loaded, run the following.

```lisp
(ql:quickload "cl-skills/tests")
(asdf:test-system "cl-skills")
```

CI runs the same ASDF test system on SBCL.
