# session-speed — T-418 (ops/contracts/arc-speed.md § 1): kit/ops/session_speed.py is the owner's
# validated speed-report script (the approved plan's appendix), shipped VERBATIM in sections A-H, plus
# ONE section I. MODELS that compares each helper's model with the model route named for its card
# (--expect <tsv>). Read-only: the fixture tree is byte-identical after every run.
#
# HERMETIC: small synthetic transcripts under mktemp -d, fixed timestamps, TZ=UTC0 (the script prints
# local clock times), so the report is byte-stable on any machine.
S="$(pwd)/kit/ops/session_speed.py"
PY=""
python3 -c pass >/dev/null 2>&1 && PY=python3 || { python -c pass >/dev/null 2>&1 && PY=python; } || true
[ -n "$PY" ] || { echo "no python"; exit 0; }
export TZ=UTC0
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
# the home the script searches (~/.claude/projects) is the fixture too: HOME and USERPROFILE
export HOME="$FIX" USERPROFILE="$FIX"
P="$FIX/.claude/projects/repo"
mkdir -p "$P/sess/subagents"
# The lead: one prompt typed, one helper spawned, one answer.
cat > "$P/sess.jsonl" <<'EOF'
{"type":"custom-title","customTitle":"Fixture run"}
{"type":"user","timestamp":"2026-01-01T10:00:00Z","cwd":"/x/repo","version":"2.0.0","permissionMode":"default","message":{"role":"user","content":"build the wizard"}}
{"type":"assistant","timestamp":"2026-01-01T10:00:30Z","message":{"id":"m1","model":"claude-opus-5","usage":{"output_tokens":1200},"content":[{"type":"tool_use","id":"tu1","name":"Agent","input":{"description":"spawn builders"}}]}}
{"type":"user","timestamp":"2026-01-01T10:40:00Z","message":{"content":[{"type":"tool_result","tool_use_id":"tu1"}]}}
{"type":"assistant","timestamp":"2026-01-01T10:40:20Z","message":{"id":"m2","model":"claude-opus-5","usage":{"output_tokens":300},"content":[{"type":"text","text":"done"}]}}
EOF
# helper(name, start-minute, end-minute, prompt, model)
helper() {
  printf '{"type":"user","timestamp":"2026-01-01T10:%s:00Z","message":{"role":"user","content":"%s"}}\n' "$2" "$4"
  printf '{"type":"assistant","timestamp":"2026-01-01T10:%s:30Z","message":{"id":"%s-a","model":"%s","usage":{"output_tokens":400},"content":[{"type":"tool_use","id":"%s-w","name":"Write","input":{"file_path":"src/%s.py","content":"a\\nb\\nc"}}]}}\n' "$2" "$1" "$5" "$1" "$1"
  printf '{"type":"user","timestamp":"2026-01-01T10:%s:40Z","message":{"content":[{"type":"tool_result","tool_use_id":"%s-w"}]}}\n' "$2" "$1"
  printf '{"type":"assistant","timestamp":"2026-01-01T10:%s:00Z","message":{"id":"%s-b","model":"%s","usage":{"output_tokens":100},"content":[{"type":"text","text":"ok"}]}}\n' "$3" "$1" "$5"
}
helper a1 01 20 'You are a BUILDER. Claim T-2 and build it (T-5 waits).' claude-opus-5 > "$P/sess/subagents/agent-a1.jsonl"
helper a2 02 25 'Claim T-3.' claude-sonnet-5 > "$P/sess/subagents/agent-a2.jsonl"
helper a3 03 10 'Look around, no card.' claude-haiku-5 > "$P/sess/subagents/agent-a3.jsonl"
helper a4 04 12 'Claim T-77.' claude-opus-5 > "$P/sess/subagents/agent-a4.jsonl"
snap() { find "$FIX" -type f | sort | xargs cksum; }
BEFORE="$(snap)"
echo "no-expect:"; "$PY" "$S" "$P/sess.jsonl"; echo "  rc=$?"
printf 'T-2\tsonnet\nT-3\tsonnet\nT-9\topus\n' > "$FIX/expect.tsv"
echo "one-offender:"; "$PY" "$S" --expect "$FIX/expect.tsv" "$P/sess.jsonl" | sed -n '/^I\. /p'; echo "  rc=$?"
printf 'T-2\tOPUS\r\nT-3\tsonnet\r\n' > "$FIX/expect.tsv"
echo "all-match:"; "$PY" "$S" "$P/sess.jsonl" --expect "$FIX/expect.tsv" | sed -n '/^I\. /p'
# more than 8 offenders: eight more helpers on opus whose cards route to sonnet, after the first four
for i in 1 2 3 4 5 6 7 8 9; do
  helper "b$i" "3$i" "4$i" "Claim T-10$i." claude-opus-5 > "$P/sess/subagents/agent-b$i.jsonl"
  printf 'T-10%s\tsonnet\n' "$i" >> "$FIX/expect.tsv"
done
echo "over-8:"; "$PY" "$S" --expect "$FIX/expect.tsv" "$P/sess.jsonl" | sed -n '/^I\. /p'
rm -f "$P"/sess/subagents/agent-b*.jsonl "$FIX/expect.tsv"
[ "$BEFORE" = "$(snap)" ] && echo "read-only: fixture byte-identical after" || echo "read-only: FIXTURE CHANGED"
echo "by-title:"; "$PY" "$S" fixture RUN | sed -n 1p
echo "newest:"; "$PY" "$S" | sed -n 1p
echo "no-match:"; "$PY" "$S" no such words 2>&1; echo "  rc=$?"
# A-H are the appendix verbatim: the checksum of the copied ranges is the appendix's own.
echo "a-h-verbatim: $(awk '/^NL = chr\(10\)/{on=1} /^ARGS = sys.argv/{on=0} /^M = T\(path\)/{on=1} on{print} /^print\(.   . \+ . \| .\.join\(row\)\)/{on=0}' "$S" | cksum)"
