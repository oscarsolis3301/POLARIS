# hops-real — never-stall § 16.1: the one hook (kit/ops/hooks/dispatch.sh) appends ONE line per Read,
# Grep, Glob, Edit, Write and MultiEdit made inside a task worktree to <primary>/.polaris/hops/<ID>.tsv
# (`<epoch> TAB <tool> TAB <path or pattern>`), and one per Bash call whose first word reads or searches
# (grep rg cat head tail ls find, sed -n, git grep, git show — the coordinator's 2026-12-01 measurement:
# agents on a 5,679-file repo looked through Bash, 54 grep + 52 sed, Read 0-2 times a card). A worktree
# path is written relative to it. Nothing outside a worktree, no PostToolUse, no other Bash command.
# `hops --real [<ID>…]` reads them back: `<ID>  opened <n> files · edited <m> · searches <s> · reads
# before first edit <r>`; no ID → the last 10 cards (by their newest line) plus a median line.
# HERMETIC: one mktemp -d; fake HOME / USERPROFILE / CLAUDE_CONFIG_DIR; POLARIS_PREFS= ; CLAUDECODE set;
# epochs are printed as E; the engine is this kit's index.py with POLARIS_ROOT set (the hops-due pattern).
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/home" USERPROFILE="$T/home" POLARIS_AWAKE_HOME="$T/home" CLAUDE_CONFIG_DIR="$T/home/.claude"
export POLARIS_PREFS= CLAUDECODE=1 PYTHONIOENCODING=utf-8
unset DP_TRUST CLAUDE_EFFORT
DP="$(pwd)/kit/ops/hooks/dispatch.sh"; PY="$(pwd)/kit/ops/index.py"
M="$T/mp"; W="$M/.polaris/wt/T-1"
mkdir -p "$M/ops" "$W/src" "$M/.git/worktrees/T-1" "$M/.polaris/wt/T-2" "$M/.git/worktrees/T-2" "$T/home"
cp kit/ops/launcher "$M/ops/polaris"
pl() { # pl <event> <cwd> <tool> <tool_input fields>
  printf '{"session_id":"op","hook_event_name":"%s","cwd":"%s","tool_name":"%s","tool_input":{%s}}' "$1" "$2" "$3" "$4"
}
hk() { # hk <event> <cwd> <tool> <fields> — through the dispatcher, from the payload's cwd; verdict dropped
  ( cd "$2" && pl "$@" | CLAUDE_PROJECT_DIR="$M" bash "$DP" "$1" >/dev/null 2>&1 ); }
show() { # show <ID> — the card's records, epochs folded to E
  if [ -f "$M/.polaris/hops/$1.tsv" ]; then
    awk -F'\t' '{ sub(/\r$/, ""); print "  " ($1 ~ /^[0-9]+$/ ? "E" : "?") " | " $2 " | " $3 }' "$M/.polaris/hops/$1.tsv"
  else echo "  (no file)"; fi
}
real() { POLARIS_ROOT="$M" python "$PY" hops --real "$@" 2>&1 | tr -d '\r'; echo "  rc=${PIPESTATUS[0]}"; }

echo "--- 1. a card's lookups and edits, from inside its worktree"
hk PreToolUse "$W" Read "\"file_path\":\"$W/src/a.py\""
hk PreToolUse "$W" Grep '"pattern":"def \\(main","path":"src"'
hk PreToolUse "$W" Glob '"pattern":"src/**/*.py"'
hk PreToolUse "$W" Bash '"command":"grep -rn foo src","description":"look"'
hk PreToolUse "$W" Bash '"command":"sed -n 1,40p src/a.py"'
hk PreToolUse "$W" Bash '"command":"git show HEAD:src/b.py"'
hk PreToolUse "$W" Edit "\"file_path\":\"$W/src/a.py\",\"old_string\":\"a\",\"new_string\":\"b\""
hk PreToolUse "$W" Write "\"file_path\":\"$W/src/new.py\",\"content\":\"x\""
hk PreToolUse "$W" MultiEdit "\"file_path\":\"$W/src/a.py\",\"edits\":[]"
hk PreToolUse "$W" Read '"file_path":"src/c.py"'
show T-1
echo "--- 2. never recorded: other Bash commands, sed without -n, PostToolUse, the primary, a non-task folder"
hk PreToolUse "$W" Bash '"command":"npm test"'
hk PreToolUse "$W" Bash '"command":"sed -i s/a/b/ src/a.py"'
hk PreToolUse "$W" Bash '"command":"git status"'
hk PostToolUse "$W" Read "\"file_path\":\"$W/src/a.py\""
hk PreToolUse "$M" Read "\"file_path\":\"$M/ops/polaris\""
hk PreToolUse "$M" Grep '"pattern":"x"'
hk PreToolUse "$W" Agent '"prompt":"x"'
show T-1 | awk 'END { print "  T-1 still has " NR " lines" }'
ls "$M/.polaris/hops" | tr '\n' ' '; echo
echo "--- 3. from the primary's cwd: the path, or a leading cd into the worktree, names the card"
hk PreToolUse "$M" Read "\"file_path\":\"$M/.polaris/wt/T-2/kit/x.sh\""
hk PreToolUse "$M" Bash "\"command\":\"cd \\\"$M/.polaris/wt/T-2\\\" && cat kit/y.sh\""
hk PreToolUse "$M" Grep "\"pattern\":\"needle\",\"path\":\"$M/.polaris/wt/T-2/kit\""
show T-2
echo "--- 4. hops --real for one card, an unknown one, a bad name"
real T-1
real T-1 T-9
real '../x'
echo "--- 5. the coordinator's case: one Bash grep and one sed -n are 1 search and 1 opened file"
mkdir -p "$M/.polaris/wt/T-3"
hk PreToolUse "$M/.polaris/wt/T-3" Bash '"command":"grep -rn foo src"'
hk PreToolUse "$M/.polaris/wt/T-3" Bash '"command":"sed -n 1,40p src/a.py"'
real T-3
echo "--- 6. no ID: the last 10 cards by their newest line, then the median"
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  { printf '%d\tRead\tsrc/a%d.py\n' "$((1000 + i))" "$i"
    k=0; while [ "$k" -lt "$i" ]; do printf '%d\tRead\tsrc/b%d.py\n' "$((1000 + i))" "$k"; k=$((k + 1)); done
    printf '%d\tEdit\tsrc/a%d.py\n' "$((1000 + i))" "$i"; } > "$M/.polaris/hops/C-$i.tsv"
done
rm -f "$M/.polaris/hops/T-"*.tsv
real
echo "--- 7. nothing recorded yet"
rm -rf "$M/.polaris/hops"
real
echo "--- 8. from a real git worktree the records are the primary's"
G="$T/g"; git init -q "$G" 2>/dev/null; git -C "$G" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
git -C "$G" worktree add -q "$G/.polaris/wt/T-5" -b feat/T-5 2>/dev/null
mkdir -p "$G/.polaris/hops"; printf '1\tGrep\tx\n1\tRead\tsrc/a.py\n' > "$G/.polaris/hops/T-5.tsv"
( cd "$G/.polaris/wt/T-5" && python "$PY" hops --real T-5 2>&1 | tr -d '\r' )
