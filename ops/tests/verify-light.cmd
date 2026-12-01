# verify-light — a card's quick checks never queue behind another chat's heavy job (T-402). verify takes
# the machine-wide heavy slot only when its list holds a heavy line: the test_fast: command, a line with a
# > 60 s record (.polaris/check-times for check --only names, .polaris/bg/long.tsv for others), or a line
# that is not provably light. Light = syntax checks, text tools (grep, test, wc …) and a check --only of
# ≤ 3 goldens, joined by && || ; |. Pinned through the CLI (`run-verify`), a live fixture holder in slot-1:
#   a. a light list runs at once and says nothing about waiting; the holder's slot is untouched
#   b. an unknown line still waits for the slot (POLARIS_HEAVY_WAIT=2 keeps it short)
#   c. the test_fast: command waits
#   d. check --only of a golden recorded at 120 s waits; one recorded at 5 s does not
#   e. check --only of 4 unrecorded goldens waits; a glob waits
#   f. a grep with a > 60 s long.tsv record waits; command substitution or a background & waits
#   g. heavy_slots: 0 — a heavy line runs at once, no slot folder made (as before)
#
# HERMETIC: heavy-slot's pattern — one throwaway repo under mktemp -d, HOME/USERPROFILE faked, the slot
# folder in the scratch dir, POLARIS_HEAVY_TOKEN unset first. No sha, path, time or user printed.
unset CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
HP=""
trap '[ -n "$HP" ] && kill "$HP" 2>/dev/null; rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake-home"
export POLARIS_HEAVY_DIR="$FIX/heavy"
HD="$POLARIS_HEAVY_DIR"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/a.txt; printf 'echo hi\n' > src/a.sh; printf 'echo b\n' > src/b.sh
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\ntest_fast: bash src/a.sh\n' > ops/CONVENTIONS.md
  printf '# fixture contract\n' > ops/contracts/fix.md
  for g in g1 g2 g3 u1 u2 u3 u4 slow; do printf 'echo %s\n' "$g" > "ops/tests/$g.cmd"; printf '%s\n' "$g" > "ops/tests/$g.expected"; done
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
mkdir -p .polaris/bg
printf 'slow 120\ng1 5\n' > .polaris/check-times
printf 'grep -rq x\t240\n' > .polaris/bg/long.tsv
sleep 120 & HP=$!
mkdir -p "$HD/slot-1"; date +%s > "$HD/slot-1/epoch"; echo other@host > "$HD/slot-1/who"; echo "$HP" > "$HD/slot-1/pid"
echo qa > "$HD/slot-1/why"; echo /elsewhere/proj > "$HD/slot-1/repo"; echo 1:tok > "$HD/slot-1/token"
card() { # card <id> <verify line>… — a review/ card whose verify: list is the given lines
  local id="$1" l; shift
  { printf -- '---\nid: %s\ntitle: lane %s\ntype: feature\nscope: src\npoints: 1\nwsjf: 5\nrisk: normal\nowner: null\nbranch: feat/%s\nstatus: review\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/%s.txt\nverify:\n' "$id" "$id" "$id" "$id"
    for l in "$@"; do printf '  - %s\n' "$l"; done; printf -- '---\n'; } > "ops/board/review/$id.md"
}
run() { # run <id> — run-verify with a short wait cap; prints rc, heavy/light notes, slot state
  POLARIS_HEAVY_WAIT=2 bash "$KIT" run-verify "$1" > "$FIX/out" 2>&1; echo "rc=$?"
  grep -o 'heavy: .*\|verify: light.*\|all [0-9]* verify commands green' "$FIX/out" | sed 's/, [0-9]*m, /, <m>m, /'
  if [ -d "$HD/slot-1" ] && [ "$(tr -d '\r\n' < "$HD/slot-1/token")" = 1:tok ]; then echo 'slot: holder untouched'; else echo 'slot: CHANGED'; fi
}

echo '== a. a light list runs at once, no waiting =='
card T-1 'bash -n src/a.sh' 'grep -q x src/a.txt && test -f src/a.sh' '! grep -q nope src/a.txt' \
  'grep -c x src/a.txt | grep -qx 1' "bash \"$KIT\" check --only g1,g2,g3"
S=$SECONDS; POLARIS_HEAVY_WAIT=60 bash "$KIT" run-verify T-1 > "$FIX/out" 2>&1; echo "rc=$?"
grep -o 'heavy: .*\|verify: light.*\|all [0-9]* verify commands green' "$FIX/out"
echo "waited past 30 s: $([ $((SECONDS - S)) -ge 30 ] && echo yes || echo no)"

echo '== b. an unknown line still waits =='
card T-2 'bash -n src/a.sh' 'bash src/b.sh'
run T-2

echo '== c. the test_fast: command waits =='
card T-3 'grep -q x src/a.txt' 'bash  src/a.sh'
run T-3

echo '== d. check --only: recorded 120 s waits, recorded 5 s does not =='
card T-4 "bash \"$KIT\" check --only slow"
run T-4
card T-5 "bash \"$KIT\" check --only g1"
run T-5

echo '== e. check --only of 4 unrecorded goldens waits; a glob waits =='
card T-6 "bash \"$KIT\" check --only u1,u2,u3,u4"
run T-6
card T-7 "bash \"$KIT\" check --only g*"
run T-7

echo '== f. a long.tsv record over 60 s waits; $( ) and a background & wait =='
card T-8 'grep -rq x src'
run T-8
card T-9 'grep -q "$(cat src/a.txt)" src/a.txt'
run T-9
card T-10 'grep -q x src/a.txt & wait'
run T-10

echo '== g. heavy_slots: 0 — a heavy line runs at once, no slot folder =='
printf 'base: main\nheavy_slots: 0\n' > ops/CONVENTIONS.md
POLARIS_HEAVY_DIR="$FIX/heavy-off" bash "$KIT" run-verify T-2 > "$FIX/out" 2>&1; echo "rc=$?"
grep -o 'heavy: .*\|verify: light.*' "$FIX/out"
echo "slot folder made: $([ -e "$FIX/heavy-off" ] && echo yes || echo no)"
