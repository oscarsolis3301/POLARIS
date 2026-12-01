# check-runner — the golden runner can never hang (T-368, never-stall card Why). A golden's output
# goes to a file, never a pipe; it runs under a deadline (POLARIS_CHECK_LIMIT is the seam, 3 s here)
# and its whole tree is killed past it; a process still carrying its POLARIS_GOLDEN_TAG after it
# exits is a leak — killed, and red even when the output matched.
#
# A scratch repo with four goldens: a-block blocks forever (cat on a fifo with no writer), b-leak
# passes but leaves a background sleep 600 holding its stdout (with the old runner the serial path,
# and the parallel "alone" re-run, waited on that sleep for ten minutes), c-clean passes, d-slow
# passes and leaves a sleep 3 that exits on its own — green: the runner waits up to 10 s for a found
# process to go before calling it a leak (T-378), while b-leak's sleep outlives that and stays red.
# Run side by side, then one at a time: the same lines both ways (a-block, red beside others, runs once more
# alone and times out again — three starts in all). After each run every pid the goldens wrote down
# is gone, and so is every process of that check: the inner check runs with a marker variable
# (CR_MARK) that its workers, deadline timers and goldens all inherit, and none may outlive it — a
# deadline timer is the same leak class as a golden's (Git Bash and Linux: /proc environ; macOS:
# ps eww). No pid, time or path is printed.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
R="$FIX/repo"
MARK="cr-$$-$RANDOM"
mine() {
  if [ -d /proc/self ]; then grep -lzxF "CR_MARK=$MARK" /proc/[0-9]*/environ 2>/dev/null | wc -l | tr -d ' '
  else ps eww -A -o command= 2>/dev/null | awk -v t="CR_MARK=$MARK" '{ for (i = 1; i <= NF; i++) if ($i == t) { c++; break } } END { print c + 0 }'; fi
}
gone() { local p left=0; for p in $(cat "$FIX"/*.pids 2>/dev/null); do kill -0 "$p" 2>/dev/null && left=$((left + 1)); done
  echo "left running: $left · the check's own processes left: $(mine)"; }
cleanup() { local p; for p in $(cat "$FIX"/*.pids 2>/dev/null); do kill -9 "$p" 2>/dev/null; done; rm -rf "$FIX"; }
trap cleanup EXIT
( set -e
  git init -q "$R"; cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p ops/tests .polaris; echo x > a.txt; git add -A; git commit -qm init
) >/dev/null 2>&1
T="$R/ops/tests"
printf '%s\n' 'echo $$ >> ../block.pids; [ -p ../ff ] || mkfifo ../ff; exec cat ../ff' > "$T/a-block.cmd"
echo never > "$T/a-block.expected"
printf '%s\n' 'sleep 600 & echo $! >> ../leak.pids; echo leaky' > "$T/b-leak.cmd"
echo leaky > "$T/b-leak.expected"
echo 'echo fine' > "$T/c-clean.cmd"; echo fine > "$T/c-clean.expected"
printf '%s
' 'sleep 3 > /dev/null 2>&1 & echo $! >> ../slow.pids; echo slow' > "$T/d-slow.cmd"
echo slow > "$T/d-slow.expected"
C() { ( cd "$R" && CR_MARK="$MARK" POLARIS_CHECK_LIMIT=3 bash "$KIT" check "$@" 2>&1; echo "rc=$?" ) | tr -d '\r'; }

echo '== four goldens, side by side =='
C --jobs 4 > "$FIX/three"; cat "$FIX/three"; gone
echo '== the same four, one at a time =='
C --jobs 1 > "$FIX/one"
cmp -s "$FIX/one" "$FIX/three" && echo "same output: yes" || { echo "same output: no"; diff "$FIX/three" "$FIX/one"; }
gone
echo "times the block golden started: $(cat "$FIX/block.pids" | wc -l | tr -d ' ')"
