# pulse-parked — never-stall § 14.2 (T-386): a run waiting on the owner records the question where
# finish and pulse see it, tells the owner ONCE, and stops its check-ins. An armed run with nothing
# active, ready or running and a `defer --ask` question: every pulse says `parked` with the CronDelete
# note, the notify: hook fires exactly once for it (notify_fire remembers .polaris/run/notified/<hash>),
# `notify-gate question` twice fires once, and finish lists the question and parks.
#
# HERMETIC: a throwaway repo under mktemp -d, fake HOME/USERPROFILE, the heavy-slot and awake dirs
# inside the fixture, no remote. The notify: hook appends to a file the test polls (no fixed sleep).
unset CLAUDE_CODE_SESSION_ID CLAUDE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'cd /; rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_HEAVY_DIR="$FIX/heavy"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\n' > ops/CONVENTIONS.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
export CLAUDE_CODE_SESSION_ID=pk-sid
RUN="$R/.polaris/run"
mkdir -p "$RUN"
printf 'notify: echo "$POLARIS_EV $POLARIS_ID $POLARIS_NOTE $POLARIS_SEVERITY" >> "%s/notified"\n' "$FIX" >> ops/CONVENTIONS.md
git commit -qam notify >/dev/null 2>&1
printf '%s\nwalk\nreentries 0\n' "$(( $(date +%s) - 60 ))" > "$RUN/pk-sid.armed"
told() { # told <n> — poll until the hook has written <n> lines (5 s at most), then print them sorted
  local i=0; while [ "$(cat "$FIX/notified" 2>/dev/null | wc -l | tr -d ' ')" -lt "$1" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$(( i + 1 )); done
  echo "notified: $(cat "$FIX/notified" 2>/dev/null | wc -l | tr -d ' ')"; sort "$FIX/notified" 2>/dev/null | sed 's/^/  /'
}

echo "== 1. armed, nothing waits on the owner: not parked =="
bash "$KIT" pulse 2>&1 | head -1

echo "== 2. a waiting question, recorded with defer --ask =="
bash "$KIT" defer --ask -m "ship the What's New text as drafted?" 2>&1; echo "rc $?"

echo "== 3. three pulses: parked every time, the CronDelete note, told once =="
for i in 1 2 3; do echo "pulse $i"; bash "$KIT" pulse 2>&1; echo "rc $?"; done
told 1
echo "markers: $(ls "$RUN/notified" 2>/dev/null | wc -l | tr -d ' ')"

echo "== 4. a card is ready again: not parked =="
printf -- '---\nid: T-1\ntitle: t\nplan: walk\npoints: 1\nrisk: normal\nstatus: ready\nfiles_owned:\n  - src/a.txt\n---\n' > ops/board/ready/T-1.md
bash "$KIT" pulse 2>&1 | head -1
rm -f ops/board/ready/T-1.md

echo "== 5. notify-gate question twice for one card: told once =="
bash "$KIT" notify-gate question T-9; bash "$KIT" notify-gate question T-9; echo "rc $?"
told 2

echo "== 6. finish lists the question and parks; the hook is not told again =="
OUT="$(bash "$KIT" finish 2>&1)"; echo "rc $?"
printf '%s\n' "$OUT" | grep -E '^⛔ '
echo "markers: $(ls "$RUN/notified" 2>/dev/null | wc -l | tr -d ' ')"
echo "armed: $(ls "$RUN"/*.armed 2>/dev/null | wc -l | tr -d ' ') · parked: $(ls "$RUN"/*.parked 2>/dev/null | sed 's#.*/##' | tr '\n' ' ')"

echo "== 7. release steps (never-stall § 14.1): recorded and failed rows park the run; approved and done rows do not =="
rm -f "$RUN"/deferred.tsv "$RUN"/*.parked
mkdir -p ops/board/steps
printf '1\tprod\tmigrate the database\tbash migrate.sh\tdone\n2\tpublish\tupload the build\tbash upload.sh\tfailed: 3\n3\tcontent\tthe What'"'"'s New text\t-\trecorded\n4\tprod\tturn the flag on\tbash flag.sh\tapproved someone 2026-12-01\n' > ops/board/steps/walk.tsv
printf '%s\nwalk\nreentries 0\n' "$(( $(date +%s) - 60 ))" > "$RUN/pk-sid.armed"
bash "$KIT" pulse 2>&1 | head -2
OUT="$(bash "$KIT" finish 2>&1)"; echo "rc $?"
printf '%s\n' "$OUT" | grep -E '^⛔ '
rm -f "$RUN"/*.parked ops/board/steps/walk.tsv

echo "== 8. finish --no-steps: an approved release step is not run =="
printf '1\tprod\tturn the flag on\ttouch "%s/ran"\tapproved someone 2026-12-01\n' "$FIX" > ops/board/steps/walk.tsv
printf '%s\nwalk\nreentries 0\n' "$(( $(date +%s) - 60 ))" > "$RUN/pk-sid.armed"
OUT="$(bash "$KIT" finish --no-steps 2>&1)"; echo "rc $?"
echo "ran: $([ -f "$FIX/ran" ] && echo yes || echo no) · armed: $(ls "$RUN"/*.armed 2>/dev/null | wc -l | tr -d ' ')"
