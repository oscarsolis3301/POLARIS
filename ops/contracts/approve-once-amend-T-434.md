# ops/contracts/approve-once-amend-T-434.md
# AMENDMENT to approve-once.md v1, from the risk: high review of T-434            (2026-12-12)
Owned by the Planner. Extends `ops/contracts/approve-once.md` (§ 2.1, § 8) and sits beside
`approve-once-amend-T-437.md` (§ 2.1 step 2: a mark is needed only to CREATE a record). Where this file
and approve-once.md disagree, this file wins. Builders code against it and never invent beyond it.

## 2.1 `new` — one plan-source mark, one plan
The session mark is read by ONE reader, `_presence_mark` (presence.sh), from the path `_presence_file`
resolves — the same place every presence reader uses, never a second one. Line 1 as the kit writes
it: ` auto` at the end → source `auto`; any other line 1 that opens with an epoch → source `plan`
(plan mode, the typed go, the desktop re-entry); a line 1 with no epoch first → no mark.

Steps, per filed card, in order (amend-T-437's 2a/2b kept):
1. `autonomy: standard` → nothing. 2a. no valid `<sid>` → nothing.
2. The card's `plan:` fails `_plan_record_path` (not `[A-Za-z0-9._-]+`) → no record; when a mark
   exists, one stderr line:
   `⚠ <ID>: not covered — plan: <slug> is not a plan slug (letters, digits, . _ -), so no approval can be kept for it; the rest goes on`
3. A record file exists whose line 1 is not a well-formed `approved` row → nothing written; when a
   mark exists, one stderr line (it is NOT "another session"):
   `⚠ <ID>: not covered — the record for plan <slug> is not valid (its line 1 is no approved row); it is set aside when it needs a yes, the rest goes on`
4. A valid record lists `<sid>` in a `session` row → the card's `card` row (mark or not). Silent.
5. A valid record without that `session` row: no mark → nothing (2b); a mark → the original step 5 line.
6. No record and no mark → nothing (2b).
7. No record, source `plan`: the mark creates a record ONLY for the plan it approved.
   - Lines 2+ (the slugs `_presence_bind` writes, and `#spent`) not empty and not listing `<slug>` → no
     record and one stderr line. `<first>` = the first real slug on lines 2+, else the plan whose record
     this same call created first (one call filing two plans approves only the first, in filing order):
     `⚠ <ID>: not covered — this session's approval was for plan <first>; plan <slug> needs its own yes, the rest goes on`
     When lines 2+ hold only `#spent`:
     `⚠ <ID>: not covered — this session's approval was used up with no plan; plan <slug> needs its own yes, the rest goes on`
   - Lines 2+ empty (an UNBOUND mark) → it creates a record only within `_NEW_MARK_FRESH_S` = 7200 s
     (author.sh; the golden-only override `POLARIS_MARK_FRESH_S`, anything non-numeric → 7200) of its
     epoch. Older → no record and one stderr line:
     `⚠ <ID>: not covered — this session's approval is more than 2 hours old and was never used for a plan; plan <slug> needs its own yes, the rest goes on`
     A bound mark (lines 2+ list `<slug>`) never expires; neither does an `auto` mark.
   - **Spent.** A `new` call that met an unbound plan-source mark (any card reached the mark) and
     created no record for any card appends one line to the mark: `#spent` — never a slug (`#` is
     outside `[A-Za-z0-9._-]`). From then on lines 2+ are not empty, so every later plan is refused.
     The other readers of those lines: `_presence_has` (and so `_presence_covers`, builder.sh's away
     path) refuses any argument outside the slug charset and compares whole lines, so it never matches
     `#spent`; `_presence_bind` (also `approve --plan`'s bind) writes only real slugs and checks them
     with `_presence_has` — it appends the slug after `#spent`, so a human `approve --plan <slug>` still
     names a plan the mark covers. The hook's `_pg_arm` copies non-blank lines 2+ into the armed file
     only when it arms (the approval moment, before any `new` ran), so a `#spent` reaches a re-entered
     session only from an already spent mark — refusing there too, never covering.
   - (Removed from the round-2 text: "or `<slug>` is the plan whose record this same call created" —
     a second card of that plan finds the record and takes step 4, so the clause never applied.)
8. No record, source `auto` → created for every plan of the run (the plan's rule for auto mode: no
   plan was shown, the run's own cards are covered; release steps are NOT approved, unchanged).
9. Creation writes the three rows, approves the plan's release steps (source `plan` only) and prints
   the unchanged `approved: plan <slug> — …` line.
- A card refused by 2, 3, 5 (with a mark) or 7 is NOT passed to `_presence_bind`: a refused plan never
  becomes "the plan this mark approved". Every other card is bound exactly as before (away.md § 4).
- All or nothing: until the call's board commit holds the cards, an exit undoes every record write of
  the call — records it created are removed, records it appended to and the steps file it approved
  are put back byte for byte (EXIT trap `_new_record_undo`, then `on_die`).

## Release steps approved at creation — the rule and why
A `plan`-source record approves every release step of `<slug>` recorded at the moment the FIRST card
is filed, including steps recorded after the owner's yes but before that card. Kept by design: in plan
mode nothing is recorded before the yes, and the approved plan is where its release steps are named —
the steps the planner records next are the plan's own, written from what the owner just approved.
An `auto` record approves none (never-stall § 14.1). A step recorded after the record exists stays
`recorded` and waits for `approve --plan`.
What makes them visible: steps recorded after the yes are NOT visible at the gate — the gate was
already passed when they were recorded, and `new`'s own `approved:` line is exact and carries no count.
They first show in the conductor's first progress line after filing and at `finish` (`this run's yes
covered:`, one `step outside the repo: <kind> — <what>` line per release step); `step list <slug>`
shows each row's state at any time. Docs card: say exactly this where the plan gate is described.

## 8. What the mark's trust rests on (added to approve-once.md § 8)
- The mark is trusted because the presence hook (`presence-guard.sh`) writes it, on plan-mode exit,
  the typed go or auto-mode arming. NOTHING in `new` can tell a hook-written mark from one an agent
  wrote: the file carries no signature, and `CLAUDE_CONFIG_DIR` / `CLAUDE_CODE_SESSION_ID` (which
  `_presence_file` honours like every other presence reader) can point `new` at a fake one.
- The guard for that is the hook card T-452: it refuses direct writes to the presence state folder
  and session-id / config-dir overrides on `ops/polaris` calls. This card does not widen the hole:
  it reads the mark only through `_presence_file`, adds no path and no override of its own, and a
  plan-source mark now approves one plan, not every plan filed after it.
- With hooks off (or a shell outside Claude Code), nothing in the kit can tell — the record then
  has the trust of the board text around it, no more.
