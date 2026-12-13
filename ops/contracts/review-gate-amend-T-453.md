# CONTRACT AMENDMENT: review-gate § 8.2, the close's suite (from T-453)   (v1 — 2026-12-13)
Amends `ops/contracts/review-gate.md` v1 § 8.2-8.4 (which stays as written). Where a line here and
that file differ, THIS file wins. Written by the T-453 builder at the conductor's direction (the
owner's rule: run the smallest check that proves the change; the full suite at the end only if it
needs to). Every printed line below is exact.

## 1. What this replaces
review-gate.md § 8.2 says the close runs "the full suite (`qa --full`)" and T-453's step 1 says
"finish's qa --full". That literal wording is REPLACED: `finish` calls
`qa [--force] --clean --label finish` — never `--full`. `qa` decides how much to run exactly as
before 7.4.0 (the suite stamp, the depth gate, `test_select` scoping, the board-only carry). What
this card adds is WHERE it runs (a clean copy) and WHAT is proven (the tree, recorded), not how much.
`--full` stays an explicit flag for a caller who wants the whole suite (the early run, § 8.2).

## 2. `qa --clean [--ref <ref>] [--label <scope>]`
- Clean mode is on when `--clean` is given and `cfg proof_copy clean` is not `inplace`. Off (no flag,
  or `inplace`): byte-identical to 7.3.1 — no copy, no new line, no stamp; `--ref`/`--label` ignored.
- `<ref>` defaults to `$BASE`; it must resolve to a commit, else `die "qa: --ref <ref> is not a commit"`.
  `--ref`/`--label` with no value → `die "usage: polaris qa [--force] [--full] [--clean [--ref <ref>] [--label <scope>]]"`.
- When `<ref>`'s commit is not HEAD, the decisions that read HEAD (suite stamp skip aside) are not
  consulted: every configured key runs, as `--full`. When it is HEAD, an uncommitted edit no longer
  turns those decisions off (the copy holds tracked files of the commit only).
- The suite stamp skip under clean mode needs the stamped commit to equal `<ref>`'s commit.
- Whatever qa decides to run runs in the copy (§ 8.1), made at the first key that actually runs and
  dropped right after the last key is collected (and on every exit path, a kill included). The
  `suite:` line (§ 8.4) is printed when the copy is made. Then `proof_setup`, then each key, each with
  its `check: <label> — rc <n> — <last line>` line just before today's green/red line.
- A red key that ran side by side with another (`qa_parallel`, test/lint/typecheck, unscoped) is
  re-run once alone (§ 8.3); green alone counts green.

## 3. Nothing to run
When the depth gate answers `none` or `look` under clean mode, no copy is made, nothing runs, and qa
prints ONE line (then the `tested:` line when there is a label):
```
suite: nothing in this change needs a run (depth <none|look>) — tree <t7>
```
`<t7>` = the first 7 of `<ref>^{tree}`.

## 4. The stamp (`--label <scope>`, clean mode only)
qa appends ONE `_proof_stamp <scope> <ref commit> <rc>` row when it reaches a suite verdict:
- a key ran: rc 0 when every suite key (and `proof_setup`) was green, else rc 1;
- nothing had to run (the suite stamp skip, the board-only carry, depth `none`/`look`, depth `ui`
  with no lint/typecheck): rc 0;
- no suite key configured at all: no row, no line.
After an rc 0 row it prints `tested: tree <t7> recorded for <scope>`; an rc 1 row prints nothing.
`--label` without clean mode stamps nothing.

## 5. finish
- Forwards qa's `suite:`, `check:`, `re-run alone:` and `tested: tree` lines, in qa's order, before
  its own `qa green on …` / `pending: qa is red …` line.
- When qa printed `tested: tree <t7> recorded for finish`, then after the pending checks and BEFORE
  the done marker, the push, the ship link and the release steps: `$BASE^{tree}` must equal
  `_proof_tested finish`, else `⛔ finish: <base> moved after its suite (tested tree <t7>, now <n7>) — bash ops/polaris finish`,
  rc 1, nothing after it runs. No such line (inplace, no suite configured) → no comparison.

## 6. Round 1 of the review (2026-12-13) — these sections WIN over §§ 2-5 above where they differ
### 6.1 The tested commit is what is released (finding 1)
- finish keeps the tested commit's id (the last rc-0 `finish` row's commit) and the tested tree.
- `refs/heads/<base>^{tree}` is compared with the tested tree (a) after the pending checks (§ 5),
  (b) inside the push, AFTER the heavy slot is taken and before `git push`, (c) before the ship
  branch push (publish: pr), (d) before the release steps (`step run <slug>`). (b)-(d) refuse with
  `⛔ finish: <base> moved after its suite (tested tree <t7>, now <n7>) — nothing was pushed or run; bash ops/polaris finish`
  rc 1, the `finished` marker taken back, nothing pushed, no step run. (a) keeps § 8.4's line.
- The push sends `<tested commit>:refs/heads/<base>` (and `<tested commit>:refs/heads/<ship>`), never
  the branch name; the commit count is counted to the tested commit. No force on the base or the
  ship branch, ever. proof_copy: inplace (no tested commit) pushes the branch, as before.
### 6.2 Setup in the copy (finding 2)
- `proof_setup` set → it runs in the copy. Unset → the project's `bootstrap:` runs there, the same way
  a builder's worktree runs it (`( cd <dir> && bash -c "<bootstrap>" )`, builder.sh). Neither set →
  nothing. The check line is `check: setup — rc <n> — <last line>`; red prints
  `⛔ setup — RED: <proof_setup|bootstrap>: <cmd>`, no key runs, qa is red.
- KEYS.tsv's `proof_setup` row now reads: `when unset, the clean copy runs the project's bootstrap: before the suite, as a builder's worktree does; set it to run something else there`.
### 6.3 Always recorded, always compared (finding 3)
- In clean mode with `--label`, qa ALWAYS appends one row for the tree it judged: rc 0 when green,
  when nothing needed to run, and when no suite key is configured; rc 1 when red. § 4's "no suite key
  → no row" is withdrawn. A row that cannot be written prints
  `⛔ tested — RED: the tested tree could not be recorded for <scope> (.polaris/proof/tested.tsv)` and qa is red.
- finish in clean mode ALWAYS compares: no `tested: … recorded for finish` line from its qa, or no
  readable rc-0 row (commit and tree 40/64 hex), refuses with
  `⛔ finish: no tested tree recorded for <base> — bash ops/polaris finish`, rc 1. Doubt is a refusal.
### 6.4 Every set-aside card is named (finding 4)
- Every card in review/ whose last round is `set-aside` gets review-gate § 6's `⛔ needs you: <ID> set aside …`
  line, covered by its plan or not: unarmed it takes the card's place in the needs-you list (so it is
  never counted as waiting to land); armed it is printed at the same place and is one of the gated
  items (`review:<ID>`, command `bash ops/polaris approve <ID> review -m "<their words>"`, reason
  `<ID> was set aside by its review`), so the run parks on it.
### 6.5 One copy folder per run (finding 5)
- The copy's folder is `.polaris/clean/qa-<label or run>-<pid>-<random>` (folded by `_clean_copy_dir`);
  a run adds and drops only its own. The proof row keeps the plain `--label`.
### 6.6 Settings from the ref (finding 6)
- In clean mode, before any decision, qa reads `<ref>:ops/CONVENTIONS.md` and `<ref>:ops/SURFACES.tsv`
  (git show) into a temp folder and reads every setting from there until the row is written (suite
  keys, test_select/test_related, the depth globs, the test map, qa_parallel, heavy_slots,
  proof_setup, bootstrap); drift and doctor read the checkout's again. `proof_copy` itself is read
  from the checkout. No CONVENTIONS.md in the ref → the checkout's, with the note
  `   qa: <ref> has no ops/CONVENTIONS.md — its suite settings are read from the checkout`. No
  SURFACES.tsv in the ref → an empty map (no scoping).
### 6.7 The green line (finding 7)
- Clean mode: `✅ qa green on <base> — proven <scope> at <c7>` only when the suite stamp names the
  tested commit AND is this qa's own verdict (written during it, or the stamp it skipped on); else
  `✅ qa green on <base> — tested at <c7>`. `<c7>` is always the tested commit.
### 6.8 Signals (finding 8)
- While the copy exists: INT → 130, TERM → 143, HUP → 129. The handler stops the keys running side by
  side and every process under them (one `ps` listing: `ps -A -o pid= -o ppid=`, Git Bash `ps -e`;
  best effort), waits for them, releases qa's heavy slot and exits; the EXIT trap drops the copy.
### 6.9 This run's plans with no session id (finding 9)
- With no valid session id a record also counts when its `approved` row's date is today. The date
  fallback is a BEST GUESS: it can count another session's plan approved today, and it misses a run
  that crossed midnight. With a session id only the id decides.
### 6.10 Lows of landed cards only (finding 10)
- `_review_lows_raw`, `_review_lows` and `_review_file_lows` take an optional first argument
  `--landed`: only records whose card is exactly `$BOARD/done/<ID>.md`. Without it, every column, as
  before. finish passes `--landed`: a card still in review/ may fix or withdraw a low next round, so
  its lows are neither listed nor filed at the close.
### 6.11 An armed close never asks for a yes already on record (wave 1's last review)
- The armed run's gated list (`_fin_gated`) skips a review/ card's merge item — the line
  `<ID> is risk: high — it lands only with your yes` — when `_plan_record_covers <card>` succeeds
  (the plan record's `card` row; `plan_covers`' own test). A `held: yes` card is never covered by the
  record, so it still shows. The unarmed list already asks `plan_covers`, which reads the record:
  unchanged.

## Executable checks
`review-finish` (T-453): a run that runs the suite prints the copy line and a check line and stamps
`finish`; a base moved after the suite is refused; a docs-only change runs nothing, prints the § 3
line and closes; `proof_copy: inplace` prints none of the new lines.
Round 1 adds: a set-aside card its plan covers and an armed run both get the § 6 line; a review-only
low is not filed; base moving while the push waits for the heavy slot is refused and origin is left
alone; the ref's settings win over an uncommitted edit; bootstrap runs in the copy and a red one is
named; a side-by-side red is re-run alone, a real red stays red; two runs with one label keep their
own copies and trees; TERM gives 143 and leaves no copy and no slot; an unwritable record is red and
finish does not close; the `--ref`/`--label` usage errors.
