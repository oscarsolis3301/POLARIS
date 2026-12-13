# CONTRACT AMENDMENT: no-dead-ends § 1 to § 4, from T-471's independent review   (v1 — 2026-12-13)
Amends `ops/contracts/no-dead-ends.md` v1, which stays as written. Where a line here and that file
differ, THIS file wins. Written by the T-471 builder from the reviewer's round 1 on feat/T-471 @
cbeee9b7 (one medium, one low, one test gap), at the conductor's direction. Every printed line below is
exact except `<placeholders>`. Golden: `land-dead-ends` pins all of it.

## 1. The rule "a fix card must land before the seal" is SET ASIDE (§ 2, three review rounds)
Why: each of three review rounds found a new way for the waiting seal to stall a run, with nobody told
what to do: round 1, a fix card that can never land (filed for a later plan, held, blocked, set aside);
round 2, a fix card nobody claimed (a landed card stays in review/, so `next` keeps answering
`integrate` and never names the claim); round 3, a fix card whose builder is gone (a lock that no
longer beats still counted as "being built"). Conductor's decision: take the wait out, not patch it.
- The seal NEVER waits or refuses for a fix card, in any state, with or without `--no-check`. § 2's
  `⛔ seal: fix card … is not landed yet …` line and its rc 1 are gone.
- For every open card — in `backlog/`, `ready/`, `active/`, `review/` (not landed on this wave) or
  `blocked/` — whose `fixes:` names a card landed on this wave, the seal prints one line on stdout and
  goes on; the fix card lands on a later wave like any card:
  `⛔ needs you: fix card <FID> for <ID> is not landed (<where>) — the seal goes on without it; it lands on a later wave (or bash ops/polaris seal --undo <date> -m "why")`
  `<where>` is `in backlog/`, `in ready/, not claimed yet`, `in active/`, `in review/`,
  `in review/, held`, `in review/, set aside by its review` or `in blocked/`.
- After that seal `done` closes the landed cards and `next` names `build <FID>` for a ready fix card.
- A re-land's own inner seal (`POLARIS_SEAL_NOCHECK`) prints none of this: it only puts back what landed.
- § 2's claim cut (a `fixes:` card is cut from the open wave's tip, T-470) is unchanged.
- The waiting rule is left for a card of its own, to be built together with the routing in `next`
  (handover.sh), so that a waiting seal always names who must act next.

## 2. An update always lands the step between the landed version and the tip (§ 1, low)
Why: a tip that did not grow from the landed version went through `git merge --squash`, whose merge
from the old base kept lines only the landed version had, a mix nobody reviewed.
- Every update (gate 2, tip differs) applies `git diff <landed> <tip>` on the wave (three-way), grown
  from it or not; no squash. No difference → § 1's "adds nothing" line.
- A step that does not apply: nothing merged, the wave as it was, the card stays in review/, rc 1:
  `⛔ land refused: <ID> — its current tip <new7> does not apply on top of the landed version <old7> — file a fix card for the rest (fixes: <ID>)`

## 3. The owner's review override answers for the landed version only (§ 1, carried from T-445)
Why: the override skips the gate's tree match, so a later commit could pass on it unread.
- An update of a `risk: high` card, and done's and the seal's net reading a later tip, also need the
  review record's last round to have read exactly the tip's tree. Otherwise the update is refused with
  `review is stale — feat/<ID> changed since round <n> was read`, or `no review yet (round 1 of <N>)`
  when there is no round; the net reads only the landed commit (amend-T-445 § 8's moved line).

## 4. Small readings of the contract as built
- ` (update)` goes before the `[<ID>]` suffix: `<type>(<scope>): <title> (update) [<ID>]`. Why: every
  reader of a landing keys on a subject that ENDS with `[<ID>]`.
- `already done — skipped …` and § 1's `… adds nothing)` are printed with `✅ ` (they extend lines that
  carry it today); the `sync:` lines carry no mark. Why: the same shape as the line each one extends.
- sync prints `sync: closed …` first, then each failed card's own `⛔` lines and its `did not close`
  line. Why: one summary, then each failure next to its reason.
- Two `seal --undo` of one date inside one second: the second waits for the next second's name. Why:
  a kept wave is never overwritten.

## KNOWN LIMITS (no code change here; each becomes its own card)
- A fix card filed as `risk: normal` against a `risk: high` card lands without a review: the fix card's
  own `risk:` decides its gate. The right fix is at filing time (the fix card inherits the high risk),
  in the file that writes cards, not in integrate.sh.
- `seal --undo` can be run by any session that may run `seal`. It only renames a local wave branch not
  yet in the base to `undone/<date>-<epoch>`, never touches the base, never deletes a branch, and
  refuses a wave already in the base.
