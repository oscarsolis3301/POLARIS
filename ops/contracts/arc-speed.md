# CONTRACT: arc-speed — measure a run, fill the machine, catch a flatline            (v1 — 2026-12-07)
Owned by the Planner. Builders code against this and never invent beyond it.
Append-only once any dependent task is claimed: breaking changes = new `## v2` section + a migration task.

## Purpose
Five owner asks from one measured ARC run (2.7 h, 9 cards, 2.07 helpers alive on average, 100 % of
output on the strongest model): a session speed report, a "fill the machine" lane setting, a
right-sized-helpers check, an actionable merge-queue line in `speed`, and a once-only flatline alarm.
Everything here is a shell command or hook: zero tokens when idle, Python stdlib only, no new agent.

## 1. The session script — `kit/ops/session_speed.py` (T-418)
Shipped kit file (added to `KIT_CODE` in `kit/ops/install.sh`, located at run time with `kit_file
session_speed.py`). Its body is the appendix script of the owner's approved plan
`~/.claude/plans/user-creation-multi-step-wizar-lovely-nest-of-49530d40-45ec-4f2d-a5ec-34507ef639c9.md`
(§ "Appendix — the speed report script"), copied VERBATIM — sections A–H, their wording and their
arithmetic do not change. Read-only: it opens transcript files and prints; it writes nothing.
```
python session_speed.py [--expect <tsv>] [<title words | path to session .jsonl>]
  no positional  → the newest session under ~/.claude/projects (the script's own find_session)
  rc 0 on a report; rc 1 + one line `session-speed: no session matched <arg>` when nothing matched
```
The ONE addition (owner ask 3, "right-sized helpers, mechanically") — a section after H:
```
I. MODELS  <n> of <m> helpers ran on a model route did not name: T-12 opus (route: sonnet) · T-15 …
I. MODELS  every helper ran on the model route named (<m> checked)
I. MODELS  route check skipped — no --expect file
```
- `--expect <tsv>`: lines `<ID>\t<model word>` (e.g. `T-12\tsonnet`). A helper's ID is the FIRST
  `T-[0-9]+` in its first user prompt; its model is the model of its first assistant message. A match
  is a case-insensitive substring test of the model word in that model id (`sonnet` matches
  `claude-sonnet-5`). A helper with no ID, or an ID not in the file, is not counted in `<m>`.
- At most 8 offenders are listed, in helper start order; more → ` · … (+<k> more)`.
- Argument parsing uses `sys.argv` only (no argparse change to the copied body's behaviour).

## 2. `speed --session [<title words | path>]` (T-418 step 2, admin.sh `cmd_speed`)
Read-only. Resolves a real interpreter exactly as `cmd_dash` does (`python3 -c pass`, then
`python -c pass`); none → one line `speed --session needs python3 (or python) on PATH` and rc 1.
Builds the `--expect` file in `$(mktemp)` (removed on exit): one row per task ID with a `claim` event
in `EVENTS.ndjson` in the last 7 days, model word = the `model:` line `bash ops/polaris route <ID>`
prints (a card route cannot resolve is skipped). Then runs
`"$PY" "$(kit_file session_speed.py)" --expect <tmp> "$@"` and passes its stdout and rc through.
`readonly-allow.sh` auto-approves `speed --session` with zero or more plain words/paths
(`[A-Za-z0-9._/:~ -]`), and `fleet --cap` (§ 3) with no further argument.

## 3. Lane cap — `autolaunch_max: max` (T-420, observe.sh)
`autolaunch_max` keeps its meaning and default 5. ONE new value, opt-in: `max`.
```
lane_cap        # prints ONE integer: autolaunch_max when it is a number; under `max` the machine's
                # logical CPUs minus 1, at least 2. CPUs: nproc → getconf _NPROCESSORS_ONLN →
                # $NUMBER_OF_PROCESSORS → 4. POLARIS_LANE_CAP_CPUS=<n> overrides the CPU count (tests).
                # anything else (empty, junk) → 5
fleet --cap     # prints ONE line and rc 0, nothing else, no launch:
                #   lanes: <cap> (autolaunch_max: <value or 5>)
                #   lanes: <cap> (autolaunch_max: max — <cpus> CPUs)
```
`cmd_fleet --launch` caps with `lane_cap`. `tune.sh`'s lanes check treats a non-numeric
`autolaunch_max` (i.e. `max`) as "no proposal" — never prints a fix line comparing it to a number.

## 4. Conductor and Planner wording (T-421, role files)
- CONDUCTOR.md step 4 + § Cost discipline: the lane cap is the number `bash ops/polaris fleet --cap`
  prints (so `autolaunch_max: max` lets a run use every independent ready card up to the machine);
  a builder's return frees its lane, and the SAME message that handles the return spawns the next
  ready card into it (`next --do` first when something waits on a landing) — never batch refills to a
  wave boundary; each progress line says `helpers alive <k> of <cap>`.
- PLANNER.md step 3 and step 13: a feature with separable parts (steps that would edit different
  files) is cut as one small shell/contract card plus one card per part, side by side — a chain card
  is only for steps that edit the SAME files one after another. The over-budget re-cut in step 13
  merges true chains only; it never folds separable parts back into one card.

## 5. Chain-card split hint (T-422, route.sh + drift.sh)
A chain card = a live card (backlog/ready/active) with 2+ `steps:` items. Its step files = every
token in a step line that contains a `/` or ends in `.<1-4 letters>` (backticks stripped). The card
is SPLITTABLE when at least two steps name files and no file is named by two of those steps.
```
triage [<ID…>]   after line 1 (which never changes), per splittable card in scope:
   hint: T-12's steps name separate files (a/x.sh · b/y.py) — cut it into one card per part to build side by side
drift            one ADVISORY line per splittable card (never a finding, never rc 1):
   advisory: T-12 is a chain card whose steps name separate files — split it to build side by side
```
One shared predicate function in `route.sh` (`chain_split_files <taskfile>` — prints the distinct
files space-separated, rc 0 when splittable, rc 1 otherwise); drift calls it.

## 6. Merge queue line in `speed` (T-418 step 2, admin.sh `cmd_speed`)
Replaces the single autonomy line; no gate changes (`plan_covers` is untouched).
```
autonomy: standard →
   → every merge waits for your yes, because autonomy: standard. The fix is one line: add  autonomy: trusted  to ops/CONVENTIONS.md (risk: high and RULES.tsv stay on)
any live card (ready/active/review) whose plan_covers reason starts "risk: high" or "needs:" →
   → <n> card(s) wait for a plan yes: bash ops/polaris approve --plan <slug>      # one line per slug
```

## 7. Flatline alarm (T-423, awake-hook.sh + pulse.sh)
New key `flatline_minutes` (default 10; `0` = off; repo CONVENTIONS or machine prefs, like
`stall_minutes`). In `_ah_run` (the keep-awake pass, armed or not): when the repo has ≥1 card in
`active/`, no rc-less job under `.polaris/bg/`, and its newest session beat (transcript or subagent
`.jsonl` mtime, the same `AH_RB` value) is ≥ `flatline_minutes` old → write
`.polaris/run/flatline` (`<now>\t<beat>\tno output for <m> min with <k> card(s) active`) and fire
`bash ops/polaris notify-gate stall` ONCE. It fires again only after a newer beat than the one
recorded (the file is rewritten on the next flatline). The existing `stalled` path is unchanged.
`pulse --brief` prints `flatline: no output for <age> with <k> card(s) active — the owner was told`
while the file's beat equals the current newest beat; otherwise nothing new.

## 8. Wiring (T-424)
`kit/ops/polaris` help: `speed [--plan <slug> [<draft.md>…] | --session [<title|path>]]` with one
line on what `--session` reports, and `fleet` gains `--cap`. `KEYS.tsv`: the `autolaunch_max` row
names `max`; `flatline_minutes` row lands with T-423. Re-pin `cli-help`, `api-kit`, `lib-census`.

## Executable check
- `ops/tests/session-speed.cmd` (T-418) — runs the script on a fixture transcript + helper, with and
  without `--expect`; listed in the same card's verify (step 2 runs it).
- `ops/tests/lane-cap.cmd` (T-420) · `ops/tests/chain-hint.cmd` (T-422) · `ops/tests/flatline.cmd`
  (T-423) · `ops/tests/speed-session.cmd` (T-418).

## Invariants
- Every new command is read-only except the flatline marker + notify; nothing spends a token idle.
- No default changes for an existing install: `autolaunch_max` stays 5 unless set to `max`.
- Python stdlib only; never `pip`. Every golden hermetic (fixture dirs under `mktemp -d`).

## Changelog
- v1 2026-12-07: created for T-418, T-420..T-424 (plan arc-speed; T-419 folded into T-418 as its step 2 at the over-budget re-cut)
