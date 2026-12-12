# Sprint 32 — Kit gaps from the 2026-12-07 run (2026-12-07–)

## T-426 — a parked card can go back to ready with one command — unblock re-runs the ready gate and moves it, or says which check failed
points 3 · risk normal · landed 93d63015 (2026-12-07) · claimed 2026-12-07 → done 2026-12-07
files touched: kit/ops/MANUAL.md, kit/ops/lib/builder.sh, kit/ops/polaris, ops/tests/api-kit.expected, ops/tests/unblock-board.cmd, ops/tests/unblock-board.expected

### Why
On 2026-12-07 card T-422 was parked in blocked/ after a builder hit a time cap. Nothing could put it
back: the only way forward was retiring it and filing a copy (T-425). Add `polaris unblock <ID> -m
"why"` (kit-gaps.md § 1): it re-runs the same ready gate `next --do` uses (deps in done/, contract,
size, ask scopes, no shared file with ready/active/review), and on a pass moves the card from
blocked/ to ready/ in one board commit with a Notes line; on a fail it moves nothing and names each
check that failed. `cmd_unblock` goes in builder.sh right after `cmd_release` (it is release --to
blocked in reverse). This card is the one owner of `kit/ops/polaris` this run, so it also writes the
`bg reap <name>` help wording pinned in § 1.3 for the sibling bg card.

### Acceptance
- [ ] A blocked card that clears the gate lands in ready/ with status ready, the Notes line, an `unblock` event and ONE `chore(board): unblock <ID>` commit
- [ ] A blocked card waiting on a card not in done/, or sharing a file with a ready card, is refused with the § 1.1 line and nothing moves
- [ ] A card not in blocked/, a missing -m, and a feat/* branch are refused, writing nothing
- [ ] Help shows the § 1.3 unblock entry and the new bg reap wording; MANUAL has the by-hand recipe; api-kit re-pinned

## T-427 — a check never runs twice in one checkout and never outlives its caller — a second one says so, and killing the first takes its goldens with it
points 5 · risk normal · landed faea26cb (2026-12-07) · claimed 2026-12-07 → done 2026-12-07
files touched: kit/ops/lib/check.sh, ops/tests/check-solo.cmd, ops/tests/check-solo.expected

### Why
On 2026-12-07 an unwatched `finish` (→ tools/proof.sh → `kit/ops/polaris check`) kept its golden
workers running for 3.5 hours after its caller was gone, and every later check competed with it and
crawled. A `watch` job killed at its budget also left `check` children alive on Windows/Git Bash —
the bg kill is `kill -9`, so no trap in check ever runs. Two fixes in check.sh (kit-gaps.md § 2):
(1) a per-checkout lock in the checkout's own git dir, so a second check in the same checkout prints
one ⛔ line naming the first one's pid and exits 1 instead of silently competing (skipped inside a
golden, so nested checks still work); (2) teardown that does not depend on a trap: each golden's
timer notices the main check pid is gone and kills its golden's whole tree within 5 s, plus a trap
for the polite signals.

### Acceptance
- [ ] A second check in the same checkout while one runs prints the § 2.1 line and exits 1, running nothing
- [ ] A lock naming a dead pid is ignored and overwritten
- [ ] After `kill -9` of a running check, its goldens' processes are gone within 30 s and the next check starts
- [ ] check-runner and check-parallel unchanged and green; no new public function (lib-census unchanged)

## T-428 — a background job whose runner died can be closed with bg reap <name>, so finish stops waiting on it
points 2 · risk normal · landed 8cc2620b (2026-12-07) · claimed 2026-12-07 → done 2026-12-07
files touched: kit/ops/lib/bgwatch.sh, kit/ops/lib/qa.sh, ops/tests/bg-budget.cmd, ops/tests/bg-budget.expected

### Why
On 2026-12-07 a background job's runner died without writing a verdict. `finish` then printed
"crashed? no verdict recorded" and refused to close until the job's budget passed, and `bg reap`
did nothing because it only kills live runners (bgwatch.sh `bgwatch_reap`). The only way out was
`bg run <same-name> --force`. Teach `bg reap <name>` to close such a record (kit-gaps.md § 3): when
the runner and its watchdog are both gone and there is no rc, write rc 1 with a log line saying it
crashed, so `bg status` reads red and `finish` moves on. finish's pending line names that command.

### Acceptance
- [ ] `bg reap <name>` on a dead-runner, dead-watchdog, rc-less job prints the § 3 line and writes rc 1
- [ ] `bg status <name>` then exits 1; a second `bg reap <name>` is silent
- [ ] A live runner or live watchdog is untouched (bare `bg reap` behavior unchanged)
- [ ] finish's dead-record pending line names `bash ops/polaris bg reap <name>`

## T-429 — the checkout guard judges the folder a git command really runs in — a builder can cherry-pick into its own worktree, and deleting a branch gets an honest message
points 3 · risk normal · landed 9e122790 (2026-12-07) · claimed 2026-12-07 → done 2026-12-07
files touched: kit/ops/hooks/checkout-guard.sh, ops/tests/checkout-guard-denies.cmd, ops/tests/checkout-guard-denies.expected

### Why
On 2026-12-07 a subagent builder, whose shell stays in the primary checkout, could not bring a commit
into its own task worktree: `git -C .polaris/wt/<ID> cherry-pick …` was refused as if it ran in the
primary. The guard already reads the command's own folder for merge and rebase (gate 3b,
`_cg_wtok`); extend the same rule to cherry-pick, reset, restore and stash (kit-gaps.md § 4.1), still
refusing all of them in the primary. Also, `git branch -D feat/<ID>` was refused with "never switch
it", which is wrong — deleting a branch switches nothing. Give the branch class its own message
(§ 4.2) and allow the one safe case: `git branch -D feat/<ID>` when the card is in done/ and has no
worktree (§ 4.3). Retired cards' branches stay refused — they may hold unmerged work.

### Acceptance
- [ ] `cd <wt> && git cherry-pick X` and `git -C <wt> cherry-pick|reset|stash …` on that worktree's own feat/<ID> → allow
- [ ] The same aimed at the primary, or at a worktree on another branch, and `git -C <wt> switch main` → deny
- [ ] `git branch -D feat/T-1` with T-1 in done/ and no worktree → allow; otherwise, and every `-m`/`-M` → deny:branch with the § 4.2 message
- [ ] Every existing deny line in checkout-guard-denies still denies; hook-dispatch green

## T-430 — a lessons file for fast runs, so the next kit update and every lead read one page instead of four runs of notes
points 3 · risk normal · landed 5b7fc940 (2026-12-12) · claimed 2026-12-12 → done 2026-12-12
files touched: docs/spikes/fast-runs.md

### Why
The lead of four measured runs (the wizard measurement, Okta, mass-resolve, and the two kit plans
built here on 2026-12-07) keeps what made runs fast or slow in a private memory note. The next kit
update needs that as one page an agent can scan in a minute, with each lesson marked as already in
the kit, built but not released, or not in the kit at all. This card writes that page. It changes no
code.

**Read these first, in this order** (numbers copied exactly; paraphrase only, never transcript text —
that is `docs/spikes/`'s folder rule):
1. `C:/Users/oscar/.claude/projects/C--Users-oscar-Projects-POLARIS/memory/arc-run-speed-lessons.md`
   — the lead's own notes, the main source.
2. The approved plan file `C:/Users/oscar/.claude/plans/user-creation-multi-step-wizar-lovely-nest-of-49530d40-45ec-4f2d-a5ec-34507ef639c9.md`, section "Job 1 — the lessons file" — the seven-part shape
   and the example rules. Job 2 there is not this card's work.
3. `docs/sprints/sprint-31.md` — cards T-375, T-376, T-398, T-402, T-408 to T-410, T-418 to T-425.
4. `docs/sprints/sprint-32.md` — cards T-426 to T-429.
5. `kit/ops/VERSION` — the released kit is 7.3.1.

**The page has seven parts, in this order:**
1. How to use this file (about 3 lines) and a legend of the three status tags.
2. The rules, one imperative line each, grouped by moment: before the run · planning · building ·
   checking · shipping · leading another chat. About 40 in all.
3. Evidence table: each run, its clock time, and what moved it.
4. What failed and what it cost: a table.
5. What the kit should do by default: a table with exactly four columns — lesson, proposed default,
   the kit file it belongs in, status.
6. Ready-to-send texts: the opening brief (from the approved plan), the progress line, the final
   hand-over format, the PR description skeleton, and the pattern for a line the owner pastes.
7. Open decisions for the owner before the update is planned.

**Status tags.** Every rule (and every row of part 5) carries exactly one tag, written exactly as:
`in kit 7.3.1` · `built, unreleased` (on main, not released: sprint 31's T-418 to T-425 and all of
sprint 32) · `not in kit`. Check each tag against the kit source — `bash ops/polaris find <symbol>`,
the role files under `kit/ops/roles/`, `kit/ops/PROTOCOL.md` — never from memory.

**Style.** Written for agents to scan: plain everyday words, short lines, tables where they help, no
emojis.

### Acceptance
- [ ] `docs/spikes/fast-runs.md` exists with the seven parts in order
- [ ] every rule and every part-5 row carries exactly one of the three status tags
- [ ] every number matches the memory note or the sprint reports; no transcript text
- [ ] part 5 has the four columns: lesson, proposed default, kit file, status
- [ ] the map names the file (map_delta, written at land)

## T-431 — the self-test expects finish to name bg reap for a crashed background job, so CI is green again on all three systems
points 1 · risk normal · landed ec5ff3e4 (2026-12-12) · claimed 2026-12-12 → done 2026-12-12
files touched: kit/ops/lib/selftest/policy.sh, ops/contracts/bg-jobs.md

### Why
T-428 (`ops/contracts/kit-gaps.md` section 3) changed finish's pending line for a background job that
died without a verdict: it now says `crashed? no verdict recorded — close it: bash ops/polaris bg reap <name>`
(`kit/ops/lib/qa.sh` near line 851). The self-test drill in `kit/ops/lib/selftest/policy.sh` (about
lines 979 to 983) still greps finish's output for `bg status bxghost`, so the suite failed on Linux,
macOS and Windows at the last close-out. Make that drill expect `bg reap bxghost` and fix its failure
message to match (it should say the line must name bg reap). Leave line ~977 alone: that one RUNS
`bg status bxghost` to prove rc 3, which is still correct.

Then search the whole repo for any other place still pinned to the old wording (finish naming
`bg status` for a crashed job) and fix it here:
- `ops/contracts/bg-jobs.md` § "finish gains a bg guard" still says dead-pid unknowns "name
  `bg status <name>`". Contracts are append-only: add one line under that paragraph saying T-428
  (kit-gaps.md § 3) replaced this with `bg reap <name>`; do not rewrite the old line.
- `ops/lib/selftest/policy.sh` is the installed copy (RULES-guarded, `ops/lib/`); do NOT edit it —
  it refreshes at the next dogfood. Say so in Notes.
- Anything else you find outside `files_owned`: STOP and hand back with the path.

### Acceptance
- [ ] the finish-guard drill greps for `bg reap bxghost`, not `bg status bxghost`
- [ ] `bg-jobs.md` carries the one-line supersede note
- [ ] no other kit file pins the old finish wording

## T-432 — "Setup leaves unblock out of its pre-approvals on purpose, so the setup check is green again"
points 1 · risk normal · landed 0a17d8d5 (2026-12-12) · claimed 2026-12-12
files touched: kit/ops/bootstrap.py, ops/tests/setup-narrow.cmd

### Why
T-426 added the top-level verb `unblock` to ops/polaris but never decided whether setup pre-approves
it. The setup-narrow golden checks that every dispatched verb is either pre-approved or a named
exclusion, so it now prints `unblock` as undecided and the close-out stays red. The decision
(ops/contracts/kit-gaps.md § 5) is to leave it out on purpose, the same class as `approve`: it moves
a blocked card back to work, which a person decides. So this change only names `unblock` in the two
literal lists of excluded verbs; it adds no permission anywhere.

assumed: excluded rather than pre-approved — the conductor's safe default while the owner was away;
pre-approving it later is the owner's call and out of scope.

### Acceptance
- [ ] `kit/ops/bootstrap.py`: the comment above `_NARROW_VERBS` names `unblock` among the verbs left
- [ ] `ops/tests/setup-narrow.cmd`: the exclusion `case` (`bg|watch|approve|uninstall|reap|step`)
- [ ] `bash kit/ops/polaris check --only setup-narrow,perm-tools` green.
