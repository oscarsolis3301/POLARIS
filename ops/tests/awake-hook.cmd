# The keep-awake hook's ONE hard contract is SILENCE. `start busy idle end` run as Claude Code hooks:
# a byte on UserPromptSubmit's stdout is injected into the model's context, and rc 2 on Stop tells the
# harness to keep going. So the live path is asserted the only way that means anything — stdout
# BYTE-COUNTED at zero and the rc printed, for all four. The `--test` twin keeps stdout so a golden
# can read one pinned line per subcommand; those words are what the drill and the humans read, so they
# are pinned here verbatim (ops/contracts/keep-awake.md § `--test`).
#
# HERMETIC AND KEY-PRESS-FREE BY CONSTRUCTION: POLARIS_AWAKE_HOME points at a mktemp registry, so the
# owner's real ~/.claude/polaris/awake is never even created; POLARIS_AWAKE_PRESSER replaces the
# presser wholesale, so no synthetic key ever reaches a real desktop; POLARIS_AWAKE_SPAWN=inline and a
# FUTURE-dated daemon/beat mean no daemon is ever forked (only `--test tick` runs, and that is one
# verdict pass that never sleeps and never spawns) — the absence is asserted at the end, not assumed.
# The beat is dated 2030, not "now": ah_spawn's freshness test is `now - beat < TICK*3` (3 s here), so a
# beat stamped "now" went stale on a loaded machine before the hook read it and `busy` forked a real
# daemon (7.1.0 wave-1 seal, T-371). A future mtime is fresh whatever the load. Belt and braces: the
# EXIT trap asks any daemon this run did start to leave through its own `stop` seam (never a kill by
# name, never a pid from daemon/pid — that holds the hook's $$, which may be reused) and waits for it.
# CLAUDE_PID is unset so line 3 of every session file is the deterministic `-`; a live pid would be
# the one machine-specific byte the hook writes that carries no contract.
H="$(pwd)/kit/ops/hooks/awake-hook.sh"
FIX="$(mktemp -d)"
_ah_drill_exit() { # stop a daemon this drill started (its lock dir is the proof one runs), then clean up
  local i=0
  if [ -d "$FIX/awake/lock" ]; then
    : > "$FIX/awake/stop"
    while [ "$i" -lt 100 ] && [ -d "$FIX/awake/lock" ]; do sleep 0.1; i=$((i + 1)); done
  fi
  rm -rf "$FIX"
}
trap _ah_drill_exit EXIT
mkdir -p "$FIX/repo" "$FIX/tx"
export POLARIS_AWAKE_HOME="$FIX/awake"
export POLARIS_AWAKE_PRESSER="touch \"$FIX/pressed\""
export POLARIS_AWAKE_SPAWN=inline
export POLARIS_AWAKE_TICK=1
export POLARIS_AWAKE_GRACE=1
unset CLAUDE_PID
A="$FIX/awake"
# The registry root and the fixture root are the only machine-specific bytes in this run. Normalize
# exactly those two and diff everything else verbatim, so the printed words stay locked.
N() { sed -e "s#$FIX/awake#<home>#g" -e "s#$FIX#<fix>#g"; }
J() { printf '{"session_id":"%s","transcript_path":"%s","cwd":"%s","hook_event_name":"%s"}' "$1" "$2" "$3" "$4"; }
T() { J s1 "$TP" "$WT" "$1" | bash "$H" --test "$2"; }
S() { # the session file the hook just wrote, one labelled line at a time, the epoch normalized
  { n=0
    while IFS= read -r l; do n=$((n+1)); printf 'sessions/s1 line %s: %s\n' "$n" "$l"; done < "$A/sessions/s1"
  } | sed -e 's/: busy [0-9][0-9]*$/: busy <epoch>/' -e 's/: idle [0-9][0-9]*$/: idle <epoch>/' | N
}
# A cwd under /.polaris/wt/ names its primary fork-free — no git, no repo, still the real code path.
WT="$FIX/repo/.polaris/wt/T-999"
# The transcript_path Claude Code sends on Windows is JSON-escaped: every separator arrives as \\ and
# jstr has to give back single backslashes or the daemon's beat reads a path that does not exist.
TP='C:\\Users\\dev\\.claude\\projects\\demo\\s1.jsonl'

echo '== SessionStart creates the session as idle, and decodes the escaped Windows transcript_path =='
T SessionStart start
S

echo '== UserPromptSubmit marks it busy, rewrites lines 2-4 and registers the repo behind the cwd =='
TP="$FIX/tx/s1.jsonl"; : > "$TP"          # a REAL transcript from here on: its mtime IS the beat
T UserPromptSubmit busy
S
for f in "$A"/repos/*; do
  [ -f "$f" ] || continue
  printf 'repos/%s: %s\n' "${f##*/}" "$(cat "$f")"
done | sed 's#^repos/[0-9][0-9]*:#repos/<cksum>:#' | N

echo '== a second SessionStart (compact, resume) KEEPS the session — it never downgrades busy =='
T SessionStart start

echo '== tick: one verdict pass, at most one press, and the presser word lands in daemon/last-press =='
bash "$H" --test tick
printf 'presser side-effect: %s\n' "$( [ -f "$FIX/pressed" ] && echo yes || echo no )"
printf 'daemon/last-press: %s\n' "$(cat "$A/daemon/last-press")"

echo '== the disabled flag: the verdict is still reached and logged, the press never happens =='
touch "$A/disabled"                        # empty, so the 3600s expiry in ah_tick cannot reap it here
bash "$H" --test tick
printf 'daemon/last-press: %s\n' "$(cat "$A/daemon/last-press")"
rm -f "$A/disabled"

echo '== every session idle and its transcript cold: quiet, and nothing is pressed at all =='
T Stop idle
touch -t 200001010000 "$TP"                # beat older than the idle stamp — the one quiet condition
bash "$H" --test tick

echo '== SessionEnd forgets the session outright =='
T SessionEnd end

echo '== the registry this run built, paths normalized =='
( cd "$A" && find . -mindepth 1 | LC_ALL=C sort ) \
  | sed -e 's#^\./#<home>/#' -e 's#^<home>/repos/[0-9][0-9]*$#<home>/repos/<cksum>#'

echo '== THE LIVE PATH: zero bytes on stdout and rc 0, for every one of the four =='
for s in start busy idle end; do
  touch -t 203001010000 "$A/daemon/beat"   # future-dated: fresh under ANY load, so `busy` forks nothing
  J s2 "$FIX/tx/s2.jsonl" "$WT" Live | bash "$H" "$s" > "$FIX/live.out" 2>/dev/null; rc=$?
  printf 'live %-5s rc %s  live-stdout-bytes: %s\n' "$s" "$rc" "$(wc -c < "$FIX/live.out" | tr -d ' ')"
done
printf 'daemon/hook.log (the live path stderr sink): %s\n' "$( [ -f "$A/daemon/hook.log" ] && echo present || echo absent )"
printf 'daemon lock: %s\n' "$( [ -d "$A/lock" ] && echo present || echo absent )"
printf 'daemon/pid: %s\n' "$( [ -f "$A/daemon/pid" ] && echo present || echo absent )"
# --- walk-away § 4.5 (T-319): the armed run. $FIX/repo is registered above and no session is left,
#     so the plain verdict is quiet. The repo's ops/polaris is a stub that only records its arguments:
#     the reap and the stall notice are observed, never run (they are backgrounded; polled, not slept).
R="$FIX/repo"; RUN="$R/.polaris/run"; CALLS="$FIX/calls"; mkdir -p "$R/ops" "$RUN"
printf 'printf "%%s\n" "$*" >> "%s"\n' "$CALLS" > "$R/ops/polaris"
seen() { local i=0; while [ "$i" -lt 100 ] && ! grep -qx "$1" "$CALLS" 2>/dev/null; do sleep 0.1; i=$((i + 1)); done
  printf 'calls "%s": %s\n' "$1" "$(grep -cx "$1" "$CALLS" 2>/dev/null || echo 0)"; }
echo '== armed: no armed file, quiet; an armed run counts as active, nothing to reap, no stall yet =='
bash "$H" --test tick
printf '%s\nwalk-away\nreentries 0\n' "$(date +%s)" > "$RUN/s9.armed"
bash "$H" --test tick
printf 'stalled: %s\n' "$( [ -f "$RUN/stalled" ] && echo present || echo absent )"
echo '== armed: a stale armed file (older than reentry_hours) is not armed =='
printf '1700000000\nwalk-away\nreentries 0\n' > "$RUN/s8.armed"; mv "$RUN/s9.armed" "$FIX/s9.armed"
bash "$H" --test tick
mv "$FIX/s9.armed" "$RUN/s9.armed"; rm -f "$RUN/s8.armed"
echo '== armed: an rc-less job past its budget asks `bg reap`; one inside its budget does not =='
J="$R/.polaris/bg/hang"; mkdir -p "$J" "$R/.polaris/bg/young"
printf '%s\n' "$(( $(date +%s) - 1000 ))" > "$J/start"; printf '5\n' > "$J/budget"; printf '%s\n' "$R" > "$J/cwd"
printf '%s\n' "$(date +%s)" > "$R/.polaris/bg/young/start"; printf '900\n' > "$R/.polaris/bg/young/budget"
bash "$H" --test tick
seen 'bg reap'
echo '== armed: no beat for stall_minutes → the stalled marker and ONE notify-gate stall =='
touch -t 200001010000 "$RUN/s9.armed"
bash "$H" --test tick
seen 'notify-gate stall'
printf 'stalled: %s\n' "$(cut -f2 "$RUN/stalled")"
bash "$H" --test tick
seen 'notify-gate stall'
echo '== it never starts a model =='
printf 'model starts in the hook: %s\n' "$(grep -cE '(^|[^-])claude +(-p|--print|code)' "$H")"
# --- machine-prefs § 4 (T-334): reentry_hours from this computer's preferences when the repo has no
#     line; a repo line still beats it. The armed file is two hours old, the stalled marker stands.
printf '%s\nwalk-away\nreentries 0\n' "$(( $(date +%s) - 7200 ))" > "$RUN/s9.armed"
echo '== machine prefs: no machine file (POLARIS_PREFS empty) — the 12 h default, armed =='
POLARIS_PREFS= bash "$H" --test tick
echo '== machine prefs: the machine file says reentry_hours: 1 — the 2 h old run is not armed =='
printf '# POLARIS machine preferences\nreentry_hours: 1\n' > "$FIX/prefs"
POLARIS_PREFS="$FIX/prefs" bash "$H" --test tick
echo '== machine prefs: the repo says reentry_hours: 12 — the repo line wins, armed =='
printf 'reentry_hours: 12\n' > "$R/ops/CONVENTIONS.md"
POLARIS_PREFS="$FIX/prefs" bash "$H" --test tick
echo '== machine prefs: a blank repo line falls through to the machine line =='
printf 'reentry_hours:   # unset here\n' > "$R/ops/CONVENTIONS.md"
POLARIS_PREFS="$FIX/prefs" bash "$H" --test tick
rm -f "$R/ops/CONVENTIONS.md"
# --- shared-kit § 11 (T-352): registering the four hooks is the owner's grant. Run by an agent
#     (CLAUDECODE set), `install` refuses with rc 2 and the needs-you line, and writes no settings.json.
echo '== install run by an agent: refused, nothing written =='
mkdir -p "$FIX/agenthome"
ir=0; HOME="$FIX/agenthome" USERPROFILE="$FIX/agenthome" CLAUDECODE=1 bash "$H" install > "$FIX/inst.out" 2> "$FIX/inst.err" || ir=$?
printf 'rc %s · stdout bytes %s · needs-you lines %s\n' "$ir" "$(wc -c < "$FIX/inst.out" | tr -d ' ')" \
  "$(grep -c '^⛔ needs you: python ".*" --setup in your own terminal (permissions and hooks are yours to grant)$' "$FIX/inst.err")"
[ -e "$FIX/agenthome/.claude/settings.json" ] && echo 'settings.json: WRITTEN' || echo 'settings.json: not created'
# --- never-stall § 2.7 (T-355): a job whose watchdog tick is over 180 s old (the watchdog died or is
#     stuck) also asks `bg reap`, inside its budget; a fresh tick does not. The old past-budget job is
#     given its verdict first so it no longer asks. The job runs in its own folder and the stub now also
#     records the folder it was called from, so a late reap of an earlier case can never be counted here;
#     exactly one call counted = the fresh tick asked nothing.
echo '== armed: a stale watchdog tick asks `bg reap`; a fresh one does not =='
printf '0\n' > "$J/rc"; rm -rf "$R/.polaris/bg/young"
printf 'printf "%%s @ %%s\\n" "$*" "${PWD##*/}" >> "%s"\n' "$CALLS" > "$R/ops/polaris"
printf '%s\n' "$(date +%s)" > "$RUN/s9.armed"
K="$R/.polaris/bg/ticking"; mkdir -p "$K" "$R/tickdir"
printf '%s\n' "$(date +%s)" > "$K/start"; printf '900\n' > "$K/budget"; printf '%s\n' "$R/tickdir" > "$K/cwd"
printf '%s\n' "$(date +%s)" > "$K/wtick"
bash "$H" --test tick >/dev/null
printf '%s\n' "$(( $(date +%s) - 500 ))" > "$K/wtick"
bash "$H" --test tick >/dev/null
seen 'bg reap @ tickdir'
# --- arc-speed § 7 (T-423): the flatline alarm rides the same pass, armed or not. An active card, no
#     rc-less job and no session beat for this repo → .polaris/run/flatline and ONE notify-gate stall,
#     beside the stalled marker, which stands as before.
echo '== flatline: an active card, no live job, no beat → the flatline file and one notify =='
printf '0\n' > "$K/rc"; mkdir -p "$R/ops/board/active"; printf 'x\n' > "$R/ops/board/active/T-1.md"
bash "$H" --test tick >/dev/null
bash "$H" --test tick >/dev/null
seen 'notify-gate stall @ repo'
printf 'flatline: %s · stalled: %s\n' "$(cut -f3 "$RUN/flatline")" "$(cut -f2 "$RUN/stalled")"
