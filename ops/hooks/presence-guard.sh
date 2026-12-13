#!/usr/bin/env bash
# POLARIS v6 — Claude Code hook: is the owner here, or did they approve the plan and leave?
#
# WHY THIS EXISTS
#   The owner's rule (plans/away.md): once a plan is approved and the chat runs in a hands-off mode,
#   they have left, and nothing may wait on them. Before this hook nothing knew which of the two
#   states a session was in, and the question tool was never intercepted, so a run could stop on
#   "approve this?" and sit idle for half an hour. This hook remembers the session's mode and whether
#   a plan was approved, and refuses AskUserQuestion while the owner is away, with a sentence telling
#   the model what to do instead. `bash ops/polaris presence` reads the same two files.
#
# THE CONTRACT — ops/contracts/away.md § 0–2
#   Registered three times by .claude/settings.json: PreToolUse (AskUserQuestion|Bash|PowerShell),
#   PostToolUse (ExitPlanMode) and UserPromptSubmit. State lives beside model-guard.sh's:
#     $HOME/.claude/polaris/model-state/<sid>.mode      the last permission_mode seen (written on change)
#     $HOME/.claude/polaris/model-state/<sid>.approved  line 1: epoch of the approval · lines 2+: slugs
#   away ⇔ <sid> valid AND the mode is auto | bypassPermissions | dontAsk (never-stall § 11.1: auto
#   mode alone counts as away). Every other case is here, and here means no output at all.
#   never-stall § 11.2: in auto mode with no approval, the first `ops/polaris new|claim|begin` writes
#   <sid>.approved = `<epoch> auto` and arms the run, so the run's own cards are bound to it.
#   walk-away § 1, § 4.1, § 4.4: an approval also ARMS the run — <primary>/.polaris/run/<sid>.armed
#   (epoch · the slugs · `reentries 0`), written only when absent, only where the cwd holds a board,
#   removed when the mode turns to plan; `reentry: desktop` lets a `POLARIS re-entry:` prompt inherit it.
#
# FAIL-OPEN, AND FAST
#   Any parse miss, unset HOME, bad <sid> or unreadable file ⇒ no output, exit 0. Never non-zero,
#   never stderr. Builtins and one small read on the common path; a fork only on a state change
#   (mkdir -p on a first write, date on an approval write where bash has no EPOCHSECONDS, rm when a
#   new plan is being drafted).
#
#   --test as $1: print ONE word instead (deny:away · deny:away-risk · allow:here · allow:not-question
#   · allow:error) after the SAME state writes.
#
# ONE-DECISION — ops/contracts/one-decision.md § 0, § 5, § 7 (7.4.0)
#   <sid>.transcript  one line: this chat's transcript path, the ONLY place `defer --answer` learns it.
#     Written from a main-session payload only (no "agent_id" anywhere in it, transcript_path from the
#     payload head, last component <sid>.jsonl); any other payload writes nothing and never moves it.
#     Nothing here ever writes an approval because of what a prompt says.
#   While away, a question whose text, or one of whose options' label or description, matches the § 5
#     risk pattern is refused with PG_RISK, never PG_SAY: the agent parks it as a decision instead of
#     picking an option. A payload the hook cannot judge (sed or grep missing or failing) parks too.
#   Every pass over the whole payload is linear: one regex match, or (the risk check, while away
#   only) one sed and one grep in a pipe; no bash pattern substitution or #/% cut is added on it.

PG_SAY='The owner approved the plan and left. Do not ask. Take the recommended option and write it down as an assumed: line; if there is no safe default, park that one piece and finish the rest.'
# § 5's risk words: the FINAL pattern of ops/contracts/one-decision-amend-T-486.md § 1, verbatim
# (shared with handover-hook.sh, so both hooks judge a question the same way); deliberately not in it:
# table, column, price, reset, remov. The contract's leading (^|[^a-z]) is supplied in section 3, where
# this is matched case-insensitive in a question, label or description text; plain ERE, no \b.
PG_RISK_W='(merge|approv|schema|migrat|delet|drop|wipe|truncat|purg|erase|overwrit|rm -rf|database|not null|dependenc|secret|password|token|credential|\.env|api.?key|ssh|private key|production|prod([^a-z]|$)|deploy|publish|release|go live|ship([^a-z]|$)|land([^a-z]|$)|push|force.push|payment|billing|money|refund|charg|invoice|subscri|permission|account|sign.?in|login|auth([^a-z]|$)|authent|authoriz|oauth|sso([^a-z]|$)|2fa|mfa([^a-z]|$))'
# § 5, exact — JSON-escaped here (\" for each "), because it is printed inside a JSON string as is.
PG_RISK='The owner is away and this is a risk question: do not pick an option yourself and do not write an assumed: line for it. Park it as a decision: bash ops/polaris defer --ask -m \"<the question>\" --option <key>=<text> (2 to 5 options), set aside what depends on it, and finish the rest. The owner answers by typing in this chat; the close lists it.'

pg_end() { # pg_end <word> — the test word under --test (into HOUT), otherwise nothing; its caller returns 0
  [ -n "$PG_TEST" ] && printf -v HOUT '%s\n' "$1"
  return 0
}

# The primary (walk-away § 1): the payload's cwd when it holds a board — a worktree cwd names its
# primary fork-free. The cwd arrives JSON-escaped (C:\\Users\\…), so \ → / and the doubled / folds.
_pg_primary() {
  local c='' s='//' re='"cwd": *"([^"]*)"'
  [ -n "$PG_P" ] && return 0
  [[ $PG_H =~ $re ]] && c="${BASH_REMATCH[1]}"
  c="${c//\\//}"; c="${c//$s//}"
  case "$c" in */.polaris/wt/*) c="${c%%/.polaris/wt/*}";; esac
  [ -n "$c" ] && [ -d "$c/ops/board" ] && PG_P="$c"
  [ -n "$PG_P" ]
}
_pg_cfg() { # one CONVENTIONS key of the primary: $1 key, $2 default -> REPLY. A fork, off the common path.
  # A blank or missing repo line falls back to this computer's preferences (machine-prefs § 4).
  local f="$PG_P/ops/CONVENTIONS.md" m="${POLARIS_PREFS-${CLAUDE_CONFIG_DIR:-${HOME:-.}/.claude}/polaris/preferences}" v
  REPLY="$2"
  if [ -f "$f" ]; then
    v="$(sed -n "s/^$1:[[:space:]]*\([^#]*\).*\$/\1/p" "$f" 2>/dev/null | head -1)"
    v="${v%"${v##*[![:space:]]}"}"
    [ -n "$v" ] && { REPLY="$v"; return 0; }
  fi
  [ -n "$m" ] && [ -f "$m" ] || return 0
  v="$(sed -n "s/^$1:[[:space:]]*\([^#[:space:]][^#]*\).*\$/\1/p" "$m" 2>/dev/null | head -1)"
  v="${v%"${v##*[![:space:]]}"}"
  [ -n "$v" ] && REPLY="$v"
  return 0
}
_pg_arm() { # <primary>/.polaris/run/<sid>.armed, only when absent: epoch · the approval's slugs · reentries 0
  local a l n=0 sl='' e
  _pg_primary || return 0
  a="$PG_P/.polaris/run/$PG_SID.armed"
  [ -f "$a" ] && return 0
  e="${EPOCHSECONDS:-$(date +%s 2>/dev/null)}"
  case "$e" in ''|*[!0-9]*) return 0;; esac
  if [ -f "$PG_F.approved" ]; then
    { while IFS= read -r l || [ -n "$l" ]; do
        n=$((n + 1)); [ "$n" -ge 2 ] || continue
        l="${l%$'\r'}"; [ -n "$l" ] && sl="${sl:+$sl }$l"
      done < "$PG_F.approved"; } 2>/dev/null
  fi
  [ -d "${a%/*}" ] || mkdir -p "${a%/*}" 2>/dev/null
  { printf '%s\n%s\nreentries 0\n' "$e" "$sl" > "$a"; } 2>/dev/null
  return 0
}
pg_approve() { # line 1 of <sid>.approved, only when absent: an approval on record keeps its epoch + slugs
  if [ ! -f "$PG_F.approved" ]; then
    [ -d "${PG_F%/*}" ] || mkdir -p "${PG_F%/*}" 2>/dev/null
    { printf '%s\n' "${EPOCHSECONDS:-$(date +%s 2>/dev/null)}" > "$PG_F.approved"; } 2>/dev/null
  fi
  _pg_arm                                     # the approval ARMS the run (walk-away § 4.1)
  return 0
}
# Desktop re-entry (walk-away § 4.4, opt-in `reentry: desktop`): a fresh session whose prompt opens
# with the fixed prefix inherits the newest armed run's approval — within reentry_hours, under
# reentry_max. Writes <sid>.approved (now · the armed slugs) and nothing else; any doubt → nothing.
_pg_reenter() {
  local f e best='' be=0 l='' sl='' r='' now h mx
  [ -f "$PG_F.approved" ] && return 0
  _pg_primary || return 0
  _pg_cfg reentry session; [ "$REPLY" = desktop ] || return 0
  for f in "$PG_P"/.polaris/run/*.armed; do
    [ -f "$f" ] || continue
    e=''; { IFS= read -r e < "$f"; } 2>/dev/null; e="${e%$'\r'}"
    case "$e" in ''|*[!0-9]*) continue;; esac
    [ "$e" -gt "$be" ] && { be="$e"; best="$f"; }
  done
  [ -n "$best" ] || return 0
  _pg_cfg reentry_hours 12; h="$REPLY"; case "$h" in ''|*[!0-9]*) h=12;; esac
  _pg_cfg reentry_max 3; mx="$REPLY"; case "$mx" in ''|*[!0-9]*) mx=3;; esac
  now="${EPOCHSECONDS:-$(date +%s 2>/dev/null)}"; case "$now" in ''|*[!0-9]*) return 0;; esac
  [ $((now - be)) -le $((h * 3600)) ] || return 0
  { IFS= read -r l; IFS= read -r sl; IFS= read -r r; } < "$best" 2>/dev/null
  sl="${sl%$'\r'}"; r="${r%$'\r'}"; r="${r#reentries }"
  case "$r" in ''|*[!0-9]*) return 0;; esac
  [ "$r" -lt "$mx" ] || return 0
  [ -d "${PG_F%/*}" ] || mkdir -p "${PG_F%/*}" 2>/dev/null
  { printf '%s\n' "$now" > "$PG_F.approved"; [ -n "$sl" ] && printf '%s\n' $sl >> "$PG_F.approved"; } 2>/dev/null
  return 0
}

# _pg_board_verb — rc 0 when tool_input.command runs ops/polaris new | claim | begin, after leading
# blanks and at most one `cd <word> && ` (never-stall § 11.2). Builtins only; any doubt → rc 1.
_pg_board_verb() {
  local c='' re='"command": *"([^"]*)"' w
  [[ ${IN#*\"tool_input\"} =~ $re ]] && c="${BASH_REMATCH[1]}"
  c="${c#"${c%%[![:space:]]*}"}"
  case "$c" in
    'cd '*) c="${c#cd}"; c="${c#"${c%%[![:blank:]]*}"}"; w="${c%%[[:space:]]*}"; c="${c#"$w"}"
            c="${c#"${c%%[![:blank:]]*}"}"
            case "$c" in '&& '*) c="${c#&&}"; c="${c#"${c%%[![:blank:]]*}"}";; *) return 1;; esac;;
  esac
  case "$c" in 'bash '*) c="${c#bash }"; c="${c#"${c%%[![:blank:]]*}"}";; esac
  case "$c" in ./*) c="${c#./}";; esac
  case "$c" in
    'ops/polaris new'|'ops/polaris new '*|'ops/polaris claim'|'ops/polaris claim '*|'ops/polaris begin'|'ops/polaris begin '*) return 0;;
  esac
  return 1
}

_pg_run() {
# --- the hook JSON is in IN already (the standalone face below, or the dispatcher, read it) ---
[ -n "$IN" ] || { pg_end allow:error; return 0; }

# --- the top-level fields, from the HEAD of the payload (model-guard.sh's cut) -
PG_H="$IN"
case "$IN" in *'"tool_input":'*) PG_H="${IN%%\"tool_input\":*}";; esac
PG_EV=''; PG_SID=''; PG_TOOL=''; PG_MODE=''
pg_re='"hook_event_name": *"([^"]*)"'; [[ $PG_H =~ $pg_re ]] && PG_EV="${BASH_REMATCH[1]}"
pg_re='"session_id": *"([^"]*)"';      [[ $PG_H =~ $pg_re ]] && PG_SID="${BASH_REMATCH[1]}"
pg_re='"tool_name": *"([^"]*)"';       [[ $PG_H =~ $pg_re ]] && PG_TOOL="${BASH_REMATCH[1]}"
pg_re='"permission_mode": *"([^"]*)"'; [[ $PG_H =~ $pg_re ]] && PG_MODE="${BASH_REMATCH[1]}"
[ -n "$PG_EV" ] || { pg_end allow:error; return 0; }
# <session_id> names a file, so it must be a plain name: `/`, `\` or `..` in it → no state at all.
case "$PG_SID" in ''|*[!A-Za-z0-9_-]*) pg_end allow:error; return 0;; esac
[ -n "${CLAUDE_CONFIG_DIR:-${HOME:-}}" ] || { pg_end allow:error; return 0; }
case "$PG_MODE" in *[!A-Za-z]*) PG_MODE='';; esac
PG_F="${CLAUDE_CONFIG_DIR:-${HOME:-.}/.claude}/polaris/model-state/$PG_SID"
PG_P=''

# --- 0. the transcript pointer (one-decision § 0, § 7): <sid>.transcript, one line, written the way
#     <sid>.mode is (only on change); no verdict. Main session only: a payload that does not open with {
#     and close with } (cut short), or with "agent_id" anywhere in it (a subagent's) → nothing. The path
#     comes from the payload HEAD (never tool_input), JSON-escaped: each \\ folds to / (as the cwd does);
#     any other escape, a `..` path component, a control character, a relative path, over 4096 characters, or a last
#     component other than <sid>.jsonl → nothing, and a pointer already there is left as it was.
#     Inline, not a helper: the four guards' function set is pinned (hook-dispatch § d).
PG_T=''
pg_re='"agent_id"'
if [[ $IN =~ ^[[:space:]]*\{ ]] && [[ $IN =~ \}[[:space:]]*$ ]] && ! [[ $IN =~ $pg_re ]]; then
  pg_re='"transcript_path": *"([^"]*)"'; [[ $PG_H =~ $pg_re ]] && PG_T="${BASH_REMATCH[1]}"
fi
[ "${#PG_T}" -le 4096 ] || PG_T=''
PG_T="${PG_T//\\\\//}"                        # a bounded string (<= 4096), never the payload
case "$PG_T" in *\\*|*/../*|../*|*/..|..|*[[:cntrl:]]*) PG_T='';; esac   # `my..app` is a name, `/../` is not
case "$PG_T" in /*|[A-Za-z]:/*) ;; *) PG_T='';; esac
case "$PG_T" in */"$PG_SID.jsonl") ;; *) PG_T='';; esac
if [ -n "$PG_T" ]; then
  PG_WAS=''; { IFS= read -r PG_WAS < "$PG_F.transcript"; } 2>/dev/null
  if [ "$PG_T" != "${PG_WAS%$'\r'}" ]; then
    [ -d "${PG_F%/*}" ] || mkdir -p "${PG_F%/*}" 2>/dev/null
    { printf '%s\n' "$PG_T" > "$PG_F.transcript"; } 2>/dev/null
  fi
fi

# --- 1. record the mode; plan → other is an approval, plan itself drops the old one ---
PG_WAS=''
{ IFS= read -r PG_WAS < "$PG_F.mode"; } 2>/dev/null
PG_WAS="${PG_WAS%$'\r'}"
if [ -n "$PG_MODE" ]; then
  if [ "$PG_MODE" != "$PG_WAS" ]; then
    [ -d "${PG_F%/*}" ] || mkdir -p "${PG_F%/*}" 2>/dev/null
    { printf '%s\n' "$PG_MODE" > "$PG_F.mode"; } 2>/dev/null
  fi
  if [ "$PG_MODE" = plan ]; then
    [ -f "$PG_F.approved" ] && rm -f "$PG_F.approved" 2>/dev/null
    _pg_primary && [ -f "$PG_P/.polaris/run/$PG_SID.armed" ] && rm -f "$PG_P/.polaris/run/$PG_SID.armed" 2>/dev/null
  elif [ "$PG_WAS" = plan ]; then
    pg_approve
  fi
else
  PG_MODE="$PG_WAS"                          # no permission_mode in this payload → the recorded one
fi
pg_re='"prompt": *"POLARIS re-entry:'
[ "$PG_EV" = UserPromptSubmit ] && [[ $PG_H =~ $pg_re ]] && _pg_reenter

# --- 2. ExitPlanMode went through: that is the approval ----------------------
if [ "$PG_EV" = PostToolUse ] && [ "$PG_TOOL" = ExitPlanMode ]; then
  pg_approve
  pg_end allow:not-question; return 0
fi

# --- 3. the question tool, while the owner is away: refuse it, say what to do instead ---
if [ "$PG_EV" = PreToolUse ] && [ "$PG_TOOL" = AskUserQuestion ]; then
  case "$PG_MODE" in
    auto|bypassPermissions|dontAsk)             # never-stall § 11.1: auto mode alone counts as away
      # one-decision § 5 (amended, review round 1): a "question" text in tool_input, or an option's
      # "label" or "description" (never a "header"), matching the risk pattern, case-insensitive, gets
      # PG_RISK — never an option picked; one risky option makes the whole call a risk question. Linear,
      # and only here: tool_input is the payload past the head (a substring by length); ONE sed folds
      # every JSON escape (\" \\ \n \uXXXX …) to a space, so no quote is left inside a string and a raw
      # non-letter stays a non-letter; ONE grep -Eiq (no backtracking) runs the pattern from such a
      # text's opening quote to its closing one — the contract's (^|[^a-z]) is that opening quote or a
      # non-letter. grep 1 with sed 0 is "no risk"; any other status (sed or grep missing or failing)
      # cannot judge, and a question the hook cannot judge is parked as a risk question.
      printf '%s' "${IN:${#PG_H}}" | sed 's/\\./ /g' 2>/dev/null \
        | grep -Eiq "\"(question|label|description)\" *: *\"([^\"]*[^a-z\"])?$PG_RISK_W" 2>/dev/null
      pg_ps="${PIPESTATUS[1]}:${PIPESTATUS[2]}"
      if [ "$pg_ps" != 0:1 ]; then
        [ -n "$PG_TEST" ] && { pg_end deny:away-risk; return 0; }
        printf -v HOUT '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$PG_RISK"
        return 0
      fi
      [ -n "$PG_TEST" ] && { pg_end deny:away; return 0; }
      printf -v HOUT '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$PG_SAY"
      return 0;;
  esac
  pg_end allow:here; return 0
fi

# --- 3b. never-stall § 11.2: in auto mode with no approval, the run's first board mutation
#     (ops/polaris new | claim | begin) ARMS it — <sid>.approved = `<epoch> auto`, then _pg_arm —
#     so a run-created card is bound like an approved plan's. The verdict is unchanged.
if [ "$PG_EV" = PreToolUse ] && [ ! -f "$PG_F.approved" ]; then
  case "$PG_TOOL:$PG_MODE" in
    Bash:auto|Bash:bypassPermissions|Bash:dontAsk|PowerShell:auto|PowerShell:bypassPermissions|PowerShell:dontAsk)
      _pg_board_verb && _pg_primary && [ ! -f "$PG_P/.polaris/run/$PG_SID.armed" ] && {
        [ -d "${PG_F%/*}" ] || mkdir -p "${PG_F%/*}" 2>/dev/null
        { printf '%s auto\n' "${EPOCHSECONDS:-$(date +%s 2>/dev/null)}" > "$PG_F.approved"; } 2>/dev/null
        _pg_arm
      };;
  esac
fi

# --- 4. everything else: no opinion ------------------------------------------
pg_end allow:not-question; return 0
}

# --- the entry function (hook-dispatch.md § 1): IN in, HOUT/HERR/HRC out; never prints, exits or
# reads stdin. LC_ALL=C and nounset are put back exactly as found, so a sourced call leaves the caller as it was.
_pg_hook() {
  HOUT=''; HERR=''; HRC=0
  PG_OPT="$-"; set +u
  PG_LCS="${LC_ALL+x}"; PG_LCV="${LC_ALL-}"; export LC_ALL=C
  PG_TEST=''; [ "${1:-}" = --test ] && PG_TEST=1
  _pg_run "$@" || :
  if [ -n "$PG_LCS" ]; then LC_ALL="$PG_LCV"; else unset LC_ALL; fi
  case "$PG_OPT" in *u*) set -u;; esac
  return 0
}

# --- standalone face: executed, not sourced → exactly what the script always printed, and exit 0 ---
case "${BASH_SOURCE[0]}" in "$0") IN=''; IFS= read -r -d '' IN 2>/dev/null; _pg_hook "$@"; printf '%s' "$HOUT"; [ -z "$HERR" ] || printf '%s' "$HERR" >&2; exit "$HRC";; esac
