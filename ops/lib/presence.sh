# POLARIS lib/presence.sh — is the owner here, or did they approve the plan and leave?
# Sourced by ops/polaris (the lib loader). ops/contracts/away.md § 2.3–2.4.
# The hook ops/hooks/presence-guard.sh writes the state; this file only reads it (and appends plan
# slugs to an approval already on record). Files, one pair per session, beside model-guard.sh's:
#   $HOME/.claude/polaris/model-state/<sid>.mode      one line: the last permission_mode seen
#   $HOME/.claude/polaris/model-state/<sid>.approved  line 1: approval epoch · lines 2+: plan slugs
# A Bash call has no payload, so <sid> is $CLAUDE_CODE_SESSION_ID and the mode is <sid>.mode.
# away ⇔ <sid> valid AND the mode is auto | bypassPermissions | dontAsk — never-stall § 11.1: auto
# mode alone counts as away; <sid>.approved only picks the why line.
# Anything else, every unknown included, is here. Builtins only: no fork.

_presence_file() { # sets PRESENCE_F to the state path without extension, or empty when there is none
  PRESENCE_F=""
  case "${CLAUDE_CODE_SESSION_ID:-}" in ''|*[!A-Za-z0-9_-]*) return 0;; esac
  [ -n "${CLAUDE_CONFIG_DIR:-${HOME:-}}" ] || return 0   # no home at all → no state (presence-guard.sh's test)
  PRESENCE_F="${POLARIS_HOME:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/polaris}/model-state/$CLAUDE_CODE_SESSION_ID"
}

_presence_state() { # sets PRESENCE (away|here) and PRESENCE_WHY. rc 0 always.
  local m=""
  PRESENCE=here; PRESENCE_WHY="no session id"
  case "${CLAUDE_CODE_SESSION_ID:-}" in ''|*[!A-Za-z0-9_-]*) return 0;; esac
  _presence_file
  if [ -z "$PRESENCE_F" ]; then PRESENCE_WHY="no plan approved in this session"; return 0; fi
  { IFS= read -r m < "$PRESENCE_F.mode"; } 2>/dev/null || true   # set -e: a missing file is no mode
  m="${m%$'\r'}"
  if [ ! -f "$PRESENCE_F.approved" ]; then
    # never-stall § 11.1: auto mode alone counts as away; any other mode keeps today's answer.
    case "$m" in
      auto|bypassPermissions|dontAsk)
        PRESENCE=away; PRESENCE_WHY="this session runs in $m mode — auto mode counts as away";;
      *) PRESENCE_WHY="no plan approved in this session";;
    esac
    return 0
  fi
  case "$m" in
    auto|bypassPermissions|dontAsk)
      PRESENCE=away; PRESENCE_WHY="the plan was approved and this session runs in $m mode";;
    '') PRESENCE_WHY="this session's mode is unknown";;
    *)  PRESENCE_WHY="this session runs in $m mode";;
  esac
  return 0
}

_presence_away() { # rc 0 iff the owner is away
  _presence_state
  [ "$PRESENCE" = away ]
}

_presence_has() { # _presence_has <slug> — rc 0 iff <slug> is on lines 2+ of $PRESENCE_F.approved. Only a
  # real slug can match: `#spent` (amend-T-434) and any other non-slug line never do.
  local l="" n=0
  case "${1:-}" in ''|*[!A-Za-z0-9._-]*) return 1;; esac
  [ -n "$PRESENCE_F" ] || return 1
  while IFS= read -r l || [ -n "$l" ]; do
    n=$((n + 1)); [ "$n" -gt 1 ] || continue
    [ "${l%$'\r'}" = "$1" ] && return 0
  done < "$PRESENCE_F.approved"
  return 1
} 2>/dev/null

_presence_bind() { # _presence_bind <slug> — bind a plan slug to the approval on record. rc 0 always.
  _presence_file
  case "${1:-}" in ''|*[!A-Za-z0-9._-]*) return 0;; esac
  [ -n "$PRESENCE_F" ] && [ -f "$PRESENCE_F.approved" ] || return 0
  _presence_has "$1" && return 0
  { printf '%s\n' "$1" >> "$PRESENCE_F.approved"; } 2>/dev/null || true
  return 0
}

_presence_covers() { # _presence_covers <slug> — rc 0 iff away AND <slug> is bound to the approval
  _presence_away || return 1
  _presence_file
  _presence_has "${1:-}"
}

_presence_mark() { # sets PRESENCE_MARK_EPOCH and PRESENCE_MARK_SRC (auto|plan) from line 1 of this session's
  # mark; rc 1 (both empty) when there is no mark. The kit writes line 1 as `<epoch>` (pg_approve, the
  # desktop re-entry) or `<epoch> auto` (never-stall § 11.2) and reads `* auto` as the auto arming
  # (builder.sh _handoff_away_yes), so the same suffix test decides here: ` auto` → auto, any other
  # line 1 that opens with an epoch → plan. A line 1 with no epoch first is no mark. Lines 2+ are the
  # plans _presence_bind tied to it, plus `#spent` (amend-T-434: used up with no plan): PRESENCE_MARK_USED=1
  # when any of them is non-blank; PRESENCE_MARK_FIRST = the first real slug among them, or empty.
  # The path is _presence_file's, the one every presence reader uses — never a second place. Builtins only.
  local m="" l="" n=0
  PRESENCE_MARK_EPOCH=""; PRESENCE_MARK_SRC=""; PRESENCE_MARK_FIRST=""; PRESENCE_MARK_USED=""
  _presence_file
  [ -n "$PRESENCE_F" ] && [ -f "$PRESENCE_F.approved" ] || return 1
  { IFS= read -r m < "$PRESENCE_F.approved"; } 2>/dev/null || true
  m="${m%$'\r'}"
  case "${m%% *}" in ''|*[!0-9]*) return 1;; esac
  PRESENCE_MARK_EPOCH="${m%% *}"
  case "$m" in *" auto") PRESENCE_MARK_SRC=auto;; *) PRESENCE_MARK_SRC=plan;; esac
  { while IFS= read -r l || [ -n "$l" ]; do
      n=$((n + 1)); [ "$n" -gt 1 ] || continue
      l="${l%$'\r'}"; [ -n "$l" ] || continue
      PRESENCE_MARK_USED=1
      case "$l" in *[!A-Za-z0-9._-]*) continue;; esac
      PRESENCE_MARK_FIRST="$l"; break
    done < "$PRESENCE_F.approved"; } 2>/dev/null || true
  return 0
}

_presence_cmd() { # polaris presence — line 1 away|here, then ONE why: line. Read-only, rc 0 always.
  _presence_state
  printf '%s\n   why: %s\n' "$PRESENCE" "$PRESENCE_WHY"
  return 0
}

# ---- the plan record (ops/contracts/approve-once.md § 1): ops/board/approvals/<slug>.tsv on the board
# ref, TAB-separated, append-only. Line 1 is the one `approved` row, then `session` and `card` rows:
#   approved<TAB><epoch><TAB>plan|auto|hand|typed<TAB><sid or -><TAB><who><TAB><YYYY-MM-DD><TAB><words>
#   session<TAB><sid><TAB><YYYY-MM-DD>
#   card<TAB><ID><TAB><sid or -><TAB><YYYY-MM-DD>
# Only `new` (author.sh), `approve --plan` (builder.sh) and `defer --answer` (pulse.sh, the owner's typed go,
# one-decision § 3) write it, through these helpers; the caller
# holds the board mutex and makes the board commit. Builtins only: no fork.

_plan_record_path() { # _plan_record_path <slug> — prints $BOARD/approvals/<slug>.tsv; rc 1 on a bad slug
  case "${1:-}" in ''|*[!A-Za-z0-9._-]*) return 1;; esac
  printf '%s/approvals/%s.tsv\n' "$BOARD" "$1"
}

_plan_record_ok() { # _plan_record_ok <line> — rc 0 iff <line> is a well-formed `approved` row (fail closed)
  local t="$1" v n=0 e="" s="" i="" w="" d="" x=""
  # split on every TAB by hand: `read` folds runs of TAB (IFS whitespace), so an empty field would vanish
  while :; do
    v="${t%%"$POLARIS_TAB"*}"; n=$((n + 1))
    [ -n "$v" ] || return 1   # an empty field
    case "$n" in 1) [ "$v" = approved ] || return 1;; 2) e="$v";; 3) s="$v";; 4) i="$v";; 5) w="$v";; 6) d="$v";; 7) x="$v";; *) return 1;; esac
    [ "$v" = "$t" ] && break
    t="${t#*"$POLARIS_TAB"}"
  done
  [ "$n" -eq 7 ] || return 1
  case "$e" in *[!0-9]*) return 1;; esac
  case "$s" in plan|auto|hand|typed) ;; *) return 1;; esac   # typed: one-decision § 3, read as plan
  case "$i" in -) ;; *[!A-Za-z0-9_-]*) return 1;; esac
  case "$d" in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;; *) return 1;; esac
  [ -n "$w$x" ]
}

_plan_record_lists() { # _plan_record_lists <slug> <kind> <value> — rc 0 iff the record is valid and holds a
  # row whose first two fields are <kind> and <value>. Blank lines, # lines, unknown first fields and a
  # trailing CR are ignored; a line 1 that is not a well-formed `approved` row is NO record.
  local f l n=0 k v
  f="$(_plan_record_path "${1:-}")" || return 1
  [ -n "${2:-}" ] && [ -n "${3:-}" ] && [ -f "$f" ] || return 1
  while IFS= read -r l || [ -n "$l" ]; do
    l="${l%$'\r'}"; n=$((n + 1))
    if [ "$n" -eq 1 ]; then _plan_record_ok "$l" || return 1; fi
    case "$l" in ''|'#'*) continue;; *"$POLARIS_TAB"*) ;; *) continue;; esac
    k="${l%%"$POLARIS_TAB"*}"; [ "$k" = "$2" ] || continue
    v="${l#*"$POLARIS_TAB"}"; v="${v%%"$POLARIS_TAB"*}"
    [ "$v" = "$3" ] && return 0
  done < "$f"
  return 1
} 2>/dev/null

_plan_record_append() { # _plan_record_append <slug> <field>… — join the fields with TAB and append one row
  # (mkdir as needed). Every TAB/CR/LF inside a field becomes one space, so no field can add a row.
  local f s row=""
  f="$(_plan_record_path "${1:-}")" || return 1
  shift
  [ $# -gt 0 ] || return 1
  for s in "$@"; do
    s="${s//$'\r'/ }"; s="${s//$'\n'/ }"; s="${s//$POLARIS_TAB/ }"
    row="${row:+$row$POLARIS_TAB}$s"
  done
  mkdir -p "${f%/*}" && printf '%s\n' "$row" >> "$f"
}

_plan_set() { # _plan_set <slug> — no-dead-ends § 6: one approved plan filed under several slugs. Prints
  # every slug S whose record ($BOARD/approvals/<S>.tsv, valid per approve-once § 1: line 1 a well-formed
  # `approved` row) carries the same <epoch> AND <source> as <slug>'s, one per line, LC_ALL=C sorted,
  # <slug> included. Reads only. Slugs match exactly (a file name, never a prefix); an unreadable,
  # missing or oddly formed record never joins. No valid record for <slug> ⇒ nothing, rc 1.
  local f l e s t g out=""
  f="$(_plan_record_path "${1:-}")" || return 1
  [ -f "$f" ] && [ -r "$f" ] || return 1
  l=""; IFS= read -r l < "$f" || [ -n "$l" ] || return 1
  l="${l%$'\r'}"; _plan_record_ok "$l" || return 1
  t="${l#*"$POLARIS_TAB"}"; e="${t%%"$POLARIS_TAB"*}"; t="${t#*"$POLARIS_TAB"}"; s="${t%%"$POLARIS_TAB"*}"
  for f in "$BOARD"/approvals/*.tsv; do
    [ -f "$f" ] && [ -r "$f" ] || continue
    g="${f##*/}"; g="${g%.tsv}"
    _plan_record_path "$g" >/dev/null || continue
    l=""; IFS= read -r l < "$f" || [ -n "$l" ] || continue
    l="${l%$'\r'}"; _plan_record_ok "$l" || continue
    t="${l#*"$POLARIS_TAB"}"
    [ "${t%%"$POLARIS_TAB"*}" = "$e" ] || continue
    t="${t#*"$POLARIS_TAB"}"
    [ "${t%%"$POLARIS_TAB"*}" = "$s" ] || continue
    out="$out$g
"
  done
  [ -n "$out" ] || return 1
  printf '%s' "$out" | LC_ALL=C sort
} 2>/dev/null
