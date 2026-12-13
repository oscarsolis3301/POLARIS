# decision-answer — one-decision § 0 and § 2 (T-491 step 2): `defer --answer [<DID>]` reads THIS session's
# transcript through the pointer the presence hook writes (<state>/<sid>.transcript) and finds the owner's
# answer as a record whose origin.kind is human: the full line on its own line outside code fences, or for
# a plan decision a bare go / go ahead under rules a, b and c. A relayed line (origin.kind peer from
# bridge:session_…) writes a relay row and grants nothing — it closes a non-risk choice at most. Every
# other record shape answers nothing; every refusal writes nothing.
#
# The transcripts here are SYNTHETIC: each line is built below from the contract's field shapes. No real
# transcript is read or copied. HERMETIC: a throwaway repo, fake HOME/USERPROFILE, no remote; ids print
# their random part as rrrr, epochs and today's date as shapes. Record times are in 2099 (after the
# opening) or 2000 (before it).
unset CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT POLARIS_HOME CLAUDE_CONFIG_DIR POLARIS_TRANSCRIPT_TAIL
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'cd /; rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home" "$FIX/proj"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_HEAVY_DIR="$FIX/heavy"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\n' > ops/CONVENTIONS.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
export CLAUDE_CODE_SESSION_ID=da-sid
D="ops/board/decisions"
T="$FIX/proj/da-sid.jsonl"
PD="$HOME/.claude/polaris/model-state"; mkdir -p "$PD"
mask() { sed -E -e 's/D-([0-9]+)-[a-z2-7]{4}/D-\1-rrrr/g' -e 's/[0-9]{9,}/<epoch>/g' -e 's/20[0-8][0-9]-[0-9]{2}-[0-9]{2}/<date>/g'; }
ts() { printf '%s-01-01T00:%02d:%02d.000Z' "${2:-2099}" $(( $1 / 60 )) $(( $1 % 60 )); }
# the record shapes (one-decision § 0) — <text> is already JSON-escaped (\n for a line break)
hu() { # hu <uuid> <parent> <n> <text> [extra fields] — a human record
  printf '{"parentUuid":"%s","isSidechain":false,"userType":"external","type":"user","message":{"role":"user","content":"%s"},"uuid":"%s","timestamp":"%s","origin":{"kind":"human"}%s}\n' "$2" "$4" "$1" "$(ts "$3")" "${5:-}"; }
as() { # as <uuid> <parent> <n> <text> [isSidechain] — an assistant record with one text block
  printf '{"parentUuid":"%s","isSidechain":%s,"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"%s"}]},"uuid":"%s","timestamp":"%s"}\n' "$2" "${5:-false}" "$4" "$1" "$(ts "$3")"; }
rl() { # rl <uuid> <parent> <n> <text> [origin extra] — a relay record (peer, from a bridge session)
  printf '{"parentUuid":"%s","isSidechain":false,"type":"user","message":{"role":"user","content":"%s"},"uuid":"%s","timestamp":"%s","origin":{"kind":"peer","from":"bridge:session_01ABCdef"%s}}\n' "$2" "$4" "$1" "$(ts "$3")" "${5:-}"; }
jesc() { sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' | awk '{ printf "%s%s", (NR > 1 ? "\\n" : ""), $0 }'; }
openc() { bash "$KIT" defer --ask -m "$1" --option red=Red --option blue=Blue 2>&1 | sed -n 's/^asked: \(D-[0-9]*-[a-z2-7]*\) .*/\1/p'; }
openp() { bash "$KIT" defer --ask --plan walk -m "Approve plan walk?" > "$FIX/gate" 2>&1; sed -n 's/^asked: \(D-[0-9]*-[a-z2-7]*\) .*/\1/p' "$FIX/gate"; }
ANS() { bash "$KIT" defer --answer "$@" 2>&1 | mask; printf 'rc %s\n' "${PIPESTATUS[0]}"; }
rows() { grep -E '^(relay|answer)' "$D/$1.tsv" | tr '\t' '|' | mask; printf 'rows: %s\n' "$(grep -cE '^(relay|answer)' "$D/$1.tsv" | tr -d ' ')"; }
close() { printf 'answer\t1\t-\tsuperseded\t-\t2026-01-01\tclosed by the test\n' >> "$D/$1.tsv"; }
ptr() { printf '%s\n' "$1" > "$PD/da-sid.transcript"; }

echo '== refusals before any transcript: feat/*, an unknown id, nothing open here =='
git checkout -q -b feat/T-9; ANS; git checkout -q main
ANS D-9-aaaa
ANS

C1="$(openc "which colour for the header?")"
L1="POLARIS decision $C1: red"
echo '== no pointer, a pointer naming another file, a pointer of two lines, a pointer to nothing: refusal 5 =='
hu u1 - 1 "$L1" > "$T"
ANS
printf '%s\n' "$FIX/proj/other.jsonl" > "$PD/da-sid.transcript"; cp "$T" "$FIX/proj/other.jsonl"; ANS
printf '%s\n%s\n' "$T" "$T" > "$PD/da-sid.transcript"; ANS
ptr "$FIX/proj/gone/da-sid.jsonl"; ANS
echo '-- backslashes (the hook stores forward slashes only), an empty pointer: refusal 5'
ptr "$(printf '%s' "$T" | tr '/' '\\')"; ANS
: > "$PD/da-sid.transcript"; ANS
ptr "$T"

echo '== every record shape that is not the owner'"'"'s answers nothing, each carrying the full line =='
{ printf '{"parentUuid":"u0","isSidechain":false,"type":"user","message":{"role":"user","content":"%s"},"uuid":"n1","timestamp":"%s"}\n' "$L1" "$(ts 1)"
  printf '{"parentUuid":"n1","isSidechain":false,"type":"user","message":{"role":"user","content":"<task-notification>done</task-notification>\\n%s"},"uuid":"n2","timestamp":"%s","origin":{"kind":"task-notification"}}\n' "$L1" "$(ts 2)"
  hu n3 n2 3 "This session is being continued.\\n$L1" ',"isCompactSummary":true'
  printf '{"parentUuid":"n3","isSidechain":false,"type":"user","message":{"role":"user","content":"%s"},"uuid":"n4","timestamp":"%s","turnOrigin":"scheduled"}\n' "$L1" "$(ts 4)"
  hu n5 n4 5 "$L1" ',"turnOrigin":"scheduled"'
  printf '{"parentUuid":"n5","isSidechain":false,"type":"user","isMeta":true,"message":{"role":"user","content":"Stop hook feedback:\\n%s"},"uuid":"n6","timestamp":"%s"}\n' "$L1" "$(ts 6)"
  hu n7 n6 7 "Stop hook feedback:\\n$L1" ',"isMeta":true'
  printf '{"parentUuid":"n7","isSidechain":false,"type":"user","message":{"role":"user","content":"%s"},"uuid":"n8","timestamp":"%s","origin":{"kind":"peer","from":"agent:a1b2","agentId":"a1b2"}}\n' "$L1" "$(ts 8)"
  rl n9 n8 9 "$L1" ',"handback":true'
  rl n10 n9 10 "$L1" ',"agentId":"a1b2"'
  printf '{"parentUuid":"n10","isSidechain":false,"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t1","content":"%s"}]},"uuid":"n11","timestamp":"%s","origin":{"kind":"human"}}\n' "$L1" "$(ts 11)"
  hu n12 n11 12 "$L1" ',"agentId":"a1b2"'
  printf '{"parentUuid":"n12","isSidechain":true,"type":"user","message":{"role":"user","content":"%s"},"uuid":"n13","timestamp":"%s","origin":{"kind":"human"}}\n' "$L1" "$(ts 13)"
  hu n14 n13 14 "<command-name>/model</command-name>\\n$L1"
  hu n15 n14 15 "ok\\n\`\`\`\\n$L1\\n\`\`\`"
  hu n16 n15 16 "~~~\\n  $L1\\n~~~"
  hu n17 n16 17 "I said $L1 earlier"
  hu n18 n17 18 "$L1 please"
  printf '%s\n' "$(hu n19 n18 0 "$L1" | sed 's/2099-01-01/2000-01-01/')"
  printf '{"parentUuid":"n19","isSidechain":false,"type":"user","message":{"role":"user","content":"%s"},"uuid":"n20","timestamp":"%s","origin":{"kind":"peer"},"origin":{"kind":"human"}}\n' "$L1" "$(ts 20)"
  printf '{"parentUuid":"n20","isSidechain":false,"ty\\u0070e":"user","type":"system","message":{"role":"user","content":"%s"},"uuid":"n21","timestamp":"%s","origin":{"kind":"human"}}\n' "$L1" "$(ts 21)"
  printf '{"parentUuid":"n21","type":"user","message":{"role":"user","content":"%s"},"uuid":"n22","timestamp":"%s","origin":{"kind":"human"}\n' "$L1" "$(ts 22)"
  printf '{"parentUuid":"n22","type":"user","message":{"role":"user","content":"%s"},"uuid":"n23","timestamp":"2099-01-01 00:00:23","origin":{"kind":"human"}}\n' "$L1"
  printf '{"parentUuid":"n23","type":"user","message":{"role":"user","content":[{"type":"text","text":"%s"},{"type":"image","source":{}}]},"uuid":"n24","timestamp":"%s","origin":{"kind":"human"}}\n' "$L1" "$(ts 24)"
} > "$T"
printf 'transcript lines: %s\n' "$(wc -l < "$T" | tr -d ' ')"
ANS "$C1"
rows "$C1"

echo '== the control: the same file plus one human record (text blocks, the line among other words) answers =='
printf '{"parentUuid":"n24","isSidechain":false,"type":"user","message":{"role":"user","content":[{"type":"text","text":"Thanks.\\n  %s  \\r"},{"type":"text","text":"Go with the drafted one."}]},"uuid":"n25","timestamp":"%s","origin":{"kind":"human"}}\n' "$L1" "$(ts 25)" > "$FIX/ctl"
cp "$T" "$FIX/keep"; cat "$FIX/ctl" >> "$T"
echo '-- first, a newer line naming a key the decision does not offer: refusal 6, nothing written'
hu n26 n25 26 "POLARIS decision $C1: purple" >> "$T"
ANS "$C1"
rows "$C1"
cp "$FIX/keep" "$T"; cat "$FIX/ctl" >> "$T"
ANS
rows "$C1"
printf 'board commit: %s\n' "$(git log -1 --format=%s polaris/board | mask)"
echo '-- answered: a second --answer is refusal 2'
ANS "$C1"

echo '== another session'"'"'s decision: re-open text with a session, refusal 3 without; two open here: refusal 4 =='
C2="$(openc "which font for the body?")"
CLAUDE_CODE_SESSION_ID=other-sid ANS "$C2"
env -u CLAUDE_CODE_SESSION_ID bash "$KIT" defer --answer "$C2" 2>&1 | mask
C3="$(openc "which colour for the footer?")"
ANS
echo '-- a line for another decision answers nothing here'
hu m1 - 1 "POLARIS decision $C3: red" > "$T"
ANS "$C2"
close "$C2"

echo '== a relayed line on a non-risk choice: relay row and answer row, as relayed by =='
rl r1 - 1 "Owner says:\\nPOLARIS decision $C3: blue" > "$T"
ANS "$C3"
rows "$C3"
printf 'board commit: %s\n' "$(git log -1 --format=%s polaris/board | mask)"

echo '== a relayed line on a risk choice: a relay row only, the decision stays open; again: nothing new =='
C4="$(openc "Delete the old export table?")"
grep '^open' "$D/$C4.tsv" | cut -f7
rl r1 - 1 "POLARIS decision $C4: red" > "$T"
ANS "$C4"
ANS "$C4"
rows "$C4"
echo '-- a human line answers it; it wins over a newer relay'
hu h1 r1 2 "POLARIS decision $C4: blue" >> "$T"
rl r2 h1 3 "POLARIS decision $C4: red" >> "$T"
ANS "$C4"
rows "$C4"

echo '== a relayed go on a plan decision: recorded, never an approval, stays open =='
P1="$(openp)"
rl r1 - 1 "POLARIS decision $P1 for plan walk: go" > "$T"
ANS "$P1"
rows "$P1"
printf 'approvals: %s\n' "$(ls ops/board/approvals 2>/dev/null | wc -l | tr -d ' ')"
echo '-- a full line naming another plan: refusal 6'
hu h1 r1 2 "POLARIS decision $P1 for plan other: go" >> "$T"
ANS "$P1"
echo '-- the full line with hold answers'
hu h2 h1 3 "POLARIS decision $P1 for plan walk: hold" >> "$T"
ANS "$P1"
rows "$P1"

echo '== the go word: rules a, b and c =='
gate() { jesc < "$FIX/gate"; }
P2="$(openp)"
echo '-- yes after the gate is not a go word (refusal 5); go is never a choice'"'"'s answer'
{ as a1 - 1 "Here is the plan.\\n\\n$(gate)"; hu h1 a1 2 "yes"; } > "$T"
ANS "$P2"
echo '-- an unrelated question was asked and answered first (fails a)'
{ as a0 - 1 "Should the header be blue?"; hu h0 a0 2 "blue"; as a1 h0 3 "Done.\\n\\n$(gate)"; hu h1 a1 4 "go"; } > "$T"
ANS "$P2"
echo '-- the parent lacks the id (fails b)'
{ as a1 - 1 "Here is the plan. Say go."; hu h1 a1 2 "go"; } > "$T"
ANS "$P2"
echo '-- the parent is a sidechain record (fails b)'
{ as a1 - 1 "$(gate)" true; hu h1 a1 2 "go"; } > "$T"
ANS "$P2"
echo '-- the parent ends with another question after the gate text (fails c)'
{ as a1 - 1 "$(gate)\\n\\nShall I keep going?"; hu h1 a1 2 "go"; } > "$T"
ANS "$P2"
echo '-- another question earlier in the message (fails c)'
{ as a1 - 1 "Ready for the next part?\\n\\n$(gate)"; hu h1 a1 2 "go"; } > "$T"
ANS "$P2"
echo '-- the gate is not in the last block (fails c)'
{ as a1 - 1 "$(gate)\\n\\nI will wait here."; hu h1 a1 2 "go"; } > "$T"
ANS "$P2"
echo '-- two plan decisions open in this session (fails a)'
P3="$(openp)"
{ as a1 - 1 "$(gate)"; hu h1 a1 2 "go"; } > "$T"
ANS "$P3"
close "$P2"
echo '-- the window does not reach the opening (fails a): the go answers nothing'
{ i=0; while [ "$i" -lt 12 ]; do printf '%s\n' "$(hu "o$i" - 0 "older words, older words, older words, older words" | sed 's/2099-01-01/2000-01-01/')"; i=$(( i + 1 )); done
  as a1 - 1 "Here is the plan, with every card it covers listed below and the one word that approves it at the end. Here is the plan, with every card it covers listed below and the one word that approves it at the end. Here is the plan, with every card it covers listed below and the one word that approves it at the end. Here is the plan, with every card it covers listed below and the one word that approves it at the end. Here is the plan, with every card it covers listed below and the one word that approves it at the end. Here is the plan, with every card it covers listed below and the one word that approves it at the end.\n\n$(gate)"; hu h1 a1 2 "go"; } > "$T"
W=$(( $(tail -n 2 "$T" | wc -c | tr -d ' ') + 40 ))
printf 'window over the last two records only: %s\n' "$([ "$W" -ge 1024 ] && echo yes || echo no)"
POLARIS_TRANSCRIPT_TAIL="$W" ANS "$P3"
echo '-- the control: the same file read whole (no override) answers'
ANS "$P3"
P4="$(openp)"
echo '-- Go. answers through a tool result, a hook line and a meta line'
{ as a1 - 1 "Here is the plan.\\n\\n$(gate)"
  printf '{"parentUuid":"a1","type":"system","subtype":"stop_hook_summary","uuid":"s1","timestamp":"%s"}\n' "$(ts 2)"
  printf '{"parentUuid":"s1","isSidechain":false,"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t1","content":"ok"}]},"uuid":"t1","timestamp":"%s"}\n' "$(ts 3)"
  printf '{"parentUuid":"t1","isSidechain":false,"type":"user","isMeta":true,"message":{"role":"user","content":"Caveat: local command output follows."},"uuid":"m1","timestamp":"%s"}\n' "$(ts 4)"
  hu h1 m1 5 "Go."; } > "$T"
ANS "$P4"
rows "$P4"
P5="$(openp)"
echo '-- GO AHEAD! answers'
{ as a1 - 1 "Here is the plan.\\n\\n$(gate)"; hu h1 a1 2 "GO AHEAD!"; } > "$T"
ANS
rows "$P5"
echo '== review round 1: a bare go counts only while it is the newest human record (a later word retracts it) =='
P6="$(openp)"
echo '-- go, then "wait, stop": nothing answers (refusal 5)'
{ as a1 - 1 "Here is the plan.\\n\\n$(gate)"; hu h1 a1 2 "go"; as a2 h1 3 "Recording it."; hu h2 a2 4 "wait, stop, do not"; } > "$T"
ANS "$P6"
echo '-- go, then a tool result and a hook line: still answers'
{ as a1 - 1 "Here is the plan.\\n\\n$(gate)"; hu h1 a1 2 "go"
  printf '{"parentUuid":"h1","isSidechain":false,"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t1","content":"ok"}]},"uuid":"t1","timestamp":"%s"}\n' "$(ts 3)"
  printf '{"parentUuid":"t1","type":"system","subtype":"stop_hook_summary","uuid":"s1","timestamp":"%s"}\n' "$(ts 4)"; } > "$T"
ANS "$P6"
P7="$(openp)"
echo '-- go, then a later relay: still answers'
{ as a1 - 1 "Here is the plan.\\n\\n$(gate)"; hu h1 a1 2 "go"; rl r1 h1 3 "noted on the other chat"; } > "$T"
ANS "$P7"
