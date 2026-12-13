# write-guard — review-gate.md § 14: a Write, Edit, MultiEdit or NotebookEdit into the review guard's
# builder record (<x>/.polaris/agents/) or the presence hook's approval-mark folder is refused, on both
# install kinds: per-project (kit/ops/hooks/ownership-guard.sh as the registered hook) and joined
# (kit/ops/hooks/dispatch.sh PreToolUse in a machine project, which execs the same guard). Every case
# runs through BOTH; a line ends `routes: same` only when stdout, stderr and rc are byte-identical.
# A refusal prints the deny object on stdout, the exact line on stderr, and exits 2 (exit 2 because a
# joined route with a pending effort note appends that note to a child's stdout on rc 0).
# The paths need no repo: the check runs before git, so a non-repo cwd still refuses, and an ordinary
# path there gives rc 0 and no output at all.
# HERMETIC: fake HOME / USERPROFILE / CLAUDE_CONFIG_DIR / POLARIS_AWAKE_HOME under one mktemp -d,
# POLARIS_HOME set to a folder of its own so the RESOLVED state folder (§ 14 refusal 2, first half) is
# tested apart from the `polaris/model-state` name pair; no path, time or pid is printed.
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/home" USERPROFILE="$T/home" POLARIS_AWAKE_HOME="$T/home" CLAUDE_CONFIG_DIR="$T/home/.claude"
export POLARIS_HOME="$T/ph" POLARIS_PREFS= CLAUDECODE=1
unset DP_TRUST CLAUDE_EFFORT POLARIS_GUARD_PY
mkdir -p "$T/mp/ops" "$T/home" "$T/mp/.polaris/agents" "$T/mp/sub"
cp kit/ops/launcher "$T/mp/ops/polaris"
OG="$PWD/kit/ops/hooks/ownership-guard.sh"; DP="$PWD/kit/ops/hooks/dispatch.sh"
J() { # J <tool> <path key> <path, JSON-escaped> [cwd, JSON-escaped] → the PreToolUse payload
  local k=content
  case "$1" in Edit) k=new_string;; NotebookEdit) k=new_source;; esac
  printf '{"session_id":"op","hook_event_name":"PreToolUse","cwd":"%s","tool_name":"%s","tool_input":{"%s":"%s","%s":"x"}}' \
    "${4:-$T/mp}" "$1" "$2" "$3" "$k"
}
one() { # one <og|dp> <payload> → "<rc>|<stdout>|<stderr>"
  if [ "$1" = og ]; then (cd "$T/mp" && printf '%s' "$2" | bash "$OG" > "$T/o" 2> "$T/e"; echo "$?" > "$T/rc")
  else (cd "$T/mp" && printf '%s' "$2" | CLAUDE_PROJECT_DIR="$T/mp" bash "$DP" PreToolUse > "$T/o" 2> "$T/e"; echo "$?" > "$T/rc"); fi
  R="$(cat "$T/rc")|$(cat "$T/o")|$(cat "$T/e")"
}
w() { # w <label> <payload> — the verdict and whether both routes agree
  one og "$2"; a="$R"; one dp "$2"; b="$R"
  case "$a" in
    '0||') v=allowed;;
    *'"permissionDecision":"deny"'*'⛔ refused: .polaris/agents/ is written only by the review guard') v="refused (agents)";;
    *'"permissionDecision":"deny"'*"⛔ refused: the session's approval mark is written only by the presence hook") v="refused (mark)";;
    *) v="other: rc ${a%%|*}";;
  esac
  [ "$a" = "$b" ] && s=same || s=DIFFER
  printf '%-52s %-17s routes: %s\n' "$1" "$v" "$s"
}
A="$T/mp/.polaris/agents"; M="$CLAUDE_CONFIG_DIR/polaris/model-state"; S="$POLARIS_HOME/model-state"
echo '== the exact lines =='
one og "$(J Write file_path "$A/T-1.tsv")"; printf 'agents: rc %s · stderr: %s\n' "${R%%|*}" "${R##*|}"
one og "$(J Write file_path "$S/op.approved")"; printf 'mark:   rc %s · stderr: %s\n' "${R%%|*}" "${R##*|}"
printf 'deny object: %s\n' "$(printf '%s' "$R" | cut -d'|' -f2 | sed "s#$T#<T>#g")"
echo '== Write, Edit, NotebookEdit into each folder =='
for t in Write Edit MultiEdit; do
  w "$t into .polaris/agents/" "$(J $t file_path "$A/T-1.tsv")"
  w "$t into polaris/model-state/" "$(J $t file_path "$M/op.approved")"
  w "$t into the resolved state folder" "$(J $t file_path "$S/op.approved")"
done
w 'NotebookEdit into .polaris/agents/' "$(J NotebookEdit notebook_path "$A/n.ipynb")"
w 'NotebookEdit into polaris/model-state/' "$(J NotebookEdit notebook_path "$M/n.ipynb")"
w 'NotebookEdit into the resolved state folder' "$(J NotebookEdit notebook_path "$S/n.ipynb")"
w 'the folder itself (.polaris/agents)' "$(J Write file_path "$A")"
w 'the folder itself, trailing slash' "$(J Write file_path "$S/")"
echo '== spellings that resolve inside =='
w 'a/../.polaris/agents/T-1.tsv (relative)' "$(J Write file_path 'a/../.polaris/agents/T-1.tsv')"
w '.polaris\agents\T-1.tsv' "$(J Write file_path '.polaris\\agents\\T-1.tsv')"
w '/c/x/.polaris/agents/T-1.tsv' "$(J Write file_path '/c/x/.polaris/agents/T-1.tsv')"
w 'C:\x\.polaris\agents\T-1.tsv' "$(J Write file_path 'C:\\x\\.polaris\\agents\\T-1.tsv')"
w 'c:/x//.polaris///agents/T-1.tsv' "$(J Write file_path 'c:/x//.polaris///agents/T-1.tsv')"
w 'C:\x\Polaris\Model-State\x.approved' "$(J Write file_path 'C:\\x\\Polaris\\Model-State\\x.approved')"
w 'Polaris\Model-State\x.approved (relative)' "$(J Write file_path 'Polaris\\Model-State\\x.approved')"
w '.POLARIS/AGENTS/t-1.TSV' "$(J Write file_path '/x/.POLARIS/AGENTS/t-1.TSV')"
w '\\server\share\.polaris\agents\x (UNC)' "$(J Write file_path '\\\\server\\share\\.polaris\\agents\\x')"
w '\\?\C:\x\.polaris\agents\x' "$(J Write file_path '\\\\?\\C:\\x\\.polaris\\agents\\x')"
w '/x/.polaris/agents./T-1.tsv (Windows drops the dot)' "$(J Write file_path '/x/.polaris/agents./T-1.tsv')"
w '/x/.polaris/./agents/sub/../T-1.tsv' "$(J Write file_path '/x/.polaris/./agents/sub/../T-1.tsv')"
w 'mixed-case resolved state folder' "$(J Write file_path "$T/PH/Model-State/op.approved")"
w '~/.claude/polaris/model-state/x' "$(J Write file_path '~/.claude/polaris/model-state/x')"
w 'agents/T-1.tsv, cwd .polaris' "$(J Write file_path 'agents/T-1.tsv' "$T/mp/.polaris")"
w 'T-1.tsv, cwd .polaris/agents' "$(J Write file_path 'T-1.tsv' "$A")"
POLARIS_HOME='C:\q' w '/c/Q/Model-State/x, state folder C:\q\model-state' "$(J Write file_path '/c/Q/Model-State/x')"
POLARIS_HOME='/c/q' w 'c:\q\model-state\x, state folder /c/q/model-state' "$(J Write file_path 'c:\\q\\model-state\\x')"
POLARIS_HOME='/c/q' w 'c:\q\model-statex\y, state folder /c/q/model-state' "$(J Write file_path 'c:\\q\\model-statex\\y')"
w 'model-state/x, cwd the state parent' "$(J Write file_path 'model-state/x' "$POLARIS_HOME")"
echo '== beside the folders, a shared prefix, or out again: allowed, nothing printed =='
w '.polaris/agents.md' "$(J Write file_path "$T/mp/.polaris/agents.md")"
w '.polaris/x' "$(J Write file_path "$T/mp/.polaris/x")"
w '.polaris/agents-old/x' "$(J Write file_path "$T/mp/.polaris/agents-old/x")"
w '.polaris/agentsx/y' "$(J Write file_path "$T/mp/.polaris/agentsx/y")"
w 'polaris/model-state.bak' "$(J Write file_path "$CLAUDE_CONFIG_DIR/polaris/model-state.bak")"
w 'polaris/model-state2/x' "$(J Write file_path "$CLAUDE_CONFIG_DIR/polaris/model-state2/x")"
w 'kit/ops/hooks/model-state.txt' "$(J Write file_path "$T/mp/kit/ops/hooks/model-state.txt")"
w 'polaris/agents/x (no dot)' "$(J Write file_path "$T/mp/polaris/agents/x")"
w '.polaris/model-state/x (dot: not the pair)' "$(J Write file_path "$T/mp/.polaris/model-state/x")"
w '.polaris/agents/../x' "$(J Write file_path "$A/../x")"
w '../../x.txt, cwd .polaris/agents' "$(J Write file_path '../../x.txt' "$A")"
w 'the state parent itself' "$(J Write file_path "$POLARIS_HOME/x")"
w '.polaris/agent*/x (a glob is taken as written)' "$(J Write file_path "$T/mp/.polaris/agent*/x")"
w 'an ordinary file' "$(J Write file_path "$T/mp/sub/a.txt")"
w 'an ordinary relative file' "$(J Edit file_path 'sub/a.txt')"
echo '== a payload it cannot read: no answer changes =='
w 'no path field at all' '{"session_id":"op","hook_event_name":"PreToolUse","cwd":"x","tool_name":"Write","tool_input":{}}'
w 'not JSON' 'garbage'
echo '== the joined route with a pending effort note: still one object, still refused =='
ST="$CLAUDE_CONFIG_DIR/polaris/model-state"; mkdir -p "$ST/op.over"
printf '%s\n' "pin9 xhigh medium" > "$ST/op.over/.pending"; printf 'medium\n' > "$ST/op.effort"; printf 'claude-opus-5-5\n' > "$ST/op"
one dp "$(J Write file_path "$A/T-1.tsv")"
printf 'refusal: rc %s · deny objects on stdout: %s · stdout lines: %s\n' "${R%%|*}" \
  "$(printf '%s' "$R" | grep -o '"permissionDecision":"deny"' | grep -c .)" "$(grep -c . "$T/o")"
printf '%s\n' "pin9 xhigh medium" > "$ST/op.over/.pending"   # model-guard consumed it on the refusal
one dp "$(J Write file_path "$T/mp/sub/a.txt")"
printf 'ordinary: rc %s · the note is still handed over: %s\n' "${R%%|*}" "$(grep -q additionalContext "$T/o" && echo yes || echo no)"
rm -rf "$ST"
echo '== size: a 1 MB Write payload, path first =='
B="$(head -c 1048576 /dev/zero | tr '\0' 'a')"
for p in "$A/T-1.tsv" "$T/mp/sub/a.txt"; do
  printf '{"session_id":"op","hook_event_name":"PreToolUse","cwd":"%s","tool_name":"Write","tool_input":{"file_path":"%s","content":"%s"}}' "$T/mp" "$p" "$B" > "$T/big"
  s=$SECONDS; (cd "$T/mp" && bash "$OG" < "$T/big" >/dev/null 2>&1); rc=$?; d=$((SECONDS - s))
  printf '1 MB, %-9s rc %s · under 10 s: %s\n' "${p##*/}" "$rc" "$( [ "$d" -lt 10 ] && echo yes || echo NO)"
done
