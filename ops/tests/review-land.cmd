# review-land — landing asks the review gate (ops/contracts/review-gate.md § 3.2, § 4; amend-T-443;
# amend-T-445; T-445). HERMETIC: throwaway repos under mktemp -d, HOME faked, machine preferences off.
# Pinned:
#   A. audit --review dispatches to the review lib (--show prints the tree-id line); audit without it
#      is unchanged (ownership + rules lines).
#   B. plain land of a risk: high card: refused with no review, with a medium finding open, when the
#      review is stale (feat/<ID> moved after the round), allowed when clean — and each refusal leaves
#      the base and the wave unmoved. A normal-risk card lands with no review at all.
#   C. the race: feat/<ID> moves AFTER the gate's answer and BEFORE the squash (a git wrapper on PATH
#      commits to the branch the moment land asks git to merge) — the reviewed commit lands, the unread
#      one does not, and Landed-from names the reviewed tip.
#   D. the stories yes-lands and away-yes tell, with a review: a held high card with the owner's hand
#      `merge` entry and a clean review lands; a plan-approved high card lands with nobody here.
#   E. autonomy: standard (amend-T-445): no hand entry → the owner's-yes line; a plan-stamped merge
#      entry only → the same line; a hand entry and no review → the review reason; a hand entry and a
#      clean review → lands; a needs: list → one line per known value with no hand need:<v> entry.
#   F. land --express: refused with no review and with a finding open, lands when clean.
#   H. the seal (review-gate.md § 8.1-8.4, amend-T-445 § 6): the wave check runs in a clean copy (an
#      untracked file of the primary never reaches it), prints check:/tested: lines and stamps
#      seal:<date> with the tested tree, which is the tree that merges; integrate/<date> moved during the
#      check once → checked again and sealed; moved again → refused, nothing merged; a failure that passes
#      alone is counted green, one that fails again is red; a kill mid-check leaves no copy behind.
#   K. (round 1, A2) the branch moves during the check AND the whole test: stops being due: the re-check
#      still runs its commands, and the tree that merges is the tree it tested.
#   J. (round 1, A1) a commit made to feat/<ID> after a gated card landed: the seal and `done` say the
#      branch moved and read only the landed commit (Landed-from:) — the later commit never reaches
#      main, and a re-land restores the landed content, not the later one.
#   J2. (round 2, N2) the card's Why holds a line `Landed-from: <later commit>`: the landed message copies
#      it, but only the trailer counts — the later commit is still "moved after it landed", never landed.
#   I. seal --no-check -m: the targeted check (the test_select: line) still runs in the copy — red keeps
#      the wave open with the waived line, green seals and records the why; the whole test: never runs.
#   G. the review lib missing: a gated card fails closed with the § 0 line (land and audit --review);
#      a normal card lands as before.
KITSRC="$(pwd)/kit"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_PREFS="" CLAUDE_CODE_SESSION_ID=rl-sid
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
card() { # card <ID> <risk> <plan> [<extra frontmatter>] — a review/ card and its one-commit feat branch
  local ex=""
  [ -z "${4:-}" ] || ex="$(printf '%b' "$4")
"
  printf -- '---\nid: %s\ntitle: change %s\ntype: feature\npoints: 1\nwsjf: 5\nrisk: %s\nplan: %s\nowner: null\nbranch: feat/%s\nstatus: review\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/%s.dat\n%sverify: []\n---\n## Why\nfixture\n## Notes\n' \
    "$1" "$1" "$2" "$3" "$1" "$1" "$ex" > "ops/board/review/$1.md"
  [ "$3" = p ] && printf 'card\t%s\t-\t2026-12-12\n' "$1" >> ops/board/approvals/p.tsv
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
clean() { # clean <ID> [--fixed <FID>] — a reviewer reads the card and records a clean round
  local id="$1" t; shift; t="$(tid "$id")"
  bash "$KIT" audit "$id" --review --tree "$t" --clean "$@" >/dev/null 2>"$FIX/err"; echo "  review $id: rc=$?"; cat "$FIX/err" | sed "s/^/  ERR /"
}
back() { # back <ID> — the builder hands it back: active/ → review/
  mv "ops/board/active/$1.md" "ops/board/review/$1.md"
  sed -i.bak 's/^status: active$/status: review/' "ops/board/review/$1.md"; rm -f "ops/board/review/$1.md.bak"
}
norm() { sed -e "s/$D/DATE/g" | sed -E 's/(^|[^0-9A-Za-z])[0-9a-f]{7,64}([^0-9A-Za-z]|$)/\1SHA\2/g'; }   # -E, no \b: BSD sed (macOS)
L() { # L <label> <land args…> — one land call: rc, its ✅/⛔ line, and whether the base moved
  local pre o rc=0; pre="$(git rev-parse main)"
  o="$(bash "$KIT" land "${@:2}" 2>&1)" || rc=$?
  printf '%s: rc=%s %s\n' "$1" "$rc" "$(printf '%s\n' "$o" | grep -E '^(✅ landed|⛔ land refused|⛔ express|✅ already)' | head -1 | norm)"
  [ "$(git rev-parse main)" = "$pre" ] || echo "  main moved"
}

echo "== A. audit --review dispatches; plain audit unchanged"
mkfix a 'autonomy: trusted\nexpress: off\nlanding: integrator\n'
card T-1 high p; card T-3 normal p
bash "$KIT" audit T-1 --review --show 2>&1 | sed -n '1p;3p' | sed 's/[0-9a-f]\{40,64\}/TREE/'
bash "$KIT" audit T-3 2>&1 | norm

echo "== B. plain land of a risk: high card"
L no-review T-1
echo "  wave branch: $(git rev-parse -q --verify "refs/heads/integrate/$D" >/dev/null && echo yes || echo no)"
t="$(tid T-1)"
bash "$KIT" audit T-1 --review --tree "$t" --finding "medium|src/T-1.dat|unchecked input" >/dev/null 2>&1; echo "  review T-1: rc=$?"
fcommit T-1 "T-1 v2"
bash "$KIT" note T-1 -m "negative control: R1-1 — fixture red without the fix, green with it" >/dev/null 2>&1
back T-1
L finding-open T-1
clean T-1 --fixed R1-1
fcommit T-1 "T-1 v3 unread"
L stale T-1
git update-ref refs/heads/feat/T-1 refs/heads/feat/T-1~1
L clean T-1
git show --format= --name-only HEAD | sed 's/^/  landed file: /'
echo "  landed content: $(git show HEAD:src/T-1.dat)"
L normal T-3

echo "== C. the branch moves after the gate's answer, before the squash"
card T-2 high p
clean T-2
REVIEWED="$(git rev-parse refs/heads/feat/T-2)"
REALGIT="$(command -v git)"
mkdir -p "$FIX/bin"
cat > "$FIX/bin/git" <<EOF
#!/bin/sh
case " \$* " in *" merge --squash "*)
  if [ ! -e "$FIX/moved" ]; then
    : > "$FIX/moved"
    b="\$(printf 'unread\n' | "$REALGIT" hash-object -w --stdin)"
    GIT_INDEX_FILE="$FIX/idx2" "$REALGIT" read-tree refs/heads/feat/T-2
    GIT_INDEX_FILE="$FIX/idx2" "$REALGIT" update-index --add --cacheinfo "100644,\$b,src/unread.dat"
    t="\$(GIT_INDEX_FILE="$FIX/idx2" "$REALGIT" write-tree)"; rm -f "$FIX/idx2"
    c="\$("$REALGIT" commit-tree "\$t" -p refs/heads/feat/T-2 -m 'T-2: unread')"
    "$REALGIT" update-ref refs/heads/feat/T-2 "\$c"
  fi;;
esac
exec "$REALGIT" "\$@"
EOF
chmod +x "$FIX/bin/git"
PATH="$FIX/bin:$PATH" L race T-2
echo "  branch moved during land: $([ -e "$FIX/moved" ] && echo yes || echo no)"
echo "  unread file landed: $(git show --format= --name-only HEAD | grep -qx src/unread.dat && echo YES || echo no)"
echo "  Landed-from is the reviewed tip: $(git log -1 --format=%B HEAD | grep -qx "Landed-from: $REVIEWED" && echo yes || echo NO)"

echo "== D. the yes-lands and away-yes stories, with a review"
card T-5 high q 'held: yes\napproved:\n  - merge — owner, 2026-12-13: land it\n'
L held-no-review T-5
clean T-5
L held-owner-yes T-5
card T-6 high p
clean T-6
L plan-approved-away T-6

echo "== E. autonomy: standard"
mkfix e 'autonomy: standard\nexpress: off\nlanding: integrator\n'
card T-7 high p
L std-no-hand-entry T-7
card T-8 high p 'approved:\n  - merge — WHO, 2026-12-12: plan p: approved plan\n'
L std-plan-stamped-only T-8
card T-9 high q 'approved:\n  - merge — owner, 2026-12-13: land it\n'
L std-hand-no-review T-9
clean T-9
L std-hand-clean T-9
card T-10 high q 'needs:\n  - schema\n  - delete\napproved:\n  - merge — owner, 2026-12-13: land it\n'
clean T-10
echo "std-needs-missing:"; bash "$KIT" land T-10 2>&1 | grep '^⛔ land refused' | norm | sed 's/^/  /'
awk '{ print } $0 == "  - merge — owner, 2026-12-13: land it" { print "  - need:schema — owner, 2026-12-13: yes" }' ops/board/review/T-10.md > "$FIX/t10" && mv "$FIX/t10" ops/board/review/T-10.md
echo "std-one-need-missing:"; bash "$KIT" land T-10 2>&1 | grep '^⛔ land refused' | norm | sed 's/^/  /'

echo "== F. land --express"
mkfix f 'autonomy: trusted\nexpress: auto\nlanding: integrator\n'
card T-11 high p
L express-no-review --express T-11
t="$(tid T-11)"
bash "$KIT" audit T-11 --review --tree "$t" --finding "high|src/T-11.dat|unbounded" >/dev/null 2>&1; echo "  review T-11: rc=$?"
fcommit T-11 "T-11 v2"
bash "$KIT" note T-11 -m "negative control: R1-1 — fixture red without the fix, green with it" >/dev/null 2>&1
back T-11
L express-finding-open --express T-11
clean T-11 --fixed R1-1
L express-clean --express T-11

echo "== H. the seal tests a clean copy and merges only the tree it tested"
# t/w.sh is the wave's whole test:. It counts its runs in $RL_LOG, says whether an untracked file of the
# primary reached it, and on demand moves integrate/<date> in the primary while it runs (RL_MOVE once |
# always — a commit adding src/moved-<run>.dat) or fails (RL_FAIL once | always).
mkfix h 'base: main\nlanding: integrator\ntest: bash t/w.sh\nwave_check: 0\nwave_baseline: off\n'
export RL_LOG="$FIX/h-runs" RL_PRIMARY="$R" RL_DATE="$D" RL_FLAGS="$FIX/h-flags"
: > "$RL_LOG"; mkdir -p "$RL_FLAGS" t
cat > t/w.sh <<'EOF'
echo whole >> "$RL_LOG"; echo x >> "$RL_FLAGS/count"; n="$(grep -c . "$RL_FLAGS/count")"
[ -e src/untracked.dat ] && echo "the untracked file reached the check" || echo "untracked file absent"
if [ "${RL_MOVE:-}" = always ] || { [ "${RL_MOVE:-}" = once ] && [ ! -e "$RL_FLAGS/moved" ]; }; then
  : > "$RL_FLAGS/moved"
  b="$(echo "moved $n" | git -C "$RL_PRIMARY" hash-object -w --stdin)"
  GIT_INDEX_FILE="$RL_FLAGS/idx" git -C "$RL_PRIMARY" read-tree "refs/heads/integrate/$RL_DATE"
  GIT_INDEX_FILE="$RL_FLAGS/idx" git -C "$RL_PRIMARY" update-index --add --cacheinfo "100644,$b,src/moved-$n.dat"
  t="$(GIT_INDEX_FILE="$RL_FLAGS/idx" git -C "$RL_PRIMARY" write-tree)"; rm -f "$RL_FLAGS/idx"
  c="$(git -C "$RL_PRIMARY" commit-tree "$t" -p "refs/heads/integrate/$RL_DATE" -m "feat: a commit nobody tested [T-90]")"
  git -C "$RL_PRIMARY" update-ref "refs/heads/integrate/$RL_DATE" "$c"
  [ -z "${RL_DROP:-}" ] || rm -f "$RL_PRIMARY/ops/board/backlog/T-50.md"   # the run's last card is built meanwhile
fi
if [ "${RL_FAIL:-}" = always ] || { [ "${RL_FAIL:-}" = once ] && [ ! -e "$RL_FLAGS/failed" ]; }; then
  : > "$RL_FLAGS/failed"; echo "it is red"; exit 1
fi
echo "all good"
EOF
git add t/w.sh; git commit -qm "the whole test" >/dev/null
printf -- '---\nid: T-50\nplan: w\nstatus: backlog\n---\n' > ops/board/backlog/T-50.md
echo untracked > src/untracked.dat
hwave() { # hwave <ID> <text> — one card's commit on today's wave
  if git rev-parse -q --verify "refs/heads/integrate/$D" >/dev/null && ! git merge-base --is-ancestor "integrate/$D" main 2>/dev/null; then
    git checkout -q "integrate/$D"
  else
    git checkout -q -B "integrate/$D" main
  fi
  echo "$2" > "src/$1.dat"; git add "src/$1.dat"; git commit -qm "feat: $1 changes src/$1.dat [$1]"
  git checkout -q main
  printf -- '---\nid: %s\nplan: w\nstatus: done\n---\n' "$1" > "ops/board/done/$1.md"
}
hopen() { if git merge-base --is-ancestor "integrate/$D" main 2>/dev/null; then echo merged; else echo open; fi; }
hseal() { # hseal <label> [seal args…] — rc, the proof lines, the wave, the run count
  local pre rc=0; pre="$(git rev-parse main)"; rm -f "$RL_FLAGS"/moved "$RL_FLAGS"/failed
  OUT="$(bash "$KIT" seal "${@:2}" 2>&1)" || rc=$?
  echo "$1: rc=$rc · wave $(hopen) · on $(git rev-parse --abbrev-ref HEAD) · runs $(grep -c . "$RL_LOG")"; : > "$RL_LOG"
  printf '%s\n' "$OUT" | grep -E '^(wave check: in a clean|check: |re-run alone: |tested: |⛔ seal|⛔ wave check|wave check: skipped by hand|untracked file|the untracked)' | norm | sed 's/integrate\/DATE/integrate\/<date>/g'
  echo "  clean copies left: $(ls .polaris/clean 2>/dev/null | grep -c . || true) · worktrees: $(git worktree list | grep -c .)"
  [ "$(git rev-parse main)" = "$pre" ] || echo "  main moved"
}
stamped() { # stamped — the last seal:<date> row of the tested record: rc, and whether its tree is <tree>
  awk -F'\t' -v s="seal:$D" '$1 == s { r = $5; t = $2 } END { print r, t }' .polaris/proof/tested.tsv 2>/dev/null | {
    read -r r t; echo "  stamp: seal:<date> rc ${r:-none} · tree is the tested tip: $([ -n "$t" ] && [ "$t" = "$1" ] && echo yes || echo no)"; }
}
hwave T-21 one
TIP="$(git rev-parse "integrate/$D^{tree}")"
hseal green
stamped "$TIP"
echo "  merged the tested tree: $([ "$(git rev-parse "main^2^^{tree}" 2>/dev/null)" = "$TIP" ] || [ "$(git rev-parse "main^2^{tree}")" = "$TIP" ] && echo yes || echo no)"
hwave T-22 two
RL_MOVE=once hseal moved-once
echo "  the untested commit merged only after its own check: $(git log --format=%s main | grep -c 'a commit nobody tested')"
hwave T-23 three
RL_MOVE=always hseal moved-twice
git checkout -q -f main 2>/dev/null
hwave T-24 four
RL_FAIL=once hseal flaky
hwave T-25 five
RL_FAIL=always hseal red-again
echo "== H2. a kill while the check runs drops the clean copy"
git checkout -q "integrate/$D"
printf 'echo started > "$RL_FLAGS/started"; sleep 60; echo never\n' > t/w.sh
git add t/w.sh; git commit -qm "feat: T-26 a slow test [T-26]"; git checkout -q main
rm -f "$RL_FLAGS/started"
bash "$KIT" seal > "$FIX/kill.out" 2>&1 &
SP=$!; i=0
while [ ! -e "$RL_FLAGS/started" ] && [ "$i" -lt 600 ]; do sleep 0.1; i=$((i + 1)); done
echo "  copy up while it runs: $(ls .polaris/clean 2>/dev/null | grep -c . || true)"
kill -TERM "$SP" 2>/dev/null; wait "$SP" 2>/dev/null; echo "  seal rc=$?"
echo "  clean copies left: $(ls .polaris/clean 2>/dev/null | grep -c . || true) · worktrees: $(git worktree list | grep -c .)"
rm -f src/untracked.dat

echo "== I. a waived seal still runs the targeted checks, in the clean copy"
mkfix i 'base: main\nlanding: integrator\ntest: bash t/whole.sh\ntest_select: bash t/rows.sh {tests}\nwave_check: 0\nwave_baseline: off\n'
export RL_LOG="$FIX/i-runs"; : > "$RL_LOG"
mkdir -p t
printf 'echo whole >> "$RL_LOG"\n' > t/whole.sh
printf 'echo rows >> "$RL_LOG"\nif grep -q bad src/m.dat; then echo "the m part is bad"; exit 1; fi\necho "the m part is fine"\n' > t/rows.sh
echo good > src/m.dat
printf 'src/m.dat\ttests/m.*\t-\tthe m part\n' > ops/SURFACES.tsv
git add -A; git commit -qm "the tests" >/dev/null
printf -- '---\nid: T-50\nplan: w\nstatus: backlog\n---\n' > ops/board/backlog/T-50.md
iwave() { # iwave <ID> <text> — one card's commit to src/m.dat on today's wave
  if git rev-parse -q --verify "refs/heads/integrate/$D" >/dev/null && ! git merge-base --is-ancestor "integrate/$D" main 2>/dev/null; then
    git checkout -q "integrate/$D"
  else
    git checkout -q -B "integrate/$D" main
  fi
  echo "$2" > src/m.dat; git commit -qam "feat: $1 changes src/m.dat [$1]"
  git checkout -q main
  printf -- '---\nid: %s\nplan: w\nstatus: done\n---\n' "$1" > "ops/board/done/$1.md"
}
iwave T-31 bad
hseal waived-red --no-check -m "the runner is broken"
iwave T-32 fixed
hseal waived-green --no-check -m "the runner is broken"
echo "  skipped events: $(grep -c '"ev":"wave-check-skipped"' ops/board/EVENTS.ndjson || true)"

echo "== K. after a move the re-check runs its commands even when the whole test: is no longer due"
# the first check runs the whole test: (the run still has a card to build); during it the branch moves
# AND the run's last card is built, so a re-check that obeyed the window would run nothing
mkfix k 'base: main\nlanding: integrator\ntest: bash t/w.sh\nwave_baseline: off\n'
export RL_LOG="$FIX/k-runs" RL_PRIMARY="$R" RL_FLAGS="$FIX/k-flags"
: > "$RL_LOG"; mkdir -p "$RL_FLAGS" t
git -C "$FIX/h" show main:t/w.sh > t/w.sh; git add t/w.sh; git commit -qm "the whole test" >/dev/null
printf -- '---\nid: T-50\nplan: w\nstatus: backlog\n---\n' > ops/board/backlog/T-50.md
hwave T-51 one
RL_MOVE=once RL_DROP=1 hseal moved-window
echo "  the moved tip merged: $(git log --format=%s main | grep -c 'a commit nobody tested') · tested tree is main's wave tip: $([ "$(_PS="seal:$D" awk -F '\t' '$1 == ENVIRON["_PS"] && $5 == "0" { t = $2 } END { print t }' .polaris/proof/tested.tsv)" = "$(git rev-parse "main^2^^{tree}" 2>/dev/null)" ] && echo yes || echo no)"

echo "== J. a commit made to the branch after it landed never rides the seal or done onto main"
mkfix j 'autonomy: trusted\nexpress: off\nlanding: integrator\n'
card T-41 high p
clean T-41
L landed T-41
fcommit T-41 "T-41 unread"
OUT="$(bash "$KIT" seal 2>&1)"; echo "seal rc=$?"
printf '%s\n' "$OUT" | grep -E 'moved after it landed|did not fully arrive' | norm
echo "  on main: $(git show main:src/T-41.dat)"
echo old > src/T-41.dat; git add src/T-41.dat; git commit -qm "chore: an unrelated edit puts the old text back"
OUT="$(bash "$KIT" done T-41 2>&1)"; echo "done rc=$?"
printf '%s\n' "$OUT" | grep -E 'moved after it landed|did not fully arrive|still missing' | norm
echo "  on main: $(git show main:src/T-41.dat)"

echo "== J2. a Why line that reads like the trailer never counts as what landed"
card T-42 high p
b="$(printf 'T-42 later\n' | git hash-object -w --stdin)"
GIT_INDEX_FILE="$FIX/idx" git read-tree feat/T-42; GIT_INDEX_FILE="$FIX/idx" git update-index --add --cacheinfo "100644,$b,src/T-42.dat"
t="$(GIT_INDEX_FILE="$FIX/idx" git write-tree)"; rm -f "$FIX/idx"
LATER="$(git commit-tree "$t" -p feat/T-42 -m "T-42: later")"
awk -v l="Landed-from: $LATER" '{ print } $0 == "## Why" { print l }' ops/board/review/T-42.md > "$FIX/t42" && mv "$FIX/t42" ops/board/review/T-42.md
clean T-42
L landed T-42
echo "  the landed message carries the Why line: $(git log -1 --format=%B HEAD | grep -c "^Landed-from: $LATER$")"
git update-ref refs/heads/feat/T-42 "$LATER"
OUT="$(bash "$KIT" seal 2>&1)"; echo "seal rc=$?"
printf '%s\n' "$OUT" | grep -E 'moved after it landed|did not fully arrive' | norm
echo "  on main: $(git show main:src/T-42.dat)"

echo "== G. the review lib missing"
mkdir -p "$FIX/kit2"; cp -R "$KITSRC/ops" "$FIX/kit2/ops"; rm -f "$FIX/kit2/ops/lib/review.sh"
KIT="$FIX/kit2/ops/polaris"
mkfix g 'autonomy: trusted\nexpress: off\nlanding: integrator\n'
card T-12 high p; card T-13 normal p
L nolib-gated T-12
bash "$KIT" audit T-12 --review --show 2>&1 | head -1
L nolib-normal T-13
