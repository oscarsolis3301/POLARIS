# CONTRACT: worktree-liveness            (v1 — 2026-09-01)
Owned by the Planner. Builders code against this and never invent beyond it.
Append-only once any dependent task is claimed: breaking changes = new `## v2` section + a migration task.
Plan: `plans/v2.md` WS1 + WS5 (plan slug `cant-eat-itself`, POLARIS 6.2.0). Tasks: T-092 (workspace.sh
primitives) · T-093 (hook beat touches + guard verbs — see shared-checkout.md v2.5) · T-097 (core.sh lock
meta + steals) · T-098 (builder.sh beats, resume gate, release) · T-099 (integrate.sh done) · T-100
(observe.sh sweep + orphan grace) · T-103 (uninstall die) · T-104 (drills `wtreap` + selfland assert) ·
T-096 (KEYS row, MANUAL recipes, PROTOCOL row — the W1 api-kit owner).

## Purpose
No session removes a worktree it cannot prove dead. A sibling's seal fan-out ran `done ARC-428`, which
`git worktree remove --force`d a worktree another session was still typing in; everything uncommitted
died. This seam separates the ONE removal primitive (`wt_remove`, workspace.sh) and its liveness signal
(the beat file) from every caller — `done`, `release`, `sweep --fix`, `resume` — so each caller's decision
is a row in ONE table, not a judgement call. `--force` leaves lib code for good; dirty worktrees are
archived (`archive/`, never `rm`), and a live one is LEFT with a note that names the next step.

## Interface — the beat (the liveness signal; content-first, mtime fallback)
- File: `$GCD/worktrees/<ID>/polaris-beat` (git's own per-worktree dir; dies with the worktree).
  Content = epoch seconds (written by `beat_touch`), OR empty (mtime-only `: >` touches from the hooks
  and the entry preamble). Reader: content first; empty/non-numeric → `stat -c %Y || stat -f %m`;
  absent or unreadable → idle (age 999999). `echo 1 > <beat>` fakes idle in drills (backdate).
- **Liveness is beat-only.** The lock's sid/pid lines (below) inform MESSAGES and the same-session
  exception; they never decide a removal.
- Writers (every one best-effort, `2>/dev/null || true`, zero forks):
  - `beat_touch <ID>` from `cmd_claim`, `cmd_resume`, `cmd_verify`, `cmd_handoff` (T-098).
  - `kit/ops/polaris` preamble, builtins only, placed BELOW the `EVENTS=` line and never on the
    `_match|_rules|_guard` path (T-101 — pinned line):
    `case "$PWD" in */.polaris/wt/*) _w="${PWD##*/.polaris/wt/}"; _w="${_w%%/*}"; : > "$GCD/worktrees/$_w/polaris-beat" 2>/dev/null || true;; esac`
  - `kit/ops/hooks/checkout-guard.sh` at gate 2 (the `*/.polaris/wt/*` cwd branch — T-093):
    `_p="${CWD//\\//}"; _w="${_p##*/.polaris/wt/}"; _w="${_w%%/*}"; : > "${_p%%/.polaris/wt/*}/.git/worktrees/$_w/polaris-beat" 2>/dev/null || true`
  - `kit/ops/hooks/ownership-guard.sh` directly after its `WT_ID=`/`PRIMARY=` anchor (:207-209 — T-093):
    `[ -n "$WT_ID" ] && : > "$PRIMARY/.git/worktrees/$WT_ID/polaris-beat" 2>/dev/null || true`
  - `readonly-allow.sh` NEVER writes (its contract: only ever allows, touches nothing).

## Interface — `kit/ops/lib/workspace.sh` (T-092; all top-level, bash 3.2-safe; api-kit rows below)
```
beat_touch <ID>            # write epoch to the beat; mkdir -p the worktrees dir first; rc 0 always
beat_age <ID>              # prints seconds since the beat (999999 when absent/unreadable); rc 0
beat_live <ID>             # rc 0 iff beat_age < cfg wt_live_minutes 15 × 60 (non-numeric cfg ⇒ 15)
wt_remove <ID> <caller>    # caller ∈ done|release|sweep · rc 0 removed · 1 LEFT · 2 archived
```
`wt_remove` rules:
- dirty ⇔ `git -C <wt> status --porcelain` prints anything (untracked included).
- remove = `git -C "$PRIMARY" worktree remove "<wt>"` (NO `--force`, ever) + `git worktree prune`.
- archive = `mkdir -p "$PRIMARY/.polaris/wt-archive"` · `mv "<wt>" "$PRIMARY/.polaris/wt-archive/<ID>-<epoch>"`
  · `rm -f "<archive>/.git"` (the worktree pointer file — the bytes stay, git forgets it) ·
  `git -C "$PRIMARY" worktree prune`. Any `mv`/git failure ⇒ rc 1 + one note; never `die`, never partial.
- Output prefixes (pinned, ONE line each, greppable by drills):
  `worktree removed` · `worktree LEFT` · `worktree archived → .polaris/wt-archive/<ID>-<epoch>`
- The grep `worktree remove --force` returns 0 lines across `kit/ops/lib/*.sh` after W2 (T-092 removes
  none itself — builder.sh:331 is T-098's, integrate.sh:101 is T-099's; T-092's own verify asserts
  workspace.sh never introduces one).

### The decision table — caller × dirty × live (every row is an assertion in drill `wtreap`)
| caller | clean + idle | clean + LIVE | dirty + idle | dirty + LIVE |
|---|---|---|---|---|
| `done` (T-099) | remove, rc 0; then `branch -D feat/<ID>` | LEAVE, rc 1 + note; local branch KEPT | archive, rc 2; then `branch -D` | LEAVE, rc 1, louder note; branch kept |
| `release`, own lane (cwd inside the wt) | remove, rc 0 (branch kept, as today) | same — own lane is live by definition | archive, rc 2; EBUSY (Windows: cannot mv your own cwd) ⇒ LEAVE rc 1 + `cd out of .polaris/wt/<ID> and run: bash ops/polaris sweep --fix` | same |
| `release`, from outside the wt | remove, rc 0 | remove, rc 0 (a clean live worktree loses nothing) | archive, rc 2 | **DIE** — see the die text below (the caller dies BEFORE any board write) |
| `sweep --fix` (T-100) | remove; + `branch -D` when the task is in `done/` | report only (LIVE line) | archive | report only |

`done`'s kept-branch note (pinned): `branch feat/<ID> kept — checked out in a live worktree; sweep --fix finishes the cleanup once idle`
`done` runs `branch -D` ONLY after `wt_remove` returned 0 or 2 — never on a LEFT worktree.
Own-worktree `done` is designed OUT rather than handled: under `landing: self` the handoff just beat, so
`done` on the builder's own worktree hits clean+LIVE ⇒ LEFT + kept branch, and a later idle
`sweep --fix` finishes it (drill_selfland's new assertion, below). Nothing ever removes the worktree a
session is standing in.

### Die texts (pinned, byte-exact, ONE line each — `<n>` = beat age in seconds, `<beatfile>` absolute)
- `resume` (T-098): `resume refused: .polaris/wt/<ID> is live (beat <n>s ago) — another session is inside it. Takeover is explicit: rm "<beatfile>" then re-run (or work from inside that worktree)`
- `release` (T-098): `release refused: .polaris/wt/<ID> is live (beat <n>s ago) and dirty — another session may be working there; if you are sure it is dead: rm "<beatfile>" then re-run`

## Interface — lock meta grows two lines (core.sh `lock_take`, T-097)
`$LOCKS/<ID>/meta` lines: 1 epoch · 2 who · 3 id · **4 `$CLAUDE_CODE_SESSION_ID` or `-`** · **5 `$CLAUDE_PID`
or `-`**. Both env vars are exported into every Bash-tool environment (probed 2026-09-01) and stable for
the whole session, unlike `$$`. Every existing 3-line parser keeps reading lines 1-3 (`sed -n Np`); a
missing line reads `-`. `cmd_resume`'s own adopt-and-refresh write (builder.sh:592) writes all five.
- `resume` (T-098): `beat_live` AND lock line 4 ≠ my sid (or `-`) ⇒ die with the resume text above;
  live AND line 4 == my sid ⇒ allowed (a compacted session re-entering its own task); idle ⇒ adopt.
- `sweep` STALE line (T-100) gains ` · last activity <m>m ago · session alive|gone` — alive = line 5 pid
  answers `ps -W` (Windows, ONE call per sweep) else `kill -0`; `-` ⇒ `session gone`.
- park stash names carry `<epoch>-<sid8|pid>` (below); bg job dirs record `sid` (bg-jobs.md v2).

## Interface — the steals become pid-aware (T-092 lease, T-097 mutex)
- Lease (`int_on`, workspace.sh:111-113): steal iff `age > sm*60` AND (`$lease/pid` absent OR dead OR
  `age > 2*sm*60`). T-092 changes ONLY this predicate (dead = `kill -0` fails, or on Windows the pid is
  absent from ONE `ps -W` listing). The re-stamp that keeps a slow suite from looking abandoned lives in
  integrate.sh (T-099, W2): `land`/`seal` run `date +%s > "$LOCKS/.int-lease/epoch" 2>/dev/null || true`
  after each suite command and after each per-task land, only while `INT_HELD` is set.
- Mutex (`mutex_on`, core.sh:222): steal iff `age > 120` AND (`$MUTEX/pid` absent OR dead), OR `age > 1200`.
  The existing 120 s age-only steal is what let a slow board write get stolen mid-flight.
- `sync_board` (core.sh:297): re-stamp `$MUTEX/epoch` at the top of each retry iteration when
  `$MUTEX/pid` == `$$`; the remote tip is `git ls-remote origin refs/heads/polaris/board | cut -f1`
  — never bare `FETCH_HEAD` (a concurrent fetch of another ref moves it).
- Orphan-lock drop (`cmd_sweep`, T-100): a lock with no active/review task and age < 120 s is reported as
  `(age <s>s — younger than 120s, left alone: a claim may be mid-flight)` and NEVER dropped, `--fix` or not.

## Interface — park / unpark (T-092, workspace.sh:169-207)
- Stash name: `polaris/park-<epoch>-<sid8|pid>` — `sid8` = first 8 chars of `$CLAUDE_CODE_SESSION_ID`,
  else `$$`. `park` prints the stashed paths (`git stash show --name-only` of the new stash, indented
  three spaces) so the session whose dirt it was can see it went somewhere.
- `unpark` pops only OUR newest park (name suffix == my sid8|pid); none of ours ⇒ note naming how many
  parks exist and `--any`. `unpark --any` pops the newest park of anyone (crash recovery, explicit).
- `cmd_status` (T-100) lists parks: one line each `park: <name> · <age>m · <why>`.
- The six auto-park call sites (integrate.sh:246,343,424,562,667 · admin.sh:368) are NOT edited — they
  call `park`, which now names itself. (Dedicated integrate worktree = IDEAS.md, architecture change.)

## Interface — `wt_add <ID> [resume]` (T-092)
With `resume` and no local `feat/<ID>`: create it from `<base>` and print ONE note:
`⚠ feat/<ID> did not exist — recreated from <base>; earlier commits, if any, are on origin/feat/<ID> or were deleted by done/release`.
`cmd_resume` (T-098) passes `resume`; `cmd_claim` does not.

## Interface — `sweep` lines (T-100; pinned shapes, `<s>` seconds, `<m>` minutes, `<col>` the task's column)
- `   LIVE worktree: .polaris/wt/<ID> (beat <s>s ago) — left alone`
- `⚠ IDLE worktree: .polaris/wt/<ID> (task <col>, beat <m>m ago, clean) — sweep --fix removes it`
- `⚠ IDLE worktree: .polaris/wt/<ID> (task <col>, beat <m>m ago, dirty) — sweep --fix archives it`
- STALE lock line: existing text + ` · last activity <m>m ago · session alive` (or `session gone`).
- `⚠ ORPHAN lock: <ID> (age <s>s — younger than 120s, left alone: a claim may be mid-flight)`
- The worktree pass iterates `git -C "$PRIMARY" worktree list --porcelain` paths under `.polaris/wt/`;
  `--fix` calls `wt_remove <ID> sweep` and, on rc 0 with the task in `done/`, `branch -D feat/<ID>`.
  Today's `integrate/<date>` branch is never touched. `sweep --fix` also prunes
  `.polaris/handover/<sid>/` dirs older than 24 h (role-handover.md) and `.polaris/bg/.archive/*`
  older than 24 h (bg-jobs.md v2).

## Interface — `.polaris/wt-archive/` + `uninstall` (T-103, admin.sh:661+)
Layout: `$PRIMARY/.polaris/wt-archive/<ID>-<epoch>/` = the worktree's files minus `.git`. Nothing in the
kit ever deletes an archive. `cmd_uninstall` dies BEFORE its existing worktree check when the dir is
non-empty (pinned): `<n> archived worktree(s) in .polaris/wt-archive/ — uncommitted work lives there; move it out (or delete it yourself) before uninstall`.
The existing `N POLARIS worktree(s) still checked out — run: ops/polaris sweep --fix` die becomes TRUE
(sweep gains the worktree pass); a live worktree still blocks uninstall — by design.

## CONVENTIONS key (T-096 registers the row; `beat_live` reads it via `cfg`)
`wt_live_minutes	6.2.0	15	a task worktree counts as live for 15 minutes after its last beat; done/release/sweep never remove a live worktree`

## MANUAL.md recipes (T-096) + PROTOCOL row (T-096)
- MANUAL:100 and :122 lose `--force`: the by-hand release/done recipes read "`bash ops/polaris sweep --fix`
  removes it once idle; by hand only when the beat file is older than `wt_live_minutes`:
  `git worktree remove .polaris/wt/<ID>` (never `--force`; a dirty one is moved to `.polaris/wt-archive/`)".
- PROTOCOL § N CHATS table gains ONE row (byte-exact):
  `| a worktree that is not yours | a worktree is removed only by wt_remove, only when idle — never by hand; sweep --fix reaps idle ones | \`bash ops/polaris sweep\` shows beat age |`

## Executable check — drill `wtreap` (T-104, history.sh, gated after `drill_selfland`; label `wtreap`)
Fixture: the spine's throwaway repo; `export CLAUDE_CODE_SESSION_ID=drill-sid` for the claiming session.
1. claim `T-WR1` → dirty its worktree (untracked file) → backdate the beat (`echo 1 > <beat>`) → hand-land
   (fixture `landing: integrator`, land + seal by the spine's recipe) → `done T-WR1` prints
   `worktree archived`, rc 0; `.polaris/wt-archive/T-WR1-*/` holds the dirty file's bytes; `feat/T-WR1` gone.
2. claim `T-WR2` → fresh beat → land → `done T-WR2` prints `worktree LEFT`, `branch feat/T-WR2 kept`;
   the worktree dir still exists; `git branch --list feat/T-WR2` non-empty.
3. claim `T-WR3` → dirty + fresh beat → `release T-WR3` from the PRIMARY dies (rc ≠ 0) and the message
   names the beat file path; `rm <beat>` → `release T-WR3` prints `worktree archived`.
4. claim `T-WR4` → fresh beat → from the primary with a DIFFERENT `CLAUDE_CODE_SESSION_ID`,
   `resume T-WR4` dies `resume refused`; with the SAME sid, `resume T-WR4` succeeds.
5. `sweep` prints `LIVE worktree: .polaris/wt/T-WR4`; backdate → `sweep` prints `IDLE worktree … clean`;
   `sweep --fix` removes it; a dirty backdated one is archived by `sweep --fix`.
6. Assert rcs and file states, never message presence alone (Learned log: trust the rc).
`drill_selfland` gains (T-104): after case (a)'s self-landed handoff, the handoff's OWN worktree still
exists (`worktree LEFT` in the land tail) and a later backdated `sweep --fix` removes it.
Budget: ~44 s; scratch under `scratchpad/T-104/` only.

## api-kit rows (ONE golden owner per wave — key-registry.md §7)
- W1 (T-096 writes): `kit/ops/lib/workspace.sh	fn	beat_age` · `…	beat_live` · `…	beat_touch` · `…	wt_remove`
  + the `kit/ops/KEYS.tsv	key	wt_live_minutes` row + `kit/ops/hooks/checkout-guard.sh	fn	mutating_other`
  (shared-checkout v2.5).
- W3 (T-104 writes): `kit/ops/lib/selftest/history.sh	fn	drill_wtreap`.
- T-092/T-093/T-097/T-098/T-099/T-100 add NO other fn at any depth, no `#` heading, no KEYS row.

## Invariants
- `--force` never returns to `git worktree remove` in lib code; the only removal primitive is `wt_remove`.
- A live worktree (beat younger than `wt_live_minutes`) is never removed or archived by anyone except the
  session inside it (`release` own-lane) — and never by `done`.
- Dirty worktrees are archived, never deleted; archives are the human's to delete.
- Liveness is decided by the beat alone; sid/pid decide messages and the same-session exception only.
- Every writer of the beat is best-effort and fork-free; a missing worktrees dir is silently skipped.
- Existing 3-line lock parsers keep working; a missing line reads `-`.

## Example
```
$ bash ops/polaris done T-101          # T-101's builder is still inside .polaris/wt/T-101 (beat 40s ago)
✅ T-101 → done/ (landed 3f2a…)
   worktree LEFT: .polaris/wt/T-101 is live (beat 40s ago)
   branch feat/T-101 kept — checked out in a live worktree; sweep --fix finishes the cleanup once idle
```

## v1.1 — the beat writers redirect stderr FIRST (2026-09-01, board amendment; proved live by the T-093 lane)
v1 pinned the beat touches as `: > "$file" 2>/dev/null || true`. Bash applies redirections LEFT TO RIGHT:
the `>` open runs while stderr is still the terminal, so when `$GCD/worktrees/<ID>/` does not exist (a
`.polaris/wt/` path that is not a git worktree, a hook fired before `wt_add`, a CI checkout) every Bash call
from a worktree printed `No such file or directory` — a hook that is supposed to be silent talking on every
turn. The correction is ordering only: `2>/dev/null` BEFORE the `>`. Pinned, byte-exact, for ALL FOUR writers:
- `kit/ops/polaris` preamble (T-101 — MUST use this form, not v1's):
  `case "$PWD" in */.polaris/wt/*) _w="${PWD##*/.polaris/wt/}"; _w="${_w%%/*}"; : 2>/dev/null > "$GCD/worktrees/$_w/polaris-beat" || true;; esac`
- `kit/ops/hooks/checkout-guard.sh` gate 2 (T-093 shipped this form):
  `_p="${CWD//\\//}"; _w="${_p##*/.polaris/wt/}"; _w="${_w%%/*}"; : 2>/dev/null > "${_p%%/.polaris/wt/*}/.git/worktrees/$_w/polaris-beat" || true`
- `kit/ops/hooks/ownership-guard.sh` after the `WT_ID=`/`PRIMARY=` anchor (T-093 shipped this form):
  `[ -n "$WT_ID" ] && : 2>/dev/null > "$PRIMARY/.git/worktrees/$WT_ID/polaris-beat" || true`
- `beat_touch` (workspace.sh, T-092 — told mid-build): the epoch write is
  `printf '%s\n' "$(date +%s)" 2>/dev/null > "$GCD/worktrees/$1/polaris-beat" || true` (after its `mkdir -p`,
  which is itself `2>/dev/null || true`).
Every other v1 rule stands: best-effort, zero forks in the hooks, a missing dir is silently skipped, the
verdict never changes. The `wtreap` drill (T-104) adds one assertion: a hook payload from a
`.polaris/wt/T-NOPE` cwd whose worktrees dir does not exist produces EMPTY stderr and the normal verdict.

## v1.2 — never remove the ground you are standing on (2026-09-02, T-114 · T-115; the ARC-428 class, observed live)

**v1's own words were the bug.** § The decision table closes with "Own-worktree `done` is designed OUT
rather than handled: under `landing: self` the handoff just beat, so `done` on the builder's own
worktree hits clean+LIVE ⇒ LEFT + kept branch … Nothing ever removes the worktree a session is
standing in." That reasoning holds only while the beat stays fresh. It does not.

Observed live on 2026-09-02, T-104's lane: a builder runs `handoff` FROM its worktree, so `$SELF` is
`.polaris/wt/<ID>/ops/polaris` — the running script lives inside the worktree. `cmd_handoff` beats
once (builder.sh:213) and then the landing tail runs lease wait → `land` → `seal` → suite →
fan-out, with NOTHING re-beating. That tail outran `wt_live_minutes` (15). The `self_land` fan-out
then ran `( cd "$PRIMARY" && "$SELF" done "$tid" )` for every landed review task INCLUDING its own
id; `done <own-ID>` saw clean+IDLE, `wt_remove` returned 0, the worktree was deleted, `$SELF`
vanished mid-execution, and every remaining `done` in the loop failed — stranding six landed tasks
in `review/` with their worktrees orphaned (beats 14–79 minutes old at the time of writing).

Beat age must NEVER be able to license removing the running script's own directory. Two narrow
guards, one per file, both mandatory before 6.2.0 ships:

### Guard 1 — `wt_remove` refuses when the target holds the running script or the caller's cwd (T-114, `kit/ops/lib/workspace.sh`)
- Evaluated **BEFORE** the liveness/dirty decision, so no beat age, no caller and no `--fix` can
  override it. It is a hard refusal: **LEFT, rc 1**, nothing touched, for EVERY caller
  (`done`, `release`, `sweep`) and every cell of the decision table.
- Two conditions, either one refuses, both resolved to absolute real paths before comparison (the
  worktree path may arrive with mixed separators on Windows — normalize the same way `next_route`
  does for bg cwds):
  1. `$SELF` (the running script, resolved absolute) is inside the target worktree.
  2. `$PWD` is the target worktree or inside it.
- Pinned notes (prefix `worktree LEFT: ` unchanged so the existing drill greps still match):
```
worktree LEFT: .polaris/wt/<ID> holds the running script — never remove the ground you are standing on; a later sweep --fix finishes it once the session is gone
worktree LEFT: .polaris/wt/<ID> is your current directory — cd out and run: bash ops/polaris sweep --fix
```
  The `$SELF` note wins when both conditions hold.
- **Inline the guard: NO new top-level function** (the shared-checkout v1.1 precedent). The api-kit
  census of `workspace.sh` is unchanged.
- The decision table above is amended by one sentence that outranks every row: *a target worktree
  containing `$SELF` or `$PWD` is LEFT rc 1 regardless of caller, dirt or beat age.* Rows otherwise
  stand exactly as v1 wrote them.

### Guard 2 — the seal fan-out skips its own task (T-115, `kit/ops/lib/builder.sh`, `self_land`)
- The `for f in "$BOARD/review/"*.md` loop that follows a successful `seal` MUST skip `$tid` = the
  lane's own `$id` and leave that one `done` to the next `sweep --fix` / the next session. v1 already
  says own-worktree `done` is "designed out"; the loop never implemented it.
- Pinned note, emitted once, after the loop, only when the own id was skipped:
```
<ID> stays in review/ — a lane never runs done on its own task; the next sweep --fix or session finishes it
```
- Everything else in `self_land` is unchanged: same ordering, same rc semantics, same refusals.
- Guard 2 alone is NOT sufficient and Guard 1 alone is NOT sufficient: Guard 2 removes the observed
  trigger, Guard 1 makes the whole class impossible (`sweep --fix` from inside a worktree, a hand-run
  `done`, any future caller). Ship both.

### The beat file may legitimately be EMPTY — do not "fix" `beat_touch`
`beat_age` reads content FIRST and falls back to the file's mtime (`stat -c %Y`, then `stat -f %m`).
That fallback is the DESIGNED path, not a workaround: three of the four beat writers are the zero-fork
hooks, whose whole point is `: 2>/dev/null > "$file"` — a truncate that updates mtime and forks
nothing (v1.1). An empty `polaris-beat` is therefore CORRECT and reads as fresh. Nobody may "repair"
those writers into writing content, and nobody may make `beat_age` treat empty as absent — that would
silently mark every hook-beaten worktree idle and re-arm exactly the failure this section exists to
end. `echo 1 > <beat>` stays the documented drill backdate.

### Executable check (T-114 owns the regression proof; both directions)
A fixture worktree whose beat is deliberately backdated PAST `wt_live_minutes`, with the CLI under
test living inside that worktree, must still be LEFT by `done` and by `sweep --fix`, rc 1, with the
pinned `holds the running script` note — and the worktree directory must still exist afterwards.
Sabotage both ways: remove the guard ⇒ the fixture worktree is deleted and the assertion reds;
restore it ⇒ green. Assert the DIRECTORY's survival and the rc, never the note alone.

## v1.3 — Guard 2 is superseded: the fan-out runs its OWN `done` LAST, never skips it (2026-09-02, T-118)

**Two things that shipped in the same release disagreed, and the disagreement failed the suite.**
v1.2's Guard 2 (T-115) made `self_land`'s post-seal fan-out skip `done` for the lane's own task and
announce that the task stays in `review/`. Drill `handover` (T-111, `kit/ops/lib/selftest/board.sh:260`)
asserts the opposite, byte-for-byte:

```
[ -f ops/board/done/T-HO1.md ] || { cat "$T/ho2.out"; echo "HANDOVER SELFLAND FAIL (landing: self must carry the task to done/)"; exit 1; }
```

**The drill is right.** `landing: self` promises that ONE command carries a task from claim to
`done/`. A skip leaves a task stranded in `review/` after every solo run — the exact mess this plan
exists to end — and it does so on the happy path, not on an error.

**Guard 2 was a proxy for a danger Guard 1 now removes.** It was written when nothing protected the
running script: the fan-out ran `done <own-ID>`, `wt_remove` deleted the worktree the script was
executing from, `$SELF` vanished mid-loop, and every later `done` died (2026-09-02, T-104's lane —
six landed tasks stranded). **Guard 1** (v1.2 above, T-114, `wt_remove`) fixed that at the source: a
target worktree holding `$SELF` or the caller's `$PWD` is refused — **LEFT, rc 1, nothing touched** —
for every caller and every cell of the decision table, and the check runs BEFORE beat age, so no
stale beat can license the removal. That makes own-`done` safe by construction rather than by
avoidance.

### The rule
- The `for f in "$BOARD/review/"*.md` fan-out that follows a successful `seal` runs `done` for
  **every** landed review task, **including the lane's own `$id`**.
- The lane's own id runs **LAST**. Guard 1 already makes the deletion impossible; ordering is the
  belt, so that a failure on that one `done` can never strand the siblings queued behind it.
- No note is emitted for the own task any more. The v1.2 pinned line
  `<ID> stays in review/ — a lane never runs done on its own task; the next sweep --fix or session finishes it`
  is **withdrawn** — it described an outcome that must no longer happen.
- What own-`done` does now: the board moves `review/ → done/` normally; `wt_remove` returns 1 and
  prints `worktree LEFT: .polaris/wt/<ID> holds the running script — …`; `cmd_done` therefore KEEPS
  `feat/<ID>` (it runs `branch -D` only on `wt_remove` rc 0 or 2) and prints its pinned kept-branch
  note; `$SELF` survives to the end of `self_land`. **The leftover worktree is `sweep --fix`'s job**,
  reaped once the beat goes quiet and the session is gone.

### Still forbidden — the two non-fixes T-115 named
Neither returns under this section. The loop must **not** be taught to tolerate a vanished `$SELF`
(that hides the deletion instead of preventing it), and nothing in the landing tail may **re-beat**
to keep the own worktree looking live (liveness must stay an honest signal, and Guard 1 does not
consult it anyway). Guard 1 is the protection; own-last is only ordering.

### Executable check
`bash kit/ops/polaris doctor --selftest --only handover,selfland,wtreap`. Drill `handover` case (5)
is the assertion quoted above: the self-landed `T-HO1` must be in `ops/board/done/`. `drill_selfland`
and `wtreap` still assert the other half — the handoff's OWN worktree survives the land tail
(`worktree LEFT`) and a later backdated `sweep --fix` removes it. Sabotage both ways: restore the
v1.2 skip ⇒ `HANDOVER SELFLAND FAIL`; restore own-last ⇒ green.

## Changelog
- v1 2026-09-01: created for T-092, T-093, T-096, T-097, T-098, T-099, T-100, T-103, T-104 (plan: cant-eat-itself, 6.2.0)
- v1.1 2026-09-01: beat writers redirect stderr FIRST (`: 2>/dev/null > "$file" || true`) — bash applies redirections left to right, so the v1 order printed `No such file or directory` on every Bash call from a worktree whose worktrees dir was missing (T-093 lane, live); T-093 shipped the fix, T-092 told, T-101's preamble must use it.
- v1.3 2026-09-02: Guard 2 is superseded — the `self_land` seal fan-out runs `done` for its OWN task too, LAST rather than skipped (T-118). v1.2's skip contradicted drill `handover`'s `landing: self must carry the task to done/` assertion and stranded every self-landed task in `review/`; Guard 1 in `wt_remove` (T-114), which refuses LEFT rc 1 when the target holds `$SELF` or `$PWD` and runs before beat age, is what makes own-`done` safe. The worktree is LEFT, the branch kept, and `sweep --fix` reaps it once idle. The v1.2 "stays in review/" note is withdrawn; the two non-fixes T-115 named (tolerate a vanished `$SELF`, re-beat through the tail) stay forbidden.
- v1.2 2026-09-02: never remove the ground you are standing on — `wt_remove` refuses (LEFT rc 1) when the target holds `$SELF` or `$PWD`, before any beat check (T-114), and the `self_land` seal fan-out skips its own task id (T-115). v1 assumed the handoff beat kept the own worktree LIVE through the landing tail; T-104's tail outran `wt_live_minutes` and the fan-out deleted the running script, stranding six landed tasks in `review/`. Also records that an EMPTY beat file is correct (the zero-fork hooks touch mtime only; `beat_age`'s mtime fallback is the designed path).

## v2 — cruft has three classes, and `qa` clears the clearable one before `drift` (2026-09-14, plan sprint-c, 6.5.0 — T-152)

**Why.** A self-landing lane leaves its own `feat/<ID>` behind BY DESIGN (v1.2: never remove the
ground you are standing on). `drift` then reports `CRUFT`, `qa` runs `drift --strict` AFTER the
suite, goes red, writes no suite stamp — and the following `finish` re-runs the whole ~12-minute
suite for a housekeeping nit `sweep --fix` clears in a second. Observed twice on 2026-09-14; both
runs paid the suite twice for exactly this. Structural, so the fix is in the commands, not the lanes.

### Interface — two fns in `kit/ops/lib/observe.sh` (T-152; api-kit rows in key-registry.md § 9)
- `feat_tip_landed <ID>` — rc 0 iff `refs/heads/feat/<ID>` exists AND its tip is PROVEN landed: tip ==
  the `Landed-from:` trailer of the done task's `landed:` sha (squash landings, the common case), or
  the tip is an ancestor of `<base>` (hand merges). Prints nothing. Anything else rc 1.
- `cruft_clear` — for every `done/` task with a local `feat/<ID>`: not proven → skip (drift reports it) ·
  worktree registered and `beat_live` → skip (a lane is still standing there) · else, worktree
  registered → `wt_remove <ID> sweep` (rc 0 removed and rc 2 archived both continue — the tip is proven
  landed, so the branch loses nothing the archive does not hold; rc 1 LEFT → skip) · then
  `git branch -D feat/<ID>` and ONE note `   cleared: feat/<ID> (landed <sha7>)`. rc 0 always; prints
  nothing when nothing was cleared.

### `drift` check 3 becomes three-way (observe.sh, inline)
| class | test | drift |
|---|---|---|
| waiting | proven AND its worktree is live | SILENT — not cruft yet; `sweep` still lists the LIVE worktree |
| clearable | proven, not live | finding `CRUFT: feat/<ID> still exists though <ID> is done — bash ops/polaris qa or sweep --fix clears it` |
| diverged | not proven | finding `CRUFT diverged: feat/<ID> carries commits not in <base> — inspect: git log <base>..feat/<ID> (never auto-deleted)` |

### `qa` (observe.sh, inline)
Immediately BEFORE `( cmd_drift --strict )`: `cruft_clear`, then `say "cruft — cleared <n> branch(es)"`
only when n > 0. This is `qa`'s only mutation besides the stamp, and it is exactly the subset of
`sweep --fix` that is provably lossless. `finish` inherits it through `cmd_qa`.

### `sweep` (observe.sh, inline)
After the worktree pass: every clearable branch is reported
`⚠ CRUFT: feat/<ID> — task done, tip proven landed, no live worktree — sweep --fix clears it`;
`--fix` calls `cruft_clear` once. The worktree pass's own branch deletion (v1) now runs through
`feat_tip_landed` first: an unproven tip is LEFT with `⚠ feat/<ID> kept — tip not proven landed`.

### Executable check — `drill_qa` + `drill_drift` (policy.sh, T-152; no new fn, labels unchanged)
Fixture: a done task whose `feat/` tip equals the landed commit's `Landed-from` (clearable) · one whose
tip carries an extra commit (diverged) · one clearable with a registered worktree and a fresh beat
(waiting). `drift`: exactly two findings (clearable + diverged), the waiting one silent. `qa`: the
clearable branch is gone afterwards, the diverged one stays, and `drift --strict` inside `qa` still
reds on the diverged one (so `qa` is red for the RIGHT reason — assert on the branch list, never on
qa's rc alone: the T-131 lesson). `sweep --fix` on the diverged one: kept. Asserts rc + refs.

### Invariants (v2)
- A branch is deleted only with proof (Landed-from equality or ancestry) — never on "task is done" alone.
- A live worktree is never removed by `qa`, `sweep` or `drift` (v1.2 stands).
- `drift` is read-only as before; `qa`'s clear is the only new mutation and it is lossless by construction.

### Changelog
- v2 2026-09-14: `feat_tip_landed` · `cruft_clear`; three cruft classes in `drift`; `qa` clears before `drift`; `sweep` reuses it (T-152, plan sprint-c).

## Note 2026-11-09 — done under the lease (safe-landing v1 §§ 1, 3, T-226)
Additive; every section above stands. `done` now takes the (re-entrant) integration lease before its
base commit, the worktree removal and the branch deletion, and releases it only if it took it. Inside a
self-landing tail the lease is inherited through `POLARIS_INT_TOKEN`: a child of the holder re-enters,
only the taking frame releases, and Guard 1 / Guard 2 above are unchanged. Before it deletes a branch,
`done` proves the task's files are on main (`landed_content_ok`) and re-lands them if not.

## v3 — more beat writers (2026-11-30, plan never-stall, 7.1.0)
The beat file is unchanged; its writers grow: checkout-guard touches it on EVERY Bash/PowerShell call in
a worktree (the touch moves ahead of gate 1), the dispatcher on every tool call, and `polaris beat <ID>`.
`polaris beat` also writes `.polaris/run/beat/<ID>` (`<epoch>	<text>`), read by `pulse --brief`.
Full spec: `ops/contracts/never-stall.md` §§ 1, 4.1, 6.2 (T-356, T-358).
