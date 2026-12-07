# speed-session — T-418 step 2 (ops/contracts/arc-speed.md § 2): `speed --session [<title|path>]` runs
# the kit's session_speed.py with an --expect file built from the board: one row per card claimed in
# the last 7 days, model word = the `model:` line `route <ID>` prints. So section I names the helper
# that ran on a model its card's route did not name. Read-only; no python → one line, rc 1.
#
# HERMETIC: a throwaway fixture repo + a fixture ~/.claude (HOME and USERPROFILE) under mktemp -d,
# transcript timestamps fixed and TZ=UTC0, the CLI run from INSIDE the fixture repo.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export TZ=UTC0
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  printf '.polaris/\n' > .gitignore; echo v1 > a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'test: true\n' > ops/CONVENTIONS.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"; mkdir -p .polaris ops/board/ready ops/board/active
# T-2: 1 point → cheap → sonnet. T-3: 3 points → mid → opus. T-4: 1 point, but claimed 8 days ago.
card() { printf -- '---\nid: %s\npoints: %s\nrisk: normal\n---\n## Why\nfixture\n' "$1" "$2" > "ops/board/active/$1.md"; }
card T-2 1; card T-3 3; card T-4 1
NOW="$(date +%s)"
{
  printf '{"ts":%d,"ev":"claim","id":"T-2","who":"t","note":"","pts":1}\n' "$((NOW - 3600))"
  printf '{"ts":%d,"ev":"claim","id":"T-3","who":"t","note":"","pts":3}\n' "$((NOW - 1800))"
  printf '{"ts":%d,"ev":"claim","id":"T-2","who":"t","note":"","pts":1}\n' "$((NOW - 600))"
  printf '{"ts":%d,"ev":"claim","id":"T-4","who":"t","note":"","pts":1}\n' "$((NOW - 8 * 86400))"
  printf '{"ts":%d,"ev":"claim","id":"T-99","who":"t","note":"","pts":1}\n' "$((NOW - 60))"
} >> ops/board/EVENTS.ndjson
export HOME="$FIX/home" USERPROFILE="$FIX/home"
P="$HOME/.claude/projects/repo"
mkdir -p "$P/sess/subagents"
cat > "$P/sess.jsonl" <<'EOF'
{"type":"custom-title","customTitle":"Wizard run"}
{"type":"user","timestamp":"2026-01-01T10:00:00Z","cwd":"/x/repo","version":"2.0.0","message":{"role":"user","content":"build the wizard"}}
{"type":"assistant","timestamp":"2026-01-01T10:00:30Z","message":{"id":"m1","model":"claude-opus-5","usage":{"output_tokens":1200},"content":[{"type":"text","text":"spawning"}]}}
{"type":"assistant","timestamp":"2026-01-01T10:40:20Z","message":{"id":"m2","model":"claude-opus-5","usage":{"output_tokens":300},"content":[{"type":"text","text":"done"}]}}
EOF
helper() {
  printf '{"type":"user","timestamp":"2026-01-01T10:%s:00Z","message":{"role":"user","content":"%s"}}\n' "$2" "$3"
  printf '{"type":"assistant","timestamp":"2026-01-01T10:%s:00Z","message":{"id":"%s-a","model":"%s","usage":{"output_tokens":400},"content":[{"type":"text","text":"ok"}]}}\n' "$((10#$2 + 9))" "$1" "$4"
}
helper a1 01 'You are a BUILDER. Claim T-2.' claude-opus-5 > "$P/sess/subagents/agent-a1.jsonl"
helper a2 02 'Claim T-3.' claude-opus-5 > "$P/sess/subagents/agent-a2.jsonl"
helper a3 03 'Claim T-4.' claude-opus-5 > "$P/sess/subagents/agent-a3.jsonl"
snap() { { git status --porcelain; git rev-parse HEAD; find . "$HOME" -path ./.git -prune -o -type f -print | sort | xargs cksum 2>/dev/null; } | cksum; }
BEFORE="$(snap)"
echo "by-path:"; bash "$KIT" speed --session "$P/sess.jsonl" > "$FIX/out" 2>&1; RC=$?
sed -n -e '1p' -e '/^I\. /p' "$FIX/out"; echo "  rc=$RC"
echo "by-title:"; bash "$KIT" speed --session wizard RUN 2>&1 | sed -n '/^I\. /p'
echo "newest:"; bash "$KIT" speed --session 2>&1 | sed -n '1p'
echo "no-match:"; bash "$KIT" speed --session no such words 2>&1; echo "  rc=$?"
[ "$BEFORE" = "$(snap)" ] && echo "read-only: repo and transcripts byte-identical after" || echo "read-only: CHANGED"
# No python: both probes fail → one line on stderr, rc 1, no report.
python3() { return 1; }; python() { return 1; }; export -f python3 python
echo "no-python:"; bash "$KIT" speed --session "$P/sess.jsonl" 2>&1; echo "  rc=$?"
unset -f python3 python
