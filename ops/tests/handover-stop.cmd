# 7.4.0 faster-lanes: the sub-agent collect text names bg wait <job> with no --max (the call repeats its own wait)
# kit/ops/hooks/handover-hook.sh `stop` is the BACKSTOP (ops/contracts/role-handover.md): the loop
# itself lives in role prose, and this fires only for a model that completed a board task and
# stopped anyway. It is the one piece of POLARIS that can trap a chat: a rung that blocks where it
# should allow leaves the human staring at a session that will not end, and a rung that allows where
# it should block silently drops the hop. So every rung of the ladder is pinned here BY ITS WORD, in
# order, in both directions — each case clears the trigger above it, so the word that follows is the
# proof that the rung it just proved has released.
#
# `--test` prints the rung word instead of the output layer and performs the SAME state writes, so
# `hops` is assertable after a block. POLARIS_HANDOVER_NEXT replaces the `next` call for the rail
# cases (the verb ladder is a pure mapping and deserves no CLI startup); POLARIS_HANDOVER_CLI points
# the ONE un-stubbed case at the kit CLI, because the INSTALLED ops/polaris has no `next` until
# 6.2.0 is dogfooded. The fixture repo IS the primary — hh_primary calls any dir with an ops/board a
# primary, which is exactly what lets a mktemp dir stand in for one here.
KIT="$(pwd)/kit/ops/polaris"
HOOK="$(pwd)/kit/ops/hooks/handover-hook.sh"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
( set -e
  git init -q -b main "$FIX/repo" 2>/dev/null || { git init -q "$FIX/repo"; git -C "$FIX/repo" symbolic-ref HEAD refs/heads/main; }
  cd "$FIX/repo"
  git config user.email t@t; git config user.name t
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  git add -A; git commit -qm board
  printf '# fixture contract\n' > ops/contracts/fix.md
) >/dev/null 2>&1
P="$FIX/repo"; D="$P/.polaris/handover/hs-sid"; TR="$FIX/tr/session.jsonl"
mkdir -p "$D" "$FIX/tr"
export CLAUDE_CODE_SESSION_ID=hs-sid
conv() { # conv <handover> <run_max_tasks> — the two keys the ladder reads. init-board writes no
  # CONVENTIONS.md (cfg's defaults carry a fresh board), so this file is entirely ours and hh_cfg's
  # first-match-wins sed has exactly one candidate per key.
  printf 'handover: %s\nrun_max_tasks: %s\n' "$1" "$2" > "$P/ops/CONVENTIONS.md"
}
say_ev() { printf '%s\n' "$1" > "$D/last-event"; }
tr_text() { printf '{"type":"assistant","message":{"content":[{"type":"text","text":"%s"}]}}\n' "$1" > "$TR"; }
J="{\"session_id\":\"hs-sid\",\"transcript_path\":\"$TR\",\"cwd\":\"$P\",\"stop_hook_active\":false,\"hook_event_name\":\"Stop\"}"
JT="{\"session_id\":\"hs-sid\",\"transcript_path\":\"$TR\",\"cwd\":\"$P\",\"stop_hook_active\":true,\"hook_event_name\":\"Stop\"}"
hook() { printf '%s' "$J" | bash "$HOOK" --test stop; }
conv auto 0
tr_text "done"
# --- rung 1: ordinary Q&A never wrote a board event, so the ladder ends on pure builtins — no fork,
#     no interpreter, no ops/polaris. This is the rung that pays for all the others. -------------
hook
# --- rung 2: `handover: off` allows BEFORE any fork. The knob is the whole opt-out. ------------
say_ev "100 handoff T-HS1"
conv off 0
hook
# --- rung 3: only a COMPLETION licenses a hop — a claim is not one. ---------------------------
conv auto 0
say_ev "100 claim T-HS1"
hook
# --- rung 4: one event, one hop — by STRING EQUALITY of last-event and hopped-event, never a
#     timestamp comparison, so a clock that moves backwards can never buy a second hop. ---------
say_ev "100 done T-HS1"
# last-event is backdated ONCE here and never rewritten again, so the two mtime rungs below — a
# `finished` stamp newer than the event, a subagent transcript newer than the event — are decided by
# an ordering this file states outright instead of by a sleep racing the filesystem clock.
touch -t 202001010000 "$D/last-event"
printf '100 done T-HS1\n' > "$D/hopped-event"
hook
# --- rung 5: `finish` already ran and stamped the run closed; nothing left to hop into. --------
rm -f "$D/hopped-event"
: > "$D/finished"
hook
# --- rung 6: the harness itself has had enough consecutive blocks. Its cap outranks ours. ------
rm -f "$D/finished"
printf '%s' "$JT" | bash "$HOOK" --test stop
# --- rung 7: our own budget. run_max_tasks reached ⇒ allow, so a run ends where the human said. -
conv auto 2
printf '2\n' > "$D/hops"
hook
# --- rung 8: a subagent's completion lands in the PARENT's state dir, so without this rung a
#     conductor whose builders just handed off would be hopped into BUILDER itself. ------------
printf '1\n' > "$D/hops"
mkdir -p "$FIX/tr/hs-sid/subagents"; : > "$FIX/tr/hs-sid/subagents/x.jsonl"
hook
# --- rung 9: the session stopped to ASK. Hopping over a question is how a chat loses the answer. -
rm -rf "$FIX/tr/hs-sid"
tr_text "which one?"
hook
# --- rung 10: an own landing tail still running blocks to COLLECT it — and consumes nothing, so
#     the event is still there to license the real hop once the tail is in. --------------------
tr_text "done"
rm -f "$D/hops" "$D/hopped-event"
mkdir -p "$P/.polaris/bg/ship-T-HS1"; printf '%s\n' "$P" > "$P/.polaris/bg/ship-T-HS1/cwd"
hook
printf 'hops-after-collect: %s\n' "$(cat "$D/hops" 2>/dev/null || echo none)"
rm -rf "$P/.polaris/bg"
# --- the rails: line 1 of `next` maps to exactly one word, and the five blocking verbs are the
#     only five. An unknown first word is the fail-OPEN default — a router this hook cannot read
#     must never be able to trap the session. ------------------------------------------------
rail() { rm -f "$D/hops" "$D/hopped-event"
  printf '%s' "$J" | POLARIS_HANDOVER_NEXT="$1" bash "$HOOK" --test stop
}
rail "build T-HS1"
rail "integrate"
rail "promote"
rail "finish"
rail "tidy"
rail "wait"
rail "stop"
rail "resume T-HS1"
rail "banana"
# --- the writes land BEFORE the emit, so one event still buys exactly one hop even on a crash —
#     and re-running the same rail immediately falls to `allow:consumed`. --------------------
rail "finish"
printf 'hops-after-block: %s\n' "$(cat "$D/hops")"
printf 'hopped-event-matches-last: %s\n' "$(cmp -s "$D/hopped-event" "$D/last-event" && echo yes || echo no)"
hook
# --- tidy, the layout pass (save-hops.md § 2.2), is a FREE hop like plan work: past the run cap,
#     with a plan recorded, it still blocks — a cap never skips the pass the owner asked for — the
#     counter stays where it was, and the event is consumed all the same. Raw, no --test, so the
#     pinned reason ships verbatim with its hop number. A pending question lets it through exactly
#     like finish: the run's end is where a question belongs. -----------------------------------
conv auto 1
printf 'p\n' > "$D/plan"; printf '1\n' > "$D/hops"; rm -f "$D/hopped-event"
printf '%s' "$J" | POLARIS_HANDOVER_NEXT=tidy bash "$HOOK" stop
printf 'hops-after-tidy: %s · consumed: %s\n' "$(cat "$D/hops")" "$(cmp -s "$D/hopped-event" "$D/last-event" && echo yes || echo no)"
rm -f "$D/plan" "$D/hops" "$D/hopped-event"; conv auto 2
tr_text "which one?"
printf '%s' "$J" | POLARIS_HANDOVER_NEXT=tidy bash "$HOOK" --test stop
tr_text "done"
# --- ONE un-stubbed case: the hook really runs the router against the real board, and the verb it
#     reads back off disk is the verb it blocks with. ---------------------------------------
rm -f "$D/hops" "$D/hopped-event"
printf -- '---\nid: T-HS1\ntitle: fixture T-HS1\ntype: feature\npoints: 1\nwsjf: 5\nrisk: normal\nowner: null\nbranch: null\nstatus: ready\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/a.txt\nverify: []\n---\n' > "$P/ops/board/ready/T-HS1.md"
printf '%s' "$J" | POLARIS_HANDOVER_CLI="$KIT" bash "$HOOK" --test stop
# --- row 1a (role-handover.md v6), un-stubbed: landable review/ work while another lane still builds
#     under `landing: self` is `wait` off the real router, so the hook allows — never block:integrate,
#     which would make a conductor land cards its own lanes are about to land. -----------------
rm -f "$D/hops" "$D/hopped-event"
mv "$P/ops/board/ready/T-HS1.md" "$P/ops/board/review/T-HS1.md"
printf -- '---\nid: T-HS2\ntitle: fixture T-HS2\ntype: feature\npoints: 1\nwsjf: 5\nrisk: normal\nowner: null\nbranch: null\nstatus: active\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/b.txt\nverify: []\n---\n' > "$P/ops/board/active/T-HS2.md"
GC="$(cd "$P" && cd "$(git rev-parse --git-common-dir)" && pwd)"
mkdir -p "$GC/polaris-locks/T-HS2" "$GC/worktrees/T-HS2"
printf '%s\nsomeone\nT-HS2\nother-sid\n-\n' "$(date +%s)" > "$GC/polaris-locks/T-HS2/meta"
date +%s > "$GC/worktrees/T-HS2/polaris-beat"
printf '%s' "$J" | POLARIS_HANDOVER_CLI="$KIT" bash "$HOOK" --test stop
rm -rf "$GC/polaris-locks/T-HS2" "$GC/worktrees/T-HS2"; rm -f "$P/ops/board/active/T-HS2.md" "$P/ops/board/review/T-HS1.md"
# --- and ONE raw invocation, no --test: the shipped block shape, verbatim. A top-level `decision`
#     with a `reason` is what the harness reads for a Stop hook; stdout that does not start with `{`
#     is treated as plain text and the decision is silently dropped, so this is load-bearing bytes.
#     `finish` is the reason template that carries no machine-specific path. ------------------
rm -f "$D/hops" "$D/hopped-event"
printf '%s' "$J" | POLARIS_HANDOVER_NEXT=finish bash "$HOOK" stop
# --- the reason templates are pinned prose (contract § Reason templates). Counting the BUILDER one
#     catches a second copy drifting in beside the first — two templates, two behaviours. -------
printf 'pinned-reason-lines: %s\n' "$(grep -c 'You are a BUILDER (hop' "$HOOK")"
printf 'pinned-tidy-lines: %s\n' "$(grep -c 'You are TIDY (hop' "$HOOK")"
# --- walk-away § 4.2 (T-319): `substop` (SubagentStop) and `stopfail` (StopFailure), armed only. A
#     live job (this shell's own pid, no rc) under the subagent's cwd keeps the subagent from ending;
#     one under another cwd, a finished one, or no armed file is silent. No HOME read on these rungs.
SP() { printf '{"session_id":"hs-sid","transcript_path":"%s","cwd":"%s","hook_event_name":"%s","agent_id":"a1","agent_type":"general-purpose","stop_hook_active":false%s}' "$TR" "$1" "$2" "${3:-}"; }
J9="$P/.polaris/bg/ship-T-9"; mkdir -p "$J9"
printf '%s\n' "$P/.polaris/wt/T-9" > "$J9/cwd"; printf '%s\n' "$$" > "$J9/pid"
SP "$P/.polaris/wt/T-9" SubagentStop | bash "$HOOK" --test substop
SP "$P/.polaris/wt/T-9" StopFailure ',"error":"rate_limit","error_details":"429"' | bash "$HOOK" --test stopfail
printf 'stopfail.tsv: %s\n' "$([ -f "$P/.polaris/run/stopfail.tsv" ] && echo present || echo absent)"
mkdir -p "$P/.polaris/run"; printf '%s\nwalk-away\nreentries 0\n' "$(date +%s)" > "$P/.polaris/run/hs-sid.armed"
SP "$P/.polaris/wt/T-9" SubagentStop | bash "$HOOK" --test substop
SP "$P/.polaris/wt/T-8" SubagentStop | bash "$HOOK" --test substop
SP "$P/.polaris/wt/T-9" SubagentStop | bash "$HOOK" substop
printf '0\n' > "$J9/rc"
SP "$P/.polaris/wt/T-9" SubagentStop | bash "$HOOK" --test substop
SP "$P/.polaris/wt/T-9" StopFailure ',"error":"rate_limit","error_details":"429"' | bash "$HOOK" --test stopfail
SP "$P/.polaris/wt/T-9" StopFailure ',"error":"no such type!"' | bash "$HOOK" stopfail | wc -c | tr -d ' '
printf 'stopfail.tsv: %s\n' "$(sed 's/^[0-9][0-9]*\t/<epoch>|/' "$P/.polaris/run/stopfail.tsv" | tr '\n' ' ')"
# --- never-stall § 6.3 (T-360): THE SAFETY NET, first in Stop and SubagentStop, armed or not. A
#     background_tasks shell whose command is not `ops/polaris bg …` / `ops/polaris watch …` blocks ONCE
#     per task id (<state dir>/unwatched-<id>); the next stop for that id falls to today's verdict.
#     `next` says wait here, so "today's verdict" is allow:wait and the fall-through writes nothing.
rm -f "$P/.polaris/run/hs-sid.armed" "$D/hops" "$D/hopped-event"
BT() { printf '{"session_id":"hs-sid","transcript_path":"%s","cwd":"%s","stop_hook_active":false,"hook_event_name":"Stop"%s}' "$TR" "$P" "$1" \
  | POLARIS_HANDOVER_NEXT=wait bash "$HOOK" ${2---test} stop; }
sh1() { printf '{"id":"%s","type":"shell","status":"running","description":"%s","command":"%s"}' "$1" "$2" "$3"; }
echo "--- safety net: an unwatched shell blocks once, then falls through"
UW=",\"background_tasks\":[$(sh1 b7x 'npm test' 'npm test -- --watch=false')],\"session_crons\":[]"
BT "$UW"
printf 'state: %s\n' "$([ -f "$D/unwatched-b7x" ] && echo present || echo absent)"
BT "$UW"
echo "--- safety net: the exact line, raw (a fresh id)"
BT ",\"background_tasks\":[$(sh1 r2 'long build' 'make all')]" ''
echo "--- safety net: watched shells, other task types, empty and absent lists keep today's verdict"
BT ",\"background_tasks\":[$(sh1 w1 'ship' 'bash ops/polaris bg wait x --done')]"
BT ",\"background_tasks\":[$(sh1 w2 'tests' 'bash ops/polaris watch -- npm test')]"
BT ',"background_tasks":[{"id":"a1","type":"agent","status":"running","description":"helper"}]'
BT ',"background_tasks":[],"session_crons":[]'
BT ',"background_tasks": [ ],"session_crons":[]'
BT ''
echo "--- safety net: a watched entry first, braces and quotes inside strings, a key-named value"
BT ",\"background_tasks\":[$(sh1 w3 'ship' 'bash ops/polaris bg wait y'),{\"description\":\"id\",\"id\":\"q9\",\"type\":\"shell\",\"command\":\"node -e \\\"x={a:[1]}\\\"\"}]" ''
printf 'state: %s\n' "$([ -f "$D/unwatched-q9" ] && echo present || echo absent)"
echo "--- safety net: SubagentStop with the field blocks once; without it, unchanged"
SP "$P/.polaris/wt/T-9" SubagentStop ",\"background_tasks\":[$(sh1 s1 'dev server' 'npm run dev')]" | bash "$HOOK" --test substop
SP "$P/.polaris/wt/T-9" SubagentStop ",\"background_tasks\":[$(sh1 s1 'dev server' 'npm run dev')]" | bash "$HOOK" --test substop
SP "$P/.polaris/wt/T-9" SubagentStop | bash "$HOOK" --test substop
SP "$P/.polaris/wt/T-9" SubagentStop ',"background_tasks":[]' | bash "$HOOK" --test substop
