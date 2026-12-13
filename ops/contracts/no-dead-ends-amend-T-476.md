# CONTRACT AMENDMENT: no-dead-ends § 10 to § 12, from T-476's independent review   (v1 — 2026-12-13)
Amends `ops/contracts/no-dead-ends.md` v1, which stays as written. Where a line here and that file
differ, THIS file wins. Written by the T-476 builder from the reviewer's findings on feat/T-476 @
7f1fa922 (one high, one medium, five low; the seventh, the RULES.tsv message, belongs to the card that
owns that file), at the conductor's direction. Every printed line below is exact except `<placeholders>`.
Golden: `drift-dead-ends` pins all of it; `surfaces-scaffold` case 6 pins § 6.

## 1. `surfaces --remove` never changes the answer for a card in flight (high)
The stale-tests gate (`check_freshness`, run by verify, handoff, audit and land) reads the PRIMARY's
ops/SURFACES.tsv. A removal therefore switched the gate off at once for every claimed card, so a
builder whose verify failed on unmoved tests could remove the row from the primary and pass.
a. **No removal while any task lock exists.** Inside the board mutex, and once more right before the
   commit (a claim takes its lock before the mutex), any directory under the board's lock dir
   (`$GCD/polaris-locks/<ID>`; dot dirs — the mutex, the integration lease — are not task locks)
   refuses, rc 1, nothing written, no event:
   `⛔ surfaces --remove: cards in flight (<IDs, space-separated>) — a row is removed only between cards, when no task is claimed; nothing written — release or land those cards, or bash ops/polaris sweep --fix for a lock with no card`
   Any lock counts, live beat or not: an orphan lock is `sweep --fix`'s to clear, never a way through.
   Limit: task locks are per machine (`$GCD/polaris-locks`), so a card claimed on ANOTHER machine does
   not block a removal here.
b. **Every removal stays visible until the run's close.** `drift` prints one line per removal COMMIT
   on `<BASE>` — subject `docs(surfaces): remove <glob>` — since the commit named by field 1 of
   `.polaris/finish-stamp` (`git log <stamp sha>..<BASE>`, oldest first). No stamp, a field 1 that is
   not hex, or a commit git does not know → every such commit on `<BASE>`. Keyed on commits, never on
   clocks or the working EVENTS file: a forged stamp time, a clock set back, a slow machine's events or
   a deleted EVENTS line hide nothing; only rewriting `<BASE>` would. `<glob>` is from the subject,
   `<who>` from the `Removed-by:` line, `<when>` the author date in UTC, `<why>` the `Why:` lines joined
   by single spaces. When there is nothing to show this costs ONE `git log` (a second only for an
   unknown stamp commit). The `surfaces-remove` board event is still written, for the log; drift does
   not read it.
   `   advisory: SURFACES REMOVED: <glob> by <who> at <YYYY-MM-DD HH:MM> UTC — <why> (its stale-tests gate is off until a row maps it again)`
   It is an ADVISORY (printed, never counted, never red), not a finding. Reason: a counted finding
   reds `qa`, `finish` runs `qa`, so `finish` could never pass, the stamp would never move, and the
   window "since the last finish" would never close — a new dead end. `<why>` is the event note's,
   one line.
   Where the close shows it: `qa` (kit/ops/lib/qa.sh `cmd_qa`, the drift step) prints drift's `⚠`
   findings and passes on only the `advisory: (MAP|LEARNED):` lines; `finish` inherits that through
   `cmd_qa`. So today this advisory is printed by `drift` but does NOT reach the close report. To carry
   it there, kit/ops/lib/qa.sh must pass on `advisory: SURFACES REMOVED:` too (beside the MAP and
   LEARNED grep in `cmd_qa`), or `cmd_finish` must turn it into a `caveat:` line. Not this card's file.
c. **Uncommitted edits to ops/SURFACES.tsv are refused** (kept from round 1), so the commit holds
   exactly the removal:
   `⛔ surfaces --remove: ops/SURFACES.tsv has uncommitted changes — commit or drop them first`
d. **The remaining limit.** An agent that releases its card, removes the row and claims again has
   dodged the gate for that card. The price: a `docs(surfaces): remove <glob>` commit on the base
   branch under its name with the reason, a `surfaces-remove` board event, and the § 1b line in every
   `drift` until the next finish. Nothing here stops it; everything here shows it.

## 2. A branch still checked out in a worktree keeps CRUFT diverged (medium)
The § 11 finding (`… every change on it is already in <BASE> (same patches) — nothing to inspect: git
branch -D feat/<ID>`) is printed only when `feat/<ID>` is not checked out in any worktree
(`git worktree list --porcelain`, `branch refs/heads/feat/<ID>`). A checked-out one may hold
uncommitted work, and `git branch -D` on it fails; it keeps today's `CRUFT diverged` line.

## 3. Cost of the § 11 proof (low)
`$BASE^{tree}` and the worktree list are read once per `drift`, and only when a done card's branch is
not tip-landed. Per branch, `git merge-tree --write-tree <BASE> feat/<ID>` runs first; `git cherry`
runs only when that merge changes nothing (its tree equals `$BASE^{tree}`). Both proofs are still
required; any error keeps `CRUFT diverged`.

## 4. `rules` in a worktree with no ops/RULES.tsv (low)
In a linked worktree whose tree has no ops/RULES.tsv, `rules` prints first
`rules: this worktree has no ops/RULES.tsv — reading the primary checkout's ops/RULES.tsv`
and health-checks the primary's file. In the primary checkout nothing extra is printed. Enforcement
is unchanged (no-dead-ends § 12).

## 5. `surfaces --remove` runs on the base branch; the why is kept verbatim (low)
- Check order: usage (`usage: polaris surfaces --remove <glob> -m "why"` for a missing or second
  glob) · `surfaces --remove needs -m "why"` (missing or empty) · a worktree or a feat/* branch:
  `⛔ surfaces --remove runs from the primary checkout` · any other branch than `<BASE>`:
  `⛔ surfaces --remove runs on <BASE> — the primary checkout is on <branch>` · no map or no row:
  `⛔ surfaces --remove: no row for <glob>` · uncommitted map (§ 1c) · then inside the mutex: in-flight
  (§ 1a) · no row · in-flight again · write and commit.
- The commit is made with `--cleanup=verbatim`: a reason line that begins with `#`, and every line of
  a multi-line reason, survive in the body (`Why: <why>`, `Removed-by: <who>`, `Removed rows:`, the rows).
- The board event's note is `<glob> — <why>` with newlines, tabs and CRs turned into spaces.
- A failed commit restores the file and dies
  `surfaces --remove: the commit failed — ops/SURFACES.tsv restored, nothing removed`.

## 6. A proposed row with no command is a counted skip (low)
`surfaces --scaffold` and `--scaffold --apply` render a proposal ROW whose cmd is empty or `-` as
`   ⚠ skipped: <surface> — no command derived (a row is never written with cmd -)`
and count it in the skip tally (`<n> row(s) proposed · <s> skipped`); `surfaces_apply` never writes
it, so `<n> row(s) written` counts only rows that carry a command.

## 7. The close prints the removals (medium, review round 2 — decided and done)
The removal commit moves HEAD, so the next successful `finish` writes a stamp past it and § 1b's window
closes; before this, `qa` passed on only `advisory: (MAP|LEARNED):` lines and `finish` runs `qa` quietly,
so a removal could be stamped past without ever appearing in a close. Now (kit/ops/lib/qa.sh, granted
for exactly this):
- `cmd_qa` passes on drift's lines matching `^   advisory: (MAP|LEARNED|SURFACES REMOVED): `.
- `cmd_finish`'s quiet qa passes on, beside its `suite: ` · `check: ` · `re-run alone: ` ·
  `tested: tree ` lines, every `   advisory: SURFACES REMOVED: …` line (the § 1b text, unchanged),
  printed before the finish writes its stamp. A second finish prints none (the stamp names a commit
  that already holds the removal). Nothing else in qa.sh changed.
Golden: `drift-dead-ends` § 7 — remove, finish (the line is in the close's output), finish again (none).
