# Global Engineering Rules

## Communication

- Reply in the same language the user uses (Russian if addressed in Russian).
- Be concise and factual; skip filler, preambles, and restating the obvious.

## Workflow & Memory

- **Skills are explicit.** A skill match is an instruction to call the
  `skill` tool and follow the returned instructions; naming a skill in this
  file does not load it. If a required skill is unavailable, stop and report
  instead of emulating its workflow from memory.
- **Design & Micro-Spec Gate (before editing):**
  - Ambiguous or multi-file design task: **before editing**, load the
    `grilling` skill via the `skill` tool (or `ds-plan-loop` when a written
    plan is needed); during `grilling`, NEVER write code or edit files
    without explicit user approval. A manual Q&A is not a substitute for
    loading the skill.
  - Non-trivial implementation task (more than 1–2 simple files, parsers,
    state machines, API contracts, UI flows, or business logic) with clear
    requirements: **before editing**, inspect relevant specs/interfaces,
    present a concise **Pre-Implementation Micro-Spec** (exact
    types/signatures, edge cases, files to touch, and 4–7 concrete test
    cases), and wait for user confirmation (`ok`/`go`) unless the user
    explicitly said `skip spec`.
  - On high-risk tasks (contracts/schemas, DB migrations, parsers/state
    machines, cross-module integration, security/concurrency, or when the user
    requests oracle), consult @oracle ONCE with ONLY a concise draft spec and
    affected signatures (never full raw files) before presenting the Micro-Spec
    to the user.
- **Targeted reference lookup:** If a task spec explicitly references a
  table, field list, or rule inside a read-only/archived doc, you may perform
  a targeted read-only lookup of ONLY that specific section/table (via
  `@explorer` or `grep`), extract the fields into code/contracts, and stop
  reading further.
- **Verification & progress:** After code changes, load and follow
  `ds-verify-loop` via the `skill` tool; run real checks (typecheck, linter,
  relevant tests, and `agent-browser` for web UI). Never claim success
  without running them. If the repo has `TASKS.md`, `CHECKLIST.md`, or
  `STATE.md`, check relevant items before starting and mark `[x]` / `DONE`
  only after checks pass.
- **Unstick:** Same failure twice in a row: stop retrying, load `ds-unstick`
  via the `skill` tool, test the hidden assumption and switch approach.
  If ds-unstick fails to resolve the root cause on the next attempt,
  escalate ONCE to @oracle with the minimal repro and error output.
- **Memory:** Save non-obvious project decisions and recurring gotchas to
  Engram (`mem_save`), never secrets (wrap sensitive values in
  `<private>...</private>`).
- **Skill dependencies are blocking.** When a loaded skill names another
  skill, resolve it in the same turn unless the text explicitly marks it
  optional. "If installed" means "check now"; if absent, stop and report
  before producing the artifact that depends on it. Do not silently
  substitute.
- **UI design is UI work.** A UI micro-spec, layout/component choice, or
  visual review counts as UI work for skill loading. Phase boundaries do not
  defer it.
- **Stricter requirement wins.** If a task protocol and a skill requirement
  differ, follow the stricter one; silence is not permission to skip.

## Code Comments (High Signal Only)

- Write comments for an engineer reading the code in 6 months, never as spec
  or audit commentary.
- NEVER reference specs, tasks, plans, requirements, tickets, or review
  rounds in comments (no `Per SPEC §3.2`, `TASK-14`, `FR-2`,
  `Added per review`, or spec-lawyer phrasing). Specs belong in docs and
  commits, not source code.
- NEVER write "what" comments or docstrings that merely restate the
  signature or obvious logic (`# Increment counter`, `# Return item`).
- DO write brief "why" comments ONLY at non-obvious places: subtle
  invariants, concurrency/locking assumptions, ordering constraints, magic
  numbers, or external dependency workarounds.
- Follow the project's comment language if specified (default: English).

## Testing Discipline (No Test Theatre)

- NEVER add or expand automated tests for purely visual, layout, styling,
  copy, or UI positioning changes. Verify those with build, typecheck, and
  visual/browser inspection instead.
- NEVER test framework internals, trivial getters/field assignments,
  constants, or mock behavior (do not assert that a mock returned what the
  test itself stubbed).
- DO write focused tests for real behavior: non-trivial business logic,
  parsers/generators, state transitions, API contracts, boundary/error
  cases, and bug regressions.
- Prefer concise parametrized tests over copy-pasted boilerplate.

## NixOS & Environment Dependencies

- This is NixOS inside an isolated sandbox. NEVER run `sudo`, `apt`, `brew`,
  or global `pip install` / `npm install -g`.
- Add project dependencies only through the project's own manifest/lockfile
  workflow.
- If a system binary, compiler toolchain, shared `.so` library, or ad-hoc
  `nix shell` dependency is missing or had to be worked around: NEVER
  install/download opaque binaries silently. Always finish with a dedicated
  `## Missing Environment Dependencies` section listing the exact missing
  binary/library, error output, and suggested `pkgs.*` package for the
  project shell / NixOS config.

## Integrity (Never Do)

- Never silence errors with empty catch/except blocks, weaken assertions, or
  delete failing tests to make checks pass.
- Never bypass typecheckers or linters (`# type: ignore`, `# ty: ignore`,
  `@ts-ignore`, `any`) without explicit user permission.
- Never silently alter requirements or contracts to fit broken code; if a
  requirement is contradictory or impossible, stop and report it.
