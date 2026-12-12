# Fast runs: what made measured runs fast or slow

T-430 · 2026-12-12 · kit 7.3.1 released. Sources: the lead's notes from four runs (ARC wizard
measurement, ARC Okta, ARC mass-resolve, and the two kit plans built in this repo on 2026-12-07),
checked against `docs/sprints/sprint-31.md` and `docs/sprints/sprint-32.md`. Numbers and short
paraphrases only, never transcript text.

## 1. How to use this file

- Leading a run: read part 2 for your moment, send a part 6 text, skip the rest.
- Planning the next kit update: parts 5 and 7 are your input; parts 3 and 4 are the evidence.
- Every rule and every part 5 row carries exactly one status tag. Tags were checked against the
  kit source at tag `v7.3.1` and at `main`, not from memory.

| Tag | Means |
|---|---|
| `in kit 7.3.1` | released: an install on 7.3.1 already does or says this |
| `built, unreleased` | on main, not in a release: sprint 31's T-418 to T-425 and all of sprint 32 (T-426 to T-429) |
| `not in kit` | only in the lead's notes; nothing in the kit does or says it yet |

## 2. The rules

### Before the run

| Rule | Status |
|---|---|
| Settle merge autonomy and the lane cap in the plan the owner approves; another chat will not change its settings on a relayed word. | `not in kit` |
| Put every approval and question to the owner in one batch at the start, each with a recommended answer. | `in kit 7.3.1` |
| Ask for the smallest shippable cut in the owner's own words, and ship that cut first. | `not in kit` |
| Measure before you guess a cause; prove it with a log line, a config line or a reproduction. | `not in kit` |
| Check the led repo's kit version before relying on a kit fix. | `not in kit` |

### Planning

| Rule | Status |
|---|---|
| Draw the card map first: every dependency marked same-files or contract-only, and the longest chain named. | `not in kit` |
| Keep a dependency only where a later card edits or imports a file the earlier card creates. | `not in kit` |
| Put a dependency that is only a data shape on the contract, not in `depends_on`. | `not in kit` |
| Cut a feature into one small card that owns every shared file, plus one card per part. | `built, unreleased` |
| Use a chain card only when its steps edit the same files. | `built, unreleased` |
| Give each card its own test file. | `not in kit` |
| Write every `verify:` line unquoted. | `not in kit` |
| Release the first wave's cards as soon as they are filed; plan the rest beside the builders. | `not in kit` |
| When a card changes or removes printed text, a setting key or a doc line, grep the repo for the old words and give those files to the card. | `not in kit` |
| Let independent ready cards build side by side; a card starts once what it needs has landed on the open wave. | `in kit 7.3.1` |

### Building

| Rule | Status |
|---|---|
| Launch every independent builder in one message. | `in kit 7.3.1` |
| Refill a freed lane in the same message that handles the builder's return. | `built, unreleased` |
| Cap lanes at what `fleet --cap` prints; `autolaunch_max: max` lets the machine set the number. | `built, unreleased` |
| Continue a builder that landed one chain card into the next chain card. | `not in kit` |
| Builders run `pack <ID>` first; every helper gets the model and effort `route` prints. | `in kit 7.3.1` |
| The lead opens no source; it reads board summaries and reports. | `in kit 7.3.1` |
| Run long mechanical commands detached (`bg run` or `watch`) and collect once; never poll turn after turn. | `in kit 7.3.1` |
| Beat at least every 10 minutes of work and before any wait. | `in kit 7.3.1` |
| Tell the owner once when output flatlines for 10 minutes with cards active and nothing running. | `built, unreleased` |
| Deliver the helper's report before it runs out of turns, naming any job still running. | `not in kit` |

### Checking

| Rule | Status |
|---|---|
| Per card, run only its `verify:` lines and the fast tier; the full suite runs once per wave. | `in kit 7.3.1` |
| Take the heavy slot only for heavy verify lines; light checks never queue behind another chat. | `in kit 7.3.1` |
| Never run two checks in one checkout; a second one refuses and names the first. | `built, unreleased` |
| Never wrap a watched job in a shell `timeout`. | `not in kit` |
| Count a failure as new only if the base does not already have it. | `in kit 7.3.1` |
| Re-run an unfamiliar failure alone, at the head and at main, before calling it real. | `not in kit` |
| Run the one full suite alone, on a quiet machine, in a clean clone with its node modules linked. | `not in kit` |
| Give a gating full check the machine: at most 2 builders while it runs, slack cards wait. | `not in kit` |
| Run a full proof at the current head mid-run, not only at the end. | `not in kit` |
| Tell stuck from slow by the test runner's own tally (done, failed, newest result). | `not in kit` |

### Shipping

| Rule | Status |
|---|---|
| Let a builder land its own card at handoff; the last lane out starts the seal as its own job. | `in kit 7.3.1` |
| Record the owner's yes with `approve <ID> merge`; the card then lands by itself. | `in kit 7.3.1` |
| Let `finish` push the rest and name each card waiting on the owner once. | `in kit 7.3.1` |
| Put a parked card back in ready with `unblock <ID>`. | `built, unreleased` |
| Close a job whose runner died with `bg reap <name>`. | `built, unreleased` |
| Start a fresh security review for a high-risk card at its handoff. | `not in kit` |
| Paste the last line of every check with the link; a check with no pasted line counts as not run. | `not in kit` |
| After `seal --no-check`, still run the targeted asset checks and paste them. | `not in kit` |
| Lift a hold at the seal only when shipping that wave early does not matter, or prove the wave first. | `not in kit` |
| To keep a PR minimal, do not launch the extra cards; after every approve, check held cards are still held. | `not in kit` |
| For a ship-now cut, check the touched screens right after a restart and put the wait in the server steps. | `not in kit` |
| Draft the PR text while builders build, so link and text arrive together, link first. | `not in kit` |

### Leading another chat

| Rule | Status |
|---|---|
| Send one numbered message that ends with exactly what to reply with. | `not in kit` |
| Ask for a few words at each stage change and set a 20 to 25 minute fallback wake; no polling. | `not in kit` |
| Word a status ask so the chat keeps working: short lines, stop nothing. | `not in kit` |
| Hand the owner the exact line to paste for any change to a plan, a guard or a check. | `not in kit` |
| Send the final hand-over format before the end, and require the full text in the lead's session too. | `not in kit` |
| Ask for `git ls-remote origin <branch>` as proof of a push you cannot see. | `not in kit` |
| Give every time estimate as a range and name what would move it. | `not in kit` |
| Treat "offline" in the session list as a dropped link: tell the owner once, re-check, wait. | `not in kit` |
| Ask a remote chat to measure itself instead of reading its files from another machine. | `not in kit` |

## 3. Evidence

| Run | Date | Clock | What moved it |
|---|---|---|---|
| ARC wizard (kit 7.3.1, auto mode) | 2026-12-07 | 8.2 h | Productive, not stalled: 80.6% of the clock working, 265k output tokens/h, 1,215 lines/h. The loss was low parallelism: 2.15 helpers alive on average (peak 6), 32% of the clock at 0 or 1 helper, one 44-minute stretch with no helper and no job. 100% Opus, 43% of output as thinking, 5 questions to the owner. |
| Kit plans in this repo (sprint 31 T-418 to T-425, sprint 32 T-426 to T-429) | 2026-12-07 | about 23 min for four builders to build and land | Four cards with separate files launched in one message. A planner helper given the evidence for each gap filed 4 cards plus a contract in 9 min. Builders landed their own cards; the last lane out sealed. |
| ARC Okta | 2026-12-07 | 3 h 01 min (plan approval 20:16 to pushed branch 23:17), against 5.3 h projected | 13 cards at first, 18 by the end, 7 in one chain. Hold lifted at the seal by pinning the branch at the seal commit; the gating full check got the machine; a builder that landed a chain card went on to the next. Lane cap stayed at 4 because more lanes would not shorten the chain. The wizard run the same day took 8.2 h. |
| ARC mass-resolve | 2026-12-08 | 2 h 42 min for three PRs, from the owner's first message at 15:13 | The owner's named outcome gave a two-card cut within three minutes (no schema change, normal risk); its PR link came 23 min after launch (15:22 to 15:45), against 2 to 2.5 h for the whole plan. A start-up gap fix PR about 16:55. The rest (five cards, one high-risk schema card, one full suite at the end, zero new failures) pushed about 17:55. |

Other measured figures:

| Figure | Value | Run |
|---|---|---|
| Full suite on the Windows POLARIS PC | about an hour | this repo |
| Full proof | 20 to 25 min | Okta |
| One chain card, start to landed | about 35 min | Okta |
| Build median / built-to-done median | 5 min / 15 min: the clock goes to review, checks and landing, not building | Okta |
| Best lane count by `speed` | 3 lanes (25.7 cards/h) | Okta |
| Helpers alive (the chat's own estimate; 7.3.1 prints no such figure) | about 3 on average, peak 5, about a fifth of the clock at 0 or 1 | Okta |
| Last card with review, final proof and push | 27 min, against the chat's estimate of 60 to 75 | Okta |
| Planning 13 cards, single lane | about 20 min before the first builder | Okta |
| ARC lane setting vs its own speed report | `autolaunch_max` 3; report says best at 4 | ARC |
| A status ask worded to keep working | answered within about two minutes | Okta |
| Owner pastes when a plan, guard or check changed | three, each under two minutes | mass-resolve |
| Security reviews | all 6 sign-in cards passed | Okta |

Note: sprint 31's T-420 and T-421 quote an earlier reading of the wizard run, 2.07 helpers alive
and 36% of the clock at 0 or 1 helper. The figures above are the lead's later measurement.

## 4. What failed and what it cost

| What happened | Run | Cost |
|---|---|---|
| Lead polled a long job turn after turn | 2026-12-07 | about 80 round trips that day |
| The kit's job-watcher helper used for waiting | 2026-12-07 | 3 tries, 0 reports |
| Close-out started before the run was over; its check kept running unwatched | 2026-12-07 | every later check starved for 3.5 h (fixed by T-427) |
| A watched job wrapped in a shell `timeout` | 2026-12-07 | a dead job record blocked the close-out (fixed by T-428) |
| One heavy slot per machine | 2026-12-07 | a 3-minute check took 9; lanes beyond check throughput add little |
| T-428 changed a printed line the install self-test still expected | this repo | caught only by the close-out's CI proof on all three systems, after an hour of local checks |
| Guessing the cause before measuring | wizard | both first guesses (approvals, old kit) were wrong |
| Planning as one long single-lane stretch | Okta | about 20 min with 1 helper before the first builder |
| A long serial chain | Okta plan | 20 points in one chain |
| Hold lifted at the seal, then the wave-1 proof failed on a test pinning an old word | Okta | early wave-1 PR dropped, everything shipped in the final PR (the lift did let 6 built cards land at once instead of waiting about 25 min) |
| Planner wrote `verify:` lines in quotes | Okta | two cards blocked |
| Chat kept the final title and description in its own session | Okta | one more round trip |
| `finish` could not run: the owner's local ARC served :8001 from that checkout | Okta | formal close-out left open; a clean-clone proof stood in |
| Re-recording the owner's approval with `approve --plan` released two held prep cards | mass-resolve | both landed in the urgent PR |
| `seal --no-check` also skipped the asset restamp | mass-resolve | stale cache-bust tokens shipped (users not affected: production restamps at start-up) |
| Cut shipped without checking right after a restart | mass-resolve | for minutes after a restart, no statuses, then fallback close codes; one extra fix PR |
| Three step cards mapped to one shared test file | mass-resolve | landed one at a time |
| Follow-up card widened onto a test folder still in review under `publish: pr` | mass-resolve | became a fourth PR |
| Remote Control dropped while the chat kept working | mass-resolve | about 15 min out of contact |
| Screenshot harness cannot drive a file picker | mass-resolve | file import covered only by unit tests |
| Clean clone without node modules; suite on a loaded machine | mass-resolve | false esbuild failures; four timing failures that all passed alone |
| `SURFACES.tsv` rows mapping node test folders with no command | ARC | 43 rows; the wave check runs pytest, exits 5, and the wave needs `seal --no-check` |

## 5. What the kit should do by default

| Lesson | Proposed default | Kit file | Status |
|---|---|---|---|
| Low parallelism cost the wizard run most of its time | Every progress line says `helpers alive <k> of <cap>`; a freed lane is refilled in the same message | `kit/ops/roles/CONDUCTOR.md` | `built, unreleased` |
| Lanes were capped below what the machine could take | Lane cap is what `fleet --cap` prints; `autolaunch_max: max` available | `kit/ops/lib/observe.sh`, `kit/ops/KEYS.tsv` | `built, unreleased` |
| Separable parts folded into one chain build on one helper | Planner cuts a shell card plus one card per part; triage and drift hint at a splittable chain | `kit/ops/roles/PLANNER.md`, `kit/ops/lib/route.sh` | `built, unreleased` |
| Finish time is set by the longest chain | Planner prints the card map, each dependency marked same-files or contract-only, and the longest chain | `kit/ops/roles/PLANNER.md`, `kit/ops/lib/admin.sh` | `not in kit` |
| A data-shape dependency made a card wait | Planner puts a data-shape dependency on the contract; drift flags a `depends_on` with no shared file | `kit/ops/roles/PLANNER.md`, `kit/ops/lib/drift.sh` | `not in kit` |
| Planning was single-lane | Conductor places the first wave as soon as it is filed and plans the rest beside it | `kit/ops/roles/CONDUCTOR.md`, `kit/ops/roles/PLANNER.md` | `not in kit` |
| Cards sharing one test file landed one at a time | Planner gives each card its own test file | `kit/ops/roles/PLANNER.md` | `not in kit` |
| Quoted `verify:` lines blocked two cards | The ready gate refuses a quoted `verify:` line and prints the unquoted form | `kit/ops/lib/drift.sh` | `not in kit` |
| A changed printed line was pinned elsewhere | Builder brief says to grep for old wording; handoff greps the repo for removed printed lines | `kit/ops/roles/BUILDER.md`, `kit/ops/lib/builder.sh` | `not in kit` |
| Warm builders were dropped between chain cards | Conductor continues a builder that landed a chain card into the next one | `kit/ops/roles/CONDUCTOR.md` | `not in kit` |
| Helpers ran out of turns before reporting | Every spawn brief ends: deliver the report before your turns run out, name any job still running | `kit/ops/roles/CONDUCTOR.md` | `not in kit` |
| A stray check starved the machine for 3.5 h | A second check in one checkout refuses; killing a check takes its goldens with it | `kit/ops/lib/check.sh` | `built, unreleased` |
| A dead job record blocked the close-out | `bg reap <name>` closes it; finish names that command | `kit/ops/lib/bgwatch.sh`, `kit/ops/lib/qa.sh` | `built, unreleased` |
| A parked card could only be retired and re-filed | `unblock <ID>` re-runs the ready gate and moves it | `kit/ops/lib/builder.sh` | `built, unreleased` |
| Nobody noticed a quiet run with cards open | Owner told once after `flatline_minutes` (10) of no output | `kit/ops/hooks/awake-hook.sh`, `kit/ops/lib/pulse.sh` | `built, unreleased` |
| Speed had to be measured by hand | `speed --session` reports helpers alive and flags helpers on the wrong model | `kit/ops/session_speed.py`, `kit/ops/lib/admin.sh` | `built, unreleased` |
| Old failures made every wave look red | A wave goes red only on failures its base does not have (`wave_baseline: on`) | `kit/ops/lib/integrate.sh` | `in kit 7.3.1` |
| Flaky failures on a loaded machine | The wave check re-runs a new failure alone before calling it red | `kit/ops/lib/integrate.sh` | `not in kit` |
| A skipped check was reported as run | Handoff and finish print the last line of every check they ran | `kit/ops/lib/builder.sh`, `kit/ops/lib/qa.sh` | `not in kit` |
| `seal --no-check` skipped the asset restamp | A waived seal still runs the targeted asset checks | `kit/ops/lib/integrate.sh` | `not in kit` |
| `approve --plan` released held cards | Re-recording a plan approval keeps `held: yes` cards held unless named | `kit/ops/lib/builder.sh` | `not in kit` |
| Settings could not be changed mid-run on a relayed word | The plan gate shows `autonomy` and the lane cap and asks once | `kit/ops/roles/PLANNER.md` | `not in kit` |
| The wave-1 proof failed after cards had landed on it | The conductor runs a full proof at the current head mid-run | `kit/ops/roles/CONDUCTOR.md` | `not in kit` |
| ARC's surface map ran pytest on node folders | Every `SURFACES.tsv` row carries its own command; `polaris` can delete a stale row | `kit/ops/lib/integrate.sh`, `kit/ops/lib/drift.sh` | `not in kit` |
| Builders waited on an integrator | `landing: self`: the builder lands its card, the last lane out seals | `kit/ops/lib/builder.sh` | `in kit 7.3.1` |
| A recorded yes still waited for a typed land | `approve <ID> merge` lands the card; finish names gated cards once | `kit/ops/lib/builder.sh`, `kit/ops/lib/qa.sh` | `in kit 7.3.1` |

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

1. Release: ship sprint 31's T-418 to T-425 and sprint 32 (T-426 to T-429) as one release before
   the update is planned, so led repos get them with `update`?
2. Lane cap default: keep `autolaunch_max` at 5, make `max` the default, or 4 (the cap the Okta
   run held and ARC's own speed report named)?
3. Lifting a hold at the seal: a default, an opt-in, or wording only? It saved about 25 min on
   Okta and cost the early wave-1 PR.
4. Quoted `verify:` lines and shared test files: refuse at the ready gate (a new red) or warn only
   (a drift advisory)?
5. The job-watcher helper: keep, fix or drop it, given 3 tries and 0 reports on 2026-12-07?
6. A mid-run full proof: who starts it (conductor or seal), and at what interval?
7. ARC's surface-map gaps (rows with no command, rows that can only be appended): plan them in this
   update, or leave them to ARC's own cards?
8. Pasting the last line of every check: make `handoff` and `finish` print it by default?
