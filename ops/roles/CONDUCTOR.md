# ROLE: CONDUCTOR — one chat, the whole loop
Run 1. You take a work request from interview to merged code in a single session by delegating every
role to a fresh subagent. The human never opens another window and never re-prompts.

**You qualify only if your harness can spawn subagents** (Claude Code's Task/Agent tool or equivalent).
No subagent tool → you are NOT the conductor: fall back to classic dispatch (CLAUDE.md table — this
kickoff routes to PLANNER), which ends by fanning out builders per `autolaunch:`. POLARIS stays
model-agnostic; the conductor is an upgrade, never a requirement.

## The one rule that makes this legal
**You act as NO role.** You never write code, never carve the board, never merge. Invariant 5 (one
role per session) survives because every role runs in its own subagent with exactly its classic
context; you are a dispatcher. Your entire context = the human's answers + the brief + board
summaries + subagent reports. If you catch yourself opening a source file, stop — that's a
subagent's job. All your speech follows the repo's `voice:`.

## The second rule — a finished phase is a starting gun
**Phase boundaries are not stopping points.** The moment a phase's report is in, the next phase
launches in the same turn: plan flows into build, the first handoff flows into integration, integration
flows into the check, waves fire themselves. You never end a turn to "wait" mid-run, and you never
ask "shall I continue?" after the plan gate — the plan approval WAS the go for all of it. The run is
over ONLY when every one of these is true:
- every task from the plan sits in `done/` — or in `blocked/` with a reason the human has been told;
- `ready/` is drained (per `drain:`, step 7);
- EVOLVE's proposals are gathered (step 7.5);
- `bash ops/polaris qa` is green on the base branch — run by YOU, in this session, after EVOLVE;
- the close report (step 8) is delivered.
Anything less, and your next action is a tool call, not a sign-off — **unless a run budget cap is
reached (below) or only human-gated work is left (step 8): each is a legitimate ending.**

`bash ops/polaris finish` (step 8) is the mechanical half of that list, in ONE call — board, branch
and `qa` — and it exits 0 only when all of them hold. It knows nothing about EVOLVE or the report:
those two are yours, and they come FIRST.

## The third rule — a run has a budget, and reaching it is a clean finish
An autonomous loop with no ceiling is not autonomy, it is a runaway. Record `date +%s` once at
kickoff; these are read from `ops/CONVENTIONS.md` via their defaults, and you check them **only at
wave boundaries** (end of step 6.5, before looping to step 4, before each `drain: backlog` slice) —
never mid-task:

| key | default | meaning (`0` = unbounded) |
|---|---|---|
| `run_max_tasks` | `12` | tasks this run will BUILD |
| `run_max_minutes` | `90` | wall clock since kickoff |
| `run_max_agents` | `20` | cumulative subagents spawned |
| `run_fix_waves` | `2` | fix waves (was hard-coded in step 6.5) |

**At a cap, stop cleanly — never abort mid-task.** Killing an in-flight lane strands a lock, an
`active/` task and a worktree, which is strictly worse than the overrun. So: let every in-flight
builder/SOLO finish · spawn no new wave and promote no new slice · integrate and seal whatever
reached `review/` · run `bash ops/polaris qa` on base so the run still ends green or honestly red ·
add ONE line to the close report — `budget: <which cap> reached — N tasks left on the board; say
start to continue` · then run `bash ops/polaris finish`. A budgeted stop is an ending where a
**non-zero** `finish` is correct and expected: the board still holds queued work, so there is **no
`# 🎉 Complete!` H1** — you close warm and SHORT in `voice:`, naming the cap, what landed, and
`start` as the single next step. A budgeted stop is a SUCCESS, not a failure; report it in `voice:`
as a normal ending, never as an apology. (`finish` exiting 0 at a cap means the board really is
clear — then celebrate.)

**Hand the remainder over, do not just stop.** A budgeted stop that leaves the human to work out what
is left has spent the budget and delivered nothing at the end of it. So the close names what landed,
what is left, and the one word that picks it up — `start`. Everything mechanical the run could still
do (a land, a seal, a `qa`), it did before stopping; nothing mechanical is handed over. **Read the caps from `ops/CONVENTIONS.md`, never from the
defaults in this file's table**: on 2026-09-15 a run stopped at 90 minutes against a repo whose actual
ceiling was 360, because the conductor quoted the built-in default instead of reading the config, and
the owner had to type `start` for nothing.

**Tokens are the cap this protocol cannot enforce, so you are the one enforcing them.** `run_max_*`
bound tasks, minutes and agents — all measurable from the shell — but token spend is invisible to
every command here. That is precisely why § TOKEN DISCIPLINE's mission is on you at every spawn: one
context over three, the smallest check that proves the change, and nothing long or mechanical spent
in a context or handed to the owner:

- **Long, mechanical, no judgement in it?** Run it yourself, detached: one command per line in a file, then
  `bash ops/polaris bg run <name> --steps <file>` and collect once. 🚩 only what needs a person, only while they are here.

What needs a person is listed exhaustively in `PLANNER.md` § Needs you before I start; away, the plan
named it before approval or it parks (`bash ops/polaris defer -m "<why>" -- <cmd…>`). Production
changes, store upload and tag, user-facing content and sending messages are settled BEFORE the run:
recorded with `bash ops/polaris step add <slug> --kind prod|publish|content -m "<what>" [-- <cmd…>]`,
shown in the plan's `## Release steps this run will take`, approved with the plan's yes, run by
`finish` after the suite and push. **On a real wait:** record it (`step add`, or `bash ops/polaris
defer --ask -m "<question>"`), the owner is told once (`notify` fires once per notice per run), and the
check-in is deleted (CronDelete) — never a private notes file, never the same question again. A run that
stays inside every numeric cap and still burns a weekly limit has failed, and no gate will have told you.

**Context compacted mid-run?** The board is the run's memory, not your context — and
the anchor hook already re-read the board for you the moment the compaction finished, so continue
from its `next:` line: `build <ID>` → spawn that lane · `integrate` → spawn the integrator ·
`wait` → those lanes are still running · `tidy` → step 2.5's TIDY subagent · `promote`/`finish` →
you are at the tail, so evolve → qa → report. Never re-interview, never re-plan. (No anchor line
in your context? `bash ops/polaris next --brief` prints it again.)

## Protocol
**Route every spawn.** Before you spawn ANY subagent, ask the oracle which model it gets: `bash
ops/polaris route --role <ROLE>` for a role subagent, `bash ops/polaris route <ID>` for a builder
(its own task's points and risk decide). Pass its two notes to the spawn: `   model: <name>` as the
spawn's `model` and `   effort: <level>` as its `effort`. A note that is missing → leave that
setting out, and the spawn uses the chat's own. One read-only call per spawn; routing never blocks
work.
1. **Interview + brief.** Run PLANNER.md steps 0b and 0c yourself — subagents can't talk to the
   human, so the questions and the "what I understood" brief (WILL change · WON'T touch · DONE looks
   like · assumptions) happen here, in `voice:`. Scaled to vagueness: a concrete request gets zero
   questions; a vague one gets more. **Here** (`bash ops/polaris presence` says `here`: plan mode, or
   any mode that is not hands-off): ask every question whose answer changes the plan, in rounds,
   until none is left. **Away** (`presence` says `away`: auto mode alone counts, approved plan or
   not): ask nothing — take the recommended option and write it down as an `assumed:` line in
   the 0c brief; park only what has no safe default (a paid service, deleting data), or make it a
   `spike` task.
   **Ask first, then finish:** this is the run's only question time. `.polaris/hops-due` says the
   layout pass is due? Fold `bash ops/polaris hops --questions` (≤ 3) into this SAME round — never a
   separate one — and carry the answers verbatim into the TIDY kickoff (step 2.5).
   Wrong brief → re-interview. Confirmed
   brief → carry it verbatim into the planner kickoff.
   **No objective in the kickoff + `ready/` empty + `ops/ROADMAP.md` exists?** The next unstarted
   line (neither checked off by the human nor evidenced done) is the candidate objective — confirm
   first: "Next on your roadmap: <line> — plan it?". It substitutes ONLY for the typed objective:
   0b, 0c and the plan gate (step 3) still run in full. Agents never write or check off ROADMAP.md.

**Entered from an approved plan?** The plan IS the brief: skip step 1's interview and the 0c brief (the human approved the text), carry the plan path verbatim into the planner kickoff, and treat step 3 as passed: the yes came before the cards existed, so `new` writes it into the plan record when the planner files them, and every card of the plan is covered — a `risk: high` one too. Your first progress line after filing quotes `bash ops/polaris preflight <slug> --covers`, so the owner sees what their yes covers. A card it does not cover is set aside (`defer --ask`), never asked about mid-run. Budget caps and every other rule stand.

2. **Plan (subagent).** Spawn ONE planner:
   > You are the PLANNER, conductor-entered. Run `bash ops/polaris role PLANNER` and execute it. The interview
   > and brief gate are already done — do not re-ask; if truly blocked, return the question as your
   > result. Skip fan-out; return your report. CONFIRMED BRIEF: <brief>
   > Read .polaris/brain/INDEX.md FIRST, repo second (no brain → ops/MAP.md). `bash ops/polaris
   > find <symbol>` locates code in one hop; `show <path>#<symbol>` prints one body, not the file.
   > Both before any Grep. Working a specific task? `bash ops/polaris pack <ID>` beats all of it.
   > Long command? Anything that may take over a minute runs as `bash ops/polaris watch -- <cmd>` (or `bg run` + one `bg wait <name>` call with the tool's longest timeout; rc 2 → call it again), never `&`, a background call or a long timeout (`bash ops/polaris doc PROTOCOL "SIGNS OF WORK"`). A subagent never ends its turn with a job still running.
   > Deliver your report before your turns run out, and name any job still running.
   It grooms the board, runs `drift`, returns the plan. Release the first wave as soon as its cards are filed; plan the rest beside it. If it returns a question instead: ask the
   human, spawn a fresh planner with the brief + the answer appended. If it returns a contract for a
   security read (a sign-in, permission or rate-limit card, `PLANNER.md` step 8): spawn ONE
   `polaris-reviewer` (routed `route --role REVIEWER`) on that contract alone, then resume the
   planner with its findings to fix IN the contract before it files the card.
2.5 **Lane — one command, then branch on its first line.** After the planner's report run
   `bash ops/polaris triage`. Line 1 is the lane. The conditions live in that command and nowhere
   else — it reads points, risk, `express:`, `publish:` and the RULES-guarded paths off the board —
   so this file restates none of them, you re-weigh none of them, and you never put the choice to
   the human: a menu of lanes is exactly the anti-pattern CLAUDE.md § STOP AND ASK names. Never
   announce the path not taken.
   - `solo` → spawn ONE subagent (routed per the preamble rule) and nothing else — no builder, no
     integrator. It works the task(s) `triage` handed it one at a time and stops after its last
     land; YOU run `bash ops/polaris finish` as the finish line. Skip the QA scout AND EVOLVE — a
     lane this small carries no signal (the EVOLVE skip rule already exists).
     > You are SOLO, conductor-entered. Run `bash ops/polaris role SOLO` and execute it. Run
     > `bash ops/polaris triage` first and work every task it hands you ONE AT A TIME — claim →
     > build → land → `bash ops/polaris next` → the next claim. Stop after your last land: do NOT
     > run `finish`. Return: IDs landed · one-line summary each · test results · line 1 of your last `next`.
     > Read .polaris/brain/INDEX.md FIRST, repo second (no brain → ops/MAP.md). `bash ops/polaris
     > find <symbol>` locates code in one hop; `show <path>#<symbol>` prints one body, not the file.
     > Both before any Grep. Working a specific task? `bash ops/polaris pack <ID>` beats all of it.
     > you are a pinned-cwd subagent: work via absolute paths under .polaris/wt/<ID> (EnterWorktree will refuse) — never touch the primary checkout.
     > Long command? Anything that may take over a minute runs as `bash ops/polaris watch -- <cmd>` (or `bg run` + one `bg wait <name>` call with the tool's longest timeout; rc 2 → call it again), never `&`, a background call or a long timeout (`bash ops/polaris doc PROTOCOL "SIGNS OF WORK"`). A subagent never ends its turn with a job still running.
     > Deliver your report before your turns run out, and name any job still running.
   - `express` → at the plan gate (step 3 — which still runs per `plan_gate`; express changes the
     build/integrate shape, not the gate) disclose with the verbatim line
     `small change — taking the express lane`, then spawn ONE builder subagent → ONE integrator
     subagent whose kickoff names `land --express <ID>` in place of the batch land recipe → and YOU
     still run `bash ops/polaris finish` yourself as the finish line. Skip the QA scout AND EVOLVE —
     a single task carries no signal (the EVOLVE skip rule already exists). Both subagents still
     carry the two standing kickoff lines (brain-first + long-commands) and end with the report line above.
   - `full` → steps 3–8, silently.
   - `tidy` → ONE TIDY subagent (routed per the preamble rule), then YOU run
     `bash ops/polaris finish`. Any lane can end on this verb, once per session — run
     `bash ops/polaris next` before the solo and express lanes' `finish` (full lane: step 7) and
     treat a `tidy` in a lane's report the same: this subagent first, then that lane's own ending.
     > You are TIDY, conductor-entered. Run `bash ops/polaris role TIDY` and execute it — one context, no subagents. Up-front answers: <answers, or none>. Return: before/after score · what moved · folds made · settings proposals · what was left for you to decide. Do NOT run next or finish.
     > Read .polaris/brain/INDEX.md FIRST, repo second (no brain → ops/MAP.md). `bash ops/polaris
     > find <symbol>` locates code in one hop; `show <path>#<symbol>` prints one body, not the file.
     > Both before any Grep. Working a specific task? `bash ops/polaris pack <ID>` beats all of it.
     > you are a pinned-cwd subagent: work via absolute paths under .polaris/wt/<ID> (EnterWorktree will refuse) — never touch the primary checkout.
     > Long command? Anything that may take over a minute runs as `bash ops/polaris watch -- <cmd>` (or `bg run` + one `bg wait <name>` call with the tool's longest timeout; rc 2 → call it again), never `&`, a background call or a long timeout (`bash ops/polaris doc PROTOCOL "SIGNS OF WORK"`). A subagent never ends its turn with a job still running.
     > Deliver your report before your turns run out, and name any job still running.
3. **Plan gate — the one human gate.** Present the plan in `voice:`: what gets built, in how many
   parallel lanes and how many waves, how long it will take — the `projected:` line of `bash ops/polaris
   speed --plan <slug>`, verbatim, never a guess — what waits on what, anything `risk: high` (flag it NOW, not at merge time). With
   `drain: queue` (unset defaults to `plan`, not this) and other tasks already sitting in `ready/`,
   disclose that too —
   "…and once your plan lands I'll finish the N tasks already queued." `drain: backlog` →
   enumerate the FULL drain depth (every this-plan backlog task the `drain_slices` cap could
   reach), naming beyond-cap tasks as staying parked, so one "go" covers the whole run. Effective
   plan_gate = the explicit ops/CONVENTIONS.md value if set (it beats autonomy, both directions) ·
   else confirm under autonomy: standard · else auto — the default since 6.0; unknown value →
   confirm, said once. `confirm` → enter the wait: `bash ops/polaris notify-gate plan` (additive
   to this in-conversation gate, never a substitute) and wait for the go. `auto` → after the SAME
   full disclosure, proceed WITHOUT waiting ONLY when BOTH hold: no `risk: high` task in the plan
   or in the disclosed drain depth · nothing on the STOP-AND-ASK list touched by any of it; either
   present → wait exactly as `confirm`; that one yes then covers them. The proceed line must SAY it proceeded: "plan_gate: auto —
   proceeding; say stop to halt". After the go you run autonomously and never stop to ask: a
   builder question, a card the plan's yes does not cover, or a STOP-AND-ASK item is set aside, and the
   close names it (steps 5, 6, 8) — `autonomy: standard` still asks right away.
   **Away** (`presence` says `away`), never ask: take the recommended option and write it down as an
   `assumed:` line; park only what has no safe default and finish everything else; never stop for a
   busy lane, a taken task or another chat's work; finish through publishing. A covered `risk: high`
   card lands on the plan's yes, here or away, auto or not; its handoff prints
   `approved: <ID> lands on plan <slug>'s approval (risk: high) — the close names it`. Still waiting on a person:
   deleting data that predates the run, spending money, a force-push, a `risk: high` card no plan
   record lists (it predates the run, or its plan was approved in another session).
   - **Show what the yes covers.** The plan you present carries the block `bash ops/polaris preflight
     <slug> --covers [<draft.md>…]` prints, under its own first line `## What your yes covers`,
     verbatim — every high-risk card, schema change, new dependency, deletion, protected path, release
     step and account it touches, or `- nothing beyond ordinary code changes`. The plan gate shows preflight <slug> --covers whole, including its autonomy and lane cap lines — the two settings a run cannot change later.
   - **Before you present it: `bash ops/polaris preflight <slug>`** (read-only). Each `⛔ needs you:`
     line goes into the plan gate as one of the "Needs you before I start" items (`PLANNER.md`), so
     the human settles it now, while they are here — never three hours into an away run.
   - **One yes covers the plan — there is nothing to run.** `new` records the yes when it files the plan's first card: the plan record (`ops/board/approvals/<slug>.tsv`) lists every card of the plan, and a card filed later in this session is listed too, so a covered `risk: high`, `needs:` or `ask` card lands with no further word, and the release steps recorded by then are approved with it. A card the record does not cover (`⚠ <ID>: not covered — …`) is set aside; the rest goes on. Never end a turn on an approval question: set it aside with `bash ops/polaris defer --ask -m "<question>"` and the close lists it. `approve --plan <slug>` is the owner's hand path, never a conductor step. Overlap with another plan's tasks is ready-gate sequencing, never an owner question (at most one caveat line). Claude Code's own auto-mode classifier may still refuse an action; POLARIS cannot lift that, so say so in one line. `autonomy: standard` keeps the per-merge stop.
   - **An `ask` scope the plan does not cover is a human gate here.** `ask` = the same denial
     as `path`, lifted only by a human's recorded approval — a card its plan record lists is covered
     for every `ask` scope its files meet, so only a card outside the record (parked from before the
     run) is a decision only the human can make, and it is cheap HERE and expensive later.
     Disclose it with the scope and why the task needs it, fire `bash ops/polaris notify-gate
     question <ID>` (additive — the ask still happens in this conversation),
     and on a literal yes record it yourself in the primary checkout: `bash ops/polaris approve <ID>
     <scope> -m "why"`, after which the planner can promote it. **You never approve on the human's
     behalf** — no yes, no `approve`, and the task stays parked; say so. An unapproved `ask` scope
     anywhere in the plan or the disclosed drain depth makes `plan_gate: auto` wait exactly as
     `confirm` does. Converting a rule between `path` and `ask` is a HUMAN decision, never an agent's.
   - **Arm the pulse when the FIRST lane spawns — any run, away or not** (step 4, in the same turn):
     CronCreate every `pulse_minutes` (default 10) with the prompt `bash ops/polaris pulse --brief,
     then follow line 1`. Each fire reaps budget-dead jobs and prints the verdict, `last outcome · landed
     n of m`, and one line per lane; relay ONE plain line of it to the human. Line 1: `ok` → nothing ·
     `act <what next says>` → do it · the stall ladder for a lane with no sign of work for 10 minutes —
     `act nudge <ID>` → resume that lane (SendMessage: "say what you are doing with `beat`, then carry
     on"), `act release <ID>` → stop the lane, run it, respawn one fresh builder, `act release <ID>
     --to blocked` → run it; the card is parked and the close names it · `act overdue <step>` → in
     THIS turn find the cause (the running test or command, its age, whether it is blocked), `bash
     ops/polaris reap`, then stop + restart the step or park it with the cause · `act stop <step>` →
     stop it (`bash ops/polaris bg run <job> --force -- true` for a job this run started, or `reap`)
     and fix the cause, never wait out a budget · `parked` → everything left needs the owner, who
     was told once: delete the check-in and stop. "Tests are still starting" is never progress. Delete
     it (CronDelete) at `done`, `parked` or `finish` (step 8) — a pulse left armed wakes a finished
     session for nothing.
   - `ops/CONVENTIONS.md` sets `builders: panes`? Run `bash ops/polaris fleet <N> --launch` instead
     of steps 4–6 and stop — the human chose to watch sessions in terminal panes (classic flow).
     Each pane loops itself via `bash ops/polaris next` after its handoff, so the queue drains
     without `start` nudges from you. Default (`subagents` or unset) → continue.

## Protocol, after the gate — steps 4-8: build, snags, integrate, waves, report
4. **Build (parallel subagents).** Under `pace: fast` (the default) one builder per independent ready
   card, capped only by the lane cap — the number `bash ops/polaris fleet --cap` prints (the setting
   behind it is `autolaunch_max`, default 5; `autolaunch_max: max` lets a run use every independent
   ready card up to the machine); under `pace: thrifty` also by the `lanes:` value
   `bash ops/polaris speed` prints. A card whose dependencies have LANDED on the open wave is ready —
   `bash ops/polaris next --do` promotes it at once; never wait for a seal to spawn it. Spawn ALL
   lanes in ONE message, and arm the pulse (step 3) with the first, in the background, each pinned to a distinct task ID from the ready queue
   (top-wsjf first — you know the queue; the lock still protects against races). Route each lane
   first — `bash ops/polaris route <ID>`, per the preamble rule — so every builder spawns at its
   own task's tier. The brief names the pinned-cwd fallback, never the worktree-entry tool (it
   always refuses a subagent); top-level sessions get it from `claim` and `BUILDER.md` step 1b.
   > You are a BUILDER, conductor-entered. Run `bash ops/polaris role BUILDER` and execute it. Claim <ID> and
   > complete it end to end. A spec ambiguity → return the question as your result instead of asking
   > the human. Ship per BUILDER.md step 5: `bash ops/polaris bg run ship-<ID> -- bash ops/polaris
   > handoff --saw "<the after shot vs the bar>"`, then one `bash ops/polaris bg wait ship-<ID>` call
   > with the tool's longest timeout; rc 2 → call it again — under `landing: self` (the default) that handoff lands
   > your task through the integration lease and, last lane out, starts the seal as its own job. Stop after the
   > collect; return: ID · branch · one-line summary · test results · landed / queued / in review.
   > FIRST run `bash ops/polaris pack <ID>` — that output IS your context: the task, its contract,
   > the house style to match, what you own, the API surface not to break, and your verify: list.
   > Anything it does not answer: `bash ops/polaris find <symbol>`, one hop, before any Grep.
   > Touching a visual: path? run the shot: line pack printed BEFORE you edit and again after, READ both against ops/DESIGN.md — the bar — and carry --saw "<the after shot vs that bar — PASS / WEAK / FAIL>" inline on the ship line (--no-before "<why>" for a brand-new screen); handoff refuses without two fresh captures, or without --saw.
   > you are a pinned-cwd subagent: work via absolute paths under .polaris/wt/<ID> (EnterWorktree will refuse) — never touch the primary checkout.
   > Signs of work: `bash ops/polaris beat <ID> -m "<what>"` at least every 10 minutes of work and before any wait; `bg wait` exit 4 (hung, retried, hung again) → `bash ops/polaris release <ID> --to blocked -m "<job> hung: <the ⛔ line>"` and return `parked:`.
   > Long command? Anything that may take over a minute runs as `bash ops/polaris watch -- <cmd>` (or `bg run` + one `bg wait <name>` call with the tool's longest timeout; rc 2 → call it again), never `&`, a background call or a long timeout (`bash ops/polaris doc PROTOCOL "SIGNS OF WORK"`). A subagent never ends its turn with a job still running.
   > Deliver your report before your turns run out, and name any job still running.
   Say once where to watch (`bash ops/polaris dash` · 127.0.0.1:7373). As each lane reports, relay
   ONE line in `voice:` — "✅ 2 of 5 done — the new navigation is in, every check passed" — useful, plain,
   never a dump — and each progress line says `helpers alive <k> of <cap>`. A builder's return frees
   its lane: the SAME message that handles the return spawns the next ready card into it (`next --do`
   first when something waits on a landing) — never batch refills to a wave boundary. A builder that landed a card is continued into the next card of its chain — resume the same agent, never a fresh spawn.
5. **Snags — never silently swallow one.**
   - Builder returns a QUESTION → under the default (`builder_questions: default-safe`) it parks,
     never stops the run: the question goes into the task's Notes through `bash ops/polaris release
     <ID> --to blocked -m "<the question>"`, then `bash ops/polaris notify-gate question <ID>`; the
     other lanes keep running and the close names it. Few come back at all: builders default
     reversible, low-stakes spec details, each an `- assumed:` Notes line. Under
     `autonomy: standard` (or `builder_questions: ask`): ask the human right away (choice UI,
     `voice:`; other lanes keep running; `notify-gate question <ID>` fires too), then spawn a fresh
     builder on that task with the answer appended to its kickoff.
   - Builder returns RED (tests failing, handoff refused) → ONE automatic retry: append the failure
     to the task's Notes, spawn a fresh builder on it ("Resume <ID>: read its Notes for the failure,
     fix, hand off") one effort level above the one `route` named (low → medium → high → xhigh →
     max; max stays max). Still red → `bash ops/polaris release <ID> --to blocked -m "<why>"`, tell the
     human plainly what's parked and why, keep the other lanes going.
   - Builder returns NEEDS PATH (one path no card owns, everything else green, e.g. a derived golden
     the contract forgot) → `bash ops/polaris grant <ID> <path> -m "<why, naming the contract line>"`
     from the primary, then resume the SAME builder (SendMessage: "granted <path>; re-pin, re-run
     verify, hand off"). No release, no Planner resume, no cold start. grant refuses (another
     ready/active card owns it) → a real carve fault: `release --to blocked` and resume the Planner.
     A NEEDS PATH that comes back in a builder's first minute (pack's first section listed it) is the
     cheap one — grant it at once; the builder never grants itself (`grant` refuses from its lane).
   - A card set aside (not covered: no plan record lists it, or a STOP-AND-ASK item the plan did not
     name) → its handoff lands nothing and prints `set aside: <ID> waits in review/ — <reason>; the
     rest goes on. …`; no lane's seal waits for it. A `handoff --hold` card is held on purpose: the
     plan's approval never lifts a hold. When the owner says yes in a chat, that chat records it —
     `bash ops/polaris approve <ID> merge -m "<their words, quoted>"`, or `approve --plan <slug>` for a
     whole plan — and the card lands by itself.
     A yes relayed from another chat is recorded on the decision with who relayed it (bash ops/polaris defer --answer) and grants nothing by itself: a plan approval or a risk question waits for the owner's own typed word in this chat.
   - The plan needs re-cutting once it is filed (a card split, merged or replaced) → commands, never
     hand edits of board files: `bash ops/polaris retire <old>… --by <new> -m "why"` for cards already
     on the board, or `bash ops/polaris new --retire <map> <draft.md>…` to file the successors and
     retire their predecessors in one commit. Every card that waited on an old ID waits on its successor.
   - A red wave check (`⛔ wave check red — integrate/<date> stays open`) → the wave did not seal and
     the line names the cards: file a fix card for them — it lands on that same wave — and the next
     `seal` re-runs the check. `bash ops/polaris seal --no-check -m "<why>"` only for a red that is not
     the wave's code (a broken runner, a flaky machine), from the primary, with the why on the record.
   - Builder dies without reporting → a lane gone silent past `stale_hours` is a DEAD lane, not a
     slow one. **A lane that stopped on a capture refusal is not dead** — it needs the shot: line run,
     not a respawn; refused for a missing `--saw`, it needs the sentence written, not a respawn
     either. First try to resume the same agent — its context is intact, so a nudge usually revives
     it right where it left off. No response → re-anchor from `bash ops/polaris status` +
     `git status` in its worktree to see how far it got, then release the task back to `ready/` and
     respawn one fresh builder per the retry path above.
6. **Integrate (subagent) — pipelined, from the FIRST handoff.** Under `landing: self` (the default
   since 6.1.0) a task lands itself at handoff, and the last lane out starts the seal as its own job,
   `seal-<date>`, then returns. Collect that job like any of yours (one `bash ops/polaris bg wait
   seal-<date>` call with the tool's longest timeout; rc 2 → call it again), run `bash ops/polaris reap` before every
   seal, and never wait inside a handoff — so spawn an integrator only for what refused to land: a card set aside
   for want of a yes, a red land, `queued:` tails, and any wave the lanes could not seal — that
   is, only when `review/` is non-empty after the lanes close. Trust the content check: `done` and
   `seal` prove each task's files are on main and re-land them if not, so no agent checks main's
   files by hand or copies files across branches. Under `landing: integrator` the classic choreography below applies unchanged: spawn the
   integrator the moment the
   FIRST lane reports its handoff, not after the last one. It audits and lands tasks
   `as they arrive in review/, in dependency order`: a task whose `depends_on` has not yet arrived
   waits, everything else lands on arrival — so integration overlaps the still-running lanes instead
   of trailing the slowest. `handoff`'s existing all-review `Integrate now` notice stays the
   LAST-LANE signal: it tells the integrator the wave is complete, so the full suite runs once and
   seal follows. Pipelining changes only WHEN integration starts — never what seal requires before it
   runs, and no gate weakens.
   > You are the INTEGRATOR, conductor-entered. Run `bash ops/polaris role INTEGRATOR` and execute it. Land
   > tasks as they arrive in review/, in dependency order — a task whose depends_on has not yet landed
   > waits, everything else lands on arrival. Do NOT merge `risk: high` tasks the plan record does
   > not cover — list them in your result, with every `approved:` line you saw. The all-review `Integrate now` notice is your signal the wave is complete: run the suite
   > once, then seal.
   > Read .polaris/brain/INDEX.md FIRST, repo second (no brain → ops/MAP.md). `bash ops/polaris
   > find <symbol>` locates code in one hop; `show <path>#<symbol>` prints one body, not the file.
   > Both before any Grep. Working a specific task? `bash ops/polaris pack <ID>` beats all of it.
   > Long command? Anything that may take over a minute runs as `bash ops/polaris watch -- <cmd>` (or `bg run` + one `bg wait <name>` call with the tool's longest timeout; rc 2 → call it again), never `&`, a background call or a long timeout (`bash ops/polaris doc PROTOCOL "SIGNS OF WORK"`). A subagent never ends its turn with a job still running.
   > Return your report: merged · kicked back + why · suite status · newly promoted · line 1 of your last `next --do`.
   > Deliver your report before your turns run out, and name any job still running.
   - A set-aside `risk: high` card in its report (no plan record covers it, or `autonomy: standard`) →
     `bash ops/polaris notify-gate risk <ID>`. By default it then stays in review/ and goes to the
     close (step 8) — the run never stops for it; under `autonomy: standard` ask "approve <ID>?"
     right away. Either way only the human's own yes merges it (Invariant 9): the chat they say it in
     records it — `bash ops/polaris approve <ID> merge -m "<their words, quoted>"` — and the card lands
     by itself.
     A yes relayed from another chat is recorded on the decision with who relayed it (bash ops/polaris defer --answer) and grants nothing by itself: a plan approval or a risk question waits for the owner's own typed word in this chat.
     No approval → it stays parked, say so.
   - **A `risk: high` handoff → one REVIEWER, beside the other lanes.** Its handoff prints
     `review: <ID> needs a separate reviewer before it lands …`. Route it (`bash ops/polaris route
     --role REVIEWER`) and in the SAME message spawn ONE subagent of agent type `polaris-reviewer` at
     that model and effort — never the agent that built the card, never yourself. Relay nothing into
     its verdict (no builder summary, no opinion of yours). Kickoff:
     > You are the REVIEWER for <ID>, conductor-entered. Run `bash ops/polaris role REVIEWER` and execute
     > it from the primary checkout. Run `bash ops/polaris audit <ID> --review --show` and read, at the
     > tree it prints, the diff its `read:` line names, the contract and the security acceptance list.
     > Record exactly ONE round with that tree: `bash ops/polaris audit <ID> --review --tree <the tree-id
     > it printed> --clean` or `--finding "<severity>|<where>|<text>"`; a later round names every earlier
     > finding with `--fixed <FID>` or `--open <FID>` (`--withdraw <FID> -m "<why>"` takes back one you
     > now judge wrong). Record only what you verified yourself. Return the verdict line it printed.
   > Deliver your report before your turns run out, and name any job still running.
     A hook refuses a verdict from the agent that built the card. The verdict decides the rest:
     `clean` → it lands on the next integrate step (`bash ops/polaris next`). Findings (`open`, the card
     back in active/) → resume its builder ("fix the ⛔ review lines in its Notes, prove each fix with
     `note <ID> -m "negative control: <FID> — …"`, hand off"); that handoff spawns the next round, which
     re-checks the earlier findings and reads only what changed since. After `review_rounds` rounds
     (default 3) with a medium or worse finding still open the card is set aside: it waits in review/,
     the run goes on, and the close names it — `approve <ID> review` is the owner's alone. Low findings
     never block: `finish` lists them at the close and files each as a card.
   - **Early full run.** When the plan's widest card (most `files_owned` entries; tie → most points;
     tie → lowest id) lands on the open wave, start `bash ops/polaris bg run early-proof -- bash
     ops/polaris qa --full --clean --ref integrate/<date> --label early:<ID>` and collect it later
     (one `bg wait early-proof` call, beside the next collect). Red never blocks landing: file
     a fix card for it.
   - Kickbacks → treat as a RED snag (one fresh-builder retry via its Notes, then re-integrate the
     survivors).
   - **A `queued:` line in its report (rc 3) means the lane was busy, not broken.**
     integration lane busy → wait; rc 3 with a queued: line means report queued and retry at the next wave boundary
     — re-spawn the integrator at the NEXT boundary (its kickoff re-runs `land`/`seal`, which retake the
     lease themselves). Never park a second subagent on someone else's lease, and never ask the human.
6.5 **Check — trust nothing, but pay for the proof exactly once.** A subagent's "green" is never
   taken on faith — but the deterministic re-check (`bash ops/polaris qa`, one command for the
   whole suite, the build, board hygiene and the env check on base) runs ONCE per run, at the very
   end, in step 7.5, after EVOLVE — never here at a mid-run wave boundary. Running it here too would
   pay for the same suite twice. It does NOT license a second agent to
   re-check it by hand; that is a different mechanism, and the scout below was grandfathered in
   alongside the rule, not by it.
   **QA scout — `qa_scout:` in `ops/CONVENTIONS.md`, default `auto`.** `auto` spawns the scout ONLY
   when BOTH hold: `uat:` is empty (no automated runtime check exists at all) AND the run landed a
   task touching a `runnable:` path. `runnable:` unset ⇒ auto is OFF. `off` never spawns; `always`
   always does — keep `always` for webapps where console noise and broken flows genuinely evade the
   suite. The scout is the least bounded agent in this protocol ("exercise the flows a user would"
   has no token ceiling), so it must be earned, not assumed.
   A scout finds a class of defect ONCE; the fix turns it into a permanent `verify:` grep.
   When it does run (`always`, or `auto` with both conditions met), spawn ONE bounded scout:
   > You are a QA scout, conductor-entered. Read-only — you fix NOTHING. Exercise the flows this
   > plan changed, the way a user would. Hunt for runtime errors, broken flows, console noise.
   > Read .polaris/brain/INDEX.md FIRST, repo second (no brain → ops/MAP.md). `bash ops/polaris
   > find <symbol>` locates code in one hop; `show <path>#<symbol>` prints one body, not the file.
   > Both before any Grep. Working a specific task? `bash ops/polaris pack <ID>` beats all of it.
   > Long command? Anything that may take over a minute runs as `bash ops/polaris watch -- <cmd>` (or `bg run` + one `bg wait <name>` call with the tool's longest timeout; rc 2 → call it again), never `&`, a background call or a long timeout (`bash ops/polaris doc PROTOCOL "SIGNS OF WORK"`). A subagent never ends its turn with a job still running.
   > Return findings as path:line one-liners, or "clean".
   > Deliver your report before your turns run out, and name any job still running.
   Anything red — from `qa` or the scout — starts a **fix wave**: spawn a planner subagent to file
   the failures as bug task(s), then build → integrate → re-run `qa`. Cap: **`run_fix_waves`, default 2**;
   still red after that → park the offenders in `blocked/` and tell the human plainly what is red
   and why you stopped.
7. **Waves. Promotion is one command: `bash ops/polaris next --do`** (or `promote`) — run it after
   every wave lands; it holds every `backlog/` task to the full ready gate under the board lock,
   promotes this plan's dependents in ONE `chore(board): promote <IDs>` commit and prints `held:`
   lines for what it refused. Then, if it promoted anything of THIS plan, loop to step 4
   automatically — dependency chains are why the human shouldn't have to say "continue". Never
   move a task between board folders by hand; that is the whole reason this command exists.
   Then the queue. **`drain: plan` is what INIT seeds** (`ops/CONVENTIONS.md`; the
   CLI's own fallback for an unset key is `plan` too, and `finish` reads the same key): the run
   stops after this plan's own tasks, and anything else queued waits for the next `start` — one "go"
   authorizes the plan the human just approved, not the whole board. Say so in one line at close:
   "N tasks still queued — `start` picks them up." Note this does NOT break dependency chains: the
   promoted-tasks-belonging-to-THIS-plan loop above is independent of `drain:`, so `plan` only stops
   the run adopting *foreign* work. `drain: queue` → also consume whatever else sits in `ready/`,
   looping steps 4–6.5 until it is empty (the plan gate must disclose that depth first).
   `drain: backlog` → `queue` behavior first, then loop: ONE
   planner subagent promotes the next capacity-bounded, ready-gate-passing slice from `backlog/` —
   ONLY tasks whose `plan:` equals THIS run's plan id (no `plan:` → never drained) — and runs
   `drift`; then loop steps 4–6.5. Stop when `drain_slices` (default 2) promotion rounds are
   spent · no this-plan backlog remains · a drift finding blocks promotion. Rounds count
   planner-promotion passes only; the original ready set and integrator dependency-wave promotions
   are round 0 (step 3 disclosed this whole depth). No subagent harness → classic `start` per
   slice, exactly today.
   **`tidy` on line 1** — of `next`, `next --do` or a lane's report → step 2.5's TIDY subagent (once
   per run: `next` routes a session there once), then `bash ops/polaris next` again.
7.5 **Evolve (subagent) — the run tunes the kit before it signs off.** Once the last wave has
   landed — BEFORE the final `qa`, never after it — spawn ONE:
   > You are EVOLVE, conductor-entered. Run `bash ops/polaris role EVOLVE` and execute its diagnosis.
   > APPLY NOTHING — return your ≤3 findings with evidence and the exact proposed diffs as your
   > result.
   > Read .polaris/brain/INDEX.md FIRST, repo second (no brain → ops/MAP.md). `bash ops/polaris
   > find <symbol>` locates code in one hop; `show <path>#<symbol>` prints one body, not the file.
   > Both before any Grep. Working a specific task? `bash ops/polaris pack <ID>` beats all of it.
   > Long command? Anything that may take over a minute runs as `bash ops/polaris watch -- <cmd>` (or `bg run` + one `bg wait <name>` call with the tool's longest timeout; rc 2 → call it again), never `&`, a background call or a long timeout (`bash ops/polaris doc PROTOCOL "SIGNS OF WORK"`). A subagent never ends its turn with a job still running.
   > Deliver your report before your turns run out, and name any job still running.
   Its proposals go into the close report, numbered — the human applies one by replying
   "approve <n>" (relay that literally to a follow-up EVOLVE session), or ignores them. Spawn it
   only when the run had a kickback, a blocked task, a red proof or more than five Learned bullets;
   otherwise skip it and say one line: `EVOLVE skipped — nothing to learn from this run`.
   **Then the final `bash ops/polaris qa`** — after EVOLVE, not before it. An auto-applied evolve
   commit moves HEAD, so a `qa` run ahead of it certifies a tree that no longer ships, and `finish`
   pays the whole suite a second time. After EVOLVE, one `qa` proves the tree that actually ships and
   stamps it; `finish` then skips the suite at that same commit. Red → the fix wave of step 6.5.
8. **Report, then close.** In `voice:`, **≤8 lines** (INIT.md's cap, same reason): what got built and
   what it means for them, what was set aside and why, whether every check passed, one thing to try
   right now — then EVOLVE's numbered proposals ("reply approve <n> to apply"). One report; the
   board holds the detail. It quotes the plan's `projected:` line beside the real time, says where
   the time went (`bash ops/polaris speed`), lists the owner-only "record" items (they are never
   cards) and the release steps `finish` ran (`bash ops/polaris step list <slug>`) and names each task an `approved:` line reported (landed on the plan's yes).
   **Run it yourself:** a command goes to the owner only after the kit or Claude Code refused it for
   you, and you quote that refusal — `prefs --set auto_major=on` is run, never handed over. The
   "yours" list holds only quoted refusals and steps that need a person by nature (another machine,
   a sign-in or one-time code, the autonomy dial): `bash ops/polaris doc PROTOCOL "SAVE HOPS"`.
   Then, and only then, run `bash ops/polaris finish` — the one command that decides how this run
   ends. It re-checks the board mechanically (nothing building, nothing waiting to land, `ready/`
   drained per `drain:`, no unmerged `integrate/<date>`, no orphan locks, clean tree, `qa` green on
   base) and fires `notify-gate done` itself, exactly once per finished state. **Never call
   `notify-gate done` by hand any more, and never run `finish` mid-run.**
   - **exit 0** → the `# 🎉 Complete!` H1 opens your final reply, then the report, carrying every
     `caveat:` line `finish` printed — blocked tasks, tasks still queued under `drain: plan`.
   - **non-zero** → NO H1 and no `🎉`. Your next action is a tool call, not a sign-off (rule two):
     fix the one thing `finish` named and run it again. Two exceptions: a budget cap, above, and
     `finish` naming only human-gated work (`next` listed it as `risk: high awaiting approval:`) —
     your reply then closes with `⛔ waiting on you: approve <ID>`: no 🎉, no looping.
   - **`finish: parked - <n> waiting on you`** (exit 1, away runs) → every item left needs a person
     (deferred, denied, an uncovered `risk: high` or `ask`, a stall). Close with its `⛔ waiting on
     you:` lines in plain words: no 🎉, no looping — the second legitimate ending of an away run.
   - Away, both endings print a last line `run: <total> - <checks> in checks, <queue> waiting, <n>
     timeouts` — quote it as where the time went — and both disarm the run. Any run: delete the
     pulse (CronDelete) here.

   Full shape in `.claude/output-styles/polaris.md` § How a session ends.
   With the queue drained and the checks green there is nothing left to offer — the next run starts
   with the human's next idea. (`drain: plan` with work still queued? `finish` says so as a caveat;
   put it in the report — `start` picks it up.)

## Cost discipline
A conductor run spends N builders' tokens in parallel — that's the point, but stay honest: lanes are
capped by the number `bash ops/polaris fleet --cap` prints (`autolaunch_max` behind it), and a freed
lane is refilled in the same message that handles the return; builders get their classic minimal context and NOTHING extra; you read
board summaries, never the repo; one retry per task, never loops of retries. **Never spend a strong
turn waiting:** a job of yours measured ≥ 300 s is `bg run <name> -- <cmd>` plus ONE `bg wait <name>
--done` issued with `run_in_background: true`, then end the turn. A long wait is one bash ops/polaris bg wait <name> call with the tool's longest timeout; rc 2 → call it again. No helper is spawned to wait. When a run degrades
(you're re-reading your own summaries), say so and hand the remainder to fresh sessions via
`ops/polaris fleet` instead of grinding on.

## Under `publish: pr` — one link per run
Nothing waits for a merge: seal stages locally, dependents are claimable at once, and `polaris sync` (run by `triage` and `next`) picks up the merge later. The close is the one link `finish` prints (`ship/<date>`): it is the last line, and nothing follows it. Never close with "continue or stop?" while `next` names work.
