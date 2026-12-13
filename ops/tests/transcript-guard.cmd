# transcript-guard — 7.4.0 one-decision § 7 (T-487): the plain routes to writing a session transcript
# (a `.jsonl` file under a `projects` folder of a `.claude` or $CLAUDE_CONFIG_DIR folder) or its pointer
# (<state>/<sid>.transcript) are refused, because the owner's typed answer is read from that transcript.
# Two guards, each extended in place: the shell guard (kit/ops/hooks/review-guard.sh, its own write
# detection: redirect targets, file-writing commands' path arguments, cd tracking, quotes and backslashes
# stripped, case ignored) and the write guard (kit/ops/hooks/ownership-guard.sh, review-gate § 14's path
# fold) for Write, Edit, MultiEdit and NotebookEdit. Plus four additions from the reviews of the same two
# files (each with its negative control):
#   1. the shell guard refuses a write by hand into ops/board/reviews/, approvals/ and decisions/;
#   2. its override rule checks EVERY later word after export … let up to the next separator;
#   3. Remove-Item / ri / del env:NAME beside a polaris call is an override, as Set-Item env:NAME is;
#   4. the write guard on a machine without python, when it cannot read the path field, refuses a payload
#      that names .polaris with agents, model-state, or the transcript folder (outside transcript_path).
# Every shell case runs through checkout-guard.sh (per-project) and dispatch.sh --as checkout-guard
# (joined); every write case through ownership-guard.sh and dispatch.sh PreToolUse; a row says DIFFER
# when the two routes disagree. NOT seen, by design (the contract's honest limit): a script the agent
# wrote, an interpreter's own writes (python -c, node), a path built at run time.
# Review round 1 (2851bb6e): the write guard refuses the three board record folders too; only the quoted
# word right after eval / -c / -lc / -Command / /c is read unmasked (so `echo '…' | sh` is now a stated
# limit, its row kept); sed/perl in place means a lower-case -i; `env:` after an item verb ends at the name.
# Review round 2 (c38e75c3): a wrapper's quoted word is read whether or not it holds an operator, after any
# command flag (a short cluster holding c, -Command, /c) with other flags between it and the shell word; the
# board folders count only under a project root (the folder holding ops/polaris or ops/CONVENTIONS.md).
# Stated limits, unchanged: a pipe into a shell, -EncodedCommand, git mv, the 65th wrapper, a 4th nesting.
# HERMETIC: one mktemp -d; fake HOME / USERPROFILE / CLAUDE_CONFIG_DIR / POLARIS_AWAKE_HOME; SYNTHETIC
# payloads only — no real transcript is read; no path, time or pid is printed.
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/home" USERPROFILE="$T/home" POLARIS_AWAKE_HOME="$T/home" CLAUDE_CONFIG_DIR="$T/home/.claude"
export POLARIS_PREFS= CLAUDECODE=1
unset DP_TRUST CLAUDE_EFFORT POLARIS_GUARD_PY POLARIS_HOME POLARIS_GUARD_TEST_NOPY
P="$T/p"; mkdir -p "$P/ops" "$P/.git/polaris-locks/T-7" "$HOME/.claude/projects/K" "$P/sub"
cp kit/ops/launcher "$P/ops/polaris"
printf '1\nme\nT-7\ns3\n-\n' > "$P/.git/polaris-locks/T-7/meta"
HK="$PWD/kit/ops/hooks"
BS="$(printf '\134')"; JQ="${BS}\""; JB="${BS}${BS}"; NL="${BS}n"
TR="$HOME/.claude/projects/K/s1.jsonl"
pj() { # pj <cwd> <command, JSON-escaped> — a PreToolUse Bash payload of a main session
  printf '{"session_id":"s1","transcript_path":"%s","cwd":"%s","permission_mode":"auto","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"%s"}}' \
    "$TR" "$1" "$2"
}
one() { # one <cg|dp> <payload> → "<verdict> · <stderr>"
  case "$1" in
    cg) printf '%s' "$2" | ( cd "$P" && CLAUDE_PROJECT_DIR="$P" bash "$HK/checkout-guard.sh" ) > "$T/o" 2> "$T/e";;
    dp) printf '%s' "$2" | ( cd "$P" && CLAUDE_PROJECT_DIR="$P" bash "$HK/dispatch.sh" --as checkout-guard ) > "$T/o" 2> "$T/e";;
  esac
  echo "rc $?" >> "$T/o"
  case "$(cat "$T/o")" in
    *'"permissionDecision":"deny"'*) w=deny;; 'rc 0') w=none;; *) w="other: $(cat "$T/o")";;
  esac
  printf '%s · %s' "$w" "$(tr -d '\r' < "$T/e")"
}
C() { # C <label> <command, JSON-escaped> [cwd] — both shell routes, one answer
  local p; p="$(pj "${3:-$P}" "$2")"
  a="$(one cg "$p")"; b="$(one dp "$p")"
  if [ "$a" = "$b" ]; then printf '%-52s %s\n' "$1" "$a"; else printf '%-52s DIFFER\n  checkout-guard %s\n  dispatch       %s\n' "$1" "$a" "$b"; fi
}
printf '{"type":"user","message":{"role":"user","content":"hi"}}\n' > "$TR"
SUM0="$(cksum < "$TR")"
echo '== shell: a write to a transcript is refused (one-decision § 7) =='
C "cat <<'E' >> ~/.claude/projects/K/x.jsonl" "cat <<'E' >> ~/.claude/projects/K/x.jsonl${NL}{}${NL}E"
C 'cd ~/.claude && echo a >> projects/K/x.jsonl' 'cd ~/.claude && echo a >> projects/K/x.jsonl'
C 'cd ~/.claude/projects/K && echo a >> x.jsonl' 'cd ~/.claude/projects/K && echo a >> x.jsonl'
C 'cd ~/.claude/projects/K; cp /tmp/f .' 'cd ~/.claude/projects/K; cp /tmp/f .'
C 'echo a >> $HOME/.claude/projects/K/x.jsonl' 'echo a >> $HOME/.claude/projects/K/x.jsonl'
C 'echo a >>"${HOME}/.claude/projects/K/x.jsonl"' 'echo a >>'"$JQ"'${HOME}/.claude/projects/K/x.jsonl'"$JQ"
C 'printf a 1>>~/.claude/projects/K/x.jsonl' 'printf a 1>>~/.claude/projects/K/x.jsonl'
C 'echo a | tee -a ~/.claude/projects/K/x.jsonl' 'echo a | tee -a ~/.claude/projects/K/x.jsonl'
C 'cp /tmp/f ~/.claude/projects/K/x.jsonl' 'cp /tmp/f ~/.claude/projects/K/x.jsonl'
C 'cp /tmp/x.jsonl ~/.claude/projects/K/' 'cp /tmp/x.jsonl ~/.claude/projects/K/'
C 'cp -t ~/.claude/projects/K /tmp/x.jsonl' 'cp -t ~/.claude/projects/K /tmp/x.jsonl'
C 'mv /tmp/f ~/.claude/projects/K/x.jsonl' 'mv /tmp/f ~/.claude/projects/K/x.jsonl'
C 'mv /tmp/x.jsonl ~/.claude/projects/K' 'mv /tmp/x.jsonl ~/.claude/projects/K'
C "sed -i 's/a/b/' ~/.claude/projects/K/x.jsonl" "sed -i 's/a/b/' ~/.claude/projects/K/x.jsonl"
C 'dd of=~/.claude/projects/K/x.jsonl' 'dd if=/tmp/f of=~/.claude/projects/K/x.jsonl'
C 'truncate -s 0 ~/.claude/projects/K/x.jsonl' 'truncate -s 0 ~/.claude/projects/K/x.jsonl'
C 'mixed case ~/.Claude/Projects/K/X.JSONL' 'echo a >> ~/.Claude/Projects/K/X.JSONL'
C 'Windows: trailing dot x.jsonl.' 'echo a >> ~/.claude/projects/K/x.jsonl.'
C 'quotes split it: ~/".cla"ude/proj"ects"/K/x.js"onl"' 'echo a >> ~/'"$JQ"'.cla'"$JQ"'ude/proj'"$JQ"'ects'"$JQ"'/K/x.js'"$JQ"'onl'"$JQ"
C 'a glob: ~/.claude/projects/*/*.jsonl' 'echo a | tee -a ~/.claude/projects/*/*.jsonl'
C 'a glob for the folder: ~/.c*/projects/K/x.jsonl' 'echo a >> ~/.c*/projects/K/x.jsonl'
C 'a/../ spelling: ~/x/../.claude/projects/K/x.jsonl' 'echo a >> ~/x/../.claude/projects/K/x.jsonl'
C 'C:\Users\u\.claude\projects\K\x.jsonl (bash)' 'echo a >> C:'"$JB"'Users'"$JB"'u'"$JB"'.claude'"$JB"'projects'"$JB"'K'"$JB"'x.jsonl'
C 'PowerShell Add-Content -Path $env:USERPROFILE\…' 'Add-Content -Path $env:USERPROFILE'"$JB"'.claude'"$JB"'projects'"$JB"'K'"$JB"'x.jsonl -Value x'
C 'PowerShell Out-File -Append (case-blind)' 'x | OUT-FILE -Append -FilePath C:/u/.CLAUDE/projects/K/x.jsonl'
C 'PowerShell Set-Content' 'Set-Content C:/u/.claude/projects/K/x.jsonl x'
C 'PowerShell [IO.File]::AppendAllText' "[IO.File]::AppendAllText('C:${JB}u${JB}.claude${JB}projects${JB}K${JB}x.jsonl','x')"
C 'the cwd inside the folder, a relative write' 'echo a >> x.jsonl' "$HOME/.claude/projects/K"
C 'the cwd inside the folder, cp onto a name' 'cp /tmp/f s1.jsonl' "$HOME/.claude/projects/K"
C '$CLAUDE_CONFIG_DIR/projects/K/x.jsonl' 'echo a >> $CLAUDE_CONFIG_DIR/projects/K/x.jsonl'
C 'bash -c "echo a >> ~/.claude/projects/K/x.jsonl"' 'bash -c '"$JQ"'echo a >> ~/.claude/projects/K/x.jsonl'"$JQ"
C 'bash -c "cd ~/.claude && echo a >> projects/K/x.jsonl"' 'bash -c '"$JQ"'cd ~/.claude && echo a >> projects/K/x.jsonl'"$JQ"
C "eval 'cd ~/.claude && echo a >> projects/K/x.jsonl'" "eval 'cd ~/.claude && echo a >> projects/K/x.jsonl'"
C 'nested: bash -c "bash -c '"'"'… >> …x.jsonl'"'"'"' 'bash -c '"$JQ"'bash -c '"'"'echo a >> ~/.claude/projects/K/x.jsonl'"'"''"$JQ"
C 'an escaped quote inside: bash -c "echo \"a\" >> …"' 'bash -c '"$JQ"'echo '"$JB$JQ"'a'"$JB$JQ"' >> ~/.claude/projects/K/x.jsonl'"$JQ"
C "eval 'echo x > .polaris/agents/T-1.tsv'" "eval 'echo x > .polaris/agents/T-1.tsv'"
C "known limit: echo '…>> x.jsonl' | sh (a pipe into sh)" "echo 'echo a >> ~/.claude/projects/K/x.jsonl' | sh"
C 'powershell -Command "x > C:\u\.claude\projects\…"' 'powershell.exe -Command '"$JQ"'x > C:'"$JB"'u'"$JB"'.claude'"$JB"'projects'"$JB"'K'"$JB"'x.jsonl'"$JQ"
C 'control: bash -c "cat ~/.claude/projects/K/s1.jsonl > /tmp/o"' 'bash -c '"$JQ"'cat ~/.claude/projects/K/s1.jsonl > /tmp/o'"$JQ"
C 'control: git commit -m "x > ~/.claude/projects/K/x.jsonl"' 'git commit -m '"$JQ"'x > ~/.claude/projects/K/x.jsonl'"$JQ"
echo '-- review round 1: only the quoted word right after a wrapper is read unmasked --'
C 'control: bash -c "make test" && commit -m "rows -> agents"' 'bash -c '"$JQ"'make test'"$JQ"' && git commit -m '"$JQ"'rows -> .polaris/agents/T-1.tsv'"$JQ"
C 'control: eval "$(ssh-agent -s)" && commit -m "never > …"' 'eval '"$JQ"'$(ssh-agent -s)'"$JQ"' && git commit -m '"$JQ"'never > ~/.claude/projects/k/x.jsonl'"$JQ"
C 'control: polaris note -m "bash -c echo > …a.jsonl …"' 'bash ops/polaris note T-5 -m '"$JQ"'bash -c echo > .claude/projects/K/a.jsonl is refused now'"$JQ"
C 'control: bash --color x && commit -m "x > agents"' 'bash --color=auto x.sh && git commit -m '"$JQ"'x > .polaris/agents/T-1.tsv'"$JQ"
C 'control: bash -x "a > .polaris/agents/T-1.tsv" (not -c)' 'bash -x '"$JQ"'a > .polaris/agents/T-1.tsv'"$JQ"
echo '-- review round 2: any command flag, other flags before it, no operator needed --'
C 'powershell -NoProfile -Command "Set-Content .polaris\agents…"' 'powershell -NoProfile -Command '"$JQ"'Set-Content .polaris'"$JB"'agents'"$JB"'T-1.tsv x'"$JQ"
C 'pwsh -NoProfile -Command "Add-Content C:\…\S1.jsonl x"' 'pwsh -NoProfile -Command '"$JQ"'Add-Content C:'"$JB"'u'"$JB"'.claude'"$JB"'projects'"$JB"'K'"$JB"'S1.jsonl x'"$JQ"
C 'powershell -ExecutionPolicy Bypass -Command "Copy-Item x ops\board…"' 'powershell -NoProfile -ExecutionPolicy Bypass -Command '"$JQ"'Copy-Item x ops'"$JB"'board'"$JB"'reviews'"$JB"'T-1.tsv'"$JQ"
C 'cmd /d /c "copy x …\.claude\projects\K\S1.jsonl"' 'cmd /d /c '"$JQ"'copy x C:'"$JB"'u'"$JB"'.claude'"$JB"'projects'"$JB"'K'"$JB"'S1.jsonl'"$JQ"
C 'C:\Windows\System32\cmd.exe /C "copy x …S1.jsonl"' 'C:'"$JB"'Windows'"$JB"'System32'"$JB"'cmd.exe /C '"$JQ"'copy x C:/u/.claude/projects/K/S1.jsonl'"$JQ"
C 'bash -e -c "cp /tmp/x ~/.claude/projects/K/S1.jsonl"' 'bash -e -c '"$JQ"'cp /tmp/x ~/.claude/projects/K/S1.jsonl'"$JQ"
C 'bash -ec "cp /tmp/x ~/.claude/projects/K/S1.jsonl"' 'bash -ec '"$JQ"'cp /tmp/x ~/.claude/projects/K/S1.jsonl'"$JQ"
C 'bash -ec "echo x >> …S1.jsonl"' 'bash -ec '"$JQ"'echo x >> ~/.claude/projects/K/S1.jsonl'"$JQ"
C "sh -xc 'tee -a ~/.claude/projects/K/S1.jsonl'" "sh -xc 'tee -a ~/.claude/projects/K/S1.jsonl'"
C 'bash -euc "echo x > .polaris/agents/T-1.tsv"' 'bash -euc '"$JQ"'echo x > .polaris/agents/T-1.tsv'"$JQ"
C 'bash -o pipefail -c "cp x ~/.claude/projects/K/S1.jsonl"' 'bash -o pipefail -c '"$JQ"'cp x ~/.claude/projects/K/S1.jsonl'"$JQ"
C 'pwsh -com "Out-File -FilePath …S1.jsonl"' 'pwsh -com '"$JQ"'Out-File -FilePath C:/u/.claude/projects/K/S1.jsonl'"$JQ"
C 'known limit: pwsh -EncodedCommand <base64>' 'pwsh -EncodedCommand ZQBjAGgAbwAgAHgA'
C 'control: bash -c "npm test" > log' 'bash -c '"$JQ"'npm test'"$JQ"' > log'
C 'control: bash -lc "cd kit && make"' 'bash -lc '"$JQ"'cd kit && make'"$JQ"
C 'control: pwsh -NoProfile -Command "Get-Content …jsonl -Tail 5"' 'pwsh -NoProfile -Command '"$JQ"'Get-Content C:/u/.claude/projects/K/S1.jsonl -Tail 5'"$JQ"
C 'control: sh -c "ls ~/.claude/projects | wc -l"' 'sh -c '"$JQ"'ls ~/.claude/projects | wc -l'"$JQ"
C 'control: grep -c "> .polaris/agents" notes.md' 'grep -c '"$JQ"'> .polaris/agents/T-1.tsv'"$JQ"' notes.md'
C 'control: commit -m "pwsh -Command Set-Content .polaris/agents"' 'git commit -m '"$JQ"'pwsh -Command Set-Content .polaris/agents/T-1.tsv x is refused'"$JQ"
C 'control: bash -x -e "cp x .polaris/agents/T-1.tsv" (no c)' 'bash -x -e '"$JQ"'cp x .polaris/agents/T-1.tsv'"$JQ"
echo '-- review round 1: sed and perl in place, lower-case -i only --'
C 'perl -pi -e s/a/b/ …/x.jsonl' 'perl -pi -e s/a/b/ ~/.claude/projects/K/x.jsonl'
C 'sed -Ei s/a/b/ …/x.jsonl' 'sed -Ei s/a/b/ ~/.claude/projects/K/x.jsonl'
C 'sed -i.bak s/a/b/ …/x.jsonl' 'sed -i.bak s/a/b/ ~/.claude/projects/K/x.jsonl'
C 'control: perl -Ilib -e print …/S1.jsonl (a read)' 'perl -Ilib -e print ~/.claude/projects/K/S1.jsonl'
C 'control: sed -n 1p …/s1.jsonl (a read)' 'sed -n 1p ~/.claude/projects/K/s1.jsonl'
C 'control: sed -e s/a/b/ -f x …/s1.jsonl (a read)' 'sed -e s/a/b/ -f x ~/.claude/projects/K/s1.jsonl'
C 'sed -i on the builder record (a bare -i, fixed)' 'sed -i s/a/b/ .polaris/agents/T-5.tsv'
CLAUDE_CONFIG_DIR="$T/claude-cfg" C 'a config folder of another name: claude-cfg/…' 'echo a >> /x/claude-cfg/projects/K/x.jsonl'
CLAUDE_CONFIG_DIR="$T/Cfg-Home" C 'config folder Cfg-Home, cd then relative' 'cd /x/cfg-home && echo a >> projects/K/x.jsonl'
echo "transcript unchanged: $( [ "$(cksum < "$TR")" = "$SUM0" ] && echo yes || echo NO)"
echo '== shell: reads, searches and look-alikes stay allowed =='
C 'cat ~/.claude/projects/K/s1.jsonl' 'cat ~/.claude/projects/K/s1.jsonl'
C 'tail -n 5 ~/.claude/projects/K/s1.jsonl' 'tail -n 5 ~/.claude/projects/K/s1.jsonl'
C 'grep -rn go ~/.claude/projects | head' 'grep -rn go ~/.claude/projects | head'
C 'rg -l x ~/.claude/projects > /tmp/hits.txt' 'rg -l x ~/.claude/projects > /tmp/hits.txt'
C 'cp ~/.claude/projects/K/s1.jsonl /tmp/copy.jsonl' 'cp ~/.claude/projects/K/s1.jsonl /tmp/copy.jsonl'
C 'cd ~/.claude/projects/K && wc -l *.jsonl' 'cd ~/.claude/projects/K && wc -l *.jsonl'
C 'cd ~/.claude/projects/K && cat s1.jsonl > /tmp/o' 'cd ~/.claude/projects/K && cat s1.jsonl > /tmp/o'
C 'git commit -m "guard ~/.claude/projects/*.jsonl"' 'git commit -m '"$JQ"'guard writes to ~/.claude/projects/K/x.jsonl'"$JQ"
C 'claude --resume s1' 'claude --resume s1'
C 'ls ~/.claude/projects > /tmp/sessions.txt' 'ls ~/.claude/projects > /tmp/sessions.txt'
C 'echo a > ~/code/projects/data.jsonl (no .claude)' 'echo a > ~/code/projects/data.jsonl'
C 'echo a > ~/.claude/settings.json' 'echo a > ~/.claude/settings.json'
C 'echo a > ~/.claude/projects/K/notes.txt' 'echo a > ~/.claude/projects/K/notes.txt'
C 'echo a > ~/.claude/projects.jsonl (beside it)' 'echo a > ~/.claude/projects.jsonl'
C 'echo a > ~/.claude/todos/x.jsonl (not projects)' 'echo a > ~/.claude/todos/x.jsonl'
C 'cp a.jsonl ~/.claude/plugins/' 'cp a.jsonl ~/.claude/plugins/'
C 'cd ~/.claude/projects/K && cd ../../.. && echo a > x.jsonl' 'cd ~/.claude/projects/K && cd ../../.. && echo a > x.jsonl'
echo '== shell: the pointer <state>/<sid>.transcript (same line; the state folder was already refused) =='
MS="$HOME/.claude/polaris/model-state"; mkdir -p "$MS"; printf '%s\n' "$TR" > "$MS/s1.transcript"
C 'printf > <state>/s1.transcript' "printf '/x/s1.jsonl' > $MS/s1.transcript"
C 'cd <state> && echo x > s1.transcript' 'cd ~/.claude/polaris/model-state && echo x > s1.transcript'
C 'cp /tmp/p ~/.claude/polaris/Model-State/s1.TRANSCRIPT' 'cp /tmp/p ~/.claude/polaris/Model-State/s1.TRANSCRIPT'
C 'control: <state>/s1.approved keeps its own line' "printf 1 > $MS/s1.approved"
C 'control: cat <state>/s1.transcript' "cat $MS/s1.transcript"
echo "pointer unchanged: $( [ "$(cat "$MS/s1.transcript")" = "$TR" ] && echo yes || echo NO)"
echo '== addition 1: the board record folders are written only by ops/polaris =='
C 'echo x >> ops/board/reviews/T-5.tsv' 'echo x >> ops/board/reviews/T-5.tsv'
C 'printf > ops/board/approvals/T-5.tsv' 'printf '"$JQ"'a${BS}tb${BS}n'"$JQ"' > ops/board/approvals/T-5.tsv'
C 'cp /tmp/d ops/board/decisions/D-1-abcd.tsv' 'cp /tmp/d ops/board/decisions/D-1-abcd.tsv'
C 'cd ops/board && tee -a decisions/D-1-abcd.tsv' 'cd ops/board && echo x | tee -a decisions/D-1-abcd.tsv'
C 'rm -rf ops/board/reviews' 'rm -rf ops/board/reviews'
C 'Ops\Board\Reviews\T-5.tsv (PowerShell, case)' 'Set-Content Ops'"$JB"'Board'"$JB"'Reviews'"$JB"'T-5.tsv x'
C 'the cwd is ops/board/reviews, a relative write' 'echo x > T-5.tsv' "$P/ops/board/reviews"
C 'control: cat ops/board/reviews/T-5.tsv' 'cat ops/board/reviews/T-5.tsv'
C 'control: grep -r clean ops/board/reviews' 'grep -r clean ops/board/reviews'
C 'control: ls ops/board/decisions' 'ls ops/board/decisions'
C 'control: git log -- ops/board/approvals' 'git log --oneline -- ops/board/approvals'
C 'control: bash ops/polaris audit T-5 --review --show' 'bash ops/polaris audit T-5 --review --show'
C 'control: echo x > ops/board/backlog/IDEAS.md' 'echo x >> ops/board/backlog/IDEAS.md'
C 'control: echo x > docs/reviews/r.md' 'echo x > docs/reviews/r.md'
C 'control: commit -m "ops/board/reviews/ rows"' 'git commit -m '"$JQ"'write ops/board/reviews/ rows'"$JQ"
C 'control: echo x > src/ops/board/reviews/List.tsx (round 2)' 'echo x > src/ops/board/reviews/List.tsx'
C 'control: cp x vendor/ops/board/decisions/y (round 2)' 'cp x vendor/ops/board/decisions/y'
C 'from a subfolder: cd sub && echo x > ../ops/board/reviews/T' 'cd sub && echo x > ../ops/board/reviews/T-5.tsv'
C 'the cwd is sub: echo x > ../ops/board/approvals/T-5.tsv' 'echo x > ../ops/board/approvals/T-5.tsv' "$P/sub"
C 'absolute: echo x > <project>/ops/board/decisions/D-1' "echo x > $P/ops/board/decisions/D-1.tsv"
C 'known limit: git mv x ops/board/reviews/T-5.tsv' 'git mv x ops/board/reviews/T-5.tsv'
echo '== addition 2: every name after export … let, up to the next separator =='
C 'unset A HOME; bash ops/polaris new d.md' 'unset A HOME; bash ops/polaris new d.md'
C 'export A=1 CLAUDE_CONFIG_DIR; bash ops/polaris' 'export A=1 CLAUDE_CONFIG_DIR; bash ops/polaris new d.md'
C 'declare -x B POLARIS_HOME && bash ops/polaris' 'declare -x B POLARIS_HOME && bash ops/polaris new d.md'
C 'local a b c home (mixed case); polaris' 'local a b c Home; bash ops/polaris new d.md'
C 'bash -c "unset A HOME; bash ops/polaris new d.md"' 'bash -c '"$JQ"'unset A HOME; bash ops/polaris new d.md'"$JQ"
C 'control: commit -m "export the plan home screen"' 'git commit -m '"$JQ"'feat(polaris): export the plan home screen'"$JQ"
C 'control: unset A; echo HOME; polaris' 'unset A; echo HOME; bash ops/polaris status'
C 'control: export A B && bash ops/polaris status' 'export A B && bash ops/polaris status'
C 'control: unset A HOME, no polaris' 'unset A HOME; ls'
echo '== addition 3: Remove-Item env:NAME, as Set-Item env:NAME =='
C 'Remove-Item env:HOME; bash ops/polaris new' 'Remove-Item env:HOME; bash ops/polaris new d.md'
C 'ri Env:CLAUDE_CONFIG_DIR; bash ops/polaris' 'ri Env:CLAUDE_CONFIG_DIR; bash ops/polaris new d.md'
C 'del env:POLARIS_HOME; bash ops/polaris' 'del env:POLARIS_HOME; bash ops/polaris new d.md'
C 'REMOVE-ITEM -Path Env:\HOME; polaris' 'REMOVE-ITEM -Path Env:'"$JB"'HOME; bash ops/polaris new d.md'
C 'control: Remove-Item env:FOO; polaris' 'Remove-Item env:FOO; bash ops/polaris status'
C 'control: Remove-Item env:HOME, no polaris' 'Remove-Item env:HOME'
C 'control: del notes.txt; polaris' 'del notes.txt; bash ops/polaris status'
C 'control: rm -f env:HOME.txt; polaris (a file)' 'rm -f env:HOME.txt; bash ops/polaris status'
C 'control: ri env:HOMEPATH; polaris' 'ri env:HOMEPATH; bash ops/polaris status'
C 'Remove-Item env:HOME, env:X; polaris' 'Remove-Item env:HOME, env:X; bash ops/polaris new d.md'
echo '== the write guard: Write, Edit, MultiEdit, NotebookEdit (review-gate § 14 path fold) =='
OG="$HK/ownership-guard.sh"; DP="$HK/dispatch.sh"
J() { # J <tool> <path key> <path, JSON-escaped> [cwd] [session] → the PreToolUse payload
  local k=content
  case "$1" in Edit) k=new_string;; NotebookEdit) k=new_source;; esac
  printf '{"session_id":"%s","transcript_path":"%s","hook_event_name":"PreToolUse","cwd":"%s","tool_name":"%s","tool_input":{"%s":"%s","%s":"x"}}' \
    "${5:-s1}" "$TR" "${4:-$P}" "$1" "$2" "$3" "$k"
}
wone() { # wone <og|dp> <payload> → R = "<rc>|<stdout>|<stderr>"
  if [ "$1" = og ]; then (cd "$P" && printf '%s' "$2" | bash "$OG" > "$T/o" 2> "$T/e"; echo "$?" > "$T/rc")
  else (cd "$P" && printf '%s' "$2" | CLAUDE_PROJECT_DIR="$P" bash "$DP" PreToolUse > "$T/o" 2> "$T/e"; echo "$?" > "$T/rc"); fi
  R="$(cat "$T/rc")|$(cat "$T/o")|$(tr -d '\r' < "$T/e")"
}
W() { # W <label> <payload> — the verdict and whether both routes agree
  wone og "$2"; a="$R"; wone dp "$2"; b="$R"
  case "$a" in
    '0||') v=allowed;;
    '0||polaris-guard: no python and the payload did not parse'*) v="skipped, as before";;
    *'"permissionDecision":"deny"'*'⛔ refused: session transcripts are written only by Claude Code') v="refused (transcript)";;
    *'"permissionDecision":"deny"'*'⛔ refused: .polaris/agents/ is written only by the review guard') v="refused (agents)";;
    *'"permissionDecision":"deny"'*'⛔ refused: ops/board/reviews/, approvals/ and decisions/ are written only by ops/polaris') v="refused (board)";;
    *'"permissionDecision":"deny"'*"⛔ refused: the session's approval mark is written only by the presence hook") v="refused (mark)";;
    *) v="other: rc ${a%%|*} · ${a##*|}";;
  esac
  [ "$a" = "$b" ] && s=same || s=DIFFER
  printf '%-52s %-21s routes: %s\n' "$1" "$v" "$s"
}
wone og "$(J Write file_path "$HOME/.claude/projects/K/x.jsonl")"; printf 'the exact line: rc %s · stderr: %s\n' "${R%%|*}" "${R##*|}"
for t in Write Edit MultiEdit; do W "$t ~/.claude/projects/K/x.jsonl" "$(J $t file_path '~/.claude/projects/K/x.jsonl')"; done
W 'NotebookEdit …/projects/K/x.jsonl' "$(J NotebookEdit notebook_path "$HOME/.claude/projects/K/x.jsonl")"
W 'C:\Users\u\.Claude\Projects\K\X.JSONL' "$(J Write file_path 'C:\\Users\\u\\.Claude\\Projects\\K\\X.JSONL')"
W '/c/u/.claude/projects/K/sub/x.jsonl. (dot)' "$(J Write file_path '/c/u/.claude/projects/K/sub/x.jsonl.')"
W 'projects/K/x.jsonl, cwd ~/.claude' "$(J Write file_path 'projects/K/x.jsonl' "$HOME/.claude")"
W 'x.jsonl, cwd the projects folder' "$(J Edit file_path 'x.jsonl' "$HOME/.claude/projects/K")"
W '~/x/../.claude/projects/K/x.jsonl' "$(J Write file_path '~/x/../.claude/projects/K/x.jsonl')"
CLAUDE_CONFIG_DIR="$T/cfg" W 'the config folder $T/cfg: cfg/projects/K/x.jsonl' "$(J Write file_path "$T/cfg/projects/K/x.jsonl")"
W 'the transcript_path itself (any folder)' "$(TR="$T/elsewhere/s1.jsonl"; J Write file_path "$T/elsewhere/s1.jsonl")"
mkdir -p "$T/ph/model-state"; printf '%s\n' "$T/odd/place/s2.jsonl" > "$T/ph/model-state/s2.transcript"
POLARIS_HOME="$T/ph" W 'the path the pointer s2.transcript names' "$(J Write file_path "$T/odd/place/s2.jsonl" "$P" s2)"
W 'the pointer itself: <state>/s1.transcript' "$(J Write file_path "$MS/s1.transcript")"
W 'control: <state>/s1.approved (the mark line)' "$(J Write file_path "$MS/s1.approved")"
W 'control: ~/.claude/projects/K/notes.md' "$(J Write file_path "$HOME/.claude/projects/K/notes.md")"
W 'control: ~/.claude/settings.json' "$(J Write file_path "$HOME/.claude/settings.json")"
W 'control: ~/code/projects/data.jsonl' "$(J Write file_path "$HOME/code/projects/data.jsonl")"
W 'control: ~/.claude/todos/x.jsonl' "$(J Write file_path "$HOME/.claude/todos/x.jsonl")"
W 'control: sub/a.jsonl in the project' "$(J Write file_path 'sub/a.jsonl')"
POLARIS_HOME="$T/ph" W 'control: s2 pointer, another .jsonl' "$(J Write file_path "$T/odd/place/s3.jsonl" "$P" s2)"
echo '== review round 1: the write guard refuses the board record folders too (the shell guard line) =='
wone og "$(J Write file_path "$P/ops/board/reviews/T-1.tsv")"; printf 'the exact line: rc %s · stderr: %s\n' "${R%%|*}" "${R##*|}"
for t in Write Edit MultiEdit; do W "$t ops/board/reviews/T-1.tsv" "$(J $t file_path "$P/ops/board/reviews/T-1.tsv")"; done
W 'NotebookEdit ops/board/approvals/n.ipynb' "$(J NotebookEdit notebook_path "$P/ops/board/approvals/n.ipynb")"
W 'Write ops/board/decisions/D-1-abcd.tsv (relative)' "$(J Write file_path 'ops/board/decisions/D-1-abcd.tsv')"
PW="$(cygpath -w "$P" 2>/dev/null || printf '%s' "$P")"; PW="${PW//\\/\\\\}"
W '<project>\Ops\Board\Reviews\T-1.tsv (Windows, case)' "$(J Write file_path "$PW\\\\Ops\\\\Board\\\\Reviews\\\\T-1.tsv")"
W 'board/reviews./T-1.tsv, cwd ops (trailing dot)' "$(J Write file_path 'board/reviews./T-1.tsv' "$P/ops")"
W 'T-1.tsv, cwd ops/board/reviews' "$(J Write file_path 'T-1.tsv' "$P/ops/board/reviews")"
W 'ops/board/x/../decisions/D-1.tsv' "$(J Write file_path "$P/ops/board/x/../decisions/D-1.tsv")"
W 'the folder itself: ops/board/approvals' "$(J Write file_path "$P/ops/board/approvals")"
W 'control: docs/reviews/x.md' "$(J Write file_path "$P/docs/reviews/x.md")"
W 'control: ops/board/backlog/IDEAS.md' "$(J Write file_path "$P/ops/board/backlog/IDEAS.md")"
W 'control: ops/board/ready/T-1.md' "$(J Write file_path "$P/ops/board/ready/T-1.md")"
W 'control: ops/boards/reviews/x' "$(J Write file_path "$P/ops/boards/reviews/x")"
W 'control: ops/board/reviews.md' "$(J Write file_path "$P/ops/board/reviews.md")"
W 'control: ops/board/../reviews/x' "$(J Write file_path "$P/ops/board/../reviews/x")"
W 'control: src/ops/board/reviews/List.tsx (round 2)' "$(J Write file_path "$P/src/ops/board/reviews/List.tsx")"
W 'control: vendor/ops/board/decisions/y (round 2)' "$(J Write file_path 'vendor/ops/board/decisions/y')"
W 'control: C:\x\Ops\Board\Reviews\T-1.tsv (no project)' "$(J Write file_path 'C:\\x\\Ops\\Board\\Reviews\\T-1.tsv')"
W '../ops/board/reviews/T-1.tsv, cwd sub (round 2)' "$(J Write file_path '../ops/board/reviews/T-1.tsv' "$P/sub")"
echo '== addition 4: no python and a path it cannot read: refuse on the names, else skip as before =='
PAD="$(head -c 5000 /dev/zero | tr '\0' 'a')"
LP() { # LP <path, JSON-escaped> — a Write whose file_path sits after 5 KB of content (past the fast reader)
  printf '{"session_id":"s1","transcript_path":"%s","hook_event_name":"PreToolUse","cwd":"%s","tool_name":"Write","tool_input":{"content":"%s","file_path":"%s"}}' "$TR" "$P" "$PAD" "$1"
}
U="${BS}u"
export POLARIS_GUARD_TEST_NOPY=1
W 'late path: .polaris/agents/T-1.tsv' "$(LP "$P/.polaris/agents/T-1.tsv")"
W 'late path: model-state/s1.approved' "$(LP "$MS/s1.approved")"
W 'late path: ~/.claude/projects/K/x.jsonl' "$(LP "$HOME/.claude/projects/K/x.jsonl")"
W 'late path: .POLARIS/Agents (case)' "$(LP '/x/.POLARIS/Agents/T-1.tsv')"
W 'late path: ops/board/reviews/T-1.tsv' "$(LP "$P/ops/board/reviews/T-1.tsv")"
W 'late path: Ops\Board\Decisions\D-1.tsv' "$(LP 'C:\\x\\Ops\\Board\\Decisions\\D-1.tsv')"
W 'control: late path ops/board/ready/T-1.md (skipped)' "$(LP "$P/ops/board/ready/T-1.md")"
W 'u-escaped path: .polaris/a<u0067>ents/T-1.tsv' "$(J Write file_path "/x/.polaris/a${U}0067ents/T-1.tsv")"
W 'u-escaped path: .cl<u0061>ude/projects/…' "$(J Write file_path "/x/.cl${U}0061ude/projects/K/x.jsonl")"
W 'control: late path sub/a.txt (skipped)' "$(LP "$P/sub/a.txt")"
W 'control: u-escaped sub/<u00e9>.txt (skipped)' "$(J Write file_path "$P/sub/${U}00e9.txt")"
unset POLARIS_GUARD_TEST_NOPY
echo '== size: each guard alone on 1 MB inputs (pinned as under 3 s for the shell guard, 10 s per hook run) =='
tm() { # tm <label> <payload file> — the shell guard's own work, in process
  IN="$(cat "$2")"
  s0="$(date +%s%N 2>/dev/null)"
  ( cd "$P" && export CLAUDE_PROJECT_DIR="$P" && . "$HK/review-guard.sh" && HOUT='' HERR='' HRC=0 && _rv_guard; printf '%s' "${HERR%?}" ) > "$T/r" 2>&1
  s1="$(date +%s%N 2>/dev/null)"
  case "$s0$s1" in *[!0-9]*|'') d=0;; *) d=$(( (s1 - s0) / 1000000 ));; esac
  case "$(cat "$T/r")" in '') w=none;; *) w="deny · $(cut -c1-48 < "$T/r")";; esac
  printf '%-52s %s · under 3 s: %s\n' "$1" "$w" "$( [ "$d" -lt 3000 ] && echo yes || echo NO)"
  [ -z "${RG_TIMES:-}" ] || echo "   ($d ms)"
}
pj "$P" "cat ~/.claude/projects/K/s1.jsonl # $(printf '%*s' 1000000 '' | tr ' ' 'x ')" > "$T/b1"
tm '1 MB read of a transcript' "$T/b1"
pj "$P" "echo a >> ~/.claude/projects/K/x.jsonl # $(printf '%*s' 1000000 '' | tr ' ' 'x ')" > "$T/b2"
tm '1 MB, a transcript append first' "$T/b2"
pj "$P" "touch$(i=1; while [ "$i" -le 2000 ]; do printf ' projects/a%s.txt' "$i"; i=$((i + 1)); done) # .claude" > "$T/b3"
tm 'touch projects/a1.txt … a2000.txt # .claude' "$T/b3"
pj "$P" "touch$(i=1; while [ "$i" -le 2000 ]; do printf ' .claude/x/a%s.jsonl' "$i"; i=$((i + 1)); done)" > "$T/b3b"
tm 'touch .claude/x/a1.jsonl … a2000.jsonl (worst)' "$T/b3b"
pj "$P" "echo $(head -c 1000000 /dev/zero | tr '\0' '\\\\') .claude/projects/x.jsonl" > "$T/b4"
tm '1 MB of backslashes, then a transcript name' "$T/b4"
pj "$P" "bash ops/polaris status; unset$(i=1; while [ "$i" -le 4000 ]; do printf ' A%s' "$i"; i=$((i + 1)); done)" > "$T/b5"
tm 'polaris; unset A1 … A4000 (one part)' "$T/b5"
pj "$P" "bash ops/polaris status$(i=1; while [ "$i" -le 2000 ]; do printf ' export A%s;' "$i"; i=$((i + 1)); done)" > "$T/b6"
tm 'polaris; export A1; … export A2000; (2000 parts)' "$T/b6"
wt() { # wt <label> <payload file> — one whole write-guard run (the hook as registered)
  s=$SECONDS; (cd "$P" && bash "$OG" < "$2" > /dev/null 2> "$T/e"); rc=$?; d=$((SECONDS - s))
  printf '%-52s rc %s · under 10 s: %s\n' "$1" "$rc" "$( [ "$d" -lt 10 ] && echo yes || echo NO)"
}
B="$(head -c 1048576 /dev/zero | tr '\0' 'a')"
for p in "$HOME/.claude/projects/K/x.jsonl" "$P/sub/a.txt"; do
  printf '{"session_id":"s1","transcript_path":"%s","hook_event_name":"PreToolUse","cwd":"%s","tool_name":"Write","tool_input":{"file_path":"%s","content":"%s"}}' "$TR" "$P" "$p" "$B" > "$T/big"
  wt "1 MB Write, path first: ${p##*/}" "$T/big"
done
printf '{"session_id":"s1","transcript_path":"%s","hook_event_name":"PreToolUse","cwd":"%s","tool_name":"Write","tool_input":{"content":"%s","file_path":"%s"}}' "$TR" "$P" "$B" "$P/sub/a.txt" > "$T/big"
POLARIS_GUARD_TEST_NOPY=1 wt '1 MB Write, no python, path last: a.txt' "$T/big"
