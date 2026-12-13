# CONTRACT AMENDMENT: no-dead-ends § 9 and the close's carried fixes (from T-475)   (2026-12-13)
Amends `ops/contracts/no-dead-ends.md` (v1) § 9, `ops/contracts/one-decision.md` § 4 with
`one-decision-amend-T-483.md` § 2, `review-gate-amend-T-453.md` § 6.1 and `review-gate-amend-T-445.md` § 8's
last bullet. Those files are not edited; where a line here differs, THIS file wins. Written by the T-475
builder; the choices in §§ 4-6 were approved by the conductor before the build. Binds `kit/ops/lib/qa.sh`.

## 1. `finish --plan <slug>` — the flag and the plan
- `<slug>` is `[A-Za-z0-9._-]+`; missing or malformed → rc 1, exact:
  `usage: polaris finish [--force] [--no-steps] [--plan <slug>]`
- The close's plan P comes ONLY from `--plan` (replaces § 9's "else the run's bound plan"). A plain
  `finish` is today's, byte for byte, whatever plan the session is bound to: no PR text, today's ship
  rule. Why (review round 1): filling P from the bound plan moved an open shared ship PR to a new branch
  and rewrote its body with every plan's cards.
- A slug with no card in any column and no approval record is refused before anything else, rc 1, exact:
  `⛔ finish: no plan <slug> on the board`. Why: a typo read as a clear board, closed green and created a
  ship branch for nothing.
- With `--plan`, the release steps run are the plan set's and nothing else; an armed run's plan list may
  only narrow that set. Never the session's bound plan. Why: `finish --plan Q` in a session bound to R
  skipped R's open cards in the counts and then ran R's steps, while Q's never ran.
- The run-over checks with `--plan` (building, waiting to land, the needs-you list, queued, blocked, done
  count, the landed check) count only cards whose `plan:` is in the plan set. The other-plans line names
  the plans of open cards in ready/, active/, review/ and blocked/; a card with no `plan:` is not a plan
  and is not named. Why: backlog/ is not open work for a close; a no-plan card has no slug to print.
- The PR text is rewritten whenever P is set; the gh lines print only under `publish: pr` with a remote,
  after the ship step. Why: under `publish: direct` there is no PR to update.
- "Landed" for the PR text = a review/ card whose `[<ID>]` commit is on `<base>` (`landed_sha`).

## 2. Unchanged
- No plan → today's ship rule (an open `ship/*` reused, else `ship/<date>`), byte for byte.
- The tested commit is still what is pushed, by its id, never by name, never with force.

## 3. The landed check reads the landed commit (replaces amend-T-445 § 8's last bullet)
`_fin_landed_gate` reads each done card through `_landed_net` (integrate.sh, unchanged): a `risk: high`
card is judged by the commit it LANDED from (`Landed-from:` trailer); no trailer → nothing to prove. Its ⚠
note is not repeated at the close. Why: a commit added to a branch after its review must never make the
close complain, re-land or count it — the same rule `done` and the seal follow.

## 4. A moved base after this finish's own push
When this finish has already pushed (the base push, or the ship branch), a refusal at a later release
point says, exact:
`⛔ finish: <base> moved after its suite (tested tree <t7>, now <n7>) — the tested commit was pushed; no release step was run; bash ops/polaris finish`
Nothing pushed yet → amend-T-453 § 6.1's line, unchanged. Why: "nothing was pushed" was false there.

## 5. A plan decision whose plan has a record
The line becomes, exact: `decision <DID> — plan <slug> has an approval on record` and, when an open card
of `<slug>` (any column but done/) has no `card` row in the record, `; not covered: <IDs, space-separated, by ID>`.
Why: "already approved" over-promised for a card filed later and not covered. Each plan record's answer
from the landing check (`_fin_rec_ok`) is worked out once per finish (`_fin_rec_prime`) and reused.

## 6. Leftover clean copies
At the start of a close, a `.polaris/clean/qa-<label>-<pid>-<random>` folder is dropped only when it is
older than 120 minutes AND its `<pid>` is gone by the kit's own liveness rule (`_heavy_dead`, workspace.sh:
`ps -W` on msys/cygwin, else `kill -0`). A young folder, a live pid, or a name that does not parse, is
kept. Why: each run now has its own folder, so a killed run's copy is never reused and would pile up; a
close run by another runtime on the same folder (WSL, another msys) may look dead from here, and the age
rule — the heavy slot's — keeps its copy.

## 7. A fresh project
The suite-stamp file is tested before it is read, so a fresh project's close prints nothing on stderr for
it. Why: `< file 2>/dev/null` opens the file before stderr is silenced.

## 8. The PR text says what else the branch carries
`ship/<P>` and the base push carry the one base branch, so every other plan's landed work rides along.
When any `[<ID>]` commit on `<base>` that origin's `<base>` lacks (all of `<base>` without a tracking ref)
belongs to a card whose plan is outside the plan set, the PR text ends with a blank line and, exact:
`This branch also carries landed work of other plans: <slugs, sorted, space-separated>`
Why: the card list names only P's cards; the reader must not think the branch holds only those.
Matching a plan slug is always exact (never a pattern): `a.b` never matches `axb`.

## Executable checks
`finish-plan` (all of the above, a fake gh on PATH) · `pr-one-link` step 6 · `decision-close` case 7 (the
new words).
