# CONTRACT AMENDMENT: faster-lanes § 4 — T-462                    (2026-12-13)
Amends `ops/contracts/faster-lanes.md` § 4 for T-462 only. Every line of § 4 and § 5 not named here
stands as written. Decided by the conductor in review round 1 (items 1b, 2) and by the coordinator
(item 3); items 4 and 5 are the builder's recorded defaults (`assumed:` notes on T-462).

## 1. Keywords are whole words (review round 1, Medium 1a)
A removed line of an "any other F" file counts when it matches
`(^|[^A-Za-z0-9_])(printf|say|note|die|finding|echo|warn)([^A-Za-z0-9_]|$)` or holds `print(`.
Why: a bare substring made `audience`, `notes` and `essay` keywords and refused ordinary product cards.

## 2. Outside the kit's own project the finding is an advisory (review round 1, Medium 1b)
When `kit/ops/polaris` does not exist, the same list is printed on stdout under
`⚠ handoff <ID>: old words this card changed are still in files it does not own — check them:`
(the hit lines, the "first 40" line and the advice line as in § 4) and the handoff goes on, rc
unchanged. Each listed path is written to the card's `## Notes` when it moves to `review/`:
`- old words left: <path>:<line> — <phrase>`, at most 10 lines, then one `- (+<n> more)` line.
`--ack-old` still clears a path; its `- old words kept: <path> — <why>` line replaces the "left" line.
Inside the kit's own project the refusal stays exactly as § 4 says.
Why: generic messages and repeated sentences are common in product code; a handoff must not stop on
a guess there, but the reviewer and the close still see the list.

## 3. Never searched (coordinator, 2026-12-13; replaces § 4's "except `ops/contracts/`")
History: `ops/contracts/`, `plans/`, `docs/`, `CHANGELOG.md`, `ops/board/`; and `.polaris/`, the card's
`contract:` file and the files the card owns. In the kit's own project also the installed copies an
install refreshes: everything under `ops/` except `ops/tests/`, `.claude/`, the root `CLAUDE.md`.
Why: history keeps its mentions on purpose, and an installed copy is replaced by the next install —
neither is a place where an old word "still stands". The list lives in `_handoff_old_words`.

## 4. The search reads its phrases from a file (review round 1, Low 2)
The phrases (never an empty line) go to a temp file and the search is
`git grep -n -I -F -f <file>` — fixed text, never an option, never a pattern. When git grep ends
with an error (rc above 1) handoff prints one
`   ⚠ handoff <ID>: the old-words search could not run — <first line of git's message>`
and goes on. The temp files are removed on every path.
Why: 40 long phrases as `-e` arguments can pass Windows' command-line limit, and a failed search
must be said, not passed silently.

## 5. Builder defaults (recorded as `assumed:` on T-462)
- The diff base is the merge-base of the card's cut (`_cut_of`, as the ownership check reads it) and
  HEAD — `$BASE` when no cut is recorded. Why: a card cut from the open wave would otherwise list
  every sibling's changed words.
- Printed literals are also split at backslash escapes (`\n`) and at `$1`/`$?`-style specials. Why:
  they are printf syntax, never words a golden pins; the split only shortens phrases.
- "Present in any added line of the diff" reads every added line, goldens included. Why: a phrase
  the card wrote anywhere has moved, not gone.
