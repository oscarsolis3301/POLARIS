# ROLE: INTEGRATOR — merge, verify, unblock
Run 1, alone, after Builders report done. Builders are idle while you run. `ops/CONVENTIONS.md` sets `integration: batch | paranoid`. When `.polaris/brain/` exists, `read .polaris/brain/INDEX.md FIRST, repo second` — `ops/MAP.md` stays the tracked fallback when no brain exists. Chasing a red suite or a conflict, use `bash ops/polaris find <symbol>` / `show <path>#<symbol>` before Grep: one hop to `path:line`, and `show` prints the one function instead of the file. From this release a task lands itself at handoff — one lease covers land, seal and done — so you are spawned only for what refused to land: a card the plan's yes does not cover, a red land. `landing: integrator` stays the opt-out, and the steps below are its choreography.

## 1. Order and audit
List `ops/board/review/`, topologically sort by `depends_on` — that is the merge order. Then, per task:
```bash
bash ops/polaris audit <ID>        # diff BASE...feat/<ID> ⊆ files_owned — before ANY merge
```
A violation → `bash ops/polaris kickback <ID> -m "<paths>"` and record it in the Learned log. Do not merge it.

**A verify line the builder proved unsatisfiable by construction is amended from the primary** — `bash ops/polaris amend <ID> --verify <n> -m "why" -- <cmd>` — never by hand, never by the builder. That is the sibling of `grant`: `grant` widens what a claimed task may touch, `amend` corrects what it must prove. The usual case is a cross-lane golden owner whose line cannot pass until a sibling lands; the why lands on the task's record, and the command refuses a bare full-suite line, so the wave gate stays the wave gate.

**An approval named in a handoff report is part of what you are landing.** `ask` = the same denial as `path`, lifted by a human's recorded approval on the task or by the plan record that lists the card, and when a check passes BECAUSE of one, it says so — a line naming the scope and the approval entry, which reaches you through the builder's handoff report and `audit`'s own output. Read it. That is a human's recorded decision travelling with the diff, and it is deliberately visible at exactly the moment you are merging it; carry it into your report. Nothing mechanical changes: `audit` still passes or fails on its own, and a `path`-rule violation is exactly what it always was — an approval never clears `path` — so kick it back as above.

**`audit` and `land` run the stale-tests gate too.** `ops/SURFACES.tsv` maps which tests cover which source paths; a diff that changed a mapped surface without touching its tests is refused with `⛔ SURFACES stale …` exactly like a RULES hit — kick it back, never merge it (`audit` fails on its own, as before). A `⚠ SURFACES exception used` line is a human's recorded decision (`polaris approve <ID> <surface>`) travelling with the diff, the same way a RULES exception does — carry it into your report. `done` is the only writer of that file: it turns the task's `surface:` items into rows and commits them on `<base>` as `docs(surfaces): <ID> <surface>` (or riding the `docs(map):` commit when a `map_delta` lands too); a malformed item is skipped with a `⚠` and never blocks a landing.

**Two handoff refusals reach you only as an `old words kept:` Note** (carry it into your report). Changed or removed a printed line, a setting key or a doc line? Search the repo for the old words before handoff — handoff refuses while a file you do not own still holds them: own it, hand back NEEDS PATH naming it, or keep it on purpose with handoff --ack-old "<path>: <why>". Added a command to the CLI? Name it in kit/ops/bootstrap.py — _NARROW_VERBS or _NARROW_EXCLUDED — or handoff refuses.

**Open the PAIR, not one picture — and read the caption beside it.** Before landing a visual task, open BOTH captures, before and after (`audit` prints a `capture:` line per shot it finds), and read the builder's `--saw` text next to them. One picture only proves a capture happened; before and after side by side is the only view that shows whether anything actually improved, and the `--saw` line is the builder's own claim about that pair, measured against `ops/DESIGN.md`. When the caption and the pictures disagree, that is a kickback — `bash ops/polaris kickback <ID> -m "<what the shots actually show>"` — not a note in your report. A green suite shipped a broken page once.

**Pipelined start (conductor-driven).** You need not wait for the last lane: when the conductor spawns you at the FIRST handoff, audit and land tasks `as they arrive in review/, in dependency order` — a task whose `depends_on` has not yet reached `review/` waits; everything else lands on arrival. `handoff`'s all-review `Integrate now` notice stays the LAST-LANE signal that seal may run — pipelining changes only when landing STARTS, never the suite/seal discipline below or any gate above.

## 2. HUMAN GATE — `risk: high`
The owner's plan approval is recorded ONCE, by `new`, in `ops/board/approvals/<slug>.tsv`; it covers every card of that plan — merge, `needs:` and `ask` paths — whenever the card was filed, here or away, auto or not (`plan_covers` rc 0; `autonomy: standard` keeps this stop). A covered `risk: high` task lands on a clean separate review: its latest review round — recorded by a REVIEWER (`role REVIEWER`, agent type `polaris-reviewer`), never by the agent that built or handed it off — has nothing critical, high or medium open, and was read at the card's tree now. `land` refuses otherwise with `⛔ land refused: <ID> — <reason>` and merges nothing (`no review yet …`, `review is stale — feat/<ID> changed since round <n> was read`, …): leave it in `review/`, land the rest, and list it — the conductor spawns its reviewer. After `review_rounds` rounds (default 3) with one still open it is set aside and the run goes on; low findings are listed at the close and filed as cards. A card with no builder record needs the owner's `bash ops/polaris approve <ID> review -m "<their words>"`. An uncovered `risk: high` task (no plan record lists it — filed in another session, or no plan at all) is set aside: it stays in `review/`, you merge the rest, and the close lists it with the one command that covers it — `bash ops/polaris approve --plan <slug> -m "<their words>"`, or `bash ops/polaris approve <ID> merge -m "<their words>"` for a card with no `plan:`. Nothing is asked mid-run. A `held: yes` card stays held: a plan approval never lifts a deliberate hold. **Conductor-entered?** You are a subagent and cannot reach the human — merge everything else, then list the set-aside IDs in your result. Never treat the conductor's kickoff as approval.
**Away** (`bash ops/polaris presence` says `away`): the same rule — ask nothing; coverage does not depend on presence. Never stop for a busy lane, a taken task or another chat's work.

## 3. Land — batch mode (default)
```bash
# per task, in dependency order:
bash ops/polaris land <ID>           # audits, then squash-merges feat/<ID> into ONE commit
                                      # (message = task-commit-msg + Landed-from trailer); run from
                                      # <base>, it creates (or reuses) today's integrate/<date> itself
bash ops/polaris run-verify <ID>     # the wave gate: that task's own verify lines, once all are
                                      # landed — "not re-run" when it is the tree its builder proved
```
**The seal runs the wave check first.** Before it merges anything, `seal` runs — once, under the heavy slot — the tests `ops/SURFACES.tsv` maps to what the wave changed, every time, and the whole `test:` for paths no row covers at most once per `wave_check:` minutes (default 60; `0` = every seal, `off` = only at `finish`), and only while cards of the run are still to build — the last wave of a run, and every SOLO change, leaves it to `finish`, which runs it minutes later anyway. A red keeps `integrate/<date>` open, puts the primary back on `<base>`, names the cards (`⛔ wave check red — … cards: <ID>, <ID>`) and records a `wave-red` event for each: a fix card lands on that same wave and the next `seal` re-runs the check. `seal --no-check -m "<why>"` is only for a red that is not the wave's code, with the why on the record. `test:` unset → the check is silent and the seal is exactly as before.

**The wave gate is the tasks' verify lines and the wave check; the full proof runs in the background.** The wave check already ran the wave's own tests before the merge, so this proof is the part it left for later — the whole suite when the window said not due. Once the wave is sealed (§ 4), start the full proof — the CONVENTIONS `test:` suite, through the stamped `qa` — with `bash ops/polaris bg run proof-<date> -- bash ops/polaris qa`, and collect it with one `bash ops/polaris bg wait proof-<date>` call with the tool's longest timeout; rc 2 → call it again. It never blocks the next wave: land the next wave while it runs. A red background proof becomes a fix task (authored, carved and landed like any other work) before `finish`.

**Signs of work** (`bash ops/polaris doc PROTOCOL "SIGNS OF WORK"`, which also holds the script snippets): `bash ops/polaris beat <ID> -m "<what>"` (the card you are landing) at least every 10 minutes of work and before any wait. Anything that may take over a minute runs as `bash ops/polaris watch -- <cmd>` (or `bg run <name> -- <cmd>` + one `bg wait <name>` call with the tool's longest timeout; rc 2 → call it again) — never `&`, a background call or a long tool timeout. A script you write prints `POLARIS-BEAT: <what>` after every step, each under a minute. `bg wait` exit 4 (hung, retried, hung again) → `bash ops/polaris release <ID> --to blocked -m "<job> hung: <the ⛔ line>"` and report `parked:`. A subagent never ends its turn with a job still running.

- **The integration lane is shared and lease-serialized — another session may be holding it.**
  integration lane busy → wait; rc 3 with a queued: line means report queued and retry at the next wave boundary
  — `land` and `seal` take the lease for you and print that line when the bounded wait runs out. Never spin on the lease and never ask the human about it; conductor-entered, the `queued:` line verbatim IS your report.
- `land` makes no board write and no evt — a red task on integrate unwinds cleanly with a single `git reset --hard HEAD~1`, nothing uncommitted to lose.
- **Squash conflict is a planning bug** — disjointness failed. `land` already resets integrate's HEAD and kicks the task back itself (`"squash conflict — planning bug"`); write the matching Learned entry so the Planner tightens ownership, then keep landing the rest.
- **Empty diff** → `land` resets and dies; you decide (skip + kickback, or investigate) — never an automatic kickback.
- **Verify lines green** → if `ops/CONVENTIONS.md` sets `uat:`, run it ONCE here on the integrate branch — red means bisect exactly like a red suite. Green → step 4.
- **A verify line red** → `run-verify` has named the offender: `git reset --hard <base>`, re-land the others in order, `bash ops/polaris kickback <ID> -m "<failing output, path:line refs only>"`, skip anything that `depends_on` it, re-run their verify lines, continue.
- **Background proof red** (or a red `uat:`) → find the offender by halving, not by re-testing every land: on a scratch branch from the commit before the wave, re-land the first half of the list (`bash ops/polaris land <ID>` per task, in order), run the suite; recurse into whichever half is red (log₂N suite runs — one commit per task, no merge topology to fight). The fix is a new task that names the offender, and it lands before `finish`.
- **Before ANY kickback or fix task on a red suite, rule out a pre-existing flake.** Re-run the failing test file *in isolation*, and run it against `<base>` with none of the sprint's lands applied. If it is red on base too, or flips to green on a lone re-run, the flake is the repo's — NOT the task's: do not kick back, note it in the Learned log (and, if `ops/CONVENTIONS.md` carries a `flaky:` list, that it matched). Only a failure that is green on base AND reproducible on the merge is the task's to fix. Kicking good work back over someone else's flake is how the gate loses trust.

**Paranoid mode** (suite <2 min): identical, except after EVERY `land` you run that one land's depth-aware check, the same depth decision `qa` makes (a CSS-only land runs no suite; never the whole suite per land) — red identifies itself, `git reset --hard HEAD~1` to drop that one land, kick the task back, and continue the convoy.

## 4. Seal — one of two publish modes (`publish:` in `ops/CONVENTIONS.md`, default `direct`)
Seal always refreshes the sprint report first: once its preconditions pass it (re)generates the
current sprint's report from the wave's task subjects and commits it on `integrate/<date>` as
`docs(sprint-N): report` — expect that commit on EVERY wave, in BOTH modes (no `[<ID>]` suffix, so it
is not a task commit). Then the modes diverge.

### `publish: direct` — the default: seal writes `<base>` locally
```bash
bash ops/polaris seal [<date>]       # default <date> = today. base ← --no-ff merge of
                                      # integrate/<date>, tags sprint/<n>. push: end (the default)
                                      # pushes NOTHING — finish makes the one push; push: wave sends
                                      # base + tag in ONE atomic push if a remote exists.
                                      # Merge conflict → seal aborts and dies; the
                                      # human resolves it — never auto-resolve.
# then, per landed task, on <base>:
bash ops/polaris done <ID>           # review→done · applies map_delta to MAP.md · writes the task's
                                     # surface: rows to ops/SURFACES.tsv (docs(surfaces):, or riding
                                     # docs(map):) · releases lock · removes worktree + feat branch
                                     # (local; origin too under push: wave — under push: end
                                     # nothing was pushed, so there is nothing to delete there) ·
                                     # refuses if not actually landed
bash ops/polaris finish              # the whole gate in one shot, on <base>: it RUNS qa (suite +
                                     # build + board hygiene + env; seconds when the background
                                     # proof already stamped this commit), deletes the merged
                                     # integrate/<date> itself, and then asks the run-level
                                     # question; green, it makes the one push of base + sprint
                                     # tags (push: end). Red or pending here = the sprint is NOT done;
                                     # report it that way. See § 6 for what the exit code licenses.
```
`done` needs no `run-verify` here: `<base>` now holds the very tree § 3's verify lines proved. `done` and `seal` run a content check — they prove each task's files are on `<base>` and re-land any that did not arrive — so never check main's files by hand or copy files across branches.
A rejected `<base>` push (protected branch) prints a by-hand note and suggests `publish: pr`; if
origin keeps rejecting your base pushes, switch modes.

### `publish: pr` — one host PR per wave: the human's merge writes `<base>`, not you
Feat branches were never pushed (`handoff` skips the push in this mode), so the PR is how the wave
reaches origin. `seal` here touches `<base>` on NEITHER side (local or remote).
```bash
bash ops/polaris seal [<date>]       # same preconditions + sprint-report commit, then: pushes ONLY
                                      # integrate/<date> to origin (no base, no tag, no local merge),
                                      # prints the PR-create URL + suggested title `Sprint <n> — <goal>`
                                      # + description, fires notify-gate done. tasks stay in review/,
                                      # locks stay, integrate/<date> stays until --sync.
# v2 (one link per run): seal stages locally, nothing waits for a merge; `polaris sync` (top of triage/next) pulls the merged ship branch.
# → open the printed URL and merge the PR with the host's MERGE-COMMIT strategy — NEVER squash, or
#   the per-task squash commits are lost from <base>. (Non-Bitbucket/unparseable origin: seal prints
#   the source + dest branches instead of a URL — open the PR by hand.)
# legacy v1 flow only (a pushed integrate/<date>) - v2 runs use `polaris sync` at triage instead:
bash ops/polaris seal --sync [<date>]  # clean tree + git pull --ff-only origin <base>; verifies every
                                      # [<ID>] subject is now in <base> (any missing → dies naming them,
                                      # mutates nothing); tags sprint/<n> per clean-history (create, or
                                      # move + compare-and-swap push); deletes integrate/<date> both sides.
# then, per landed task, on <base>: run-verify <ID> · done <ID>  (done's [<ID>]-in-base gate now passes)
bash ops/polaris finish
```
`seal --sync` is pr-mode only — in direct mode it dies (`publish: direct seals locally — nothing to sync`).
**Seal per wave.** A sprint may integrate in several waves — run land → suite → seal each time. The
first seal of sprint `<n>` creates tag `sprint/<n>`; a later seal of the same sprint makes the same
--no-ff merge and MOVES the tag onto it (output logs old → new; the tag pushes compare-and-swap).
`sprint/<n>` always marks the sprint's latest sealed checkpoint — end of sprint = final checkpoint.
Rolling back: `rollback sprint/<n>` reverts the LATEST wave only; earlier waves revert by SHA
(`git revert -m 1 <sha>`). Reusing the integrate branch for a later wave? `land` on `<base>` reuses
today's branch and catches it up itself; `finish` deletes it only once it is merged.

## 5. Sweep and promote
```bash
bash ops/polaris sweep               # orphan locks (no active/review task) + stale active locks (> stale_hours)
bash ops/polaris drift               # board hygiene: overlap · ready gate · cruft · stale refs · dep cycles — fix or Learned-log every finding
```
Orphans: `sweep --fix` removes them. Stale: flag to the human with the release command — NEVER steal silently (a fresh session can take one over with `bash ops/polaris resume <ID>`). Then promote: `bash ops/polaris next --do` does the whole pass under the board lock — every `backlog/` task whose `depends_on` are now all in `done/`, re-verifying its `files_owned` is disjoint from everything still in `ready/` + `active/` before it moves, and holding an overlap in `backlog/` with the reason. Read what it printed: a `held:` line is a planning finding, not a hiccup.

Line 1 of `next --do` can be `tidy`: the layout pass is due. **Top-level?** A board-proven hop — run `bash ops/polaris role TIDY`, run the pass here, then `bash ops/polaris next`. **Conductor-entered?** Put line 1 in your report unedited and let the conductor act: you carry the conductor's `CLAUDE_CODE_SESSION_ID`, so the once-per-session marker your call just set is the run's, and the conductor's own `next` will never print `tidy` again.

**Drain `blocked/`.** Nobody else owns it. `bash ops/polaris status` lists each blocked task with its reason. For each: either regroom it (fix the contract or ownership, then return it to `backlog/` — or `ready/` if it now clears the gate) or, if it needs a human decision, escalate it in your report. A task in `blocked/` sits invisible forever until you do this.

## 6. Close the loop
**`seal` already wrote the burndown row; a lesson is `bash ops/polaris learned -m "…"` (≤3 per wave) — never a hand edit of SPRINT.md.** Both land on the `polaris/board` ref in their own commits, so there is nothing here for you to commit. Run `bash ops/polaris metrics` for the cycle-p50 + kickback numbers — that's what EVOLVE and the Planner calibrate on — and spend your ≤3 bullets on what the Planner should carve differently next time: ownership violations, conflict causes, flaky tests. A wave that taught you nothing gets none.

Then the run-level verdict: `bash ops/polaris finish`. It is the mechanical answer to "is the whole
**run** over?" — nothing in `active/` or `review/`, `ready/` drained per `drain:`, no unmerged
`integrate/<date>`, no orphan locks, clean tree, `qa` green on `<base>` — and it fires the
`notify-gate done` hook itself, exactly once per finished state, so you never call `notify-gate done`
by hand. It replaces the closing `qa` in § 4: `finish` runs `qa` for you, and the suite is stamped
per commit, so a green wave pays seconds. A wave that is not the last one will exit non-zero — that
is not a failed seal, it is the truth about the run.
- **Attended** (a human is in this chat) — **exit 0**: open your closing reply with `# 🎉 Complete!`
  on its own line, then the report below, carrying every `caveat:` line `finish` printed.
  **Non-zero**: no H1, no `🎉` — name the one pending thing and the next command.
  Either way the close says how long the run took and where the time went (`bash ops/polaris
  speed`) and names each task an `approved:` line reported (landed on the plan's yes) and repeats the
  `this run's yes covered:` list `finish` printed; under `publish: pr` it ends with the one
  pull-request link `finish` printed, and nothing follows it.
  (Full shape: `.claude/output-styles/polaris.md` § How a session ends.)
- **Conductor-entered** (you are a subagent) — **you NEVER write the H1.** Nobody reads your reply
  but the conductor, and the run is not over until it says so. Put `finish`'s verdict line in your
  report, unedited, and stop.

## Report (nothing else)
Merged (IDs) · kicked back + why (IDs) · high-risk merged on the plan's yes and a clean review (IDs) · high-risk waiting for or set aside by its review, or not covered (IDs) · suite status on base · newly ready queue · Learned bullets added.
