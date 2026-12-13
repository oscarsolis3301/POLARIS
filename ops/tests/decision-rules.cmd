# decision-rules — 7.4.0 one-decision (T-490): ops/RULES.tsv gains a `path` row for ops/board/decisions/,
# so an Edit or Write of a decision file (e.g. D-1-abcd.tsv) is refused by the write guard, and a file
# beside it (ops/board/ready/) is not. Only `defer` writes decisions, through a shell redirect the guard
# never sees (that writer is built by a later card of the plan, so the golden pins the refusal only).
# Uses a copy of this repo's own RULES.tsv. HERMETIC: one mktemp -d; fake HOME; nothing time- or path-bound printed.
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/home" USERPROFILE="$T/home" POLARIS_AWAKE_HOME="$T/home" CLAUDE_CONFIG_DIR="$T/home/.claude"
export POLARIS_PREFS= CLAUDECODE=1
unset DP_TRUST CLAUDE_EFFORT POLARIS_GUARD_PY POLARIS_HOME POLARIS_GUARD_TEST_NOPY
P="$T/p"; mkdir -p "$P/ops/board/decisions" "$P/ops/board/ready" "$T/home"
cp kit/ops/launcher "$P/ops/polaris"; cp ops/RULES.tsv "$P/ops/RULES.tsv"
OG="$PWD/kit/ops/hooks/ownership-guard.sh"
g() { # g <label> <tool> <path> — the verdict of the write guard
  local k=content; [ "$2" = Edit ] && k=new_string
  r="$(cd "$P" && printf '{"session_id":"op","hook_event_name":"PreToolUse","cwd":"%s","tool_name":"%s","tool_input":{"file_path":"%s","%s":"x"}}' "$P" "$2" "$3" "$k" | bash "$OG" 2>&1)"; rc=$?
  case "$r" in *decision*) v="refused: decision files are written only by polaris defer";; '') v=allowed;; *) v="other: rc $rc";; esac
  printf '%-44s %s\n' "$1" "$v"
}
g 'Edit D-1-abcd.tsv' Edit "$P/ops/board/decisions/D-1-abcd.tsv"
g 'Write D-2-wxyz.tsv' Write "$P/ops/board/decisions/D-2-wxyz.tsv"
g 'Write a card in ready/' Write "$P/ops/board/ready/T-1.md"
echo "the rule: $(awk -F'\t' '$1=="ops/board/decisions/"{print $2" "$3}' "$P/ops/RULES.tsv")"
