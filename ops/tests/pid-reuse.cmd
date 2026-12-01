# pid-reuse — a kill names a process only while it is still the one POLARIS recorded (T-372). Windows
# reuses process numbers fast, so a stale pid (a job, a watchdog that already exited) could name an
# unrelated program's tree. bgwatch_start records each pid's start stamp; every kill checks it first.
# Pinned:
#   a. _bgwatch_kill with a recorded stamp that no longer matches (the number now held by a decoy)
#      leaves the decoy alive and logs `not ours any more`; the live match is killed
#   b. `bg reap` and `polaris reap` skip a job whose pid now names a decoy; the same job with the
#      right stamp is reaped — its cwd written with backslashes (`\` folds to `/`, never drops `/`)
#
# HERMETIC: one throwaway repo under mktemp -d, HOME and USERPROFILE faked, the awake home and the
# heavy folder inside the fixture. No sha, no time, no pid, no absolute path is printed.
unset CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT
KIT="$(pwd)/kit/ops/polaris"
LIB="${KIT%/polaris}/lib"
. "$LIB/bgwatch.sh"
FIX="$(mktemp -d)"
PIDS=""
trap 'cd /; for p in $PIDS; do _bgwatch_kill "$p" "$FIX/s.$p" >/dev/null 2>&1; done; rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home"
export POLARIS_AWAKE_HOME="$FIX/awake-home" POLARIS_HEAVY_DIR="$FIX/heavy"
# decoy — a sleep, stamped only once it has exec'd (a kill mid-exec on Git Bash can orphan the .exe)
decoy() { local i=0 c=""
  sleep 300 </dev/null >/dev/null 2>&1 & DP=$!; PIDS="$PIDS $DP"
  while [ -r "/proc/$DP/cmdline" ] && [ "$i" -lt 100 ]; do
    IFS= read -r -d '' c < "/proc/$DP/cmdline" 2>/dev/null; case "$c" in *sleep*) break;; esac
    sleep 0.1; i=$((i + 1))
  done
  _bgwatch_stamp "$DP" > "$FIX/s.$DP"; }
state() { if kill -0 "$1" 2>/dev/null; then echo alive; else echo gone; fi; }
gone() { i=0; while kill -0 "$1" 2>/dev/null && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done; }

echo '== a. the kill checks the recorded start stamp =='
decoy; D="$DP"
printf '1\n' > "$FIX/old"
_bgwatch_kill "$D" "$FIX/old" "$FIX/log"; echo "stale stamp: rc $? · decoy $(state "$D")"
sed "s/pid [0-9]*/pid <pid>/" "$FIX/log"
_bgwatch_kill "$D" "$FIX/s.$D" "$FIX/log"; k=$?; gone "$D"; echo "live match: rc $k · $(state "$D")"
echo "stamp of a gone pid: [$(_bgwatch_stamp "$D")]"

R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t
  echo x > a.txt; git add -A; git commit -qm init
  bash "$KIT" init-board
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
J="$R/.polaris/bg/old"; mkdir -p "$J"
decoy; D="$DP"
B='\'
printf '%s\n' "${R//\//$B}" > "$J/cwd"
printf '%s\n' "$D" > "$J/pid"; printf '300\n' > "$J/budget"; printf '1\n' > "$J/attempt"
printf '%s\n' "$(( $(date +%s) - 1000 ))" > "$J/start"
printf 'sleep 300\n' > "$J/cmd"; : > "$J/log"
printf '1\n' > "$J/stamp"

echo '== b. reap skips a job whose pid now names someone else =='
echo "bg reap: [$(bash "$KIT" bg reap 2>&1)] · decoy $(state "$D")"
echo "polaris reap --dry-run: [$(bash "$KIT" reap --dry-run 2>&1 | grep -c 'job old:')]"
cp "$FIX/s.$D" "$J/stamp"
echo "polaris reap --dry-run, stamp matches: [$(bash "$KIT" reap --dry-run 2>&1 | grep 'job old:' | sed 's/ (pid [0-9]*)$//')]"
echo "bg reap, stamp matches: [$(bash "$KIT" bg reap 2>&1)]"
gone "$D"; echo "job pid $(state "$D") · rc $(tr -d '\r\n' < "$J/rc" 2>/dev/null)"
