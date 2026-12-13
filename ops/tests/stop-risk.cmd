# stop-risk — 7.4.0 one-decision § 5 (T-486): while the owner is away, the Stop hook's away step never
# tells the agent to pick an option for a closing RISK question (the pattern of
# ops/contracts/one-decision-amend-T-486.md § 1, case-insensitive, on the closing line). It gets the § 5
# park-it text instead (--test word block:risk) on EVERY stop, stop_hook_active included, exactly as
# block:away (amend-T-486 § 3; the harness cap is the backstop). In the armed rung a risk block counts
# in run-blocks like any block: the third identical one is allow:stalled and alerts the owner. An
# approval question keeps the approve-once § 6 amendment text; an ordinary question keeps today's text
# byte for byte; "here" keeps today's ladder. Both directions of the pattern and its known limits (§ 2)
# are pinned below. HERMETIC: the kit is INSTALLED into a mktemp fixture (as stop-away does).
KIT_DIR="$(pwd)/kit"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
R="$FIX/repo"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"; mkdir -p "$HOME"
unset POLARIS_SHA POLARIS_UPDATE_HINTS POLARIS_ROOT
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/seed.txt
  git add -A; git commit -qm init
  bash "$KIT_DIR/ops/install.sh" "$R"
  bash ops/polaris init-board
  printf 'handover: auto\nrun_max_tasks: 0\n' > ops/CONVENTIONS.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
HOOK="$R/ops/hooks/handover-hook.sh"
echo "installed: $([ -f "$HOOK" ] && echo yes || echo no)"
MS="$HOME/.claude/polaris/model-state"; TR="$FIX/tr/session.jsonl"; mkdir -p "$MS" "$FIX/tr"
printf '%s\n' 1700000000 > "$MS/aw.approved"
tr_text() { printf '{"type":"assistant","message":{"content":[{"type":"text","text":"%s"}]}}\n' "$1" > "$TR"; }
# $1 sid · $2 permission_mode · $3 stop_hook_active · $4 next line 1 · $5 = real for the output layer
stop() {
  local d="$R/.polaris/handover/$1" t='--test'
  mkdir -p "$d"; [ -f "$d/last-event" ] || printf '%s\n' "100 done T-1" > "$d/last-event"
  rm -f "$d/hops" "$d/hopped-event"
  [ "${5:-}" = real ] && t=''
  printf '{"session_id":"%s","transcript_path":"%s","cwd":"%s","permission_mode":"%s","stop_hook_active":%s,"hook_event_name":"Stop"}' \
    "$1" "$TR" "$R" "$2" "$3" | POLARIS_HANDOVER_NEXT="$4" bash "$HOOK" $t stop
}
# one closing text, judged away (stop_hook_active false), as "<word>  <text>"
q() { tr_text "$1"; printf '%-14s %s\n' "$(stop aw auto false "build T-1")" "$1"; }
echo "--- away: the card's three answers (stop_hook_active false, then true)"
tr_text "Should I drop the old table?"; stop aw auto false "build T-1"; stop aw auto true "build T-1"
tr_text "Which colour?";                stop aw auto false "build T-1"; stop aw auto true "build T-1"
tr_text "Shall I merge the branch?";    stop aw auto false "build T-1"; stop aw auto true "build T-1"
echo "hop consumed: $([ -f "$R/.polaris/handover/aw/hopped-event" ] && echo yes || echo no)"
echo "--- the risk pattern: risk questions it must catch"
q "Should I drop the old table?"
q "Should I delete the old table?"
q "Drop table users now?"
q "Drop the index?"
q "Deploy to prod?"
q "Is the auth check enough?"
q "Shall I authorize the app for the team?"
q "DELETE the cache folder?"
q "OK to add a new dependency for the parser?"
q "Shall I run the schema migration now?"
q "Ready to deploy to production?"
q "Can I rotate the API token?"
q "Publish the release notes?"
q "This deletes the old rows for good. Go ahead?"
q "Plan done.\\nShould I change the login page too?"
q "Which billing account gets the charge?"
q "Truncate the users table?"
q "Commit the .env file?"
q "Refund the customer?"
q "Enable SSO for the team?"
q "Go live now?"
q "Should I land T-5 on main?"
q "Push to main and ship it?"
echo "--- the risk pattern: ordinary questions it must not catch"
q "Which colour?"
q "Should I use tabs or spaces in the new file?"
q "Keep going with the next card?"
q "Do you prefer the short name or the long one?"
q "Put the button on the left or the right?"
q "Rename the helper to read_rows?"
q "Should the table have borders?"
q "Two columns or three?"
q "Reset the form after submit?"
q "Remove the tooltip?"
q "Which landing page hero?"
q "Is the relationship clear?"
echo "--- only the closing line is judged; a word inside a longer word is no match"
q "I will clear the old logs (a delete).\\nWhich colour?"
q "Keep the undeleted rows and the reauthored text?"
echo "--- amend-T-486: \"prod\" and \"auth\" are whole words (plus authent, authoriz), so these are ordinary"
q "Which product name do we show?"
q "WHICH PRODUCT NAME?"
q "Who is the author of this page?"
echo "--- amend-T-486 § 2, known limits: a risk word at a word start inside another word is caught (it parks, never picks)"
q "Should the dropdown close on click?"
q "Add a push notification?"
echo "--- amend-T-486 § 2, known misses on purpose: table, column, price, reset, remov are not risk words"
q "Rename the price column?"
echo "--- an approval question keeps its own text, whatever risk words it holds"
q "Shall I merge the branch?"
q "Do you want me to proceed?"
echo "--- unchanged: a stop mark, the run's end, here, a line over 200 KB"
tr_text "⛔ blocked — should I drop the old table?"; stop aw auto false "build T-1"
tr_text "Should I drop the old table?"; stop aw auto false "finish"
stop aw default false "build T-1"
stop aw default true "build T-1"
tr_text "$(head -c 205000 /dev/zero | tr '\0' a) Should I drop the old table?"; stop aw auto false "build T-1"
echo "--- the real output (ordinary ladder)"
tr_text "Should I drop the old table?"; stop aw auto false "build T-1" real
tr_text "Which colour?"; stop aw auto false "build T-1" real
tr_text "Shall I merge the branch?"; stop aw auto false "build T-1" real
# --- THE ARMED RUNG (walk-away § 4.2): <primary>/.polaris/run/aw.armed + away. The CLI is a stub that
#     records its arguments, so a stall's `notify-gate stall` would show as a call; it is polled.
RUN="$R/.polaris/run"; mkdir -p "$RUN"; STUB="$FIX/stub.sh"; CALLS="$FIX/stub.calls"
printf 'printf "%%s\\n" "$*" >> "%s"\n' "$CALLS" > "$STUB"
printf '%s\nwalk-away\nreentries 0\n' "$(date +%s)" > "$RUN/aw.armed"
NOBG=',"background_tasks":[],"session_crons":[]'
# $1 stop_hook_active · $2 next line 1 · $3 = real
rs() {
  local t='--test'; [ "${3:-}" = real ] && t=''
  printf '{"session_id":"aw","transcript_path":"%s","cwd":"%s","permission_mode":"auto","stop_hook_active":%s,"hook_event_name":"Stop"%s}' \
    "$TR" "$R" "$1" "$NOBG" | POLARIS_HANDOVER_NEXT="$2" POLARIS_HANDOVER_CLI="$STUB" bash "$HOOK" $t stop
}
calls() { local i=0; while [ "$i" -lt 20 ] && [ ! -s "$CALLS" ]; do sleep 0.1; i=$((i + 1)); done
  printf 'stub calls: %s\n' "$(grep -c . "$CALLS" 2>/dev/null || echo 0)"; }
rb() { echo "run-blocks: $(cut -f2- "$R/.polaris/handover/aw/run-blocks" 2>/dev/null | tr '\t' '|')"; }
echo "--- armed + away: a risk question blocks with the park-it text and counts; the third identical block stalls and alerts"
rm -f "$R/.polaris/handover/aw/run-blocks" "$RUN/stalled" "$CALLS"
tr_text "Should I drop the old table?"
rs false "build T-1"; rb; rs true "build T-1"; rb
echo "stalled before the third: $([ -f "$RUN/stalled" ] && echo yes || echo no)"
rs true "build T-1"
echo "stalled: $([ -f "$RUN/stalled" ] && echo yes || echo no) · $(cut -f2 "$RUN/stalled")"; rb; calls
echo "--- armed + away: an ordinary question and an approval question keep today's rung and count"
rm -f "$R/.polaris/handover/aw/run-blocks"
tr_text "Which colour?"; rs false "build T-1"
tr_text "Shall I merge the branch?"; rs false "build T-1"
tr_text "Should I drop the old table?"; rs false "build T-1"
rb
echo "--- armed + away, a risk question with: wait (a real wait lets go), finish (blocks), the review route, own review"
rm -f "$R/.polaris/handover/aw/run-blocks"
tr_text "Should I drop the old table?"
rs false "wait"
rs false "finish"
rm -f "$R/.polaris/handover/aw/run-blocks"
rs false "review T-7" real
echo "being-reviewed mark: $([ -f "$R/.polaris/reviewing/T-7" ] && echo yes || echo no)"
mkdir -p "$R/.polaris/agents"; printf '1\taw\t-\tbuild\n' > "$R/.polaris/agents/T-8.tsv"
rs false "review T-8"
echo "--- the real output (armed)"
rm -f "$R/.polaris/handover/aw/run-blocks"
tr_text "Should I drop the old table?"; rs false "build T-1" real
tr_text "Which colour?"; rs false "build T-1" real
