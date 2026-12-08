# Sprint 32 — Kit gaps from the 2026-12-07 run (2026-12-07–)

## T-426 — a parked card can go back to ready with one command — unblock re-runs the ready gate and moves it, or says which check failed
points 3 · risk normal · landed 93d63015 (2026-12-07) · claimed 2026-12-07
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
points 5 · risk normal · landed faea26cb (2026-12-07) · claimed 2026-12-07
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
points 2 · risk normal · landed 8cc2620b (2026-12-07) · claimed 2026-12-07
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
points 3 · risk normal · landed 9e122790 (2026-12-07) · claimed 2026-12-07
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
