# presence-guard — is the owner here, or away? (ops/contracts/away.md § 1–2, Executable checks B1)
# Canned hook payloads through kit/ops/hooks/presence-guard.sh --test, which prints ONE word after
# performing the same state writes the real hook does. Each case names a session; the state files it
# leaves behind are shown as present/absent and by their first line (never the approval's epoch).
# HERMETIC: HOME, USERPROFILE and POLARIS_AWAKE_HOME are faked together under one mktemp -d, so the
# real ~/.claude is never read or written. No sha, path or time is printed.
H="$(pwd)/kit/ops/hooks/presence-guard.sh"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"; mkdir -p "$HOME"
S="$HOME/.claude/polaris/model-state"
P() { # P <event> <sid> <tool> [mode] — one payload, the word, the rc
  local m=''; [ -n "${4:-}" ] && m=",\"permission_mode\":\"$4\""
  printf '{"session_id":"%s","transcript_path":"x","cwd":"x"%s,"hook_event_name":"%s","tool_name":"%s","tool_input":{"q":"a \\"quoted\\" permission_mode"}}' "$2" "$m" "$1" "$3" \
    | bash "$H" --test 2>"$FIX/err"; echo "  rc=$? stderr=$(wc -c < "$FIX/err" | tr -d ' ')"
}
A() { [ -f "$S/$1.approved" ] && echo "  $1.approved: present" || echo "  $1.approved: absent"; }
M() { if [ -f "$S/$1.mode" ]; then echo "  $1.mode: $(head -n 1 "$S/$1.mode")"; else echo "  $1.mode: absent"; fi; }

echo '--- no approval on record, auto mode: away all the same (never-stall § 11.1)'
P PreToolUse s1 AskUserQuestion auto; A s1
echo '--- ExitPlanMode went through (PostToolUse): the approval is on record'
P PostToolUse s1 ExitPlanMode auto; A s1
echo '--- approved + auto, the question tool: refused'
P PreToolUse s1 AskUserQuestion auto
echo '--- approved + bypassPermissions: refused'
P PreToolUse s1 AskUserQuestion bypassPermissions
echo '--- approved + dontAsk: refused'
P PreToolUse s1 AskUserQuestion dontAsk
echo '--- approved + default: here'
P PreToolUse s1 AskUserQuestion default; M s1
echo '--- a Bash call in auto: no opinion, the mode is recorded'
P PreToolUse s1 Bash auto; M s1
echo '--- no permission_mode after a recorded auto: the recorded one counts, refused'
P PreToolUse s1 AskUserQuestion
echo '--- mode plan: here, and the old approval is gone'
P PreToolUse s1 AskUserQuestion plan; A s1; M s1
echo '--- plan -> auto (the plan was approved by the mode change): on record again, refused'
P UserPromptSubmit s1 '' auto; A s1; M s1
P PreToolUse s1 AskUserQuestion auto
echo '--- a second approval keeps the first one and its slugs'
printf 'away\n' >> "$S/s1.approved"
P PostToolUse s1 ExitPlanMode auto; echo "  s1.approved line 2: $(sed -n 2p "$S/s1.approved")"
echo '--- garbage, empty, no event: allow:error, rc 0'
printf 'not json at all' | bash "$H" --test; echo "  rc=$?"
printf '' | bash "$H" --test; echo "  rc=$?"
printf '{"session_id":"s9"}' | bash "$H" --test; echo "  rc=$?"
echo '--- session id ../x: nothing written'
P PostToolUse ../x ExitPlanMode auto
echo "  files under home named x: $(find "$FIX" -name 'x.*' | wc -l | tr -d ' ')"
echo '--- HOME unset: allow:error'
( unset HOME; P PreToolUse s1 AskUserQuestion auto )
echo '--- the real output: the pinned deny line, and nothing at all when here'
printf '{"session_id":"s1","permission_mode":"auto","hook_event_name":"PreToolUse","tool_name":"AskUserQuestion","tool_input":{}}' | bash "$H"; echo "rc=$?"
printf '{"session_id":"s2","permission_mode":"default","hook_event_name":"PreToolUse","tool_name":"AskUserQuestion","tool_input":{}}' | bash "$H" | wc -c | tr -d ' '
echo '--- lib/presence.sh under set -eu: bind appends once, only to an approval on record; covers needs away + the slug'
(
  set -eu
  . kit/ops/lib/presence.sh
  r() { if "$@"; then echo "  $* rc=0"; else echo "  $* rc=1"; fi; }
  export CLAUDE_CODE_SESSION_ID=s1
  _presence_bind away; _presence_bind ui-kit; _presence_bind ui-kit; _presence_bind 'bad slug'
  echo "  s1.approved slugs: $(sed -n '2,$p' "$S/s1.approved" | tr '\n' ' ')"
  r _presence_covers ui-kit; r _presence_covers nope; r _presence_away
  export CLAUDE_CODE_SESSION_ID=s3
  _presence_bind away; echo "  s3.approved: $([ -f "$S/s3.approved" ] && echo present || echo absent)"
  r _presence_covers away
  printf 'default\n' > "$S/s1.mode"; export CLAUDE_CODE_SESSION_ID=s1
  r _presence_covers ui-kit; r _presence_away
  unset CLAUDE_CODE_SESSION_ID; _presence_state; echo "  no sid: $PRESENCE / $PRESENCE_WHY"
)
echo "  subshell rc=$?"
# --- walk-away § 1, § 4.1, § 4.4 (T-319): the approval ARMS the run in the primary the cwd names.
#     The cwd is sent JSON-escaped (every / as \\), the way Claude Code sends a Windows one.
R="$FIX/repo"; mkdir -p "$R/ops/board"; RUN="$R/.polaris/run"
ESC="$(printf '%s' "$R" | sed 's#/#\\\\#g')"
PA() { # PA <event> <sid> <tool> <mode> <cwd> [prompt] — one payload with a real cwd, the word
  local pr=''; [ -n "${6:-}" ] && pr=",\"prompt\":\"$6\""
  printf '{"session_id":"%s","transcript_path":"x","cwd":"%s","permission_mode":"%s","hook_event_name":"%s","tool_name":"%s"%s,"tool_input":{}}' \
    "$2" "$5" "$4" "$1" "$3" "$pr" | bash "$H" --test 2>"$FIX/err"; echo "  rc=$? stderr=$(wc -c < "$FIX/err" | tr -d ' ')"
}
AR() { # the armed file, line by line, the epoch shown only as its shape
  if [ -f "$RUN/$1.armed" ]; then
    echo "  $1.armed line 1: $(sed -n 1p "$RUN/$1.armed" | sed 's/^[0-9][0-9]*$/<epoch>/')"
    echo "  $1.armed line 2: [$(sed -n 2p "$RUN/$1.armed")]"
    echo "  $1.armed line 3: $(sed -n 3p "$RUN/$1.armed")"
  else echo "  $1.armed: absent"; fi
}
echo '--- armed: ExitPlanMode in a repo with a board writes <primary>/.polaris/run/<sid>.armed with the slug'
printf '1700000000\nwalk-away\n' > "$S/a1.approved"
PA PostToolUse a1 ExitPlanMode auto "$ESC"; AR a1
echo '--- armed: a second approval keeps the armed file as it is'
printf '1700000000\nwalk-away\nreentries 2\n' > "$RUN/a1.armed"
PA PostToolUse a1 ExitPlanMode auto "$ESC"; AR a1
echo '--- armed: mode plan removes it beside the approval'
PA PreToolUse a1 Bash plan "$ESC"; A a1; AR a1
echo '--- armed: plan -> auto is the other approval path, and arms again (no slug on record yet)'
PA UserPromptSubmit a1 '' auto "$ESC"; A a1; AR a1
echo '--- armed: a worktree cwd arms its primary'
PA PostToolUse a2 ExitPlanMode auto "$R/.polaris/wt/T-1"; AR a2
rm -f "$RUN/a2.armed"
echo '--- armed: no board under the cwd, nothing armed'
PA PostToolUse a3 ExitPlanMode auto "$FIX/home"; AR a3
echo "  run dirs under home: $(find "$FIX/home" -name run -type d | wc -l | tr -d ' ')"
echo '--- re-entry: reentry unset (session) — the prefix means nothing'
printf '%s\nwalk-away\nreentries 0\n' "$(date +%s)" > "$RUN/a1.armed"
PA UserPromptSubmit r1 '' auto "$ESC" "POLARIS re-entry: run bash ops/polaris pulse --reenter"; A r1
echo '--- re-entry: reentry: desktop — the fresh session inherits the approval and the slug'
printf 'reentry: desktop\n' > "$R/ops/CONVENTIONS.md"
PA UserPromptSubmit r1 '' auto "$ESC" "POLARIS re-entry: run bash ops/polaris pulse --reenter"; A r1
echo "  r1.approved line 2: $(sed -n 2p "$S/r1.approved")"
PA PreToolUse r1 AskUserQuestion auto "$ESC"
echo '--- re-entry: another prompt is no re-entry'
PA UserPromptSubmit r2 '' auto "$ESC" "keep going"; A r2
echo '--- re-entry: reentries at reentry_max (3) — refused'
printf '%s\nwalk-away\nreentries 3\n' "$(date +%s)" > "$RUN/a1.armed"
PA UserPromptSubmit r3 '' auto "$ESC" "POLARIS re-entry: go"; A r3
echo '--- re-entry: the armed run is older than reentry_hours (12) — refused'
printf '1700000000\nwalk-away\nreentries 0\n' > "$RUN/a1.armed"
PA UserPromptSubmit r4 '' auto "$ESC" "POLARIS re-entry: go"; A r4
# --- machine-prefs § 4 (T-334): reentry, reentry_hours and reentry_max fall back to this computer's
#     preferences when the repo has no line; a repo line still beats them. The armed run is 2 h old.
printf '%s\nwalk-away\nreentries 0\n' "$(( $(date +%s) - 7200 ))" > "$RUN/a1.armed"
printf 'reentry_hours: 1\n' > "$FIX/prefs"
echo '--- machine prefs: repo reentry: desktop, machine reentry_hours: 1 — the 2 h old run is refused'
POLARIS_PREFS="$FIX/prefs" PA UserPromptSubmit m1 '' auto "$ESC" "POLARIS re-entry: go"; A m1
echo '--- machine prefs: the same with POLARIS_PREFS empty (layer off) — the 12 h default, inherited'
POLARIS_PREFS= PA UserPromptSubmit m2 '' auto "$ESC" "POLARIS re-entry: go"; A m2
echo '--- machine prefs: the repo also says reentry_hours: 12 — the repo line wins, inherited'
printf 'reentry: desktop\nreentry_hours: 12\n' > "$R/ops/CONVENTIONS.md"
POLARIS_PREFS="$FIX/prefs" PA UserPromptSubmit m3 '' auto "$ESC" "POLARIS re-entry: go"; A m3
echo '--- machine prefs: no repo line at all, the machine file says reentry: desktop — inherited'
: > "$R/ops/CONVENTIONS.md"; printf 'reentry: desktop\n' > "$FIX/prefs"
POLARIS_PREFS="$FIX/prefs" PA UserPromptSubmit m4 '' auto "$ESC" "POLARIS re-entry: go"; A m4
echo '--- machine prefs: the machine file says reentry_max: 0 — refused'
printf 'reentry: desktop\nreentry_max: 0\n' > "$FIX/prefs"
POLARIS_PREFS="$FIX/prefs" PA UserPromptSubmit m5 '' auto "$ESC" "POLARIS re-entry: go"; A m5
echo '--- hook-dispatch § 1 (T-343): the sourced _pg_hook says exactly what the standalone script says'
# SR <label> [args…] — $IJ through `bash "$H" args…` and through `. "$H"; _pg_hook args…` in a
# `set -u` subshell whose stdin is that same payload: rc, stdout and stderr byte-compared, the payload
# still unread on stdin afterwards, nounset still on and LC_ALL as it was.
SR() {
  local lb="$1"; shift
  printf '%s' "$IJ" > "$FIX/in"
  bash "$H" "$@" < "$FIX/in" > "$FIX/o1" 2> "$FIX/e1"; r1=$?
  ( set -u; lc="${LC_ALL-unset}"; . "$H"; IN="$IJ"
    { _pg_hook "$@"; left=''; IFS= read -r -d '' left; } < "$FIX/in"
    printf '%s' "$HOUT" > "$FIX/o2"; printf '%s' "$HERR" > "$FIX/e2"
    k=''; [ "$left" = "$IJ" ] || k="$k stdin-read"; case "$-" in *u*) ;; *) k="$k nounset-lost";; esac
    [ "${LC_ALL-unset}" = "$lc" ] || k="$k LC_ALL-changed"; printf '%s' "$k" > "$FIX/k2"; exit "$HRC" ); r2=$?
  v=same; cmp -s "$FIX/o1" "$FIX/o2" && cmp -s "$FIX/e1" "$FIX/e2" && [ "$r1" = "$r2" ] || v=DIFFERENT
  o="$(head -c 80 "$FIX/o2")"
  echo "  $lb: rc $r1/$r2 $v$(cat "$FIX/k2") · stdout $(wc -c < "$FIX/o2" | tr -d ' ') bytes${o:+: $o}"
}
IJ='{"session_id":"q1","permission_mode":"auto","hook_event_name":"PostToolUse","tool_name":"ExitPlanMode","tool_input":{}}'
SR 'ExitPlanMode went through'; A q1
IJ='{"session_id":"q1","permission_mode":"auto","hook_event_name":"PreToolUse","tool_name":"AskUserQuestion","tool_input":{}}'
SR 'approved + auto, the question tool'
SR 'the same under --test' --test
IJ='{"session_id":"q2","permission_mode":"default","hook_event_name":"PreToolUse","tool_name":"AskUserQuestion","tool_input":{}}'
SR 'here: no opinion'; SR 'here under --test' --test
IJ='not json at all'; SR 'garbage under --test' --test
IJ=''; SR 'no stdin at all'
# --- never-stall § 11.2 (T-364): in auto mode with no approval, the run's first ops/polaris new | claim
#     | begin ARMS it — <sid>.approved = `<epoch> auto` and the armed file, exactly as an approval does.
#     The verdict of that call is unchanged; nothing else arms, and an approval on record is kept.
PB() { # PB <sid> <mode> <command> — a PreToolUse Bash payload with a real cwd, the word
  printf '{"session_id":"%s","cwd":"%s","permission_mode":"%s","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"%s"}}' \
    "$1" "$ESC" "$2" "$3" | bash "$H" --test 2>"$FIX/err"; echo "  rc=$? stderr=$(wc -c < "$FIX/err" | tr -d ' ')"
}
AP() { if [ -f "$S/$1.approved" ]; then echo "  $1.approved: $(sed -n 1p "$S/$1.approved" | sed 's/^[0-9][0-9]*/<epoch>/') · lines: $(wc -l < "$S/$1.approved" | tr -d ' ')"; else echo "  $1.approved: absent"; fi; }
echo '--- arming: bash ops/polaris new in auto mode, no approval — approved `<epoch> auto` and armed'
PB n1 auto 'bash ops/polaris new T --title x'; AP n1; AR n1
echo '--- arming: cd <dir> && bash ops/polaris claim in bypassPermissions — armed'
PB n2 bypassPermissions 'cd sub && bash ops/polaris claim T-1'; AP n2; AR n2
echo '--- arming: ops/polaris begin in dontAsk — armed'
PB n3 dontAsk 'ops/polaris begin'; AP n3; AR n3
echo '--- arming: ls, and a read-only polaris verb — nothing'
PB n4 auto 'ls -la'; AP n4; AR n4
PB n4 auto 'bash ops/polaris status'; AP n4; AR n4
echo '--- arming: default mode — nothing'
PB n5 default 'bash ops/polaris new T --title x'; AP n5; AR n5
echo '--- arming: an approval on record is never overwritten'
printf '1700000000\nwalk-away\n' > "$S/n6.approved"
PB n6 auto 'bash ops/polaris new T --title x'; echo "  n6.approved: $(tr '\n' ' ' < "$S/n6.approved")"; AR n6
echo '--- arming: after it, the question tool is refused as away'
PA PreToolUse n1 AskUserQuestion auto "$ESC"
# --- 7.4.0 one-decision: <sid>.transcript (contract § 0, § 7, T-485) — new cases only, no line above
#     changed. One line, the transcript path, written ONLY from a payload with no "agent_id" whose
#     transcript_path (from the payload head) ends <sid>.jsonl; every other payload leaves it as it was.
#     SYNTHETIC payloads only — no real transcript is read. The P() payloads above send "x": no pointer.
PT() { # PT <sid> <event> <the payload's fields before hook_event_name, JSON> [tool_input JSON] — the word
  local ti=''; [ -n "${4:-}" ] && ti=",\"tool_name\":\"Bash\",\"tool_input\":$4"
  printf '{"session_id":"%s",%s,"hook_event_name":"%s"%s}' "$1" "$3" "$2" "$ti" \
    | bash "$H" --test 2>"$FIX/err"; echo "  rc=$? stderr=$(wc -c < "$FIX/err" | tr -d ' ')"
}
TP() { if [ -f "$S/$1.transcript" ]; then echo "  $1.transcript: [$(cat "$S/$1.transcript")] lines: $(wc -l < "$S/$1.transcript" | tr -d ' ')"; else echo "  $1.transcript: absent"; fi; }
echo '--- pointer: a main-session prompt writes it'
PT t1 UserPromptSubmit '"transcript_path":"/home/u/.claude/projects/K/t1.jsonl","cwd":"/w","permission_mode":"default","prompt":"hi"'; TP t1
echo '--- pointer: a JSON-escaped Windows path — each \\ folds to /'
PT t1 PreToolUse '"transcript_path":"C:\\Users\\u\\.claude\\projects\\K\\t1.jsonl","cwd":"x"' '{"command":"ls"}'; TP t1
echo '--- pointer: a subagent payload (agent_id) for the same session — left as it was'
PT t1 PreToolUse '"transcript_path":"/home/u/.claude/projects/K/sub/t1.jsonl","agent_id":"a1","agent_type":"x"' '{"command":"ls"}'; TP t1
echo '--- pointer: agent_id AFTER the head, inside tool_input — left as it was (anywhere counts)'
PT t1 PreToolUse '"transcript_path":"/home/u/.claude/projects/K/t1.jsonl"' '{"command":"ls","agent_id":"a1"}'; TP t1
echo '--- pointer: a path for another session — left as it was'
PT t1 UserPromptSubmit '"transcript_path":"/home/u/.claude/projects/K/t2.jsonl","prompt":"hi"'; TP t1
echo '--- pointer: a last component that only ends in the name (xt1.jsonl), or a .json — left as it was'
PT t1 UserPromptSubmit '"transcript_path":"/home/u/.claude/projects/K/xt1.jsonl","prompt":"hi"'; TP t1
PT t1 UserPromptSubmit '"transcript_path":"/home/u/.claude/projects/K/t1.json","prompt":"hi"'; TP t1
echo '--- pointer: a path with .. — left as it was'
PT t1 UserPromptSubmit '"transcript_path":"/home/u/.claude/projects/K/../../../tmp/t1.jsonl","prompt":"hi"'; TP t1
echo '--- pointer: a relative path — left as it was'
PT t1 UserPromptSubmit '"transcript_path":"projects/K/t1.jsonl","prompt":"hi"'; TP t1
echo '--- pointer: an escaped quote, a \n, a \u escape in the path — left as it was'
PT t1 UserPromptSubmit '"transcript_path":"/home/u/a\"b/t1.jsonl","prompt":"hi"'; TP t1
PT t1 UserPromptSubmit '"transcript_path":"/home/u/a\nb/t1.jsonl","prompt":"hi"'; TP t1
PT t1 UserPromptSubmit '"transcript_path":"/home/u/\u002e\u002e/t1.jsonl","prompt":"hi"'; TP t1
echo '--- pointer: an empty, a missing, a non-string transcript_path — left as it was'
PT t1 UserPromptSubmit '"transcript_path":"","prompt":"hi"'; TP t1
PT t1 UserPromptSubmit '"cwd":"x","prompt":"hi"'; TP t1
PT t1 UserPromptSubmit '"transcript_path":null,"prompt":"hi"'; TP t1
echo '--- pointer: transcript_path only inside tool_input — left as it was'
PT t1 PreToolUse '"cwd":"x"' '{"command":"ls","transcript_path":"/home/u/.claude/projects/K/t1.jsonl"}'; TP t1
echo '--- pointer: the path written into a prompt as text (escaped JSON) — left as it was'
PT t1 UserPromptSubmit '"cwd":"x","prompt":"\"transcript_path\":\"/evil/t1.jsonl\""'; TP t1
echo '--- pointer: a subagent of a fresh session, and garbage — no file at all'
PT t3 PreToolUse '"transcript_path":"/home/u/.claude/projects/K/t3.jsonl","agent_id":"a1"' '{"command":"ls"}'; TP t3
printf '{"session_id":"t4","transcript_path":"/k/t4.jsonl"' | bash "$H" --test; TP t4
printf '{"session_id":"t4","transcript_path":"/k/t4.jsonl","hook_event_name":"UserPromptSubmit","prompt":"h' | bash "$H" --test; TP t4
echo '--- pointer: a prompt that says go writes the pointer and nothing else — no approval, no armed run'
PT t5 UserPromptSubmit '"transcript_path":"/home/u/.claude/projects/K/t5.jsonl","cwd":"'"$ESC"'","permission_mode":"default","prompt":"go"'; TP t5
PT t5 UserPromptSubmit '"transcript_path":"/home/u/.claude/projects/K/t5.jsonl","cwd":"'"$ESC"'","prompt":"POLARIS decision D-1-abcd for plan p: go"'; A t5; AR t5
echo "  t5 state files: $(cd "$S" && ls t5.* | tr '\n' ' ')"
echo '--- pointer: the sourced _pg_hook writes it exactly as the standalone script does'
IJ='{"session_id":"t6","transcript_path":"/home/u/.claude/projects/K/t6.jsonl","hook_event_name":"UserPromptSubmit","prompt":"hi"}'
SR 'main-session prompt under --test' --test; TP t6
# --- review round 1 (T-485): only a `..` COMPONENT refuses the path; a folder named like my..app is a name.
echo '--- pointer: a folder named my..app — written'
PT t7 UserPromptSubmit '"transcript_path":"/home/u/my..app/K/t7.jsonl","prompt":"hi"'; TP t7
echo '--- pointer: a /../ component, a Windows \\..\\ component, a ..\\ start — left as it was'
PT t7 UserPromptSubmit '"transcript_path":"/home/u/K/../t7.jsonl","prompt":"hi"'; TP t7
PT t7 UserPromptSubmit '"transcript_path":"C:\\u\\..\\K\\t7.jsonl","prompt":"hi"'; TP t7
PT t7 UserPromptSubmit '"transcript_path":"../K/t7.jsonl","prompt":"hi"'; TP t7
echo '--- pointer: a ...name and a name.. folder are names — written'
PT t7 UserPromptSubmit '"transcript_path":"/home/u/...k/a../t7.jsonl","prompt":"hi"'; TP t7
