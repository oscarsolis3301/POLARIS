# bg-collect — one collect command for a long job (ops/contracts/faster-lanes.md § 6). Pinned, through the CLI:
#   a. `bg wait <name>` with no flag waits up to 540 s (the harness's 600 s tool cap less a 60 s margin),
#      then prints the plain resumable line, rc 2. Proven without waiting: a no-op `sleep` on PATH for
#      the wait call alone turns each 2 s poll into an instant one, and the 30 s progress notes count up
#      to the cap — the last note says the budget.
#   b. POLARIS_BG_WAIT_MAX replaces the 540 (digits only; empty, a word, a sign or a fraction is
#      ignored); --max beats it; --done ignores it.
#   c. no flag, a finished job: green rc 0, red rc 1 — the verdicts unchanged.
#   d. watch's still-running line is the plain `bash ops/polaris bg wait <n>` (no --max suffix), rc 2.
#
# HERMETIC: one throwaway repo under mktemp -d, HOME faked, prefs off. Held jobs wait on a stop file
# the test writes (never a guessed margin), and every held job is released and collected before exit.
unset CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT POLARIS_PROGRESS_FAKE CLAUDECODE POLARIS_BG_WAIT_MAX
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
cleanup() { trap - EXIT INT TERM HUP; : > "$FIX/stop" 2>/dev/null; cd /; sleep 1; rm -rf "$FIX"; }
trap cleanup EXIT
trap 'cleanup; exit 130' INT; trap 'cleanup; exit 143' TERM; trap 'cleanup; exit 129' HUP
mkdir -p "$FIX/home" "$FIX/fast" "$FIX/count"
export HOME="$FIX/home" USERPROFILE="$FIX/home" CLAUDE_CONFIG_DIR="$FIX/home/.claude" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake-home" POLARIS_HEAVY_DIR="$FIX/heavy" PYTHONIOENCODING=utf-8
printf '#!/bin/sh\nexit 0\n' > "$FIX/fast/sleep"; chmod +x "$FIX/fast/sleep"
cat > "$FIX/count/sleep" <<EOS
#!/bin/sh
echo . >> "$FIX/polls"
[ \$(wc -l < "$FIX/polls") -lt 3 ] || : > "$FIX/stop"
exec /bin/sleep 0.5
EOS
chmod +x "$FIX/count/sleep"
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
N() { sed -e 's#[^ ]*/\.polaris/bg/#<reg>/#g' -e 's#pid [0-9][0-9]*#pid <pid>#g' -e 's# in [0-9][0-9]*[smh]# in <t>#' | tr -d '\r'; }
last() { grep -E "waiting on|still running" | tail -2; }   # the last progress note and the verdict line
HOLD="until [ -f '$FIX/stop' ]; do sleep 0.2; done"
bash "$KIT" bg run held -- sh -c "$HOLD" >/dev/null 2>&1
echo "== a. no flag: 540 s, then the plain line =="
PATH="$FIX/fast:$PATH" bash "$KIT" bg wait held 2>&1 | N | last; echo "rc=${PIPESTATUS[0]}"
echo "== b. POLARIS_BG_WAIT_MAX =="
POLARIS_BG_WAIT_MAX=60 PATH="$FIX/fast:$PATH" bash "$KIT" bg wait held 2>&1 | N | last; echo "60: rc=${PIPESTATUS[0]}"
POLARIS_BG_WAIT_MAX=0 bash "$KIT" bg wait held 2>&1 | N; echo "0: rc=${PIPESTATUS[0]}"
# An ignored value leaves the 540 in force: a counting `sleep` releases the held job at its 3rd poll
# (6 s waited), so an ignored value ends green; one wrongly taken as 0 ends `still running`, rc 2.
for v in "" abc -5 " 0" 0s 1.5; do
  rm -f "$FIX/polls"
  POLARIS_BG_WAIT_MAX="$v" PATH="$FIX/count:$PATH" bash "$KIT" bg wait held 2>&1 | N | tail -1 | sed "s#^#'$v' ignored: #"
  rm -f "$FIX/stop"; bash "$KIT" bg run held --force -- sh -c "$HOLD" >/dev/null 2>&1
done
POLARIS_BG_WAIT_MAX=600 bash "$KIT" bg wait held --max 0 2>&1 | N; echo "--max beats it: rc=${PIPESTATUS[0]}"
POLARIS_BG_WAIT_MAX=0 bash "$KIT" bg wait held --max x >/dev/null 2>&1; echo "--max x still refused: rc=$?"
: > "$FIX/stop"
POLARIS_BG_WAIT_MAX=0 bash "$KIT" bg wait held --done 2>&1 | N | tail -1; echo "--done ignores it: rc=${PIPESTATUS[0]}"
rm -f "$FIX/stop"
echo "== c. no flag, a finished job =="
bash "$KIT" bg run ok -- sh -c 'echo hello' >/dev/null 2>&1
bash "$KIT" bg wait ok 2>&1 | N; echo "rc=${PIPESTATUS[0]}"
bash "$KIT" bg run bad -- sh -c 'echo oops; exit 2' >/dev/null 2>&1
bash "$KIT" bg wait bad 2>&1 | N; echo "rc=${PIPESTATUS[0]}"
echo "== d. watch: still running names the plain command =="
bash "$KIT" watch --name slow --max 0 -- sh -c "$HOLD" 2>&1 | N; echo "rc=${PIPESTATUS[0]}"
: > "$FIX/stop"
bash "$KIT" bg wait slow 2>&1 | N | tail -1; echo "collected: rc=${PIPESTATUS[0]}"
