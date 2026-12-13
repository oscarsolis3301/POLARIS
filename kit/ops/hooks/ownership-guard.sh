#!/usr/bin/env bash
# POLARIS v5 — Claude Code PreToolUse guard (Edit|Write|MultiEdit|NotebookEdit).
# Two gates, evaluated at write time, BEFORE the write happens:
#   1. RULES (ops/RULES.tsv) — repo policy, binds EVERY session on any branch:
#      path rules forbid writes to danger zones even inside files_owned;
#      content rules scan the text about to be written.
#   2. OWNERSHIP — only inside feat/<ID> Builder worktrees: the path must be in
#      the claimed task's files_owned (same matcher as `polaris verify`).
# Exit 2 = block (stderr goes back to Claude). Exit 0 = allow.
# This is an early tripwire; `polaris verify`/`handoff` remain the authority, so
# the guard FAILS OPEN (exit 0 + warning) when it cannot parse its input.
set -u

IN="$(cat)"                                    # ONE fork; a `read -d ''` loop reads stdin a byte at a time
# Every bash scan of the payload below is O(n²) when its key is late or missing: jstr's leading
# `${s#*"key"}` took 36s on a 150 KB NotebookEdit hunting a file_path it does not have, and 30s on
# an Edit whose new_string sits behind a 150 KB old_string (T-174, measured under load). The path
# fields sit in the first few hundred bytes, ahead of any payload, so bash scans only this head.
# Same answer as scanning IN whenever the value lies inside it (a first occurrence is a first
# occurrence), and a value cut off by the head fails jstr's closing-quote check → the python path.
IN_HEAD="${IN:0:4096}"

# --- SPEED: why this file no longer starts python on every write --------------
# Traced 2026-07-26 with `PS4='+ $EPOCHREALTIME ' bash -x`, sorting the deltas. The hook cost
# 4,045ms per Edit, of which only 537ms was the actual gate:
#     python3 -c pass  probe   559ms      <- the Windows Store stub failing slowly
#     python  -c pass  probe   920ms      <- a real interpreter booting just to prove it exists
#     the parse run itself   ~1,400ms
#     polaris _guard           537ms      <- the only line doing work
# Two fixes, no gate weakened:
#   1. CACHE the interpreter answer, exactly as ops/lib/search.sh::index_engine already does for
#      the index (.polaris/index-engine). The probe cost is real and it is paid once, not per write.
#   2. Do not start python AT ALL unless a CONTENT rule could actually match. path-kind rules and
#      the ownership gate need only file_path + cwd, which bash parses safely below; the write
#      PAYLOAD is needed solely to scan added lines against content-rule patterns.
# A hook that is slow is not merely annoying: at 2x this cost it exceeded its 10s timeout under
# parallel builders, got killed, and FAILED OPEN — silently dropping the ownership gate entirely.
# 2026-09-24 (T-174, ops/contracts/speed.md § 1): it had crept back to 3.2-4.9s. "Could a content
# rule match" was answered as "does ANY content rule exist", so one rule scoped to one file sent
# every write through python; and even without python the hook paid three git processes plus the
# whole `polaris _guard` startup to learn that no rule applies. Now the cheap work comes first:
#   - ONE git process: `rev-parse --show-toplevel --git-common-dir --abbrev-ref HEAD`.
#   - An in-hook RULES prefilter: a builtin `while read` over RULES.tsv with the SAME match_one the
#     CLI uses (sourced from lib/ownership.sh, never copied). The CLI runs only when a rule's scope
#     matches the path, or on a feat/* branch (the ownership gate is the CLI's alone).
#   - The payload only when a CONTENT rule's scope matches: jstr decodes it; python only when
#     jstr cannot (see "the payload" below).
# Nothing here decides a deny. Every verdict is still `polaris _guard`'s; the prefilter only skips
# the call when no rule could fire, and anything it cannot be sure of falls back to calling it.

# --- pure-bash JSON string read (same contract as ops/hooks/readonly-allow.sh) --
# Returns 1 on ANY irregularity so the caller falls back to python rather than guessing. The
# closing-quote-must-be-followed-by-,-or-} check is what makes a truncated read impossible.
jstr() {
  local key="$1" s="$2" rest ch out='' i=0 len after
  rest="${s#*\"$key\"}"
  [ "$rest" = "$s" ] && return 1
  rest="${rest#"${rest%%[![:space:]]*}"}"
  [ "${rest:0:1}" = ":" ] || return 1
  rest="${rest:1}"
  rest="${rest#"${rest%%[![:space:]]*}"}"
  [ "${rest:0:1}" = '"' ] || return 1
  rest="${rest:1}"; len=${#rest}
  while [ "$i" -lt "$len" ]; do
    ch="${rest:i:1}"
    if [ "$ch" = '\' ]; then
      i=$((i + 1)); ch="${rest:i:1}"
      case "$ch" in
        n) out="$out
";;
        t) out="$out	";;
        r) ;;
        '"'|'\'|/) out="$out$ch";;
        *) return 1;;
      esac
      i=$((i + 1)); continue
    fi
    if [ "$ch" = '"' ]; then
      after="${rest:i+1}"; after="${after#"${after%%[![:space:]]*}"}"
      case "${after:0:1}" in ','|'}') REPLY="$out"; return 0;; *) return 1;; esac
    fi
    out="$out$ch"; i=$((i + 1))
  done
  return 1
}

# one-decision § 7 (T-487): the refusal line for a session transcript and its pointer
WG_TLINE="⛔ refused: session transcripts are written only by Claude Code"
# T-487 review round 1: the board's record folders, the shell guard's own line
WG_BLINE="⛔ refused: ops/board/reviews/, approvals/ and decisions/ are written only by ops/polaris"
# _wg_deny — a refusal: the PreToolUse deny object on stdout and WG_LINE on stderr (the caller exits 2)
_wg_deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$WG_LINE"
  printf '%s\n' "$WG_LINE" >&2
}

# --- T-487 addition: no python and a path the fast reader cannot read ------------------------------
# jstr reads only the first 4 KB and no `\uXXXX` escape, so a path after a long content field, or one
# with an escape, used to skip every check on a python-less machine. Before skipping, the raw payload
# (and, on bash 4.2+, its printf %b decoding, which reads \uXXXX) is refused when it names `.polaris`
# with `agents`, or `model-state`, or `.claude` (or the config folder's last name) with `projects`,
# or (review round 1) `ops`, `board` and one of reviews / approvals / decisions, either case. The payload's own *transcript_path value names the transcript folder in every payload,
# so it is blanked first (the key is sought among the first 400 quote-split fields: one IFS split,
# linear). Over-refusal is the accepted cost here: content that merely names a folder is refused too.
_wg_raw1() { # _wg_raw1 <text> → rc 0 + WG_LINE
  local s="$1" k=1 n g=0 cc
  local -a F
  case "$-" in *f*) g=1;; esac
  set -f; local IFS='"'; F=( x${s}x ); [ "$g" = 1 ] || set +f
  n=${#F[@]}
  while [ "$k" -lt "$n" ] && [ "$k" -le 400 ]; do
    case "${F[k]}" in *[Tt][Rr][Aa][Nn][Ss][Cc][Rr][Ii][Pp][Tt]_[Pp][Aa][Tt][Hh])
      case "${F[k+1]:-}" in *[![:space:]:]*) ;; *:*) F[k+2]='';; esac;;
    esac
    k=$((k + 1))
  done
  IFS=' '; s="${F[*]}"
  case "$s" in *.[Pp][Oo][Ll][Aa][Rr][Ii][Ss]*)
    case "$s" in *[Aa][Gg][Ee][Nn][Tt][Ss]*) WG_LINE="⛔ refused: .polaris/agents/ is written only by the review guard"; return 0;; esac;;
  esac
  case "$s" in *[Mm][Oo][Dd][Ee][Ll]-[Ss][Tt][Aa][Tt][Ee]*)
    WG_LINE="⛔ refused: the session's approval mark is written only by the presence hook"
    case "$s" in *.[Tt][Rr][Aa][Nn][Ss][Cc][Rr][Ii][Pp][Tt]*) WG_LINE="$WG_TLINE";; esac
    return 0;;
  esac
  case "$s" in *[Bb][Oo][Aa][Rr][Dd]*)
    case "$s" in *[Rr][Ee][Vv][Ii][Ee][Ww][Ss]*|*[Aa][Pp][Pp][Rr][Oo][Vv][Aa][Ll][Ss]*|*[Dd][Ee][Cc][Ii][Ss][Ii][Oo][Nn][Ss]*)
      case "$s" in *[Oo][Pp][Ss]*) WG_LINE="$WG_BLINE"; return 0;; esac;;
    esac;;
  esac
  case "$s" in *[Pp][Rr][Oo][Jj][Ee][Cc][Tt][Ss]*) ;; *) return 1;; esac
  case "$s" in *.[Cc][Ll][Aa][Uu][Dd][Ee]*) WG_LINE="$WG_TLINE"; return 0;; esac
  cc="${CLAUDE_CONFIG_DIR:-}"; cc="${cc%[/\\]}"; cc="${cc##*[/\\]}"
  if [ "${#cc}" -ge 4 ] && [ "${#cc}" -le 255 ]; then
    local nc=0 rc=1
    shopt -q nocasematch && nc=1
    shopt -s nocasematch
    case "$s" in *"$cc"*) WG_LINE="$WG_TLINE"; rc=0;; esac
    [ "$nc" = 1 ] || shopt -u nocasematch
    return "$rc"
  fi
  return 1
}
_wg_raw() { # rc 0 + WG_LINE when the raw payload, or its decoding, names a protected folder
  local d
  _wg_raw1 "$IN" && return 0
  case "$IN" in *\\[uU]*) ;; *) return 1;; esac
  printf -v d '%b' "$IN" 2>/dev/null || return 1
  _wg_raw1 "$d"
}

# --- parse: bash first --------------------------------------------------------
# file_path + cwd come from jstr. The write PAYLOAD is not read here: only a content rule can use
# it, and whether one applies depends on the repo-relative path, which is known only after git.
# Python parses up front in exactly two cases, and each is the old python path, whole:
#   - bash could not read the path (irregular JSON) — the fall-through below, as before;
#   - this hook re-ran itself with POLARIS_GUARD_PY=1, because a content rule matched and jstr
#     could not decode the payload (see "the payload" further down).
# PAYLOAD=1 means BODY is final: python produced it, or python is absent and it never will.
FILE=""; CWD=""; BODY=""; PAYLOAD=0
if [ "${POLARIS_GUARD_PY:-}" != 1 ]; then
  if jstr file_path "$IN_HEAD"; then FILE="$REPLY"
  elif jstr notebook_path "$IN_HEAD"; then FILE="$REPLY"; fi
  jstr cwd "$IN_HEAD" && CWD="$REPLY"
fi

if [ -z "$FILE" ]; then
PAYLOAD=1
GUARD_TOP0="$(git rev-parse --show-toplevel 2>/dev/null || true)"   # the interpreter cache's home
# --- parse stdin JSON: path + cwd + write payload (schema-tolerant) ----------
# Payload = every string value in tool_input EXCEPT path fields and old_string
# (old_string is existing file text; scanning it would block edits that REMOVE
# a forbidden pattern). Covers Write.content, Edit.new_string, NotebookEdit.
# new_source and MultiEdit edits[].new_string today, and survives field renames.
# `-c pass` proves a REAL interpreter — the Windows Store python3 alias stub
# passes `command -v` but cannot run code, which would silently fail this guard open.
# The answer is CACHED: the two probes cost 1.5s together and never change between writes.
PY=""
PYCACHE=""
[ -n "$GUARD_TOP0" ] && PYCACHE="$GUARD_TOP0/.polaris/guard-py"
if [ -n "$PYCACHE" ] && [ -s "$PYCACHE" ] && [ "${POLARIS_GUARD_TEST_NOPY:-}" != "1" ]; then
  PY="$(cat "$PYCACHE" 2>/dev/null)"
  command -v "$PY" >/dev/null 2>&1 || PY=""      # uninstalled since — re-probe, never trust blindly
fi
if [ -z "$PY" ]; then
  python3 -c pass >/dev/null 2>&1 && PY=python3 || { python -c pass >/dev/null 2>&1 && PY=python; }
  [ -n "$PY" ] && [ -n "$PYCACHE" ] && {
    mkdir -p "$(dirname "$PYCACHE")" 2>/dev/null
    printf '%s' "$PY" > "$PYCACHE" 2>/dev/null || true; }
fi
[ "${POLARIS_GUARD_TEST_NOPY:-}" = "1" ] && PY=""
if [ -z "$PY" ]; then
  # Degrade, do not disappear. Without python we cannot read the write PAYLOAD, so content rules
  # cannot be scanned — but file_path/cwd may still have parsed in bash above, and the path and
  # ownership gates are the ones that stop a Builder writing outside its lane. Run what we can.
  # (Previously this exited 0 and dropped ALL THREE gates on any python-less machine.)
  if [ -z "$FILE" ]; then
    jstr file_path "$IN_HEAD" && FILE="$REPLY"
    [ -n "$FILE" ] || { jstr notebook_path "$IN_HEAD" && FILE="$REPLY"; }
    jstr cwd "$IN_HEAD" && CWD="$REPLY"
  fi
  if [ -z "$FILE" ]; then
    if _wg_raw; then                           # T-487: refuse on the names before skipping
      _wg_deny
      exit 2
    fi
    echo "polaris-guard: no python and the payload did not parse — write-guard skipped (verify/handoff still enforces ownership + rules)" >&2
    exit 0
  fi
  echo "polaris-guard: no python — path + ownership gates ENFORCED, content rules not scanned (verify/handoff still scans them)" >&2
  BODY=""
else
PARSED="$(printf '%s' "$IN" | "$PY" -c '
import json,sys,tempfile
try:
    d=json.load(sys.stdin); ti=d.get("tool_input") or {}
    p=ti.get("file_path") or ti.get("notebook_path") or ""
    skip={"file_path","notebook_path","old_string"}
    parts=[]
    def walk(o):
        if isinstance(o,dict):
            for k,v in o.items():
                if k in skip: continue
                walk(v)
        elif isinstance(o,list):
            for v in o: walk(v)
        elif isinstance(o,str):
            parts.append(o)
    walk(ti)
    body=""
    if parts:
        f=tempfile.NamedTemporaryFile(mode="w",delete=False,prefix="polaris-guard-",suffix=".txt")
        f.write("\n".join(parts)); f.close(); body=f.name
    print(p); print(d.get("cwd") or ""); print(body)
except Exception:
    pass
')" || PARSED=""
FILE="$(printf '%s\n' "$PARSED" | sed -n 1p)"
CWD="$(printf '%s\n' "$PARSED" | sed -n 2p)"
BODY="$(printf '%s\n' "$PARSED" | sed -n 3p)"
fi
fi
cleanup() { [ -n "$BODY" ] && rm -f "$BODY" 2>/dev/null; }
trap cleanup EXIT
[ -n "$FILE" ] || exit 0                       # nothing path-like to police
[ -n "$CWD" ] || CWD="$PWD"                    # what $(pwd) printed, minus the subshell

# --- review-gate § 14: the two folders only a hook writes ----------------------------------------
# The review guard (review-guard.sh, § 12) refuses SHELL writes into the builder record
# (<x>/.polaris/agents/) and the presence hook's approval mark (<state> = the folder below); this is the
# same refusal for Write, Edit, MultiEdit and NotebookEdit. The kit's hooks write both from inside their
# own process, never through a tool call, so nothing legitimate is refused. It runs BEFORE git: the
# state folder lies outside every repo, and a non-repo cwd must not stand this check down.
# Folding, builtins only and linear in the path (no fork, no `${s//x/y}` / `${s#*x}` on the path): one
# IFS split on `/` AND `\`, then a loop over the parts — `.` and empty parts dropped, `..` removes the
# part before it (never past the root). Roots: `C:` / `C:\` / `/c/` / `\\?\C:\` / `\\.\C:\` are drive c;
# any other leading separator (`/x`, `//server/share`) is the posix root; `~` is $HOME; a relative path
# (and a drive-relative `C:x`) is joined to the payload's cwd. Names compare case-blind with both cases
# spelled out (no nocasematch), and a part's trailing dots and blanks are ignored, as Windows ignores
# them (`agents.` IS `agents` there). The shell is never run, so `$VAR` and globs are taken as written.
# Out of reach, as for the shell route: symlinks, junctions, 8.3 short names and mount points.
_wg_part() { # _wg_part <part> -> REPLY: the part as Windows names it (trailing dots/blanks dropped)
  REPLY="$1"
  [ "${#REPLY}" -le 255 ] || return 0            # longer is no file name anywhere — never a match
  while :; do case "$REPLY" in *[.\ ]) REPLY="${REPLY%?}";; *) break;; esac; done
}
# The folded parts live in scalars _wg_s0 … (printf -v / ${!name}): a hashed name lookup is O(1) on
# every bash, where an indexed array read or overwrite walks the list on bash 3.2 (O(n²) in all).
_wg_fold() { # _wg_fold <path> <base> -> WG_R (root: '' · / · <drive>:) + _wg_s0.._wg_s<WG_N-1>
  local p="$1" c g=0 IFS='/\'
  local -a P
  WG_R=''; WG_N=0
  case "$p" in
    [/\\][/\\][?.][/\\][A-Za-z]:|[/\\][/\\][?.][/\\][A-Za-z]:[/\\]*) c="${p:4:1}"; p="${p:6}";;
    [A-Za-z]:|[A-Za-z]:[/\\]*) c="${p:0:1}"; p="${p:2}";;
    [/\\][A-Za-z]|[/\\][A-Za-z][/\\]*) c="${p:1:1}"; p="${p:2}";;
    [/\\]*) c=/;;
    '~'|'~'[/\\]*) if [ -n "${HOME:-}" ]; then _wg_fold "$HOME" ''; p="${p:1}"; else _wg_fold "$2" ''; fi; c='';;
    [A-Za-z]:*) _wg_fold "$2" ''; c=''; p="${p:2}";;
    *) [ -z "$2" ] || _wg_fold "$2" ''; c='';;
  esac
  case "$c" in
    '') ;;
    /) WG_R=/;;
    *) case "$c" in [A-Z]) lc "$c"; c="$REPLY";; esac; WG_R="$c:";;
  esac
  case "$-" in *f*) g=1;; esac
  set -f; P=( $p ); [ "$g" = 1 ] || set +f
  [ "${#P[@]}" -gt 0 ] || return 0
  for c in "${P[@]}"; do
    case "$c" in
      ''|.) ;;
      ..) ((WG_N > 0)) && ((WG_N--));;
      *) printf -v "_wg_s$WG_N" '%s' "$c"; ((WG_N++));;
    esac
  done
  return 0
}
_wg_broot() { # _wg_broot <n> — review round 2: rc 0 when the root plus the first <n> folded parts are a
  # project root, the folder holding ops/polaris or ops/CONVENTIONS.md (the board is <root>/ops/board), so
  # src/ops/board/reviews/ is a product folder. Two file tests, no fork.
  local r="$WG_R" j=0 n
  case "$r" in ?:) r="$r/";; esac
  while [ "$j" -lt "$1" ]; do
    n="_wg_s$j"
    case "$r" in ''|*/) r="$r${!n}";; *) r="$r/${!n}";; esac
    j=$((j + 1))
  done
  [ -n "$r" ] || r=.
  [ -f "$r/ops/polaris" ] || [ -f "$r/ops/CONVENTIONS.md" ]
}
_wg_check() { # rc 0 + WG_LINE when FILE resolves into either folder (or IS one); rc 1 otherwise
  local i a b k r n
  local -a T
  WG_LINE=''
  # Only a path, cwd or home that spells `agents` or `model-state` (either case) can resolve into a
  # folder: every resolved part comes from those three, and the state folder's last part is model-state.
  # Anything else — nearly every write — skips the fold. One case match each, no scan-and-cut.
  a="$FILE"; case "$FILE" in /*|\\*|[A-Za-z]:[/\\]*) ;; '~'*) a="$a/${HOME:-}/$CWD";; *) a="$a/$CWD";; esac
  case "$a" in
    *[Aa][Gg][Ee][Nn][Tt][Ss]*|*[Mm][Oo][Dd][Ee][Ll]-[Ss][Tt][Aa][Tt][Ee]*|*[Bb][Oo][Aa][Rr][Dd]*) ;;
    *) return 1;;
  esac
  # the resolved state folder — the presence lib's own spelling (_presence_file); its parts (few,
  # short) trimmed and lowercased into T
  _wg_fold "${POLARIS_HOME:-${CLAUDE_CONFIG_DIR:-${HOME:-}/.claude}/polaris}/model-state" "$PWD"
  r="$WG_R"; k="$WG_N"
  for ((i = 0; i < k; i++)); do n="_wg_s$i"; _wg_part "${!n}"; lc "$REPLY"; T[i]="$REPLY"; done
  _wg_fold "$FILE" "$CWD"
  [ "$WG_N" -gt 0 ] || return 1
  # 1 + 2b: the name pairs, under any root; the leftmost pair decides, as in review-guard.sh. A part
  # that cannot start either name costs one case test.
  for ((i = 0; i < WG_N; i++)); do
    n="_wg_s$i"
    case "${!n}" in
      .[Pp]*|[Pp][Oo]*)
        _wg_part "${!n}"; a="$REPLY"
        case "$a" in
          .[Pp][Oo][Ll][Aa][Rr][Ii][Ss]|[Pp][Oo][Ll][Aa][Rr][Ii][Ss])
            if [ $((i + 1)) -lt "$WG_N" ]; then
              n="_wg_s$((i + 1))"; _wg_part "${!n}"; b="$REPLY"
              case "$a:$b" in
                .*:[Aa][Gg][Ee][Nn][Tt][Ss]) WG_LINE="⛔ refused: .polaris/agents/ is written only by the review guard"; return 0;;
                [!.]*:[Mm][Oo][Dd][Ee][Ll]-[Ss][Tt][Aa][Tt][Ee]) WG_LINE="⛔ refused: the session's approval mark is written only by the presence hook"; return 0;;
              esac
            fi;;
        esac;;
      # T-487 review round 1: ops/board/<reviews|approvals|decisions>, the folder itself or inside it
      [Oo][Pp]*)
        _wg_part "${!n}"
        case "$REPLY" in [Oo][Pp][Ss]) ;; *) continue;; esac
        [ $((i + 2)) -lt "$WG_N" ] || continue
        n="_wg_s$((i + 1))"; _wg_part "${!n}"
        case "$REPLY" in [Bb][Oo][Aa][Rr][Dd]) ;; *) continue;; esac
        n="_wg_s$((i + 2))"; _wg_part "${!n}"
        case "$REPLY" in
          [Rr][Ee][Vv][Ii][Ee][Ww][Ss]|[Aa][Pp][Pp][Rr][Oo][Vv][Aa][Ll][Ss]|[Dd][Ee][Cc][Ii][Ss][Ii][Oo][Nn][Ss])
            _wg_broot "$i" && { WG_LINE="$WG_BLINE"; return 0; };;
        esac;;
    esac
  done
  # 2a: inside the resolved state folder (or the folder itself): same root, the same first k parts
  [ "$k" -gt 0 ] && [ "$WG_N" -ge "$k" ] && [ "$r" = "$WG_R" ] || return 1
  for ((i = 0; i < k; i++)); do
    n="_wg_s$i"; _wg_part "${!n}"
    [ "${#REPLY}" = "${#T[i]}" ] || return 1     # lengths first: only short parts are lowercased
    lc "$REPLY"; [ "$REPLY" = "${T[i]}" ] || return 1
  done
  WG_LINE="⛔ refused: the session's approval mark is written only by the presence hook"
}
# --- one-decision § 7 (T-487): session transcripts ------------------------------------------------
# The owner's typed answer to a decision is read from this session's transcript, so a tool call may not
# write one: a resolved path whose last part ends `.jsonl` and that has a `projects` part below a
# `.claude` part; or that lies under $CLAUDE_CONFIG_DIR/projects; or that equals the path in the
# presence hook's pointer <state>/<sid>.transcript, or the payload's own transcript_path. The pointer
# itself lies in the state folder (§ 14 rule 2 above); a `.transcript` name there gets this line too.
# Only a path that spells `jsonl` pays the fold. Same folding, same case-blind compare, as _wg_check.
_wg_save() { # the current fold, each part trimmed and lowercased, into _wg_f0 … (a part over 255 never matches)
  local i n
  for ((i = 0; i < WG_N; i++)); do
    n="_wg_s$i"; _wg_part "${!n}"
    if [ "${#REPLY}" -le 255 ]; then lc "$REPLY"; else REPLY=/; fi
    printf -v "_wg_f$i" '%s' "$REPLY"
  done
}
_wg_same() { # _wg_same <path> <base> <root> <n> — rc 0 when <path> folds to exactly the saved parts
  local i n
  _wg_fold "$1" "$2"
  [ "$WG_R" = "$3" ] && [ "$WG_N" = "$4" ] || return 1
  for ((i = 0; i < WG_N; i++)); do
    n="_wg_s$i"; _wg_part "${!n}"
    [ "${#REPLY}" -le 255 ] || return 1
    lc "$REPLY"; n="_wg_f$i"; [ "$REPLY" = "${!n}" ] || return 1
  done
}
_wg_tcheck() { # rc 0 + WG_LINE when FILE is a session transcript; rc 1 otherwise
  local i n a fr fn k sid t
  WG_LINE=''
  case "$FILE" in *[Jj][Ss][Oo][Nn][Ll]*) ;; *) return 1;; esac
  _wg_fold "$FILE" "$CWD"; fr="$WG_R"; fn="$WG_N"
  [ "$fn" -gt 0 ] || return 1
  _wg_save
  n="_wg_f$((fn - 1))"; a="${!n}"
  case "$a" in *::\$data) a="${a%::*}"; _wg_part "$a"; a="$REPLY";; esac
  case "$a" in *.jsonl) ;; *) return 1;; esac
  WG_LINE="$WG_TLINE"
  # a `.claude` part, then a `projects` part below it (before the last part)
  k=0
  for ((i = 0; i < fn - 1; i++)); do
    n="_wg_f$i"
    case "$k:${!n}" in 0:.claude) k=1;; 1:projects) return 0;; esac
  done
  # under the resolved $CLAUDE_CONFIG_DIR/projects
  if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
    _wg_fold "$CLAUDE_CONFIG_DIR" "$PWD"
    if [ "$WG_R" = "$fr" ] && [ "$fn" -gt $((WG_N + 1)) ]; then
      k=0
      for ((i = 0; i < WG_N; i++)); do
        n="_wg_s$i"; _wg_part "${!n}"
        [ "${#REPLY}" -le 255 ] || { k=1; break; }
        lc "$REPLY"; n="_wg_f$i"; [ "$REPLY" = "${!n}" ] || { k=1; break; }
      done
      n="_wg_f$WG_N"; [ "$k" = 0 ] && [ "${!n}" = projects ] && return 0
    fi
  fi
  # the path the pointer names, and the payload's own transcript_path
  sid=''; jstr session_id "$IN_HEAD" && sid="$REPLY"
  case "$sid" in ''|*[!A-Za-z0-9_-]*) ;; *)
    if [ -n "${CLAUDE_CONFIG_DIR:-${HOME:-}}" ]; then
      t=''; { IFS= read -r t < "${POLARIS_HOME:-${CLAUDE_CONFIG_DIR:-${HOME:-}/.claude}/polaris}/model-state/$sid.transcript"; } 2>/dev/null
      t="${t%$'\r'}"
      [ -n "$t" ] && [ "${#t}" -le 4096 ] && _wg_same "$t" "$PWD" "$fr" "$fn" && return 0
    fi;;
  esac
  t=''; jstr transcript_path "$IN_HEAD" && t="$REPLY"
  [ -n "$t" ] && _wg_same "$t" "$PWD" "$fr" "$fn" && return 0
  WG_LINE=''
  return 1
}
# (run right after lc below is defined — the first check on the path, before norm and git)

# --- normalize (best effort for Windows-style paths) -------------------------
# REPLY-returning, not stdout-returning, and pure bash: `x="$(norm "$x")"` forks a subshell even
# for a shell function, and a fork is ~80ms here. Six of them were 480ms of every write. Same
# reason `lc` no longer pipes to tr. Bash 3.2 (macOS default) has no ${v,,}, hence the char loop —
# it is O(path length) of in-process string ops, which is free next to one fork.
lc() { # -> REPLY
  local s="$1" out='' c i
  local up='ABCDEFGHIJKLMNOPQRSTUVWXYZ' lo='abcdefghijklmnopqrstuvwxyz'
  while [ -n "$s" ]; do
    c="${s:0:1}"; s="${s:1}"
    i="${up%%"$c"*}"
    [ "$i" != "$up" ] && c="${lo:${#i}:1}"
    out="$out$c"
  done
  REPLY="$out"
}
norm() { # -> REPLY
  local s="${1//\\//}"
  case "$s" in [A-Za-z]:/*) lc "${s:0:1}"; s="/$REPLY${s:2}";; esac
  REPLY="$s"
}
WG_HIT=0
if _wg_check; then                             # review-gate § 14 (the functions above)
  WG_HIT=1
  case "$WG_LINE" in *"approval mark"*) ;; *) WG_N=0;; esac   # only the state folder holds the pointer
  if [ "$WG_N" -gt 0 ]; then                   # T-487: the transcript pointer <state>/<sid>.transcript
    n="_wg_s$((WG_N - 1))"; _wg_part "${!n}"
    case "$REPLY" in *.[Tt][Rr][Aa][Nn][Ss][Cc][Rr][Ii][Pp][Tt]) WG_LINE="$WG_TLINE";; esac
  fi
elif _wg_tcheck; then                          # one-decision § 7: a session transcript
  WG_HIT=1
fi
if [ "$WG_HIT" = 1 ]; then
  _wg_deny
  exit 2                                       # exit 2 as well: dispatch.sh appends a pending note to
fi                                             # a child's stdout on rc 0, which would spoil the JSON
norm "$FILE"; FILE="$REPLY"
norm "$CWD";  CWD="$REPLY"

# --- repo + repo-relative path ------------------------------------------------
# Git on Windows prints toplevel/worktree as `C:/...` while FILE/CWD normalize
# to `/c/...` — norm() BOTH sides or every in-repo path looks "outside the repo".
# ONE rev-parse fetches ALL THREE values it needs (toplevel, common dir, branch), one per line, in
# argument order; splitting them in bash is free, whereas each extra `git rev-parse` is another
# process on every single write. See the SPEED note above: at 2x the budget this hook was killed at
# its timeout and FAILED OPEN, dropping the gate silently. A failure (no repo, unborn HEAD) exits 0
# exactly as the separate branch lookup used to.
GITINFO="$(git -C "$CWD" rev-parse --show-toplevel --git-common-dir --abbrev-ref HEAD 2>/dev/null)" || exit 0
TOP="${GITINFO%%$'\n'*}"; GITINFO="${GITINFO#*$'\n'}"
GCD="${GITINFO%%$'\n'*}"; BR="${GITINFO#*$'\n'}"
[ "$GCD" = "$BR" ] && GCD=""                   # short output (git too old for --git-common-dir)
norm "$TOP"; TOP="$REPLY"
norm "$GCD"; GCD="$REPLY"
# --git-common-dir prints RELATIVE to $CWD inside the primary (".git", "../.git") and absolute from
# a linked worktree. Anchor the relative form; leftover `..` segments are fine for the -d tests.
case "$GCD" in ''|/*) ;; *) GCD="$CWD/$GCD";; esac
# The CLI and its lib through the repo-or-kit lookup (doc-server § 2): the repo's copy wins, else the
# kit this hook ships in. A repo with no copy is POLARIS only when its state says so (CONVENTIONS).
[ -e "$TOP/ops/polaris" ] && KPL="$TOP/ops/polaris" || KPL="${BASH_SOURCE[0]%/*}/../polaris"
[ -e "$TOP/ops/lib" ] && KLIB="$TOP/ops/lib" || KLIB="${BASH_SOURCE[0]%/*}/../lib"
[ -x "$KPL" ] || exit 0                        # not a POLARIS repo — stand down
[ -e "$TOP/ops/polaris" ] || [ -f "$TOP/ops/CONVENTIONS.md" ] || exit 0
# WHERE ARE WE? Pure string ops. The worktree layout .polaris/wt/<ID> spells out BOTH the task ID
# and the primary checkout, so neither answer needs `git worktree list` (~460ms).
WT_ID=""; PRIMARY=""
case "$TOP" in
  */.polaris/wt/*) WT_ID="${TOP##*/}"; PRIMARY="${TOP%/.polaris/wt/*}";;
  *) PRIMARY="$TOP";;
esac
[ -n "$WT_ID" ] && : 2>/dev/null > "$PRIMARY/.git/worktrees/$WT_ID/polaris-beat" || true
[ -n "$PRIMARY" ] && { [ -x "$PRIMARY/ops/polaris" ] || [ -f "$PRIMARY/ops/CONVENTIONS.md" ]; } || PRIMARY=""   # odd layout → resolve it lazily
case "$FILE" in /*) ABS="$FILE";; *) ABS="$CWD/$FILE";; esac
# Prefix-match case-INSENSITIVELY (Windows + macOS default are case-insensitive filesystems, and
# Claude Code may hand us a cwd/path whose segments differ in case from git's toplevel). Compare on
# lowercased copies, but slice REL from the ORIGINAL-case ABS so files_owned matching stays exact.
REL=""; lc "$ABS"; ABS_LC="$REPLY"; lc "$TOP"; TOP_LC="$REPLY"
case "$ABS_LC" in
  "$TOP_LC"/*) REL="${ABS:$((${#TOP}+1))}";;
  *)
    # LAZY: `git worktree list` costs ~460ms and only matters when the write is NOT under this
    # worktree's own toplevel — i.e. a Builder in .polaris/wt/<ID> touching the primary checkout.
    # Resolving it eagerly taxed every ordinary write to answer a question they never ask.
    # Usually free now: the .polaris/wt/<ID> toplevel already named the primary above.
    if [ -z "$PRIMARY" ]; then
      PRIMARY="$(git -C "$CWD" worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
      [ -n "$PRIMARY" ] && { norm "$PRIMARY"; PRIMARY="$REPLY"; }
    fi
    if [ -n "$PRIMARY" ]; then
      lc "$PRIMARY"
      case "$ABS_LC" in "$REPLY"/*) REL="${ABS:$((${#PRIMARY}+1))}";; esac
    fi;;
esac
if [ -z "$REL" ]; then
  case "$BR" in feat/*) ;; *) exit 0;; esac    # non-Builder sessions may write outside the repo
  echo "polaris-guard BLOCKED: $ABS is outside this repo. Task ${BR#feat/} may only write its files_owned." >&2
  exit 2
fi

# --- the primary checkout is not a lane ---------------------------------------
# The ownership gate below keys off the CURRENT DIRECTORY's branch, so a session that never
# entered its worktree sits in the primary on `main` with the ownership system fully disengaged —
# the exact state five colliding sessions were in. Contract: ops/contracts/shared-checkout.md § v2.2.
# Three conditions, cheapest first: (a) cwd is the primary worktree, (b) HEAD is not feat/*,
# (c) at least one task lock dir exists under <git-common-dir>/polaris-locks (a builder is live).
# The allowlist is checked FIRST and the answer to every unknown is ALLOW: PLANNER, INTEGRATOR,
# CONDUCTOR and EVOLVE legitimately write in the primary, and a gate that blocks them is worse than
# the bug it fixes. This NEVER returns the ownership rc — anything it does not deny falls through
# to today's exact behavior. No locks (INIT, a lone PLANNER, an empty board) = no gate: an accepted
# trade, recorded in the contract. Costs zero forks unless a write is already a deny candidate.
# rc 0 = allow / not our business · rc 2 = deny.
primary_gate() {
  [ -n "$WT_ID" ] && return 0                  # inside .polaris/wt/<ID> — the branch gate owns this
  case "$BR" in feat/*) return 0;; esac        # a feat/* HEAD is the branch gate's business
  case "$REL" in                               # primary-role surfaces, checked FIRST
    ops/board/*|ops/contracts/*|.polaris/*) return 0;;
    ops/*.md) case "${REL#ops/}" in */*) ;; *) return 0;; esac;;   # top-level ops docs only
  esac
  [ -n "$GCD" ] || return 0
  local d hit=""
  for d in "$GCD"/polaris-locks/*/; do
    [ -d "$d" ] || continue                    # no match — bash leaves the pattern verbatim
    case "${d%/}" in */.int-lease|*/.board-mutex) continue;; esac
    hit=1; break
  done
  [ -n "$hit" ] || return 0                    # nobody is building — nothing to collide with
  git -C "$TOP" ls-files --error-unmatch -- "$REL" >/dev/null 2>&1 || return 0   # untracked scratch
  { echo "polaris-guard BLOCKED: '$REL' is tracked source in the SHARED primary checkout, and a task lock is live."
    echo 'builders never edit the shared primary — claim a task and work in its worktree: bash ops/polaris claim, then cd .polaris/wt/<ID>'
    echo "Already claimed one? Then you are simply in the wrong directory: cd .polaris/wt/<ID> and re-run there."
    echo "Primary-role surfaces stay open: ops/board/ · ops/contracts/ · ops/*.md · .polaris/ · anything untracked."
  } >&2
  return 2
}
primary_gate || exit 2
case "$BR" in feat/*) ID="${BR#feat/}";; *) ID="-";; esac

# --- RULES prefilter: could any rule fire on REL? ------------------------------
# Only a rule whose scope matches REL can deny, so the CLI is asked only then. Same fields, same
# kinds, same matcher as lib/ownership.sh::rule_scan_path + rule_scan_content_file — match_one is
# SOURCED from the lib `_guard` itself loads (function definitions only), never copied. Zero
# processes: one pass of builtin `read` over the file. Each line is read whole, stripped of every
# CR (rules_lines' `tr -d '\r'`), then split on tabs by word splitting under `set -f` — the same
# field rules as the CLI's `IFS=<tab> read` (runs of tabs are one separator), with no heredoc.
#   HIT=1        a path/ask/content rule's scope matches REL → `polaris _guard` answers.
#   NEED_BODY=1  a content rule WITH a pattern matches → it also needs the payload.
# Both start at 1, the worst case, which is the old behavior: the CLI decides, payload in hand.
# They drop only when this hook reads the SAME RULES.tsv the CLI will. The CLI finds it from ITS
# cwd (this process's) via `git worktree list` → <primary>/ops/RULES.tsv, so: this process sits in
# the payload's cwd, and PRIMARY's .git IS the common dir. Without the lib's matcher — or with no
# core.sh beside it — the CLI is always called: a CLI that cannot start denies, and skipping it
# must never turn that deny into an allow; NEED_BODY then falls back to the old test (any content
# rule with a pattern, whatever its scope).
HIT=1; NEED_BODY=1
if [ -n "$PRIMARY" ] && [ -n "$GCD" ] && [ "$PWD" -ef "$CWD" ] && [ "$PRIMARY/.git" -ef "$GCD" ]; then
  MATCH=0
  [ -f "$KLIB/core.sh" ] && [ -f "$KLIB/ownership.sh" ] \
    && . "$KLIB/ownership.sh" 2>/dev/null && declare -F match_one >/dev/null && MATCH=1
  RF="$PRIMARY/ops/RULES.tsv"
  if [ ! -e "$RF" ]; then                      # absent = no rules, exactly as rules_lines reads it
    HIT=0; NEED_BODY=0
  elif [ -f "$RF" ] && [ -r "$RF" ]; then
    HIT=0; NEED_BODY=0; CR=$'\r'; R_IFS="$IFS"; set -f
    while IFS= read -r R_LINE || [ -n "$R_LINE" ]; do
      R_LINE="${R_LINE//$CR/}"
      IFS=$'\t'; set -- $R_LINE; IFS="$R_IFS"
      R_SCOPE="${1-}"; R_KIND="${2-}"; R_PAT="${3-}"
      case "$R_SCOPE" in '#'*) continue;; esac                   # rules_lines drops comments
      case "$R_KIND" in path|ask|content) ;; *) continue;; esac  # the only kinds the CLI reads
      [ "$MATCH" -eq 0 ] || match_one "$REL" "$R_SCOPE" || continue
      HIT=1
      [ "$R_KIND" = content ] && [ -n "$R_PAT" ] && [ "$R_PAT" != "-" ] && NEED_BODY=1
    done 2>/dev/null < "$RF"
    set +f
  fi                                           # anything else (unreadable, not a file): both stay 1
  [ "$MATCH" -eq 1 ] || HIT=1                  # no matcher → the CLI answers, RULES.tsv or not
fi
# THE fast exit: a non-Builder write no rule scopes. A feat/* branch never takes it — the
# ownership gate is the CLI's alone, whatever the rules say.
[ "$ID" = "-" ] && [ "$HIT" -eq 0 ] && exit 0

# --- the payload: only for a content rule whose scope matched -------------------
# Edit.new_string / Write.content, decoded by jstr: the same decoder that read the path, and it
# returns 1 on anything it cannot decode EXACTLY (\u, \b, \f escapes) instead of guessing. Python
# is still the answer when jstr is not: a \u escape; MultiEdit / NotebookEdit / an unknown tool,
# whose payload spans fields jstr does not walk; an input past 4 KB, where jstr's char loop costs
# more than python's start (measured under load: 4 KB 430ms, 16 KB 5.6s, 64 KB 80s) and its key
# scan goes quadratic (see IN_HEAD); or no common dir to write the payload file into. Every one of
# those RE-RUNS this hook with POLARIS_GUARD_PY=1, which is the old python path, whole — never a
# partial payload. `${#IN}` is a length, not a scan: 0ms at 150 KB.
if [ "$NEED_BODY" -eq 1 ] && [ "$PAYLOAD" -eq 0 ]; then
  KEY=""
  jstr tool_name "$IN_HEAD" && case "$REPLY" in Write) KEY=content;; Edit) KEY=new_string;; esac
  if [ -n "$KEY" ] && [ "${#IN}" -le 4096 ] && [ -n "$GCD" ] && [ -d "$GCD" ]; then
    if jstr "$KEY" "$IN"; then
      PAYLOAD=1
      if [ -n "$REPLY" ]; then                 # empty payload = nothing to scan, as `-s` reads it
        BODY="$GCD/polaris-guard-$$.txt"
        { printf '%s' "$REPLY" > "$BODY"; } 2>/dev/null || { cleanup; BODY=""; PAYLOAD=0; }
      fi
    fi
  fi
  [ "$PAYLOAD" -eq 1 ] || { export POLARIS_GUARD_PY=1; exec bash "$0" <<<"$IN"; }
fi

# --- both gates in ONE polaris startup ----------------------------------------
# RULES (every session, every branch) then OWNERSHIP (only inside a Builder worktree, feat/<ID>).
# Same checks, same order as the old two-call form — but one process. Each polaris startup is
# ~3.8s on Windows/Git Bash, so two calls put a Builder's write at ~7.6s against this hook's
# timeout; at the ceiling the hook is killed and FAILS OPEN, dropping the ownership gate silently.
# rc: 0 clean · 1 a rule denies · 3 not in files_owned.
MSG="$("$KPL" _guard "$REL" "$ID" "$BODY" 2>&1 >/dev/null)"; RC=$?
[ "$RC" -eq 0 ] && exit 0
if [ "$RC" -eq 1 ]; then
  { printf '%s\n' "$MSG"
    echo "polaris-guard BLOCKED by ops/RULES.tsv. Rules bind even inside files_owned."
    # Pinned verbatim by ops/contracts/ask-approval.md § Pinned phrasing — single-quoted so the
    # backticks stay literal. An `ask` rule denies exactly like `path` until the approval is on the
    # task, so the cheapest correct outcome is naming it before the heavier "the rule is wrong".
    echo 'If a human has already approved this, it belongs on the task: `polaris approve <ID> <scope> -m "why"` — a Builder cannot run it.'
    echo "If the rule is wrong, that is a HUMAN decision: propose the change, do not work around it."
  } >&2
  exit 2
fi
{
  echo "polaris-guard BLOCKED: '$REL' is NOT in task $ID's files_owned."
  echo "Allowed: files_owned patterns · ops/board/active/$ID.md (Notes) · ops/board/backlog/IDEAS.md."
  echo "If you truly need this file: STOP and hand back — bash ops/polaris release $ID --to blocked -m \"needs <path>\""
} >&2
exit 2
