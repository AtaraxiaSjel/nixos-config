---
description: Execute one vertical slice/task with Micro-Spec Gate -> Code -> Real Verification
---

# Slice

Task: $ARGUMENTS

Follow this strict two-phase loop:

## Phase 1 — Context & Pre-Implementation Micro-Spec (NO CODE EDITS YET)

1. Read project `AGENTS.md`, architecture docs, `TASKS.md` / `CHECKLIST.md`
   (if present) and relevant code via `@explorer`.
2. If the task explicitly points to a specific table/section in
   reference/archive docs, read ONLY that narrow fragment to extract exact
   fields/rules.
3. Output a concise **Micro-Spec** (max ~25 lines):
   - exact data models / signatures / API shapes;
   - edge cases and invariants;
   - files to create/modify;
   - 4-7 real behavioral tests (no test theatre).
4. **STOP and ask the user for approval** before editing any code (unless
   the task is a pure mechanical skeleton and the user explicitly told you to
   skip spec).

## Phase 2 — Implement & Verify (only after user says ok/go)

1. Implement strictly within the approved micro-spec.
2. Run the project's full quality gates (linters, typecheck, tests, and
   `agent-browser` for UI tasks). Fix failures via `ds-verify-loop` /
   `ds-unstick`. Load `ds-verify-loop` via the skill tool.
3. Update completed checkboxes in `TASKS.md` / `CHECKLIST.md` (if present),
   save key architectural decisions to Engram (`mem_save`), and report
   briefly.
