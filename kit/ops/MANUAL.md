# MANUAL — raw recipes when you cannot run `ops/polaris`
The script is the source of truth; these recipes reproduce it by hand. Follow them LITERALLY. `<base>`, the claim mechanism, and `publish:` come from `ops/CONVENTIONS.md`.

## The modular CLI — the entry script and `ops/lib/`
`ops/polaris` is the entry script and the ONLY entry point: globals + lib-loader + dispatch. Every
function body lives in `ops/lib/*.sh`, sourced at startup in a fixed order — `core` first, then
`ownership` · `builder` · `integrate` · `knowledge` · `observe` · `admin`, then the `selftest/` group
(`spine` · `board` · `history` · `report` · `brain` · `policy` · `remote`). The list is literal, never
a glob (glob order is locale-dependent), and every module is fully sourced before dispatch runs. A
missing module refuses before any work — `⛔ POLARIS: ops/lib/<name>.sh is missing — this kit is
incomplete`, remedy: re-run the installer (`bash ops/install.sh`) or fetch a fresh kit
(`ops/polaris update`), exit 1. The split is verbatim relocation with zero behavior change, so the
recipes below are unchanged.

Opt-in: `doctor --selftest --parallel <N>` runs the labeled drills in N parallel shards; serial
stays the default and CI stays serial.

## Board commit by hand — the `polaris/board` ref (EVERY mutation below uses this)
Board state lives on its OWN ref, `refs/heads/polaris/board`, NOT on `<base>`. The MOVED SET —
`ops/board/**` + `ops/SPRINT.md`, at their on-disk paths — is that branch's whole tree; everything
else in `ops/` (`MAP.md`, `contracts/`, `CONVENTIONS.md`, `RULES.tsv`, installed kit files) stays on
`<base>`. Both `ops/board/` and `ops/SPRINT.md` are gitignored on `<base>` (see the lifecycle section),
so board files are moved with plain `mv`, NEVER `git mv`, and committed via a SECONDARY index that
bypasses gitignore. Run in the PRIMARY checkout — never a second worktree, never `git checkout` or a
branch switch; the working tree and the primary index stay untouched:
```bash
board_commit() {   # $1 = subject, e.g. "chore(board): claim T-9"; remaining args = the changed paths
  msg="$1"; shift
  prev=$(git rev-parse -q --verify refs/heads/polaris/board)     # empty on the very first commit
  tmp="$(git rev-parse --git-dir)/polaris-board.index"; rm -f "$tmp"
  export GIT_INDEX_FILE="$tmp"
  [ -n "$prev" ] && git read-tree "$prev" || git read-tree --empty
  git update-index --add --remove -- "$@"      # per changed path; --remove records mv'd-away paths
  tree=$(git write-tree)
  commit=$(git commit-tree "$tree" ${prev:+-p "$prev"} -m "$msg")
  git update-ref refs/heads/polaris/board "$commit"
  unset GIT_INDEX_FILE
}
```
The first commit is parentless (orphan); every later mutation appends exactly one commit; subjects are
unchanged (`chore(board): claim <ID>`, etc.). Contention — another session advanced the ref between
your `rev-parse` and `update-ref` → re-read the tip and retry, bounded.

**Learned (any lane) — the smallest board mutation there is.** What `ops/polaris learned -m "<bullet>"` does by hand, from any branch including a `feat/*` worktree: append `- <YYYY-MM-DD> · <bullet>` as the LAST bullet of `ops/SPRINT.md`'s `Learned` section (create the section at EOF when it is absent), append `{"ts":<epoch>,"ev":"learned","id":"","who":"<you@host>","note":"<first 60 chars>"}` to `ops/board/EVENTS.ndjson`, then ONE `board_commit` over both with the subject `chore(board): learned`, then `sync_board`. Refuse an empty bullet, one over 400 chars (the detail belongs in the task's Notes) or one containing a TAB. The burndown row is `seal`'s to write, never yours.

### Push the board — `sync_board` (NEVER `<base>`)
```bash
git push origin refs/heads/polaris/board:refs/heads/polaris/board
```
On rejection: `git fetch origin polaris/board` → union-append into the on-disk
`ops/board/EVENTS.ndjson` any lines present on the fetched tip but missing locally → re-run
`board_commit` with the parent set to the fetched tip → retry (bounded, 5). Other board files: local
wins (same-machine writers are mutex-serialized by the lock). No EVENTS line is ever lost to a push race.

## Plan commit (Planner) — the moved set and `<base>` files split into TWO commits
A grooming pass usually writes both board state and base-tracked seams. They go to different refs:
- moved set — new/edited task files under `ops/board/**`, `ops/board/EVENTS.ndjson`, `ops/SPRINT.md`
  → ONE `board_commit "chore(board): plan <IDs>" <the changed board paths>` + `sync_board` (polaris/board);
- `ops/contracts/**` and `ops/MAP.md` are NOT in the moved set — commit them normally on `<base>`
  (e.g. `docs(contract): <name>`, `docs(map): …`), a separate commit from the board_commit.
Never stage a contract or MAP change into a `board_commit`, and never `board_commit` on `<base>`.

**New task (any lane) — what `ops/polaris new <draft.md>…` does by hand.** From the primary checkout,
never a `feat/*` worktree: a builder's idea goes to IDEAS.md. A draft is a file outside `ops/board/`,
written from `templates/TASK.md` in the POLARIS kit; it is read, never modified, moved or deleted. (1) Check every
draft, in order, before writing anything — the first failure refuses the whole call, nothing written:
the first line is `---` · `title:` is set · `points:` is a whole number 1–5 · `plan:` is set on an
uncommented line · `risk:` is `normal` or `high` · `files_owned` lists a path · a named `contract:`
exists (blank = none) · `id:` is blank or `XXX-000` (numbered in step 2), or a `T-<n>` that no task
on the board and no earlier draft holds (kept) · each `depends_on` names a task in any column or an
earlier draft. (2) Number each draft left without an ID: next free = 1 + the highest `<n>` of every
`T-<n>.md` in any `ops/board/<column>/` and every ID taken so far, written `T-%03d`. (3) Place each
draft in order: every task in `ready/`, `active/` or `review/`, and every earlier draft, owning a
pattern that can meet one of the draft's (exact · `dir/` prefix · glob, both directions, as in Grant
below) joins its `depends_on`, once, in the order found; then `ready/` when every `depends_on` is in
`done/` and no owned path hits an `ask` rule the task is not approved for, else `backlog/`. (4) Write
`ops/board/<ready|backlog>/<ID>.md` = the draft's bytes with `id:` and `status:` set, `depends_on:` as
one inline `[<ID>, <ID>]` line (the draft's own first, block items under it removed) when an ID was
added, and a blank `wsjf:` = (value + time_criticality + risk_opportunity) / points, two decimals,
when all three are numbers — nothing else changes. Append one line per task to EVENTS.ndjson,
`{"ts":<epoch>,"ev":"new","id":"<ID>","who":"<you@host>","note":"<ready|backlog>","pts":<points>}`,
then ONE `board_commit "chore(board): new <ID> <ID> …" <every new task file> ops/board/EVENTS.ndjson`
and `sync_board`. `ops/SPRINT.md` is never part of it: the sprint header is the Planner's own commit.
Since 6.19.0 two more things happen. Before the checks, the drafts are put in dependency order — a
draft moves after every draft whose preset `id:` its `depends_on` names, otherwise the given order
stands; a cycle among them refuses the call. And after a draft's `files_owned` is read, every
`ops/SURFACES.tsv` row whose surface overlaps an owned pattern adds its `tests` glob, and the
`<dir>/CLAUDE.md` of every folder the draft owns a file in joins too when it is a tracked file (never
the root's) — each added with one `  - <path>` line in the task file, and placed (step 3) with the
widened set. Tests that NAME the card's files and files that import them are only listed, on stderr.
**`new --retire <map> <draft.md>…`** files successors and retires their predecessors in the SAME
board commit: check every map pair as Retire (below) checks it — a successor may also be a preset
`id:` of a draft in this call — then do Retire's effect for every pair BEFORE step 3 reads `ready/`
`active/` `review/`, so no draft is chained to a card it retires. ONE `board_commit
"chore(board): new <ID>… · retire <old>…"`.

## Claim (Builder)
**local-lock** — atomic, shared across every worktree of this repo:
```bash
LOCKS="$(git rev-parse --git-common-dir)/polaris-locks"; mkdir -p "$LOCKS"
mkdir "$LOCKS/<ID>" 2>/dev/null && echo claimed || echo "taken — next task"
date +%s > "$LOCKS/<ID>/meta"; echo "<you>@<host>" >> "$LOCKS/<ID>/meta"
```
**claim-branch** — several machines; pure plumbing, touches no working tree:
```bash
sha=$(git commit-tree "<base>^{tree}" -p "<base>" -m "claim <ID> by <you>")
git push origin "$sha:refs/heads/claim/<ID>" --force-with-lease="refs/heads/claim/<ID>:" \
  && echo claimed || echo "taken — next task"        # empty lease = ref must not exist yet
```
Then, in the PRIMARY checkout: `mv ops/board/ready/<ID>.md ops/board/active/<ID>.md` (plain `mv` — the
set is gitignored on `<base>`), set `owner:`/`branch:`/`status:` in its frontmatter, append the claim
telemetry line (Telemetry below), then `board_commit "chore(board): claim <ID>" ops/board/ready/<ID>.md ops/board/active/<ID>.md ops/board/EVENTS.ndjson`
and `sync_board`. Worktree:
```bash
git worktree add .polaris/wt/<ID> -b feat/<ID> <base> && cd .polaris/wt/<ID>
```

## Ownership + RULES proof (Builder, before handoff — mandatory)
```bash
git diff --name-only <base>...HEAD     # run INSIDE your worktree
```
Every path MUST match a `files_owned` pattern (exact · `dir/` prefix · glob). Then, per non-comment line of `ops/RULES.tsv` (TAB-separated `scope · path|ask|content · ERE · message`) — three kinds, not two: no changed path may match a `path` rule's scope; for each `content` rule, `git diff -U0 <base>...HEAD -- <scope>`'s ADDED lines must not match the ERE; and `ask` = the same denial as `path`, lifted by the plan's yes or a human's recorded approval on the task — so for each `ask` rule, a changed path matching the scope is a violation UNLESS the task you claimed is listed in its plan's record (its `plan:` slug names `ops/board/approvals/<slug>.tsv` on the board ref, whose line 1 is a well-formed `approved` row and which holds a `card<TAB><its id:>` row — that covers every `ask` scope) OR carries an `approved:` entry covering it: take the entry's leading whitespace-delimited token as its scope (everything after it is provenance for humans, never parsed), match it against the changed path with the same pattern semantics as `files_owned`, and pass only on a hit. No plan record listing the card, no covering entry, or no claimed task at all → deny, exactly as `path` would. Then run every `verify:` command from the task file; all must exit 0. Stray path, rule hit, or red command → fix or hand back. Never proceed past a violation.
Then the stale-tests proof, from `ops/SURFACES.tsv` (TAB-separated `surface · tests · cmd · note`; `#` lines and blank lines ignored; no file or no rows → skip this proof entirely — an unmapped path is silent by design). Per row, over the same changed-path list: **T** = the changed paths matching `tests` (any change counts); **S** = the changed paths matching `surface` and NOT `tests` whose added lines (`git diff -U0 <base>...HEAD -- <path>`, the `+` lines minus the `+++` header) include at least one that is neither blank nor starts with `#` or `//`. The row is violated when S is non-empty and T is empty — a mapped surface changed and its tests did not — UNLESS the task's `approved:` list covers every path in S (the same matching as the `ask` proof above; announce each clearance as `⚠ SURFACES exception used`). Docs-only and comment-only edits leave S empty, so they never violate; a refactor that touched no test violates by design. Fix it by changing the tests, or a human records the exception — `polaris approve <ID> <surface> -m "why"` — never by editing the row: `ops/SURFACES.tsv` is RULES-guarded and written only by `done`.
`ops/RULES.tsv` is yours to maintain (Invariant 11) — but never delete or weaken a rule because it blocked you, and never approve your own way past one: the approval is a human's — the plan's yes, recorded once by `new`, or outside a plan one recorded on the task by `polaris approve <ID> <scope> -m "why"`, which refuses inside a `feat/*` worktree. Converting a rule between `path` and `ask` is a HUMAN decision, never an agent's.

## Handoff (Builder)
The tool's signature is `handoff [ID] [--saw "<what the after shot shows>"] [--no-before "<why
there was nothing to photograph>"]` — the first non-flag argument is the ID, and the flags may come
in any order, before it or after it. By hand there are no flags, so you do by hand what they record.
Commit everything on `feat/<ID>`. Then, gated on `publish:` in `ops/CONVENTIONS.md`:
- `publish: direct` (default / absent / unknown value) with `push: end` (the default with
  `claim: local-lock`) → do NOT push; code reaches origin once, at Finish.
- `publish: direct` with `push: wave` (the default with `claim: claim-branch`) → `git push origin feat/<ID>`.
- `publish: pr` → do NOT push (feat branches never leave the machine); all else identical.
Then, in the PRIMARY checkout: `mv ops/board/active/<ID>.md ops/board/review/<ID>.md` with the
acceptance boxes checked, append the handoff telemetry line, `board_commit "chore(board): handoff <ID>" ops/board/active/<ID>.md ops/board/review/<ID>.md ops/board/EVENTS.ndjson`
+ `sync_board`. **Do not merge; do not release the lock.**
The capture gate, by hand: if `visual:` and `shot:` are set and your diff touches a `visual:` path,
the tool would refuse unless `.polaris/shots/` holds TWO non-empty captures named `<ID>-*.png` whose
mtime is at or after the commit time of `git merge-base <base> feat/<ID>`, plus a non-empty `--saw`
text (`--no-before "<why>"` drops that to ONE capture, for a screen that did not exist before).
So: run the repo's `shot:` command BEFORE your edit and again AFTER, LOOK at both images, move any
capture that landed outside the task's shot folder into it, and write that folder's `<ID>.md`
caption yourself — the task title, your `--saw` text, `before:`/`after:` basenames (or
`(skipped — <why>)`), and today's date. Count and freshness are the whole test; filenames are never
inspected. `VISUAL.md` in the POLARIS kit is the short version of all of this.

## Hold — stop a handoff at review/
What `ops/polaris handoff [ID] --hold` does by hand, for a card held on purpose: the plan's approval does
not land it, and `approve --plan`, run again, never lifts the hold. Everything Handoff above does, up to
and including its board commit — and inside that same commit: add `held: yes` to the card's
frontmatter, append `- held: <ID> waits in review/ — held on purpose, so the plan's approval does not land it; to lift the hold: bash ops/polaris approve <ID> merge -m "<their words>" — it lands by itself`
to its Notes and the telemetry line `{"ts":<epoch>,"ev":"hold","id":"<ID>","who":"<you@host>","note":""}`.
Then STOP: nothing lands. A held card is never counted as landable, never holds back another lane's
seal and is skipped by the self-landing fan-out. When the owner says yes in a chat, that chat records it
— `bash ops/polaris approve <ID> merge -m "<their words, quoted>"` — and the card lands by itself (as Land
below); a held card with a yes already on record is landable by `next`.
A yes relayed from another chat is recorded on the decision with who relayed it (bash ops/polaris defer --answer) and grants nothing by itself: a plan approval or a risk question waits for the owner's own typed word in this chat.

## Release / abort (Builder)
In the PRIMARY checkout: `mv` the task back to `ops/board/ready/` (or `ops/board/blocked/` + a note),
append the release telemetry line, `board_commit "chore(board): release <ID>" <the two task paths> ops/board/EVENTS.ndjson`
+ `sync_board`. Remove the lock (`rm -rf "$LOCKS/<ID>"`, and in claim-branch mode `git push origin :refs/heads/claim/<ID>`).
The worktree is `wt_remove`'s, never yours: `bash ops/polaris sweep --fix` removes it once idle; by hand only when the
beat file is older than `wt_live_minutes`: `git worktree remove .polaris/wt/<ID>`
(never `--force`; a dirty one is moved to `.polaris/wt-archive/`, never deleted).

Parking a leftover (ops/contracts/stay-on-request.md § 4): `ops/polaris release <ID> --to backlog -m "parked: not
part of <plan>"` also works on an UNCLAIMED task sitting in `ready/` — `mv` it to `ops/board/backlog/`, set
`status: backlog` (owner stays null), append the release note, ONE `board_commit "chore(board): release <ID> →
backlog"` + `sync_board`. No lock, no worktree — there is neither to touch. From `active/` the same `--to backlog`
behaves exactly like `--to ready` above but lands the file in `ops/board/backlog/` instead.

`--to blocked` parks an UNCLAIMED `ready/` card the same way (6.19.0): `mv` it to
`ops/board/blocked/`, `status: blocked`, owner stays null, append `- ⛔ released by <you>: <msg>` when
there is a message, the `blocked` telemetry line, ONE `board_commit "chore(board): release <ID> →
blocked"` + `sync_board`. Whenever a release leaves no worktree behind, delete `feat/<ID>` too when
it exists, is checked out nowhere and holds no commits (`git rev-list --count <base>..feat/<ID>` is
0) — an empty branch is clutter; one with commits is always kept.

## Grant (Builder) — amend `files_owned` mid-flight, the sanctioned way
What `ops/polaris grant <ID> <path> -m "why"` does by hand. Preconditions — ALL must hold, else STOP and change NOTHING (no partial write, no commit):
- `<ID>` is in `ops/board/active/` — amending unclaimed or finished work is a Planner act, not a grant;
- you have a non-empty reason (`-m "why"`);
- `<path>` overlaps NO `files_owned` entry of ANY other task in `ready/` or `active/`, with the same pattern semantics as the ownership proof above (exact · `dir/` prefix · glob) checked in BOTH directions — a granted `dir/` that swallows another task's exact path refuses just like a path under another task's `dir/`. Any overlap → refuse; chain the tasks (`depends_on`) or hand back instead.
Then ONE `board_commit` (polaris/board — never `<base>`), subject `chore(board): grant <ID> <path>`, over `ops/board/active/<ID>.md` + `ops/board/EVENTS.ndjson`, containing all three edits, then `sync_board`:
1. append `  - <path>` to the task's `files_owned` list (append-only — never remove or rewrite existing entries);
2. append `- grant: <path> — <why>` to the task's Notes;
3. append the telemetry line: `{"ts":<epoch>,"ev":"grant","id":"<ID>","who":"<you@host>","note":"<path>"}`.
RULES.tsv still binds inside granted paths: granting a danger zone does NOT make it writable — rules are checked independently of ownership at write time, verify, and audit.

**Amend (Integrator) — the same surgery on the `verify:` list.** What `ops/polaris amend` does by hand; `grant` widens what a claimed task may TOUCH, `amend` corrects what it must PROVE:
```bash
polaris amend <ID> --verify <n> -m "why" -- <command…>      # replace verify: line n (1-based)
polaris amend <ID> --verify <n> --drop -m "why"             # remove verify: line n
polaris amend <ID> --verify --add -m "why" -- <command…>    # append one line
```
Preconditions — ALL must hold, else STOP and change NOTHING (a refusal never half-writes):
- `<ID>` is in `ops/board/active/` or `ops/board/review/` — a task nobody has claimed is a Planner edit;
- a non-empty reason (`-m "why"`);
- you are NOT on any `feat/*` branch — a Builder never rewrites its own gate; run it from the primary checkout;
- `<n>` is within `1..len` of the task's `verify:` list;
- the new command is not the full suite — a line equal to `ops/CONVENTIONS.md`'s `test:` or `build:` is refused, because that is the WAVE gate and never a per-task `verify:` line.
Then ONE `board_commit` (polaris/board — never `<base>`), subject `chore(board): amend <ID> verify`, over `ops/board/<col>/<ID>.md` + `ops/board/EVENTS.ndjson`, containing all three edits, then `sync_board`:
1. edit the `verify:` list in place, keeping the order of every other line (replace / delete / append);
2. append to the task's Notes: `- amend: verify[<n>] "<old>" → "<new>" — <why>` (`--drop` → `"<old>" → dropped`; `--add` → `verify[+] "<new>"`);
3. append the telemetry line: `{"ts":<epoch>,"ev":"amend","id":"<ID>","who":"<you@host>","note":"verify[<n>]"}`.

**Amend `depends_on` — what `ops/polaris amend <ID> --deps +<X>|-<X> -m "why"` does by hand.** One
dependency added or dropped, never a hand edit of the card. Preconditions — ALL must hold, else STOP
and change NOTHING: not on a `feat/*` branch · a non-empty reason · one `--deps` value, and not in the
same call as `--verify` · `<ID>` is in `backlog/`, `ready/`, `blocked/` or `active/` · `<X>` is a task
on the board and is not `<ID>` itself · `+<X>` is not already listed, `-<X>` is · for `+<X>`, `<X>` does
not already wait on `<ID>` through its own `depends_on` chain (that would be a cycle). Then:
1. rewrite `depends_on` as ONE inline list `[<ID>, <ID>]`, the block items under it removed;
2. append to the Notes: `- amend: deps <+|-><X> — <why>`;
3. a `ready/` card that gained a dependency not in `done/` moves to `backlog/` (`status: backlog`) —
   dropping one never promotes; `promote` does that;
4. the telemetry line `{"ts":<epoch>,"ev":"amend","id":"<ID>","who":"<you@host>","note":"deps <+|-><X>"}`;
5. ONE `board_commit "chore(board): amend <ID> deps <+|-><X>"` + `sync_board`.

## Note — one line on a CLAIMED card, in its own board commit
What `ops/polaris note <ID> -m "<line>"` does by hand — how a Builder records an `assumed:` default
without it riding another lane's board commit. Preconditions — ALL must hold, else STOP and change NOTHING:
- `<ID>` is in `ops/board/active/` — note writes on claimed work only;
- the message is non-empty and ONE line (two lines = two notes).
Then ONE `board_commit`, subject `chore(board): note <ID>`, over `ops/board/active/<ID>.md` +
`ops/board/EVENTS.ndjson`, then `sync_board`:
1. append `- <line>` to the end of the task file (a message that already starts `- ` is not doubled);
2. append `{"ts":<epoch>,"ev":"note","id":"<ID>","who":"<you@host>","note":""}`.

## Fold — a chain of waiting cards becomes ONE chain card
What `ops/polaris fold <C1> <C2>…` does by hand (ops/contracts/tune.md § 4). Check ALL of these first —
any one fails → STOP and change NOTHING:
- 2+ distinct IDs, each in `ready/` or `backlog/` with no lock; one `plan:`, one `risk:`, one `contract:`;
- each 1-5 points with no `steps:`, and the points add up to 13 at most;
- in the order given, each next card depends on the one before it — or shares a `files_owned` entry
  with it and depends on no card of the group;
- no card outside the group depends on a member AND is depended on by a later member.
Then edit C1 in place: `points:` = the sum · `steps:` = `- <points> <ID>: <title>` per card in order ·
`files_owned`, `context_files`, `verify`, `surface`, `needs`, `approved` = the unions in first-seen
order · `depends_on` = the union minus the group · `value`, `time_criticality`, `risk_opportunity` = the
max, `wsjf` = their sum over the new points (2 decimals) · append one `### Step <i> — <ID>: <title>`
block per folded card holding its `## Why` and `## Acceptance criteria` text. Every other open card
(ready/, backlog/, blocked/) that waited on a folded ID now names C1 instead, once. Remove the folded
card files; C1 sits in `ready/` only when every `depends_on` is in `done/` and its files meet nothing in
ready/, active/ or review/ outside the group, else `backlog/`. ONE `board_commit`, subject
`chore(board): fold <C2> <C3>… → <C1>`, with `{"ts":<epoch>,"ev":"fold","id":"<C1>","who":"<you@host>","note":"<C2> <C3>…"}`,
then `sync_board`. One `git revert` of that commit on `polaris/board` puts every card back.

## Retire — move waiting cards aside for their successor
What `ops/polaris retire <ID>… --by <new> -m "why"` (or `retire --map <file> -m "why"`, one
`old<TAB>new` pair per line, blank and `#` lines skipped) does by hand — the re-cut of a filed plan,
never a hand edit of a card. From the primary checkout, after pulling the board, under the board lock.
Check ALL of these first — any one fails → STOP and change NOTHING: not on a `feat/*` branch · a
non-empty reason · at least one old ID · every old ID sits in `backlog/`, `ready/` or `blocked/` with no
lock (a claimed card is released first; a card in `review/` or `done/` never retires) · every successor
is a task on the board, not retired and not one of the old IDs. Then, per old card:
1. `mv` it to `ops/board/retired/<ID>.md`, set `status: retired`, add `retired_by: <new>`, append
   `- retired: by <new> — <why>` to its Notes and the telemetry line
   `{"ts":<epoch>,"ev":"retire","id":"<ID>","who":"<you@host>","note":"→ <new>"}`;
2. delete its `feat/<ID>` branch only when it exists, no worktree has it checked out and it holds no
   commits (`git rev-list --count <base>..feat/<ID>` is 0); otherwise keep it.
Every card in `backlog/` `ready/` `active/` `review/` `blocked/` whose `depends_on` names an old ID names
its successor instead (once; dropped when the card IS the successor), written as one inline list. A
rewired `ready/` card that now waits on a card not in `done/` moves to `backlog/` in the same commit.
ONE `board_commit "chore(board): retire <old> <old>… → <new>"` (`… (map)` for a map) + `sync_board`.
Nothing else on the board reads `retired/` but `status --all`; a retired ID is never reused.

## Unblock — a blocked card back to ready/
What `ops/polaris unblock <ID> -m "why"` does by hand — `release --to blocked` in reverse
(ops/contracts/kit-gaps.md § 1). From the primary checkout, after pulling the board, under the board lock.
Refuse and change NOTHING when: no ID or no reason · you are on a `feat/*` branch (a builder never
unblocks work) · the card is not in `ops/board/blocked/`. Then hold it to the SAME ready gate
`next --do` uses, checking every item and noting each that fails:
1. `depends_on` — every listed ID is in `done/`;
2. `contract` — a named contract file exists;
3. `size` — points 1-5, or up to 13 with `steps:` adding up to them;
4. `ask scope` — no `files_owned` pattern falls under an `ask` rule the card has not had approved;
5. `shared file` — no `files_owned` pattern can claim a path owned by any card in `ready/`, `active/`
   or `review/`.
The card's `plan:` is not checked. Any check fails → STOP: name each failed check, move nothing.
All pass → `mv` it to `ops/board/ready/<ID>.md`, set `status: ready` and `owner: null`, append
`- unblocked by <you>: <why>` to its Notes and the telemetry line
`{"ts":<epoch>,"ev":"unblock","id":"<ID>","who":"<you@host>","note":"<why>"}`, then ONE
`board_commit "chore(board): unblock <ID>"` + `sync_board`. A leftover `feat/<ID>` branch is left alone.

## Integrate (Integrator) — audit → land-per-task → suite → seal
List `ops/board/review/`, topologically sort by `depends_on` — that is the merge order. On `integrate/<date>` (never on `<base>`), per task in order: audit it (same ownership + RULES proof as above, run against `feat/<ID>` — before ANY merge; a violation kicks the task back, never merges it), then squash-land it (see Land below). Batch mode: run the full suite ONCE after all lands are in. Paranoid mode (suite <2 min): run the full suite after EVERY land.
Suite red → find the offender by halving, not by re-testing every land: `git reset --hard <base>`, re-land the first half of the list, run the suite, recurse into whichever half is red (log₂N runs — one commit per task, no merge topology to fight). Offender found → `git reset --hard HEAD~1` to drop its land, kick it back with the failing output (path:line only), skip anything that `depends_on` it, re-land the survivors, re-run the suite.
**Kickback is a board mutation:** `mv ops/board/review/<ID>.md ops/board/active/<ID>.md`, append the failing output (path:line only) to its Notes, append the kickback telemetry line, `board_commit "chore(board): kickback <ID>" <the two task paths> ops/board/EVENTS.ndjson` + `sync_board` — polaris/board, never `<base>`.
**Before ANY kickback on a red suite, rule out a pre-existing flake.** Re-run the failing test file *in isolation*, and again against `<base>` with none of the sprint's lands applied. Red on `<base>` too, or green on the lone re-run → the flake is the repo's, not the task's: do not kick back, log it in the Learned log instead (and check `ops/CONVENTIONS.md`'s `flaky:` list if it has one). Only a failure that is green on base AND reproducible on the merge is the task's to fix.
Suite green (and `uat:` from CONVENTIONS.md, if set, run once on `integrate/<date>` and green) → `seal` (below).
Then, per landed task (`publish: direct` → right after seal; `publish: pr` → after `seal --sync`): re-run its `verify:` commands on `<base>`, then **`done`**:
- `mv ops/board/review/<ID>.md ops/board/done/<ID>.md`, stamp `landed: <sha>` onto its frontmatter, append the done telemetry line, `board_commit "chore(board): done <ID>" <the two task paths> ops/board/EVENTS.ndjson` + `sync_board`;
- **map_delta is a SEPARATE base commit, not part of the board_commit:** ONLY when the task's `map_delta` is non-empty, append those lines to `ops/MAP.md` and commit on `<base>` as `docs(map): <ID> <first delta line>`. This and the `surface:` rows below are the ONLY commits any board mutation ever makes on `<base>`;
- **`surface:` rows ride that same base commit:** for each item of the task's `surface:` list write one row `<surface><TAB><tests><TAB><cmd or -><TAB><note> [<ID>]` to `ops/SURFACES.tsv` (grammar: the first token is the surface, `tests:` is required and its value the next token, `cmd:` is everything up to ` note: ` or the end — absent means `-`, `note:` is the rest — absent means the task's `title:`); seed the file with its comment header first when it is absent. Skip, with a `⚠` note and never a die, a malformed item, a `tests` glob that covers its own surface, or a (surface, tests) pair the file already has. Then commit on `<base>`: a `docs(map):` commit made above takes `ops/SURFACES.tsv` too; rows only → `docs(surfaces): <ID> <first row's surface>` over `ops/SURFACES.tsv` alone. No rows → byte-identical to before. The file is RULES-guarded `path` — this recipe is its ONLY writer;
- release its lock and delete `feat/<ID>` local AND — `publish: direct` with `push: wave` only — remote (`git push origin :refs/heads/feat/<ID>`; under `push: end` or `publish: pr` the feat branch was never pushed, so the remote delete is a no-op — skip it), then `git worktree prune`.
  The worktree itself is `wt_remove`'s: `bash ops/polaris sweep --fix` removes it once idle; by hand only when the beat
  file is older than `wt_live_minutes`: `git worktree remove .polaris/wt/<ID>`
  (never `--force`; a dirty one is moved to `.polaris/wt-archive/`, never deleted).

## Land (Integrator) — what `ops/polaris land <ID>` does by hand
Inside the PRIMARY checkout, on the `integrate/<date>` branch — NEVER on `<base>` (create `integrate/<date>` first if you're on it). Squashes one reviewed task into exactly one commit.
1. Audit `<ID>`: same ownership + RULES proof as above, run against `feat/<ID>` — before any merge.
2. `git merge --squash feat/<ID>`
   - conflict → `git reset --hard` (restores `integrate/<date>` to its pre-merge tip) → kickback `<ID>` -m "squash conflict — planning bug" → stop, non-zero.
   - empty diff → `git reset --hard` → stop; die, the Integrator decides (no auto-kickback).
3. Write the commit message — by hand, or via the pure helper `ops/polaris task-commit-msg ops/board/review/<ID>.md` (prints only, mutates nothing):
   ```
   <type>(<scope>): <title> [<ID>]

   <Why body>                       # omit block (and its blank line) when empty

   What changed:
   - <acceptance criterion>         # one per checkbox line, "- [ ] "/"- [x] " marker stripped

   Notes:                           # omit block when no qualifying lines
   - <builder note>

   Files: <files_owned, comma-space joined, one line>
   ```
   `type`: feature→feat · bug→fix · test→test · docs→docs · chore/spike/missing→chore. `scope`: the task's `scope:` frontmatter, else the first path component of the first `files_owned` entry.
4. `git commit` with that message plus a trailing blank line and a `Landed-from: <feat/<ID> tip SHA>` trailer.

Land makes NO board write, NO evt, NO board commit — the board stays clean so a red task on `integrate/<date>` unwinds completely with `git reset --hard HEAD~1`, nothing uncommitted lost. `done` stamps `landed: <sha>` onto the task file later, once it moves review → done. Re-land after a kickback simply repeats these four steps.

A `risk: high` card lands only on its plan's yes AND a clean separate review — `land` refuses otherwise with `⛔ land refused: <ID> — <reason>`, nothing merged. The review record is `ops/board/reviews/<ID>.tsv` on the board ref, written only by `audit --review`, `handoff` and `finish` — never by hand. The REVIEWER (`role REVIEWER`) is a separate `polaris-reviewer` agent, read-only on code, in the PRIMARY checkout: `bash ops/polaris audit <ID> --review --show` prints the round, `tree-id: <full tree id>` and the `read:` diff; it reads that diff and records ONE round with that same id — `audit <ID> --review --tree <full tree id> --clean [--fixed <FID>]… [--finding "low|<where>|<text>"]…` or `audit <ID> --review --tree <full tree id> --finding "<severity>|<where>|<text>"… [--fixed <FID>]… [--open <FID>]…`, either with `[--withdraw <FID>… -m "<why>"]`. A card changed since `--show` → `⛔ review refused: <ID> changed since you read it (<t7> → <u7>) — read it again, then record with the new tree`. Every earlier open finding is named `--fixed` or `--open`; `--fixed <FID>` needs a `negative control: <FID>` line under the card's `## Notes`. A hook refuses the record from the agent that built or handed off the card (`.polaris/agents/<ID>.tsv`). A card with no builder record, or one the owner lands anyway, takes the owner's `bash ops/polaris approve <ID> review -m "<their words>"` — only that hand entry overrides a review. After `review_rounds` rounds (default 3) with a critical, high or medium finding open the card is set aside and the run goes on; low findings are listed at the close and filed as cards.

## Report (Integrator/anyone) — what `ops/polaris report [--sprint <n> | --all]` does by hand
Renders the management-readable per-sprint record from board state; mutates ONLY the report file(s), never the board, never a board commit. Output dir = `reports:` in `ops/CONVENTIONS.md` (default `docs/sprints/`); one file `<reports>/sprint-<n>.md`, regenerated WHOLE each run (idempotent — a later wave overwrites it). No flag = the current sprint (top `# SPRINT <n>` header of `ops/SPRINT.md`).
Resolve the sprint's task IDs, layered, degrade-gracefully: (1) the `[T-…]` bullets of `<base>` first-parent merges whose subject starts `Sprint <n> — `; (2) plus any `done/` task whose `landed:` sha is an ancestor of tag `sprint/<n>` (and not of `sprint/<n-1>` when that tag exists); (3) `--all` → one file per `# SPRINT <n>` header in `ops/SPRINT.md`, and `done/` tasks attributable to no sealed sprint go into the newest sprint's file under an `(unsealed)` marker. Missing data (no tag, no landed sha, no EVENTS line) → omit the field, never die.
File content, ID order, one section per task — byte-stable given the same inputs (NO generation timestamp inside):
```
# Sprint <n> — <goal>            (dates from the SPRINT.md header, when present)
## <ID> — <title>
  points · risk · landed <short-sha> (<date>) · claimed <date> → done <date>
  files touched: git diff-tree --no-commit-id --name-only -r <landed>   (fallback: files_owned)
  ### Why           — the task's `## Why` body, verbatim
  ### Acceptance    — the task's acceptance checkboxes, verbatim
```
Sources: task frontmatter (`done/`, and `review/` at seal time) · `[<ID>]` subject grep on the ref (landed sha) · `ops/board/EVENTS.ndjson` (first claim ts, last done ts). `report` for a past `--sprint <n>` back-fills on any repo with a surviving `done/` + history.

## Seal (Integrator) — what `ops/polaris seal [<date>]` does by hand
Primary checkout, working tree clean, default `<date>` = today. Behavior FORKS on `publish:` in `ops/CONVENTIONS.md` (absent / unknown value → `direct`, warn once). Preconditions are checked FIRST, both modes, before anything mutates: `integrate/<date>` exists · `<base>..integrate/<date>` has ≥1 non-`chore(board):` commit (else die "nothing to seal") · tag `sprint/<n>` is absent OR points to an ancestor of the tip being sealed (an earlier wave's checkpoint — the tag moves after this wave); anything else is a reused sprint number (die "bump the SPRINT.md header").
`<n>` and `<goal>` parse from `ops/SPRINT.md`'s header line `# SPRINT <n> — <goal>` (goal ends at 2+ spaces or `capacity:`; `—` or `-` both accepted).
**Report commit (BOTH modes), after preconditions pass and BEFORE the merge (direct) / the push (pr):** generate the current sprint's report from the wave's KNOWN subjects (see Report; ref = `integrate/<date>`, no membership guessing) and commit it on `integrate/<date>` as `docs(sprint-<n>): report` — it carries NO `[<ID>]` suffix and is ignored by ID resolution.

### `publish: direct` (default) — fold + tag locally
```bash
git checkout <base>
git merge --no-ff "integrate/<date>" -m "Sprint <n> — <goal>

- <subject of each non-chore(board) commit in base..integrate, oldest first>"
git tag sprint/<n>                       # lightweight, on the merge commit
git push --atomic origin <base> "sprint/<n>"   # push: wave only, and only if a remote exists
```
Under `push: end` (the default) the seal pushes NOTHING — base and tag stay on this machine, and the
one note is `seal: kept on this machine — finish pushes base and tags in one push (push: end)`.
Merge conflict → `git merge --abort` → die; a human resolves it, never auto-resolve.
Rejected `<base>` push → keep the by-hand note AND add one line: origin may be a protected branch — set `publish: pr` in `ops/CONVENTIONS.md`. (Record the rejection under `.polaris/base-push-rejected`; two or more → `doctor` warns.)
**Sealing the same sprint again (a later wave):** identical merge and message (bullets are naturally the new wave's commits — `<base>..integrate/<date>` excludes prior waves). Then MOVE the tag instead of creating it, and push it compare-and-swap — the only forced ref update POLARIS ever makes, and it is leased:
```bash
git tag -f "sprint/<n>"                  # onto the new merge; log the move (old → new SHA)
git push --atomic --force-with-lease=refs/tags/sprint/<n>:<old-sha> origin <base> "refs/tags/sprint/<n>"   # push: wave only
```
`sprint/<n>` always marks the sprint's latest sealed checkpoint — end of sprint = final checkpoint. `rollback sprint/<n>` reverts the LATEST wave; earlier waves revert by SHA: `git revert --no-edit -m 1 <sha>`.

### `publish: pr` — one host PR per wave, the human merges
NO local merge; `<base>` is untouched (local AND remote); tasks stay in `review/`; locks stay; `integrate/<date>` stays until `seal --sync`. After the report commit:
1. push ONLY `integrate/<date>` to origin (no `<base>`, no tag, nothing else): `git push origin integrate/<date>`.
2. print the PR-create URL + suggested title `Sprint <n> — <goal>` + description (the per-task bullet list the direct merge message would carry). Compose the URL from `git remote get-url origin`; for Bitbucket (`bitbucket.org`, ssh or https):
   `https://bitbucket.org/<workspace>/<repo>/pull-requests/new?source=integrate/<date>&dest=<base>`.
   Non-Bitbucket / unparseable origin → print source (`integrate/<date>`) and dest (`<base>`) and say "open a PR from integrate/<date> into <base> on your host" — never die.
3. fire the `done` notify gate (`notify-gate done`).
The human merges the PR with the host's **MERGE COMMIT** strategy — NEVER squash: the per-task squash commits must survive on `<base>`.
**`seal --sync [<date>]` (pr mode ONLY — in direct mode it dies "publish: direct seals locally — nothing to sync"), by hand, after the human merges:**
1. clean tree required; `git pull --ff-only origin <base>` (never rebase, never merge).
2. verify EVERY `[<ID>]` subject on `integrate/<date>` is now in `<base>` history (`git log <base>`); any missing → die naming them. Step 1 has already fast-forwarded local `<base>`; the tag, `integrate/<date>` and the board are untouched.
3. tag the new `<base>` HEAD per clean-history rules: absent → `git tag sprint/<n>`; existing ancestor tag → move (`git tag -f sprint/<n>`) + compare-and-swap push (`git push --force-with-lease=refs/tags/sprint/<n>:<old-sha> origin refs/tags/sprint/<n>`); existing non-ancestor → die (reused number). Tag-push failure → by-hand note, as direct seal does.
4. delete `integrate/<date>` local + remote: `git branch -D integrate/<date>` and `git push origin :refs/heads/integrate/<date>`.
5. next: per task, `run-verify` / `done` (done's `[<ID>]`-in-base gate now passes) — see Integrate's done recipe.

## Wave check — the tests a wave changed, before it seals
What `seal` runs since 6.19.0, by hand: on `integrate/<date>`, after Seal's preconditions and BEFORE the
report commit and the merge. `test:` unset in `ops/CONVENTIONS.md` → skip all of this; the seal is
exactly as before. Also skip it when `.polaris/suite-stamp` field 1 or `.polaris/wave-check` field 1 is
the wave's tip sha (say `already green`), or when the change set is docs, looks or UI only.
1. **The change set** = `git diff --name-only --no-renames <base>...integrate/<date>`, minus
   `ops/MAP.md`, `ops/SURFACES.tsv`, the sprint reports folder and the `test_skip:` paths. The wave's
   cards = the `[<ID>]` suffixes of its subjects.
2. **Split it.** A path that matches a row of `ops/SURFACES.tsv` is MAPPED; the rest are unmapped.
   For the mapped paths, the commands are the rows' own `cmd`s plus, for `-` rows, `test_select:` with
   `{tests}` replaced by their tests globs (what `qa` would pick). These run at EVERY seal.
3. **The whole `test:`** is needed when an unmapped path exists or the selection failed — and runs
   only when DUE: `wave_check:` is `0`, or no whole-suite green is on record, or the newest is at least
   `wave_check:` minutes old (default 60). The newest = the later of `.polaris/wave-check` field 2 and,
   when `.polaris/suite-stamp` field 3 is `full`, its field 2. With `wave_check:` above 0 it also waits
   when nothing of the run is left to build — no card in `ready/`, `backlog/` or `active/` has the
   `plan:` of a wave card (no wave card has a `plan:` → no card in `ready/` or `active/`): say `whole
   test: left to finish` and go on, because `finish` is the next step and runs it. Not due → say so and go on;
   `wave_check: off` → never at a seal, `finish` runs it. When it runs, the explicit row `cmd`s still
   run beside it; the `-` rows' line does not.
4. Run each command once from the repo root, one at a time, under the machine's heavy slot.
5. **Green** → one line, then write `.polaris/wave-check` as ONE line of three TAB-separated fields —
   the tip that merges (after the report commit) · the time of the newest whole-suite green, or 0 ·
   the cards sealed since it as `<ID>:<epoch>` items, comma-joined (`-` when none; a whole-suite green
   resets it to `-`, a rows-only green appends this wave's cards). Then Seal goes on.
6. **Red** → stop at the first red command. Name the cards: for a row command, the wave cards whose own
   changed files match the surface of a row that produced it (none → every wave card); for the whole
   `test:`, every card in field 3 since the last whole green, then this wave's. Print `⛔ wave check red
   — integrate/<date> stays open: <command>`, the last 15 lines of its output, `cards: …` and the fix
   line. One `{"ev":"wave-red","id":"<ID>",…,"note":"<command>"}` per named card, ONE
   `board_commit "chore(board): wave check red integrate/<date> — <IDs>"`; `git checkout <base>`; release
   the integration lease. Nothing merged, tagged or reported, the stamp not written; the cards stay
   landed in `review/`, so a fix card lands on the same wave and the next seal checks again.
**`seal --no-check -m "why"`** — only for a red that is not the wave's code, never from a `feat/*`
branch, never without the why: never run the whole `test:`, but still run the targeted checks — the
`test_select:` lines for the wave's changed paths, else the SURFACES rows' own commands — and say
`wave check: skipped by hand — <why>; the targeted checks still run (<n>)`. A red one keeps the wave
open, as in step 6. When any check ran, the tree that merges must be the tree it tested: a moved tip
is checked once more, and a second mismatch refuses the seal with nothing merged. Add one
`{"ev":"wave-check-skipped","id":"integrate/<date>",…,"note":"<why>"}` line to the seal's board writes.
`finish` still runs the whole suite.

## Express lane by hand (Integrator) — one small task, one pass
What `ops/polaris land --express <ID>` does by hand: one small task — the lane `triage` names — collapses the whole
Integrate → Land → Seal → done pipeline into ONE session, so trivial work stops paying full ceremony.
Opt-in via `express:` in `ops/CONVENTIONS.md`:
```
express: auto               # auto (default; unset = auto) | off (full ceremony always)
# unknown value → warn once, behave as OFF (fail to the full ceremony — the safe side)
```
Primary checkout, ON `<base>`, clean tree. **REFUSE before step 1** — check all four; die on the first
hit and the message MUST contain the quoted fragment:
- `review/` holds any task other than `<ID>`, or `<ID>` is not in `review/` → `express lands exactly one task`
- the task's frontmatter is `risk: high` → `risk: high never rides the express lane`
- CONVENTIONS `express: off` (or an unknown value) → `express: off`
- CONVENTIONS `publish: pr` → `express needs publish: direct`
All four pass → the one pass, reusing the recipes above verbatim (no new git here):
1. create `integrate/<today>` from `<base>`, or reuse it if it already exists.
2. audit + squash-land `<ID>` — the **Land** recipe above, unchanged (audit first; a violation kicks it back, never merges).
3. run the FULL CONVENTIONS suite ONCE — `test:` `lint:` `typecheck:` `build:` (+ `uat:` if set), the same set as **QA** below. Red → `git reset --hard HEAD~1`, kickback `<ID>` with the failing tail (the **Integrate** kickback recipe), then die.
4. seal `<today>` — the **Seal** recipe above (`publish: direct`), unchanged.
5. `run-verify` `<ID>` · `done` `<ID>` (Integrate's done recipe) · delete `integrate/<today>`.
Green → exit 0; the final note names `ops/polaris finish` (below) as the mandatory finish line.
Express collapses SESSIONS, never checks: audit, RULES, the full suite, seal preconditions, `done`'s
landed-record gate and the final `finish` all run exactly as in the long path. `land <ID>` without
`--express` is byte-identical to the Land recipe above.

## QA — "is everything okay?" by hand
What `ops/polaris qa` does in one shot. From the repo root on `<base>`, run in order: the `test:` `lint:` `typecheck:` `build:` and `uat:` commands from `ops/CONVENTIONS.md` (skip blank keys), then the board-hygiene audit (the per-task ownership + RULES proof from Integrate above) and the env sanity checks. Run EVERY check even after one goes red — one pass paints the whole picture — then report red if anything was. `finish` (above) runs this for you at the close; a Conductor never takes a subagent's "green" on faith.

## Finish — "is the run over?" by hand
What `ops/polaris finish` does in one shot, and the reason it exists: an agent deciding for itself
that it feels done is the one claim POLARIS never accepts. From the repo root, in order — stop at the
first group that fails and report exactly what it was, never a summary:
1. **Where you are.** You must be in the primary checkout (not a `.polaris/wt/<ID>` worktree — a
   Builder may not end a run) and on `<base>` with a clean `git status --porcelain`.
2. **The board.** `ops/board/active/` and `ops/board/review/` must both be empty (`ls`). `ready/`
   must be empty too **unless** `drain: plan` is set in `ops/CONVENTIONS.md`, in which case queued
   work is a caveat to report, not a blocker. `blocked/` is NEVER a blocker — count it and name every
   parked task in your close, with why.
3. **The branches.** No `integrate/*` branch may be outside `<base>`:
   `git for-each-ref --format='%(refname:short)' 'refs/heads/integrate/*'`, then for each,
   `git merge-base --is-ancestor <branch> <base>`. Not an ancestor → that wave was never sealed.
   Merged but undeleted is only cruft: `git branch -d`.
4. **The locks.** No lock dir under the lock path (see § Locks) whose task is absent from `active/`
   and `review/`, and no board mutex left holding.
5. **The suite.** The **QA** recipe below, green.
6. **The one push** (`publish: direct` with a remote only). Read origin once —
   `git ls-remote origin "refs/heads/<base>" 'refs/tags/sprint/*'` — and if `<base>` is ahead or a
   sprint tag is missing or moved there, send it all in ONE push:
   `git push --atomic origin "refs/heads/<base>:refs/heads/<base>" <tags>` (a moved tag as
   `--force-with-lease=refs/tags/sprint/<n>:<origin sha>`). Rejected → the run is NOT over: the
   commits stay on this machine only; fix it and push again. Nothing ahead → no push.
All six → the run is over. Report it, and open that reply with `# 🎉 Complete!` on its own line —
a markdown H1, because it renders large in the human's client where a command's stdout cannot. Any
one of them failing → no H1 and no `🎉`: say warmly and briefly what landed, name the ONE thing that
is pending, and give the single next command.

## Finding code by hand — what `find` / `show` replace
`ops/polaris find <symbol>` and `ops/polaris show <path>#<symbol>` are the one-hop answer to "where
is X". They read a generated SQLite index (`.polaris/index.db`) and need python3 — with neither, or
with no way to run commands at all, the by-hand equivalent is plain search, and that is the ONLY
place in this manual where grep is the right first move rather than the fallback:
```
find    →  grep -rn "^\(def\|function\|class\|const\) *<symbol>" .   # definition first, then all hits
show    →  open the printed path at the printed line, read to the end of the block
```
Two things the index does that a grep cannot, and which you must do by eye instead: rank hits so the
DEFINITION comes before its call sites, and answer `--importers <path>` (every file importing a path
— the blast radius a `files_owned` set has to cover). Do those manually and the answer is the same,
just slower. The index is an accelerator; nothing in the protocol depends on it existing.

## Brain by hand — the generated knowledge base
What `ops/polaris brain` generates by hand: a git-ignored, any-model-readable digest under
`.polaris/brain/` that kills cold-start context re-derivation. It READS the repo and writes nowhere
else — never mutates the board, never touches a git ref, never writes outside `.polaris/brain/` plus
the `.polaris/board-changed` stamp. `.polaris/` is gitignored, so these files are NEVER `git add`ed.
```
ops/polaris brain             # full build: create or overwrite all of .polaris/brain/
ops/polaris brain --refresh   # incremental: board.md/contracts.md/commands.md/gotchas.md always
                              #   rebuilt (cheap — small sources); code-map.md rebuilt ONLY when
                              #   `git diff --name-only <stamp-sha>..HEAD` is non-empty. No brain → full build.
# exit 0 on success
```
Build 9 entries — 8 `.md` files + `.stamp` — under `.polaris/brain/`, each capped, mirroring the CLI (where a source is silent, do as the CLI does — invent nothing):
- `INDEX.md` (≤40 lines) — routing table: one `looking for X → read Y` row per domain file below, plus a first row routing symbol lookups to `ops/polaris find` / `show` (a COMMAND, not a file — 0 hops), plus the hop-guarantee line.
- `code-map.md` (≤15 lines/dir, ≤300 total) — per directory: purpose (1 line) + key symbols (grep `^cmd_` / `^def ` / `^function` / `^class`) + a hotspot flag from `ops/MAP.md`'s hotspot section.
- `board.md` (≤80 lines) — live digest: `# SPRINT <n> — <goal>` line · per-column counts · active (id·owner) · ready top 5 by wsjf (id·title·pts) · blocked (id·reason) · last 10 done (id·title·landed sha).
- `contracts.md` (≤120 lines) — per `ops/contracts/*.md`: `## <name>` + its `## Purpose` first paragraph; no contracts dir → `none`.
- `commands.md` (≤80 lines) — effective CONVENTIONS values (base · claim · integration · publish · express · stale_hours · test · build) FIRST, then `ops/polaris help` output; the cap may cut the help tail, NEVER the values.
- `gotchas.md` (≤60 lines) — SPRINT.md `## Learned` bullets verbatim + CONVENTIONS `## Planner calibration` bullets verbatim.
- `prefs.md` (≤40 lines) — house style DETECTED by counting, never declared: indent · quotes · longest line (sample ≤200 tracked source files) · public-function naming · test-file layout. Print the count behind every row; no majority ⇒ say `mixed`. EXCLUDE `ops/`, `kit/ops/` and `.claude/` — that is POLARIS's own installed code, not this repo's style.
- `learned.md` (≤60 lines) — co-change pairs from `git log --name-only -n 300` (skip commits touching >15 files; keep pairs seen ≥3 times, top 12) + kickback IDs/reasons from `EVENTS.ndjson`. Not a copy of the Learned log or of `metrics`.
- `.stamp` (1 line) — machine line `<epoch> <BASE short sha>`, rewritten by every brain run.
`INDEX.md` must state the hop guarantee: any fact is reachable in ≤4 file-opens from `INDEX.md` (INDEX = hop 1, domain file = hop 2, the repo file it cites by path = hops 3–4). Scale by SUMMARIZING PER DIRECTORY, never by listing files; a greenfield repo gets the same 8 `.md` files, near-empty. Its FIRST row routes symbol lookups to `ops/polaris find` / `show` — a command, not a file, so that answer costs 0 hops.

**Staleness — the two stamp files, what `doctor` checks.** Freshness rides two stamps: `.polaris/brain/.stamp` (rewritten by every brain run) and `.polaris/board-changed` (an epoch line the board bumps):
- `done <ID>` and `seal` (both publish modes, `--sync` included) `touch` `.polaris/board-changed` AFTER their board/base mutation succeeds — best-effort; a touch failure never fails them.
- `seal` AND `done <ID>` also auto-refresh: after the caller's mutation and its `board-changed` touch, `[ -d .polaris/brain ]` → run `brain --refresh`; a failure prints a `⚠` note and never fails the caller. No brain dir → do nothing. Net effect: the documented wave close (land → seal → run-verify → done) ends FRESH — `doctor` prints no `brain is stale`.
- `doctor`: `[ -d .polaris/brain ]` AND `.polaris/board-changed` newer (`-nt`) than `.polaris/brain/.stamp` → one warn line containing `brain is stale`, naming `ops/polaris brain --refresh`. No brain dir → silent (the feature is opt-in by the first `brain` run).

## Telemetry (every transition above)
Before each `board_commit`, append ONE line to `ops/board/EVENTS.ndjson`:
`{"ts":<epoch>,"ev":"<claim|handoff|release|kickback|done>","id":"<ID>","who":"<you@host>","note":""}`
It rides the moved set onto `polaris/board`. Append-only; the file is union-merged (`.gitattributes`) and `sync_board` union-appends remote-only lines on a push race, so parallel machines never lose a line. Never edit existing lines.

## Board ref lifecycle by hand — fresh install · fresh clone · migrate 5.13→5.14
The by-hand equivalents of what `init-board`, `doctor`/`resume`, and `upgrade` do for the `polaris/board` ref.

**Fresh install (`init-board`):** append `ops/board/` and `ops/SPRINT.md` to `.gitignore`, write the
board files to disk; the ref itself is created by the FIRST `board_commit` (parentless / orphan). No
base commit ever stages the moved set — it is ignored there.

**Fresh clone — materialize the board (`doctor` / `resume`):** when `ops/board/` is missing on disk but
`polaris/board` exists (local; else create the local ref from `origin/polaris/board`), write the moved
set's files from the ref into the working tree WITHOUT a branch switch — read the tree into a secondary
index and `git checkout-index`, or `git show polaris/board:<path> > <path>` per file:
```bash
git rev-parse -q --verify refs/heads/polaris/board \
  || git fetch origin polaris/board:refs/heads/polaris/board
tmp="$(git rev-parse --git-dir)/polaris-board.index"; rm -f "$tmp"
GIT_INDEX_FILE="$tmp" git read-tree refs/heads/polaris/board
GIT_INDEX_FILE="$tmp" git checkout-index -a -f
```
Then say what was materialized.

**Migrate 5.13→5.14 (`upgrade`, idempotent):** runs ONLY when `polaris/board` is ABSENT and the moved
set is still TRACKED on `<base>`. Never rewrites history:
1. orphan-commit the current moved-set state to `polaris/board` (`board_commit` with an empty parent, over every tracked `ops/board/**` + `ops/SPRINT.md` path);
2. `git rm -r --cached ops/board ops/SPRINT.md` on `<base>` (untrack, keep the files on disk);
3. append `ops/board/` + `ops/SPRINT.md` to `.gitignore`;
4. ONE final base commit `chore(board): board moves to polaris/board`.
Re-run = no-op (ref already present). This migration commit is the LAST `chore(board):` subject that ever appears on `<base>`'s first-parent history.

## Kit lifecycle by hand (no `ops/polaris`)
`ops/VERSION` is plain `key: value` text — read it to learn what this repo runs:
```
version: <semver>   commit: <sha>   built: <date>
channel:  <raw URL of ops/VERSION on main>       # what "latest" means
tarball:  <URL of the kit tarball>               # what `update` downloads
```
- **Which version am I on?** `sed -n 's/^version: //p' ops/VERSION`
- **Is there a newer one?** `curl -fsS "$(sed -n 's/^channel: //p' ops/VERSION)" | sed -n 's/^version: //p'` — compare the two semvers. A newer one means the kit is behind; nothing breaks in the meantime.
- **Update by hand:** download the `tarball:`, extract it, and run its `ops/install.sh <this-repo>`. That refreshes kit code only — board, `RULES.tsv`, `CONVENTIONS.md`, `MAP.md`, `SPRINT.md` are never touched. Never do this mid-sprint.
- **The POLARIS section of `CLAUDE.md` is a managed block** between `<!-- POLARIS:BEGIN ... -->` and `<!-- POLARIS:END -->`. An update replaces exactly that block. Put your own rules BELOW the END marker and they survive every update. Never edit inside the block — your edits are overwritten.

## Notes that keep this safe
- Board mutations = `board_commit` on `refs/heads/polaris/board` in the primary checkout ONLY (the sole `<base>` commits any mutation makes are `done`'s `docs(map):` / `docs(surfaces):` when `map_delta` or `surface:` is non-empty); code = `feat/<ID>` in worktrees ONLY.
- Locks are runtime race-breakers; the task file's `owner:` is the durable record.
- A lock with no matching `active/` or `review/` task is an orphan — safe to remove. A stale active lock is a HUMAN decision.

### `publish: pr` v2 by hand - one link per run
`seal` in pr mode merges into LOCAL `<base>` and tags locally exactly like direct; push nothing. At the end push local `<base>` to `origin ship/<date>` fast-forward only (reuse an open `ship/*`), and hand the human the one PR link. After the human merges (merge commit): `git pull --ff-only origin <base>`, push tags, delete `ship/<date>` local and remote - what `polaris sync` does.
