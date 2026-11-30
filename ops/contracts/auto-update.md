# CONTRACT: auto-update            (v1 — 2026-09-08)
Owned by the Planner. Builders code against this and never invent beyond it.
Append-only once any dependent task is claimed: breaking changes = new `## v2` section + a migration task.

## Purpose
Installed POLARIS repos go stale (measured 2026-09-08: three repos on 6.0.0 / 5.23.0 / unversioned
while the fixes for their own slow landing tail had shipped here months earlier). This seam makes
every repo update ITSELF at session start when it is safe, gives one command for the repos you do
not happen to open, and makes the machine registry complete. Tasks: T-124 (the engine, in
`kit/ops/lib/admin.sh`), T-125 (the SessionStart hook + installer registration), T-126 (the drill +
fast-tier gates). Owner decisions this encodes (2026-09-08): minor/patch apply silently · a MAJOR
bump asks · off switch defaults ON in code · pending changes never block an update.

## Interface — CLI (T-124, `cmd_update` in `kit/ops/lib/admin.sh`; dispatch line unchanged)
```
polaris update                      # explicit, as today — plus the dirt rule below
polaris update --repo-only          # as today
polaris update --auto [--say] [--repo-only]   # the SessionStart path (below); silent unless it acted
polaris update --all                # walk the machine registry; every quiescent installed repo updates
```
`cmd_update` keeps its re-exec-from-a-copy guard as the FIRST thing it does for every form, `--all`
included (the walk may reach this very repo). Flags parse from `"$@"`; unknown → today's die.

## CONVENTIONS key (T-124 adds the KEYS.tsv row; `update` NEVER writes it into any repo)
```
auto_update: on         # on (default in code when absent) | off
```
Registry row: `auto_update	6.3.0	on	the repo updates itself at session start when the board is quiet; off leaves today's notice only`.
Unknown value → behaves as `off` and says so once (fail closed to today's behavior).

## `update --auto` — the algorithm (pinned; every step is a silent rc 0 exit unless stated)
1. Self-hosting tell (`kit/ops/pack.py` exists) → exit 0, nothing printed. This repo never self-updates.
2. `cfg auto_update on` = `off` → exit 0.
3. `update_latest` → the newest version on the channel, via the SAME daily-throttled cache
   `update_check_maybe` uses (`.polaris/update-cache`; one network call per day per repo, fail-open
   on no curl/no network). Empty or not `semver_gt` current → exit 0.
4. MAJOR bump (first semver field greater) → print exactly ONE line and exit 0:
   `⬆ POLARIS <latest> is a MAJOR update (you have <cur>) — it will not apply itself; when you want it: bash ops/polaris update`
5. `board_quiescent` rc 1 → exit 0 (a busy board is normal; nothing to say).
6. `git status --porcelain | update_dirt_overlaps_kit` rc 0 → exit 0. `--auto` NEVER parks: a stash
   appearing at session start is a surprise; the explicit form keeps park.
7. Apply: the existing body (fetch tarball → `install.sh` → `refresh_machine_kit` unless
   `--repo-only` → `cmd_upgrade`), stdout+stderr to `.polaris/update.log` (truncated per run).
   Success → ONE line on stdout:
   `✅ POLARIS updated <cur> → <new> at session start — ops/ and CLAUDE.md are new; re-read your role file before acting`
   Failure → ONE line, rc still 0 (a hook must never fail the session):
   `⚠ auto-update <cur> → <latest> failed — see .polaris/update.log; the repo is unchanged unless the log says otherwise`
`--say` turns every silent exit above into one stdout line `skipped: <reason>` — `--all` uses it.

## `board_quiescent` (T-124, admin.sh) — rc 0 quiet · rc 1 busy; sets `QUIET_WHY` to the FIRST reason
Reads ONLY `$BOARD`, `$LOCKS`, `$PRIMARY/.polaris/bg` (all overridable, so the fast tier tests it
in a subshell over temp dirs). Busy when any of: a `.md` in `ready/` · `active/` · `review/` ·
a task lock dir under `$LOCKS` (any dir except `.int-lease`) · `$LOCKS/.int-lease` exists ·
a bg job dir `.polaris/bg/<name>/` (not `.prev`, not `.archive`) with NO `rc` file whose `pid` is
`bg_alive` (rc-file-first, exactly bg-jobs.md's rule — a dead pid without rc is crashed, not running).
A dirty tree is NOT a reason (owner decision). `QUIET_WHY` shapes: `ready: <n>` · `active: <n>` ·
`review: <n>` · `lock: <ID>` · `integration lease held` · `bg job running: <name>`.

## `update_dirt_overlaps_kit` (T-124, admin.sh) — stdin = `git status --porcelain`; rc 0 = overlap
The paths `install.sh` overwrites, and nothing else: everything under `ops/` EXCEPT `ops/board/`,
`ops/contracts/`, `ops/CONVENTIONS.md`, `ops/MAP.md`, `ops/SPRINT.md`, `ops/RULES.tsv`,
`ops/ROADMAP.md`, `ops/tests/`; plus `.claude/settings.json`, `.claude/skills/polaris/`,
`.claude/skills/i-have-adhd/`, `.claude/output-styles/polaris.md`, `CLAUDE.md`, `.gitignore`,
`.gitattributes`. Renames (`R old -> new`) test the NEW path. Any other dirty path is the human's
work, outside the kit's footprint, and must never block an update.
**Explicit `update` dirt rule (replaces the unconditional park):** dirty AND no overlap → proceed,
note `your uncommitted changes are outside the kit's paths — left alone`; dirty AND overlap → `park`
as today; park refuses → today's die, verbatim. (The venzeti field report: a dirty tree with app-only
dirt died on "commit or stash first". After this rule it updates.)

## `update --all` (T-124, `cmd_update_all`)
Registry root = `awake_home` (lib/awake.sh); `-` (unarmed machine) → die
`no machine registry yet — open one POLARIS repo in Claude Code first, or: ops/polaris awake install`.
For each `repos/*` file (line 1 = primary path), in filename order, print ONE line per repo:
- path missing → `<path>: gone (registry entry left for you to remove)` — never deletes.
- `<path>/kit/ops/pack.py` exists → `<path>: self-hosting — skipped`.
- else run `bash "<path>/ops/polaris" update --auto --say` from `<path>` and print its line(s)
  prefixed `<path>: `; a repo that printed nothing → `<path>: up to date`.
Exit 0 always; the walk never stops on one repo's failure. `--all` combines with `--repo-only`
(passed through) and with nothing else.

## Registration at install time (T-125, `kit/ops/install.sh`, once, after the hooks copy)
The registry entry is `repos/<cksum>` ← the PRIMARY path, cksum = first field of
`printf '%s' "$path" | cksum`, path = `git -C "$TARGET" rev-parse --show-toplevel` — byte-identical
to `ah_register_repo` (awake-hook.sh) and to `cmd_uninstall`'s deregistration, or the three disagree
and one repo is registered twice. Root = `${POLARIS_AWAKE_HOME:-$HOME/.claude/polaris/awake}`; skipped
silently when `$HOME/.claude` does not exist and `POLARIS_AWAKE_HOME` is unset (CI, no Claude Code).
Best effort, `|| true`, no output. `cmd_update` gets it for free (it runs install.sh).

## SessionStart hook (T-125)
`kit/ops/hooks/update-hook.sh` (≤ 90 lines, bash 3.2, `set -u`), top-level fns EXACTLY
`jstr` (verbatim copy of checkout-guard.sh's) · `uh_primary` (handover-hook.sh's `hh_primary`
resolution, verbatim semantics) · `uh_main`. Stdin = the hook JSON; `cwd` resolves to the primary;
no primary or no `<primary>/ops/polaris` → exit 0 silent. Otherwise
`cd <primary> && bash ops/polaris update --auto` with its stdout PASSED THROUGH (it is the one line
the model should read) and stderr appended to `<primary>/.polaris/update.log`. Exit 0 ALWAYS.
`--test` prints `update-hook: would run <primary>/ops/polaris update --auto` and runs nothing.
`kit/.claude/settings.json` gains, under the existing `SessionStart` array, a SECOND entry:
`{"matcher": "startup", "hooks": [{"type": "command", "command": "bash \"$CLAUDE_PROJECT_DIR/ops/hooks/update-hook.sh\"", "timeout": 120}]}`
— identity is the `ops/hooks/` path, so install.sh's merge adds/repairs it and uninstall sweeps it.
install.sh's `chmod +x` list gains the new hook. Prose (T-127, the W2 prose owner — NOT T-125):
`kit/ops/PROTOCOL.md` § THE TOOL's `version / update` row loses "(manual; POLARIS never self-updates
mid-sprint)" and gains: "self-updates at session start when the board is quiet (`auto_update: off`
stops it); a MAJOR version only ever asks; `update --all` walks every repo on this machine". No new heading.

## Executable check
- Fast tier (T-126 adds sections `quiescent` and `dirt` inside `selftest_fast`): `board_quiescent`
  quiet on empty dirs · busy for each reason above with the pinned `QUIET_WHY` · a bg dir with an
  `rc` file is not running · `update_dirt_overlaps_kit`: `?? src/x.py` rc 1 · ` M ops/lib/core.sh`
  rc 0 · ` M ops/CONVENTIONS.md` rc 1 · `R  a.txt -> CLAUDE.md` rc 0 · `?? ops/board/ready/T-1.md` rc 1.
- Drill `autoupdate` (T-126, `drill_autoupdate` in `kit/ops/lib/selftest/remote.sh`, label appended
  to `SELFTEST_LABELS` after `handover`): in the spine fixture, `ops/VERSION` rewritten to
  `version: 0.0.1` + `channel: file://$T/chan/VERSION` + `tarball: file://$T/kit.tgz` (no `repo:`,
  no `zip:` — curl reads `file://`; git ls-remote and the machine cache are never reached).
  The kit dir behind the tarball is built from the CLI under test: `$T/polaris-v5/ops` ← copy of
  `$OPS_DIR` (the loaded kit's ops/, `${SELF%/*}`), plus `$OPS_DIR/../.claude` and
  `$OPS_DIR/../CLAUDE.md` when present, then its `ops/VERSION` set to `version: 0.0.2`; channel
  file says `0.0.2`. ALWAYS `--repo-only` in the drill (never touch the owner's `~/.claude`).
  Asserts, rc AND file state, never message presence alone: (1) quiet board + `--auto --say` →
  `ops/VERSION` reads 0.0.2, `.polaris/update.log` exists, stdout has the `✅ POLARIS updated` line;
  (2) reset to 0.0.1, a task in `active/` → 0.0.1 unchanged, `--say` line `skipped: active: 1`;
  (3) reset, `auto_update: off` in CONVENTIONS → unchanged, `skipped: auto_update: off`;
  (4) channel `1.0.0` → unchanged, the MAJOR line, rc 0; (5) explicit `update --repo-only` with
  `echo dirt >> src/a.txt` (app dirt) → applies WITHOUT a stash (`git stash list` empty) and the
  `outside the kit's paths` note; (6) `--all` with `POLARIS_AWAKE_HOME` pointing at a temp registry
  holding this fixture → the `<path>: ` prefixed line and 0.0.2. Restores `ops/VERSION`, CONVENTIONS
  and `src/a.txt` before returning (hermeticity, selftest-sharding.md v1.1).
- Testbed (human/conductor, not a task): `Desktop\polaris-testbed` pinned to an old version → a new
  session self-updates; a task left in `active/` → it does not; a major on the channel → it asks.

## api-kit rows (ops/contracts/key-registry.md § 8)
W1 owner T-122 writes: admin.sh `update_latest` · `board_quiescent` · `update_dirt_overlaps_kit` ·
`cmd_update_auto` · `cmd_update_all`; KEYS.tsv row `auto_update`. W2 owner T-125 writes:
update-hook.sh `jstr` · `uh_primary` · `uh_main`; remote.sh `drill_autoupdate`.

## Invariants
- `update` never writes a repo's CONVENTIONS.md, board, RULES, MAP or SPRINT (the 6.0.0 lesson).
- `--auto` never parks, never asks, never exits non-zero, never prints more than one line.
- Hot commands (`claim status doctor dash version`) keep `update_check_maybe`'s NOTICE behavior
  byte-identical — applying is the SessionStart path's job alone.
- A MAJOR bump never applies without a human running `update` (or saying yes to the model, which
  then runs `update`).
- bash 3.2; no `case` inside `$(...)`.

## Example
```
$ bash ops/polaris update --all
/c/Users/Owner/Desktop/job: ✅ POLARIS updated 6.2.2 → 6.3.0 at session start — ops/ and CLAUDE.md are new; re-read your role file before acting
/c/Users/Owner/Desktop/venzeti: skipped: active: 1
/c/Users/Owner/Desktop/Polaris: self-hosting — skipped
```

## Changelog
- v1 2026-09-08: created for T-124, T-125, T-126 (plan feel-fast)

## v2 — the walker runs THIS kit in every repo, and prunes what is gone (2026-09-14, plan sprint-c, 6.5.0 — T-151)

**Why v1's walker was self-defeating.** `cmd_update_all` invoked each registered repo's OWN
`ops/polaris update --auto --say`. `--auto` exists only from 6.3.0, so every install older than that
answers `⛔ update: unknown flag --auto (only --repo-only)` and stays put — measured 2026-09-14 on
both of the owner's real projects (The Director 6.2.2, pip 5.24.0). The further behind an install is,
the less able it is to accept the update. Second-order: a dirty tree on a pre-6.3.0 kit also refused,
because the app-only-dirt tolerance landed in 6.3.0 too — pip hit both at once. A walker whose
mechanism lives in the target is a walker that cannot reach anything that needs it.

### Interface
```
polaris update --all [--repo-only] [--major]      # the registry walk; --major also applies MAJOR bumps
polaris update --auto [--say] [--repo-only] [--major]
```
- `--major` combines ONLY with `--all` or `--auto`; anywhere else `die "update: --major belongs to --all or --auto"`.
  `--all` combines with `--repo-only` and `--major` (v1's die text becomes `update: --all combines with --repo-only and --major only`).
- The SessionStart hook never passes `--major`: a MAJOR bump still asks at session start, verbatim as v1.

### `cmd_update_all` (admin.sh, inline — NO new top-level fn)
Per registry entry, filename order, rc 0 always, never stops on one repo's failure:
1. path gone → the entry file is REMOVED and the line reads `<p>: gone — registry entry removed`
   (v1's "never deletes an entry" is reversed for GONE paths only: such an entry can never be updated
   and only adds a failure line to every future walk; a recreated repo re-registers itself at its next
   install or update).
2. self-hosting (`<p>/kit/ops/pack.py`) → `<p>: self-hosting — skipped`, unchanged.
3. otherwise **THIS kit's CLI runs in the target's checkout**: `(cd "$p" && bash "$SELF" update --auto --say [--repo-only] [--major])`
   — `$SELF` is the re-exec'd temp copy (its `lib/` beside it), so the target's own `ops/polaris` is
   NEVER invoked and its version is irrelevant. The target's `ops/VERSION` (channel + tarball),
   `ops/CONVENTIONS.md` (`auto_update:`), board, locks and `.polaris/bg` are read AS DATA by the
   current algorithm; the apply step downloads the target's own `tarball:` and runs the tarball's
   `install.sh` against `$PRIMARY` = the target, exactly as the explicit path does. The per-line
   prefixing (`<p>: <line>`, `<p>: up to date`) is unchanged.
`POLARIS_UPDATE_REEXEC=1` is already exported by the re-exec, so the child never re-execs again.

### `cmd_update_auto` step 4 (admin.sh, inline)
`--major` absent → v1's pinned MAJOR line, rc 0, unchanged. `--major` present → the MAJOR gap falls
through to steps 5–7 and applies under the same quiet-board and dirt rules; the ✅ line is v1's,
unchanged (the human typed `--major`, so they know; the BREAKING banner lands in `.polaris/update.log`).

### Executable check — `drill_autoupdate` (remote.sh, T-151; no new fn)
- (6) as v1, except the gone entry's line reads `<p>: gone — registry entry removed` and the assertion
  flips: the entry file must be ABSENT after the walk.
- (6b) a registered fixture whose COMMITTED `ops/polaris` is a stub that exits 1 on any invocation
  (`printf '#!/bin/sh\necho "⛔ update: unknown flag --auto" >&2; exit 1\n'`) → `--all --repo-only`
  updates it: `ops/VERSION` reads 0.0.2 and `ops/polaris` is the real entry again (the stub was never run).
- (6c) channel at 1.0.0 → `--all` prints the v1 MAJOR line under the path prefix and leaves 0.0.1;
  `--all --major` applies (ops/VERSION reads the tarball's version, the ✅ line under the prefix).
- Hermetic teardown unchanged (HEAD + tree byte-identical to entry).

### Prose (T-158) · usage (T-155)
PROTOCOL.md's `version / update` row: `update --all` "walks every repo on this machine with THIS kit's
code — an install too old to know `--auto` is updated all the same; `--major` also applies major bumps".
The entry's usage line becomes `update [--auto|--all [--major]] [--repo-only]`; its `--all` sentence
gains `— runs THIS kit's updater in each, so a 5.x install is reached too; --major applies MAJOR bumps as well`.
`ops/tests/cli-help.expected` regenerates at the dogfood (it runs the installed CLI).

### Invariants (v2)
- The walker never runs a target's CLI. Everything it needs from the target is data.
- `--auto` without `--major` never applies a MAJOR; the hook never passes `--major`.
- A gone path is the ONLY registry entry the walk removes.
- Every v1 invariant stands.

### Changelog
- v2 2026-09-14: the walk runs the current kit in each target (reaches pre-6.3.0 installs), `--major`, gone entries pruned; drill 6b/6c (T-151, plan sprint-c).

## v3 — the layout pass rides the update (2026-11-05, plan save-hops, 6.12.0 — T-238 · T-242)
Interface: `ops/contracts/save-hops.md` § 0.5, § 3.1, § 5. What changes here:
- **heal writes the verdict.** Every update (and every live-board install) runs the NEW kit's `heal`
  via install.sh; heal builds a missing `.polaris/brain/` and refreshes `.polaris/hops-due` with
  `"$SELF" hops --due >/dev/null 2>&1 || true`. Never an update failure; ≈ 10 s once, inside the
  hook's 120 s budget.
- **The `--auto` success line**, pinned in v1 above, gains ONE suffix when the pass is due — otherwise it
  is byte-identical:
  `✅ POLARIS updated <cur> → <new> at session start — ops/ and CLAUDE.md are new; re-read your role file before acting · layout pass due — runs when your next piece of work wraps up`
  Still one line; still never a question.
- **The explicit epilogue** ends with ONE line when due: `▶ NEXT — save hops: read ops/roles/TIDY.md and
  run it now` on a quiet board, `▶ NEXT — save hops: the layout pass is due — it runs when your next
  piece of work wraps up` on a busy one. The never-set-up INIT epilogue wins: never a second `▶ NEXT`.
- `ops/LAYOUT.tsv` is owner state: `update_dirt_overlaps_kit` exempts it and the `untouched:` line names it.
- **Honest boundary.** Both lines are printed by the RUNNING kit's `cmd_update`, so the first hop from
  ≤ 6.11 into 6.12.0 prints neither — the new heal still writes the verdict, and `next` offers the pass
  at the end of the next run. Every later update prints them.

### Changelog
- v3 2026-11-05: heal is the update path's verdict writer; the `--auto` suffix and the explicit `▶ NEXT` hint (T-238 · T-242, plan save-hops).

## v4 — an update commits itself and fans out (2026-11-09, plan minutes, 6.14.0)
Full rules and pinned lines: `ops/contracts/minutes.md` § 5.1–5.2.
- **Self-commit.** After `update` or `update --auto` applies, it commits exactly the paths it changed
  that were clean before it, subject `chore(polaris): POLARIS <old> → <new>`, never pushed — only when
  HEAD is on `<base>`, no merge/rebase/cherry-pick/revert is in progress, nothing was staged before,
  and `publish:` is not `pr`. Otherwise today's "nothing was committed for you" note plus one
  `not committed: <reason>` note. Files dirty before the update never enter the commit.
- **Fan-out.** A typed `update` (none of `--auto`, `--all`, `--repo-only`) ends by starting
  `update --all` detached, logging to `~/.claude/polaris/update-all.log`, with one note:
  `updating <n> other projects on this PC in the background — see <log>`. `--all` keeps its rules and
  each project it updates self-commits. `--auto` never fans out. `POLARIS_UPDATE_NO_FANOUT=1` is the
  test seam. No new CONVENTIONS key.

### Changelog
- v4 2026-11-09: self-commit and fan-out (plan minutes).

## v5 — tasks that are only waiting never hold an update back (2026-11-09, plan safe-landing, 6.15.0 — T-288)
Measured the day 6.14.0 shipped: `update --all` skipped all four of the owner's other projects with
`skipped: ready: <n>`. Each has planned tasks waiting in `ready/`, so by v1's rule its board is never
"quiet", and it never updates itself — The Director has been on 6.7.1 since September. That is the
staleness this seam was written to end. A task waiting in `ready/` is nobody's work in flight: an update
never touches the board, and nothing is running that the new files could pull out from under.
- **Two questions, one function.** `board_quiescent` keeps v1's answer when called with no argument
  (`ready/` counts): the layout pass still needs a board with nothing planned, because it moves the
  files those tasks name (`update_hops_hint`, `route.sh` — unchanged). Called as
  `board_quiescent inflight` it skips the `ready` column and judges only work in flight:
  `active/`, `review/`, a task lock, the integration lease, a running bg job. Same `QUIET_WHY` shapes,
  same order, minus `ready: <n>`.
- **The update asks the second question.** `update --auto` (and so the session-start hook and
  `update --all`) calls `board_quiescent inflight`. Everything else in v1–v4 stands: `auto_update: off`,
  a MAJOR only asks, dirt inside the kit's paths skips, `--auto` never parks, the self-commit rules.
- **The fan-out line counts one right.** `updating 1 other project on this PC in the background — see
  <log>` for one, `updating <n> other projects …` for any other number (v4 printed "1 other projects").
- **The install skill says what is true now.** `kit/.claude/skills/polaris-install/SKILL.md`'s update
  paragraph loses "It refuses on a dirty worktree and commits nothing — the user reviews the diff.
  Never update mid-sprint." and says instead, in plain words: an update saves its own files as one
  commit when that is safe and says why when it is not; work that is being built or landed holds an
  automatic update back, tasks that are only waiting do not; `auto_update: off` stops it.
- **Executable checks.** Fast tier (`kit/ops/lib/selftest/fast.sh`, the quiescent block): every v1
  assertion stays as it is for the no-argument call, and each is repeated for `inflight` with ONE
  difference: a `.md` in `ready/` → quiet, `QUIET_WHY` empty. Drill `autoupdate`
  (`kit/ops/lib/selftest/remote.sh`): a new case — a board with one task in `ready/` and nothing else →
  `update --auto --say` APPLIES (the pinned ✅ line, version moved, the commit made); case (2) keeps
  proving that `active: 1` skips; the fan-out case gains the one-project wording.

### Changelog
- v5 2026-11-09: waiting tasks no longer hold an update back; the fan-out line counts one right; the install skill's update paragraph is brought up to date (T-288, plan safe-landing).

## v6 — a machine update moves every joined project, with no commit (2026-11-24, plan one-kit, 6.22.0 — T-347 · T-341)
In machine mode (`POLARIS_LAUNCHER` set) `update` and `update --auto` are machine operations:
fetch the channel's `zip:`, check it against the channel's `zip_sha256:`, unpack beside the old
version, flip `current` when every registered joined project is quiet, else stage `kit/next`; the
machine cache `$POLARIS_HOME/update-cache` replaces the per-repo one. No repo commit, no park, no
`install.sh`. Each project upgrades lazily at its first CLI call after the flip (`.polaris/kit-seen`).
Full spec: `ops/contracts/shared-kit.md` §§ 3-5. Vendored repos: v1-v5 unchanged, except `update --all`
no longer removes a registry entry that holds a launcher (it prints `<p>: machine kit — moves with the
machine update`; golden `update-registry`, T-341). The SessionStart update in a joined project is the
dispatcher's (`hook-dispatch.md` § 6 d).
- Golden `ops/tests/machine-update.{cmd,expected}` (new, T-347): a fake home with a store at 0.0.1,
  two joined fixture projects, a local channel at 0.0.2 with a fixture zip and its sha → one `update`
  flips `current`, neither project gains a commit or a dirty path, each runs `version` at 0.0.2 and
  writes `kit-seen` once; a busy project → `kit/next` staged, the next `--auto` flips after it goes
  quiet; a tampered zip → refused, `current` unchanged; a channel with no `zip_sha256:` → refused;
  prune keeps current + previous.

## v7 — `auto_major`: a major applies itself on this machine (2026-11-30, plan never-stall, 7.1.0)
New machine key `auto_major` (default `off`). `on` → the machine update applies a MAJOR exactly as
`update --major` does, still only when every joined project is quiet (`kit/next` otherwise), and
prints `✅ POLARIS kit <old> → <new> (major · auto_major: on) — <n> project(s) moved`. Machine-kit mode
only; vendored repos keep the MAJOR notice. A separate key because kits ≤ 7.0 skip any `auto_update`
other than `on`. Full spec: `ops/contracts/never-stall.md` § 5 (T-357).
