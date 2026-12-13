#!/usr/bin/env bash
# POLARIS v7 — the review guard: a builder cannot record its own card's review verdict.
#
# WHY THIS EXISTS (ops/contracts/review-gate.md § 12, ops/contracts/review-gate-amend-T-452.md, and
#   review-gate-amend-T-492.md: a verdict write and an override are read ANYWHERE in the call, whole)
#   A risk: high card lands only after a SEPARATE reviewer records a clean round (`audit <ID> --review`).
#   The CLI refuses a review from a feat/* branch or a task worktree, but a conductor's builder is a
#   subagent whose shell may sit in the primary checkout on the base branch, so that alone does not
#   stop it. Claude Code's hook input carries `agent_id` and `agent_type` for every call made inside a
#   subagent or teammate, and neither in the main session. So this guard keeps a builder record
#   (<primary>/.polaris/agents/<ID>.tsv: who claimed, resumed, began, handed off or wrapped each card)
#   and, on a verdict write, refuses a caller that is in it, a subagent that is not a polaris-reviewer,
#   and a main session whose latest message was relayed. It also keeps the builder record and the
#   presence hook's approval mark out of reach of a tool call, and refuses ops/polaris run under an
#   overridden session id or config folder.
#
# WHERE IT RUNS — checkout-guard.sh's `_cg_hook` sources this file and calls `_rv_guard` first, so
#   per-project installs (checkout-guard.sh as a hook) and joined installs (dispatch.sh folds
#   `_cg_hook`) both get it.
#
# FAIL OPEN, EXCEPT ONE CASE — any internal doubt is silence, EXCEPT once a command is recognised as a
#   verdict write: from then on, every failure to prove the caller separate is a deny (§ 12.1).
#
# SPEED — builtins only, and LINEAR: every whole-line operation is a regex match, an IFS split or a
#   printf, never a `${s#*x}` / `${s%%x*}` / `${s//x/y}` over the line (bash makes those quadratic).
#   Loops over words or path parts stop at RV_WMAX; past it the content tests decide, never a skip.
#   A record write may fork one `mkdir` (first time) and, on bash 3.2, one `date`; a verdict write by
#   a main session forks one tail | grep pipeline over its transcript. Nothing else forks.
#
#   SECOND JOB (§ 13.1) — `_rv_sched`: a scheduling tool (ScheduleWakeup, CronCreate, any tool whose name
#   holds schedul / cron / wakeup) may not schedule a go word, so an agent cannot schedule `yes` and have
#   it read as the owner's typed go. Per-project: its own PreToolUse entry in .claude/settings.json;
#   joined installs: dispatch.sh routes those tool names here.
#
#   review-guard.sh            stand-alone: stdin = the PreToolUse hook JSON, the § 12 verdict check
#   review-guard.sh schedule   stand-alone: the § 13.1 scheduled go-word check

RV_NL=$'\n'
RV_UC=ABCDEFGHIJKLMNOPQRSTUVWXYZ
RV_LC=abcdefghijklmnopqrstuvwxyz
RV_WMAX=20000
RV_IDRE='^[A-Za-z][A-Za-z0-9]*-[0-9]+$'
RV_NB='[^A-Za-z0-9_-]'                       # a word boundary for the content tests
RV_SEP='[[:space:];&|()<>`]'                 # amend-T-492 § 1: what ends a word
# Case-blind by spelling both cases out in brackets: no test below relies on nocasematch (bash 3.2's
# =~ may ignore it). RV_PW = a word ending in polaris; RV_ENVN = the five session names.
RV_PW='[Pp][Oo][Ll][Aa][Rr][Ii][Ss]'
RV_ENVN='([Cc][Ll][Aa][Uu][Dd][Ee]_[Cc][Oo][Dd][Ee]_[Ss][Ee][Ss][Ss][Ii][Oo][Nn]_[Ii][Dd]|[Cc][Ll][Aa][Uu][Dd][Ee]_[Cc][Oo][Nn][Ff][Ii][Gg]_[Dd][Ii][Rr]|[Pp][Oo][Ll][Aa][Rr][Ii][Ss]_[Hh][Oo][Mm][Ee]|[Pp][Oo][Ll][Aa][Rr][Ii][Ss]_[Mm][Aa][Rr][Kk]_[Ff][Rr][Ee][Ss][Hh]_[Ss]|[Hh][Oo][Mm][Ee])'
RV_NI='[^A-Za-z0-9_]'                        # not an identifier character

# _rv_esc <text> — REPLY = <text> safe inside a JSON string (short text only: the deny lines).
_rv_esc() {
  REPLY="${1//\\/\\\\}"; REPLY="${REPLY//\"/\\\"}"; REPLY="${REPLY//$RV_NL/ }"
}

# _rv_deny <line> — the refusal: the PreToolUse deny object in HOUT, the same line on stderr (HERR).
_rv_deny() {
  _rv_esc "$1"
  printf -v HOUT '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$REPLY"
  HERR="$1$RV_NL"; HRC=0
}

# _rv_tr <chars> <char or ''> <text> — REPLY = <text> with every one of <chars> replaced by <char>
# ('' deletes it). One IFS split and one join: linear. <chars> must not hold blanks.
_rv_tr() {
  local s="x${3}x" r="$2" IFS="$1" g=0
  case "$-" in *f*) g=1;; esac
  set -f
  set -- $s
  [ "$g" = 1 ] || set +f
  IFS="$r"; REPLY="$*"
  REPLY="${REPLY#x}"; REPLY="${REPLY%x}"
}

# _rv_lc <text> — REPLY = <text> lowercased (ASCII); over 96 characters it comes back unchanged.
_rv_lc() {
  local p="$1" l='' c t i=0
  REPLY="$p"; [ "${#p}" -le 96 ] || return 0
  while [ "$i" -lt "${#p}" ]; do
    c="${p:i:1}"
    case "$c" in [A-Z]) t="${RV_UC%%"$c"*}"; c="${RV_LC:${#t}:1}";; esac
    l="$l$c"; i=$((i + 1))
  done
  REPLY="$l"
}

# _rv_fv <key> — REPLY = the payload's short string field, decoded, TAB/CR/LF dropped; `-` when absent
# or empty (an absent agent_id stays `-`; present but empty becomes $2). A key in quotes followed by a
# colon cannot occur inside a JSON string (its quotes would be escaped), so this reads real keys only.
_rv_fv() {
  case "$IN" in *"\"$1\""*) ;; *) REPLY=-; return 0;; esac
  local re="\"$1\"[[:space:]]*:[[:space:]]*\"(([^\"\\\\]|\\\\.)*)\""
  if [[ $IN =~ $re ]]; then
    printf -v REPLY '%b' "${BASH_REMATCH[1]}"
    REPLY="${REPLY//\\\"/\"}"; REPLY="${REPLY//	/}"; REPLY="${REPLY//$'\r'/}"; REPLY="${REPLY//$RV_NL/}"
    [ -n "$REPLY" ] || REPLY="${2:--}"
  else
    REPLY=-
  fi
}

# _rv_cmdraw — REPLY = the raw (still JSON-escaped) text of tool_input.command; rc 1 when there is
# none. The key is found by one regex; the value is cut at its first unescaped quote by walking the
# quote-split fields (a field ending in an odd run of backslashes ends in an escaped quote). Past
# 4096 escaped quotes, or a run of over 64 backslashes, REPLY is the whole rest of the payload: the
# content tests then read more, never less (RV_LONG=1).
_rv_cmdraw() {
  local re L rest k=0 n f g=0 b
  local -a FS
  RV_LONG=0
  case "$-" in *f*) g=1;; esac
  set -f
  local IFS='"'
  FS=( x${IN}x )
  [ "$g" = 1 ] || set +f
  n=${#FS[@]}
  # the key: a field that is exactly `command`, followed by a field that is only a colon (a string
  # value that merely reads "command" is followed by , or }; one with escaped quotes splits elsewhere)
  L=-1; k=1
  while [ "$k" -lt "$n" ] && [ "$k" -le 400 ]; do
    if [ "${FS[k]}" = command ]; then
      case "${FS[k+1]:-}" in *[![:space:]:]*) ;; *:*) L=$((k + 2)); break;; esac
    fi
    k=$((k + 1))
  done
  if [ "$L" -lt 0 ]; then
    re='^(.*)"command"[[:space:]]*:[[:space:]]*"'
    [[ $IN =~ $re ]] || return 1
    L=${#BASH_REMATCH[0]}; rest="${IN:L}"
    set -f; FS=( ${rest}x ); [ "$g" = 1 ] || set +f
    n=${#FS[@]}; L=0
  fi
  FS=( "${FS[@]:L}" ); n=${#FS[@]}; FS[0]="x${FS[0]}"
  [ "$n" -gt 0 ] || return 1
  k=0
  while [ "$k" -lt "$n" ]; do
    f="${FS[k]}"
    case "$f" in *\\) ;; *) break;; esac
    b=0
    while : ; do
      case "$f" in *\\) f="${f%\\}"; b=$((b + 1));; *) break;; esac
      [ "$b" -le 64 ] || { RV_LONG=1; break; }
    done
    [ "$RV_LONG" = 1 ] && break
    [ $((b % 2)) = 1 ] || break
    k=$((k + 1))
    [ "$k" -le 4096 ] || { RV_LONG=1; break; }
  done
  if [ "$RV_LONG" = 1 ]; then REPLY="${FS[*]}"; REPLY="${REPLY#x}"; REPLY="${REPLY%x}"; return 0; fi
  REPLY="${FS[*]:0:k+1}"; REPLY="${REPLY#x}"
  [ "$k" -lt $((n - 1)) ] || REPLY="${REPLY%x}"
  return 0
}

# _rv_dec <raw> — REPLY = a JSON string body decoded: printf %b does \n \t \\ \uXXXX but leaves \"
# alone, so every `"` (always escaped inside the body) first becomes the octal escape \042. One IFS
# split and one printf over the fields: linear.
_rv_dec() {
  local g=0 r
  local -a F
  case "$1" in
    *'"'*)
      case "$-" in *f*) g=1;; esac
      set -f
      local IFS='"'
      F=( x${1}x )
      [ "$g" = 1 ] || set +f
      printf -v r '%s042' "${F[@]}"; r="${r%042}"; r="${r#x}"; r="${r%x}";;
    *) r="$1";;
  esac
  printf -v REPLY '%b' "$r"
}

# _rv_primary <cwd> — RV_PRI = the project root: a .polaris/wt/<X> cwd names its primary; else the
# harness's CLAUDE_PROJECT_DIR when it holds ops/polaris; else the nearest parent of cwd that does.
_rv_primary() {
  local d="${1//\\//}"
  RV_PRI=''
  case "$d" in */.polaris/wt/*) RV_PRI="${d%%/.polaris/wt/*}"; return 0;; esac
  if [ -n "${CLAUDE_PROJECT_DIR:-}" ]; then
    RV_PRI="${CLAUDE_PROJECT_DIR//\\//}"; RV_PRI="${RV_PRI%%/.polaris/wt/*}"; RV_PRI="${RV_PRI%/}"
    [ -f "$RV_PRI/ops/polaris" ] && return 0
    RV_PRI=''
  fi
  d="${d%/}"
  while [ -n "$d" ]; do
    if [ -f "$d/ops/polaris" ]; then RV_PRI="$d"; return 0; fi
    case "$d" in */*) d="${d%/*}";; *) return 1;; esac
  done
  return 1
}

# _rv_idok <word> — rc 0 when <word> may name a record file ([A-Za-z0-9._-]+, not . or ..).
_rv_idok() {
  case "$1" in ''|.|..|*[!A-Za-z0-9._-]*) return 1;; esac
  return 0
}

# _rv_epoch — REPLY = seconds since the epoch: a bash 5 variable, a bash 4.2 printf, else one `date`.
_rv_epoch() {
  REPLY="${EPOCHSECONDS:-}"
  if [ -z "$REPLY" ] && [ "${BASH_VERSINFO[0]:-3}" -ge 4 ]; then printf -v REPLY '%(%s)T' -1 2>/dev/null; fi
  if [ -z "$REPLY" ]; then REPLY="$(date +%s 2>/dev/null)"; fi
  case "$REPLY" in ''|*[!0-9]*) REPLY=0;; esac
}

# _rv_words <text> — RV_W = <text> split at blanks and shell operators (quotes already gone); linear.
_rv_words() {
  local g=0 IFS=$' \t\n;&|()<>`'
  case "$-" in *f*) g=1;; esac
  set -f
  RV_W=( $1 )
  [ "$g" = 1 ] || set +f
}

# _rv_record — amend-T-452 § 3: one row per card a builder verb names, before the command runs. Verbs
# claim, resume, begin, handoff, wrap only; the card from an explicit ID after the verb, else the
# worktree folder (the payload cwd, or a .polaris/wt/<ID> the command names). Whoever runs the verb is
# recorded, a polaris-reviewer included (its type is the spawner's choice); pack and verify are not
# builder verbs. Read on the view where a backslash is a path separator. More rows only deny more.
_rv_record() {
  local ids=' ' i j n w v=claim re id d
  case "$RV_F" in *claim*|*resume*|*begin*|*handoff*|*wrap*) ;; *) return 0;; esac
  re="polaris[[:space:]]+(claim|resume|begin|handoff|wrap)"
  [[ $RV_F =~ $re ]] || return 0
  _rv_words "$RV_F"
  n=${#RV_W[@]}
  if [ "$n" -le "$RV_WMAX" ]; then
    i=0
    while [ "$i" -lt "$n" ]; do
      w="${RV_W[i]}"; i=$((i + 1))
      case "$w" in polaris|*/polaris) ;; *) continue;; esac
      v="${RV_W[i]:-}"
      case "$v" in claim|resume|begin|handoff|wrap) ;; *) continue;; esac
      j=$((i + 1))
      while [ "$j" -lt "$n" ] && [ "$j" -le $((i + 6)) ]; do
        w="${RV_W[j]}"; j=$((j + 1))
        case "$w" in polaris|*/polaris) break;; esac
        if [[ $w =~ $RV_IDRE ]]; then case "$ids" in *" $w "*) ;; *) ids="$ids$w ";; esac; fi
      done
    done
  else
    re="polaris[[:space:]]+(claim|resume|begin|handoff|wrap)[[:space:]]+([A-Za-z][A-Za-z0-9]*-[0-9]+)"
    [[ $RV_F =~ $re ]] && { v="${BASH_REMATCH[1]}"; ids="$ids${BASH_REMATCH[2]} "; }
    re="^.*polaris[[:space:]]+(claim|resume|begin|handoff|wrap)[[:space:]]+([A-Za-z][A-Za-z0-9]*-[0-9]+)"
    if [[ $RV_F =~ $re ]]; then v="${BASH_REMATCH[1]}"; case "$ids" in *" ${BASH_REMATCH[2]} "*) ;; *) ids="$ids${BASH_REMATCH[2]} ";; esac; fi
  fi
  if [ "$ids" = ' ' ]; then
    case "${RV_CWD//\\//}" in */.polaris/wt/*) id="${RV_CWD//\\//}"; id="${id##*/.polaris/wt/}"; id="${id%%/*}"; _rv_idok "$id" && ids="$ids$id ";; esac
    re='\.polaris/wt/([A-Za-z0-9._-]+)'
    if [[ $RV_F =~ $re ]]; then id="${BASH_REMATCH[1]}"; case "$ids" in *" $id "*) ;; *) _rv_idok "$id" && ids="$ids$id ";; esac; fi
    re='^.*\.polaris/wt/([A-Za-z0-9._-]+)'
    if [[ $RV_F =~ $re ]]; then id="${BASH_REMATCH[1]}"; case "$ids" in *" $id "*) ;; *) _rv_idok "$id" && ids="$ids$id ";; esac; fi
  fi
  [ "$ids" = ' ' ] && return 0
  d="$RV_PRI/.polaris/agents"
  if [ ! -d "$d" ]; then mkdir -p "$d" 2>/dev/null || return 0; fi
  _rv_epoch
  for id in $ids; do
    _rv_idok "$id" || continue
    { printf '%s\t%s\t%s\t%s\t%s\n' "$v" "$RV_SID" "$RV_AID" "$RV_ATYPE" "$REPLY" >> "$d/$id.tsv"; } 2>/dev/null
  done
  return 0
}

# _rv_relayed <transcript> — rc 0 when the latest typed user prompt starts with `<` (a relayed,
# teammate, channel or tool-wrapped message — approve-once § 7's test); rc 2 when the transcript cannot
# be read or holds no user prompt in its last 400 lines; rc 1 when the latest prompt was typed. One
# tail | grep pipeline keeps only the last user line: linear in the tail, nothing rescans it.
_rv_relayed() {
  local tp="${1//\\//}" line re c
  [ -n "$tp" ] && [ -r "$tp" ] || return 2
  line="$(tail -n 400 "$tp" 2>/dev/null | grep -F -e '"type":"user"' -e '"type": "user"' 2>/dev/null \
    | grep -v -F -e '"isMeta":true' -e '"isSidechain":true' -e '"type":"tool_result"' -e '"type": "tool_result"' 2>/dev/null \
    | tail -n 1)"
  [ -n "$line" ] || return 2
  re='"content":[[:space:]]*"(.{0,48})'
  if [[ $line =~ $re ]]; then
    c="${BASH_REMATCH[1]}"
  else
    re='"type":[[:space:]]*"text"[^}]*"text":[[:space:]]*"(.{0,48})'
    [[ $line =~ $re ]] || return 1
    c="${BASH_REMATCH[1]}"
  fi
  while : ; do
    case "$c" in
      [[:space:]]*) c="${c:1}";;
      '\n'*|'\t'*|'\r'*) c="${c:2}";;
      *) break;;
    esac
  done
  case "$c" in '<'*|'<'*|'<'*) return 0;; esac
  return 1
}

# _rv_verdict <ID> — amend-T-492 § 2: `?` is refused; with an id, § 12.3 rules 1-4, the first that
# matches denies. When the call also names --show, the refusal line gains the read-it-alone tail.
_rv_verdict() {
  local t
  _rv_verdict1 "$1"
  if [ -n "$HOUT" ] && [ "$RV_VSHOW" = 1 ]; then
    t="$1"; [ "$t" != '?' ] || t='<ID>'
    _rv_deny "${HERR%"$RV_NL"} — to read, run audit $t --review --show by itself"
  fi
  return 0
}
_rv_verdict1() {
  if [ "$1" = '?' ]; then
    _rv_deny "⛔ review refused: cannot tell which card this verdict is for — run one audit <ID> --review call by itself"
    return 0
  fi
  local id="$1" f line verb sid aid at ep rest rows=0 bad=0 mine=0 rr
  local r1="⛔ review refused: no builder record for $id (.polaris/agents/$id.tsv) — POLARIS cannot prove this caller did not build it. A card built under 7.4.0 hooks has one; for this card the owner decides: bash ops/polaris approve $id review -m \"<their words>\""
  if ! _rv_idok "$id" || [ -z "$RV_PRI" ] || [ "$RV_SID" = - ]; then _rv_deny "$r1"; return 0; fi
  f="$RV_PRI/.polaris/agents/$id.tsv"
  if [ ! -f "$f" ] || [ ! -r "$f" ]; then _rv_deny "$r1"; return 0; fi
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    [ -n "$line" ] || continue
    rest="$line	"
    verb="${rest%%	*}"; rest="${rest#*	}"
    sid="${rest%%	*}"; rest="${rest#*	}"
    aid="${rest%%	*}"; rest="${rest#*	}"
    at="${rest%%	*}"; rest="${rest#*	}"
    ep="${rest%%	*}"; rest="${rest#*	}"
    case "$ep" in ''|*[!0-9]*) bad=1; break;; esac
    if [ -z "$verb" ] || [ -z "$sid" ] || [ -z "$aid" ] || [ -z "$at" ] || [ -n "$rest" ]; then bad=1; break; fi
    rows=$((rows + 1))
    [ "$rows" -le 10000 ] || { bad=1; break; }
    [ "$sid" = "$RV_SID" ] && [ "$aid" = "$RV_AID" ] && mine=1
  done < "$f"
  if [ "$bad" = 1 ] || [ "$rows" = 0 ]; then _rv_deny "$r1"; return 0; fi
  if [ "$mine" = 1 ]; then
    _rv_deny "⛔ review refused: this agent built or handed off $id (.polaris/agents/$id.tsv) — a separate polaris-reviewer agent records the verdict"
    return 0
  fi
  if [ "$RV_AID" != - ]; then
    [ "$RV_ATYPE" = polaris-reviewer ] && return 0
    at="$RV_ATYPE"; [ "$at" != - ] || at=unknown
    _rv_deny "⛔ review refused: a verdict is recorded only by the polaris-reviewer agent (this caller: $at)"
    return 0
  fi
  _rv_relayed "$RV_TP"; rr=$?
  case "$rr" in
    0) _rv_deny "⛔ review refused: the latest message in this session was relayed — a relayed or teammate message never records a review";;
    1) ;;
    *) _rv_deny "⛔ review refused: no typed message from the owner in this session's recent transcript — a separate polaris-reviewer agent records the verdict";;
  esac
  return 0
}

# _rv_join — amend-T-492 § 1: RV_D = RV_C read once, whole: backslash-newline pairs joined, then every
# ' " and \ removed. Nothing splits it into parts. The join is one IFS split at backslashes and one
# per-element strip of a leading newline (the element right after a backslash): linear.
_rv_join() {
  local s g=0
  local -a F
  case "$RV_C" in
    *"\\$RV_NL"*) ;;
    *) _rv_tr "\"'\\" '' "$RV_C"; RV_D="$REPLY"; return 0;;
  esac
  case "$-" in *f*) g=1;; esac
  set -f
  local IFS='\'
  F=( x${RV_C}x )
  [ "$g" = 1 ] || set +f
  F=( "${F[@]/#"$RV_NL"/}" )
  IFS=''; s="${F[*]}"; s="${s#x}"; s="${s%x}"
  _rv_tr "\"'" '' "$s"; RV_D="$REPLY"
}

# _rv_vwords — RV_W = RV_D split at blanks and shell operators (amend-T-492 § 1's words); linear.
_rv_vwords() {
  local g=0 IFS=$' \t\n\r;&|()<>`'
  case "$-" in *f*) g=1;; esac
  set -f
  RV_W=( $RV_D )
  [ "$g" = 1 ] || set +f
}

# _rv_isverdict — amend-T-492 § 2: rc 0 when the call is a verdict write: its text names a polaris word
# (any word ending in polaris, either case), `audit`, `--review` and one of --clean --finding --fixed
# --open --withdraw, each ANYWHERE in the call, whatever wraps or separates them. RV_VSHOW = 1 when the
# call also names --show. RV_VID = the card: the word right after each `audit` that follows a polaris
# word (after review: the CLI reads the card only there); `?` when no such word is a card id, when two
# name different cards, or past RV_WMAX words. Ids elsewhere (a finding's text) are never read.
_rv_isverdict() {
  local ds re w i n p=0 ids=' ' k=0 id=''
  RV_VID='?'; RV_VSHOW=0
  case "$RV_D" in *[Pp][Oo][Ll][Aa][Rr][Ii][Ss]*) ;; *) return 1;; esac
  case "$RV_D" in *audit*) ;; *) return 1;; esac
  case "$RV_D" in *--review*) ;; *) return 1;; esac
  case "$RV_D" in *--clean*|*--finding*|*--fixed*|*--open*|*--withdraw*) ;; *) return 1;; esac
  ds=" $RV_D "
  re="$RV_PW$RV_SEP"; [[ $ds =~ $re ]] || return 1
  re="${RV_SEP}audit$RV_SEP"; [[ $ds =~ $re ]] || return 1
  re="${RV_SEP}--review($RV_SEP|=)"; [[ $ds =~ $re ]] || return 1
  re="${RV_SEP}--(clean|finding|fixed|open|withdraw)($RV_SEP|=)"; [[ $ds =~ $re ]] || return 1
  re="${RV_SEP}--show($RV_SEP|=)"; [[ $ds =~ $re ]] && RV_VSHOW=1
  _rv_vwords
  n=${#RV_W[@]}
  [ "$n" -le "$RV_WMAX" ] || return 0
  i=0
  while [ "$i" -lt "$n" ]; do
    w="${RV_W[i]}"; i=$((i + 1))
    case "$w" in *[Pp][Oo][Ll][Aa][Rr][Ii][Ss]) p=1; continue;; esac
    [ "$p" = 1 ] && [ "$w" = audit ] || continue
    w="${RV_W[i]:-}"
    [[ $w =~ $RV_IDRE ]] || continue
    case "$ids" in *" $w "*) ;; *) ids="$ids$w "; k=$((k + 1)); id="$w";; esac
  done
  [ "$k" = 1 ] && _rv_idok "$id" && RV_VID="$id"
  return 0
}

# _rv_comp <part> — rc 0 when one path part may be the literal name in RV_NAME: equal, or a glob or
# brace form with four or more literal characters that could expand to it. The caller has nocasematch
# on, so both compare ignoring case.
_rv_comp() {
  local c="$1" g lit
  [ "${#c}" -le 96 ] || return 1
  [[ $c == "$RV_NAME" ]] && return 0
  case "$c" in *[\*\?\[\{]*) ;; *) return 1;; esac
  lit="${c//[\*\?\[\]\{\},]/}"
  [ "${#lit}" -ge 4 ] || return 1
  g="$c"
  while : ; do
    case "$g" in *\{*\}*) g="${g%%\{*}*${g#*\}}";; *) break;; esac
  done
  [[ $RV_NAME == $g ]]
}

# _rv_inpath <path> — rc 0 when <path> (relative paths read against RV_BASE) is the builder-record
# folder (<x>/.polaris/agents) or the presence state folder (<x>/model-state), or lies inside one;
# RV_HIT = agents | model. `.` and `..` parts are resolved; `$VAR` parts are opaque. nocasematch on.
_rv_inpath() {
  local p="$1" c prev='' k=0 g=0
  local -a P S
  [ -n "$p" ] || return 1
  case "$p" in /*|'~'*|[A-Za-z]:*) ;; *) [ -n "$RV_BASE" ] && p="$RV_BASE/$p";; esac
  case "$-" in *f*) g=1;; esac
  set -f
  local IFS=/
  P=( $p )
  [ "$g" = 1 ] || set +f
  for c in "${P[@]}"; do
    k=$((k + 1)); [ "$k" -le 256 ] || return 1
    case "$c" in ''|.) continue;; ..) [ "${#S[@]}" -gt 0 ] && unset "S[$((${#S[@]} - 1))]"; continue;; esac
    S[${#S[@]}]="$c"
  done
  for c in "${S[@]}"; do
    RV_NAME=model-state
    if _rv_comp "$c"; then RV_HIT=model; return 0; fi
    if [ "$c" = '*' ] && [[ $prev == polaris ]]; then RV_HIT=model; return 0; fi
    if [ -n "$prev" ]; then
      RV_NAME=.polaris
      if _rv_comp "$prev"; then
        RV_NAME=agents
        if [ "$c" = '*' ] || _rv_comp "$c"; then RV_HIT=agents; return 0; fi
      fi
    fi
    prev="$c"
  done
  return 1
}

# _rv_arg <word> — rc 0 when a write target hits a folder. Only a word that names either folder or
# holds a glob is resolved (that is the cost); any other relative word is resolved only when the
# current base (cwd, then each cd) lies inside a folder, and hits only when the RESOLVED path is still
# inside one (amend-T-492 § 4: `cd .polaris/agents && cat T-1.tsv > ../../out.txt` passes).
_rv_arg() {
  case "$1" in
    ''|'&'*) return 1;;
    *model-*|*agents*|*[\*\?\[\{]*) _rv_inpath "$1"; return;;
    /*|'~'*|[A-Za-z]:*|'$'*) return 1;;
  esac
  [ "$RV_BIN" = 1 ] && { _rv_inpath "$1"; return; }
  return 1
}

# _rv_base — RV_BIN = 1 when RV_BASE itself lies inside a folder (RV_BHIT says which). Once per cd.
_rv_base() {
  local b="$RV_BASE"
  RV_BIN=0; RV_BASE=''
  if _rv_inpath "$b"; then RV_BIN=1; RV_BHIT="$RV_HIT"; fi
  RV_BASE="$b"
}

# _rv_fwrite <view> — amend-T-452 § 1: rc 0 when a redirect target, or a path argument of a command
# that writes files, is one of the two folders or lies inside one (RV_HIT says which). The view is the
# masked command (operators inside quotes are not operators). Case-blind throughout.
_rv_fwrite() {
  local nc=0 rc
  shopt -q nocasematch && nc=1
  shopt -s nocasematch
  _rv_fwrite1 "$1"; rc=$?
  [ "$nc" = 1 ] || shopt -u nocasematch
  return "$rc"
}
_rv_fwrite1() {
  local v="$1" seg w lw cmd i n k dst last g=0 tot=0
  local -a SG W
  RV_BASE="${RV_CWD//\\//}"; _rv_base
  [ "${#v}" -le 262144 ] || { _rv_fbig "$v"; return; }
  case "$-" in *f*) g=1;; esac
  set -f
  local IFS=$';&|()\n`'
  SG=( $v )
  [ "$g" = 1 ] || set +f
  if [ "${#SG[@]}" -gt "$RV_WMAX" ]; then _rv_fbig "$v"; return; fi
  for seg in "${SG[@]}"; do
    IFS=$' \t'
    set -f; W=( $seg ); [ "$g" = 1 ] || set +f
    n=${#W[@]}; [ "$n" -gt 0 ] || continue
    tot=$((tot + n)); [ "$tot" -le "$RV_WMAX" ] || { _rv_fbig "$v"; return; }
    i=0
    while [ "$i" -lt "$n" ]; do
      w="${W[i]}"; i=$((i + 1))
      case "$w" in
        *'>'*)
          dst="${w#*>}"; dst="${dst#>}"; dst="${dst#|}"
          [ -n "$dst" ] || dst="${W[i]:-}"
          _rv_arg "$dst" && return 0;;
      esac
    done
    k=0
    while [ "$k" -lt "$n" ]; do
      w="${W[k]}"
      case "$w" in [A-Za-z_]*=*) k=$((k + 1)); continue;; esac
      lw="${w##*/}"; lw="${lw%.exe}"
      case "$lw" in
        sudo|doas|env|nice|nohup|time|command|builtin|exec|stdbuf|xargs|busybox) k=$((k + 1))
          while [ "$k" -lt "$n" ]; do case "${W[k]}" in -*|[0-9]*|[A-Za-z_]*=*) k=$((k + 1));; *) break;; esac; done
          continue;;
        timeout) k=$((k + 1))
          while [ "$k" -lt "$n" ]; do case "${W[k]}" in -*|[0-9]*) k=$((k + 1));; *) break;; esac; done
          continue;;
      esac
      break
    done
    [ "$k" -lt "$n" ] || continue
    cmd="$lw"
    case "$cmd" in
      cd|pushd|chdir|set-location|sl)
        w="${W[k+1]:-}"
        case "$w" in -Path|-LiteralPath) w="${W[k+2]:-}";; esac
        case "$w" in ''|-) ;; /*|'~'*|[A-Za-z]:*) RV_BASE="$w"; _rv_base;; *) RV_BASE="${RV_BASE:+$RV_BASE/}$w"; _rv_base;; esac
        continue;;
      cp|install|ln|rsync|copy-item|cpi|copy)
        last=''; i=$((k + 1))
        while [ "$i" -lt "$n" ]; do
          w="${W[i]}"; i=$((i + 1))
          case "$w" in
            -t|--target-directory|-Destination) _rv_arg "${W[i]:-}" && return 0;;
            --target-directory=*) _rv_arg "${w#*=}" && return 0;;
            -*) ;;
            *) last="$w";;
          esac
        done
        _rv_arg "$last" && return 0
        continue;;
      sed|perl)
        i=$((k + 1)); w=''
        while [ "$i" -lt "$n" ]; do
          case "${W[i]}" in --in-place*|-[a-z]*i*) w=1; break;; esac
          i=$((i + 1))
        done
        [ -n "$w" ] || continue;;
      mv|rm|rmdir|tee|touch|mkdir|dd|truncate|unlink|shred|chmod|chown|move|del|erase|rd|ri|mi|ni|sc|ac) ;;
      set-content|add-content|out-file|new-item|remove-item|move-item|rename-item|clear-content|tee-object) ;;
      *) continue;;
    esac
    i=$((k + 1))
    while [ "$i" -lt "$n" ]; do
      w="${W[i]}"; i=$((i + 1))
      case "$w" in
        of=*|--*=*) w="${w#*=}";;
        -*) continue;;
      esac
      _rv_arg "$w" && return 0
    done
  done
  return 1
}

# _rv_fbig <view> — too many words to read one by one: the content test decides. rc 0 (RV_HIT set)
# when the view names the presence state folder (model-state) or the builder-record folder
# (.polaris/agents), either case, and also holds a redirect or a word that writes files.
_rv_fbig() {
  case "$1" in
    *'>'*|*[[:space:]]rm[[:space:]]*|*[[:space:]]mv[[:space:]]*|*[[:space:]]cp[[:space:]]*|*tee*|*touch*|*mkdir*|*-[Ii]tem*|*-[Cc]ontent*|*[Oo]ut-[Ff]ile*|*dd*|*truncate*|*ln*|*sed*|*perl*) ;;
    *) return 1;;
  esac
  case "$1" in
    *[Mm][Oo][Dd][Ee][Ll]-[Ss][Tt][Aa][Tt][Ee]*) RV_HIT=model; return 0;;
    *.[Pp][Oo][Ll][Aa][Rr][Ii][Ss]/[Aa][Gg][Ee][Nn][Tt][Ss]*) RV_HIT=agents; return 0;;
  esac
  return 1
}

# _rv_mask <text> — REPLY = <text> with every operator character (; & | ( ) < > backtick, newline) and
# the other quote kind inside a quoted stretch turned into `_`, so a quoted message never reads as a
# redirect, a separator or a command. Double-quoted stretches first, then single. Linear (IFS splits);
# past 4096 quoted stretches the text comes back as it was (more is read as operators, never less).
_rv_mask() {
  local s="$1" g=0 i n f q
  local -a F
  for q in '"' "'"; do
    case "$s" in *"$q"*) ;; *) continue;; esac
    case "$-" in *f*) g=1;; esac
    set -f
    local IFS="$q"
    F=( x${s}x )
    [ "$g" = 1 ] || set +f
    n=${#F[@]}
    [ "$n" -le 8192 ] || continue
    i=1
    while [ "$i" -lt "$n" ]; do
      f="${F[i]}"
      case "$f" in
        *[\;\&\|\(\)\<\>\`\'\"]*|*"$RV_NL"*) _rv_tr ";&|()<>\`'\"$RV_NL" _ "$f"; F[i]="$REPLY";;
      esac
      i=$((i + 2))
    done
    IFS="$q"; s="${F[*]}"; s="${s#x}"; s="${s%x}"
  done
  REPLY="$s"
}

# _rv_override — amend-T-492 § 3 and its "after the review" section: rc 0 when the call names a polaris
# word anywhere (quotes and backslashes gone, either case) AND sets or unsets CLAUDE_CODE_SESSION_ID,
# CLAUDE_CONFIG_DIR, POLARIS_HOME, HOME or POLARIS_MARK_FRESH_S: an assignment-shaped word `NAME=` /
# `NAME+=` / `NAME[k]=` in any position (inside quotes too); a name as the next word (after any -flags)
# of export, declare, typeset, readonly, local, unset or let; a name among the next six words of read,
# mapfile or readarray; `env -u NAME` / `-uNAME` / `--unset=NAME`; `printf -v NAME`; `$env:NAME` with
# `=` or `+=` right after it; `env:NAME` after Set-Item, New-Item, Set-Content, si, ni or sc (after any
# -flags); SetEnvironmentVariable beside a name. Names and PowerShell words compare ignoring case by
# bracket spelling (never nocasematch). Past RV_WMAX words the same shapes are matched on the text.
_rv_override() {
  local ds re w x i n j k
  case "$RV_D" in
    *[Hh][Oo][Mm][Ee]*|*[Cc][Ll][Aa][Uu][Dd][Ee]_[Cc][Oo]*|*[Pp][Oo][Ll][Aa][Rr][Ii][Ss]_[Mm]*) ;;
    *) return 1;;
  esac
  ds=" $RV_D "
  re="$RV_PW$RV_SEP"; [[ $ds =~ $re ]] || return 1
  re='[Ss][Ee][Tt][Ee][Nn][Vv][Ii][Rr][Oo][Nn][Mm][Ee][Nn][Tt][Vv][Aa][Rr][Ii][Aa][Bb][Ll][Ee]'
  if [[ $ds =~ $re ]]; then re="$RV_ENVN"; [[ $ds =~ $re ]] && return 0; fi
  _rv_vwords
  n=${#RV_W[@]}
  if [ "$n" -gt "$RV_WMAX" ]; then
    re="$RV_NI$RV_ENVN(\\[[^]]*\\])?\\+?="; [[ $ds =~ $re ]] && return 0
    re="\\\$\\{?[Ee][Nn][Vv]:/?$RV_ENVN\\}?[[:space:]]*\\+?="; [[ $ds =~ $re ]] && return 0
    re="${RV_SEP}(export|declare|typeset|readonly|local|unset|let|read|mapfile|readarray)[[:space:]]+(-[A-Za-z]+[[:space:]]+)?$RV_ENVN($RV_NI|$)"
    [[ $ds =~ $re ]] && return 0
    re="$RV_SEP(-u|--unset=|-v)[[:space:]]*$RV_ENVN($RV_NI|$)"; [[ $ds =~ $re ]] && return 0
    return 1
  fi
  i=0
  while [ "$i" -lt "$n" ]; do
    w="${RV_W[i]}"; i=$((i + 1))
    re="^$RV_ENVN(\\[[^]]*\\])?\\+?="; [[ $w =~ $re ]] && return 0
    case "$w" in
      export|declare|typeset|readonly|local|unset|let|[Ss]et-[Ii]tem|[Nn]ew-[Ii]tem|[Ss]et-[Cc]ontent|[Ss][Ii]|[Nn][Ii]|[Ss][Cc])
        j=$i; k=0
        while [ "$k" -lt 4 ]; do case "${RV_W[j]:-}" in -*) j=$((j + 1)); k=$((k + 1));; *) break;; esac; done
        x="${RV_W[j]:-}"
        case "$w" in
          export|declare|typeset|readonly|local|unset|let) re="^$RV_ENVN($RV_NI|$)";;
          *) re="^[Ee][Nn][Vv]:/?$RV_ENVN($RV_NI|$)";;
        esac
        [[ $x =~ $re ]] && return 0;;
      read|mapfile|readarray)
        re="^$RV_ENVN$"; j=$i
        while [ "$j" -lt "$n" ] && [ "$j" -lt $((i + 6)) ]; do [[ ${RV_W[j]} =~ $re ]] && return 0; j=$((j + 1)); done;;
      printf|env)
        j=$i
        while [ "$j" -lt "$n" ] && [ "$j" -lt $((i + 6)) ]; do
          x="${RV_W[j]}"; j=$((j + 1))
          case "$w:$x" in
            printf:-v|env:-u) re="^$RV_ENVN$"; [[ ${RV_W[j]:-} =~ $re ]] && return 0;;
            printf:-v*) re="^-v$RV_ENVN$"; [[ $x =~ $re ]] && return 0;;
            env:-u*|env:--unset=*) re="^(-u|--unset=)$RV_ENVN$"; [[ $x =~ $re ]] && return 0;;
            env:*=*) ;;
            *:-*) ;;
            *) break;;
          esac
        done;;
      *[Ee][Nn][Vv]:*)
        re="\\\$\\{?[Ee][Nn][Vv]:/?$RV_ENVN\\}?\\+?="; [[ $w =~ $re ]] && return 0
        re="\\\$\\{?[Ee][Nn][Vv]:/?$RV_ENVN\\}?$"
        if [[ $w =~ $re ]]; then case "${RV_W[i]:-}" in =*|+=*) return 0;; esac; fi;;
    esac
  done
  return 1
}

# _rv_fview — RV_F = the decoded command with quotes gone and every backslash read as `/` (the path
# view: a Windows path keeps its separators). Built once, only when a path test needs it.
_rv_fview() {
  [ -z "$RV_F" ] || return 0
  _rv_tr "\"'" '' "$RV_C"; _rv_tr '\' '/' "$REPLY"; RV_F="$REPLY"
}

# _rv_guard — § 12 and amend-T-452. Reads IN (the PreToolUse JSON the caller holds); on a refusal sets
# HOUT (deny object), HERR (the line) and HRC=0, otherwise leaves all three alone. Order: the verdict
# write first (its answer never waits on the slower path tests), then the session override and the
# builder record, then the folder writes.
_rv_guard() {
  local re mf md
  case "$IN" in *'"tool_input"'*) ;; *) return 0;; esac
  _rv_cmdraw || return 0
  _rv_dec "$REPLY"; RV_C="$REPLY"
  _rv_join; RV_F=''; RV_M=''
  # nothing that could concern either folder, polaris or a session override → silence, at once
  case "$RV_D" in
    *[Pp][Oo][Ll][Aa][Rr][Ii][Ss]*|*[Mm][Oo][Dd][Ee][Ll]*|*[Aa][Gg][Ee][Nn][Tt][Ss]*) ;;
    *) return 0;;
  esac
  _rv_fv session_id; RV_SID="$REPLY"
  _rv_fv agent_id '?'; RV_AID="$REPLY"
  _rv_fv agent_type; RV_ATYPE="$REPLY"
  _rv_fv cwd; RV_CWD="$REPLY"; [ "$RV_CWD" != - ] || RV_CWD=''
  _rv_fv transcript_path; RV_TP="$REPLY"; [ "$RV_TP" != - ] || RV_TP=''
  _rv_primary "$RV_CWD" || RV_PRI=''
  # § 12.3 / amend-T-492 § 2: a verdict write, read anywhere in the call
  if _rv_isverdict; then _rv_verdict "$RV_VID"; [ -z "$HOUT" ] || return 0; fi
  # amend-T-492 § 3: ops/polaris runs under this session's own id and folders, read anywhere in the call
  if _rv_override; then
    _rv_deny "⛔ refused: ops/polaris runs under this session's own id and folders — this call sets CLAUDE_CODE_SESSION_ID, CLAUDE_CONFIG_DIR, POLARIS_HOME, HOME or POLARIS_MARK_FRESH_S; run that part and the polaris part as separate calls"
    return 0
  fi
  # a polaris launcher, read where a backslash is a path separator (ops\polaris) or is dropped
  re='[/[:space:];&|(=]polaris[[:space:];&|)]'
  RV_DS=" $RV_D "; RV_L=0
  if [[ $RV_DS =~ $re ]]; then RV_L=1
  else
    case "$RV_C" in *\\*) _rv_fview; RV_DS=" $RV_F "; [[ $RV_DS =~ $re ]] && RV_L=1;; esac
  fi
  if [ "$RV_L" = 1 ]; then
    # amend § 3: the builder record, whoever runs a builder verb
    case "$RV_D" in *claim*|*resume*|*begin*|*handoff*|*wrap*) [ -n "$RV_PRI" ] && { _rv_fview; _rv_record; };; esac
  fi
  # amend § 1: the builder record and the approval mark are written only by their hooks
  case "$RV_D" in
    *[Mm][Oo][Dd][Ee][Ll]*|*[Aa][Gg][Ee][Nn][Tt][Ss]*|*'*'*) ;;
    *) return 0;;
  esac
  [ -n "$RV_M" ] || { _rv_mask "$RV_C"; RV_M="$REPLY"; }
  _rv_tr "\"'" '' "$RV_M"; mf="$REPLY"; _rv_tr '\' '' "$mf"; md="$REPLY"; _rv_tr '\' '/' "$mf"; mf="$REPLY"
  RV_HIT=''
  if _rv_fwrite "$mf" || _rv_fwrite "$md"; then :
  else
    # file APIs and find -delete, named together with either folder (amend § 1)
    case "$RV_C" in
      *[Ww]rite[Aa]ll[Tt]ext*|*[Ww]rite[Aa]ll[Ll]ines*|*[Ww]rite[Aa]ll[Bb]ytes*|*[Aa]ppend[Aa]ll[Tt]ext*|*[Aa]ppend[Aa]ll[Ll]ines*|*find*-delete*) ;;
      *) return 0;;
    esac
    case "$mf$md" in
      *[Mm][Oo][Dd][Ee][Ll]-[Ss][Tt][Aa][Tt][Ee]*) RV_HIT=model;;
      *.[Pp][Oo][Ll][Aa][Rr][Ii][Ss]/[Aa][Gg][Ee][Nn][Tt][Ss]*) RV_HIT=agents;;
      *) return 0;;
    esac
  fi
  case "$RV_HIT" in
    model) _rv_deny "⛔ refused: the session's approval mark is written only by the presence hook";;
    *) _rv_deny "⛔ refused: .polaris/agents/ is written only by the review guard";;
  esac
  return 0
}

# ---------------------------------------------------------------- § 13.1 the scheduled go word
# _rv_goword <raw> — rc 0 when the raw (still JSON-escaped) prompt is a go word, by the presence
# hook's own test (feat/T-437, presence-guard.sh): any backslash → never a go; trim blanks, strip
# trailing `.` and `!`, then compare ignoring case. RV_WORD = that normal form, lowercased.
_rv_goword() {
  local p="$1" nc=0 rc=1
  case "$p" in *\\*) return 1;; esac
  [ "${#p}" -le 4096 ] || return 1
  p="${p#"${p%%[![:space:]]*}"}"; p="${p%"${p##*[![:space:]]}"}"
  while : ; do case "$p" in *[.!]) p="${p%?}";; *) break;; esac; done
  shopt -q nocasematch && nc=1
  shopt -s nocasematch
  case "$p" in
    yes|y|go|ok|okay|approved|approve|'do it'|'go ahead'|start|'build it'|'ship it'|lgtm|'yes go'|'yes, go') rc=0;;
  esac
  [ "$nc" = 1 ] || shopt -u nocasematch
  [ "$rc" = 0 ] || return 1
  _rv_lc "$p"; RV_WORD="$REPLY"
  return 0
}

# _rv_sched — PreToolUse of a scheduling tool: a `prompt`, `message` or `text` string field in its
# tool_input that is a go word is refused (its first and its last occurrence are read). Sets
# HOUT/HERR/HRC (cleared first). A name that is not a scheduling tool, or an input it cannot read,
# passes with no output (fail open: the second layer).
_rv_sched() {
  local name re k
  HOUT=''; HERR=''; HRC=0
  IN="${IN:-}"
  re='"tool_name"[[:space:]]*:[[:space:]]*"([^"\\]*)"'
  [[ $IN =~ $re ]] || return 0
  name="${BASH_REMATCH[1]}"
  case "$name" in
    *[Ss][Cc][Hh][Ee][Dd][Uu][Ll]*) ;;
    *[Cc][Rr][Oo][Nn]*) ;;
    *[Ww][Aa][Kk][Ee][Uu][Pp]*) ;;
    *) return 0;;
  esac
  case "$IN" in *'"tool_input"'*) ;; *) return 0;; esac
  for k in prompt message text; do
    re="\"$k\"[[:space:]]*:[[:space:]]*\"([^\"\\\\]*)\""
    if [[ $IN =~ $re ]] && _rv_goword "${BASH_REMATCH[1]}"; then break; fi
    re="^.*\"$k\"[[:space:]]*:[[:space:]]*\"([^\"\\\\]*)\""
    if [[ $IN =~ $re ]] && _rv_goword "${BASH_REMATCH[1]}"; then break; fi
    k=''
  done
  [ -n "$k" ] || return 0
  _rv_deny "⛔ refused: a scheduled prompt may not be a go word (\"$RV_WORD\") — the owner's go is typed by the owner, never scheduled"
  return 0
}

# --- stand-alone face: executed, not sourced. stdin = the hook JSON; prints what the hook prints.
#     review-guard.sh            the § 12 verdict check
#     review-guard.sh schedule   the § 13.1 scheduled go-word check
case "${BASH_SOURCE[0]}" in
  "$0")
    IN=''; IFS= read -r -d '' IN 2>/dev/null
    HOUT=''; HERR=''; HRC=0
    if [ "${1:-}" = schedule ]; then _rv_sched || :; else _rv_guard || :; fi
    printf '%s' "$HOUT"; [ -z "$HERR" ] || printf '%s' "$HERR" >&2
    exit "$HRC";;
esac
