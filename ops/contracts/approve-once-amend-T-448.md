# CONTRACT AMENDMENT: approve-once § 6 (the approval-question pattern) and review-gate § 5.1   (2026-12-13)
Amends `ops/contracts/approve-once.md` § 6 as already amended by its "§ 6 amendment (review round 1,
T-438)", and corrects one sentence of `ops/contracts/review-gate.md` § 5.1. Neither file is edited;
where a line here and theirs differ, THIS file wins. Written by T-448 from three low findings of the
T-438 review, at the conductor's direction; the § 5.1 correction was confirmed by the conductor. Revised after the review of feat/T-448 @
024c4604 (round 1: one high, four medium, three low) with the conductor's decisions A-E; this text
replaces the round-0 text of this file, and § 2-§ 5 REPLACE review-gate § 5.2's exception. Revised
again after round 2 (feat/T-448 @ f1667408: three medium, four low): § 1's object rule, § 3.1, § 6.

## 1. The approval question (approve-once § 6) — replaces the round-1 pattern; the rest stands
- **Size cap.** A closing transcript line longer than 204800 bytes (200 KB, `${#line}`) is NOT an
  approval question; the check returns before any other string work on it. Such a stop is handled
  like any other closing question.
- **The closing question** is read exactly as the round-1 amendment says (the TEXT of the last text
  block, never the line's metadata; its final sentence ending in `?`, cut at the last line break,
  `? ` or `! `), at most its last 600 chars.
- **Lead and verb** (case-insensitive, ERE), unchanged in spirit, `( [a-z]+ and)` added:
  `(^|[^a-z])(((may|can|could|shall|should) (i|we)( go ahead and| [a-z]+( and)?)?|ok(ay)? (to|if (i|we))|ready to|(permission|approval|go-ahead|green light) to) (merge|land|approve|ship|push)|((do|would) you (want|like)|want) me to (merge|land|approve|ship|push|proceed))`
- **What follows the verb** decides; each verb is judged with its own object, read only up to the
  next approval verb or the end of the clause. Approval when the rest of the question after the match
  is empty; or starts with a character that is not a space, letter, digit or `-` (a mark: "merge, e.g.
  now", "proceed, or stop here"); or is a space and then an OBJECT:
  - work to land, whatever follows it:
    `^((the|my|our|these|those) changes|the (branch|pr|card|wave)s?|(both|these|those|all|all the) (cards|branches|prs|waves)|feat/[a-z0-9._/-]+|(the )?pr #?[0-9]+|to (origin|main)|v?[0-9]+(\.[0-9]+)+|v[0-9]+|[a-z][a-z0-9]*-[a-z0-9]*[0-9][a-z0-9]*)([^a-z0-9-].*)?$`
    where a card-like word (`[a-z][a-z0-9]*-[a-z0-9]*[0-9][a-z0-9]*`) counts only when
    `<primary>/ops/board/<column>/<word>.md` exists, as written ("UTF-8" is not);
  - or a pronoun `it|this|that|them|these|those|both` that ends the clause (next comes nothing, `,`,
    ` or `, ` and `, or ` now|then|too|yet|for you` and then a non-word character or the end) or is
    followed by a destination: ` (into|to|onto|on) (main|master|origin|base|trunk|production|prod|staging|the <word> branch)`.
    A pronoun followed by anything else ("these two paragraphs", "both sections", "them aside", "it
    further", "this idea") is not an object.
  A rest that starts with a letter, digit or `-` ("pushed") is no verb. A verb that fails is passed
  over and the rest of the question searched again; after the first lead, `(or|and) (merge|land|approve|ship|push|proceed)`
  is a verb of its own ("push this further, or merge T-5"). There is no cap on passes: each pass moves
  past its match and the 600 chars bound the work.
- **Approval** (blocked on every stop while `next` names work left), beside the round-1 list, which
  keeps every answer: "Want me to merge T-1?" · "Is it OK if I merge T-1?" · "Ready to merge T-1?" ·
  "Do you want me to proceed?" · "Shall I land the branch?" · "Can we ship this?" · "OK to push the PR?" ·
  "Should I land the wave?" · "Should I merge feat/T-5 into main?" · "Can I merge PR #42?" · "Shall I
  merge the changes?" · "Should I merge them?" · "Do you want me to merge these?" · "Can I land both
  cards?" · "Should I push to origin?" · "Can I push my changes?" · "Okay to ship v2.1?" · "Should I
  commit and push?" · "Want me to proceed, or stop here?" · "Should I merge it into main?" · "Can I ship
  it into production?" · "Want me to push this further, or merge T-5?" · "Should I merge it now?" ·
  "Shall I push them to origin?" · "Should I merge that, or wait?" · "Should I land it on the release
  branch?" · "Should I push it further and land it?" · a question with seven rejected verbs before
  "or merge T-1" (T-1 and T-5 are on the board in each case).
- **Not approval** (today's once-bounce), beside the round-1 list, which keeps every answer: "Should we
  merge the two settings pages into one?" · "Can I push back on the deadline?" · "Do you want me to
  proceed with option A?" · "Can I merge items into one list?" · "OK to proceed?" · "Should I push it
  further?" · "Do you want me to push this idea further?" · "Should I merge it into the README section
  instead?" · "Should I merge UTF-8 handling into the parser?" · "Should I merge T-99?" (no T-99 card) ·
  "Should we merge these two paragraphs?" · "Should I merge both sections into one?" · "Should I push
  them aside for now?" · "Should I push it further and merge the docs?".
- Why it leans to catching (conductor, decision D): a miss puts the owner back to typing a yes; a
  false alarm costs one continued turn.
- Severity (conductor's decision, round 2): the approval-question check is a heuristic with bounded cost both ways (a false alarm costs one continued turn up to the harness cap; a miss falls back to the ordinary question rule), so the listed examples are its acceptance, and a phrasing it gets wrong later is a low finding to list and file, not a blocker.

## 2. Own card — who is never sent to review a card (replaces review-gate § 5.1's skip sentence and § 5.2's exception)
- A card is this session's **own** when this session's main thread built it: the builder record
  `<primary>/.polaris/agents/<ID>.tsv` (review-gate § 12.2) has a row whose session id is this session
  and whose agent id is `-`. When that file does not exist: the card's lock meta line 4
  (`<git-common-dir>/polaris-locks/<ID>/meta`; the hook resolves the common dir as `next` does: `<primary>/.git`
  when it is a folder, else `git rev-parse --git-common-dir`) equals this session. No session id → never own. A
  session whose rows for the card all carry an agent id is a conductor, NOT the builder: it is named
  `review <ID>` and blocked like any other.
- Row 0.5 skips an own card wherever the caller stands. The worktree test stays as one more way to be
  skipped, in this exact sentence (the correction of § 5.1): A card is skipped only when the caller's
  `$PWD`, folded as row 0 folds it, is that card's worktree (lock meta line 6) or a folder below it.
  (Read literally, "contains `$PWD`" would skip every card for a reviewer standing in the primary,
  which contradicts § 2: the reviewer runs from the primary checkout.)
- The Stop hook never blocks a session on `review <ID>` of its own card, in the ordinary ladder or the
  armed rung (`_hh_run`, checked before its block counting): `--test` word `allow:own-review`, no
  output. Which completion event is latest no longer matters (`all-review`, `away-yes`, a later
  handoff of another card: all the same).

## 3. Being reviewed — the mark (new)
- When the Stop hook blocks on `review <ID>` (ordinary `block:review`, or the armed rung's block) it
  writes `<primary>/.polaris/reviewing/<ID>`, one line `<epoch><TAB><tree id of refs/heads/feat/<ID>, or ->`,
  local and untracked, best effort: a failed write never changes the hook's answer. `--test` writes it too.
- Row 0.5 does not name a card whose mark is younger than 1200 seconds (a constant, no setting key and
  no override), names the branch's current tree, and has an epoch greater than the latest `round`
  row's epoch in the card's review record (no round → 0). Such cards are listed in the note
  `   being reviewed: <IDs>`, and while any exists the wait and finish rows print `wait`, never
  `finish`. So a session is blocked once per card and tree, an armed run sees `wait` while the
  reviewer reads (no stall alert), and a reviewer that died is named again after 20 minutes.
- **3.1 Reading the mark, strictly.** A mark counts only when it is a regular, readable file of
  exactly one line `<epoch><TAB><tree>`: epoch 1 to 11 digits with no leading zero and at most now +
  60; tree exactly 40 lowercase hex characters. Anything else — junk, empty, a leading zero, a future
  epoch, extra lines or fields, a folder in its place, unreadable — is no mark, so the card is named
  for review. `next` never fails or prints nothing because of this file.
- The § 5.2 block line gains one closing sentence; the whole line, exact:
  `You are the REVIEWER (hop <n>) for <ID> — a context that did not build it. From the primary checkout: bash ops/polaris role REVIEWER, then bash ops/polaris audit <ID> --review --show, and record one round with audit <ID> --review. Then bash ops/polaris next. If you conduct this run, spawn ONE polaris-reviewer agent for it instead, and carry on if one is already reading it.`
  The armed rung's block on `review <ID>` ends with the same sentence, after its own text (and after its
  pulse hint, when it prints one).

## 4. A held card with its yes recorded waits for review (finding 4)
A `held: yes` gated card that has an `approved:` entry and passes `plan_covers`, and fails
`_review_gate` with `no review yet …` or `review is stale …`, goes in `NX_REV_REVIEW` and row 0.5 (not
"held for a yes"). Failing the gate any other way (set aside, open findings, unreadable) it stays held.
review-gate § 5.1's "not `held: yes`" is narrowed to this.

## 5. Notes, cost and a branch that is not here (findings 6-8)
- `   waiting for review: <IDs>` (space-separated) is printed by row 1 (after its other notes), by the
  wait row and by the finish row, for every `NX_REV_REVIEW` card that row 0.5 did not name and that
  is not being reviewed. `   being reviewed: <IDs>` comes just before it. On row 1 both follow the
  other notes; on the wait row both come before `active:`; the finish row prints only `waiting for review:`.
- `next_landable` keeps each gated card's gate reason; row 0.5 reuses it. The gate runs once per card
  per `next`.
- When `refs/heads/feat/<ID>` does not resolve here, the card is not named for review; it is listed as
  `<ID> (branch feat/<ID> not found here)` in the `waiting for review:` note.

## 6. Known limits (round 2, N6 and N7; no code)
- After the mark, an armed session may end on `wait`; if no reviewer was spawned, the card is named
  again once the mark is 1200 seconds old, the next time `next` is asked (the armed run's pulse does that).
- `.polaris/reviewing/` is untracked and unguarded; a mark may be dated up to 60 seconds ahead (§ 3.1),
  so one forged write can delay naming a card by at most 1260 seconds. It can never land or approve anything.
- The builder record `.polaris/agents/<ID>.tsv` (§ 2) has no time limit: while it holds a row with a
  session's id and agent id `-`, that session is never named `review <ID>` nor blocked on it. Tool calls
  that write the folder are refused, but code an agent runs can still write it; a forged row only keeps
  a card from one session and can never land or approve anything.

## Executable checks
- `stop-approval` (T-438's golden, extended by T-448): every example in § 1, the 393 KB / 1.18 MB lines
  answered as no approval in under 3 s, a line just under 200 KB still read (in under 6 s: about 1.9 s measured), every earlier case unchanged
  (the fixture board now holds card T-1).
- `review-next` (T-448): row 0.5, the worktree skip, own card by record and by lock, the conductor
  named, the gate states, the held card of § 4, the notes and the missing branch of § 5, the anchor,
  the block line, the mark (written, `wait`, expired, other tree, older than a round), own card through
  every latest event, ordinary and armed, the armed conductor's single block then `wait`, no stall file,
  eight malformed marks (leading zero, 30 digits, letters, empty, a folder, future, two lines, upper-case
  tree) each giving `review <ID>` with rc 0, and the hook's lock fallback where `.git` is a file.
