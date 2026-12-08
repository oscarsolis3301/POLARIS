# check-solo — one check per checkout, and nothing outlives it (ops/contracts/kit-gaps.md § 2).
# A scratch repo with two goldens that sleep (slow-a, slow-b) and one that writes a file (fast). The
# inner checks run with POLARIS_GOLDEN_TAG unset — a check inside a golden skips the lock by contract,
# and these runs are here to exercise it. Every process of the first check carries a marker variable
# (CS_MARK) that its workers, timers and goldens inherit.
# 1. A first check runs the two sleepers side by side; while it runs, a second check in the same
#    checkout prints the § 2.1 line naming the first one's pid, exits 1, and runs nothing.
# 2. kill -9 of the first check (no trap of its can run): within 30 s no process of it is left —
#    each golden's timer noticed its check was gone and killed the golden's whole tree.
# 3. The lock still names that dead pid: the next check ignores it, runs, and removes its own lock.
#    A lock naming a live process that is not that check (wrong start stamp) is overwritten too.
# No pid, age or path is printed.
unset POLARIS_GOLDEN_TAG
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
R="$FIX/repo"
MARK="cs-$$-$RANDOM"
mine() {
  if [ -d /proc/self ]; then grep -lzxF "CS_MARK=$MARK" /proc/[0-9]*/environ 2>/dev/null | wc -l | tr -d ' '
  else ps eww -A -o command= 2>/dev/null | awk -v t="CS_MARK=$MARK" '{ for (i = 1; i <= NF; i++) if ($i == t) { c++; break } } END { print c + 0 }'; fi
}
cleanup() { local p; [ -n "${APID:-}" ] && kill -9 "$APID" 2>/dev/null
  for p in $(cat "$FIX"/*.pids 2>/dev/null); do kill -9 "$p" 2>/dev/null; done; rm -rf "$FIX"; }
trap cleanup EXIT
( set -e
  git init -q "$R"; cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p ops/tests .polaris; echo x > a.txt; git add -A; git commit -qm init
) >/dev/null 2>&1
T="$R/ops/tests"
LOCK="$(git -C "$R" rev-parse --absolute-git-dir)/polaris-check"
for g in slow-a slow-b; do
  printf '%s\n' 'sleep 300 > /dev/null 2>&1 & echo $! >> ../slow.pids; wait' > "$T/$g.cmd"; echo > "$T/$g.expected"
done
printf '%s\n' 'echo ran >> ../fast.ran; echo fine' > "$T/fast.cmd"; echo fine > "$T/fast.expected"
C() { ( cd "$R" && bash "$KIT" check "$@" 2>&1; echo "rc=$?" ) | tr -d '\r'; }

echo '== a second check while one runs =='
cd "$R"
CS_MARK="$MARK" bash "$KIT" check --only 'slow-*' --jobs 2 > "$FIX/first.out" 2>&1 &
APID=$!
cd - > /dev/null
i=0; while [ "$i" -lt 120 ] && [ "$(cat "$FIX/slow.pids" 2>/dev/null | wc -l | tr -d ' ')" -lt 2 ]; do sleep 0.5; i=$((i + 1)); done
echo "both sleepers started: $([ "$(cat "$FIX/slow.pids" 2>/dev/null | wc -l | tr -d ' ')" -ge 2 ] && echo yes || echo no)"
C --only fast > "$FIX/second.out"
sed -e 's/pid [0-9][0-9]*,/pid P,/' -e 's/started [0-9][0-9]*[smh] ago/started A ago/' -e 's/kill [0-9][0-9]*$/kill P/' "$FIX/second.out"
echo "names the first check: $(grep -q "pid $APID, .*kill $APID\$" "$FIX/second.out" && echo yes || echo no)"
echo "fast ran: $([ -f "$FIX/fast.ran" ] && echo yes || echo no)"

echo '== kill -9 of the running check =='
kill -9 "$APID" 2>/dev/null; wait "$APID" 2>/dev/null
i=0; while [ "$i" -lt 60 ] && [ "$(mine)" != 0 ]; do sleep 0.5; i=$((i + 1)); done
left=0; for p in $(cat "$FIX/slow.pids" 2>/dev/null); do kill -0 "$p" 2>/dev/null && left=$((left + 1)); done
echo "sleepers left: $left · the check's own processes left: $(mine)"
read -r lp _ < "$LOCK" 2>/dev/null
echo "lock names the killed check: $([ "$lp" = "$APID" ] && echo yes || echo no)"
APID=""

echo '== the next check starts =='
C --only fast
echo "lock left behind: $([ -f "$LOCK" ] && echo yes || echo no)"
echo '== a lock naming another live process =='
printf '%s %s %s\n' "$$" 1 not-a-stamp > "$LOCK"
C --only fast
echo "lock left behind: $([ -f "$LOCK" ] && echo yes || echo no)"
