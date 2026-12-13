# beat-watch — signs of work on demand (ops/contracts/never-stall.md § 4). Pinned, through the CLI only:
#   a. usage errors: no -m, an empty text, a bad ID or job name, an unknown job — rc 1, nothing written
#   b. beat <ID>: `<epoch>\t<text>` in .polaris/run/beat/<ID> (TAB/newline folded), the worktree beat touched
#   c. beat --job <name>: the job's beat file, same format
#   d. watch: green (rc 0), red (rc 1), still running (rc 2, the ONE plain `bg wait <n>` line), a hung job
#      sized by --idle (rc 4), and its usage errors (rc 1)
#   e. long.tsv: a green run over 100 s (start/end written by hand) recorded once with its first three
#      words; a second wait, a duplicate prefix, a short run and a kit command never
#   z. cleans up after itself on every exit path: each job it started is killed (whole tree, by the
#      kit's own _bgwatch_kill, never by name), the fifo is only opened read-write, the fixture goes.
#
# 7.4.0 faster-lanes: watch's still-running line is the plain `bash ops/polaris bg wait <n>` (no --max 120)
#
# HERMETIC: one throwaway repo under mktemp -d, HOME / USERPROFILE / CLAUDE_CONFIG_DIR faked, the
# machine preferences layer off (POLARIS_PREFS=), the awake home and heavy folder inside the fixture.
# No sha, time, pid or absolute path is printed; waits poll an observable file, never a fixed sleep.
unset CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT POLARIS_PROGRESS_FAKE CLAUDECODE
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
LIB="${KIT%/polaris}/lib"
reap_all() {
  ( . "$LIB/bgwatch.sh"
    for d in "$FIX"/repo/.polaris/bg/*; do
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
  git worktree add -q .polaris/wt/T-1 -b feat/T-1
) >/dev/null 2>&1
cd "$R"
BG="$R/.polaris/bg"
WB="$(git rev-parse --git-common-dir)/worktrees/T-1/polaris-beat"
N() { sed -e "s#$FIX#<fix>#g" -e 's#[^ ]*/\.polaris/bg/#<reg>/#g' -e 's#(pid [0-9]*)#(pid <pid>)#g' \
  -e 's# in [0-9][0-9]*[smh]# in <t>#' -e 's#w-[0-9][0-9]*#w-<epoch>#g' | tr -d '\r'; }
E() { sed -e 's#^[0-9][0-9]*	#<epoch>	#' | tr -d '\r'; }   # a beat file: the epoch masked, the TAB kept
upto() { i=0; until [ -f "$1" ] || [ "$i" -ge 300 ]; do sleep 0.1; i=$((i + 1)); done; }
echo "== a. usage errors: rc 1, nothing written =="
for a in "T-1" "T-1 -m" "T-1 -x hi" "bad/id -m hi" "--job -m hi" "T-1 -m hi extra"; do
  bash "$KIT" beat $a >/dev/null 2>&1; echo "beat $a: rc=$?"
done
bash "$KIT" beat T-1 -m "" >/dev/null 2>&1; echo "beat T-1 -m '': rc=$?"
bash "$KIT" beat --job nope -m hi 2>&1 | N; echo "rc=${PIPESTATUS[0]}"
[ -e .polaris/run/beat ] && echo "beat dir: WRITTEN" || echo "beat dir: none"
echo "== b. beat <ID> =="
rm -f "$WB"
bash "$KIT" beat T-1 -m "$(printf 'building\tthe thing\nnow')" | N; echo "rc=${PIPESTATUS[0]}"
E < .polaris/run/beat/T-1
[ -f "$WB" ] && echo "worktree beat: touched" || echo "worktree beat: MISSING"
bash "$KIT" beat T-9 -m "no worktree here" | N; echo "rc=${PIPESTATUS[0]}"
E < .polaris/run/beat/T-9
x="$(printf '%0200d' 0)"; bash "$KIT" beat T-9 -m "$x" >/dev/null
printf 'text length: %s\n' "$(cut -f2 .polaris/run/beat/T-9 | tr -d '\r\n' | wc -c | tr -d ' ')"
git status --porcelain | grep -v '^?? \.polaris/' || echo "board and tree: untouched"
echo "== c. beat --job <name> =="
bash "$KIT" watch --name quick -- sh -c 'echo done' >/dev/null 2>&1
bash "$KIT" beat --job quick -m "compiling" | N; echo "rc=${PIPESTATUS[0]}"
E < "$BG/quick/beat"
echo "== d. watch =="
bash "$KIT" watch --name ok -- sh -c 'echo hello' 2>&1 | N; echo "rc=${PIPESTATUS[0]}"
bash "$KIT" watch --name bad -- sh -c 'echo oops; exit 3' 2>&1 | N; echo "rc=${PIPESTATUS[0]}"
bash "$KIT" watch -- sh -c 'echo default name' 2>&1 | N; echo "rc=${PIPESTATUS[0]}"
bash "$KIT" watch --name slow --max 0 -- sh -c "until [ -f '$FIX/stop' ]; do sleep 0.2; done" 2>&1 | N; echo "rc=${PIPESTATUS[0]}"
: > "$FIX/stop"; bash "$KIT" bg wait slow --max 60 >/dev/null 2>&1; echo "slow collected: rc=$?"
mkfifo "$FIX/fifo"
bash "$KIT" watch --name stuck --idle 2 --max 120 -- cat "$FIX/fifo" > "$FIX/w4" 2>&1; echo "hung: rc=$?"
grep -c '^bg: hung' "$BG/stuck/log" | sed 's/^/hung lines in the log: /'
grep '^⛔' "$FIX/w4" | N | cut -c1-60
for a in "" "sh -c true" "--name x" "--" "--max x -- true" "--bogus -- true"; do
  bash "$KIT" watch $a >/dev/null 2>&1; echo "watch $a: rc=$?"
done
echo "== e. long.tsv =="
mk() { # mk <name> <cmd> <seconds> — a finished green job whose start/end are written by hand
  bash "$KIT" bg run "$1" -- sh -c true >/dev/null 2>&1; upto "$BG/$1/rc"
  bash "$KIT" bg wait "$1" --max 30 >/dev/null 2>&1
  rm -f "$BG/$1/long"; printf '%s\n' "$2" > "$BG/$1/cmd"
  printf '1000\n' > "$BG/$1/start"; printf '%s\n' "$(( 1000 + $3 ))" > "$BG/$1/end"
}
L() { if [ -f "$BG/long.tsv" ]; then tr -d '\r' < "$BG/long.tsv" | sed 's/^/  /'; else echo "  (none)"; fi; }
mk short "npm run build --prod" 100; bash "$KIT" bg wait short >/dev/null 2>&1; echo "100 s, not over:"; L
mk build "npm run build --prod" 150; bash "$KIT" bg wait build 2>&1 | N | tail -1; echo "150 s:"; L
bash "$KIT" bg wait build >/dev/null 2>&1; echo "waited again:"; L
mk again "npm run build --watch" 300; bash "$KIT" bg wait again >/dev/null 2>&1; echo "same prefix:"; L
mk two "make all" 200; bash "$KIT" bg wait two >/dev/null 2>&1; echo "two words:"; L
mk kit1 "bash ops/polaris qa" 400; bash "$KIT" bg wait kit1 >/dev/null 2>&1
mk kit2 "/x/kit/ops/polaris check --only a" 400; bash "$KIT" bg wait kit2 >/dev/null 2>&1; echo "kit commands:"; L
mk red "sh -c false" 500; printf '1\n' > "$BG/red/rc"; bash "$KIT" bg wait red >/dev/null 2>&1; echo "a red run:"; L
echo "marker: $( [ -f "$BG/build/long" ] && echo yes || echo no)"
