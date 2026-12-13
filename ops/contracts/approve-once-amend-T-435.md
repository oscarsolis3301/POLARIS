# ops/contracts/approve-once-amend-T-435.md
# CONTRACT AMENDMENT: approve-once § 3 — section 3 amendment (review round 1)        (2026-12-12)
Amends `ops/contracts/approve-once.md` § 3 (plan_covers / ask_approval_covers, ownership.sh). Written by
T-435 after the independent review of feat/T-435 @ b5d8db78 (round 1: two Highs). Where this file and
approve-once.md § 3 disagree, this file wins. approve-once.md itself is not edited here (another card
appends to it).

## 1. A held card never reaches the record
§ 3 said "`held:` is NOT read". Replaced: for a card with `held: yes`, `plan_covers` and
`ask_approval_covers` do NOT consult the plan record; only `approved:` entries stamped on the card
count. So a plan's approval (recorded first time or again) never lifts a deliberate hold, as § 2.2 and
§ 4 require, and the callers that treat a held card as landable when it has an entry AND plan_covers
rc 0 (builder.sh, handover.sh, qa.sh) need no change. A stamped `merge` from
`approve <ID> merge -m "why"` still lifts the hold, as today.

## 2. The record covers an `ask` path only where an `ask` rule meets it
§ 3 said a listed card is "approved for every `ask` scope its `files_owned` meet". Narrowed: after its
stamped entries fail, `ask_approval_covers <path> <ID>` accepts through the record only when ALL hold:
the card is listed in its plan's record (§ 1 of approve-once.md, and not held); an `ask` rule's scope
meets `<path>` (the path under the scope, or — drift's `files_owned` patterns — the scope under the
pattern); and `<path>` is inside the card's `files_owned`. The record is read lazily: never when a
stamped entry already covers the path.

## 3. The stale-tests gate is never exempted by the record
`check_freshness` (the SURFACES stale-tests gate) is exempted only by `approved:` entries stamped on
the card — never by the plan record, whether or not an `ask` rule also matches the path. A listed card
that changes a mapped surface and not its tests still gets `⛔ SURFACES stale`.

## 4. Record reading, tightened (fail closed)
- Line 1's `<words>` field must be non-empty; its date must be `YYYY-MM-DD` with month 01-12, day 01-31.
- A `card` row counts only with at least 4 fields; `<ID>` compares as a string (`1e2` is not `100`).
- A byte-order mark before line 1 makes line 1 malformed: no record. A missing final newline and a CR
  on any line (line 1 included) are accepted.
