# Fast runs: what made measured runs fast or slow

T-430 · 2026-12-12 · kit 7.3.1 released. Updated by T-433 · 2026-12-12 with the ARC access fix
(2026-12-12) and the two close-out leftovers of sprint 32. Sources: the lead's notes from five runs
(ARC wizard measurement, ARC sign-in, ARC mass-resolve, the ARC access fix, and the two kit plans
built in this repo on 2026-12-07), the access-fix chat's own list sent after its run, and
`docs/sprints/sprint-31.md` and `docs/sprints/sprint-32.md`. Numbers and short paraphrases only,
never transcript text. Product runs carry generic labels: this repository is public.

## 1. How to use this file

- Leading a run: read part 2 for your moment, send a part 6 text, skip the rest.
- Planning the next kit update: start with "Start here" below, then parts 5 and 7; parts 3 and 4
  are the evidence.
- Every rule and every part 5 row carries exactly one status tag. Tags were checked against the
  kit source at tag `v7.3.1` and at `main` (the 7.4.0 rows at the 7.4.0 release card), not from memory.

| Tag | Means |
|---|---|
| `in kit 7.3.1` | released: an install on 7.3.1 already does or says this |
| `in 7.4.0` | ships in 7.4.0: sprint 31's T-418 to T-425, sprint 32's T-426 to T-429, T-431 and T-432, and the sprint 33 cards of that release |
| `not in kit` | only in the lead's notes; nothing in the kit does or says it yet |

## Start here: the changes that would save the most time

Ranked by the time the sources tie to each change. "Measured" means a clock, a board log or
`speed`. Every estimate names whose it is: "the access-fix chat's estimate" is from its own list
after the run; "the lead's tally" is the lead's count from the chat's reports. Where two changes
show the same size of figure, a measurement ranks above an estimate.

| # | The change | Evidence | Kit file or command | Status |
|---|---|---|---|---|
| 1 | Release the fixes already built: lane refill, `fleet --cap`, the flatline alarm, `speed --session`, one check per checkout, `bg reap`, `unblock` | Wizard run (measured): 8.2 h with 32% of the clock at 0 or 1 helper and one 44-minute stretch with no helper and no job; a stray check starved every later check for 3.5 h on 2026-12-07 | a kit release, then `update` in each led repo | `in 7.4.0` |
| 2 | Plan by the longest chain: a card map with every dependency marked same-files or contract-only, and data-shape dependencies on the contract | ARC sign-in (measured): 3 h 01 min from plan approval to pushed branch, against the plan's own 5.3 h projection; on mass-resolve a wiring card stopped waiting for a high-risk card | `kit/ops/roles/PLANNER.md`, `kit/ops/lib/drift.sh` | `not in kit` |
| 3 | Security review started at handoff on the card's branch, with an exact gate, a time-box on later rounds, and a security read of the contract before code | ARC access fix: review rounds about 1 h 45 min of the clock (the chat's board log); about 60 min saved (the access-fix chat's estimate); one hardening item took three review rounds and about two hours (lead's notes) | `handoff` and `land` (`kit/ops/lib/builder.sh`, `kit/ops/lib/integrate.sh`), `kit/ops/templates/TASK.md` | `not in kit` |
| 4 | One full suite per delivery: an early full run on the widest card, the final run's tree hash compared at the seal, and the seal check in a clean worktree | ARC access fix: checks about 1 h, mostly waited on (one full suite of 24 min by `speed` plus clean-clone runs); a clean seal check about 20 min saved (the access-fix chat's estimate); a full suite here takes about an hour | `seal` (`kit/ops/lib/integrate.sh`), `kit/ops/roles/CONDUCTOR.md` | `not in kit` |
| 5 | Ship the smallest cut first, asked for in the owner's own words | Mass-resolve (measured): the cut's PR link 23 min after launch, against 2 to 2.5 h for the whole plan | `kit/ops/roles/CONDUCTOR.md`, `kit/ops/roles/PLANNER.md` | `not in kit` |
| 6 | One ship branch and one living PR description per plan, and a per-plan close-out (`finish --plan <slug>`) | ARC access fix: about 40 min for one branch per plan and about 20 min for a per-plan close-out (both the access-fix chat's estimates); the close-out would have pushed onto another plan's open branch | `seal`, `sync` (`kit/ops/lib/integrate.sh`), `finish` (`kit/ops/lib/qa.sh`), the publish setting in `kit/ops/KEYS.tsv` | `not in kit` |
| 7 | The board dead ends of 2026-12-12: `land` compares what landed with the card's current tip; a fast path for a fix card cut from the wave tip; the picture check diffs against the card's base | ARC access fix: about 20 min for the fast path and about 20 min for the picture check (both the access-fix chat's estimates); the `land` skip not measured | `land` (`kit/ops/lib/integrate.sh`), the picture check (`kit/ops/lib/visual.sh`) | `not in kit` |
| 8 | Before a card lands, grep for any old printed wording it changed, and decide pre-approval for any new command | This repo, sprint 32 (T-431, T-432): two close-outs of about 17 min each; on ARC sign-in a pinned old word cost the early wave-1 PR | `kit/ops/roles/BUILDER.md`, `handoff` (`kit/ops/lib/builder.sh`), `kit/ops/bootstrap.py` | `not in kit` |
| 9 | Owner decisions as a board state: `ask <ID> "question" --options`, pulse quiet while one is open, the lead relays the answer in one command; one batch with a recommendation each | ARC access fix: waiting on the owner about 2 h 45 min, mostly the merge wait (the chat's board log); about 30 min saved (the access-fix chat's estimate) | `pulse` (`kit/ops/lib/pulse.sh`), `ask`: to be located | `not in kit` |
| 10 | `sync` runs `done` for every landed card and cleans its worktree; `done` can run twice safely | ARC access fix: nine `done` runs in a row took 21 min (the chat's board log); about 15 min saved (the access-fix chat's estimate) | `sync`, `done` (`kit/ops/lib/integrate.sh`) | `not in kit` |
| 11 | Small board fixes: `new` assigns ids to drafts with none; `log --plan <slug> -m` records a plan fact that is not a card | ARC access fix: about 10 min each (the access-fix chat's estimates) | `new` (`kit/ops/lib/author.sh`), `log`: to be located | `not in kit` |
| 12 | A lead role with the part 6 texts built in | Not measured. ARC access fix: crossed messages, a scope change within about 20 min that spawned and killed two builders, a step list written from memory; the access-fix chat's feedback on the lead | a new file in `kit/ops/roles/` | `not in kit` |

## 2. The rules

### Before the run

| Rule | Status |
|---|---|
| Settle merge autonomy and the lane cap in the plan the owner approves; another chat will not change its settings on a relayed word. | `not in kit` |
| Put every approval and question to the owner in one batch at the start, each with a recommended answer. | `in kit 7.3.1` |
| Ask for the smallest shippable cut in the owner's own words, and ship that cut first. | `not in kit` |
| Measure before you guess a cause; prove it with a log line, a config line or a reproduction. | `not in kit` |
| Check the led repo's kit version before relying on a kit fix. | `not in kit` |
| Ask whether a feature is staying before you plan to harden it, and offer switching it off beside hardening. | `not in kit` |

### Planning

| Rule | Status |
|---|---|
| Draw the card map first: every dependency marked same-files or contract-only, and the longest chain named. | `not in kit` |
| Keep a dependency only where a later card edits or imports a file the earlier card creates. | `not in kit` |
| Put a dependency that is only a data shape on the contract, not in `depends_on`. | `not in kit` |
| Cut a feature into one small card that owns every shared file, plus one card per part. | `in 7.4.0` |
| Use a chain card only when its steps edit the same files. | `in 7.4.0` |
| Give each card its own test file. | `not in kit` |
| Write every `verify:` line unquoted. | `not in kit` |
| Release the first wave's cards as soon as they are filed; plan the rest beside the builders. | `not in kit` |
| When a card changes or removes printed text, a setting key or a doc line, grep the repo for the old words and give those files to the card. | `not in kit` |
| When a card adds a command, decide in the card whether setup pre-approves it. | `not in kit` |
| Let independent ready cards build side by side; a card starts once what it needs has landed on the open wave. | `in kit 7.3.1` |
| Plan one ship branch and one PR description for all the cards of a plan. | `not in kit` |

### Security-sensitive cards

| Rule | Status |
|---|---|
| State in plain words which accounts and systems a sign-in or account card affects, and which it does not, with file names, in the plan, the approval ask and the PR. | `not in kit` |
| On a high-risk card, have a reviewer read the contract for security before any code is written. | `not in kit` |
| Put the security acceptance list in every sign-in or rate-limit card: an upper bound on every table, cache and input; check and count in one step; nothing an outsider sends trusted as proof; no mistyped setting able to take the service down; no new cap that makes a wider lockout cheaper; user text cleaned before it is logged. | `not in kit` |
| Ask of every security fix what still stops the attack once the fix is in. | `not in kit` |
| Before editing a failing test's fixture, ask which production setting that fixture stands for. | `not in kit` |
| Prove each fix with a negative control: remove the check and show the new tests go red. | `not in kit` |
| Start an independent security review at each high-risk card's handoff, on its own branch. | `not in kit` |
| Hold the review gate exactly: nothing critical, high or medium open; lows listed in the PR and filed; ask the owner before landing below it. | `not in kit` |
| Make later review rounds re-check the findings list and the change since, time-boxed: still medium or above, stop and bring the owner the options. | `not in kit` |
| File each weakness as a card; never describe it in PR text. | `not in kit` |

### Building

| Rule | Status |
|---|---|
| Launch every independent builder in one message. | `in kit 7.3.1` |
| Refill a freed lane in the same message that handles the builder's return. | `in 7.4.0` |
| Cap lanes at what `fleet --cap` prints; `autolaunch_max: max` lets the machine set the number. | `in 7.4.0` |
| Continue a builder that landed one chain card into the next chain card. | `not in kit` |
| Builders run `pack <ID>` first; every helper gets the model and effort `route` prints. | `in kit 7.3.1` |
| The lead opens no source; it reads board summaries and reports. | `in kit 7.3.1` |
| Run long mechanical commands detached (`bg run` or `watch`) and collect once; never poll turn after turn. | `in kit 7.3.1` |
| Collect a job that outlasts one tool call with repeated `bg wait <name> --max 120`. | `in kit 7.3.1` |
| Beat at least every 10 minutes of work and before any wait. | `in kit 7.3.1` |
| Tell the owner once when output flatlines for 10 minutes with cards active and nothing running. | `in 7.4.0` |
| Deliver the helper's report before it runs out of turns, naming any job still running. | `not in kit` |
| Build later cards in free lanes and hold them, rather than leaving lanes empty during review rounds. | `not in kit` |

### Checking

| Rule | Status |
|---|---|
| Per card, run only its `verify:` lines and the fast tier; the full suite runs once per wave. | `in kit 7.3.1` |
| Take the heavy slot only for heavy verify lines; light checks never queue behind another chat. | `in kit 7.3.1` |
| Never run two checks in one checkout; a second one refuses and names the first. | `in 7.4.0` |
| Never wrap a watched job in a shell `timeout`. | `not in kit` |
| Count a failure as new only if the base does not already have it. | `in kit 7.3.1` |
| Re-run an unfamiliar failure alone, at the head and at main, before calling it real. | `not in kit` |
| Run the one full suite alone, on a quiet machine, in a clean clone with its node modules linked. | `not in kit` |
| Give a gating full check the machine: at most 2 builders while it runs, slack cards wait. | `not in kit` |
| Run a full proof at the current head mid-run, not only at the end. | `not in kit` |
| Tell stuck from slow by the test runner's own tally (done, failed, newest result). | `not in kit` |
| Start an early full run on the widest card while its review rounds run. | `not in kit` |
| Record the tree hash the final suite ran on, and seal only when the sealed tree matches it. | `not in kit` |
| After a small late fix, re-run only the checks that cover what it touched, and paste them. | `not in kit` |
| Run the seal check in a clean worktree, so local build output cannot turn it red. | `not in kit` |

### Shipping

| Rule | Status |
|---|---|
| Let a builder land its own card at handoff; the last lane out starts the seal as its own job. | `in kit 7.3.1` |
| Record the owner's yes with `approve <ID> merge`; the card then lands by itself. | `in kit 7.3.1` |
| Let `finish` push the rest and name each card waiting on the owner once. | `in kit 7.3.1` |
| Put a parked card back in ready with `unblock <ID>`. | `in 7.4.0` |
| Close a job whose runner died with `bg reap <name>`. | `in 7.4.0` |
| Paste the last line of every check with the link; a check with no pasted line counts as not run. | `not in kit` |
| After `seal --no-check`, still run the targeted asset checks and paste them. | `not in kit` |
| Lift a hold at the seal only when shipping that wave early does not matter, or prove the wave first. | `not in kit` |
| To keep a PR minimal, do not launch the extra cards; after every approve, check held cards are still held. | `not in kit` |
| For a ship-now cut, check the touched screens right after a restart and put the wait in the server steps. | `not in kit` |
| Draft the PR text while builders build, so link and text arrive together, link first. | `not in kit` |
| Cut the fix card for an unsealed wave with no dependencies, from the wave tip, its first verify line checking that the owned files equal the reviewed commit. | `not in kit` |
| Before the seal, list what the wave holds beyond main (`git log main..integrate/<date>`). | `not in kit` |
| Add a "Changed since the plan was approved" list to the PR. | `not in kit` |
| Park an area on the owner's word and close the rest of the run. | `not in kit` |

### Deploying and proving

| Rule | Status |
|---|---|
| When changes ship together, have the building chat write one fresh list of server steps against the final code. | `not in kit` |
| Never merge two step lists yourself; send any list back to the chat to confirm against the code. | `not in kit` |
| Write every proof as an action the owner can literally do, or mark it "the chat runs this on your yes". | `not in kit` |
| State how long the service is down at each restart. | `not in kit` |
| Read production from outside, read-only, before and after each owner step. | `not in kit` |
| Put the protection back in place before removing a temporary safety setting. | `not in kit` |

### Leading another chat

| Rule | Status |
|---|---|
| Send one numbered message that ends with exactly what to reply with. | `not in kit` |
| Ask for a few words at each stage change and set a 20 to 25 minute fallback wake; no polling. | `not in kit` |
| Word a status ask so the chat keeps working: short lines, stop nothing. | `not in kit` |
| Send the status ask after 30 to 45 quiet minutes. | `not in kit` |
| Hand the owner the exact line to paste for any change to a plan, a guard or a check. | `not in kit` |
| Send the final hand-over format before the end, and require the full text in the lead's session too. | `not in kit` |
| Ask for `git ls-remote origin <branch>` as proof of a push you cannot see. | `not in kit` |
| Give every time estimate as a range and name what would move it. | `not in kit` |
| Treat "offline" in the session list as a dropped link: tell the owner once, re-check, wait. | `not in kit` |
| Ask a remote chat to measure itself instead of reading its files from another machine. | `not in kit` |
| Put owner decisions in the lead chat with a recommendation each, then forward his exact words with the list they cover. | `not in kit` |
| Be the route to the owner when a led chat's away setting refuses a question for him. | `not in kit` |
| Ask for a state read before preparing a contingency; messages cross. | `not in kit` |
| Settle close-or-continue with the owner before changing a led chat's scope. | `not in kit` |
| After the run, ask the led chat what the lead did that slowed it down. | `not in kit` |

## 3. Evidence

| Run | Date | Clock | What moved it |
|---|---|---|---|
| ARC wizard (kit 7.3.1, auto mode) | 2026-12-07 | 8.2 h | Productive, not stalled: 80.6% of the clock working, 265k output tokens/h, 1,215 lines/h. The loss was low parallelism: 2.15 helpers alive on average (peak 6), 32% of the clock at 0 or 1 helper, one 44-minute stretch with no helper and no job. 100% Opus, 43% of output as thinking, 5 questions to the owner. |
| Kit plans in this repo (sprint 31 T-418 to T-425, sprint 32 T-426 to T-429) | 2026-12-07 | about 23 min for four builders to build and land | Four cards with separate files launched in one message. A planner helper given the evidence for each gap filed 4 cards plus a contract in 9 min. Builders landed their own cards; the last lane out sealed. |
| ARC sign-in | 2026-12-07 | 3 h 01 min (plan approval 20:16 to pushed branch 23:17), against 5.3 h projected | 13 cards at first, 18 by the end, 7 in one chain. Hold lifted at the seal by pinning the branch at the seal commit; the gating full check got the machine; a builder that landed a chain card went on to the next. Lane cap stayed at 4 because more lanes would not shorten the chain. The wizard run the same day took 8.2 h. |
| ARC mass-resolve | 2026-12-08 | 2 h 42 min for three PRs, from the owner's first message at 15:13 | The owner's named outcome gave a two-card cut within three minutes (no schema change, normal risk); its PR link came 23 min after launch (15:22 to 15:45), against 2 to 2.5 h for the whole plan. A start-up gap fix PR about 16:55. The rest (five cards, one high-risk schema card, one full suite at the end, zero new failures) pushed about 17:55. |
| ARC access fix (2026-12-12): a sign-in and rate-limit fix under time pressure, with high-risk cards | 2026-12-12 | about 8 h 15 min (plan approval about 13:50 to production proven about 22:05) | By the chat's board log and `speed`: planning and carving about 45 min; building in three waves (14:00 to 14:45, 16:14 to 16:58, 17:59 to 19:01), about 2 h 30 min of wall time; review rounds about 1 h 45 min (the gaps between waves); checks about 1 h, mostly waited on, not overlapped; board mechanics and workarounds about 45 min; waiting on the owner about 2 h 45 min (last handoff 19:01 to merge about 21:45); deploy and proof about 25 min. Review found real problems three rounds running on both high-risk cards. |

Other measured figures:

| Figure | Value | Run |
|---|---|---|
| Full suite on the Windows POLARIS PC | about an hour | this repo |
| Full proof | 20 to 25 min | ARC sign-in |
| One chain card, start to landed | about 35 min | ARC sign-in |
| Build median / built-to-done median | 5 min / 15 min: the clock goes to review, checks and landing, not building | ARC sign-in |
| Best lane count by `speed` | 3 lanes (25.7 cards/h) | ARC sign-in |
| Helpers alive (the chat's own estimate; 7.3.1 prints no such figure) | about 3 on average, peak 5, about a fifth of the clock at 0 or 1 | ARC sign-in |
| Last card with review, final proof and push | 27 min, against the chat's estimate of 60 to 75 | ARC sign-in |
| Planning 13 cards, single lane | about 20 min before the first builder | ARC sign-in |
| ARC lane setting vs its own speed report | `autolaunch_max` 3; report says best at 4 | ARC |
| A status ask worded to keep working | answered within about two minutes | ARC sign-in |
| Owner pastes when a plan, guard or check changed | three, each under two minutes | mass-resolve |
| Security reviews | all 6 sign-in cards passed | ARC sign-in |
| Build median / built-to-done median by `speed` | 8 min / 204 min | ARC access fix |
| One full suite by `speed` | 24 min | ARC access fix |
| Board mechanics for about 27 cards (the chat's board log) | 86 notes, 37 handoffs, 16 kickbacks, 14 amends, 13 grants, 10 releases | ARC access fix |
| Nine `done` runs in a row | 21 min | ARC access fix |
| Wave 1 (two high-risk cards plus two fix cards), by the lead's notes | builders launched about 14:05, pushed branch about 16:25 | ARC access fix |
| Cards and PRs, by the lead's notes | about 19 cards in two PRs, the second pushed about 19:00 (the chat's board log counts about 27 cards) | ARC access fix |
| A status ask after 30 to 45 quiet minutes | always answered in three lines | ARC access fix |
| One hardening item, by the lead's notes | three review rounds and about two hours, then not needed | ARC access fix |
| Deploy, led by message | about 21:45 to 22:05; the service down 2 to 5 min at each of two restarts | ARC access fix |
| Owner's proof run by the chat on his relayed yes | reported five minutes after the yes | ARC access fix |
| Close-outs caused by 2026-12-07 leftovers | two, about 17 min each (T-431, T-432) | this repo |

Note: sprint 31's T-420 and T-421 quote an earlier reading of the wizard run, 2.07 helpers alive
and 36% of the clock at 0 or 1 helper. The figures above are the lead's later measurement.

Note: for the ARC access fix the lead's notes and the chat's board log disagree on the card count
(about 19 against about 27) and on the wave-1 start (about 14:05 against 14:00). Both are given; the
chat's log counts every card it filed, fix cards included.

## 4. What failed and what it cost

| What happened | Run | Cost |
|---|---|---|
| Lead polled a long job turn after turn | 2026-12-07 | about 80 round trips that day |
| The kit's job-watcher helper used for waiting | 2026-12-07 | 3 tries, 0 reports |
| Close-out started before the run was over; its check kept running unwatched | 2026-12-07 | every later check starved for 3.5 h (fixed by T-427) |
| A watched job wrapped in a shell `timeout` | 2026-12-07 | a dead job record blocked the close-out (fixed by T-428) |
| One heavy slot per machine | 2026-12-07 | a 3-minute check took 9; lanes beyond check throughput add little |
| T-428 changed a printed line the install self-test still expected | this repo | caught only by the close-out's CI proof on all three systems, after an hour of local checks; fixing it (T-431) cost a close-out of about 17 min |
| T-426 added the `unblock` command with no decision on whether setup pre-approves it | this repo | the setup check stayed red; deciding it (T-432) cost a close-out of about 17 min |
| Guessing the cause before measuring | wizard | both first guesses (approvals, old kit) were wrong |
| Planning as one long single-lane stretch | ARC sign-in | about 20 min with 1 helper before the first builder |
| A long serial chain | ARC sign-in plan | 20 points in one chain |
| Hold lifted at the seal, then the wave-1 proof failed on a test pinning an old word | ARC sign-in | early wave-1 PR dropped, everything shipped in the final PR (the lift did let 6 built cards land at once instead of waiting about 25 min) |
| Planner wrote `verify:` lines in quotes | ARC sign-in | two cards blocked |
| Chat kept the final title and description in its own session | ARC sign-in | one more round trip |
| `finish` could not run: the owner's local copy of the product was serving from that checkout | ARC sign-in | formal close-out left open; a clean-clone proof stood in |
| Re-recording the owner's approval with `approve --plan` released two held prep cards | mass-resolve | both landed in the urgent PR |
| `seal --no-check` also skipped the asset restamp | mass-resolve | stale cache-bust tokens shipped (users not affected: production restamps at start-up) |
| Cut shipped without checking right after a restart | mass-resolve | for minutes after a restart, no statuses, then fallback close codes; one extra fix PR |
| Three step cards mapped to one shared test file | mass-resolve | landed one at a time |
| Follow-up card widened onto a test folder still in review under `publish: pr` | mass-resolve | became a fourth PR |
| Remote Control dropped while the chat kept working | mass-resolve | about 15 min out of contact |
| Screenshot harness cannot drive a file picker | mass-resolve | file import covered only by unit tests |
| Clean clone without node modules; suite on a loaded machine | mass-resolve | false esbuild failures; four timing failures that all passed alone |
| `SURFACES.tsv` rows mapping node test folders with no command | ARC | 43 rows; the wave check runs pytest, exits 5, and the wave needs `seal --no-check` |
| `land` returned 0 on "already landed", skipping the card's final version by its name | ARC access fix | merge base checked by hand; the chat had planned to wait for the next day's wave branch; not measured |
| The lead's gate "no seal until reviews are clean" against a fix card on the unsealed wave | ARC access fix | deadlock; the card landed with its finding open, then a separate fix card |
| A second approved plan held behind the first while the first's cards waited in review for a PR merge (`drain: plan`) | ARC access fix | handed back to the owner; only his own `approve --plan` switches scope |
| The picture check diffed `main...HEAD` and counted wave siblings' screen files | ARC access fix | two handoffs refused until after the seal; about 20 min (the access-fix chat's estimate) |
| `finish` would have pushed onto another plan's open ship branch | ARC access fix | main pushed to a new branch by hand; the PR carried three commits of the other plan |
| Two ship branches and two PR descriptions for one plan | ARC access fix | a merge-order note; the owner merged only the second; about 40 min (the access-fix chat's estimate) |
| The away setting refused a real design question for the owner | ARC access fix | the chat took the recommended option with an `assumed:` line, wrong for a risk call; the lead was the only route to the owner |
| A card landed with a medium finding open | ARC access fix | the PR had to describe the fix as partial until a follow-up card closed it |
| Each rework introduced new findings | ARC access fix | review rounds about 1 h 45 min of the clock; the loop ended only on a time-box |
| Hardening put to the owner without asking whether the feature was staying | ARC access fix | about two hours and three review rounds on an item the owner then said was not needed |
| Approvals put to the owner without saying which accounts and systems the cards affected | ARC access fix | the owner had to ask before work could go on |
| Seal check red from local untracked build output | ARC access fix | passed in a clean clone; the seal used `--no-check`; about 20 min (the access-fix chat's estimate) |
| `done` run card by card; seal-tail `done` failed asking for main in the primary | ARC access fix | nine `done` runs took 21 min; two worktrees nothing could remove |
| Scope changed mid-stream (build the leftovers, pause, cancel) | ARC access fix | within about 20 min; two builders spawned and killed |
| Lead and chat messages crossed | ARC access fix | the chat answered a question about an outage after it had ended |
| The lead merged two step lists and carried a screen path the second PR had moved | ARC access fix | the owner could not find the control |
| Proofs written in builder words | ARC access fix | the owner had to ask how to run them |
| A squash conflict on a folder guide written by `claim` | ARC access fix | the builder deleted the guide from its branch |
| `new` rejects placeholder ids (`T-NEW`, `T-000`) | ARC access fix | about 10 min (the access-fix chat's estimate) |
| No place to record a plan fact that is not a card | ARC access fix | about 10 min (the access-fix chat's estimate) |
| `bg wait --max` caps under the tool timeout | ARC access fix | long collects needed repeated waits |
| `reap --dry-run` proposed processes from jobs that ended months ago | ARC access fix | not run |
| The MAP stale advisory listed files that exist | ARC access fix | it reads the wrong tree; ignored |

## 5. What the kit should do by default

| Lesson | Proposed default | Kit file | Status |
|---|---|---|---|
| Low parallelism cost the wizard run most of its time | Every progress line says `helpers alive <k> of <cap>`; a freed lane is refilled in the same message | `kit/ops/roles/CONDUCTOR.md` | `in 7.4.0` |
| Lanes were capped below what the machine could take | Lane cap is what `fleet --cap` prints; `autolaunch_max: max` available | `kit/ops/lib/observe.sh`, `kit/ops/KEYS.tsv` | `in 7.4.0` |
| Separable parts folded into one chain build on one helper | Planner cuts a shell card plus one card per part; triage and drift hint at a splittable chain | `kit/ops/roles/PLANNER.md`, `kit/ops/lib/route.sh` | `in 7.4.0` |
| Finish time is set by the longest chain | Planner prints the card map, each dependency marked same-files or contract-only, and the longest chain | `kit/ops/roles/PLANNER.md`, `kit/ops/lib/admin.sh` | `not in kit` |
| A data-shape dependency made a card wait | Planner puts a data-shape dependency on the contract; drift flags a `depends_on` with no shared file | `kit/ops/roles/PLANNER.md`, `kit/ops/lib/drift.sh` | `not in kit` |
| Planning was single-lane | Conductor places the first wave as soon as it is filed and plans the rest beside it | `kit/ops/roles/CONDUCTOR.md`, `kit/ops/roles/PLANNER.md` | `not in kit` |
| Cards sharing one test file landed one at a time | Planner gives each card its own test file | `kit/ops/roles/PLANNER.md` | `not in kit` |
| Quoted `verify:` lines blocked two cards | The ready gate refuses a quoted `verify:` line and prints the unquoted form | `kit/ops/lib/drift.sh` | `not in kit` |
| A changed printed line was pinned elsewhere, and cost a close-out here | Builder brief says to grep for old wording; handoff greps the repo for removed printed lines | `kit/ops/roles/BUILDER.md`, `kit/ops/lib/builder.sh` | `not in kit` |
| A new command reached the close-out with no pre-approval decision | Handoff refuses a card that adds a command without naming it as pre-approved or excluded | `kit/ops/lib/builder.sh`, `kit/ops/bootstrap.py` | `not in kit` |
| Warm builders were dropped between chain cards | Conductor continues a builder that landed a chain card into the next one | `kit/ops/roles/CONDUCTOR.md` | `not in kit` |
| Helpers ran out of turns before reporting | Every spawn brief ends: deliver the report before your turns run out, name any job still running | `kit/ops/roles/CONDUCTOR.md` | `not in kit` |
| A stray check starved the machine for 3.5 h | A second check in one checkout refuses; killing a check takes its goldens with it | `kit/ops/lib/check.sh` | `in 7.4.0` |
| A dead job record blocked the close-out | `bg reap <name>` closes it; finish names that command | `kit/ops/lib/bgwatch.sh`, `kit/ops/lib/qa.sh` | `in 7.4.0` |
| A parked card could only be retired and re-filed | `unblock <ID>` re-runs the ready gate and moves it | `kit/ops/lib/builder.sh` | `in 7.4.0` |
| Nobody noticed a quiet run with cards open | Owner told once after `flatline_minutes` (10) of no output | `kit/ops/hooks/awake-hook.sh`, `kit/ops/lib/pulse.sh` | `in 7.4.0` |
| Speed had to be measured by hand | `speed --session` reports helpers alive and flags helpers on the wrong model | `kit/ops/session_speed.py`, `kit/ops/lib/admin.sh` | `in 7.4.0` |
| Old failures made every wave look red | A wave goes red only on failures its base does not have (`wave_baseline: on`) | `kit/ops/lib/integrate.sh` | `in kit 7.3.1` |
| Flaky failures on a loaded machine | The wave check re-runs a new failure alone before calling it red | `kit/ops/lib/integrate.sh` | `in 7.4.0` |
| A skipped check was reported as run | Handoff and finish print the last line of every check they ran | `kit/ops/lib/builder.sh`, `kit/ops/lib/qa.sh` | `in 7.4.0` |
| `seal --no-check` skipped the asset restamp | A waived seal still runs the targeted asset checks | `kit/ops/lib/integrate.sh` | `in 7.4.0` |
| `approve --plan` released held cards | Re-recording a plan approval keeps `held: yes` cards held unless named | `kit/ops/lib/builder.sh` | `in 7.4.0` |
| Settings could not be changed mid-run on a relayed word | The plan gate shows `autonomy` and the lane cap and asks once | `kit/ops/roles/PLANNER.md` | `in 7.4.0` |
| The wave-1 proof failed after cards had landed on it | The conductor runs a full proof at the current head mid-run | `kit/ops/roles/CONDUCTOR.md` | `not in kit` |
| ARC's surface map ran pytest on node folders | Every `SURFACES.tsv` row carries its own command; `polaris` can delete a stale row | `kit/ops/lib/integrate.sh`, `kit/ops/lib/drift.sh` | `in 7.4.0` |
| Builders waited on an integrator | `landing: self`: the builder lands its card, the last lane out seals | `kit/ops/lib/builder.sh` | `in kit 7.3.1` |
| A recorded yes still waited for a typed land | `approve <ID> merge` lands the card; finish names gated cards once | `kit/ops/lib/builder.sh`, `kit/ops/lib/qa.sh` | `in kit 7.3.1` |
| Approvals did not say which accounts and systems a card affects | A sign-in, password or account card carries a required "affects" line (which accounts and systems, and which not), shown at the plan gate | `kit/ops/templates/TASK.md`, `kit/ops/roles/PLANNER.md` | `not in kit` |
| Hardening went into a feature that was not staying | The planner asks whether a feature stays before hardening it and offers switching it off | `kit/ops/roles/PLANNER.md` | `not in kit` |
| Design faults surfaced only in code review | A high-risk card gets a security read of its contract before code, and carries the security acceptance list | `kit/ops/roles/PLANNER.md`, `kit/ops/templates/TASK.md` | `not in kit` |
| Review rounds looped and a card landed with a medium finding open | A `review:` field on the card; handoff starts the review on the card's branch; land refuses while a critical, high or medium finding is open; later rounds re-check the findings and the change since, time-boxed | `kit/ops/lib/builder.sh`, `kit/ops/lib/integrate.sh` | `not in kit` |
| `land` skipped a card's final version by its name | `land` compares what landed with the card's current tip, and says so when they differ | `kit/ops/lib/integrate.sh` | `in 7.4.0` |
| A fix card deadlocked with an unsealed wave, and a wave branch cannot be undone | A fast path for a fix card cut from the wave tip, landing into the same wave without a new seal; an undo for a wave branch | `kit/ops/lib/integrate.sh` | `in 7.4.0` |
| A second approved plan waited behind the first | `drain: plan` starts the next approved plan while the first's cards wait for a PR merge | `kit/ops/lib/builder.sh` | `in 7.4.0` |
| The picture check counted wave siblings' files | The picture check diffs against the card's base, not `main...HEAD` | `kit/ops/lib/visual.sh` | `in 7.4.0` |
| Two ship branches and two PR descriptions for one plan; the close-out met another plan's branch | One ship branch and one living PR description per plan; `finish --plan <slug>` ignores other plans' cards and branches | `kit/ops/lib/integrate.sh`, `kit/ops/lib/qa.sh`, `kit/ops/KEYS.tsv` | `in 7.4.0` |
| Waiting on the owner was no state; the away setting refused a risk question | `ask <ID> "question" --options` writes a pending decision; pulse stops saying act while it is open; the lead relays the answer in one command; the away guard routes a risk question to the lead, never to an assumed option | `kit/ops/lib/pulse.sh`, `kit/ops/hooks/presence-guard.sh`, `ask`: to be located | `not in kit` |
| A relayed yes was refused by the kit's own wording but accepted by the led chat | A relayed message is recorded on the decision with who relayed it and grants nothing; a plan is approved in plan mode, by a run started in auto mode, or by the owner's own typed `go` or `go ahead` as the direct reply to the plan question (`ops/contracts/one-decision.md`) | `defer --answer` (`kit/ops/lib/pulse.sh`), `kit/ops/roles/CONDUCTOR.md`, `kit/ops/MANUAL.md` | `in 7.4.0` |
| The final suite and the sealed tree could differ | Seal records the tested tree hash and seals only on a match; the conductor starts an early full run on the widest card | `kit/ops/lib/integrate.sh`, `kit/ops/roles/CONDUCTOR.md` | `in 7.4.0` |
| Local build output turned the seal check red | The seal check runs in a clean worktree | `kit/ops/lib/integrate.sh` | `in 7.4.0` |
| `done` ran card by card and failed after the seal | `sync` runs `done` for every landed card and cleans their worktrees; `done` can run twice safely | `kit/ops/lib/integrate.sh` | `in 7.4.0` |
| No place to record a plan fact | `log --plan <slug> -m` | to be located | `not in kit` |
| `new` rejected drafts with placeholder ids | `new` assigns an id to a draft with none or a placeholder | `kit/ops/lib/author.sh` | `in 7.4.0` |
| A folder guide written by `claim` caused a squash conflict | `claim` writes nothing a squash can conflict on | `kit/ops/lib/builder.sh` | `not in kit` |
| `reap --dry-run` proposed long-ended jobs | Reap ignores records of jobs that ended | `kit/ops/lib/bgwatch.sh` | `in 7.4.0` |
| The MAP stale advisory read the wrong tree | The advisory reads the checkout it runs in | `kit/ops/lib/knowledge.sh` | `not in kit` |
| Long collects needed repeated waits | One collect command that repeats its own wait until a verdict or the tool budget | `kit/ops/lib/bg.sh` | `in 7.4.0` |
| Step lists merged by the lead, proofs in builder words, downtime unstated | The final hand-over requires one fresh step list against the final code, proofs as owner actions, and the downtime per restart | a lead role file in `kit/ops/roles/`: to be located | `not in kit` |
| Leading by message relied on the lead's notes | A lead role carries the part 6 texts and the rules under "Leading another chat" | a new file in `kit/ops/roles/` | `not in kit` |

## 6. Ready-to-send texts

Fill the `<...>` parts. No emojis.

### Opening brief (to a chat you lead)

```
The owner asked me (lead session "<lead name>") to take charge of this run and keep it moving.
Keep everything in flight going; nothing here asks you to redo finished work or skip a guard.
If this chat is not the "<run name>" work, say so and stop.

FIRST, reply within a couple of minutes, and keep working while you do:
a) The problem in one line, who is affected now, what is proven versus only suspected
   (each suspected cause with the evidence for and against).
b) Where you are: diagnosing, planning or building. Cards: ids, points, risk, dependencies
   marked same-file or contract-only, the longest chain.
c) What is alive now (helper or job, what it does, minutes running), what is blocked,
   what waits on the owner.
d) Your kit version, and autonomy and autolaunch_max as ops/CONVENTIONS.md reads
   (change nothing; the owner types setting changes himself).
e) Whether people are blocked now; if so, the smallest change that restores them today,
   and the minutes to a link or a server step.
f) Your time estimate to done, as a range, and what would move it.

THEN run it this way:
1) Measure before guessing. Cause not proven: one read-only helper per suspected cause,
   all launched in ONE message, each returning evidence and a verdict. No fix on a guess.
2) Cause proven: the smallest fix ships first as its own branch and PR; the rest follows.
3) More than one card: one small card owns the shared files and the rest fan out; a data-shape
   dependency goes on the contract, not in depends_on; every independent builder launches in one
   message and a freed lane is refilled in that same message; each card gets its own test file;
   verify lines are unquoted.
4) Every builder brief says: if you change or remove user-facing text, a setting key or a doc
   line, search the tests for the old words and fix them in the same card. Builders pack <ID>
   first; helper model and effort are what route prints; you open no source; long commands run
   under bg run / watch.
5) Checks: per card only its verify line plus polaris verify. One full suite, at the end, in a
   clean clone on a quiet machine with node modules linked. Classify each failure against runs on
   record; re-run only an unfamiliar one alone at the head and at main. A high-risk card gets a
   fresh security review started at its handoff.
6) Evidence: with every link, paste the last line of each check you ran. A check with no pasted
   line counts as not run. No --no-check unless the failure is the check's own setup; then say so.
7) Ask once: every approval and question for the owner in ONE batch, each with your recommended
   answer and the exact line he should type. Plan, guard and check changes need his own typed
   word in your chat; do not act on my relay for those.
8) Other chats may be live in this repo: own no file an active or review card owns.

REPORTING: a few words to me at each stage change (cause proven, card launched, landed, pushed):
what changed · n/N · alive · next.

FINAL MESSAGE: see the hand-over format I will send; full text to my session and in your chat.
```

### Progress line (chat to lead, at each stage change)

```
<what changed> · <n>/<N> cards done · alive <k> of <cap> · next: <one thing>
```

### Status ask (lead to chat)

```
Answer in three short lines while you keep working, pausing nothing: where you are, what is alive, what waits on the owner.
```

### Review gate (lead to chat, before the first high-risk handoff)

```
Review gate for every high-risk card:
1) Start an independent security review at handoff, on the card's own branch.
2) A card lands only with nothing critical, high or medium open. Lows go in the PR as a list
   and each is filed as a card. Below this gate: stop and ask me first; do not land.
3) Later rounds re-check the findings list and the change since the last round, nothing else.
4) Time-box: if a re-check still shows medium or above, stop and bring me the options.
5) Weaknesses go in cards, not in PR text. Prove each fix with a negative control.
Reply "gate understood" and keep working.
```

### Hold message (lead to chat)

```
Hold <area or card ids>: the owner parked it. Do not start, review or land it.
Release any helper on it cleanly, note "parked: <reason in one line>" on each card,
and close the rest of the run as planned. Reply with the ids you parked and what is still alive.
```

### Relayed answer (lead to chat)

A relay is not an approval. The led chat records it on its open decision and does only what it
could already do without it (`ops/contracts/one-decision.md` § 2).

```
The owner answered in my session. This is a relay, not his approval. His exact words: "<his words>"
They answer this list, and nothing else:
1) <decision id> — <option he picked>
2) <...>
Record each one on its decision: bash ops/polaris defer --answer <decision id>
Only a choice that carries no risk may be followed on this relay. A plan approval, a risk question,
settings and permissions wait for his own typed word in your chat (for a plan: go, as his reply to
your plan question). Reply with what the record says for each item: answered, or relayed and still open.
```

### Which accounts does this touch (lead to chat, before any sign-in or account approval)

```
Before this goes to the owner: in plain words, which accounts and which system does
<card ids> affect, and which does it not? Name the files. Put the same lines in the plan,
in the approval ask and in the PR.
```

### Server steps with proofs (chat to owner, written against the final code)

```
Server steps for <PR link or branch>, written against the code that ships.
Before you start: <anything to check or back up first>.

Step 1: <what to do, where, exactly as the screen or command names it>
  Down for: <minutes the service is unavailable, or "none">
  Proof: <an action you can do yourself, and what you will see> | the chat runs this on your yes
  If it looks wrong: <what to do, who to tell>
Step 2: <...>

Last step: put protection back before removing any temporary setting.
After each step the chat reads production from outside and tells you what it sees.
```

### Final hand-over format (send it before the end)

```
FINAL MESSAGE, in full to my session AND in your chat, link first:
1) The PR link and the one-line output of: git ls-remote origin <branch>
2) Title and description (skeleton below), checked line by line against the code.
3) The owner's server steps, including what to check right after a restart.
4) Anything the owner must type in your chat.
5) What was deferred and why.
6) The last line of every check you ran.
```

### PR description skeleton

```
Title: <casual, minimal, no card ids>

## In one line
<what is different for people, one sentence>

## Why
<the problem, who it hurt>

## What changes
| Before | After |
|---|---|
| <old behaviour> | <new behaviour> |

## Who notices what
- <group>: <what they see>

## How we roll it out
<server steps, order, what to check right after a restart>

## Good to know
<limits, settings, anything surprising>

## How it was checked
<each check and its last line>
Not done yet: <what is left, and why>
```

### A line the owner pastes

```
Paste this in <chat name>, as written:
<the exact line>
It changes <what>. Without it, <what stays stuck>. Nothing else needs you.
```

## 7. Open decisions for the owner

1. Release: ship sprint 31's T-418 to T-425 and sprint 32 (T-426 to T-429, T-431, T-432) as one
   release before the update is planned, so led repos get them with `update`?
2. Lane cap default: keep `autolaunch_max` at 5, make `max` the default, or 4 (the cap the ARC
   sign-in run held and ARC's own speed report named)?
3. Lifting a hold at the seal: a default, an opt-in, or wording only? It saved about 25 min on
   ARC sign-in and cost the early wave-1 PR.
4. Quoted `verify:` lines and shared test files: refuse at the ready gate (a new red) or warn only
   (a drift advisory)?
5. The job-watcher helper: keep, fix or drop it, given 3 tries and 0 reports on 2026-12-07?
6. A mid-run full proof: who starts it (conductor or seal), and at what interval?
7. ARC's surface-map gaps (rows with no command, rows that can only be appended): plan them in this
   update, or leave them to ARC's own cards?
8. Pasting the last line of every check: make `handoff` and `finish` print it by default?
9. Relayed yes: settled in 7.4.0 (`ops/contracts/one-decision.md`). On the ARC access fix the led
   chat accepted his exact words forwarded by his lead session. Now a relayed message is recorded on
   the decision with who relayed it, and it grants nothing. A plan is approved in plan mode, by a run
   started in auto mode, or by the owner's own typed `go` or `go ahead` as the direct reply to the
   plan question.
10. A lead role: add one to the kit (the part 6 texts and the "Leading another chat" rules), or
    keep leading as notes?
11. Review gate: make "nothing critical, high or medium open" the default for high-risk cards, and
    how many review rounds before the time-box stops and asks (on the ARC access fix the reviews
    found real problems three rounds running)?
12. Run evidence in this public repo: always use generic labels for product runs, as this file now
    does, and keep incident detail out?
13. `unblock`: setup leaves it out of its pre-approvals on purpose (T-432). Pre-approve it ever,
    for example under `autonomy: trusted`?

## 8. Lessons of the 7.4.0 run (2026-12-12 to 13)

### What worked

1. High-risk builders stop at "ready for review", and a separate reviewer reads the branch. Findings
   go back to the same builder, and the same reviewer re-checks only what changed. Rounds took
   minutes, because both stayed warm.
2. One owner per busy file at a time. The next card on a file goes to the builder that just landed
   the last one.
3. A reviewer's low notes for a file ride in the kickoff of the next card on that file. The rest are
   listed at the close and filed as cards.
4. A test-only change after a clean review gets a short confirmation of what changed, not a new round.
5. Run the mechanics drill (all of it, or the part that covers the change) before "ready for
   review". Five cards went red at the proof on drill fixtures, about 40 minutes each. After this
   rule, none did.
6. The conductor runs the cross-card checks itself, as detached jobs: a full check on the sealed base
   mid-run, and the landing tests of two cards together. No builder has to merge another's work. The
   third full check found one red test out of 208 before the close did.
7. A fresh reviewer with one pointed question found a High in the release script's first round: it
   would have refused the real install halfway through a release.
8. A read-only pre-flight of the release while builders work.
9. When one rule of a card fails three review rounds, take that rule out and land the rest, with one
   confirmation that the removal is complete.
10. Plan the next wave while the current one builds. Small cards run on a cheaper model.

### What cost time

1. The handoff proof stubs every golden; only the Linux drill is real there. So stale goldens showed
   only in a local full check.
2. A golden owned by a landed card but moved by a later card needed a grant each time (about a
   dozen). Name each shared golden's owner per wave.
3. Promoting ready cards of another slug of the same approved plan took a plan switch each time
   (about a dozen).
4. Planner helpers pushed the base by hand three times. Every brief must say: never push.
5. A builder merged the open wave branch into its branch, and its ownership check went red. Seal
   first, then merge the base.
6. When the permission check refuses a command to a helper, the conductor cannot run it for the
   helper. One card waited for the owner all night. When a card changes approval logic, ask for that
   yes before the owner leaves.
7. The conductor's own notes drifted from the board: clock labels ran ahead of the real clock, and
   the count of landed cards was four too high for hours. Read the clock and the count from the
   board, never from memory.
8. A golden that reads the primary checkout cannot be green in a card's worktree. Amend that card's
   verify line at kickoff.
9. The release recipe was not written down. The last two releases ran from throwaway scripts.
10. The most common review findings, most common first: wording left behind in docs; false refusals;
    an `&&` list ending in a test under `set -e`; a check reading a branch tip in place of what
    landed; a line telling the owner to type something that will not work; a new waiting rule that
    can stall a run.

### Numbers

- Started at 22:45. The last code card landed at 08:40 the next morning: about 10 hours, against
  the plan's 9 to 14 hours for the whole run.
- 48 cards landed before the release card: 28 high-risk, each read by a separate reviewer before it
  landed, and 20 normal.
- Five cards were retired without landing; replacement cards re-delivered two of them. One card
  waits for the owner.
- Three full checks of the sealed base ran mid-run: 175, 199 and 208 tests.

### After the release

1. A command the safety check refuses always waits for the owner's answer. A plan must say so at the
   plan question, and must never promise that nothing will be asked.
2. Tell the owner the moment a refusal happens, not at the close.
3. A late refusal parks the whole close, so publish the part that is already proven first.
4. A card that changes approval rules is handed off and landed by the chat that holds the owner's
   approval, never by a helper.
5. An attempt to turn refusals into a report that never waits was itself refused by the safety check
   as undermining oversight. Do not propose it again.
