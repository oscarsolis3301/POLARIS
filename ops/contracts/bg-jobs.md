# CONTRACT: bg-jobs            (v1 — 2026-08-03)
Owned by the Planner. Builders code against this and never invent beyond it.
Append-only once any dependent task is claimed: breaking changes = new `## v2` section + a migration task.

## Purpose
The harness caps a foreground tool call at 600s (600000ms). MEASURED on this repo: full selftest
805s serial · 169-330s sharded `--parallel 3` (25 drills) · `test_fast` 320s · the whole `qa` loop
1225s. So suite-length commands time out, return NOTHING, and get re-run — three sprints of
log-and-poll ceremony, and two subagents last sprint ended turns with a suite still running. `bg`
makes the recipe a command: run detached, keep working, collect in bounded chunks. Tasks: T-070
(module) · T-065 (finish guard) · T-066 (PROTOCOL § LONG COMMANDS) · T-067 (hook) · T-068/T-069
(role pointers) · T-071 (drill + golden).

## Interface — the job registry (dir-per-job)
`$PRIMARY/.polaris/bg/<name>/` — ALWAYS under the PRIMARY checkout (one registry every session and
worktree sees), regardless of the caller's cwd:
- `cmd` — the exact command line run
- `cwd` — absolute dir it executes in
- `pid` — the detached runner's pid, written at spawn (pid semantics from birth — the T-064 lesson)
- `log` — combined stdout+stderr, append-only
- `rc` — written LAST, on completion: the command's exit code. Its EXISTENCE means "finished".
- `start` / `end` — epoch seconds
`<name>` grammar: `[A-Za-z0-9._-]+` — anything else ⛔ rc 1. A completed same-name job auto-rotates
to `<name>.prev` (ONE slot per name, archive-not-delete) before a new run starts; `sweep --fix`
rotates any job whose `start` is older than 24h. The registry is runtime state: `.polaris/` is
already gitignored — never tracked, never a board file.

## Interface — the commands (`kit/ops/lib/bg.sh`, dispatched by `kit/ops/polaris`)
`bg run <name> [--force] [-- <cmd…>]`
- A bare SUITE-KEY name runs that CONVENTIONS value: `test` `test_fast` `lint` `typecheck` `build`
  `uat` execute in the CALLER's cwd — a builder proves its own worktree; `qa` ALWAYS executes in
  the primary (it stamps `.polaris/suite-stamp` there, so a green `bg run qa` on a clean tree makes
  a later `finish` skip the whole suite via the EXISTING fast path — zero new code, that is the
  point). Empty/missing CONVENTIONS key → ⛔ rc 1.
- `-- <cmd…>` runs an arbitrary command under that name, in the caller's cwd.
- Same name already RUNNING (no `rc`, pid alive) → ⛔ rc 1 naming `bg status <name>`; `--force`
  best-effort kills it, rotates, starts fresh. The runner's stdin is `/dev/null` and it survives
  the parent tool call ending (a tool call must be able to return while the job runs).

`bg status [<name>]` — rc-FILE-FIRST, then the pid, never the reverse:
- `rc` exists → the job's verdict: content `0` → exit 0 (green) · anything else → exit 1 (red)
- no `rc`, `kill -0` pid alive → exit 2 (running)
- no `rc`, pid dead → exit 3 (unknown: crashed — or a Windows pid was reused; SAY so and name the
  log. Honesty over pretense: pid-reuse cannot be solved in bash, only ordered around, which is
  what rc-file-first does.)
- No `<name>`: one line per job dir (name · verdict word · age); no jobs → `no background jobs`, rc 0.

`bg tail <name> [-n N]` — last N (default 20) log lines. Read-only.

`bg wait <name> [--max <s>]` — poll ~2s with occasional progress notes; `--max` DEFAULT 300 —
deliberately half the 600s cap, so agents collect in bounded chunks. Finished → print the last log
lines + verdict and exit with the job's rc (0/1). Still running at `--max` → ONE
`still running — bash ops/polaris bg wait <name>` line, exit 2. Chunk-resumable, NEVER a question.

Permissions: read-only forms (`bg status` · `bg tail` · `bg wait` · `route`) get readonly-allow.sh
auto-approval (T-067) so they pass inside compound commands; `bg run` mutates (spawns + writes the
registry) and keeps its prompt there — bare `bash ops/polaris bg run …` is already covered by the
kit's standing settings.json allow rule.

## finish gains a bg guard (T-065, `cmd_finish` in observe.sh)
Any job dir with NO `rc` file → one pending line:
`background job <name> still running — collect it: bash ops/polaris bg wait <name>`
(dead-pid unknowns phrase it `crashed?` and name `bg status <name>` instead). Invariant 4 stays
(T-428, kit-gaps.md § 3 replaced this: a dead-pid unknown now names `bg reap <name>`, not `bg status <name>`.)
absolute: `bg wait` returns 0 for YOUR suites BEFORE handoff/land/seal/finish.

## Doctrine — `PROTOCOL.md § LONG COMMANDS` (T-066 writes it; the never-written recipe, once)
Pinned content: the measured table above, then three bands — under ~60s: plain foreground · 60s to
the cap: foreground WITH an explicit tool timeout ≥ the measured time (a defaulted timeout is how
suites die at 120s) · past the cap: `bg run <key>`, keep working, chunked `bg wait` · the SUBAGENT
rule: NEVER end a turn with your job still running — your existence ends with the turn, and
completion notifications reach only the TOP-LEVEL session, so a subagent polls inside its turn ·
top-level sessions may use the harness's native run_in_background instead · sharded
`doctor --selftest --parallel 3` fits the cap (169-330s) while serial (805s) and `qa` (1225s) do
not. The canonical pointer line, VERBATIM — CONDUCTOR carries it at all five kickoff sites (T-068),
BUILDER/SOLO/INTEGRATOR/PLANNER once each (T-069); parallel wording lanes agree by pinning:
> Long command? `ops/PROTOCOL.md` § LONG COMMANDS: foreground with an explicit timeout ≥ the measured time; past the 600s cap → `bg run` + chunked `bg wait`. A subagent never ends its turn with a job still running.

## Module census (module-layout v4 pairs with this)
bg.sh top-level fns are `bg_`-prefixed plus `cmd_bg` as the dispatcher. INTENDED census: `cmd_bg`
`bg_run` `bg_status` `bg_tail` `bg_wait` `bg_rotate` `bg_resolve` `bg_alive` — ≤10 total; the
landed api-kit delta is authoritative on the final list, and T-070 owns that golden's wave-2 delta
(one line per fn, by the T-062 recipe). Loader: the FULL-load `_mods` list gains `bg` immediately
after `admin`; the `_match|_rules|_guard` guard path stays EXACTLY `core ownership`. bg.sh ≤ 300
lines, function definitions only (module-layout invariants).

## Executable check
- `bash kit/ops/polaris bg run demo -- true` → rc 0; `bg wait demo --max 60` → rc 0; `bg status demo` → rc 0
- `bash kit/ops/polaris bg run demo2 -- false`; `bg wait demo2 --max 60` → rc 1 (red is honest)
- a re-run of a finished name rotates it: `.polaris/bg/demo.prev/` exists in the primary
- T-071's `ops/tests/bg-lifecycle.cmd` proves green/red/duplicate-refusal/tail/rotation from a
  FIXTURE repo (hermetic; fast commands only — `true`/`false`/`echo`, never a real suite).

## Invariants
- rc-file-first, ALWAYS: a pid check alone never declares a verdict (Windows pid reuse).
- Rotation archives; it never deletes the just-finished job. One `.prev` slot per name.
- No lock files: the registry is per-job-dir; two `bg run` of DIFFERENT names never interact.
- `bg` never writes the board, EVENTS.ndjson, or any lock — workspace machinery, like park.
- bash 3.2 + Git Bash: no mapfile, no assoc arrays; the detach survives the parent shell exiting.

## Example
A Builder on a 5-pt task, in its worktree: `bash ops/polaris bg run test_fast` → keeps editing →
`bg wait test_fast` (one 300s chunk) → rc 0 → handoff. An Integrator at a wave gate: `bg run qa` →
drains review/ meanwhile → `bg wait qa` twice → green stamps `.polaris/suite-stamp` → `finish`
skips the re-run.

## v1.1 — `check` write-flags lose the hook's auto-approve (2026-08-03, T-072)
Pre-existing gate-integrity hole, found by T-067's builder: `check` sat in `polaris_ok`'s
tail-ignoring read list, so `check --update` (rewrites goldens from actual output — observe.sh's
own help: "ALWAYS a human/Builder decision, never automatic") and `check --scaffold` (writes new
pairs) were auto-approved inside compound commands. An agent silently rewriting the goldens that
gate its own work is the `.github/`-shaped problem. The fix (T-072): `check` moves to a
flag-inspecting arm — bare `check` and `--only <glob>` tails allow; any tail containing `--update`
or `--scaffold` refuses; flags outside the read set refuse (fail-closed). A refusal is
deny-by-default's NORMAL PROMPT, not a block — and the standing settings.json rule still covers a
bare `bash ops/polaris check --update`, which stays the sanctioned, visible Builder path (T-062
precedent: the golden's owner runs it deliberately). The golden battery gains both directions.

## v1.2 — archives never pend: the finish guard skips `*.prev` (2026-08-03, T-073)
v1's § finish says "any job dir with NO rc file" pends — read literally that includes `<name>.prev`
archives, and `cmd_finish` implemented it literally: a `--force`-killed job rotates to an rc-less
`.prev`, the guard pends it forever, and finish can never exit 0 again (found by T-071's builder;
`bg_status` and `sweep` already skip archives). Clarified: the guard scans LIVE job dirs only —
`*.prev` is history, never pending. Live rc-less dirs pend exactly as v1 states, both wordings.

## v2 — jobs are owned by their cwd; archives keep history (2026-09-01, plan cant-eat-itself, T-094 · T-100 · T-104)
G6 from plans/v2.md: five sessions each `bg run qa` — the same name from another session silently rotated a
live job's `.prev`, and `--force` killed by a pid Windows may have reused. v1's verdict codes, registry
files and every existing golden line stand byte-for-byte; this section ADDS.
- **Ownership key = the job's `cwd` file** (already recorded). In `bg_run`, a live same-name job (no `rc`, pid
  alive) whose `cwd` ≠ the caller's `$PWD` — compare after normalizing `\` to `/` and case-folding (Windows) —
  dies, WITH or WITHOUT `--force`:
  `die "job '<name>' is RUNNING from another session (cwd <cwd>) — pick a distinct name (bg run <name>-<ID>); --force never kills a foreign live job"`.
  Same cwd: the v1 refusal and the v1 `--force` behavior, byte-identical. `qa` jobs always record
  `cwd = $PRIMARY`, so two `bg run qa` hit the v1 refusal — correct: one primary, one qa.
- **`bg_rotate`**: an existing `<name>.prev` is no longer `rm -rf`ed — `mkdir -p "$root/.archive"` then
  `mv "$root/$name.prev" "$root/.archive/$name-$(date +%s)"` (a dot-dir is invisible to every `*/` loop:
  `bg status`, `sweep`, the finish guard — no other reader changes). `sweep --fix` (T-100) prunes
  `.polaris/bg/.archive/*` older than 24 h (dir mtime).
- The job dir also records **`sid`** = `$CLAUDE_CODE_SESSION_ID` or `-` (informational; cwd stays the key —
  it also works in CI where no sid exists).
- **`ops/tests/bg-lifecycle.cmd`** (T-094): +2 blocks at the END, existing lines byte-identical —
  `== a same-name job from ANOTHER cwd is refused, --force included ==` (start `own -- sleep 8` from
  `$FIX/repo/src`, then from `$FIX/repo`: `bg run own -- true` and `bg run own --force -- true` both rc 1 with
  the pinned message, `$FIX` normalized to `<fix>`; then `bg wait own --max 30` rc 0) and
  `== a third run archives the old .prev instead of deleting it ==` (`bg run ok -- echo third-run`, then
  `ls .polaris/bg/.archive | grep -c '^ok-'` prints `1`, `ok.prev/cmd` prints `echo second-run`).
  T-094 also adds `export POLARIS_AWAKE_HOME="$FIX/awake-home"` right after the `trap … EXIT` line (hermetic
  for keep-awake.md — unused until W2, harmless before; `.expected` unchanged by that line).
- **`finish` guard, `sweep` and `bg status` unchanged**: they never descend into `.archive/`.
- No new fn in bg.sh (surface-frozen in W1); `bg_run`/`bg_rotate` change inside their bodies.
- Drill `bg` (T-104, W3): one added assertion — a foreign-cwd same-name run is refused rc 1 and the live
  job survives (`bg status` still rc 2).

### v2 invariants
- A live job is killed only by its own cwd's `--force`, never by another session and never by name.
- Nothing under `.polaris/bg/` is ever `rm -rf`ed by rotation; `.archive/` is pruned by age alone.
- Existing verdict codes (0/1/2/3) and every v1 message stay byte-identical.

## Changelog
- v1.2 2026-08-03: finish guard scans live job dirs only — `*.prev` archives never pend (T-073).
- v1.1 2026-08-03: `check` write flags (`--update`/`--scaffold`) refuse hook auto-approval;
  T-072 files the arm + golden cases (read forms unchanged).
- v1 2026-08-03: created for T-065, T-066, T-067, T-068, T-069, T-070, T-071 (plan: routing-and-bg)
- v2 2026-09-01: jobs owned by cwd — a foreign same-name live job is refused (--force included); `.prev` rotates into `.archive/<name>-<epoch>`; job dirs record `sid` (T-094, T-100, T-104; plan cant-eat-itself).

## v3 — budgets, a watchdog, exit 4 (2026-11-24, plan walk-away, 6.20.0)
Every job carries a budget and a detached watchdog (`kit/ops/lib/bgwatch.sh`, new): overrun kills the
process tree, retries once (`bg_retries`), then `rc` 124 + `<dir>/overrun`. `bg wait`/`bg status`
exit **4** iff `overrun` exists; verdicts 0-3 and every v1/v2 message stay byte-identical. New:
`bg run --budget <s>`, `bg run --steps <file>`, `bg wait --done`, `bg reap [<name>]`. Full spec:
`ops/contracts/walk-away.md` § 2.1 (T-318).

## v4 — no-progress kills, a cap, `--idle`, `watch`, `beat --job`, long.tsv (2026-11-30, plan never-stall, 7.1.0)
A job is also killed when EVERY sign of work (log, cpu, kids, files, beat) is flat for `idle_minutes`
(10; warned at `idle_warn_minutes` 5), retried once, then `overrun` third field `idle` and exit 4 with a
`hung` line; a CPU-busy silent job is never idle-killed. Computed budgets are capped at
`job_cap_minutes` (60); a job busy throughout that hits the cap is not retried (`cap`). New:
`bg run --idle <s>`, `<dir>/{wtick,prog,silent,warn,idle,beat}`, `.polaris/bg/long.tsv` (written by
`bg wait`), `polaris watch`, `polaris beat --job`. Verdict codes and every v1-v3 message unchanged.
Full spec: `ops/contracts/never-stall.md` §§ 1, 2, 4 (T-355, T-356).
