# Sprint 33 — One yes runs the plan (POLARIS 7.4.0, wave 1) (2026-12-12–)

## T-434 — the owner's plan approval is written down once, by the first card filed for the plan, and covers every card of that plan filed later in the same session
points 5 · risk high · landed 9e36876a (2026-12-13) · claimed 2026-12-12
files touched: kit/ops/lib/author.sh, kit/ops/lib/presence.sh, kit/ops/lib/steps.sh, ops/RULES.tsv, ops/contracts/approve-once-amend-T-434.md, ops/tests/approve-once-record.cmd, ops/tests/approve-once-record.expected, ops/tests/away-yes.cmd, ops/tests/away-yes.expected, ops/tests/new-task.cmd, ops/tests/new-task.expected, ops/tests/rules-health.cmd, ops/tests/rules-health.expected

### Why
Today the owner's "yes" to a plan is only a timestamp in a session file; nothing turns it into an
approval the landing code can see, so a risk: high card waits for someone to type `approve --plan`.
This card adds the plan record (`ops/board/approvals/<slug>.tsv`, contract § 1) and makes `new` write
it (§ 2.1): the first card filed for a plan in a session the presence hook marked creates the record
(and, for a plan-mode approval, approves the release steps already recorded); later cards from that
session get a `card` row; a card from another session gets none and a warning. `new` is already
pre-approved, so no permission prompt appears. Add the three `_plan_record_*` helpers to presence.sh
(§ 1), and one RULES `path` row for `ops/board/approvals/` (who and why in its `#` comment) with the
rules-health golden re-pinned. steps.sh: correct the comment that says only `approve --plan` approves
a row (no behaviour change there).

### Acceptance
- [ ] New golden approve-once-record: first `new` after a mark writes the `approved` + `session` + `card` rows; a second card adds a `card` row only; a foreign session adds none and prints the § 2.1 step 5 line; `autonomy: standard` writes nothing; source `auto` approves no release step, source `plan` approves the ones present.
- [ ] `new`'s stdout is byte-unchanged; the record lands in the same board commit as the cards.
- [ ] `drift` stays clean with a record on the board.

## T-435 — a card counts as approved when its plan's approval is on record, whenever the card was filed and whether the owner is here or away
points 3 · risk high · landed e8a78513 (2026-12-12) · claimed 2026-12-12 → done 2026-12-13
files touched: kit/ops/lib/ownership.sh, ops/contracts/approve-once-amend-T-435.md, ops/tests/approve-once-covers.cmd, ops/tests/approve-once-covers.expected, ops/tests/plan-approval-gates.cmd, ops/tests/plan-approval-gates.expected

### Why
`plan_covers` is the one question every landing path asks (self_land, next_landable, land --express,
speed). Today it only accepts an `approved:` entry stamped on the card, so a card filed after
`approve --plan` ran is never covered. Teach it the plan record (contract § 3): a card listed in its
plan's record has every needed scope covered (merge for risk: high, need:<v> per needs:). Old stamped
entries keep working. Presence is not read. Teach `ask_approval_covers` the same, so the ready gate,
drift, next --do, the guard hook and rule_scan_path accept a protected path of a covered card. Read
the record file with your own awk (format in § 1) — do not call presence.sh helpers, so this card
builds beside T-434. Re-pin plan-approval-gates where its cases now pass through the record.

### Acceptance
- [ ] New golden approve-once-covers: record-listed risk: high + needs: [schema] card → rc 0; same card not listed → rc 1 with the § 3 reason; `autonomy: standard` → rc 1 `autonomy: standard`; a 7.3.1 stamped card → rc 0; a malformed record (bad line 1, bad slug) → treated as none; an `ask` scope of a listed card is accepted by ask_approval_covers.

## T-438 — a session can no longer end its turn on an approval question while the plan has work left; the Stop hook says to set that card aside and carry on
points 3 · risk high · landed 7ed8e079 (2026-12-12) · claimed 2026-12-12 → done 2026-12-12
files touched: kit/ops/hooks/handover-hook.sh, ops/contracts/approve-once.md, ops/tests/stop-approval.cmd, ops/tests/stop-approval.expected

### Why
Today a closing question with work left is bounced once, then let through ("ask again and you will
be let through"), so a chat that asks "may I merge T-3812?" twice stops the run. Contract § 6: an
approval question (the pinned pattern) is blocked on EVERY stop while `next` names build, integrate
or promote, with the pinned reason naming `defer --ask` as the way to set an uncovered card aside.
Other questions keep today's once-bounce; finish/tidy/wait/stop/resume are unchanged. Also change the
integrate hop's tail about risk: high cards (§ 6). Cheapest test first: the pattern match runs only
when `q=1`.

### Acceptance
- [ ] New golden stop-approval: "May I merge T-1?" with build left → blocked, twice in a row; "Which colour do you prefer?" → today's once-bounce; approval question at finish → allowed.
- [ ] stop-question, stop-away, handover-stop re-pinned only where the new reason or tail shows.

## T-439 — the plan gate lists exactly what the owner's yes covers - high-risk cards, schema, new dependencies, deletions, protected paths, outside steps and affected accounts
points 6 · risk normal · landed 8e00c4db (2026-12-12) · claimed 2026-12-12 → done 2026-12-12
files touched: kit/ops/lib/pulse.sh, kit/ops/lib/qa.sh, kit/ops/templates/TASK.md, ops/tests/approve-once-close.cmd, ops/tests/approve-once-close.expected, ops/tests/approve-once-list.cmd, ops/tests/approve-once-list.expected, ops/tests/finish-needs-you.cmd, ops/tests/finish-needs-you.expected, ops/tests/pulse-run.cmd, ops/tests/pulse-run.expected

### Why
The owner should see what his yes covers before he gives it. Add `preflight <slug> --covers
[<draft.md>…]` (a flag on a pre-approved command — contract § 5) whose body is the private helper
`_covers_list`, which finish (T-440) also calls. Drafts are read like `speed --plan` reads them, so the
planner can show the list before any card is filed. Add the optional `affects:` list to the task
template (no heading changes). Make preflight's `has no yes for` check count a card listed in its
plan's record as covered (read the record format of § 1 yourself; do not call presence.sh helpers).

### Acceptance
- [ ] New golden approve-once-list: board cards + one draft → the § 5 lines in order; no risky card → the single `nothing beyond ordinary code changes` line; rc 0; read-only (board ref unchanged).
- [ ] preflight without --covers is byte-unchanged for a board with no record (pulse-run).

## T-441 — the conductor and planner role files say one yes covers the plan - risk and needs set before the gate, the covered list shown, nothing asked mid-run
points 3 · risk normal · landed adf1f7e9 (2026-12-12) · claimed 2026-12-12 → done 2026-12-12
files touched: kit/ops/roles/CONDUCTOR.md, kit/ops/roles/PLANNER.md

### Why
The role files must say what the code now does (contract § 2, § 5, § 6). CONDUCTOR.md: drop the step
that tells the conductor to run `approve --plan` (line ~197) — `new` records the yes; a covered
risk: high card lands, it is no longer "still relayed" (~120, 171, 180-183, 203-205, 282-287,
330-335, 432-433); when approval came before cards existed, the first progress line after filing is
`preflight <slug> --covers`; never end a turn on an approval question — set an uncovered card aside
with `defer --ask`. PLANNER.md: set `risk:`, `needs:` and `affects:` on the drafts BEFORE the plan is
shown (~45, step 0), show `preflight <slug> --covers <drafts>` under the heading
`## What your yes covers` at the gate, and replace the "record it with approve" wording (~66-98) with
the record `new` writes. No markdown heading may change (api-kit pins headings).

### Acceptance
- [ ] Both files agree with kit/CLAUDE.md and BUILDER.md as T-442 leaves them (same terms: plan record, covered, set aside).

## T-442 — every other role file and the kit's CLAUDE.md, PROTOCOL.md and MANUAL.md say the same thing about one yes for the plan
points 3 · risk normal · landed 0cc328e2 (2026-12-12) · claimed 2026-12-12 → done 2026-12-12
files touched: kit/.claude/output-styles/polaris.md, kit/CLAUDE.md, kit/ops/MANUAL.md, kit/ops/PROTOCOL.md, kit/ops/dashboard.py, kit/ops/roles/BUILDER.md, kit/ops/roles/INIT.md, kit/ops/roles/INTEGRATOR.md, kit/ops/roles/SOLO.md, kit/ops/roles/TIDY.md

### Why
Today the kit contradicts itself: BUILDER.md says "risk: high tasks ALWAYS ask" (~42, 51, 87),
kit/CLAUDE.md says "never run approve yourself" (~91) and lists merging risk: high as stop-and-ask
(~95-103), PROTOCOL.md (~105), SOLO.md (~176-180, 204-211), INTEGRATOR.md, TIDY.md (~59, it runs
`approve --plan`), INIT.md and MANUAL.md describe the per-card yes. Make each say contract § 2-§ 8:
the plan's approval is recorded once by `new`, covers every card of the plan (merge, needs:, `ask`
paths) here or away, an uncovered card is set aside and listed at the close; keep "never run approve
yourself" true only for `ask` scopes outside a plan; `autonomy: standard` stays the opt-out. The
dashboard chip "RISK: HIGH — human approves merge" becomes "RISK: HIGH — reviewed, lands on the
plan's yes". Headings stay unchanged; you own api-kit.expected only in case one must change — say why.

### Acceptance
- [ ] grep over kit/ for "ALWAYS ask", "still relayed" and "human approves merge" finds nothing outside CHANGELOG history.

## T-443 — the review lib - a high-risk card's review is recorded round by round, and a card with a medium or worse finding open, a stale review or no review cannot pass the gate
points 8 · risk high · landed 5cc836c9 (2026-12-13) · claimed 2026-12-12 → done 2026-12-13
files touched: kit/ops/KEYS.tsv, kit/ops/lib/review.sh, ops/contracts/review-gate-amend-T-443.md, ops/tests/api-kit.cmd, ops/tests/api-kit.expected, ops/tests/review-record.cmd, ops/tests/review-record.expected

### Why
Part F replaces the owner's click on a high-risk merge with a separate reviewer. Every other card in
this wave asks one question - may this card land? - and needs one place that records a review and
answers it. This card builds that place as a NEW module, kit/ops/lib/review.sh, so it touches no
wave-1 file and starts now. It is not added to the loader list: callers load it with the one line in
contract § 0. Its golden sources kit/ops/lib/core.sh and review.sh directly in a fixture board (no
loader needed for the lib itself). Move a card review/ → active/ the way cmd_kickback does
(integrate.sh) - copy the mechanics, do not edit integrate.sh. KEYS.tsv gains three rows, scope repo,
so cfg's machine allowlist in core.sh does not change.

### Acceptance
- [ ] New golden review-record: a clean round; an open round (card to active/, Notes lines); set-aside at review_rounds (held: yes); round 2 refused when an earlier finding is not re-checked; --fixed refused with no negative-control note; refused from a feat/* branch and on a card not in review/; the gate's six reasons in order; a stale tree; an unreadable record fails closed; the approve review override; lows listed and filed once (a second call files nothing).
- [ ] doctor --fast green; keys-drift and cfg-layers unchanged (if a golden pins the KEYS rows or the absent-key list, own it or hand back naming it).

## T-444 — proof helpers - checks can run in a clean copy of the exact commit, the tested tree is recorded, a new failure is re-run alone once, and a check's last line can be printed
points 5 · risk normal · landed 95d88cfe (2026-12-12) · claimed 2026-12-12 → done 2026-12-12
files touched: kit/ops/lib/check.sh, kit/ops/lib/workspace.sh, ops/tests/check-parallel.cmd, ops/tests/check-parallel.expected, ops/tests/proof-copy.cmd, ops/tests/proof-copy.expected

### Why
Part H: on a real run, untracked local build files turned a close-out red on tests that pass in a
clean copy, and nothing proved that the tree that was tested is the tree that landed. This card builds
the shared machinery (contract § 8.1-8.3) that the seal (T-445) and finish (T-447) call:
_clean_copy_add / _clean_copy_drop beside wt_add in workspace.sh (a detached worktree under
.polaris/clean/<label>; the same commands on Windows Git Bash, macOS and Linux), _proof_stamp /
_proof_tested (.polaris/proof/tested.tsv), and in check.sh: _proof_retry (a new failure re-run once,
alone, under the heavy slot), _last_line, the re-run-alone of a golden that went red in a parallel
check batch, and check's root selection when started inside a clean copy. Reuse _check_run and
_check_timer for anything timed; never write a second timer. Every function is `_`-prefixed.

### Acceptance
- [ ] New golden proof-copy (hermetic fixture repo): an untracked file in the checkout is absent in the clean copy; drop removes the copy and its worktree entry; a leftover of the same label is replaced; _proof_stamp then _proof_tested returns the tree, rc 1 for an unknown scope or a red row; _proof_retry prints the green-alone line for a command that fails only on its first run and the red-again line for one that always fails; _last_line skips blank lines and cuts at 160; check started inside a copy uses the copy's ops/tests.
- [ ] Existing check goldens unchanged when nothing fails (the re-run-alone line appears only after a red golden).
