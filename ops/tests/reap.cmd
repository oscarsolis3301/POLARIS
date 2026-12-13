# 7.4.0 no-dead-ends: reap skips a job whose record shows it ended (rc or end file) or that has no start stamp; output unchanged
# reap — `polaris reap [--dry-run]` stops ONLY what POLARIS started and marked (never-stall § 12.3). On
# 2026-11-30 ~26 leaked processes slowed every check for hours because nothing could tell they were
# POLARIS's. Pinned, through the CLI only:
#   a. --dry-run lists a leaked job (runner alive, watchdog gone, no rc), a golden leftover (its
#      POLARIS_GOLDEN_TAG older than any check deadline) and a dead lane (started in .polaris/wt/<ID>
#      of a card that is not active) — and stops nothing
#   b. reap stops those three, whole tree, one reason line each, appended to .polaris/bg/reaped.tsv;
#      an unmarked decoy and the lane of an ACTIVE card are untouched; a second reap finds nothing
# Only this fixture's lines are printed: reap sees the whole machine's goldens. Leaves nothing behind:
# on exit every process it started that is still alive AND still names this fixture in its environment
# is stopped through the kit's own _bgwatch_kill (never by name).
#
# HERMETIC: one throwaway repo under mktemp -d, HOME and USERPROFILE faked, the awake home and the
# heavy folder inside the fixture. No sha, no time, no pid, no absolute path is printed.
unset CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT
KIT="$(pwd)/kit/ops/polaris"
LIB="${KIT%/polaris}/lib"
FIX="$(mktemp -d)"
mine() { # mine <pid> — alive AND this fixture's (its environment names $FIX; Windows reuses pids)
  case "$1" in ''|*[!0-9]*) return 1;; esac
  kill -0 "$1" 2>/dev/null || return 1
  if [ -r "/proc/$1/environ" ]; then tr '\0' '\n' < "/proc/$1/environ" 2>/dev/null | grep -qF "$FIX"
  else ps eww -o command= -p "$1" 2>/dev/null | grep -qF "$FIX"; fi
}
stop() { mine "$1" && ( . "$LIB/bgwatch.sh"; _bgwatch_kill "$1" ) >/dev/null 2>&1; return 0; }
PIDS=""
settle() {
  local d k p
  for d in "$FIX"/repo/.polaris/bg/*/; do
    for k in wpid pid; do p="$(tr -dc 0-9 < "$d/$k" 2>/dev/null)"; PIDS="$PIDS $p"; done
  done
  for p in $PIDS; do stop "$p"; done
}
trap 'cd /; settle; rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home"
export POLARIS_AWAKE_HOME="$FIX/awake-home" POLARIS_HEAVY_DIR="$FIX/heavy"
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
mkdir -p "$R/ops/board/active" "$R/.polaris/wt/T-1" "$R/.polaris/wt/T-2"
printf '# T-2\n' > "$R/ops/board/active/T-2.md"
# the leaked job: a real bg job whose watchdog is then stopped whole (the kit's kill)
bash "$KIT" bg run leak --budget 600 -- sleep 300 >/dev/null 2>&1
W="$(tr -d '\r\n' < "$BG/leak/wpid")"; J="$(tr -d '\r\n' < "$BG/leak/pid")"
stop "$W"
i=0; while kill -0 "$W" 2>/dev/null && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
# a golden's leftover (a tag from long ago), an unmarked decoy, a dead lane and an active card's lane;
# none carries the tag check gave this golden. Each names the fixture (REAP_FIX) so the exit trap knows it.
env -u POLARIS_GOLDEN_TAG REAP_FIX="$FIX" POLARIS_GOLDEN_TAG=reapgold-1000000000-1 sleep 300 </dev/null >/dev/null 2>&1 & G=$!
env -u POLARIS_GOLDEN_TAG REAP_FIX="$FIX" sleep 300 </dev/null >/dev/null 2>&1 & D=$!
( cd "$R/.polaris/wt/T-1" && exec env -u POLARIS_GOLDEN_TAG REAP_FIX="$FIX" sleep 300 ) </dev/null >/dev/null 2>&1 & L1=$!
( cd "$R/.polaris/wt/T-2" && exec env -u POLARIS_GOLDEN_TAG REAP_FIX="$FIX" sleep 300 ) </dev/null >/dev/null 2>&1 & L2=$!
PIDS="$G $D $L1 $L2"
# ours — this fixture's lines only, pid and age folded, sorted
ours() { grep -E ': (job leak:|golden reapgold |lane T-[12]:)' | sed -e 's/ (pid [0-9]*)$//' -e 's/left behind [0-9]*[smh] ago/left behind <age> ago/' | LC_ALL=C sort; }
alive() { for x in "job:$J" "golden:$G" "decoy:$D" "lane T-1:$L1" "lane T-2:$L2"; do
  if kill -0 "${x##*:}" 2>/dev/null; then printf '  %s alive\n' "${x%:*}"; else printf '  %s gone\n' "${x%:*}"; fi; done; }
# up <pid> — the process has exec'd its marked command (its environment names the fixture)
up() { i=0; until mine "$1" || [ "$i" -ge 100 ]; do sleep 0.1; i=$((i + 1)); done; }
for p in $G $D $L1 $L2; do up "$p"; done

echo '== a. --dry-run lists, stops nothing =='
bash "$KIT" reap --dry-run 2>&1 | ours
alive
echo "reaped.tsv: $([ -f "$BG/reaped.tsv" ] && echo yes || echo no)"

echo '== b. reap stops the marked ones only =='
bash "$KIT" reap 2>&1 | ours
i=0; while { kill -0 "$J" || kill -0 "$G" || kill -0 "$L1"; } 2>/dev/null && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
alive
echo "reaped.tsv lines: $(grep -cE "$(printf '\t')(job leak:|golden reapgold |lane T-1:)" "$BG/reaped.tsv")"
echo "second reap: $(bash "$KIT" reap 2>&1 | ours | grep -c . || true)"
