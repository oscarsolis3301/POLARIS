# Changelog

Versions here are the **kit version** (`kit/ops/VERSION`), not the board protocol version.
A bump in `version:` is what notifies every installed kit on its next daily check — routine
commits to `main` deliberately do not.

## 7.4.1 — 2026-12-13

**A typed `go` covers the whole plan, and the notes now say what can still stop a close.**

**PATCH.** Every 7.x project takes it automatically at its next session start. Update every project
on one machine together (see "Known limits").

**What drove it:** the end of the run that built 7.4.0. Its close stopped on two commands that Claude
Code's own safety check had refused during the night. Neither had been run and neither was still
needed, yet the close published nothing until the owner had answered. The 7.4.0 notes said "Your
steps: none" and that what needs you is "listed once, at the close", without naming this case. A
typed `go` also still left high-risk cards and a few other kinds of card waiting for a second yes.

**Your steps:** none, except answering a command the safety check refused during the run, if one was.
You answer in the chat; that chat records your words with `approve --denied <n|all> -m "<your words>"`.
You type no command yourself.

**What changes for you:**

- **A typed `go` covers the whole plan, exactly like a yes in plan mode.** When `go` (or `go ahead`)
  is your direct reply to the plan question, it now also covers high-risk cards (each is still read by
  a separate reviewer before it lands), cards that change the schema, add a dependency or delete
  files, and cards that touch a protected path (T-520).
- **A correction of the 7.4.0 notes: one thing can still stop a close.** When Claude Code's own safety
  check refuses a command during a run, no other agent runs that command for it and nothing retries
  it. The close waits for your answer to it. You are shown each refused command with its number, and
  the chat you answer in records your words with `approve --denied`. Until you answer, the close
  publishes nothing.

**Known limits:**

- The close waits for your answer to a command the safety check refused, even when that command is no
  longer needed. Nothing in the kit removes that wait.
- `pulse` can keep saying `parked` after a clean close: the marker the close writes when it parks is
  never removed. Nothing waits; the word is stale, and no step is needed. A backlog card fixes it.
- A typed `go` counts only as your direct reply to the plan question: the first thing you type after
  it, in the chat that asked, when the message that asked had no other question in it, and your reply
  is only `go` or `go ahead`. Anything else is not a go, and the plan question stays open. A session
  type the kit has not seen does not count either; then type the full line the question shows.
- A lead chat cannot approve for you in another chat. That part was not built.
- `autonomy: standard` still brings the stops back.
- Your own review override, `approve <ID> review`, also releases a card that was held on purpose.
- A project still on 7.3.x, on a machine whose model guard has updated, is refused when it starts the
  old job-watcher helper, until it updates.
- The write guards stop the plain routes only. They do not see a script an agent wrote, an
  interpreter's own writes (`python -c`, node, a test helper), a path built at run time, a command
  piped into a shell, an encoded PowerShell command, `git mv` into a board folder, or links.
- The seal does not wait for an open fix card. It names each one and goes on; the fix lands on a later
  wave. The rule "a fix card must land before the seal" was set aside for a later release.
- A fix card takes its own `risk:`. A fix for a high-risk card that is filed as normal risk is not read
  by a reviewer.
- `seal --undo` can be run by any session that may run `seal`. It only renames a local wave branch that
  is not in the base yet, and refuses a wave that is.

## 7.4.0 — 2026-12-13

**One yes runs the whole plan.**

**MINOR.** Every 7.x project takes it automatically at its next session start. Update every project
on one machine together (see "Known limits"). Contracts `ops/contracts/approve-once.md`,
`review-gate.md`, `faster-lanes.md`, `no-dead-ends.md`, `one-decision.md`, `arc-speed.md` and
`kit-gaps.md`, with their amendments.

**What drove it:** the measured fast runs in `docs/spikes/fast-runs.md`. Most of a run's clock was
spent waiting on the owner: a second yes for a plan already approved, a click on each high-risk card,
questions asked mid-run, and board dead ends that needed a hand fix.

**Your steps:** none.

**What changes for you:**

- **Approving a plan approves the whole plan.** You approve in plan mode, by starting the run in auto
  mode, or by typing `go` (or `go ahead`) as your direct reply to the plan question; a typed `go`
  approves less for now (see "Known limits"). Cards filed later in the same session are covered too. Before you say yes, the plan gate lists what it covers and the
  two settings a run cannot change later (`autonomy` and the lane cap). You no longer type
  `approve --plan` for a plan you approved.
- **A separate reviewer reads each high-risk card in place of your click.** The card waits at handoff.
  A reviewer that did not build it records a clean review, then the run lands it. An open critical,
  high or medium finding blocks the landing. After three rounds (`review_rounds`) the card is set
  aside with its findings, and the run goes on.
- **A run does not stop mid-way to ask.** A turn that would end on an approval question while the
  plan has work left is refused. What truly needs you is set aside as a decision and listed once, at
  the close. While you are away, the run never picks an option for a risk question by itself.
- **The close proves what it ships.** It runs the suite in a clean copy and pushes only the tree it
  tested. It lists low review findings and files them as cards, names every card its review set
  aside, and lists every open decision with the exact line to type.
- **A relayed message never approves a plan or answers a risk question.** It is recorded with who
  relayed it.
- **New guards.** A builder cannot record its own card's review. A hand write is refused to a
  session's transcript, to the review guard's builder record, to the approval mark, and to the board's
  approval, review and decision records, in every project.
- **Faster lanes.** The planner shows the card map and the longest chain (`speed --plan`). A long job
  is collected with one command, `bg wait <name>` (up to 540 seconds). The job-watcher helper is gone.
  Handoff looks for old wording a card left behind: a warning in a product project, a refusal in the
  kit's own repo. In the kit's repo it also refuses a new command that does not say whether setup
  pre-approves it.
- **Fewer board dead ends.** Landing takes a card's newer version as an update. A wave can be undone
  (`seal --undo`), `sync` closes every landed card, and `done` is safe to run twice. A fix card for an
  open wave is cut from the wave's tip. One approved plan can span several slugs, each approved on its
  own, and the next approved plan starts while the first waits for its PR. `finish --plan <slug>`
  closes one plan on its own ship branch. `grant` and `amend` take a ready card. `note --plan` records a
  plan fact. Test-map rows carry their own command and can be removed. The picture check compares a
  card with its own base. `bg reap` ignores jobs that already ended.
- **Lanes refill at once, up to the lane cap, and the cap can say `max`.** You are told once when a
  run goes quiet for ten minutes with cards still open. A parked card goes back with `unblock <ID>`.
- **Releasing the kit is a tested script with a written recipe** (`tools/release.sh`,
  `docs/RELEASE.md`).

**Known limits:**

- A typed `go` is recorded and approves the plan's ordinary cards. High-risk cards, cards that change
  the schema, add a dependency or delete files, and cards that touch a protected path still wait for an
  approval until the next release.
- A typed `go` counts only as your direct reply to the plan question: the first thing you type after
  it, in the chat that asked, when the message that asked had no other question in it, and your reply
  is only `go` or `go ahead`. Anything else is not a go, and
  the plan question stays open. A session type the kit has not seen does not count either; then type
  the full line the question shows.
- A lead chat cannot approve for you in another chat. That part was not built.
- `autonomy: standard` still brings the stops back.
- Your own review override, `approve <ID> review`, also releases a card that was held on purpose.
- A project still on 7.3.x, on a machine whose model guard has updated, is refused when it starts the
  old job-watcher helper, until it updates.
- The write guards stop the plain routes only. They do not see a script an agent wrote, an
  interpreter's own writes (`python -c`, node, a test helper), a path built at run time, a command
  piped into a shell, an encoded PowerShell command, `git mv` into a board folder, or links.
- The seal does not wait for an open fix card. It names each one and goes on; the fix lands on a later
  wave. The rule "a fix card must land before the seal" was set aside for a later release.
- A fix card takes its own `risk:`. A fix for a high-risk card that is filed as normal risk is not read
  by a reviewer.
- `seal --undo` can be run by any session that may run `seal`. It only renames a local wave branch that
  is not in the base yet, and refuses a wave that is.
- Corrected in 7.4.1: a command the safety check refuses still waits for your answer at the close.

**One yes for the plan (approve-once):**

- The plan's approval is written down once, by the first card filed for it, and covers every card of
  that plan filed later in the session (T-434).
- A card counts as approved when its plan's approval is on record, whenever it was filed, here or away
  (T-435).
- `approve --plan` writes the plan record instead of stamping cards; a held card stays held; a covered
  high-risk card goes on at handoff with no typed command (T-436).
- A turn cannot end on an approval question while the plan has work left; the Stop hook says to set
  that card aside and carry on (T-438).
- The plan gate lists exactly what the yes covers: high-risk cards, schema, new dependencies,
  deletions, protected paths, outside steps and affected accounts (T-439), and ends with the autonomy
  and lane cap lines (T-463).
- The role pages, `kit/CLAUDE.md`, the protocol and the manual say the same thing about one yes
  (T-441, T-442).

**A separate reviewer (review-gate):**

- The review record: a high-risk card's review is kept round by round; a medium or worse open
  finding, a stale review or no review fails the gate (T-443).
- Proof helpers: checks run in a clean copy of the exact commit, the tested tree is recorded, a new
  failure is re-run alone once, and a check's last line can be printed (T-444).
- Landing asks the review gate; the reviewer records through `audit --review`; the seal checks a clean
  copy and goes through only when the tree it merges is the tree that was tested. A seal waived with
  `--no-check` still runs the targeted checks (T-445).
- Handing off a high-risk card asks for a separate reviewer, and the card waits in review until its
  review is clean; handoff prints the last line of every check it ran (T-446).
- `next` names the reviewer, and the Stop hook keeps a session on it, never the session that built the
  card (T-448).
- The REVIEWER role page, and the role pages say how the review gate runs (T-449, T-450).
- The close runs its suite in a clean copy and releases only the tested tree; it lists and files low
  findings and names every set-aside card (T-453).
- The write guard refuses a Write or Edit into the review guard's builder record or the approval mark
  folder (T-454); the review guard refuses a builder recording its own verdict (T-492).
- `audit --review --show` marks the card as being reviewed, and the review reads a card's last Notes
  section (T-477).

**Decisions on the board (one-decision):**

- A question the run cannot settle becomes a decision with its options (`defer --ask … --option …`);
  you answer by typing in the chat, for a plan just `go`; a relayed answer is written down with who
  relayed it, and never approves a plan or answers a risk question (T-491).
- `next` shows each open decision and the line that answers it (T-484); the close lists every open
  decision with that line, and relayed words with who relayed them (T-483).
- The away guard and the Stop hook never pick an option for a risk question; they say to park it as a
  decision (T-485, T-486).
- The hooks refuse the plain routes to writing a session transcript, and a hand write into the
  board's review, approval and decision folders, in every project (T-487).
- A LEAD role page: how a lead chat passes on your words, and what a relay does and does not do
  (T-488); the kit's text says a relay grants nothing by itself (T-489).
- In the kit's own repo, its rules file also refuses a hand edit of a decision file (T-490).

**Faster lanes (faster-lanes):**

- `speed --plan` prints the card map: each card, each dependency marked same-files or contract-only,
  and the longest chain (T-461).
- `drift` flags a dependency between cards that share no file and two open cards that own one test
  file; a quoted `verify:` line is refused when a card is filed (T-460).
- Handoff refuses while old words a card changed remain in files it does not own (a warning outside
  the kit's repo), and refuses a new CLI command that setup neither pre-approves nor excludes (T-462).
  The old-words check reads its lines without starting a process on every pass (T-496).
- `bg wait <name>` with no flag waits up to 540 seconds (T-464).
- The job-watcher helper is dropped; the model guard loses its Haiku exception (T-465).
- The planner, conductor, builder, solo and integrator pages plan by the longest chain and collect a
  long job with one call (T-466, T-467).

**Fewer dead ends (no-dead-ends):**

- A fix card for an open wave is cut from the wave tip, and one helper names every slug that shares an
  approval (T-470).
- `drain` takes every slug of the approved plan, the next approved plan starts while the first waits
  for its PR, and the anchor names the conductor when its helpers hold the locks (T-473).
- `new` fixes two low findings of the approval record, assigns ids to placeholder drafts, and files a
  note-only card for a plan fact (T-474).
- Test-map rows carry their own command and can be removed; the leftover-branch finding says when
  nothing is lost; rules health in a worktree reads the worktree's own file (T-476).
- The picture check compares a card with its own base (T-478); `reap` ignores ended jobs (T-479).
- The kit's PowerShell files are plain ASCII (T-480).
- Landing takes a card's newer version as an update when an older one landed; a wave can be undone
  (`seal --undo`); `sync` closes every landed card; `done` is safe to run twice; `amend` takes a ready
  card; after your review override, a later commit still needs its own review. The seal names every
  open fix card of the wave and goes on; it never waits for one (T-471).
- `approve --plan` acts only on its own slug and joins a slug that shares the approval, `grant` takes a
  ready card, `note --plan` files a plan fact, and the help text is current (T-472).
- `finish --plan <slug>` closes one plan: its own ship branch `ship/<slug>`, other plans' cards ignored,
  and one PR text kept up to date. The plan's ship branch and PR text are used only with `--plan`; an
  unknown plan name is refused; only that plan's release steps run; the PR text says when the branch
  also carries other plans' landed work (T-475).

**Built on 2026-12-07, first released here:**

- `speed --session`: a session speed report that names helpers off their routed model (T-418).
- The lane cap `autolaunch_max` can say `max`, and `fleet --cap` prints the number (T-420).
- The conductor refills a free lane at once up to the lane cap; the planner cuts separable parts into
  their own cards (T-421); triage and drift point out a chain card whose steps could be split (T-425).
- The flatline alarm: you are told once when output stops for ten minutes with cards active and
  nothing running (T-423).
- Help and settings list the new commands (T-424).
- `unblock <ID>` sends a parked card back to ready, or says which check failed (T-426); setup leaves
  it out of its pre-approvals on purpose (T-432).
- One check per checkout: a second one says so, and stopping the first stops its goldens (T-427).
- `bg reap <name>` closes a job whose runner died, so `finish` stops waiting on it (T-428).
- The checkout guard judges the folder a git command really runs in (T-429); the self-test expects the
  `bg reap` hint (T-431).

**Docs and release:**

- `docs/spikes/fast-runs.md`, the lessons from the measured fast runs (T-430, T-433), brought up to
  date with what landed (T-493).
- The release steps are tracked, tested scripts: `tools/release.sh` and `docs/RELEASE.md` (T-495).

## 7.3.1 — 2026-12-02

**Releases finish themselves, even when a step goes wrong.**

**PATCH.** Every project takes it automatically at its next session start. Contract
`ops/contracts/never-stall.md` § 18.

**What drove it:** 7.3.0's own release. The tool read garbage after a step replaced it mid-run, the wait for
CI missed a CI run that was green, a retry ran the release past a step that had failed, and one refused
action left the run parked with no way for the owner to answer it.

**Your steps:** none.

**What is fixed (T-414, T-415, T-416):**

- **The tool survives being replaced while it runs (T-414).** It now reads its whole file before doing
  anything, so a step that swaps in a newer copy no longer ends the run with a "command not found" error
  after every step had worked.
- **Release steps keep their order and find the CI run (T-415).** A failed step is retried first, and no
  later step (such as the tag) runs past it. The wait for CI also falls back to the CI run for that exact
  commit when nothing was recorded for it.
- **The owner can answer a refused action (T-416).** `approve --denied <n|all> -m "<your words>"` records
  the answer, and the closing run stops naming that action as something it is waiting on.

## 7.3.0 — 2026-12-02

**One yes lands the card.**

**MINOR.** Every 7.x project takes it automatically at its next session start. Contract
`ops/contracts/never-stall.md` § 17.

**What drove it:** on the atlas project, a high-risk card (T-298) the owner had already approved sat for
two days, held back 51 commits from being pushed, and then asked for a second typed yes before it would land.

**Your steps:** none.

**What is new:**

- **A recorded yes now covers the landing (T-408).** An approval you gave by hand counts the same as one
  that came with an approved plan, and a held card with a yes on record is picked up as ready to land.
- **One command does the whole job (T-409).** When you say yes in a chat, that chat runs
  `approve <ID> merge`. It records your yes, clears the hold and carries on to land the card by itself. It
  also works on high-risk cards. Approving a whole plan lands each of its covered cards the same way.
- **Finishing no longer waits on a card that waits for you (T-410).** `finish` names such a card once, with
  the exact `approve` line to use, leaves it out of the "waiting to land" count, and pushes everything else.
- **The texts now teach the one-yes path (T-411).** The role guides, the protocol, the manual and the help
  text no longer tell you to type `land` after your yes.

## 7.2.1 — 2026-12-01

**Two macOS awk fixes.**

**PATCH.** Every project takes it automatically at its next session start. Contract
`ops/contracts/never-stall.md` § 16.7.

**What drove it:** on the owner's Mac, `new` printed `awk: newline in string`. The awk that ships with
macOS refuses a line break inside a value handed to it with `-v`, and drops it, so a list arrives as one
run-together word.

**Your steps:** none.

**What is fixed (T-407):**

- **`new`'s "files that touch these cards' files" list** no longer prints the error on macOS, and no longer
  lists a card's own files as if they were missing from it.
- **The known-failures baseline (7.2.0)** now strips both checkout folders from failure names on macOS, so
  an old failure is recognised as old there too.
- **New check `awk-newline`** runs both paths with a stand-in awk that refuses a line break the way macOS
  awk does, so this is caught on every system, not only on a Mac.

## 7.2.0 — 2026-12-01

**Fewer hops, a known-failures baseline, and no dead ends on big or old repos.**

**MINOR.** Every 7.x project takes it automatically at its next session start. Contract
`ops/contracts/never-stall.md` § 16.

**What drove it:** on the owner's Mac a 30-minute handoff was 1-2 minutes of work and the rest was queueing
for the machine-wide heavy slot; a seal on a repo with 308 known failures cost an extra hour of proof.

**Your steps:** none.

**What is new:**

- **Real hops are recorded (T-395).** Every Read, Grep, Glob, Edit, Write and MultiEdit made inside a task
  worktree adds one line to `.polaris/hops/<ID>.tsv`. `hops --real` prints, per card, files opened, files
  edited, searches and reads before the first edit, plus a median over the last 10 cards. `tune` names
  `hops` when that median is over 15.
- **`pack` lands the builder on the line (T-396).** For each owned and context file it lists the top 5
  symbol locations (`path:line name`), the files that usually change with it (last 180 days, at least 3
  times) and the tests that name it. `new` warns when a usual sibling is not on the card.
- **Big and old repos (T-397).** The code map has an entry for every folder instead of stopping at 300
  lines, `heal` writes the root map when it is missing, and `claim` writes the folder guide for a folder
  of 5+ files that has none.
- **A known-failures baseline (T-398).** When a wave check fails, the seal runs that command once on the
  base (cached per base sha) and goes red only for failures the base does not already have. Key
  `wave_baseline: on|off`, default on.
- **Stock macOS bash 3.2 works (T-399).** A quoted pattern substitution in `core.sh` made every
  `test_select` template get quoted globs on `/bin/bash` 3.2, so `doctor --fast` showed 4 SURFACES-SELECT
  failures. It is now a plain loop, pinned by the `bash32-select` golden. The macOS CI step under
  `/bin/bash` 3.2 is written but waits for the owner's word on `.github/`.
- **Two file patterns clash only when they can name the same path (T-401).** `new-task.*` and
  `tune-report.*` no longer hold two unrelated cards apart; `src/api/*` vs `src/*/handler.js` still
  clash.
- **A card's quick checks never queue behind another chat's heavy job (T-402).** `verify` takes the heavy
  slot only when its list holds a heavy line (the `test_fast:` command, a line recorded over 60 s, or a
  long unknown one). Light lists run at once.
- **No dead ends (T-400).** `finish` closes a job record whose process is gone and whose log is older than
  its budget (a record "running" for 1,047 min blocked finish for a day). A builder may `git merge` or
  `git rebase` inside its own `.polaris/wt/<ID>` worktree on `feat/<ID>`.

## 7.1.1 — 2026-12-01

**Agents run it themselves — the owner gets a command only after it was refused.**

**PATCH.** Every 7.x project takes it automatically at its next session start. Contract
`ops/contracts/never-stall.md` § 15.

**Your steps:** none. `python polaris-v5.zip --setup` stays optional, and the installer now says so.

**What is new:**

- **Caching a kit updates the machine store (T-391).** When this machine was set up once, `--claude-skill`
  also stores the new kit, with no owner step: it becomes `current` when every joined project is quiet,
  else it is staged as `next` and the line says why. A new MAJOR moves only with `auto_major: on`. It
  writes no permission rule, auto-mode key or hook. A machine never set up is skipped with one line.
- **"Needs you" only when true (T-391).** Under Claude Code the installer compares what `--setup` would
  write with what is there. Nothing would change → no line. Something would → one `optional:` line naming
  how many rules or hooks would change, and nothing waits on it. The `⛔` mark stays only when a hook
  the kit needs is missing.
- **Agents run it themselves (T-392).** The roles, PROTOCOL and the output style say: run the command
  yourself; a command reaches the owner only after the kit or Claude Code refused it, with that refusal
  quoted. A close lists under "yours" only refused steps or steps that need a person by nature.
- **`finish` can run as a background job (T-393).** `bg run <name> -- polaris finish` used to refuse
  itself: its own job had no verdict yet, so finish called it "still running". finish now skips the job
  it runs inside (found by walking up its parent processes, or named by `$POLARIS_BG_JOB`); every other
  unfinished job still holds the run open.

## 7.1.0 — 2026-12-01

**Never stall — nothing hangs unnoticed, every lane shows signs of work, and a run reports every 10 minutes.**

**MINOR.** Every 7.x project takes it automatically at its next session start. Plan `never-stall`,
contract `ops/contracts/never-stall.md`.

**Your steps (the owner's, once per machine):**

- Re-run `python polaris-v5.zip --setup` in your own terminal once: it swaps the blanket
  `bash ops/polaris:*` permission for POLARIS's verbs one by one (T-361).
- To let a new MAJOR apply by itself at the next quiet moment: `bash ops/polaris prefs --set auto_major=on`
  (default `off`, T-357).

**What is new:**

- **Nothing hangs unnoticed (T-355).** A `bg run` job that shows no sign of work (log, CPU, child
  processes, file changes, beats) is warned at 5 minutes, stopped at 10, retried once and parked; a job
  that is busy but silent is never killed; a job's budget is capped at 60 minutes. No session ends with
  an unwatched background command: the stop hook blocks once and names `watch` (T-360). `polaris reap` stops only processes
  POLARIS marked as its own — jobs, goldens and lanes — never by name (T-369), and a process tree is
  never stopped after Windows reuses its process number (T-372).
- **Signs of work on demand (T-356).** `polaris beat` records what a lane is doing; `polaris watch`
  runs a long command under the watchdog and collects it; commands that ran long are remembered.
- **The golden runner can never hang (T-368, T-378).** Every golden runs under a time limit with its
  output to a file; a golden that leaves processes behind is red and cleaned up, after a 10 s grace
  for processes about to exit.
- **Faster goldens on Windows (T-381, T-370).** The runner defaults to 4 goldens at a time on Windows.
  Measured on the owner's machine: one golden took 65 s alone, ~206 s at 6 at once, ~633 s at 12; a
  30-golden sample took 712 s at 4 vs 769 s at 6. `hook-dispatch` runs its battery replays side by
  side: 131 s → 52 s alone, every verdict byte-identical.
- **Parallel by default (T-375).** A card starts once its dependencies have landed on the open wave;
  `pace: fast|thrifty` (default `fast`) sends independent cards to parallel lanes, and the mission
  names time and tokens. A seal is visible, time-limited and its own `seal-<date>` job; a handoff
  returns right after landing (T-376).
- **A progress line every 10 minutes (T-359).** `pulse --brief` leads with the age of the last outcome
  and shows each lane's minutes, last beat and job state; `act overdue` at 2x the pulse, `act stop` at
  3x; a stalled lane is nudged, then released, then parked. `migrate` works from an older major.
- **Auto mode runs to completion (T-364).** Auto mode alone counts as away; a high-risk card filed
  during an armed run merges on the run's approval. The guard refuses a shell call that runs in the
  background, sets a long timeout, detaches itself or starts a command known to run long, and points at
  `watch` / `bg run`. Every tool call marks the lane busy.
- **`auto_major: on|off` (T-357).** A machine key: `on` lets the machine kit move to a new major by itself.
- **Narrower permissions (T-361, T-366).** `--setup` and per-project installs pre-approve POLARIS verb
  by verb instead of `bash ops/polaris:*`. `reap` is not pre-approved by `--setup` — the owner decides that (T-383).
- **One yes covers the release (T-385, T-387, T-388).** A step that ships the work (deploy, publish,
  content) is recorded with `step add <slug> --kind prod|publish|content`. A plan that lists them under
  "Release steps this run will take" is approved with the plan: `approve --plan` approves its steps, and
  `finish` runs them in order after the suite and the push; `finish --no-steps` skips them. Auto mode
  alone approves none. Still the owner in person: a sign-in or one-time code, spending money, deleting
  data that predates the run, a force-push. Claude Code's own safety check can still refuse a production
  command.
- **A wait is told once (T-386).** A waiting question is recorded (`defer --ask`), the owner is told
  once, the pulse says `parked`, and the check-in deletes itself. Your one new habit: approve a plan
  whose "Release steps this run will take" section lists the steps.
- **Role and PROTOCOL text (T-365, T-382).** A `SIGNS OF WORK` section: beat every 10 minutes and
  before any wait, long commands under `watch` or `bg run`, heartbeat lines in scripts, park on a hung
  job.
- **Test fixes (T-367, T-371, T-373, T-377, T-379).** `bg-idle`, `awake-hook`, `bg-budget`,
  `perm-tools` and `install-update` read the same on a loaded machine and leave nothing running.

## 7.0.0 — 2026-11-24

**One kit for the whole computer, switched on — and nothing an agent runs grants itself a permission.**

**MAJOR.** An installed project never moves to 7.0.0 by itself: the session-start update prints one
`⬆ POLARIS 7.0.0 is a MAJOR update` line and waits for `bash ops/polaris update`. A vendored project
that updates keeps working exactly as before — it stays vendored until its owner asks for `migrate`.
What changes for everyone is who may write Claude Code's own settings: only the owner, in their own
terminal. Plan `one-kit`, contracts `ops/contracts/shared-kit.md`, `ops/contracts/hook-dispatch.md`,
`ops/contracts/first-run.md` v3.

**BREAKING — stated plainly:**

- **An agent-run install, update or hook install writes no permission rule, auto-mode key or hook
  (T-350).** Under `CLAUDECODE` the installer acts as `--no-permissions` and prints one `⛔ needs you:
  python "<zip>" --setup in your own terminal` line; `--setup`, `model-guard.sh install`,
  `polaris awake install` and now `awake-hook.sh install` (T-352) refuse with rc 2 and write nothing.
  The update's machine refresh no longer arms auto mode in any mode. A human (and CI, which never sets
  `CLAUDECODE`) gets the 6.22 behaviour.
- **`python polaris-v5.zip --setup` is the owner's one writer (T-350).** It does what `--claude-skill`
  did, and also stores the kit, installs the hook shim and the trust tier, and registers the one
  dispatcher in place of the machine-level model guard it folds.

**What is new:**

- **`join` (T-349).** On a machine with a kit, a git project joins it: in a fresh fixture `join`
  writes 5 files (`ops/polaris`, `.gitattributes`, `.gitignore`, the commit-msg hook, a three-line
  pointer in `CLAUDE.md`) plus one registry entry — nothing under `.claude/`, no settings, no
  commit — and prints 2 lines, the last `installed · fresh` (`join-migrate`).
- **`migrate` (T-349).** A vendored project becomes ONE commit: kit code out, launcher in, POLARIS's
  own hook entries and output style swept from `.claude/settings.json`, permission rules left alone.
  `git revert` of it gives `git diff <before> HEAD` empty and every index mode and blob as before
  (`join-migrate`). It runs only when the owner names the project.
- **Zero-touch (T-346, T-351).** In a git repo without POLARIS the dispatcher's SessionStart prints
  one line telling the agent to ask once (here · all my projects · not here), or, under
  `auto_setup: auto` for an owner listed in `owners:`, to join and run INIT from the request
  (`session-context` case 7; the two machine keys in `cfg-layers`). INIT.md § 0 then skips the
  questions the request already answers.
- **The install skill (T-352).** `## Join` is rung 1 on a machine with a kit; the zip install stays
  for a machine without one and for CI. `## Migrate` runs only for a project the owner names.

**Proven:**

- **`no-self-grant` (new, T-352).** 12 agent-run paths with `CLAUDECODE=1` in fake machines —
  vendored `update` and `update --auto`, the lazy upgrade, the machine `update`, `join`,
  `interview --init`, `migrate`, the bootstrap install, `--setup` and the three hook installs —
  give 34 byte-identical verdicts over the two user settings files (and the project's two, for the
  machine paths); `migrate`'s project `settings.json` reads "nothing granted" (every key, rule and
  hook after was there before). The same bootstrap install without `CLAUDECODE` changes the user
  `settings.json`, so the golden can see a write. 31 s on Windows.
- **The dispatcher checks every `cd` target (T-352).** `cd sub && bash ops/polaris …` ran `sub/ops/polaris`
  unchecked; now each `cd`/`pushd` target's launcher must be byte-identical to the kit's, and a
  target the hook cannot resolve (quoted, `-`, a bare `cd`) is answered `ask`. 11 new
  `hook-dispatch` cases (the 7 that name a nested fake or an unresolvable target ask); every earlier
  row byte-identical.
- **`drill_sharedkit` (new, T-352)** in `doctor --selftest`: join two projects, a command through each
  launcher, SessionStart through the store's dispatcher, one update moving both with no commit and
  no dirty path, migrate and its revert, in a fake machine — 1 minute for `--only sharedkit` on
  Windows (spine included). It rides CI on Linux, macOS and Windows without touching `.github/`.
- **`kit-mode` (+ a joined testbed, T-352).** A project made by `join` holds the pointer block only;
  13 everyday verbs answer rc 0 through the launcher (`find` of a missing name answers rc 1, as it
  should); `role BUILDER` and `router` are the store's bytes; afterwards no kit file and no `.claude/`
  is in the project. Every earlier case byte-identical.

## 6.22.0 — 2026-11-24

**One kit for the whole computer, built and switched off.**

Everything a shared kit needs is in this release, and none of it runs in an existing install: nothing
writes a launcher into a project and nothing registers the new hook, so a vendored install behaves as
6.21.0 apart from the fixes below. 7.0.0 turns it on. Plan `one-kit`, contracts
`ops/contracts/shared-kit.md`, `ops/contracts/hook-dispatch.md`.

- **The store and the launcher (T-344).** One unpacked kit per version under
  `~/.claude/polaris/kit/<ver>/`, a `current` pointer written by temp file and rename, and a
  project launcher (`kit/ops/launcher`, 55 lines, shell builtins only on the normal path) that hands
  every command to the kit `current` names. A zip whose sha256 does not match is refused before
  anything is unpacked, and `_sha256` gives the same answer from `sha256sum`, `shasum` or python
  (`store-launcher`). `pack.py --dogfood` stamps `zip_sha256:` into the update channel.
- **The machine update (T-347).** In a joined project `update` downloads the next kit, checks it
  against the channel's `zip_sha256:` (no line = not installed), unpacks it beside the old one and
  switches only when every joined project is quiet; otherwise it waits in `kit/next`. No commit,
  no `.claude/` write, in any project (`machine-update`).
- **One hook process per Bash call (T-343, T-345).** The model ban, presence, checkout and read-only
  guards run as functions inside one dispatcher: a Bash call in a joined project starts 1 hook
  process instead of 4. Every guard battery replays byte-identical through it (`hook-dispatch`); the
  stand-down path and unguarded tools give the same verdict with PATH emptied, and the hot path has
  0 lines with `$(`, a backtick or a pipe (`hook-budget`).
- **The protocol at session start (T-346).** The router (`kit/CLAUDE.md`) is 7,884 bytes, from
  11,472 in 6.21.0, under the 10,000-character hook limit; a joined project's SessionStart carries
  the router, the voice line and, with adhd on, the five facts, within 9,000 bytes
  (`session-context`). `role CONDUCTOR` (40,317 bytes) comes in 2 pages of 18,812 and 21,167 bytes,
  both under 28,000 (`doc-server` § 9, measured from an empty repo).
- **Fix: no CRs in the session context on Windows (T-353).** A CRLF checkout's `kit/CLAUDE.md` put
  `\r` into the injected context; `_ds_session` now strips it, and a CRLF router and tail give 0 CRs
  (`session-context` case 5).
- **One `bg wait` length for subagents (T-342).** Measured from a builder subagent: a 200 s
  foreground wait was moved to the background at 180 s. Every subagent recipe now collects with
  `bg wait --max 120`; the landing tail's `--max 300` is unchanged (`handover-stop`).
- **A fix card for a red wave is cut from the wave (T-341).** `claim` cuts a card that owns a path
  the open wave changed, so it lands on the same wave (`wave-fix-claim`); `update --all` keeps a
  joined project instead of removing it (`update-registry`).
- **Proven together.** `kit-mode` adds a joined fixture: `version` runs through the launcher and the
  store's dispatcher answers SessionStart with one JSON object that opens with the router, within
  9,000 bytes; its earlier cases are byte-identical.

## 6.21.0 — 2026-11-24

**Your preferences, once, for every project.**

Answer the setup questions once on a computer and every new project starts from those answers. This
release also prepares for one shared kit per computer (7.0.0) without changing today's installs. Plan
`prefs`, contracts `ops/contracts/machine-prefs.md`, `ops/contracts/doc-server.md`,
`ops/contracts/first-run.md` v2.

- **A machine file under every repo (T-333).** `cfg` reads `$POLARIS_HOME/preferences`
  (`~/.claude/polaris/preferences`, or under `CLAUDE_CONFIG_DIR`) beneath each repo's own lines:
  repo, then machine, then the default. A blank repo line falls through; `autonomy: standard` still
  masks a machine `plan_gate: auto`. `KEYS.tsv` gains a sixth column, `scope` (repo · machine ·
  seed). Every golden and the install drill run with `POLARIS_PREFS=` set and empty, so the owner's
  real file never reaches a test (`cfg-layers`).
- **`polaris prefs` (T-337).** Shows each key's value and where it came from; `--set` / `--unset`
  change the machine file, all-or-nothing; a value that is not a key, a per-project key, an option the
  question does not offer or a forbidden model is refused (`prefs-cli`).
- **Setup asks only what this computer has not answered (T-335, T-338).** `interview --init` works
  before a repo has CONVENTIONS: a machine answer prints as `ANSWERED`, everything else is asked.
  `interview --set … --remember` keeps new answers for the next project. INIT asks only those
  questions (`interview`, `adopt-stub`).
- **The CLI finds its own code and serves its own documents (T-333, T-334, T-337, T-339).**
  `kit_file` reads a kit file from the repo copy when there is one, else from beside the CLI;
  `bash ops/polaris role <NAME>`, `doc <NAME> ["<section>"]`, `router` and `doc --where` serve role
  files and kit documents, paged under 28,000 bytes (`doc-server`). Prose across the kit now names
  these commands instead of `ops/roles/…` and `ops/PROTOCOL.md` paths: the doc-refs sweep finds 0
  left, and the CLI's printed messages name them too, apart from that one kept
  epilogue (`doc-refs`; eight late renderings are the contract's § 6 addendum). Installer prose
  under `skills/polaris-install/` and `install.sh`'s
  `read ops/roles/INIT.md` epilogue (CI greps it) stay as they were.
- **Proven from a kit outside the repo (T-340).** The new `kit-mode` drill runs
  `bash <kit>/ops/polaris` from a repo whose `ops/` holds only the board and CONVENTIONS: `version`,
  `status`, `role BUILDER`, `doc PROTOCOL "THE TOOL"`, `router`, `prefs`, `interview --init` and
  `doc --where` all exit 0, the role file is served byte-identical from the kit, a fixture machine
  file's `voice` is answered and not asked, and `doc --where` says `mode: machine`; a vendored copy
  says `mode: vendored`.
- **Two reads stay on the repo copy until 7.0 (deliberate).** `adopt` still reads `ops/KEYS.tsv`
  and `heal` still copies `DESIGN.md` from the repo's `ops/templates/`; both exist in every vendored
  install today.
- **Fix: a wave no longer re-lands a file another card changed (T-333).** `landed_content_ok` treated
  a path that a sibling card's commit changed after this card's fork point as this card's own work
  and landed it again, which could undo the sibling's change after a walk-away run. The
  `landed-seal` case b2 reproduced the loss against the old code and is green against the new.
- **Test isolation.** `kit/ops/selftest-install.sh` exports `POLARIS_PREFS=`, so a machine file
  with `adhd: on` can no longer turn its adhd case red; all 12 drills pass as before.
  `lib/presence.sh` falls back to the machine home itself when sourced alone (`presence-guard`).

## 6.20.0 — 2026-11-24

**Walk away: approve a plan, leave, and come back to finished work, or to a short list of what needs you.**

The owner's words: runs stalled on a command with no limit on how long it could take, and after three
hours away nothing had changed. This release gives every background job a time limit, keeps an
approved run going until it is either done or parked, and ends every such run with one of two clear
endings. Plan `walk-away`, contract `ops/contracts/walk-away.md`.

- **Jobs that cannot hang (T-318).** Every `bg run` job gets a time limit: `--budget <s>`, or 3 × its
  longest green run, or a default for its kind, never under 300 s. Past its limit the job and
  everything it started is stopped, tried once more, and then reported with exit 4 and one line saying
  how to park it. Also new: `bg reap`, `bg run --steps <file>` and `bg wait --done`. `pulse` gives a
  session woken by a timer one word to act on. `preflight <slug>` lists what needs a person before the
  run starts, and `defer` sets a command aside for the close. `next` names dead cards and crashed
  jobs. The CLI no longer loads the nine self-test modules on every command.
- **The away hooks (T-319).** Approving a plan in auto mode arms the run (`.polaris/run/<sid>.armed`).
  While it is armed, the Stop hook keeps the session working until the work is done; three identical
  stops count as a stall and send a notification. Permission prompts are parked instead of left
  waiting, and are never allowed on the owner's behalf. Keep-awake stops a job that is past its time
  limit. A run that is not armed behaves exactly as in 6.19.0.
- **A Haiku job runner, and nothing else on Haiku (T-320).** The `polaris-runner` agent may run
  exactly `bash ops/polaris bg wait|status|tail <name> [--max|-n N]` and nothing more. Every other
  Haiku session, model switch and spawn is refused exactly as before. A new RULES line keeps
  `model_runner:` off Fable and Opus.
- **Test depth in proportion (T-321).** One shared matcher for file patterns now covers fonts and
  more image and style file types. A `ui` change with no visual check set up says so. An edited test
  always runs. The stamp messages describe what actually ran. `route --role RUNNER` names the runner.
- **Fewer CLI starts for a small change (T-328).** `seal` and `done` run the tune-up checks once per
  landing. The burndown reads the board in one pass. `begin -` takes its draft from stdin. `wrap`
  commits the card's own files. The list of files a card touches is worked out once.
- **Two endings (T-324).** An armed `finish` either ends green or prints
  `finish: parked - <n> waiting on you`, with one `⛔ waiting on you:` line per item (exit 1). Both
  endings close with a `run:` line, and both remove the armed file. `land --express` honours `ui`.
  `notify-gate` now has `stall` and `parked`.
- **The words match the run (T-325).** Every place that gives the hand-to-the-human rule now says the
  same thing: run long mechanical work yourself, detached, and flag only what needs a person. `heal`
  updates the old wording in installed CLAUDE.md files when it matches exactly. Two new headings: PLANNER
  `Needs you before I start` and PROTOCOL `AWAY RUNS — budgets, the pulse, parked`.
- **Fixes found while joining the cards.** Python output in the kit is UTF-8 on Windows (T-329). The
  wave-1 seal goes green again: rules-health counts the runner rule, and keys-drift knows the
  depth-pattern keys (T-331; T-330 was retired in its favour). T-320 and T-329 both changed
  `kit/ops/hooks/model-guard.sh` and its test, and each re-land wrote over the other's change. Main
  ended up with T-329's version and without the runner exception. This release puts both changes back
  together (T-327). The update now treats `.claude/agents/polaris-runner.md` as one of the kit's own
  files, as uninstall already did (T-327).
- **Proven on the joined tree (T-327).** Two new tests run the cards against each other:
  `away-run` (approval arms → a stuck job is stopped → the Stop hook blocks twice, then marks the
  stall → `defer` + `finish` park with one line → `pulse` says parked) and `runner-path` (`route`
  names the runner, the guard lets only it through, and the agent's two commands run against a green
  job and a red one). All 44 shared tests of § 10 pass together.
- **Measured, not built: the quiet-lane tail (T-326).** T-322's timing (`bench.sh --flow`, best of 3)
  put `begin`+`wrap` at 31.25 s before T-318's loader change and T-328. After them it is 27.66 s,
  which is 1.9% of a one-point change from start to finish. The rule for building the tail was over
  30 s, or over 25%. Neither was met, so T-326 is parked in the backlog, not built.
- On this machine, `doctor --fast` runs 299 checks, and the full self-test takes about 12 minutes
  (the baseline).

## 6.19.0 — 2026-11-17

**The smooth run: cards own their tests, a wave's mistakes show up in that wave, and re-planning is a command.**

Built from eighteen gaps written down on 2026-11-17 — twelve from Sonoba's run on 6.17.0, six from this
kit's own 6.18 run. At Sonoba, 24 of the 27 times a builder had to ask for one more file it was a test,
found 25 to 40 minutes into the build; two cards landed 5 failing tests that nobody saw until the end;
re-planning took 124 edits to board files by hand and left 78 cards parked; and 6.18.1 went unseen for
hours because the update check kept its earlier "up to date" answer.

- **A card owns its tests before anyone starts it.** `new` adds to a card, by itself, the tests
  `ops/SURFACES.tsv` maps to its files, and the guide (`<folder>/CLAUDE.md`) of a folder the card adds
  a new file to. A card that only edits files already there gains no guide, so two cards working in one
  folder still run side by side. `new` also lists the test files that mention a card's files and the
  files that use them (at Sonoba, 4 of 12 late asks were files like that); `pack` shows the same list
  first, so a builder asks for what it needs in its first minute. `replaces:` on a card names the old
  thing it renames, so the tests that mention the old name are found too.
- **A wave's mistakes show up in that wave.** Before a wave is joined, `seal` runs the tests mapped to
  what the wave changed, every time, and the whole `test:` for the rest at most once an hour
  (`wave_check:`, 60 by default; `0` = every seal, `off` = only at `finish`). The whole `test:` waits
  for `finish` when nothing of the run is left to build, so a one-wave run, and every single change,
  no longer runs it twice minutes apart (here 22 + 22 minutes, at Sonoba 11 + 11). A failure keeps the
  wave open and names the cards to fix; `seal --no-check -m "why"` is the recorded way past a failure
  that is not the wave's own.
- **Re-planning is commands, not hand edits.** `retire` moves waiting cards aside for the card that
  replaces them and points everything that waited on them at it; `new --retire` files the new cards
  and retires the old ones in one save; `new` puts a batch of drafts in the order they wait on each
  other; `amend --deps` adds or drops one wait with the reason on record; `release --to blocked`
  parks a ready card nobody has taken; `release` removes a card's empty branch; `status --all` lists
  the retired cards.
- **Fewer wrong turns.** `grant` refuses from the card's own folder; `next` answers for the folder it
  is asked from, so a conductor is never told to pick up its builder's card; `approve --plan` makes
  that plan this run's; `handoff --hold` stops at review/ for a card waiting on a yes; a stale
  saved answer about the tune-up is worked out again instead of read as "nothing due".
- **Updates arrive the day they are released.** A typed `update --all` asks for the newest version
  itself, and the daily check asks again when its "up to date" answer is more than an hour old. The
  project list drops a second spelling of the same folder, skips a project's worktrees and forgets
  folders without POLARIS. A project that never saves its own update (`publish: pr`) is no longer
  stuck behind it: the next update recognises its own unsaved files and goes on top. A project that
  was already stuck before 6.19.0 has nothing to recognise yet — save its waiting update once, by hand.
- **The price is closer to the time.** `speed --plan` prices a big card from its points (last plan
  priced 24 minutes; the bigger card took 42) and adds the release checks as their own line: one whole
  test per wave check still to come, plus the one at `finish`.
- **The proof waits instead of failing.** `tools/proof.sh` reads a job GitHub cancelled as "no answer"
  and waits on the push run of the same commit, instead of reporting it as a failure.

## 6.18.1 — 2026-11-17

**The update no longer cancels the tune-up it has just found.**

Two projects on this machine updated to 6.18.0 today and both lost their tune-up on the way. The
update found the layout pass due and wrote that down, then saved its own commit a moment later — and
from then on every command took the note as out of date. So the update ended without naming the
tune-up, `tune` left out its layout line, and `next` sent the session to build instead. Running `tune`
in both projects after the update is how it showed up.

- **`tune` checks the layout note first.** If it is missing or written for an earlier commit, `tune`
  works it out again before reading it, so the layout line is there when the pass is due.
- **The update writes both notes again right after its own commit**, so the line it ends on — and the
  short note at session start — say the tune-up is due when it is. Nothing committed, nothing redone.

## 6.18.0 — 2026-11-17

**The tune-up: every install ends faster than it started.**

Read from the six projects on this machine on 2026-11-17: three had a layout pass due that had never
run, two still landed every card with `integration: paranoid`, one kept `autolaunch_max: 6`, three had
not updated at all (cards sitting in review, or uncommitted edits inside the kit's own files), and
between them they held 96 open cards, most cut under the old 5-point rule — and this kit's own
numbers put a card at about 36 minutes whatever its size. An update refreshed the kit and stopped there. Now it goes on:

- **`tune` says what slows a project, one line each, with the one step that fixes it.** Waiting
  chains that can become one card, a layout pass that is due, a lane limit above what this project
  manages per hour, a whole-suite landing on every card, no fast checks, a kit that is behind and
  why, and unused definitions every context pays for. Settings come back as proposals and are never
  changed for you; the answer is kept in a small file the other commands read for free.
- **`fold` turns a chain of small waiting cards into one card**, its pieces becoming steps, in one
  board save that one undo reverses. Cards that waited on a folded piece wait on the new card.
- **The tune-up runs on its own.** When it is due and nothing is being built or waiting to land,
  `next` and `start` hop to it even with cards waiting — and it never moves a waiting card's files.
  A typed `update` ends by naming it, and an update held back for more than a day now says why and
  what frees it, instead of staying silent.
- **`note` writes one line on your own card, in its own save**, so a builder's `assumed:` line no
  longer rides another lane's board change.
- **A builder one file short keeps its card.** It asks for that one path and is handed it, instead
  of giving the card back and starting over cold.
- **The public-name check stops counting helpers nested inside functions**, so a small private
  helper no longer turns it red.

## 6.17.0 — 2026-11-16

**The hour: a run that used to take most of an afternoon is built to finish in about one.**

- **Your work reaches GitHub once, at the end.** Tasks no longer send their work out one by one as
  they finish; everything stays on your machine until the run closes, then goes out in a single
  push. `status` tells you how much is waiting to go out. Prefer the old way? `push: wave` sends
  each finished wave as it lands, in one push instead of two.
- **One heavy job at a time on your computer.** Test runs and pushes now take turns instead of
  fighting over the machine, so several helpers working at once no longer slow each other to a
  crawl. A helper that is waiting says who it is waiting for; `heavy_slots:` changes how many run
  at once.
- **Fewer, bigger cards.** Work that can only ever happen one piece after another now goes on one
  card of up to 13 points, split into steps, instead of a string of small cards that each paid
  their own setup and landing.
- **A finished task no longer waits for unrelated work.** The last helper out only counts this
  run's own tasks, and when the next task is waiting on work that just landed, the wave closes at
  once so it can start.
- **A price on every plan.** `speed` now shows how long building takes with one, two or more
  helpers side by side, and which number gets the most done per hour here; `speed --plan` gives a
  plan's expected time before you approve it, and the planner re-shapes a plan once when it runs
  over `target_minutes:` (60 by default).
- **The rules say what the tools now do.** The protocol's wording — the size limit on a card, and
  running the whole test suite once per wave rather than once per card — matches the new behaviour.

## 6.16.1 — 2026-11-10

**A plan you approved now covers your older tasks too, so a risky one no longer waits for you while you are away.**

The plan's yes is written onto each of its tasks, in a list of approvals. Older tasks often had no
such list, so the yes could not be written down and a high-risk task still sat waiting for you,
the very stall 6.16.0 set out to end. Now the list is added the moment the yes is recorded, and
everything else on the task stays as it was.

## 6.16.0 — 2026-11-10

**Once you approve a plan and switch to auto mode, nothing in the run waits on you any more. And a small screen tweak no longer pays for the whole test suite.**

On real projects a task took about an hour from start to done, most of it waiting, and a helper
could stop on a question and sit idle for half an hour. This release treats you as gone once you
have said yes:

- POLARIS now knows whether you are here. A plan you approved plus a hands-off chat (auto mode)
  means away. `polaris presence` says `away` or `here` and why. In plan mode, or any mode where you
  click through things yourself, you are here and asked as before.
- While you are away, the question tool is refused before it can stall the run. The helper is told
  to take the recommended option and write it down, or, if there is no safe default, to park that
  one piece and finish the rest.
- A turn that ends on a question while work is left is now sent back to work every time while you
  are away. Before, the second try slipped through.
- Your approval of the plan counts as the approval. A high-risk task that belongs to the plan you
  approved merges without a second yes, and the close lists every task that merged that way.
  Anything outside the plan still waits for you.
- Filing the plan's tasks after your approval is what ties them to it. Typing
  `polaris approve --plan` does the same.
- A new, lighter level of checking called `ui` is for small look-and-feel changes: one or two
  points, and every changed file is a component, page or style file. The new settings `test_ui`
  (which files count) and `qa_parallel` control it.
- At `ui`, the project's lint and type checks run at the same moment and the test suite does not run.
  For everything else, tests, lint and type checks run side by side, then the build, then the live
  tests. `qa_parallel: off` brings back one after another.
- A landing now refreshes the project's knowledge notes once instead of twice. On a fresh project the
  one-call finish went from 55 seconds to 44.
- The guides the helpers follow now say all of this: ask everything while you are here and never once
  you have left, a pull-request project ends with the one pull-request link as its last line, every
  close says how long the run took and where the time went, and the planner cuts work into lanes
  that can run side by side and shows the lanes, waves and an estimated time in the plan.

Good to know: "approved" means a plan approved in plan mode in that session, or recorded with
`polaris approve --plan`. Going back into plan mode makes you "here" again. `autonomy: standard` in
`ops/CONVENTIONS.md` keeps the old ask-every-time behaviour. The run still parks what has no safe
default, such as a paid service or deleting data, and says so at the end. For now the express lane
and the speed counts treat `ui` like the level above it: more checking, never less.

## 6.15.0 — 2026-11-10

**Several pieces of work can now finish at the same moment, and every one of them lands. On a real project, four tasks handed in together used to leave one stuck and three marked done without their work arriving; now all four land, and the new race check passed five runs out of five.**

On a busy project, finished work used to trip over itself. This release makes each piece of work
take its turn, and double-checks that nothing goes missing:

- Each piece of work now takes one "my turn" ticket when it lands and keeps it through the whole
  landing, the final seal and the bookkeeping. Others can no longer slip in between the steps.
  Who does the sealing is decided inside that turn, from the board itself.
- A command that was waiting for its turn could quietly die when the other one let go at just the
  wrong moment. It no longer can.
- Before a finished task's branch is cleaned up, POLARIS now proves its files really are on your
  main version. If any are missing, it puts back only those. It never deletes the only copy.
- Sealing a wave checks what it just merged. A run is no longer called complete while a finished
  task's files are missing, and when a check is red, you are told which one and shown the last 20
  lines of it.
- A new acceptance check hands in four tasks at once. It failed before this fix and passes now.
- A task's own checks now run side by side: one line names several and runs them together. Twelve
  that took about 12 minutes one after another now take a few.
- Tasks that are only waiting no longer hold an update back. Projects with planned work waiting had
  stopped updating themselves, and one was stuck on a two-month-old version. Now only work that is
  actually being built or landed holds an automatic update back.
- The guides the helpers follow now say all of this: work lands itself, an integrator is only called
  for what refused to land, and the waits in the examples are shorter.

Good to know: `landing: integrator` in `ops/CONVENTIONS.md` is still there if you want every landing
to go through one integrator. If another piece of work fails to land, the last one out may leave the
wave open instead of sealing around it. Nothing is lost, and the end-of-run message names it. The
first update from an older version is still done by the old updater, same as before.

## 6.14.0 — 2026-11-09

**Work now takes minutes, not hours. On this project, a wave of finished work used to wait about 80 minutes to land and another 50 for its checks; it now lands in about 5.**

The slow parts of a run were not the thinking, they were the waiting. This release removes the waits
and sizes the helpers to the job:

- Helper agents are sized to the task instead of all running at full effort. Small mechanical jobs
  use a lighter model at low effort, ordinary tasks use medium, and big or risky ones use high.
  Before, a one-line change could burn 73,000 tokens of thinking. Nothing to set up: it applies when
  you update.
- The acceptance checks run side by side, 12 at a time. On this project that took them from about
  25 minutes down to about 7.
- Sealing finished work no longer rebuilds the knowledge base slowly. It does it in one pass, which
  went from 40 seconds to 9 here.
- An update now saves its own files as one tidy commit, then brings your other idle projects on the
  same PC up to date in the background. It never publishes anything, and it only saves when that is
  safe: you are on your main version, nothing is waiting to be saved, and you are not in
  pull-request mode.
- Two new commands for a small change: `polaris begin <draft>` files, routes, claims and briefs it in
  one call, and `polaris wrap` proves, lands and finishes it in one call.
- The end of a run no longer stalls on housekeeping. An over-long lessons list or map is now advice,
  not a failed check. A task's own checks are not repeated when nothing has changed. Leftover merged
  branches are cleaned up for you.
- The line in each project's CLAUDE.md that said "never name a model" updates itself, so the sizing
  above works everywhere.

Good to know: POLARIS never picks Fable by itself. The `effort_*` and `model_*` keys in
`ops/CONVENTIONS.md` change the sizing, and setting any of them to `inherit` goes back to "same as
the chat".

One update is still left for you to save: the jump from an older version to this one is done by
the old updater, so its files wait for your commit as before. From here on updates save
themselves, and `polaris update --all` run from an updated project saves in every project it
updates.

`polaris wrap` cannot remove the folder it is running from, so that one task folder stays until
the next `finish` run from the project folder clears it. There is nothing for you to do.

## 6.13.0 — 2026-11-07

**The layout pass, hardened. It now runs start to finish on its own, moves whole features only, and reports its true before-and-after. And `polaris new` files new tasks in one command.**

The first real layout pass did its job, but it needed seventeen workarounds along the way. This
release fixes each one where it started, so the pass now runs from start to finish by itself:

- It picks the guides for the folders it creates, and writes every guide it picks.
- The before-and-after it reports is the real one, the same your project shows once its work is in.
- It moves whole features only, at most 25 files at a time. A feature that does not fit waits whole
  for the next pass, and it really does come up then: the pass's own moves no longer count as one
  big change that ties every feature together.
- With nobody there to answer its questions, it takes the safe choice for each one: it leaves that
  item where it is and writes it down as left for you.
- A run that goes past midnight still wraps up. And a wrap-up that is refused no longer leaves your
  project stuck halfway: it goes back to its main version and says what to fix.

On the practice shop POLARIS uses to rehearse the pass, one pass now gathers checkout, billing and
profile into a folder each, and cuts the folders an average change touches from 2.80 to 1.33.
Search's eight files wait, whole, for the next pass.

`polaris new` files new tasks in one command, where each part of POLARIS that files tasks used to
write them out by hand. Each one gets the next free number and is checked before it goes on the
board, and if anything is wrong, nothing is written at all. A task that shares a file with work
still open, including work that is done but still waiting to be folded in, now waits for it instead
of being built beside it. Small one-off changes, the planner and the layout pass all file their
tasks this way, and `ops/MANUAL.md` keeps the by-hand steps for tools that cannot run commands.

- The first update from an older POLARIS now tells you when the layout pass is due, as later updates
  do. Before, that first update never mentioned it. Updates also stop telling you to finish a step
  they already took care of themselves.
- An update no longer rewrites your project's `.claude/settings.json` when nothing in it changed.
  When something does change, the file keeps its own line endings, instead of every line being
  rewritten on Windows.
- The short map of where things live in your `CLAUDE.md` no longer lists folders that are gone, and
  a guided folder's name no longer shows up in it twice. `polaris drift` now points out each line of
  `ops/MAP.md` that names something that is gone, and the review between sprints can clear those
  lines on its own.
- A task written from the task template no longer picks up the template's own guidance notes as if
  they were its files or its contract.
- Fable is yours to pick again in any project. It is back in the model picker, and a session you
  start on it is never stopped. POLARIS itself still never picks Fable, and Haiku stays blocked.

Good to know: before every release, the whole pass is now rehearsed on that practice shop on
Windows, macOS and Linux, so these fixes stay fixed. Tasks already on your board need nothing:
`polaris new` only changes how new ones are filed.

## 6.12.0 — 2026-11-06

**Fewer lookups, found and fixed by POLARIS itself. POLARIS now notices when a project's layout makes agents jump between folders, measures it, and tidies it up on its own at the end of a run. And a run no longer stops in the middle to ask you something.**

When one feature's files are spread across many folders, every change sends an agent hunting
through all of them, and every extra lookup costs you time and tokens. `polaris hops` measures how
many folders a typical change touches and works out one home for each scattered feature. When a
layout pass would really pay off, POLARIS runs one by itself at the end of a run, and it keeps only
the moves a check proves changed nothing but where files live. A move it cannot prove is skipped and
written down with its reason in `ops/LAYOUT.tsv`, so it is never offered again. That file is yours:
updates never touch it, and a `keep` line in it holds any file or folder where it is.

- A folder can now carry a short guide, its own `CLAUDE.md` saying what lives there. Every agent that
  builds in a folder gets that guide handed to it at the start, without going to look for it.
- A short map of where things live can sit in your project's `CLAUDE.md`, which every session already
  reads. New projects and every layout pass get one, `polaris where --write` adds it to any project,
  and it stays up to date as work finishes.
- The knowledge base POLARIS reads before it searches now builds itself when it is missing.
- Brand-new projects start tidy: setup builds the knowledge base and the map, and the first plan keeps
  each feature's files together in one folder.
- A guide that still points at a file that has moved or gone now gets a gentle warning. It never
  stops the work.
- A run no longer stops in the middle. Every question comes first, in one round before work starts.
  Anything that still needs you is parked while the rest finishes, and the close says plainly what
  waits on you, with a one-line reason beside each parked task.

Good to know: a layout pass only comes up when it would cut the folders a typical change touches by
at least 15%, or when three or more sizeable folders have no guide yet. It stays quiet on small
projects, and after a pass it waits for 30 more changes before it can come up again. After an update
you typed, it runs straight away if nothing else is going on, or when your next piece of work wraps
up if something is; an automatic update only mentions that it is due. To turn it off, add `hops: off`
to `ops/CONVENTIONS.md`. With `autonomy: standard`, POLARIS still asks each question the moment it
comes up, as before.

## 6.11.0 — 2026-11-04

**One request, one link. On a repo that needs pull requests, a whole run now finishes with a single link to approve, and the agent no longer stops to ask "continue?" in the middle.**

Before, every layer of dependent tasks needed its own merge, so one request could turn into six pull
requests and five stops. Now the work stages on your own computer: tasks reach done, the next ones
start straight away, and nothing waits on you. At the end `finish` pushes one `ship/<date>` branch and
prints one link. `polaris sync` notices when you have merged it and folds it in by itself, at the start
of the next request.

- Small requests on a pull-request repo take the one-context solo lane again, instead of the full
  planning ceremony.
- The agent no longer ends a turn with a "continue?" question while the approved plan still has work left.
- The run limits (task count and time) no longer cut an approved plan short.

Good to know: on a pull-request repo, your local main now runs ahead of origin until you merge the link.
And `seal` no longer pushes `integrate/<date>` in that mode (a branch already pushed by an older run still
works with `seal --sync`).

## 6.10.1 — 2026-10-28

**The speed report now stops at a time limit instead of taking minutes on a big repo.**

`polaris speed`, and the speed report shown at the end of `update`, now stop at a 20-second
budget. When a repo has too much history to read in that time, the report prints "stopped early at
the time limit" along with the counts it reached so far, instead of making you wait.

Also fixed: an internal clean-up step in one of the self-test drills, a problem that had only
shown up on Windows. Nothing about how POLARIS behaves for you changes.

## 6.10.0 — 2026-10-28

**One yes, hands-free. Approving the plan once now covers every risky step it names, so auto mode
runs to the end without stopping to ask again. Risky work no longer drags the whole test suite
along, Python projects get related-only testing, and `update` now shows you the speedup.**

`polaris approve --plan` records your approval once for a whole plan. It covers every risky scope
that plan names: merges of `risk: high` tasks, `ask` rules, and the schema, dependency and delete
steps a task declares with the new `needs:` field. Auto mode then runs hands-free to the end.
`autonomy: standard` keeps the per-merge stop. Anything the plan did not name still asks, and
force-pushes and secrets still always ask.

A `risk: high` task no longer forces the whole suite: how much gets tested follows the paths that
actually changed. `integration: paranoid` now re-checks each land at that same depth rather than
re-running everything, so the old slow-suite hint is gone, as its advice no longer applies.

Python changes now run only the tests that import them, found through an import graph. A change
that mixes node and Python runs both. Anything with no related test still falls back to the full
run.

`polaris speed`, and the same report at the end of `update`, looks at the repo's own last 30
commits and shows how much less it will now test. It also adds a line for each setting still
slowing things down, with the exact line to change.

## 6.9.0 — 2026-10-27

**A run now stays on the request that started it. A text or styling change skips the full suite.
PowerShell reads stop interrupting plan mode with a prompt. And a spike into a System-1 model for
test depth came back a clear no, for now.**

Before this release, `triage`, `next`, a bare `claim` and `finish` all read the whole board, so an
old leftover task could quietly run ahead of the thing you actually asked for — the incident that
named this release. Now `triage <ID…>` can be pointed at the specific task or tasks a request
produced, and only those count toward the lane it picks. The session remembers which plan it is
working on, so a leftover with no plan, or a different one, gets queued instead of jumping the
line. Draining a board now defaults to staying on that plan rather than taking anything next in
line, and a leftover that does not belong to the current request can be parked straight to the
backlog with one command instead of sitting in the way.

Work is now sized by how much checking it actually needs. A change that is only text or styling
gets a light pass instead of the full test suite; riskier changes still get the full check. `qa`
and `land --express` pick the right depth automatically, and every one of those decisions is
written to a small log so it can be reviewed later. The time a sprint reports now breaks out how
many suite-minutes were skipped this way, and builders are pointed at what they touched rather than
the whole suite by default.

PowerShell commands that only read things — status checks, listings, and the like — no longer stop
to ask for approval while a plan is being reviewed; only commands that change something still ask.

Checks are now change-sized: they match the size of the change, even in a repo that has never had a green run. With no
earlier green run to compare against, a run used to treat everything as changed and pay for the full
suite. It now looks only at what the run itself landed, so a run that only touched docs or styling
skips the suite entirely. When a change does touch code, `qa`, `land --express` and `depth` ask the
project's own test runner (vitest or jest) which tests relate to the files that changed, and run just
those. One shared decision serves all three, and a new `test_related:` setting turns it off with `-`.
Python projects and anything without an installed runner behave exactly as before.

The slow live `uat` check is held back on these smaller runs and one line says so. Every run also
prints one depth line saying what it chose and why. When the answer is the full suite, that line names
what forced it and how long the last full run took. And `polaris depth --commit <sha>` answers "why
would this commit be slow?" without running anything or writing a thing.

`docs/spikes/tev1.md` records a spike into letting a small model choose test depth on its own. The
verdict is no-go: it did not clear the bar against the plain rule-based approach, so depth stays
rule-based for now.

## 6.8.0 — 2026-10-12

**A helper can no longer try harder than the chat that sent it. If you turn the chat's effort down
while helpers are still at work, POLARIS lets them finish and tells you once, without stopping or
restarting anything. And "Use REA to…" now means the same thing in every POLARIS project.**

You pick how hard a chat thinks: low, medium, high, xhigh or max. Until now a helper could quietly
ask for more than that. It could request `max` from a chat set to `high`, or come from an agent
definition that always runs at `xhigh`. The model guard already checks every helper for banned
models, and now it checks effort too. A helper may run at the chat's level or lower, never higher. A
request above that is refused with one line naming the level to drop to. A helper started by another
helper is held to the lower of its parent's level and the chat's. When the guard cannot tell a level,
it lets the helper through, the same way it has always handled a check it cannot answer.

If you lower the chat's effort mid-run, helpers that simply follow the chat pick up the new level on
their next step, so nothing needs to happen there. A helper that was told its own level keeps it. For
that one, POLARIS shows one plain notice and tells the chat once. The helper keeps working and is
never restarted unless you ask.

"Use REA to…" now works in any POLARIS project that has REA, the reverse-engineering kit. REA gathers
the evidence first. A question then gets an answer, and a build request goes through the usual
routing with that evidence attached. That is one short line in the protocol every chat reads.

Two studies ship with it. `docs/spikes/effort-live.md` records which events carry the chat's effort,
how a notice reaches you, and a live test run by the conductor. It confirmed that helpers which follow
the chat change level mid-run, and that a helper given its own level stays there: one sat at `xhigh`
under a `medium` chat, which is the gap this release closes. `docs/spikes/laya-jev-rea.md` is REA's
study of Laya and Jev, the groundwork for the next sprint. Neither shipped Laya model beats a plain
guess yet, so Laya does not choose effort yet, not even silently in the background. The study also
measured what REA costs every chat.

**BREAKING:** a helper asking for more effort than its chat is now refused, and that includes one
whose agent definition sets a higher `effort:`. Ask again at the chat's level or lower, or raise the
chat's effort first. No other gate moved. This release does not install, set up or update REA for
you: REA is still yours to install, and its connection settings are exactly as you left them.

| | before | after |
|---|---|---|
| a helper asking for more effort than its chat | allowed; a `max` helper could run under a `high` chat | refused, with one line naming the level to ask for |
| an agent definition that always runs at `xhigh` | ran at `xhigh` whatever the chat was set to | refused under a lower chat; the same helper asking for the chat's level is allowed |
| lowering the chat's effort mid-run | a helper with its own level kept running above the chat, and nobody was told | it keeps running and is never restarted; you get one notice, and the chat is told once |
| the model guard's time per tool call | — | a median of 86 ms against a 74 ms shell floor on this machine, well inside its 374 ms budget |
| "Use REA to…" | no shared meaning; each chat guessed | REA gathers evidence first, then the request is answered or routed; 155 bytes added to the protocol every chat reads |
| what REA costs a chat | unmeasured | about 5.8 kB per chat and per helper when REA is connected, on top of the 17.7 kB POLARIS already measures per chat |
| Laya choosing effort | an open question | measured: neither shipped model beats a plain guess, so it waits for the next sprint's training |

## 6.7.1 — 2026-09-24

**A folder named like the base branch made POLARIS silently miss work that had already landed.**
A real install had a `main/` folder. With that, git refuses a bare `main` ("both revision and
filename"), and because POLARIS hides git's error text, four lookups quietly came back empty: the
"is this task landed?" check that `done`, `sweep`, `seal` and `report` rely on, both `history` views,
and the sprint list the report and the brain read. Each of those four git calls now says plainly
that `main` is a branch, so a folder of the same name can no longer blind them. A new check,
`bare-ref-folder`, builds a repo with exactly that folder and fails if any of the four goes blind
again. **BREAKING: none.**

## 6.7.0 — 2026-09-24

**POLARIS had grown slow exactly where nobody looks — in the hooks that run before every tool call
and every edit, and in the audit every close runs — and the slowest of them was quietly letting the
model ban through. 6.7.0 makes each one cheap, and ships the release that never went out: 6.6.0,
"The gallery and the bar".**

From 2026-09-15 the machine-wide model guard worked out which model a session was on by scanning the
transcript before every tool call. A median Read went from 0.03 s to about 0.8 s, and when a
conductor started several agents at once the scans piled up past the hook's 5-second limit — six
times in one day — and a hook that times out lets the call through. So the ban was weakest at exactly
the moment it mattered most. Around it, the ownership guard charged every edit 2.5–3.1 s; `drift`,
which every `qa`, `finish`, promotion and plan runs, took twelve minutes; `next` took long enough
that the re-anchor after a compaction never arrived; and the end of a run paid for the full suite
twice. Sprint 17 measured each cost, removed its cause instead of raising its budget, and checked
that the answers did not move: the ownership guard's verdicts are identical, and every `drift`
finding line and `pack`'s output are byte-for-byte what they were. Beside it ships sprint 16's work,
built on 2026-09-17 and never tagged: a visual task is now photographed before AND after, filed
under the screen's human name, captioned with what the builder saw, and gathered into one gallery
the owner opens — measured against `ops/DESIGN.md`, a design bar every repo now carries.

**BREAKING:** spawning the built-in `claude-code-guide` agent type is now refused — it always runs
Haiku, which is forbidden; use a general-purpose subagent or WebFetch instead. And re-arming the
machine writes an `availableModels` allowlist into `~/.claude/settings.json` when there is none,
`["opus", "sonnet", "haiku"]`; a list you already have keeps every entry except a Fable one. No
other gate moved in the speed work. The one gate this entry moves besides those is 6.6.0's, and only
in a repo that sets `visual:`: a visual task now hands off with two captures and a `--saw` sentence
(`--no-before "<why>"` for a screen that did not exist before).

| | before | after |
|---|---|---|
| every tool call — the machine-wide model guard | a median Read took 0.03 s until 09-15, then ~0.8 s: 0.5–2.3 s per call spent scanning the transcript, and 6 hits on its 5 s timeout in one day of agent fan-out — each one a call let through | 57 ms on a quiet box, against a 55 ms bash floor: one line read from a per-session state file |
| every edit — the ownership guard | 2.5–3.1 s quiet, 3.2–4.9 s loaded | ~0.2 s quiet, ~0.5 s loaded; every verdict identical across 56 side-by-side cases |
| `drift` — run by every `qa`, `finish`, promotion and plan | 720 s on the live board | 5.4 s, with a byte-identical verdict |
| `next` | 7–28 s; scanning the background-job folders alone took 6.6 s | ~2 s; the folder scan takes 79 ms |
| session start — the update hook | ~6.6 s, and every `update` re-exec leaked a 1.1 MB temp copy | ~0.44 s; the re-exec deletes its copy when it exits |
| full suites per close | two, whenever EVOLVE moved HEAD after the final `qa` or leftover branches threw a green suite away: ~800 s per affected close | one — EVOLVE runs before the final `qa`, and `qa` keeps a green stamp when the only reds are leftover branches; 3 of the 3 remaining cases covered |
| a Fable or Haiku spawn, switch or subagent | a subagent's own model was invisible, so `claude-code-guide` (pinned to Haiku) slipped through; a timed-out guard let the call through | refused at the switch, at the spawn and in the subagent's own transcript; a subagent that still ran on one is flagged afterwards; the harness offers no Fable at all |
| a PowerShell `git switch main` in the shared checkout | passed untouched — the guard watched Bash only | refused, as in Bash; so is `git restore`, and `git branch -d` is allowed |
| a screenshot (6.6.0) | one capture, taken afterwards, flat in `.polaris/shots/T-042-home.png`; a `saw:` line in a report nothing kept | before AND after, filed under the screen's name (`.polaris/shots/homepage/universal-search-bar/`), with `--saw` saved as the caption beside them |
| where the pictures are (6.6.0) | nowhere a human looks | `polaris shots` writes one `INDEX.md`; with `gallery:` set, `done` publishes each screen's newest capture and caption as a committed gallery |
| the design brief (6.6.0) | retyped into every visual task, or forgotten | `ops/DESIGN.md`, once per repo — INIT writes it, `heal` adds it to repos that predate it, `doctor` says when nobody has filled it in |

- **The model guard reads one line, not the transcript.** `SessionStart` and `PostModelSwitch` write
  the session's model to `~/.claude/polaris/model-state/<session_id>` (an id that is not plain
  `[A-Za-z0-9_-]` writes nothing), and every tool call reads that one line. Only when the file is
  missing does it fall back to the transcript — one `grep` over the last 64 KB instead of a bash
  loop, so a 64 KB Workflow line whose model sits far from its end still gives the right verdict.
  Every fail-open exit the old script had is still there.
- **The ban no longer rests on one mechanism — six veto layers** (`ops/contracts/speed.md` § 2): the
  harness's own `availableModels`, with no Fable in it · a `PreModelSwitch` that refuses the switch
  itself · the per-call guard, which judges a subagent's calls by ITS transcript, not its parent's ·
  a spawn check on `Agent`, `Task` and `Workflow` that refuses a requested Fable or Haiku model, and
  the `claude-code-guide` type, before anything starts · a `PostToolUse` caveat telling the parent to
  discard a subagent that somehow ran on one anyway · and `route`'s `model_denied`, unchanged. Haiku
  stays refused everywhere in this release. The installer registers the four new events beside the
  existing one — merged, idempotent, never clobbering a hook of your own.
- **Every edit does the cheap work first.** The ownership guard started three git processes and the
  whole `polaris _guard` CLI for every write, and one content rule for one file sent every write
  through python. Now one `git rev-parse` returns everything it needs, a builtin loop over
  `RULES.tsv` with the CLI's own `match_one` decides whether any rule could fire, and the CLI starts
  only when one could — python only when a content rule's scope matches the path and the payload
  carries a `\u` escape.
- **checkout-guard covers PowerShell.** It stops any session switching the branch of the shared
  primary checkout, and it was wired to Bash alone on a machine whose primary shell is PowerShell. It
  now watches both, reads PowerShell's `{ }`, `if (…)` and `foreach (…)` forms, keeps a quoted `;`
  whole, refuses a `git restore` that rewrites the primary's working tree, and stops refusing
  `git branch -d`, which never touches it. `install.sh` merges the new matcher into a repo that has
  the old one, once.
- **Session start does nothing on a normal day.** Before it starts the CLI, the update hook checks in
  plain bash, with no child process, whether it already checked today and nothing newer exists — and
  stops there when so. The kit repo itself is skipped outright. `update`'s re-exec deletes its
  temporary copy when it exits.
- **`drift` in seconds, and `check` tests the tree it runs in.** Nearly all of `drift`'s twelve
  minutes was its dependency check re-reading every task, finished ones included, once per
  dependency. It is one awk pass over every column now, and the cruft checks loop over the few
  `feat/*` branches that exist instead of over `done/`, with no `basename` fork per file. Every
  finding line is byte-identical. One new line is advisory only —
  `advisory: orphan branch feat/<name> — no task in any column` — never counted, and never a red for
  `drift --strict`, `qa` or `finish`: an orphan may hold unmerged work, so it is never auto-cleared.
  `check` run from a builder's worktree now tests that worktree (it used to test the primary and pass
  having proven nothing), and `check --only <glob>` that matches nothing exits 1.
- **`next` in about two seconds, and it says why it held something.** A `basename` process per
  background-job folder became shell builtins, `.prev` archives are skipped first, and folders older
  than 7 days are pruned — never a live job. When `next` declines to promote planned work it now
  prints a held reason for all four ready-gate failures (contract missing · points outside 1–5 · a
  dependency not done · an ownership overlap); three of the four used to drop the task without a
  word. And the brain's kickback parser, which could never match a kickback event, works — the
  "what came back" lessons are no longer always empty.
- **One suite per close.** CONDUCTOR step 7.5 runs EVOLVE before the final `qa`, so the last suite
  certifies the tree that ships. `qa` writes its suite stamp when every suite key is green and the
  only other reds are leftover branches — it still exits 1 on them, but the next `qa` at that HEAD
  runs no suite. MAP Deltas over 20 and LEARNED over 8 stay hard gates, with no stamp. And
  `land --express` runs the task's `verify:` lines before `seal`, so a red one unwinds the landing
  and kicks back instead of being found after it. No gate got weaker.
- **`pack` makes one index call.** `find --api` takes several globs and builds the index once, and
  `pack` asks for its whole owned list in that one call — its output is byte-identical. `claim`'s
  note about the working folder now says what is true for a subagent: its Bash resets the folder
  between calls, so use absolute paths.
- **A meter, so it stays fast.** `bash ops/bench.sh guards` times each hook against a side-effect-free
  input, best of N, in a throwaway HOME, and holds it to a budget set by the machine's own floor
  (`bash -c true`): model guard floor + 300 ms, ownership guard floor + 600 ms, checkout guard and
  readonly-allow floor + 150 ms; any `OVER` is rc 1. The sprint's last lane proved every guard inside
  its budget, and `api-kit` now indexes the tree it runs in, so from a worktree it no longer checks
  the primary by mistake.
- **The Laya spike** (`docs/spikes/laya-s1.md`) — the verdict for the System-1 router planned for
  6.9.0, so that sprint builds on facts instead of redoing the work. Laya answers in 230 ms p95 on
  this machine's GPU against 2,363 ms on the best CPU path, so it runs on the GPU. Zero-shot it scores
  no better than always guessing the most common answer, so the router starts in shadow mode, and
  acting on its choices waits for a fine-tuned checkpoint. Of the three harness levers probed, a
  PreToolUse hook can set a spawn's model (yes), writing `autoCompactWindow` mid-session changes
  nothing until the next session (no), and a UserPromptSubmit `systemMessage` reaches only the human
  (partial).

The 6.6.0 half, built in sprint 16 and never tagged:

- **Before AND after, under the screen's name.** A task names its surface in a new `screen:` field —
  `Homepage / Universal Search Bar` — and its captures land in
  `.polaris/shots/homepage/universal-search-bar/` instead of flat under a task ID. It is the one place
  a human string becomes a path, so the slug refuses `..`, absolute paths, drive letters, backslashes
  and more than two levels, and falls back to `misc/`. `pack` asks for the BEFORE shot as well as the
  after — looking at a screen before you overhaul it is half the point — and names `ops/DESIGN.md` as
  the bar it has to clear.
- **`handoff --saw`, and a gate that counts two.** `handoff [ID] [--saw "…"] [--no-before "<why>"]`:
  a visual task needs two fresh captures and a non-empty `--saw` sentence, which becomes the caption;
  `--no-before` covers a brand-new screen and records why. The gate counts captures and never reads a
  filename — POLARIS ships no capture tool, so demanding `*-after-*.png` would leave visual work in
  every older repo un-handoffable — and a flat pre-6.6 `.polaris/shots/<ID>-*.png` still counts and is
  filed into the screen's folder. `--saw` is checked for being non-empty and nothing more: a validator
  cannot tell whether anyone looked. Every printed ship recipe carries `--saw` inline, because a
  detached job has nobody to answer a prompt, and every positional `handoff` call works unchanged.
- **`polaris shots`, and a gallery you can show someone.** `polaris shots` regenerates
  `.polaris/shots/INDEX.md` — one file that renders in a Markdown preview, grouped by screen, newest
  task first, before and after side by side under the caption. Set `gallery:` (say `docs/screens`)
  and `done` copies each screen's newest capture and caption into it, replacing in place so the repo
  does not keep growing, on the commit `done` already makes: no second commit, and no new lease —
  taking one inside `done` would deadlock the self-landing path. `install.sh` marks
  `docs/screens/**/*.png -text` so a Windows checkout cannot mangle them.
- **The bar — `ops/DESIGN.md`.** A template of 60 lines or fewer: a `## THIS PRODUCT` slot the repo
  fills in one sentence, seven concrete signs of AI slop to fail a screen against at a glance, and
  pointers to `apple-design`, `frontend-design` and `make-interfaces-feel-better` instead of a copy of
  them. INIT copies it once and asks one look-and-feel question. `heal` copies it into every repo that
  predates it and never over one that exists — it is the owner's, like `ops/CONVENTIONS.md`. `doctor`
  says when `## THIS PRODUCT` is still empty. The Planner names the screen and folds the bar into the
  acceptance; the Integrator opens the pair and reads the caption, and a caption that does not match
  the picture is a kickback.
- **What rode along.** The visual code moved into its own module, `lib/visual.sh`, before a line of it
  changed — proven by a golden left untouched. `ops/VISUAL.md` got the RULES guard its contract had
  always claimed, and `ops/DESIGN.md` deliberately got none. Two goldens that had sat red for days
  after the 09-15 model ban are re-pinned: `rules-health` (18 rules) and `route-tier`, which now
  expects the refusal and proves a legal model still gets through. And two new goldens walk the new
  work in throwaway repos: `shots-gallery`, backward compatibility included, and `heal-design`.

**If you are already installed, you need do nothing for the speed** — the session-start hook updates
a quiet board on its own, and the repo's guards come with the kit. The machine-wide pieces, the model
guard's new events and the `availableModels` list, arrive the next time the machine is armed. For the
gallery: give a visual task a `screen:`, set `gallery: docs/screens` in `ops/CONVENTIONS.md` when you
want a committed set, and run `bash ops/polaris shots` to see what you have. Then write the one
sentence under `## THIS PRODUCT` in `ops/DESIGN.md`.

## 6.5.0 — 2026-09-15

**BREAKING for anyone who set `model_strong`/`model_mid`/`model_cheap`: Fable and Haiku are now
forbidden outright, and POLARIS names no model at all.**

One day of ordinary work took a separate weekly model limit to 87%. `model_strong: fable` plus
`route` returning `strong` for every planner, integrator and evolve role — and for every task at 5
points or non-normal risk — sent a dozen subagents to the most expensive model available, several
over 300k tokens each, on work nobody asked to run there. Nothing in the system noticed, because
nothing in the system was counting.

- **`core.sh model_denied`** refuses `fable` and `haiku` at the only two places a model name can
  reach a spawn: the `model_*` config values and a task's literal `model:` frontmatter. It is a **kit
  constant** — no key reads it, so no repo can widen, weaken or disable it, and updating the kit on
  any machine carries the ban. A refused name is never printed; `route`'s line 1 is unchanged, so
  every caller still branches on the bare tier word, and the spawn simply inherits the session's
  model. That is the contract's existing "unset" path, not a new one.
- **`kit/ops/hooks/model-guard.sh`** stops a session that is *already* running a forbidden model:
  a machine-wide PreToolUse hook that refuses every tool call with one line until you switch. It
  **fails open** on any doubt — no transcript, unreadable, no model recorded, malformed JSON all
  allow — because a guard that failed closed would brick every session on the machine. Armed by
  `arm_machine()`, so it covers projects that have never had POLARIS installed.
- **`polaris heal`** runs automatically on every install and every update: it comments out any
  forbidden `model_*` a stale config still carries, and appends the efficiency rules to the repo's
  own `CLAUDE.md` once. Append-only and marker-guarded — it never edits your prose, never deletes,
  and never rewrites a legitimate choice like `model_mid: opus`.
- **The 🚩 handover, and commands that actually run.** Long, mechanical, judgement-free steps are
  handed to the human instead of costing a context — a release once burned two hours on ten
  commands. The block must run first try in *their* shell: one command per line, never `&&`
  (PowerShell has no chain operators), no bash-only syntax, no placeholders. Four places where
  POLARIS itself handed out chained commands are fixed.
- **The mission, in `PROTOCOL.md` § TOKEN DISCIPLINE**, carried by every role and subagent: spend is
  the owner's money and the supply is fixed; one context beats three; run the smallest check that
  proves the change. A budgeted stop now hands the rest over rather than just stopping, and reads
  its caps from the repo's config instead of the defaults in the role file — a run stopped at 90
  minutes against a real ceiling of 360 for exactly that reason.

---

**What POLARIS learns about your repo used to die with the session that learned it — and the kit
that could have carried it never reached the repos furthest behind.**

Every sprint on this board re-derives the same facts: which golden couples every lane that touches
it, what keeps going wrong in `observe.sh`, why three role files co-change as a trio. The board holds
that knowledge — the best lesson on it is nineteen lines long — and a builder used to receive exactly
one of those lines, as a grep hit. 6.5.0 gives POLARIS a way to write that knowledge down **as a
skill of its own**, and a way to stop paying for it: every skill it writes is born hidden, at zero
prompt bytes, and only a human puts one on the shelf that rides every session. The other half of the
release is reach. `update --all` was built to bring every install on a machine current and could not,
because it asked each repo's *own* updater to do the work — and a 5.24.0 install has no `--auto` to
answer with. It now runs *this* kit's updater inside each repo, so the further behind an install is,
the more this release matters to it. Around those two: the suite stops re-running for a housekeeping
nit, the burndown writes itself, an unsatisfiable `verify:` line is one command instead of a round
trip, and `promote` is a real command. **BREAKING: none.** Every skill is born hidden, the walker
changes nothing a repo did not already ask for, and no gate moved.

| | before | after |
|---|---|---|
| what POLARIS knows about a surface the board keeps returning to | re-derived every session from grep lines; a 19-line lesson reached a builder as one line | `skill gaps` names the surface, `skill propose <glob> --write` writes the skill; `pack` names it before the first edit and prints whole trap bullets |
| what a skill costs | its `name:` + `description:` ride every session and every subagent in the repo — 827 B for `polaris` alone, ~206 tokens per context, forever | born hidden (`disable-model-invocation: true` = 0 B); a shelf of 1,600 B in all and 320 B per skill, filled only by a human's `skill promote` |
| "change the search bar and POLARIS already knows about it" | a skill has no `paths:` — it cannot load itself | the twin: a `.claude/rules/<name>.md` with `paths:`, proven to load the moment a matching file is read — three headless sessions, before a line of skill code existed |
| a skill nobody uses | stays, forever | `skill prune` reads `EVENTS.ndjson`: no hit in 40 done tasks ⇒ demote, none in 80 ⇒ archive; `--apply` moves, never deletes; `restore` brings it back byte-identical |
| `update --all` on a 6.2.2 or 5.24.0 install | `⛔ update: unknown flag --auto` — the further behind, the less able to accept | this kit's updater runs inside each repo; `--major` applies MAJOR bumps too; registry entries whose path is gone are pruned |
| a self-landing lane's own `feat/<ID>`, left behind by design | `drift` called it cruft after the suite, `qa` went red, no stamp — `finish` paid the ~12-minute suite again | three classes: *waiting* (live worktree, silent) · *clearable* (proven landed, cleared before `drift` looks) · *diverged* (reported, never auto-deleted) |
| the burndown table and the Learned log | blank since sprint 12; no lesson newer than sprint 11 | `seal` writes the wave's row; `polaris learned -m` writes the bullet, from any lane and any branch |
| an unsatisfiable `verify:` line on a claimed task | a human hand-edits a board file — four times in two sprints | `polaris amend <ID> --verify <n> -m "why" -- <cmd…>` (or `--drop`, `--add`): one board commit, refusals that mutate nothing |
| `next --do` with two plans on the board | promoted the foreign plan's tasks, silently | `held: <ID> — plan <slug> is not this run's` under `drain: plan`; `promote` is a command the prose can name |
| `qa --force --full` | `--full` silently dropped | every flag arrives |

- **Skills POLARIS writes for itself — `polaris skill`.** `skill gaps` reads the last 80 done tasks
  and names the surfaces the board keeps returning to with no skill — at least five tasks, kickbacks
  weighted in, a directory folding its files so `kit/ops/roles/` is one candidate and not six.
  `skill propose <glob>` prints a deterministic SKELETON from the same producers `pack` already uses
  — the board, the brain, the index, the SURFACES rows — and `--write` creates
  `.claude/skills/<name>/SKILL.md` on `<base>` only, never overwriting, refusing reserved names,
  committing nothing. The template (`kit/ops/templates/SKILL.md`) is the skeleton's static half:
  seven headings the generator and the humans read alike. The one thing no generator can write is
  the `description:` trigger sentence, so it is left as `TODO(<glob>)`, and a `TODO(` trigger blocks
  promotion until a person or EVOLVE writes it. `list` · `budget` · `promote` · `demote` ·
  `prune [--apply]` · `restore` round it out, and every writer refuses on a `feat/*` branch: a skill
  is repo knowledge, not a task's diff.
- **Born hidden, and a shelf with a byte budget.** The T-146 spike measured the two facts that make
  any of this affordable: a definition whose frontmatter carries `disable-model-invocation: true` is
  never offered to the model and never reaches a system prompt — 0 bytes — and a repo skill loads only
  in that repo. So every skill POLARIS writes is born with that flag. Promotion flips it, and
  promotion is budgeted: 320 B per skill's frontmatter and 1,600 B for the whole shelf (≈400 tokens
  per context, ≈3,200 per 8-context run at the very most), refused with the shelf listed when it
  would overflow. `slim` and `skill budget` count with the same awk, so the machine's tax and the
  shelf can never disagree — and `slim` now counts a hidden definition as 0 too. The tax itself, both
  figures dated because an undated one reads as a fact: **251 definition files / 34,119 B (~8,500
  tokens) per context on 2026-07-26; 223 / 29,124 B / 7,281 tokens on 2026-09-14.** A conductor run
  spawns 6–8 contexts, and `slim --apply` has still never been run on that machine.
- **Who promotes — deliberately asymmetric.** EVOLVE may write ONE skill per run and PROPOSE its
  promotion, as a numbered proposal carrying the `hits/W` evidence line; a human runs
  `skill promote`. No agent runs it on its own initiative under any autonomy setting, because
  promotion spends every future session's budget in that repo and EVOLVE never self-escalates.
  `skill demote` is the free direction — reversible, cannot break a session — so it MAY sit in
  EVOLVE's auto-reversible allowlist. A reader who files that asymmetry as a bug has read it
  correctly: deliberate, owner's call, 2026-09-14.
- **The twin — probed before it was built.** The owner's original ask was literal: change the
  universal search bar, and what POLARIS knows about it is already in context, at zero standing cost
  in every session that never touches it. Skills cannot do that. Claude Code's `.claude/rules/<name>.md`
  files with a `paths:` frontmatter are documented to load only when a matching file is read —
  documented, never observed. So the sprint's first task was a probe: a throwaway repo built and
  committed before the first session started, three headless sessions, the answers recorded from
  what they echoed and nothing else (`probe: rules-paths-fires-on-read: yes`, Claude Code 2.1.251).
  A `paths:` rule is absent at session start, injected the moment a matching file is Read, present in
  an Edit session because Edit reads first — and NOT injected by a Read of a non-matching path, nor by
  a Write that creates a new file. So `propose --write` writes the twin beside every skill,
  `prune --apply` and `restore` move it with the skill, and `skill list` prints `twin yes`. The one
  caveat the trigger sentence must not promise past: a lane that only *creates* files under a surface
  never sees the twin — `pack`'s SKILLS section covers that lane.
- **Delivered, measured, evicted.** `claim` emits one `skill-hit` event per POLARIS-written skill
  whose paths overlap the task's `files_owned` — the only skills telemetry, and the one the eviction
  rule needs. `pack` gains a SKILLS section (`read: .claude/skills/<name>/SKILL.md · tier · hits ·
  lines`), omitted entirely when nothing overlaps, so a builder is told which skill to read before its
  first edit. Its KNOWN TRAPS producer prints WHOLE bullets now — up to 8 bullets or 40 lines per
  file, a bullet that would cross the cap skipped rather than cut, because a truncated lesson is the
  bug this fixes. `uninstall`'s preview names the skills that stay (they are the repo's knowledge,
  not the kit's); `doctor` says when the shelf is over budget or a skill is due for eviction.
  `prune`'s verdicts are data over `EVENTS.ndjson`, and the window is 40 done events, never calendar
  — done events track work, calendar tracks nothing — so a skill is never judged before 40 have
  passed since it was written. `--apply` archives under `.polaris/skills-archived/` and never deletes;
  `restore` brings one back from the archive, or from git history.
- **`update --all` finally reaches every install.** The walker delegated to each registered repo's
  own `ops/polaris update --auto`, and `--auto` only exists from 6.3.0: measured on both of the
  owner's real projects (The Director on 6.2.2, pip on 5.24.0), every older repo answered
  `⛔ update: unknown flag --auto` and stayed put — self-defeating by construction. The walk now runs
  THIS kit's updater from inside each target checkout: the target's version is irrelevant, its
  VERSION channel, CONVENTIONS, board and locks are read as data, and the apply step installs the
  target's own tarball exactly as the explicit path does. A MAJOR gap still asks, verbatim;
  `update --all --major` is the human's recorded yes to apply those too. Registry entries whose path
  no longer exists are removed instead of failing on every walk (the machine registry held six after
  sprint 14, three of them deleted scratch repos). And a thing worth knowing about how this kit
  ships: the version bump alone reaches nobody. `channel:` and `tarball:` both serve this repo's
  *installed* `ops/`, not `kit/ops/` — so the commit that lands the dogfooded kit is the one that
  actually ships a release; everything before it only makes the artifact exist.
- **The suite stops re-running for a housekeeping nit — cruft gets three classes.** A self-landing
  lane leaves its own `feat/<ID>` behind on purpose (never remove the ground you are standing on).
  `drift` called it cruft; `qa` ran `drift --strict` after the suite, went red, wrote no stamp; and
  the `finish` that followed re-ran the whole ~12-minute suite for a nit `sweep --fix` clears in a
  second. Observed twice on 2026-09-14. A branch is cruft now only with PROOF that its tip landed —
  byte equality with the squash commit's `Landed-from:` trailer, or base ancestry; never inferred
  from the task sitting in `done/`. A proven branch whose worktree still has a live beat is a lane
  stepping out, and `drift` says nothing; a proven idle one is cleared by `qa` before `drift` ever
  looks, and by `sweep --fix`; an unproven one is reported as `CRUFT diverged` and never
  auto-deleted — the case that would be catastrophic to get wrong, asserted in both drills. One
  implementation of "safe to delete" serves all three commands, and `drift` reads the branches with
  one `for-each-ref` instead of a fork per done task — about 150 forks per run on this board.
- **The burndown writes itself.** The tables for sprints 12, 13 and 14 were blank and the Learned
  log had nothing newer than sprint 11, because the write-routing table named the Integrator as the
  only writer — a pen that went silent the day integration became a command. `seal` now appends
  `| <date> | <done pts> | <remaining> |` to the current sprint's `## Burndown` (creating the table
  when absent; a failure is a ⚠, never a failed seal), and `polaris learned -m "<bullet>"` appends
  one dated lesson to `## Learned` from any lane, any branch, in one board commit. The per-sprint
  report in `docs/sprints/` stays the narrative of record; SPRINT.md carries the numbers and the
  lessons; the Planner reads Learned first and EVOLVE prunes it.
- **`polaris amend <ID> --verify` — grant's sibling for the acceptance list.** `grant` widens a
  claimed task's `files_owned`; nothing corrected its `verify:`. A cross-lane golden owner was handed
  a verify line unsatisfiable by construction — T-122, T-125, T-136, T-139 — and every occurrence
  cost a round trip to a human or a conductor hand-editing a board file. A calibration note fixes
  future carves and cannot reach work already on the board; a command can.
  `amend <ID> --verify <n> -m "why" -- <cmd…>` replaces one line, `--verify <n> --drop` drops it,
  `--verify --add -- <cmd…>` appends — a claimed task only, a reason on the record, one
  `chore(board): amend <ID> verify` commit. Two guards keep it honest: it refuses on any `feat/*`
  branch (a builder never rewrites its own gate) and it refuses a bare full-suite command; every
  refusal leaves the file byte-identical.
- **`next --do` keeps its hands off foreign plans, and `promote` is a command.** `drain: plan`
  exists so one "go" authorizes the plan the human approved, not the whole board — the build scan
  honoured it, the promote pass did not, and the first board with two plans on it would have
  silently adopted foreign work. `next --do` now knows the run's plan (the session's handover plan
  file, else the single slug the in-flight tasks carry) and holds a backlog candidate whose `plan:`
  is set and different, saying so — `held: <ID> — plan <slug> is not this run's (<P>) — drain: plan`
  — never a silent drop. A candidate with no `plan:` is never foreign, so riders still flow. And
  `polaris promote` is `next --do`, runnable: CONDUCTOR step 7 names it, after a conductor spent a
  whole planner context in sprint 14 moving files by hand because the prose named no command. The
  entry's `qa` dispatch forwards every flag; `qa --force --full` used to drop `--full` on the floor.
- **The roles learn the new lines from the contracts, verbatim.** EVOLVE: one skill per run,
  promotion proposed and never applied, `demote` in the inert allowlist, the asymmetry stated.
  INTEGRATOR: `amend` for an unsatisfiable line, `learned` instead of a hand edit. CONDUCTOR:
  `next --do`. PROTOCOL's tool table and MANUAL's by-hand recipes carry `skill`, `amend`, `learned`,
  `promote` and `update --major`; TOKEN DISCIPLINE gains one bullet — a skill `pack` names is read
  before the first edit. `kit/CLAUDE.md` is untouched: it is paid 6–8 times a run.
- **Proof.** A new labeled drill, `skills`, walks one skill from gap to archive and back on a hermetic
  board — `gaps` · `propose --write` with the twin asserted from the probe line · `promote` refused
  on a `TODO(` trigger and past the shelf, then passing · `claim`'s single skill-hit · 41 synthetic
  done events ⇒ demote, 81 ⇒ archive · `restore` byte-identical — asserting rc and bytes at every
  step, never message text; the labeled suite reaches 37 drills. The existing drills grew where the
  code did: `autoupdate` proves a stubbed 5.x entry is updated by `--all --repo-only` and a MAJOR gap
  held, then applied with `--major`; `drift` and `qa` carry all three cruft classes; `express`
  asserts the burndown row; `handover` the plan hold; `grant` the six `amend` cases and `learned`.
  The fast tier grows to **259 checks across 23 sections** (`amend` and `skills` are new), and two
  goldens pin the constants and the promise: `skill-budget` (the shelf arithmetic, the per-skill cap,
  the over-budget rc 1 and its demotion candidate) and `skill-install` (a skill POLARIS did not write
  survives `install.sh` and `uninstall` byte-identical). Both were proven red once, by sabotage,
  before their green was believed.

**If you are already installed, you need do nothing** — the session-start hook updates a quiet
board on its own, and a repo further back than 6.3.0 is reached the moment any 6.5.0 repo on the
machine runs `bash ops/polaris update --all` (`--major` for a major gap). Nothing rides your prompt
until you promote something: run `bash ops/polaris skill gaps` to see which surfaces have earned a
skill, and `bash ops/polaris skill propose <glob>` to read what POLARIS would write before it writes
anything.

## 6.4.0 — 2026-09-14

**A one-line change paid for the whole test suite, and a kit that got faster every week arrived
nowhere.**

Both halves of that sentence are the same complaint, and 6.4.0 answers them together. The suite was
never slow because the tests were slow — it was slow because nothing knew which tests a change could
possibly break, so every change ran all of them. And the fix for that, like every fix before it,
would have sat in this repo: three installed repos measured last sprint were on 6.0.0, 5.23.0, and
no version at all. So this release does three things, in order. It gives POLARIS a place to record
**which tests cover which source paths** — one TAB-separated file, `ops/SURFACES.tsv`, read both by
the thing that runs tests and by the gate that notices when a feature moved and its tests did not.
It then teaches POLARIS to **fill that file in by itself**, from a repo's own layout, because a
feature nobody switches on makes nobody faster. And it closes the gaps that kept the kit from
reaching you at all: the questions an installer could never answer for you now get asked, the voice
is armed on the machine instead of one repo at a time, and a board finally follows you between
computers. **BREAKING: none.** Every new gate is silent until a repo opts in — `test_select:` unset
plus an empty map is byte-identical to 6.3, the interview only asks, and the ADHD skill lands
switched off.

| | before | after |
|---|---|---|
| a one-line change, in a repo with a map | the whole `test:` suite, every time — 729s sharded, 805s serial here | only the rows the changed paths map to; `qa` and `land --express` read the same map, so they cannot disagree |
| a feature changed, its tests untouched | nothing noticed, ever | `verify` · `handoff` · `audit` · `land` refuse, naming the row and the tests to move |
| a repo that has never mapped anything | mapping meant a human writing rows by hand, so nobody did | `surfaces --scaffold` reads the stack's own layout and proposes them; `--apply` writes the unambiguous ones |
| the suite stamp | said "green at `<sha>`" and nothing about what was proven | a third field — `full` or `scoped` — and `finish` says out loud which one it accepted |
| four one-point tasks | `triage` said `full`: seven cold starts before any work began | it prices CONTEXTS, not tasks, and hands small-and-few to one solo context |
| "which lane should I run?" | CONDUCTOR.md restated `triage`'s six conditions in prose — and the prose had drifted | one copy of the answer: run `triage`, branch on line 1 |
| installing POLARIS | it asked nothing — voice guessed, `/i-have-adhd` a secret in PROTOCOL § VOICE | `polaris interview` — the three questions a repo cannot answer for itself, in ONE round |
| a second computer, or any repo where the installer never ran | no output style and no ADHD skill on the machine — no voice, no confetti | `install` and `update` both land them in `~/.claude` |
| the board, on your other machine | every mutation pushed, none ever fetched — `status` and `next` read a board frozen at its last clone | `board_pull` fetches and fast-forwards under `claim: claim-branch` |

- **`ops/SURFACES.tsv` — which tests cover which source paths, as data.** One row per pair:
  `surface<TAB>tests<TAB>cmd<TAB>note`, `files_owned` glob semantics, modeled on `RULES.tsv` and
  guarded the same way. Two readers share it, because they need the same fact: the gate that asks
  *did the tests move?* and the selector that asks *what can this change break?* Rows are written by
  `polaris done`, from a `surface:` list the Planner sets at the plan gate — never by a Builder, and
  never by hand. That is deliberate. A row buys the savings and arms the gate against whoever wrote
  it, so the rational move for the person being gated is to write none; the incentive is removed
  rather than policed, and the file is `path`-guarded so "the row blocked me" is not a fix.
- **Change-scoped testing, off by default.** Set `test_select:` in `ops/CONVENTIONS.md` to a template
  — `{tests}` becomes the matched rows' tests globs — and `qa` and `land --express` run only the
  commands the changed paths map to. Any changed path without a row falls back to the whole suite;
  `--full` always runs `test:` verbatim. Only `test:` is ever narrowed: a partial typecheck is a lie,
  and a partial build breaks `generated:`. **Unset, none of this exists** — which is exactly what
  lets `update` ship it to every installed repo and change nothing in any of them.
- **The stale-tests gate.** `check_freshness` runs beside `check_rules`, so `verify`, `handoff`,
  `audit` and `land` all get it with no new call sites — and the write-time guard never does, because
  it sees one path at a time and could only ever deny the first edit of every task. A changed mapped
  surface with real added lines, and nothing changed under its tests, is refused by name. Docs-only
  and comment-only diffs do not count. A genuine exception is a human's recorded
  `polaris approve <ID> <surface> -m "why"` — the same path that lifts an `ask` rule. **No row, no
  gate:** an unmapped path stays silent, because a gate whose cheapest satisfying move is a lie
  (`src/x.py → tests/`) is worse than no gate at all.
- **`polaris surfaces` — and why a health check is not optional here.** This feature fails *unsafe*: a
  wrong tests glob skips real coverage while printing green. So the command refuses a row whose tests
  glob covers its own surface, flags a glob matching 0 or more than 200 tracked files, `drift` carries
  those findings, and every `surface:` item on a ready task is checked at the plan gate instead of at
  `done`. The backstop that makes scoping acceptable at all is unchanged and now pinned in the
  contract: **nothing that publishes reads the stamp.** `pack.py --dogfood` and CI both run the full
  serial suite, on three operating systems, before any artifact exists.
- **`surfaces --scaffold [--apply]` — POLARIS maps the repo itself.** The machinery above would have
  reached every installed repo and made none of them faster, because somebody still had to write the
  rows. So the scaffold reads the repo's manifests and tracked files, names the runner it can *prove*
  takes path arguments (pytest · jest · vitest · go), and pairs test paths to source paths only where
  the stack's own convention makes the pairing unambiguous: `tests/api/` ↔ exactly one `api/` dir,
  `tests/test_util.py` ↔ exactly one `util.py`, `src/foo/__tests__/` ↔ `src/foo/`, a directory with
  `*_test.go`. Two candidates is a SKIP that says so. A surface over 200 paths is a SKIP. In doubt it
  over-selects. Plain `--scaffold` prints the proposal — the runner, the rows, and every pairing it
  refused, with the reason — and writes nothing; `--apply` writes the unambiguous rows tagged
  `[scaffold]`, sets `test_select:` only where the repo has never set it, and commits nothing: it
  tells you to review. A generator that guesses to look useful is worse than one that emits three
  honest rows and admits the rest.
- **`polaris interview` — the three questions a repo cannot derive.** How you want to be talked to
  (`voice:`), whether replies should be shaped for ADHD (`adhd:`, new), and one computer or several
  (`claim:`). The questions come from a new fifth column in `ops/KEYS.tsv`, so they cannot drift from
  the keys they set. Plain `interview` prints what is still unanswered for the model to ask in ONE
  round; `--set key=value` validates each pair against that row's options and writes live lines into
  CONVENTIONS, replacing a commented stub in place; `--pending` is the one-line probe that `doctor`
  and an explicit `update` print. INIT asks them on a fresh install, and an interactive `update` or
  `doctor` mentions any preference never set here. **`update --auto` stays exactly one line and never
  asks** — it runs at every session start, and a session-start prompt is not a feature.
- **The confetti gap, closed.** `arm_machine` taught a machine how to *install* POLARIS but never how
  to *talk*: the output style and the vendored `/i-have-adhd` skill were copied per repo, so a second
  computer — or any repo where the installer never ran — had no voice and no 🎉. Both now land in
  `~/.claude` on install, write-if-different, and every `update` re-caches them, so updating one repo
  arms the whole machine. Two things deliberately do not change: the machine settings' `outputStyle`
  is never written (a machine-wide style would restyle every non-POLARIS repo — selection stays per
  repo or per session), and the machine copy of the ADHD skill keeps `disable-model-invocation: true`.
  The opt-in is a *repo* preference, `adhd:`, asked once — and `install.sh` now honours that line
  after it copies the skill, instead of silently re-arming the opt-out on every update.
- **`triage` prices contexts, not tasks.** It used to send any wave of more than one task to `full` —
  but the cost driver was never the task count, it was the cold starts: roughly 7,300 tokens each,
  seven of them paid before a four-task full wave does any work at all. Up to four tasks, each ≤3
  points and ≤6 points in all, at normal risk, now go to one solo context that works them one at a
  time, and the note states the arithmetic. Separately, the `express:` default read `on` here and
  `auto` everywhere else in the kit; it reads `auto`.
- **One copy of the lane answer.** `polaris triage` computes it, and CONDUCTOR.md step 2.5 used to
  restate all six conditions in prose — which had drifted (the prose said two points, the code said
  three). A model re-derives, disagrees with the CLI, finds itself holding a judgment call, and asks
  you. The second copy is deleted, and the anti-pattern is named in `CLAUDE.md`, the output style and
  PLANNER 0b: *never offer a menu of execution strategies.* How many builders, one chat or several,
  board or no board, which lane — those are `triage`'s answer, never a question.
- **`board_pull` — the board follows you.** Under `claim: claim-branch` with an origin remote, every
  board mutation pushed `refs/heads/polaris/board` and nothing ever fetched it, so a second machine's
  `status`, `next`, `board-fm` and dashboard read a board that had stopped moving. The read side now
  exists: fetch at most once a minute, fast-forward the local ref only when it is an ancestor of
  origin's, and re-materialize the moved set with the same plumbing `board_materialize` already uses.
  Never a branch switch, never the primary index. A diverged local ref is reported and left alone; a
  `local-lock` repo pays nothing at all.
- **Proof.** A new labeled drill, `surfaces`, drives the map, the gate, selection, the health
  refusals, the scaffold and the interview end to end; the labeled suite reaches 37 drills. The fast
  tier — the seconds-long one you run on every change — nearly doubles: **217 checks across 21
  sections in ~11s**, up from 89 across 12, with nine new sections covering the map, the row grammar,
  the stamp scope, runner detection, the pairing engine, the proposal and the interview. Two new
  contracts land with the release, `test-surfaces.md` and `first-run.md`, and `ask-approval.md`
  widens to cover a SURFACES row.

**If you are already installed, you need do nothing.** 6.3.0's session-start hook updates a quiet
board on its own. To get *faster* rather than merely current, run `bash ops/polaris surfaces --scaffold`
once and read what POLARIS proposes for your repo — it writes nothing until you add `--apply`.

## 6.3.1 — 2026-09-08

**The first published 6.3 kit.** 6.3.0 was tagged, but it never published — the release run's smoke
step found CI red and refused to ship an artifact. The blocker was in this sprint's own express
drill: it asserted the whole exit code of `qa`, which folds in `drift --strict`, so `feat/*`
branches left behind by earlier drills in the serial fixture turned an assertion about the suite
stamp red for a reason that had nothing to do with the stamp. Every builder gated on
`--selftest --parallel 3`, where each shard gets a fresh fixture and those leftovers never
accumulate, so nobody saw it until CI ran the serial tier. The assertion now checks what it means:
the `suite already green at <sha> — skipped` line, the absence of `test — green`, and that a later
commit invalidates the stamp so the suite genuinely re-runs. Green on Linux, macOS and Windows. The
pushed v6.3.0 tag stays where it is — moving a published tag is a destructive remote operation — so
it joins 6.2.0 and 6.2.1 as a tag that was cut and never shipped. This tag carries all of 6.3.0's
content, plus the two fixes below.

**Turning keep-awake off now actually turns it off.** The `disable` flag was read in exactly two
places — the status line, and the instant before a key was pressed — so switching the feature off
stopped the keystrokes and left the *starting* alone. Every routine command that makes sure the
helper is alive, and the machine hook on every single prompt, kept launching a fresh one whenever
the last had gone quiet; on Windows each launch is a brand-new terminal window. The owner turned
keep-awake off and watched windows keep appearing for hours. Nothing starts now while it is off,
and the flag tells its two cases apart: `awake disable` holds until you run `awake enable`, while
`awake stop` lapses after its hour so the machine arms itself again on its own.

## 6.3.0 — 2026-09-08

**A one-line change took an hour, and none of that hour was the tests.**

The complaint was simple: small work is slow. The measurement was not what anyone expected. The
suite was never the bottleneck — the round trip was. A change handed off in one context and landed
in another pays for a whole second context to spin up, re-read the board and re-run a suite that had
already gone green minutes earlier; and the repos where that hurt most were running POLARIS from
months ago, because the fixes for their own slow tail had shipped here and never reached them. Three
installed repos measured today sat on 6.0.0, 5.23.0, and no version at all. A kit that improves
itself weekly and arrives nowhere is a kit that improves nothing. 6.3.0 makes verification cheap
enough to run on every change, stops the express lane paying for the same suite twice, and — the
part that makes all the others matter — makes an installed repo update *itself*. **BREAKING: none.**

| | before | after |
|---|---|---|
| checking your work mid-task | the fastest tier was four full drills, 320s, each re-invoking the CLI dozens of times | `doctor --fast` — 89 in-process checks in ~3s, zero subprocesses, zero scratch repos |
| an express land, then `finish` | the same suite runs twice — roughly twenty minutes paid for one green | the land carries its own passing suite forward as a `suite-stamp`; `finish` sees it and skips |
| an installed repo, months behind | it waits for someone to notice the notice and type `update` | a `SessionStart` hook runs `update --auto`: quiet board ⇒ it just updates |
| the repos you never open | permanently stale | `polaris update --all` walks every POLARIS repo on this machine |
| `update` on a tree with uncommitted app work | died on "commit or stash first" | app-only dirt proceeds untouched; dirt on kit-owned paths still parks |
| `update --repo-only --auto` | only the FIRST flag ever reached `cmd_update` — the rest were silently dropped | every flag arrives |
| a parallel build, on Windows | ~80 terminal windows opened and closed in 70 seconds | the keep-awake daemon spawns hidden |
| a task with no `contract:` | promotion dropped it silently, contradicting SOLO.md and Invariant 3 | it promotes |

- **`doctor --fast` — the tier that is actually seconds.** A new module,
  `kit/ops/lib/selftest/fast.sh`, runs the kit's pure functions **in process**: no `polaris`
  re-invocation, no `git init`, no reading the live board, nothing written under the primary. Its
  whole fork budget is one `mktemp -d`, two `date` calls, and a subshell per section. Twelve sections
  — semver, frontmatter, `cfg`, ownership matching, ids, commit messages, JSON escaping, RULES
  parsing, keep-awake config, background-job ages, board quiescence, dirt classification — come to 89
  assertions in 3 seconds, against a budget of 15. A red section does not abort the run: one pass
  paints the whole picture. This sits **beside** the drills, never instead of them — the drills keep
  proving the real entry point at the wave gate and in CI, and the fast tier proves the logic on
  every change. It is now this repo's `test_fast:`; `test:` is the sharded `--selftest --parallel 3`.
  The role files were fixed to match: an unset fast tier no longer silently falls back to the full
  suite, which is how a "quick check" used to cost twenty minutes.
- **The express lane stops paying twice.** `suite_stamp_carry` records the suite that already passed:
  after an express land, `.polaris/suite-stamp` names the tested sha, and `finish` — which reruns the
  suite only when HEAD has moved or the tree is dirty — reads it and moves on. The stamp is withheld,
  loudly, if HEAD gained more than the sprint report since the suite ran; the cheap answer is never
  the wrong answer.
- **A repo updates itself, on four gates and no prompts.** `update --auto` is the new session-start
  path, and every one of its refusals is a silent success. It applies only when the board is
  **quiet** — nothing in `ready/`, `active/` or `review/`, no task lock, no integration lease, no
  live background job, each reason named exactly. It applies **minor and patch only**: a MAJOR bump
  prints one line and waits for a human to say yes. `auto_update: off` in CONVENTIONS turns it off
  entirely; unknown values fail closed to today's behavior. It never parks, never asks, never exits
  non-zero, and never prints more than one line. This repo is exempt by construction — a self-hosting
  kit does not update itself from its own channel.
- **`update --all`, and a registry that is finally complete.** The repos you don't happen to open
  were the stale ones, so `update --all` walks the machine registry and runs the same quiet-board
  logic in each, printing one line per repo and never stopping on a failure. Install and update both
  register the repo now, byte-identically to how the keep-awake hook and `uninstall` compute the same
  key — three call sites that had to agree, and now do. The explicit `update` also stopped dying on
  dirt it has no business caring about: uncommitted work outside the kit's own paths is left alone
  and the update proceeds; dirt on a path `install.sh` would overwrite still parks, exactly as before.
- **Proof, not assertion.** A new labeled drill, `autoupdate`, drives the whole thing end to end
  against a `file://` channel and a tarball built from the CLI under test: it updates on a quiet
  board, does **not** with a task in `active/`, does not with `auto_update: off`, asks on a major,
  applies over app-only dirt without stashing, and walks a temp registry with `--all` — asserting
  file state and exit codes, never message presence alone. Two new fast-tier sections cover board
  quiescence and dirt classification directly. `doctor --selftest` is green on Linux, macOS and
  Windows with the new label in the labeled suite; the live testbed run — self-updates on a quiet
  board, holds with a task in `active/`, asks on a major — is recorded in this sprint's report.
- **Two small ones that were costing more than their size.** The keep-awake daemon now spawns with
  `ShowWindow=0`, so a parallel build no longer flashes a terminal window per tick. And
  `next_promote` and the drift auditor both treated an **unset** `contract:` as a gate failure and
  dropped the task without a word — a task that needs no seam can be promoted again, which is what
  SOLO.md and Invariant 3 always said.
- Two contracts land with this release — `auto-update.md` and `fast-tier.md` — plus a new section in
  `verification-tiering.md` for the stamp carry. The labeled suite grows to 35 drills.

**One thing to do, once.** A repo already installed does not have the session-start hook yet, so it
cannot receive this release by itself. Run `bash ops/polaris update` there one time; after that it
never goes stale again.

## 6.2.2 — 2026-09-02

**The first published 6.2 kit.** 6.2.0 and 6.2.1 were both tagged, but neither ever published —
each release run failed its smoke step, so no artifact exists for either one. The blocker was the
brain's house-style detection: it samples tracked source files and pipes them through `xargs` into
one `awk` pass, and on a repo with no application code that sample is empty. GNU `xargs` still runs
the utility once on empty input; BSD `xargs` (macOS) does not run it at all, so `awk` never
executed, `prefs.md` lost its `indent` row entirely, and the selftest drill asserting that row went
red — aborting the suite before the bash-3.2 step downstream ever got to run. That failure was not
introduced by this sprint: it has been in the code since 5.19.0 (2026-07-25) and had been failing
macOS CI, undetected, for six weeks. Fixed by handing `awk` one extra empty file argument so it
always runs regardless of what the sample contains. This tag carries all of 6.2.0's content.

## 6.2.1 — 2026-09-02

**The release below was tagged and never published — this is the fix that lets it out.**
`--claude-skill --no-permissions` armed the keep-awake hooks anyway: item (4) of `arm_machine`
sat outside the `permissions` gate, so the four hook entries landed in `~/.claude/settings.json`
under a flag whose entire promise is that the file is not touched. CI caught it on Linux, macOS
and Windows before any artifact shipped, but a second, unrelated release-blocking failure kept
this tag from publishing too — 6.2.2 is the first published 6.2 kit, and everything in the entry
below ships with it.

## 6.2.0 — 2026-09-02

**Five sessions on one machine, and any one of them could still delete another's work.**

The last release made isolation enforceable — guards on the shared checkout, a disjointness gate at
claim, a builder that lands its own work. What it never stopped was a session destroying the ground
another session was standing on. A sibling's seal fan-out ran `done`, which
`git worktree remove --force`d a worktree somebody was still typing in, and everything uncommitted
in it died. That is not a merge conflict, it is data loss, and nothing could see it coming because
"is anyone in there?" was a question the system never asked. 6.2.0 gives a worktree a pulse and
makes every remover read it, teaches the guard the five other verbs that destroy, and gives a
background job an owner. Then, with the machinery open, it closes the three things that still made a
run stop and wait for a person: the harness's own tools kept asking permission, the machine went to
sleep mid-run, and every change of role needed somebody to open a new chat. **BREAKING: none.**

| | before | after |
|---|---|---|
| removing a task worktree | `git worktree remove --force` — whatever was uncommitted in it is gone | `wt_remove` reads a beat file: live ⇒ LEFT with a note · dirty ⇒ archived to `.polaris/wt-archive/` · `--force` gone from lib code |
| `worktree remove` · `git clean` · `push --delete` · `rm -rf .polaris` · `pkill` / `taskkill /IM` | allowed, from anywhere | denied by `checkout-guard.sh`, each with one line naming the safe command instead |
| five sessions each running `bg run qa` | the same name silently rotated another session's live job, and `--force` killed by a reusable pid | a live job whose `cwd` is not yours is refused, `--force` included; old logs are archived, never deleted |
| `EnterWorktree`, `Task`, `TodoWrite` and four more under auto mode | a permission prompt, every session | pre-authorised by name in the kit's own settings; the two human gates stay prompts forever |
| the machine, mid-run | sleeps, and the run sleeps with it | ONE keep-awake owner per machine — awake while any session is busy, gone once all of them are idle |
| a change you can only judge by looking | "did anyone actually look?", answered by hope | a capture step in `pack`, a `handoff` that refuses without a fresh screenshot, and a `saw:` line in the report |
| the end of a task | the chat ends; a person opens a new one for the next role | `polaris next` reads the board and names the next role, and the same chat carries on into it |
| a plan you just got approved | a report, ending in "open a new chat and say start" | the kickoff — the approval is the go for the whole run, in this chat |

- **Nothing removes a worktree it cannot prove dead.** Every task worktree now carries a beat file in
  git's own per-worktree directory, touched by `claim`, `resume`, `verify` and `handoff`, by the CLI
  preamble on any command run from inside one, and by two hooks — so a session that is merely typing
  still counts as alive. One primitive, `wt_remove <ID> <caller>`, is the only thing in the kit that
  removes a worktree, and its answer is a table: clean and idle ⇒ removed · dirty ⇒ **archived** to
  `.polaris/wt-archive/<ID>-<epoch>` · live ⇒ **left alone**, with a note naming the next step.
  `--force` is gone from `kit/ops/lib/*.sh` for good, nothing in the kit ever deletes an archive, and
  `uninstall` refuses while one is non-empty. `resume` and `release` die on a live worktree with a
  one-line takeover recipe instead of guessing. A session's `done` on its own lane lands on
  clean-and-live and leaves it standing: **nothing removes the ground you are standing on**, and an
  idle `sweep --fix` finishes the cleanup later. The lease and the board mutex now check a pid before
  stealing, `sweep` reports whether the owning session is alive or gone, and a lock younger than two
  minutes with no task behind it is left alone — a claim may simply be mid-flight.
- **The guard learns the other five destroyers.** `checkout-guard.sh` gains one function and three
  pinned refusals. Removing, pruning or moving a worktree, a recursive `rm` or `Remove-Item` that
  touches `.polaris`, and every kill-by-name (`pkill`, `killall`, `taskkill /IM`,
  `Stop-Process -Name`, `kill -9 -1`, `npx kill-port`, `fuser -k`) are denied **everywhere** — there
  is no checkout where those are safe, including the worktree you are sitting in, whose removal would
  take the script that is running with it. `git clean` and a remote-branch delete are denied in the
  shared primary. Still allowed, deliberately: `kill <pid>`, `taskkill /PID`, `Stop-Process -Id`,
  `rm -rf node_modules`, `rm -f` a single file, `git clean -n`, `git push -u`. Deny stays narrow,
  silence stays the default, and the common path still forks nothing.
- **A background job belongs to the folder that started it.** The job's `cwd` is the ownership key: a
  live job of the same name started from somewhere else is refused, with or without `--force`, and
  the message names the fix (`bg run <name>-<ID>`). Rotating a job no longer deletes the previous
  run — the old directory moves into `.polaris/bg/.archive/<name>-<epoch>`, invisible to every
  reader, pruned by `sweep --fix` after a day. Job directories also record the session that started
  them.
- **Seven of the harness's own tools are pre-authorised.** `EnterWorktree`, `ExitWorktree`,
  `Workflow`, `Task`, `Agent`, `TodoWrite` and `SendMessage` ship as bare tool names in the kit's
  settings and in the machine-arming list, riding the set-if-absent merges that were already there —
  no code change, and they arrive on the next update. Entering your worktree stops being a prompt.
  `ExitPlanMode` and `AskUserQuestion` are deliberately **absent and stay that way**: a plan approval
  and a direct question are the two clicks POLARIS must never take for you. The read-allow hook is
  not widened — its contract is that it only ever allows.
- **One keep-awake daemon per machine.** Four machine-level hooks merge into `~/.claude/settings.json`
  and keep a small registry under `~/.claude/polaris/awake/`. While any session anywhere is busy — or
  any registered repo has a background job still running — the daemon resets the system idle timer
  every tick and, on an unlocked station where nobody has typed for a minute, taps F15 so the display
  stays up too. It never presses while a human is typing, never touches a locked screen, and exits by
  itself once every session and repo has gone quiet; a second one cannot start, and a dead one is
  taken over. `ops/polaris awake status|start|stop|disable|enable|install` drives it, `doctor` says
  when it is unarmed or disabled, and `awake stop` buys an hour of silence. There is no CONVENTIONS
  key for it on purpose — a repo setting cannot gate machine-level hooks. Lid-close, the power button
  and a critical battery stay out of reach of any user-mode program; `ops/PROTOCOL.md` says so
  plainly.
- **The capture step, for work you can only judge by looking.** Four new keys — `shot:` (how to take
  a screenshot), `visual:` (which paths are visual), `port_base:` (each task gets its own port, so
  parallel builders never fight over one dev server) and `serve:` (how to start this worktree's app)
  — turn "SEEING YOUR WORK", pasted by hand on every visual task, into part of the Builder contract.
  `pack` prints a SEE YOUR WORK section naming the exact commands and where the image goes;
  `handoff` refuses when a task changed a visual path and there is no capture newer than the branch
  base, while `verify` only warns; and the prose half stays human — the report carries a `saw:` line
  and the Integrator opens the picture. `ops/VISUAL.md` explains how a repo plugs in its own tool. A
  repo that sets no `visual:` key sees none of it.
- **`polaris next` — one chat, role after role.** A session used to end with its task, so every next
  role needed a human kickoff. `next` reads the board and answers in one verb — `resume`, `build`,
  `integrate`, `promote`, `wait`, `stop` or `finish` — with the reasoning underneath; `--do` promotes
  everything that passes the full ready gate under the board lock; `--brief` re-anchors a chat that
  lost its context. Three hooks carry it: a `Stop` hook that hands a finished session into the next
  role once per completion event (never a subagent, never a session that stopped to ask you
  something, never past the run's budget), a `SessionStart` hook that re-enters a compacted chat from
  the board, and a stamp on every prompt. Invariant 5 is reworded to match: one task and one role per
  **context**, hopping only at a boundary the board can prove. Compaction is the context reset; the
  anchor hook is the re-entry.
- **An approved plan is a kickoff, not a report.** New dispatch row: a plan you wrote and just got
  approved means you run it, in the same chat, starting now. Closing with "open a new chat and say
  start" is exactly the failure that row exists to end. The rule about ending on one concrete next
  step now says the rest out loud too — a step this chat could take itself, it takes before closing.
- **New defaults, arriving on `update` without touching a single repo's config.** `wt_live_minutes`
  defaults to 15 (how long after its last beat a worktree counts as live) and `handover` defaults to
  `auto` (a session hops into the role `next` names). Both live in kit code, by the pattern the
  autonomy release established, because `update` must never rewrite a repo's own CONVENTIONS.md. The
  opt-outs are one line each: `handover: off` restores one task per session, `wt_live_minutes: 0`
  makes every worktree removable the moment it goes quiet, and `ops/polaris awake disable` silences
  the keep-awake owner without unarming the machine. **NEW at update time:** the keep-awake hooks
  reach every armed machine on the next `polaris update` — they are machine-level, so updating one
  repo arms the whole box.
- Four contracts land with this release — `worktree-liveness.md`, `keep-awake.md`, `visual-check.md`
  and `role-handover.md` — plus a new section on `shared-checkout.md` (the added deny classes) and on
  `bg-jobs.md` (cwd ownership, archived logs). Three new drills — `wtreap`, `awake` and `handover` —
  bring the labeled suite to 34, and five new goldens (`perm-tools`, `pack-visual`, `awake-hook`,
  `handover-route`, `handover-stop`) bring `check` to 24/24.

## 6.1.0 — 2026-08-23

**Every piece of parallel isolation was already here except the part that enforces it.**

A worktree per task, disjoint `files_owned`, an atomic claim lock, one integration lease — the
machinery has shipped for releases. None of it was binding. Five concurrent sessions still shared
ONE primary checkout, and any of them could `git switch` or `git reset` it out from under the other
four; the claim gate promised Invariant 2 but only ever swept `active/`; a session sitting in the
primary on a non-`feat/*` branch passed no ownership check whatsoever. Not hypothetical: on
2026-08-23 one PR silently carried another session's commits. 6.1.0 closes the three seams where
isolation was a convention nobody could see, and lets a finishing builder land its own work instead
of waiting for somebody to come collect it. Additive throughout — every 6.0 interface is unchanged,
and the one behavior flip composes from an unset key with a one-line opt-out.

| | before | after |
|---|---|---|
| `git switch` / `reset` / `stash` in the shared primary | allowed — moves the ground under four other sessions | denied by `checkout-guard.sh`, which names the worktree command to run instead; silent inside `.polaris/wt/<ID>` |
| a session in the primary on a non-`feat/*` branch | no ownership gate at all | `primary_gate` refuses tracked-source writes while any task lock is live |
| Invariant 2 disjointness at claim | swept `active/` only, outside the mutex | sweeps `ready/` ∪ `active/` INSIDE the board mutex; `drift --strict` fails on overlap |
| a builder whose task just went green | hands to `review/` and waits for an integrator to appear | `landing: self` continues into a lease-gated `land`: queue behind the other lanes, then merge itself |
| "cd into your worktree" in the role files | one form, which half the callers structurally cannot use | two caller forms named: `EnterWorktree` for top-level sessions, absolute paths for pinned-cwd subagents |

- **`ops/hooks/checkout-guard.sh` — the primary checkout is not yours to switch.** A new PreToolUse
  guard denies exactly one thing: a checkout-mutating git invocation issued from the shared primary
  — `switch`, `checkout`, `reset`, `merge`, `rebase`, `cherry-pick`, `worktree add`, `branch`
  `-d/-D/-m/-M`, and `stash` except the read-only `list`/`show`. The same commands inside
  `.polaris/wt/<ID>`, all read-only git, and every non-git command produce NO output at all. Deny is
  narrow and silence is the default: any token it cannot read confidently as a command-position
  `git` is left alone on purpose, and the common path forks nothing — no interpreter, no
  `ops/polaris`, no git — because the lesson of the ownership guard is that a hook killed at its
  timeout FAILS OPEN and drops its gate silently. It refuses through `hookSpecificOutput` JSON on
  stdout, and it is deliberately NOT wired into `readonly-allow.sh`, whose whole safety contract is
  that it only ever ALLOWS. Deny lives in its own file.
- **`primary_gate` closes the hole underneath the other guard.** `ownership-guard.sh` gated a
  `feat/*` HEAD and nothing else, so the single most dangerous place to be — the shared primary, on
  the base branch, while four builders hold locks — was the one place with no gate. Now a write to
  tracked source from the primary is refused (exit 2 + stderr, the shape that call site reads)
  whenever a task lock is live, naming the worktree to run in instead. Primary-role surfaces stay
  open by design: `ops/board/`, `ops/contracts/`, top-level `ops/*.md`, `.polaris/`, and anything
  untracked. Nobody building → nothing to collide with → no gate.
- **Invariant 2 stops being a promise and becomes a gate.** The claim-time disjointness sweep now
  covers `ready/` ∪ `active/` rather than `active/` alone, and runs INSIDE the board mutex, closing
  the TOCTOU window where two sessions could each check a clean board and then both claim into it.
  `pat_overlap` is fork-free (it was a subshell per pattern pair, on the hot path of every claim),
  and `drift --strict` now fails on an overlap instead of merely mentioning it — so the planner
  hears about it one gate earlier, where re-grooming is cheap.
- **`landing: self` — the session that finishes the work lands the work.** New CONVENTIONS knob,
  `self` | `integrator`, defaulting to `self` in kit code by the 6.0.0 pattern (`update` must never
  rewrite a repo's own config, so a default that matters ships in code). A handoff continues
  straight into `land`, which takes the integration lease first: a finishing builder queues behind
  whoever holds the lane and merges itself when its turn comes, instead of leaving a green task in
  `review/` waiting for an integrator to be spawned. The opt-out is one line —
  `landing: integrator` restores the classic handoff exactly. `risk: high` tasks and anything on the
  STOP-AND-ASK list NEVER self-land, under any setting. `autolaunch_max` goes 3 → 5, re-sized for
  five lanes; `integration_wait_minutes` deliberately STAYS 10 — raising it past the harness's 600s
  tool cap does not buy a longer wait, it loses the wait entirely.
- **Worktree entry stops being folklore.** `claim`, `fleet` and the BUILDER, SOLO and CONDUCTOR role
  files now spell out both caller forms, because one instruction could never fit both: a top-level
  session uses `EnterWorktree` (verified working), and a pinned-cwd subagent uses an absolute `cd`
  or absolute paths, since `EnterWorktree` structurally refuses there. Half the callers were being
  told to run a command that cannot work for them.
- **Invariant 9, reworded with the human's word on it:** *"Only the integration-lease holder merges.
  The lease IS the Integrator."* The lease has been the real authority since 5.24.0; the invariant
  still named a role, which is exactly the ambiguity a self-landing builder walks into.
- `ops/contracts/shared-checkout.md` gains a `## v2` section (enforced isolation) covering all of
  the above. Three new drills — `checkoutguard`, `readyoverlap`, `selfland` — bring the labeled
  suite to 31, and two new golden pairs (`checkout-guard-denies`, `ownership-primary`) plus a
  refreshed `cli-help` (the `approve` and `adopt` help blocks had never been captured) bring `check`
  to 19/19.

## 6.0.0 — 2026-08-04

**Eleven releases of autonomy machinery, and nobody was running any of it.**

The hands-free knobs shipped in 5.13.0 defaulting to the asking behavior, and in practice were
never switched on anywhere — this repo ran two sprints with them off; polaris-testbed still has
them off. The system was structurally unable to say so: `doctor` printed the autonomy composition
only when a knob was already set, so exactly the repos that had never found the knobs were
guaranteed never to hear about them — and `update`, correctly, never writes into a repo's
CONVENTIONS.md, so no update could deliver the values. 6.0.0 flips the defaults in kit code,
which is precisely what `update` already replaces: every installed repo becomes autonomous on its
next update without anyone editing a file, and without `update` touching that repo's
CONVENTIONS.md, RULES.tsv, MAP.md, SPRINT.md or board.

**BREAKING — the new default posture, stated plainly:**

- **Unset autonomy knobs now compose the trusted values:** `plan_gate=auto` ·
  `builder_questions=default-safe` · `evolve_apply=auto-reversible`. Before 6.0, unset meant
  `confirm` / `ask` / `confirm`.
- **The one-line revert: add `autonomy: standard` to `ops/CONVENTIONS.md`.** It restores
  `confirm` / `ask` / `confirm` exactly. An explicitly set individual knob still beats
  `autonomy:`, in both directions — precedence itself (explicit > `autonomy:` > default) is
  unchanged, and `autonomy: trusted` stays legal, now equal to the default.
- **A typo can NEVER grant autonomy.** An unknown value on an individual knob falls back to that
  knob's STANDARD value (`confirm` / `ask` / `confirm`) — even under `autonomy: trusted`. An
  unknown `autonomy:` value behaves as `standard`. Both warn once. This deliberately inverts the
  old fail-to-default rule: unknown input now fails to the safe side, not to the default.
- **The hard gates never move, under any setting:** `risk: high` approval, the STOP-AND-ASK
  list, RULES.tsv, the ready gate, contract-before-code, green-before-review. EVOLVE still may
  never set or change the autonomy dial or its components, in either direction.
- **You are told at update time.** Incoming kit >= 6.0.0 and none of the four knobs explicitly
  set → `update` prints a two-line BREAKING banner naming the new composition and the one-line
  revert. Any of the four set, either direction → silent.
- **`doctor` now prints the effective composition unconditionally** whenever CONVENTIONS.md
  exists — the guard that printed it only when a knob was already set is deleted; the silence
  WAS the bug.

| | before | after |
|---|---|---|
| unset autonomy knobs | confirm / ask / confirm — dormant since 5.13.0 | auto / default-safe / auto-reversible |
| doctor on the composition | printed only when a knob was already set | printed always |
| a CONVENTIONS key a repo never learned about | capability ships dormant, invisibly | doctor names it; `polaris adopt` explains it |
| a shipped hook field change | never arrived (merge keyed on basename) | arrives (merge keyed on script path) |
| an `ask`-ruled scope, human's yes already given | Builder dies on its first write | settled at the plan gate, carried on the task |

- **`kit/ops/KEYS.tsv` — every CONVENTIONS key, on the record.** 37 rows: key, the version that
  introduced it, the effective value when absent, and one plain line naming what the repo loses
  while it is unset. `doctor` compares the registry against CONVENTIONS.md and reports drift in
  ONE line (this repo read "lacks 14 of 37 known keys"); a pre-6.0 install with no registry gets
  silence, not a warning storm. Rows document; they never execute.
- **`polaris adopt` — discovery, not enablement.** For every absent key it appends a COMMENTED
  stub to the end of CONVENTIONS.md — default, absent-cost, since — under a one-time marker
  line. It never edits an existing line, never uncomments, never writes a live value, and a
  second run is a byte-identical no-op that says so. Uncommenting a stub is and stays a human
  act; autonomy itself arrives via the kit-code defaults above, never through this command.
- **The settings.json hook merge learns path identity — and can finally repair what it ships.**
  The old merge keyed on script BASENAME and skipped any existing match, so an entry once
  written was never re-examined: a shipped field change (the ownership guard's timeout,
  10 → 20) could never arrive — and, sharper, a user hook that merely SHARED our basename made
  the POLARIS guard look already-wired, so in such a repo the guard was never installed at all.
  Now a POLARIS-owned entry is one whose command runs a script under `ops/hooks/`; kit entries
  REPLACE their existing counterpart wholesale (matcher, timeout, command) preserving list
  position, user-added hooks are byte-untouched whatever script they run, non-hook keys keep
  their exact merge semantics, and a second run changes nothing.
- **`polaris approve` finishes the `ask` rule kind — which this changelog never announced.**
  Backfill, owed since 2026-07-28: the third RULES kind landed then (contract 64c3742, then the
  RULES.tsv header, the `approved:` task field, the guard's remedy line, and the role/protocol
  surfaces) with no changelog entry. The kind: `ask` = the same denial as `path`, lifted only by
  a human's recorded approval on the task. 6.0.0 completes it: `approve <ID> <scope> -m "why"`
  records the approval (append-only, one board commit, modeled on `grant` via one generalized
  front-matter writer — `grant` widens ownership, `approve` clears a policy gate, and only
  `approve` needs a human). It refuses inside a `feat/*` worktree — a Builder cannot approve its
  own way out, mechanically. Enforcement threads the task ID through the rule scan, so verify,
  handoff, audit, land and the write guard all honor a covering approval — and print WHICH
  approval cleared the scope, so the exception is visible exactly where the Integrator looks.
  No ID → deny, fail-closed. `path` and `content` rules are untouched; an approval never clears
  a `path` rule.
- **`ask` reaches the plan gate, where the question is cheap.** The field failure this kind was
  built for (repo ARC: a human approved a schema change at the plan gate, the ready gate never
  consulted RULES, a Builder claimed the task and died on its first write — the work died with
  the decision already made) is now caught at step 1: `drift` flags a ready task owning an
  unapproved `ask` scope as a `READY GATE:` finding, and `triage` answers three ways — a `path`
  scope → `full`, cannot be built as specified · an unapproved `ask` scope → `full`, get the
  human's yes before starting · a covered `ask` scope → the question is settled, fall through to
  ordinary points-based routing.
- **`voice: standard` is rewritten radically plain.** Under the old row a real close read "Wave
  1 is sealed as sprint/10, the tree is clean…" — short, dense, every noun jargon — because the
  row's "unless you explain it in the same breath" escape hatch LICENSED jargon, the seven
  output rules optimized volume rather than simplicity, and the style's own worked examples (the
  model's actual imitation target) said "Full suite is green". The rewrite kills the escape
  hatch, bans trade words outright — drop the word and say the outcome: merged → "saved into the
  main copy", suite green → "every check passed" — restores the Pre-send check the vendored
  skill always had, and replaces the worked examples with closes that pass the ban. Commands to
  run stay verbatim; `voice: technical` is untouched. A new `plain-voice` golden pins the bar
  sentence, the dead escape hatch and the examples' register — the first mechanical guard the
  style/PROTOCOL byte-parity invariant has had.
- New contract `ops/contracts/key-registry.md`; `hands-free-knobs.md` and `output-style.md` gain
  `## v2` sections. New drills: `adopt` (stubs against the real registry, idempotent, live
  values survive byte-identical) brings the labeled suite to 28; `drill_hookmerge` joins the
  install suite with `drill_live_board` green UNCHANGED — the preserve guarantee is the thing
  being protected. Three new goldens (`keys-drift`, `adopt-stub`, `plain-voice`) bring the
  battery to 17 pairs, all hermetic, none pinning a line that embeds a version number.

## 5.24.0 — 2026-08-03

**Open a second chat on the same repo and it used to become your problem.**

Two sessions collided in the working tree, and every collision surfaced as a question: the second
integrator died on the first one's branch state, a dirty tree stopped `land` cold, one push hiccup
stranded a finished task with its lock held — and none of it was ask-worthy. After plan approval the
mechanics are POLARIS's job. Two sprints, one story: N chats on one repo stop colliding and stop
asking, models route themselves, and the commands longer than the harness's patience stop blocking.

| | before | after |
|---|---|---|
| second integrator, busy lane | dies on the other session's state | bounded wait, then rc 3 with one `queued:` line — never a question |
| dirty tree at land/seal/update | `working tree not clean`, dead stop | parked as `polaris/park-<epoch>`, caveat, proceed; `unpark` restores byte-identical |
| push fails at handoff | finished task stranded in active/, lock held | 3 tries + repair, then degrade: board moves, work safe locally, one ⚠ Note |
| which model a spawn runs on | whatever the platform defaults to | `polaris route` answers; conductor and fleet pass it |
| an 805s suite under a 600s tool cap | times out, returns NOTHING, gets re-run | `bg run test` → keep working → chunked `bg wait`; rc 0/1/2/3, never prose |

- **The integration lease.** `land`, `seal`, `rollback` and express all take ONE shared lane,
  serialized: a busy lane means a 2s-poll wait with progress notes, then rc 3 with a single
  `queued:` line — the conductor polls at wave boundaries instead of asking you to referee. Stale
  leases (crashed holders) are stolen past `integration_stale_minutes`, and a dying process
  releases its own lease on the way out.
- **Park, don't die.** The five dirty-tree die sites become `park` + caveat + proceed: tracked and
  untracked into a named stash, reversible in one command. `update` parks too. `status` and
  `finish` surface the lease and every parked stash, so a second chat's first read explains the
  world.
- **Waves adopt; re-lands are idempotent.** `land` on the base creates, fast-forward-reuses or
  ADOPTS the open `integrate/<date>` instead of demanding you finish it by hand; an already-landed
  ID prints `already landed — skipped` rc 0; a seal with only board noise says `nothing new to
  seal`. Two integrators can no longer die on each other's completed work.
- **Claims and pushes get honest.** IDs are validated BEFORE any lock exists; a stray ref
  literally named `feat` is repaired to `stray/feat-<sha7>` (archived, never deleted); claim
  re-checks ownership disjointness against every active task, catching a planner race at claim
  time instead of as an integrator conflict two builds later. A handoff push gets three attempts
  with a repair between; still failing → the board still moves, the work is safe locally, and the
  task carries one ⚠ Note instead of a stranded lock.
- **Locks learn whose they are.** The board mutex — the one lock in the kit without an ownership
  check — now writes a pid and refuses to release for any other process, mirroring the lease. Any
  process exit in one session could previously delete a mutex another session legitimately held,
  un-serializing two board mutations mid-flight.
- **The doctrine in one place.** `PROTOCOL.md` § N CHATS, ONE REPO is the second-chat decision
  table: claim says taken → claim the next · lane busy → bounded wait · `queued:` → report it and
  end the turn · dirty tree → park · another session's locks, leases and tasks → invisible, never
  stolen unless flagged STALE. And CLAUDE.md's stop-ask list gains the carve-out: git/workspace
  mechanics are never ask material after plan approval — the CLI prints the next step; follow it.
  Real asks stay.
- **Models route themselves.** `polaris route [<ID> | --role R | --points N --risk R]` answers
  with a bare tier word — strong where mistakes multiply (5 points or risk ≠ normal), cheap where
  they don't — overridable per task via `model:` frontmatter. Three CONVENTIONS knobs map tiers to
  real names (this repo: fable / opus / sonnet, never haiku; unset knobs = tier words only,
  behavior unchanged). The CONDUCTOR routes before every spawn, `fleet` injects the ready queue's
  max tier into every pane it opens, `pack` headers carry `· tier`. § MODEL ROUTING goes auto,
  with the honest boundary written down: a RUNNING session cannot switch its own model — routing
  governs what gets spawned and launched.
- **`bg` — the 600s cap stops eating suites.** Measured here so nobody re-measures: spine 144s,
  the 4-drill subset 320s, the sharded suite 169-378s — all inside the cap; the full serial suite
  at 805s and `qa` at 1225s are not, and a capped call returns NOTHING and gets re-run. `bg run
  <key>` detaches it, `bg wait --max 300` collects in bounded chunks, `bg status` speaks rc
  0/1/2/3 — every verdict is rc-file-first, then a live-pid check, because Windows reuses pids.
  Completed jobs rotate to `.prev` (archive, never delete), `sweep --fix` rotates day-old strays,
  a green `qa` warm-stamps so `finish` skips the re-run, and `finish` pends on any job still
  running — but never on a `.prev` archive (one `--force` replace used to wall the run-over gate
  forever). § LONG COMMANDS writes the three bands down, including the subagent rule: never end a
  turn with your job still running.
- **The auto-approver learns the new verbs — and unlearns one.** `route` and `bg
  status/tail/wait` run without prompting inside compound reads; `bg run` keeps its prompt. And
  `check --update` / `--scaffold` LOSE their silent pass: an agent quietly rewriting the goldens
  that gate its own work is the `.github/` problem in miniature. The deliberate, visible path
  stays sanctioned.
- Fixed in passing: the triage-lane golden ran against the LIVE board, so any session filing a
  task turned it red — re-founded hermetic, the pattern both new goldens follow; sprint reports
  gain an LF pin (the goldens' own CRLF pin shipped in-repo at sprint 7) and the report writer now
  commits its own file when it is the only dirt, so session B stops paying for session A's
  forgotten hint.
- New contracts `ops/contracts/shared-checkout.md`, `model-routing.md`, `bg-jobs.md`; six new
  drills (`park`, `claimguard`, `busyint`, `pushdegrade`, `route`, `bg`) bring the suite to 27
  labels; two hermetic goldens (`route-tier`, `bg-lifecycle`) bring the battery to 14 pairs.

## 5.23.0 — 2026-07-27

**5.22.0 shipped the confetti. Across six installed projects, nobody ever saw it.**

Three separate causes, and the first one is the kind of bug that hides behind a healthy-looking
status line.

| | before | after |
|---|---|---|
| a repo whose CLAUDE.md never updates | reports the new version, injects the old protocol | healed in place, and `doctor` can see it |
| the output discipline | a skill only a human can invoke | auto-selected output style, every session |
| the confetti trigger | formal board runs only | any session that changed the repo |
| `update` says | `updated 5.21.0 → 5.22.0` | …and what was refreshed, and what was not |

- **A version that lied.** A `CLAUDE.md` written before managed markers existed could never be
  replaced, so `update` refreshed `ops/`, stamped `ops/VERSION` to the new release, and left the one
  file every session actually reads frozen at install day. Found in the wild: a repo reporting 5.22.0
  while injecting a protocol from three weeks earlier, with every command — `doctor` included —
  calling it healthy. Now the installer wraps that text in markers and refreshes it, keeping anything
  below the separator and saving a byte-exact backup at `.polaris/CLAUDE.md.pre-heal`. If the POLARIS
  text is **not** at the top of the file, the boundary is unknowable and it refuses instead, leaving
  the file byte-identical: a heal that rewrites what it cannot delimit is how rules get lost.
- **The BEGIN marker now carries `[kit X.Y.Z]`,** so the block states its own provenance and `doctor`
  compares it against `ops/VERSION`. Three distinct warnings — no markers, unstamped, stamp
  mismatched — and silence when it is current. Blocks written before stamping still match the marker
  prefix, so one install migrates every kit in the field with no special case.
- **`.claude/output-styles/polaris.md` — the discipline finally arrives on its own.** The vendored
  `i-have-adhd` skill sets `disable-model-invocation: true` in its *upstream* frontmatter, so it only
  ever fires when a human types `/i-have-adhd`; its stated fallback lives in a `PROTOCOL.md` section
  `CLAUDE.md` tells sessions they probably need not open. The "always-on" layer was, in practice,
  neither. The installer now ships an output style and selects it — seven rules, the voice, and the
  closing contract, in every session, with nothing to type.
- **`keep-coding-instructions: true`, and why it gets three guards.** A custom output style
  *excludes* Claude Code's built-in software-engineering instructions unless that key is set — the
  harness would keep POLARIS's voice and forget how to scope a change or verify its work, a failure
  invisible in review and expensive in use. A golden, a `doctor` check and a contract invariant all
  hold that one line down.
- **The confetti fires for ordinary work now,** not just formal board runs — any session that changed
  the repo ends at `polaris finish`, and the exit code still decides. "Changed the repo" is defined
  by tool effect, never intent. Four endings that are *not* exit 0 get explicit rules, including the
  one that matters most: on a POLARIS too old to have `finish`, there is still no H1. The mark is
  worth exactly what checked it.
- `outputStyle` is seeded **set-if-absent, never forced** — `/config` writes your choice to
  `settings.local.json`, which outranks the file we write, so POLARIS never fights for a key it would
  lose. `doctor` reports the effective style instead. Uninstall removes our style and our key and
  leaves any other style alone.
- Deleted a line that had been false for four releases: `upgrade` recited a hardcoded "New since
  v4: …" on every 5.x→5.x run. It now points at the changelog URL that was already in `ops/VERSION`.
- New contract `ops/contracts/output-style.md`; `run-finish.md` gains a `## v2` for the broadened
  trigger. Three new install drills (`heal-pure`, `heal-unmarked`, `heal-refuses`, each asserting the
  quiet-line budget locally), a new `claudemd` selftest label, and a new golden pair.

## 5.22.0 — 2026-07-26

**You could never tell "done" from "stopped talking".**

A lane printed `✅ qa: all green` and went quiet. So did a Builder handing off mid-wave, a Conductor
pausing at a budget cap, and a run that was genuinely, completely finished. Three different states,
one indistinguishable ending — so the human went and re-read the board to find out which one it was.

The definition of "finished" was not missing. It was written down, precisely, at `CONDUCTOR.md`
§ "The second rule" — and locked inside that one role file, where SOLO, the INTEGRATOR and every lane
that ends a run without a conductor could not reach it. This release makes it a command.

| | before | after |
|---|---|---|
| "is the run over?" | re-read the board by hand | `bash ops/polaris finish` |
| the run-over definition | prose, in 1 of 8 role files | executable, inherited by every lane |
| lanes that fire the `done` hook | 1 of 4 (pr-mode seal only) | **all of them** |
| a finished run, on screen | `✅ qa: all green` | **`# 🎉 Complete!`** |

- **`polaris finish` — the run-over gate.** Eleven free board and git checks, then `qa`. Nothing
  building, nothing waiting to land, `ready/` drained per `drain:`, no unmerged `integrate/<date>`,
  no orphan lock, clean tree on base, suite green. rc 0 = the run is over. rc 1 names every pending
  thing on its own line, so "not done" is always actionable rather than a mood. It runs `qa` for you
  instead of trusting that you remember running it — and pays seconds when the suite stamp is
  already green at this commit.
- **The confetti, and why it lives in the reply.** On rc 0 the agent opens its closing message with a
  markdown H1 — `# 🎉 Complete!` — which renders huge and bold in the client. A command cannot do
  this: terminals do not render markdown. So the two halves are split deliberately, and the split is
  the whole point. The command owns the *verdict*; the reply owns the *signal*; the exit code is the
  only bridge. An agent can no longer decide it feels finished.
- **A partial ending now reads as one.** Budget cap, blocked work, red suite: no H1, no confetti —
  two or three warm sentences naming what landed, the one thing still pending, and the single next
  command, per the ADHD output discipline already in `PROTOCOL.md` § VOICE. Seeing 🎉 means 100%
  done, every time, or it means nothing.
- **`blocked/` is a caveat, never a gate.** Whether the human was *told* about parked work is not
  mechanically knowable, so gating on it would make runs un-finishable. Instead `finish` prints it as
  a `caveat:` line and the role files make naming every caveat mandatory. rc 0 means "the run is
  over", never "nothing was left behind".
- **The `done` hook fires exactly once, and now actually fires.** Keyed on the base tip sha in
  `.polaris/finish-stamp`, so it self-clears the moment the next run lands a commit — no expiry, no
  `--reset`. Before this, `notify-gate done` fired only from a pr-mode seal; direct-mode seal,
  `land --express` and SOLO never fired it at all. Every lane ends at `finish` now, so every lane
  fires it.
- **A Builder cannot celebrate, by construction rather than by good behaviour.** `finish` refuses
  outside the primary checkout, and a worktree builder is never in it. That closes five of the six
  subagent dispatch sites mechanically; two lines in `CLAUDE.md` — the only context every subagent
  shares — close the sixth.
- Fixed in passing: `CONDUCTOR.md` contradicted itself on the `drain:` default (one section said
  `queue`, another said `plan`; the CLI's fallback is `queue`, and `plan` is what INIT seeds).
- New contract `ops/contracts/run-finish.md`; new `drill_finish` (six assertions, hermetic);
  `cli-help-parity` 8 → 9.

## 5.21.0 — 2026-07-26

**The phases were never the expense. The contexts were.**

The standing theory was that POLARIS burns tokens because every change — even a one-line change — is
dragged through planner → builder → integrator → QA, paying at each phase. Measured, that is half
right, and the wrong half is the expensive one. `qa`, `verify`, `check`, `triage` and `drift` are
pure shell with zero LLM calls; cutting a phase removes a gate and saves nothing.

What costs is that every context carries a passenger. Measured on the author's machine: **251
skill/agent/command definition files under `~/.claude` inject 34,119 B (~8,500 tokens) into the
system prompt of every session and every subagent it spawns**, invoked or not. A conductor run
opens 6–8 contexts. 197 of those files were the claude-flow/RuFlo agent library, which POLARIS has
never called once.

| | before | after |
|---|---|---|
| unused definitions per context | 24,393 B (~6,100 tok) | **0, archived** |
| …per 6–8 context run | 36,588–48,784 tok | **0** |
| `ownership-guard.sh` (every Edit/Write) | 4,045ms | **976ms** |
| `kit/CLAUDE.md` (injected into every subagent) | 9,340 B | **7,607 B** |
| a Builder's context assembly | 6–15 tool calls | **1** |
| `polaris slim` itself | 1m52s | **2.7s** |

- **`polaris slim` — the token tax, measured and recoverable.** Reports what every context pays,
  per family, and what a run pays for it. `--apply` MOVES the identified machinery into
  `~/.claude/.polaris-archived/`; `--restore` puts it back (verified byte-identical). It is
  deny-by-default about *archiving*: three classes, not two, and anything it cannot positively
  identify as claude-flow machinery is reported and left alone. The first cut had two classes and
  would have archived `apple-design`, `frontend-design` and `emil-design-eng` — craft skills a human
  installed on purpose. The installer prints the report and never applies it.
- **`polaris pack <ID>` — one call replaces a Builder's whole cold start.** Task `## Why` and
  acceptance, the contract verbatim, the repo's *detected* house style, owned vs read-only files,
  the code-map for every owned directory, the public API surface not to break, the traps recorded
  against those exact paths, and the `verify:` list. "Read the brain first, `find` before Grep" was
  prose in five role files and every kickoff — prose a model can skip, and that an obedient model
  spends 6–15 round trips obeying. Now it is a command whose output *is* the context.
  Contract: `ops/contracts/context-pack.md`.
- **`polaris harness` — the app's test suite, generated once, run forever.** The behaviour tier above
  `check --scaffold --app`, which locks shape by reading files and so cannot tell you the app still
  boots. Detects the stack, writes ONE runnable suite (pytest or `node --test`), and captures a
  baseline inventory. Three sweeps — every module imports · every parameterless GET route answers
  non-5xx · every declared entry point runs `--help` — plus "nothing disappeared" against the
  baseline. **A sweep that cannot find what it needs SKIPS and says why; it never passes by
  asserting nothing, and never invents an app factory's arguments.** Verified against a Flask
  fixture (broken route caught, fixed route green, deleted module caught, deleted route caught) and
  a Node fixture (removed npm script caught). Contract: `ops/contracts/app-harness.md`.
- **The write-guard was failing open, and now it does not.** It cost 4,045ms per Edit, of which
  2,900ms was proving Python exists (`python3 -c pass` 559ms + `python -c pass` 920ms) and starting
  it to parse one JSON object. At twice that cost it exceeded its 10s hook timeout under parallel
  builders, got killed, and **silently dropped all three gates**. Now: the interpreter answer is
  cached (as `index_engine()` has always done for the index), `file_path`/`cwd` are read by the same
  pure-bash JSON parser `readonly-allow.sh` uses, and Python is not started at all unless a
  `content` rule could actually match — most repos have none. On a machine with no Python the path
  and ownership gates are now **enforced** rather than skipped entirely.
- **`find … -exec <read-only verb>` stops asking permission.** `-exec` is a launcher, so it is
  exactly as safe as what it launches — the same reasoning `xargs` has always had. It now recurses
  through the verb gate. `find . -exec rm`, `-exec sed -i`, `-exec sort -o`, `-exec python`,
  `-exec bash -c`, `-execdir`, and a `-o -delete` tail all still stop and ask. `{}` is accepted as a
  literal because bash requires whitespace after `{` to open a group, so `{}` can never be command
  syntax. The golden battery grew 47 → 63 cases.
- **SOLO is the default lane, and the lane is a command.** `start` and any unprompted work request
  now run `bash ops/polaris triage` and take line 1 — no more guessing SOLO-vs-CONDUCTOR from prose,
  where a wrong guess toward `full` costs a whole sprint of contexts. The SOLO envelope widens from
  ≤2 to ≤3 points: this repo's own calibration records that points predict scope and merge risk, not
  wall clock (5pt p50 = 2pt p50 = 0.5h, n=8, 0 kickbacks). Every gate still runs — SOLO collapses
  sessions, never checks.
- **`i-have-adhd` ships with the kit** (MIT, github.com/ayghri/i-have-adhd), vendored verbatim with
  its licence and a `SOURCE.md`, so `/i-have-adhd` works the moment POLARIS is installed with no
  `claude plugin install` step. Its frontmatter sets `disable-model-invocation: true`, so on its own
  it would never fire — `ops/PROTOCOL.md` § VOICE therefore carries the same discipline as seven
  always-on rules under BOTH voices. Less preamble is directly fewer output tokens.
  `ops/tests/adhd-skill-installed` proves it landed, licence and opt-in flag intact.
- **`bench.sh --context`** reports injected-context bytes per source, so the claims above are
  reproducible rather than asserted. `ops/PROTOCOL.md` gains § LANES (why a lane is a command, why
  one role never does two jobs) — moved out of the router, which every subagent pays for.
- **Answered, with numbers: no, a native C/Rust search engine is not the fix.** `bash -c true` costs
  115ms on this machine; `find`'s 810ms is ~115ms bash + ~500ms Python start + ~100ms of query, and
  `grep -rn` beats it outright at this repo size. A native binary would save ~600ms of wall clock
  and **zero tokens**. The win is cutting the NUMBER of calls, which is what `pack` does. The
  `index_engine()` seam stays for the day a repo is large enough to change that arithmetic.

## 5.20.0 — 2026-07-25

**Measure first, then fix what the measurement actually found.** Every performance claim in this
kit was a comment written from memory, and when they were finally timed several were wrong by 5×.
`find` was documented at 0.70s and ran at 1.1–2.0s. `hostname` was documented at 0.07s and cost
0.52s. The fix for "searching is slow" turned out not to be a faster search at all.

Measured on this repo (136 files, Windows/Git Bash), before → after:

| | before | after |
|---|---|---|
| `polaris help` | 2820ms | **201ms** |
| `_guard` (runs on every Edit/Write) | 2647ms | **572ms** |
| `polaris find` | 1119–2038ms | **666ms** |
| `polaris rules` | 1822ms | **1096ms** |
| `polaris check` (goldens) | 19s | **12.7s** |

- **Plan mode stops asking permission — in every repo, on every machine.** New
  `ops/hooks/readonly-allow.sh`: a PreToolUse hook that parses a Bash command and auto-approves it
  only when *every* segment is provably read-only. An allowlist structurally cannot do this —
  `Bash(grep:*)` matches one command, not `find … | xargs wc -l | sort | head`, and a fresh repo or
  machine starts empty regardless. Deny by default: an unknown verb, an unparsed construct or an
  unrecognised redirection produces no output at all and the normal prompt runs. `python -c`,
  `node -e`, `bash -c`, `tee`, `sed -i`, `sort -o` and `find -exec` are refused by name — they are
  the write doors on otherwise-read verbs. 47 cases (23 allow, 24 refuse) are pinned by
  `ops/tests/readonly-allow`.
- **…and installation now actually delivers it.** Three silent no-ops fixed: `install.sh` merged
  only `hooks.PreToolUse[0]` and bailed early on `grep -q ownership-guard.sh`, so a repo that
  already had `.claude/settings.json` never received a second hook; `refresh_machine_kit` armed
  three auto-mode keys and never re-applied the permission rules, so existing installs never got new
  ones; and the shipped settings template had no `permissions` key at all. Merging is by hook script
  NAME now, not array position, and is idempotent.
- **~2.2s of preamble removed from every command.** It ran before any command did any work, and the
  write-guard paid it on every edit: `cfg base` 683ms + `hostname` 524ms + a redundant
  `rev-parse --git-dir` 171ms + `SELF` in three subshells 132ms. Now one git call, one `cfg_boot`
  awk for all three keys, `SELF` from the already-resolved `OPS_DIR`, and `WHO` computed on demand.
  Two more forks found by tracing: `IFS="$(printf '\t')"` sits in a *while condition*, so it
  re-forked once per RULES line (42 rules ≈ 42 forks) on the guard's path, and `rule_scan_path`
  built a pipe per rule to reach `owned_match`. `help` now answers above the module loader entirely.
- **`ops/bench.sh`** reproduces the table above, and `ops/tests/startup-budget` asserts the
  *structure* that produced it — timings flap, fork counts do not.
- **The suite is paid once, not two or three times.** `polaris verify` now REFUSES a `verify:` entry
  that is the full suite: it runs 2–3× per task on top of the wave gate that already covers it, and
  the 2026-07-25 audit found 24 of 46 landed tasks doing exactly that. `PLANNER.md` had said so in
  prose since 5.15.0; a rule half the board violates is not a rule. `qa` also skips the suite when
  HEAD has not moved since the last green run and the tree is clean (`.polaris/suite-stamp`) — this
  is what stops a conductor re-running a suite the integrator just passed. `qa --force` overrides.
- **New SOLO lane: a one-line change costs one context, not four.** `ops/roles/SOLO.md` — one
  session plans, builds and integrates a trivial change with zero subagents. Entry is mechanical:
  `polaris triage` prints `solo` | `express` | `full` from points, risk, `express:`, `publish:` and
  the RULES-guarded paths, so nothing re-derives the six conditions by reading the board. Every gate
  still runs; SOLO collapses SESSIONS, never CHECKS.
- **The brain maintains itself.** `doctor` now REFRESHES a stale brain instead of advising you to,
  and it compares the code sha as well as the board timestamp — the old test looked only at
  `board-changed`, so this repo's own brain sat four releases behind while every role file told
  agents to read it first. `prefs.md` had two real bugs: the indent rules ended in `next`, so quote
  and line-length counting never saw an indented line (i.e. never saw code inside a function), and
  an empty sample printed zeros as though they were measurements.
- **`find --importers` resolves variable-built and mirrored paths.** `. "$OPS_DIR/lib/core.sh"`
  matches on its literal tail, and in a self-hosting repo the candidate in the importer's own tree
  wins — an exact tie resolves to NULL rather than a coin flip, because an edge into the mirror
  would point a Planner at a file that did not change. Both rules are pinned by `index.py
  selfcheck` and were each verified to fail it when disabled.
- **`check --scaffold --app`** generates goldens for the HOST application: declared dependencies
  (Invariant 8 as a diff — an unauthorised package reds instantly), npm script names, the HTTP route
  table, the migration set, and referenced env var NAMES. All by reading tracked files; it never
  runs the app, opens a port or touches a database.
- **`ops/contracts/code-index.md`** written — `search.sh` and `index.py` had both cited it for two
  releases and it had never existed.

## 5.19.1 — 2026-07-25

**What scaffolding this repo taught us.** Running `check --scaffold` on POLARIS itself produced
three goldens that were worse than nothing, and every repo would have got the same ones. Fixed in
the generator rather than deleted by hand, because the point is that the next repo gets it right
without anyone reviewing it twice.

- **Never lock a tree whose job is to change.** `scaffold_dirs` now skips `ops/` and `kit/ops/`
  (POLARIS's own INSTALLED copy — a 571-line `api-ops` golden would have reddened on every
  `polaris update`, asserting the opposite of the intended workflow), `docs/` (where `seal` writes a
  sprint report every wave), and `.github/` (human-owned and RULES-guarded, so an agent could not fix
  a red there anyway). Same reasoning that already excluded them from `prefs.md`.
- **No duplicate goldens.** A candidate whose output is byte-identical to an existing golden is
  skipped and counted. Caught for real: a generated `board-fm-cols` that duplicated the hand-written
  `board-fm-shape`. Two goldens asserting one thing double the cost of every real change.
- **`cli-help-parity` counts distinct commands, not matching lines.** Adding `check --scaffold` as a
  second usage form took the count 8 → 9 and reddened an addition that broke nothing. The assertion
  was always "all 8 daily commands are documented"; it now measures that, and still drops to 7 the
  moment one disappears.

## 5.19.0 — 2026-07-25

**Use what we already built.** 5.18.0 shipped a working code index and then never told anyone it
existed: no role file mentioned `polaris find`, and `CLAUDE.md` still said "Grep, don't browse". The
index was correct, fast, and dead weight. This release wires it in, makes the hot path actually
fast, and turns the golden-test harness from a mechanism into a corpus you can generate.

- **`find` / `show` are now the protocol's first move.** `CLAUDE.md`, all four role files, the brain's
  routing table and `MANUAL.md` say find-first, grep-second. The brain's INDEX gains a top row that
  routes a symbol lookup to a COMMAND rather than a file — 0 hops, not 2. A selftest drill asserts the
  row, so the index can never again be built, correct, and unused.
- **The hot path lost its 1.9s of dead weight.** `find` read none of the globals the entry point
  resolved for it. Traced: git-common-dir 0.47s, three `cfg` reads 1.0s, hostname 0.07s — on a command
  an agent runs ten times a task. `find`/`show` now run in a fast path above the loader, one git call
  deep, and exit. The engine probe is cached in `.polaris/index-engine`. **3.64s → 0.70s**, output
  byte-identical.
- **The index is O(changed), not O(repo).** `find` rebuilds incrementally on every lookup, which meant
  reading and SHA-1ing every tracked file *per lookup* — 0.5s of pure hashing on a 3,000-file repo,
  every time. Now it stats first and only reads what moved, with git's own racily-clean guard so a
  same-second same-size edit is still caught. Measured on a 3,000-file repo: **943ms → 628ms** warm.
  Schema 2; an older index rebuilds itself once.
- **`polaris check --scaffold` writes the tests.** The harness existed with four goldens and no
  generator. Scaffold detects the repo's public surface from the index and writes `.cmd`/`.expected`
  pairs, running each candidate twice and discarding anything that flaps, is empty, or whose command
  is missing. Never overwrites a reviewed pair. New `find --api <glob>` gives it the one output shape
  stable enough to lock — sorted `path/kind/name`, with line numbers and churn deliberately excluded.
  These are regression locks, not correctness proofs, and they say so.
- **`CLAUDE.md` 17,661 → 8,734 bytes.** The harness injects it into the conductor *and* every
  subagent, so its size was multiplied by four on every run. Role dispatch, the invariants and
  stop-and-ask stay; the command table, disk layout, token discipline, model routing and voice move to
  the new `ops/PROTOCOL.md`, read on demand. Roughly 9k tokens back per run.
- **The brain accumulates now.** `prefs.md` detects house style by counting — indent, quotes, naming,
  test layout — and prints the evidence behind every row, saying `mixed` rather than guessing when no
  majority exists. `learned.md` distills co-change pairs from git history, which is the one fact
  neither `metrics` nor the Learned log can give the Planner: which files move together, and therefore
  cannot sit in two different `files_owned` sets. Both zero-LLM. `ops/contracts/brain.md` v2.
- **A bug worth naming:** `prefs.md` first shipped counting POLARIS's own installed `ops/` bash, and
  told a fresh TypeScript repo its convention was snake_case on the strength of 165 functions that
  came with the tool. `ops/`, `kit/ops/` and `.claude/` are now excluded from style detection.

## 5.18.0 — 2026-07-25

**Stop paying for what you already know.** A run was burning tokens and hours on work no model
needed to do: agents hunted for code with repeated greps, the Planner read the whole board to learn
nine fields, a QA scout re-checked a green that a deterministic command had already proven, and
nothing put a ceiling on a run at all. This release moves that work off the model and onto the
machine — and fixes a guard that was quietly on its way to failing open.

- **`polaris find` / `polaris show` — the one-hop answer to "where is X".** A generated SQLite index
  (`.polaris/index.db`) over ~15 languages returns `path:line` + signature, one line per hit, ranked
  exact → prefix → substring and boosted by git churn and import fan-in. `show <path>#<symbol>`
  prints just that symbol's body instead of the file. Measured on this repo: a lookup that produced
  an ambiguous 81-token grep dump now costs 36 tokens with the definition first. Stdlib python +
  sqlite3, three tiers (FTS5 → LIKE → live scan) so it works with no compiler, no pip, and degrades
  to plain Grep when there is no python at all. New `kit/ops/index.py`, `kit/ops/lib/search.sh`.
- **`polaris check` — golden-output acceptance, zero LLM.** `ops/tests/<name>.cmd` runs and its
  stdout is diffed against `<name>.expected` (optional `.rc` for the exit code). A missing golden is
  RED, never silently green. Rides the existing `uat:` slot, so `qa` needed no change. Write the
  pair once while the context is already in hand; every run afterwards costs a subprocess instead of
  a subagent.
- **`polaris board-fm` — the Planner stops reading the board.** One TAB line per task carrying the
  nine fields the ready gate and dedupe actually use. Measured here: **159,093 B → 7,999 B, −94%**,
  and the gap widens with every task you finish.
- **The write-guard was heading for a silent failure.** It ran two full CLI startups per edit at
  ~6.7s against a 10s hook timeout; under parallel builders it would exceed that and **fail open**,
  dropping ownership enforcement with no sign. Root cause was `cfg`: a five-process pipeline costing
  ~1.2s per config read on Windows, called four-plus times on every single invocation. Now one awk.
  With a merged `_guard` entry point and a need-scoped module loader: **6,660 → 3,799 ms per write**,
  18% of a raised 20s budget. A cost fix and a correctness fix in the same change.
- **Runs are bounded.** `drain: plan` is the new default — one approval authorizes the plan the human
  approved, not the whole ready queue. Plus `run_max_tasks` / `run_max_minutes` / `run_max_agents` /
  `run_fix_waves`, checked at wave boundaries, ending in a clean stop that integrates what landed and
  reports. The interview is capped at 3 rounds, matching INIT.
- **`qa_scout: auto`** — the runtime scout spawns only where no automated check exists and the run
  touched a declared `runnable:` path. It found real drift once; the fix became a permanent `verify:`
  grep, which is the whole lifecycle. It should be earned, not assumed.
- **`test_fast:`** — a per-task gate for repos whose suite outgrew the harness. This kit's own suite
  measured 820s against a 600s tool ceiling, so every foreground run was timing out and being re-run;
  the fast tier is 320s and completes. The full suite still gates the wave, `qa`, and CI.
- **Rules maintenance is an agent's job** (owner decision). `ops/RULES.tsv` may be added to, edited,
  and pruned directly, with the reason recorded inline. Removing a rule remains a judgement about
  policy — never a way to get unstuck. Two long-missing rules landed with it: `ops/lib/` (unguarded
  since the 5.16.0 split, so every installed module was quietly hand-editable) and `ops/index.py`.

## 5.17.0 — 2026-07-22

**Seamless by default: the board reads the repo without stopping to ask.** Planning meant a
permission prompt on nearly every bash command — `grep`, `git status`, a `python -c` that only
reads a file — because a shell command can't be classified read-only ahead of time, and a compound
or interpreter command can never be safely allow-listed. So POLARIS now arms Claude Code's **auto
mode** at install AND update time: non-destructive commands run unprompted, in plan and execute
mode, while anything destructive or irreversible still stops and asks. The hands-free loop can
finally read freely.

- **Auto mode armed on install.** `bootstrap.py::merge_permissions` sets `permissions.defaultMode
  = "auto"` plus `skipAutoPermissionPrompt` and `useAutoModeDuringPlan` in `~/.claude/settings.json`,
  in the same atomic, fail-open pass that pre-authorizes the POLARIS commands. Set-if-absent, and
  gated by the existing `--no-permissions` flag. `kit/ops/bootstrap.py`.
- **...and on update.** `ops/polaris update` used to refresh the cached kit but leave settings
  untouched — so updating an existing machine stayed prompt-heavy. `refresh_machine_kit` now arms
  the same keys, silently and fail-open under `set -eu`, so updating ANY machine makes it seamless
  there too, not just the next fresh repo. `kit/ops/lib/admin.sh`.
- **Guardrails unchanged.** Auto mode decides only whether to PROMPT — it never disables hooks. The
  ownership write-guard, `ops/RULES.tsv`, and `polaris verify` still hard-block out-of-scope writes
  and danger zones in every mode, and the STOP-AND-ASK list (delete, add dependency, schema change,
  force-push, merge `risk: high`) is destructive, so it keeps asking.
- **Opt-out kept.** `--no-permissions` skips it, and an explicit stricter `defaultMode` you set
  yourself is respected — arming never overrides a choice already on disk.

Why it matters: a planner that has to ask before every `grep` is a planner nobody lets run
unattended. This closes the last routine prompt between POLARIS and a genuinely hands-free read.

## 5.16.0 — 2026-07-21

**Many hands: the CLI is no longer one 3,800-line file.** `ops/polaris` was a single monolith —
the reason every CLI sprint ran serially (one file, one owner at a time) and the reason the
embedded ~1,800-line selftest pushed the suite past the tool's time limit and stalled healthy
work. It's now a 163-line entry (globals + lib-loader + dispatch) that sources seven runtime
modules, with the selftest split into labelled groups that can run sharded. Verbatim relocation —
zero behavior change, proven byte-identical and by a full command-by-command scout pass on a real
modular install. `ops/contracts/module-layout.md` · `selftest-sharding.md` · `install-parity.md`.

- **Runtime-sourced modules.** `ops/polaris` loads `ops/lib/{core,ownership,builder,integrate,knowledge,observe,admin}.sh`
  in fixed order, then dispatches. A missing module dies before anything runs with a remedy that
  names the installer and `update`. No build step — `install.sh` copies `ops/lib/` recursively and
  `pack.py` ships every tracked module. `kit/ops/polaris`, `kit/ops/lib/*.sh`, `kit/ops/install.sh`.
- **Selftest split + opt-in sharding.** The suite moved into `ops/lib/selftest/` (spine + six drill
  groups, one `drill_<label>` per label). `doctor --selftest --only <labels>` takes comma-lists for
  targeted re-checks, and `--selftest --parallel <N>` runs the drill set across N shards with an
  aggregated verdict. Serial stays the default; CI stays serial. `kit/ops/lib/selftest/`.
- **Hermetic drills.** Every labelled drill now leaves the shared fixture as it found it, so
  `--only` subsets and `--parallel` shards are order-invariant — the coupling that made sharding
  unsafe is gone. `kit/ops/lib/selftest/policy.sh`.
- **Docs track the layout.** `kit/CLAUDE.md` STATE tree + THE TOOL and `kit/ops/MANUAL.md` gain the
  modular-CLI map and the missing-module remedy. Contracts pin the loader order, module boundaries,
  sharding semantics, and installer parity.

Why it matters going forward: future CLI sprints get disjoint per-module ownership (real parallel
lanes instead of a serial chain), every file under review is small, and the suite can be sharded
back under the time limit. This sprint itself was the last one the monolith forced to run serially.

## 5.15.0 — 2026-07-20

**The fast lane: requests stop taking hours.** Telemetry showed building averaged 12 minutes
while everything around it — serial waves, cold-start context, full-suite re-runs, fixed
ceremony — consumed the day (integrate avg 2.3h, 92% of cycle time). 5.15.0 attacks each
cause; every quality gate survives untouched.
`ops/contracts/brain.md` · `express-lane.md` · `pipelined-integration.md` ·
`verification-tiering.md` · `status-brief.md`.

- **The brain.** `brain [--refresh]` generates `.polaris/brain/` — a git-ignored, any-model
  knowledge base (INDEX routing + code map + board digest + contract digests + commands +
  gotchas) with a ≤4-hop lookup guarantee. `seal` and `done` keep it fresh automatically;
  `doctor` warns when it's stale. Role files and conductor kickoffs read the brain FIRST,
  repo second — cold-start re-derivation (measured at ~1.6M duplicated tokens per sprint)
  stops. Scales from greenfield to multi-thousand-file repos via per-directory
  summarization. `kit/ops/polaris`, `kit/ops/roles/`.
- **Express lane.** Small requests stop paying the full pipeline: conductor triage routes a
  single ≤2-pt normal-risk task to one builder + `land --express <ID>` — audit, land, ONE
  full suite, seal, run-verify, done in a single pass — skipping the QA scout and EVOLVE
  (no signal in a sample of one), still ending at the full `qa` gate. Four refusals guard it
  (>1 task · risk:high · `express: off` · `publish: pr`). New key `express: auto | off`,
  default auto. `kit/ops/polaris`, `kit/ops/roles/CONDUCTOR.md`.
- **Pipelined integration.** The integrator spawns at the FIRST handoff and lands tasks as
  they arrive in review/, in dependency order — a wave's wall-clock is no longer hostage to
  its slowest lane (measured here: integrate avg 2.3h → 1.8h). Every conductor kickoff
  template now carries the foreground rule that ends the background-notification stalls,
  plus dead-lane recovery guidance. `kit/ops/roles/CONDUCTOR.md`, `kit/ops/roles/INTEGRATOR.md`.
- **Verification tiering.** `doctor --selftest --only <pattern>` runs the always-on spine
  plus a labeled drill subset for cheap targeted re-checks (distinct subset pass line —
  it can never impersonate the full gate); `qa` stamps suite duration and `land` hints when
  a suite outgrows paranoid mode's <2-minute rule. `kit/ops/polaris`.
- **Readable feedback.** `status --brief` answers "where are things?" in one plain-English
  paragraph; `metrics` opens with an "In plain English:" line. `kit/ops/polaris`.
- **Post-scout fixes** (caught in a scratch install before tagging): brain `commands.md` no
  longer truncates the effective-CONVENTIONS values; a completed wave now ends with the
  brain FRESH (done refreshes like seal); `land` output is free of git merge chatter on
  Windows; `type: test`/`docs` tasks land as `test(...)`/`docs(...)`; MANUAL's brain file
  count reconciled. `kit/ops/polaris`, `kit/ops/MANUAL.md`.

## 5.14.1 — 2026-07-20

**`report --all` attributes sealed tasks correctly.** A combined `local` declaration in
`resolve_sprint_ids` expanded `$n` before assigning it, so the `--all` pass resolved sprint tags
from the caller's variable and quietly filed sealed tasks under "(unsealed)". Caught by the
testbed verification of the published release, not the fixture's happy path — the selftest now
carries a Rule-2-blind drill that is red on the unfixed function. `kit/ops/polaris`.

## 5.14.0 — 2026-07-20

**One PR, clean graph: the shared remote finally reads like a changelog.** Board bookkeeping
moves off `<base>` onto its own `polaris/board` branch, a wave can ship as ONE pull request on
a protected main, and every sealed sprint writes a management-readable report that rides the
same merge. Defaults preserve today's behavior — `publish: direct` until you opt in; existing
boards migrate with one explicit `polaris upgrade`.
`ops/contracts/quiet-board.md` · `ops/contracts/publish-modes.md` · `ops/contracts/sprint-report.md`.

- **Quiet board.** `chore(board):` commits leave `<base>` forever: every board mutation now
  commits the moved set (`ops/board/**` + `ops/SPRINT.md`) to `refs/heads/polaris/board` via
  secondary-index plumbing — files stay at their on-disk paths, no second worktree, and
  `sync_board` pushes the board ref (which a protected main can't reject). `done`'s `map_delta`
  lands as its own `docs(map): <ID>` commit only when non-empty. `upgrade` migrates a 5.13
  board idempotently; `doctor`/`resume` materialize the board in a fresh clone; `uninstall`
  removes the branch; `claim`/`resume` print primary-anchored task paths (worktrees no longer
  carry `ops/board`). `kit/ops/polaris`.
- **`publish: direct | pr`.** New CONVENTIONS key. Under `pr`, `handoff` keeps `feat/<ID>`
  local — feature branches never reach the remote — and `seal` pushes ONLY `integrate/<date>`,
  printing the ready-made Bitbucket PR-create URL plus a suggested title/description. After the
  human merges the PR (merge commit, never squash), `seal --sync` fast-forwards `<base>`,
  verifies every `[<ID>]` landed, moves the `sprint/<n>` tag, and deletes the integrate branch
  both sides. Under `direct`, a rejected base push now suggests `publish: pr` instead of
  failing quietly. `kit/ops/polaris`, `kit/ops/roles/INTEGRATOR.md`, `kit/ops/roles/INIT.md`.
- **Sprint reports.** `report [--sprint <n> | --all]` renders `<reports>/sprint-<n>.md`
  (default `docs/sprints/`) — per task: ID, title, points, risk, the `## Why`, acceptance
  criteria, files touched, landed sha, dates — from board state and history, including past
  sprints. `seal` auto-commits the wave's report as `docs(sprint-N): report` on
  `integrate/<date>`, so the record rides the same merge/PR management will browse.
  `kit/ops/polaris`.
- **Remote hygiene.** `sweep` flags merged `integrate/*` strays (`--fix` deletes, diverged ones
  are never touched); `seal` counts rejected base pushes and `doctor` recommends `publish: pr`
  once the pattern is clear. `kit/ops/polaris`.
- **Docs catch up.** Invariant 6 now names the board ref; THE TOOL table covers
  `report`/`seal --sync`/mode-aware `handoff`; MANUAL gains by-hand recipes for the board
  commit, both publish modes, migration, and fresh-clone materialization; role files teach the
  new flow. `kit/CLAUDE.md`, `kit/ops/MANUAL.md`, `kit/ops/roles/`.

## 5.13.0 — 2026-07-18

**Hands-free core: the loop can run past the plan-gate wait, keep draining backlog, read a
standing roadmap, and page you only at the moments it actually needs a human.** Every knob
defaults to today's exact behavior — nothing changes until you opt in.
`ops/contracts/hands-free-knobs.md`.

- **The autonomy dial.** One `autonomy: standard | trusted` composition knob (or `plan_gate`,
  `builder_questions`, `evolve_apply` set individually) lets the Conductor skip the plan-gate wait
  on genuinely low-risk plans, Builders default reversible spec details instead of asking, and
  EVOLVE auto-apply its fixed, reversible allowlist — risk:high approval, STOP-AND-ASK, and RULES
  stay in force under every setting. `kit/ops/roles/CONDUCTOR.md`, `kit/ops/roles/BUILDER.md`,
  `kit/ops/roles/EVOLVE.md`.
- **Backlog drain.** `drain: backlog` (+ `drain_slices`) has the Conductor keep promoting a plan's
  next ready-gated slice from `backlog/` after the original ready set empties, instead of ending
  the run with groomed work parked. `kit/ops/roles/CONDUCTOR.md`, `kit/ops/roles/PLANNER.md`.
- **ROADMAP.** A human-authored, ordered outcome list agents read — never write — when a kickoff
  carries no objective and the board is empty, offering the next unstarted line as the candidate
  objective. Skeleton ships at `kit/ops/templates/ROADMAP.md`. `kit/ops/roles/PLANNER.md`.
- **Notify v2.** `POLARIS_SEVERITY` (`info` / `gate` / `done`) rides every `notify:` hook
  alongside a distinct `blocked` board event, plus a `notify-gate` shim the Conductor calls at
  every human wait — so a recipe can page only when the run is actually stuck. Copy-paste
  ntfy.sh/Slack recipes in `ops/PROMPTS.md`. `kit/ops/polaris`.

## 5.12.0 — 2026-07-18

**One clean commit per landed task, one tagged commit per sealed sprint.** A landed task used to
arrive on `<base>` as a `--no-ff` merge of its whole `feat/<ID>` branch — WIP commits, false
starts, and all — so `git log` on `<base>` was unreadable as a changelog. History is now
squash-per-task, tag-per-sprint, and reversible; existing history is never rewritten.

- **`land` / `seal` replace the per-task `--no-ff` merge.** `land <ID>` squashes a reviewed
  task's branch into ONE commit on `integrate/<date>`, message built from the task file itself
  (`## Why` body + acceptance criteria + builder Notes, via the new pure helper
  `task-commit-msg`) plus a `Landed-from:` trailer pointing at the branch tip. `seal [<date>]`
  folds a sprint's `integrate/<date>` into `<base>` with one `--no-ff` merge and a lightweight
  `sprint/<n>` tag. `kit/ops/polaris`.
- **`history` and `rollback` read and undo it.** `history [--tasks <n>]` prints `<base>`'s
  first-parent log with `chore(board):` commits filtered out — a changelog for free.
  `rollback <ID | sprint/<n>>` reverts a landed task or a whole sealed sprint, never resetting or
  force-pushing. `kit/ops/polaris`.
- **Squash breaks feat-branch ancestry, on purpose.** Everywhere the kit asked "is this task
  merged?" via `merge-base --is-ancestor`, it now checks for a commit ending `[<ID>]` in `<base>`
  history first, falling back to the old ancestor check so hand `--no-ff` merges (MANUAL.md) keep
  working. Covers `done`'s merge gate, its remote-branch cleanup, and `sweep`'s stray detection.
  `kit/ops/polaris`.
- **The Integrator recipe moves to land → seal.** Per-task audit + `land` in dependency order on
  `integrate/<date>`, full suite once the combined tree is green, `seal`, then per-task
  `run-verify` + `done` on `<base>`. `kit/ops/roles/INTEGRATOR.md`.
- **Docs catch up.** THE TOOL table gains `land`/`seal`/`history`/`rollback` and the one-line
  history model; MANUAL.md gains hand-runnable fallback recipes for `land` and `seal`; INIT notes
  the history model and offers a clean-log git alias for new repos. `kit/CLAUDE.md`,
  `kit/ops/MANUAL.md`, `kit/ops/roles/INIT.md`.

## 5.11.0 — 2026-07-17

**Your product carries no AI fingerprints.** Sprints were landing commits stamped
`Co-Authored-By: Claude … <noreply@anthropic.com>` — written by the coding harness, not by the
kit, so nothing in the kit prevented them. And every landed task left its `feat/<ID>` branch
rotting on the remote. Both are now the kit's problem, mechanically.

- **AI attribution is dead, three layers deep.** (1) The shipped `.claude/settings.json` turns
  the harness behavior off at the source (`"includeCoAuthoredBy": false` + empty `attribution`),
  and the installer heals EXISTING settings that pre-date the key. (2) A new git `commit-msg`
  hook — installed into the repo's shared hooks dir, so every builder worktree runs it — strips
  AI-provider attribution from every commit whatever wrote it: Claude/Anthropic, Copilot,
  Cursor, Codex/ChatGPT, Gemini, Devin, aider, `[bot]` co-authors, `🤖 Generated with …` badges.
  Human `Co-Authored-By` trailers pass untouched; the hook cleans, it never blocks. A foreign
  commit-msg hook or `core.hooksPath` is respected with a chain-by-hand note, never clobbered.
  `doctor` re-installs the hook on fresh clones (clones don't carry `.git/hooks`). (3) One line
  in the protocol tells every model, on any harness: no attribution lines, ever.
  `kit/.claude/settings.json`, `kit/ops/hooks/commit-msg`, `kit/ops/install.sh`,
  `kit/ops/polaris`, `kit/CLAUDE.md`.
- **`done` takes the remote branch with it.** `handoff` pushes `feat/<ID>`; `done` now deletes
  it from origin too — but only after proving the remote tip is fully merged into base. A
  diverged tip is left in place with a pointer, never lost. `kit/ops/polaris`,
  `kit/ops/roles/INTEGRATOR.md`, `kit/ops/MANUAL.md`.
- **`sweep` cleans up the past.** New remote-hygiene pass: any `origin/feat/<ID>` whose task is
  in `done/` is flagged; `sweep --fix` deletes the fully-merged ones and refuses the diverged
  ones (those it names, with the exact inspect command). Point it at a board that predates this
  release and the branch wall comes down. `kit/ops/polaris`.
- **Selftest proves both.** New drills: a commit stamped with AI trailers must come out clean
  (subject intact), and a bare-origin fixture proves handoff pushes, `done` deletes, and
  `sweep --fix` removes a resurrected stray. `kit/ops/polaris`.

## 5.10.0 — 2026-07-16

**The loop closes itself.** 5.9.0 promised hands-free after the one plan approval; real runs
still stalled at phase boundaries, ended without proof the work was green, and left queued work
and self-tuning for the human to come back for. Now a conductor run has a mechanical finish
line — and setup got a question shorter.

- **`polaris qa` — "is everything okay?" in one shot.** Runs the full CONVENTIONS suite
  (test/lint/typecheck/build, `uat:` if set), then `drift --strict`, then doctor's env check —
  every check even after a red, one line each, rc 1 if anything was red. The Integrator runs it
  before reporting; the Conductor runs it ITSELF after integration — a subagent's "green" is
  never taken on faith. Selftest gains green/red qa drills. Building it surfaced a latent config
  bug, also fixed: a blank CONVENTIONS key with a trailing comment (`lint:  # none`) used to read
  as the comment text — qa would have run it as a no-op and called it green. `kit/ops/polaris`,
  `kit/ops/roles/INTEGRATOR.md`, `kit/ops/MANUAL.md`.
- **Phase boundaries are not stopping points.** The conductor's contract now says it as a rule: a
  finished phase is a starting gun — the next phase launches in the same turn, and the run is over
  only when every planned task is done or parked-with-reason, the queue is drained, `qa` is green
  on base, EVOLVE's proposals are in, and the close report is delivered. Plus a
  compaction-recovery recipe: the board is the run's memory — re-anchor from `polaris status`,
  never re-interview. `kit/ops/roles/CONDUCTOR.md`.
- **The run checks its own work — and fixes it.** New Check phase after integration: `qa` plus one
  read-only QA scout that exercises the changed flows hunting for runtime errors. Anything red
  starts a fix wave (a planner files the bugs, builders fix, integrate, re-check), capped at two
  per run, then parks the offenders and says so plainly. `kit/ops/roles/CONDUCTOR.md`.
- **The queue drains itself.** New `drain:` convention (default `queue`): after the plan's own
  tasks land, the run keeps going until `ready/` is empty — disclosed at the plan gate, never a
  surprise. `drain: plan` restores stop-after-plan. `kit/ops/roles/CONDUCTOR.md`,
  `kit/ops/roles/INIT.md`.
- **The run tunes the kit before signing off.** After the final green `qa`, an EVOLVE subagent
  diagnoses the sprint's data; its ≤3 evidence-backed proposals land numbered in the close report —
  apply one with "approve <n>"; nothing ever applies itself. `kit/ops/roles/CONDUCTOR.md`.
- **Terminal panes stop dying silently.** When the last builder hands off and nothing is left to
  build, `polaris handoff` says so and prints the integrator kickoff (plus an `all-review` event
  for `notify:`); with work still queued it says how to start it. `kit/ops/polaris`.
- **Setup is two questions.** INIT's express lane is now the default, not an offer: voice, then
  the goal — the config-confirm round fires only for what genuinely cannot default (an
  unclassifiable danger zone, an underivable command). `kit/ops/roles/INIT.md`.

## 5.9.3 — 2026-07-16

**Setup starts itself, whichever door you came through.** A real "update POLARIS" on a
never-configured repo showed an agent quoting the run-INIT epilogue and still deferring it as "a
separate step from the update you asked for". Every install- or update-shaped interaction on an
unconfigured repo (no `ops/CONVENTIONS.md`) now ends by RUNNING setup in the same chat, not by
suggesting it.

- **The epilogue closes the loophole**: "this holds whatever the human asked for — install, update,
  or reinstall: an unconfigured POLARIS is not delivered. Running setup now IS the request."
  `kit/ops/install.sh`.
- **`polaris update` finishes the job.** On an unconfigured repo it re-prints the run-INIT epilogue
  as the LAST thing on stdout (the closing "updated X → Y" lines used to bury it), and its
  dirty-tree refusal now prescribes the sanctioned path — re-run the cached installer; there is no
  board to protect — instead of leaving agents to improvise. `kit/ops/polaris`.
- **The skill's Update section gets the same terminal gate as installs**: after any update, or a
  refused one, `ops/CONVENTIONS.md` missing → § After the install, now, this session. The
  "already installed" routing row gains the same check. `kit/.claude/skills/polaris-install/SKILL.md`,
  one-line promise in `kit/ops/PROMPTS.md`.

## 5.9.2 — 2026-07-16

**The epilogue learns the house rules.** 5.9.1's run-INIT epilogue quoted the retired kickoff
phrase — once as a "don't say this" and once as a human fallback — and CI's homework tripwire
(which greps install output for that literal phrase, deliberately unable to tell mention from use)
correctly went red. The epilogue now describes the job without quoting the phrase; the tripwire
stays maximally strict; the quiet-line drill counts only the lines above the epilogue and asserts
the epilogue is present. `kit/ops/install.sh`, `.github/workflows/ci.yml` (owner-approved rule
lift, restored same commit).

## 5.9.1 — 2026-07-16

**First-contact installs finish the job.** On a machine that had never seen POLARIS, "install
POLARIS" installed correctly and then stopped — the session told the human to *"say 'You are
INIT'"* instead of running the setup interview itself (observed on a real first install). The
chain-into-INIT instruction lived only in the `polaris-install` skill, which by definition isn't
loaded during a machine's first-ever install.

- **The installer now routes the agent itself.** On a `fresh` install (INIT never ran —
  `ops/CONVENTIONS.md` absent), the installer prints a "▶ NEXT" epilogue addressed to the AI agent
  running it: read `ops/roles/INIT.md` and execute it in THIS chat; never hand the human "say 'You
  are INIT'" homework. A `live-board` install stays silent — INIT never re-runs. Installer stdout is
  the one channel that reaches every installing agent, skill or no skill. `kit/ops/install.sh`,
  comment truth in `kit/ops/bootstrap.py`.
- **Both READMEs carry the same routing** for agents that explore before installing (that is
  exactly what the failing session did). Root `README.md`, `kit/README.md`.
- **The install drill proves it stays.** `selftest-install.sh` now asserts the fresh output carries
  the epilogue and the live-board output does not. `kit/ops/selftest-install.sh`,
  `kit/.claude/skills/polaris-install/SKILL.md`.

## 5.9.0 — 2026-07-16

**One chat, the whole loop.** Until now every phase needed a fresh chat: plan, then open a window per
builder, then another for integration. The new **CONDUCTOR** role runs the entire loop in the one
conversation you already have — it interviews you until it truly understands, proves it with a brief,
plans, builds in parallel, integrates, and reports — each phase a fresh subagent, so context never
degrades and token discipline holds.

- **The Conductor.** In a subagent-capable CLI (Claude Code), a work request or `start` now runs
  interview → brief → plan gate → parallel builders → integration → report, hands-free after the one
  plan approval. The conductor acts as NO role itself — every role runs in its own subagent with its
  classic minimal context, so invariant 5 (one role per session) holds by construction. Live
  plain-language one-liners as each lane lands; snags surface immediately (decisions go to you, red
  work gets one fresh-builder retry, then parks in `blocked/`); `risk: high` still never merges
  without your literal approval. Lanes capped by `autolaunch_max`. New `builders:` convention key
  (`subagents` default · `panes` keeps the terminal-pane flow); CLIs without subagents fall back to
  the classic dispatch automatically. `kit/ops/roles/CONDUCTOR.md` + dispatch in `kit/CLAUDE.md`,
  `kit/.claude/skills/polaris/SKILL.md`, subagent notes in `BUILDER.md`/`INTEGRATOR.md`/`PLANNER.md`.
- **Planning that proves it understood.** The Planner's interview is no longer capped at 2 rounds: it
  lists every decision that would change the carving and asks until one more answer wouldn't change
  it — zero questions for a concrete request, several rounds for "improve the UI/UX" — always as
  concrete pick-one options in your chosen voice. Then a **brief gate**: "here's what I WILL change,
  what I WON'T touch, and what DONE looks like" — confirmed by you before a single task exists. A
  wrong brief costs one message; a wrong sprint costs every builder. `kit/ops/roles/PLANNER.md`.
- **Windows panes actually open.** 5.8.0's `fleet --launch` resolved `claude` to the npm bash shim,
  which Windows Terminal's process launcher cannot start — every pane died with `0x80070002 "file
  not found"`. The launcher now resolves a real `claude.exe`/`claude.cmd` to its full (8.3, space-safe)
  Windows path, falls back to a `bash -lc` wrapper for bash-only shims, and `--dry-run` prints the
  exact resolved command. `kit/ops/polaris`.

## 5.8.0 — 2026-07-15

**The gates hold, the loop closes.** This sprint makes POLARIS's core promise — many builders, zero
collisions, machine-enforced — true where it used to lean on a careful Planner or plain luck; clears
the snags that made a fresh sprint fail before a line of code; and gives the human real visibility
into a running board.

- **Harder gates.** `verify`/`audit` now diff with `--no-renames`, so a `git mv` can no longer smuggle
  a non-owned file's deletion past the ownership check. `drift` catches nested-glob overlaps it used to
  call "undecidable", and the Planner re-runs `drift` on the plan it just wrote before fanning out — an
  overlap now costs nothing instead of surfacing as an Integrator merge conflict two builds later.
  `kit/ops/roles/PLANNER.md`, `kit/ops/polaris`.
- **`claim` fans out for real.** With no ID, `claim` now skips a locked task and takes the next, so a
  fleet of Builder panes lands on distinct work instead of all grabbing the top one and N-1 dying; the
  worktree-add step retries under concurrency. Also fixes a hard `claim` parse error on macOS's stock
  `/bin/bash` 3.2. `kit/ops/polaris`.
- **A fresh sprint reaches green.** New `bootstrap:` convention installs deps in each Builder's worktree
  on claim; a blank `map_delta` warns at handoff so `ops/MAP.md` stops silently rotting; and `generated:`
  keeps git-tracked build output from failing a handoff. `kit/ops/roles/INIT.md`, `kit/ops/polaris`.
- **See what the board is doing.** `polaris why <ID>` shows why a task bounced or blocked; `polaris
  resume` takes over a crashed Builder's task; blocked tasks surface in `status` with their reason;
  `drift` flags dependency cycles and dangling deps; `metrics` splits build time from integration wait
  and names the oldest task awaiting integration; and the Integrator rules out a pre-existing flake
  before kicking good work back. `kit/ops/polaris`, `kit/ops/roles/INTEGRATOR.md`.
- **Windows launch actually fires.** `fleet --launch` resolves the `claude` `.cmd`/`.exe` shim that Git
  Bash's `command -v` misses, and says so plainly when it truly cannot open panes. The write-guard no
  longer false-blocks a legitimate edit when the path's case differs from git's.
  `kit/ops/polaris`, `kit/ops/hooks/ownership-guard.sh`.
- **Orientation back in the box.** The zip ships a `README.md` again; `pack.py --dogfood` refuses on a
  version mismatch instead of installing the old artifact and calling it new; the two install paths copy
  identically. `kit/README.md`, `kit/ops/pack.py`, `kit/ops/install.sh`.
- **Self-hosting honesty.** `doctor` reports when `kit/ops/VERSION` is ahead of the installed `ops/` —
  a release built but never dogfooded — and `update` refuses to run in the repo that builds POLARIS,
  where it would install `ops/` over itself. `kit/ops/polaris`.
- **An install drill a Builder can run.** `kit/ops/selftest-install.sh` exercises the fresh /
  live-board / old-client / uninstall paths end to end — the one path CI covered but a Builder could
  not is now testable by hand.

## 5.7.0 — 2026-07-15

**POLARIS takes the wheel.** Describe what you want in plain English and POLARIS routes it to the
Planner itself, asks a few simple questions to get it right, then opens a Builder per task in
side-by-side terminal panes — no "which role?" detour, no pasted kickoffs.

- **Auto-route.** A work request ("improve the settings page") with no role and no `start` word now
  becomes a PLANNER run. A guard keeps questions ("what does auth do?") and operational commands
  ("start the dev server") as ordinary chat — the discriminant is intent to *change* the repo vs. to
  *understand or operate* it. `kit/.claude/skills/polaris/SKILL.md` + `kit/CLAUDE.md`.
- **Clarify before carving.** The Planner asks bounded, voice-appropriate questions up front
  (≤2 rounds of ≤4) so the sprint's accuracy is bought once; a Builder may ask a single question when
  a spec detail is genuinely ambiguous, while structural blocks still hard-stop to the failure path.
- **Auto-launch.** New `autolaunch:` convention key (`wt` | `ask` | `off`, default `ask`). After
  planning, the Planner fans out builders per that setting: on Windows, side-by-side Windows Terminal
  panes each running `claude start`, capped at `autolaunch_max` (default 3). `polaris fleet <N>` gains
  `--launch` and `--dry-run`; the tmux path is unchanged and it falls back to printing the kickoff
  where neither tmux nor Windows Terminal is present.

## 5.6.0 — 2026-07-14

**POLARIS now builds POLARIS.** The kit runs its own board — parallel Builders, the write-guard, the
lot — which it could not do before without shipping its own board to every user.

The blocker was that the kit source and a POLARIS installation both wanted the same directory,
`ops/`. Installing here would have made our `CONVENTIONS.md`, `MAP.md`, `SPRINT.md`, `RULES.tsv` and
`board/` git-tracked *inside the product*. `pack.py` packs whatever `git ls-files` returns, so all of
it would have shipped — and a repo that has a `CONVENTIONS.md` **is** a live board by the installer's
own test, so every fresh install would have arrived pre-initialized and locked INIT out of the repo it
had just been installed into. Uninstalling would have deleted the product.

- **The product moved to `kit/`.** `kit/CLAUDE.md` + `kit/ops/` + `kit/.claude/` are everything that
  ships. The repo root is now an ordinary POLARIS installation like any other. `pack.py` runs
  `git ls-files` *inside* `kit/`, so the board is excluded structurally — not by a blacklist somebody
  has to remember to extend. The zip's internal layout is unchanged; `.github/` and `archive/` stop
  shipping as a bonus.
- **`pack.py --dogfood`** — downloads the zip **from the published release**, installs it here, and
  runs the board's selftest. It is the release's acceptance test: the only one that walks the path a
  stranger walks. A release that cannot run our own board is not a release, and CI's daily job now
  goes red if this repo lags the newest published version — *"we shipped something we never ran."*
- **`install.sh` no longer copies `ops/*.md` by glob.** Named list. A glob run from a self-hosting
  checkout — which is exactly what `polaris update` does, since it installs from the branch tarball's
  root — would have raked our `CONVENTIONS.md`/`MAP.md`/`SPRINT.md` into a stranger's repo.
- **`emit_block` unwraps a managed source.** Our root `CLAUDE.md` is now itself a managed block, and
  it is the file `update` reads. Cat it raw and every update nested one more marker pair inside the
  last, until `uninstall` — which stops at the first marker it meets — could no longer delimit the
  block it exists to remove. It now emits what lies *between* the markers, which also makes the whole
  operation idempotent, as it always claimed to be.
- **`uninstall` takes the installation and leaves the product.** In this repo `rm -rf ops/` is one
  keystroke from deleting POLARIS itself. CI clones the repo, uninstalls, and asserts `kit/` still
  builds a working kit.
- **Already-installed kits keep working.** They poll `main/ops/VERSION` and install from the tarball's
  `<root>/ops/install.sh` — both of which still resolve, because the installation committed at the
  root *is* that layout. They now serve the last **published** release rather than an unreleased tip,
  which makes the whole "bumped but never tagged" class of skew structurally impossible.

## 5.5.1 — 2026-07-14

**`update`'s success message could lie about what it had just cached.** Caught within minutes of
shipping 5.5.0, by running the thing rather than trusting it.

`refresh_machine_kit` announced *"every new install on this box now gets X"* — where X was **the
repo's** new version, not the version of the zip it had actually downloaded. `releases/latest` takes
about a minute to start serving a freshly tagged release, so an `update` run right after a release
caches the **previous** kit. A real run proved it: the repo went to 5.5.0, the message said
*"now gets 5.5.0"*, and the bytes on disk were 5.4.0. That is precisely the silent version skew this
whole feature exists to eliminate, reintroduced by the feature itself.

- **It now reads the version back out of the bytes it downloaded** and reports *that*. If the
  release hasn't propagated yet it says so plainly, names the version you actually got, and tells
  you to re-run — instead of quietly leaving the next repo on the old kit.
- **A download is validated before it becomes the cache.** `curl -f` rejects 4xx/5xx, but a
  truncated fetch is still a file, and a corrupt cached kit is worse than a stale one: every future
  install on the machine copies from it. Anything that isn't a real POLARIS kit is discarded and
  the existing cache is left exactly as it was.
- CI now asserts the report matches the bytes: whatever version `update` claims to have cached must
  be the version actually inside the cached zip.

## 5.5.0 — 2026-07-14

**"Can I just tell any chat to upgrade POLARIS?" Nearly — and the gap was the one that nearly
downgraded a live board this week.**

- **`update` now updates the MACHINE, not just the repo.** It re-caches the new kit into
  `~/.claude/skills/polaris-install/` (and refreshes the skill text, which rides along in the
  tarball it already downloaded — no second request). Before this, you could update ten repos and
  the machine would still hand the *old* kit to the eleventh, because the cache is what every
  future `"install POLARIS"` copies from. That is not hypothetical: a repo ended up with a 5.1.0
  zip in its root while the cache held 5.3.0, and following the install skill literally would have
  installed the older one over the newer. One `update`, in any repo, now makes the whole box
  current. `--repo-only` opts out. The zip is fetched from the new `zip:` key in `ops/VERSION` —
  the same pinned release URL the installer's own permission rule already names. Fails open: a
  cache problem never fails a repo update that already succeeded.
- **Fixed: `update` could execute garbage after overwriting itself.** `install.sh` replaces
  `ops/polaris` — the very file bash is still reading. Bash reads scripts lazily, in chunks, *by
  byte offset*, so a script replaced mid-run resumes at the old offset inside the new bytes:
  `syntax error near unexpected token`, or worse, half a command. This was latent from the day
  `update` was written and only ever survived because the old and new files happened to line up.
  It stopped lining up. `update` now re-execs from a temp copy before touching anything — the same
  guard `uninstall` has always had, for exactly the same reason.
- **`upgrade` is not `update`, and the kit now says so.** They are one letter apart and do
  unrelated jobs: `update` fetches a newer kit; `upgrade` migrates an old v3/v4 *board* to v5 and
  downloads nothing. Someone who says "upgrade POLARIS" almost always means `update` — and would
  get a wall of green ticks and stay on the old kit. `upgrade` now says so when run directly, and
  the CLI help, `CLAUDE.md` and the install skill spell out the difference.
- **Fixed: the install skill's trigger contradicted itself.** It said *"TRIGGER when the user asks
  to update or uninstall POLARIS"* and, in the same sentence, *"DO NOT TRIGGER inside a repo that
  already has a working `ops/polaris`"* — but update and uninstall **only ever happen** in such a
  repo. The file documenting update was instructed never to fire when update was possible. It now
  triggers on install/update/upgrade/uninstall/version anywhere, and stands down only for ordinary
  board work, which the project's own `polaris` skill governs.

Note: an existing kit updates itself using its OWN `update` code, so a repo on 5.4.0 or older will
not refresh the machine cache on the way to 5.5.0 — that lands from 5.5.0 onward. Run
`python polaris-v5.zip --claude-skill` once if you want the cache current immediately.

## 5.4.0 — 2026-07-14

**Installing POLARIS took four steps across three chats, and buried you in output doing it.** Run
the installer, read a wall of ✅ lines, open a *new* chat, say "You are INIT", answer ten questions
written in kit jargon, open *another* chat, say "You are the PLANNER", open *another* chat, say
"You are a BUILDER. Claim the top ready task and complete it end to end." A protocol for going fast
that took a quarter of an hour to switch on.

The centrepiece of this release is a deletion. **The "now start a new session" rule was never a
technical requirement** — it was repeated in seven files and it was wrong in all of them. The
PreToolUse write-guard only enforces ownership on `feat/*` branches, so it is a no-op for INIT and
PLANNER, which run on the base branch. `settings.json` — hooks and permissions — hot-reloads
mid-session. And `CLAUDE.md` never needed re-reading: it is a routing table, and an agent that
already knows its role can just read `ops/roles/INIT.md`. So the whole thing runs in one chat.

- **Say "install POLARIS" and you end up on a ready board.** The install continues straight into
  INIT, which interviews you and then chains into the PLANNER, which fills the board — one session,
  no handoffs. Chaining INIT → PLANNER is now the single sanctioned exception to "never act as two
  roles in one session": it happens once per repo, before any Builder exists, on the base branch,
  and writes zero feature code. Every other session stays strictly single-role.
- **Three questions, not ten.** INIT's survey already reads every package manifest, so it now
  *derives* what it used to interrogate you for: test/lint/typecheck/build from `package.json`
  scripts, Makefile targets, `pyproject.toml`, `Cargo.toml`, `go.mod`; base branch and remote from
  git. It asks only what a repo genuinely cannot answer — how you want to be spoken to, what you
  want to build first, and one batched confirmation (the commands it found · one machine or several
  · re-test every merge or once at the end · what's radioactive, pre-ticked from the survey).
  Suite duration, DoD extras, sprint capacity and past scars are gone from the interview: they are
  derivable, defaultable, or EVOLVE's job once there is real data. Someone who has just typed
  "install polaris" does not yet know their sprint capacity in points.
- **`start`.** Nobody should have to type "You are a BUILDER. Claim the top ready task and complete
  it end to end" to do the obvious thing. `start` (or `start building`, `go`, `let's build`,
  `polaris start`) means *take the next piece of work*: it becomes a BUILDER when tasks are queued
  and a PLANNER when the board is empty, so it always does the right thing instead of erroring. It
  fires only on a bare start phrase — "start the dev server" is an ordinary request, not a kickoff.
- **The installer stopped shouting.** Quiet is now the default: one line, and its last token is a
  routing contract (`POLARIS 5.4.0 installed · fresh` | `· live-board`). The full detail still
  exists, in `.polaris/install.log`, and `--verbose` puts it back on stdout. Failures always print
  in full. This mattered more than it looks: an agent relays whatever the installer prints, so a
  chatty installer *is* a chatty agent — and the role files now carry hard caps on what gets said
  (INIT: one report, ≤8 lines, at the very end; PLANNER: ≤6 under `voice: standard`; the install
  skill: an explicit list of things not to narrate).
- **A normal install now arms the machine** — it caches the kit into
  `~/.claude/skills/polaris-install/` and appends six pinned Bash rules to `permissions.allow`, so
  every install after the first is offline and prompt-free. This was `--claude-skill`, an opt-in
  flag, on the reasoning that writing outside the project must never be implicit. That reasoning
  was wrong in practice: a per-machine setup step nobody knows about is a step nobody runs, and its
  absence surfaced as a *denied install in a different repo weeks later*. You still explicitly
  approve the `python polaris-v5.zip` run that writes them, the curl URL is still pinned in full
  rather than wildcarded, and `--no-machine-setup` opts out. Net effect: on a machine that has
  never heard of POLARIS, name the source once — `install POLARIS from
  github.com/oscarsolis3301/POLARIS` — and never again, in any repo.
- **Fixed: the cached kit was re-copied on every install.** The `samefile` guard added in 5.3.0
  stops the archive truncating itself when run *from* the cache, but it never checked whether the
  cache was already identical — so arming reported "changed" forever. It now compares content.

## 5.3.0 — 2026-07-13

**"Install POLARIS" was getting denied, and it looked like a broken installer.** It was a blocked
one. The skill told the agent to `curl` the kit from a GitHub release and execute it — and Claude
Code's permission classifier refuses, by design, to fetch code from a source the user never named
themselves. Nothing was wrong with the zip, the URL, or `install.sh`. The install simply died on
that rung, in every fresh repo, every time.

The fix is to stop needing the download at all.

- **`--claude-skill` now caches the kit.** It writes `polaris-v5.zip` next to the skill in
  `~/.claude/skills/polaris-install/`. Installing into a repo becomes `cp` + `python
  polaris-v5.zip` — a local file, no network, nothing for the classifier to object to. (Re-running
  `--claude-skill` *from* the cached copy no longer truncates it — there's a `samefile` guard, and
  CI proves it.)
- **`--claude-skill` now pre-authorizes the commands.** Six Bash rules are appended to
  `permissions.allow` in `~/.claude/settings.json` — the `python polaris-v5.zip` run, the pinned
  release URL (in full; never a wildcard), and `ops/polaris`, whose `update` curls a tarball
  internally. A rule in your own settings *is* you naming the source, which is exactly what the
  classifier asks for. Existing settings are preserved — append-if-absent, written through a temp
  file so an interrupted run can't truncate it, and a `settings.json` that won't parse is left
  alone with the rules printed to paste. Opt out with `--no-permissions`.
- **The skill can no longer dead-end.** Its install section is an explicit ladder: zip in the repo
  root → cached kit → *ask the user to name the source, then* download. If a denial happens anyway
  it reports it and prescribes `--claude-skill` instead of hand-rolling an install around the
  guard.
- **Fixed: `releases/latest` served 5.1.0 while `main` advertised 5.2.0.** 5.2.0 was never tagged,
  so every installed kit nagged about an update the release URL couldn't actually deliver, and
  every fresh download got a version-old kit. This release carries the 5.2.0 work below it.

Net effect: `python polaris-v5.zip --claude-skill`, once per machine, and `"install POLARIS"` works
in any repo — offline, no download, no prompts.

## 5.2.0 — 2026-07-13

Two things a real 843-file brownfield install taught us: agents only had one register, and a fresh
install lied to the kit about its own state.

- **`voice:` — pick how agents talk to you.** A new `ops/CONVENTIONS.md` key: `standard` (plain,
  friendly English — the default) or `technical` (dense, terse, what every POLARIS agent sounded like
  until now). INIT asks it **first, alone, before the interview**, then runs the interview itself in
  that voice — so nobody is asked to choose between `paranoid` and `batch` before they've read a word
  of the docs; they're asked whether to re-run the tests after every merge or once at the end, and
  INIT maps the answer. Voice governs **only what an agent says to you** — reports, questions, `✅`
  and `⛔` lines. What gets written to disk (task frontmatter, contracts, MAP, SPRINT, RULES, commit
  messages, code) stays exactly as machine-terse as before, because agents read those. And voice
  changes wording, never content or behavior: a red suite is still reported red, and no gate softens.
  Existing boards need no migration — `update` never rewrites `CONVENTIONS.md`, so they get the
  `standard` default, and `polaris doctor` now prints the effective voice so the knob is findable.
- **Fixed: a fresh install was indistinguishable from a live board, so INIT refused to run.** The kit
  tested "has INIT run?" by asking whether `ops/board/` existed — but `install.sh` *created*
  `ops/board/`, shipping the six empty columns and their `.gitkeep`s. So on every fresh install the
  test was false: `CLAUDE.md`'s role dispatch never offered INIT, `INIT.md`'s precondition told the
  agent to refuse ("never re-initialize over a live board"), and a second `install.sh` run announced
  "live board detected" and sent you to `polaris upgrade`. Agents got through it only by overruling
  their own role file. **`ops/CONVENTIONS.md` is now the single "has INIT run?" test everywhere** —
  it is written by INIT and by nothing else, and it is the test `doctor` already used. The installer
  no longer ships `ops/board/` at all: `polaris init-board` creates it during INIT, so the old test
  is *true* again as well as unused. CI now asserts both (no board before INIT · the installer still
  routes a re-run to INIT), so the predicate cannot rot back.
- **INIT flags git-tracked build output** (`.next/`, `dist/`, `build/`, `*.tsbuildinfo`) during the
  survey. A Builder that runs the build in such a repo dirties hundreds of files it does not own and
  `polaris verify` rejects its handoff — day one, every time. INIT reports it and proposes the
  `git rm -r --cached` + `.gitignore` fix; the human runs it, because deleting files is stop-and-ask.

## 5.1.0 — 2026-07-13

Portable kit. POLARIS now moves between projects as a single zip with no `.git` attached.

- **`CLAUDE.md` is now a managed block** (`<!-- POLARIS:BEGIN -->` … `<!-- POLARIS:END -->`), and
  `update` replaces exactly that block. **This fixes a real bug:** installs used to bail with
  *"already carries POLARIS — left as is"*, so the protocol document froze at install time — every
  kit file was refreshable *except* the protocol itself, and no CLAUDE.md change could ever reach an
  installed repo. Put your own rules below the END marker; they survive every update. A legacy
  unmarked block is left alone rather than guessed at.
- **`polaris uninstall --yes`** — removes `ops/`, the managed block, the guard hook and the POLARIS
  gitignore lines, while keeping your own `CLAUDE.md` content and your other hooks. Refuses while
  work sits in `active/` or `review/`. Re-execs from a temp copy first, because it is about to
  delete the script bash is currently reading — and on Windows you cannot unlink an open file.
- **`--claude-skill`** — `python polaris-v5.zip --claude-skill` installs a user-level Claude Code
  skill, after which "install POLARIS" works in any repo and Claude fetches the release itself.
  The *project* skill can't do this: it only exists after POLARIS is installed.
- **CI on Linux, macOS and Windows** — the kit had never run outside one Windows box. The macOS job
  pins `/bin/bash` (3.2) and asserts the version, because GitHub's image puts a newer Homebrew bash
  first on `PATH` and a bare `bash` would silently test bash 5 and prove nothing. Exec bits are
  asserted against the mode *stored in the archive*, not the extracted file — Git Bash fakes
  `test -x` on Windows, so an extraction check would pass vacuously and let a dead kit ship.
- **Drag-and-run** — `polaris-v5.zip` is a Python zipapp (`__main__.py` at the archive root),
  so installing is one command with no unzip step: drop the zip in a project and run
  `python polaris-v5.zip`. It self-extracts to a temp dir, restores the exec bits the archive
  carries, and hands off to `ops/install.sh`. The target is resolved from your working
  directory, and it `git init`s only a directory you explicitly named.
  On Windows it locates Git Bash from git's own install root and probes it before use —
  `shutil.which("bash")` from native Python finds `System32\bash.exe`, which is WSL's launcher
  and dies instantly with no distro installed. That bug broke drag-and-run on every Windows box.
- **`ops/pack.py`** — builds `polaris-v5.zip` from `git ls-files`. Written in Python because
  Git Bash ships no `zip` and PowerShell's `Compress-Archive` cannot store unix permissions:
  three kit files are mode `100755` (`ops/polaris`, `ops/install.sh`,
  `ops/hooks/ownership-guard.sh`) and an archive that drops the exec bit delivers a dead kit.
  Bytes are normalised to LF, so an `autocrlf=true` checkout can't poison the archive.
  Reproducible — the same commit packs to the same bytes.
- **`ops/install.sh`** — zero-arg mode installs into the git repo the kit was unzipped inside.
  Naming a target explicitly `git init`s it if needed (greenfield); zero-arg mode never will,
  so unzipping on your Desktop can't turn the Desktop into a repo. Adds `polaris-v5/` to the
  target's `.gitignore`, so a leftover kit folder can't be committed.
- **`ops/VERSION` + `polaris version`** — every installed kit knows which POLARIS it runs
  (version, commit, build date) and what the latest is.
- **`polaris update`** — fetches the latest kit from the public channel and refreshes kit code
  only; board, RULES, CONVENTIONS, MAP and SPRINT are untouched. Manual and explicit: POLARIS
  never updates itself under a running sprint.
- **Update notices** — the network check is throttled to once a day; the notice prints on every
  command until you act on it. Fails open: offline, no curl, or a bad response → silent.
  Never runs inside the write-guard, which fires on every edit.
- **`polaris doctor`** — warns when `polaris-v5.zip` lags `HEAD`. This is the exact rot that
  left the previous zip shipping pre-CRLF-fix code.

## 5.0.0

POLARIS v5 protocol: `RULES.tsv` policy engine (danger zones + content guards), `drift`
board-hygiene audit, per-point cycle calibration in `metrics`, dashboard points/drift rails.
