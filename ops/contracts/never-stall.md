# CONTRACT: never stall — the no-progress watchdog, signs of work, the 10-minute pulse (v1 — 2026-11-30)
Owned by the Planner. Builders code against this and never invent beyond it.
Append-only once any dependent task is claimed: breaking changes = new `## v2` section + a migration task.
Plan: `plans/never-stall.md` (owner-approved 2026-11-30), kit 7.1.0. Cards T-355 … T-357, T-359 … T-361, T-363 … T-365 (T-358 and T-362 were re-cut into T-364 and T-365 when card T joined, § 11).

## Purpose
A job, a script or a builder that runs without doing anything is noticed, warned, killed, retried
once and parked — and real work (output, CPU, child processes, file changes, explicit beats) is never
mistaken for a hang. Every lane shows signs of work; a run with lanes out reports every 10 minutes.

## § 0 Cross-card rules (every card)
- **Owners per wave** (the ready gate proves it; never two cards of one wave on one file):
  | file | W1 | W2 | W3 | W4 |
  |---|---|---|---|---|
  | `kit/ops/polaris` | T-355 (loader, `bg run --idle` help) | T-356 (dispatch + help for `beat`, `watch`, `pulse --brief`) | — | — |
  | `kit/ops/KEYS.tsv` | T-355 (3 rows) | T-357 (`auto_major` row) | T-359 (`pulse_minutes` default) | — |
  | `ops/tests/api-kit.expected` | T-355 | T-357 (writes T-356's rows too, § 4.4) | T-365 (the `SIGNS OF WORK` heading) | — |
  | `kit/ops/lib/core.sh` | T-355 (allowlist) | T-357 (allowlist) | — | — |
  | `kit/ops/lib/progress.sh` | T-355 (creates) | T-356 | — | — |
  | `kit/ops/lib/bg.sh` | T-355 (`--idle`) | T-356 (long.tsv call) | — | — |
  | `ops/tests/startup-budget.*` | T-355 | T-356 | — | — |
  Waves: W1 T-355, T-360, T-361 · W2 T-356, T-357, T-364 (hooks + card T) · W3 T-359 (with the migrate step), T-365 ·
  W4 T-363 (release). T-360 and T-361 share no file with anything earlier; the `watch` verb they name
  and the `beat` verb T-361 pre-approves land in W2 of the same release.
- **SURFACES globs.** `new` adds a mapped surface's `ops/tests/<x>.*` glob to a card, and two cards
  holding such globs collide in `pat_overlap` even when disjoint (Learned 2026-11-24). So at most ONE
  card per wave edits a SURFACES-mapped file: W1 T-355 (bgwatch.sh, awake-hook.sh), W2 T-364
  (checkout-guard.sh, dispatch.sh, presence-guard.sh — card T rides in T-364 for the same reason), W3 T-359 (pulse.sh AND join.sh — the plan's section B rides in
  T-359 as its last step, because a separate B card could share no wave with a glob holder). The
  `depends_on` edges that order these three are glob serialization, not file sharing.
- `kit/CLAUDE.md` (the router) is 7,993 bytes of its 8,000 limit (`session-context`): every word T-365
  adds there is paid for by a word it cuts.
- **Public names, and no others:** `bgidle_judge` (progress.sh, T-355), `cmd_beat`, `cmd_watch`
  (progress.sh, T-356). Every other new function anywhere is `_`-prefixed (`_progress_*`, `_bgwatch_*`,
  `_cg_*`, `_dp_*`, `_hh_*`, `_ah_*`, `_pulse_*`, `_store_*`; python `_narrow_*`). `lib-census` gains no
  line. A new markdown heading appears ONLY where § 9 names it.
- bash 3.2: no `case` inside `$(...)`, no assoc arrays, no `mapfile`; hooks stay builtins-only on their
  common path (one small file read at most); never one fork per card in a loop over the board.
- Every hook verdict that exists today stays byte-identical; new cases are APPENDED to the batteries
  (that is how a mapped surface's tests "move"). The ONE intended verdict change is § 6.3's default
  pulse minutes (30 → 10) in `stop-away`.
- Goldens are hermetic: mktemp repos, fake `HOME`/`USERPROFILE`/`CLAUDE_CONFIG_DIR`, `POLARIS_PREFS=`
  (machine layer off), `CLAUDECODE` set or unset explicitly per case, `POLARIS_AWAKE_HOME` and
  `POLARIS_HEAVY_DIR` inside the fixture, no sha/time/pid/absolute path printed, no fixed `sleep` (poll
  an observable file), python output through `tr -d '\r'` with `PYTHONIOENCODING=utf-8`. Never the real
  `~/.claude`.
- No `tools/proof.sh`, no `doctor --selftest`, no full suite in any `verify:`. A drill run by hand runs
  as `bash ops/polaris bg run <name> -- …` + chunked `bg wait --max 150`; result in the handoff Notes.
- `kit/` is the source. Nothing here edits root `ops/` (dogfood is the conductor's), `.github/`,
  `ops/CONVENTIONS.md`, `ops/RULES.tsv`, or anything under the real `~/.claude`. No new dependency.
- Decision (Planner, the plan left it open): `stall_minutes` STAYS as it is — the away run's stall
  marker and keep-awake (walk-away § 2.4, § 4.5). A lane's "stalled" (§ 7) uses `idle_minutes`.

## § 1 Signs of work — the files (who writes, who reads)
| file | format | writer | readers |
|---|---|---|---|
| `<GCD>/worktrees/<ID>/polaris-beat` | empty, mtime | CLI start in a worktree (today), checkout-guard (§ 6.1, now every Bash/PowerShell call), dispatch.sh (§ 6.2, every tool call), `beat` | `pulse` (§ 7), liveness (today) |
| `<primary>/.polaris/run/beat/<ID>` | one line `<epoch>\t<text>` | `beat <ID>` (§ 4.1) | `pulse --brief` |
| `<job dir>/beat` | one line `<epoch>\t<text>` | `beat --job <name>` (§ 4.1) | watchdog signal 4 (§ 2.2) |
| `<job dir>/wtick` | epoch | watchdog, every poll | `bg reap` (§ 2.6), keep-awake (§ 2.7) |
| `<job dir>/prog` | `<epoch>\t<moved names>` | watchdog on moved | `pulse --brief`, stall (§ 7) |
| `<job dir>/silent` | epoch | watchdog on silent; removed on moved | `pulse --brief`, stall |
| `<job dir>/warn` | `<epoch>\t<flat names>` | watchdog on warn; removed on moved/silent | `pulse --brief` |
| `<job dir>/idle` | `<warn s>\t<kill s>` | `bg run` (§ 2.4) | watchdog, reaper |
| `<primary>/.polaris/bg/long.tsv` | `<prefix>\t<seconds>` per line | `bg wait` (§ 4.3) | checkout-guard deny (§ 6.1) |
| `<primary>/.polaris/run/stall/<ID>` | `<rung>\t<epoch>` | `pulse` (§ 7) | `pulse` |
`<GCD>` = the git common dir (`<primary>/.git`). `<job dir>` = `<primary>/.polaris/bg/<name>`. Text
fields: first 160 characters, TAB and newline folded to one space. A `beat`/`prog` text is never parsed.
Signal names, always in this order: `log cpu kids files beat`.

## § 2 The no-progress watchdog (T-355 — `kit/ops/lib/progress.sh` new, `bgwatch.sh`, `bg.sh`, `awake-hook.sh`)
### 2.1 Module (module-layout v13)
`kit/ops/lib/progress.sh`, ≤ 300 lines in all; T-355 leaves it ≤ 210 so T-356's verbs fit. Loaded in
BOTH literal loader lists right after `bgwatch`: `… bg bgwatch progress pulse awake …` (doctor and
`*`); the `join|migrate` list is unchanged. `bgwatch.sh` stays ≤ 300 lines: sampling,
judging and the deep checks live in progress.sh; bgwatch.sh changes are the loop, the budget cap,
`_bgwatch_said`, the reaper rule.

### 2.2 A sample, and the judge
A sample is one token: `<epoch>:<log>:<kids>:<cpu>:<files>:<beat>`. A field changes iff:
- `log` — the job log grew since the previous sample (builtin `-nt` against `<dir>/seen`, then touch it;
  the field is a generation counter);
- `kids` — the job's process set changed: `cksum` of the sorted pid list from `_bgwatch_tree <pid>`;
- `cpu` — integer centiseconds of user+system CPU summed over that tree. Git Bash: builtin reads of
  `/proc/<p>/stat`, fields 14-17 counted after the last `)`. Elsewhere: ONE `ps -A -o pid= -o ppid= -o time=`;
- `files` — empty in cheap samples (deep check only, § 2.3);
- `beat` — `<dir>/beat` is newer than at the previous sample (generation counter).
An empty field is "not measured" and never counts as a change.

`bgidle_judge <prev> <cur> <since> <now> <warn> <kill>` (public, pure, no I/O) prints ONE word:
1. `moved` — any of log, kids, files, beat differs between prev and cur (both non-empty);
2. `silent` — else cpu grew by ≥ `(cur.epoch - prev.epoch) * 100 / 60` centiseconds (1 s CPU per 60 s);
3. else with `flat = now - since`: `kill` if flat ≥ kill · `warn` if flat ≥ warn · `quiet` otherwise.
The caller sets `since = now` on `moved` and `silent`. `_progress_flat <prev> <cur>` prints the names of
the fields that did not change, space-separated, in the § 1 order.

### 2.3 Deep checks (only after `warn`, at most 2 per idle stretch)
Run at the poll that first returns `warn` and at the poll that returns `kill` (if one is left):
(a) Git Bash only: ONE PowerShell `Get-CimInstance Win32_Process` (ProcessId, ParentProcessId,
KernelModeTime+UserModeTime) summed over the native tree under the job root's winpid — sees
grandchildren (swift-frontend under swift.exe) the MSYS table does not; (b) every OS:
`git --no-optional-locks status --porcelain | cksum` in the job's cwd (fills the `files` field).
A change in either → `moved`. A deep check that cannot run (no powershell, policy, not a git dir,
non-zero rc) counts as **moved** and logs once per job: `bg: deep check unavailable (<what>) — counted as moved`.

### 2.4 Thresholds, poll and the `bg run --idle` flag
Defaults: `warn = cfg idle_warn_minutes 5` × 60, `kill = cfg idle_minutes 10` × 60. `bg run --idle <s>`
sets this job's kill to `<s>` and warn to `<s>/2` (floor 1) — the drills' size; written to `<dir>/idle`.
The loop still polls `rc` every 5 s (every 1 s when budget < 10 s or kill ≤ 120 s) and samples the cheap
signals every 60 s (every poll when kill ≤ 120 s). It writes `<dir>/wtick` (epoch) every poll. The
relaunch path (`_bgwatch_launch`, attempt counting, `killing` marker, nonce) stays exactly as today.

### 2.5 Verdicts, words, retries
- `moved` → `<dir>/prog` = `<now>\t<moved names>`; remove `warn` and `silent`.
- `silent` → `<dir>/silent` = `<now>`; remove `warn`. A silent job is NEVER idle-killed.
- `warn` (first per idle stretch) → `<dir>/warn` and ONE log line:
  `bg: no sign of work for <W> (flat: <names>) — killed at <K> unless it moves`
- `kill` (after the deep check said flat) → kill the tree (`_bgwatch_kill`), then append
  `bg: hung — idle <K> · flat: <names> · last lines:` followed by the log's last 5 lines from before that
  line; retry while attempts ≤ `bg_retries` (same relaunch path); past the retries
  `<dir>/overrun` = `<budget>\t<attempts>\tidle\t<names>`, `rc` 124.
`<W>`, `<K>` are `bg_age` of the thresholds (`5m`, `10m`; a drill's `2s`, `4s`).
**Budget (outer cap).** `bgwatch_budget`: today's rule with the floor of 300, then `min(that,
job_cap_minutes × 60)` (`cfg job_cap_minutes 60`), then `+ min(${POLARIS_HEAVY_WAIT:-1800}, 900)` for
a kit command. `bg run --budget <s>` stays verbatim and is never capped. Past the budget:
- the job was **busy throughout** (at least one sample was taken in this attempt and no `warn` was
  written in it) → kill, NO retry,
  `<dir>/overrun` = `<budget>\t<attempts>\tcap`, rc 124;
- otherwise (no sample yet — any budget under the 60 s sampling interval — or a warn in this attempt)
  today's budget kill, retry and overrun (two fields) — byte-identical (bg-budget case b stays as is).
**Exit 4 lines** (`_bgwatch_said`; the two-field form is unchanged):
- `idle`: `⛔ <name> hung — no sign of work for <K> (flat: <names>), <attempts> attempts · log: <dir>/log · park it: bash ops/polaris defer -m "<name> hung" -- <cmd>`
- `cap`: `⛔ <name> ran past its <bg_age budget> cap while busy · log: <dir>/log · park it: bash ops/polaris defer -m "<name> hung" -- <cmd>`

### 2.6 The reaper (`bgwatch_reap`)
Today's rule stands. Added: an rc-less job of this cwd whose runner is alive and whose `wtick` is older
than 180 s (or whose watchdog pid is dead) and whose last move (`prog`/`silent` epoch, else `astart`,
else `start`) is older than its kill threshold → kill the tree, append the § 2.5 hung line, write the
`idle` overrun with the current attempt count (the reaper never retries), print `reaped: <name>`.

### 2.7 Keep-awake (`awake-hook.sh _ah_run`, keep-awake v3)
Beside today's past-budget trigger: an rc-less job whose `wtick` exists and is older than 180 s also
triggers `bg reap` from its cwd. Builtins only; nothing else in `ah_verdict` changes.

### 2.8 The test seam
`POLARIS_PROGRESS_FAKE=<file>`: when set, every sample (cheap and deep) reads `<cpu> <kids> <files>` from
the file's first line, read fresh each time, instead of measuring; a deep check never fails in fake mode;
log and beat stay real. Nothing else reads it.

## § 3 `migrate` from an older major (T-359, its last step — `kit/ops/lib/join.sh`, install skill)
- `cmd_migrate` writes `.polaris/kit-seen` = the repo's OLD version (`ver version ops/VERSION`, read
  before the kit leaves) instead of the new one, so the first command after the commit runs the lazy
  `upgrade` + `heal` (kit/ops/polaris, shared-kit § 3). Its printed lines are unchanged.
- `kit/.claude/skills/polaris-install/SKILL.md` `## Migrate` (body only, no new heading): a project
  whose own `ops/polaris` has no `migrate` (6.x) runs the store kit's CLI —
  `bash "$HOME/.claude/polaris/kit/<ver>/ops/polaris" migrate` — `<ver>` from
  `$HOME/.claude/polaris/kit/current`.
- Golden `join-migrate` (T-359 owns): appended cases — after migrate `kit-seen` names the old version;
  the next `status` runs the lazy upgrade once and `kit-seen` then names the machine kit.

## § 4 `beat`, `watch`, the long-command record (T-356 — progress.sh, kit/ops/polaris, bg.sh, readonly-allow.sh)
### 4.1 `polaris beat`
- `beat <ID> -m "<what>"` → `<primary>/.polaris/run/beat/<ID>` = `<epoch>\t<text>`; touches
  `<GCD>/worktrees/<ID>/polaris-beat` when that directory exists. Prints `beat: <ID> · <text>`, rc 0.
- `beat --job <name> -m "<what>"` → `<job dir>/beat` (same format). No such job dir →
  `⛔ beat: no job <name> — bash ops/polaris bg status lists them`, rc 1.
- No `-m`, an empty text, or an ID/name outside `[A-Za-z0-9._-]+` → usage line, rc 1, nothing written.
- No board commit, no EVENTS line, no lock. Loader row `beat) _mods="core progress"` (need-scoped).
### 4.2 `polaris watch [--name <n>] [--max <s>] -- <cmd…>`
`bg run <n> -- <cmd…>` then `bg wait <n> --max <s>` (default `--max 150`, default name `w-<epoch>`),
returning bg wait's code (0 green · 1 red · 2 running · 3 unknown · 4 hung/timed out). It prints exactly
what those two print, except exit 2, whose line is replaced by ONE resumable line:
`still running — bash ops/polaris bg wait <n> --max 120`. No `--` or no command → usage, rc 1.
### 4.3 `.polaris/bg/long.tsv`
On a GREEN verdict with `end - start > 100`, `bg wait` appends `<prefix>\t<seconds>` once per job dir
(marker `<dir>/long`); `<prefix>` = the first three whitespace-separated words of the job's `cmd` record,
single-spaced (fewer if it has fewer). Never recorded: a kit command (any of its first two words ends in
`ops/polaris`), a prefix already in the file. bg.sh gains at most one call line; the helper
(`_progress_long <name> <dir>`) lives in progress.sh. bg.sh stays ≤ 300 lines.
### 4.4 readonly-allow, help, api-kit
- `ra_polaris_ok`: `beat` (any arguments) returns 0. `watch` is NOT added (its command must be judged).
  Owner re-runs `--setup` for the trust tier to pick it up.
- Help (T-356, `kit/ops/polaris`): `beat <ID> -m "<what>" | beat --job <name> -m "<what>"`,
  `watch [--name <n>] [--max <s>] -- <cmd…>`, and `pulse [--reenter|--brief]` (§ 7.2 wording).
  `cli-help.expected` is the conductor's (release ritual), never a card's.
- api-kit: T-357 (W2 owner) writes the rows `kit/ops/lib/progress.sh	fn	cmd_beat` and
  `kit/ops/lib/progress.sh	fn	cmd_watch` from this contract. T-356's `verify:` does NOT list `api-kit`;
  T-357's checks those two rows are PRESENT and diffs with them excluded from both sides. The strict
  diff runs at the W2 wave gate.

## § 5 `auto_major` (T-357 — store.sh, core.sh, KEYS.tsv, update-hook.sh)
- New machine key `auto_major: on|off`, default `off`, KEYS row `auto_major	7.1.0	off	<cost>		machine`,
  allowlisted in `cfg`'s machine layer (core.sh). Never written into any CONVENTIONS.
- `_store_update`: when `cfg auto_major off` is `on` and the channel's version is a MAJOR above
  `current`, it applies it exactly as a `--major` update does — still only when every registered joined
  project is quiet (else `kit/next` holds it and today's busy line prints). On a flip it prints
  `✅ POLARIS kit <old> → <new> (major · auto_major: on) — <n> project(s) moved` plus the trust-tier
  needs-you line when that changed. `auto_major` off → today's MAJOR line, byte-identical.
- Machine-kit mode only (`POLARIS_LAUNCHER` set). A vendored repo's update never reads `auto_major`.
- Golden `store-update` (new, T-357): off → the MAJOR line and no flip; on + quiet → flip + the line;
  on + busy → `kit/next` staged, no flip; vendored fixture with `auto_major: on` → unchanged vendored
  notice. Fixture pattern: `ops/tests/machine-update.cmd`.

## § 6 Hooks (T-364 risk high — checkout-guard.sh, dispatch.sh · T-360 risk high — handover-hook.sh)
### 6.1 The deny rule (checkout-guard `_cg_run`, AHEAD of gate 1; builtins only)
Inputs from the payload: `tool_input.command`, `tool_input.run_in_background` (`true`),
`tool_input.timeout` (ms), top-level `agent_id` (present ⇒ a subagent). The cwd's primary is the part
before `/.polaris/wt/` (else the cwd). **Exempt** first: after trimming leading blanks and at most one
`cd <word> && `, the command starts `bash ops/polaris bg `, `bash ops/polaris watch `, `ops/polaris bg `
or `ops/polaris watch ` (or equals one without the trailing space). Otherwise DENY when any holds:
1. `run_in_background` is `true` → why `background call`;
2. `timeout` > 170000 with `agent_id`, or > 300000 without → why `timeout <N>s over <L>s`;
3. it detaches: outside quoted text (mask quotes as gate 3 does) an `&` that is not part of `&&`, `>&`,
   `&>`, `|&` or `<digit>>&<digit>`, at the end or before `;` `)` or a newline; or a word `nohup`,
   `setsid`, `disown`, `Start-Process`, `Start-Job` in command position → why `detaches (<token>)`;
4. its first three words start with a prefix recorded in `<primary>/.polaris/bg/long.tsv` (§ 4.3; one
   builtin read loop) → why `learned long: <prefix> took <s>s`.
Reason, exactly: `POLARIS: <why> — long or detached commands run under the watchdog: bash ops/polaris watch -- <cmd> (or bg run <name> -- <cmd>)`
(`<cmd>` is literal). Deny-only: never a rewrite, never `updatedInput`. `--test` form unchanged; the
new cases feed a real JSON payload on stdin and are APPENDED to `checkout-guard-denies`.
### 6.2 The every-tool beat
- dispatch.sh, BEFORE its read-only / stand-down early return: payload `cwd` inside `*/.polaris/wt/<ID>`
  → `: 2>/dev/null > "<primary>/.git/worktrees/<ID>/polaris-beat" || true` — one builtin redirect, no
  fork. `hook-budget` gains a case proving it (PATH emptied, beat file's mtime moves).
- checkout-guard: the existing touch moves ahead of gate 1, so every Bash/PowerShell call in a worktree
  beats in a vendored install too. No verdict changes.
### 6.3 The Stop / SubagentStop safety net (handover-hook.sh, T-360)
- A FIRST rung in Stop and SubagentStop, any POLARIS project, armed or not: the payload's
  `background_tasks` holds a `"type":"shell"` entry whose `command` does not contain `ops/polaris bg` or
  `ops/polaris watch` → block ONCE per task id (state `<hook state dir>/unwatched-<id>`):
  `unwatched: <description> — stop it (TaskStop <id>) and re-run it as bash ops/polaris watch -- <cmd>`.
  The second Stop for the same id falls through to today's rungs. An empty or absent list → today's
  verdict, byte-identical. SubagentStop's `background_tasks` is unverified (plan): the rung fires only
  when the field is present; nothing relies on it.
- The arm-the-pulse hint's default becomes 10 (`hh_cfg pulse_minutes "$p" 10`): `stop-away`'s pinned
  "every 30 min" line re-pins to "every 10 min" (T-360 owns `stop-away`). That is the only changed verdict.

## § 7 The pulse for any run (T-359 — pulse.sh, KEYS `pulse_minutes` default 10)
### 7.1 When it acts
Not armed AND no card in `active/` → today's output, byte-identical. Otherwise line 1, in precedence:
`parked` · `done` (today's armed rules) · the stall ladder (§ 7.3, first stalled card by ID) ·
`act <next line 1>` (armed only, today's rule) · `ok`.
### 7.2 `pulse --brief` (≤ 12 lines, ~1 s, reaps first like `pulse`)
- line 1: the same verdict word(s) as `pulse`;
- line 2: `landed <n> of <m> · <plan> · <age>` — plan = the armed slug, else the `plan:` of the first
  active card; n = its cards in `done/`, m = its cards in every folder but `retired/`; age since the armed
  epoch, else since the oldest active card entered `active/`;
- one line per active card (ID order; past 10 → `+<k> more`):
  `<ID> · <min>m · beat "<text≤60>" <age> ago · job <name> <age> <state>`, where `beat none` when there
  is no `.polaris/run/beat/<ID>`, `no job` when no rc-less job's cwd is under its worktree, and
  `<state>` ∈ `moved <age> ago` | `⚠ quiet <age>` (a `warn` file) | `silent (cpu)` (a `silent` file).
Help wording: `pulse [--reenter|--brief]  … --brief: the 10-minute progress line — verdict, landed n of m, one line per lane`.
### 7.3 Stalled, and the ladder
A card in `active/` is **stalled** when its worktree beat mtime, its `.polaris/run/beat/<ID>` epoch and
the newest `prog`/`silent` epoch of every job under its worktree are all older than `idle_minutes`
(default 10) — no worktree and nothing else → the time it entered `active/`.
`.polaris/run/stall/<ID>` = `<rung>\t<epoch>`. A stalled pulse moves the rung 0→1 `act nudge <ID>`,
1→2 `act release <ID>`, 2→3 `act release <ID> --to blocked`. A not-stalled pulse resets rung 1 to 0
(the nudge worked) and keeps rung 2 (memory of the release). The file goes when the card leaves
`active/` for `done/`.
### 7.4 KEYS
`pulse_minutes` default 30 → 10, absent-cost `a run with lanes out arms a progress pulse every 10
minutes; the conductor relays pulse --brief`. `since` stays 6.20.0.

## § 8 The narrow pre-approval (T-361 risk high — `kit/ops/bootstrap.py`, `kit/ops/selftest-install.sh`)
- `PERMS` loses `Bash(bash ops/polaris:*)` and `Bash(ops/polaris:*)` and gains, for each verb V of the
  list below, `Bash(bash ops/polaris V:*)` and `Bash(ops/polaris V:*)`, plus `Bash(bash ops/polaris bg wait:*)`,
  `… bg status:*`, `… bg tail:*` (and the `ops/polaris` forms). Verbs: every dispatched verb of
  `kit/ops/polaris` plus `find show hops init-board help version beat`, EXCEPT `bg` (only the three
  above), `watch`, `approve`, `uninstall`, and every `_`-prefixed or hidden verb.
- `--setup` removes exactly the two old strings from `permissions.allow` when present; no other rule is
  touched (a user's own `Bash(bash ops/polaris status:*)` or `Bash(make:*)` stays). The agent-run path
  (`CLAUDECODE` set) still writes nothing.
- Match model the golden uses (Claude Code prefix rules): `Bash(<p>:*)` matches a command equal to `<p>`
  or starting with `<p> `; `Bash(<c>)` matches exactly `<c>`.
- Golden `setup-narrow` (new): after `--setup` in a fake home seeded with the two old strings and a user
  rule, `bash ops/polaris bg run x -- rm -rf x` and `bash ops/polaris watch -- rm -rf x` match NO allow
  rule; `bash ops/polaris next`, `bash ops/polaris bg wait x --max 150` and `bash ops/polaris beat T-1 -m x`
  do; the two old strings are gone and the user rule stays. `selftest-install.sh`'s blanket-rule check
  becomes: `Bash(bash ops/polaris next:*)` present and `Bash(bash ops/polaris:*)` absent.

## § 9 Words (T-365 — PROTOCOL.md, roles, kit/CLAUDE.md)
- New `## SIGNS OF WORK` in `kit/ops/PROTOCOL.md` (api-kit heading row, T-365 W3 owner) and its name
  in the router's section list (`kit/CLAUDE.md` "Sections:" line).
- BUILDER, SOLO, INTEGRATOR: `beat` at least every 10 minutes of work and before any wait; anything
  that may exceed a minute runs under `watch` (or `bg run`), never `&`/background/a long timeout; a
  script you write prints `POLARIS-BEAT: <what>` at least every 60 s (one bash and one python snippet);
  on exit 4 → `bash ops/polaris release <ID> --to blocked -m "<job> hung: <the ⛔ line>"` and report `parked:`.
- CONDUCTOR: arm the pulse (CronCreate every `pulse_minutes`, default 10, prompt `bash ops/polaris
  pulse --brief, then follow line 1`) when the FIRST lane spawns, any run; relay the brief; apply the
  ladder (nudge → release → park); delete the cron at finish or parked. The two "default 30" mentions
  (PROTOCOL § the pulse, CONDUCTOR step) become 10.
- LONG COMMANDS facts: a foreground command at its timeout is MOVED to the background, not killed; a
  background subagent IS notified of its own background command; the deny rule (§ 6.1) is why `watch`.
- Card T's words (§ 11.4): kit/CLAUDE.md STOP AND ASK — "Away (`presence` says `away`; auto mode alone
  counts)"; Invariant 9 — "`risk: high` NEVER merges without the owner's approval: a recorded yes, the
  approved plan while away, or — a card created during an armed run — the run's approval"; the
  still-waits list stays (deleting pre-existing data, spending money, a force-push, a `risk: high` card
  that predates the run). CONDUCTOR and SOLO say the same in their own steps.
- `role CONDUCTOR` pages stay ≤ 28000 bytes each (doc-server pins the page count — re-pin it if it moves).

## § 10 Release (T-363)
`kit/ops/VERSION` `version: 7.1.0`; `CHANGELOG.md` `## 7.1.0 — <date>` with measured claims only (a
number in it was measured in this run, or it is not there). The joined-tree drill: every golden of this
plan plus the census set, once, on the tree with every card landed.

## § 11 Card T — a run in auto mode never stops for a yes (T-364's last two steps, risk high)
Owner's words and assumptions: `plans/never-stall.md` "Added 2026-11-30". away.md v3, one-yes.md v2.
### 11.1 Auto mode alone counts as away (`kit/ops/lib/presence.sh`)
`_presence_state`: away ⇔ a valid `<sid>` AND `<sid>.mode` ∈ auto | bypassPermissions | dontAsk — the
`.approved` file is no longer required. Why lines: approved → today's
`the plan was approved and this session runs in <m> mode`; not approved →
`this session runs in <m> mode — auto mode counts as away`. Every non-away answer is unchanged.
### 11.2 The presence guard (`kit/ops/hooks/presence-guard.sh`, builtins only)
- Its question refusal uses § 11.1's rule (auto mode alone refuses `AskUserQuestion`), same deny text.
- **Arming at the first board mutation.** PreToolUse Bash/PowerShell, mode ∈ auto | bypassPermissions |
  dontAsk, no `<sid>.approved` and no `<primary>/.polaris/run/<sid>.armed`, `<primary>/ops/board/` a
  directory, and the command runs `ops/polaris` with verb `new`, `claim` or `begin` (after at most one
  `cd <word> && `) → write `<sid>.approved` = one line `<epoch> auto` and arm exactly as `_pg_arm` does
  (line 2 empty, `reentries 0`). The verdict of that call is unchanged (nothing printed). From then on
  the Stop gate, keep-awake and the permission hook see an armed away run with no change of theirs.
  `_presence_has` already skips line 1, so `new` binds the run's slugs exactly as after an approval.
### 11.3 Run-created `risk: high` cards (`kit/ops/lib/builder.sh _handoff_away_yes`)
Unchanged predicate (`plan_covers` is not edited). When `<sid>.approved` line 1 ends ` auto`, the
recorded entries are `merge` ONLY — never a `need:<v>` — with reason `the run's approval (auto mode)`,
and the line is `away: <ID> merges on the run's approval (auto mode, plan <slug>, risk: high, created
during the run) — the close names it`. A card filed before the arming is not bound, so it still waits;
so does every `needs:` (delete, schema, dependency). The `away-yes` event and finish's listing are as today.
### 11.4 Words — T-365 (§ 9).
### 11.5 Checks (T-364 owns): `presence-installed` (the "a session, no plan approved" case re-pins to
away), `presence-guard` (auto-mode-without-approval cases re-pin; a new arming case: `new` in auto mode
writes `.approved` `<epoch> auto` + the armed file, `ls` does not, `default` mode does not, an existing
approval is never overwritten), `away-yes` (appended: a card filed after an auto-mode arming merges with
the § 11.3 line and only a `merge` entry; one filed before does not; a `needs: delete` card does not),
`plan-approval`, `plan-approval-gates`, `away-run` — every case not in auto-mode-without-approval byte-identical.

## Executable checks
| check | owner | listed by |
|---|---|---|
| fast tier `bgidle_judge` cases (selftest/fast.sh) | T-355 | T-355 (`doctor --fast`) |
| `ops/tests/bg-idle.{cmd,expected}` (new): hung (`cat <fifo>`, no writer) warned, killed, retried, exit 4 with the idle line · busy-silent (fake cpu rising) never killed across three windows · chatty never warned · beating (`<dir>/beat` touched) never warned · lost watchdog (kill the wpid) reaped with `reaped:` · cap: a chatty job with `--budget 4 --idle 2` → killed once, no retry, the cap line | T-355 | T-355, T-363 |
| `bg-budget` re-pin (cap, heavy ≤ 900) · `startup-budget` · `awake-hook` (appended wtick case) | T-355 | T-355 |
| `ops/tests/beat-watch.{cmd,expected}` (new) | T-356 | T-356, T-363 |
| `readonly-allow` (appended `beat` / `watch` cases) | T-356 | T-356, T-364 |
| `ops/tests/store-update.{cmd,expected}` (new) | T-357 | T-357, T-363 |
| `checkout-guard-denies` (appended deny cases) · `hook-dispatch` · `hook-budget` (beat case) | T-364 | T-364, T-363 |
| `pulse-run` re-pin · `ops/tests/pulse-brief.{cmd,expected}` (new, ladder rungs 1-3) | T-359 | T-359, T-363 |
| `handover-stop` (appended) · `stop-away` (10 min) | T-360 | T-360, T-363 |
| `ops/tests/setup-narrow.{cmd,expected}` (new) | T-361 | T-361, T-363 |
| `doc-server` · `doc-refs` · `session-context` · `output-style-installed` | T-365 | T-365 |
| `join-migrate` (appended) | T-359 | T-359, T-363 |

## Invariants
- Card T: every presence verdict outside auto | bypassPermissions | dontAsk without an approval is byte-identical.
- Only budgets and the idle rule kill; never by name, never across cwds; a deep check that fails never kills.
- A CPU-busy silent job is never idle-killed.
- Every existing hook verdict, bg verdict 0-4 line and golden byte-identical except the re-pins named above.
- Vendored installs keep asking for majors; `auto_major` is read in machine mode only.

## Changelog
- v1 2026-11-30: created for plan `never-stall` (T-355 … T-363).

## § 12 Added 2026-11-30 (owner, mid-run): results over activity, a hard ceiling, and a scoped reap
Owner: "You should not have the issue running scripts especially once we have approved a plan. We need to
fix that as well; This should not be getting stuck for HOURS." Seen this run: the wave-1 seal hung > 3 h
(golden runner re-ran a leaking golden through command substitution — T-368), the conductor's pulse counted
"tests still starting" as progress, and the harness refused a raw `kill` of the run's own leaked processes.
### 12.1 Pulse judges outcomes (card G / T-359 — binding addition)
`pulse --brief` line 2 becomes `last outcome <age> ago (<what>) · landed n of m · <plan> · <run age>`
(outcome = a card reached done/, a wave sealed, a release step finished — read from EVENTS + `.polaris/bg`
rc files; no git log scan). Each running step (lane, ship/seal/qa/finish job) prints `elapsed vs expected`,
expected = `.polaris/check-times` sum for check/seal/qa, `speed` history per points for a lane, else 30 min.
Line 1 verdicts gain `act overdue <step>` at ≥ 2x expected and `act stop <step>` at ≥ 3x expected (or 60 min
without history). Golden pulse-brief pins both thresholds with a faked clock.
### 12.2 Conductor duty (card H / T-365 — binding addition)
On `act overdue`: in the same turn, identify the cause (the running test/command, its age, whether it is
blocked) and either stop + restart the step under the fixed tooling or park it with the cause. On
`act stop`: stop it (`bash ops/polaris bg run <job> --force -- true` for a job this run started, or `reap`,
§ 12.3) and fix the cause; never wait out a budget. "Tests are still starting" is never progress.
### 12.3 `bash ops/polaris reap [--dry-run]` (card R2)
Stops ONLY processes POLARIS itself started and marked: bg jobs (by job dir pid/wpid with no rc), goldens
(by the `POLARIS_GOLDEN_TAG` T-368 exports, scanned from /proc/<pid>/environ on Git Bash, `ps eww` / /proc
elsewhere), and this repo's lanes (processes whose cwd/env names `.polaris/wt/<ID>` and whose card is not
active). Whole tree via `_bgwatch_kill`; never by name; one line per stop with the reason, appended to
`.polaris/bg/reaped.tsv`. `--dry-run` lists without stopping. Pre-approved: `reap` joins `_NARROW_VERBS`
(bootstrap.py), kit/.claude/settings.json and setup-narrow/perm-tools. The conductor runs `reap` before every
seal and on every `act overdue`/`act stop`. Processes without a POLARIS marker are never touched.

## 13. Parallel by default, and a seal that never blocks or hides (owner plan, 2026-11-30 evening)
Why: on 2026-11-30 the 7.1.0 run took 12 hours for 8 cards. Seals ran inside handoffs, silent and
unbounded, for 74-180 min; and no card could start while its dependencies were landed but unsealed, so
building stopped during every seal. The kit's own `speed` shows 5 parallel lanes land the most cards per
hour on this machine, yet its mission text said one context beats three.

### 13.1 Card P — parallel by default
- **Ready gate.** A `depends_on` entry is satisfied when the card is in done/, OR in review/ AND its
  landed commit (subject ending `[<ID>]`) is on the open `integrate/<date>` wave. `promote` and `next`
  promote such a card; the held line for an unlanded review card is unchanged.
- **Cut.** A card promoted on a landed-not-sealed dependency is cut from the wave tip: `_wave_cut <ID>`
  returns the open wave when any of its `depends_on` is in review/ and landed there (today it does so
  only when the card owns a path the wave changed). Recorded in `branch.feat/<ID>.polaris-cut` as now.
- **`pace: fast | thrifty`** (machine preference and CONVENTIONS key; default `fast`). `triage` with two
  or more claimable tasks, pairwise disjoint `files_owned` and no `depends_on` between them, answers
  `full` (parallel lanes) under `fast`, with the note `pace: fast — <n> independent tasks build side by
  side`; under `thrifty` the solo budget rule decides exactly as today. A single task is unchanged.
- **Mission text.** PROTOCOL.md § TOKEN DISCIPLINE and the block `heal` appends name TWO costs: the
  owner's time and tokens. Independent cards build in parallel by default; thrift targets waste
  (re-reading, a whole suite for a small diff, a strong model running plain commands, idle waiting). The
  sentence "twenty-five subagents in a day is a failure" is removed. `heal` replaces the old bullet
  "Prefer ONE context over three" in an existing block ONLY when that line is byte-identical to what an
  older heal wrote; an edited line is left alone.
- Goldens: a card whose dependency is landed-not-sealed is promoted and cut from the wave tip; `triage`
  on three independent small tasks answers `full` under `pace: fast` and `solo` under `pace: thrifty`.

### 13.2 Card Q — a seal is visible, bounded and separate
- **Visible.** Every wave-check command's output is appended to the seal's own output as it runs (one
  `   wave check: <cmd>` header, then its lines), not hidden in a temp file.
- **Bounded.** Each wave-check command runs under a deadline: 3x its measured time (`.polaris/
  last-suite-seconds` for the whole `test:`, else 1800 s), floor 300 s, cap 3600 s,
  `POLARIS_SEAL_LIMIT=<s>` overrides. Past it: the command's whole tree is stopped through
  `_bgwatch_kill`, the wave is red with `timed out after <s>s`, exit 1. The lease is re-stamped at least
  every 60 s while a command runs.
- **Separate.** `handoff` under `landing: self` never runs a seal inside itself. When a seal is due (last
  lane out, or seal on demand) it starts it as its own watched job — `bg run seal-<date> -- polaris seal`
  — prints the collect line, and returns 0 right after the land.
- **Whole suite only when short.** With `wave_check` a number, the whole `test:` runs at a seal only when
  `last-suite-seconds` is under 600; otherwise the note `wave check: whole test: left to finish — last
  suite took <m> min` and finish runs it once. `wave_check: off` is unchanged.
- Goldens: a wave-check command that hangs is stopped at its deadline with its output in the seal's log;
  a handoff that makes a seal due returns right after landing with the seal running as a job.

## 14. One yes covers the release; a waiting question is asked once (owner plan, 2026-12-01)
Why: on 2026-11-30 a Sonoba run built and tested a release, then waited all night for three answers
(a What's New sign-off, production migrations + deploys + a flag, a TestFlight upload + tag) and
re-asked them at every check-in. The kit's one approval covered only board cards (`need:` =
schema|dependency|delete), release steps were never cards (PLANNER.md "owner-only record cards are not
cards"), `defer` took only a command, and nothing stopped a check-in from relaying the same question.
Owner decisions (2026-12-01): `prod`, `publish` and `content` steps run with no further yes WHEN the plan
the owner approves lists them; the yes is given per plan (never a standing per-project yes).

### 14.1 Release steps (card R1 — new module kit/ops/lib/steps.sh)
- **Record.** `bash ops/polaris step add <slug> --kind prod|publish|content -m "<what, plain words>"
  [-- <cmd…>]` appends one row to the board file `ops/board/steps/<slug>.tsv` (one board commit):
  `<n>\t<kind>\t<what>\t<cmd or ->\t<state>` with state `recorded`. `prod` = production migrations,
  server deploys, feature switches; `publish` = store/registry upload, release tag, public release;
  `content` = user-facing text/screenshots that ship as drafted (a `content` step may have no command:
  approving it IS the sign-off). `prod`/`publish` require a command. `step list [<slug>]` prints the rows.
- **Approve.** `approve --plan <slug>` (cmd_approve_plan) also marks every step row present at that
  moment `approved` (who, date, in the same board commit) and says `+ <k> release step(s)`. A row added
  later stays `recorded`. Plain `approve <ID> <scope>` is unchanged. Auto-mode arming alone (§ 11)
  approves NO step.
- **Run.** `bash ops/polaris step run <slug>` runs, in order, every `approved` row not yet `done`: each
  command under the watchdog (the `bg run` machinery, job `step-<slug>-<n>`), state → `done` or
  `failed: <rc>`; stops at the first failure. A `content` row with no command → `done` at once. `finish`
  calls `step run` for the run's bound plan AFTER its suite is green and base is pushed, and before its
  close; `finish --no-steps` skips it.
- **Gate.** `_fin_gated` lists every `recorded` or `failed` row of the run's plan as `⛔ needs you:
  release step <n> (<kind>): <what>` — so an unapproved step parks the run (one line, never a question).
- **Preflight.** `preflight <slug>` prints `⛔ needs you: <k> release step(s) not approved` while any row is
  `recorded`, and reads the plan text from `plans/<slug>.md` OR `$HOME/.claude/plans/*.md` naming the slug.
- Goldens: step-run (prod + publish + content approved → all run in order and are recorded; a row added
  after approval waits; a failing command stops the rest; auto arming alone runs nothing) · approve-plan
  re-pinned only by appended lines.

### 14.2 Wait properly, tell once (card R2 — pulse.sh, qa.sh, core.sh)
- `defer --ask -m "<question>"` records a waiting question with NO command (deferred.tsv row, command
  `-`); `_fin_gated` lists it like a deferred command. `defer -m … -- <cmd>` is unchanged.
- When everything left is owner-gated (finish's gated list non-empty and nothing claimable, active or
  running), `pulse` line 1 says `parked` even before `finish` writes `<sid>.parked`; its note is
  `everything left needs the owner — told once; delete this check-in (CronDelete) and stop`.
- **Told once.** `notify_fire` de-duplicates by (event, id, note) per run: the same parked/question
  notice fires once (marker `.polaris/run/notified/<hash>`), and `notify-gate question` uses it too.
- An away run with no `notify:` set gets one `preflight` line: `⚠ no notify: set — the owner hears about a
  parked run only when they look`.
- Golden pulse-parked: a deferred question → `finish` lists it; three pulses say `parked`, the notify
  command fires exactly once, the note names CronDelete.

### 14.3 Role text (card R3)
PLANNER's "Needs you before I start" list gains: production changes (migrations, deploys, flags), store
upload and release tag, user-facing content sign-off, sending messages — each resolved by recording it
as a release step (§ 14.1) so the plan's one yes covers it. Release steps the agent can run itself are
recorded steps, never "the close". Every plan shown to the owner carries a `## Release steps this run
will take` section (each step, its kind and command). On a wait: record it (`step`, `defer --ask`), notify
once, delete the check-in; never a private notes file; never re-ask.

## 15. Agents run it themselves (owner plan, 2026-12-01 — 7.1.1)
Why: after 7.1.0 shipped the conductor handed the owner three commands. Two were runnable by an agent
(`prefs --set auto_major=on`; storing the new kit), one was not (`--setup`'s permission rules and hooks).
Owner: "You are responsible the moment I approve a plan." A hand-off is downtime.

### 15.1 The store updates without the owner (card U1 — bootstrap.py)
`arm_machine` (run by `--claude-skill`, with or without `--no-permissions`, and under CLAUDECODE) also runs
the store step when the machine was set up once (`$POLARIS_HOME/kit/current` exists): `_setup_store`
semantics (zip verbatim, `.stored` last, SHA-256 of the archive recorded) and the flip goes through the same
quiet-project rule as `update` (`_store_switch`'s rule: every joined project quiet → `current`, else the kit is
staged as `next` and the line says so). A MAJOR flips only when `auto_major: on` (machine prefs or the run's
CONVENTIONS), else it is staged as `next` with today's major line. It writes NO permission rule, auto-mode
key or hook. Never set up → nothing stored, one line `store: not set up on this machine — skipped`.
Output: `✅ kit stored: <dir> (current: <ver>)` or `   kit staged: <ver> (next — <why>)`.

### 15.2 "Needs you" only when true (card U2 — bootstrap.py)
Under CLAUDECODE (or --no-permissions) the installer compares, read-only, what `--setup` WOULD write to
`~/.claude/settings.json` (permission rules via `merge_permissions`, hook registrations via `_setup_hooks`)
against what is there. Nothing would change → no `⛔ needs you` line at all. Something would → ONE line:
`   optional: python "<zip>" --setup in your own terminal — <n> rule(s)/hook(s) would change (<one-phrase
summary, e.g. "narrows bash ops/polaris:* to POLARIS verbs">); nothing waits on it`. The `⛔` marker is kept
ONLY when a hook the kit needs to run at all is missing (no dispatcher registered).

### 15.3 The rule agents follow (card U3 — roles/PROTOCOL/output style)
"Run it yourself. A command goes to the owner only after the kit or Claude Code refused it for you, and
you quote that refusal." The close lists under "yours" only steps that were refused (quoted) or that need
a person by nature (another machine, a sign-in, the autonomy dial), never a step the agent did not try.

### 15.4 finish ignores its own job (card U4 — qa.sh)
`finish`'s pending-jobs walk skips the job whose pid is an ancestor of the running finish (or whose name is
`$POLARIS_BG_JOB` when bg run exports it), so `bg run <name> -- polaris finish` can finish.

## 16. Fewer hops, measured; no dead ends on old or big repos (owner plan, 2026-12-01 — 7.2.0)
Why: on 2026-12-01 a Mac repo (`atlas`, 5,679 files, 1,264 test files, 6.19) took most of a day per small
card. Measured causes: a 50-60 min full suite at every seal, 308 always-red tests forcing an extra hour of
proof per wave, chats queued behind each other's heavy jobs, 30 min handoffs, and no record of real hops.

### 16.1 Real hops (card H1 — dispatch.sh, index.py)
The PreToolUse dispatcher appends ONE line per Read, Grep, Glob, Edit, Write and MultiEdit call made inside
a task worktree to `<primary>/.polaris/hops/<ID>.tsv`: `<epoch>\t<tool>\t<path or pattern>` — builtins only,
no fork, no network (hook-budget stays green). `bash ops/polaris hops --real [<ID>…]` prints one line per
card: `<ID>  opened <n> files · edited <m> · searches <s> · reads before first edit <r>` and, with no ID, the
last 10 cards plus a median line. `tune` names `hops` when the median reads-before-first-edit exceeds 15.

### 16.2 `pack` lands the builder on the line (card H2 — builder.sh, author.sh)
`pack <ID>` adds, for each owned file and each context file: the top 5 symbol locations (`path:line name`,
from `find --api`-like index data with line numbers), the files that changed together with it in the last
180 days (top 3, count ≥ 3), and the test files that name it (from `_card_reach`). `new` prints `⚠ <path>
usually changes with <owned path> (<n> times) — add it to files_owned?` for each such sibling not on the card.

### 16.3 Big and old repos (card H3 — knowledge.sh, admin.sh)
`pack`'s "where this lives" is built per owned folder from the index (`hops --facts <dir>`), so no folder
falls off an alphabetical cut. The brain code-map caps per folder (≤ 12 lines each) instead of 300 lines
overall. `heal` writes the root `## Where things live` block when it is missing (as INIT does).
`claim` writes the folder guide (`hops --owned` for that folder only) when a card touches a folder of 5+
files with no guide.

### 16.4 Known-failures baseline (card B1 — integrate.sh)
When a wave-check command fails, the seal re-runs THAT command on the base branch in a scratch worktree
(once per base sha, cached in `.polaris/baseline/<sha>/<cmd-hash>.ids`) and compares failure identifiers
(pytest node ids, golden names, or failing lines for other runners). Only failures the base does not have
make the wave red; the report lists them. `wave_baseline: on|off` (default on). Identical base → green
with the note `wave check: <n> failure(s) already on <base> — not this wave's`.

### 16.5 Stock macOS bash (card B2 — core.sh, ci.yml)
No bash ≥ 4 behaviour on paths that run on macOS /bin/bash 3.2: core.sh:688's pattern substitution with
quoted operands is replaced by a portable loop. CI gains a macOS step that runs `doctor --fast` with
`/bin/bash` explicitly.

### 16.6 No dead ends (card B3 — qa.sh, checkout-guard.sh)
`finish` closes a job record whose pid is gone and whose log is older than its budget (writes `rc 125`
and `orphaned: closed by finish` to the log) instead of blocking. The checkout guard allows `git merge` and
`git rebase` (not `--onto` another branch's ref switch) when the command's working directory is inside
`.polaris/wt/<ID>` and that worktree's branch is `feat/<ID>`.

### 16.7 Stock macOS awk (7.2.1 — author.sh, integrate.sh)
Found on the owner's Mac, 2026-12-01: `new` printed `awk: newline in string`. BSD awk (macOS, the one true
awk) refuses a literal newline in a `-v name=value` assignment — it prints that error and DROPS the newline,
so a multi-line list arrives as one run-together string. Two kit paths did it: `_card_reach` (author.sh,
`-v owned=` / `-v globs=`: the "files that touch these cards' files" advisory treated owned files as
not owned) and `_wc_ids` (integrate.sh, `-v roots=`: the known-failures baseline's base run never had its
two checkout roots cut). Rule: a value that can hold a newline reaches awk through `ENVIRON` (an env var
set on the awk command), never `-v`. Golden `awk-newline` runs both paths with a stand-in `awk` first on
PATH that refuses a newline in any `-v` value, as BSD awk does, so the check holds on every OS.

## 17. One yes lands the card (7.3.0, plan v730 — owner-approved 2026-12-02)
Real case, 2026-11-30 → 12-02 in atlas: T-298 (risk: high) carried the owner's recorded `approved: merge`
from 11-30, sat in review/ two days with `held: yes`, blocked `finish` from pushing 51 other commits, and
then asked the owner to type "land T-298" — a second yes for the same decision. Owner: "should be
automatic the moment I approved it". Three kit rules caused it; this section replaces them.
Supersedes: one-yes.md § 2 item 5 (a hand entry sends the merge to the human lane) and smooth.md § 5.3's
"until a typed land" (a held card waits for a typed `land <ID>`). Everything else there stands.

### 17.1 A recorded yes covers the landing (card Y1 — ownership.sh, handover.sh)
`plan_covers` drops item 5: a HAND entry (`<scope> — <who>, <date>: <msg>`) counts exactly like a plan
entry. rc 0 iff autonomy is not `standard`, risk: is set, risk: high ⇒ some entry with scope `merge`
(hand or plan), and every `needs: <v>` ⇒ some entry with scope `need:<v>`. Reasons for rc 1 keep their
wording; the line `a hand-recorded approval is on the task` is gone. Effect: a normal-risk card whose
ask scope the owner approved by hand self-lands at handoff (atlas's 15-45 min SURFACES-row waits).
`next_landable`: a `held: yes` card goes to NX_REV_OK when `plan_covers` is rc 0 AND it has at least one
`approved:` entry (the hold was waiting for a yes, and one is on record — whenever it was written);
otherwise NX_REV_HELD as today.

### 17.2 `approve` lands it at once (card Y2 — builder.sh)
`approve <ID> merge -m "<the owner's words>"` is accepted when the card is `risk: high` or `held: yes`
(today it dies "nothing gates 'merge'"); `approve <ID> need:<v>` when the card's `needs:` lists `<v>`.
Every other scope keeps today's ask-rule / SURFACES-row check. Same containment: refused on feat/*,
-m required, every refusal writes nothing.
When the card is in review/ and, after the new entry, `plan_covers` is rc 0: the same board commit drops
the `held:` line (if any) and appends Notes `- yes recorded (<scope>) — landing now`; then, after
mutex_off, approve continues into the self-land tail handoff already uses (`self_land`: lease → land →
seal → done fan-out), printing what it prints. Lane busy past the bounded wait → the `queued:` line and
rc 0 for the approval (it is recorded; the next `next` routes the land). `landing: integrator` → no
land; one line `approved — <ID> is landable; the integrator lands it`.
`approve --plan <slug>`: after its commit, the same for every review/ card of that plan that is now
covered (one self-land tail per card, in ID order).
The self-land fan-out's held-card skip (builder.sh ~:690) skips a held card only while 17.1's held rule
says it is not landable. Printed recipes stop saying "After the yes: bash ops/polaris land <ID>"; they say
`after the owner's yes: bash ops/polaris approve <ID> merge -m "<their words>" — it lands by itself`.

### 17.3 `finish` never waits on a card that waits on the owner (card Y3 — qa.sh)
Armed or not, every review/ card that `plan_covers` refuses (or that is held with no `approved:` entry)
is a gated item: printed ONCE as `needs you: <ID> — <reason> — <command>` (command: the approve line of
17.2) and NOT counted in `N waiting to land`. With every other gate clear, finish pushes and exits 0;
the needs-you lines stay in its output and in the done signal. Reuse `_fin_gated`'s card reading; the
armed path stays byte-identical.

### 17.4 Wording (card Y4 — roles, PROTOCOL, MANUAL, CLI help)
Every "after the yes: land <ID>, then seal" becomes: when the owner says yes in a chat, that chat records
it — `bash ops/polaris approve <ID> merge -m "<their words, quoted>"` — and the card lands by itself.
A yes relayed from another chat is not the owner's yes (unchanged); the fix is that one yes is enough.

### 17.5 Checks
- `yes-lands` (Y2, hermetic): held risk:high card → `approve <ID> merge -m yes` → done/, its commit on the
  base, no `held:`, no `land` typed · lane busy → queued line, then `next --do` (or the routed land) lands it
  · risk:high with no yes → stays in review/ · normal-risk card with a hand-approved ask scope self-lands
  at handoff · `approve` on feat/* refuses · `approve <ID> merge` on a normal-risk, unheld card refuses.
- `finish-needs-you` (Y3, hermetic): one gated review card + everything else clean → rc 0, pushed, ONE
  needs-you line naming the card and the approve command; armed output unchanged.
- Re-pins only where 17.1-17.4 change a printed line (`plan-approval-gates`, `handover-route`,
  `finish-parked`, `away-yes`, `builder-cmds`, `hops-hold`, `cli-help`), each named in the card's notes.

## 18. A release that finishes itself (7.3.1, plan v731 — owner's yes 2026-12-02: "Yes, fix them")
Real case, 7.3.0's release: (a) the dogfood step replaced ops/polaris while `step run` was still reading it →
`ops/polaris: line 662: icate,: command not found`, rc 127 after every step had succeeded; (b) step 1
(`tools/proof.sh --await macos-latest`) failed "no recorded run for 52e532d" although CI run 46934820665 for
that very commit was green on all three systems — the local record named an older commit; (c) a re-run of
`step run` skipped the failed step 1 and ran steps 2-4 (the tag included) past it; (d) the record of one
tool call the safety check refused parked `finish` ("waiting on you … was denied — it needs a person") with
no command the owner could answer it with.

### 18.1 A script that survives its own replacement (card Z1 — kit/ops/polaris)
bash reads a script as it runs, so a file replaced mid-run feeds it the new file's bytes at the old offset.
kit/ops/polaris's whole body is made one compound command bash parses before running any of it (`{ … ;
exit; }` around everything after the shebang/comment header, or `main "$@"; exit` with the body in a
function) — fast paths, `exec`s and exits keep their behaviour. The lib modules are sourced whole, so they
need nothing. Golden `self-replace`: a copied kit whose `step run` step overwrites that copy's ops/polaris
with different content exits rc 0 with no `command not found`.

### 18.2 Release steps keep their order and find the CI run (card Z2 — steps.sh, tools/proof.sh)
- `step run`: a `failed` row is retried (run again, same job name) BEFORE any later row; a row after a
  failure never runs while the failure stands. A retry that fails again stops there, rc 1, as today.
- `tools/proof.sh --await <job>` and `--report`: no local record for HEAD → use the newest CI run of THIS
  commit on GitHub (`run_id`, the same lookup the plain run does) and say so (`proof: <sha7> — CI run <id>
  (found)`); only when neither exists the `no recorded run` line. The plain run still writes the record.
Goldens: step-run (a failed row first; nothing past it), proof-ci (await with no record but a run).

### 18.3 The owner answers a refused action (card Z3 — builder.sh, qa.sh, pulse.sh, help)
`bash ops/polaris approve --denied <n|all> -m "<the owner's words, quoted>"` — n = the row's number as
`finish`/`pulse` list it. Same containment as approve (refused on feat/*, -m required, writes nothing on
refusal). It never edits .polaris/run/denied.tsv; it appends `<denied ts>\t<who>\t<date>\t<msg>` per row to
.polaris/run/denied-acked.tsv. `_fin_gated` (and pulse's needs-you read) skip a denied row whose ts is
acked. finish/pulse print each unacked denied row with that command. Only the owner's words count: an
agent runs it only to record what the owner typed in its own chat (same rule as approve).
Golden `denied-ack`: an armed fixture with one denied row parks finish; after `approve --denied 1 -m yes`
finish no longer names it; denied.tsv is byte-identical; feat/* refuses.
