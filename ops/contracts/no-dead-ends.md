# CONTRACT: no-dead-ends — the board's dead ends removed            (v1 — 2026-12-13)
Owned by the Planner. Builders code against this and never invent beyond it.
Append-only once any dependent task is claimed: breaking changes = new `## v2` section + a migration task.
Plan slug: `no-dead-ends` (POLARIS 7.4.0, wave 4). Evidence: `docs/spikes/fast-runs.md` part 4 and
part 5, and dead ends hit during the 7.4.0 run itself. Builds on `approve-once.md`, `review-gate.md`
(with their amendments) and `faster-lanes.md`; changes nothing they pin unless a section says so.

## Purpose
Every place a run stopped and needed a person or a hand fix — landing an older version, a fix card
that could not land, a wave that could not be undone, one plan blocking another, cards that would
not close, a refusal on an unclaimed card — gets a command path that carries on by itself.

## § 0 Rules for every card of this plan
- Kit source is under `kit/`. Never edit the installed copy under `ops/lib/`, `ops/hooks/`,
  `ops/roles/`, `ops/*.md`, `ops/polaris` or `.claude/` (RULES forbids it).
- No new top-level command, nothing added to `_NARROW_VERBS`, no new settings key. New behaviour is a
  flag or a check on a command that already exists. `log --plan` is NOT added: § 16's `note --plan`
  is the plan-fact command.
- Every new shell function is `_`-prefixed; no markdown heading changes in a kit file.
- Every printed line here is exact except `<placeholders>`. `<x7>` = the first 7 characters of a sha.
- A card owns every golden that pins a line it changes; a re-pinned golden's `.cmd` header says
  `# 7.4.0 no-dead-ends: <what changed>`. Each card's own new golden is its alone.
- First minutes and you need a file the card does not own → stop, hand back `NEEDS PATH <path>`.
- `verify:` lines unquoted; no card that adds an `ops/RULES.tsv` row puts `rules-health` in `verify:`.
- This repo is public: examples say "a project", never a name, host or incident.

## § 1 Landing compares with the card's current tip (T-471, integrate.sh `cmd_land`)
The landed version of `<ID>` = the `Landed-from:` trailer of the newest commit whose subject carries
`[<ID>]` (on the wave branch for gate 2, in `$BASE` for gate 1).
- Gate 2 (on this wave), trailer equals the current `feat/<ID>` tip: today's line, unchanged.
- Gate 2, tip differs and the squash brings changes: print
  `landed an older version of <ID> (<old7>) — landing its current tip <new7> on top`, then land as
  usual: the commit message is the card's usual message with ` (update)` added to its first line, and
  `Landed-from: <new tip>`; then today's `landed <ID> on <br> — <subject>` line.
- Gate 2, tip differs, no changes: `already landed — skipped (<ID> is on <br>; its current tip <new7> adds nothing)` rc 0.
- Gate 1 (in `$BASE`), tip differs: today's line, then
  `   feat/<ID> moved since it landed (<old7> → <new7>) — file a fix card for the rest (fixes: <ID>)` rc 0.
- No trailer found → today's behaviour.

## § 2 A fix card on an open wave (T-470 claim cut, T-471 seal)
- New optional frontmatter list `fixes: [<ID>, …]`: the cards this card fixes. A fix card needs no
  `depends_on` on them.
- Claim (the cut decision in core.sh, beside the owned-path rule): a card whose `fixes:` names a card
  landed on the open wave is cut from that wave's tip and recorded in `branch.feat/<ID>.polaris-cut`
  exactly as an owned-path cut is today.
- Seal refuses (rc 1, nothing merged) while an open card (backlog, ready, active, or review and not
  landed on this wave) has `fixes:` naming a card landed on this wave; `--no-check` does not waive it:
  `⛔ seal: fix card <FID> for <ID> is not landed yet — land it first; it lands on this same wave`
- The fix card lands on the same open wave like any card; no new seal is needed for it.

## § 3 Undo a wave (T-471, `seal --undo`)
`seal --undo <date> -m "<why>"` — primary checkout, under the integration lease, like `seal`.
- No branch `integrate/<date>` → `⛔ seal --undo: no wave integrate/<date>` rc 1.
- `integrate/<date>` already in `$BASE` history →
  `⛔ seal --undo: wave <date> is already in <BASE> — undo it with a revert on <BASE>, never here` rc 1.
- Missing `-m` → die `seal --undo needs -m "why" — the reason goes on the record`.
- Otherwise: checks out `$BASE` if the wave is checked out, renames `integrate/<date>` to
  `undone/<date>-<epoch>` (kept, never deleted), records event `undo` with the why, and prints
  `✅ wave <date> undone — kept as undone/<date>-<epoch>; back to waiting to land: <IDs, space-separated, or none>`
  The listed cards are the review/ cards that were landed on it; they stay in review/ and their next
  land opens a fresh wave.

## § 4 Cards close themselves (T-471, `done`, `sync`)
- `done <ID>` on a card in `done/`: `already done — skipped (<ID> is in done/)` rc 0, nothing written.
- `sync`, after it fast-forwards `$BASE`: for each review/ card whose `[<ID>]` subject is in `$BASE`
  history, in ID order, runs `done <ID>`. When at least one closed:
  `sync: closed <n> landed card(s): <IDs>`; for each that failed (its own ⛔ printed first):
  `sync: <ID> did not close — bash ops/polaris done <ID> says why`. sync's rc is unchanged by these.

## § 5 grant and amend take a ready card (T-472 grant, T-471 amend)
Both accept a card in `ready/` (unclaimed) as well as today's columns; disjointness checks exclude the
card itself. Refusal lines become exactly:
- grant: `<ID> is not in ready/ or active/ (state: <col>) — grant amends ready or CLAIMED work only; anything else is a Planner edit`
- amend: `<ID> is not in ready/, active/ or review/ (state: <col>) — amend corrects a ready or CLAIMED task's acceptance list; anything else is a Planner edit`

## § 6 One approved plan, several slugs (T-470 helper, T-472 approve, T-473 drain)
- `_plan_set <slug>` (presence.sh, beside the record helpers): every slug S whose record
  (`ops/board/approvals/<S>.tsv`, valid per approve-once § 1) has an `approved` row with the same
  `<epoch>` and `<source>` fields as `<slug>`'s, one per line, LC_ALL=C sorted, `<slug>` included. No
  valid record for `<slug>` → prints nothing, rc 1.
- `approve --plan <slug>` lands or lifts held cards only of `plan: <slug>`, never of another slug.
  When the run's current plan P has a valid record and `<slug>` is in `_plan_set P`, the run's plan
  stays P and it prints `   <slug> joins this run's plan (<_plan_set P, space-separated>) — drain: plan takes its cards`;
  otherwise today's line `   this run's plan is now <slug> — drain: plan takes its cards`.
- `drain: plan` (handover.sh): a card belongs to this run when its `plan:` is in `_plan_set` of the
  run's plan (the run's plan alone when the set is empty). Applies to picking, promoting and the
  foreign note alike.

## § 7 The next approved plan starts while the first waits for its PR (T-473, `next_promote`)
Under `drain: plan` and `publish: pr`: when no card of the run's plan set is in backlog/, ready/ or
active/, and every one in review/ is landed on a sealed wave (only the PR merge is left), the run's
plan becomes the approved plan with the oldest `approved` epoch that is not in the set and has a card
in backlog/ (the same run-plan write `approve --plan` makes), and promotion goes on with it. Note:
`   next plan: <slug> starts while <set, space-separated> wait for the PR`

## § 8 The anchor names CONDUCTOR for a subagent's lock (T-473, `next_brief`)
`next --brief`: a live lock of this session on an active card whose builder record (review-gate § 12.2)
carries an agent id ⇒ role `CONDUCTOR`, not `BUILDER`. No agent id, or no record → today's answer.

## § 9 One ship branch and one PR text per plan; `finish --plan` (T-475, qa.sh `cmd_finish`)
- `finish --plan <slug>` (new flag). The close's plan P = the flag, else the run's bound plan, else none.
- Under `publish: pr` with P set: the ship branch is `ship/<P>`; only `origin/ship/<P>` is reused,
  never another `ship/*`. P unset → today's behaviour.
- With `--plan`, the run-over checks count only cards whose plan is in `_plan_set P` (P alone when the
  set is empty); other plans' open cards, when any, print one line:
  `   other plans still open (not this close): <slugs, space-separated>`
- The living PR text `.polaris/pr/<P>.md`, rewritten on every finish with P set: line 1 `# <P>`, a
  blank line, `## Cards`, then one `- <ID> <title>` per card of the plan set in done/ or landed, by ID.
  If `gh auth status` succeeds and `gh pr view ship/<P>` finds an open PR, finish runs
  `gh pr edit ship/<P> --body-file .polaris/pr/<P>.md` and prints `ship: PR text updated from .polaris/pr/<P>.md`;
  otherwise `ship: PR text for this plan is in .polaris/pr/<P>.md (gh could not update the PR)`.
  A failed gh call never fails finish. The compare link's title is `<P>` in place of the date.

## § 10 Test-map rows carry their command and can be removed (T-476, drift.sh `cmd_surfaces`)
- `surfaces --scaffold --apply` writes each row with its derived command in the `cmd` column, never `-`.
- `surfaces --remove <surface-glob> -m "<why>"` removes every row whose surface column equals the
  glob, committed the way `done` commits its rows; primary checkout only.
  Done: `✅ surfaces: removed <n> row(s) for <glob>` · none: `⛔ surfaces --remove: no row for <glob>` rc 1 ·
  from a worktree or feat branch: `⛔ surfaces --remove runs from the primary checkout` rc 1 ·
  no `-m`: die `surfaces --remove needs -m "why"`.
- `surfaces` health adds, per row whose cmd is `-` while `test_select:` is unset:
  `   advisory: SURFACES: <glob> has no command and test_select: is unset — give the row cmd: or remove it (surfaces --remove)`

## § 11 The leftover-branch finding says when nothing is lost (T-476, drift § 3)
A done card's `feat/<ID>` that is not tip-landed, but whose every commit's patch is already in `$BASE`
(`git cherry $BASE feat/<ID>` prints only `-` lines), is the finding
`CRUFT: feat/<ID> carries commits not in <BASE>, but every change on it is already in <BASE> (same patches) — nothing to inspect: git branch -D feat/<ID>`
in place of `CRUFT diverged`. A real divergence keeps today's line.

## § 12 Rules health reads the worktree's own file (T-476, drift.sh `cmd_rules`)
`rules` run inside a linked worktree whose tree has `ops/RULES.tsv` health-checks that file and prints
first `rules: reading this worktree's ops/RULES.tsv`. Enforcement — the guard, `check_rules`,
`verify`, `handoff`, `land` — keeps reading the primary's file, unchanged.

## § 13 Review mark and Notes (T-477, review.sh)
- `audit <ID> --review --show` also writes `<primary>/.polaris/reviewing/<ID>`, one line
  `<epoch><TAB><the tree id it printed>` (the being-reviewed mark of T-448's amendment), best effort;
  its output is unchanged.
- `_review_nc` reads the LAST `## Notes` section of the card.

## § 14 The approval record's two low findings (T-474, author.sh)
- No `#spent` line is written when the call's cards were all refused by `new`'s checks 2 to 5, or were
  follow-ups of an already-bound plan.
- A session mark whose epoch is more than 300 seconds ahead of now is no mark (fail closed).

## § 15 `new` assigns ids to placeholders (T-474)
An `id:` of `XXX-000`, `TBD`, `new`, `NEW`, `T-` followed by only zeros, or `T-` followed by no digit
at all is blank: `new` assigns the next id. Any other non-`T-<number>` id is refused as today.

## § 16 A note-only card for a plan fact (T-474 `new`, T-472 `note --plan`)
- A draft with `type: note`, a `plan:`, and an empty `files_owned:` is accepted (no points, risk or
  contract needed) and filed straight to `done/` in the same board commit; it is never claimable.
  Its line: `<ID> done — a note for plan <slug>`.
- `note --plan <slug> -m "<fact>"`: files such a card (title = the fact cut to 100 characters, `## Why`
  = the whole fact) through `new`, printing `new`'s line. `note <ID> -m` is unchanged.

## § 17 Plain ASCII PowerShell, stale wording (T-480)
- Every tracked `kit/**/*.ps1` holds only ASCII bytes (today `kit/ops/hooks/awake-press.ps1` has 4
  lines that do not); new golden `ps1-ascii` checks all of them.
- `kit/ops/roles/TIDY.md` line ~87: `until the rc is not 2` becomes one `bg wait test` call with the
  tool's longest timeout, called again on rc 2. `ops/CONVENTIONS.md` line ~56: `chunked \`bg wait\``
  becomes `one \`bg wait\` call`.

## § 18 Help text (T-472, kit/ops/polaris)
The `bg wait` help line says `default 540 — the tool cap less a margin` in place of
`default 300 — half the cap`; usages gain `seal --undo <date> -m "why"`, `finish [--plan <slug>]`,
`surfaces --remove <glob> -m "why"`, `note --plan <slug> -m "<fact>"`; grant's text says ready or
claimed. No dispatch arm is added.

## § 19 The picture check uses the card's own base (T-478, visual.sh); reap ignores ended jobs (T-479, bgwatch.sh)
- The picture check diffs `feat/<ID>` against its recorded cut point (`branch.feat/<ID>.polaris-cut`)
  when present, else `merge-base(feat/<ID>, $BASE)` — never `$BASE...HEAD` of a wave with siblings.
  Its printed lines are unchanged.
- Reap (and `reap --dry-run`) never proposes or kills a job whose record shows it ended (an `rc` file,
  or an `end` file). Printed lines are unchanged.

## Executable checks
| Card | Own new golden | Re-pinned / surface goldens it owns |
|---|---|---|
| T-470 | `fix-and-plan-set` | `wave-fix-claim` |
| T-471 | `land-dead-ends` | `landed-content` |
| T-472 | `plan-set-approve` | `cli-help`, `builder-cmds`, `away-yes` |
| T-473 | `drain-plan-set` | `drain-default`, `request-scope` |
| T-474 | `new-note-card` | `new-task` (surface), `approve-once-record` |
| T-475 | `finish-plan` | `pr-one-link` |
| T-476 | `drift-dead-ends` | `drift-deps`, `qa-stamp`, `surfaces-scaffold` |
| T-477 | `review-mark` | `review-record` |
| T-478 | `shots-base` | `shots-gallery` (surface) |
| T-479 | `reap-ended` | `bg-budget` (surface), `reap` |
| T-480 | `ps1-ascii` | — |

## Security acceptance (every risk: high card of this plan)
- Nothing here lands, lifts or approves a card that today's gates would refuse: plan_covers, the
  review gate, ownership and rules run unchanged. `approve --plan` never acts on another slug's cards.
- `seal --undo` never deletes a branch and never touches `$BASE`; `surfaces --remove` writes only
  `ops/SURFACES.tsv` rows matching the glob exactly; § 12 changes no enforcement.
- No command added to pre-approval; no text read from a card, record or PR is executed.

## Changelog
- v1 2026-12-13: created for T-470 – T-480 (plan `no-dead-ends`, 7.4.0 wave 4).
