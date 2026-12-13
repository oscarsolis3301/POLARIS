# CONTRACT: faster-lanes — faster plans and lanes            (v1 — 2026-12-12)
Owned by the Planner. Builders code against this and never invent beyond it.
Append-only once any dependent task is claimed: breaking changes = new `## v2` section + a migration task.
Plan slug: `faster-lanes` (POLARIS 7.4.0, wave 3). Evidence: `docs/spikes/fast-runs.md`, "Start here"
rows 2 and 8 and part 5. Builds on `ops/contracts/approve-once.md` (wave 1) and
`ops/contracts/review-gate.md` (wave 2); changes nothing either of them pins.

## Purpose
The plan's finish time is set by its longest chain, so the planner sees that chain; the board
refuses or flags the plan shapes that cost lanes; a card owns what its change breaks elsewhere; a
long wait is one command; and the job-watcher helper (reported 0 times in 3 tries) is gone.

## § 0 Rules for every card of this plan
- Kit source is under `kit/`. Never edit the installed copy under `ops/lib/`, `ops/hooks/`,
  `ops/roles/`, `ops/*.md`, `ops/polaris` or `.claude/` (RULES forbids it; the release install
  refreshes them).
- No new top-level command, nothing added to `_NARROW_VERBS`, no new settings key. New behaviour is a
  flag or a check inside a command that already exists. An update from 7.3.1 prints no "needs you".
- Every new shell function is `_`-prefixed; no markdown heading is added, removed or renamed in any
  kit file (api-kit and lib-census pin headings and public functions).
- Every printed line in this contract is exact, byte for byte, except the `<placeholders>`.
- A card that changes a printed line, a settings row or a doc line owns the goldens and self-tests
  that pin it (they are on its `files_owned`). A re-pinned golden says why in its `.cmd` header
  comment: `# 7.4.0 faster-lanes: <what changed>`. Each card's own new golden is its alone.
- If in your first minutes you find you need a file the card does not own: stop and hand back
  `NEEDS PATH <path>`. Never work around an ownership or rules refusal.
- Write every `verify:` line unquoted.

## § 1 The card map — `speed --plan <slug> [<draft.md>…]` (T-461, `kit/ops/lib/admin.sh` `_speed_plan`)
After every line `speed --plan` prints today (the `projected:` line and, when over target, the
re-cut line), on every rc 0 path, it prints:
```
card map:
  <card> · <n> pts · starts at once
  <card> · <n> pts · after <dep> (<mark>[, <where>])[, <dep> (<mark>[, <where>])…]
longest chain: <card> → <card> → … (<k> cards)
```
- Cards: the same card set `speed --plan` already prices, board cards by ID (LC_ALL=C), then each
  draft in the order given. `<card>` is the card's ID; a draft with no `id:` (or `XXX-000`) is
  labelled by its file name (e.g. `wizard.md`), as `preflight --covers` labels drafts.
- `<n> pts`: the card's `points:` as written (`?` when unset).
- One `after` entry per `depends_on` id, in the order listed.
  - `<mark>` is `same-files` when any `files_owned` pattern of the card and any of the dependency
    overlap (`pat_overlap`, either direction), else `contract-only`.
  - `<where>` is absent when the dependency is a card of this plan; `done` when it is in `done/`;
    `plan <slug>` (or `plan none`) when it is an open card of another plan.
  - A dependency no column holds prints `<dep> (not found)` and nothing else.
- `longest chain:` the longest path, counted in cards, through `depends_on` among this plan's cards
  and every open (not `done/`) card they reach, transitively; written dependency-first. Ties → the
  path whose cards' IDs compare first, card by card (LC_ALL=C). A card in a dependency cycle is left
  out (drift reports cycles). One card → `longest chain: T-1 (1 card)`.
- Read-only, rc unchanged. `unknown-slug` (rc 1) prints no map.
Example:
```
card map:
  T-1 · 3 pts · starts at once
  T-2 · 2 pts · after T-1 (same-files)
  T-3 · 1 pts · after T-1 (contract-only), T-90 (same-files, plan other)
longest chain: T-90 → T-3 (2 cards)
```
(ties between `T-1 → T-2` and `T-90 → T-3`: `T-1` compares before `T-90`, so the example's real
output is `longest chain: T-1 → T-2 (2 cards)`; the builder's golden pins the tie rule.)

## § 2 `drift` (T-460, `kit/ops/lib/drift.sh` `cmd_drift`)
Open card = a card in `backlog/`, `ready/`, `active/` or `review/`. Order of lines: the dependent (or
first) card by column order backlog, ready, active, review, then glob order inside a column.
- **2.1 Dependency with no shared file — advisory** (printed with `note`; never counted, never red
  under `--strict`, `qa` or `finish`). For each open card whose `depends_on` names another open card
  and no `files_owned` pattern pair of the two overlaps (`pat_overlap`):
  `   advisory: DEPENDENCY, NO SHARED FILE: <ID> depends_on <DEP> — if it waits only on a data shape, put that shape on the contract and drop the dependency`
- **2.2 Shared test file — advisory** (same class). For each pair of open cards A, B (A first) where an
  entry E of A and an entry F of B overlap (`pat_overlap`) and E or F is a test path:
  `   advisory: SHARED TEST FILE: <A> and <B> both own <E> — give each card its own test file`
  One line per pair, the first such E only. A test path matches one of: `ops/tests/*`, `tests/*`,
  `*/tests/*`, `test/*`, `*/test/*`, `test_*`, `*/test_*`, `*_test.*`, `*.test.*`, `*.spec.*`.
- **2.3 Quoted `verify:` line — READY GATE finding** (counted, like every READY GATE finding), for each
  card in `ready/`: `READY GATE: <ID> verify: line <n> is quoted — write it unquoted: <inner>`
  A verify item (as `fm_list verify` returns it) is quoted when it is at least 2 characters long and
  its first and last characters are the same quote, `"` or `'`. `<n>` is its 1-based place in the
  list; `<inner>` is the item without those two characters. A quote inside an item is not quoting.
  The predicate is `_verify_quoted <item>` in drift.sh: rc 0 and prints `<inner>` when quoted, else
  rc 1 and prints nothing.

## § 3 `new` (T-460, `kit/ops/lib/author.sh`)
- **3.1 Refusal.** In `_new_check`, right after the `contract:` check, each verify item goes through
  `_verify_quoted`; the first quoted one dies (rc 1, nothing written):
  `new: <arg>: verify: line <n> is quoted — write it unquoted: <inner>`
- **3.2 The reach block names what is pinned.** In `_new_reach_block` only (`_card_reach` and `pack`'s
  list are unchanged): a `test` line that names one file, `   <ID>: <path> names <name>`, gains
  ` — line <l>: <text>`, where `<l>` is the first line of `<path>` (the primary checkout's working
  tree) that holds `<name>` as a fixed string, and `<text>` is that line with leading and trailing
  blanks removed, each TAB as one space, cut to 80 characters with `…` added when cut. Unreadable
  file or no match → the line is unchanged. `uses` lines and `<k> test files` lines are unchanged.
  When the block printed anything, one more stderr line follows it:
  `   resolve each one: re-cut the card to own the file, or write in the card's Notes why it stays off`

## § 4 `handoff` refuses while old words remain (T-462, `kit/ops/lib/builder.sh` `cmd_handoff`)
Runs after `check_rules` and before the verify commands; a refusal is rc 1 on stderr before any
board write, so the card stays in `active/`.
- **Old words.** From `git diff <merge-base of feat/<ID> and $BASE>..HEAD`, for each changed file F
  that is not under the goldens folder (`ops/tests/`) and not under `kit/ops/lib/selftest/`:
  - F ends in `.md`: each removed line, trimmed, with a leading `- `, `* `, `> ` or run of `#` and one
    blank removed; kept when 24 characters or more.
  - F ends in `.tsv`: each removed row whose first TAB field (3 characters or more) starts no row of
    the new F; the phrase is `<field>:` (the CONVENTIONS spelling of a setting key).
  - any other F: each removed line holding `printf`, `say`, `note`, `die`, `finding`, `echo`, `warn` or
    `print(`; every literal between matching `"…"` or `'…'` on it, split at printf conversions (`%s`
    `%d` `%b` `%%` and the like) and at `$name`, `${…}` and `$(…)`; each piece trimmed and kept when
    16 characters or more with at least one blank.
  - A phrase still present in the new F, or present in any added line of the diff, moved — dropped.
  - At most the first 40 phrases in diff order are searched; more adds one line before the advice:
    `   (searched the first 40 of <n> changed phrases)`
- **Where.** `git grep -n -F -e <phrase>` over the tracked files at HEAD, minus: files the card owns,
  the card's own `contract:` file, `ops/board/`, `docs/`, `.polaris/`, `CHANGELOG.md`; and, in the
  kit's own project (`kit/ops/polaris` exists), everything under `ops/` except `ops/tests/` and
  `ops/contracts/`. A phrase is passed only after `-e`, never as an option or a pattern.
- **Refusal.** Each hit file once, at its first hit, in path order (LC_ALL=C):
```
⛔ handoff <ID>: old words this card changed are still in files it does not own:
   <path>:<line> — <phrase, cut to 60 characters with … when cut>
   own each one (hand back: NEEDS PATH <path>) or keep it on purpose: bash ops/polaris handoff <ID> --ack-old "<path>: <why it keeps the old words>"
```
- **`--ack-old "<path>: <why>"`** (repeatable, new flag of `handoff`). A listed path with an ack is no
  longer a refusal. Malformed (no `: `, empty path or why) → die
  `--ack-old needs "<path>: <why>" — <usage line>`. Each ack used prints on stdout and is appended to
  the card's `## Notes` when it moves to `review/`: `old words kept: <path> — <why>`. An ack whose
  path was not listed is ignored silently.
- No phrase or no hit → nothing printed.

## § 5 A new command must be decided (T-462, `cmd_handoff`, `kit/ops/bootstrap.py`)
- `kit/ops/bootstrap.py` gains, directly after `_NARROW_VERBS`, the tuple
  `_NARROW_EXCLUDED = ("bg", "watch", "approve", "unblock", "uninstall", "reap", "step")` with a
  comment: the dispatched verbs deliberately not pre-approved (each one's why is in the comment
  above `_NARROW_VERBS`); a new verb goes in one of the two tuples. Data only: no setup code reads
  it, `_NARROW_VERBS` and `PERMS` are byte-identical, `--setup` writes byte-identical settings.
- `ops/tests/setup-narrow.cmd` reads its exclusions from `_NARROW_EXCLUDED` (in place of its
  hard-coded `case`); `ops/tests/setup-narrow.expected` is unchanged byte for byte.
- `handoff`: when the diff touches `kit/ops/polaris` and HEAD has `kit/ops/bootstrap.py`, the
  dispatch arms (`grep -oE '^  [a-z][a-z-]*\)'`, the setup-narrow rule) at HEAD minus those at the
  merge base are the new commands. Each must be listed in HEAD's `_NARROW_VERBS` (an entry equal to
  it, or starting with it and a blank) or in `_NARROW_EXCLUDED`; the first that is not refuses (rc 1,
  stderr, before any board write):
  `⛔ handoff <ID>: kit/ops/polaris dispatches a new command '<verb>' — kit/ops/bootstrap.py must name it in _NARROW_VERBS (pre-approved) or _NARROW_EXCLUDED (not pre-approved), with the why in the comment above them`
- `kit/ops/polaris` help: the `handoff` usage gains `[--ack-old "<path>: <why>"]`; the `watch` help
  line's tail becomes `running → ONE line: still running — bash ops/polaris bg wait <n>`.

## § 6 One collect command (T-464, `kit/ops/lib/bg.sh` `bg_wait`, `kit/ops/lib/progress.sh`)
- `bg wait <name>` with no flag waits until a verdict or **540 s** (was 300): 540 is the harness's
  600 s tool cap less a 60 s margin; callers give the call the tool's longest timeout. At 540 s it
  prints today's line, rc 2: `still running — bash ops/polaris bg wait <name>`.
- `POLARIS_BG_WAIT_MAX` (environment, digits only; anything else ignored) replaces the 540 default —
  for goldens, so no test waits 540 s. Not a settings key.
- `--max <s>` and `--done` are unchanged; every verdict line and exit code is unchanged.
- `watch`'s still-running line drops its suffix: `still running — bash ops/polaris bg wait <n>`
  (watch's own 150 s wait is unchanged).

## § 7 The job-watcher helper is dropped (T-465; heal line T-461)
- Delete `kit/.claude/agents/polaris-runner.md`.
- `kit/ops/install.sh`: before the agents copy loop, `rm -f "$TARGET/.claude/agents/polaris-runner.md"`
  — that exact path only (the agent the kit no longer ships), silent; other agent files untouched.
- `kit/ops/hooks/model-guard.sh`: the runner allowances go (`MG_RUN_RE`, the spawn door "1a", the
  rule-5 hole). A spawn or call naming `polaris-runner` on Haiku is refused exactly as any Haiku
  spawn is today. No allowance is added.
- `kit/ops/lib/route.sh` `route --role RUNNER`: every line before today's `model:` line is unchanged;
  then exactly one line, and no `model:`, `agent:` or `runner off` line:
  `   collect: bash ops/polaris bg wait <name> — one call, it repeats its own wait (give it the tool's longest timeout)`
  `runner` and `model_runner` are no longer read by route.
- `kit/ops/KEYS.tsv`: rows `runner` and `model_runner` keep every column except the description,
  which becomes exactly: `runner` → `retired in 7.4.0 — no longer read; a long wait is one bg wait call that repeats its own wait`;
  `model_runner` → `retired in 7.4.0 — no longer read; the kit ships no job runner and Haiku runs nowhere`.
- `kit/ops/hooks/handover-hook.sh`: the two collect texts drop their `--max` argument:
  `Your job <n> is still running: bash ops/polaris bg wait <n> (repeat while rc 2).` and the landing
  tail's `bash ops/polaris bg wait <job> (repeat while rc 2), then …` (its tail unchanged).
- Goldens: `ops/tests/runner-path.*` is deleted (`needs: [delete]`), replaced by
  `ops/tests/collect-one.*` (route's RUNNER lines; model-guard refuses a `polaris-runner` Haiku spawn;
  no `polaris-runner.md` under `kit/.claude/agents/`; install removes a stale one and copies the
  kit's other agent files). Re-pinned: `route-tier`, `model-guard-v2`, `handover-stop`, `update-arms`.
- **Heal (T-461, `kit/ops/lib/admin.sh`).** The model line heal writes becomes exactly
  `- **Size every helper** — pass the model and effort `route` prints on each spawn; Haiku never runs, and Fable runs only when the owner picks it.`
  Heal rewrites today's exact whole line (`…Haiku runs only the kit's job runner, and Fable runs only
  when the owner picks it.`) to it, as it already rewrites the older ones (same exact-whole-line
  rule, first one found, line ending kept); a repo that never had the section receives the new line.
- **The kit's agent lists (T-461, `kit/ops/lib/admin.sh`; coordinator's addition 2026-12-12).** In
  `_kit_footprint_paths` the entry `.claude/agents/polaris-runner.md` becomes
  `.claude/agents/polaris-reviewer.md` (wave 2's T-452 adds that file to the kit). In uninstall the
  line `rm -f "$PRIMARY/.claude/agents/polaris-runner.md"` becomes
  `rm -f "$PRIMARY/.claude/agents/polaris-reviewer.md"` with a comment naming it as ours; the
  following `rmdir` is unchanged. A stale runner file in an older install is removed by the install
  step above at its next update. `ops/tests/update-pending.cmd`'s footprint mirror changes the same
  way. New golden `agent-lists`: one case per list (the footprint names the reviewer file and not the
  runner; uninstall removes the reviewer file and leaves another agent file in place).
- **Kept on purpose:** `core.sh`
  `_model_runner_ok` and the `prefs.sh` comment (unused after T-465; an IDEAS line, not this plan);
  history (`CHANGELOG.md`, `docs/`, `ops/contracts/`); installed copies (the release install
  replaces them); `ops/MAP.md` (T-465's `map_delta`).

## § 8 The plan gate shows the two settings a run cannot change (T-463, `kit/ops/lib/pulse.sh` `_covers_list`)
`preflight <slug> --covers` prints, after its last `- ` line (the nothing line included), always:
```
- autonomy: <cfg autonomy trusted> — fixed for this run; autonomy: standard in ops/CONVENTIONS.md brings the stops back
- lane cap: <lane_cap> lanes at once — fixed for this run (autolaunch_max: in ops/CONVENTIONS.md)
```
`<lane_cap>` is `lane_cap` (observe.sh), the number `fleet --cap` prints. Read-only, rc 0.

## § 9 Role wording (T-466: PLANNER.md, CONDUCTOR.md · T-467: BUILDER.md, SOLO.md, INTEGRATOR.md, PROTOCOL.md)
Edit prose inside existing sections; add no heading. Each sentence below appears verbatim.
- **Long waits (every one of the six files):** each `bg run` + chunked `bg wait --max 120` (or
  `--max 540`) instruction becomes `bg run` + one `bg wait <name>` call with the tool's longest
  timeout; rc 2 → call it again. No file of the six still says `--max 120`, `--max 540`,
  `polaris-runner` or `route --role RUNNER`.
- **T-466 CONDUCTOR.md:**
  - `Release the first wave as soon as its cards are filed; plan the rest beside it.`
  - `A builder that landed a card is continued into the next card of its chain — resume the same agent, never a fresh spawn.`
  - Every spawn brief the file gives ends with: `Deliver your report before your turns run out, and name any job still running.`
  - `The plan gate shows preflight <slug> --covers whole, including its autonomy and lane cap lines — the two settings a run cannot change later.`
  - The job-runner paragraph becomes: `A long wait is one bash ops/polaris bg wait <name> call with the tool's longest timeout; rc 2 → call it again. No helper is spawned to wait.`
- **T-466 PLANNER.md:**
  - `Your report prints the card map from speed --plan <slug> — each card, each dependency marked same-files or contract-only, and the longest chain; finish time is set by the longest chain, not by the lane count.`
  - `A dependency that is only a data shape goes on the contract, never in depends_on.`
  - `Give every card its own test file; two open cards never own the same test file (drift advises when they do).`
  - `Resolve every line of new's "files that touch these cards' files" block: own the file on the card, or write in the card's Notes why it stays off. A golden or self-test that pins a line, a settings row or a printed word your card changes is the card's to own.`
  - `Before planning work that hardens a feature, ask whether the feature is staying, and offer switching it off instead.`
  - `Conductor-entered with more than one wave: file wave 1's cards as soon as they are carved — the conductor releases them while you plan the rest.`
- **T-467 BUILDER.md** (SOLO.md and INTEGRATOR.md take the same two where they describe handoff):
  - `Changed or removed a printed line, a setting key or a doc line? Search the repo for the old words before handoff — handoff refuses while a file you do not own still holds them: own it, hand back NEEDS PATH naming it, or keep it on purpose with handoff --ack-old "<path>: <why>".`
  - `Added a command to the CLI? Name it in kit/ops/bootstrap.py — _NARROW_VERBS or _NARROW_EXCLUDED — or handoff refuses.`
- **T-467 PROTOCOL.md § LONG COMMANDS:** the runner rows of the wait table become one row:
  `| any session, a wait over a minute | one bg wait <name> call with the tool's longest timeout (600000 ms); rc 2 → call it again |`.
  The voice rows (pinned by plain-voice) are untouched.

## Executable checks
| Card | Its own golden (new) | Re-pinned / surface goldens it owns |
|---|---|---|
| T-460 | `drift-lanes` | `drift-deps`, `new-task` (surface of author.sh), `pack-named-tests` |
| T-461 | `card-map`, `agent-lists` | `speed-plan`, `heal-model-line`, `heal-design`, `update-pending` |
| T-462 | `handoff-words` | `cli-help`, `setup-narrow` (.cmd only) |
| T-463 | `covers-settings` | `approve-once-list`, `pulse-run` (surface of pulse.sh) |
| T-464 | `bg-collect` | `beat-watch` (surface of progress.sh) |
| T-465 | `collect-one` | `route-tier`, `model-guard-v2` (surface), `handover-stop`, `update-arms`; deletes `runner-path` |
| T-466 | `role-wording-plan` | — |
| T-467 | `role-wording-build` | — |

## Invariants
- Advisories never change an exit code; the only new refusals are § 2.3, § 3.1, § 4 and § 5.
- § 4 and § 5 can only refuse a handoff; they never widen ownership, rules, the review gate or
  pre-approval, and never run or source the text they search.
- Every `depends_on` here is same-files except one: T-461 → T-452 (wave 2 creates
  `kit/.claude/agents/polaris-reviewer.md`, which T-461's lists and golden name; asked for by the
  coordinator so the lists never name a file the kit does not ship yet). drift § 2.1 will advise on
  it while both are open; that advisory is expected and stays.
  Contract-only seams (no `depends_on`): T-466 and T-467 describe what T-461, T-462, T-463, T-464 and
  T-465 build, exactly as pinned above.

## Changelog
- v1 2026-12-12: created for T-460 – T-467 (plan `faster-lanes`, 7.4.0 wave 3).
