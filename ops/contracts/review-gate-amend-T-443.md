# CONTRACT AMENDMENT: review-gate, from T-443's independent review   (v1 — 2026-12-12)
Amends `ops/contracts/review-gate.md` v1 (which stays as written). Where a line here and that file
differ, THIS file wins. Written by the T-443 builder from the reviewer's findings of feat/T-443 @
d011777c (one high, one medium, three low), at the conductor's direction. The cards that call the
review lib, and the review guard hook (review-gate.md § 12), read this file: every printed line below
is exact.

## 1. The reviewed tree is the tree the reviewer read (high)
review-gate.md § 1 defines a round's `<tree>` as "the tree of the card the reviewer read". The lib
used to stamp the branch's tree at the moment the verdict was written, so a commit the builder made
while the reviewer was reading would be stamped as reviewed. Now:
- `audit <ID> --review --show` prints, right after its `tree:` line, ONE more line holding the full
  tree id (40 or 64 hex), or `-` when `feat/<ID>` is gone:
  `tree-id: <full tree id>`
- Every recording call (anything but `--show`) MUST carry `--tree <full tree id>`, the value the
  reviewer's `--show` printed. Usage errors (`die`, nothing written): `--tree` missing ·
  `--tree` not 40 or 64 lowercase hex · `--tree` given twice · `--tree` together with `--show`.
- After refusal 4 (§ 3.3, `feat/<ID>` is gone) and before the "not an open finding" usage error, a
  new refusal, inside the board mutex, writing nothing, one `⛔` line on stderr, rc 1, when `<tree>`
  is not the tree of the card now (`<t7>` = the first 7 of `--tree`, `<u7>` = of the tree now):
  `⛔ review refused: <ID> changed since you read it (<t7> → <u7>) — read it again, then record with the new tree`
- The round row's `<tree>` is the `--tree` value (equal, by the refusal, to the tree of the card).
  A commit after that makes the gate say `review is stale …` (§ 4 reason 6), as before.
- Usage line (printed after each usage error), exact:
  `usage: polaris audit <ID> --review --show | --tree <tree> --clean [--fixed <FID>]… [--withdraw <FID>… -m "<why>"] [--finding "low|<where>|<text>"]… | --tree <tree> --finding "<severity>|<where>|<text>"… [--fixed <FID>]… [--open <FID>]… [--withdraw <FID>… -m "<why>"]`
- The full check order of `audit --review` is now: flag-syntax usage errors (`--tree` missing among
  them) · refusal 1 · inside the mutex: refusal 2 · an unreadable record dies
  `review record unreadable — fail closed` · refusal 3 · refusal 4 · the `--tree` refusal above ·
  a `--fixed`/`--open`/`--withdraw` FID that is not an open finding (usage error) · refusal 5 ·
  refusal 6.

## 2. Only the owner's hand entry overrides the review (medium)
review-gate.md § 4 reason 1 reads: an `approved:` entry with scope `review`. Narrowed: only a HAND
entry counts — `approved_entries` prints it as exactly `review|-` (plan field `-`, the shape
`approve <ID> review -m "…"` writes). A plan-stamped entry (`review — <who>, <date>: plan <slug>: …`,
which an `ask` rule scoped `review` could put there) does NOT override: the gate goes on to reasons
2-6.

## 3. The `withdrawn` mark (low)
A reviewer may take back a finding it now judges wrong — the only other exits were a `--fixed` whose
negative-control note cannot honestly exist, or the owner's override.
- Flag: `audit <ID> --review --tree <tree> --withdraw <FID> [--withdraw <FID>]… -m "<why>"`, alone or
  beside the other recording flags. It is a flag on `audit`, no new command. `-m` is required with
  `--withdraw` and refused without it; `<why>` has TAB/CR/LF turned to one space and is cut to 200
  chars; blank → usage error. A FID named twice across `--fixed`, `--open` and `--withdraw` is a usage
  error. It passes every refusal the other recording flags pass, the `--tree` rule included, and its
  FID must be an open finding of the card.
- Record row (review-gate.md § 1 `mark` row, a new state):
  `mark<TAB><FID><TAB><n><TAB>withdrawn <why>`
  Readers: a `withdrawn` state with an empty `<why>` makes the record UNREADABLE. A withdrawn
  finding is not open: it does not block (§ 4 reason 5), it is not in `_RV_OPEN`/`_RV_LOW`, it counts
  as re-checked for refusal 5, and `_review_lows`/`_review_file_lows` never list or file it.
- `--show` lists it, in place of the usual finding line:
  `- <FID> <severity> withdrawn <where> — <text> — withdrawn: <why>`
- Refusal 5's printed line is unchanged (it still names `--fixed` and `--open`).

## 4. Negative-control notes are read only under `## Notes` (low)
Refusal 6 (review-gate.md § 3.3) looks for `negative control: <FID>` (no id character after the FID:
`R1-1` is not `R1-10`) only on lines that start with `- `, that are BELOW the card body's first
`## Notes` heading (to the end of the file — `note` appends there), and that do not start with `- ⛔`.
A card with no `## Notes` heading has no notes. The `open` verdict (§ 3.4) appends a `## Notes`
heading to the card before its `- ⛔ review round …` lines when the card has none, so the builder's
`note` lines land under it.

## 5. Other reader and filing rules
- A record whose line 1 starts with a UTF-8 byte-order mark is UNREADABLE (no writer emits one).
- `_review_file_lows` (review-gate.md § 6): the title's `<text cut to 80>` has every `#` replaced by
  `No.` (a ` #` would read as a comment); `files_owned` takes `<where>` with every trailing
  `:<digit…>` part removed (`src/a:3`, `src/a:3-9` and `src/a:3:5` all give `src/a`). Its printed line
  stays `<ID><TAB><FID><TAB><where><TAB><text><TAB><T-ID>`.

## Executable checks
`review-record` (T-443) pins every line above: a recording with the tree `--show` printed is
written; after a commit to the branch, a recording with the old tree is refused and the board ref and
record stay unmoved; a plan-stamped `review` entry does not override and a hand entry does; a
byte-order mark fails closed; a note above `## Notes` is no note; `--withdraw` clears a round and is
shown and never filed; set-aside after three rounds; a filed card's title and files_owned.
