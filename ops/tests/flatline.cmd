# flatline — the once-only flatline alarm (ops/contracts/arc-speed.md § 7, T-423). Keep-awake's pass, armed
# or not: a card in active/, no rc-less job under .polaris/bg/ and the repo's newest session beat (transcript
# or subagent .jsonl mtime) at least flatline_minutes old → .polaris/run/flatline and ONE notify-gate stall;
# it fires again only after a newer beat. `pulse --brief` prints the flatline line while the file's beat is
# still the newest beat.
#
# HERMETIC: one throwaway repo, POLARIS_AWAKE_HOME a mktemp registry, the presser stubbed, no daemon ever
# forked (only `--test tick` runs). The repo's ops/polaris is a stub that records its arguments, so the
# notify is counted, never run (it is backgrounded: polled, not slept). Mtimes are faked with touch -d @.
H="$(pwd)/kit/ops/hooks/awake-hook.sh"
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'cd /; rm -rf "$FIX"' EXIT
unset CLAUDE_PID CLAUDE_CODE_SESSION_ID POLARIS_PULSE_NOW
mkdir -p "$FIX/home" "$FIX/tx"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_AWAKE_PRESSER=": pressed" POLARIS_AWAKE_SPAWN=inline
( set -e
  git init -q -b main "$FIX/repo" 2>/dev/null || { git init -q "$FIX/repo"; git -C "$FIX/repo" symbolic-ref HEAD refs/heads/main; }
  cd "$FIX/repo"
  git config user.email t@t; git config user.name t
  echo x > a.txt; git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\n' > ops/CONVENTIONS.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
R="$(git -C "$FIX/repo" worktree list --porcelain | sed -n '1s/^worktree //p')"   # PRIMARY, as the CLI spells it
A="$FIX/awake"; CALLS="$FIX/calls"; TP="$FIX/tx/s1.jsonl"; : > "$TP"
mkdir -p "$A/sessions" "$A/repos" "$A/daemon"
printf '%s\n' "$R" > "$A/repos/1"
printf 'busy %s\n%s\n-\n%s\n' "$(date +%s)" "$TP" "$R" > "$A/sessions/s1"
printf 'printf "%%s\\n" "$*" >> "%s"\n' "$CALLS" > "$R/ops/polaris"
mkdir -p "$R/ops/board/active"
printf -- '---\nid: T-1\n---\n' > "$R/ops/board/active/T-1.md"
seen() { # seen <n> — wait (polled) until notify-gate stall was called n times, then print the count
  local i=0; while [ "$i" -lt 50 ] && [ "$(grep -cx 'notify-gate stall' "$CALLS" 2>/dev/null || echo 0)" -lt "$1" ]; do sleep 0.1; i=$((i + 1)); done
  sleep 0.3; printf 'notify-gate stall calls: %s\n' "$(grep -cx 'notify-gate stall' "$CALLS" 2>/dev/null || echo 0)"; }
fl() { printf 'flatline: %s\n' "$( [ -f "$R/.polaris/run/flatline" ] && cut -f3 "$R/.polaris/run/flatline" || echo absent )"; }
tick() { bash "$H" --test tick >/dev/null; }
NOW="$(date +%s)"

echo '== beat 9 min old (flatline_minutes 10): nothing =='
touch -d @$(( NOW - 540 )) "$TP"
tick; fl; seen 0
echo '== one active card, no live job, beat 11 min old: the file, and ONE notify over two passes =='
B1=$(( NOW - 660 )); touch -d @$B1 "$TP"
tick; tick; fl; seen 1
printf 'recorded beat is the newest beat: %s\n' "$( [ "$(cut -f2 "$R/.polaris/run/flatline")" = "$B1" ] && echo yes || echo no )"
echo '== pulse --brief prints the flatline while it stands =='
( cd "$R" && POLARIS_PULSE_NOW=$(( B1 + 660 )) bash "$KIT" pulse --brief 2>&1 ) | grep '^flatline' || echo 'no flatline line'
echo '== a newer beat (a subagent transcript): pulse --brief drops the line; quiet 11 more minutes → fires again =='
mkdir -p "$FIX/tx/s1/subagents"; B2=$(( NOW - 30 )); touch -d @$B2 "$FIX/tx/s1/subagents/a1.jsonl"
( cd "$R" && POLARIS_PULSE_NOW=$(( B2 + 5 )) bash "$KIT" pulse --brief 2>&1 ) | grep '^flatline' || echo 'no flatline line'
tick; seen 1
B2=$(( NOW - 600 )); touch -d @$B2 "$FIX/tx/s1/subagents/a1.jsonl"
tick; tick; seen 2
printf 'recorded beat is the newer beat: %s\n' "$( [ "$(cut -f2 "$R/.polaris/run/flatline")" = "$B2" ] && echo yes || echo no )"
B3=$(( NOW - 900 )); rm -f "$R/.polaris/run/flatline" "$FIX/tx/s1/subagents/a1.jsonl"; touch -d @$B3 "$TP"
echo '== a live rc-less job: nothing =='
mkdir -p "$R/.polaris/bg/ship-T-1"; printf '%s\n' "$NOW" > "$R/.polaris/bg/ship-T-1/start"; printf '9000\n' > "$R/.polaris/bg/ship-T-1/budget"
tick; fl
echo '== the job finished (rc written): it fires =='
printf '0\n' > "$R/.polaris/bg/ship-T-1/rc"
tick; fl; seen 3
rm -f "$R/.polaris/run/flatline"
echo '== no active card: nothing =='
mv "$R/ops/board/active/T-1.md" "$FIX/T-1.md"
tick; fl
mv "$FIX/T-1.md" "$R/ops/board/active/T-1.md"
echo '== flatline_minutes: 0 — off: nothing =='
printf 'base: main\nflatline_minutes: 0\n' > "$R/ops/CONVENTIONS.md"
tick; fl
echo '== flatline_minutes: 20 from this computer'"'"'s preferences, beat 15 min old: nothing; 25 min: it fires =='
printf 'base: main\n' > "$R/ops/CONVENTIONS.md"; printf 'flatline_minutes: 20\n' > "$FIX/prefs"
POLARIS_PREFS="$FIX/prefs" bash "$H" --test tick >/dev/null; fl
touch -d @$(( NOW - 1500 )) "$TP"
POLARIS_PREFS="$FIX/prefs" bash "$H" --test tick >/dev/null; fl; seen 4
echo '== the stalled marker stays an armed-run thing: never written here =='
printf 'stalled: %s\n' "$( [ -f "$R/.polaris/run/stalled" ] && echo present || echo absent )"
