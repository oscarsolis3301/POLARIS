# CONTRACT AMENDMENT: review-gate, plain `land` under `autonomy: standard` and the exact commit that lands   (v1 — 2026-12-13)
Amends `ops/contracts/review-gate.md` v1 § 4 (which stays as written) and builds on
`review-gate-amend-T-443.md`. Where a line here and those files differ, THIS file wins. Written by the
T-445 builder at the conductor's decision (2026-12-13); every printed line below is exact.

## 1. Why
review-gate.md § 4 says plain `land` asks `plan_covers` and then `_review_gate`. Under
`autonomy: standard` `plan_covers` always refuses, and `approve <ID> merge` does not land a card by
itself there (builder.sh `cmd_approve`), so plain `land` typed by hand is the only way a `risk: high`
card lands in that mode. Read literally, § 4 would leave no way at all.

## 2. The approval on plain `land` (integrate.sh `cmd_land`)
For a gated card (`risk: high`), plain `land` asks, in this order, each refusal one line
`⛔ land refused: <ID> — <reason>`, rc 1, nothing merged, base and wave unmoved:
1. **the approval**: `plan_covers` rc 0. One more way counts, ONLY for plain `land` and ONLY when
   `plan_covers` refused with exactly `autonomy: standard`: the card carries the owner's HAND-recorded
   `merge` entry — `approved_entries` prints it as exactly `merge|-` (the shape
   `approve <ID> merge -m "…"` writes); a plan-stamped entry (`merge|<slug>`) never counts (the same
   hand-entry test as amend-T-443 § 2). Without it the reason is:
   `autonomy: standard — the owner's yes is needed: bash ops/polaris approve <ID> merge -m "<their words>"`
   Also under `autonomy: standard`, each value of the card's `needs:` list that is a known value
   (`schema`, `dependency`, `delete`) needs the owner's hand `need:<v>` entry (`need:<v>|-`); one
   reason line per missing entry, all printed at once, after the `merge` line when that is missing too:
   `autonomy: standard — the owner's yes is needed for need:<v>: bash ops/polaris approve <ID> need:<v> -m "<their words>"`
   Any other `plan_covers` refusal is printed as its own reason line.
2. **the review**: `_review_gate` rc 0, else its reason line (review-gate.md § 4, amend-T-443).
3. **the exact commit**: the tree the last round read must equal the tree of the ONE commit `land`
   resolved for `feat/<ID>` before asking (`$tip`), else
   `review is stale — feat/<ID> changed since round <n> was read`.
   Skipped only when the owner's hand `review` override (§ 4.1) passed the gate.
A card that is not gated lands through plain `land` exactly as before: nothing above is asked.

## 3. `land --express`
Unchanged in this respect: `plan_covers` refuses as before (`express refused: <reason> — …`, so
`autonomy: standard` refuses there as today); after express's own refusals and before its lease,
`_review_gate` and the tree check of § 2 item 3, refused with the same `⛔ land refused: <ID> — <reason>`.

## 4. The review gate in both modes
Under `autonomy: standard` the owner's click AND a clean review are both needed;
`approve <ID> review -m "…"` stays the owner's override of the review (never of the click).

## 5. What lands is what was checked
`cmd_land` resolves `refs/heads/feat/<ID>` ONCE (`$tip`), runs the gate against `$tip`'s tree, and
every later step reads `$tip`, never the name `feat/<ID>`: the ownership audit, the RULES check and
the squash (`git merge --squash $tip`). `Landed-from:` is `$tip`. A commit made to `feat/<ID>` after
the gate answered cannot land unread; it waits for its own review.

## 6. The seal's tested tree and its own report commit (§ 8.2 read with cmd_seal as it is)
cmd_seal commits the sprint report on `integrate/<date>` AFTER the wave check and before the merge
(`seal_report_commit`), so `integrate/<date>^{tree}` at the merge is never the tested tree when a
report is written. Read this way, with the printed lines of § 8.4 unchanged:
- Right after the wave check (and before the report), `integrate/<date>^{tree}` must equal
  `_proof_tested seal:<date>`; a mismatch prints the `moved after its check … checking again` line and
  runs the check once more on the new tip; a second mismatch prints the `seal refused` line, rc 1,
  the primary back on `<base>`, the wave open, nothing merged.
- The report commit is then the ONLY commit allowed on top of the tested tip: it must be a direct
  child of it that changes only the sprint report (`report_rel <n>`, the same exemption
  `suite_stamp_carry` makes). Anything else → the same `seal refused` line.
- The merge names that exact commit (`git merge --no-ff <sha>`), never the name `integrate/<date>`.
- No check ran in this seal (no `test:`, depth none/look/ui, a re-seal of an already-green tip) → no
  comparison, as § 8.2 says. Once ANY check ran in this seal, the flag is the seal's own: a re-check
  that runs nothing never lifts the comparison, so the tested tree must still equal the tree now.
- A re-check after a move always runs its commands: no "already green at" skip and no whole-test
  window (`not due`, `off`, `left to finish`); the depth rule still applies, and a re-check that runs
  nothing leaves the earlier tested tree in place, which then does not match → refused.

## 7. Labels of the wave check's lines (§ 8.4 `<label>`)
The whole `test:` is `test`; a line `test_select:` produced is `test_select`; a SURFACES row's own
command is `surface`; `proof_setup` is `setup`. `proof_copy: inplace` runs the commands in the primary
with no `in a clean copy` line; the `check:`, `re-run alone:` and `tested:` lines and the tree match
still apply.

## 8. Done and the seal's content check read the commit that LANDED (round 1, finding A1)
`done` (its net, safe-landing.md § 5) and the seal's content check (§ 6) compare a card's files on
`<base>` with the card's content. For a GATED card that content is the commit it landed FROM — the
`Landed-from:` trailer of the newest `[<ID>]` commit on `<base>` that has one (a re-land commit has
none) — passed to `landed_content_ok <ID> [<ref>] [<feat-sha>]` (core.sh, the optional third argument;
omitted = the branch tip as before) and to `_done_reland`, which restores from that commit.
- When `feat/<ID>` has moved past that commit, the later commit is read only if the land gate passes
  for it NOW (§ 2 approval, a clean review of exactly that tree). Otherwise one line, and only the
  landed commit counts; the later commit is never re-landed:
  `⚠ feat/<ID> moved after it landed (landed <l7>, now <t7>) — only what landed counts; the later commit lands only through its own review`
- `Landed-from:` is read as the message's TRAILER (git's own parser:
  `%(trailers:key=Landed-from,valueonly)`, the last value, a full 40/64-hex id), never as the first
  matching line: the body copies the card's `## Why`, and a Why line `Landed-from: <x>` never counts.
- A GATED card with no `Landed-from:` trailer (an old landing, a hand-amended message) has nothing to
  prove (`landed_content_ok`'s rc 2): no check, no re-land, never the branch.
- A card that is not gated is read from the branch as before (safe-landing v1.1 § E: a fix handed off
  after the squash still heals).
- finish's own landed check (qa.sh `_fin_landed_gate`) still reads the branch; carried to that file's
  next owner.

## 9. The lane's land announces a covered high-risk landing (round 2, finding N1)
A review is recorded only on a handed-off card (§ 3.3), so a covered high-risk card always waits at
handoff and the lane lands it after its clean review. `cmd_land` therefore prints approve-once § 4's
line and writes ONE `away-yes` event (its own board commit, `chore(board): away-yes <ID>`) right after
the land went through, when the card is `risk: high` and `plan_covers` passes through its plan's record
(the test builder.sh `_handoff_away_yes` uses):
`approved: <ID> lands on plan <slug>'s approval (risk: high) — the close names it`
Once per landing, whichever path: under a lease taken by `self_land` for this card (its `why` file reads
`self-land <ID>`) land stays silent, because `self_land` prints the line and writes the event itself on
the handoff path. A refused land prints neither; a re-run of an already-landed card prints neither.
The missing-sprint-header note stays with `self_land`: `land` never reads the header (the seal does,
and refuses with its own line).

## Executable check
`review-land` (T-445): standard + no hand entry → refused with the § 2 line; standard + a plan-stamped
merge entry only → the same line; standard + hand entry + no review → the review reason; standard +
hand entry + clean review → lands. The branch moved by a git wrapper between the gate's answer and the
squash → the reviewed commit lands, the unread one does not, `Landed-from` names the reviewed tip.
The seal: a green check stamps `seal:<date>`; integrate/<date> moved during the check once → checked
again and sealed; moved again → refused, nothing merged; an untracked file of the primary never
reaches the copy; a kill while the check runs leaves no copy behind.
Round 1: a `needs:` list under standard → one line per missing hand `need:<v>` entry; the branch moves
during the check while the whole test stops being due → the re-check still runs and the merged tree is
the tested one; a commit made to a gated card's branch after it landed → the seal and `done` print the
moved line, main keeps the landed content, and a re-land restores the landed content, not the later one.
Round 2: approve-once case 6 — handoff waits → clean review → the branch moves, `next` names the
reviewer, the lane's land is refused with no approved: line and no event → read again, `next` names the
lane, it lands: one approved: line, one event, done/ after the seal. away-yes — the lane's lands print
the line and write the events with no `approve` typed for any card. review-land J2 — a Why line
`Landed-from: <later>` never counts.
