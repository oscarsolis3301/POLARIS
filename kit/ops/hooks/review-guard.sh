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
#   7.4.0 one-decision § 7 (T-487): the same write detection also refuses a write to a session transcript
#   (a `.jsonl` file under a `projects` folder of a `.claude` or $CLAUDE_CONFIG_DIR folder) and to its
#   pointer (<state>/<sid>.transcript), because the owner's typed answer is read from the transcript; and
#   a write by hand into the board's record folders ops/board/reviews/, approvals/ and decisions/ (only
#   ops/polaris writes them, from inside its own process, never naming them on the command line).
#   KNOWN LIMITS (stated, not closed): an agent that runs a script it wrote; an interpreter's own file
#   writes (`python -c`, node, a test helper); a path built at run time (`$(…)`, a variable); a command
#   piped into a shell (`echo '…' | sh`: only the quoted word after eval or a shell's command flag is a
#   command); a PowerShell -EncodedCommand payload (base64, never decoded); `git mv` (or any git verb)
#   into a board folder; the 65th wrapped command of one call and a fourth nesting level (bash -c inside
#   bash -c inside bash -c inside bash -c); symlinks, junctions, 8.3 short names; a `.claude` folder
#   spelled by a glob of fewer than four letters. The board folders count only under a project root (the
#   folder holding ops/polaris or ops/CONVENTIONS.md), as the board lives at <root>/ops/board.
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

# _rv_swords — T-487: RV_W = RV_D's words as _rv_vwords splits them, with a `;` word after each part
# (parts end at ; & | ( ) newline or a backtick; no word can be `;`). One IFS split for the parts, one
# per part for its words, each appended at the end: linear.
_rv_swords() {
  local g=0 seg IFS=$';&|()\n`'
  local -a SG
  RV_W=()
  case "$-" in *f*) g=1;; esac
  set -f
  SG=( $RV_D )
  IFS=$' \t\r<>'
  for seg in "${SG[@]}"; do RV_W+=( $seg ';' ); done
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
  local p="$1" c prev='' pp='' k=0 g=0 last='' cl=0 pj=0 nm ix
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
  [ "${#S[@]}" -gt 0 ] && last="${S[${#S[@]} - 1]}"
  ix=-1
  for c in "${S[@]}"; do
    ix=$((ix + 1))
    RV_NAME=model-state
    if _rv_comp "$c"; then RV_HIT=model; _rv_tname "$last" transcript lit && RV_HIT=transcript; return 0; fi
    if [ "$c" = '*' ] && [[ $prev == polaris ]]; then RV_HIT=model; _rv_tname "$last" transcript lit && RV_HIT=transcript; return 0; fi
    if [ -n "$prev" ]; then
      RV_NAME=.polaris
      if _rv_comp "$prev"; then
        RV_NAME=agents
        if [ "$c" = '*' ] || _rv_comp "$c"; then RV_HIT=agents; return 0; fi
      fi
    fi
    # T-487: ops/board/<reviews|approvals|decisions>, the folder itself or anything inside it
    case "$pp" in o*|*[\*\?\[\{]*) ;; *) pp='';; esac
    if [ -n "$pp" ]; then
      RV_NAME=ops
      if _rv_comp "$pp"; then
        RV_NAME=board
        if _rv_comp "$prev"; then
          [ "$c" != '*' ] || { _rv_broot "$p" $((ix - 2)) && { RV_HIT=board; return 0; }; }
          for nm in reviews approvals decisions; do RV_NAME=$nm; _rv_comp "$c" && _rv_broot "$p" $((ix - 2)) && { RV_HIT=board; return 0; }; done
        fi
      fi
    fi
    # one-decision § 7: a `.claude` (or $CLAUDE_CONFIG_DIR) part, then a `projects` part below it
    if [ "$cl" = 1 ]; then
      RV_NAME=projects
      if [ "$c" = '*' ] || _rv_comp "$c"; then pj=1; fi
    else
      case "$c" in .*|'$'*|*[\*\?\[\{]*) _rv_cdir "$c" && cl=1;; *) [ -z "$RV_CCN" ] || { _rv_cdir "$c" && cl=1; };; esac
    fi
    pp="$prev"; prev="$c"
  done
  # a transcript: a `.jsonl` name (or a glob) below that projects part; a copy or move into the
  # projects folder or anything below it (RV_DIRW) writes a file of its choosing there
  if [ "$pj" = 1 ]; then
    if [ "$RV_DIRW" = 1 ] || _rv_tname "$last" jsonl; then RV_HIT=transcript; return 0; fi
  fi
  return 1
}

# _rv_broot <path> <n> — review round 2: rc 0 when the first <n> resolved parts (S, the caller's) are a
# project root, the folder that holds ops/polaris or ops/CONVENTIONS.md (the board lives at
# <root>/ops/board), so src/ops/board/reviews/ is a product folder. A leading `~`, $HOME or ${HOME} is
# this hook's HOME; any other variable cannot be resolved and counts as a root (fail closed). Two file
# tests, no fork.
_rv_broot() {
  local r='' j=0 c
  case "$1" in /*) r=/;; esac
  while [ "$j" -lt "$2" ]; do
    c="${S[j]}"
    if [ "$j" = 0 ]; then
      case "$c" in
        '~'|'$home'|'${home}') c="${HOME:-~}"; r='';;
        '$'*) return 0;;
      esac
    fi
    case "$r" in ''|*/) r="$r$c";; *) r="$r/$c";; esac
    j=$((j + 1))
  done
  [ -n "$r" ] || r=.
  [ -f "$r/ops/polaris" ] || [ -f "$r/ops/CONVENTIONS.md" ]
}

# _rv_tname <part> <ext> [lit] — rc 0 when one path part names a file ending .<ext> as Windows reads it
# (trailing dots dropped, a `::$DATA` stream suffix dropped), or (without `lit`) holds a glob. Short
# parts only. The caller has nocasematch on.
_rv_tname() {
  local c="$1"
  [ "${#c}" -le 255 ] || return 1
  case "$c" in *::\$data) c="${c%::*}";; esac
  while : ; do case "$c" in *.) c="${c%.}";; *) break;; esac; done
  case "$c" in *."$2") return 0;; esac
  [ -z "${3:-}" ] || return 1
  case "$c" in *[\*\?\[\{]*) return 0;; esac
  return 1
}

# _rv_cdir <part> — rc 0 when one path part may be the Claude config folder: `.claude` (or a glob or
# brace form of it, as _rv_comp reads them, or a glob starting with `.` that matches it), the last
# name of $CLAUDE_CONFIG_DIR (RV_CCN), or the variable itself ($CLAUDE_CONFIG_DIR, ${…}, $env:…).
# The caller has nocasematch on.
_rv_cdir() {
  local c="$1"
  RV_NAME=.claude
  _rv_comp "$c" && return 0
  case "$c" in
    .*[\*\?\[]*) [ "${#c}" -le 96 ] && [[ .claude == $c ]] && return 0;;
    '$claude_config_dir'|'${claude_config_dir}'|'$env:claude_config_dir'|'${env:claude_config_dir}') return 0;;
  esac
  [ -n "$RV_CCN" ] || return 1
  RV_NAME="$RV_CCN"
  _rv_comp "$c"
}

# _rv_arg <word> — rc 0 when a write target hits a folder. Only a word that names either folder or
# holds a glob is resolved (that is the cost); any other relative word is resolved only when the
# current base (cwd, then each cd) lies inside a folder, and hits only when the RESOLVED path is still
# inside one (amend-T-492 § 4: `cd .polaris/agents && cat T-1.tsv > ../../out.txt` passes).
_rv_arg() {
  case "$1" in
    ''|'&'*) return 1;;
    *model-*|*agents*|*[\*\?\[\{]*) _rv_inpath "$1"; return;;
    *transcript*|*board*|*reviews*|*approvals*|*decisions*) _rv_inpath "$1"; return;;
    # T-487: a transcript is a name ending .jsonl (a trailing dot or a :: stream after it), or any
    # folder a copy or move writes into (RV_DIRW); other words that merely say claude or projects are
    # resolved only from a base inside a folder, below
    *.jsonl|*.jsonl.*|*.jsonl:*) _rv_inpath "$1"; return;;
  esac
  if [ "$RV_DIRW" = 1 ]; then
    case "$1" in *claude*|*projects*) _rv_inpath "$1"; return;; esac
    if [ -n "$RV_CCN" ]; then case "$1" in *"$RV_CCN"*) _rv_inpath "$1"; return;; esac; fi
  fi
  case "$1" in /*|'~'*|[A-Za-z]:*|'$'*) return 1;; esac
  [ "$RV_BIN" = 1 ] && { _rv_inpath "$1"; return; }
  return 1
}

# _rv_base — RV_BIN = 1 when RV_BASE itself lies inside a folder (RV_BHIT says which); a base inside a
# transcripts' projects folder counts as inside (RV_DIRW on for the test). Once per cd.
_rv_base() {
  local b="$RV_BASE" dw="$RV_DIRW"
  RV_BIN=0; RV_BASE=''; RV_DIRW=1
  if _rv_inpath "$b"; then RV_BIN=1; RV_BHIT="$RV_HIT"; fi
  RV_BASE="$b"; RV_DIRW="$dw"
}

# _rv_fwrite <view> — amend-T-452 § 1: rc 0 when a redirect target, or a path argument of a command
# that writes files, is one of the two folders or lies inside one (RV_HIT says which). The view is the
# masked command (operators inside quotes are not operators). Case-blind throughout.
_rv_fwrite() {
  local nc=0 rc
  shopt -q nocasematch && nc=1
  shopt -s nocasematch
  RV_DIRW=0
  _rv_fwrite1 "$1"; rc=$?
  RV_DIRW=0
  [ "$nc" = 1 ] || shopt -u nocasematch
  return "$rc"
}
_rv_fwrite1() {
  local v="$1" seg w lw cmd i j n k dst last g=0 tot=0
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
        # T-487: in the unmasked view a wrapper's quoted command follows it: eval, or a shell with -c
        eval) k=$((k + 1)); continue;;
        bash|sh|zsh|dash|ksh|pwsh|powershell|cmd)
          # review round 2: other flags and their arguments may stand before the command flag
          j=$((k + 1))
          while [ "$j" -lt "$n" ] && [ "$j" -le $((k + 12)) ]; do
            _rv_cflag "${W[j]}" && break
            j=$((j + 1))
          done
          if [ "$j" -lt "$n" ] && [ "$j" -le $((k + 12)) ]; then
            k=$((j + 1))
            while [ "$k" -lt "$n" ]; do case "${W[k]}" in -*) k=$((k + 1));; *) break;; esac; done
            continue
          fi;;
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
        last=''; i=$((k + 1)); RV_DIRW=1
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
        RV_DIRW=0
        continue;;
      sed|perl)
        i=$((k + 1)); w=''
        while [ "$i" -lt "$n" ]; do
          case "${W[i]}" in --in-place*) w=1; break;; esac
          _rv_inplace "$cmd" "${W[i]}" && { w=1; break; }    # T-487: a bare -i too, lower case only
          i=$((i + 1))
        done
        [ -n "$w" ] || continue;;
      mv|rm|rmdir|tee|touch|mkdir|dd|truncate|unlink|shred|chmod|chown|move|del|erase|rd|ri|mi|ni|sc|ac) ;;
      set-content|add-content|out-file|new-item|remove-item|move-item|rename-item|clear-content|tee-object) ;;
      *) continue;;
    esac
    case "$cmd" in mv|move|mi|move-item) RV_DIRW=1;; esac
    i=$((k + 1))
    while [ "$i" -lt "$n" ]; do
      w="${W[i]}"; i=$((i + 1))
      case "$w" in
        of=*|--*=*) w="${w#*=}";;
        -*) continue;;
      esac
      _rv_arg "$w" && return 0
    done
    RV_DIRW=0
  done
  return 1
}

# _rv_inplace <sed|perl> <word> — rc 0 when <word> is a short flag cluster holding a LOWER-CASE i (in
# place), compared one character at a time with `[` (never nocasematch, which the caller has on). The
# scan stops at a flag that takes the rest as its argument: perl -I -M -m -e -E -x -l -0, sed -e -f -l.
_rv_inplace() {
  local w="$2" c j=1 x
  case "$w" in -[!-]*) ;; *) return 1;; esac
  [ "${#w}" -le 64 ] || return 1
  while [ "$j" -lt "${#w}" ]; do
    c="${w:j:1}"; j=$((j + 1))
    [ "$c" = i ] && return 0
    if [ "$1" = perl ]; then
      for x in I M m e E x l 0 1 2 3 4 5 6 7 8 9; do [ "$c" = "$x" ] && return 1; done
    else
      for x in e f l; do [ "$c" = "$x" ] && return 1; done
    fi
    case "$c" in [A-Za-z0-9]) ;; *) return 1;; esac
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
  _rv_ctext "$1"
}

# _rv_ctext <text> — the content test: rc 0 (RV_HIT set) when the text names the presence state folder
# (a `.transcript` name with it: the transcript pointer), the builder-record folder, a transcripts'
# folder (`.claude` or the config folder's last name, `projects` and `jsonl`, each anywhere: one
# single-star test each, never a multi-star pattern over a long text) or a board record folder.
_rv_ctext() {
  case "$1" in
    *[Mm][Oo][Dd][Ee][Ll]-[Ss][Tt][Aa][Tt][Ee]*)
      RV_HIT=model
      case "$1" in *.[Tt][Rr][Aa][Nn][Ss][Cc][Rr][Ii][Pp][Tt]*) RV_HIT=transcript;; esac
      return 0;;
    *.[Pp][Oo][Ll][Aa][Rr][Ii][Ss]/[Aa][Gg][Ee][Nn][Tt][Ss]*) RV_HIT=agents; return 0;;
    *[Oo][Pp][Ss]/[Bb][Oo][Aa][Rr][Dd]/[Rr][Ee][Vv][Ii][Ee][Ww][Ss]*|*[Oo][Pp][Ss]/[Bb][Oo][Aa][Rr][Dd]/[Aa][Pp][Pp][Rr][Oo][Vv][Aa][Ll][Ss]*|*[Oo][Pp][Ss]/[Bb][Oo][Aa][Rr][Dd]/[Dd][Ee][Cc][Ii][Ss][Ii][Oo][Nn][Ss]*)
      RV_HIT=board; return 0;;
  esac
  case "$1" in *[Jj][Ss][Oo][Nn][Ll]*) ;; *) return 1;; esac
  case "$1" in *[Pp][Rr][Oo][Jj][Ee][Cc][Tt][Ss]*) ;; *) return 1;; esac
  case "$1" in
    *.[Cc][Ll][Aa][Uu][Dd][Ee]*|*[Cc][Ll][Aa][Uu][Dd][Ee]_[Cc][Oo][Nn][Ff][Ii][Gg]_[Dd][Ii][Rr]*) RV_HIT=transcript; return 0;;
  esac
  if [ -n "$RV_CCN" ]; then
    local nc=0 rc=1
    shopt -q nocasematch && nc=1
    shopt -s nocasematch
    case "$1" in *"$RV_CCN"*) RV_HIT=transcript; rc=0;; esac
    [ "$nc" = 1 ] || shopt -u nocasematch
    return "$rc"
  fi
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
# `NAME+=` / `NAME[k]=` in any position (inside quotes too); a name as ANY later word of the same part
# (up to ; & | ( ) newline or a backtick — T-487, so `unset A HOME` counts) after export, declare,
# typeset, readonly, local, unset or let; a name among the next six words of read,
# mapfile or readarray; `env -u NAME` / `-uNAME` / `--unset=NAME`; `printf -v NAME`; `$env:NAME` with
# `=` or `+=` right after it; `env:NAME` after Set-Item, New-Item, Set-Content, si, ni or sc, or (T-487)
# Remove-Item, Clear-Item and their aliases ri, del, erase, rm, rd, rmdir, cli (after any -flags);
# SetEnvironmentVariable beside a name. Names and PowerShell words compare ignoring case by
# bracket spelling (never nocasematch). Past RV_WMAX words the same shapes are matched on the text.
_rv_override() {
  local ds re w x i n j k dcl cpos
  case "$RV_D" in
    *[Hh][Oo][Mm][Ee]*|*[Cc][Ll][Aa][Uu][Dd][Ee]_[Cc][Oo]*|*[Pp][Oo][Ll][Aa][Rr][Ii][Ss]_[Mm]*) ;;
    *) return 1;;
  esac
  ds=" $RV_D "
  re="$RV_PW$RV_SEP"; [[ $ds =~ $re ]] || return 1
  re='[Ss][Ee][Tt][Ee][Nn][Vv][Ii][Rr][Oo][Nn][Mm][Ee][Nn][Tt][Vv][Aa][Rr][Ii][Aa][Bb][Ll][Ee]'
  if [[ $ds =~ $re ]]; then re="$RV_ENVN"; [[ $ds =~ $re ]] && return 0; fi
  _rv_swords
  n=${#RV_W[@]}
  if [ "$n" -gt "$RV_WMAX" ]; then
    re="$RV_NI$RV_ENVN(\\[[^]]*\\])?\\+?="; [[ $ds =~ $re ]] && return 0
    re="\\\$\\{?[Ee][Nn][Vv]:/?$RV_ENVN\\}?[[:space:]]*\\+?="; [[ $ds =~ $re ]] && return 0
    re="${RV_SEP}(export|declare|typeset|readonly|local|unset|let|read|mapfile|readarray)[[:space:]]+(-[A-Za-z]+[[:space:]]+)?$RV_ENVN($RV_NI|$)"
    [[ $ds =~ $re ]] && return 0
    # T-487: any later word of the same part after a keyword that sets or unsets; env:NAME anywhere
    re="${RV_SEP}(export|declare|typeset|readonly|local|unset|let)[[:space:]][^;&|()\`$RV_NL]*[[:space:]<>]$RV_ENVN($RV_NI|$)"
    [[ $ds =~ $re ]] && return 0
    re="$RV_SEP[Ee][Nn][Vv]:/?$RV_ENVN($RV_NI|$)"; [[ $ds =~ $re ]] && return 0
    re="$RV_SEP(-u|--unset=|-v)[[:space:]]*$RV_ENVN($RV_NI|$)"; [[ $ds =~ $re ]] && return 0
    return 1
  fi
  i=0; dcl=0; cpos=1
  while [ "$i" -lt "$n" ]; do
    w="${RV_W[i]}"; i=$((i + 1))
    # T-487: `;` is the part separator _rv_swords inserts. After export, declare, typeset, readonly,
    # local, unset or let IN COMMAND POSITION (first in its part, or after a prefix word: builtin,
    # command, eval, sudo, env, nice, nohup, exec, time, then, do, else, { or !, an assignment, or a
    # shell's -c flag) EVERY later word of the part is a name it may set (one pass, linear); a keyword
    # anywhere else (a commit message saying "export the plan home screen") keeps the first-name check.
    if [ "$w" = ';' ]; then dcl=0; cpos=1; continue; fi
    re="^$RV_ENVN(\\[[^]]*\\])?\\+?="; [[ $w =~ $re ]] && return 0
    if [ "$dcl" = 1 ]; then re="^$RV_ENVN($RV_NI|$)"; [[ $w =~ $re ]] && return 0; fi
    x="$cpos"; cpos=0
    case "$w" in
      builtin|command|eval|sudo|doas|env|nice|nohup|exec|time|then|do|else|'{'|'!'|-*c*|/c|[A-Za-z_]*=*) cpos=1;;
    esac
    case "$w" in
      export|declare|typeset|readonly|local|unset|let)
        [ "$x" = 1 ] && dcl=1
        j=$i; k=0
        while [ "$k" -lt 4 ]; do case "${RV_W[j]:-}" in -*) j=$((j + 1)); k=$((k + 1));; *) break;; esac; done
        x="${RV_W[j]:-}"
        re="^$RV_ENVN($RV_NI|$)"
        [[ $x =~ $re ]] && return 0;;
      [Ss][Ee][Tt]-[Ii][Tt][Ee][Mm]|[Nn][Ee][Ww]-[Ii][Tt][Ee][Mm]|[Ss][Ee][Tt]-[Cc][Oo][Nn][Tt][Ee][Nn][Tt]|[Ss][Ii]|[Nn][Ii]|[Ss][Cc]|[Rr][Ee][Mm][Oo][Vv][Ee]-[Ii][Tt][Ee][Mm]|[Cc][Ll][Ee][Aa][Rr]-[Ii][Tt][Ee][Mm]|[Rr][Ii]|[Dd][Ee][Ll]|[Ee][Rr][Aa][Ss][Ee]|[Rr][Mm]|[Rr][Dd]|[Rr][Mm][Dd][Ii][Rr]|[Cc][Ll][Ii])
        j=$i; k=0
        while [ "$k" -lt 4 ]; do case "${RV_W[j]:-}" in -*) j=$((j + 1)); k=$((k + 1));; *) break;; esac; done
        x="${RV_W[j]:-}"
        re="^[Ee][Nn][Vv]:/?$RV_ENVN,?$"     # review round 1: the word ends at the name (env:HOME.txt is a file)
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
  _rv_ccn
  # nothing that could concern a protected folder, polaris or a session override → silence, at once.
  # T-487: a command that names none may still write by a relative name from a cwd inside one, so the
  # cwd (one short field) is read before standing down.
  RV_CWD=''
  case "$RV_D" in
    *[Pp][Oo][Ll][Aa][Rr][Ii][Ss]*|*[Mm][Oo][Dd][Ee][Ll]*|*[Aa][Gg][Ee][Nn][Tt][Ss]*) ;;
    *)
      if ! _rv_tw "$RV_D"; then
        _rv_fv cwd; [ "$REPLY" != - ] || return 0
        case "$REPLY" in *[Mm][Oo][Dd][Ee][Ll]-*|*[Aa][Gg][Ee][Nn][Tt][Ss]*) ;; *) _rv_tw "$REPLY" || return 0;; esac
      fi;;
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
  # amend § 1: the builder record and the approval mark are written only by their hooks; T-487: a session
  # transcript and its pointer only by Claude Code and the presence hook, the board's record folders
  # only by ops/polaris. A cwd inside one of them reads every relative name (RV_CWD, above).
  case "$RV_D" in
    *[Mm][Oo][Dd][Ee][Ll]*|*[Aa][Gg][Ee][Nn][Tt][Ss]*|*'*'*) ;;
    *)
      if ! _rv_tw "$RV_D"; then
        case "$RV_CWD" in *[Mm][Oo][Dd][Ee][Ll]-*|*[Aa][Gg][Ee][Nn][Tt][Ss]*) ;; *) _rv_tw "$RV_CWD" || return 0;; esac
      fi;;
  esac
  [ -n "$RV_M" ] || { _rv_mask "$RV_C"; RV_M="$REPLY"; }
  _rv_tr "\"'" '' "$RV_M"; mf="$REPLY"; _rv_tr '\' '' "$mf"; md="$REPLY"; _rv_tr '\' '/' "$mf"; mf="$REPLY"
  RV_HIT=''
  # T-487: the second view only when it differs (no backslash → the same text, the same answer); and
  # the quoted word right after a wrapper (bash -c "…", eval '…', pwsh -Command "…", cmd /c "…") is a
  # command, so it is read again as one (_rv_wrapw) — that word only, never the whole call.
  RV_WRAPN=0
  if _rv_fwrite "$mf" || { [ "$md" != "$mf" ] && _rv_fwrite "$md"; }; then :
  elif _rv_wrapw "$RV_C" 0; then :          # review round 2: read whether or not masking changed it
  else
    # file APIs and find -delete, named together with a protected folder (amend § 1)
    case "$RV_C" in
      *[Ww]rite[Aa]ll[Tt]ext*|*[Ww]rite[Aa]ll[Ll]ines*|*[Ww]rite[Aa]ll[Bb]ytes*|*[Aa]ppend[Aa]ll[Tt]ext*|*[Aa]ppend[Aa]ll[Ll]ines*|*find*-delete*) ;;
      *) return 0;;
    esac
    _rv_ctext "$mf$md" || return 0
  fi
  case "$RV_HIT" in
    model) _rv_deny "⛔ refused: the session's approval mark is written only by the presence hook";;
    transcript) _rv_deny "⛔ refused: session transcripts are written only by Claude Code";;
    board) _rv_deny "⛔ refused: ops/board/reviews/, approvals/ and decisions/ are written only by ops/polaris";;
    *) _rv_deny "⛔ refused: .polaris/agents/ is written only by the review guard";;
  esac
  return 0
}

# _rv_lc0 <text> — _rv_lc with nocasematch off while it runs (its [A-Z] test needs case), restored after.
_rv_lc0() {
  local nc=0
  shopt -q nocasematch && { nc=1; shopt -u nocasematch; }
  _rv_lc "$1"
  [ "$nc" = 0 ] || shopt -s nocasematch
}

# _rv_cflag <word> — review round 2: rc 0 when <word> is a shell's command flag: a short cluster of at
# most four letters, no `-` after the first character, holding c (-c, -lc, -ec, -xc, -euc), or
# PowerShell's -Command / -EncodedCommand or a prefix of either from four characters (-com, -enc), or
# /c. Compared lowercased (_rv_lc), never by nocasematch.
_rv_cflag() {
  local w="$1" l
  case "$w" in /[Cc]) return 0;; -[!-]*) ;; *) return 1;; esac
  [ "${#w}" -le 16 ] || return 1
  case "${w#-}" in *[!A-Za-z]*) return 1;; esac
  _rv_lc0 "$w"; l="$REPLY"
  if [ "${#l}" -le 5 ]; then case "$l" in *c*) return 0;; esac; fi
  [ "${#l}" -ge 4 ] || return 1
  case -command in "$l"*) return 0;; esac
  case -encodedcommand in "$l"*) return 0;; esac
  return 1
}

# _rv_wrapt <text> — rc 0 when <text> (what stands before a quote, trailing blanks gone) ends in a
# wrapper: `eval`; or a command flag (_rv_cflag) with a shell word — bash, sh, zsh, dash, ksh, pwsh,
# powershell or cmd, any folder, .exe or not, either case — at most twelve words before it in the same
# part (other flags and their arguments between). Short text only (the caller cuts it to 256).
_rv_wrapt() {
  local t="$1" g=0 n j b
  local -a W2
  case "$t" in *[\;\&\|\(\`]*) t="${t##*[\;\&\|\(\`]}";; esac
  case "$-" in *f*) g=1;; esac
  set -f
  local IFS=$' \t\n\r'
  W2=( $t )
  [ "$g" = 1 ] || set +f
  n=${#W2[@]}
  [ "$n" -gt 0 ] || return 1
  b="${W2[n-1]}"
  [ "$b" = eval ] && return 0
  _rv_cflag "$b" || return 1
  j=$((n - 2))
  while [ "$j" -ge 0 ] && [ "$j" -ge $((n - 13)) ]; do
    b="${W2[j]##*/}"; b="${b##*\\}"; b="${b%.[Ee][Xx][Ee]}"
    _rv_lc0 "$b"
    case "$REPLY" in bash|sh|zsh|dash|ksh|pwsh|powershell|cmd) return 0;; esac
    j=$((j - 1))
  done
  return 1
}

# _rv_wrapw <text> <depth> — T-487 review round 1: rc 0 (RV_HIT set) when a quoted word that DIRECTLY
# follows eval, -c, -lc, -ic, -lic, -ilc, -Command (either case) or /c — a wrapper's command — writes into
# a protected folder, read as a command of its own: masked, quotes and backslashes stripped, _rv_fwrite
# on both readings (its base is the payload cwd). Only that word is read, never the rest of the call, so
# a commit message elsewhere stays masked. Nested wrappers are read to depth 3, at most 64 words in all.
# Per quote kind one IFS split; inside double quotes a field ending in an odd run of backslashes runs on
# past the escaped quote. The word before each quote is judged on its last 64 characters only.
_rv_wrapw() {
  local s="$1" dp="$2" q t c m mf md i k n b f g=0
  local -a F
  for q in '"' "'"; do
    case "$s" in *"$q"*) ;; *) continue;; esac
    case "$-" in *f*) g=1;; esac
    set -f
    local IFS="$q"
    F=( x${s}x )
    [ "$g" = 1 ] || set +f
    IFS=$' \t\n'
    n=${#F[@]}
    [ "$n" -le 8192 ] || continue
    i=1
    while [ "$i" -lt "$n" ]; do
      t="${F[i-1]}"; [ "$i" != 1 ] || t="${t#x}"; [ "${#t}" -le 256 ] || t="${t: -256}"
      while : ; do case "$t" in *[[:space:]]) t="${t%?}";; *) break;; esac; done
      # review round 2: the word before the quote ends in l (eval), c / C (-c, -ec, /c) or d (-Command)
      case "$t" in *[LlCcDd]) ;; *) i=$((i + 2)); continue;; esac
      _rv_wrapt "$t" || { i=$((i + 2)); continue; }
      c="${F[i]}"; k=$i
      if [ "$q" = '"' ]; then
        while [ $((k + 1)) -lt "$n" ]; do
          f="$c"; b=0
          while [ "$b" -le 64 ]; do case "$f" in *\\) f="${f%\\}"; b=$((b + 1));; *) break;; esac; done
          [ $((b % 2)) = 1 ] || break
          k=$((k + 1)); c="$c\"${F[k]}"
        done
      fi
      i=$((k + 2))
      RV_WRAPN=$((RV_WRAPN + 1)); [ "$RV_WRAPN" -le 64 ] || return 1
      _rv_mask "$c"; m="$REPLY"
      _rv_tr "\"'" '' "$m"; mf="$REPLY"; _rv_tr '\' '' "$mf"; md="$REPLY"; _rv_tr '\' '/' "$mf"; mf="$REPLY"
      if _rv_fwrite "$mf" || { [ "$md" != "$mf" ] && _rv_fwrite "$md"; }; then return 0; fi
      if [ "$dp" -lt 3 ]; then _rv_wrapw "$c" $((dp + 1)) && return 0; fi
    done
  done
  return 1
}

# _rv_ccn — RV_CCN = the last name of $CLAUDE_CONFIG_DIR when it is set, is not `.claude` (that name is
# always read) and has four or more characters; else ''. Read from the hook's own environment, the
# folder Claude Code writes its transcripts under.
_rv_ccn() {
  local c="${CLAUDE_CONFIG_DIR:-}"
  RV_CCN=''
  [ -n "$c" ] && [ "${#c}" -le 4096 ] || return 0
  c="${c//\\//}"
  while : ; do case "$c" in */) c="${c%/}";; *) break;; esac; done
  c="${c##*/}"
  [ "${#c}" -ge 4 ] || return 0
  _rv_lc "$c"; [ "$REPLY" = .claude ] && return 0
  RV_CCN="$c"
}

# _rv_tw <text> — rc 0 when the text names a word of the T-487 targets (either case): claude, projects,
# jsonl, transcript, board, reviews, approvals, decisions, or RV_CCN. One case test, linear.
_rv_tw() {
  case "$1" in
    *[Cc][Ll][Aa][Uu][Dd][Ee]*|*[Pp][Rr][Oo][Jj][Ee][Cc][Tt][Ss]*|*[Jj][Ss][Oo][Nn][Ll]*|*[Tt][Rr][Aa][Nn][Ss][Cc][Rr][Ii][Pp][Tt]*) return 0;;
    *[Bb][Oo][Aa][Rr][Dd]*|*[Rr][Ee][Vv][Ii][Ee][Ww][Ss]*|*[Aa][Pp][Pp][Rr][Oo][Vv][Aa][Ll][Ss]*|*[Dd][Ee][Cc][Ii][Ss][Ii][Oo][Nn][Ss]*) return 0;;
  esac
  [ -n "$RV_CCN" ] || return 1
  local nc=0 rc=1
  shopt -q nocasematch && nc=1
  shopt -s nocasematch
  case "$1" in *"$RV_CCN"*) rc=0;; esac
  [ "$nc" = 1 ] || shopt -u nocasematch
  return "$rc"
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
