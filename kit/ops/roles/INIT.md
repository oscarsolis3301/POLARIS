# ROLE: INIT — plug POLARIS into this repo, and leave them with a planned first sprint
Run once per repo. Output: `ops/MAP.md`, `ops/CONVENTIONS.md`, `ops/SPRINT.md`, armed `ops/RULES.tsv`, a seeded board, one commit — and then, in the same session, a Planner pass that fills that board (step 4). You write NO feature code. You write no tasks *as INIT*; the tasks are the Planner's, under its own rules and its own commit.

The point is that a human says "install polaris" once and ends up ready to build, without opening a second chat. Steps 1–3 are yours; step 4 hands the baton without dropping it.

## 0. Preconditions
- **Has INIT already run?** The test is `ops/CONVENTIONS.md` — INIT writes it and nothing else does. It exists → say so and offer only (a) refresh MAP.md, (b) re-run the interview, (c) abort; NEVER re-initialize over a live board. It does NOT exist → this repo has never been initialized; proceed, and do not ask. An `ops/board/` with no `ops/CONVENTIONS.md` is a bare install from an older kit, not a live board — ignore it, `init-board` in step 3 is idempotent.
- **Entered from a work request** — you arrived with the owner's own request in hand ("add a login
  page"), not "install polaris": the session-start line sent you here after `join`. Four rules
  change, nothing else does:
  1. `bash ops/polaris interview --init` (2a) printed no `QUESTION` line → skip interaction 1; this
     computer already answered it.
  2. The request IS the goal → skip interaction 2's goal question (2c). Take it in their words.
  3. The safety questions stay: every `QUESTION` line `interview --init` did print (`claim` is one —
     one computer or several), and interaction 3's danger-zone question when the survey left a
     candidate it could not classify. Never default those to save a round.
  4. Step 4 authors the request as ONE task instead of a Planner pass — the one task INIT writes: a
     draft from `bash ops/polaris doc templates/TASK` carrying a `plan:` slug, filed with
     `bash ops/polaris new <draft>`, then `bash ops/polaris triage <ID>`; its line 1 names the lane
     and you follow it, exactly as CLAUDE.md's dispatch table says. The lane decides solo or the full
     loop, never you.
- `chmod +x ops/polaris ops/hooks/ownership-guard.sh` (once). If the kit's `.claude/` folder is present, tell the human: Claude Code will ask to trust the project hook on first use — that hook is the write-time ownership guard, approving it is expected.
- Run `bash ops/polaris doctor`. On a machine's first POLARIS use, also run `bash ops/polaris doctor --selftest` (throwaway repo; it runs for MINUTES, not seconds — give it an explicit timeout well above the measured time, and past your harness's cap follow `bash ops/polaris doc PROTOCOL "LONG COMMANDS"`). Windows: run everything in **Git Bash** (ships with Git for Windows) — PowerShell is not supported.

## 1. Survey — hard token budget, no exceptions
Greenfield (near-empty repo): skip to step 2; MAP.md is written from the interview instead.

Brownfield — you MUST NOT attempt to read the repo. Your entire read budget:
- `git ls-files | wc -l` and a depth-2 tree of top-level dirs
- Every package manifest / lockfile name (package.json, pyproject.toml, go.mod, *.csproj, …), CI config, test config, README
- At most **15 additional files**, chosen by grep (entry points, router/DI registries, settings, migrations dir)

From this, infer: stack + versions, module boundaries, entry points, where tests live, generated/vendored dirs, migration system, hotspot files. Anything you could not confirm inside the budget goes in MAP.md under **Unverified** — never stated as fact.

**Also flag, don't fix: git-tracked build output.** `git ls-files` hitting `.next/`, `dist/`, `build/`, `out/`, `*.tsbuildinfo` means a Builder who runs the build dirties hundreds of files it does not own and `polaris verify` rejects its handoff — a day-one failure in most brownfield repos. Report it in step 4 with the fix (`git rm -r --cached <dir>` + a `.gitignore` line) and let the human run it: deleting files is on the STOP-AND-ASK list.

## 2. Interview — DETECT FIRST, then ask only what the repo cannot answer

**HARD CAP: 3 interactions — and the default is 2** (1 when this computer already answered every
2a preference). Most of what INIT used to ask is written down
in the repo already. Asking a human to recite their own `package.json` is not diligence, it is an
interrogation, and it is why installing POLARIS felt like a chore. Derive everything derivable; ask
the rest; move on.

**Express lane — the DEFAULT, not an offer.** Greenfield or small repo, or a survey that derived
every command → setup is TWO interactions: the preferences (2a — voice among them), then the goal.
Take defaults for everything else: `integration: batch`, danger zones = only what the survey
flagged, `bootstrap:`/`generated:` derived from the lockfile and any tracked build output. State the
assumed config in one line of the step-5 report so they can correct it later. Interaction 3 then
fires ONLY for what genuinely cannot default: danger-zone candidates the survey saw but could not
classify, or a test/build command it could not derive. Two hard exceptions, always: never skip the
goal, and never silently default a danger zone the survey could not see — on anything touching
safety, ask.

Where your harness renders choices as clickable options (Claude Code: the `AskUserQuestion` tool),
use it — it is faster and less intimidating than a wall of numbered markdown. Otherwise, a short
numbered list. Never more than 4 questions in one call.

### 2a. Interaction 1 — the preferences POLARIS asks for, in ONE call
The questions are data, not prose. Run `bash ops/polaris interview --init` — it works before
`ops/CONVENTIONS.md` exists. It prints `ANSWERED	<key>	<value>	machine` for every preference this
computer already answered, and a `QUESTION` line and its `OPTION` lines for the rest — on a fresh
computer that is voice · adhd · claim, i.e. the rows of `bash ops/polaris doc KEYS` whose `ask`
column is filled; the file is the list, this paragraph is not. ANSWERED lines are this computer's
answers: use them, never re-ask them. Ask ONLY the printed QUESTION lines, ALL of them in ONE
`AskUserQuestion` (a numbered list where the harness has no choice UI): the voice question FIRST,
the rest in the order printed, the `default`-marked option pre-selected. Never ask a question the
CLI did not print, and never add one of your own. Record every answer, machine or asked, in step 3.

**No QUESTION line → skip interaction 1 entirely.** The voice answer is then the machine's, and it
binds from the next message.

The voice answer binds **from the next message on**, including everything below — it is the
difference between a human who understands their own config and one who guessed. The hard cap
stays 3 interactions, the default 2 (1 when interaction 1 is skipped): this call is interaction 1,
whatever it carries.

### 2b. DERIVE — silently, from the survey you already did. Ask none of this.
Step 1 already read every manifest. Use it:

| Config | Where it comes from — no question needed |
|---|---|
| `test:` `lint:` `typecheck:` `build:` | `package.json` scripts · Makefile targets · `pyproject.toml` · `Cargo.toml` · `go.mod` · CI workflow |
| `bootstrap:` | the lockfile: `package-lock.json`→`npm ci` · `pnpm-lock.yaml`→`pnpm i --frozen-lockfile` · `yarn.lock`→`yarn install --immutable` · `uv.lock`→`uv sync` · `poetry.lock`→`poetry install` · `Cargo.lock`→`cargo fetch`. Omit if none. |
| `generated:` | the tracked build output the survey flagged in step 1 (`.next/ dist/ build/ out/ *.tsbuildinfo`). Set ONLY if those dirs are actually git-tracked; the better fix is un-tracking them. |
| `base:` | `git symbolic-ref --short refs/remotes/origin/HEAD` (strip `origin/`), else the current branch |
| origin remote? | `git remote` |
| `publish:` | `git remote get-url origin` matches `bitbucket.org` → suggest `pr` (a protected `<base>` rejects direct pushes); else default `direct` |
| `shot:` `visual:` `port_base:` `serve:` | `tools/shot*.py` · screenshot scripts · playwright/puppeteer deps ⇒ suggest `shot:`; the app's page/component dirs ⇒ `visual:` globs; the dev-server script ⇒ `serve:` + a free `port_base:`; on Windows write python, never python3 |
| `gallery:` | a repo that already keeps pictures for people to look at (`docs/screens/`, `docs/images/`, a tracked `screenshots/` dir) ⇒ suggest that path; else `docs/screens/` if you set `visual:` at all, and omit it when you did not — unset means captures stay in `.polaris/shots/` and there is nothing to show anyone |
| candidate danger zones | what the survey saw: `.env*`, migrations dirs, prod config, lockfiles, generated/vendored dirs |
| `stale_hours:` `reports:` `uat:` `notify:` | defaults; EVOLVE tunes them later from real data |

Anything you genuinely cannot find, leave blank and say so in 2c — do not invent a command.

### 2c. Interactions 2 and 3 — the only things a repo cannot tell you
**Interaction 2 — the goal.** Plain prose, free text, on its own:
> What do you want to build first?

It becomes the sprint goal AND the Planner's input in step 4. Take it in their words; do not make
them phrase it as a ticket.

**Riding with it — the one design question.** Did the survey find a `visual:` surface (2b)? Then
the SAME call carries one more free-text line — never a round of its own:
> Describe the look and feel you want, in a sentence.

No repo can answer that, and the answer is the whole difference between a design bar that is the
owner's and one that is the kit's. Take it verbatim into `## THIS PRODUCT` in `ops/DESIGN.md` at
step 3. Express lane or long form it folds in with the goal, so the cap stays 3 interactions and
the default stays 2. No `visual:` surface? Skip it and leave that section as the template shipped it.

**Interaction 3 — only what could not default.** Express lane active (the default)? Skip this
entirely, or ask ONLY question 3 when the survey left danger zones unclassified — questions 1–2
fold into defaults plus one correction line in the step-5 report. The full batch below is for a
repo that defied derivation or a human who asked for the long form. One batched call, ≤4 questions,
IN THEIR VOICE — under `voice: standard` you MUST translate, never make a human choose between
`paranoid` and `batch`:

1. **Confirm what you found.** Show it compactly and let them correct it in one move:
   *"Tests: `pnpm test` · Build: `pnpm build` · Branch: `main`"* → **Looks right** | **Let me fix those**
2. **`integration:`** — *"After each piece of work lands, should I re-run your whole test suite, or
   wait and run it once at the end?"* → every → `paranoid` · once → `batch`
3. **Danger zones** — *"Anything I should treat as radioactive — files I must never touch?"*
   Multi-select, **pre-ticked with the candidates from 2b**, plus a free-text escape. Each answer
   becomes an armed `path` line in `ops/RULES.tsv` — machine-enforced, not prose. If they name
   forbidden *content* (secret patterns, banned APIs), that is a `content` rule.

Everything else INIT used to ask — suite duration, DoD extras, capacity, cadence, past scars — is
either derivable, defaultable, or EVOLVE's job once there is real data. Do not ask it. A human who
has just said "install polaris" does not yet know their own sprint capacity in points.

## 3. Write the artifacts — silently. No progress commentary.
Instantiate the skeletons below with survey + interview results — the `voice:`, `adhd:` and `claim:` lines carry the 2a answers (machine or asked). Then run `bash ops/polaris init-board` (creates board dirs, gitignores `.polaris/`, prepares the lock dir, seeds `EVENTS.ndjson` telemetry with its union-merge gitattribute, seeds `ops/RULES.tsv`, and seeds `ops/SURFACES.tsv` header-only — the test map `polaris done` fills from tasks' `surface:` lists and `surfaces --scaffold --apply` seeds from the layout, never a hand edit). Turn every danger-zone/content answer from the interview into an armed RULES line (format documented at the top of the file), and arm the seeded `ops/SURFACES.tsv` line the same way — it ships commented in the RULES header; delete its leading `#` so the map is `path`-guarded and only `ops/polaris` ever writes it. Now record the 2a answers where the kit applies them: `bash ops/polaris interview --set voice=<answer> --set adhd=<answer> --set claim=<answer> --remember` — idempotent on the values you just wrote, the one step that applies the `adhd:` side effect, and `--remember` records each answer this computer's preferences file lacks. `--set` refusing an answer means it cannot apply here yet: keep that key's default, quote the command's own remedy in the step-5 report, and move on. Then `bash ops/polaris surfaces --scaffold --apply` — the survey already derived `test:`; this maps what the layout makes unambiguous (zero rows is a fine answer) and the step-5 report says how many. Then install the design bar: run `bash ops/polaris doc templates/DESIGN > ops/DESIGN.md` IF AND ONLY IF `ops/DESIGN.md` does not already exist, and never overwrite one that does — it is repo-editable state exactly like `ops/CONVENTIONS.md`, which is why `install.sh` deliberately never copies it: on `$KIT_CODE` an update would clobber the owner's own bar. Write the look-and-feel sentence from 2c into its `## THIS PRODUCT` section, in their words, and leave the rest of the template as it shipped. Run `bash ops/polaris rules` to health-check them. Once the artifacts are written, run `bash ops/polaris brain` (the knowledge base every role reads first) and then `bash ops/polaris where --write` (the root map in `CLAUDE.md`, drawn from MAP.md). Commit everything as `chore(polaris): initialize` — `interview --set`, the scaffold and `where --write` write, they never commit; this is that commit.

Values you no longer ask for, so choose them: `stale_hours: 1`; `autolaunch: ask` (safe default — offers to open Builders after planning rather than surprising a brand-new user with spawned windows); SPRINT capacity — start at **10 points** and let EVOLVE calibrate it from real cycle data; omit `uat:` and `notify:` unless the survey found an obvious end-to-end command. A `#key:` line (no space after `#`) in the skeleton is a stub for a person-level key: write it as shown — this computer's preferences file fills it, else the kit default, which is the value shown. Do not narrate any of this. The human sees one report, in step 4, after the Planner has run.

### CONVENTIONS.md skeleton — the top block is machine-read by `ops/polaris`; one `key: value` per line
```markdown
# CONVENTIONS
base: main                  # base branch — script default if omitted: main
claim: local-lock           # local-lock | claim-branch (several machines; needs origin)
integration: batch          # batch (merge all, test once, halve on red) | paranoid (test every merge)
voice: standard             # standard (plain, friendly) | technical (dense, terse) — how agents TALK to
                            # the human. Never changes what they write to disk, or any gate. Default: standard.
adhd: off                   # off | on — on lets the vendored /i-have-adhd skill fire in every session here; the output style already keeps replies short and warm
#autolaunch: ask            # wt (Planner opens a Builder pane per ready task beside you) | ask (offer once
                            # after planning) | off (just print the kickoff). Windows Terminal only; harmless
                            # elsewhere — falls back to printing. Default: ask.
#builders: subagents        # subagents (a work request runs the whole loop in one chat — interview, plan,
                            # build, integrate — each role a fresh subagent; needs a harness with a subagent
                            # tool, e.g. Claude Code) | panes (conductor stops after planning; Builders run
                            # in terminal sessions per autolaunch:). No subagent tool → behaves as panes.
#model_strong: <name>       # optional; literal model name per tier — `polaris route` picks the tier
#model_mid: <name>          # from points+risk, CONDUCTOR spawns and `fleet` panes carry the name.
#model_cheap: <name>        # Omit all three unless the human names models (model-routing.md).
# autonomy: standard         # standard | trusted — composition macro; nothing reads it directly. Since 6.0
                            # the DEFAULT (nothing set) is the trusted composition: plan_gate: auto +
                            # builder_questions: default-safe + evolve_apply: auto-reversible, applied only
                            # where each of those is unset below — an explicit knob always wins over autonomy,
                            # in both directions. Uncomment this line to opt out: autonomy: standard confirms
                            # everything again (confirm / ask / confirm). trusted stays legal, and now equals
                            # the default. Hard gates never change: risk: high and STOP-AND-ASK work need
                            # the plan's one yes (recorded once, it covers every card of the plan), RULES.tsv binds.
# plan_gate: confirm         # confirm | auto — auto proceeds without waiting only when no risk:high task and
                            # nothing on the STOP-AND-ASK list is touched, by the plan or its full drain depth;
                            # otherwise it waits exactly like confirm. Unset since 6.0 = auto; uncomment this
                            # line (or set autonomy: standard) to go back to confirming every plan.
# builder_questions: ask     # ask | default-safe — default-safe applies ONLY to spec-detail ambiguity that is
                            # both reversible and low-stakes, and logs the assumption; structural blocks and
                            # risk:high tasks always ask regardless. Unset since 6.0 = default-safe; uncomment
                            # this line (or set autonomy: standard) to have Builders ask every time.
# evolve_apply: confirm      # confirm | auto-reversible — auto-reversible lets EVOLVE apply ONLY its fixed
                            # inert allowlist (calibration notes, MAP.md deltas, SPRINT Learned pruning,
                            # stale_hours/voice) without "approve <n>"; everything else still waits. EVOLVE may
                            # never set autonomy or its components either way. Unset since 6.0 = auto-reversible
                            # — uncomment this line (or set autonomy: standard) to restore the approve queue.
#drain: plan                # plan (stop after the approved plan's own tasks — one "go" authorizes the
                            # plan the human just approved, not the whole board; dependency chains
                            # INSIDE the plan still loop automatically) | queue (also finish tasks
                            # already waiting in ready/ before signing off — the plan gate must
                            # disclose that depth) | backlog (queue, then loop the Planner to promote
                            # more from backlog/, up to drain_slices rounds). Default: plan.
#drain_slices: 2             # backlog mode only: max planner-promotion rounds per run. Default: 2.
#run_max_tasks: 12          # run bounds — a loop with no ceiling is not autonomy. Tasks a single run
#run_max_minutes: 90        # will BUILD · wall clock since kickoff · cumulative subagent spawns ·
#run_max_agents: 20         # fix waves. 0 = unbounded. Checked at WAVE BOUNDARIES only, never
#run_fix_waves: 2           # mid-task; at a cap the run integrates what landed, runs qa, and reports.
#qa_scout: auto             # auto (spawn the runtime QA scout ONLY when uat: is empty AND the run
                            # touched a runnable: path — so a repo with no declared runnable surface
                            # never pays for one) | off | always (webapps where console noise and
                            # broken flows genuinely evade the suite). Default: auto.
runnable: <globs or omit>   # optional: this repo's runnable surface (app entry points, CLI, endpoints).
                            # Unset ⇒ qa_scout: auto resolves to off.
shot: <cmd or omit>         # optional: capture one screenshot of a changed surface. {ID} → the task id,
                            # {PORT} → its port; output .polaris/shots/<ID>-<name>.png. On Windows the
                            # command says python, never python3.
visual: <globs or omit>     # optional: the surface a human LOOKS at (files_owned-style patterns).
                            # Unset ⇒ no capture step at all: pack prints nothing, handoff gates nothing.
port_base: <number or omit> # optional: per-task port = port_base + (numeric tail of ID mod 100), so
                            # parallel builders never collide. Unset ⇒ {PORT} stays literal.
serve: <cmd or omit>        # optional: how to start THIS worktree's server on {PORT} for the capture.
gallery: <dir or omit>      # optional: where `done` publishes ONE curated before/after image and
                            # its caption per screen, committed on <base> for stakeholders. Unset
                            # ⇒ captures stay local in .polaris/shots/ and nothing is committed.
                            # NEVER name this directory in any task's files_owned.
test_fast: <cmd or omit>    # optional: the BUILDER's pre-handoff gate when the full test: suite is slow.
                            # test: still runs at the wave gate, in qa, and in CI — no gate disappears.
                            # Set this the moment test: approaches your harness's tool timeout: a suite
                            # that times out returns NOTHING and gets re-run, which is worse than slow.
stale_hours: 1              # sweep warns on active locks older than this
uat: <cmd or omit>          # optional end-to-end/UAT command — Integrator runs it ONCE on the integrate branch
#notify: <cmd or omit>      # optional: runs in background per board event with POLARIS_EV/ID/NOTE env vars
bootstrap: <cmd or omit>    # optional: install deps in a fresh worktree right after claim (npm ci /
                            # pnpm i --frozen-lockfile / uv sync / cargo fetch). A worktree is a bare
                            # checkout — without this, the first `verify:` on a real repo fails on missing
                            # deps. Derive from the lockfile; omit for repos with no dependency install step.
generated: <globs or omit>  # optional: git-tracked build output (.next/ dist/ build/ out/ *.tsbuildinfo).
                            # Paths matching these are excluded from the ownership diff so a Builder that
                            # runs `build` isn't rejected for dirtying files it doesn't own. Space-separated
                            # files_owned-style patterns. Prefer un-tracking them (step 1) — this is the fallback.
publish: direct             # direct (seal merges + pushes <base> locally, tags) | pr (seal pushes ONLY
                            # integrate/<date> + prints a PR URL; the human merges with the host's
                            # merge-commit strategy, then seal --sync tags + cleans up). Default direct;
                            # origin on bitbucket.org → suggest pr (a protected <base> rejects direct pushes).
#express: auto              # auto (default; unset = auto) — a lone small task takes the express lane
                            # (land+suite+seal in one pass) instead of the full pipeline | off (full
                            # ceremony always). Unknown value → warn once, behave as off (the safe side).
# ops/polaris brain (re)generates the untracked .polaris/brain/ knowledge base every role reads first — git-ignored, MAP.md the tracked fallback.
reports: docs/sprints/      # where per-sprint reports are written — seal auto-commits one per wave,
                            # `polaris report` regenerates. Lives OUTSIDE ops/ (ships as history). Default docs/sprints/.
test: <cmd>
lint: <cmd>
typecheck: <cmd>
build: <cmd>

branch format: feat/<ID> · integration branch: integrate/<date>
commit format: type(scope): message   # types: feat fix chore test docs
Definition of Done: acceptance boxes checked · tests green · lint/typecheck green · `polaris verify` green · <extras from interview>
code style: <pointers, or "match surrounding code">

## Write routing — one fact, one home (a fact in two files means one is drifting)
| Fact | Only writer | Only home |
|---|---|---|
| burndown row | `polaris seal`, automatically | ops/SPRINT.md |
| Learned bullet | `polaris learned` — any lane, any branch (EVOLVE prunes to ≤5) | ops/SPRINT.md |
| MAP content | Integrator (via task map_delta) | ops/MAP.md |
| conventions values + Planner calibration notes | EVOLVE (human-approved) | this file · `bash ops/polaris role PLANNER` |
| RULES lines | human (EVOLVE proposes) | ops/RULES.tsv |
| task truth | the board scripts | ops/board/** frontmatter |
| kit code + invariants | human only | CLAUDE.md · ops/polaris · ops/lib/ · ops/dashboard.py · hooks |
```

### MAP.md skeleton (HARD CAP 200 lines — it is a map, not documentation)
```markdown
# MAP — <repo name>            (updated: <date>, by INIT)
## Stack
<lang + version, framework, DB, package manager>
## Entry points
<path — what it is>
## Modules
| Path | Purpose | Notes |
|---|---|---|
## Layout
new code lives with its feature — UI, logic and tests in one folder — unless the framework routes by folder
## Danger zones — agents NEVER edit these
<paths + why>
## Generated / vendored — never edit, never read
<paths>
## Hotspot files (conflict magnets: routers, DI registries, index barrels)
<paths — Planner must chain, never parallel-own>
## Unverified
<what INIT could not confirm within budget>
```
(A `## Deltas` tail accumulates automatically: `polaris done` appends each task's `map_delta` line so the MAP never rots. When Deltas exceed ~20 lines, fold them into the sections above.)

### SPRINT.md skeleton
```markdown
# SPRINT <n> — <goal>          capacity: <pts>   dates: <start>–<end>
## Burndown
| date | done pts | remaining |
## Learned (Integrator appends ≤3 bullets per integration; Planner reads first)
```

### History model — tell every new repo how its git log will read
A task lands as ONE squash commit (`polaris land`); a sprint seals as ONE tagged `--no-ff` merge
(`polaris seal`, tag `sprint/<n>`) — `feat/<ID>` branches never accumulate as merge commits on
`<base>`. Board-state churn never touches `<base>` at all: every `chore(board):` mutation commits to
the `polaris/board` ref, so on a fresh install `<base>`'s first-parent log is already product-only
and `polaris history` reads it straight back as a changelog. Nothing to configure — it applies from
the first sprint. The clean-log git alias below is now belt-and-suspenders (a fresh base carries no
`chore(board):` commits to filter; it still tidies the single `chore(board): board moves to
polaris/board` migration commit on a repo UPGRADED from an older kit):
```bash
git config alias.clean-log "log --first-parent --invert-grep --grep=^chore(board):"
```

## 4. Chain straight into the PLANNER — same session, no restart, no handoff message
**Entered from a work request?** § 0 rule 4 replaces this step: author the request as one task and `triage <ID>`.
Do **not** tell them to open a new session. Run `bash ops/polaris role PLANNER` and execute it now, with the goal from 2c as the idea to groom. This is the ONE sanctioned two-role session (see CLAUDE.md § ROLE DISPATCH): it runs before any Builder exists, on the base branch, and writes zero feature code. Every other session stays single-role.

The Planner's board commit is separate from yours — plan, place, commit as `chore(board): plan <goal>`, exactly as PLANNER.md says.

## 5. ONE report, at the very end, in the voice they chose in 2a
The human has now waited through an install, an interview and a planning pass. They get **one** report, and under `voice: standard` it is **≤8 lines**. Not a walkthrough. Not a tour of what POLARIS is.

Say only:
- that it worked, and what you're building (their words, not yours);
- how the work got split — *"I split X into 6 pieces; 4 can start now, 2 are chained behind them"*;
- **anything that needs them**: git-tracked build output (step 1), a `risk: high` task, a command you couldn't find, a danger zone you guessed at. This is the one thing you must never trim.
- how to start: *"From now on, just tell me what you want built — I'll ask a couple of questions, show you the plan, and run the whole thing in this chat. Or say **start** to pick up the queued work."* (Harness without subagents: *"say **start** — I'll pick up the top task and build it."*)
- how to watch: `bash ops/polaris dash` → http://127.0.0.1:7373
- what the tune-up found: run `bash ops/polaris tune` last and put its lines here in plain words
  (rc 0 = one line, nothing slows this project down). Never act on them in this context — the pass
  itself runs at the next `bash ops/polaris next`, a context of its own.
- **two low-key offers, never questions — they do not touch the 3-interaction cap, it already closed**: *"Keep a standing goal list? I can seed `ops/ROADMAP.md` from the shipped skeleton (`bash ops/polaris doc templates/ROADMAP`)."* and *"Want board events pinged somewhere? Notify recipes live in `bash ops/polaris doc PROMPTS`."* Skip either line if it doesn't apply — offers, not homework.

Do NOT list every task, print the board, explain `wsjf`/`files_owned`/worktrees, recap the config you just wrote, or describe the write-guard. It is all on disk and they can ask. Under `voice: technical`, be dense and drop the explanations — but the warnings stay.
