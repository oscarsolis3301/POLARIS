# Sprint 31 — Never stall (7.1.0) (2026-11-30–)

## T-355 — "Nothing hangs unnoticed - a background job that shows no sign of work for 10 minutes is warned at 5, killed, retried once and parked, a busy silent job is never killed, and job budgets are capped at an hour"
points 13 · risk normal · landed dc08ffca (2026-11-30) · claimed 2026-11-30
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
points 3 · risk high · landed 35e94c78 (2026-11-30) · claimed 2026-11-30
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

## T-366 — Per-project installs pre-approve POLARIS verb by verb, like --setup (no blanket bash ops/polaris rule)
points 3 · risk high · landed f2250687 (2026-11-30) · claimed 2026-11-30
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

## T-377 — perm-tools and install-update print their middle dots as UTF-8 whatever Python's default encoding
points 1 · risk normal · landed f60884b7 (2026-11-30) · claimed 2026-11-30
files touched: ops/tests/install-update.cmd, ops/tests/perm-tools.cmd

### Why
2026-11-30: T-366's post-merge run-verify went red on perm-tools (:51) and install-update (:230) only
because each golden's inline Python prints "·" and this Windows PC's Python writes cp1252 when stdout is a
pipe (`python -c "import sys; print(sys.stdout.encoding)" | cat` → cp1252), so the expected `·` arrives as
byte 0xB7. Make both Python calls write UTF-8 regardless of machine defaults (PYTHONIOENCODING=utf-8 on
those invocations, or sys.stdout.reconfigure(encoding="utf-8") in the snippet). Expected files stay
byte-identical.
- amend: deps -T-366 — fix card for T-366's post-merge verify: it must land before T-366 can be done
