# `polaris next` is the ROUTER (ops/contracts/role-handover.md): every role runs it at its boundary
# and follows line 1, and the Stop hook asks it what to do with a session that stopped anyway. Line
# 1 IS the decision — one verb, optionally one ID — so a changed first word misroutes a whole
# session, and a stray line where a caller expects a `   ` note breaks `--brief` and the hook's note
# parsing in the same stroke. Prose cannot hold a decision table; this can.
#
# HERMETIC, the triage-lane pattern (T-062's lesson): the first router golden read the LIVE board
# and went red every time any session filed a task. So this builds its own fixture board in a
# throwaway repo and runs the CLI from INSIDE it — polaris anchors PRIMARY to the worktree-list
# primary, which becomes the fixture — and live-board writes can never red it again.
#
# ONE `next` per board state, reused for all three assertions (the 5.21.0 lesson: ~0.7 s of module
# loading per call is real money in a suite that runs on every check). This is the CHEAP HALF of the
# contract's executable check: the rows a `check` can afford on every run. The rest of the table —
# the lease steal, the avoid list, the hop ladder, `handover: off` — is the `handover` drill's.
# Nothing printed here carries a path, a timestamp, a user name or a version, so the bytes are the
# same on every machine.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
( set -e
  git init -q -b main "$FIX/repo" 2>/dev/null || { git init -q "$FIX/repo"; git -C "$FIX/repo" symbolic-ref HEAD refs/heads/main; }
  cd "$FIX/repo"
  git config user.email t@t; git config user.name t
  mkdir -p src; echo x > src/a.txt; echo y > src/b.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  git add -A; git commit -qm board
  # A real contract file: the promote row holds every candidate to the FULL ready gate, and without
  # one every backlog task fails on "contract missing" and the promote rows would prove nothing.
  printf '# fixture contract\n' > ops/contracts/fix.md
) >/dev/null 2>&1
cd "$FIX/repo"
# A session id is what makes row 0 (my own lock) and the budget row addressable at all: `next` reads
# .polaris/handover/<sid>/, and an unset id resolves to `-`, which matches no lock.
export CLAUDE_CODE_SESSION_ID=hr-sid
L="$(git rev-parse --git-common-dir)/polaris-locks"
mk() { # mk <column> <id> <wsjf> <risk> <owned path>
  printf -- '---\nid: %s\ntitle: fixture %s\ntype: feature\npoints: 1\nwsjf: %s\nrisk: %s\nowner: null\nbranch: null\nstatus: %s\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - %s\nverify: []\n---\n## Notes\n' \
    "$2" "$2" "$3" "$4" "$1" "$5" > "ops/board/$1/$2.md"
}
route() { # one board state, three assertions off ONE invocation: line 1 verbatim · line 1 measured
  # against the CLOSED verb set (a new verb, or a line 1 decorated with anything else, reds here) ·
  # the note count. `next` writes nothing, so each state is exactly what the lines above it built.
  OUT="$(bash "$KIT" next "$@" 2>&1)"
  printf '%s\n' "$OUT" | sed -n 1p
  printf '%s\n' "$OUT" | sed -n 1p | grep -cE '^(resume|build|integrate|promote|wait|stop|tidy|finish)( T-[A-Z0-9]+)?$'
  printf '%s\n' "$OUT" | sed -n '2,$p' | grep -c '^   '
  # the promote notes, verbatim minus their indent — the only note text this golden pins, because
  # `--do` is the one verb that CHANGES the board and its report is what the human reads back.
  printf '%s\n' "$OUT" | sed -n 's/^   \(promoted: .*\)$/\1/p;s/^   \(nothing to promote\)$/\1/p;s/^   \(held: .*\)$/\1/p'
}
# --- row 6: an empty board is the run's end, and it says so with NO notes under it. -------------
route
# --- row 3: the only ready task, with its one note. --------------------------------------------
mk ready T-HR1 5 normal src/a.txt
route
# --- row 0: my own live lock on an active task outranks everything — never a second task mid-task.
mv ops/board/ready/T-HR1.md ops/board/active/T-HR1.md
mkdir -p "$L/T-HR1"; printf '%s\nsomeone\nT-HR1\nhr-sid\n-\n' "$(date +%s)" > "$L/T-HR1/meta"
route
rm -rf "$L/T-HR1"; rm -f ops/board/active/T-HR1.md
# --- row 1: landable review work opens the lane. A risk: high task beside it does NOT close the
#     lane — it rides along as a second note naming what only the human may merge. ---------------
mk review T-HR2 5 normal src/b.txt
mk review T-HR3 5 high src/b.txt
route
# --- row 1a (role-handover.md v6): under `landing: self` (the default) a lane still building — an
#     active card whose lock holds a live beat — lands its own card, so the same review/ work is
#     `wait` with its two pinned notes, never an INTEGRATOR. Its `landing: integrator` twin is
#     row 1 byte-for-byte. A lock with no live beat is no lane: row 1 again. ------------------
mk active T-HRA 5 normal src/c.txt
mkdir -p "$L/T-HRA"; printf '%s\nsomeone\nT-HRA\nother-sid\n-\n' "$(date +%s)" > "$L/T-HRA/meta"
GW="$(cd "$(git rev-parse --git-common-dir)" && pwd)/worktrees/T-HRA"
mkdir -p "$GW"; date +%s > "$GW/polaris-beat"
route
printf '%s\n' "$OUT" | sed -n '2,$p'
printf 'landing: integrator\n' > ops/CONVENTIONS.md
route
rm -f ops/CONVENTIONS.md
echo 1 > "$GW/polaris-beat"
route
rm -rf "$L/T-HRA" "$GW"; rm -f ops/board/active/T-HRA.md
# --- row 6, contract v3 (supersedes v1.1's `wait`): human-gated review work ALONE is `finish`, its
#     note naming what waits on the human — a task only a human can merge no longer holds a run open
#     mid-way, and its merge still needs that human's yes. A DUE layout verdict sits on disk here on
#     purpose: the pass never runs while review/ holds work for the human, so this is still `finish`,
#     not row 1.5. The verdict carries the fixture's REAL base sha — the reader compares field 1
#     with $BASE's sha now, so a made-up sha would prove the silence, never the pass. -----------
rm -f ops/board/review/T-HR2.md
mkdir -p .polaris; B="$(git rev-parse main)"
printf '%s\t0\tlayout pass due — ~40%% fewer folders per change · 3 folders of 5+ files have no guide\n' "$B" > .polaris/hops-due
route
printf '%s\n' "$OUT" | sed -n 's/^   \(risk: high awaiting approval: .*\)$/\1/p'
rm -f ops/board/review/T-HR3.md
# --- row 1.5, tidy (tune.md § 6): nothing in flight and the cached verdict says due — but
#     only a verdict that IS due, for THIS base, with the pass switched on, may route a session.
#     Each silence first (not due · a verdict for an older base · `hops: off`), each `finish`. ----
printf '%s\t1\t-\n' "$B" > .polaris/hops-due
route
printf '%s\t0\tlayout pass due — stale\n' "$(git rev-parse main~1)" > .polaris/hops-due
route
printf '%s\t0\tlayout pass due — ~40%% fewer folders per change · 3 folders of 5+ files have no guide\n' "$B" > .polaris/hops-due
printf 'hops: off\n' > ops/CONVENTIONS.md
route
rm -f ops/CONVENTIONS.md
# --- then the real thing, the verdict written CRLF the way Windows python writes it until the
#     dogfood: line 1 `tidy`, its two pinned notes verbatim with the cache message minus its lead,
#     no carriage return carried into them, and the once-per-session marker (an epoch) written by
#     that same call — under `tidy`, never `hops`, the Stop hook's counter beside it. ----------
printf '%s\t0\tlayout pass due — ~40%% fewer folders per change · 3 folders of 5+ files have no guide\r\n' "$B" > .polaris/hops-due
route
printf '%s\n' "$OUT" | sed -n '2,$p'
case "$OUT" in *"$(printf '\r')"*) echo "carriage-return: yes";; *) echo "carriage-return: no";; esac
printf 'marker: %s · hop counter: %s\n' "$(grep -cE '^[0-9]+$' .polaris/handover/hr-sid/tidy 2>/dev/null)" "$([ -e .polaris/handover/hr-sid/hops ] && echo touched || echo untouched)"
# --- ...and a session is routed to the pass at most once: the very next `next` is `finish`. ----
route
rm -rf .polaris/hops-due .polaris/handover/hr-sid
# --- row 4: a backlog task that passes the full ready gate. IDEAS.md carries no frontmatter and
#     must be skipped in silence rather than crashing the scan. -------------------------------
mk backlog T-HR5 5 normal src/a.txt
printf '# not a task\n' > ops/board/backlog/IDEAS.md
route
# --- row 3 OVER row 4, with both live: work already groomed is taken before the board is grown.
#     Swap those two rows and this is the line that reds — the states either side of it cannot see
#     the ordering, because only here are a claimable task and a promotable one both on the board.
mk ready T-HR1 4 normal src/b.txt
route
# --- row 2: the budget stops only what would otherwise START — and here that is BOTH of them. Its
#     note names the CAP KEY, never a number of its own, and counts what is left so the human
#     knows the size of the rest. --------------------------------------------------------------
mkdir -p .polaris/handover/hr-sid; printf '99\n' > .polaris/handover/hr-sid/hops
route
rm -f .polaris/handover/hr-sid/hops ops/board/ready/T-HR1.md
# --- `--do` is the ONE writer: promote under the board lock, then the FRESH route on line 1 (a verb
#     under every flag, so a caller never has to parse), the promote notes, and drift as the audit
#     any board mutation earns. The board effects are asserted from the BOARD, never from prose. --
route --do
ls ops/board/ready
grep -c '"ev":"promote"' ops/board/EVENTS.ndjson
git log -1 --format=%s refs/heads/polaris/board
# --- a second `--do` promotes nothing and says so, still rc 0 and still a verb on line 1: the
#     promoter is idempotent, which is what lets a hopped session run it without checking first. --
route --do
# --- the ready gate's FOUR failures, each HELD by name and printed by BARE `next` (T-178). Three of
#     them used to drop out of the scan in silence, so planned work vanished from both the eligible
#     and the held list. One task per failure — a named contract that is not on disk · points past 5
#     · a dependency not done yet (T-HR5 sits in ready/) · files_owned colliding with ready/ T-HR5 —
#     in wsjf order. Line 1 still decides alone (`build T-HR5`); every held line is a note under it.
printf -- '---\nid: T-HR6\ntitle: fixture T-HR6\ntype: feature\npoints: 1\nwsjf: 4\nrisk: normal\nowner: null\nbranch: null\nstatus: backlog\ncontract: ops/contracts/gone.md\nfiles_owned:\n  - src/c.txt\nverify: []\n---\n## Notes\n' > ops/board/backlog/T-HR6.md
printf -- '---\nid: T-HR7\ntitle: fixture T-HR7\ntype: feature\npoints: 8\nwsjf: 3\nrisk: normal\nowner: null\nbranch: null\nstatus: backlog\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/d.txt\nverify: []\n---\n## Notes\n' > ops/board/backlog/T-HR7.md
printf -- '---\nid: T-HR8\ntitle: fixture T-HR8\ntype: feature\npoints: 1\nwsjf: 2\nrisk: normal\nowner: null\nbranch: null\nstatus: backlog\ncontract: ops/contracts/fix.md\ndepends_on: [T-HR5]\nfiles_owned:\n  - src/e.txt\nverify: []\n---\n## Notes\n' > ops/board/backlog/T-HR8.md
mk backlog T-HR9 1 normal src/a.txt
route
# --- stall lines (walk-away § 2.4): after line 1, armed or not. An active card whose beat is older
#     than wt_live_minutes, with no live job in its worktree, is `dead:`; an own job with no rc and
#     a dead pid is `crashed:`. Line 1 never moves for either. Jobs and beats are written by hand —
#     a live pid is a background sleep of this script, a dead one a reaped child. ----------------
rm -f ops/board/ready/*.md ops/board/backlog/T-HR*.md
mk active T-HR10 5 normal src/c.txt
G="$(cd "$(git rev-parse --git-common-dir)" && pwd)"
stall() { route; printf '%s\n' "$OUT" | grep -E '^   (dead|crashed): ' || echo '(no stall line)'; }
stall
mkdir -p "$G/worktrees/T-HR10"; date +%s > "$G/worktrees/T-HR10/polaris-beat"
stall
: > "$G/worktrees/T-HR10/polaris-beat"
stall
echo 1 > "$G/worktrees/T-HR10/polaris-beat"
sleep 60 & SP=$!
mkdir -p .polaris/bg/hj; echo "$SP" > .polaris/bg/hj/pid; echo "$PWD/.polaris/wt/T-HR10" > .polaris/bg/hj/cwd
stall
kill "$SP" 2>/dev/null; wait "$SP" 2>/dev/null
( exit 0 ) & GP=$!; wait "$GP" 2>/dev/null
mkdir -p .polaris/bg/cj; echo "$GP" > .polaris/bg/cj/pid; echo "$PWD" > .polaris/bg/cj/cwd
stall
rm -f ops/board/active/T-HR10.md
stall
# --- never-stall 17.1: a `held: yes` card with a yes on record (plan_covers rc 0 AND >=1 approved:
#     entry, here a hand one) is landable; a held card with no entry still waits "held for a yes". --
rm -rf .polaris/bg/cj
hc() { # hc <id> <owned> <approved-block>
  printf -- '---
id: %s
title: fixture %s
type: feature
points: 1
wsjf: 5
risk: normal
held: yes
owner: null
branch: null
status: review
contract: ops/contracts/fix.md
files_owned:
  - %s
%sverify: []
---
## Notes
' "$1" "$1" "$2" "$3" > "ops/board/review/$1.md"
}
hc T-HRH1 src/f.txt 'approved:
  - merge — owner, 2026-12-01: land it
'
hc T-HRH2 src/g.txt ''
route
printf '%s
' "$OUT" | sed -n '2,$p'
