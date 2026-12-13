# Sprint 33 — One yes runs the plan (POLARIS 7.4.0, wave 1) (2026-12-12–)

## T-434 — the owner's plan approval is written down once, by the first card filed for the plan, and covers every card of that plan filed later in the same session
points 5 · risk high · landed 9e36876a (2026-12-13) · claimed 2026-12-12 → done 2026-12-13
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

## T-436 — approve --plan writes the plan record instead of stamping cards, a held card stays held, and a covered high-risk card lands at handoff here or away with no typed command
points 8 · risk high · landed 796fff51 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/MANUAL.md, kit/ops/lib/builder.sh, kit/ops/lib/ownership.sh, kit/ops/lib/selftest/history.sh, kit/ops/polaris, ops/tests/approve-once.cmd, ops/tests/approve-once.expected, ops/tests/away-yes.cmd, ops/tests/away-yes.expected, ops/tests/builder-cmds.cmd, ops/tests/builder-cmds.expected, ops/tests/plan-approval.cmd, ops/tests/plan-approval.expected, ops/tests/step-run.cmd, ops/tests/step-run.expected, ops/tests/yes-lands.cmd, ops/tests/yes-lands.expected

### Why
This is the Sonoba fix itself: a finished risk: high card with a migration sat unmerged although the
owner had approved the plan. `cmd_approve_plan` (builder.sh) stamps only the cards that exist when
it runs, and `_handoff_away_yes` stamps a card only when the session counts as away, and in auto mode
only for merge. Change approve --plan to write the plan record through T-434's `_plan_record_*`
helpers (§ 2.2) and stamp nothing; stop releasing `held: yes` cards on a plan approval; make the
handoff print one `approved:` line for a record-covered card whatever the presence (§ 4); change the
self_land refusal and the --hold lines (§ 4). Update the approve/preflight help text in kit/ops/polaris
and re-pin cli-help. Then the end-to-end golden proves the whole wave: no `approve` call, no prompt.
Depends on T-434 (the helpers) and T-435 (plan_covers reads the record) — real code dependencies,
which is why this is the one chain of two in the wave.

### Acceptance
- [ ] Golden approve-once: session mark → `new` files a plan's cards → later `new` files a risk: high card with needs: [schema] → claim, handoff → it lands with no `approve` call; the same with the mark in auto mode; a `held: yes` card stays in review/ after `approve --plan` runs again; `autonomy: standard` → the card is set aside with the § 4 line.
- [ ] `setup-narrow` stays green unchanged: no verb added, `approve` still not pre-approved.
- [ ] kit/ops/lib/selftest/history.sh expects the new self_land line.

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

## T-445 — landing asks the review gate, the reviewer records through audit --review, and the seal checks a clean copy and goes through only when the tree it merges is the tree that was tested
points 8 · risk high · landed f01453ae (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/core.sh, kit/ops/lib/integrate.sh, kit/ops/lib/selftest/history.sh, ops/RULES.tsv, ops/contracts/review-gate-amend-T-445.md, ops/tests/approve-once.cmd, ops/tests/approve-once.expected, ops/tests/away-yes.cmd, ops/tests/away-yes.expected, ops/tests/plan-approval-gates.cmd, ops/tests/plan-approval-gates.expected, ops/tests/review-land.cmd, ops/tests/review-land.expected, ops/tests/rules-health.expected, ops/tests/seal-bounded.cmd, ops/tests/seal-bounded.expected, ops/tests/wave-baseline.cmd, ops/tests/wave-baseline.expected, ops/tests/wave-check.cmd, ops/tests/wave-check.expected, ops/tests/yes-lands.cmd, ops/tests/yes-lands.expected

### Why
The review is only worth something if landing asks it. land and land --express (integrate.sh) ask
_review_gate after plan_covers and refuse with the § 4 line; audit --review is the reviewer's one
pre-approved way to record a round (body in the review lib, T-443). And the seal is where a wave
becomes base, so it must test exactly what it merges: _seal_wave_check runs in a clean copy (T-444's
helpers), the tested tree is stamped, and cmd_seal merges only on a match. Dependencies: T-434 is a
same-files dependency (it owns ops/RULES.tsv and rules-health.expected); T-443 and T-444 are code
dependencies (their files must be on the wave before this card's golden can run). A wave check with
no test: set, or depth none/look/ui, prints nothing new (byte-identical).

### Acceptance
- [ ] New golden review-land: land refused with a medium finding open, refused when the review is stale, allowed when clean; land --express the same; a normal-risk card unaffected; audit --review dispatches and audit without it is unchanged; seal stamps seal:<date> and refuses on a second tree mismatch; a waived seal runs the targeted checks and a red one keeps the wave open.
- [ ] RULES row for ops/board/reviews/ with who and why (rules-health re-pinned).

## T-446 — handing off a high-risk card asks for a separate reviewer and it waits in review/ until its review is clean; handoff prints the last line of every check it ran
points 5 · risk high · landed 37b80ff3 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/builder.sh, kit/ops/lib/ownership.sh, kit/ops/polaris, ops/tests/review-handoff.cmd, ops/tests/review-handoff.expected

### Why
At handoff a high-risk card must get its reviewer, not land. cmd_handoff stamps review: pending <n>
and prints the § 3.1 line; self_land, after plan_covers passes and before the lease, asks
_review_gate and prints the wait line instead of landing. cmd_approve accepts the owner's scope
`review` on a risk: high card (§ 4.1) - approve stays owner-only and refused on feat/*. Handoff
prints one `check:` line per verify line it ran (§ 8.3-8.4); do it in _run_verify_list
(ownership.sh) only when handoff calls it, so verify and run-verify stay byte-unchanged. Help text
in kit/ops/polaris gains audit --review, approve <ID> review and qa --clean/--ref/--label (T-447
implements qa's flags - a contract-only dependency). Dependencies: T-435 and T-436 are same-files
(ownership.sh; builder.sh, kit/ops/polaris, cli-help.expected); T-443 is a code dependency.
Search the goldens that run handoff with verify lines in their fixtures: the new check lines move
them - own each one you must re-pin, or hand back naming it.

### Acceptance
- [ ] New golden review-handoff: a high-risk handoff stamps review: pending 1 and prints the § 3.1 line; self_land does not land it and prints the wait line; after a clean review recorded in the fixture it lands; a normal card's handoff is byte-unchanged except the check lines; approve <ID> review accepted on a high card and refused on a normal card; handoff prints check: verify[1] — rc 0 — <last line>.
- [ ] approve-once and yes-lands still green (wave 1's high-risk landing now also needs a clean review in those fixtures: add it to the fixture, never weaken the gate).

## T-448 — next names the reviewer when a high-risk card waits for one, and the Stop hook keeps a session on it - never the session that just handed that card off
points 3 · risk high · landed 2bbaf6ca (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/hooks/handover-hook.sh, kit/ops/lib/handover.sh, ops/contracts/approve-once-amend-T-448.md, ops/tests/review-next.cmd, ops/tests/review-next.expected, ops/tests/stop-approval.cmd, ops/tests/stop-approval.expected

### Why
With no subagent tool, the board must hand the review to another session (contract § 5). next_route
gains row 0.5 `review <ID>` for a gated review/ card waiting for a reviewer, skipping a card whose
worktree holds the caller (row 0's folding); next_landable gains NX_REV_REVIEW so a gated card that
fails the gate is not landable; next_brief maps review to REVIEWER. The Stop hook adds `review` to
the verbs it acts on, with the § 5.2 block line - but never in the session whose latest completion
event is its own handoff of that card. Dependencies: T-438 is same-files (it owns
handover-hook.sh and the stop goldens); T-443 is a code dependency. handover-stop and stop-approval
are T-438's goldens: they must stay green unchanged.

### Acceptance
- [ ] New golden review-next: next prints review <ID> and its note for a waiting gated card; a builder standing in that card's worktree is not sent there; a clean-reviewed card routes to integrate; a set-aside (held) card is skipped; the anchor prints role REVIEWER; the Stop hook blocks on review <ID> with the § 5.2 line, and lets the stop through right after this session's own handoff of that card.

## T-449 — the planner and conductor role files and the task template say how the review gate runs - the reviewer spawned at each high-risk handoff, the security list and security read for sign-in cards, the early full run
points 3 · risk normal · landed 781bff52 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/roles/CONDUCTOR.md, kit/ops/roles/PLANNER.md, kit/ops/templates/TASK.md

### Why
The machinery only runs if the role files tell the conductor and planner to use it. CONDUCTOR.md:
at each risk: high handoff spawn one REVIEWER subagent beside the other lanes (model and effort from
route --role REVIEWER), relay nothing into its verdict, and when the plan's widest card lands start
the early full run (contract § 8.2) and collect it later; a set-aside card never stops the run.
PLANNER.md: put the § 7 security acceptance list in every sign-in, account, permission, session,
token or rate-limit card, get a REVIEWER's security read of the contract before filing it, and give
every risk: high card its own short security list. TASK.md: the commented `## Security acceptance`
section with the rule, and the `review:` scalar described as written by POLARIS only. Edit prose
inside existing sections: add NO markdown heading to the role files (api-kit pins headings; the
template's new section is a comment, not a heading). Dependencies: T-441 and T-439 are same-files
(they own the two role files and the template).

### Acceptance
- [ ] The four grep lines find their text; api-kit and doc-refs unchanged.

## T-450 — the REVIEWER role exists, route answers for it, and every other role file and the kit's own docs say a high-risk card lands on a clean separate review instead of the owner's click
points 5 · risk normal · landed 82b705b0 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/CLAUDE.md, kit/ops/MANUAL.md, kit/ops/PROTOCOL.md, kit/ops/lib/route.sh, kit/ops/roles/BUILDER.md, kit/ops/roles/INTEGRATOR.md, kit/ops/roles/REVIEWER.md, kit/ops/roles/SOLO.md, ops/tests/api-kit.expected, ops/tests/route-reviewer.cmd, ops/tests/route-reviewer.expected

### Why
A REVIEWER needs a role file to be told what it is (contract § 2): one context, read-only on code,
runs from the primary checkout, reads with audit <ID> --review --show, re-checks every earlier
finding by name, records exactly one round with audit <ID> --review, never records a verdict it was
told in a message, never edits a file, never lands; for a sign-in card it checks the security list
and the security-read note. route.sh: REVIEWER joins the strong arm. BUILDER.md: fix a review
finding with a negative control and write the `negative control: <FID>` note before handing off
again. INTEGRATOR.md and SOLO.md: a high-risk card lands on a clean review (land refuses otherwise).
kit/CLAUDE.md (invariant 9), PROTOCOL.md and MANUAL.md say the same in one line each, and MANUAL.md
documents audit --review and approve <ID> review. api-kit is re-pinned for REVIEWER.md's headings
only. Dependency: T-442 is same-files (it owns these docs and api-kit.expected).

### Acceptance
- [ ] New golden route-reviewer: route --role REVIEWER prints strong with its notes; role REVIEWER serves the file; route-tier unchanged.
- [ ] api-kit re-pinned for REVIEWER.md headings and nothing else.

## T-453 — the close runs its suite in a clean copy and releases only the tested tree; it lists low review findings and files them as cards, and names every card its review set aside; its covered list names only this run's plans
points 8 · risk high · landed 1a841a5a (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/KEYS.tsv, kit/ops/lib/qa.sh, kit/ops/lib/review.sh, kit/ops/lib/selftest/remote.sh, ops/contracts/review-gate-amend-T-453.md, ops/tests/approve-once-close.cmd, ops/tests/approve-once-close.expected, ops/tests/review-finish.cmd, ops/tests/review-finish.expected

### Why
finish is the last proof before release steps run, so it must test exactly what is released and
report what the reviewers left. qa (qa.sh) gains --clean/--ref/--label using T-444's clean-copy and
tested-tree helpers; finish compares base's tree with the tested tree before any release step. The
close lists open low findings and files each as one backlog card through T-443's _review_file_lows
(straight into backlog/, never through new, so no plan record is written for it), and names each
set-aside card with the § 6 line and the owner's remedy. Contract § 13.2: approve-once § 6's
`this run's yes covered:` block names only plans whose record holds a row bound to the current
session id (today's date with no session id) - records are never pruned, so the literal reading would
list every plan ever approved. The early full run on the widest card uses
the same qa flags (conductor procedure, T-449). Dependencies: T-439 is same-files (it owns qa.sh);
T-443 and T-444 are code dependencies. finish-needs-you and finish-parked are T-439's goldens: run
them; if this card moves them, own them after T-439 lands or hand back naming them.

### Acceptance
- [ ] New golden review-finish: a fixture run's suite prints the clean-copy line and a check line, stamps finish; a base moved after the suite → refusal, rc 1, no release step run; two open lows listed and filed as backlog cards, a second finish files nothing; a set-aside card gets the § 6 line instead of the held line; proof_copy: inplace prints nothing new; the covered block lists a plan whose record has a row for the current session and omits an older plan's record, and with no matching record prints no heading.

## T-454 — the write guard - a Write, Edit or NotebookEdit into the review guard's builder record or the presence hook's approval mark folder is refused, on both install kinds
points 3 · risk high · landed 6f00d9df (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/hooks/ownership-guard.sh, ops/tests/ownership-primary.cmd, ops/tests/ownership-primary.expected, ops/tests/write-guard.cmd, ops/tests/write-guard.expected

### Why
T-452's review guard refuses shell writes into `.polaris/agents/` and the presence state folder, but
it sees only Bash and PowerShell calls; a Write or Edit tool call could still forge the builder record
or the session's approval mark (T-452's amendment § 4 names the gap - read it with
`git show feat/T-452:ops/contracts/review-gate-amend-T-452.md`). Build contract § 14 in
kit/ops/hooks/ownership-guard.sh, the guard every Write/Edit/MultiEdit/NotebookEdit already reaches on
both install kinds (per-project as the registered hook; joined installs through dispatch.sh, which
execs it). Path folding is builtins only - the guard already pays its one `cat` fork; add none (golden
hook-budget). Print nothing when the check does not refuse; every other path goes on to the existing
gates unchanged. Dependency: T-452 is same-files (it owns hook-budget and hook-dispatch, and
dispatch.sh, which this card should not need to edit - if it does, hand back naming it).
ownership-primary is run and re-pinned only if it moves, with the reason.

### Acceptance
- [ ] New golden write-guard, through both ownership-guard.sh and dispatch.sh: a Write into each folder refused with its exact line; an Edit and a NotebookEdit into each refused; a Write beside each folder allowed; a prefix-only path (.polaris/agents-old/x, polaris/model-state2/x) allowed; `a/../.polaris/agents/T-1.tsv`, a backslash spelling, a /c/ spelling and a mixed-case Model-State path refused; a relative path resolved against cwd into a folder refused; an ordinary path gives no output from this check.

## T-460 — drift flags a dependency between cards that share no file and two open cards owning one test file, and a quoted verify line is refused when a card is filed and flagged at the ready gate
points 6 · risk normal · landed b1aab2bb (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/author.sh, kit/ops/lib/drift.sh, ops/tests/drift-deps.cmd, ops/tests/drift-deps.expected, ops/tests/drift-lanes.cmd, ops/tests/drift-lanes.expected, ops/tests/new-task.cmd, ops/tests/new-task.expected, ops/tests/pack-named-tests.cmd, ops/tests/pack-named-tests.expected

### Why
Finish time is set by the longest chain, and a `depends_on` between two cards that share no file
makes a card wait for nothing more than a data shape (ARC sign-in, mass-resolve). Two open cards
owning one test file land one at a time. Two cards were blocked on 2026-12-07 because their verify
lines were written in quotes. drift now says so for the first two (advisories, contract § 2.1, § 2.2),
and a quoted verify line is refused when `new` files the card and flagged by drift's ready gate
(§ 2.3, § 3.1), each printing the unquoted form. `new`'s reach block also says which line of a golden
is at stake and how to resolve it (§ 3.2), because three builders stopped in their first minute
today on goldens the planner had not given them.

Dependencies: T-434 is same-files (it owns author.sh and new-task.* and is in review now).
new-task.* gains the advisory in its second drift run (a filed card depends on a preset card with no
shared file) and is the surface test of author.sh, so it is owned here; pack-named-tests runs `new`
and pins the reach block.

### Acceptance
- [ ] drift prints both advisories exactly as § 2.1 and § 2.2; `drift --strict` rc is unchanged by them.
- [ ] A ready card with a quoted verify item gets the § 2.3 READY GATE finding; `new` refuses such a draft with the § 3.1 line and writes nothing.
- [ ] The reach block's test lines carry ` — line <l>: <text>` and the resolve line follows the block.
- [ ] drift-lanes pins every line above; drift-deps, new-task and pack-named-tests re-pinned with the 7.4.0 header.

## T-461 — speed --plan prints the card map - each card, each dependency marked same-files or contract-only, and the longest chain; heal's model line says Haiku never runs; the kit's agent lists name the reviewer file
points 5 · risk normal · landed a08b4cdc (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/admin.sh, ops/tests/agent-lists.cmd, ops/tests/agent-lists.expected, ops/tests/card-map.cmd, ops/tests/card-map.expected, ops/tests/heal-design.cmd, ops/tests/heal-design.expected, ops/tests/heal-model-line.cmd, ops/tests/heal-model-line.expected, ops/tests/speed-plan.cmd, ops/tests/speed-plan.expected, ops/tests/update-pending.cmd

### Why
ARC sign-in took 3 h 01 min against its own 5.3 h projection because the plan was read by lane
count, not by its longest chain. `speed --plan <slug>` now prints the card map (contract § 1): each
card, each dependency marked same-files or contract-only, and the longest chain, so the planner's
report shows what really sets the finish time. Two smaller admin.sh changes ride here because this
card is the one owner of admin.sh in the wave: heal's model line stops promising a job runner that
no longer ships (§ 7, Heal), and the kit's agent lists - the kit-pending footprint and uninstall -
name wave 2's new polaris-reviewer.md in place of the dropped polaris-runner.md (§ 7, agent lists;
the coordinator's addition).

Dependencies: T-452 is contract-only - it creates kit/.claude/agents/polaris-reviewer.md, which the
lists and agent-lists name; kept in depends_on at the coordinator's request so the lists never name
a file the kit does not ship. drift § 2.1 will advise on it; that is expected.

### Acceptance
- [ ] speed --plan prints the § 1 block on every rc 0 path, after today's lines; ties and cycles follow § 1.
- [ ] heal rewrites today's exact model line to the new one and appends the new one to a repo without the section.
- [ ] _kit_footprint_paths and uninstall name polaris-reviewer.md, not polaris-runner.md; agent-lists has one case per list.
- [ ] card-map and agent-lists pin the above; speed-plan, heal-model-line, heal-design and update-pending re-pinned with the 7.4.0 header.

## T-462 — handoff refuses while old words a card changed are still in files it does not own, and refuses a new CLI command that bootstrap.py neither pre-approves nor excludes
points 9 · risk high · landed 6f130780 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/bootstrap.py, kit/ops/lib/builder.sh, kit/ops/polaris, ops/contracts/faster-lanes-amend-T-462.md, ops/tests/handoff-words.cmd, ops/tests/handoff-words.expected, ops/tests/review-handoff.cmd, ops/tests/review-handoff.expected, ops/tests/setup-narrow.cmd, ops/tests/setup-narrow.expected

### Why
Two close-outs of about 17 minutes each were lost on 2026-12-12 (T-431, T-432) because a card changed
a printed line that a golden elsewhere still pinned, and an old word cost ARC's early wave-1 PR. The
setup-narrow golden caught a new command with no pre-approval decision only at the close-out.
handoff now catches both on the card's own branch, before the card leaves active/ (contract § 4,
§ 5): it searches the repo for the old words the card removed and lists every file outside the card
that still holds them, refusing until each is owned or acknowledged with --ack-old; and it refuses a
new dispatch arm in kit/ops/polaris that kit/ops/bootstrap.py does not name in _NARROW_VERBS or the
new _NARROW_EXCLUDED tuple. The tuple is data only: setup writes byte-identical settings.

Dependencies: T-446 is same-files (it owns builder.sh, kit/ops/polaris and cli-help.expected, and
itself waits on T-436). This is the plan's longest chain: T-434 → T-436 → T-446 → T-462.
If the harness refuses an edit to kit/ops/bootstrap.py (it refused a different one from a subagent
in 2026-10), hand back with the refusal text; do not reword around it.

### Acceptance
- [ ] handoff-words pins: a removed printed line still in an unowned golden → the § 4 refusal; --ack-old clears it and the Notes line is written; a moved phrase is not listed; no phrase → silent.
- [ ] handoff-words pins: a new arm in a fixture kit/ops/polaris not named in bootstrap.py → the § 5 refusal; named in either tuple → passes.
- [ ] cli-help re-pinned (handoff usage and the watch line) with the 7.4.0 header.

## T-463 — the plan gate shows the two settings a run cannot change later - preflight --covers ends with the autonomy line and the lane cap line
points 2 · risk normal · landed e2d212b1 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/pulse.sh, ops/tests/approve-once-list.cmd, ops/tests/approve-once-list.expected, ops/tests/covers-settings.cmd, ops/tests/covers-settings.expected, ops/tests/pulse-run.cmd, ops/tests/pulse-run.expected

### Why
A relayed word could not change autonomy or the lane cap mid-run, so the owner must see both before
the one yes. `preflight <slug> --covers` (the plan gate's list) now always ends with two lines, the
effective autonomy and the lane cap fleet --cap prints (contract § 8).

Dependencies: T-439 is same-files (pulse.sh; done). pulse-run is pulse.sh's surface test, so it must
move with this change: add one case there. approve-once-list pins the --covers output.

### Acceptance
- [ ] The two § 8 lines follow the last `- ` line in every --covers output, the nothing line included.
- [ ] covers-settings pins them for autonomy unset/standard and autolaunch_max unset/3/max; approve-once-list and pulse-run re-pinned with the 7.4.0 header.

## T-464 — one collect command for long jobs - bg wait with no flag waits up to the tool's time budget, and watch's still-running line drops its --max
points 2 · risk normal · landed 1f9ba523 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/bg.sh, kit/ops/lib/progress.sh, ops/tests/beat-watch.cmd, ops/tests/beat-watch.expected, ops/tests/bg-collect.cmd, ops/tests/bg-collect.expected

### Why
Agents looped on `bg wait --max 120` in chunks, and the job-watcher helper meant to do the waiting
reported 0 times in 3 tries. A long wait becomes one call: `bg wait <name>` with no flag waits up to
540 s (the harness's 600 s cap less a margin) before the same resumable line, and watch's
still-running line names the plain command (contract § 6). POLARIS_BG_WAIT_MAX lets the golden prove
the default without waiting.

No dependencies: bg.sh and progress.sh have no other open owner. beat-watch is progress.sh's surface
test and pins watch's line.

### Acceptance
- [ ] bg wait with no flag uses 540 s (POLARIS_BG_WAIT_MAX overrides, digits only); --max and --done unchanged.
- [ ] watch prints `still running — bash ops/polaris bg wait <n>`; bg-collect pins both; beat-watch re-pinned with the 7.4.0 header.

## T-465 — the job-watcher helper is dropped - its agent file goes, model-guard loses its Haiku hole, route and the Stop hook name the one collect command, its two settings are marked retired
points 8 · risk high · landed 8aef5398 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/.claude/agents/polaris-runner.md, kit/ops/KEYS.tsv, kit/ops/hooks/handover-hook.sh, kit/ops/hooks/model-guard.sh, kit/ops/install.sh, kit/ops/lib/route.sh, ops/tests/collect-one.cmd, ops/tests/collect-one.expected, ops/tests/handover-stop.cmd, ops/tests/handover-stop.expected, ops/tests/model-guard-v2.cmd, ops/tests/model-guard-v2.expected, ops/tests/route-tier.cmd, ops/tests/route-tier.expected, ops/tests/runner-path.cmd, ops/tests/runner-path.expected, ops/tests/update-arms.cmd, ops/tests/update-arms.expected

### Why
The job-watcher helper (agent polaris-runner, on Haiku) reported 0 times in 3 tries on 2026-12-07,
and the owner chose to drop it: one `bg wait <name>` call (T-464) replaces it. This card removes the
helper and every live mention (contract § 7): the agent file, the model-guard allowance that let
exactly that agent run Haiku (a hole with nothing behind it once the file is gone), route's
`agent: polaris-runner` line, the `--max` chunks in the Stop hook's collect texts, and the two
settings' descriptions. install.sh removes a stale runner file from older installs at their next
update. History (CHANGELOG, docs, contracts) keeps its mentions; admin.sh's agent lists are T-461's.

Dependencies, all same-files: T-443 (KEYS.tsv), T-448 (handover-hook.sh), T-450 (route.sh). A chain
of three because route.sh, the Stop hook and the settings file each have one wave-2 owner.

### Acceptance
- [ ] collect-one pins § 7's route lines, the model-guard refusal, the missing agent file and install's stale-file removal; runner-path deleted.
- [ ] route-tier, model-guard-v2, handover-stop and update-arms re-pinned with the 7.4.0 header.

## T-466 — the planner and conductor role files plan by the longest chain - card map in the report, one test file per card, golden warnings resolved, first wave released at once, warm builders continued, every brief ends with report-before-turns-run-out
points 5 · risk normal · landed 283742db (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/roles/CONDUCTOR.md, kit/ops/roles/PLANNER.md, ops/tests/role-wording-plan.cmd, ops/tests/role-wording-plan.expected

### Why
The machinery only speeds a run if the role files use it. PLANNER.md and CONDUCTOR.md take the
§ 9 sentences verbatim: the planner's report prints the card map from speed --plan, a data-shape
dependency goes on the contract, every card has its own test file, every line of new's reach block
is resolved, the planner asks whether a feature is staying before hardening it, wave 1 is filed and
released while the rest is planned; the conductor continues a warm builder into its next chain card,
ends every spawn brief with "Deliver your report before your turns run out, and name any job still
running.", shows preflight --covers whole (with autonomy and the lane cap), and replaces the
job-runner paragraph and every chunked --max 120 wait with one bg wait call.

Dependencies: T-449 is same-files (it owns both role files). Contract-only seams: what T-461, T-463,
T-464 and T-465 build, as pinned in the contract - no depends_on.

### Acceptance
- [ ] role-wording-plan greps every § 9 sentence for the two files and finds none of: --max 120, --max 540, polaris-runner, route --role RUNNER.
- [ ] No heading added or changed; doc-refs green.

## T-467 — the builder, solo and integrator role files and PROTOCOL say to search for old wording before handoff, to decide a new command in bootstrap.py, and to collect a long job with one bg wait call
points 3 · risk normal · landed 836efecc (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/PROTOCOL.md, kit/ops/roles/BUILDER.md, kit/ops/roles/INTEGRATOR.md, kit/ops/roles/SOLO.md, ops/tests/role-wording-build.cmd, ops/tests/role-wording-build.expected

### Why
Builders meet handoff's two new refusals (T-462) and the one collect command (T-464); their role
files should say so before they hit them. BUILDER.md (and SOLO.md and INTEGRATOR.md where they
describe handoff) take the two § 9 sentences; all four files replace the chunked --max 120 and
--max 540 waits with one bg wait call; PROTOCOL.md's LONG COMMANDS table loses its runner rows for
the one § 9 row. The voice rows plain-voice pins are untouched.

Dependencies: T-450 is same-files (it owns all four files). Contract-only seams: T-462, T-464, T-465.

### Acceptance
- [ ] role-wording-build greps every § 9 sentence and finds none of: --max 120, --max 540, polaris-runner, route --role RUNNER, in the four files.
- [ ] No heading added or changed; doc-refs and plain-voice green.

## T-470 — a fix card for an open wave is cut from the wave tip, and one helper names every slug that shares an approval
points 3 · risk normal · landed b6e235fd (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/core.sh, kit/ops/lib/presence.sh, ops/tests/fix-and-plan-set.cmd, ops/tests/fix-and-plan-set.expected, ops/tests/wave-fix-claim.cmd, ops/tests/wave-fix-claim.expected

### Why
Two building blocks other cards of this wave use (contract § 2 and § 6). A card with fixes: naming a card landed on the open wave is cut from the wave tip at claim, so a fix for an unsealed wave needs no depends_on and cannot deadlock with the seal. _plan_set <slug> (presence.sh, beside the record helpers) lists every slug whose approval record carries the same approved epoch and source - one approved plan filed under several slugs - so drain and approve can treat them as one run. No dependencies: core.sh and presence.sh have no open owner. wave-fix-claim pins today's cut rule and gains the fixes: case.

### Acceptance
- [ ] a fixes: card is cut from the wave tip and recorded in branch.feat/<ID>.polaris-cut, an unrelated card is not
- [ ] _plan_set prints the sorted set for two records with one approval, nothing for an invalid record
- [ ] fix-and-plan-set pins both and wave-fix-claim is re-pinned with the 7.4.0 header

## T-471 — landing takes a card's current tip when an older version landed, a fix card must land before the seal, a wave can be undone, sync closes every landed card, done runs twice safely, amend takes a ready card
points 9 · risk high · landed 322a409b (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/integrate.sh, ops/contracts/no-dead-ends-amend-T-471.md, ops/tests/land-dead-ends.cmd, ops/tests/land-dead-ends.expected, ops/tests/landed-content.cmd, ops/tests/landed-content.expected

### Why
Five landing dead ends from part 4 of the lessons file and this run (contract § 1 to § 5): land skipped a card's newer tip because an older version with the same ID had landed; a fix card for an unsealed wave deadlocked with the seal; a wave branch could not be undone; nine done runs had to be typed one by one after a PR merge, and a second done on a finished card failed; amend refused an unclaimed ready card, so the conductor waited for a claim. Dependencies: T-445 is same-files (integrate.sh). The help lines for seal --undo are T-472's (kit/ops/polaris), a contract-only seam. landed-content pins the already-landed line.

### Acceptance
- [ ] every § 1 line, the update commit with (update) and its Landed-from trailer
- [ ] the § 2 seal refusal, not waived by --no-check
- [ ] the § 3 lines and the renamed branch kept
- [ ] § 4's done skip and sync lines
- [ ] § 5's amend line, and amend works on a ready card
- [ ] land-dead-ends pins all of it, landed-content re-pinned with the 7.4.0 header

## T-472 — approve --plan acts only on its own slug and joins a slug that shares the approval, grant takes a ready card, note --plan files a plan fact, the help text is current
points 7 · risk high · landed 81e475c6 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/builder.sh, kit/ops/lib/selftest/board.sh, kit/ops/polaris, ops/tests/plan-set-approve.cmd, ops/tests/plan-set-approve.expected

### Why
Tonight one approved plan was filed under several slugs, one per wave, and approve --plan <other> both switched the run's plan and landed held cards of that other slug, so lanes of different waves waited on each other. approve --plan now acts only on its own slug's cards and, when the slug shares the run plan's approval (_plan_set, T-470), joins it instead of switching (contract § 6). grant takes a ready card so the conductor need not wait for a claim (§ 5). note --plan <slug> -m records a plan fact as a note-only card (§ 16, built by T-474's new) - this is the plan's log --plan, without a new command. The help text gets the bg wait default of 540 and the new flags of this wave (§ 18). Dependencies: T-462 is same-files (builder.sh, kit/ops/polaris, cli-help.expected); T-470 (_plan_set) and T-474 (note-only cards in new) are behaviour this card calls. builder-cmds and away-yes pin approve --plan's line.

### Acceptance
- [ ] § 6's two approve lines, and held cards of another slug stay held
- [ ] § 5's grant line, grant on a ready card keeps disjointness
- [ ] note --plan files a done/ note card with new's line
- [ ] § 18 help text
- [ ] plan-set-approve pins it all, cli-help, builder-cmds and away-yes re-pinned with the 7.4.0 header

## T-473 — drain takes every slug of the run's approved plan, the next approved plan starts while the first waits for its PR, and the anchor names the conductor when its subagents hold the locks
points 7 · risk high · landed eb602e86 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/handover.sh, ops/tests/drain-default.cmd, ops/tests/drain-default.expected, ops/tests/drain-plan-set.cmd, ops/tests/drain-plan-set.expected, ops/tests/request-scope.cmd, ops/tests/request-scope.expected

### Why
drain: plan promoted only one slug, so a plan filed under several slugs ran one wave at a time, and a second approved plan sat behind the first while the first only waited for its PR merge. After a context reset a conductor whose subagents held the locks was told it was a BUILDER. Contract § 6, § 7 and § 8 fix all three in next (handover.sh). Dependencies: T-448 is same-files (handover.sh); T-470 provides _plan_set, behaviour this card calls. drain-default and request-scope pin today's drain lines.

### Acceptance
- [ ] a card of another slug of the same approval is picked and promoted, a foreign slug still is not
- [ ] the § 7 note and the run-plan write when only the PR is left
- [ ] § 8 role CONDUCTOR with an agent id, BUILDER without
- [ ] drain-plan-set pins it all, drain-default and request-scope re-pinned with the 7.4.0 header

## T-474 — new fixes the approval record's two low findings, assigns ids to placeholder drafts, and files a note-only card for a plan fact
points 5 · risk high · landed 4394c1cd (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/author.sh, kit/ops/lib/core.sh, kit/ops/lib/knowledge.sh, ops/tests/approve-once-record.cmd, ops/tests/approve-once-record.expected, ops/tests/flow-solo.cmd, ops/tests/flow-solo.expected, ops/tests/new-note-card.cmd, ops/tests/new-note-card.expected, ops/tests/new-task.cmd, ops/tests/new-task.expected

### Why
Three changes to new (author.sh). The approval record's two low review findings (contract § 14): no #spent line when every card of the call was refused by checks 2 to 5 or was a follow-up of an already-bound plan, and a session mark dated over 300 s ahead is no mark. Drafts with placeholder ids such as T-NEW or T-000 were refused; new now assigns them an id (§ 15). A plan fact with no files had no home; a type: note draft with a plan and no files is filed straight to done/ (§ 16), which T-472's note --plan uses. Dependencies: T-460 is same-files (author.sh, new-task.*). new-task is author.sh's surface test; approve-once-record pins the record and #spent.

### Acceptance
- [ ] § 14 both findings, each with a case
- [ ] § 15 placeholders assigned, other bad ids still refused
- [ ] § 16 a note draft goes to done/ with its line and is never claimable
- [ ] new-note-card pins it all, new-task and approve-once-record re-pinned with the 7.4.0 header

## T-475 — finish --plan closes one plan - its own ship branch ship/<slug>, other plans' cards ignored, and one living PR text kept up to date
points 5 · risk high · landed da639d3c (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/qa.sh, ops/contracts/no-dead-ends-amend-T-475.md, ops/tests/decision-close.cmd, ops/tests/finish-plan.cmd, ops/tests/finish-plan.expected, ops/tests/pr-one-link.cmd, ops/tests/pr-one-link.expected

### Why
Under publish: pr one plan ended with two ship branches and two PR descriptions, and a close-out would have pushed onto another plan's open ship branch. finish now takes --plan <slug> (else the run's bound plan): the ship branch is ship/<slug>, only that branch is reused, other plans' open cards do not hold the close, and one PR text per plan is rewritten each finish and pushed to the PR with gh when it can (contract § 9). Dependencies: T-453 is same-files (qa.sh); T-470's _plan_set is behaviour. pr-one-link pins the ship branch and link today.

### Acceptance
- [ ] ship/<slug> is created and reused, another ship/* never touched
- [ ] the other-plans line and the plan-only checks with --plan
- [ ] .polaris/pr/<slug>.md written as § 9 says, both gh lines (a fake gh on PATH in the golden)
- [ ] finish-plan pins it all, pr-one-link re-pinned with the 7.4.0 header

## T-476 — test-map rows carry their own command and can be removed, the leftover-branch finding says when nothing is lost, and rules health in a worktree reads the worktree's own file
points 5 · risk high · landed 70df1f54 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/drift.sh, kit/ops/lib/qa.sh, kit/ops/lib/selftest/policy.sh, ops/contracts/no-dead-ends-amend-T-476.md, ops/tests/drift-dead-ends.cmd, ops/tests/drift-dead-ends.expected, ops/tests/drift-deps.cmd, ops/tests/qa-stamp.cmd, ops/tests/surfaces-scaffold.cmd, ops/tests/surfaces-scaffold.expected

### Why
Three drift.sh fixes (contract § 10 to § 12). A project's test map ran the wrong runner on a folder because its rows carried no command, and a stale row could not be removed by any command. A leftover feat branch whose every change was already in main read as diverged, so someone had to investigate. A card that adds an ops/RULES.tsv row could not prove rules health from its worktree, because the check read the primary's file. Dependencies: T-460 is same-files (drift.sh, drift-deps.*). drift-deps and qa-stamp pin the CRUFT lines; surfaces-scaffold pins --apply's rows.

### Acceptance
- [ ] scaffold rows carry their command
- [ ] the § 10 remove lines and advisory
- [ ] the § 11 finding for a fully-applied branch, CRUFT diverged kept for real divergence
- [ ] the § 12 line and the worktree's file read, enforcement unchanged
- [ ] drift-dead-ends pins it all, drift-deps, qa-stamp and surfaces-scaffold re-pinned with the 7.4.0 header

## T-477 — audit --review --show marks the card as being reviewed, and the review lib reads a card's last Notes section
points 2 · risk high · landed 4316afb4 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/review.sh, ops/tests/review-mark.cmd, ops/tests/review-mark.expected, ops/tests/review-record.cmd, ops/tests/review-record.expected

### Why
A conductor that had already spawned a reviewer was told to spawn one again, because only the Stop hook wrote the being-reviewed mark of T-448's amendment. The reviewer's own first command, audit <ID> --review --show, now writes it too (contract § 13). _review_nc read the first ## Notes heading of a card that had two, so a negative control in the later one was missed; it reads the last. Dependencies (behaviour): T-448 defines and reads the mark; T-445 lands on the review gate this lib serves. review-record pins the negative-control check.

### Acceptance
- [ ] --show writes the mark line, its output unchanged
- [ ] _review_nc finds a control in the last Notes section only
- [ ] review-mark pins both, review-record re-pinned with the 7.4.0 header

## T-478 — the picture check compares a card against its own base, not against main with the wave's other cards in it
points 2 · risk normal · landed bd238e6b (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/visual.sh, ops/tests/shots-base.cmd, ops/tests/shots-base.expected, ops/tests/shots-gallery.cmd, ops/tests/shots-gallery.expected

### Why
On a wave with siblings the picture check counted the siblings' files, because it diffed main...HEAD; a card cut from the wave tip asked for pictures of screens it never touched. It now diffs against the card's recorded cut point, else the merge base with BASE (contract § 19). No dependencies: visual.sh has no open owner. shots-gallery is visual.sh's surface test and gains a case.

### Acceptance
- [ ] a card cut from a wave with a visual sibling is not asked for pictures
- [ ] the printed lines are unchanged
- [ ] shots-base pins it, shots-gallery re-pinned with the 7.4.0 header

## T-479 — reap ignores jobs that already ended
points 2 · risk normal · landed 3a78b672 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/bgwatch.sh, ops/tests/bg-budget.cmd, ops/tests/reap-ended.cmd, ops/tests/reap-ended.expected, ops/tests/reap.cmd

### Why
reap --dry-run proposed killing processes of jobs that ended months ago, whose pids had since been reused. A job whose record shows it ended (an rc file or an end file) is never proposed or killed (contract § 19). No dependencies: bgwatch.sh has no open owner. bg-budget is its surface test; reap pins the reaper.

### Acceptance
- [ ] an ended job is never listed or killed, a live job past budget still is
- [ ] reap-ended pins it, bg-budget and reap re-pinned with the 7.4.0 header

## T-480 — the kit's PowerShell files are plain ASCII, and two lines still describing chunked waits are brought up to date
points 1 · risk high · landed e289095e (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/hooks/awake-press.ps1, kit/ops/roles/TIDY.md, ops/CONVENTIONS.md, ops/tests/ps1-ascii.cmd, ops/tests/ps1-ascii.expected

### Why
A project's own test failed on the kit's awake-press.ps1, which carries 4 lines with non-ASCII characters (dashes in comments); Windows PowerShell 5.1 can misread a file like that. Every tracked kit .ps1 becomes plain ASCII and a new golden keeps it so (contract § 17). Two lines still describe the chunked wait that T-464 replaced: kit/ops/roles/TIDY.md about line 87 and ops/CONVENTIONS.md about line 56. No dependencies: no open card owns these files. Risk high only because awake-press.ps1 sits in the hooks folder: the change is to comment characters.

### Acceptance
- [ ] ps1-ascii lists every tracked kit/**/*.ps1 and finds no non-ASCII byte
- [ ] the TIDY.md and CONVENTIONS.md lines say one bg wait call
- [ ] awake-press.ps1 changes only in comment characters (git diff shows no code line changed)

## T-483 — the close lists every open decision with the one line the owner types, and the relayed words with who relayed them
points 3 · risk high · landed 41549310 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/qa.sh, ops/contracts/one-decision-amend-T-483.md, ops/tests/decision-close.cmd, ops/tests/decision-close.expected

### Why
Contract § 4 (finish) and § 6: each open decision gets one `⛔ needs you:` line with exactly what the
owner types (`go` when it is the only open plan decision, the full line when there are several, the
re-open command for another session's decision), the newest relayed words beneath it, an
already-approved plan's decision without ⛔, and — in the kit's own repo only — the `parked for you:`
line about the granting relay. qa.sh's record reader also accepts the `typed` source (§ 3). Your golden
writes decision files and records itself (data shape only). risk: high because qa.sh reads the plan
record.

### Acceptance
- [ ] decision-close: one, two and zero open plan decisions; a choice with a relay row; another session's decision; the parked line present only where kit/ops/VERSION exists.
- [ ] finish-needs-you and finish-parked stay green unchanged (a fixture with no decisions prints nothing new).

## T-484 — next shows each open decision and the line that answers it
points 1 · risk normal · landed 848f3d93 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/handover.sh, ops/tests/decision-next.cmd, ops/tests/decision-next.expected

### Why
Contract § 4: `next` keeps its line 1 and adds one `   decision open: …` line per open decision, so a
chat that resumes sees what waits on the owner. The Stop hook reads only its existing prefixes, so
no hook verdict changes. Your golden writes decision files itself (data shape only).

### Acceptance
- [ ] decision-next: no decision → output byte-unchanged; two open decisions → two lines after line 1; a closed one is not shown.

## T-485 — the presence hook keeps a pointer to this chat's transcript from the main session only, and while the owner is away it never lets the agent pick an option for a risk question
points 3 · risk high · landed 321b8020 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/hooks/presence-guard.sh, ops/tests/away-risk.cmd, ops/tests/away-risk.expected, ops/tests/presence-guard.cmd, ops/tests/presence-guard.expected

### Why
Two hook jobs from the contract. § 0 and § 7: write `<state>/<sid>.transcript` (one line, builtins only)
from a payload that has NO `agent_id` and whose `transcript_path` ends in `<sid>.jsonl` — the only place
`defer --answer` (T-481) learns where the transcript is; a subagent's payload never moves it. § 5: while
the owner is away, an AskUserQuestion whose text matches the risk pattern is denied with the exact
risk text (park it as a decision), never `PG_SAY`'s "take the recommended option". This card REPLACES
T-437 (the hook-written typed-go mark, set aside): nothing of approve-once § 7 is built or reused —
the owner's typed go is now read by `defer --answer` from the transcript (one-decision § 2).

### Acceptance
- [ ] away-risk: a risk question while away → the exact § 5 text; an ordinary question → PG_SAY unchanged; here → no deny.
- [ ] The pointer: main-session payload writes it; a payload with agent_id, or a path not ending `<sid>.jsonl`, leaves it untouched.
- [ ] presence-guard, presence-installed, perm-tools re-pinned only where the new text shows.

## T-486 — the Stop hook's away step never tells the agent to pick an option for a risk question - it says to park it as a decision
points 2 · risk high · landed 2488c45f (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/hooks/handover-hook.sh, ops/contracts/one-decision-amend-T-486.md, ops/tests/stop-risk.cmd, ops/tests/stop-risk.expected

### Why
Contract § 5: in the armed rung (`_hh_run`), a closing question that matches the risk pattern and is
not an approval question (approve-once § 6 amendment keeps those) is answered with the same park-it
text the presence hook uses, never "take the recommended option". The stall release is unchanged.
T-465 also owns this file; the claim gate keeps the two from building at once.

### Acceptance
- [ ] stop-risk: away, a closing "Should I drop the old table?" → the § 5 text; "Which colour?" → today's text; an approval question → the § 6 amendment text.

## T-487 — the hooks refuse the plain routes to writing a session transcript or its pointer - redirects, file-writing commands, cd tricks and the Write and Edit tools
points 3 · risk high · landed 66fb23c7 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/hooks/ownership-guard.sh, kit/ops/hooks/review-guard.sh, ops/tests/hook-budget.cmd, ops/tests/hook-budget.expected, ops/tests/ownership-primary.cmd, ops/tests/ownership-primary.expected, ops/tests/transcript-guard.cmd, ops/tests/transcript-guard.expected

### Why
Contract § 7. The owner's typed answer is read from the transcript, so the plain routes to writing it
must be refused: apply the review guard's own write detection (review-gate-amend-T-452.md § 1:
redirect targets, file-writing commands' path arguments, `cd` tracking, quotes and backslashes
stripped, case ignored) to `.jsonl` files under a `.claude` (or `$CLAUDE_CONFIG_DIR`) `projects`
folder and to `<state>/<sid>.transcript`; and refuse Write/Edit/MultiEdit/NotebookEdit there in
ownership-guard.sh (review-gate § 14's path reading). Depends on T-452 (the write detection) and T-454
(the Write/Edit route) because it extends both. It stops plain routes only — a script or a path built
at run time is the contract's stated limit.

### Acceptance
- [ ] transcript-guard refuses `cat <<'E' >> ~/.claude/projects/K/x.jsonl`, `cd ~/.claude && echo a >> projects/K/x.jsonl`, `tee -a` and `cp` into the folder, a write to the pointer file, and a Write/Edit tool call there (both install paths); allows `cat`/`grep`/`tail` reads and paths beside the folder.
- [ ] hook-budget stays inside its budget.

## T-488 — a LEAD role page - how a lead chat forwards the owner's words, what a relay does and does not do, server steps with proofs, and ready-made texts
points 3 · risk normal · landed 0006e82a (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/roles/LEAD.md, ops/tests/api-kit.expected, ops/tests/lead-role.cmd, ops/tests/lead-role.expected

### Why
Contract § 8: one page (at most 12,000 bytes) with the sections listed there. It must say what a relay
does in 7.4.0 — recorded on the led chat's decision with the lead's id, acted on only within what that
chat may already do, a plan approval or risk question waiting for the owner's one typed `go` in that
chat — and that from the Remote Control phone client the typed line may be refused until a card proves
its record shape. No project names, hosts or secrets. The new headings move api-kit.expected (this card
owns it; T-187, which also lists it, is blocked).

### Acceptance
- [ ] lead-role: the file exists, is at most 12,000 bytes, has the § 8 headings, and `role LEAD` serves it.

## T-489 — the kit's text says a relayed yes is recorded with who relayed it and grants nothing by itself, and that the owner answers a decision by typing in the chat
points 2 · risk normal · landed 09a0780e (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/CLAUDE.md, kit/ops/MANUAL.md, kit/ops/PROTOCOL.md, kit/ops/roles/CONDUCTOR.md, ops/tests/relay-wording.cmd, ops/tests/relay-wording.expected

### Why
Contract § 9: replace "a yes relayed from another chat is not the owner's yes" (MANUAL.md ~157-158,
PROTOCOL.md line 32, CONDUCTOR.md ~297 and ~346) with the exact replacement sentence, and add the
one kit/CLAUDE.md line under STOP AND ASK. REVIEWER.md:41 stays as it is. No heading changes (api-kit).
MANUAL.md is on T-436 now; the claim gate keeps the two apart.

### Acceptance
- [ ] relay-wording: the old sentence appears nowhere under kit/; the replacement appears in the four places; the CLAUDE.md line is present.

## T-490 — in this repo a hand edit of a decision file on the board is refused
points 1 · risk normal · landed 5e34d534 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: ops/RULES.tsv, ops/tests/decision-rules.cmd, ops/tests/decision-rules.expected, ops/tests/rules-health.cmd, ops/tests/rules-health.expected

### Why
Contract § 1: one `path` row for `ops/board/decisions/` in ops/RULES.tsv, its `#` comment naming who
(the Planner, plan one-decision) and why (only `defer` writes decisions); re-pin rules-health. T-445
also owns RULES.tsv; the claim gate keeps them apart.

### Acceptance
- [ ] decision-rules: an Edit to ops/board/decisions/D-1-abcd.tsv is refused by the guard; `defer` still writes it.

## T-491 — a question the run cannot settle becomes a decision on the board, the owner answers it by typing in this chat - for a plan just go - and a relayed answer is written down but grants nothing
points 13 · risk high · landed 72a091f5 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/presence.sh, kit/ops/lib/pulse.sh, ops/tests/decision-answer.cmd, ops/tests/decision-answer.expected, ops/tests/decision-open.cmd, ops/tests/decision-open.expected, ops/tests/decision-pulse.cmd, ops/tests/decision-pulse.expected, ops/tests/pulse-run.cmd, ops/tests/pulse-run.expected, ops/tests/typed-go-record.cmd, ops/tests/typed-go-record.expected

### Why
The heart of the wave. `defer --ask` today only parks a question in a local file. This card makes a
question with options a board file (`ops/board/decisions/D-<n>-<r>.tsv`, contract § 1), lets the owner
answer it by typing in this chat (§ 2: the full line, or for a plan decision a bare `go` or `go ahead` only when it
is the first message after the decision's own question and that question asks nothing else), records a
relayed answer without granting anything, and turns the owner's typed `go` into the plan record exactly
as a plan-mode approval does, with source `typed` (§ 3). Pulse stays quiet while a decision is open (§ 4).
One file carries all three steps, so this is one chain card. The transcript is read only through the
pointer the presence hook writes (`<state>/<sid>.transcript`, card T-485); your goldens write that
pointer and fixture transcripts themselves (data shape only, no dependency). Build fixture transcripts
from the record shapes in § 0 (human, bridge peer, handback, agent message, task-notification,
compaction summary, scheduled tick, hook feedback, no origin).

### Acceptance
- [ ] decision-answer covers every § 2 refusal and output line, the go-word golden cases of § 2 (each answers nothing, including a bare `yes` where `go` would have answered) and `Go.` / `GO AHEAD!` answering when a-c hold, a line inside a code fence, a line before the opening, a relay row on a plan decision leaving it open, a relay closing a non-risk choice.
- [ ] typed-go-record: the record row, session and card rows, steps approved; `autonomy: standard` refusal; a second go on an existing record writes nothing.
- [ ] Plain `defer --ask -m` and `defer -m … -- <cmd>` are byte-unchanged.

## T-492 — the review guard, conservative - T-452's guard copied from its branch, with a verdict write and an override detected anywhere in a call instead of by splitting it into parts
points 5 · risk high · landed f3487de8 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/.claude/agents/polaris-reviewer.md, kit/.claude/settings.json, kit/ops/hooks/checkout-guard.sh, kit/ops/hooks/dispatch.sh, kit/ops/hooks/review-guard.sh, ops/contracts/review-gate-amend-T-452.md, ops/contracts/review-gate-amend-T-492.md, ops/tests/checkout-guard-denies.cmd, ops/tests/checkout-guard-denies.expected, ops/tests/hook-dispatch.cmd, ops/tests/hook-dispatch.expected, ops/tests/review-guard.cmd, ops/tests/review-guard.expected

### Why
T-452 (the review guard) was set aside after its third review round. Three rounds of precise shell
parsing in bash kept trading one gap for another: the last fix split a command into parts, and a
builder's own verdict then passed in three ordinary forms (a line continuation before `--clean`;
`--tree "$(git rev-parse …)"`; a finding text holding `|` with `--review` after it), plus an override
placed before a `bash -c` wrapper. Everything else on its branch passed review.

This card keeps that work and changes only the detection, to a conservative rule that cannot be
talked around. Step 1: put the amendment in place - copy
`.polaris/drafts/review-gate/review-gate-amend-T-492.md` from the primary checkout to
`ops/contracts/review-gate-amend-T-492.md` word for word. If the draft is missing, take the text from
this card's Notes, or hand back. Step 2: copy the files listed in its § 0 from
`git show 7da22d5b:<path>` (branch feat/T-452). Step 3: change only what its §§ 1-4 say. Every refusal
line is exact. Note: T-487 (wave 5) also lists hook-budget.*, and the ready gate orders the two cards.

### Acceptance
- [ ] Golden review-guard extended per the amendment's § 5: the three verdict forms and the two wrapper forms refused; the two round-2 commit-message examples allowed; the two calls the conservative rule refuses by design pinned as refusals, each with its reason in the .cmd header; the relative write out of a `cd .polaris/agents` allowed.
- [ ] Everything T-452's review passed stays green unchanged: the builder record, the protected-folder writes, the file-API and `find -delete` refusals, the scheduled go-word refusal, the transcript window, hook-budget.
- [ ] Reviewer's rule (amendment § 6): refusing a call that holds BOTH things is by design. A finding is only: a plain route that gets something through, a refusal of a call that does not hold both, or a time-out on ordinary input.

## T-493 — the docs and contracts say what landed in 7.4.0 - a relayed yes grants nothing, a waived seal still runs its targeted checks, no local plan paths, and the review mark limits are the real numbers
points 3 · risk normal · landed c790908b (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: docs/spikes/fast-runs.md, kit/ops/MANUAL.md, kit/ops/PROTOCOL.md, ops/contracts/approve-once-amend-T-448.md, ops/contracts/approve-once.md, ops/contracts/one-decision.md, ops/contracts/review-gate.md

### Why
Some docs still describe how things worked before this run. A reader who trusts them would do the
wrong thing. This card brings four places up to date. It changes words only, no kit code.

1. `docs/spikes/fast-runs.md`, about line 514 (and the same claim about line 315): an old sentence
   says a decision relayed by a lead chat counts as the owner's approval. That is no longer true. A
   relayed message is recorded with who relayed it, and it grants nothing. A plan is approved by plan
   mode, by a run started in auto mode, or by the owner's own typed `go` or `go ahead` as the direct
   reply to the plan gate. Reword the sentence to say that. Source: `ops/contracts/one-decision.md`.
2. `kit/ops/MANUAL.md` (about line 416, the `seal --no-check` paragraph) and `kit/ops/PROTOCOL.md`
   (about line 41) still say a waived seal skips the check. Since T-445, a waived seal still runs the
   targeted checks, and it refuses a wave tip that differs from the tested tree. Read
   `ops/contracts/review-gate-amend-T-445.md` and reword both to match. In the same two files, if a
   sentence still says a high-risk card lands at handoff, fix it: a covered high-risk card waits at
   handoff, a separate reviewer records a clean review, `next` then names `integrate <ID>`, and the
   lane lands it. Nobody types an approval.
3. Three contracts cite the approved plan by a file path on the owner's machine:
   `ops/contracts/approve-once.md`, `ops/contracts/one-decision.md`, `ops/contracts/review-gate.md`
   (line 4 of each). Replace each path with these words: the owner-approved plan "POLARIS 7.4.0: one
   yes runs the whole plan" (2026-12-12).
4. `ops/contracts/approve-once-amend-T-448.md`, section 6: "at most 1200 seconds" is wrong. A mark
   may be dated up to 60 seconds ahead, so the code allows 1260 seconds per write. The section also
   leaves out the limit on the builder record. Read `kit/ops/hooks/handover-hook.sh` and
   `kit/ops/lib/handover.sh` for the real numbers, and correct the text.

### Acceptance
- [ ] fast-runs.md no longer says a relayed yes counts; it says what one-decision.md says
- [ ] MANUAL.md and PROTOCOL.md say a waived seal still runs the targeted checks and refuses a tip that differs from the tested tree
- [ ] no sentence in MANUAL.md or PROTOCOL.md says a high-risk card lands at handoff
- [ ] the three contracts name the plan by its title and date, with no local path
- [ ] section 6 of approve-once-amend-T-448.md gives 1260 seconds and the builder record limit, matching the code

## T-494 — POLARIS 7.4.0 - the version and its changelog, written from every change since 7.3.1
points 3 · risk high · landed 610dee6f (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: CHANGELOG.md, docs/spikes/fast-runs.md, kit/ops/VERSION

### Why
This is the release card for 7.4.0. The conductor starts it LAST, after every other card of this
run has landed. Its builder stops at "ready for review" and does not hand off; the conductor takes
it from there.

1. Bump the version to 7.4.0 with `python kit/ops/pack.py --bump minor`. It changes only the
   `version:` line of `kit/ops/VERSION`. Do not tag, push or publish anything. The tag, the proof,
   the published zip, installing it back into this repo and the machine's kit store are release
   steps the run takes after this card lands; they are not part of this card.
2. Write the 7.4.0 entry at the top of `CHANGELOG.md`, in the same shape as the 7.3.1 entry. Write
   it from the commits since the 7.3.1 release: every card landed in this run, plus the fixes built
   on 2026-12-07 that were never released (lane refill, lane cap `max`, the flatline alarm,
   `speed --session`, one check per checkout, `bg reap <name>`, `unblock`). Group them by theme, in
   plain words. Put a short "what changes for you" list at the top; the conductor gives you that
   list at kickoff.
3. Add a new lessons section to `docs/spikes/fast-runs.md`. The conductor gives you its text at
   kickoff. Add it as given.

### Acceptance
- [ ] kit/ops/VERSION says version: 7.4.0 and nothing else in it changed
- [ ] CHANGELOG.md has a 7.4.0 entry at the top, grouped by theme, with the "what changes for you" list first
- [ ] the entry names every card landed in this run and the 2026-12-07 fixes
- [ ] docs/spikes/fast-runs.md has the new lessons section as the conductor gave it
- [ ] nothing was tagged, pushed or published

## T-495 — the release steps are tracked, tested scripts - tools/release.sh tag, dogfood and cache, with a written recipe in docs/RELEASE.md
points 5 · risk high · landed 71ee6f51 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: docs/RELEASE.md, ops/tests/release-steps.cmd, ops/tests/release-steps.expected, tools/release.sh

### Why
The last two releases ran their tag, dogfood and cache steps from throwaway scripts that are now
gone, and there is no written recipe. The step that publishes a version to every installed kit must
be reviewed code. This card writes it. Its builder stops at "ready for review" and does not hand off.

Read first: `ops/board/steps/v731.tsv` (on the board branch: `git show polaris/board:ops/board/steps/v731.tsv`),
`tools/proof.sh`, `kit/ops/pack.py` (`--dogfood`), the release workflow under `.github/` (read only,
never edit), and `refresh_machine_kit` in `kit/ops/lib/admin.sh`.

No kit code, nothing under `.github/`, no new dependency: bash, git, python and the `gh` CLI only.

1. `bash tools/release.sh tag|dogfood|cache [--dry-run]`. The version comes from `kit/ops/VERSION`.
   Each part is safe to run twice. Each refusal is one plain line that names the fix.
   - `tag`: refuses unless the tree is clean, local base equals the pushed base, `kit/ops/VERSION` on
     that commit is the version being tagged, `CHANGELOG.md` has that version's heading, and the CI
     run on all three systems for that exact commit is green. Reuse `tools/proof.sh`'s own check; do
     not write a second one. Then create the tag the same way v7.3.1 was made (check whether that tag
     is annotated or light, and match it), push only that tag, wait for the release workflow to
     publish the zip, and confirm the asset is there. A tag that already exists on the same commit is
     fine: go on to the wait. A tag on another commit is a refusal. Never force-push, never move a tag.
   - `dogfood`: refuses unless the published zip for that version exists. Installs it with
     `python kit/ops/pack.py --dogfood`, re-pins `ops/tests/cli-help.expected` with the kit's own
     update command, commits those files only, and pushes the base. Refuses if anything else would be
     in the commit.
   - `cache`: checks the published zip's SHA-256 against the published digest, then refreshes this
     machine's kit store with the kit's own `refresh_machine_kit`, and prints the store's version
     before and after.
   - `--dry-run` prints every command it would run and changes nothing, on every part.
2. `docs/RELEASE.md`: the recipe in order (the version and changelog card, `finish`, the proof on
   three systems, tag, dogfood, cache); what each step changes, pushes or publishes; how the steps
   are recorded for a plan (`step add <slug> --kind publish -m "<what>" -- bash tools/release.sh <part>`);
   and what to do when a step fails halfway.
3. The golden `release-steps`: a fixture repo with a local bare remote. Show `tag --dry-run`,
   `dogfood --dry-run` and `cache --dry-run` printing their commands. Show each refusal once: dirty
   tree, base not pushed, version mismatch, no changelog heading, CI not green, tag on another commit.
   Run `tag` for real against the local remote, with the CI check and the zip wait replaced by the
   fixture's stand-ins. Those stand-ins may only take effect when the remote is a local path (not a
   URL), so they can never be a way around the checks in a real release. Say this rule in the script
   and in docs/RELEASE.md.

### Acceptance
- [ ] tools/release.sh has tag, dogfood and cache, each with --dry-run that changes nothing
- [ ] every refusal named above prints one plain line with the fix, shown in the golden
- [ ] tag never force-pushes or moves a tag; a tag already on the same commit goes on to the wait
- [ ] the test stand-ins work only when the remote is a local path
- [ ] docs/RELEASE.md gives the recipe, what each step changes or publishes, how to record the steps, and what to do on a half-done step

## T-496 — the old-words check reads its tab-split lines with the kit's tab variable, so startup-budget is green again
points 1 · risk high · landed d0df5fd8 (2026-12-13) · claimed 2026-12-13 → done 2026-12-13
files touched: kit/ops/lib/builder.sh

### Why
A full check of the base found one red test out of 208. The golden `startup-budget` counts lines in
`kit/ops/polaris` and `kit/ops/lib/*.sh` that set `IFS="$(printf ...)"`, because each one starts a
new process on every loop pass. It expects 0. The old-words check that landed tonight added one, in
`kit/ops/lib/builder.sh` about line 615:
`while IFS="$(printf '\t')" read -r path ln ph; do`

The fix: use the kit's own tab variable there, `IFS="$POLARIS_TAB"` (set once in
`kit/ops/lib/core.sh`, about line 435). One line, no change in behaviour. Change nothing else in the
file. The golden's expected file already says 0 and must not change.

Its builder stops at "ready for review" and does not hand off.

### Acceptance
- [ ] that one line uses IFS="$POLARIS_TAB"; the diff is one line
- [ ] startup-budget, handoff-words and review-handoff are green

## T-513 — POLARIS 7.4.1 - the version, the typed go that covers the whole plan, and the corrected notes on a refused command
points 2 · risk high · landed c68c330b (2026-12-13) · claimed 2026-12-13
files touched: CHANGELOG.md, docs/spikes/fast-runs.md, kit/ops/VERSION

### Why
This is the release card for 7.4.1, a small follow-up to 7.4.0. It ships one fix (T-482) and corrects
something the 7.4.0 notes left out. The builder stops at "ready for review" and does NOT hand off until
the conductor says so; the conductor takes it from there.

1. Bump the version from 7.4.0 to 7.4.1 with `python kit/ops/pack.py --bump patch`. It changes only the
   `version:` line of `kit/ops/VERSION`. Do not tag, push or publish anything: the tag, the proof, the
   published zip, installing it back into this repo and the machine's kit store are release steps
   already recorded on plan `release-741`; the conductor runs them after this card lands.
2. Write a 7.4.1 entry at the top of `CHANGELOG.md`, in the same shape as the 7.4.0 entry: a bold
   headline, a `**PATCH.**` line, **What drove it**, **Your steps**, **What changes for you**, **Known
   limits**. Content:
   a. T-482: a typed `go` (or `go ahead`), as the direct reply to the plan question, now covers the
      whole plan exactly like a yes in plan mode: high-risk cards (each is still read by a separate
      reviewer before it lands), cards that change the schema, add a dependency or delete files, and
      cards that touch a protected path.
   b. A plain correction of the 7.4.0 notes: one thing can still stop a close. A command that Claude
      Code's own safety check refuses during a run is never run by another agent and never retried;
      the close waits for the owner's answer to it (`approve --denied`, recorded by the chat the owner
      answers in). The 7.4.0 notes said "Your steps: none" and "listed once, at the close" without
      naming this. Say it in **Your steps** too (for example: none, except answering a command the
      safety check refused, if one was).
   c. **Known limits**: carry over every 7.4.0 limit that is still true; drop the first typed-`go`
      limit (high-risk, schema, dependency, deletion and protected-path cards still waiting), which
      T-482 removes; keep the limit on what counts as a typed `go`. Add: the close waits for the
      owner's answer to a refused command, and nothing in the kit removes that wait. Add: `pulse` can
      keep saying `parked` after a clean close (verified in the code: `_fin_parked` in
      kit/ops/lib/qa.sh writes `.polaris/run/<session>.parked`, nothing ever removes it, and
      `cmd_pulse` in kit/ops/lib/pulse.sh says `parked` while that file exists; a backlog card fixes
      it). Workaround to state: none needed, the word is stale; nothing waits.
   d. Leave the 7.4.0 entry as history. Add exactly one line at the end of its **Known limits**:
      "- Corrected in 7.4.1: a command the safety check refuses still waits for your answer at the close."
3. In `docs/spikes/fast-runs.md`, add to § 8 "Lessons of the 7.4.0 run" a short subsection
   (`### After the release`) with these lessons, in generic words:
   - A command the safety check refuses always waits for the owner. A plan must say so at the plan
     question and must never promise that nothing will be asked.
   - Tell the owner the moment a refusal happens, not at the close.
   - A late refusal parks the whole close, so publish the part that is already proven first.
   - A card that changes approval rules is handed off and landed by the chat that holds the owner's
     approval, never by a helper.
   - An attempt to turn refusals into a report that never waits was itself refused by the safety
     check as undermining oversight. Do not propose it again.

### Acceptance
- [ ] kit/ops/VERSION says version: 7.4.1 and nothing else in it changed
- [ ] CHANGELOG.md has a 7.4.1 entry at the top, in the 7.4.0 entry's shape, with items 2a, 2b and 2c
- [ ] the 7.4.0 entry is unchanged except the one pointer line under its Known limits
- [ ] docs/spikes/fast-runs.md § 8 has the five lessons
- [ ] no name of a person or of another project, no host, no address, no local path in any of the three files' new text
- [ ] nothing was tagged, pushed or published

## T-520 — the landing check accepts a plan record whose approval the owner typed as a go, exactly like one from plan mode
points 1 · risk high · landed b23a05f6 (2026-12-13) · claimed 2026-12-13
files touched: kit/ops/lib/ownership.sh, ops/tests/typed-covers.cmd, ops/tests/typed-covers.expected

### Why
`plan_covers` and `ask_approval_covers` read line 1 of the plan record and accept only the sources
plan, auto and hand. Contract § 3 adds `typed` (the owner's typed go), treated as `plan` in every check:
nothing else about coverage changes — held cards, `autonomy: standard` and `ask` paths stay as
approve-once and its T-435 amendment say. Your golden writes the record file itself (data shape only).

### Acceptance
- [ ] typed-covers: a card listed in a `typed` record is covered like one in a `plan` record; a malformed source word is still no record; held and standard still refuse.
