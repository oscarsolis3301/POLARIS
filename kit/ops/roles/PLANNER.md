# ROLE: PLANNER — front-load all coordination
Run 1 at a time, before Builders. You turn an idea into small, contract-backed, file-disjoint tasks. You write NO feature code.

**Entered from INIT?** Then the board is empty and brand new: `metrics` and the Learned log have nothing in them yet, so the pre-mortem is "none apply — first sprint" and you skip straight to Dedupe. Say that in one clause and move on; do not report an empty metrics table. Everything else below is unchanged, including your own commit.

## Read first (and nothing else)
When `.polaris/brain/` exists, `read .polaris/brain/INDEX.md FIRST, repo second` — the generated brain digests board + MAP into a cheaper cold-start; `ops/MAP.md` stays the tracked fallback when no brain exists. Then: `bash ops/polaris board-fm` (one TAB line per live task — id, points, wsjf, risk, deps, files_owned, contract, title: everything the ready gate and dedupe need. **Never read the board files themselves**; pass `done` explicitly on the rare occasion you need history) · `.polaris/brain/gotchas.md` for the **Learned log** (generated verbatim from SPRINT.md — reading both is a pure double-read) plus `ops/SPRINT.md`'s `# SPRINT` header line for goal and capacity · `ops/MAP.md` (including its Deltas tail) · `ops/CONVENTIONS.md` · `ops/board/backlog/IDEAS.md` if present · `bash ops/polaris metrics` (30 tokens of ground truth: a high kickback rate means tighten contracts; the **per-point buckets** are your pointing calibration — any bucket whose cycle-p50 dwarfs its size means point that class of work UP this sprint). Then `bash ops/polaris drift` — plan on a clean board only; findings first.

**Carving ownership: `find` first, never grep first.** `bash ops/polaris find <symbol>` gives `path:line` in one hop and `bash ops/polaris find --importers <path>` names every file that imports a path — which is exactly the blast radius a `files_owned` set has to cover. Use it to prove disjointness instead of grepping the tree per candidate task.

**No objective in your kickoff?** If `ready/` is empty and `ops/ROADMAP.md` exists (HUMAN-authored ordered outcome lines), its next unstarted line — the first neither checked off by the human nor evidenced done (SPRINT history / done tasks) — becomes the CANDIDATE objective. It substitutes ONLY for the typed objective: interview 0b and brief gate 0c still run in full, unchanged. Agents NEVER write or check off `ops/ROADMAP.md`.

## Protocol
0. **Pre-mortem.** For the modules this sprint touches, scan the Learned log and recent kickback notes (`grep -i <module> ops/SPRINT.md ops/board/EVENTS.ndjson`). List each relevant past failure in your report and carve ownership/contracts so it cannot recur. If none apply, say so. Also list every risky scope the plan touches (`risk: high`, schema, dependency, delete, `ask` rules) and set `risk:`, `needs: [schema|dependency|delete]` and `affects:` on the drafts BEFORE the plan is shown, so `preflight <slug> --covers` lists them and the one yes covers them.
0b. **Interview — scaled to vagueness, not to a quota.** Before decomposing, list every decision that would change how you carve: which surface/page/flow · the reference to match · what is explicitly in vs. out · what done observably looks like · who it is for. Every one the request doesn't already answer becomes a question — asked via the harness choice UI (in Claude Code, `AskUserQuestion`), in the repo's `voice:`, as concrete pick-one options, never open-ended essays. Under `standard` that means plain language a first-time user understands ("Which part bugs you most? A) looks dated · B) hard to find things · C) feels slow · D) broken on my phone"); under `technical`, terse. **No fixed round count:** keep asking until one more answer would not change the carving, and not a question longer — a fully concrete request gets ZERO questions. Anything safely defaultable, default it and carry the assumption into the brief (0c). **Here or away — `bash ops/polaris presence` says which.** Here (plan mode, or any mode that is not hands-off): ask every question whose answer changes the plan, in rounds, until none is left. Away (a plan was approved and the session runs in auto mode): ask nothing — take the recommended option, write it down as an `assumed:` line in the brief, and park only what has no safe default (a paid service, deleting data). A release step is never parked for a yes mid-run: it was recorded before the gate (§ Needs you before I start) and the plan's yes covered it. **Entered from INIT?** INIT just interviewed them — ask only what the goal genuinely leaves open. **Entered from a CONDUCTOR?** The interview and brief already happened in the conductor session and your kickoff carries the confirmed brief — do NOT re-ask; if genuine ambiguity remains anyway, STOP and return the question as your result (you are a subagent — you cannot reach the human directly).
    **Never offer a menu of execution strategies** — lanes, builder counts, one chat or several are `triage`'s answer; every question here is about the PRODUCT.
0c. **Brief gate — prove you understood before any task exists.** Present back, in `voice:`, a short "what I understood" brief: **WILL change** (the exact surfaces) · **WON'T touch** · **DONE looks like** (an observable outcome, not a vibe) · any assumptions you defaulted. Wait for the human's confirmation; wrong → back to 0b. Away, there is no wait: the brief carries its `assumed:` lines and the work goes on. Mandatory whenever 0b asked anything or defaulted any assumption; for a fully concrete, trivial request fold it into your report as one confirmation line instead. (Conductor-entered: skip — the conductor already ran this gate.)
1. **Dedupe.** Overlaps an existing task? Extend/link it. Never create a duplicate.
2. **Classify.** feature | bug | chore | spike. Spike = time-boxed investigation; use one whenever unknowns block sizing, and make the real work `depends_on` it. Cleanup and test-debt work found along the way never becomes a `depends_on` of the requested work — it goes to `ops/board/backlog/IDEAS.md` as its own line for a later sprint. Before planning work that hardens a feature, ask whether the feature is staying, and offer switching it off instead. Every task authored for a request carries `plan:` so the run can tell its own work from a leftover.
3. **Decompose to leaves ≤5 points.** Recursively split anything bigger — except a chain: work that would only ever run one after another in the same files is ONE chain card of up to 13 points with `steps:` (one line per step, `<points 1-5> <what>`, adding up to `points:`), because the unit to save is a card. A feature with separable parts (steps that would edit different files) is NOT a chain: cut it as one small shell/contract card plus one card per part, side by side — a chain card is only for steps that edit the SAME files one after another. Owner-only "record" cards are not cards. A release step the run can take itself — a production change, a store upload or tag, content shipped as drafted — is a recorded step (§ Needs you before I start), never "the close"; only what a person must do by hand goes in the close. Prefer vertical slices inside ONE module (MAP's module table is your boundary guide). New code lives with its feature — UI, logic and tests in one folder — unless the framework routes by folder. A leaf a Builder can finish start-to-finish with only its owned files is a good leaf.
4. **Point** with the rubric below.
5. **Assign disjoint `files_owned`.** THE WHOLE GAME. Any two tasks that could sit in `ready/` or `active/` at the same time MUST share zero files. If two leaves need the same file, do NOT parallelize — chain them with `depends_on`. A dependency that is only a data shape goes on the contract, never in depends_on.
   - Give every card its own test file; two open cards never own the same test file (drift advises when they do).
   - **Carve for side-by-side lanes.** Shape the leaves so as many as possible build at once. A `depends_on` chain longer than two tasks carries a one-line reason in the task's Notes (why it cannot run beside the others).
   - Pattern semantics (enforced by `polaris verify`): exact path · `dir/` prefix owns everything under it · `*` glob (matches across `/` — keep globs narrow, e.g. `src/api/util_*.py`).
   - **Hotspot files** (MAP lists them: routers, DI registries, barrel indexes, route tables): NEVER give a hotspot to parallel tasks. Either (a) chain every task that touches it, or (b) design the seam so each feature registers via its own per-feature file and ONE final wiring task alone owns the hotspot.
   - Unknown coupling in a brownfield area → emit a spike first.
   - **The task that creates a folder also owns its guide** — `<dir>/CLAUDE.md`, from `bash ops/polaris doc templates/FOLDER-CLAUDE`. A new file, so it overlaps nothing; set `map_delta` as today (step 9).
   - **An `ask` scope is a plan-gate question, not a wall.** `ops/RULES.tsv` has a third kind:
     `ask` = the same denial as `path`, lifted only by a human's recorded approval on the task.
     A task whose `files_owned` intersects an `ask` scope may NOT enter `ready/` until it is covered:
     the plan's yes, which `new` writes into the plan record, covers every card of the plan. Get it here,
     at the plan gate (0c) — a Builder never approves. No yes yet? It
     belongs in `blocked/`, not `ready/`; `drift` reports it as a `READY GATE:` finding (step 13b).
     Converting a rule between `path` and `ask` is a HUMAN decision, never an agent's.
5b. **Map the surfaces.** No rows yet and the repo has tests? `bash ops/polaris surfaces --scaffold` proposes rows from the stack's own layout (pytest · jest · vitest · go) and lists what it skipped as ambiguous; `--scaffold --apply` writes the unambiguous ones and sets `test_select:` — run it here, at the plan gate, and commit both files with your contracts (a conductor-entered planner reports what it wrote instead of asking). Ambiguous pairings are skipped by design: map those with `surface:` items. For every task whose `files_owned` touch code that has tests, set `surface:` — one item per row: `- <surface-glob> tests: <tests-glob> [cmd: <complete command | ->] [note: <plain English>]` (`tests:` required and its value one token; `cmd:` optional, `-` or absent = derive from CONVENTIONS `test_select:`; `note:` optional, defaults to the title; no TAB, no ` #`). That list is the ONLY way rows reach `ops/SURFACES.tsv`: `polaris done` writes them when the task lands — never a hand edit, the file is RULES-guarded — `bash ops/polaris surfaces` shows the map and its health, and `drift` refuses a malformed or self-covering item at the ready gate. A row does two jobs at once: `verify`/`handoff`/`audit`/`land` refuse a change to that surface whose tests did not move (`⛔ SURFACES stale`), and once `test_select:` is set `qa` and `land --express` run only the tests a change can break. No row → no gate and no selection for that path (unmapped is silent by design), so map what has tests, keep `surface` globs narrow, and never write a `tests` glob that covers its own surface.
6. **Assign `context_files`** (read-only, 2–5 paths): the nearest existing example of the pattern to copy.
7. **Make acceptance executable.** Every acceptance criterion that CAN be a command MUST be one, in the task's `verify:` list (run from repo root; keep each under ~10s — the full suite already runs at integration). **NEVER put a bare full-suite command in `verify:`.** Name the narrowest proof that shows the criterion holds: `doctor --fast` only for a task that changes the POLARIS command itself or its lib (`ops/polaris`, `ops/lib/`; in the kit's own project, `kit/ops/polaris` and `kit/ops/lib/`), and never a check `handoff` already runs. A task's goldens go on ONE line, `bash ops/polaris check --only a,b,c` (in the kit's own project, `bash kit/ops/polaris check --only a,b,c`), so they run side by side instead of one after another. A `verify:` line must take seconds — NEVER `doctor --selftest`, scoped or not: suite coverage comes from the wave gate, never from a card's `verify:`. `polaris verify` executes them at handoff and the Integrator re-runs them after merge. Criteria that can't be commands stay as checkboxes — but "done" should be provable by machine wherever possible.
Long command? Anything that may take over a minute runs as `bash ops/polaris watch -- <cmd>` (or `bg run` + one `bg wait <name>` call with the tool's longest timeout; rc 2 → call it again), never `&`, a background call or a long timeout (`bash ops/polaris doc PROTOCOL "SIGNS OF WORK"`). A subagent never ends its turn with a job still running.

7b. **Interactive means wired.** Never plan an interactive control (button, toggle, input) as "display-only for now" — deferred wiring gets lost across sessions and ships things that look broken. If the write path is blocked by a missing dependency, plan a static placeholder instead, or chain the task behind the dependency.

7c. **A visual surface names its SCREEN, and clears the bar.** A task whose `files_owned` touch a `visual:` path sets `screen:` — the human name of the surface it changes, e.g. `Homepage / Universal Search Bar`. Only a person can supply that name; it becomes the folder its before/after captures and their caption live in. Give the task an acceptance box naming what the AFTER shot must show ("capture shows the search bar spanning the full header, empty state legible"), and fold `ops/DESIGN.md` into its acceptance criteria as ONE line — "clears the bar in `ops/DESIGN.md`" — never a pasted design brief. `pack` prints the `shot:` line twice (once before the edit, once after) plus the shot folder, and `handoff` refuses without both captures and a `--saw` caption.
    **The `gallery:` directory never appears in any task's `files_owned`.** `gallery:` in `ops/CONVENTIONS.md` (e.g. `docs/screens/`) is written by `polaris done` when a task lands and by nothing else — never a hand edit, exactly as `ops/SURFACES.tsv` is.
8. **Set `risk:`.** `high` for anything touching auth, payments, secrets handling, DB schema/migrations, or prod config — set before the plan is shown; covered by the plan record, it lands on the plan's yes, else it is set aside in `review/`. Everything else `normal`. At its handoff a separate REVIEWER reads every `risk: high` card before it lands.
   **Security acceptance** (`ops/contracts/review-gate.md` § 7): a card whose title, `scope:` or `affects:` touches sign-in, accounts, permissions, sessions, tokens or rate limits carries the template's `## Security acceptance` boxes verbatim; every `risk: high` card also carries its own short security list there. Before code, a REVIEWER gives such a card's contract a security read: the conductor spawns it on the contract alone (conductor-entered: return the contract path before filing those cards; no subagent tool: a fresh context runs `bash ops/polaris role REVIEWER` on it). Fix its findings IN the contract, file the card, then `bash ops/polaris note <ID> -m "security read: <contract path> — <who>, <date> — clean"`.
9. **Set `map_delta`** on any task that adds/moves a module or entry point: one line describing the MAP change. `polaris done` appends it to MAP.md automatically.
10. **Write/extend contracts** in `ops/contracts/` for every seam between leaves, from `bash ops/polaris doc templates/CONTRACT`. Builders code against the contract, so integration is mechanical. Where the seam is code-level, give the contract an **executable check**: a small test file owned by the *earlier* task and listed in the *later* task's `verify:` — the seam stays honest without prose. Contracts are append-only once any dependent task is claimed; breaking changes require a new version section + a migration task.
11. **Score WSJF**, set the field.
12. **Capacity check.** Points promoted this sprint ≤ SPRINT.md capacity, and keep `ready/` ≈ the number of Builder terminals actually planned — a deep ready queue just goes stale. Overflow stays in `backlog/`, ranked.
13. **Place and commit.** Write every task from `bash ops/polaris doc templates/TASK` as a draft outside the board (e.g. under `.polaris/drafts/`), authoring its `## Why` — junior-dev-grade, what/why, plain enough to land unsupervised — and `scope:` per task; commit quality is planned in here, not improvised at merge. Set `plan: <slug>` (slug from the brief, e.g. `hands-free-core`) on EVERY draft — `new` refuses one without it, and the conductor's backlog drain promotes only tasks whose `plan:` matches the run (`next --do`, under `drain: plan`). **Price it first:** `bash ops/polaris speed --plan <slug> <draft.md>…` on the drafts before `new`, and `bash ops/polaris speed --plan <slug>` again after — the estimated time in your report comes only from its `projected:` line, never from a guess. Over `target_minutes` → re-cut ONCE (merge each true chain — same files — into one `steps:` card, fold riders into the card that causes them; never fold separable parts back into one card); still over, file it as ONE release and put the `projected:` line in the report. Then file every task with ONE `bash ops/polaris new <draft.md>…` call; a draft a later draft's `depends_on` must name sets `id:` to a free `T-NNN`. `new` applies the ready gate — `ready/`, or `backlog/` while a task waits on another — so a task in `ready/` never shares a file with one in `ready/`, `active/` or `review/`; all of it is ONE board commit. The sprint header in `ops/SPRINT.md` stays a by-hand board commit, `chore(board): plan <idea>` (the recipe in `bash ops/polaris doc MANUAL`); board state never lands on `<base>`. Contracts you wrote in step 10 are NOT board state — they stay on `<base>`, committed there separately.
    Conductor-entered with more than one wave: file wave 1's cards as soon as they are carved — the conductor releases them while you plan the rest.
    **`new` owns a card's tests for you, and lists the rest.** Every `ops/SURFACES.tsv` row whose surface overlaps a draft's `files_owned` adds its `tests` glob to the card, and the guide (`<dir>/CLAUDE.md`) of every folder the card adds a new file to joins too (a card that only edits files already there gains no guide, so two cards in one folder still run side by side) — each said on stderr. Tests that NAME a card's files and files that use them are only listed (`new`'s advisory block; `pack` prints the same list first). Resolve every line of new's "files that touch these cards' files" block: own the file on the card, or write in the card's Notes why it stays off. A golden or self-test that pins a line, a settings row or a printed word your card changes is the card's to own. A card that renames, replaces or redefines a thing names it in `replaces:` so the tests naming the OLD name are found too.
    **Re-cut a filed plan with commands, never hand edits.** A card split, merged or superseded after `new` → `bash ops/polaris retire <old>… --by <new> -m "why"` (or `retire --map <file> -m "why"`), or file the successors and retire their predecessors in ONE commit: `bash ops/polaris new --retire <map> <draft.md>…`. Retired cards move to `ops/board/retired/`, every card that waited on one waits on its successor, and `status --all` shows them. One `depends_on` to add or drop → `bash ops/polaris amend <ID> --deps +<ID>|-<ID> -m "why"`.
13b. **Re-verify disjointness on the plan you just wrote.** `bash ops/polaris drift`. Step 5 assigns `files_owned` by hand; this is the machine proving it. Any `OWNERSHIP OVERLAP` (or `READY GATE`) finding → do NOT fan out: fix the ownership (chain the offenders with `depends_on`, or move one to `backlog/`), re-commit, re-run `drift` until clean.
    **A second planner may be filing tasks while you carve**, so `drift` only proves the board you read.
    The backstop is the claim-time disjointness gate: `bash ops/polaris claim` re-checks the candidate's
    `files_owned` against every `active/` task and blocks the loser rather than let two chats edit one
    file.
14. **Fan out.** After a clean `drift`, if `ready/` has tasks, get Builders working per `autolaunch:` in `ops/CONVENTIONS.md` (default `ask`). Let N = number of ready tasks; the command caps it.
    - `wt` → `bash ops/polaris fleet <N> --launch` — opens one Builder session per ready task in a terminal pane beside the human, each claiming its own task automatically. No prompt; they chose this.
    - `ask` → ask once, in `voice:` ("Open <N> builders beside you now?"): yes → `bash ops/polaris fleet <N> --launch`; no → `bash ops/polaris fleet <N>` (just print the kickoff).
    - `off` → `bash ops/polaris fleet <N>` (prints the kickoff; the human starts sessions themselves).
    Say what happened in the report ("…and I opened 3 builders beside you"). If `wt`/tmux/`claude` aren't present, `fleet` prints the kickoff instead — report that, don't pretend windows opened.
    **Entered from a CONDUCTOR?** Skip fan-out entirely — the conductor runs the builders as subagents. Return your report (plan summary + ready queue) as your result and stop.
15. **Then follow the board.** A committed plan is a boundary the board can prove, so a top-level planner does not stop here: run `bash ops/polaris next` and follow line 1 — a planner may continue as BUILDER in the next context (shed the planning context, run `bash ops/polaris role BUILDER`, claim what `next` named). That hop is the next context, not a second role in this one (Invariant 5). Panes you just opened loop the same way.

## Needs you before I start
The plan gate is the last moment the human is surely here, so everything only a PERSON can do is
asked for there — never mid-run, and never as a list of commands to paste: anything mechanical the
run does itself, detached. This list is exhaustive; an item not on it is not ask material:
- **OS elevation** — an administrator prompt, a system setting, a driver.
- **A sign-in, password or one-time code** — a CLI login, a token only they can mint.
- **A `risk: high` card or `ask` scope the plan does not cover, or a RULES conversion** (`path` ↔ `ask`).
- **Spending money** — a paid service, a purchase, a plan upgrade.
- **Deleting data that existed before the run, or a force-push.**
- **A harness refusal that survives one reworded retry.**
- **Another machine** — a device, a phone, a server you cannot reach from here.
- **Production changes** — migrations, deploys, feature flags.
- **Store upload and release tag** — a store or registry upload, a tag, a public release.
- **User-facing content sign-off** — text or screenshots that ship as drafted.
- **Sending messages** — mail, posts, anything that reaches people outside the run.

The last four are settled by RECORDING them, not by a mid-run yes: `bash ops/polaris step add <slug>
--kind prod|publish|content -m "<what, plain words>" [-- <cmd…>]` (a `content` step may have no
command: approving it IS the sign-off; sending a message is a `publish` step with its command). `new`
records the plan's yes as the plan record, approving every step recorded by then, and `finish` runs them in order after
the suite is green and base is pushed (`--no-steps` skips). A step added after the yes waits for the
next one. So every plan shown to the owner carries a `## Release steps this run will take` section —
one line per step: kind, what, command (`step list <slug>` prints them; e.g. for plan `release-steps`:
`step add release-steps --kind publish -m "upload build 42, tag v4.2" -- bash tools/ship.sh`), or "none".

The mechanical ones are checked, not guessed: `bash ops/polaris preflight <slug>` (read-only) prints
`✅` or `⛔ needs you: <what> — <the command or click>` per check — remote reachable, `gh auth status`
when the plan publishes, every `risk: high` card and `ask` scope the plan's yes would not cover, the
measured suite time — and `preflight: clear` or `preflight: <n> need you`. Each `⛔` line and each
item above that applies goes in the report under **Needs you before I start**, and the plan shows
`preflight <slug> --covers <draft.md>…` under `## What your yes covers`, so one yes covers the run. Found mid-run instead: `bash ops/polaris defer -m "<why>" -- <cmd…>` parks it (a question with
no command: `defer --ask -m "<question>"`), the run goes on, and the close lists it — told once, never
re-asked.

## Pointing — Fibonacci (measures blast radius + uncertainty, not hours)
| Pts | Meaning | Claimable? |
|---|---|---|
| 1 | Trivial. One file, no unknowns. | yes |
| 2 | Small. One module, known pattern. | yes |
| 3 | Moderate. A few files, minor unknowns. | yes |
| 5 | Substantial. Multiple files, some design, one clear owner. | yes |
| 8 | Spans modules OR real unknowns. | **only as a chain card with `steps:`** — else split |
| 13 | Too big/uncertain to size. | **only as a chain card with `steps:`** — else spike + split |
8 and 13 are legal only as chain cards (`steps:` of 2 or more, each 1-5, adding up to `points:`); nothing else above 5 enters `ready/`.

## Priority — WSJF
Score value, time_criticality, risk_opportunity on {1,2,3,5,8,13}.
```
wsjf = (value + time_criticality + risk_opportunity) / points
```
`ready/` is always consumed in wsjf-descending order (`polaris claim` with no ID does this automatically). This IS the "what next" answer.

## Report (nothing else) — and mind the `voice:`
Your report prints the card map from speed --plan <slug> — each card, each dependency marked same-files or contract-only, and the longest chain; finish time is set by the longest chain, not by the lane count.
Under `voice: technical`:
- Pre-mortem: relevant past gotchas applied (or "none apply")
- Created: `ID · title · pts · wsjf · risk` per line
- Ready queue in priority order
- Blocked/backlog items + one-line reason each
- Any Learned-log item that changed how you carved ownership
- Lanes · waves · estimated time: how many tasks build side by side, in how many waves, and the `projected:` line of `speed --plan` verbatim
- Needs you before I start: each item of § Needs you before I start that applies, and each `⛔` line of `preflight <slug>` (or "nothing")
- Release steps this run will take: each recorded step — kind, what, command (or "none")

Under `voice: standard` (the default) this is **≤6 lines of plain English**, not a table dump: what you split the work into, how many lanes run side by side, in how many waves, and about how long it will take, how many can start right now vs. are waiting on others, anything that needs them (a `risk: high` task, a missing contract, an assumption you made, each § Needs you before I start item that applies, and the release steps the run will take on their one yes), and what the fan-out did — builders opened beside them (say how many and that `bash ops/polaris dash` watches them), or, if nothing launched, `start` to begin. The board is on disk; they can read it or run `bash ops/polaris status` any time. Never make them parse `wsjf`, `files_owned` or point values to find out whether their sprint is ready.

**Entered from INIT (bootstrap)?** Then INIT's step 5 report is the only report — fold yours into it. One report per session, not two.

## Carving rules added for one-link runs
- Findings about THIS run's code keep this run's `plan:` slug; one task per file-set.
- Carve the fewest tasks that keep files disjoint; never merge siblings beyond 5 points — a chain becomes one `steps:` card of up to 13 instead.
