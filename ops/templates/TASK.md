---
id: XXX-000
title:
type: feature            # feature | bug | chore | spike
scope:                   # optional; conventional-commit scope for type(scope): title — Planner sets it
screen:                  # optional; the human name of the surface this task changes, e.g.
                         # Homepage / Universal Search Bar — becomes the shot folder
epic:                    # optional grouping; epics are never claimed, only leaves
# plan:                  # optional; conductor-run slug for backlog drain, e.g. hands-free-core —
                          # Planner sets it on every task of a run; see contract hands-free-knobs
                          # — required (not optional) on every task authored for a specific request,
                          # including backlog/, so a run can tell its own work from a leftover
points:                  # 1,2,3,5 claimable · 8,13 only as a chain card with steps:, else split
steps:                   # optional; a chain card: one "- <points 1-5> <what>" item per step, 2 or more,
                         # adding up to points: — required over 5 points; one builder, one commit a step
value:                   # WSJF inputs, Fibonacci 1-13
time_criticality:
risk_opportunity:
wsjf:                    # (value + time_criticality + risk_opportunity) / points
risk: normal             # high = auth/payments/schema/prod-config → human approves before merge
test_depth:              # optional; two values do anything. `full` forces the wave gate to run the
                         # whole suite for this task even when depth_for would pick none/look/ui/
                         # scoped — the way to force everything, the live uat tier a scoped run
                         # defers included. `ui` lets a task over 2 points qualify for depth ui
                         # (lint + typecheck + the look). Others ignored. See ops/contracts/test-depth.md
model:                   # optional; strong|mid|cheap tier word, or a literal model name — overrides
                         # the tier `polaris route` derives for this task. ops/contracts/model-routing.md
status: backlog          # mirrors the folder; folder is the source of truth
                         # review: (risk: high cards) is written by POLARIS only — handoff and
                         # audit --review set pending|clean|open|set-aside <n>; never set it by hand:
                         # it is display only, the gate reads ops/board/reviews/<ID>.tsv
owner: null              # set by `polaris claim`
branch: null             # set by `polaris claim`: feat/<ID>
files_owned:             # ONLY paths this task may create/edit — disjoint vs all ready+active.
  -                      # exact path · `dir/` prefix · glob like src/api/util_*.py (* crosses /)
replaces:                # optional list; names or paths this card renames, replaces or redefines —
                         # the tests that name them are listed at new and pack
needs:                   # optional list: schema | dependency | delete, the STOP-AND-ASK items this task
                         # will do; `approve --plan` covers each the approved plan named (need:<v>).
                         # Release steps (prod changes, store upload/tag, user-facing content) are
                         # not needs: — record them: `step add <slug> --kind prod|publish|content`
affects:                 # optional list: accounts and outside systems this task touches (a store
                         # account, a payment provider) — the plan gate lists them under what the yes covers
approved:                # optional; human-granted exceptions to `ask` rules. `polaris approve`
                         # writes these — a Planner never hand-edits them. Empty = no approvals.
  -                      # <scope> — <who>, <date>: <why>
context_files:           # read-only patterns to imitate (2–5 paths). Builders read nothing else.
  -
depends_on: []           # task is not ready until all of these are in done/
contract:                # ops/contracts/<name>.md — MUST exist before ready/
verify:                  # shell commands, repo root, each <~10s; `polaris verify` runs them,
  -                      # Integrator re-runs post-merge. No bare " #" inside a command — quote it.
map_delta:               # optional, one line per structural change; `polaris done` appends to MAP.md
surface:                 # optional; rows `polaris done` appends to ops/SURFACES.tsv (the ONLY writer)
  -                      # <surface-glob> tests: <tests-glob> [cmd: <complete command | ->] [note: <plain English>]
---
## Why
<!-- junior-dev-grade: plain enough a junior dev could land this unsupervised — what changes and why. Becomes the commit body verbatim at land. -->

## Acceptance criteria (binary — each becomes a test; put the runnable ones in verify:)
- [ ]
- [ ]

<!-- ## Security acceptance — a card whose title, scope: or affects: touches sign-in, accounts,
permissions, sessions, tokens or rate limits carries this section uncommented, boxes verbatim
(ops/contracts/review-gate.md § 7); every risk: high card carries its own short list here too.
- [ ] Every table, cache and input this card adds has an upper bound (rows, bytes, entries, length).
- [ ] A check and the count it guards happen in one step (no read-then-write race).
- [ ] Nothing an outsider sends is trusted as proof (headers, ids, tokens, client clocks).
- [ ] A mistyped setting cannot take the service down (bad values fall back safely, loudly).
- [ ] A new cap does not make a wider lockout cheaper (one caller cannot exhaust it for others).
- [ ] User text is cleaned before it is logged (no control characters, no secrets, length-capped).
-->

## Notes
<!-- Builders append one-line discoveries here; Integrator pastes failures here (path:line only). -->
