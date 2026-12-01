# bg-idle — the no-progress watchdog (ops/contracts/never-stall.md § 2). A job that shows no sign of
# work is warned, killed, retried once and parked; a job that is really working — printing, burning
# CPU, beating — is never killed. Pinned, through the CLI only, every job sized by --idle 2 (warn at
# 1 s, kill at 2 s, sampled every poll) so nothing waits on a real clock:
#   a. hung: `cat` on a fifo with no writer — warned, killed, retried once, exit 4 with the idle line
#   b. busy-silent: no output, CPU rising (POLARIS_PROGRESS_FAKE) — never warned across three windows
#   c. chatty: prints twice a second — never warned
#   d. beating: no output, flat CPU and processes (the fake seam), <dir>/beat touched — never warned
#   e. cap: a chatty job with --budget 10 — killed once at the budget, NO retry, the cap line
#   f. lost watchdog: the watchdog pid killed — `bg reap` does its idle kill, `reaped:` + the idle line
#   g. not a git folder: the deep check cannot run — counted as moved, logged once, never killed
#   h. --serve: `serving` in status, no budget, a reap leaves it alone; it ends when its input closes
#   z. bg-idle cleans up after itself: on EVERY exit path (EXIT INT TERM HUP) each job it started is
#      killed, whole tree, by the kit's own _bgwatch_kill (never by name); a fifo is only ever opened
#      read-write (never blocks, needs no reader) and never fed by a background writer; then the fixture
#      goes. The last section proves no process naming this run's fixture survives.
#
# HERMETIC: one throwaway repo under mktemp -d, HOME / USERPROFILE / CLAUDE_CONFIG_DIR faked, the
# machine preferences layer off (POLARIS_PREFS=), the awake home and heavy folder inside the fixture.
# No sha, time, pid or absolute path is printed; waits poll an observable file, never a fixed sleep.
unset CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT POLARIS_PROGRESS_FAKE CLAUDECODE
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
LIB="${KIT%/polaris}/lib"
# kill every job this drill started that has not ended (no rc): watchdog first, so nothing relaunches
reap_all() {
  ( . "$LIB/bgwatch.sh"
    for d in "$FIX"/repo/.polaris/bg/* "$FIX"/other/.polaris/bg/*; do
      [ -d "$d" ] && [ ! -f "$d/rc" ] || continue
      for k in wpid pid; do
        p="$(tr -dc 0-9 < "$d/$k" 2>/dev/null)"
        case "$p" in ''|*[!0-9]*) ;; *) kill -0 "$p" 2>/dev/null && _bgwatch_kill "$p";; esac
      done
    done ) >/dev/null 2>&1
  for f in "$FIX"/fifo*; do [ -p "$f" ] && { exec 3<>"$f"; exec 3>&-; }; done 2>/dev/null
  return 0
}
cleanup() { trap - EXIT INT TERM HUP; cd /; reap_all; rm -rf "$FIX"; }
trap cleanup EXIT
trap 'cleanup; exit 130' INT; trap 'cleanup; exit 143' TERM; trap 'cleanup; exit 129' HUP
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home" CLAUDE_CONFIG_DIR="$FIX/home/.claude" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake-home" POLARIS_HEAVY_DIR="$FIX/heavy" PYTHONIOENCODING=utf-8
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
BG="$R/.polaris/bg"
N() { sed -e "s#$FIX#<fix>#g" -e 's#[^ ]*/\.polaris/bg/#<reg>/#g' | tr -d '\r'; }
upto() { i=0; until grep -q "$2" "$1" 2>/dev/null || [ "$i" -ge 300 ]; do sleep 0.1; i=$((i + 1)); done; }
# feed <fifo> <job dir>: end a `cat <fifo>` job without ever blocking — open the fifo read-write (no
# reader needed), close it, until the job has an rc (at most 30 s)
feed() { i=0; until [ -f "$2/rc" ] || [ "$i" -ge 300 ]; do { exec 3<>"$1"; exec 3>&-; } 2>/dev/null; sleep 0.1; i=$((i + 1)); done; }
# lose_watchdog <job dir>: kill the job's watchdog (not the job), then the watchdog's own children
# (its poll `sleep`), listed before the kill — an orphaned `sleep 5` outlived the golden on a loaded
# machine and was counted as a leak. The job's tree is left alone.
lose_watchdog() {
  local w j t q
  w="$(tr -d '\r\n' < "$1/wpid")"; j="$(tr -d '\r\n' < "$1/pid")"
  t="$( . "$LIB/bgwatch.sh"; _bgwatch_tree "$w")"; j=" $( . "$LIB/bgwatch.sh"; _bgwatch_tree "$j" | tr '\n' ' ')"
  kill "$w" 2>/dev/null
  for q in $t; do case "$j" in *" $q "*) ;; *) [ "$q" = "$w" ] || kill -9 "$q" 2>/dev/null;; esac; done
  return 0
}
mkfifo "$FIX/fifo" "$FIX/fifo2" "$FIX/fifo3" "$FIX/fifo4"
printf '0 1 x\n' > "$FIX/flat"
printf '0 1 x\n' > "$FIX/cpu"
# every job starts first, then they are collected: the whole golden runs in about one job's time
bash "$KIT" bg run stuck --idle 2 -- cat "$FIX/fifo" >/dev/null 2>&1
POLARIS_PROGRESS_FAKE="$FIX/cpu" bash "$KIT" bg run silent --idle 2 -- \
  sh -c 'i=0; while [ $i -lt 14 ]; do i=$((i + 1)); echo "$((i * 100)) 1 x" > "$0"; sleep 0.5; done' "$FIX/cpu" >/dev/null 2>&1
bash "$KIT" bg run chatty --idle 2 -- sh -c 'i=0; while [ $i -lt 14 ]; do i=$((i + 1)); echo "tick $i"; sleep 0.5; done' >/dev/null 2>&1
POLARIS_PROGRESS_FAKE="$FIX/flat" bash "$KIT" bg run beating --idle 2 -- \
  sh -c 'i=0; while [ $i -lt 14 ]; do i=$((i + 1)); touch "$0"; sleep 0.5; done' "$BG/beating/beat" >/dev/null 2>&1
bash "$KIT" bg run capped --budget 10 --idle 2 -- sh -c 'while :; do echo tick; sleep 0.3; done' >/dev/null 2>&1
# g runs in a second repo whose .git is moved aside once the job is up: its deep check cannot run
O="$FIX/other"; git init -q "$O" >/dev/null 2>&1
( cd "$O" && bash "$KIT" bg run nogit --idle 2 -- cat "$FIX/fifo3" >/dev/null 2>&1 )
mv "$O/.git" "$FIX/other.git"

echo '== a. hung: warned, killed, retried once, parked =='
out="$(bash "$KIT" bg wait stuck --max 60 2>&1)"; echo "wait rc=$?"
printf '%s\n' "$out" | N
# each distinct watchdog line once, in first-seen order: how often the warning repeats depends on the
# machine's load (a deep check that sees the native tree's CPU tick opens a new idle stretch, and every
# hung line quotes the log's last lines), so the count is not pinned — that it warned, then hung, is.
# The retry is pinned by `attempt: 2` and the ⛔ line's "2 attempts".
grep '^bg:' "$BG/stuck/log" | N | awk '!seen[$0]++'
printf 'attempt: %s\n' "$(tr -d '\r\n' < "$BG/stuck/attempt")"
printf 'overrun: %s\n' "$(cut -f2- "$BG/stuck/overrun" | tr '\t' ' ' | tr -d '\r\n')"

echo '== b. busy and silent: CPU rising, never warned =='
bash "$KIT" bg wait silent --max 60 >/dev/null 2>&1; echo "wait rc=$?"
printf 'watchdog lines: %s · silent marker: %s\n' "$(grep -c '^bg:' "$BG/silent/log")" "$([ -f "$BG/silent/silent" ] && echo yes || echo no)"

echo '== c. chatty: never warned =='
bash "$KIT" bg wait chatty --max 60 >/dev/null 2>&1; echo "wait rc=$?"
printf 'watchdog lines: %s · moved on the log: %s\n' "$(grep -c '^bg:' "$BG/chatty/log")" "$(grep -q 'log' "$BG/chatty/prog" && echo yes || echo no)"

echo '== d. beating: never warned =='
bash "$KIT" bg wait beating --max 60 >/dev/null 2>&1; echo "wait rc=$?"
printf 'watchdog lines: %s · moved on: %s\n' "$(grep -c '^bg:' "$BG/beating/log")" "$(cut -f2 "$BG/beating/prog" | tr -d '\r\n')"

echo '== e. cap: busy past its budget — killed once, no retry =='
out="$(bash "$KIT" bg wait capped --max 60 2>&1)"; echo "wait rc=$?"
printf '%s\n' "$out" | N
grep '^bg:' "$BG/capped/log" | N
printf 'attempt: %s · overrun: %s\n' "$(tr -d '\r\n' < "$BG/capped/attempt")" "$(tr '\t' ' ' < "$BG/capped/overrun" | tr -d '\r\n')"

echo '== f. lost watchdog: bg reap does the idle kill =='
bash "$KIT" bg run lost --idle 2 -- cat "$FIX/fifo2" >/dev/null 2>&1
W="$(tr -d '\r\n' < "$BG/lost/wpid")"; lose_watchdog "$BG/lost"
i=0; while kill -0 "$W" 2>/dev/null && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
rm -f "$BG/lost/prog" "$BG/lost/silent" "$BG/lost/warn"
printf '%s\n' "$(( $(date +%s) - 10 ))" > "$BG/lost/start"
( cd "$R/src" && printf 'reap from another folder: %s\n' "$(bash "$KIT" bg reap 2>&1 | grep -c . || true)" )
bash "$KIT" bg reap 2>&1
out="$(bash "$KIT" bg wait lost --max 30 2>&1)"; echo "wait rc=$?"
printf '%s\n' "$out" | N
grep '^bg:' "$BG/lost/log" | N

echo '== g. not a git folder: the deep check counts as moved =='
upto "$O/.polaris/bg/nogit/log" 'deep check unavailable'
grep '^bg:' "$O/.polaris/bg/nogit/log" | N
# past two more kill thresholds by the watchdog's own clock (its wtick), it is still running
t=$(( $(date +%s) + 4 )); i=0
until [ "$(tr -d '\r\n' < "$O/.polaris/bg/nogit/wtick" 2>/dev/null || echo 0)" -ge "$t" ] 2>/dev/null || [ "$i" -ge 300 ]; do sleep 0.1; i=$((i + 1)); done
printf 'killed: %s\n' "$([ -f "$O/.polaris/bg/nogit/rc" ] && echo yes || echo no)"
mv "$FIX/other.git" "$O/.git"
feed "$FIX/fifo3" "$O/.polaris/bg/nogit"
( cd "$O" && bash "$KIT" bg wait nogit --max 30 >/dev/null 2>&1; echo "wait rc=$?" )

echo '== h. --serve: a service is never idle-killed, has no budget, a reap leaves it =='
printf 'both flags: %s\n' "$(bash "$KIT" bg run web2 --serve --idle 2 -- true 2>&1 | N)"
bash "$KIT" bg run --serve web -- cat "$FIX/fifo4" >/dev/null 2>&1
bash "$KIT" bg status web 2>&1 | sed -e 's/pid [0-9][0-9]*/pid <pid>/' -e 's/ · [0-9][0-9]*[smh] · / · <age> · /'
bash "$KIT" bg status 2>&1 | grep '^web	' | cut -f1-2
printf 'budget file: %s\n' "$([ -f "$BG/web/budget" ] && echo yes || echo no)"
W="$(tr -d '\r\n' < "$BG/web/wpid")"; lose_watchdog "$BG/web"
printf '%s\n' "$(( $(date +%s) - 4000 ))" > "$BG/web/start"
printf 'reap: %s\n' "$(bash "$KIT" bg reap 2>&1 | grep -c . || true)"
feed "$FIX/fifo4" "$BG/web"
bash "$KIT" bg wait web --max 30 >/dev/null 2>&1; echo "wait rc=$?"

echo '== z. cleanup: nothing this run started survives it =='
reap_all
printf 'left running: %s\n' "$(ps -ef 2>/dev/null | grep -F "$FIX" | grep -vc 'grep -F')"
