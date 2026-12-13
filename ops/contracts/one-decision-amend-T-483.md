# CONTRACT AMENDMENT: one-decision § 4 (finish)   (2026-12-13)
Amends `ops/contracts/one-decision.md` (v5) § 4, the `finish` bullet. That file is not edited; where a line
here and § 4 differ, THIS file wins. Written by T-483 at the conductor's direction after review round 1 of
feat/T-483 @ 1b8707b3. Binds the close (`kit/ops/lib/qa.sh`, `_fin_decisions`, `_fin_run_plans`).

## 1. The close always prints the full line — never a bare `go`
Why: § 2's go word answers only as the first thing typed after the decision opened AND as the direct reply
to the message that printed its answer-by-typing line; a `go` typed after reading the close meets neither,
so the close would tell the owner to type a word the kit then refuses.
- Every open `plan` decision prints `type in this chat: POLARIS decision <DID> for plan <slug>: go`, also
  when it is the only open plan decision. (A `choice` keeps `POLARIS decision <DID>: <key1>`.)
- A decision opened in another session (known only when `CLAUDE_CODE_SESSION_ID` is a valid id; with
  none, every decision is treated as this session's) prints instead, exact, two lines:
  `⛔ needs you: decision <DID> — <question> — opened in another session; in a new chat first: bash ops/polaris defer --ask --reopen <DID>`
  `   then type the answer line that command prints — the decision gets a new id there`
  Why: `--reopen` makes a new `<DID>`, so the old id's line would answer nothing.
- The relayed line (the newest `relay` row) follows either shape, unchanged.

## 2. "Already approved on record" and the covered list ask the landing check
Why: the close must never say more than the landing check accepts. A plan's record counts as approved —
for `decision <DID> — plan <slug> is already approved on record` and for `this run's yes covered:` — only
when `_plan_record_covers` (ownership.sh, the reader `plan_covers` uses) accepts it: asked in a subshell
over a throwaway copy of the record with one `card` row added for a probe card, so the answer depends on
the record alone and the real record is never touched. The close keeps no list of source words of its own:
whichever sources the landing check accepts (plan, auto, hand, and `typed` once § 3 lands there), the close
agrees. An empty or unreadable file → not approved (the close says less, never more).

## 3. Printed text is cleaned
Question, option, relay words and relay origin are printed with every control character removed (an ESC
or CR in a hand-written file must not redraw a line). Why: the close is read in a terminal.

## 4. Executable check
`decision-close` pins § 1 (one and two open plan decisions, another session), § 2 as a rule — for one
record of each source (plan, auto, hand, typed), `agree: yes` when the close's "approved" and `plan_covers`
on a high-risk card of that plan say the same — and § 3; plus finish's own exit code and closing line with
an empty approvals file and a malformed decision file.
