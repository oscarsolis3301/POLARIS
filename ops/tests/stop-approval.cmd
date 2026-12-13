# 7.4.0 approve-once (ops/contracts/approve-once.md § 6): a closing APPROVAL question while `next`
# names work left (build|integrate|promote) is blocked on EVERY stop — stop_hook_active included —
# with the pinned reason naming `defer --ask`; never "ask again and you will be let through". Any
# other closing question keeps today's once-bounce; the run's end (finish|tidy) and a run with no
# work left (wait|stop|resume, an unknown verb) still let the session end, and so does a stop mark.
# Also pins the integrate hop's new risk: high tail. Hermetic like stop-question: HOME is faked.
# 7.4.0 approve-once review round 1: the § 6 amendment's pattern and tail, only the text block is read
# (never metadata), a long line stays fast, one transcript read per stop, armed away runs not exempt.
KIT="$(pwd)/kit/ops/polaris"
HOOK="$(pwd)/kit/ops/hooks/handover-hook.sh"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"; mkdir -p "$FIX/home"
( set -e
  git init -q -b main "$FIX/repo" 2>/dev/null || { git init -q "$FIX/repo"; git -C "$FIX/repo" symbolic-ref HEAD refs/heads/main; }
  cd "$FIX/repo"
  git config user.email t@t; git config user.name t
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  git add -A; git commit -qm board
) >/dev/null 2>&1
P="$FIX/repo"; D="$P/.polaris/handover/sa-sid"; TR="$FIX/tr/session.jsonl"
mkdir -p "$D" "$FIX/tr"
export CLAUDE_CODE_SESSION_ID=sa-sid
printf "handover: auto\nrun_max_tasks: 0\n" > "$P/ops/CONVENTIONS.md"
printf "%s\n" "100 done T-1" > "$D/last-event"
tr_text() { printf '{"type":"assistant","message":{"content":[{"type":"text","text":"%s"}]}}\n' "$1" > "$TR"; }
J="{\"session_id\":\"sa-sid\",\"transcript_path\":\"$TR\",\"cwd\":\"$P\",\"stop_hook_active\":false,\"hook_event_name\":\"Stop\"}"
JT="{\"session_id\":\"sa-sid\",\"transcript_path\":\"$TR\",\"cwd\":\"$P\",\"stop_hook_active\":true,\"hook_event_name\":\"Stop\"}"
# $1 next line 1 · $2 the payload (default: first stop) · $3 '' = the real output layer
st() { rm -f "$D/hops" "$D/hopped-event"; printf '%s' "${2:-$J}" | POLARIS_HANDOVER_NEXT="$1" bash "$HOOK" ${3---test} stop; }
echo "--- an approval question with build left: blocked, and blocked again on the second stop"
tr_text "May I merge T-1?"
st "build T-1"
st "build T-1" "$JT"
st "build T-1" "$JT"
echo "hop consumed: $([ -f "$D/hopped-event" ] && echo yes || echo no)"
st "integrate" "$JT"
st "promote"
echo "--- the pattern (§ 6 amendment, review round 1): leave to merge, land, approve, ship or push — nothing else"
for q in "May I merge T-1?" "Can I merge T-1?" "Should I merge it?" "Okay to merge?" "Shall I merge, e.g. now?" \
         "Do you want me to merge T-1?" "Do I have your permission to merge?" "All green. Shall I land it?" \
         "Tests pass.\\nOK TO PUSH?" "Could we ship it?\\n" \
         "Should I go ahead with option A or B?" "Should T-5 also fix the file permission bits?" \
         "Do you approve of this name?" "Which colour do you prefer?" "OK to proceed?" "Can I go ahead?" \
         "May I merge T-1? Which colour do you prefer?" "I merged T-1. Which colour do you prefer?"; do
  tr_text "$q"; printf '%s → ' "$q"; st "build T-1"
done
echo "--- only the text is read, never the line's metadata (review round 1, finding 1)"
U='"usage":{"input_tokens":3,"cache_creation_input_tokens":512,"cache_read_input_tokens":20480,"output_tokens":88,"service_tier":"standard"}'
tr_raw() { printf '%s\n' "$1" > "$TR"; }
tr_raw '{"type":"assistant","message":{"id":"msg_1","role":"assistant","content":[{"type":"text","text":"Which colour do you prefer?"}],"stop_reason":null,'"$U"'},"uuid":"u1"}'
st "build T-1"
tr_raw '{"parentUuid":"p","cwd":"C:\\work\\approvals-api","message":{"content":[{"type":"text","text":"Which colour do you prefer?"}],'"$U"'},"type":"assistant","gitBranch":"fix/permissions"}'
st "build T-1"
tr_raw '{"type":"assistant","message":{"content":[{"type":"text","text":"Which colour do you prefer?"}],'"$U"'},"cwd":"/home/u/may I merge it/repo","slug":"ok to merge"}'
st "build T-1"
tr_raw '{"type":"assistant","message":{"content":[{"type":"text","text":"Run \"may I merge\" later.\nWhich colour do you prefer?"}],'"$U"'},"gitBranch":"fix/permissions"}'
st "build T-1"
tr_raw '{"type":"assistant","message":{"content":[{"type":"text","text":"Tests pass.\nMay I merge T-1?"}],'"$U"'},"cwd":"C:\\work\\x","gitBranch":"main"}'
st "build T-1"
echo "--- a long last message stays fast (review round 1, finding 2)"
B="lorem ipsum "; i=0; while [ "$i" -lt 13 ]; do B="$B$B"; i=$((i + 1)); done
for q in "Which colour do you prefer?" "May I merge T-1?"; do
  tr_raw '{"type":"assistant","message":{"content":[{"type":"text","text":"'"$B$q"'"}],'"$U"'},"cwd":"/x/approvals","gitBranch":"fix/permissions"}'
  t0=$SECONDS; w="$(st "build T-1" "$JT")"; t1=$SECONDS
  printf '%s chars, %s → %s · under 3 s: %s\n' "${#B}" "$q" "$w" "$([ $((t1 - t0)) -lt 3 ] && echo yes || echo no)"
done
echo "--- a repeated stop reads the transcript once (review round 1, finding 3)"
RT="$(command -v tail)"; mkdir -p "$FIX/bin"; TL="$FIX/tail.calls"; : > "$TL"
printf '#!/usr/bin/env bash\n[ "$1" = -400 ] && echo x >> "%s"\nexec "%s" "$@"\n' "$TL" "$RT" > "$FIX/bin/tail"; chmod +x "$FIX/bin/tail"
tr_text "May I merge T-1?"
rm -f "$D/hops" "$D/hopped-event"; printf '%s' "$JT" | PATH="$FIX/bin:$PATH" POLARIS_HANDOVER_NEXT="build T-1" bash "$HOOK" --test stop
echo "transcript reads: $(grep -c . "$TL")"
echo "--- another closing question keeps today's once-bounce"
tr_text "Which colour do you prefer?"
st "build T-1"
st "build T-1" "$JT"
echo "--- still lets the session end: the run's end, no work left, a stop mark, no question"
tr_text "May I merge T-1?"
st "finish"
st "finish" "$JT"
st "tidy"
st "wait"
st "stop" "$JT"
st "resume T-1"
st "banana" "$JT"
tr_text "⛔ blocked — May I merge T-1?"
st "build T-1" "$JT"
tr_text "May I merge T-1? I will wait."
st "build T-1" "$JT"
echo "--- an unlicensed stop and a consumed hop still let go"
tr_text "May I merge T-1?"
printf '%s\n' "100 claim T-1" > "$D/last-event"; st "build T-1" "$JT"
printf '%s\n' "100 done T-1" > "$D/last-event"
rm -f "$D/hops"; cp "$D/last-event" "$D/hopped-event"
printf '%s' "$JT" | POLARIS_HANDOVER_NEXT="build T-1" bash "$HOOK" --test stop
echo "--- away too: the approval reason, not AWAY_SAY"
mkdir -p "$FIX/home/.claude/polaris/model-state"
printf '1700000000\n' > "$FIX/home/.claude/polaris/model-state/sa-sid.approved"
printf 'auto\n' > "$FIX/home/.claude/polaris/model-state/sa-sid.mode"
st "build T-1" "$JT"
echo "--- an armed away run: the approval reason, never take the recommended option (finding 4)"
mkdir -p "$P/.polaris/run"; printf '%s\nwalk-away\nreentries 0\n' "$(date +%s)" > "$P/.polaris/run/sa-sid.armed"
NB=',"background_tasks":[],"session_crons":[]'
AJ="{\"session_id\":\"sa-sid\",\"transcript_path\":\"$TR\",\"cwd\":\"$P\",\"permission_mode\":\"auto\",\"stop_hook_active\":false,\"hook_event_name\":\"Stop\"$NB}"
rm -f "$D/run-blocks"; st "build T-1" "$AJ"
rm -f "$D/run-blocks"; st "build T-1" "$AJ" ''
tr_text "Which colour do you prefer?"
rm -f "$D/run-blocks"; st "build T-1" "$AJ"
tr_text "May I merge T-1?"
rm -f "$D/run-blocks"; st "build T-1" "$AJ"; st "build T-1" "$AJ"; st "build T-1" "$AJ"
rm -f "$P/.polaris/run/sa-sid.armed" "$P/.polaris/run/stalled" "$D/run-blocks"
rm -rf "$FIX/home/.claude"
echo "--- the real output"
out="$(st "build T-1" "$JT" '')"; echo "$out"
echo "let through: $(printf '%s\n' "$out" | grep -c 'let through')"
tr_text "Which colour do you prefer?"
st "build T-1" "$J" ''
echo "--- the integrate hop's risk: high tail"
tr_text "done"
st "$(printf 'integrate\n   review/: T-1 T-2\n   risk: high, human approves: T-2')" "$J" ''
