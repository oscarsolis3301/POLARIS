# pulse-brief — the 10-minute progress line and the stall ladder (ops/contracts/never-stall.md § 7, § 12.1).
# `pulse --brief`: line 1 the verdict, line 2 `last outcome … · landed n of m · <plan> · <run age>`, one
# line per lane (beat, job state) and per running step job, ≤ 12 lines. `pulse` with a card in active/:
# the stall ladder (nudge → release → release --to blocked; a beat resets rung 1, rung 2 is kept; the
# stall file goes when the card reaches done/), then `act overdue|stop <step>` at 2x / 3x expected.
#
# HERMETIC: one throwaway repo, HOME/USERPROFILE faked, the clock faked (POLARIS_PULSE_NOW), every sign of
# work (beats, job dirs, EVENTS lines, mtimes) staged by hand — nothing waits in real time. No sha, path or
# pid is printed.
unset CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT POLARIS_PULSE_NOW
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'cd /; rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake-home" POLARIS_HEAVY_DIR="$FIX/heavy"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t
  echo x > a.txt; git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\n' > ops/CONVENTIONS.md
  printf '# fixture contract\n' > ops/contracts/fix.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
export CLAUDE_CODE_SESSION_ID=pb-sid
N=2000000000
EV="ops/board/EVENTS.ndjson"
mk() { # mk <column> <id> <points> [plan]
  printf -- '---\nid: %s\ntitle: fixture %s\ntype: feature\nplan: %s\npoints: %s\nrisk: normal\nstatus: %s\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/%s.txt\nverify: []\n---\n## Notes\n' \
    "$2" "$2" "${4:-fix}" "$3" "$1" "$2" > "ops/board/$1/$2.md"
}
ev() { printf '{"ts":%s,"ev":"%s","id":"%s","who":"t","note":"","pts":%s}\n' "$1" "$2" "$3" "${4:-1}" >> "$EV"; }
beat() { mkdir -p .polaris/run/beat; printf '%s\t%s\n' "$2" "$3" > ".polaris/run/beat/$1"; }
job() { # job <name> <lane|-> <start> — an rc-less job dir as bg run leaves it (no pid: never reaped)
  mkdir -p ".polaris/bg/$1"; printf '%s\n' "$3" > ".polaris/bg/$1/start"
  if [ "$2" = - ]; then printf '%s\n' "$R" > ".polaris/bg/$1/cwd"; else printf '%s\n' "$R/.polaris/wt/$2" > ".polaris/bg/$1/cwd"; fi
}
B() { printf 'pulse --brief @%s\n' "$1"; POLARIS_PULSE_NOW="$1" bash "$KIT" pulse --brief 2>&1; printf 'rc %s · lines %s\n' "$?" "$(POLARIS_PULSE_NOW="$1" bash "$KIT" pulse --brief 2>&1 | wc -l | tr -d ' ')"; }
P() { printf 'pulse @%s\n' "$1"; POLARIS_PULSE_NOW="$1" bash "$KIT" pulse 2>&1; printf 'rc %s\n' "$?"; }
rung() { printf 'stall file %s: %s\n' "$1" "$(cut -f1 ".polaris/run/stall/$1" 2>/dev/null | tr -d '\r' || true)"; }

echo '== one lane, just claimed: ok, beat none, no job =='
mk done T-D1 1; ev $(( N - 7200 )) claim T-D1; ev $(( N - 3600 )) done T-D1
mkdir -p ops/board/retired; mk retired T-X1 1
mk active T-B1 1; ev $(( N - 120 )) claim T-B1
B $N
echo '== a beat, then its job: moved · ⚠ quiet · silent (cpu) =='
beat T-B1 $(( N - 60 )) 'wiring the parser into the lexer'
job ship-T-B1 T-B1 $(( N - 300 )); printf '%s\tlog cpu\n' $(( N - 30 )) > .polaris/bg/ship-T-B1/prog
B $N
printf '%s\tlog cpu kids files beat\n' $(( N - 5 )) > .polaris/bg/ship-T-B1/warn
B $(( N + 400 ))
rm -f .polaris/bg/ship-T-B1/warn; printf '%s\n' $(( N + 390 )) > .polaris/bg/ship-T-B1/silent
B $(( N + 400 ))
echo '== a finished seal job is the last outcome; a worktree beat counts as a sign =='
mkdir -p .polaris/bg/seal-w1; printf '0\n' > .polaris/bg/seal-w1/rc; printf '%s\n' $(( N - 600 )) > .polaris/bg/seal-w1/end
mkdir -p .git/worktrees/T-B1; touch -d @$(( N + 1000 )) .git/worktrees/T-B1/polaris-beat
rm -f .polaris/bg/ship-T-B1/silent
B $(( N + 1100 ))
rm -rf .polaris/bg/ship-T-B1 .git/worktrees/T-B1 .polaris/run/beat/T-B1 ops/board/active/T-B1.md

echo '== the ladder: stalled → nudge; a beat resets rung 1; stalled again → nudge, release, release --to blocked =='
mk active T-L1 1; ev $(( N - 1200 )) claim T-L1
P $N; rung T-L1
beat T-L1 $(( N + 60 )) 'answered the nudge'
P $(( N + 60 )); rung T-L1
P $(( N + 700 )); rung T-L1
P $(( N + 800 )); rung T-L1
beat T-L1 $(( N + 800 )) 'restarted'
P $(( N + 800 )); rung T-L1
B $(( N + 1500 )); rung T-L1
echo '== two stalled cards: the first by ID moves; the card reaches done/: its stall file goes =='
mk active T-L0 1; ev $(( N - 1200 )) claim T-L0
P $(( N + 1500 )); rung T-L0; rung T-L1
mv ops/board/active/T-L1.md ops/board/done/T-L1.md; rm -f ops/board/active/T-L0.md .polaris/run/stall/T-L0
P $(( N + 1500 )); rung T-L1

echo '== overdue and stop: a lane against its points history (median 20m), a seal job against check-times =='
for i in 1 2 3; do mk done T-H$i 2; ev $(( N - 9000 - i * 600 )) claim T-H$i 2; ev $(( N - 9000 )) done T-H$i 2; done
mk active T-O1 2; ev $(( N - 1100 )) claim T-O1 2
beat T-O1 $(( N - 10 )) 'busy'; P $N
beat T-O1 $(( N + 1290 )) 'busy'; P $(( N + 1300 ))
beat T-O1 $(( N + 2490 )) 'busy'; P $(( N + 2500 ))
rm -f ops/board/active/T-O1.md
mk active T-S1 2; ev $(( N - 60 )) claim T-S1 2; beat T-S1 $(( N - 10 )) 'busy'
printf 'gold-a 100
gold-b 200
' > .polaris/check-times
job seal-w2 - $(( N - 650 ))
B $N
B $(( N + 250 ))
rm -f ops/board/active/T-S1.md
rm -rf .polaris/bg/seal-w2
echo '== no history: 30 min expected, stop at 60 min =='
mk active T-N1 5; ev $(( N - 3599 )) claim T-N1 5; beat T-N1 $(( N - 10 )) 'busy'
P $N
P $(( N + 1 ))
rm -f ops/board/active/T-N1.md

echo '== eleven lanes: at most 12 lines, +2 more =='
for i in 01 02 03 04 05 06 07 08 09 10 11; do mk active T-M$i 1; ev $(( N - 60 )) claim T-M$i; done
B $N
