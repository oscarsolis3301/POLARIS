# CONTRACT: kit gaps — unblock, check teardown, closing a crashed job, the guard's own directory (v1 — 2026-12-07)
Owned by the Planner. Builders code against this and never invent beyond it.
Append-only once any dependent task is claimed: breaking changes = new `## v2` section + a migration task.
Plan: `kit-gaps` (owner, 2026-12-07: "fix kit and loose ends"). Four independent cards, one per section;
no card reads another's code, so they build side by side.

## Purpose
Close four gaps seen in the 2026-12-07 run: a blocked card had no way back to ready/ · a killed
`finish` left its golden suite running for hours · a dead bg record blocked `finish` until its budget
passed · the checkout guard judged the session's cwd, not the directory a command actually runs in.

## § 0 Cross-card rules (every card)
- **Owners** (disjoint; the ready gate proves it): § 1 alone owns `kit/ops/polaris`, `kit/ops/MANUAL.md`
  and `ops/tests/api-kit.expected`. § 3 never edits the help text — § 1 writes § 3's help wording
  (pinned in § 1.3) so the hotspot has one owner.
- **No new public function** except `cmd_unblock` (§ 1). Every other helper is `_`-prefixed (`_check_*`,
  `_bgwatch_*`, `_fin_*`, `_cg_*`) so `api-kit` and `lib-census` do not move outside § 1.
  `_bgwatch_kill` / `_bgwatch_tree` / `_bgwatch_stamp` keep their signatures and behavior (check.sh
  calls them; § 3 must not change them).
- `ops/` is the dogfood copy — never edited by these cards. `ops/tests/cli-help.expected` pins the
  INSTALLED help and is re-pinned at the next dogfood (release ritual step 5), not here.
- No version bump, no CHANGELOG, no RULES.tsv change.

## § 1 `polaris unblock <ID> -m "<why>"` (kit/ops/lib/builder.sh, `cmd_unblock`, after `cmd_release`)
The inverse of `release --to blocked`.

### 1.1 Refusals (each writes NOTHING, rc 1, one `die` line)
- no ID or no `-m` → `usage: polaris unblock <ID> -m "why"`
- run on a `feat/*` branch → `unblock: run it from the primary checkout — a builder never unblocks work`
- ID not in blocked/ → `<ID> is not in blocked/ (state: <col|unknown>)`
- the ready gate fails → ONE line per failed check, each `⛔ unblock <ID>: <check> — <detail>`, then
  `die "unblock <ID>: the ready gate failed — nothing moved"`. The checks, in this order, are exactly
  `next --do`'s (handover.sh `next_promote`), reused from drift.sh, never re-implemented:
  1. `depends_on` — every listed ID is in done/ (detail: the IDs that are not)
  2. `contract` — the named contract file exists (detail: the path)
  3. `size` — `_card_ok <points> <steps>` passes (detail: the points)
  4. `ask scope` — no `files_owned` pattern hits an unapproved `ask` rule (`rules_gate`; detail: the scope)
  5. `shared file` — `pat_overlap` finds no file shared with any card in ready/, active/ or review/
     (detail: `<pattern> with <ID>`)
  The card's `plan:` is NOT checked — a leftover keeps its slug.

### 1.2 The move (gate passed) — under `mutex_on`, one board commit
`mv blocked/<ID>.md ready/<ID>.md` · `set_fm status ready` · `set_fm owner null` · append the Notes line
`- unblocked by <WHO>: <why>` · `evt unblock <ID> "<why>"` · `board_commit "chore(board): unblock <ID>"` ·
`sync_board` · `say "<ID> → ready/ · <why>"`, rc 0. A leftover `feat/<ID>` branch is left alone.

### 1.3 Wiring (kit/ops/polaris)
Dispatch: `unblock)    shift; cmd_unblock "$@";;` beside `release)`. Help, directly after the
`release` entry, text aligned to the help column like its neighbours:
```
  unblock <ID> -m "why"          move a blocked/ card back to ready/ — the full ready gate first (deps
                                 in done/ · contract · size · ask scopes · no shared file); a failed
                                 gate moves nothing and names each check that failed
```
And § 3's wording: the `bg status | … | bg reap [<name>]` entry's last two lines become
```
                                 --max cap (the budget bounds it). reap = do a dead watchdog's kill
                                 for this folder's jobs past their budget; silent when none.
                                 reap <name> also closes a job whose runner died with no verdict:
                                 rc 1 (red), a log line saying so, and finish stops waiting on it
```
`kit/ops/MANUAL.md` gains a by-hand recipe `## Unblock — a blocked card back to ready/` beside the
Release/Retire recipes (the same steps as § 1.1–1.2). `ops/tests/api-kit.expected` gains the
`cmd_unblock` row and the new MANUAL heading row.

### 1.4 Executable check
`ops/tests/unblock-board.cmd` / `.expected` (new; hermetic fixture like `retire-board.cmd`): a blocked
card whose gate passes moves (one commit, Notes line, event) · one waiting on a card not in done/ is
refused with the `depends_on` line and nothing moves · one sharing a file with a ready card is refused
with the `shared file` line · a card not in blocked/ is refused.

## § 2 `check` — one per checkout, and nothing outlives it (kit/ops/lib/check.sh)
### 2.1 One run per checkout
- The lock file is `<git-dir of the checkout under test>/polaris-check` (`git rev-parse --git-dir`, so
  each task worktree has its own and parallel builders never block each other). Content: one line,
  `<pid> <start-epoch> <start-stamp>` (stamp = `_bgwatch_stamp <pid>`).
- At start of a goldens run (not `--scaffold`), when the file names a pid that is alive AND is still
  that process (stamp matches): print
  `⛔ check: another check is already running in this checkout (pid <pid>, started <age> ago) — wait for it, or stop it: kill <pid>`
  and exit 1, running nothing. `<age>` is `bg_age`-style (`42s` · `7m` · `3h`). Otherwise (no file,
  dead pid, other process) the file is overwritten and the run proceeds — a stale lock never blocks.
- Removed on every exit of the run that wrote it (`trap … EXIT`), and only when it still names us.
- **Skipped entirely when `POLARIS_GOLDEN_TAG` is set** — a check that a golden runs (for example a
  golden invoking `kit/ops/polaris check` on the primary) is part of the outer run, never a rival.
  A golden that tests this lock unsets `POLARIS_GOLDEN_TAG` for its inner runs.

### 2.2 Teardown
- The run's main pid is exported to its workers; each golden's timer (`_check_timer`) also ends the
  golden — whole tree, via `_bgwatch_kill` — within 5 s of noticing the main check pid is gone.
- A trap on INT/TERM/HUP in the main run kills every golden still running (the pids in
  `<tmp>/*.pid`, whole tree) before it exits.
- Observable promise: after `kill -9 <main check pid>` (the bg watchdog's Windows path), no process
  of that run — any golden or its children — is alive 30 s later, and the next `check` in that
  checkout starts (the lock names a dead pid).
- `--jobs` default, output lines, verdicts and `.polaris/check-times` are unchanged.

### 2.3 Executable check
`ops/tests/check-solo.cmd` / `.expected` (new; scratch repo like `check-runner.cmd`): a second check
while the first is running prints the § 2.1 line and exits 1 · a stale lock (dead pid) is ignored ·
after `kill -9` of a running check, its sleeping golden's process is gone within 30 s. `check-runner`
and `check-parallel` stay green unchanged.

## § 3 `bg reap <name>` closes a crashed job (kit/ops/lib/bgwatch.sh `bgwatch_reap` · kit/ops/lib/qa.sh)
- `bg reap <name>` (named only — bare `bg reap` is unchanged): when job `<name>` has no `rc`, is not
  `--serve`, its runner pid is dead or no longer ours (`bg_alive` fails, or `_bgwatch_mine` fails),
  its watchdog pid (`wpid`) is not alive, and its attempt started more than 10 s ago → write `rc`
  containing `1`, append to its log `bg: runner gone with no verdict — closed as crashed by bg reap`,
  print `reaped: <name> (crashed — runner gone, no verdict; closed red)`, rc 0. The job's cwd is NOT
  required to match (a dead runner has no owner left to protect).
- Anything else (a live runner, a live watchdog, already has `rc`) → today's behavior, unchanged.
- `bg status <name>` afterwards: rc-file-first as always → red, exit 1. `finish` no longer pends on it.
- finish's pending line for a dead record (qa.sh, the `crashed?` branch) becomes
  `background job <name> crashed? no verdict recorded — close it: bash ops/polaris bg reap <name>`.
  The running branch's line is unchanged.
- Executable check: a section appended to `ops/tests/bg-budget.cmd` / `.expected` (the SURFACES row for
  bgwatch.sh): a fake job dir with a dead runner and no watchdog → `bg reap <name>` prints the line,
  `bg status <name>` exits 1, a second `bg reap <name>` is silent.

## § 4 checkout-guard judges the directory the command runs in (kit/ops/hooks/checkout-guard.sh)
### 4.1 Worktree-targeted git
Gate 3b (`_cg_wtok`) today allows `merge` / `rebase` whose own directory — a leading `cd <dir> &&` /
`Set-Location`, or `git -C <dir>` — is a task worktree on its own `feat/<ID>` (`_cg_wtis`). It now
also allows, under exactly the same directory and chaining rules: `cherry-pick`, `reset`, `restore`,
`stash`. Still refused through 3b: `switch`, `checkout`, every `worktree` form, `clean`, `branch`,
destroyers, and anything aimed at the primary. Every existing deny line in the golden stays a deny.

### 4.2 Branch delete / rename message
The `branch` class (`git branch -D|-m|-M`) gets its own message instead of `CG_MSG` ("never switch
it" — deleting a branch switches nothing). New variable, byte-exact:
```
CG_MSG_BRANCH="a branch can hold work no card has landed — deleting or renaming one switches nothing, but it can lose commits: a done card's feat/<ID> goes with bash ops/polaris sweep --fix (git branch -D feat/<ID> is allowed once the card is in done/ and has no worktree); any other branch stays until the owner says"
```
### 4.3 One branch delete allowed
`git branch -D feat/<ID>` (exactly one branch argument, that form, `-D` only — never `-m`/`-M`) issued
from the primary is ALLOWED when `<primary>/ops/board/done/<ID>.md` exists and `<primary>/.polaris/wt/<ID>`
does not. File tests only (no fork beyond the guard's existing one placement probe). Any other branch
— including a retired or blocked card's — stays denied with § 4.2's message.
`assumed:` a retired card's branch may hold unmerged work (feat/T-422, feat/T-363 today), so there is
no safe default for deleting it — that stays the owner's call.

### 4.4 Executable check
`ops/tests/checkout-guard-denies.cmd` / `.expected`: `--test` lines for `cd <wt> && git cherry-pick X`,
`git -C <wt> cherry-pick X`, `git -C <wt> reset --hard`, `git -C <wt> stash` → `allow`; the same aimed
at the primary or at a worktree on another branch → deny; `git -C <wt> switch main` → deny; `git branch
-D feat/T-1` with T-1 in a fixture done/ and no worktree → `allow`; with a worktree, or T-1 not in done/,
or `-m` → `deny:branch`; the pinned message line for `branch` is § 4.2's. `hook-dispatch` stays green.

## § 5 `unblock` and the setup pre-approval (v1.1 — 2026-12-12, plan fast-runs)
§ 1 added a dispatched verb without deciding it in setup's narrow pre-approval (never-stall.md § 8),
so the setup-narrow golden's "every dispatched verb is decided" line reds on `unblock`.
- Decision: `unblock` is EXCLUDED — deliberately not pre-approved, the same class as `approve` (a move
  a human decides). It is NOT added to `_NARROW_VERBS`, `PERMS` or `kit/.claude/settings.json`; no allow
  rule is added anywhere, and the pre-approved verb counts do not change.
- Every literal list of the excluded verbs names it: the `_NARROW_VERBS` comment in
  `kit/ops/bootstrap.py` and the exclusion `case` in `ops/tests/setup-narrow.cmd`.
- `assumed:` taken by the conductor as the safe default while the owner was away; pre-approving
  `unblock` later is the owner's decision.
- Check: `bash kit/ops/polaris check --only setup-narrow,perm-tools` green.

## Changelog
- v1 2026-12-07: created for plan kit-gaps (four cards, one per section).
- v1.1 2026-12-12: § 5 — `unblock` excluded from setup pre-approval (plan fast-runs).
