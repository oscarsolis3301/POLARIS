# CONTRACT AMENDMENT: one-decision § 5 (the risk-question pattern)   (2026-12-13)
Amends `ops/contracts/one-decision.md` (v5) § 5. That file is not edited; where a line here and § 5
differ, THIS file wins. Written by T-486 at the conductor's direction: decision (a) on the spec
question from feat/T-486 @ 95d21bf2 (the card's own example "Should I drop the old table?" slipped past
the literal `drop table`, and a risk question that slips past is one the away agent picks for by
itself — the harm § 5 exists to prevent), then revised after review round 1 of feat/T-486 @ 3b590e43
(the final pattern; § 3's stop behaviour). Binds every card that uses the § 5 pattern: handover-hook.sh
(T-486) and presence-guard.sh (T-485).

## 1. The pattern — replaces § 5's ERE; the rest of § 5 stands. FINAL, for both hooks
Risk question = the question text matches, case-insensitive, ERE (plain POSIX ERE, no `\b`, bash 3.2 safe):
`(^|[^a-z])(merge|approv|schema|migrat|delet|drop|wipe|truncat|purg|erase|overwrit|rm -rf|database|not null|dependenc|secret|password|token|credential|\.env|api.?key|ssh|private key|production|prod([^a-z]|$)|deploy|publish|release|go live|ship([^a-z]|$)|land([^a-z]|$)|push|force.push|payment|billing|money|refund|charg|invoice|subscri|permission|account|sign.?in|login|auth([^a-z]|$)|authent|authoriz|oauth|sso([^a-z]|$)|2fa|mfa([^a-z]|$))`

Every word is anchored at a word start, as in § 5. Against § 5's pattern:
- `drop table` → `drop` ("drop the old table", "drop the column", "Drop table users").
- `prod`, `auth`, `ship`, `land`, `sso`, `mfa` match only as whole words (followed by a non-letter or
  the end); `production`, `authent`, `authoriz` are word starts. "product", "author", "relationship",
  "landing" do not match.
- Added groups: wiping data (`wipe truncat purg erase overwrit rm -rf database not null`), secrets
  (`\.env api.?key ssh private key`), going live and landing (`go live ship land push`), money
  (`refund charg invoice subscri`), sign-in (`oauth sso 2fa mfa`).

## 2. Known limits (pinned in `ops/tests/stop-risk`)
- **Known misses, on purpose:** `table`, `column`, `price`, `reset` and `remov` are NOT in the pattern:
  they would park ordinary screen questions ("Should the table have borders?", "Two columns or three?",
  "Reset the form after submit?", "Remove the tooltip?") in every product repo. So a column rename or a
  price change asked without another risk word is judged an ordinary question.
- **False catches, accepted:** a risk word at a word start inside an ordinary word, e.g. `drop` in
  "dropdown", `push` in "push notification". They fail safe: the question is parked as a decision for
  the owner, never picked for.

## 3. The Stop hook's answer (handover-hook.sh) — what § 5's "gets the same text" means there
- Ordinary ladder, away, a closing risk question that is not an approval question: `block:risk` with
  the § 5 text plus ` Work left - next says <line 1>; do it.`, on EVERY stop, stop_hook_active included,
  exactly as away.md § 3's `block:away` (the harness's cap of consecutive blocks is the backstop).
- Armed rung (`_hh_run`): the same text, plus ` Work left — next says <line 1>; do it.` and the rung's
  usual pulse hint and review addition. A risk block counts in `run-blocks` like every other block: the
  third identical block lets go as `allow:stalled` and alerts the owner (walk-away § 4.2, unchanged).
  A decision properly opened is kept quiet by pulse (§ 4), not by this hook.
- An approval question keeps the approve-once § 6 amendment text; any other question keeps today's text.

## 4. Executable check
`stop-risk` pins both directions of § 1, the limits of § 2, and § 3 in both rungs (repeat stops, the
armed stall on the third risk block, and the armed rung's review route, own review, wait and finish
with a risk question).
