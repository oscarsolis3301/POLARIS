# reap-ended — reap never proposes or kills a job whose record shows it ended (ops/contracts/no-dead-ends.md
# § 19). `reap --dry-run` once proposed killing the processes of jobs that ended months ago: their pids
# had since been given to other programs. Pinned, through the CLI only:
#   a. three jobs whose record shows they ended — an rc file (ended), an end file with no rc yet
#      (ending), an rc file from before start stamps (old) — each with its pid now a live stranger
#      whose stamp matches: `polaris reap --dry-run` lists none of them; a live job with no watchdog
#      still is
#   b. `bg reap` (all three past their budget, watchdog gone, this folder) kills only the live job
#      past its budget; every stranger is still alive afterwards
# Only this fixture's job lines are printed. Leaves nothing behind: on exit every process it started
# that is still alive AND still names this fixture in its environment is stopped through the kit's own
# _bgwatch_kill (never by name). Never touches the repository's own .polaris/bg/.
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
# the live job: a real bg job whose watchdog is then stopped whole (the kit's kill)
bash "$KIT" bg run live --budget 600 -- sleep 300 >/dev/null 2>&1
W="$(tr -d '\r\n' < "$BG/live/wpid")"; J="$(tr -d '\r\n' < "$BG/live/pid")"
stop "$W"
i=0; while kill -0 "$W" 2>/dev/null && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
# strangers: live processes of this fixture that took over the pids of ended jobs
up() { i=0; until mine "$1" || [ "$i" -ge 100 ]; do sleep 0.1; i=$((i + 1)); done; }
env -u POLARIS_GOLDEN_TAG REAP_FIX="$FIX" sleep 300 </dev/null >/dev/null 2>&1 & S1=$!
env -u POLARIS_GOLDEN_TAG REAP_FIX="$FIX" sleep 300 </dev/null >/dev/null 2>&1 & S2=$!
env -u POLARIS_GOLDEN_TAG REAP_FIX="$FIX" sleep 300 </dev/null >/dev/null 2>&1 & S3=$!
PIDS="$S1 $S2 $S3"
for p in $S1 $S2 $S3; do up "$p"; done
sh -c 'exit 0' & G=$!; wait "$G"
# ended <name> <pid> <rc|-> <stamp: yes|no> — a job dir by hand, started long ago, past a 300 s budget,
# its watchdog a pid already gone, its cwd this folder, its pid the stranger's (stamp matching or none)
ended() {
  mkdir -p "$BG/$1"; printf '%s\n' "$2" > "$BG/$1/pid"; printf '%s\n' "$G" > "$BG/$1/wpid"
  printf '1000\n' > "$BG/$1/start"; printf '1060\n' > "$BG/$1/end"; printf '300\n' > "$BG/$1/budget"
  printf '%s\n' "$R" > "$BG/$1/cwd"; printf 'true\n' > "$BG/$1/cmd"; : > "$BG/$1/log"
  [ "$3" = - ] || printf '%s\n' "$3" > "$BG/$1/rc"
  [ "$4" = no ] || ( . "$LIB/bgwatch.sh"; _bgwatch_stamp "$2" ) > "$BG/$1/stamp"
}
ended ended "$S1" 0 yes
ended ending "$S2" - yes
ended old "$S3" 0 no
ours() { grep -E ': job (live|ended|ending|old):' | sed -e 's/ (pid [0-9]*)$//' | LC_ALL=C sort; }
alive() { for x in "live job:$J" "stranger of ended:$S1" "stranger of ending:$S2" "stranger of old:$S3"; do
  if kill -0 "${x##*:}" 2>/dev/null; then printf '  %s alive\n' "${x%:*}"; else printf '  %s gone\n' "${x%:*}"; fi; done; }

echo '== a. reap --dry-run lists the live job only =='
bash "$KIT" reap --dry-run 2>&1 | ours
alive

echo '== b. bg reap kills only the live job past its budget =='
printf '%s\n' "$(( $(date +%s) - 700 ))" > "$BG/live/start"
bash "$KIT" bg reap 2>&1 | LC_ALL=C sort
i=0; while kill -0 "$J" 2>/dev/null && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
alive
for n in ended ending old; do printf '%s: rc %s · overrun %s\n' "$n" "$(tr -d '\r\n' 2>/dev/null < "$BG/$n/rc" || echo none)" \
  "$([ -f "$BG/$n/overrun" ] && echo yes || echo no)"; done
echo "reap --dry-run after: $(bash "$KIT" reap --dry-run 2>&1 | ours | grep -c . || true)"
