# review-finish — the close tests what it releases and reports what the reviewers left
# (ops/contracts/review-gate.md § 6, § 8.2-8.4, § 13.2, as amended by review-gate-amend-T-453.md; T-453).
# 1. a run whose suite runs: the clean-copy line, one check line, the tested tree recorded, the close goes.
# 2. a docs-only change: nothing runs, ONE line says so with the tree, the close goes through.
# 3. base moves while the suite runs: refused, rc 1, nothing after it (no done signal); the next close goes.
# 4. review records, with this run's plan bound to the session: the covered block names only that plan
#    (an older plan's record is left out); two lows of T-1 and one of T-10 are listed and each filed once
#    as a backlog card (IDs matched whole: T-1 is not T-10); a withdrawn finding of this run's plan is
#    named, an unreadable record of this run's plan says so, an older plan's withdrawal is not named;
#    the set-aside card gets the § 6 line in place of the held line.
# 5. a second close files nothing. 6. another session: no covered heading, no withdrawals.
# 7. proof_copy: inplace prints none of the new lines. No clean copy is left behind at any point.
# HERMETIC: a throwaway repo under mktemp -d, fake HOME/USERPROFILE, POLARIS_PREFS= off, the heavy-slot
# dir inside the fixture, no session id unless a case sets one; shas masked, today's date computed.
unset CLAUDE_CODE_SESSION_ID CLAUDE_SESSION_ID POLARIS_INT_TOKEN
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" CLAUDE_CONFIG_DIR="$FIX/home/.claude" POLARIS_PREFS= \
  POLARIS_HEAVY_DIR="$FIX/heavy" POLARIS_AWAKE_HOME="$FIX/awake"
mkdir -p "$HOME"
R="$FIX/repo"
export RF_R="$R" RF_MOVE="$FIX/move" RF_MOVED="$FIX/moved"
TD="$(date +%F)"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/a.txt
  printf '%s\n' 'if [ -f "$RF_MOVE" ] && [ ! -f "$RF_MOVED" ]; then : > "$RF_MOVED"; echo y > "$RF_R/src/moved.txt"; git -C "$RF_R" add src/moved.txt; git -C "$RF_R" commit -qm move; fi' 'echo "suite ok"' > t.sh
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\ntest: bash t.sh\n' > ops/CONVENTIONS.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
M() { tr -d '\r' | sed -E 's/(at|tree|now) [0-9a-f]{7}/\1 <sha>/g'; }
F() { OUT="$(bash "$KIT" finish "$@" 2>&1)"; RC=$?
  echo "rc=$RC"
  printf '%s\n' "$OUT" | grep -E "^(suite: |check: |re-run alone: |tested: |⛔ |needs you: |review |this run's yes covered:|## What your yes covers|- |✅ (qa green|finish: run))" | M
  echo "clean copies left: $(ls .polaris/clean 2>/dev/null | grep -c . || true) · worktrees: $(git worktree list | grep -c .)"
}

echo "== 1. the suite runs in a clean copy =="
F
echo "== 2. a docs-only change: nothing runs =="
echo "notes" > README.md; git add README.md; git commit -qm docs
F
echo "== 3. base moves while the suite runs =="
: > "$RF_MOVE"
F --force
echo "== 3b. the next close goes through =="
F

echo "== 4. review records; this run's plan walk is bound to the session =="
H=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
mkdir -p ops/board/approvals ops/board/reviews ops/board/done ops/board/review
printf 'approved\t1765500000\thand\t-\tsomeone\t%s\tgo\nsession\tsid-run\t%s\n' "$TD" "$TD" > ops/board/approvals/walk.tsv
printf 'approved\t1765500000\thand\t-\tsomeone\t2026-01-01\tgo\nsession\tsid-old\t2026-01-01\n' > ops/board/approvals/old.tsv
card() { # card <column> <ID> <plan> [extra frontmatter line]
  printf -- '---\nid: %s\ntitle: card %s\npoints: 1\nplan: %s\nrisk: high\nstatus: %s\napproved: []\n%sfiles_owned:\n  - src/%s.txt\n---\n## Why\nfixture\n' \
    "$2" "$2" "$3" "$1" "${4:+$4
}" "$2" > "ops/board/$1/$2.md"
}
card done T-1 walk; card done T-10 walk; card review T-2 walk 'held: yes'; card done T-3 walk; card done T-4 old
printf 'round\t1\t1765500000\t%s\t-\treviewer\t-\tclean\nfinding\tR1-1\t1\tlow\tsrc/a.txt:3\tname the loop\nfinding\tR1-2\t1\tlow\tsrc/b.txt\tsay why # here\nfinding\tR1-3\t1\tmedium\tsrc/a.txt:9\tthe loop never ends\nmark\tR1-3\t1\twithdrawn the loop is bounded by the list\n' "$H" > ops/board/reviews/T-1.tsv
printf 'round\t1\t1765500000\t%s\t-\treviewer\t-\tclean\nfinding\tR1-1\t1\tlow\tsrc/z.txt\ta low of T-10\n' "$H" > ops/board/reviews/T-10.tsv
printf 'round\t1\t1765500000\t%s\t-\treviewer\t-\topen\nfinding\tR1-1\t1\tmedium\tsrc/c.txt:4\tno upper bound\nround\t2\t1765500100\t%s\t%s\treviewer\t-\topen\nround\t3\t1765500200\t%s\t%s\treviewer\t-\tset-aside\n' "$H" "$H" "$H" "$H" "$H" > ops/board/reviews/T-2.tsv
printf 'round\tone\t1765500000\t%s\t-\treviewer\t-\tclean\n' "$H" > ops/board/reviews/T-3.tsv
printf 'round\t1\t1765500000\t%s\t-\treviewer\t-\tclean\nfinding\tR1-1\t1\thigh\tsrc/d.txt\tan old one\nmark\tR1-1\t1\twithdrawn an older plan\n' "$H" > ops/board/reviews/T-4.tsv
CLAUDE_CODE_SESSION_ID=sid-run F
echo "backlog cards: $(ls ops/board/backlog/ | grep -E '^T-[0-9]+\.md$' | tr '\n' ' ')"
echo "T-012 title: $(grep '^title:' ops/board/backlog/T-012.md)"
echo "T-012 files_owned: $(sed -n '/^files_owned:/{n;p;}' ops/board/backlog/T-012.md)"
echo "T-1 filed marks: $(grep -c 'filed T-0' ops/board/reviews/T-1.tsv)"
echo "== 5. a second close files nothing =="
CLAUDE_CODE_SESSION_ID=sid-run F
echo "backlog cards: $(ls ops/board/backlog/ | grep -cE '^T-[0-9]+\.md$')"
echo "== 6. another session: no covered heading, no withdrawals =="
CLAUDE_CODE_SESSION_ID=sid-other F

echo "== 6b. a set-aside card its plan covers, and a low on a card still in review (amend-T-453 § 4, § 10) =="
card review T-6 walk "held: yes
approved: [merge — someone, $TD: plan walk: go]"
printf 'round\t1\t1765500000\t%s\t-\treviewer\t-\topen\nfinding\tR1-1\t1\thigh\tsrc/e.txt:2\tthe cap is per caller\nfinding\tR1-2\t1\tlow\tsrc/e.txt\ta review-only low\nround\t2\t1765500100\t%s\t%s\treviewer\t-\topen\nround\t3\t1765500200\t%s\t%s\treviewer\t-\tset-aside\n' "$H" "$H" "$H" "$H" "$H" > ops/board/reviews/T-6.tsv
F
echo "backlog cards: $(ls ops/board/backlog/ | grep -cE '^T-[0-9]+\.md$') (the review-only low is not filed)"
echo "== 6c. armed: the set-aside lines are printed and the run parks on them =="
mkdir -p .polaris/run; printf '%s\nwalk\nreentries 0\n' "$(date +%s)" > .polaris/run/s1.armed
F | grep -vE '^⛔ waiting on you:'
echo "== 6c2. armed: a high-risk card the plan's record covers is not asked for a yes; a held one is (§ 6.11) =="
card review T-7 walk; card review T-8 walk 'held: yes'
printf 'card\tT-7\t-\t%s\ncard\tT-8\t-\t%s\n' "$TD" "$TD" >> ops/board/approvals/walk.tsv
arm() { printf '%s\nwalk\nreentries 0\n' "$(date +%s)" > .polaris/run/s1.armed; }
arm; OUT="$(bash "$KIT" finish 2>&1)"; echo "rc=$?"
printf '%s\n' "$OUT" | grep -E '^⛔ (pending: [0-9]+ waiting to land|finish: parked)' | M
echo "T-7 asked for a yes: $(grep -c 'T-7 is risk: high' .polaris/run/unknown.parked 2>/dev/null || true) · finish said: $(printf '%s\n' "$OUT" | grep -c 'T-7 is risk: high' || true)"
rm -f ops/board/review/T-7.md
arm; bash "$KIT" finish >/dev/null 2>&1; echo "rc=$?"
grep -E '^⛔ waiting on you: .*T-8 ' .polaris/run/unknown.parked | M
rm -f ops/board/review/T-8.md .polaris/run/s1.armed
echo "== 6d. base moves while finish waits for the heavy slot to push: nothing pushed =="
git init -q --bare "$FIX/origin.git"; git remote add origin "$FIX/origin.git"; git push -q origin main 2>/dev/null
O0="$(git ls-remote origin refs/heads/main | cut -f1)"
echo "more notes" >> README.md; git commit -qam docs3
sleep 120 & HP=$!
mkdir -p "$FIX/heavy/slot-1"; echo "$HP" > "$FIX/heavy/slot-1/pid"; date +%s > "$FIX/heavy/slot-1/epoch"
echo other > "$FIX/heavy/slot-1/who"; echo hold > "$FIX/heavy/slot-1/why"; echo x > "$FIX/heavy/slot-1/token"
( i=0; while [ $i -lt 600 ] && ! grep -q 'heavy: waiting for' "$FIX/fin.log" 2>/dev/null; do sleep 0.2; i=$((i+1)); done
  echo late > src/late.txt; git add src/late.txt; git commit -qm late
  rm -rf "$FIX/heavy/slot-1" ) >/dev/null 2>&1 &
WP=$!
POLARIS_HEAVY_WAIT=120 bash "$KIT" finish > "$FIX/fin.log" 2>&1; echo "rc=$?"
wait "$WP"; kill "$HP" 2>/dev/null; wait "$HP" 2>/dev/null
grep -E '^(⛔ finish: |✅ pushed:)' "$FIX/fin.log" | M
echo "origin main unmoved: $([ "$(git ls-remote origin refs/heads/main | cut -f1)" = "$O0" ] && echo yes || echo no)"
echo "== 6e. the next close tests the new base and pushes it =="
bash "$KIT" finish 2>&1 | grep -E '^(⛔ finish: |✅ pushed:|✅ finish: run)' | M

echo "== 7. proof_copy: inplace prints nothing new =="
printf 'base: main\ntest: bash t.sh\nproof_copy: inplace\n' > ops/CONVENTIONS.md
git add -A; git commit -qm inplace
F --force

echo "== B. qa --clean on its own (settings from the ref, setup, re-run alone, red, two runs, TERM, stamp) =="
Q="$FIX/q"
( set -e
  git init -q -b main "$Q" 2>/dev/null || { git init -q "$Q"; git -C "$Q" symbolic-ref HEAD refs/heads/main; }
  cd "$Q"; git config user.email t@t; git config user.name t; git config core.autocrlf false
  echo 'echo "ref test"' > t.sh; git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\ntest: bash t.sh\n' > ops/CONVENTIONS.md; git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$Q"
QA() { OUT="$(bash "$KIT" qa "$@" 2>&1)"; RC=$?; echo "rc=$RC"
  printf '%s\n' "$OUT" | grep -E '^(suite: |check: |re-run alone: |tested: |⛔ (test|lint|setup|tested|suite) |usage: |⛔ usage: )' | M
  echo "clean copies left: $(ls .polaris/clean 2>/dev/null | grep -c . || true)"; }
conv() { printf 'base: main\n%s\n' "$1" > ops/CONVENTIONS.md; git add -A; git commit -qm "conv" >/dev/null 2>&1; }
echo "-- B1. usage errors"
bash "$KIT" qa --clean --ref 2>&1 | grep -c 'usage: polaris qa \[--force\] \[--full\] \[--clean \[--ref <ref>\] \[--label <scope>\]\]'
bash "$KIT" qa --clean --label 2>&1 | grep -c 'usage: polaris qa'
bash "$KIT" qa --clean --ref nosuchref 2>&1 | grep -c 'qa: --ref nosuchref is not a commit'
echo "-- B2. the suite comes from the ref's settings, not an uncommitted edit in the checkout"
printf 'base: main\ntest: echo "checkout test"\n' > ops/CONVENTIONS.md
QA --clean --force --label q
git checkout -q -- ops/CONVENTIONS.md
echo "-- B3. no proof_setup: the copy runs bootstrap: as a worktree does; a red bootstrap names the setting"
conv 'bootstrap: echo made > dep.txt
test: test -f dep.txt && echo "dep ok"'
QA --clean --force --label q
conv 'bootstrap: exit 3
test: echo never'
QA --clean --force --label q
echo "-- B4. a red key beside another is re-run alone; a key red alone stays red"
export RF_BUSY="$FIX/busy"
conv 'test: sleep 1; if [ -f "$RF_BUSY" ]; then echo "busy beside lint"; exit 1; fi; echo "test alone ok"
lint: : > "$RF_BUSY"; sleep 4; rm -f "$RF_BUSY"; echo "lint ok"'
QA --clean --force --label q
conv 'test: echo "really red"; exit 1
lint: echo "lint ok"'
QA --clean --force --label q
echo "-- B5. two runs with one label: each in its own copy, each records its own tree"
conv 'heavy_slots: 2
test: sleep 3; cat which.txt'
echo main > which.txt; git add which.txt; git commit -qm which
git checkout -q -b other; echo other > which.txt; git commit -qam other; git checkout -q main
bash "$KIT" qa --clean --force --label same > "$FIX/b5a" 2>&1 & AP=$!
sleep 1
bash "$KIT" qa --clean --force --ref other --label same > "$FIX/b5b" 2>&1
wait "$AP"
echo "main run: $(grep '^check: test' "$FIX/b5a")"
echo "other run: $(grep '^check: test' "$FIX/b5b")"
ROWS="$(awk -F'\t' '$1 == "same" { print $2 }' .polaris/proof/tested.tsv | sort | tr '\n' ' ')"
WANT="$(printf '%s\n' "$(git rev-parse 'main^{tree}')" "$(git rev-parse 'other^{tree}')" | sort | tr '\n' ' ')"
echo "rows for same: $(printf '%s' "$ROWS" | wc -w | tr -d ' ') · trees right: $([ "$ROWS" = "$WANT" ] && echo yes || echo no)"
echo "clean copies left: $(ls .polaris/clean 2>/dev/null | grep -c . || true)"
echo "-- B6. TERM while the keys run: the keys stop, the slot and the copy go, rc 143"
conv 'test: sleep 30; echo late
lint: echo "lint ok"'
bash "$KIT" qa --clean --force --label t > "$FIX/b6" 2>&1 & TP=$!
i=0; while [ $i -lt 100 ] && ! grep -q '^suite: in a clean copy' "$FIX/b6" 2>/dev/null; do sleep 0.2; i=$((i+1)); done
sleep 2
kill -TERM "$TP"; wait "$TP"; echo "rc=$?"
echo "clean copies left: $(ls .polaris/clean 2>/dev/null | grep -c . || true) · heavy slots left: $(ls "$FIX/heavy" 2>/dev/null | grep -c '^slot-' || true)"
echo "-- B7. the tested tree cannot be recorded: red"
conv 'test: echo fine'
rm -rf .polaris/proof; : > .polaris/proof
QA --clean --force --label q
echo "-- B7b. finish there: no tested tree, no close"
bash "$KIT" finish 2>&1 | grep -E '^(⛔ pending: qa is red|⛔ finish: |✅ finish: run)' | M
rm -f .polaris/proof
