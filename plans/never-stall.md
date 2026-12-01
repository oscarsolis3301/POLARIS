# Never stall (kit 7.1.0) — plan slug `never-stall`

Owner-approved 2026-11-30 (plan text: `C:\Users\oscar\.claude\plans\i-d-like-for-you-iterative-stearns-of-92029365-0619-40e8-8939-d1581417c574.md`).

## The owner's words (2026-11-30)
"some projects still stall when running scripts and or builders, we want to ensure that it does not stall
ever (running for 2 hours non stop but not doing anything because the script it ran/made is not fully
optimized for example). What i'd like to also do is for the agent/builders to be updating every 5-10
minutes (or a reasonable time) so that way it is always moving/progressing it forward." On killing: "My
worry with killing it is if it is still doing work accidentally killing it midway. Maybe we can ensure all
builders and agents are saying something, showing signs of work if they are building just in case? Option
A [kill after 10 min of no progress, retry once, then park the card and continue] is what we lean towards."

## Owner decisions (the plan's yes — do not re-ask)
- Kill only when EVERY sign of work is flat for `idle_minutes` (10); warn at `idle_warn_minutes` (5); retry
  once; then park the card with the reason and continue the run. A CPU-busy silent job is never idle-killed.
- Agents and builders must show signs of work (automatic tool-activity beat + explicit `beat` + script
  heartbeat lines), so real work is never mistaken for a hang.
- A progress line every 10 minutes (`pulse_minutes` 10) for any run with lanes out.
- Majors apply automatically on this machine: new machine key `auto_major: on|off` (default off).
- Card S: `--setup` narrows the blanket `Bash(bash ops/polaris:*)` pre-approval so the command inside
  `bg run`/`watch` is judged by auto mode (security hole found while designing).
- Card E and S are `risk: high` (guards, permission rules) — covered by this approval via `approve --plan`.
- "Human only" rows (`kit/CLAUDE.md`, `kit/ops/polaris`, `kit/ops/hooks/*`) are in scope.
- WON'T touch: `.github/` · `ops/` by hand · RULES lines (new ones allowed with who/why) · CONVENTIONS
  values · any other project (Sonoba is a separate, owner-gated step after release) · no new dependency.

## Verified facts the design rests on (2026-11-30)
Docs (code.claude.com/docs/en): PreToolUse `tool_input` for Bash/PowerShell has `command`, `description`,
`timeout` (ms), `run_in_background`; subagent calls carry `agent_id`/`agent_type`; permission rules are
evaluated against a hook's `updatedInput`, so a rewrite to `bash ops/polaris watch -- <cmd>` would ride the
allow rule — REJECTED; a foreground command at its timeout is MOVED TO THE BACKGROUND, not killed;
desktop/terminal sessions have no limit on background commands; `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS=1`
would also remove background agents — REJECTED; Stop payload has `background_tasks` (type shell, command)
and `session_crons`; scheduled prompts fire only between turns, `*/10` runs 0-5 min late consistently;
main-conversation cache 1 h on a subscription. Not verified: whether SubagentStop gets `background_tasks`
(the drill must prove it before relying on it).
Measured on this machine: `ps -ef`/`ps -W` ≈ 36 ms; `/proc/<pid>/stat` utime/stime readable for MSYS
processes and their direct native children; native grandchildren (swift-frontend under swift.exe) are not
in the MSYS table — PowerShell `Get-CimInstance Win32_Process` (pid, ppid, CPU) ≈ 0.33 s warm; `wmic`/`pwsh`
absent; on Sonoba `git status --porcelain` 0.09 s main / 0.22 s worktree, `find -newermt` 29.9 s (file scan
REJECTED); a bash start ≈ 25 ms. Code gaps: `checkout-guard.sh:376` exits before the worktree-beat touch at
`:390` unless the command has git/rm/kill; `_store_update` skips any `auto_update` other than `on` (so a new
value of that key would freeze ≤7.0 kits — hence a separate `auto_major` key); 6.19 has no `migrate`.

## A. No-progress watchdog — new `kit/ops/lib/progress.sh` (≤300 lines, module-layout v13) + bgwatch.sh loop
Signals ("moved" if ANY changed in the window): (1) log grew (`[ log -nt <dir>/seen ]`); (2) child pid set
changed (`_bgwatch_tree`); (3) tree CPU grew ≥1 s per minute (Git Bash: builtin reads of /proc/<p>/stat
fields 14-17 after the last `)`; elsewhere one `ps -A -o pid= -o ppid= -o time=`); (4) `<dir>/beat` newer
than last sample; (5) deep checks only after `idle_warn_minutes` flat, at most 2 per idle stretch: a
PowerShell Win32_Process CPU sum over the native tree under the job root, and `git --no-optional-locks
status --porcelain | cksum` of the job's cwd. A deep check that fails counts as MOVED (never a wrong kill;
log once). Verdicts: moved → `<dir>/prog` + clear warn; flat ≥ warn → one log line `bg: no sign of work for
5m (flat: log cpu kids files beat) — killed at 10m unless it moves` + `<dir>/warn`; flat ≥ kill → kill tree,
append `bg: hung — idle 10m · flat: … · last lines:` + `tail -n 5`, retry once (`bg_retries`), then
`overrun` third field `idle`, rc 124, `bg wait` exit 4; CPU busy but nothing else → label `silent`, never
idle-killed. Outer cap: budget = min(today's rule, `job_cap_minutes`×60) (+ min(POLARIS_HEAVY_WAIT, 900)
for kit commands); a cap kill of a job that was busy throughout is NOT retried (`⛔ <n> ran past its 60m cap
while busy`); `⛔ <n> hung — no sign of work for 10m (flat: …), 2 attempts`. The watchdog writes `<dir>/wtick`
each poll; `bgwatch_reap` applies the idle rule to a job whose wtick is >3 min old (keep-awake calls reap
every 55 s). Poll: cheap signals every 60 s (every 1 s when `--idle` ≤120 s, for drills).
Loop shape (bash 3.2) — see the 2026-11-30 design notes in the conductor's plan; keep the relaunch path
exactly as today. Tests without real waiting: fast-tier `bgidle_judge <prev> <cur> <since> <now> <warn>
<kill>` → moved|quiet|warn|kill|silent; drill `bg-idle` with seam `POLARIS_PROGRESS_FAKE=<file>` feeding
cpu/kids/files: hung (`cat <fifo>` no writer) warned+killed+retried+exit 4; busy-silent never killed across
three windows; chatty never warned; beating never warned; lost watchdog reaped. `bg-budget` re-pinned for the
cap and no-retry-after-busy-cap. Keys (KEYS.tsv, machine-eligible person keys): `idle_warn_minutes` 5,
`idle_minutes` 10, `job_cap_minutes` 60; `stall_minutes` stays for away marking or is folded — Planner decides.
On exit 4 a builder runs `release <ID> --to blocked -m "<job> hung: <killed line>"` and reports `parked:`.

## B. `migrate` from an older major
`cmd_migrate` (kit/ops/lib/join.sh) writes `.polaris/kit-seen` = the repo's OLD version so the next command
runs the lazy 6.x → 7.x upgrade + heal; the install skill's `## Migrate` names the store-kit invocation
`bash "$HOME/.claude/polaris/kit/<ver>/ops/polaris" migrate` (6.19 has no migrate verb). Golden join-migrate.

## D. `beat`, `watch`, `pulse --brief` data (progress.sh + kit/ops/polaris dispatch/help)
`polaris beat <ID> -m "<what>"` → `.polaris/run/beat/<ID>` (`<epoch>\t<text>`) + touch the worktree beat;
`--job <name>` writes `<bg dir>/beat`. No board commit, no EVENTS line. `polaris watch [--name n] [--max s]
-- <cmd>` = `bg run <name>` + `bg wait --max` (default 150) with bg wait's exit codes; exit 2 prints one
resumable `bg wait <name> --max 120` line; default name `w-<epoch>`. `ra_polaris_ok` (readonly-allow.sh)
approves `beat` (trust tier → owner re-runs --setup). `bg` appends `.polaris/bg/long.tsv` (command prefix,
seconds) for any green run over 100 s (used by E). Golden beat-watch.

## E. Hooks (risk high)
(1) Deny rule in `checkout-guard.sh _cg_hook` AHEAD of its early exit, builtins only: deny a Bash/PowerShell
call that sets `run_in_background: true`, a `timeout` > 170000 (when `agent_id` present) or > 300000, or
detaches inside a foreground call (unquoted `&` at end/`;`/`)`, `nohup`, `setsid`, `disown`,
`Start-Process`, `Start-Job`; mask quoted text as gate 3 already does), or whose prefix is in
`.polaris/bg/long.tsv` — unless the command is `bash ops/polaris bg|watch …` (optionally after `cd x &&`).
Reason: `POLARIS: long or detached commands run under the watchdog — bash ops/polaris watch -- <cmd> (or bg
run <name> -- <cmd>)`. Deny-only. (2) Every-tool beat: dispatch.sh, before its read-only early return, when
the payload cwd is inside `*/.polaris/wt/<ID>`, touch `.git/worktrees/<ID>/polaris-beat` (one builtin
redirect, no fork; extend hook-budget to prove it); move checkout-guard's touch ahead of its early exit for
vendored installs. (3) Stop/SubagentStop safety net in handover-hook.sh: a `background_tasks` shell whose
command is not `ops/polaris bg|watch` → block once: `unwatched: <desc> — stop it (TaskStop <id>) and re-run it
as bash ops/polaris watch -- <cmd>`. Every existing verdict byte-identical; append cases only.

## F. `auto_major` (store.sh, core.sh allowlist, KEYS.tsv, update-hook.sh)
`_store_update` applies a MAJOR when `auto_major` is `on` (still waits for a quiet machine; `kit/next`
holds it); session start line `✅ POLARIS kit <old> → <new> (major · auto_major: on) — <n> project(s)
moved` (+ trust-tier line if it changed). Machine-kit mode only; vendored repos keep asking. Golden
store-update.

## G. Pulse for any run (pulse.sh, handover.sh, KEYS pulse_minutes 10)
`cmd_pulse` acts when the run is armed OR `active/` has cards. `pulse --brief` ≤12 lines, ~1 s: line 1
verdict (ok | act nudge <ID> | act release <ID> | done | parked), line 2 `landed n of m · <plan> · <age>`,
then one line per building lane: ID, minutes, last beat text + age, job name + age + state (output Ns ago |
⚠ quiet Nm | silent (cpu)). Stall ladder counted in `.polaris/run/stall/<ID>`: first stalled pulse → `act
nudge`, still stalled at the next → `act release`, stalled again after respawn → `release --to blocked`.
Stalled = no worktree beat, no `beat`, no job progress for `idle_minutes`. Goldens pulse-run, pulse-brief.

## S. Narrow pre-approval (risk high) — `kit/ops/bootstrap.py` `--setup` (+ any golden pinning PERMS)
Replace `Bash(bash ops/polaris:*)` / `Bash(ops/polaris:*)` in what `--setup` writes with POLARIS's own
read-only and board verbs (enumerate from `polaris help`) plus `bg wait|status|tail`, `watch` NOT included
(its inner command must be judged). `--setup` removes the old blanket rules it wrote earlier (identity
match only; never the user's own rules). A golden proves `bash ops/polaris bg run -- rm -rf x` no longer
matches a written allow rule while `bash ops/polaris next` does. Keep the agent-run path writing nothing.

## H. Role and PROTOCOL text (roles BUILDER, SOLO, INTEGRATOR, CONDUCTOR, kit/ops/PROTOCOL.md)
New `## SIGNS OF WORK` PROTOCOL section; BUILDER/SOLO/INTEGRATOR: post `beat` at least every 10 min of work
and before any wait; run anything that may exceed a minute with `watch` (or `bg run`), never `&`/background;
scripts you write print `POLARIS-BEAT:` at least every 60 s (bash and python snippets); on exit 4 park with
the killed line. CONDUCTOR: arm the 10-min pulse when the first lane spawns (any run), relay `pulse --brief`,
apply the nudge → release → park ladder, delete the cron at finish/parked. Correct LONG COMMANDS facts
(foreground at timeout is backgrounded, not killed; a background subagent IS notified of its own background
command). role-size / router-size goldens.

## R. Release card: kit/ops/VERSION 7.1.0 + CHANGELOG (measured claims only) + joined-tree drills.

## Waves
W1: A, B · W2: D, F · W3: E, G, S · W4: H · R. Census goldens ride every lib card; one owner of api-kit +
KEYS.tsv per wave; a card owns every expected file its change moves (list the printed strings each card
changes and which goldens pin them — last run lost hours to missed ones). Windows: PYTHONIOENCODING=utf-8 and
LF output in any golden python; tests use fake HOME/CLAUDE_CONFIG_DIR, POLARIS_PREFS=, CLAUDECODE explicit.

## DONE looks like
The drills above green; every existing hook verdict byte-identical; `finish` exit 0; CI green on three
systems; dogfood matches the published SHA-256; this machine's kit store at 7.1.0. Sonoba is NOT part of
this run (owner-gated afterwards).

## Added 2026-11-30 (owner, mid-planning): a run in auto mode never stops for a yes
Owner's words: "They are in auto mode, why do i keep having to say yes to specific tasks? It should fully
and completely seamlessly run to completion." (Another project's run stopped with "Need from you: a yes for
T-298" — a risk: high security-fix card created mid-run, so no approved plan covered it.)
- assumed: (recommended, taken under the away rule — the presence guard refused the question) a `risk: high`
  card CREATED DURING an armed run (its `plan:` is the run's plan, or it was filed after arming) merges on the
  run's approval once its checks pass; the handoff prints an `away:` line and `finish` lists it. Still waits
  for a person: deleting pre-existing data, spending money, force-pushes, and `risk: high` cards that predate
  the run. Code: `plan_covers` (kit/ops/lib/ownership.sh ~277-303) + `approve --plan` recording, self_land.
- assumed: auto mode alone counts as away (presence.sh: away ⇔ permission mode auto|bypassPermissions|dontAsk,
  plan approval no longer required); a session in auto mode never asks — recommended option + `assumed:` line,
  park only what has no safe default. The away arming (`.armed`) happens at the first board mutation of a run
  when no plan was approved.
- Card T (risk: high, it changes a merge gate): presence.sh, presence-guard.sh, ownership.sh plan_covers,
  the approve/handover paths that read them, roles text (CONDUCTOR, SOLO, kit/CLAUDE.md STOP AND ASK + Invariant
  9 wording), contracts away.md + one-yes.md new sections; goldens presence-guard, stop-away, plan-covers /
  one-yes goldens (find them), every existing verdict byte-identical where the run is not armed.

## Revised 2026-11-30 (owner): nothing stuck for hours after approval
See ops/contracts/never-stall.md § 12: the pulse judges outcomes and flags `overdue` at 2x / `stop` at 3x the
measured time (cards G and H); a scoped, pre-approved `polaris reap` stops only processes POLARIS started
(card R2); the golden runner can never hang (T-368) and the bg-idle drill cleans up (T-367).
