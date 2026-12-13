# collect-one — the job-watcher helper is dropped and one collect command replaces it
# (ops/contracts/faster-lanes.md § 7, T-465; replaces runner-path). Four things meet here:
#   1. route --role RUNNER names the one collect command: the cheap tier's effort line, then exactly
#      one `collect:` line — no model, agent or `runner off` line, whatever runner/model_runner say
#   2. the machine-wide model guard has no runner hole: a polaris-runner spawn on Haiku is refused at
#      the door exactly as any Haiku spawn, a polaris-runner call on Haiku gets the session block,
#      and its Haiku result gets the caveat; a polaris-runner spawn that names no model still passes
#   3. the kit ships no polaris-runner.md under kit/.claude/agents/
#   4. install removes a stale polaris-runner.md left by an older kit, copies the kit's other agent
#      files and keeps the human's own; the Stop hook's landing-tail collect text has no --max
#
# HERMETIC: one mktemp -d; HOME, USERPROFILE and POLARIS_AWAKE_HOME inside it, the transcripts written
# here by hand. No sha, time, pid or absolute path is printed.
unset CLAUDE_CODE_SESSION_ID CLAUDE_SESSION_ID CLAUDE_EFFORT POLARIS_SHA POLARIS_ROOT CLAUDE_CONFIG_DIR POLARIS_HANDOVER_NEXT POLARIS_HANDOVER_CLI
KIT="$(pwd)/kit/ops/polaris"
KIT_DIR="$(pwd)/kit"
H="$(pwd)/kit/ops/hooks/model-guard.sh"
HOOK="$(pwd)/kit/ops/hooks/handover-hook.sh"
FIX="$(mktemp -d)"
trap 'cd /; rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"
mkdir -p "$HOME" "$FIX/tx/run/subagents"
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

echo "== 1. route names the one collect command =="
for k in '' 'runner: off' 'model_runner: sonnet' 'model_runner: haiku'; do
  printf '%s\n' "$k" > "$R/ops/CONVENTIONS.md"
  printf '  [%s]\n' "${k:-no runner settings}"
  bash "$KIT" route --role RUNNER 2>&1 | sed 's/^/    /'
  echo "    rc ${PIPESTATUS[0]}"
done
rm -f "$R/ops/CONVENTIONS.md"

echo "== 2. the model guard has no runner hole =="
ST="$HOME/.claude/polaris/model-state"; mkdir -p "$ST"
OPUS=claude-opus-5-5; HAIKU=claude-haiku-4-5
line() { printf '{"type":"assistant","message":{"model":"%s","content":[{"type":"text","text":"ok"}]}}\n' "$1"; }
TP="$FIX/tx/run.jsonl"; line "$OPUS" > "$TP"; printf '%s\n' "$OPUS" > "$ST/run"
line "$HAIKU" > "$FIX/tx/run/subagents/agent-r1.jsonl"
RUNNER=',"agent_id":"r1","agent_type":"polaris-runner"'
G() { # G <label> <event> <tool> <tool_input JSON> [extra top-level fields] [tail fields] — rc and words
  printf '{"session_id":"run","transcript_path":"%s","cwd":"%s","hook_event_name":"%s","tool_name":"%s"%s,"tool_input":%s%s}' \
    "$TP" "$R" "$2" "$3" "${5:-}" "$4" "${6:-}" > "$FIX/in"
  bash "$H" < "$FIX/in" > "$FIX/out" 2> "$FIX/err"; rc=$?
  printf '  %-44s rc %s\n' "$1" "$rc"
  while IFS= read -r l; do printf '      %s\n' "$l"; done < "$FIX/err"
  while IFS= read -r l; do printf '      %s\n' "$l"; done < "$FIX/out"
}
G 'spawn polaris-runner, model haiku' PreToolUse Agent '{"description":"d","prompt":"wait on x","subagent_type":"polaris-runner","model":"haiku"}'
G 'spawn general-purpose, model haiku' PreToolUse Agent '{"description":"d","prompt":"wait on x","subagent_type":"general-purpose","model":"haiku"}'
G 'spawn polaris-runner, no model' PreToolUse Agent '{"description":"d","prompt":"wait on x","subagent_type":"polaris-runner"}'
G 'runner on haiku: bg wait x' PreToolUse Bash '{"command":"bash ops/polaris bg wait x"}' "$RUNNER"
G 'runner on haiku: bg wait x --max 120' PreToolUse Bash '{"command":"bash ops/polaris bg wait x --max 120"}' "$RUNNER"
G 'runner result on haiku' PostToolUse Agent '{"description":"d","prompt":"wait","subagent_type":"polaris-runner"}' '' ',"tool_response":{"status":"completed","resolvedModel":"claude-haiku-4-5"}'

echo "== 3. the kit ships no job runner agent =="
[ -e "$KIT_DIR/.claude/agents/polaris-runner.md" ] && echo '  polaris-runner.md: SHIPPED' || echo '  polaris-runner.md: not in kit/.claude/agents'
for f in "$KIT_DIR"/.claude/agents/*.md; do [ -f "$f" ] && printf '  kit agent: %s\n' "${f##*/}"; done

echo "== 4. install removes a stale runner file, copies the kit agents, keeps the human's =="
T="$FIX/target"; A="$T/.claude/agents"
( set -e
  git init -q "$T"; cd "$T"; git config user.email t@t; git config user.name t
  echo x > a.txt; git add -A; git commit -qm init
) >/dev/null 2>&1
mkdir -p "$A"
printf -- '---\nname: polaris-runner\nmodel: haiku\n---\nan older kit\n' > "$A/polaris-runner.md"
printf -- '---\nname: mine\n---\n' > "$A/mine.md"
printf -- '---\nname: mine-runner\n---\n' > "$A/polaris-runner-mine.md"
bash "$KIT_DIR/ops/install.sh" "$T" > "$FIX/i.out" 2> "$FIX/i.err"; echo "  install rc $?"
for f in "$A"/*.md; do
  n="${f##*/}"
  if [ -f "$KIT_DIR/.claude/agents/$n" ]; then
    cmp -s "$f" "$KIT_DIR/.claude/agents/$n" && w="the kit's own bytes" || w='NOT the kit copy'
  else w='kept as found'; fi
  printf '  %s: %s\n' "$n" "$w"
done
[ -e "$A/polaris-runner.md" ] && echo '  polaris-runner.md: STALE FILE LEFT' || echo '  polaris-runner.md: removed'
grep -qiE 'polaris-runner|agents/' "$FIX/i.out" "$FIX/i.err" && echo '  OUTPUT NAMES THE AGENT' || echo '  no output line names the agent'

echo "== 5. the Stop hook's landing-tail collect text: one bg wait, no --max =="
D="$R/.polaris/handover/co-sid"; mkdir -p "$D" "$FIX/tr"; TR="$FIX/tr/co.jsonl"
printf 'handover: auto\nrun_max_tasks: 0\n' > "$R/ops/CONVENTIONS.md"
printf '{"type":"assistant","message":{"content":[{"type":"text","text":"done"}]}}\n' > "$TR"
printf '100 done T-1\n' > "$D/last-event"; touch -t 202001010000 "$D/last-event"
mkdir -p "$R/.polaris/bg/ship-T-1"; printf '%s\n' "$R" > "$R/.polaris/bg/ship-T-1/cwd"
printf '{"session_id":"co-sid","transcript_path":"%s","cwd":"%s","stop_hook_active":false,"hook_event_name":"Stop"}' "$TR" "$R" \
  | CLAUDE_CODE_SESSION_ID=co-sid bash "$HOOK" stop 2>&1 | sed 's/^/  /'
