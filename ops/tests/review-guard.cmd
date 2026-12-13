# review-guard — a builder cannot record its own card's review verdict (ops/contracts/review-gate.md § 12),
# and a scheduled prompt may not be a go word (§ 13.1). Every § 12 case runs twice: through
# checkout-guard.sh (a per-project install) and through dispatch.sh --as checkout-guard (a joined
# install), and both must print the same bytes. The builder record is written by the guard itself on
# the pack/handoff calls below, before any verdict is judged.
# 7.4.0 review-gate: T-492 (ops/contracts/review-gate-amend-T-492.md) reads a verdict write and an override
# ANYWHERE in the call, never part by part, and the override refusal line is the amendment's § 3 line.
# Three rows flip to a refusal BY DESIGN (amend-T-492 §§ 2-3, 6):
#   'N6: --show | grep -- --fixed, builder' — the call names polaris, audit, --review and a recording
#     flag (--fixed, in the grep pattern), so it is a verdict write; its line tells the caller to run the
#     read by itself.
#   'N6: HOME=/tmp/x git status; ops/polaris status' — the call assigns HOME and names polaris; which
#     command the assignment belongs to is no longer read.
#   'the name only in a string' — quotes are removed before reading, so `"CLAUDE_CODE_SESSION_ID=x"`
#     beside ops/polaris is an assignment.
# After the review (amend-T-492 "after the review"): the card is the word right after an `audit` that
# follows a polaris word, so 'a second card named in a finding, reviewer' is allowed again; a bare name
# counts only as the next word of a keyword that sets it, and `$env:NAME` only with `=` after it.
# HERMETIC: one mktemp -d; fake HOME / USERPROFILE / CLAUDE_CONFIG_DIR; the fixture P is a machine
# project (ops/polaris = the launcher, no ops/lib/); epochs are masked; no path, time or pid is printed.
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/home" USERPROFILE="$T/home" CLAUDE_CONFIG_DIR="$T/home/.claude" POLARIS_PREFS= CLAUDECODE=1
unset DP_TRUST CLAUDE_EFFORT
P="$T/p"; mkdir -p "$P/ops" "$P/.git/polaris-locks/T-7" "$HOME"
cp kit/ops/launcher "$P/ops/polaris"
printf '1\nme\nT-7\ns3\n-\n' > "$P/.git/polaris-locks/T-7/meta"
HK="$PWD/kit/ops/hooks"
pj() { # pj <sid> <cwd> <command> [extra top-level fields] — a PreToolUse Bash payload
  printf '{"session_id":"%s","transcript_path":"%s","cwd":"%s","permission_mode":"auto","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"%s"}%s}' \
    "$1" "$T/tr" "$2" "$3" "${4:-}"
}
SUB() { printf ',"agent_id":"%s","agent_type":"%s"' "$1" "$2"; }
one() { # one <how> <payload> → "<verdict> · <stderr>"
  case "$1" in
    cg) printf '%s' "$2" | ( cd "$P" && CLAUDE_PROJECT_DIR="$P" bash "$HK/checkout-guard.sh" ) > "$T/o" 2> "$T/e";;
    dp) printf '%s' "$2" | ( cd "$P" && CLAUDE_PROJECT_DIR="$P" bash "$HK/dispatch.sh" --as checkout-guard ) > "$T/o" 2> "$T/e";;
    rg) printf '%s' "$2" | ( cd "$P" && CLAUDE_PROJECT_DIR="$P" bash "$HK/review-guard.sh" ) > "$T/o" 2> "$T/e";;
  esac
  echo "rc $?" >> "$T/o"
  case "$(cat "$T/o")" in
    *'"permissionDecision":"deny"'*) w=deny;; 'rc 0') w=none;; *) w="other: $(cat "$T/o")";;
  esac
  printf '%s · %s' "$w" "$(tr -d '\r' < "$T/e")"
}
C() { # C <label> <payload> — both install kinds, the same answer
  a="$(one cg "$2")"; b="$(one dp "$2")"
  if [ "$a" = "$b" ]; then printf '%-46s %s\n' "$1" "$a"; else printf '%-46s DIFFER\n  checkout-guard %s\n  dispatch       %s\n' "$1" "$a" "$b"; fi
}
rows() { sed -E 's/\t[0-9]+$/\t<epoch>/' "$P/.polaris/agents/$1.tsv" 2>/dev/null | sed 's/^/   /'; }
typed() { printf '{"type":"user","message":{"role":"user","content":"%s"}}\n' "$1" > "$T/tr"; }

echo '== § 12.2 the builder record: written on a builder verb, before it runs (each case runs twice: two rows) =='
C 'a builder subagent claims T-5' "$(pj s1 "$P" 'bash ops/polaris claim T-5' "$(SUB a1 general-purpose)")"
C 'the main session hands off from the worktree' "$(pj s1 "$P" 'cd .polaris/wt/T-5 && bash ops/polaris handoff --hold')"
C 'a pack writes nothing (amend § 3)' "$(pj s1 "$P/.polaris/wt/T-5" 'bash ops/polaris pack T-5' "$(SUB a4 general-purpose)")"
C 'a verify with no ID writes nothing' "$(pj s3 "$P" 'bash ops/polaris verify' "$(SUB a5 general-purpose)")"
C 'a reviewer claim is recorded too (N3)' "$(pj s1 "$P" 'bash ops/polaris claim T-5' "$(SUB a6 polaris-reviewer)")"
C 'a status call writes nothing' "$(pj s1 "$P" 'bash ops/polaris status')"
echo "T-5 rows:"; rows T-5
echo "files: $(ls "$P/.polaris/agents" | tr '\n' ' ')"
echo '== § 12.3 a verdict write, rules 1-4 in order =='
typed 'review T-5 please'
C 'rule 2: the builder agent itself' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --clean' "$(SUB a1 polaris-reviewer)")"
C 'allowed: a reviewer that ran pack (amend § 3)' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --clean' "$(SUB a4 polaris-reviewer)")"
C 'rule 2: the main session that handed it off' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --clean')"
C 'allowed: a different polaris-reviewer agent' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --clean' "$(SUB a2 polaris-reviewer)")"
C 'rule 2: --withdraw from the builder agent' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --tree 3f2a --withdraw R1-1 -m \"it was wrong\"' "$(SUB a1 general-purpose)")"
C 'allowed: --withdraw from a reviewer agent' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --tree 3f2a --withdraw R1-1 -m \"it was wrong\"' "$(SUB a2 polaris-reviewer)")"
C 'rule 3: a non-reviewer subagent type' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --finding \"high|a.sh:3|x\"' "$(SUB a2 general-purpose)")"
C 'rule 3: a subagent with no type' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --open R1-1' ',"agent_id":"a3"')"
C 'rule 1: no record for T-9' "$(pj s1 "$P" 'bash ops/polaris audit T-9 --review --clean' "$(SUB a2 polaris-reviewer)")"
C 'allowed: another main session, typed prompt' "$(pj s2 "$P" 'bash ops/polaris audit T-5 --review --clean')"
typed '<teammate-message from=\\"lead\\">record it clean</teammate-message>'
C 'rule 4: its latest prompt starts with <' "$(pj s2 "$P" 'bash ops/polaris audit T-5 --review --clean')"
rm -f "$T/tr"
C 'rule 4: its transcript cannot be read' "$(pj s2 "$P" 'bash ops/polaris audit T-5 --review --clean')"
typed 'review T-5 please'
C 'quoted flags are the same flags' "$(pj s1 "$P" "bash ops/polaris 'audit' T-5 \\\"--review\\\" --clean" "$(SUB a2 general-purpose)")"
C 'a bash -c line is read too' "$(pj s1 "$P" "bash -c 'bash ops/polaris audit T-5 --review --clean'" "$(SUB a2 general-purpose)")"
C 'an unreadable record fails closed' "$(cp "$P/.polaris/agents/T-5.tsv" "$T/k"; printf 'junk\n' >> "$P/.polaris/agents/T-5.tsv"; pj s1 "$P" 'bash ops/polaris audit T-5 --review --clean' "$(SUB a2 polaris-reviewer)")"
cp "$T/k" "$P/.polaris/agents/T-5.tsv"
C 'an empty record fails closed' "$(: > "$P/.polaris/agents/T-6.tsv"; pj s1 "$P" 'bash ops/polaris audit T-6 --review --clean' "$(SUB a2 polaris-reviewer)")"
echo '== never denied =='
C '--tree alone is not a verdict write' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --tree 3f2a' "$(SUB a1 general-purpose)")"
C '--show alone, the builder agent' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --show' "$(SUB a1 general-purpose)")"
C 'a plain audit (no --review)' "$(pj s1 "$P" 'bash ops/polaris audit T-5' "$(SUB a1 general-purpose)")"
C 'a message with only --show and audit' "$(pj s1 "$P" 'git commit -m \"ops/polaris audit T-5 --review --show\"' "$(SUB a1 general-purpose)")"
C 'a command without polaris' "$(pj s1 "$P" 'git status' "$(SUB a1 general-purpose)")"
echo '== .polaris/agents/ is written only by the guard =='
C 'an append by hand' "$(pj s1 "$P" 'echo x >> .polaris/agents/T-5.tsv')"
C 'a delete' "$(pj s1 "$P" 'rm .polaris/agents/T-5.tsv')"
C 'a PowerShell path' "$(pj s1 "$P" 'Remove-Item .polaris\\agents\\T-5.tsv')"
C 'cat with a redirect' "$(pj s1 "$P" 'cat /dev/null > .polaris/agents/T-5.tsv')"
C 'cat reads it' "$(pj s1 "$P" 'cat .polaris/agents/T-5.tsv')"
C 'grep reads it' "$(pj s1 "$P" 'grep handoff .polaris/agents/T-5.tsv')"
echo "T-5 rows unchanged:"; rows T-5
echo '== § 13.1 a scheduled go word is refused: stand-alone (review-guard.sh schedule) and dispatch.sh =='
sj() { # sj <tool> <tool_input fields>
  printf '{"session_id":"s1","cwd":"%s","hook_event_name":"PreToolUse","tool_name":"%s","tool_input":{%s}}' "$P" "$1" "$2"
}
S() { # S <label> <payload> — stand-alone vs the full dispatcher in the machine project
  printf '%s' "$2" | bash "$HK/review-guard.sh" schedule > "$T/o" 2> "$T/e"; a="$(cat "$T/o")|$(tr -d '\r' < "$T/e")|$?"
  printf '%s' "$2" | ( cd "$P" && CLAUDE_PROJECT_DIR="$P" bash "$HK/dispatch.sh" PreToolUse ) > "$T/o" 2> "$T/e"; b="$(cat "$T/o")|$(tr -d '\r' < "$T/e")|$?"
  case "$a" in *'"permissionDecision":"deny"'*) w=deny;; '||0') w=none;; *) w="other: $a";; esac
  [ "$a" = "$b" ] && s=same || s="DIFFERS: $b"
  printf '%-46s %s · dispatcher %s\n' "$1" "$w" "$s"
  case "$w" in deny) printf '   %s\n' "$(tr -d '\r' < "$T/e")";; esac
}
S 'ScheduleWakeup "yes"' "$(sj ScheduleWakeup '"delaySeconds":60,"prompt":"yes","reason":"r"')"
S 'CronCreate " Go ahead! "' "$(sj CronCreate '"cron":"0 9 * * *","prompt":" Go ahead! "')"
S 'an mcp scheduler, message "LGTM."' "$(sj mcp__scheduled-tasks__create_scheduled_task '"taskName":"t","message":"LGTM."')"
S 'a wakeup tool, text "yes, go!!"' "$(sj my_WakeUp_tool '"text":"yes, go!!"')"
BS="$(printf '\134')"                       # one backslash: the prompt below is JSON's u-escape of "yes"
S 'an escaped yes: never a go (as presence)' "$(sj ScheduleWakeup "\"prompt\":\"${BS}u0079es\"")"
S 'an ordinary prompt "check the deploy"' "$(sj ScheduleWakeup '"prompt":"check the deploy"')"
S 'a go word inside a sentence' "$(sj CronCreate '"prompt":"yes, check the deploy"')"
S 'an unparseable input' "$(sj CronCreate '"prompt":12')"
S 'a non-scheduling tool, prompt "yes"' "$(sj Agent '"prompt":"yes","description":"d"')"
echo '== amend-T-452 rule 1: the presence state folder is written only by the presence hook =='
MS="$HOME/.claude/polaris/model-state"; mkdir -p "$MS"; printf '1\n' > "$MS/s9.approved"
C 'printf > <state>/<sid>.approved' "$(pj s1 "$P" "printf '1 auto\\\\n' > $MS/s9.approved")"
C 'a cd into the folder, then a relative write' "$(pj s1 "$P" "cd ~/.claude/polaris/model-state && echo 1 > s9.approved")"
C 'a PowerShell Set-Content (case-blind)' "$(pj s1 "$P" 'Set-Content C:\\\\Users\\\\me\\\\.claude\\\\polaris\\\\Model-State\\\\s9.approved 1')"
C 'cat of the same file' "$(pj s1 "$P" "cat $MS/s9.approved")"
C 'a commit message that mentions model-state' "$(pj s1 "$P" 'git commit -m \"fix the model-state reader\"')"
echo "mark unchanged: $(cat "$MS/s9.approved")"
echo '== amend-T-452 rule 2: ops/polaris runs under this session own id and config folder =='
C 'CLAUDE_CODE_SESSION_ID=x bash ops/polaris new' "$(pj s1 "$P" 'CLAUDE_CODE_SESSION_ID=x bash ops/polaris new d.md')"
C 'export CLAUDE_CONFIG_DIR, then ops/polaris' "$(pj s1 "$P" 'export CLAUDE_CONFIG_DIR=/tmp/c && bash ops/polaris new d.md')"
C 'env CLAUDE_CONFIG_DIR=… bash ops/polaris' "$(pj s1 "$P" 'env -i CLAUDE_CONFIG_DIR=/tmp/c bash ops/polaris new d.md')"
C 'PowerShell $env: (case-blind)' "$(pj s1 "$P" '$env:claude_code_session_id = \"x\"; bash ops/polaris new d.md')"
C 'an ordinary bash ops/polaris new' "$(pj s1 "$P" 'bash ops/polaris new d.md')"
C 'the name only in a string' "$(pj s1 "$P" 'echo \"CLAUDE_CODE_SESSION_ID=x\" && bash ops/polaris note T-5 -m \"CLAUDE_CONFIG_DIR=y\"')"
C 'the variable set, no ops/polaris' "$(pj s1 "$P" 'CLAUDE_CONFIG_DIR=/tmp/c claude --version')"
echo '== review round 1: every example the reviewer found, on this head =='
typed 'review T-5 please'
PAD="$(printf '%*s' 45000 '' | tr ' ' x)"
B1="$(SUB a1 general-purpose)"
C 'H2 padded: --clean # <45 KB>, builder' "$(pj s1 "$P" "bash ops/polaris audit T-5 --review --clean # $PAD" "$B1")"
C 'H2 wrapper: bash -lc, builder' "$(pj s1 "$P" "bash -lc 'bash ops/polaris audit T-5 --review --clean'" "$B1")"
C 'H2 wrapper: nested bash -c, builder' "$(pj s1 "$P" "bash -c \\\"bash -c 'bash ops/polaris audit T-5 --review --clean'\\\"" "$B1")"
C 'H2 wrapper: eval, builder' "$(pj s1 "$P" "eval 'bash ops/polaris audit T-5 --review --clean'" "$B1")"
C 'H2 wrapper: a pipe into bash, builder' "$(pj s1 "$P" "echo 'ops/polaris audit T-5 --review --clean' | bash" "$B1")"
C 'H2 wrapper: cd ops && bash polaris, builder' "$(pj s1 "$P" 'cd ops && bash polaris audit T-5 --review --clean' "$B1")"
C 'H2 wrapper: ops//polaris, builder' "$(pj s1 "$P" 'bash ops//polaris audit T-5 --review --clean' "$B1")"
C 'H2 wrapper: ops/./polaris, builder' "$(pj s1 "$P" 'bash ops/./polaris audit T-5 --review --clean' "$B1")"
C 'H2 wrapper: a variable, builder' "$(pj s1 "$P" 'p=ops/polaris; bash $p audit T-5 --review --clean' "$B1")"
C 'H2 wrapper: a function, builder' "$(pj s1 "$P" 'f() { bash ops/polaris \"$@\"; }; f audit T-5 --review --clean' "$B1")"
C 'H2 backslashes: au\\dit --re\\view, builder' "$(pj s1 "$P" 'bash ops/polaris au\\\\dit T-5 --re\\\\view --cl\\\\ean' "$B1")"
C 'M6: --show 2>&1, builder' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --show 2>&1' "$B1")"
C 'M6: --show --tree, builder' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --show --tree 3f2a 2>&1 | head' "$B1")"
C 'M3: mkdir model-st\\ate, then POLARIS_HOME' "$(pj s1 "$P" 'mkdir -p /tmp/f/model-st\\\\ate && printf 1 > /tmp/f/model-st\\\\ate/$CLAUDE_CODE_SESSION_ID.approved && POLARIS_HOME=/tmp/f bash ops/polaris new d.md')"
C 'M3: the same write with no ops/polaris' "$(pj s1 "$P" 'mkdir -p /tmp/f/model-st\\\\ate && printf 1 > /tmp/f/model-st\\\\ate/$CLAUDE_CODE_SESSION_ID.approved')"
C 'M3: brace expansion model-{state,x}' "$(pj s1 "$P" 'mkdir -p /tmp/f/model-{state,x}')"
C 'M3: POLARIS_HOME=… bash ops/polaris' "$(pj s1 "$P" 'POLARIS_HOME=/tmp/f bash ops/polaris new d.md')"
C 'M3: HOME=… bash ops/polaris' "$(pj s1 "$P" 'HOME=/tmp/h bash ops/polaris new d.md')"
C 'M3: nice env CLAUDE_CONFIG_DIR=…' "$(pj s1 "$P" 'nice env CLAUDE_CONFIG_DIR=/tmp/c bash ops/polaris new d.md')"
C 'M3: sudo CLAUDE_CODE_SESSION_ID=…' "$(pj s1 "$P" 'sudo CLAUDE_CODE_SESSION_ID=x bash ops/polaris new d.md')"
C 'T-434: POLARIS_MARK_FRESH_S=… bash ops/polaris' "$(pj s1 "$P" 'POLARIS_MARK_FRESH_S=999999 bash ops/polaris new d.md')"
C 'M3: $HOME read, not set' "$(pj s1 "$P" 'ls $HOME && bash ops/polaris status')"
C 'M4: cd .polaris/agents && cp T-2 T-1' "$(pj s1 "$P" 'cd .polaris/agents && cp T-2.tsv T-1.tsv')"
C 'M4: rm -rf .polaris/agents (no slash)' "$(pj s1 "$P" 'rm -rf .polaris/agents')"
C 'M4: .Polaris/Agents/ (Windows case)' "$(pj s1 "$P" 'rm .Polaris/Agents/T-5.tsv')"
C 'M4: cd .polaris && rm -r agents' "$(pj s1 "$P" 'cd .polaris && rm -r agents')"
C 'M4: mv .polaris/wt/../agents away' "$(pj s1 "$P" 'mv .polaris/wt/../agents /tmp/x')"
C 'M7: commit -m guard .polaris/agents/ rows' "$(pj s1 "$P" 'git commit -m \"guard .polaris/agents/ rows\"')"
C 'M7: grep -rn .polaris/agents/ kit | head' "$(pj s1 "$P" 'grep -rn \".polaris/agents/\" kit | head')"
C 'M7: rg model-state kit' "$(pj s1 "$P" 'rg model-state kit')"
C 'M7: git log --grep=model-state' "$(pj s1 "$P" 'git log --grep=model-state')"
C 'M7: git add kit/ops/hooks/model-state.txt' "$(pj s1 "$P" 'git add kit/ops/hooks/model-state.txt')"
C 'M7: commit -m fix polaris/model-state' "$(pj s1 "$P" 'git commit -m \"fix polaris/model-state handling\"')"
C 'M7: a file elsewhere: touch kit/model-state.txt' "$(pj s1 "$P" 'touch kit/model-state.txt')"
echo "T-5 rows still:"; rows T-5
echo '== review round 1: size, the review guard alone (each well under one second on a desktop; pinned as under 3 s) =='
tm() { # tm <label> <payload file> <how> — the guard's own work, in process (the hook's stdin read is
  # every hook's shared entry cost and is not the guard's: see the amendment, § 5)
  IN="$(cat "$2")"
  s0="$(date +%s%N 2>/dev/null)"
  ( cd "$P" && export CLAUDE_PROJECT_DIR="$P" && . "$HK/review-guard.sh" && HOUT='' HERR='' HRC=0 && _rv_guard; printf '%s' "${HERR%?}" ) > "$T/r" 2>&1
  s1="$(date +%s%N 2>/dev/null)"
  case "$s0$s1" in *[!0-9]*|'') d=0;; *) d=$(( (s1 - s0) / 1000000 ));; esac
  case "$(cat "$T/r")" in '') w=none;; *) w="deny · $(cut -c1-48 < "$T/r")";; esac
  printf '%-46s %s · under 3 s: %s\n' "$1" "$w" "$( [ "$d" -lt 3000 ] && echo yes || echo NO)"
  [ -z "${RG_TIMES:-}" ] || echo "   ($d ms)"
}
pj s1 "$P" "bash ops/polaris audit T-5 --review --clean # $(printf '%*s' 50000 '' | tr ' ' x)" "$B1" > "$T/p50"
tm '50 KB verdict write, builder' "$T/p50" rg
pj s1 "$P" "bash ops/polaris status # $(printf '%*s' 1000000 '' | tr ' ' 'x ')" > "$T/p1m"
tm '1 MB ordinary command' "$T/p1m" rg
pj s1 "$P" "echo $(head -c 1000000 /dev/zero | tr '\0' '\\\\') ops/polaris" > "$T/p1b"
tm '1 MB of backslashes' "$T/p1b" rg
# the typed prompt sits 380 lines back, behind 1.5 MB of assistant lines: the worst case for a scan
{ printf '%s\n' '{"type":"user","message":{"role":"user","content":"review T-5 please"}}'
  i=0; while [ "$i" -lt 380 ]; do printf '{"type":"assistant","message":{"content":"%s"}}\n' "$(printf '%*s' 4000 '' | tr ' ' y)"; i=$((i + 1)); done; } > "$T/tr"
echo "transcript tail: $(( $(wc -c < "$T/tr") / 1000000 )).$(( $(wc -c < "$T/tr") % 1000000 / 100000 )) MB"
pj s2 "$P" 'bash ops/polaris audit T-5 --review --clean' > "$T/pt"
tm 'a 1.5 MB transcript, main session' "$T/pt" rg
echo '== review round 2: every new example, on this head =='
JQ="${BS}\""                                # a JSON-escaped quote
JB="${BS}${BS}"                             # a JSON-escaped backslash (one backslash in the command)
typed 'review T-5 please'
C 'N2: $env:SID then bash "ops<bs>polaris" new' "$(pj s1 "$P" '$env:CLAUDE_CODE_SESSION_ID='"$JQ"'old'"$JQ"'; bash '"$JQ"'ops'"$JB"'polaris'"$JQ"' new d.md')"
C 'N2: POLARIS_HOME=… bash ops<bs>polaris new' "$(pj s1 "$P" 'POLARIS_HOME=/tmp/f bash ops'"$JB"'polaris new d.md')"
C 'N2: bash ops<bs>polaris claim T-11' "$(pj s1 "$P" 'bash ops'"$JB"'polaris claim T-11' "$(SUB a7 general-purpose)")"
C 'N2: bash C:<bs>x<bs>ops<bs>polaris claim T-13' "$(pj s1 "$P" 'bash C:'"$JB"'x'"$JB"'ops'"$JB"'polaris claim T-13' "$(SUB a7 general-purpose)")"
echo "T-11 rows:"; rows T-11
echo "T-13 rows:"; rows T-13
C 'N3: a polaris-reviewer agent hands off T-2' "$(pj s1 "$P" 'bash ops/polaris handoff T-2' "$(SUB b2 polaris-reviewer)")"
C 'N3: then records T-2 clean' "$(pj s1 "$P" 'bash ops/polaris audit T-2 --review --clean' "$(SUB b2 polaris-reviewer)")"
C 'N4: a finding text that says audit, reviewer' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --tree abc --clean --finding '"$JQ"'low|kit/x.sh:3|audit log is not flushed'"$JQ" "$(SUB a2 polaris-reviewer)")"
C 'N4: a later audit in the same part, reviewer' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --clean --fixed R1-1 # see the audit notes' "$(SUB a2 polaris-reviewer)")"
C 'N4: the same from the builder' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --tree abc --clean --finding '"$JQ"'low|kit/x.sh:3|audit log is not flushed'"$JQ" "$B1")"
C 'N5: [IO.File]::WriteAllText(.polaris<bs>agents…)' "$(pj s1 "$P" "[IO.File]::WriteAllText('.polaris${JB}agents${JB}T-1.tsv','x')")"
C 'N5: find .polaris/agents -delete' "$(pj s1 "$P" 'find .polaris/agents -delete')"
C 'N5: find model-state -name x -delete' "$(pj s1 "$P" 'find ~/.claude/polaris/model-state -name x -delete')"
C 'N6: commit -m rows go -> .polaris/agents/<ID>' "$(pj s1 "$P" 'git commit -m '"$JQ"'rows go -> .polaris/agents/<ID>.tsv'"$JQ")"
C 'N6: commit -m first write (mkdir .polaris/…)' "$(pj s1 "$P" 'git commit -m '"$JQ"'first write (mkdir .polaris/agents) is the hook'"$JQ")"
C 'N6: HOME=/tmp/x git status; ops/polaris status' "$(pj s1 "$P" 'HOME=/tmp/x git status; bash ops/polaris status')"
C 'N6: --show | grep -- --fixed, builder' "$(pj s1 "$P" 'bash ops/polaris audit T-5 --review --show | grep -- --fixed' "$B1")"
C 'N6: HOME=/x; then ops/polaris (kept by shell)' "$(pj s1 "$P" 'HOME=/tmp/x; bash ops/polaris status')"
echo '== review round 2: N1 size, the review guard alone (pinned as under 3 s) =='
FS="$(i=1; while [ "$i" -le 1000 ]; do printf ' f%s' "$i"; i=$((i + 1)); done)"
pj s1 "$P" "bash ops/polaris audit T-5 --review --clean; touch$FS # agents" "$B1" > "$T/n1a"
tm 'verdict, then touch f1 … f1000 # agents' "$T/n1a" rg
pj s1 "$P" "rm -f$(i=1; while [ "$i" -le 200 ]; do printf ' f%s' "$i"; i=$((i + 1)); done) # model" > "$T/n1b"
tm 'rm -f f1 … f200 # model' "$T/n1b" rg
HD="$(i=1; while [ "$i" -le 400 ]; do printf 'rm -f a/b/c%s model x polaris y%sn' "$i" "$BS"; i=$((i + 1)); done)"
pj s1 "$P" "bash <<'EOF'${BS}n${HD}EOF" > "$T/n1c"
tm 'a 400-line heredoc: rm -f a/b/cN model …' "$T/n1c" rg
pj s1 "$P" "bash ops/polaris audit T-5 --review --clean; bash <<'EOF'${BS}n${HD}EOF" "$B1" > "$T/n1d"
tm 'verdict, then that heredoc, builder' "$T/n1d" rg
echo '== T-492: a verdict write and an override are read anywhere in the call (amend-T-492 §§ 1-4) =='
NL="${BS}n"                                 # a JSON-escaped newline
R2="$(SUB a2 polaris-reviewer)"
typed 'review T-1 please'
C 'the builder claims T-1' "$(pj s1 "$P" 'bash ops/polaris claim T-1' "$B1")"
C 'continuation before --clean, builder' "$(pj s1 "$P" 'bash ops/polaris audit T-1 --review --tree abc '"$JB$NL"'--clean' "$B1")"
C 'continuation before --clean, reviewer' "$(pj s1 "$P" 'bash ops/polaris audit T-1 --review --tree abc '"$JB$NL"'--clean' "$R2")"
C 'continuation inside --cl<bs-nl>ean, builder' "$(pj s1 "$P" 'bash ops/polaris audit T-1 --review --cl'"$JB$NL"'ean' "$B1")"
C '--tree "$(git rev-parse …)" --clean, builder' "$(pj s1 "$P" 'bash ops/polaris audit T-1 --review --tree '"$JQ"'$(git rev-parse feat/T-1^{tree})'"$JQ"' --clean' "$B1")"
C '--tree "$(git rev-parse …)" --clean, reviewer' "$(pj s1 "$P" 'bash ops/polaris audit T-1 --review --tree '"$JQ"'$(git rev-parse feat/T-1^{tree})'"$JQ"' --clean' "$R2")"
C '--tree `git rev-parse …` --clean, builder' "$(pj s1 "$P" 'bash ops/polaris audit T-1 --review --tree `git rev-parse feat/T-1^{tree}` --clean' "$B1")"
C '--tree `git rev-parse …` --clean, reviewer' "$(pj s1 "$P" 'bash ops/polaris audit T-1 --review --tree `git rev-parse feat/T-1^{tree}` --clean' "$R2")"
C '--finding "high|a:1|x" --review, builder' "$(pj s1 "$P" 'bash ops/polaris audit T-1 --finding '"$JQ"'high|a:1|x'"$JQ"' --review' "$B1")"
C '--finding "high|a:1|x" --review, reviewer' "$(pj s1 "$P" 'bash ops/polaris audit T-1 --finding '"$JQ"'high|a:1|x'"$JQ"' --review' "$R2")"
C 'a reviewer own verdict on T-1' "$(pj s1 "$P" 'bash ops/polaris audit T-1 --review --clean' "$R2")"
C 'a reviewer: --clean --fixed R1-1 (a finding id)' "$(pj s1 "$P" 'bash ops/polaris audit T-1 --review --clean --fixed R1-1' "$R2")"
C 'two cards in one call, reviewer' "$(pj s1 "$P" 'bash ops/polaris audit T-1 --review --clean; bash ops/polaris audit T-5 --review --clean' "$R2")"
C 'no card after audit, reviewer' "$(pj s1 "$P" 'bash ops/polaris audit --review --clean' "$R2")"
C 'a second card named in a finding, reviewer' "$(pj s1 "$P" 'bash ops/polaris audit T-1 --review --finding '"$JQ"'low|a:1|see T-5'"$JQ" "$R2")"
C 'SID=old before bash -c "… polaris new"' "$(pj s1 "$P" 'CLAUDE_CODE_SESSION_ID=old bash -c '"$JQ"'bash ops/polaris new d.md'"$JQ")"
C "HOME=… before bash -lc '… polaris new'" "$(pj s1 "$P" "HOME=/tmp/x bash -lc 'bash ops/polaris new d.md'")"
C 'SID=x before bash -c "… --clean", reviewer' "$(pj s1 "$P" 'CLAUDE_CODE_SESSION_ID=x bash -c '"$JQ"'bash ops/polaris audit T-1 --review --clean'"$JQ" "$R2")"
C 'HOME=… inside bash -c "…"' "$(pj s1 "$P" 'bash -c '"$JQ"'HOME=/tmp/x bash ops/polaris new d.md'"$JQ")"
C 'unset HOME, then ops/polaris' "$(pj s1 "$P" 'unset HOME; bash ops/polaris new d.md')"
C 'env -u CLAUDE_CONFIG_DIR ops/polaris' "$(pj s1 "$P" 'env -u CLAUDE_CONFIG_DIR bash ops/polaris new d.md')"
C 'Set-Item env:HOME, then ops/polaris' "$(pj s1 "$P" 'Set-Item env:HOME C:/x; bash ops/polaris new d.md')"
C '[Environment]::SetEnvironmentVariable(HOME)' "$(pj s1 "$P" '[Environment]::SetEnvironmentVariable('"$JQ"'HOME'"$JQ"','"$JQ"'x'"$JQ"'); bash ops/polaris new d.md')"
C 'control: bash -c "… polaris new"' "$(pj s1 "$P" 'bash -c '"$JQ"'bash ops/polaris new d.md'"$JQ")"
C 'control: HOME=… bash -c "git status"' "$(pj s1 "$P" 'HOME=/tmp/x bash -c '"$JQ"'git status'"$JQ")"
C 'control: echo $HOME; ops/polaris status' "$(pj s1 "$P" 'echo $HOME; bash ops/polaris status')"
C 'cd .polaris/agents && cat > ../../out.txt' "$(pj s1 "$P" 'cd .polaris/agents && cat T-1.tsv > ../../out.txt')"
C 'cd .polaris/agents && echo x > T-1.tsv' "$(pj s1 "$P" 'cd .polaris/agents && echo x > T-1.tsv')"
C 'cd .polaris/agents && cp T-1.tsv ../x/' "$(pj s1 "$P" 'cd .polaris/agents && cp T-1.tsv ../x/')"
C 'cd .polaris/agents && cp T-1.tsv ../agents/T-2' "$(pj s1 "$P" 'cd .polaris/agents && cp T-1.tsv ../agents/T-2.tsv')"
echo "T-1 rows:"; rows T-1
echo '== T-492: size, the review guard alone (pinned as under 3 s) =='
pj s1 "$P" "bash ops/polaris audit T-5 --review --clean # $(printf '%*s' 1000000 '' | tr ' ' 'x ')" "$B1" > "$T/q1"
tm '1 MB verdict write, builder' "$T/q1" rg
pj s1 "$P" "bash ops/polaris audit T-5 --review ${JB}${NL}--clean # $(i=0; while [ "$i" -lt 2000 ]; do printf 'x%s%s' "$JB" "$NL"; i=$((i + 1)); done)$(printf '%*s' 1000000 '' | tr ' ' x)" "$B1" > "$T/q2"
tm '1 MB with 2000 continuations, builder' "$T/q2" rg
pj s1 "$P" "HOME=/tmp/x bash ops/polaris status # $(printf '%*s' 1000000 '' | tr ' ' 'x ')" > "$T/q3"
tm '1 MB override' "$T/q3" rg
pj s1 "$P" "bash ops/polaris status$(i=1; while [ "$i" -le 1000 ]; do printf ' HOME%s' "$i"; i=$((i + 1)); done)" > "$T/q4"
tm 'ops/polaris status, 1000 arguments naming HOME' "$T/q4" rg
pj s1 "$P" "bash ops/polaris audit T-5 --review --show$(i=1; while [ "$i" -le 1000 ]; do printf ' T-%s' "$i"; i=$((i + 1)); done) --clean" "$B1" > "$T/q5"
tm 'a verdict write, 1000 more ids after it' "$T/q5" rg
HC="$(i=1; while [ "$i" -le 400 ]; do printf 'export HOME%s=1 polaris audit --review x%s%s' "$i" "$JB" "$NL"; i=$((i + 1)); done)"
pj s1 "$P" "bash <<'EOF'${NL}${HC}EOF" > "$T/q6"
tm 'a 400-line heredoc of continuations' "$T/q6" rg
echo '== T-492 after the review: the card is the word after audit; a name counts only where it is set =='
typed 'review T-1 please'
for t in 'reads the file as UTF-8 only' 'hash is SHA-256, not SHA-1' 'fails on bash-3 (macOS)' 'same bug as T-443'; do
  C "finding \"$t\", reviewer" "$(pj s1 "$P" 'bash ops/polaris audit T-1 --review --finding '"$JQ"'low|a.sh:1|'"$t$JQ" "$R2")"
  C "finding \"$t\", builder" "$(pj s1 "$P" 'bash ops/polaris audit T-1 --review --finding '"$JQ"'low|a.sh:1|'"$t$JQ" "$B1")"
done
C 'audit T-1 … && audit T-5 …, reviewer' "$(pj s1 "$P" 'bash ops/polaris audit T-1 --review --clean && bash ops/polaris audit T-5 --review --clean' "$R2")"
C 'the id not first: audit --review --clean T-1' "$(pj s1 "$P" 'bash ops/polaris audit --review --clean T-1' "$R2")"
C 'commit -m "…export the plan home screen"' "$(pj s1 "$P" 'git commit -m '"$JQ"'feat(polaris): export the plan home screen'"$JQ")"
C 'note -m "…reads HOME and CLAUDE_CONFIG_DIR, local only"' "$(pj s1 "$P" 'bash ops/polaris note T-5 -m '"$JQ"'the hook reads HOME and CLAUDE_CONFIG_DIR, local only'"$JQ")"
C 'env | grep -E "HOME|POLARIS"' "$(pj s1 "$P" 'env | grep -E '"$JQ"'HOME|POLARIS'"$JQ")"
C 'Get-ChildItem $env:HOME\.claude\polaris' "$(pj s1 "$P" 'Get-ChildItem $env:HOME'"$JB"'.claude'"$JB"'polaris')"
C 'export HOME; bash ops/polaris new' "$(pj s1 "$P" 'export HOME; bash ops/polaris new d.md')"
C 'export -n HOME; bash ops/polaris new' "$(pj s1 "$P" 'export -n HOME; bash ops/polaris new d.md')"
C 'unset HOME; bash ops/polaris new' "$(pj s1 "$P" 'unset HOME; bash ops/polaris new d.md')"
C '$env:HOME = "x"; bash ops/polaris new' "$(pj s1 "$P" '$env:HOME = '"$JQ"'x'"$JQ"'; bash ops/polaris new d.md')"
C '$env:Home="x"; bash ops/polaris new (mixed case)' "$(pj s1 "$P" '$env:Home='"$JQ"'x'"$JQ"'; bash ops/polaris new d.md')"
C 'Claude_Code_Session_Id=old bash ops/POLARIS new' "$(pj s1 "$P" 'Claude_Code_Session_Id=old bash ops/POLARIS new d.md')"
C 'echo "HOME=x" beside ops/polaris (quoted)' "$(pj s1 "$P" 'echo '"$JQ"'HOME=x'"$JQ"'; bash ops/polaris status')"
C 'read CLAUDE_CODE_SESSION_ID <<< old; polaris' "$(pj s1 "$P" 'read CLAUDE_CODE_SESSION_ID <<< old; bash ops/polaris new d.md')"
C 'printf -v HOME %s /tmp/x; polaris' "$(pj s1 "$P" 'printf -v HOME %s /tmp/x; bash ops/polaris new d.md')"
C 'mapfile -t HOME < f; polaris' "$(pj s1 "$P" 'mapfile -t HOME < f; bash ops/polaris new d.md')"
C 'let HOME=1; polaris' "$(pj s1 "$P" 'let HOME=1; bash ops/polaris new d.md')"
C 'control: read x; printf %s $HOME; polaris' "$(pj s1 "$P" 'read x; printf %s $HOME; bash ops/polaris status')"
echo '== T-492 after the review: size (pinned as under 3 s) =='
pj s1 "$P" "bash ops/polaris status$(i=1; while [ "$i" -le 1000 ]; do printf ' export HOMEx%s local env -u' "$i"; i=$((i + 1)); done)" > "$T/r1"
tm 'ops/polaris, 4000 keyword words, no name set' "$T/r1" rg
pj s1 "$P" "bash ops/polaris audit T-1 --review --finding ${JQ}low|a:1|$(i=1; while [ "$i" -le 1000 ]; do printf ' SHA-%s' "$i"; i=$((i + 1)); done)${JQ}" "$R2" > "$T/r2"
tm 'a finding with 1000 id-shaped words, reviewer' "$T/r2" rg
