# CONTRACT: review-gate — a separate reviewer in place of the owner's click, and proof that matches what lands   (v1 — 2026-12-12)
Owned by the Planner. Builders code against this and never invent beyond it.
Append-only once any dependent task is claimed: breaking changes = new `## v2` section + a migration task.
Plan: `C:\Users\oscar\.claude\plans\user-creation-multi-step-wizar-lovely-nest-of-49530d40-45ec-4f2d-a5ec-34507ef639c9.md`
(owner-approved 2026-12-12, "POLARIS 7.4.0: one yes runs the whole plan, and runs get faster"), wave 2,
parts F and H · `plan: review-gate`. Builds ON `approve-once.md` (wave 1): where a line here names a
wave-1 line, wave 1's text is the base and this file only adds. Reuses `smooth.md` § 3 (the wave
check), `run-finish.md` (finish), `safe-landing.md` (self_land), `role-handover.md` (next),
`model-routing.md` (route), `ask-approval.md` (approve).

## Purpose
From 7.4.0 the owner approves a plan once (approve-once). What replaces their click on a `risk: high`
merge is a SEPARATE REVIEWER: every high-risk card is read by a context that did not build it, at
handoff, on the card's own branch, and it cannot land while a critical, high or medium finding is
open. And the proof gets honest: the checks that let a wave or a run close run in a clean copy of the
exact commit, and the seal goes through only when the tree it merges is the tree that was tested.

## 0. Words used here
- **N** = `cfg review_rounds 3` — an integer 1-9; anything else reads as 3.
- **severity** = one of `critical` `high` `medium` `low`. **blocking** = critical, high or medium.
- **FID** = a finding id `R<round>-<k>` (`R2-1` = round 2's first finding). Unique per card.
- **tree of the card** = `git rev-parse "refs/heads/feat/<ID>^{tree}"` in the primary.
- **gated card** = a card with `risk: high`. Every other card is untouched by part F, byte for byte.
- **review lib** = the new module `kit/ops/lib/review.sh`. ALL its functions are `_`-prefixed, so
  api-kit and lib-census do not move.
- **Loading the review lib.** It is NOT added to the loader list in `kit/ops/polaris`. Each caller
  loads it on first use with exactly this one line (module-layout gains no v-section; the list stays
  literal):
  `declare -F _review_gate >/dev/null 2>&1 || . "$OPS_DIR/lib/review.sh" 2>/dev/null || true`
  then a caller that needs `_review_gate` and finds it still undefined FAILS CLOSED for a gated card
  with the reason `review lib missing (ops/lib/review.sh) — re-run the installer` and is a no-op for
  every other card.

## 1. The review record — format and place
Path: `ops/board/reviews/<ID>.tsv` on the board ref (`refs/heads/polaris/board`), written only inside
a board mutex and committed by the same board commit as the command that writes it. `<ID>` must pass
`id_ok`; any other id → no record read or written. TAB-separated, LF, append-only, one row per line:
```
round<TAB><n><TAB><epoch><TAB><tree><TAB><from><TAB><who><TAB><sid or -><TAB><verdict>
finding<TAB><FID><TAB><n><TAB><severity><TAB><where><TAB><text>
mark<TAB><FID><TAB><n><TAB><state>
```
- `round` row: one per recorded review, `<n>` = 1, 2, 3 … in order. `<tree>` = the tree of the card
  the reviewer read. `<from>` = the previous round's `<tree>`, `-` on round 1. `<who>` = `$WHO`.
  `<verdict>` = `clean` · `open` · `set-aside` (§ 3.4).
- `finding` row: `<where>` = `path[:line]` (no TAB, no `|`), `<text>` one line, TAB/CR/LF → one space,
  cut to 200 chars. A new finding's state is `open`.
- `mark` row: a later state of a finding: `fixed` · `open` · `filed <T-ID>` (a low finding the close
  filed as a card, § 6). The LAST mark of a FID is its state; no mark = `open`.
- Readers ignore blank lines, `#` lines, unknown first fields and a trailing CR. A record whose rows
  do not parse (a round row with a non-numeric `<n>`, a FID with no finding row) is UNREADABLE and
  every gate reading it fails closed.
- On the card, the frontmatter scalar `review:` mirrors the state for display and routing only:
  `pending <n>` (handoff, § 3.1) · `clean <n>` · `open <n>` · `set-aside <n>`. **The gate reads the
  record, never the scalar.**
- Hand edits of `ops/board/reviews/` are refused in this repo: `ops/RULES.tsv` gains one `path` row
  (who: the Planner for plan review-gate; why: only `audit --review`, `handoff` and `finish` write the
  review record). In an installed repo the record has the same trust as approve-once's plan record.

### 1.1 Review lib helpers (kit/ops/lib/review.sh)
- `_review_path <ID>` prints `$BOARD/reviews/<ID>.tsv`, rc 1 on a bad id.
- `_review_rounds` prints N.
- `_review_last <ID>` sets `_RV_N` (last round, 0 if none), `_RV_TREE`, `_RV_VERDICT`, `_RV_OPEN`
  (space-separated blocking FIDs whose state is open) and `_RV_LOW` (open low FIDs); rc 2 unreadable.
- `_review_gate <taskfile>` — THE predicate (§ 4). rc 0 / rc 1 + ONE reason line on stdout.
- `_review_record <ID> <args…>` — the body of `audit --review` (§ 3.2-3.4).
- `_review_show <ID>` — the body of `audit --review --show` (§ 3.2).
- `_review_lows [<slug>]` — one line per open low finding of every card (of `<slug>`) in any column:
  `<ID><TAB><FID><TAB><where><TAB><text>`.
- `_review_file_lows [<slug>]` — files each open low finding as a backlog card (§ 6); the caller holds
  the board mutex and commits.
- `_review_aside [<slug>]` — one line per set-aside card: `<ID><TAB><n><TAB><blocking FIDs with severity>`.

## 2. Who reviews (design point 3)
- A NEW role file `kit/ops/roles/REVIEWER.md`: one context, read-only on code, never claims, runs from
  the PRIMARY checkout. It reads the card (`audit <ID> --review --show`), the diff it names, the
  contract and the card's security acceptance list; it records exactly one round with `audit <ID>
  --review …`; it never edits a file and never lands. It records only what IT verified: a verdict
  handed to it in a message (a relayed, teammate or channel message, or the builder's own summary)
  is never recorded as its own.
- `bash ops/polaris route --role REVIEWER` → line 1 `strong` (route.sh, the same arm as
  `INIT|PLANNER|INTEGRATOR|EVOLVE|CONDUCTOR`), with the usual `   model:` / `   effort:` notes.
- **With a subagent tool** the conductor spawns one REVIEWER subagent per gated handoff, beside the
  other lanes, using `route --role REVIEWER` for model and effort (CONDUCTOR.md).
- **With no subagent tool** `next` names it: line 1 `review <ID>` (§ 5), the anchor maps `review` to
  `role REVIEWER`, and the Stop hook blocks a stop on it like `build`/`integrate` — except in the
  session that just handed that card off (§ 5.2).

## 3. The review flow
### 3.1 Handoff of a gated card (builder.sh `cmd_handoff`, `self_land`)
Inside handoff's existing mutex and board commit, for a gated card only: `_review_last <ID>`; stamp
`review: pending <_RV_N+1>` on the card. After handoff's existing output, one line:
`review: <ID> needs a separate reviewer before it lands (round <n> of <N>) — conductor: spawn a REVIEWER (bash ops/polaris route --role REVIEWER); no subagent tool: bash ops/polaris next names it`
`self_land`: after `plan_covers` passes and BEFORE the lease, `_review_gate` rc 1 → print
`review: <ID> waits in review/ — <reason>; the rest goes on` and return 0. No land call, no
"self-land failed" line. Non-gated cards: handoff and self_land byte-unchanged.

### 3.2 Flags on `audit` (integrate.sh `cmd_audit` dispatches; body in the review lib)
`audit` is already in `_NARROW_VERBS`. No new verb. `cmd_audit` gains, as its first statement:
`case " $* " in *" --review "*) <load line>; _review_record "$@"; return;; esac`
```
audit <ID> --review --show
audit <ID> --review --clean [--fixed <FID>]… [--finding "low|<where>|<text>"]…
audit <ID> --review --finding "<severity>|<where>|<text>"… [--fixed <FID>]… [--open <FID>]…
```
`--show` is read-only, rc 0, and prints: `review: <ID> round <n> of <N>` · `tree: <t7> (from <f7>|first round)` ·
`read: git diff <from-or-merge-base>..feat/<ID>` (round 1: `$(git merge-base $BASE feat/<ID>)`;
later rounds: the previous round's tree, so a later round re-reads only what changed) · one line per
earlier finding `- <FID> <severity> <state> <where> — <text>` · `security acceptance:` and the card's
`## Security acceptance` boxes when it has the section · `contract: <path>`.
Usage errors (`die`, nothing written): no `--clean` and no `--finding`/`--open` · `--clean` with a
blocking `--finding` or any `--open` · a severity not in § 0 · a `--fixed`/`--open` FID that is not
an open finding of this card.

### 3.3 Refusals that ENFORCE separation and freshness (design point 2) — each mutates nothing
In this order; each is one `⛔` line on stderr and rc 1:
1. not run from the primary checkout (toplevel ≠ `$PRIMARY`, or HEAD is `feat/<ID>` or any `feat/*`):
   `⛔ review refused: run it from the primary checkout — a builder's worktree or branch never records a review`
2. the card is not in `review/`:
   `⛔ review refused: <ID> is in <col>/ — a review is recorded on a handed-off card`
3. the card is `review: set-aside` already:
   `⛔ review refused: <ID> was set aside after <n> rounds — the close lists it`
4. `feat/<ID>` is missing: `⛔ review refused: feat/<ID> is gone — nothing to read`
5. round ≥ 2 and an earlier blocking finding whose state is open is named by neither `--fixed` nor `--open`:
   `⛔ review round <n>: earlier finding(s) not re-checked: <FID>[ <FID>…] — name each with --fixed <FID> or --open <FID>`
6. a `--fixed <FID>` whose card Notes hold no line containing `negative control: <FID>`:
   `⛔ <FID> has no negative-control note — the builder proves the fix first: bash ops/polaris note <ID> -m "negative control: <FID> — <test> red without the fix, green with it"`
**Enforced** by the code: 1-6, the tree in the round row (a later change to `feat/<ID>` makes the
review stale, § 4), and `approve` staying owner-only (feat/* refused, not pre-approved).
**Procedure only** (REVIEWER.md, CONDUCTOR.md, BUILDER.md say it; the record shows `<who>`/`<sid>`):
the reviewer is a fresh context that did not build the card — subagents of one conductor share one
`<sid>` and one harness pid, so the code cannot tell a builder subagent from a reviewer subagent once
both stand in the primary; a reviewer never records a verdict it was told; the reviewer edits no file.

### 3.4 Recording one round
Inside one board mutex: `n = _RV_N + 1`; append the `round` row, one `finding` row per `--finding`
(FIDs `R<n>-1…` in flag order), one `mark` row per `--fixed`/`--open`. Then the verdict:
- no blocking finding open after this round → `clean`. Card stays in `review/`, `review: clean <n>`.
  `review: <ID> clean (round <n> of <N>) — <k> low finding(s) for the close; it lands on the next integrate step: bash ops/polaris next`
- blocking open and `n < N` → `open`. Card moves `review/` → `active/` exactly as `kickback` does
  (lock, worktree and branch untouched), `review: open <n>`, and one Notes line per open blocking
  finding `- ⛔ review round <n>: <FID> <severity> <where> — <text>`.
  `review: <ID> round <n> of <N> — <k> finding(s) open (<FID> <severity>[, …]); back to active/ for its builder: bash ops/polaris resume <ID>`
- blocking open and `n ≥ N` → `set-aside`. Card stays in `review/`, `held: yes` (so `next`, the seal
  fan-out and `next --do` skip it with their existing held logic), `review: set-aside <n>`.
  `set aside: <ID> after <n> review rounds — <k> finding(s) open (<FID> <severity>[, …]); it waits in review/, the rest goes on, the close lists it`
Event `review <ID>` with the verdict as its note; board commit `chore(board): review <ID> round <n> <verdict>`.

## 4. The landing gate (design point 4) — `_review_gate <taskfile>`
rc 0 when the card is not gated. For a gated card, rc 0 iff ALL hold, checked in this order; rc 1
prints the FIRST failing reason:
1. an `approved:` entry with scope `review` is on the card (the owner's one-off override, § 4.1) → rc 0
   with nothing printed. Otherwise:
2. the record is readable — else `review record unreadable — fail closed`
3. at least one round — else `no review yet (round 1 of <N>)`
4. the last round is not `set-aside` — else `set aside after <n> review rounds — <k> finding(s) open`
5. no blocking finding is open — else `review round <n>: <k> finding(s) open (<FID> <severity>[, …])`
6. the last round's `<tree>` equals the tree of the card now — else
   `review is stale — feat/<ID> changed since round <n> was read`
A high-risk card lands when `plan_covers` rc 0 (approve-once § 3) AND `_review_gate` rc 0. Both are
asked by every landing path: `self_land` (§ 3.1), `land` and `land --express` (integrate.sh: refused
with `⛔ land refused: <ID> — <reason>`, rc 1, nothing merged), and `next_landable` (handover.sh: a
gated card failing the gate is not landable). `autonomy: standard` still refuses through `plan_covers`
first — the review never replaces that opt-out, it only replaces the click under approve-once.
### 4.1 The owner's override
`bash ops/polaris approve <ID> review -m "<their words>"` (builder.sh `cmd_approve`): scope `review`
gates a `risk: high` card the way `merge` does (never-stall § 17.2 list gains `review`). Owner-only:
`approve` is not pre-approved and refuses on feat/*. It is the remedy `finish` names for a set-aside
card; it also lifts `held: yes` like `approve <ID> merge` does.

## 5. `next` names the reviewer (handover.sh, handover-hook.sh)
### 5.1 The route
New row **0.5**, after row 0 (own live lock) and before row 1 (landable): the first `review/` card,
ID order, that is gated, not `held: yes`, and whose `_review_gate` reason is `no review yet …` or
`review is stale …` (i.e. waiting for a reviewer, not for its builder) — SKIPPING a card whose lock
meta line 6 (its worktree) contains `$PWD`, folded as row 0 folds it (the builder standing in its own
worktree is never sent to review its own card). Prints:
```
review <ID>
   REVIEWER: a separate context reads <ID> from the primary checkout — bash ops/polaris role REVIEWER, then bash ops/polaris audit <ID> --review --show
```
`next_landable` gains `NX_REV_REVIEW` (gated review/ cards failing `_review_gate`, not held); they are
not in `NX_REV_OK`. Row 1's notes gain `   waiting for review: <IDs>` when that list is non-empty.
`next_brief`'s verb→role case gains `review) rfile=REVIEWER;;`.
### 5.2 The Stop hook
`review` joins the verbs the Stop hook acts on (`build|integrate|promote|tidy|finish|review`). Block
reason (one line):
`You are the REVIEWER (hop <n>) for <ID> — a context that did not build it. From the primary checkout: bash ops/polaris role REVIEWER, then bash ops/polaris audit <ID> --review --show, and record one round with audit <ID> --review. Then bash ops/polaris next.`
EXCEPTION, enforced: when this session's latest completion event is `handoff <ID>` for the same
`<ID>`, the hook does NOT block on `review <ID>` (the stop goes through; another session or a
conductor's subagent reviews it). Approve-once § 6 (approval questions) is unchanged.

## 6. Low findings and the close (design point 5)
- `finish` (qa.sh), in its close output, after approve-once's `this run's yes covered:` block:
  `review lows: <k>` then one line per open low finding `- <ID> <FID> <where> — <text>`; nothing when
  k = 0. Then `_review_file_lows` files each as ONE card written straight into `backlog/` in
  finish's own board commit (never through `new`, so no plan record is written for it):
  `id:` the next free `T-NNN` (one above the highest id in every column including `retired/`) ·
  `title: review follow-up (<ID> <FID>): <text cut to 80>` · `type: chore` · `points: 1` · `wsjf: 1` ·
  `risk: normal` · `plan: <card's plan>-followups` (no plan → `review-followups`) · `files_owned:` the
  `path` part of `<where>` · `contract: ops/contracts/review-gate.md` · `status: backlog` · `verify: []` ·
  a `## Why` holding the finding verbatim. The finding gets `mark <FID> <n> filed <T-ID>`, so a second
  `finish` never files it again; the line then ends ` → filed <T-ID>`.
- Set-aside cards: finish's `needs you` block gains, per card, REPLACING approve-once's held-card line
  for that card:
  `⛔ needs you: <ID> set aside by its review after <n> rounds — <k> finding(s) open: <FID> <severity> <where>[; …] — read: bash ops/polaris audit <ID> --review --show · to land it anyway: bash ops/polaris approve <ID> review -m "<their words>"`

## 7. Security acceptance for sign-in, permission and rate-limit cards (part F)
- The planner puts this section in every card whose title, `scope:` or `affects:` touches sign-in,
  accounts, permissions, sessions, tokens or rate limits, verbatim, as boxes:
  ```
  ## Security acceptance
  - [ ] Every table, cache and input this card adds has an upper bound (rows, bytes, entries, length).
  - [ ] A check and the count it guards happen in one step (no read-then-write race).
  - [ ] Nothing an outsider sends is trusted as proof (headers, ids, tokens, client clocks).
  - [ ] A mistyped setting cannot take the service down (bad values fall back safely, loudly).
  - [ ] A new cap does not make a wider lockout cheaper (one caller cannot exhaust it for others).
  - [ ] User text is cleaned before it is logged (no control characters, no secrets, length-capped).
  ```
  The template (`kit/ops/templates/TASK.md`) carries the section commented out with that rule. Every
  `risk: high` card ALSO carries its own short security list (`## Security acceptance`), as wave 1 does.
- **Security read of the contract before code** (procedure): before such a card is filed, the
  conductor spawns a REVIEWER on the contract alone; its findings are fixed IN the contract; then the
  card is filed and carries the Notes line `- security read: <contract path> — <who>, <date> — clean`
  (written with `note <ID> -m …`). REVIEWER reads it at round 1 and records a blocking finding when it
  is missing.
- **Negative control** (enforced at `--fixed`, § 3.3 item 6): a builder fixing a finding proves the
  fix with a test that fails without it (revert the fix, run it red, restore, run it green) and writes
  the `negative control: <FID>` note.

## 8. Proof (part H)
### 8.1 Clean copy (workspace.sh, reusing the worktree helpers)
- `_clean_copy_add <label> <commit>` prints the dir `$PRIMARY/.polaris/clean/<label>` (label folded to
  `[A-Za-z0-9._-]`, every other char → `-`). It first drops a leftover of the same label, then
  `git -C "$PRIMARY" worktree add --detach --force -q "<dir>" <commit>`. A clean copy is that detached
  worktree: tracked files of exactly `<commit>`, no untracked and no ignored files. Same commands on
  Windows Git Bash, macOS and Linux (bash 3.2-safe; paths built from `$PRIMARY`, never `cygpath`).
- `_clean_copy_drop <label>`: `git worktree remove --force <dir>`; on failure `rm -rf <dir>` then
  `git worktree prune`; still present (Windows: a file held open) → one line
  `⚠ clean copy .polaris/clean/<label> could not be removed — git worktree prune clears it next time`
  and the verdict is unchanged. Callers drop in a trap, green or red.
- The command runs with cwd = the copy and `POLARIS_CLEAN_COPY=<dir>` exported. When
  `cfg proof_setup ""` is set it runs first, in the copy (`bash -c`); red → the check is red, label `setup`.
- `cfg proof_copy clean`: `clean` (default) or `inplace` (7.3.1 behaviour: no copy, nothing printed).
- `polaris check` started inside `.polaris/clean/<label>` uses that copy as its root (check.sh's root
  selection, beside today's `.polaris/wt/<ID>` arm).
### 8.2 The tested tree
- Local, per machine, untracked: `$PRIMARY/.polaris/proof/tested.tsv`, one row per proof run:
  `<scope><TAB><tree><TAB><commit><TAB><epoch><TAB><rc>`; scope = `seal:<date>` · `finish` · `early:<ID>`.
  Helpers (workspace.sh): `_proof_stamp <scope> <commit> <rc>` (appends; tree computed from commit) ·
  `_proof_tested <scope>` prints the tree of the LAST row of that scope with rc 0, rc 1 if none.
- **Seal** (integrate.sh): the wave check (smooth.md § 3) runs in a clean copy of `integrate/<date>`'s
  tip and stamps `seal:<date>`. Right before `cmd_seal` merges, `integrate/<date>^{tree}` must equal
  `_proof_tested seal:<date>` whenever a wave check ran in this seal. Mismatch → the wave check runs
  once more on the new tip; a second mismatch refuses (§ 8.4). No `test:` set, or depth none/look/ui
  → no check ran → no comparison (byte-identical to today).
- **Finish** (qa.sh): the full suite (`qa --full`) runs in a clean copy of `$BASE`'s tip and stamps
  `finish`. Before release steps run (approve-once/never-stall § 14.1) `$BASE^{tree}` must equal
  `_proof_tested finish`; mismatch → refused (§ 8.4), steps not run, rc 1.
- **Early run** (procedure in CONDUCTOR.md; mechanism in qa.sh): when the plan's widest card (most
  `files_owned` entries; tie → most points; tie → lowest id) lands on the open wave, the conductor
  starts `bash ops/polaris bg run early-proof -- bash ops/polaris qa --full --clean --ref integrate/<date> --label early:<ID>`
  and collects it later. `qa` gains `--clean` (run in a clean copy; default ref `$BASE`), `--ref <ref>`
  and `--label <scope>` (stamp scope; default `finish` when called by finish, else none). A red early
  run never blocks landing: the conductor files a fix card for it.
### 8.3 Re-run alone, last lines (check.sh)
- `_proof_retry <label> <dir> <cmd>`: a NEW failure (a golden red in a parallel `check` batch; in the
  wave check and `qa`, a failing command not already red in the wave baseline) is re-run ONCE, alone,
  under the heavy slot. Green alone → counted green, one line; red again → red.
- `_last_line <file>`: the last non-blank line of a check's output, CR stripped, cut to 160 chars.
- `handoff` (after each verify line it ran), `finish` (each check qa ran), the seal's wave check and a
  waived seal's targeted checks each print one line per check (§ 8.4). `verify` and `run-verify` are
  unchanged.
- A waived seal (`seal --no-check -m "why"`) still runs the targeted checks — the SURFACES-selected
  commands for the wave's changed paths (the wave check's `ecmds`/`sel`), never the whole `test:` —
  in the clean copy; red keeps the wave open exactly as a red wave check does.
### 8.4 Printed lines (exact)
```
wave check: in a clean copy of integrate/<date> at <c7> (tracked files only)
suite: in a clean copy of <ref> at <c7> (tracked files only)
check: <label> — rc <n> — <last line>
re-run alone: <label> — passed alone, counted green (it failed beside others)
re-run alone: <label> — failed again — red
tested: tree <t7> recorded for <scope>
wave check: skipped by hand — <why>; the targeted checks still run (<k>)
⛔ wave check (waived): targeted check red — <label>
⛔ seal: integrate/<date> moved after its check (tested tree <t7>, now <n7>) — checking again
⛔ seal refused: the tree it would merge is not the tree that was tested (<t7> ≠ <n7>) — bash ops/polaris seal <date>
⛔ finish: <base> moved after its suite (tested tree <t7>, now <n7>) — bash ops/polaris finish
```
`<c7>`/`<t7>`/`<n7>` = first 7 hex chars. `<label>` for a verify line is `verify[<k>]`, for a golden its
name, for `test:`/`build:`/`lint:` the key name. The existing `wave check: skipped by hand — <why>` line
is REPLACED by the waived line above (re-pin goldens that pin it). Existing stamps
(`.polaris/suite-stamp`, `.polaris/wave-check`) keep their format and meaning.

## 9. Settings (KEYS.tsv rows, scope `repo`, empty ask column)
```
review_rounds	7.4.0	3	a risk: high card gets 3 review rounds; after the third with a medium or worse finding open it is set aside and the run goes on		repo
proof_copy	7.4.0	clean	the seal check and the close-out suite run in a clean copy of the tested commit; inplace runs them in the checkout as before 7.4.0		repo
proof_setup	7.4.0	<cmd>	nothing runs in the clean copy before the suite; set it when tests need installed packages (for example npm ci)		repo
```
Scope `repo` keeps `cfg`'s machine allowlist (core.sh) and golden cfg-layers unchanged. Absent keys
compose the defaults; `update` and `doctor` print no `needs you` line for them.

## 10. Pre-approved surface (no "needs you" on update from 7.3.1)
No new top-level verb. New capability is: `audit --review` (and `--show`), `qa --clean/--ref/--label`,
new behaviour of `handoff`, `self_land`, `land`, `seal`, `next`, `finish`, the Stop hook, and the
`review` scope of `approve` (owner-only, unchanged permission). `_NARROW_VERBS` (bootstrap.py) is
unchanged. No public function is added (api-kit/lib-census unmoved), except the headings of the new
`kit/ops/roles/REVIEWER.md`, which the docs card re-pins in api-kit.expected.

## 11. Security acceptance (every risk: high card of this plan)
- [ ] A builder cannot pass its own review: `audit --review` refuses from a worktree or feat/* branch
  and on a card not in review/ (§ 3.3); the Stop hook never sends the handing-off session to review
  its own card (§ 5.2); `next` never routes a builder standing in its worktree to it (§ 5.1).
- [ ] A forged or stale review cannot land a card: the gate reads the record, not the `review:`
  scalar; the round's tree must equal `feat/<ID>`'s tree now; an unreadable record fails closed; a
  hand edit of `ops/board/reviews/` is refused by RULES in this repo.
- [ ] A relayed message cannot record a review: the record is written only by `audit --review` run
  in the primary, with every earlier finding re-checked by name and every fix backed by a
  negative-control note; REVIEWER.md forbids recording a verdict it was told; `approve <ID> review`
  stays owner-only.
- [ ] `autonomy: standard` still refuses (plan_covers first). A missing review lib fails closed for
  gated cards and changes nothing for the rest.
- [ ] The seal and finish refuse when the tree they would release is not the tree that was tested.

## Executable checks (one new golden per card; each card's `verify:` names its own)
- `review-record` (review lib card): record parse, rounds, verdicts clean/open/set-aside at N, the
  § 3.3 refusals 1-6, the gate's six reasons, the `review` override, lows listing and filing (sourced
  directly: `. kit/ops/lib/core.sh` + review.sh in a fixture, no loader).
- `proof-copy` (proof helpers card): clean copy add/drop (untracked file absent in the copy), tested
  stamp and read, `_proof_retry` green-alone and red-again, `_last_line`, `check` rooted in a copy.
- `review-land` (integrate card): `land` refused with a medium finding open, allowed when clean,
  refused when stale; `audit --review` dispatch; seal stamps and refuses on a tree mismatch; a waived
  seal runs the targeted checks.
- `review-handoff` (builder card): a gated handoff stamps `review: pending 1` and prints the § 3.1
  line; self_land waits; `approve <ID> review` accepted on a high card; handoff prints `check:` lines.
- `review-next` (handover card): row 0.5 names `review <ID>`, skips the builder's own worktree, the
  anchor maps it to REVIEWER, the Stop hook blocks on it except right after the session's own handoff.
- `review-finish` (finish card): lows listed and filed once, set-aside line, suite in a clean copy,
  tested tree match, refusal on mismatch.
- `route-reviewer` + api-kit (docs/role card): `route --role REVIEWER` → strong; `role REVIEWER` serves the file.

## 12. The review guard — a builder cannot record its own card's verdict, enforced by the hook (v1 amendment, 2026-12-12, append-only)
Why: a conductor's builder is a subagent whose shell may sit in the primary checkout on the base
branch, so § 3.3 item 1 alone does not stop it. Claude Code hook inputs carry `agent_id` and
`agent_type` for every call made inside a subagent or teammate, and neither in the main session; the
kit's PreToolUse path sees every Bash and PowerShell call. **This section supersedes the first clause
of § 3.3's "Procedure only" paragraph** ("subagents of one conductor share one `<sid>` …"): telling a
builder subagent from a reviewer subagent is now enforced.

### 12.1 Where it runs (both install kinds, no new registration)
- NEW file `kit/ops/hooks/review-guard.sh`: function form `_rv_guard` (reads the hook JSON the
  caller already holds, sets the caller's `HOUT`/`HRC` to a deny or leaves them alone) plus a
  stand-alone `main` for tests. Pure bash; no `ops/polaris` call, no review lib (§ 1.1) — it is
  self-contained and reads only its own file.
- `kit/ops/hooks/checkout-guard.sh`: `_cg_hook` sources `review-guard.sh` from its own directory and
  calls `_rv_guard` first for Bash/PowerShell calls. Per-project installs run checkout-guard.sh as a
  registered PreToolUse hook; joined installs fold `_cg_hook` in-process through `dispatch.sh`
  (`_dp_src checkout-guard _cg_hook`). So both kinds get it with no change to `kit/.claude/settings.json`,
  `dispatch.sh` or `bootstrap.py`, and no `--setup`.
- Prefilter, builtins only: a command whose text does not contain `polaris` returns at once (golden
  hook-budget stays inside its budget). Fail open on any internal error EXCEPT § 12.4: once a command
  is recognised as a verdict write, every failure to prove the caller separate is a deny.
- NEW agent file `kit/.claude/agents/polaris-reviewer.md` (install.sh copies `.claude/agents/*.md`):
  `name: polaris-reviewer`, `tools: Bash, Read, Grep, Glob` (no Edit/Write: read-only on code by tool
  list), no `model:` (the conductor passes route's answer), body = REVIEWER.md's rules in plain
  prose and no markdown heading (api-kit unmoved). The conductor spawns reviewers with this type.

### 12.2 The builder record
File: `<primary>/.polaris/agents/<ID>.tsv` (local, untracked, per machine; `<primary>` = the project
root the hook already resolves — a `.polaris/wt/<X>` cwd names its primary). Append-only rows:
`<verb><TAB><session_id><TAB><agent_id or -><TAB><agent_type or -><TAB><epoch>`
Written by the guard on PreToolUse of a Bash/PowerShell call that runs `ops/polaris` (either
spelling) with verb `claim`, `resume`, `pack`, `begin`, `verify`, `handoff` or `wrap`, for every ID
it can resolve, in this order: an explicit ID argument (`[A-Za-z][A-Za-z0-9]*-[0-9]+`) · else the
cwd's `.polaris/wt/<ID>` · else (claim/resume/handoff/verify with no ID) every lock in
`<git-common-dir>/polaris-locks/*/meta` whose line 4 equals `session_id`. Written before the
command runs, so a failed claim still leaves a row: over-recording only ever denies more, never less.
`<ID>` must match `[A-Za-z0-9._-]+`; anything else → no row.

### 12.3 What is denied (PreToolUse, Bash and PowerShell)
A **verdict write** = an `ops/polaris audit <ID> … --review …` call carrying any of `--clean`,
`--finding`, `--fixed`, `--open` (`--show` alone is never denied). For a verdict write, in this order,
the FIRST match denies with that line as the permission decision reason (and on stderr):
1. record missing or unreadable:
   `⛔ review refused: no builder record for <ID> (.polaris/agents/<ID>.tsv) — POLARIS cannot prove this caller did not build it. A card built under 7.4.0 hooks has one; for this card the owner decides: bash ops/polaris approve <ID> review -m "<their words>"`
2. the caller is a builder of it — a row with the caller's `session_id` and the caller's `agent_id`
   (both `-` for a main-session caller and a main-session row):
   `⛔ review refused: this agent built or handed off <ID> (.polaris/agents/<ID>.tsv) — a separate polaris-reviewer agent records the verdict`
3. a subagent or teammate caller (`agent_id` present) whose `agent_type` is not `polaris-reviewer`:
   `⛔ review refused: a verdict is recorded only by the polaris-reviewer agent (this caller: <agent_type or unknown>)`
4. a main-session caller (no `agent_id`) whose latest user prompt in `transcript_path` starts with
   `<` (a relayed, teammate, channel or tool-wrapped message — approve-once § 7's test), or whose
   transcript cannot be read:
   `⛔ review refused: the latest message in this session was relayed — a relayed or teammate message never records a review`
Also denied: any Bash/PowerShell call whose text contains `.polaris/agents/` unless its first word is
`cat`, `head`, `tail`, `grep`, `ls` or `wc`:
`⛔ refused: .polaris/agents/ is written only by the review guard`
Nothing else is denied; the guard adds no `ask` and no `allow`.

### 12.4 What stays procedure only
- A hand edit of `.polaris/agents/<ID>.tsv` through the Edit/Write tools or outside Claude Code (no
  Bash call to see). Deleting it only makes rule 1 deny.
- A session run with hooks off, or before 7.4.0 is installed (this run itself: the installed hooks
  are 7.3.1, so the guard binds from the release on).
- Two cooperating agents (a non-builder writing a misleading row is impossible — rows name their own
  writer — but the guard cannot judge a reviewer's honesty; REVIEWER.md and § 3.3 still apply).

### 12.5 Executable check
`review-guard` (the review-guard card), hermetic, through both paths (`bash kit/ops/hooks/checkout-guard.sh`
and `bash kit/ops/hooks/dispatch.sh --as checkout-guard`): the builder's agent is denied (rule 2); a
different `polaris-reviewer` agent is allowed; a missing record denies (rule 1); the main session
that handed the card off is denied; a non-reviewer subagent type is denied (rule 3); a main session
whose last prompt starts with `<` is denied (rule 4); `--show` is allowed; a pack/handoff call writes
its row; a write to `.polaris/agents/` is denied; a command without `polaris` produces no output.
The review lib (T-443) is unchanged by this section.

## 13. Two amendments from wave 1's reviews (v1 amendment, 2026-12-12, append-only)
### 13.1 A scheduled go word is refused (the review guard's second job)
Why: Claude Code's UserPromptSubmit event carries no origin field and also fires for scheduled
prompts, so an agent could schedule the word `yes` and have it read as the owner's typed go
(approve-once § 7). Wave 1's presence hook refuses that route from the transcript; this is the second
layer, at the moment the prompt is scheduled.
- **What is refused.** PreToolUse of a scheduling tool — `ScheduleWakeup`, `CronCreate`, any
  `mcp__*` tool whose name contains `schedul` (e.g. `mcp__scheduled-tasks__create_scheduled_task`,
  `…__update_scheduled_task`), and any other tool whose name, case-folded, contains `schedul`, `cron`
  or `wakeup` — whose `tool_input` holds a string field `prompt`, `message` or `text` that, trimmed,
  lowercased, with trailing `.` and `!` removed, is one of approve-once § 7's go words:
  `yes` `y` `go` `ok` `okay` `approved` `approve` `do it` `go ahead` `start` `build it` `ship it`
  `lgtm` `yes go` `yes, go`. Deny line (permission decision reason and stderr), exact:
  `⛔ refused: a scheduled prompt may not be a go word ("<word>") — the owner's go is typed by the owner, never scheduled`
  where `<word>` is the normalised prompt. Every other scheduled prompt passes with no output (the
  guard adds no `ask` and no `allow`). A tool input the guard cannot parse passes (fail open: this is
  the second layer; wave 1's transcript check is the first).
- **Where it runs.** The same new file `kit/ops/hooks/review-guard.sh`, function `_rv_sched`, with a
  stand-alone mode `review-guard.sh schedule` (stdin = the hook JSON).
  - Per-project installs: `kit/.claude/settings.json` gains ONE PreToolUse entry, matcher
    `ScheduleWakeup|CronCreate|.*[Ss]chedul.*|.*[Cc]ron.*|.*[Ww]akeup.*`, command
    `bash "$CLAUDE_PROJECT_DIR/ops/hooks/review-guard.sh" schedule`, timeout 5. `install.sh` already
    MERGES the hooks block on update by `ops/hooks/<script>` identity, so an update adds it with no
    `--setup` and no "needs you" line.
  - Joined installs: `dispatch.sh` routes those tool names (the same name test, builtins only, inside
    the hot-path `case`) to `_rv_sched` through `_dp_src review-guard _rv_sched`; every other tool's
    path is unchanged (golden hook-budget).
  - The § 12 verdict check stays where § 12.1 put it (checkout-guard's `_cg_hook`).
- **Golden** (`review-guard`, extended): a scheduled `yes` denied with the exact line, through both
  the stand-alone mode and `dispatch.sh`; a scheduled ` Go ahead! ` denied; an ordinary scheduled
  prompt (`check the deploy`) allowed with no output; a non-scheduling tool untouched.

### 13.2 The close lists only this run's plans (finish, qa.sh)
approve-once § 6's `this run's yes covered:` block names ONLY plans whose record (approve-once § 1)
was created or extended in this run, because records are never pruned. A record counts when it holds
a row bound to the current `$CLAUDE_CODE_SESSION_ID` — its `approved` row's `<sid>`, a `session` row,
or a `card` row's `<sid>` field. With no valid session id (a plain shell, CI), a record counts when a
`session` or `card` row carries today's date. No record counts → the block (and its heading line)
is not printed. The § 6 `review lows:` and set-aside lines are unaffected (they are per card).

## 14. The Write/Edit route to the two protected folders is refused (v1 amendment, 2026-12-12, append-only)
Why: the review guard (§ 12, `review-gate-amend-T-452.md` §§ 1-2) sees only Bash and PowerShell
calls, so a Write, Edit, MultiEdit or NotebookEdit tool call could still write the builder record
(`.polaris/agents/<ID>.tsv`, § 12.2) or the presence hook's session mark (`<state>/<sid>.approved`,
`<state>` = `${POLARIS_HOME:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/polaris}/model-state`, see
`_presence_file` in kit/ops/lib/presence.sh). The kit's hooks write both from inside the hook process,
never through a tool call, so refusing those tool calls blocks nothing legitimate.
- **Where:** `kit/ops/hooks/ownership-guard.sh`, as the FIRST check after it reads `file_path`
  (NotebookEdit: `notebook_path`) and `cwd`. Per-project installs run it as the registered
  `Edit|Write|MultiEdit|NotebookEdit` PreToolUse hook; joined installs already reach it through
  `dispatch.sh`'s `PreToolUse:Edit|Write|MultiEdit|NotebookEdit` arm (it `exec`s ownership-guard.sh).
  `dispatch.sh` needs no change; if a builder finds it does, that is a same-files edit after T-452.
- **Path reading, builtins only (no fork on the hot path; golden hook-budget):** `\` → `/`; a leading
  `/<letter>/` → `<letter>:/`; a relative path is joined to the hook's `cwd`; `.` segments dropped and
  each `..` segment removes the one before it (a loop over segments, no `realpath`, no `cd`); repeated
  `/` folded; compared case-blind (`nocasematch`, restored after). The shell is never run, so a
  path built from `$VAR` or a glob is taken as written.
- **Refused** (permission decision `deny`, reason and stderr, exact; the same lines as the shell route):
  1. the resolved path has the segment pair `.polaris/agents` followed by `/` (anything inside the
     folder, under any root):
     `⛔ refused: .polaris/agents/ is written only by the review guard`
  2. the resolved path is inside the resolved `<state>` folder, OR has the segment pair
     `polaris/model-state` followed by `/` (under any root, so a config folder the agent's shell and
     the hook disagree on is still covered):
     `⛔ refused: the session's approval mark is written only by the presence hook`
- **Not refused, nothing printed:** reads (Read, Grep, Glob are not routed here at all); a path beside
  either folder (`.polaris/agents.md`, `.polaris/x`, `polaris/model-state.bak`); a path that only
  shares a prefix (`.polaris/agents-old/x`, `.polaris/agentsx/y`, `polaris/model-state2/x`). Every
  other path continues to the ownership guard's existing gates unchanged.
- **Stays outside any guard:** hooks off, before 7.4.0 is installed, and processes started outside
  Claude Code (as review-gate-amend-T-452 § 4).
- **Executable check:** golden `write-guard` (the card of this section), through both
  `bash kit/ops/hooks/ownership-guard.sh` and `bash kit/ops/hooks/dispatch.sh PreToolUse` (joined
  route): a Write into each folder refused with its line; an Edit and a NotebookEdit into each
  refused; a Write beside each folder allowed; a prefix-only path allowed; `a/../.polaris/agents/T-1.tsv`,
  `.polaris\agents\T-1.tsv`, a `/c/…` spelling and a mixed-case `Polaris\Model-State\x.approved`
  refused; a relative path resolved against `cwd` into a folder refused; a path elsewhere produces no
  output from this check.
