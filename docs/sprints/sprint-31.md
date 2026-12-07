# Sprint 31 — Never stall (7.1.0) (2026-11-30–)

## T-355 — "Nothing hangs unnoticed - a background job that shows no sign of work for 10 minutes is warned at 5, killed, retried once and parked, a busy silent job is never killed, and job budgets are capped at an hour"
points 13 · risk normal · landed dc08ffca (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: kit/ops/KEYS.tsv, kit/ops/hooks/awake-hook.sh, kit/ops/lib/bg.sh, kit/ops/lib/bgwatch.sh, kit/ops/lib/core.sh, kit/ops/lib/progress.sh, kit/ops/lib/selftest/fast.sh, kit/ops/polaris, ops/tests/api-kit.expected, ops/tests/awake-hook.cmd, ops/tests/awake-hook.expected, ops/tests/bg-budget.cmd, ops/tests/bg-budget.expected, ops/tests/bg-idle.cmd, ops/tests/bg-idle.expected, ops/tests/cfg-layers.expected, ops/tests/startup-budget.cmd, ops/tests/startup-budget.expected

### Why
Today a background job is only killed when it outlives a budget, and a job with no history gets 30
minutes plus 30 more for POLARIS commands plus a retry, so a hung script can sit for one to two hours
doing nothing. The owner wants the opposite: a job that shows no sign of work for 10 minutes is
noticed, warned at 5, killed, retried once and then parked so the run carries on — while a job that is
really working (printing, using CPU, starting processes, changing files, beating) is never killed.

This card builds that watchdog. A new module, `kit/ops/lib/progress.sh`, takes a cheap sample of every
sign of work once a minute and a small pure function, `bgidle_judge`, turns two samples into one word:
moved, silent, quiet, warn or kill. Two deeper checks (a PowerShell CPU sum that sees Windows-native
grandchildren, and a git status checksum of the job's folder) run only after 5 flat minutes, and a deep
check that cannot run counts as "moved" so nothing is ever killed by mistake. The existing watchdog loop
in `bgwatch.sh` uses it; the reaper and keep-awake catch a watchdog that died. Budgets get an outer cap
(`job_cap_minutes`, 60) and a job that was busy the whole way and still hit the cap is not retried —
that is the "unoptimized script" case, and a retry would only repeat it.

Everything is specified in `ops/contracts/never-stall.md` §§ 1-2; the exact words of every new line are
pinned there. This is the W1 owner of kit/ops/polaris, KEYS.tsv, core.sh, bg.sh and api-kit.expected.

### Acceptance
- [ ] fast tier: bgidle_judge returns moved / silent / quiet / warn / kill for the § 2.2 cases (empty field never counts; CPU threshold scales with the sample interval)
- [ ] bg-idle (new): hung job (`cat` on a fifo with no writer, --idle 2) warned, killed, retried once, exit 4 with the § 2.5 idle line · busy-silent (fake cpu rising through POLARIS_PROGRESS_FAKE) never killed across three windows · chatty never warned · a job whose dir/beat is touched never warned · watchdog pid killed → `bg reap` prints `reaped:` with the idle line · a chatty job with `--budget 4 --idle 2` (sampled every poll) → killed once, no retry, the cap line; bg-budget's case b (a sleeping job, `--budget 2`, never sampled) still retries. Whole golden under ~30 s
- [ ] bg-budget: existing lines byte-identical; new cases pin the job_cap_minutes cap and the heavy wait capped at 900; `--budget` stays verbatim
- [ ] every existing bg verdict and exit-4 two-field line byte-identical (bg-lifecycle, handover-stop, pulse-run unchanged)
- [ ] awake-hook: existing lines identical, one appended case (stale wtick → bg reap triggered)
- [ ] KEYS rows idle_warn_minutes 5, idle_minutes 10, job_cap_minutes 60 (since 7.1.0, scope machine) and the allowlist; keys-drift green
- [ ] api-kit: rows for bgidle_judge and the three keys only

## T-356 — "Signs of work on demand - polaris beat records what a lane is doing, polaris watch runs a long command under the watchdog and collects it, and commands that ran long are remembered"
points 5 · risk normal · landed e5a67bca (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: kit/ops/hooks/readonly-allow.sh, kit/ops/lib/bg.sh, kit/ops/lib/progress.sh, kit/ops/polaris, ops/tests/beat-watch.cmd, ops/tests/beat-watch.expected, ops/tests/readonly-allow.cmd, ops/tests/readonly-allow.expected, ops/tests/startup-budget.cmd, ops/tests/startup-budget.expected

### Why
The watchdog (T-355) can only tell working from hung by signs of work. This card gives agents and
scripts two ways to show them and one way to run long commands safely:

- `bash ops/polaris beat <ID> -m "<what I'm doing>"` writes the lane's last words to a local file and
  marks its worktree busy; `beat --job <name>` marks a background job busy. No commit, no board event —
  cheap enough to run every few minutes.
- `bash ops/polaris watch -- <cmd>` runs a command as a watched background job and waits up to 150 s
  inline, then prints one line saying how to keep collecting. This is what the guard (T-358) tells
  agents to use instead of `&`, background calls or long timeouts.
- When a job finishes green after more than 100 s, `bg wait` remembers its first three words in
  `.polaris/bg/long.tsv`, so the guard can recognise that command next time.

`beat` is auto-approved by the read-only hook (it writes only local files); `watch` is NOT, because the
command inside must be judged. Exact words and formats: `ops/contracts/never-stall.md` § 4.

### Acceptance
- [ ] beat-watch (new): beat writes `.polaris/run/beat/<ID>` and touches the worktree beat; `--job` writes the job's beat file; usage errors rc 1 and write nothing; watch green / red / exit 2 with the one resumable `--max 120` line / exit 4 from a hung job (`--idle` sized); a green run over 100 s (start/end written by hand) recorded once in long.tsv, a kit command never
- [ ] readonly-allow: existing lines identical; appended cases — `bash ops/polaris beat T-1 -m x` approved, `bash ops/polaris watch -- true` not
- [ ] help lists beat, watch and `pulse [--reenter|--brief]` with the § 7.2 wording; loader row `beat) _mods="core progress"`; startup-budget re-pinned
- [ ] progress.sh ≤ 300 lines, bg.sh ≤ 300 lines (one call line in bg.sh for long.tsv)
- [ ] api-kit is NOT in this card's verify: T-357 (W2 owner) writes the cmd_beat and cmd_watch rows (never-stall § 4.4)

## T-357 — "Major updates can apply themselves on this machine - a new auto_major setting lets the machine kit move to a new major at the next quiet moment, and says so at session start"
points 3 · risk normal · landed b407ab48 (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: kit/ops/KEYS.tsv, kit/ops/lib/core.sh, kit/ops/lib/store.sh, ops/tests/api-kit.expected, ops/tests/cfg-layers.expected, ops/tests/store-update.cmd, ops/tests/store-update.expected

### Why
Kits up to 7.0 never move to a new MAJOR by themselves: the session start prints one line and waits for
`bash ops/polaris update --major`. That is why a project on this machine sat on 6.19 while the fixes it
needed shipped in 7.0. The owner wants majors to apply automatically here.

This card adds one machine setting, `auto_major` (default `off`). When it is `on`, the machine update
applies a major exactly as `update --major` would — still only once every joined project is quiet (a
busy one holds it in `kit/next`) — and the session-start line says what moved. It is a NEW key on
purpose: kits up to 7.0 treat any `auto_update` value other than `on` as off, so reusing that key would
freeze them. Vendored (per-project) installs never read it and keep asking. Spec:
`ops/contracts/never-stall.md` § 5.

This card is also the W2 owner of `ops/tests/api-kit.expected`: write your `auto_major` key row AND
T-356's `cmd_beat` / `cmd_watch` rows (pinned names, § 4.4). Your api-kit verify line checks those two
rows are present and diffs with them excluded, because your worktree cannot index T-356's code; the
strict diff runs at the wave gate.

### Acceptance
- [ ] store-update (new): off → today's MAJOR line, no flip · on + quiet → flip + `✅ POLARIS kit <old> → <new> (major · auto_major: on) — <n> project(s) moved` · on + busy → kit/next staged, no flip · vendored fixture with auto_major: on → unchanged vendored notice
- [ ] machine-update, store-launcher, no-self-grant, session-context byte-identical
- [ ] KEYS row `auto_major 7.1.0 off <cost> (no ask) machine`; core.sh machine allowlist gains it; keys-drift green
- [ ] api-kit gains exactly three rows: auto_major (key), cmd_beat and cmd_watch (fn, progress.sh)

## T-359 — "A progress line every 10 minutes for any run - pulse --brief shows each lane's minutes, last beat and job state, a stalled lane is nudged, restarted, then set aside, and migrate works from an older major"
points 7 · risk normal · landed add4543a (2026-12-01) · claimed 2026-11-30 → done 2026-12-01
files touched: kit/.claude/skills/polaris-install/SKILL.md, kit/ops/KEYS.tsv, kit/ops/lib/join.sh, kit/ops/lib/pulse.sh, ops/tests/join-migrate.cmd, ops/tests/join-migrate.expected, ops/tests/pulse-brief.cmd, ops/tests/pulse-brief.expected, ops/tests/pulse-run.cmd, ops/tests/pulse-run.expected

### Why
Today the progress check-in (`polaris pulse`) only acts on an approved away run, every 30 minutes, and
a stalled lane is only flagged after 20. The owner wants a progress update every 5-10 minutes for any
run with lanes out, and a lane that stops moving to be handled, not just noticed.

This card makes `pulse` act whenever `active/` has cards (an unarmed, empty board stays byte-identical),
adds `pulse --brief` — at most 12 lines in about a second: the verdict, `landed n of m`, then one line
per building lane with its minutes, its last `beat` text and age, and its job's state (moved, ⚠ quiet,
or silent-but-using-CPU) read from the files T-355 and T-356 write — and adds the stall ladder: a lane
with no worktree beat, no `beat` and no job progress for `idle_minutes` gets `act nudge <ID>` on the
first pulse, `act release <ID>` on the next, and `act release <ID> --to blocked` if it stalls again
after the restart. The default `pulse_minutes` drops from 30 to 10. Spec: `ops/contracts/never-stall.md` § 7.

Last step — the plan's section B, carried here because join.sh is SURFACES-mapped and a separate card
could share no wave with this one (never-stall § 0). A project still on a 6.x kit cannot move to the
shared machine kit today: its own `ops/polaris` has no `migrate` verb, and `migrate` records the NEW kit
in `.polaris/kit-seen`, so the lazy `upgrade` + `heal` never runs after the commit. `migrate` now records
the project's OLD version, and the install skill's `## Migrate` names the machine kit's CLI —
`bash "$HOME/.claude/polaris/kit/<ver>/ops/polaris" migrate` — for a project without the verb (§ 3).

### Acceptance
- [ ] pulse-run: unarmed + empty board lines byte-identical; re-pinned/appended — unarmed with an active card → `ok` (or a ladder rung), armed lines unchanged
- [ ] pulse-brief (new): line 1 verdict, line 2 `landed <n> of <m> · <plan> · <age>`, a lane line with `beat none` / a beat text, `no job` / `moved` / `⚠ quiet` / `silent (cpu)`; ≤ 12 lines with 11 active cards (`+<k> more`); ladder rungs 1 → 2 → 3 across three stalled pulses, rung 1 reset by a beat, the stall file removed when the card reaches done/
- [ ] KEYS pulse_minutes default 10 and its absent-cost text; since stays 6.20.0; api-kit unchanged
- [ ] `next` (handover-route) byte-identical — handover.sh is owned only if a shared helper must live there
- [ ] join-migrate: existing lines byte-identical; appended — after migrate kit-seen names the old version; the next `status` runs the lazy upgrade once and kit-seen then names the machine kit; migrate's printed lines unchanged; `git revert` still restores byte for byte
- [ ] SKILL.md `## Migrate` body names the store-kit invocation; no heading added

## T-360 — "No session ends with an unwatched background command - the stop hook blocks once and names the watch remedy, and the arm-the-pulse hint defaults to every 10 minutes"
points 3 · risk high · landed 8d358fd2 (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: kit/ops/hooks/handover-hook.sh, ops/tests/handover-stop.cmd, ops/tests/handover-stop.expected, ops/tests/stop-away.expected

### Why
The guard (T-358) stops new unwatched long commands, but a session can still have one running from
before, and Claude Code lets a session end with a background shell still going — nobody would collect
or kill it. This card adds a safety net to the Stop and SubagentStop hook: if the payload's
`background_tasks` holds a shell whose command is not `ops/polaris bg …` or `watch …`, the stop is
blocked ONCE with `unwatched: <description> — stop it (TaskStop <id>) and re-run it as bash ops/polaris
watch -- <cmd>`; the next stop for the same task falls through to today's rules.

It also changes the hook's "arm the pulse" hint default from 30 to 10 minutes, to match
`pulse_minutes` (T-359). That is the ONE existing verdict that changes (stop-away re-pins); every other
Stop/SubagentStop verdict stays byte-identical. Whether SubagentStop payloads carry `background_tasks`
is unverified, so the rung fires only when the field is present and nothing relies on it. Spec:
`ops/contracts/never-stall.md` § 6.3. risk: high — the plan's yes covers it (`approve --plan`).

### Acceptance
- [ ] handover-stop: existing lines byte-identical; appended — an unwatched shell blocks once with the exact line; the same id's second Stop falls through; a `bash ops/polaris bg wait x --done` shell and a `watch` shell never block; empty and absent lists unchanged; SubagentStop with the field blocks, without it unchanged
- [ ] stop-away: only the "every 30 min" hint line becomes "every 10 min"; the `pulse_minutes: 15` case unchanged
- [ ] stop-question, away-run, run-caps-plan, session-context, hook-dispatch byte-identical

## T-361 — "Setup stops pre-approving every polaris command - only POLARIS's own verbs are pre-approved, so the command inside bg run or watch is judged by auto mode"
points 3 · risk high · landed 35e94c78 (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: kit/ops/bootstrap.py, kit/ops/selftest-install.sh, ops/tests/setup-narrow.cmd, ops/tests/setup-narrow.expected

### Why
`python polaris-v5.zip --setup` writes `Bash(bash ops/polaris:*)` and `Bash(ops/polaris:*)` into the
owner's Claude Code settings. Those rules pre-approve EVERY command that starts with `bash ops/polaris`
— including `bash ops/polaris bg run x -- rm -rf …` and the new `watch -- <cmd>`, whose inner command is
then never judged by auto mode. That is a security hole found while designing this plan, and it gets
wider the moment the guard (T-358) tells agents to run everything through `watch`.

This card replaces the two blanket rules with one prefix rule per POLARIS verb (both spellings), plus
`bg wait`, `bg status` and `bg tail` — never `bg` itself, `watch`, `approve` or `uninstall`. `--setup`
also removes exactly those two old strings when it finds them, and touches no other rule. The command
inside `bg run`/`watch` then goes through auto mode's normal judgment: no prompt for harmless commands,
a block for dangerous ones. The owner re-runs `--setup` once after 7.1 ships. Spec:
`ops/contracts/never-stall.md` § 8. risk: high — the plan's yes covers it (`approve --plan`).

### Acceptance
- [ ] setup-narrow (new): after `--setup` in a fake home seeded with the two old strings, a user's `Bash(bash ops/polaris status:*)` and `Bash(make:*)`: `bash ops/polaris bg run x -- rm -rf x` and `bash ops/polaris watch -- rm -rf x` match no allow rule; `bash ops/polaris next`, `bash ops/polaris bg wait x --max 150`, `bash ops/polaris beat T-1 -m x` do; the old strings are gone, both user rules stay; a second `--setup` changes no byte
- [ ] the agent-run path (CLAUDECODE set) still writes nothing (no-self-grant unchanged)
- [ ] selftest-install.sh asserts `Bash(bash ops/polaris next:*)` present and `Bash(bash ops/polaris:*)` absent
- [ ] api-kit unchanged (new python helpers are `_narrow_*`)

## T-364 — "Long commands cannot slip past the watchdog, and auto mode never stops for a yes - the guard refuses background, long-timeout, detached and known-long calls, every tool call in a task folder counts as a sign of work, auto mode alone counts as away, and a risk: high card created during the run merges on the run's approval"
points 10 · risk high · landed 2860bcc3 (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: kit/ops/hooks/checkout-guard.sh, kit/ops/hooks/dispatch.sh, kit/ops/hooks/presence-guard.sh, kit/ops/lib/builder.sh, kit/ops/lib/presence.sh, ops/tests/away-yes.cmd, ops/tests/away-yes.expected, ops/tests/checkout-guard-denies.cmd, ops/tests/checkout-guard-denies.expected, ops/tests/hook-budget.cmd, ops/tests/hook-budget.expected, ops/tests/hook-dispatch.cmd, ops/tests/hook-dispatch.expected, ops/tests/presence-guard.cmd, ops/tests/presence-guard.expected, ops/tests/presence-installed.expected

### Why
Claude Code does not kill a foreground command at its timeout — it moves it to the background — and a
desktop session has no limit on background commands. So a builder that runs a slow script directly, or
with `&`, or with a long timeout, is not watched by anything, and a hung script can run forever. That is
the stall the owner keeps seeing.

This card closes that path in the guard every Bash/PowerShell call already passes (checkout-guard: the
standalone hook in a per-project install, and folded into the one dispatcher in a joined project). A
call that runs in the background, sets a timeout over 170 s in a subagent or 300 s otherwise, detaches
itself (`&`, `nohup`, `Start-Process` …), or starts with a command POLARIS has seen take over 100 s
(`.polaris/bg/long.tsv`, written by T-356) is DENIED with one line naming the remedy:
`bash ops/polaris watch -- <cmd>`. `bash ops/polaris bg …` and `watch …` themselves are exempt. It is
deny-only on purpose: rewriting the command was rejected because Claude Code judges permissions against
the rewritten command, so a rewrite would ride the `bash ops/polaris` allow rule.

It also makes every tool call inside a task worktree count as a sign of work: the dispatcher touches the
worktree's beat file with one builtin redirect before its early return, and checkout-guard's existing
touch moves ahead of its first gate (today it only beats when a command mentions git, rm or kill).
Spec: `ops/contracts/never-stall.md` §§ 6.1-6.2.

The last two steps are card T, added by the owner mid-planning ("They are in auto mode, why do i keep
having to say yes to specific tasks? It should fully and completely seamlessly run to completion."). A
run stopped asking for a yes on a `risk: high` card it had created itself, because no approved plan
covered it. Now auto mode alone counts as away (`presence` says away, questions are refused), the
presence guard arms the run at its first `new`/`claim`/`begin` when no plan was approved, and a
`risk: high` card filed during that run merges on the run's approval once green — `merge` only, so
deleting data, schema and dependency changes, cards that predate the run, money and force-pushes still
wait. It rides in this card because presence-guard.sh is SURFACES-mapped and a separate card could
share no wave with this one (never-stall § 0, § 11). risk: high — the plan's yes covers it (`approve --plan`).

### Acceptance
- [ ] checkout-guard-denies: every existing line byte-identical; appended stdin-payload cases — run_in_background true → deny; timeout 600000 → deny; 200000 with agent_id → deny, without → allow-through; `sleep 9 &`, `nohup x`, `Start-Process x` → deny; `a && b`, `x 2>&1`, `x &> f`, `echo "a & b"` → no deny; `bash ops/polaris watch -- npm test` with timeout 600000 and `cd x && bash ops/polaris bg wait j --done` with run_in_background → exempt; a long.tsv prefix → deny with `learned long:`; the reason text exactly as § 6.1
- [ ] hook-dispatch: replay lines stay `identical`; appended cases — the deny verdict through the full dispatcher, and the every-tool beat (a Read payload whose cwd is in a worktree moves the beat file)
- [ ] hook-budget: existing lines identical; appended case proves the beat touch on the hot path with PATH emptied (no fork)
- [ ] no other guard battery changes (readonly-allow, model-guard-v2, ownership-primary, permission-hook); presence-guard changes only in its auto-mode-without-approval cases
- [ ] presence-installed: "a session, no plan approved" (auto) re-pins to `away` with the § 11.1 why line; every other case identical
- [ ] presence-guard: appended arming cases (§ 11.5) — `new` in auto mode writes `.approved` `<epoch> auto` + the armed file; `ls`, `default` mode and an existing approval write nothing
- [ ] away-yes: appended — a card filed after an auto-mode arming hands off with only a `merge` entry, the § 11.3 line and one away-yes event; one filed before, and a `needs: delete` card, do not merge
- [ ] plan-approval, plan-approval-gates, away-run, stop-away, heavy-slot byte-identical (re-pin an owned one only if § 11 moves it, with the reason)

## T-365 — "The roles teach signs of work - beat every 10 minutes and before any wait, long commands under watch, heartbeat lines in scripts, park on a hung job, the conductor arms the 10-minute pulse at the first lane, and auto mode never stops for a yes"
points 6 · risk normal · landed e6e3e141 (2026-11-30) · claimed 2026-11-30 → done 2026-12-01
files touched: kit/CLAUDE.md, kit/ops/PROTOCOL.md, kit/ops/roles/BUILDER.md, kit/ops/roles/CONDUCTOR.md, kit/ops/roles/INTEGRATOR.md, kit/ops/roles/SOLO.md, ops/tests/api-kit.expected

### Why
The code of this plan only helps if agents use it. This card teaches it, in the words agents read:

- A new `## SIGNS OF WORK` section in PROTOCOL (and its name in the router's section list): what counts
  as a sign of work, what the watchdog does at 5 and 10 flat minutes, and why `watch` exists.
- BUILDER, SOLO and INTEGRATOR: post `bash ops/polaris beat <ID> -m "<what>"` at least every 10 minutes
  of work and before any wait; run anything that may take over a minute with `watch` (or `bg run`), never
  with `&`, a background call or a long timeout; a script you write prints `POLARIS-BEAT: <what>` at
  least every 60 seconds (a bash and a python snippet to copy); on `bg wait` exit 4, park the card with
  the killed line and report `parked:`.
- CONDUCTOR: arm the 10-minute pulse (`pulse --brief`) when the FIRST lane spawns, on any run; relay its
  lines; apply the nudge → restart → set-aside ladder; delete the timer when the run finishes or parks.
  The two "default 30" mentions become 10.
- LONG COMMANDS facts corrected: a foreground command at its timeout is moved to the background, not
  killed; a background subagent IS told when its own background command ends.
- Card T (owner, added mid-planning): kit/CLAUDE.md's STOP AND ASK says auto mode alone counts as away;
  Invariant 9 adds "or — a card created during an armed run — the run's approval"; CONDUCTOR and SOLO say
  the same; the still-waits list (pre-existing data, money, force-push, a risk: high card that predates
  the run) stays.
Spec: `ops/contracts/never-stall.md` § 9 and § 11.4. W3 owner of api-kit.expected (the new heading's row).

### Acceptance
- [ ] PROTOCOL `## SIGNS OF WORK` exists and is reachable with `bash ops/polaris doc PROTOCOL "SIGNS OF WORK"`; the router lists it
- [ ] the four role files carry the § 9 rules; the bash and python heartbeat snippets print `POLARIS-BEAT:` at least every 60 s
- [ ] `role CONDUCTOR` pages each ≤ 28000 bytes (doc-server re-pinned only if the page count moves, with the reason)
- [ ] session-context: the router still fits its byte limit
- [ ] api-kit gains exactly the `kit/ops/PROTOCOL.md heading SIGNS OF WORK` row (and any role headings this card adds — prefer none)

## T-366 — Per-project installs pre-approve POLARIS verb by verb, like --setup (no blanket bash ops/polaris rule)
points 3 · risk high · landed f2250687 (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: kit/.claude/settings.json, kit/ops/install.sh, ops/tests/install-update.cmd, ops/tests/install-update.expected, ops/tests/perm-tools.cmd, ops/tests/perm-tools.expected

### Why
T-361 (card S) narrowed what the owner-run `--setup` writes, but the PROJECT settings a vendored install
merges (kit/.claude/settings.json → <repo>/.claude/settings.json) still carry `Bash(bash ops/polaris:*)`
and `Bash(ops/polaris:*)`, so in a per-project install `bash ops/polaris bg run -- <any command>` still rides
a blanket pre-approval. Replace those two lines with the same verb-by-verb set T-361 generates
(`_NARROW_VERBS` in kit/ops/bootstrap.py: every dispatched verb + find, show, hops, help, beat, `bg
wait|status|tail`; NOT bg, watch, approve, uninstall, `_*`, `__quiet`), in both spellings. A short comment
is impossible in JSON, so the card's Notes record that the list must match `_NARROW_VERBS` (setup-narrow's
last line already fails on a new verb). install.sh's merge identifies POLARIS entries by the
`ops/polaris` substring — check it still removes the old blanket lines from an existing repo on re-install
and say what happens to them (install-update pins this). Re-pin perm-tools / output-style-installed only
for the moved lines. risk: high — covered by `approve --plan never-stall` (plan § S names the hole).
- kit/.claude/settings.json's POLARIS rules must stay equal to bootstrap.py _NARROW_VERBS x (bash ops/polaris, ops/polaris), verb-major order like PERMS: 82 verbs, 164 rules; perm-tools pins 0 blanket + 82/82 and the bg run/watch/approve/uninstall probes, not the list itself (bootstrap's _NARROW_VERBS is not on this cut)
- install.sh's merge never removes the old blanket lines: permissions.allow is a pure additive union by exact string (the ops/... identity is for hook entries, ops/hooks/<script>), so an existing repo keeps Bash(bash ops/polaris:*) and Bash(ops/polaris:*) next to the 164 new rules on re-install and the hole stays open there; install-update does not pin this (its fixtures derive from the kit object). Closing it = prune exactly _NARROW_OLD in that merge, a follow-up on kit/ops/install.sh + install-update
- amend: verify[2] "bash kit/ops/polaris check --only perm-tools,output-style-installed,install-update,setup-narrow,presence-installed" → "bash kit/ops/polaris check --only perm-tools,output-style-installed,install-update,presence-installed" — conductor: setup-narrow exists only on the open wave (T-361) and this branch was cut from main; it runs on the joined tree at the wave seal
- grant: kit/ops/install.sh — re-install must remove the two old blanket allow strings (exact match, _NARROW_OLD) so existing per-project installs lose the hole too; pin it in install-update
- grant: ops/tests/install-update.cmd — re-install must remove the two old blanket allow strings (exact match, _NARROW_OLD) so existing per-project installs lose the hole too; pin it in install-update
- grant: ops/tests/install-update.expected — re-install must remove the two old blanket allow strings (exact match, _NARROW_OLD) so existing per-project installs lose the hole too; pin it in install-update

## T-367 — The bg-idle drill never leaves a hung process behind, even when interrupted
points 2 · risk normal · landed 0a1e87aa (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: ops/tests/bg-idle.cmd, ops/tests/bg-idle.expected

### Why
On 2026-11-30 three copies of the bg-idle golden started at 10:41 (by T-355's builder) were still alive 45
minutes later with parent pid 1 — orphaned, holding their fixture jobs. A drill that leaves hung processes
behind is exactly what never-stall exists to stop. Make bg-idle clean up after itself on every exit path: a
`trap … EXIT INT TERM HUP` that kills every job it started (whole tree, the kit's own `bg run --force` /
`_bgwatch_kill` semantics, never by name) and removes its fifos and temp dirs; give every blocking fixture
(`cat <fifo>`) a writer-side timeout so nothing can block past the drill. The second verify line proves no
bg-idle process survives a run. Expected output byte-identical unless a cleanup line is printed on purpose.
- amend: deps -T-355 — fix card for the open wave: it lands on the same wave (wave cut, it owns bg-idle.cmd which the wave changed)
- amend: verify[2] "'n=$(ps -ef | grep -c "[b]g-idle — the no-progress watchdog"); test "$n" -eq 0'" → "n=$(ps -ef | grep -c "[b]g-idle cleans up after itself"); test "$n" -eq 0" — conductor: count only processes carrying this version's header marker; the 16 orphans from 10:41 carry the old header and predate the fix
- assumed: section e budget 4s→10s (conductor 2026-11-30): the cap verdict needs ≥2 samples and a loaded Windows box took <2 in 4 s; real budgets are ≥300 s

## T-368 — The golden runner can never hang - every golden runs under a time limit, and a golden that leaves processes behind is red and cleaned up
points 5 · risk normal · landed eb6fbd1d (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: kit/ops/lib/check.sh, ops/tests/check-runner.cmd, ops/tests/check-runner.expected

### Why
2026-11-30: the 7.1.0 wave-1 seal hung for hours. Root cause, in the kit's own golden runner
(kit/ops/lib/check.sh `_check_parallel`): a golden that fails in the parallel pass is re-run alone as
`G_GOT="$( … bash -c "$(cat golden.cmd)" )"` — command substitution waits until EVERY process holding
that pipe closes it, and the bg-idle golden leaves blocked fifo writers behind (reparented to pid 1), so the
re-run never returns; there is no per-golden time limit anywhere, so `seal`, `qa` and `finish` stall with
it. This breaks never-stall's own rule in every release, on every project that runs goldens.
Make the runner unable to hang, for every path (parallel workers, the alone re-run, the serial path):
1. Output always goes to a FILE, never a pipe/command substitution (read the file after the golden exits).
2. Every golden runs in the background with a deadline: 3x its recorded time from `.polaris/check-times`
   (unknown = 120 s), floor 120 s, cap 900 s (`POLARIS_CHECK_LIMIT` seam overrides for tests). On the
   deadline its whole tree is killed with the kit's own `_bgwatch_kill` and the golden is RED with
   `⛔ <name> — timed out after <s>s (killed)`.
3. Leak check: each golden runs with a unique `POLARIS_GOLDEN_TAG=<name>-<epoch>-<n>` exported; after it
   exits, any process still carrying that tag (Git Bash: scan /proc/<pid>/environ with builtins; POSIX:
   `ps eww` / /proc) is killed with `_bgwatch_kill` and the golden is RED with `⛔ <name> — left <n>
   process(es) behind (killed)`. A golden that passes but leaks is red: leaks are bugs.
4. The "passed alone but not beside others" path keeps its meaning but uses the same safe runner.
New golden `check-runner`: fixture goldens under a temp ops/tests — one that blocks forever (`cat` on a
fifo with no writer) → red "timed out" within the test limit and nothing left running; one that leaks a
background `sleep 600` → red "left 1 process(es) behind" and the sleep is gone; one that passes cleanly →
green. Every existing golden's verdict unchanged. Private `_check_*` helpers only (api-kit unchanged).
- assumed: floor 300 s / cap 1800 s (conductor 2026-11-30): this machine's CLI start is ~15 s and hook-dispatch alone is 910 s; T-370 lowers it

## T-369 — polaris reap stops only what POLARIS started - jobs, goldens and lanes by their markers, never by name
points 3 · risk normal · landed 7c6049f0 (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: kit/ops/lib/bgwatch.sh, kit/ops/polaris, ops/tests/bg-budget.cmd, ops/tests/bg-budget.expected, ops/tests/reap.cmd, ops/tests/reap.expected

### Why
ops/contracts/never-stall.md § 12.3, WITHOUT the pre-approval part (the owner decides that separately; this
card changes no permission list). On 2026-11-30 ~26 of this run's own leaked processes sat for hours slowing
every check because nothing could tell they were POLARIS's. Add `bash ops/polaris reap [--dry-run]` that
stops ONLY what POLARIS started and marked: bg jobs (job dir pid/wpid with no rc), goldens (T-368's
POLARIS_GOLDEN_TAG), and this repo's dead lanes (`.polaris/wt/<ID>` processes whose card is not active).
Whole tree via `_bgwatch_kill`, never by name, one reason line each, appended to `.polaris/bg/reaped.tsv`;
`--dry-run` lists only. Golden `reap`: a marked leaked job and a marked golden leftover are stopped with
reasons; an unmarked decoy process is untouched; `--dry-run` stops nothing. If `reap` needs a top-level verb
in kit/ops/polaris (dispatch + help), return NEEDS PATH for kit/ops/polaris — another card may own it.
- grant: kit/ops/polaris — reap needs a top-level verb: dispatch, loader and help line (builder NEEDS PATH)

## T-370 — The full golden suite finishes in 15 minutes on the owner's machine - split the slowest goldens, pick the parallelism that is actually fastest
points 5 · risk normal · landed ff7dd242 (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: ops/tests/hook-dispatch.cmd

### Why
2026-11-30: the wave seal's full `check` ran 45+ min on this Windows box (16 cores) against a 12-14 min
expectation; nothing hung. `.polaris/check-times`: 133 goldens, 13,294 s of golden time; the longest,
hook-dispatch, is 910 s on its own — the critical path no parallelism can beat — then landed-seal 456,
no-self-grant 440, pr-one-link 437, prefs-cli 413, wave-check 406. Make the whole suite finish within 15 min
here: (1) hook-dispatch: run its battery replays in-process or split it into shards (hook-dispatch-1..N goldens,
each owning its own .cmd/.expected) so no golden exceeds ~5 min — every verdict byte-identical; (2) measure
`check --jobs N` for N in 4, 8, 12, 16 on this machine (best of 1 each, in the background, recorded in Notes)
and, if 16 is not fastest, return NEEDS PATH for kit/ops/lib/check.sh to make `_check_jobs` default to the
measured best on Windows (POLARIS_CHECK_JOBS still overrides); (3) list the next three slowest goldens with
one-line speed-up ideas in IDEAS.md. Report the before/after wall time of the full check.
- amend: deps -T-368 — lands on the open wave (wave cut); the suite speed-up is needed before the next seal
- ⛔ released by oscar@Dino: re-cut after the wave-1 seal: it must measure T-368's runner, which exists only on the open wave; nothing built
- amend: deps +T-371 — start after T-371 seals wave 1, so main carries T-368's runner
- hook-dispatch: the seven battery replays (~110 s of its 131 s) now run side by side, each on its own fixture copy, outputs buffered and printed in the fixed order; (b)-(e) run meanwhile — .expected unchanged, verdicts byte-identical; alone 131 s -> 52 s (check --only hook-dispatch,check-runner green). Sharding was not possible: new .cmd/.expected files are outside files_owned
- nested check: no golden or lib module runs a nested 'polaris check' (landed-seal, pr-one-link, landed-content, land-race, away-yes, wave-check set test: true or a stub t/whole.sh) — no POLARIS_CHECK_JOBS/nproc oversubscription; their 3-4x slowdown under load is CLI process starts (each call sources ~17,000 lines of 26 modules, ~0.9 s idle) multiplied by their many nested polaris calls
- idea: CLI startup — load modules lazily per verb (a dispatch table of verb -> module) or ship a single pre-concatenated lib; ~0.9 s idle per call x thousands of calls per suite is most of the slow goldens' time on Windows
- idea: landed-seal / pr-one-link / wave-check — share one prepared fixture repo per golden (cp -R a template instead of rebuilding via init + many CLI calls per case)
- idea: away-yes / landed-content — run independent cases side by side inside the golden (the hook-dispatch pattern: own fixture copy, buffered output, fixed order)

## T-371 — awake-hook's live path never starts a real daemon in the drill, whatever the machine load
points 2 · risk normal · landed d12b6c89 (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: ops/tests/awake-hook.cmd

### Why
2026-11-30: the 7.1.0 wave-1 seal went red only on awake-hook (`-daemon/pid: absent` / `+daemon/pid:
present`), and check flagged it all day as "passed alone but not beside others". The live-path loop
(awake-hook.cmd ~:80-89) writes a fresh `daemon/beat` and expects `busy` to fork nothing, but under load the
freshness test can still read the daemon as dead and `ah_spawn` starts one — making the golden timing-
dependent and possibly leaving a daemon running. Make it deterministic: the drill must never start a real
daemon (a future-dated beat, a live fake pid file pointing at the drill's own shell, or an existing seam in
awake-hook.sh — read `ah_spawn` first; if a seam is needed in kit/ops/hooks/awake-hook.sh, return NEEDS PATH),
and kill anything the drill did start on exit (trap, the kit's `_bgwatch_kill`, never by name). Every
expected line byte-identical; prove it green 3 times in a row in the background.
- amend: deps -T-355 — fix card for the open wave's red check; it lands on the same wave (wave cut: it owns awake-hook.* which the wave changed)
- awake-hook drill: daemon/beat touched to 2030 (ah_spawn's now-beat<TICK*3 test can't go stale under load); EXIT trap stops any daemon via its own stop seam, never a kill by name or by daemon/pid (holds the hook's $$). check --only awake-hook,bg-idle green, then awake-hook green 3x in a row (bg t371-x3). No kit seam needed; .expected unchanged.

## T-372 — Stopping a process tree never hits an unrelated program after Windows reuses a process number
points 3 · risk normal · landed 4e9d1492 (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: kit/ops/lib/bgwatch.sh, ops/tests/bg-budget.cmd, ops/tests/bg-budget.expected, ops/tests/pid-reuse.cmd, ops/tests/pid-reuse.expected

### Why
2026-11-30 (T-368's builder): `_bgwatch_kill` on Git Bash maps a pid to its Windows pid and runs `taskkill
//PID <w> //T //F`; Windows reuses process numbers quickly, so a stale pid (a job, a golden, a timer that
already exited) could name an UNRELATED program's tree. Before any kill, prove identity: record the process's
start time (Git Bash: /proc/<pid>/stat field 22, or the Windows creation time via the existing PowerShell deep
check) when the job/golden starts, and kill only if it still matches; on mismatch, skip and log `not ours any
more`. Same rule on POSIX (`ps -o lstart=`). Golden `pid-reuse`: a recorded pid whose process exited and whose
number is now held by a decoy with a different start time is NOT killed; a live match is.
- bgwatch.sh ~385 lines — 7.2: split reaper into kit/ops/lib/reaper.sh (bgwatch_reap, _bgwatch_same, _bgwatch_reaper) + loader + api-kit row

## T-373 — bg-budget never trips the leak check - its jobs' watchdogs are gone before the drill ends, on any machine
points 2 · risk normal · landed ee4de0d2 (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: ops/tests/bg-budget.cmd

### Why
2026-11-30 19:08: the 7.1.0 wave-1 seal went red only on `⛔ bg-budget — left 1 process(es) behind (killed)`
(T-368's leak check, cards: T-355). Run alone outside the runner and scanned 5 s after it ended, bg-budget is
green (65 s) and leaves NOTHING — so the survivor is a process that is still exiting when T-368's leak scan
runs, which gives found processes only 1 s (5 x 0.2 s) to go on their own. Likeliest: a `bg run` job's
watchdog (7.1 bgwatch/progress loop) that notices its job ended only on its next tick, or the section-d job
whose watchdog the drill kills. Find which process it is (run the golden under the runner with
POLARIS_GOLDEN_TAG and list survivors right after), then fix it deterministically:
(1) preferred — the drill waits, bounded (≤ 30 s), for every job's watchdog/process tree it started
(`$BG/*/wpid`, `$BG/*/pid`) to be gone before it ends, stopping leftovers through the kit's own
`_bgwatch_kill` — never by name, never a bare pid without the marker check; every expected line
byte-identical; (2) only if (1) cannot cover it — raise the runner's "a breath from exiting" grace in
kit/ops/lib/check.sh from 1 s to a few seconds (a real leak still red; check-runner golden still green).
If the real cause is a watchdog that never exits after its job ends, return NEEDS PATH for
kit/ops/lib/bgwatch.sh. Prove bg-budget green 3 times in a row through the runner, in the background.
- amend: deps -T-355 — fix card for the open wave: it lands on the same wave (wave cut, it owns bg-budget.cmd which the wave changed)
- amend: deps -T-368 — fix card for the open wave: it lands on the same wave (wave cut, it owns check.sh which the wave changed)
- cause: section d killed the rp watchdog with a bare kill, orphaning its poll's sleep 5 (ppid 1, tagged) and finished jobs' watchdogs (orphans) exit only on their next 5 s poll — either can outlive the runner's 1 s grace on a loaded machine. Fix: drill stops the watchdog whole via _bgwatch_kill (fixture-env marker) and, on EXIT, waits <=30 s for every wpid/pid tree it started; check.sh unchanged
- also: section d backdates start 91 s (was 100) — a reap slower than 5 s after the backdate read the live watchdog as overdue (seen once: 'reap with a live watchdog: 1'); now 14 s slack, output identical. Proof: bg-budget green 4x through the runner + check-runner green

## T-375 — Parallel by default - a card starts as soon as what it needs has landed, and independent cards build side by side
points 8 · risk normal · landed c3f1fbac (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: kit/ops/KEYS.tsv, kit/ops/PROTOCOL.md, kit/ops/lib/admin.sh, kit/ops/lib/core.sh, kit/ops/lib/drift.sh, kit/ops/lib/handover.sh, kit/ops/lib/route.sh, ops/tests/api-kit.expected, ops/tests/cfg-layers.expected, ops/tests/heal-design.expected, ops/tests/heal-model-line.cmd, ops/tests/heal-model-line.expected, ops/tests/parallel-gate.cmd, ops/tests/parallel-gate.expected, ops/tests/request-scope.cmd, ops/tests/request-scope.expected, ops/tests/triage-lane.cmd, ops/tests/triage-pace.cmd, ops/tests/triage-pace.expected

### Why
ops/contracts/never-stall.md § 13.1. On 2026-11-30 the 7.1.0 run built 8 cards in 12 hours: no card
could start while the cards it needed were landed but not yet sealed (handover.sh promote's ready gate,
~:165-182), so building stopped through every 60-90 min seal; and the kit's text told agents one context
beats three ("twenty-five subagents in a day is a failure", PROTOCOL.md § TOKEN DISCIPLINE; the heal block,
admin.sh ~:1446-1458), while `polaris speed` measures 5 parallel lanes as the most cards per hour here.
Change three things, one commit per step:
(1) the ready gate counts a dependency that is in review/ AND whose `[<ID>]` commit is on the open
integrate/<date> wave as satisfied, and `_wave_cut` (core.sh ~:745) cuts such a card from the wave tip;
(2) a new key `pace: fast|thrifty` (default fast, machine preference + CONVENTIONS, listed in core.sh's key
list ~:33 and KEYS.tsv): under fast, `triage` (route.sh ~:108-135) answers `full` for 2+ claimable tasks with
pairwise disjoint files_owned and no depends_on between them, with the note from § 13.1; thrifty = today;
(3) PROTOCOL.md's mission and the heal block name two costs, the owner's time and tokens; drop the
"twenty-five subagents" sentence; heal swaps the old "Prefer ONE context over three" bullet only when it is
byte-identical to what an older heal wrote.
Out of scope: kit/ops/roles/CONDUCTOR.md (T-365 rewrites role text after this lands; one line in Notes on
what it must say). If a step needs another file (e.g. workspace.sh for the cut), return NEEDS PATH with one
line why, in your first minutes. Existing goldens other than the ones owned stay byte-identical.
- grant: kit/ops/lib/drift.sh — § 13.1 ready gate: drift's READY GATE check must accept a dependency landed on the open wave (builder NEEDS PATH)
- grant: ops/tests/cfg-layers.expected — § 13.1 pace key / heal text move this golden (builder NEEDS PATH)
- grant: ops/tests/request-scope.cmd — § 13.1 pace key / heal text move this golden (builder NEEDS PATH)
- grant: ops/tests/request-scope.expected — § 13.1 pace key / heal text move this golden (builder NEEDS PATH)
- grant: ops/tests/heal-design.expected — § 13.1 pace key / heal text move this golden (builder NEEDS PATH)
- grant: ops/tests/heal-model-line.cmd — § 13.1 pace key / heal text move this golden (builder NEEDS PATH)
- grant: ops/tests/heal-model-line.expected — § 13.1 pace key / heal text move this golden (builder NEEDS PATH)
- for T-365: CONDUCTOR.md should say triage 'full' under pace: fast means one builder per independent ready card at once, and a card may start once its dependencies landed on the open wave (no wait for the seal)

## T-376 — A seal is visible, bounded and its own job - a handoff returns right after landing and no seal hides or hangs
points 5 · risk normal · landed fb04ce3b (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: kit/ops/lib/builder.sh, kit/ops/lib/integrate.sh, ops/tests/away-yes.cmd, ops/tests/land-race.cmd, ops/tests/pr-one-link.cmd, ops/tests/seal-bounded.cmd, ops/tests/seal-bounded.expected, ops/tests/self-land-finish.cmd, ops/tests/self-land-finish.expected, ops/tests/wave-check.expected

### Why
ops/contracts/never-stall.md § 13.2. On 2026-11-30 three handoffs (ship-T-355, ship-T-367, ship-T-371b)
sat silent for 74, 74 and 180 min: under `landing: self` a handoff seals inside itself (builder.sh
~:465-526, "seal on demand" ~:510-521), and `_seal_wave_check` runs each command as
`( cd "$PRIMARY" && bash -c "$c" ) >"$out"` (integrate.sh ~:1338) — output hidden in a temp file, no time
limit, the lease re-stamped only after the command ends. Make it: (1) visible — each wave-check command's
output streams into the seal's output under a `   wave check: <cmd>` header; (2) bounded — a deadline of
3x measured (last-suite-seconds for the whole test:, else 1800 s), floor 300, cap 3600,
POLARIS_SEAL_LIMIT overrides; past it the tree is stopped with `_bgwatch_kill` (bgwatch.sh, already
sourced), red `timed out after <s>s`; the lease re-stamped at least every 60 s meanwhile — reuse the
pattern of check.sh's `_check_run`/`_check_timer` (output to a FILE, wait on a timer, never on a pipe a
leaked process can hold); (3) separate — a handoff never seals inline: when a seal is due it starts
`bg run seal-<date> -- polaris seal`, prints the collect line and returns 0 right after the land;
(4) the whole test: at a seal only when last-suite-seconds < 600, else the § 13.2 note.
New golden seal-bounded: a hanging wave-check command (fixture `test:` that sleeps) is stopped at a 2 s
POLARIS_SEAL_LIMIT with its partial output in the log; a self-landing handoff that makes a seal due returns
right after "landed" with a seal-<date> job started. Add NO new top-level function names visible to the
lib-census / api-kit goldens (another card owns them); if unavoidable, return NEEDS PATH.
- grant: ops/tests/away-yes.cmd — § 13.2 separate seal moves seal+done out of handoff; this golden pins the inline seal output (builder NEEDS PATH)
- grant: ops/tests/away-yes.expected — § 13.2 separate seal moves seal+done out of handoff; this golden pins the inline seal output (builder NEEDS PATH)
- grant: ops/tests/land-race.cmd — § 13.2 separate seal moves seal+done out of handoff; this golden pins the inline seal output (builder NEEDS PATH)
- grant: ops/tests/land-race.expected — § 13.2 separate seal moves seal+done out of handoff; this golden pins the inline seal output (builder NEEDS PATH)
- grant: ops/tests/wrap-own-folder.cmd — § 13.2 separate seal moves seal+done out of handoff; this golden pins the inline seal output (builder NEEDS PATH)
- grant: ops/tests/wrap-own-folder.expected — § 13.2 separate seal moves seal+done out of handoff; this golden pins the inline seal output (builder NEEDS PATH)
- grant: ops/tests/pr-one-link.cmd — § 13.2 separate seal moves seal+done out of handoff; this golden pins the inline seal output (builder NEEDS PATH)
- grant: ops/tests/pr-one-link.expected — § 13.2 separate seal moves seal+done out of handoff; this golden pins the inline seal output (builder NEEDS PATH)
- assumed: no last-suite-seconds on record = the whole test: still runs at a seal (bounded at 1800 s); wrap collects the seal job in the open (FUNCNAME cmd_wrap) so its next/finish read the sealed board (default-safe)
- seal job sets POLARIS_SEAL_TAIL=1 so its seal defers brain/verdict refresh to the tail's last done, as the in-lease seal did (self-land-finish pins one layout verdict run)

## T-377 — perm-tools and install-update print their middle dots as UTF-8 whatever Python's default encoding
points 1 · risk normal · landed f60884b7 (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: ops/tests/install-update.cmd, ops/tests/perm-tools.cmd

### Why
2026-11-30: T-366's post-merge run-verify went red on perm-tools (:51) and install-update (:230) only
because each golden's inline Python prints "·" and this Windows PC's Python writes cp1252 when stdout is a
pipe (`python -c "import sys; print(sys.stdout.encoding)" | cat` → cp1252), so the expected `·` arrives as
byte 0xB7. Make both Python calls write UTF-8 regardless of machine defaults (PYTHONIOENCODING=utf-8 on
those invocations, or sys.stdout.reconfigure(encoding="utf-8") in the snippet). Expected files stay
byte-identical.
- amend: deps -T-366 — fix card for T-366's post-merge verify: it must land before T-366 can be done

## T-378 — The golden runner waits up to 10 s for a finished golden's last processes to exit before calling them a leak
points 2 · risk normal · landed 8cc4c1c4 (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: kit/ops/lib/check.sh, ops/tests/check-runner.cmd, ops/tests/check-runner.expected

### Why
2026-11-30 post-merge run-verify of T-355 went red ONLY on `bg-idle — left 1 process(es) behind` and
`bg-lifecycle — left 2 process(es) behind`; T-373 fixed the same symptom in bg-budget alone. Cause (T-373's
finding): a `bg run` job's watchdog notices its job ended only on its next 5 s tick, so for up to ~5 s after
a golden ends it is still alive carrying the golden's POLARIS_GOLDEN_TAG — and check.sh `_check_run` gives
found processes only 1 s (5 x 0.2 s, "a process a breath from exiting is not a leak") before killing them
and marking the golden red. On a loaded Windows PC any golden that runs `bg run` can trip it.
Fix it once, in the runner: when the leak scan finds processes, wait up to 10 s (polling, builtins only; no
cost when nothing is found) for them to exit on their own; only what is still alive after that is a leak
(killed via `_bgwatch_kill`, red as today). Extend the check-runner golden: a golden that leaves a process
which exits after ~3 s is GREEN; one that leaves a process alive for 60 s is still red "left 1 process(es)
behind". Prove bg-idle, bg-lifecycle and bg-budget green 3 times in a row through the runner, in one
background job, and record it with `note`.
- proof: bg-idle, bg-lifecycle, bg-budget green 3x in a row through the runner (POLARIS_CHECK_JOBS=3, job proof2-T-378); check-runner green with d-slow (sleep 3 left behind → green). An earlier job's round 1 had bg-idle red on one extra 'no sign of work' warn line (watchdog timing under load, not a leak) — no 'left N process(es)' in any round

## T-379 — bg-idle's warn-and-kill drill reads the same on a loaded machine - no extra "no sign of work" line
points 2 · risk normal · landed 7f914faa (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: ops/tests/bg-idle.cmd, ops/tests/bg-idle.expected

### Why
2026-11-30: bg-idle went red twice under load with ONE extra line —
`bg: no sign of work for 1s (flat: log cpu kids files beat) — killed at 2s unless it moves` — first in
T-371's handoff, then in T-378's proof run (round 1; rounds 2-3 green). The drill uses 1 s / 2 s warn/kill
thresholds, so on a slow Windows PC the watchdog sometimes gets one more tick in and prints the warning one
extra time. Make the drill deterministic without changing what it proves (warn, kill, retry, set aside; a
busy job never killed): e.g. collapse repeated identical warning lines before printing, assert "warned at
least once" rather than an exact count, or drive the watchdog with the progress module's existing clock /
idle seams if it has them (read progress.sh/bgwatch.sh first; if a seam is needed there, return NEEDS PATH).
Prove bg-idle green 5 times in a row through the runner with POLARIS_CHECK_JOBS=6 (load), in one background
job, and record it with `note`.
- bg-idle § a prints each distinct watchdog line once (awk first-seen): the warn count varies with load (a deep check seeing native CPU opens a new idle stretch; hung lines quote the log tail); retry stays pinned by attempt: 2 and '2 attempts'
- second flake found: plain kill of a watchdog (f, h) orphaned its poll 'sleep 5', which the T-378 leak check counted under load; lose_watchdog now kills the watchdog's own children too (job tree untouched)
- proof: POLARIS_CHECK_JOBS=6 check --only bg-idle, 5 rounds in one bg job (bgidle5c-T379): 5/5 green, 4m

## T-381 — On Windows the golden runner runs 4 goldens at a time by default, not 12 - measured fastest
points 1 · risk normal · landed ab587a35 (2026-11-30) · claimed 2026-11-30 → done 2026-11-30
files touched: kit/ops/lib/check.sh, ops/tests/check-parallel.cmd, ops/tests/check-parallel.expected

### Why
2026-11-30, measured on this 16-core Windows PC (Git Bash): `_check_jobs` (check.sh ~:603-616) defaults to the
core count capped at 12. One golden (bg-budget) took 65 s alone, ~206 s at 6 at once and ~633 s at 12; a
30-golden sample took 712 s at --jobs 4 vs 769 s at 6 (T-370 notes); a full suite at 12 jobs hit the
per-golden limit on 70 of 133 goldens. On msys/cygwin (`$OSTYPE` msys*|cygwin*) default to 4; elsewhere keep
today's rule; `--jobs` and POLARIS_CHECK_JOBS still win. Pin it in check-parallel (fake OSTYPE both ways) without
moving any other line.

## T-382 — PLANNER's long-command line says watch or bg run, like every other role
points 1 · risk normal · landed cf95d536 (2026-11-30) · claimed 2026-11-30 → done 2026-12-01
files touched: kit/ops/roles/PLANNER.md

### Why
T-365 rewrote every role's long-command line to the never-stall rule, but kit/ops/roles/PLANNER.md:39 still
says "foreground with an explicit timeout ≥ the measured time; past the 600s cap → bg run". Replace that line
with the same wording T-365 put in CONDUCTOR.md's kickoff lines ("Anything that may take over a minute runs
as `bash ops/polaris watch -- <cmd>` (or `bg run` + chunked `bg wait --max 120`), never `&`, a background
call or a long timeout (`bash ops/polaris doc PROTOCOL "SIGNS OF WORK"`)…"), keeping the rest of the line.
No other change.
- amend: verify[1] ""! grep -q 'foreground with an explicit timeout' kit/ops/roles/PLANNER.md"" → "sh -c test "$(grep -c "foreground with an explicit timeout" kit/ops/roles/PLANNER.md)" -eq 0" — conductor: the runner does not take a leading '!'; count the old line instead
- amend: verify[1] "sh -c test "$(grep -c "foreground with an explicit timeout" kit/ops/roles/PLANNER.md)" -eq 0" → "grep -q Anything that may take over a minute kit/ops/roles/PLANNER.md" — conductor: positive check for the new wording; the old quoting did not survive
- amend: verify[1] "grep -q Anything that may take over a minute kit/ops/roles/PLANNER.md" → "grep -q SIGNS kit/ops/roles/PLANNER.md" — conductor: one-word pattern (amend drops quotes): SIGNS appears only in the new wording

## T-383 — reap is a decided verb - excluded from --setup's pre-approved list until the owner chooses otherwise
points 1 · risk normal · landed 0a3a3a96 (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/bootstrap.py, ops/tests/setup-narrow.cmd

### Why
2026-12-01, T-363's joined-tree drill: setup-narrow went red — `dispatched, neither pre-approved nor excluded:
reap` — because T-369 added the `reap` verb without deciding it. never-stall § 12.3 proposed pre-approving it,
but the owner kept that decision for themselves (2026-11-30: the reap card changes no permission list), so
`reap` is EXCLUDED: add it to the golden's named exclusions (`case "$v" in bg|watch|approve|uninstall`, ~:90),
and add `reap` to the comment beside `_NARROW_VERBS` in kit/ops/bootstrap.py that names the verbs left out on
purpose (if there is such a comment; never add it to `_NARROW_VERBS`). setup-narrow.expected stays
byte-identical.

## T-384 — "Release 7.1.0, never stall - version 7.1.0, its changelog with measured claims only, and every golden of the plan run once on the joined tree"
points 2 · risk normal · landed 853b3719 (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: CHANGELOG.md, kit/ops/VERSION

### Why
Ship the plan as kit 7.1.0. `kit/ops/VERSION` goes to `version: 7.1.0` (a MINOR — every 7.x project
takes it automatically) and `CHANGELOG.md` gets a `## 7.1.0 — <date>` entry: what the owner will notice
(nothing hangs unnoticed, signs of work, a progress line every 10 minutes, auto_major, the narrower
setup rule and the one step it needs: re-run `--setup`), each claim with a number only if it was
measured in this run. The last line of this card is the joined-tree drill (Learned 2026-11-17): every
golden of the plan plus the census set, once, on the tree with every card landed.

Tag, push, `--dogfood`, the cli-help re-pin, CI on three systems and the machine cache stay the
conductor's release ritual — not this card's.

### Acceptance
- [ ] kit/ops/VERSION `version: 7.1.0`
- [ ] CHANGELOG `## 7.1.0 — <date>` first; measured claims only; names the owner's one step (re-run `python polaris-v5.zip --setup`) and how to switch auto_major on
- [ ] the joined-tree golden run green (verify line 3)

## T-385 — Release steps the plan's one yes covers - record them, approve them with the plan, run them in order
points 5 · risk normal · landed c09f3fbe (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/bootstrap.py, kit/ops/lib/builder.sh, kit/ops/lib/steps.sh, kit/ops/polaris, ops/tests/api-kit.expected, ops/tests/plan-approval.cmd, ops/tests/plan-approval.expected, ops/tests/setup-narrow.cmd, ops/tests/step-run.cmd, ops/tests/step-run.expected

### Why
ops/contracts/never-stall.md § 14.1. On 2026-11-30 a Sonoba run waited all night for a production step, a
TestFlight upload and a content sign-off because the plan's one yes (`approve --plan`) only covers board
cards and release steps were never cards. Add a `step` verb (new module kit/ops/lib/steps.sh: `step add
<slug> --kind prod|publish|content -m "<what>" [-- <cmd>]`, `step list [<slug>]`, `step run <slug>`) over the
board file `ops/board/steps/<slug>.tsv`, with board mutations through the kit's existing board-commit helpers
(read how `note`/`new` commit to refs/heads/polaris/board). Extend `cmd_approve_plan` (builder.sh ~:938) to
mark every recorded step row `approved` in the same board commit and print `+ <k> release step(s)`. `step
run` runs approved rows in order under the bg watchdog (job `step-<slug>-<n>`), records done/failed, stops at
the first failure; a `content` row with no command is done at once; auto-mode arming alone approves nothing.
Decide the new verb in --setup: `step` is EXCLUDED from pre-approval (it runs commands of the plan's
choosing, like `bg`/`watch`) — add it to the comment above `_NARROW_VERBS` in bootstrap.py and to the
setup-narrow golden's exclusion list; never to `_NARROW_VERBS`. New golden step-run per § 14.1; plan-approval
gains appended cases only. Another card (R2) wires `finish`/`_fin_gated`/`preflight` to the step file by its
documented format — do not edit qa.sh or pulse.sh.

## T-386 — A waiting question is recorded, finish and pulse see it, the owner is told once and the check-in stops
points 5 · risk normal · landed bbfd328d (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/lib/core.sh, kit/ops/lib/pulse.sh, kit/ops/lib/qa.sh, ops/tests/pulse-parked.cmd, ops/tests/pulse-parked.expected, ops/tests/pulse-run.cmd, ops/tests/pulse-run.expected

### Why
ops/contracts/never-stall.md § 14.1 (finish/gate/preflight wiring) and § 14.2. On 2026-11-30 a Sonoba run
parked three questions in a private notes file finish never read, then re-asked them at every check-in all
night. (1) `defer --ask -m "<question>"` (cmd_defer, pulse.sh ~:282) records a question with no command.
(2) `_fin_gated` (qa.sh ~:416) lists deferred questions and every `recorded`/`failed` row of
`ops/board/steps/<bound slug>.tsv` (format in § 14.1; read the file directly, no dependency on steps.sh).
(3) `finish`, after its suite is green and base is pushed, runs `"$SELF" step run <slug>` when that verb
exists and the step file has approved rows (`finish --no-steps` skips). (4) `pulse` says `parked` once
everything left is owner-gated, with the CronDelete note from § 14.2. (5) `notify_fire` (core.sh ~:406)
fires a given (event, id, note) once per run (`.polaris/run/notified/<hash>`), and notify-gate question uses
it. (6) `preflight` flags recorded-but-unapproved steps, warns when `notify:` is unset on an away run, and
reads the plan from plans/<slug>.md or $HOME/.claude/plans/*.md. Add NO new top-level function names the
lib-census/api-kit goldens list (R1 owns those goldens) — extend existing functions or use local helpers;
if impossible, return NEEDS PATH. Existing goldens other than the owned ones stay byte-identical.
- finish --no-steps works only as finish's first argument: the dispatch in kit/ops/polaris (T-385's file) passes ${1:-} alone; notify_fire de-dupes gate-severity notices only (run = armed epoch, else session id), info events fire as before

## T-387 — Agents settle release steps before the run, record them for the plan's one yes, and on a wait tell the owner once
points 3 · risk normal · landed 348c98db (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/.claude/output-styles/polaris.md, kit/ops/PROTOCOL.md, kit/ops/roles/BUILDER.md, kit/ops/roles/CONDUCTOR.md, kit/ops/roles/PLANNER.md, kit/ops/roles/SOLO.md, kit/ops/templates/TASK.md

### Why
ops/contracts/never-stall.md § 14.3. On 2026-11-30 a Sonoba run waited all night for a production step, a
store upload and a content sign-off, and re-asked at every check-in: PLANNER.md:20 sends owner-only steps to
"the close", PLANNER.md:66-76 ("Needs you before I start", called exhaustive) has no entry for them, and the
away text gives only "(a paid service, deleting data)" as examples of no safe default. Change the text:
(1) PLANNER "Needs you before I start" gains production changes (migrations, deploys, flags), store upload
and release tag, user-facing content sign-off, and sending messages — each resolved by recording it with
`step add <slug> --kind prod|publish|content` so `approve --plan` covers it; release steps the agent can run
itself are recorded steps, not "the close". (2) Every plan shown to the owner carries a `## Release steps
this run will take` section (each step, kind, command) — the anchor the verify greps is the slug word
`release-steps` in a heading or example. (3) CONDUCTOR/BUILDER/SOLO/PROTOCOL/the output style: on a wait,
record it (`step`, `defer --ask`), notify once, delete the check-in; never a private notes file; never
re-ask; `finish` runs approved steps after the suite and push. (4) TASK.md's `needs:` comment points release
steps at `step add`. kit/CLAUDE.md is at 7,991 of 8,000 bytes — do not touch it. Role pages stay within
the doc-server page budget; re-pin doc goldens only where these lines move them.

## T-388 — finish takes all its options - the dispatch passes every argument, so finish --no-steps works in any position
points 1 · risk normal · landed ad8e5b36 (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/polaris

### Why
T-386 added `finish --no-steps` (§ 14.1) but the `finish)` arm in kit/ops/polaris passes only `"${1:-}"`
to cmd_finish, so a second option is dropped. Pass every argument after the verb (`"$@"` once the verb is
shifted), exactly as the other verbs do. Every existing finish golden stays byte-identical.

## T-389 — The 7.1.0 changelog names one yes covering release steps and a wait told once
points 1 · risk normal · landed e6a4b668 (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: CHANGELOG.md

### Why
7.1.0 is not tagged yet and gains never-stall § 14 (T-385, T-386, T-387, T-388). Add to the existing
`## 7.1.0 — 2026-12-01` entry, in its style, one block: release steps the plan's one yes covers (`step add
<slug> --kind prod|publish|content`, `approve --plan` approves them, `finish` runs them in order after the
suite and push, `--no-steps` skips; auto mode alone approves none); a waiting question is recorded (`defer
--ask`), the owner is told once, the pulse says `parked` and the check-in deletes itself; the owner's one
new habit: approve a plan whose "Release steps this run will take" section lists the steps. State plainly
what still needs the owner in person (sign-in or one-time code, spending money, deleting data that predates
the run, a force-push) and that Claude Code's own safety check can still refuse a production command.
No numbers that were not measured.

## T-390 — The self-test and brain-once wait for the seal job before they check that a self-landed card is done
points 2 · risk normal · landed 1bba5c6e (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/lib/selftest/board.sh, kit/ops/lib/selftest/history.sh, ops/tests/brain-once.cmd

### Why
2026-12-01, the 7.1.0 whole-suite run: T-376 (§ 13.2) made a self-landing `handoff` return right after the
land and run the seal + done fan-out as its own `seal-<date>` job. T-376 moved four goldens to `bg wait
seal-*` first, but missed two places that still check done/ the moment handoff returns:
(1) ops/tests/brain-once.cmd — `-done: yes / -refreshes: 1` became `done: no / refreshes: 0`;
(2) kit/ops/lib/selftest/board.sh:396 — `HANDOVER SELFLAND FAIL` (red in CI on ubuntu and macos, run
46698761887). Make both collect the seal job first (`"$SELF" bg wait seal-<date> --done` or however
self-land-finish.cmd does it — copy that), then keep every assertion. Search the rest of
kit/ops/lib/selftest/*.sh for the same pattern (a check of done/ or a done event right after a self-landing
handoff) and fix each the same way. brain-once.expected stays byte-identical.

## T-391 — Caching a kit updates the machine store without the owner, and "needs you" prints only when --setup would change something
points 5 · risk normal · landed 849d3e8b (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/bootstrap.py, ops/tests/no-self-grant.cmd, ops/tests/no-self-grant.expected

### Why
ops/contracts/never-stall.md § 15.1 and § 15.2. After 7.1.0 shipped, the conductor had to hand the owner
`--setup` just to put the new kit in this machine's store, because `_setup_store` (bootstrap.py ~:673) is
reachable only from `_setup` (~:837), which refuses agents as a whole for its permission/hook writes. And
every agent-run install prints `⛔ needs you: … --setup` even when --setup would change nothing.
(1) U1: `arm_machine` (~:505) also stores the zip when `$POLARIS_HOME/kit/current` exists, with the
quiet-project/`next` rule and the auto_major rule from § 15.1 (read store.sh `_store_switch` and mirror its
decision in python, or shell out to the stored kit's `update` path if that is simpler and as safe); it never
writes settings.json. (2) U2: under CLAUDECODE / --no-permissions compute, read-only, what --setup would
change (merge_permissions ~:235 and _setup_hooks ~:736 against the current settings.json) and print the
§ 15.2 line only when non-empty; `⛔` only when the dispatcher hook is missing. Owner-run --setup output is
unchanged. If another golden moves, return NEEDS PATH naming every file, early.
- staging a MAJOR as kit/next (§ 15.1) meets store.sh: `update --auto` flips any staged next once projects are quiet, auto_major or not — the major gate then rests on that path; flagged for the planner

## T-392 — Agents run it themselves - a command reaches the owner only after a quoted refusal
points 2 · risk normal · landed bc749433 (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/.claude/output-styles/polaris.md, kit/ops/PROTOCOL.md, kit/ops/roles/BUILDER.md, kit/ops/roles/CONDUCTOR.md, kit/ops/roles/SOLO.md

### Why
ops/contracts/never-stall.md § 15.3. Owner, 2026-12-01: "I want agents to be able to run commands; the
fact that you are sending me commands to run means there is downtime. You are responsible the moment I
approve a plan." After 7.1.0 the conductor handed over `prefs --set auto_major=on`, which an agent may run
(prefs.sh refuses agents only the four dial keys). Write the rule into PROTOCOL (one short subsection the
roles point at), CONDUCTOR's close, SOLO, BUILDER and the output style: "Run it yourself. A command goes to
the owner only after the kit or Claude Code refused it for you, and you quote that refusal." The close's
"yours" list holds only quoted refusals and steps that need a person by nature (another machine, a sign-in
or one-time code, the autonomy dial). Keep pages within the doc-server budget; kit/CLAUDE.md is at its
8,000-byte limit — do not touch it.

## T-393 — Release 7.1.1 - version, changelog, and finish no longer counts its own job as unfinished
points 2 · risk normal · landed 5b07e654 (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: CHANGELOG.md, kit/ops/VERSION, kit/ops/lib/qa.sh, ops/tests/finish-blocked.cmd, ops/tests/finish-blocked.expected

### Why
(1) never-stall § 15.4: on 2026-12-01 `bg run finish-710 -- polaris finish` refused itself — `finish`'s
pending-jobs walk (qa.sh ~:705-726) found its own job dir (no rc yet) and said "still running — collect
it". Skip the job whose recorded pid is an ancestor of the running finish (walk $PPID up, builtins/ps only)
or that bg run names in an env var if one exists; pin it in finish-blocked (appended case). (2) kit/ops/VERSION
→ `version: 7.1.1` (PATCH; every 7.x project takes it). (3) CHANGELOG `## 7.1.1 — 2026-12-01`: caching a
kit updates the machine store with no owner step; "needs you" only when --setup would change rules or
hooks; the run-it-yourself rule; finish can run as a background job. Measured claims only.

## T-394 — A cached MAJOR kit is stored but never staged as next unless auto_major is on - no major applies itself by surprise
points 1 · risk normal · landed 7a70380f (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/bootstrap.py, ops/tests/no-self-grant.cmd, ops/tests/no-self-grant.expected

### Why
T-391 (§ 15.1) stages a cached MAJOR as `kit/next` when auto_major is off. But store.sh's `update --auto`
flips ANY staged `next` once projects are quiet (store.sh ~:219-227: am only changes the line), so a staged
major would apply itself on the next auto update — the opposite of auto_major: off. Fix in bootstrap.py:
when the cached kit is a MAJOR and auto_major is not `on`, store it (kit/<ver> with .stored) but do NOT write
`next`; print today's major line (`update --major` picks it up). auto_major on is unchanged. Pin in
no-self-grant: the MAJOR + auto_major off case shows no `next` file afterwards. Other lines unchanged.
- no-self-grant's 'polaris awake install: 1 needs-you line' read 0 once in the first check run, then green on rerun - looks flaky, unrelated to this change

## T-395 — Real hops are recorded per card and reported by hops --real
points 5 · risk normal · landed e69de7e8 (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/hooks/dispatch.sh, kit/ops/index.py, kit/ops/lib/tune.sh, ops/tests/hook-budget.cmd, ops/tests/hook-budget.expected, ops/tests/hook-dispatch.cmd, ops/tests/hook-dispatch.expected, ops/tests/hops-real.cmd, ops/tests/hops-real.expected, ops/tests/tune-report.cmd, ops/tests/tune-report.expected

### Why
never-stall § 16.1. Nothing records what agents actually open or search, so every hop improvement so far was a guess; on 2026-12-01 a 5,679-file repo took most of a day per card. Record one line per Read/Grep/Glob/Edit/Write/MultiEdit made inside a task worktree (dispatch.sh fast path already parses tool_name ~:311-322; builtins only, no fork — hook-budget must stay green), and add `hops --real` to index.py's hops command. tune names `hops` when the median reads-before-first-edit is over 15. You own the census goldens for this release: other 7.2.0 cards add no public functions.
- assumed: 'reads before first edit' counts Read calls plus Bash reads (cat/head/tail/sed -n/git show) before the first Edit/Write/MultiEdit; searches = Grep+Glob+Bash grep/rg/ls/find/git grep (default-safe)
- assumed: tune's hops finding is a report line only — it does not set the tune-up due flag, else old cards would keep TIDY due after the pass (default-safe)
- the hook's one fork is mkdir of .polaris/hops on first use (PATH emptied: nothing recorded, verdict unchanged); _HOPS_USAGE and the CLI help line do not name --real — hops-map/hops-moves goldens and kit/ops/polaris pin them, not on this card

## T-396 — pack lands the builder on the line - symbol locations, usual siblings and covering tests for each file
points 5 · risk normal · landed 08b50bfb (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/lib/author.sh, kit/ops/lib/builder.sh, ops/tests/new-task.cmd, ops/tests/new-task.expected, ops/tests/pack-lines.cmd, ops/tests/pack-lines.expected

### Why
never-stall § 16.2. pack gives paths only (builder.sh ~:1175-1179) and public names without lines, so every owned file costs a find/show or Read before the first edit; the Planner picks files_owned by hand and 65 of 348 cards needed a mid-build grant. Use the CLI's existing `find`/`show` and `hops --facts` outputs (call them; do not edit index.py — H1 owns it). Add NO new public function names the census goldens list; if unavoidable, NEEDS PATH.
- amend: deps -T-395 — false dependency from the pattern-overlap bug fixed by T-401; the cards share no file
- pack START HERE: symbol lines come from the file itself (find --api names, then the def line), because find --api carries no line by design and one find/show per symbol cost ~1s each; co-change skips commits of >15 files (brain_learned's cutoff); tests list capped at 6 + '+N more' (FILES THAT TOUCH YOURS has the full list). git log --format must not start with '/': Git Bash rewrites it to a Windows path.

## T-397 — Big and old repos - where-this-lives per folder, a per-folder code map, heal writes the root map, claim writes the folder guide
points 5 · risk normal · landed 2254ddc0 (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/lib/admin.sh, kit/ops/lib/knowledge.sh, kit/ops/lib/workspace.sh, ops/tests/big-repo.cmd, ops/tests/big-repo.expected

### Why
never-stall § 16.3. The brain code-map is cut at 300 lines alphabetically (knowledge.sh ~:758), so a big repo's later folders have no entry and pack prints a remedy that cannot work; heal never writes the root map (admin.sh ~:1464-1511); folder guides come 8 per tidy pass. New golden big-repo: an 80-folder fixture where every folder gets its entry, heal writes the root map, and claim writes the guide for a 5+-file folder. Use `hops --facts`/`--owned` via the CLI (index.py is H1's). No new public function names.
- assumed: claim's guide lands with the card — granted onto files_owned (one board commit) and committed on feat/<ID>; skipped on POLARIS's own source, ops/, dot-folders, RULES/SURFACES-mapped or other-card paths (default-safe)
- pack's WHERE THIS LIVES (builder.sh, H2's) still reads code-map.md; every folder now has its entry there, so no folder falls off — a per-folder hops --facts call in pack is builder.sh's to add

## T-398 — Known-failures baseline - a wave is red only for failures its base does not already have
points 5 · risk normal · landed 57bd9797 (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/KEYS.tsv, kit/ops/lib/integrate.sh, ops/tests/wave-baseline.cmd, ops/tests/wave-baseline.expected, ops/tests/wave-check.cmd

### Why
never-stall § 16.4. An already-red repo (atlas: 308 failing tests on main) fails every seal and pays an extra hour proving the failures are old. In `_seal_wave_check` (integrate.sh ~:1216), when a command fails, run it once on the base in a scratch worktree (cached per base sha), compare failure ids (pytest node ids from `FAILED <id>` lines; golden names from `⛔ <name> —`; else the failing lines), and go red only on new ones. New key `wave_baseline: on|off` (default on; KEYS.tsv row; core.sh allowlist is NOT yours — if the key must be in core.sh's list, NEEDS PATH kit/ops/lib/core.sh after B2 lands). Golden wave-baseline per the contract.
- wave-check golden pins wave_baseline: off in conv() so its run counts stay byte-identical; the baseline behaviour is golden wave-baseline's (7 cases, ~2 min). wave_baseline is scope repo, so core.sh's machine allowlist needed no change.

## T-399 — POLARIS runs on macOS stock bash 3.2 - no quoted pattern substitution, and CI proves it
points 2 · risk normal · landed dab33e0d (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/lib/core.sh, ops/tests/bash32-select.cmd, ops/tests/bash32-select.expected

### Why
never-stall § 16.5. Found on the owner's Mac (atlas, 7.1.1): core.sh:688 `${tpl//"{tests}"/"$globs"}` keeps the inner quotes literally on /bin/bash 3.2, so any test_select template gets quoted globs; `doctor --fast` shows 4 FAST SURFACES-SELECT FAIL there. Replace with a portable loop (no quoted operands in ${//}); grep kit/ for the same pattern elsewhere and fix each. Add a macOS CI step running `/bin/bash kit/ops/polaris doctor --fast` (the owner's approved plan names .github/workflows here). New golden bash32-select pins surface_select_cmd output with a {tests} template under the bash running the suite.
- kit/ grep: core.sh:688 was the only quoted-REPLACEMENT ${//}; bgwatch.sh:269/278/364 quote only the pattern (portable). Out of scope, not owned: checkout-guard.sh:463 ${CG_WHY//\"/\'} yields \' on bash<=4.2 (BASH_COMPAT=42 proves it), an invalid JSON escape; needs its own card.
- ci-step 01|CI step for the owner-approved card (insert in .github/workflows/ci.yml job `kit`, right after the step "macOS — the same drill under /bin/bash 3.2"), verbatim, 6-space indent:
- ci-step 02|      - name: macOS — the quick self-test and the bash32-select golden under /bin/bash 3.2
- ci-step 03|        # never-stall § 16.5: on 3.2 a quoted ${var//pat/"rep"} replacement kept its quotes, so every
- ci-step 04|        # test_select template got quoted globs and `doctor --fast` showed SURFACES-SELECT FAIL on the
- ci-step 05|        # owner's Mac. Run the source kit's fast tier and the pinned golden with stock bash, by path.
- ci-step 06|        if: matrix.os == 'macos-latest'
- ci-step 07|        run: |
- ci-step 08|          set -e
- ci-step 09|          case "$(/bin/bash -c 'echo $BASH_VERSION')" in 3.2*) ;; *) echo "::error::/bin/bash is not 3.2"; exit 1;; esac
- ci-step 10|          /bin/bash kit/ops/polaris doctor --fast
- ci-step 11|          /bin/bash ops/tests/bash32-select.cmd > "$RUNNER_TEMP/bash32-select.out"
- ci-step 12|          diff ops/tests/bash32-select.expected "$RUNNER_TEMP/bash32-select.out" || { echo "::error::bash32-select differs under /bin/bash 3.2"; exit 1; }

## T-400 — No dead ends - finish closes orphaned job records, and a builder may merge or rebase in its own worktree
points 3 · risk normal · landed 6a7d78ab (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/hooks/checkout-guard.sh, kit/ops/lib/qa.sh, ops/tests/checkout-guard-denies.cmd, ops/tests/checkout-guard-denies.expected, ops/tests/finish-blocked.cmd, ops/tests/finish-blocked.expected, ops/tests/hook-dispatch.expected

### Why
never-stall § 16.6. On 2026-11-30/12-01: a job record "running" for 1,047 min blocked finish for a day; builders could not update a stale branch (the guard read the session's start folder as the primary) and the conductor lost ~10 min each time re-cutting cards. finish closes a record whose pid is gone and whose log is older than its budget; checkout-guard allows git merge/rebase whose working dir is inside .polaris/wt/<ID> on branch feat/<ID>. hook-dispatch replays must stay identical except the new cases.
- amend: deps -T-395 — false dependency from the pattern-overlap bug fixed by T-401; the cards share no file
- amend: deps -T-396 — false dependency from the pattern-overlap bug fixed by T-401; the cards share no file
- NEEDS PATH ops/tests/hook-dispatch.expected: census line 'functions defined by the four guards' 39 -> 42 (new _cg_wtok/_cg_wtpath/_cg_wtis in checkout-guard.sh); every other hook-dispatch line identical
- grant: ops/tests/hook-dispatch.expected — new _cg_* functions move the guards' function count line (39 -> 42); T-395 has landed and released the file

## T-401 — Two file patterns clash only when they can name the same path - new-task.* and tune-report.* no longer hold each other
points 1 · risk normal · landed fe6c68fc (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/lib/drift.sh, ops/tests/pat-overlap.cmd, ops/tests/pat-overlap.expected

### Why
`pat_overlap` (drift.sh ~:22-27) treats two globs whose DIRECTORY prefixes match as clashing, so every pair of
`ops/tests/<name>.*` test globs (added automatically by `new` from SURFACES rows) holds two unrelated cards
apart: on 2026-12-01 T-364 vs T-372 and T-396/T-400 vs T-395 were serialized for nothing (refiling did not
help). A path matched by both globs must start with BOTH literal prefixes (text up to the first `*`; `*` may
cross `/`), so they can overlap only when one literal prefix is a prefix of the other. Compare the full literal
prefixes, not their directories. Keep every existing true positive (src/api/* vs src/*/handler.js still
overlaps: literal prefixes `src/api/` and `src/` nest). New golden pat-overlap: new-task.* vs tune-report.*
→ no; src/api/* vs src/*/handler.js → yes; a/b* vs a/bc* → yes; identical → yes; exact vs glob unchanged.
If `drift-pure` is not an existing golden, drop it from verify and say so.

## T-402 — A card's own quick checks never queue behind another chat's heavy job - verify takes the heavy slot only for heavy lines
points 2 · risk normal · landed 13868fe2 (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: kit/ops/lib/ownership.sh, ops/tests/verify-light.cmd, ops/tests/verify-light.expected

### Why
Measured on the owner's Mac (atlas, 2026-12-01): a ~30 min handoff was ~1-2 min of work and ~30 min queued for
the machine-wide heavy slot, because `run_verify_cmds` (ownership.sh ~:72) takes the slot around EVERY verify
list — even `bash -n`, a grep or a `check --only` of two goldens — and another chat's 49-60 min seal held it
(ship-T-341, ship-T-339). Take the slot only when the list holds a heavy line: the `test_fast:` command, a line
whose recorded duration (.polaris/check-times for `check --only` names, bg history for others) is over 60 s, or
an unknown line longer than a plain syntax/grep/`check --only` of ≤ 3 goldens. Light lists run at once.
`heavy_slots: 0` and explicit heavy lines behave as today. Golden verify-light: a light list runs while another
holder keeps the slot (fake holder dir with a live pid) and says nothing about waiting; a heavy line still waits.

## T-403 — Release 7.2.0 - version and changelog for fewer hops, a known-failures baseline and no dead ends
points 1 · risk normal · landed 9f44dc17 (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: CHANGELOG.md, kit/ops/VERSION

### Why
Ship never-stall § 16 as 7.2.0 (MINOR: every 7.x project takes it). CHANGELOG `## 7.2.0 — 2026-12-01`, in the
7.1.x style, measured claims only: real hops recorded per card and `hops --real` (T-395); pack lands builders on
the line (T-396); big and old repos — per-folder code map, heal writes the root map, claim writes the folder guide
(T-397); a wave is red only for failures its base does not already have, `wave_baseline` (T-398); stock macOS
bash 3.2 works (T-399); two file patterns clash only when they can name the same path (T-401); a card's quick
checks never queue behind another chat's heavy job (T-402); finish closes orphaned job records and a builder may
merge or rebase in its own worktree (T-400). Name the measurement that drove it: on the owner's Mac a 30-minute
handoff was 1-2 minutes of work; a seal on a repo with 308 known failures cost an extra hour of proof. State that the
macOS CI step under /bin/bash 3.2 is written but waits for the owner's word on .github/.

## T-404 — verify-stamp expects the light-verify note T-402 added
points 1 · risk normal · landed 3186bc3f (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: ops/tests/verify-stamp.expected

### Why
The 7.2.0 whole-suite run (qa-720) went red only on verify-stamp: T-402 (never-stall § 16, light verify) prints
`   verify: light checks only — run at once, no heavy slot` before a light verify list, and verify-stamp's case 5
runs a light list (`grep -q y src/a.txt`) twice, so two new lines appear. That line is intended behaviour.
Re-pin verify-stamp.expected with `bash kit/ops/polaris check --update --only verify-stamp` and confirm the diff
is exactly those two added lines; any other change → stop and report.

## T-405 — self-land-finish expects the light-verify note T-402 added
points 1 · risk normal · landed 413a65ec (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: ops/tests/self-land-finish.expected

### Why
The 7.2.0 whole-suite run (qa-720) went red on self-land-finish (finish-720, after T-404 fixed verify-stamp): T-402 (never-stall § 16, light verify) prints
`   verify: light checks only — run at once, no heavy slot` before a light verify list, and self-land-finish's case 3
runs a light list (`grep -q y src/a.txt`) twice, so two new lines appear. That line is intended behaviour.
Re-pin self-land-finish.expected with `bash kit/ops/polaris check --update --only verify-stamp` and confirm the diff
is exactly those two added lines; any other change → stop and report.

## T-406 — api-kit lists the wave_baseline key T-398 added
points 1 · risk normal · landed 63c5cc73 (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: ops/tests/api-kit.expected

### Why
The 7.2.0 finish (finish-720b) went red on api-kit: T-398 added the repo key `wave_baseline` to kit/ops/KEYS.tsv but api-kit.expected was not re-pinned. Re-pin with `bash kit/ops/polaris check --update --only api-kit`; the diff must be exactly one added line `kit/ops/KEYS.tsv<TAB>key<TAB>wave_baseline` between voice and wave_check. Anything else → stop and report.

## T-407 — Multi-line values reach awk through ENVIRON, never -v - macOS awk drops the newline (7.2.1)
points 2 · risk normal · landed dc02c901 (2026-12-01) · claimed 2026-12-01 → done 2026-12-01
files touched: CHANGELOG.md, kit/ops/VERSION, kit/ops/lib/author.sh, kit/ops/lib/integrate.sh, ops/tests/awk-newline.cmd, ops/tests/awk-newline.expected, ops/tests/new-task.cmd

### Why
never-stall § 16.7. On the owner's Mac (BSD awk), `new` printed `awk: newline in string`, and the newline was
dropped: a `-v` value that spans lines reaches the program as one run-together string. Two places:
- kit/ops/lib/author.sh ~:225 `_card_reach`: `awk -v owned="$own" -v globs="$globs"` — both multi-line. Pass
  them as env vars on the awk command (e.g. `POLARIS_OWN="$own" POLARIS_GLOBS="$globs" LC_ALL=C awk …`) and
  read `ENVIRON["POLARIS_OWN"]` / `ENVIRON["POLARIS_GLOBS"]` in BEGIN, exactly where `owned`/`globs` were read.
  `one` is a single path; leave it.
- kit/ops/lib/integrate.sh ~:1221 `_wc_ids`: `awk -v roots="$(printf '%s\n' "$@")"` — the seal calls it with
  two roots (:1293). Same fix (`POLARIS_ROOTS`).
`_card_siblings` (author.sh ~:128) already uses ENVIRON — the model. No other output changes anywhere.
New golden awk-newline (model: bash32-select — hermetic, sources the lib modules): put a stand-in `awk` first
on PATH that prints `awk: newline in string` to stderr and exits 2 when any `-v` value (`-v x=…` or `-vx=…`)
holds a newline, else execs the real awk (resolved before PATH changes). Under it: (1) `_wc_ids` on a file
whose lines carry both of two roots prints the ids with both roots cut; (2) the `new` advisory path
(`_card_reach`, or `new` in a throwaway repo as new-task does) lists a toucher of an owned file and does NOT list
the owned file itself; (3) stderr carries no `newline in string`. Then bump kit/ops/VERSION to 7.2.1 and add a
CHANGELOG.md `## 7.2.1 — 2026-12-01` entry above 7.2.0 (PATCH; every project takes it; your steps: none; what
changed: the two paths above, in plain words).

## T-408 — A recorded yes covers the landing - a hand approval counts like a plan's, and a held card with a yes on record is landable
points 3 · risk normal · landed d9e57826 (2026-12-02) · claimed 2026-12-02 → done 2026-12-02
files touched: kit/ops/lib/handover.sh, kit/ops/lib/ownership.sh, ops/tests/away-yes.cmd, ops/tests/away-yes.expected, ops/tests/handover-route.cmd, ops/tests/handover-route.expected, ops/tests/plan-approval-gates.cmd, ops/tests/plan-approval-gates.expected, ops/tests/plan-approval.cmd, ops/tests/plan-approval.expected

### Why
never-stall § 17.1. atlas T-298 carried the owner's `approved: merge` for two days and still waited for a
typed land: `plan_covers` (ownership.sh ~:351) returns rc 1 "a hand-recorded approval is on the task" for
ANY hand entry (~:361), and `next_landable` (handover.sh ~:15-31) never counts a `held: yes` card.
Change exactly those two: (1) plan_covers counts hand and plan entries alike — collect every entry's scope
(the `${ent%%|*}` part) and drop the hand-entry refusal; the risk:high ⇒ merge and needs ⇒ need:<v> checks,
autonomy: standard and "no risk: classification" stay as they are. (2) next_landable: a held card whose
plan_covers is rc 0 AND that has ≥1 approved: entry goes to NX_REV_OK; otherwise NX_REV_HELD as today.
Re-pin plan-approval-gates / handover-route only where a line truly changes (say which in Notes); add one
case to each: a hand `approved: merge` on a risk:high card is landable; a held card with an entry is in the
landable list, one without is still "held for a yes".
- goldens: no existing line re-pinned — plan-approval-gates and handover-route only gained appended cases (hand approved: merge on risk:high landable; held card with an entry lands, one without stays held for a yes)
- grant: ops/tests/plan-approval.cmd — never-stall § 17.1: this golden pins the hand-entry refusal § 17.1 removes on purpose
- grant: ops/tests/plan-approval.expected — never-stall § 17.1: this golden pins the hand-entry refusal § 17.1 removes on purpose
- grant: ops/tests/away-yes.cmd — never-stall § 17.1: this golden pins the hand-entry refusal § 17.1 removes on purpose
- grant: ops/tests/away-yes.expected — never-stall § 17.1: this golden pins the hand-entry refusal § 17.1 removes on purpose
- re-pinned (granted): plan-approval hand T-4 rc=1 → rc=0; away-yes case d refusal 1/self-land 0/landed 0 → 0/1/1 — the hand entry now covers, § 17.1

## T-409 — approve lands it at once - approve <ID> merge records the owner's yes, clears the hold and continues into land, seal and done
points 5 · risk normal · landed 47269418 (2026-12-02) · claimed 2026-12-02 → done 2026-12-02
files touched: kit/ops/lib/builder.sh, ops/tests/builder-cmds.expected, ops/tests/yes-lands.cmd, ops/tests/yes-lands.expected

### Why
never-stall § 17.2 (needs § 17.1 — the card that changes plan_covers/next_landable — landed first).
Today `cmd_approve` (builder.sh ~:894) dies "nothing gates 'merge'" for a risk:high card, and a `held: yes`
card (handoff --hold, ~:382) waits for a typed `land`. Make one yes the whole job:
- cmd_approve accepts scope `merge` when the card is risk: high or held: yes, and `need:<v>` when its
  needs: lists <v>; other scopes keep the ask-rule / SURFACES-row check. Containment unchanged.
- in review/ and plan_covers rc 0 after the new entry → in the SAME board commit drop the `held:` line and
  add Notes `- yes recorded (<scope>) — landing now`; after mutex_off call `self_land "$id"` (~:460) — the
  very tail handoff uses (lease, land, seal, done). Busy lane → its queued line, approve still rc 0.
  `landing: integrator` → no land, one line `approved — <ID> is landable; the integrator lands it`.
- cmd_approve_plan (~:938): after its commit, the same for each review/ card of that plan now covered,
  in ID order.
- the self-land fan-out's held skip (~:690) and `_sl_last_out` skip a held card only while it is not
  landable by § 17.1's rule (held AND (plan_covers rc 1 OR no approved: entry)).
- the printed recipes at ~:384 and ~:412 say `after the owner's yes: bash ops/polaris approve <ID> merge -m
  "<their words>" — it lands by itself`.
New golden yes-lands per § 17.5 (hermetic, model: away-yes.cmd). Re-pin builder-cmds / away-yes /
plan-approval-gates only where a line truly changes; name each in Notes.
- re-pinned builder-cmds: only § 3's two held-recipe lines (handoff --hold output + its Notes line) now name approve <ID> merge — it lands by itself; away-yes and plan-approval-gates unchanged (no printed line moved)
- follow-up outside this card: kit/ops/MANUAL.md:152 still spells the old held Notes line (then: bash ops/polaris land <ID>)

## T-410 — finish never waits on a card that waits on the owner - it names it once and pushes the rest
points 3 · risk normal · landed 56c68990 (2026-12-02) · claimed 2026-12-02 → done 2026-12-02
files touched: kit/ops/lib/qa.sh, ops/tests/finish-needs-you.cmd, ops/tests/finish-needs-you.expected

### Why
never-stall § 17.3. atlas, 2026-12-02: `finish` refused to push 51 commits because T-298 (risk:high,
waiting on the owner) counted as "1 waiting to land" — qa.sh ~:702 only discounts owner-gated review cards
(`fin_grev`) during an ARMED run (~:666-679, `_fin_gated` ~:416). Make it armed-or-not: unarmed, count the
review/ cards `plan_covers` refuses (or held with no approved: entry) as gated — reuse `_fin_gated`'s
one-awk card read (e.g. a review-only pass with no armed file), never a fork per card — print each ONCE
as `needs you: <ID> — <reason> — bash ops/polaris approve <ID> merge -m "<the owner's words>"`, and leave
them out of `N waiting to land`. Everything else clear → finish pushes and exits 0 with those lines.
The armed path stays byte-identical. New golden finish-needs-you per § 17.5 (model: finish-parked.cmd);
re-pin finish-parked only if a line truly changes (say which in Notes).
- assumed: only review/ cards that can wait on a yes (risk: high, held: yes, a needs: list) are asked plan_covers — a normal-risk card under autonomy: standard still counts as waiting to land, since 17.2's approve merge would refuse it (default-safe)
- finish-parked unchanged, no re-pin; the card read moved into _fin_cardrows (shared by _fin_gated and the new _fin_needs_you); the done signal carries the gated IDs as POLARIS_ID

## T-411 — Wording - when the owner says yes, the chat records it with approve and the card lands by itself
points 2 · risk normal · landed 325e2ffd (2026-12-02) · claimed 2026-12-02 → done 2026-12-02
files touched: kit/ops/MANUAL.md, kit/ops/PROTOCOL.md, kit/ops/polaris, kit/ops/roles/CONDUCTOR.md

### Why
never-stall § 17.4. The texts still teach the two-yes path: CONDUCTOR.md ~:278-281 ("After the yes: `bash
ops/polaris land <ID>`, then seal"), PROTOCOL.md ~:32 (handoff --hold row), MANUAL.md ~:149, PLANNER.md
(grep "after the yes" / "typed land"), and the CLI help in kit/ops/polaris ~:62-67 ("--hold stops at
review/ — nothing lands until the yes, then land <ID>"). Replace each with: when the owner says yes in a
chat, that chat records it — `bash ops/polaris approve <ID> merge -m "<their words, quoted>"` — and the
card lands by itself; a held card with a yes already on record is landable by `next`. Keep the line that a
yes relayed from another chat is not the owner's yes. No behaviour change; wording only. cli-help is
re-pinned at the dogfood step, not here.
- amend: verify[2] ""! grep -rqi 'after the yes: .*land' kit/ops/roles/CONDUCTOR.md kit/ops/PROTOCOL.md kit/ops/MANUAL.md"" → dropped — conductor: the line was quoted whole, so bash read it as one command name; the builder ran the grep by hand and it passed

## T-412 — Version 7.3.0 and its changelog - one yes lands the card
points 1 · risk normal · landed b5a211f0 (2026-12-02) · claimed 2026-12-02 → done 2026-12-02
files touched: CHANGELOG.md, kit/ops/MANUAL.md, kit/ops/VERSION

### Why
never-stall § 17. Bump kit/ops/VERSION to 7.3.0 and add a CHANGELOG.md `## 7.3.0 — <today>` entry above
7.2.1, in the shape of 7.2.0's: MINOR (every 7.x project takes it at its next session start), contract
§ 17, what drove it (atlas T-298: an approved high-risk card waited two days, blocked 51 commits from being
pushed, then asked for a second typed yes), "Your steps: none", and what is new — one bullet per card
T-408..T-411 in plain words, read from each card's Notes and diff (git log --grep '[T-40x]').
- grant: kit/ops/MANUAL.md — never-stall § 17.4: MANUAL:152 quotes the held note builder.sh:384 writes; T-409 changed that note

## T-413 — A folder guide written at claim never replaces the session's last event - claim stays the last thing the session did
points 1 · risk normal · landed 3a134244 (2026-12-02) · claimed 2026-12-02 → done 2026-12-02
files touched: kit/ops/lib/workspace.sh

### Why
2026-12-02, finish for 7.3.0: the self-test's handover drill (selftest/board.sh ~:375) failed in its full
shard — `.polaris/handover/<sid>/last-event` read `grant T-HO1`, not `claim T-HO1`. `_wt_guides`
(workspace.sh ~:80-160, never-stall § 16.3, 7.2.0) runs after claim and its `evt grant` (~:155) also
rewrites the session's last-event (core.sh `evt` ~:384-392), so whenever the claimed card's folder holds
5+ files with no guide, the handover hook and `next` see a grant as the session's last act instead of the
claim. The guide is part of the claim: keep the EVENTS line, but don't touch session state — call it as
`CLAUDE_CODE_SESSION_ID= evt grant "$id" "$g"` (evt writes session state only when that is set), with a
one-line comment. Proof: `bash kit/ops/polaris doctor --selftest --only fmlist,metrics,drift,finish,syncrace,upgrade,express,newcmds,busyint,bg,selfland,handover`
green (≈7 min — run it as `bash ops/polaris bg run <name> -- …`), recorded with `note`.
- proof: doctor --selftest --only fmlist,metrics,drift,finish,syncrace,upgrade,express,newcmds,busyint,bg,selfland,handover green in 10m (job st-413); the same set was red on HANDOVER LAST-EVENT before the fix (st-sh1)

## T-414 — The CLI survives its own replacement - bash parses all of ops/polaris before running it, so a mid-run dogfood cannot feed it garbage
points 3 · risk normal · landed ac747f47 (2026-12-02) · claimed 2026-12-02 → done 2026-12-02
files touched: kit/ops/polaris, ops/tests/self-replace.cmd, ops/tests/self-replace.expected

### Why
never-stall § 18.1. 7.3.0's release: the dogfood step replaced ops/polaris while `step run` (running that same
file) waited on it; when the step returned, bash read the NEW file at the OLD offset — `ops/polaris: line 662:
icate,: command not found`, rc 127 after every step had succeeded. Make kit/ops/polaris's whole body one
compound command parsed before anything runs: `{` right after the header comment, `exit` + `}` as the last
lines (or a `main` function called on the last line) — every fast path, `exec` and `exit` keeps working;
`set -eu` semantics unchanged. Read the whole file first; keep the diff to the wrapper plus a 2-line comment
naming § 18.1. New hermetic golden self-replace (model: step-run.cmd): copy kit/ops to a mktemp fixture,
record an approved step whose command overwrites the fixture's ops/polaris with a file of different length
and content, run `step run` through the fixture's ops/polaris → rc 0, no "command not found", the step done.
Prove the golden RED against today's file before the fix (say so in Notes). If help-quick or cli-help don't
exist under those names, drop them from your check run and say so.
- RED before the fix: self-replace on the old kit/ops/polaris gave rc=127 and 1 'command not found' after the step was marked done; GREEN after: rc=0, 0 'command not found', the replacement never ran. help-quick does not exist (cli-help, cli-help-parity do) — dropped from the check run.
- amend: verify[2] "bash kit/ops/polaris check --only self-replace,step-run,cli-help,help-quick" → "bash kit/ops/polaris check --only self-replace,step-run,cli-help,cli-help-parity" — conductor: help-quick golden does not exist (the card said to drop it if missing); cli-help-parity added

## T-415 — Release steps keep their order and find the CI run - a failed step is retried first, and the proof await falls back to the commit's own CI run
points 3 · risk normal · landed acf6cbbc (2026-12-02) · claimed 2026-12-02 → done 2026-12-02
files touched: kit/ops/lib/steps.sh, ops/tests/proof-ci.cmd, ops/tests/proof-ci.expected, ops/tests/step-run.cmd, ops/tests/step-run.expected, tools/proof.sh

### Why
never-stall § 18.2. 7.3.0's release: step 1 (`bash tools/proof.sh --await macos-latest`) failed "no recorded
run for 52e532d" though CI run 46934820665 for that commit was green on all three systems — `recorded_id`
(tools/proof.sh ~:56) only reads .polaris/ci-proof, which named an older commit. Then `step run`
(kit/ops/lib/steps.sh `_steps_run` ~:80) took only `approved` rows, so it skipped the failed step 1 and ran
steps 2-4 (the tag) past it. Fix both:
- `_steps_run`: the next row to take is the first row whose state is `approved` OR `failed` (file order);
  a failed row is retried with the same job name; a row after a failure never runs while it stands. Keep
  `recorded` rows untouched, every printed line's shape, and the stop-at-first-failure rc 1.
- tools/proof.sh `--await` / `--report`: `recorded_id` fails → try `run_id` (same commit, ci.yml) and print
  `proof: <sha7> — CI run <id> (found)`; neither → today's `no recorded run` line. The plain run still writes
  the record. Use the PROOF_GH seam in proof-ci for the new case (await with no record but a run).
step-run golden: add a case — row 1 failed, rows 2-3 approved → `step run` retries 1 first; if it fails
again, 2 and 3 do not run.

## T-416 — The owner answers a refused action - approve --denied records their words and finish stops naming it
points 5 · risk normal · landed 4d968af0 (2026-12-02) · claimed 2026-12-02 → done 2026-12-02
files touched: kit/ops/lib/builder.sh, kit/ops/lib/qa.sh, kit/ops/polaris, ops/tests/denied-ack.cmd, ops/tests/denied-ack.expected, ops/tests/finish-parked.expected

### Why
never-stall § 18.3. 7.3.0's closing finish parked on `waiting on you: … - Bash was denied — it needs a person`:
permission-hook.sh appends refused tool calls to .polaris/run/denied.tsv during an armed run, `_fin_gated`
(qa.sh ~:439) lists every row since the armed epoch, and nothing lets the owner answer one.
- `cmd_approve` (builder.sh ~:894): `approve --denied <n|all> -m "<the owner's words>"` — n as finish/pulse
  number the denied rows. Same containment (feat/* refusal, -m required, refusals write nothing). Never
  edits denied.tsv; appends `<denied ts>\t<who>\t<date>\t<msg>` per row to .polaris/run/denied-acked.tsv.
- `_fin_gated` (qa.sh) and pulse.sh's needs-you read skip a denied row whose ts is acked; the line they print
  for an unacked one names `bash ops/polaris approve --denied <n> -m "<the owner's words>"`.
- kit/ops/polaris help: the approve line names --denied (this card waits for the card that wraps that file).
New hermetic golden denied-ack (model: finish-parked.cmd): armed fixture + one denied row → finish parks
naming it; `approve --denied 1 -m yes` → finish no longer names it; denied.tsv byte-identical; on feat/* it
refuses. Re-pin finish-parked / pulse-run / builder-cmds only where a line truly changes; note each.
- finish-parked re-pinned: case 3's denied line (terminal + parked file) now names 'approve --denied 1 -m "<the owner's words>"' and puts the refused command in the reason
- pulse.sh unchanged: its only needs-you read of denied rows is _pulse_gated -> _fin_gated, so the qa.sh skip covers pulse; pulse-run and builder-cmds stay green unpinned
- numbering: n = the row's line number in denied.tsv (stable after an ack); the ack key is the denied ts per contract, so two denials in one second answer together
- cli-help pins the installed ops/polaris help, so its approve --denied lines change only at the dogfood refresh

## T-417 — Version 7.3.1 and its changelog - a release that finishes itself
points 1 · risk normal · landed 96691d56 (2026-12-02) · claimed 2026-12-02 → done 2026-12-02
files touched: CHANGELOG.md, kit/ops/VERSION

### Why
never-stall § 18. kit/ops/VERSION → 7.3.1; CHANGELOG.md `## 7.3.1 — <today>` above 7.3.0, shaped like 7.2.1's
(PATCH, every project takes it automatically, contract § 18, what drove it: 7.3.0's own release — the CLI
read garbage after the dogfood step replaced it, the CI-wait step missed a green CI run, a retry ran the tag
past a failed step, and one refused action parked finish with no way to answer it; "Your steps: none."; one
plain-words bullet each for T-414, T-415, T-416, read from their commits and Notes).

## T-418 — speed --session - a session speed report ships with the kit, names helpers off their routed model, and speed says the one-line fix when merges wait
points 10 · risk normal · landed 6c22a0a9 (2026-12-07) · claimed 2026-12-07 → done 2026-12-07
files touched: kit/ops/hooks/readonly-allow.sh, kit/ops/install.sh, kit/ops/lib/admin.sh, kit/ops/session_speed.py, ops/tests/readonly-allow.cmd, ops/tests/readonly-allow.expected, ops/tests/session-speed.cmd, ops/tests/session-speed.expected, ops/tests/speed-report.cmd, ops/tests/speed-report.expected, ops/tests/speed-session.cmd, ops/tests/speed-session.expected

### Why
Nothing in the kit measures how fast a run actually goes — tokens per hour, how much of the clock
agents were working, how many helpers were alive at once, which model did the work. The owner
measured an ARC run by hand with a script he already validated; this card ships that script with
the kit so every install can run it. Copy the appendix script from the approved plan file named in
`ops/contracts/arc-speed.md` § 1 VERBATIM (do not rewrite sections A–H), then add ONE section, I.
MODELS, which compares each helper's model with the model `route` named for its card (passed in a
TSV via `--expect`), so "everything ran on the strongest model" is caught by a command. Add the file
to `KIT_CODE` in install.sh so it is installed beside dashboard.py.

Step 2 (same card, one builder, after step 1 commits): Two `speed` changes in the same function, so one card. (1) `speed --session [title|path]` runs the
session script T-418 shipped, after writing a temporary TSV of each recently claimed card's routed
model (from `route <ID>`), so the report can say which helpers ran on the wrong model
(arc-speed.md § 2). (2) Today `speed` says "every merge stops for your yes" when autonomy is
standard; the ARC owner still had to work out what to do. Replace it with the exact one-line fix in
plain words, and add one line per plan whose risk-high or needs cards wait on `approve --plan`
(§ 6). No gate changes — `plan_covers` stays as it is. readonly-allow.sh learns that
`speed --session …` and `fleet --cap` are read-only so they never prompt.

### Acceptance
- [ ] Sections A–H are byte-identical in logic and wording to the appendix script
- [ ] `--expect` absent → `I. MODELS  route check skipped — no --expect file`
- [ ] With a fixture where one helper (prompt names T-2) ran opus and the TSV says sonnet → the offender line names `T-2 opus (route: sonnet)`; a matching helper is not listed
- [ ] A path that matches nothing → rc 1 and `session-speed: no session matched <arg>`
- [ ] The golden is hermetic: the .cmd writes small synthetic .jsonl fixtures into a mktemp -d tree (heredocs), timestamps fixed, so the output is byte-stable; the script writes nothing
- [ ] `speed --session <fixture path>` prints the script's report including section I, built from a fixture EVENTS log + board
- [ ] No python → one line, rc 1
- [ ] `autonomy: standard` → the § 6 line verbatim; `trusted` → no autonomy line
- [ ] A ready risk: high card with no plan approval → `→ 1 card(s) wait for a plan yes: bash ops/polaris approve --plan <slug>`
- [ ] readonly-allow approves `speed --session`, `speed --session some words`, `fleet --cap`; still prompts for `fleet --cap x` and `speed --session $(x)`
- [ ] speed stays read-only (speed-report's byte-identical check still passes)

## T-420 — autolaunch_max can say max - a run may use as many lanes as the machine can take, and fleet --cap prints the number
points 3 · risk normal · landed 010bf1bb (2026-12-07) · claimed 2026-12-07 → done 2026-12-07
files touched: kit/ops/lib/observe.sh, ops/tests/lane-cap.cmd, ops/tests/lane-cap.expected

### Why
The ARC run had 2.07 helpers alive on average on a machine that could carry many more; lanes are
capped at `autolaunch_max` (default 5). Give the owner an opt-in value, `autolaunch_max: max`, that
caps lanes at what the machine can take (logical CPUs minus 1, at least 2), add `lane_cap` as the
one place that number is computed, and `fleet --cap` to print it so the conductor reads one line
(arc-speed.md § 3). Defaults do not change for anyone else. tune.sh must not treat `max` as a
number when it compares lanes.

### Acceptance
- [ ] unset → `lanes: 5 (autolaunch_max: 5)`; `autolaunch_max: 3` → `lanes: 3 (autolaunch_max: 3)`
- [ ] `autolaunch_max: max` with POLARIS_LANE_CAP_CPUS=16 → `lanes: 15 (autolaunch_max: max — 16 CPUs)`; with 2 → `lanes: 2 …`
- [ ] `fleet <N> --launch --dry-run` under max opens up to the cap, not 5
- [ ] `tune` with `autolaunch_max: max` prints no lanes fix line
- [ ] golden hermetic (throwaway repo under mktemp -d)

## T-421 — Wording - the conductor refills a free lane at once up to the lane cap, and the planner cuts separable parts into their own cards
points 2 · risk normal · landed 001bc8a7 (2026-12-07) · claimed 2026-12-07 → done 2026-12-07
files touched: kit/ops/roles/CONDUCTOR.md, kit/ops/roles/PLANNER.md

### Why
On ARC 36 % of the clock ran with 0 or 1 helper although four lanes land the most cards per hour.
Two wording fixes (arc-speed.md § 4). CONDUCTOR.md step 4 and § Cost discipline: the cap is what
`fleet --cap` prints; when a builder returns, the same message spawns the next ready card into its
lane (no waiting for a wave boundary); each progress line reports `helpers alive <k> of <cap>`.
PLANNER.md step 3 and the step 13 over-budget re-cut: a feature with separable parts is cut as one
small shell/contract card plus one card per part; a chain card is only for steps editing the same
files, and the re-cut never folds separable parts back together.

### Acceptance
- [ ] CONDUCTOR.md names `fleet --cap` as the cap and keeps `autolaunch_max` as the setting behind it
- [ ] CONDUCTOR.md says to refill a free lane in the same message that handles a builder's return
- [ ] PLANNER.md step 3 and step 13 carry the separable-parts rule
- [ ] Role files stay within any size budget the goldens pin

## T-423 — The owner is told once when a run's output flatlines for ten minutes with cards still active and nothing running
points 5 · risk normal · landed 81c22754 (2026-12-07) · claimed 2026-12-07 → done 2026-12-07
files touched: kit/ops/KEYS.tsv, kit/ops/hooks/awake-hook.sh, kit/ops/lib/core.sh, kit/ops/lib/pulse.sh, ops/tests/awake-hook.cmd, ops/tests/awake-hook.expected, ops/tests/cfg-layers.expected, ops/tests/flatline.cmd, ops/tests/flatline.expected, ops/tests/pulse-run.cmd, ops/tests/pulse-run.expected

### Why
Today a stall is marked only after 20 quiet minutes of an ARMED run. The owner wants a cheaper,
earlier alarm: when cards are active, no detached job is running and no session has written
anything for `flatline_minutes` (default 10), keep-awake writes `.polaris/run/flatline` and fires
`notify-gate stall` once; it re-arms only after output resumes (arc-speed.md § 7). Zero tokens —
it rides the existing keep-awake pass and the transcript-mtime beat (`AH_RB`). `pulse --brief`
shows the flatline while it stands. New key `flatline_minutes` goes in KEYS.tsv and the machine
key list in core.sh's `cfg`.

### Acceptance
- [ ] Active card + no live job + beat 11 min old (flatline_minutes 10) → flatline file written, notify-gate stall called exactly once over two passes
- [ ] A newer beat then another 11 quiet minutes → fires a second time
- [ ] A live rc-less job, or no active card, or flatline_minutes: 0 → nothing
- [ ] The existing `stalled` behaviour is unchanged (awake-hook golden)
- [ ] `pulse --brief` prints the § 7 line while the flatline stands
- [ ] KEYS.tsv documents flatline_minutes; keys-drift stays green

## T-424 — Wiring - help lists speed --session and fleet --cap, the settings list names autolaunch_max max, census goldens re-pinned
points 3 · risk normal · landed 8145c0b6 (2026-12-07) · claimed 2026-12-07
files touched: kit/ops/KEYS.tsv, kit/ops/polaris, ops/tests/api-kit.expected, ops/tests/lib-census.expected

### Why
The one card that owns the hotspots, after every feature card has landed (arc-speed.md § 8). The
`help` text in kit/ops/polaris gains `--session` under `speed` and `--cap` under `fleet`; the
`autolaunch_max` row in KEYS.tsv says it also takes `max`. The census goldens (cli-help, api-kit,
lib-census) read the whole kit, so they are re-pinned once here instead of fighting over them in
five parallel lanes.

### Acceptance
- [ ] help lists `speed … --session [<title|path>]` and `fleet … --cap`
- [ ] KEYS.tsv's autolaunch_max row names `max` (machine CPUs minus 1, at least 2)
- [ ] cli-help, api-kit and lib-census re-pinned to the landed kit; doctor --fast green

## T-425 — triage and drift point out a chain card whose steps edit separate files, so it can be split into side-by-side cards
points 3 · risk normal · landed 58a0df80 (2026-12-07) · claimed 2026-12-07 → done 2026-12-07
files touched: kit/ops/lib/drift.sh, kit/ops/lib/route.sh, ops/tests/chain-hint.cmd, ops/tests/chain-hint.expected

### Why
A multi-step feature folded into one chain card builds on one helper, one step at a time — the
shape that kept ARC at about two helpers alive. When a chain card's steps name separate files they
could build side by side as separate cards. Add `chain_split_files` in route.sh (arc-speed.md § 5),
print a `hint:` line under triage's line 1 (line 1 never changes — every lane reader depends on it),
and one drift ADVISORY line (never a finding: a new red class would red qa/finish).

### Acceptance
- [ ] A chain card whose two steps name `a/x.sh` and `b/y.py` → triage's hint line and drift's advisory, verbatim per § 5
- [ ] A chain card whose steps share a file, or name no files → no hint, no advisory
- [ ] triage line 1 is unchanged in every existing triage golden
- [ ] drift exit code unchanged by the advisory (also under --strict)
