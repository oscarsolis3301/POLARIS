# land-dead-ends — landing and closing carry on by themselves (ops/contracts/no-dead-ends.md § 1-5).
# 7.4.0 no-dead-ends: new golden (T-471).
# HERMETIC: throwaway repos under mktemp -d, HOME faked, machine preferences off, no remote except a
# bare fixture origin in § 4. No sha, date or path in the output (norm).
# Pinned:
#   1. land compares the landed version (Landed-from:) with the card's current tip. On the wave: a newer
#      tip lands on top as an `(update)` commit with its own Landed-from; the same tip skips; a tip that
#      adds nothing skips with its own line. In main: today's line, then the moved line. A gated card's
#      update asks the review gate like any land (stale → refused, read → lands); under the owner's review
#      override the update still needs a review of exactly that tree, and the seal and done read only
#      what landed (the override never lets an unread commit reach main).
#   2. the seal never waits for a fix card (amend-T-471 § 1: the waiting rule is set aside): every open
#      card whose `fixes:` names a card of this wave — backlog, ready, active, review (landable or held),
#      blocked — gets one `needs you` notice, through seal and seal --no-check, and the seal goes on; the
#      fix lands on a later wave, and `next` moves the run on. An update whose tip did not grow from the
#      landed version lands only the step between them, or is refused (§ 2).
#   3. seal --undo: no -m, no wave, a wave already in main → refused; otherwise the wave is renamed
#      undone/<date>-<epoch> (kept), main untouched, the cards wait to land again and land on a fresh wave.
#   4. done on a done card skips; sync closes every landed review/ card after the PR merge.
#   5. amend takes a ready card; the refusal line names ready/.
KITSRC="$(pwd)/kit"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
unset CLAUDECODE POLARIS_INT_TOKEN POLARIS_SEAL_NOCHECK
export HOME="$FIX/home" USERPROFILE="$FIX/home" CLAUDE_CONFIG_DIR="$FIX/home/.claude" POLARIS_PREFS="" CLAUDE_CODE_SESSION_ID=lde-sid
export POLARIS_AWAKE_HOME="$FIX/awake-home"
mkdir -p "$HOME"
D="$(date +%F)"
KIT="$KITSRC/ops/polaris"
mkfix() { # mkfix <name> <conventions> — a repo with a board, a sprint header and plan p's record
  R="$FIX/$1"
  ( set -e
    git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
    cd "$R"
    git config user.email t@t; git config user.name t; git config core.autocrlf false
    mkdir -p src; echo base > src/a.dat; git add -A; git commit -qm init
    bash "$KIT" init-board
    printf '%b' "$2" > ops/CONVENTIONS.md
    printf '# SPRINT 1 — fixture  capacity: 5\n' > ops/SPRINT.md
    printf '# fixture contract\n' > ops/contracts/fix.md
    git add -A; git commit -qm board
    mkdir -p ops/board/approvals
    printf 'approved\t1765500000\thand\t-\towner\t2026-12-12\tthe plan, approved\n' > ops/board/approvals/p.tsv
  ) >/dev/null 2>&1
  cd "$R"
}
card() { # card <ID> <risk> <col> [<extra frontmatter>] — a card of plan p in <col>, and its one-commit feat branch
  local ex=""
  [ -z "${4:-}" ] || ex="$(printf '%b' "$4")
"
  printf -- '---\nid: %s\ntitle: change %s\ntype: feature\npoints: 1\nwsjf: 5\nrisk: %s\nplan: p\nowner: null\nbranch: feat/%s\nstatus: %s\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/%s.dat\n%sverify:\n  - grep -q . src/%s.dat\n---\n## Why\nfixture\n## Notes\n' \
    "$1" "$1" "$2" "$1" "$3" "$1" "$ex" "$1" > "ops/board/$3/$1.md"
  printf 'card\t%s\t-\t2026-12-12\n' "$1" >> ops/board/approvals/p.tsv
  git branch -q "feat/$1" main
  fcommit "$1" "$1 v1"
}
fcommit() { # fcommit <ID> <content> — one commit on feat/<ID> without a checkout (plumbing)
  local b t c
  b="$(printf '%s\n' "$2" | git hash-object -w --stdin)"
  GIT_INDEX_FILE="$FIX/idx" git read-tree "feat/$1"
  GIT_INDEX_FILE="$FIX/idx" git update-index --add --cacheinfo "100644,$b,src/$1.dat"
  t="$(GIT_INDEX_FILE="$FIX/idx" git write-tree)"; rm -f "$FIX/idx"
  c="$(git commit-tree "$t" -p "feat/$1" -m "$1: $2")"
  git update-ref "refs/heads/feat/$1" "$c"
}
tid() { bash "$KIT" audit "$1" --review --show 2>/dev/null | sed -n 's/^tree-id: //p'; }
clean() { # clean <ID> — a reviewer reads the card and records a clean round
  bash "$KIT" audit "$1" --review --tree "$(tid "$1")" --clean >/dev/null 2>&1; echo "  review $1: rc=$?"
}
norm() { sed -e "s/$D/DATE/g" | sed -E 's/DATE-[0-9]{9,11}/DATE-EPOCH/g' | sed -E 's/(^|[^0-9A-Za-z])[0-9a-f]{7,64}([^0-9A-Za-z]|$)/\1SHA\2/g'; }
L() { # L <label> <land args…> — one land call: rc, every line it printed that names the landing, main moved?
  local pre o rc=0; pre="$(git rev-parse main)"
  o="$(bash "$KIT" land "${@:2}" 2>&1)" || rc=$?
  echo "$1: rc=$rc"
  printf '%s\n' "$o" | grep -E '^(✅ landed|⛔ land refused|✅ already|landed an older|   feat/.* moved since)' | norm | sed 's/^/  /'
  [ "$(git rev-parse main)" = "$pre" ] || echo "  main moved"
}
trailer() { git log -1 --format='%(trailers:key=Landed-from,valueonly)' "$1" | tr -d '\r' | sed '/^$/d'; }
yn() { if "$@"; then echo yes; else echo no; fi; }
hasref() { git rev-parse -q --verify "$1" >/dev/null; }
col() { for c in backlog ready active review done blocked; do [ -f "ops/board/$c/$1.md" ] && { echo "$c"; return; }; done; echo none; }

echo "== 1. land compares the landed version with the card's current tip"
mkfix one 'autonomy: trusted\nexpress: off\nlanding: integrator\n'
card T-1 normal review
L first T-1
fcommit T-1 "T-1 v2"
L update T-1
echo "  subject: $(git log -1 --format=%s HEAD)"
echo "  trailer is the new tip: $(yn [ "$(trailer HEAD)" = "$(git rev-parse feat/T-1)" ])"
echo "  wave has v2: $(git show HEAD:src/T-1.dat)"
L same-tip T-1
c="$(git commit-tree "$(git rev-parse 'feat/T-1^{tree}')" -p feat/T-1 -m "T-1: nothing new")"; git update-ref refs/heads/feat/T-1 "$c"
L adds-nothing T-1
echo "-- a gated card: its update asks the review gate"
card T-2 high review
clean T-2
L first T-2
fcommit T-2 "T-2 v2 unread"
L update-unread T-2
clean T-2
L update-read T-2
echo "  subject: $(git log -1 --format=%s HEAD)"
echo "-- the owner's review override answered for the landed version only"
card T-3 high review 'approved:\n  - review — owner, 2026-12-13: no review for this one\n'
L first T-3
fcommit T-3 "T-3 v2 unread"
L update-override T-3
OUT="$(bash "$KIT" seal 2>&1)"; echo "seal rc=$?"
printf '%s\n' "$OUT" | grep -E 'moved after it landed|did not fully arrive' | norm
echo "  on main: $(git show main:src/T-3.dat)"
echo old > src/T-3.dat; git add src/T-3.dat; git commit -qm "chore: an unrelated edit puts the old text back"
OUT="$(bash "$KIT" done T-3 2>&1)"; echo "done rc=$?"
printf '%s\n' "$OUT" | grep -E 'moved after it landed|did not fully arrive|still missing' | norm
echo "  on main: $(git show main:src/T-3.dat)"
echo "-- in main already: the moved line"
fcommit T-1 "T-1 v3"
L in-main T-1

echo "-- a new tip that did not grow from the landed version: only the step between them lands"
mkfix onebis 'autonomy: trusted\nexpress: off\nlanding: integrator\n'
printf 'one\ntwo\nthree\n' > src/T-5.dat; git add src/T-5.dat; git commit -qm "chore: a file the card changes"
card T-5 normal review
git update-ref refs/heads/feat/T-5 main; fcommit T-5 "$(printf 'ONE\ntwo\nTHREE')"
L first T-5
git update-ref refs/heads/feat/T-5 main; fcommit T-5 "$(printf 'ONE\ntwo\nthree')"
L update-not-grown T-5
echo "  wave has: $(git show HEAD:src/T-5.dat | tr '\n' ' ')"
printf 'ONE\nTWO by hand\nthree\n' > src/T-5.dat; git commit -qam "chore: a hand edit on the wave"
git update-ref refs/heads/feat/T-5 main; fcommit T-5 "$(printf 'one\ntwo again\nthree')"
L update-conflict T-5
echo "  wave unmoved: $(git log -1 --format=%s HEAD) · T-5 is in: $(col T-5) · tree clean: $(yn [ -z "$(git status --porcelain --untracked-files=no)" ])"

echo "== 2. a fix card for a card on this wave: the seal names it and goes on"
mkfix two 'autonomy: trusted\nexpress: off\nlanding: integrator\n'
card T-11 normal review
L first T-11
card T-12 normal active 'fixes: [T-11]\n'   # someone is building it
S() { # S <label> <seal args…> — rc, its ⛔/✅ seal lines, whether main moved, where the primary stands
  local pre o rc=0; pre="$(git rev-parse main)"
  o="$(bash "$KIT" seal "${@:2}" 2>&1)" || rc=$?
  echo "$1: rc=$rc"
  printf '%s\n' "$o" | grep -E '^(⛔ seal|⛔ needs you|✅ sprint|✅ wave|⛔ seal --undo)' | norm | sed 's/^/  /'
  [ "$(git rev-parse main)" = "$pre" ] || echo "  main moved"
  echo "  on: $(git rev-parse --abbrev-ref HEAD | norm)"
}
mvc() { awk -v st="status: $3" '{ if ($0 ~ /^status: /) print st; else print }' "ops/board/$2/$1.md" > "ops/board/$3/$1.md"; rm -f "ops/board/$2/$1.md"; }
S active-goes-on
mvc T-12 active review
L fix-lands-later T-12
S fix-landed
echo "-- every open fix card is named, in every column, through seal --no-check too; the run moves on"
mkfix twobis 'autonomy: trusted\nexpress: off\nlanding: integrator\n'
card T-51 normal review
L first T-51
card T-52 normal backlog 'fixes: [T-51]\n'
card T-53 normal blocked 'fixes: [T-51]\n'
card T-54 normal review 'held: yes\nfixes: [T-51]\n'
card T-56 normal ready 'fixes: [T-51]\n'
S all-go-on-nocheck --no-check -m "the runner is broken"
echo "  next says: $(bash "$KIT" next 2>&1 | tr -d '\r' | head -2 | tr -s ' ' | tr '\n' ' ' | norm)"
bash "$KIT" done T-51 >/dev/null 2>&1; echo "  done T-51 rc=$? · T-51 is in: $(col T-51)"
echo "  then next says: $(bash "$KIT" next 2>&1 | tr -d '\r' | head -1 | norm)"
card T-57 normal review
L first T-57
card T-59 normal review 'fixes: [T-57]\n'   # built and landable, not landed yet
S review-goes-on
echo "  next says: $(bash "$KIT" next 2>&1 | tr -d '\r' | head -2 | tr -s ' ' | tr '\n' ' ' | norm)"
L fix-lands-later T-59
S fix-landed

echo "== 3. seal --undo sets a wave aside and keeps it"
S undo-no-why --undo "$D"
S undo-sealed --undo "$D" -m "the wave was wrong"
S undo-no-wave --undo 2000-01-01 -m "the wave was wrong"
mkfix three 'autonomy: trusted\nexpress: off\nlanding: integrator\n'
card T-21 normal review; card T-22 normal review
L first T-21
L first T-22
M0="$(git rev-parse main)"
S undo --undo "$D" -m "the wave was wrong"
echo "  main untouched: $(yn [ "$(git rev-parse main)" = "$M0" ])"
echo "  integrate/<date> left: $(yn hasref "refs/heads/integrate/$D")"
echo "  kept: $(git for-each-ref --format='%(refname:short)' 'refs/heads/undone/' | norm) · it holds: $(git log --format=%s "main..$(git for-each-ref --format='%(refname)' 'refs/heads/undone/' | head -1)" | grep -c '\[T-2[12]\]$') card commit(s)"
echo "  T-21 is in: $(col T-21) · T-22 is in: $(col T-22)"
echo "  undo events with the why: $(grep '"ev":"undo"' ops/board/EVENTS.ndjson | grep -c '"note":"the wave was wrong"')"
L again T-21
S undo-again --undo "$D" -m "once more"
echo "  kept now: $(git for-each-ref --format='%(refname:short)' 'refs/heads/undone/' | wc -l | tr -d ' ') wave(s)"

echo "== 4. cards close themselves: sync after the PR merge, done twice"
mkfix four 'autonomy: trusted\nexpress: off\nlanding: integrator\npublish: pr\n'
git init -q --bare "$FIX/origin.git"; git remote add origin "$FIX/origin.git"; git push -q origin main 2>/dev/null
card T-32 normal review; card T-31 normal review
card T-33 normal review 'map_delta:\n  - src/T-33.dat — a fixture file\n'
L first T-31
L first T-32
L first T-33
S sealed
git push -q origin main:refs/heads/ship/one main:main 2>/dev/null
git checkout -q -b side
O="$(bash "$KIT" sync 2>&1)"; echo "sync rc=$?"
printf '%s\n' "$O" | grep -E '^(✅ sync|sync:|⛔)' | norm | sed 's/^/  /'
echo "  T-31 is in: $(col T-31) · T-32 is in: $(col T-32) · T-33 is in: $(col T-33)"
git checkout -q main
bstate() { echo "$(git for-each-ref --format='%(objectname)' refs/heads/polaris/board) $(wc -l < ops/board/EVENTS.ndjson | tr -d ' ')"; }
B0="$(bstate)"
O="$(bash "$KIT" done T-31 2>&1)"; echo "done again rc=$?"
printf '%s\n' "$O" | sed 's/^/  /'
echo "  nothing written: $(yn [ "$(bstate)" = "$B0" ])"
O="$(bash "$KIT" done T-33 2>&1)"; echo "done T-33 rc=$?"
echo "  T-33 is in: $(col T-33)"

echo "== 5. amend takes a ready card"
card T-41 normal ready; card T-42 normal backlog
O="$(bash "$KIT" amend T-41 --verify --add -m "a check was missing" -- grep -q v1 src/T-41.dat 2>&1)"; echo "amend ready rc=$?"
printf '%s\n' "$O" | grep -E '^(✅|⛔)' | sed 's/^/  /'
echo "  T-41 is in: $(col T-41) · its verify lines: $(awk '/^verify:/ { on = 1; next } on && /^  - / { n++ } on && !/^  - / { on = 0 } END { print n + 0 }' ops/board/ready/T-41.md)"
O="$(bash "$KIT" amend T-42 --verify --add -m "a check was missing" -- grep -q v1 src/T-42.dat 2>&1)"; echo "amend backlog rc=$?"
printf '%s\n' "$O" | grep -E '^(✅|⛔)' | sed 's/^/  /'
