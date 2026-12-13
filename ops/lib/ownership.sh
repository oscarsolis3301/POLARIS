# POLARIS lib/ownership.sh — files_owned matching + RULES policy enforcement sourced by ops/polaris
# (the lib loader): owned_match/check_ownership, the verify: runner, the map_delta and stale-guide hints, the RULES scanners, the stale-tests gate (check_freshness), and the guard entrypoints (_match/_rules).

# ------------------------------------------------------------------ ownership
match_one() { # match_one <changed-path> <pattern> — THE matcher: exact | dir/ prefix | glob.
  # Extracted so a single-pattern caller does not have to build a pipe to reach it (a pipe is a
  # subshell, and rule_scan_path built one PER RULE — ~14 forks per guarded write).
  case "$2" in
    */) case "$1" in "$2"*) return 0;; esac ;;
    *)  case "$1" in $2) return 0;; esac ;;      # unquoted: glob; * crosses slashes
  esac
  return 1
}
owned_match() { # owned_match <changed-path> [pattern...] — patterns as args, or on stdin if none
  local f="$1" pat
  shift
  if [ $# -gt 0 ]; then
    for pat in "$@"; do [ -z "$pat" ] && continue; match_one "$f" "$pat" && return 0; done
    return 1
  fi
  while IFS= read -r pat; do
    [ -z "$pat" ] && continue
    match_one "$f" "$pat" && return 0
  done
  return 1
}
check_ownership() { # check_ownership <taskfile> <ref> — diff <cut>...ref ⊆ files_owned (cut: _cut_of, else BASE)
  # HEAD must resolve in the CALLER'S worktree; named refs resolve in the shared repo.
  local tf="$1" ref="$2" owned bad="" f list gen cut
  cut="$(_cut_of "${tf##*/}")"   # safe-landing v2: the recorded cut, else $BASE
  owned="$(fm_list files_owned "$tf")"
  [ -n "$owned" ] || die "task has empty files_owned — planning bug"
  # generated: git-tracked build output the Builder can't help dirtying (it runs `build`) and doesn't
  # own. Excluded from the ownership diff so it never false-rejects a handoff. Opt-in via CONVENTIONS.
  gen="$(cfg generated "" | tr ' ' '\n')"
  # --no-renames: git's default rename detection reports only a rename's DESTINATION, so
  # `git mv non-owned owned/` would show one owned path and hide the non-owned source's deletion
  # — an ownership + stop-and-ask violation slipping past the gate. Off, both sides are checked.
  if [ "$ref" = "HEAD" ]; then list="$(git diff --name-only --no-renames "$cut...HEAD")"
  else list="$(git -C "$PRIMARY" diff --name-only --no-renames "$cut...$ref")"; fi
  while IFS= read -r f; do
    [ -z "$f" ] && continue
    [ -n "$gen" ] && printf '%s\n' "$gen" | owned_match "$f" && continue   # tracked build output — excluded
    printf '%s\n' "$owned" | owned_match "$f" || bad="$bad$f\n"
  done <<EOF
$list
EOF
  if [ -n "$bad" ]; then
    printf '⛔ ownership violation — changed but NOT in files_owned:\n' >&2
    printf '%b' "$bad" | sed 's/^/     /' >&2   # %b: interpret our \n separators, but never treat a filename's % as a format spec
    return 1
  fi
  say "ownership clean: diff ⊆ files_owned"
}
_norm_cmd() { printf '%s' "$1" | tr -s ' \t' ' ' | sed -e 's/^ //' -e 's/ $//'; }

run_verify_cmds() { # run_verify_cmds <taskfile> — execute verify: list in CWD
  # REFUSES a bare full-suite command. `verify:` runs 2-3x per task (builder `verify`, `handoff`,
  # integrator `run-verify`) ON TOP of the wave gate that already runs the suite once — so a suite
  # command here is paid 2-3x per task for nothing. On this repo that is 805s x 3.
  # PLANNER.md has said so in prose since 5.15.0, and the 2026-07-25 audit found 24 of 46 landed
  # tasks doing it anyway: that is where most of the board's wall-clock went. A rule half the board
  # violates is not a rule, so it is now mechanical. `test_fast:` is deliberately NOT refused —
  # a fast tier in verify: is the whole point.
  # The heavy slot (ops/contracts/hour.md § 3) is taken ONCE around the whole list — only when there
  # is a list — and released after it, green or red. Callers run this outside the board mutex.
  local tf="$1" list rc
  list="$(fm_list verify "$tf")"
  if [ -z "$(printf '%s' "$list" | tr -d ' \t\r\n')" ]; then
    note "no verify: commands on task (acceptance is manual)"; return 0
  fi
  # T-402: the slot is taken only when the list holds a heavy line (_verify_heavy). A light list —
  # syntax checks, greps, a `check --only` of a few goldens — runs at once and never queues behind
  # another chat's hour-long seal (measured: a 1-2 min handoff waited ~30 min for the slot).
  if _verify_heavy "$list"; then
    _heavy_on "verify $(basename "$tf" .md)"
    rc=0; _run_verify_list "$list" || rc=$?   # `|| rc=` — under the CLI's set -e a red list must still release
    _heavy_off
  else
    note "verify: light checks only — run at once, no heavy slot"
    rc=0; _run_verify_list "$list" || rc=$?
  fi
  return "$rc"
}
_verify_heavy() { # _verify_heavy <list> — rc 0 when ANY verify line is heavy, 1 when every line is
  # light (T-402). Conservative: whatever this cannot prove light is heavy. Heavy = the `test_fast:`
  # command; a line whose first three words carry a > 60 s record in .polaris/bg/long.tsv; a
  # `check --only` whose recorded goldens (.polaris/check-times) sum past 60 s, or that names more
  # than 3 goldens not all recorded, or a glob; anything else not built only of light pieces.
  local list="$1" c tfc
  tfc="$(_norm_cmd "$(cfg test_fast "")")"
  while IFS= read -r c; do
    c="$(_norm_cmd "${c%$'\r'}")"
    [ -z "$c" ] && continue
    [ -n "$tfc" ] && [ "$c" = "$tfc" ] && return 0
    _verify_line_light "$c" || return 0
  done <<EOF
$list
EOF
  return 1
}
_verify_line_light() { # _verify_line_light <normalized line> — rc 0 when the line is provably light.
  # Light pieces, joined only by && || ; | : `bash|sh -n …` (syntax), a text tool (grep rg test [ wc
  # head tail cut tr sort uniq cat cmp diff true false), `bash <…ops/polaris> check --only <names>`.
  # Command substitution, process substitution or a background & → heavy.
  local c="$1" lt="$PRIMARY/.polaris/bg/long.tsv" ct="$PRIMARY/.polaris/check-times" seg w1 w2 w3 w4 w5 rest a b p
  read -r w1 w2 w3 rest <<EOF
$c
EOF
  p="$w1"; [ -z "$w2" ] || p="$p $w2"; [ -z "$w3" ] || p="$p $w3"
  if [ -f "$lt" ]; then
    while IFS=$'\t' read -r a b; do
      b="${b%$'\r'}"
      case "$b" in ''|*[!0-9]*) continue;; esac
      [ "$a" = "$p" ] && [ "$b" -gt 60 ] && return 1
    done < "$lt"
  fi
  case "$c" in *'$('*|*'`'*|*'<('*|*'>('*) return 1;; esac
  while IFS= read -r seg; do
    case "$seg" in HEAVY) return 1;; esac
    read -r w1 w2 w3 w4 w5 rest <<EOF
$seg
EOF
    [ "$w1" = "!" ] && { w1="$w2"; w2="$w3"; w3="$w4"; w4="$w5"; w5=""; }
    [ -z "$w1" ] && continue
    case "$w1" in
      grep|egrep|fgrep|rg|test|'['|wc|head|tail|cut|tr|sort|uniq|cat|cmp|diff|true|false) continue;;
      bash|sh) ;;
      *) return 1;;
    esac
    [ "$w2" = "-n" ] && continue
    w2="${w2#\"}"; w2="${w2%\"}"; w2="${w2#\'}"; w2="${w2%\'}"
    case "$w2" in *ops/polaris) ;; *) return 1;; esac
    [ "$w3" = check ] && [ "$w4" = --only ] && [ -n "$w5" ] && [ -z "$rest" ] || return 1
    case "$w5" in *[!A-Za-z0-9_.,-]*|,*|*,|*,,*) return 1;; esac
    # n named · k recorded · s their recorded seconds (one awk over check-times; no file → 0 0 0)
    set -- $(awk -v n="$w5" 'BEGIN{c=split(n,x,","); for(i=1;i<=c;i++) w[x[i]]=1}
      ($1 in w) && $2 ~ /^[0-9]+$/ && !($1 in seen) {seen[$1]=1; s+=$2; k++}
      END{print c, k+0, s+0}' "$ct" 2>/dev/null || echo "9 0 0")
    [ "${3:-0}" -gt 60 ] && return 1
    [ "${1:-9}" -gt 3 ] && [ "${2:-0}" -lt "${1:-9}" ] && return 1
  done <<EOF
$(printf '%s\n' "$c" | awk '{t=$0; gsub(/[<>]&/, "", t); gsub(/&&|\|\|/, "", t); if (t ~ /&/) {print "HEAVY"; exit}
  gsub(/&&|\|\||;|\|/, "\n"); print}')
EOF
  return 0
}
_run_verify_list() { # _run_verify_list <list> — run_verify_cmds' body: refuse a bare suite, run each line
  local list="$1" c n=0 nc suite_t suite_b
  suite_t="$(_norm_cmd "$(cfg test "")")"
  suite_b="$(_norm_cmd "$(cfg build "")")"
  while IFS= read -r c; do
    [ -z "$c" ] && continue
    nc="$(_norm_cmd "$c")"
    if { [ -n "$suite_t" ] && [ "$nc" = "$suite_t" ]; } || { [ -n "$suite_b" ] && [ "$nc" = "$suite_b" ]; }; then
      printf '⛔ verify: carries the full suite — "%s"\n' "$c" >&2
      printf '   That command is the WAVE gate (`polaris qa`), which already runs it once. In verify: it is\n' >&2
      printf '   paid again on verify, on handoff and on the integrator run-verify — 3x per task, for nothing.\n' >&2
      printf '   Fix the task: replace it with the narrow check this task actually needs (or `test_fast:`),\n' >&2
      printf '   then re-run. See bash ops/polaris role PLANNER, "NEVER put a bare full-suite command in verify:".\n' >&2
      return 1
    fi
    n=$((n+1)); note "verify[$n]: $c"
    if [ -n "${_RVL_CHECK:-}" ]; then
      # review-gate § 8.3-8.4, handoff only (cmd_handoff sets _RVL_CHECK): the line's output is shown as
      # it runs (stderr folded into it) and kept, then `check: verify[<k>] — rc <n> — <last line>`.
      local vo vrc vl
      vo="$(mktemp)"
      { bash -c "$c" 2>&1 || printf '%s\n' "$?" > "$vo.rc"; } | tee "$vo"
      vrc="$(cat "$vo.rc" 2>/dev/null || true)"; case "$vrc" in ''|*[!0-9]*) vrc=0;; esac
      if declare -F _last_line >/dev/null 2>&1; then vl="$(_last_line "$vo")" || vl=""
      else vl="$(awk '{ gsub(/\r/, "") } /[^ \t]/ { x = $0 } END { print x }' "$vo" 2>/dev/null)"; vl="${vl:0:160}"; fi
      rm -f "$vo" "$vo.rc"
      printf 'check: verify[%s] — rc %s — %s\n' "$n" "$vrc" "$vl"
      [ "$vrc" -eq 0 ] || { printf '⛔ verify command failed: %s\n' "$c" >&2; return 1; }
      continue
    fi
    bash -c "$c" || { printf '⛔ verify command failed: %s\n' "$c" >&2; return 1; }
  done <<EOF
$list
EOF
  [ "$n" -eq 0 ] && note "no verify: commands on task (acceptance is manual)" || say "all $n verify commands green"
}
map_delta_hint() { # map_delta_hint <taskfile> <ref> — warn (never block) when a handoff introduces a
  # new top-level path but map_delta is blank. MAP.md is the token-discipline substitute for reading
  # the repo; when it silently rots the cost compounds every future sprint. Cheap heuristic, not a gate.
  local tf="$1" ref="$2" md added f top new="" cut
  md="$(fm_list map_delta "$tf" 2>/dev/null || true)"
  [ -n "$md" ] && return 0                              # author already declared a delta
  cut="$(_cut_of "${tf##*/}")"
  if [ "$ref" = "HEAD" ]; then added="$(git diff --name-only --no-renames --diff-filter=A "$cut...HEAD")"
  else added="$(git -C "$PRIMARY" diff --name-only --no-renames --diff-filter=A "$cut...$ref")"; fi
  while IFS= read -r f; do
    [ -z "$f" ] && continue
    top="${f%%/*}"
    grep -qF "$top" "$OPS/MAP.md" 2>/dev/null || case " $new " in *" $top "*) :;; *) new="$new $top";; esac
  done <<EOF
$added
EOF
  [ -n "$new" ] && note "⚠ map_delta is blank but this adds new top-level path(s):$new — if it changes the map, set map_delta on the task so MAP.md stays current (polaris done applies it)"
  return 0
}
guide_stale_hint() { # guide_stale_hint <taskfile> <ref> — map_delta_hint's twin (ops/contracts/save-hops.md
  # § 6): warn (never block) when the task removes a path that a folder guide it does NOT own still
  # cites, so the guide is fixed in the same task instead of sending the next agent hunting. What
  # counts as a citation, and whether it still resolves, is `hops --stale`'s rule alone, run on the
  # TASK's tree (POLARIS_ROOT = its worktree) — never the primary's, where the path still exists.
  # This only joins those rows to the removals: a citation names <guide folder>/<c>, then <c> (a
  # leading / dropped, . and .. folded, never above the root) — a removed file, or a folder the
  # removals emptied; one ending in / names only a folder, as hops reads it. --no-renames, as in
  # check_ownership: a moved path is a removed path too.
  # Cheap first: no removal → no engine at all. No engine, one older than hops, `hops: off` → silence.
  local tf="$1" ref="$2" gone tree eng rows pairs owned g p cut
  cut="$(_cut_of "${tf##*/}")"
  if [ "$ref" = "HEAD" ]; then
    gone="$(git diff --name-only --no-renames --diff-filter=D "$cut...HEAD" 2>/dev/null)" || return 0
    tree="$(git rev-parse --show-toplevel 2>/dev/null)" || return 0
  else
    gone="$(git -C "$PRIMARY" diff --name-only --no-renames --diff-filter=D "$cut...$ref" 2>/dev/null)" || return 0
    tree="$(wt_path "${ref#feat/}")"
  fi
  [ -n "$gone" ] && [ -d "$tree" ] || return 0
  [ "$(cfg hops on)" = off ] && return 0
  eng="$(index_engine "$PRIMARY")" || return 0
  rows="$(POLARIS_ROOT="$tree" $eng hops --stale 2>/dev/null)" || return 0
  pairs="$(printf '%s\n%s\n' "$gone" "$rows" | awk -F'\t' '
  function norm(s,   n, a, i, k, o, r) {
    n = split(s, a, "/"); k = 0; r = ""
    for (i = 1; i <= n; i++) {
      if (a[i] == "" || a[i] == ".") continue
      if (a[i] == "..") { if (k == 0) return ""; k--; continue }
      o[++k] = a[i]
    }
    for (i = 1; i <= k; i++) r = r (i > 1 ? "/" : "") o[i]
    return r
  }
  { sub(/\r$/, "") }
  NF == 3 && $1 == "STALE" { nr++; rg[nr] = $2; rc[nr] = $3; next }
  $0 != "" { gone[$0] = 1 }
  END {
    for (i = 1; i <= nr; i++) {
      d = rg[i]; sub(/\/CLAUDE\.md$/, "", d); c = rc[i]
      for (j = 0; j < 2; j++) {
        p = norm(j ? c : d "/" c)
        if (p == "") continue
        hit = (c !~ /\/$/ && (p in gone))
        if (!hit) for (x in gone) if (index(x, p "/") == 1) { hit = 1; break }
        if (c ~ /\/$/) p = p "/"
        if (hit) { if (!((rg[i], p) in seen)) { seen[rg[i], p] = 1; print rg[i] "\t" p }; break }
      }
    }
  }')" || pairs=""
  owned="$(fm_list files_owned "$tf" 2>/dev/null || true)"
  while IFS="$POLARIS_TAB" read -r g p; do
    [ -n "$g" ] || continue
    if printf '%s\n' "$owned" | owned_match "$g"; then continue; fi
    note "⚠ $g cites $p, which this task removes — own the guide and update it, or drift will report it stale"
  done <<EOF
$pairs
EOF
  return 0
}

# --------------------------------------------------------------------- rules
# ops/RULES.tsv — repo policy as data, one rule per line, TAB-separated:
#   <scope pattern> <TAB> path|content|ask <TAB> <ERE or -> <TAB> <message>
# scope uses the SAME semantics as files_owned (exact · dir/ · glob).
#   path    = the scope itself is forbidden to write — even inside files_owned.
#   content = added lines under scope must not match the ERE.
#   ask     = forbidden EXACTLY as path, unless the claimed task carries a human
#             approval covering the scope (`polaris approve`, the task's
#             `approved:` list). Pattern column is `-`, as for path.
#             ops/contracts/ask-approval.md is the spec.
# `ask` exists because a message like "human decision, stop-and-ask" was being
# enforced as a wall: in the field a human approved a change at the plan gate and
# the Builder still died on its first write, with the decision already made.
# The approval is per-task and per-scope and expires with the task; it NEVER
# weakens path or content, which are unchanged and consult no approval at all.
# Enforced three-deep: write-time guard (Claude Code) → verify/handoff (any
# model) → audit (Integrator). Deny-only by design: on PreToolUse, exit-0
# stdout is debug-log-only, so an advisory the model can't see must not exist.

# --- ask: approval lookup -------------------------------------------------
# _ASK_ID/_ASK_LIST memoize ONE task's approved: entries. The read happens at most once per process
# AND only after an `ask` rule has actually matched, because this is the write-guard's hot path
# (every Edit/Write, against a 10s hook timeout, ~3.8s of which is startup): a repo with no `ask`
# rules — the normal case — must pay nothing at all for this feature.
_ASK_ID=""
_ASK_LIST=""
_ASK_TF=""                 # the cached task's file, for the lazy record read
_ASK_REC=""                # the plan slug whose record lists the cached task, else empty
_ASK_REC_READ=""           # 1 once the record was read for _ASK_ID
_ASK_OWNED=""              # that task's files_owned, read only when _ASK_REC is set
POLARIS_ASK_APPROVAL=""    # the approved: entry that cleared the last covered path
POLARIS_ASK_CLEARED=""     # accumulated "<path> …" lines, one per cleared rule, for check_rules
ask_approvals_load() { # ask_approvals_load <ID|-> — cache <ID>'s approved: entries in _ASK_LIST
  [ "$_ASK_ID" = "$1" ] && return 0
  _ASK_ID="$1"; _ASK_LIST=""; _ASK_TF=""; _ASK_REC=""; _ASK_REC_READ=""; _ASK_OWNED=""
  case "$1" in ""|-) return 0;; esac
  local tf
  tf="$(task_file "$1" active)" || tf="$(task_file "$1")" || return 0
  _ASK_TF="$tf"
  _ASK_LIST="$(fm_list approved "$tf" 2>/dev/null || true)"
  return 0
}
_PLAN_REC_SLUG=""          # set by _plan_record_covers on rc 0
_plan_record_covers() { # _plan_record_covers <taskfile> — rc 0 iff the card's plan: names a valid plan
  # record (ops/contracts/approve-once.md § 1) whose `card` rows list the card's id:. Its own awk, by
  # contract: presence.sh's writer helpers are not called. Fail closed: a `held: yes` card (amendment
  # T-435: a plan's yes never lifts a deliberate hold), a bad slug or id:, no file, a line 1 that is
  # not a well-formed `approved` row (words non-empty, a real-looking date), a second `approved` row
  # = no record. Source words plan, auto, hand and typed (one-decision § 3: the owner's typed go, read
  # exactly as plan), compared exactly — any other word, case or spacing is no record.
  # A `card` row counts only with 4+ fields; ids compare as strings. Only this board file
  # is read — never presence, a session mark or anything a message can carry.
  _PLAN_REC_SLUG=""
  local tf="$1" slug id f
  [ "$(fm_get held "$tf" 2>/dev/null || true)" = "yes" ] && return 1
  slug="$(fm_get plan "$tf" 2>/dev/null || true)"
  case "$slug" in ""|*[!A-Za-z0-9._-]*) return 1;; esac
  id="$(fm_get id "$tf" 2>/dev/null || true)"
  case "$id" in ""|*[!A-Za-z0-9._-]*) return 1;; esac
  f="$BOARD/approvals/$slug.tsv"
  [ -f "$f" ] || return 1
  awk -F '\t' -v id="$id" '
    { sub(/\r$/, "") }
    NR == 1 {
      m = substr($6, 6, 2) + 0; d = substr($6, 9, 2) + 0
      ok = (NF == 7 && $1 == "approved" && $2 ~ /^[0-9]+$/ \
        && ($3 == "plan" || $3 == "auto" || $3 == "hand" || $3 == "typed") \
        && ($4 == "-" || $4 ~ /^[A-Za-z0-9_-]+$/) && $5 != "" && $7 != "" \
        && $6 ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ && m >= 1 && m <= 12 && d >= 1 && d <= 31)
      if (!ok) exit
      next
    }
    $0 == "" || /^#/ { next }
    $1 == "approved" { bad = 1; exit }
    NF >= 4 && $1 == "card" && $2 "" == id "" { hit = 1 }
    END { exit !(ok && !bad && hit) }
  ' "$f" 2>/dev/null || return 1
  _PLAN_REC_SLUG="$slug"
  return 0
}
_ask_rule_meets() { # _ask_rule_meets <path-or-pattern> — 0 when an `ask` rule's scope meets it, either
  # way round (a path under the scope, or — drift's files_owned patterns — the scope under the pattern).
  # Reads the rules memo in THIS shell (no fork), as drift does.
  local rel="$1" scope kind pat msg
  rules_lines >/dev/null
  while IFS="$POLARIS_TAB" read -r scope kind pat msg; do
    [ "$kind" = "ask" ] && [ -n "$scope" ] || continue
    match_one "$rel" "$scope" && return 0
    match_one "$scope" "$rel" && return 0
  done <<EOF
$_RULES_CACHE
EOF
  return 1
}
_ask_entry_covers() { # _ask_entry_covers <repo-relative-path> <ID|-> — 0 when one of <ID>'s STAMPED
  # approved: entries covers <path>; sets POLARIS_ASK_APPROVAL. Never the plan record: this is the
  # stale-tests gate's only exemption (amendment T-435), and ask_approval_covers' first step.
  POLARIS_ASK_APPROVAL=""
  local rel="$1" id="${2:--}" entry scope
  case "$id" in ""|-) return 1;; esac
  ask_approvals_load "$id"
  [ -n "$_ASK_LIST" ] || return 1
  while IFS= read -r entry; do
    scope="${entry%%[[:space:]]*}"
    [ -n "$scope" ] || continue
    if owned_match "$rel" "$scope"; then POLARIS_ASK_APPROVAL="$entry"; return 0; fi
  done <<EOF
$_ASK_LIST
EOF
  return 1
}
ask_approval_covers() { # ask_approval_covers <repo-relative-path> <ID|-> — 0 when one of <ID>'s
  # approved: entries covers <path>; sets POLARIS_ASK_APPROVAL to that entry.
  # The scope is the entry's LEADING whitespace-delimited token; everything after it (conventionally
  # " — <who>, <date>: <why>") is provenance for humans and is never parsed. Coverage runs through
  # the ordinary files_owned matcher, so `src/db/` covers `src/db/models.py` — scope-for-scope
  # equality is NOT required. No ID, no such task, no entries → 1. Fail closed: a session with
  # nothing to carry an approval has no approval.
  # approve-once § 3 + amendment T-435: failing a stamped entry, a card its plan's record lists is
  # approved for <path> when an `ask` rule meets <path> AND <path> sits in its files_owned. The record
  # is read lazily — once per task, only here, never when an entry already covered.
  _ask_entry_covers "$1" "$2" && return 0
  local rel="$1" id="${2:--}"
  case "$id" in ""|-) return 1;; esac
  [ -n "$_ASK_TF" ] || return 1
  if [ -z "$_ASK_REC_READ" ]; then
    _ASK_REC_READ=1
    if _plan_record_covers "$_ASK_TF"; then
      _ASK_REC="$_PLAN_REC_SLUG"; _ASK_OWNED="$(fm_list files_owned "$_ASK_TF" 2>/dev/null || true)"
    fi
  fi
  [ -n "$_ASK_REC" ] && [ -n "$_ASK_OWNED" ] || return 1
  _ask_rule_meets "$rel" || return 1
  owned_match "$rel" <<EOF || return 1
$_ASK_OWNED
EOF
  POLARIS_ASK_APPROVAL="plan $_ASK_REC — the plan record lists $id"
  return 0
}
ask_rule_matches() { # ask_rule_matches <scope-or-path> — 0 when it matches at least one `ask` rule.
  # `polaris approve` calls this for its no-op precondition: approving something no `ask` rule gates
  # must SAY so rather than silently write an approval line. Exported plainly instead of inlined at
  # the call site so both readers of RULES agree on what "gated" means.
  local rel="$1" scope kind pat msg
  while IFS="$POLARIS_TAB" read -r scope kind pat msg; do
    [ "$kind" = "ask" ] || continue
    owned_match "$rel" "$scope" && return 0
  done <<EOF
$(rules_lines)
EOF
  return 1
}

approved_entries() { # approved_entries <taskfile> — one line per approved: entry: "<scope>|<plan slug, or - for a hand entry>"
  # fm_list cannot carry the plan test: an inline "[a, b]" list splits on the comma inside
  # "<who>, <date>:", shredding an entry. So this reads the raw field. A PLAN entry (one-yes.md
  # section 1) is `<scope> — <who>, <date>: plan <slug>: <msg>`; every other entry is a hand entry.
  awk '
    function emit(t,   m, sc, slug, n) {
      n = 0
      while (match(t, /[^ \[,]+ — [^,]*, [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]:/)) {
        m = substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH)
        sc = m; sub(/ — .*/, "", sc)
        slug = "-"
        if (match(t, /^ plan [^: ]+: /)) { slug = substr(t, 7, RLENGTH - 8) }
        print sc "|" slug; n++
      }
      return n
    }
    function clean(t) { sub(/[ \t]#.*$/, "", t); sub(/[ \t\r]*$/, "", t); sub(/^[ \t]*/, "", t); return t }
    /^---[\r]?$/ { fs++; if (fs == 2) exit; next }
    fs != 1 { next }
    !inf && index($0, "approved:") == 1 {
      inf = 1; t = clean(substr($0, 10))
      if (t ~ /^\[/) { sub(/^\[/, "", t); sub(/\][ \t]*$/, "", t); if (t != "" && !emit(t)) print "?|-"; inf = 0 }
      else if (t != "") { if (!emit(t)) print "?|-"; inf = 0 }
      next
    }
    inf && /^[ \t]*-[ \t]/ { l = $0; sub(/^[ \t]*-[ \t]*/, "", l); l = clean(l); if (!emit(l)) print "?|-"; next }
    inf && /^[A-Za-z_]+:/ { inf = 0 }
  ' "$1" 2>/dev/null
}
plan_covers() { # plan_covers <taskfile> — rc 0: may land without a human's mid-run yes; rc 1 + ONE reason
  # line on stdout otherwise (ops/contracts/one-yes.md § 2). The ONE predicate: self_land,
  # next_landable and land --express all ask it. Fail-closed on every doubt.
  local tf="$1" rk ap ent plans="" v needs
  [ "$(cfg autonomy trusted)" = "standard" ] && { echo "autonomy: standard"; return 1; }
  rk="$(fm_get risk "$tf" 2>/dev/null || true)"
  [ -n "$rk" ] || { echo "no risk: classification"; return 1; }
  ap="$(approved_entries "$tf")"
  while IFS= read -r ent; do
    [ -n "$ent" ] || continue
    # never-stall § 17.1: a hand-recorded entry (slug `-`) covers like a plan's — the owner's yes
    plans="$plans ${ent%%|*} "
  done <<EOF
$ap
EOF
  # approve-once § 3 (b): the plan record listing the card covers every needed scope. Asked only when an
  # entry is missing, so a card whose entries cover it pays nothing. Presence is not read. A `held: yes`
  # card never reaches the record (amendment T-435): only stamped entries count for it, so a stamped
  # `merge` from `approve <ID> merge` still lifts the hold and a plan's yes never does.
  # Review round 1 (T-436): the record covers merge and ONLY the needs values the plan gate lists
  # (_covers_list, pulse.sh: schema · dependency · delete) — any other value, a typo included, needs its
  # own stamped need:<v> entry. Every needed scope is checked: a record-covered scope never ends the
  # walk early. rec: "" = not read yet, 1 = the record lists the card, 0 = it does not (read once).
  local rec=""
  if [ "$rk" = "high" ]; then
    case "$plans" in *" merge "*) ;; *) _plan_record_covers "$tf" && rec=1 || rec=0
      [ "$rec" = 1 ] || { echo "risk: high and the plan did not approve merge"; return 1; };; esac
  fi
  needs="$(fm_list needs "$tf" 2>/dev/null || true)"
  while IFS= read -r v; do
    [ -n "$v" ] || continue
    case "$plans" in *" need:$v "*) continue;; esac
    case "$v" in
      schema|dependency|delete)
        [ -n "$rec" ] || { _plan_record_covers "$tf" && rec=1 || rec=0; }
        [ "$rec" = 1 ] && continue;;
    esac
    echo "needs: $v and the plan did not approve need:$v"; return 1
  done <<EOF
$needs
EOF
  return 0
}

rule_scan_path() { # rule_scan_path <repo-relative-path> [<ID>|-] — exit 1 + stderr msg on deny
  # The optional ID is the claimed task, and it exists for `ask` alone — the only kind that can be
  # cleared, and only by an approval recorded on that task. `path` never consults it: its behaviour
  # here is byte-for-byte what it was. Omitted or `-` → every `ask` rule denies.
  local rel="$1" id="${2:--}" scope kind pat msg
  while IFS="$POLARIS_TAB" read -r scope kind pat msg; do
    case "$kind" in path|ask) ;; *) continue;; esac
    owned_match "$rel" "$scope" || continue
    if [ "$kind" = "ask" ] && ask_approval_covers "$rel" "$id"; then
      POLARIS_ASK_CLEARED="$POLARIS_ASK_CLEARED$rel — ask scope '$scope' cleared by approved: $POLARIS_ASK_APPROVAL
"
      continue
    fi
    printf '⛔ RULES deny: %s — %s\n' "$rel" "${msg:-forbidden path}" >&2
    [ "$kind" = "ask" ] && printf '   this is an `ask` rule: a human clears it with  polaris approve <ID> %s -m "why"  — never by editing the rule\n' "$scope" >&2
    return 1
  done <<EOF
$(rules_lines)
EOF
  return 0
}
rule_scan_content_file() { # rule_scan_content_file <rel> <file-with-payload>
  local rel="$1" body="$2" scope kind pat msg
  [ -s "$body" ] || return 0
  while IFS="$POLARIS_TAB" read -r scope kind pat msg; do
    [ "$kind" = "content" ] && [ -n "$pat" ] && [ "$pat" != "-" ] || continue
    owned_match "$rel" "$scope" || continue
    if grep -E -q -e "$pat" "$body" 2>/dev/null; then
      printf '⛔ RULES deny in %s: /%s/ — %s\n' "$rel" "$pat" "${msg:-forbidden content}" >&2
      return 1
    fi
  done <<EOF
$(rules_lines)
EOF
  return 0
}
check_rules() { # check_rules <ref> [<ID>] — every changed path + its ADDED lines vs RULES, then the
  # stale-tests gate (check_freshness): the ONE place both run, so verify · handoff · audit · land
  # get the gate with no new call site — and the write-time guard never does (D4, test-surfaces.md).
  # HEAD resolves in the caller's worktree; named refs in the shared repo (as check_ownership).
  # <ID> is the claimed task, forwarded to `ask` rules so an approval recorded on it can clear one.
  # Omitted → `-` → no approvals apply and every `ask` rule denies.
  local ref="$1" id="${2:--}" f bad=0 stale=0 tmp list ln cut
  gdiff() { if [ "$ref" = "HEAD" ]; then git "$@"; else git -C "$PRIMARY" "$@"; fi; }
  # No RULES.tsv, or no rule in it, SKIPS the RULES pass — a skip, not a return, so the freshness
  # pass below still runs. No rule and no surface row ⇒ both passes print nothing, exactly as before.
  if [ -f "$RULES" ] && rules_lines | grep -q .; then
    tmp="$(mktemp)"
    POLARIS_ASK_CLEARED=""
    if [ "$id" != "-" ]; then cut="$(_cut_of "$id")"; else cut="$(_cut_of "$ref")"; fi
    list="$(gdiff diff --name-only "$cut...$ref" 2>/dev/null)"
    while IFS= read -r f; do
      [ -z "$f" ] && continue
      rule_scan_path "$f" "$id" || bad=1
      gdiff diff -U0 "$cut...$ref" -- "$f" 2>/dev/null \
        | grep '^+' | grep -v '^+++' | cut -c2- > "$tmp" || : > "$tmp"
      rule_scan_content_file "$f" "$tmp" || bad=1
    done <<EOF
$list
EOF
    rm -f "$tmp"
    # A check that passes BECAUSE of an approval must say which one. Silence would hide the exception
    # at exactly the moment a human is meant to see it — this line rides the handoff report to the
    # Integrator, who is the human gate for anything an `ask` rule was guarding.
    while IFS= read -r ln; do
      [ -n "$ln" ] && note "⚠ RULES exception used — $ln"
    done <<EOF
$POLARIS_ASK_CLEARED
EOF
    if [ "$bad" -eq 0 ]; then say "rules clean: $(rules_lines | grep -c .) rule(s) checked"
    else printf '⛔ RULES violation — see lines above. These block even inside files_owned.\n' >&2; fi
  fi
  # Two flags on purpose: the RULES trailer above names a RULES failure and nothing else, and a
  # stale-tests failure carries its own trailer — a reader must never hunt for a rule that isn't there.
  check_freshness "$ref" "$id" || stale=1
  [ "$bad" -eq 0 ] && [ "$stale" -eq 0 ] && return 0
  return 1
}
check_freshness() { # check_freshness <ref> [<ID>] — the stale-tests gate over ops/SURFACES.tsv
  # (ops/contracts/test-surfaces.md § 5): rc 0 clean · rc 1 a mapped surface changed and its tests
  # did not. Until now nothing in POLARIS noticed a feature move while its tests stayed put — every
  # gate stayed green. Per row, over the branch's changed paths: T = paths under `tests` (any change
  # counts), S = paths under `surface` and not under `tests` carrying at least one ADDED line that is
  # neither blank nor a `#`/`//` comment. Violation ⇔ S non-empty AND T empty — so a docs-only or
  # comment-only diff gates nothing, the task that IS the test task passes by construction, a path no
  # row maps is silent (D3: never a gate whose cheapest satisfying move is a lie), and a pure
  # refactor is a violation by design. Inert without the file, or without a row in it.
  # The ONE exemption is a human's recorded decision — the same `approved:` entries that clear `ask`
  # rules: every path in S covered ⇒ the row passes and each clearance is announced, riding the
  # handoff report exactly as `RULES exception used` does. No ID, or `-` ⇒ no approval applies.
  # Reached ONLY through check_rules (verify · handoff · audit · land), never from the write-time
  # guard: that sees one path at a time and could only ever deny the first edit of every task (D4).
  # Matching is by ARGS (match_one), never a printf-into-owned_match pipe: startup-budget counts them.
  [ -f "${SURFACES:-}" ] || return 0
  surfaces_lines | grep -q . || return 0
  local ref="$1" id="${2:--}" rows list f surface tests rcmd rnote hit hunk added="" nl='
'
  local k=0 bad=0 first="" s n t ok exc ln small nf cut
  if [ "$id" != "-" ]; then cut="$(_cut_of "$id")"; else cut="$(_cut_of "$ref")"; fi
  rows="$(surfaces_lines)"
  # walk-away § 6: a doc or style edit (test_skip + test_look, composed ONCE) is never a real change
  # to a surface; ui paths stay gated. Word-split unexpanded; an empty list never reaches owned_match
  # (with no patterns it would read stdin).
  small="$(_depth_globs skip) $(_depth_globs look)"
  case $- in *f*) nf=1;; *) nf=0; set -f;; esac
  set -- $small
  [ "$nf" -eq 1 ] || set +f
  # HEAD resolves in the caller's worktree; a named ref in the shared repo (as check_ownership).
  if [ "$ref" = "HEAD" ]; then list="$(git diff --name-only "$cut...$ref" 2>/dev/null || true)"
  else list="$(git -C "$PRIMARY" diff --name-only "$cut...$ref" 2>/dev/null || true)"; fi
  # 1. which changed paths carry a REAL change: under some row's surface (and not its tests), with an
  #    added line that is neither blank nor a comment. One diff per such path however many rows
  #    cover it; a path no row maps is never diffed at all.
  while IFS= read -r f; do
    [ -z "$f" ] && continue
    [ $# -gt 0 ] && owned_match "$f" "$@" && continue
    hit=""
    while IFS="$POLARIS_TAB" read -r surface tests rcmd rnote; do
      [ -n "$surface" ] && [ -n "$tests" ] || continue
      if match_one "$f" "$surface" && ! match_one "$f" "$tests"; then hit=1; break; fi
    done <<EOF
$rows
EOF
    [ -n "$hit" ] || continue
    if [ "$ref" = "HEAD" ]; then hunk="$(git diff -U0 "$cut...$ref" -- "$f" 2>/dev/null || true)"
    else hunk="$(git -C "$PRIMARY" diff -U0 "$cut...$ref" -- "$f" 2>/dev/null || true)"; fi
    printf '%s\n' "$hunk" | grep '^+' | grep -v '^+++' | cut -c2- \
      | grep -v -e '^[[:space:]]*$' -e '^[[:space:]]*#' -e '^[[:space:]]*//' | grep -q . && added="$added$f$nl"
  done <<EOF
$list
EOF
  # 2. the verdict, row by row
  while IFS="$POLARIS_TAB" read -r surface tests rcmd rnote; do
    [ -n "$surface" ] && [ -n "$tests" ] || continue     # a short row gates nothing (`surfaces` flags it)
    k=$((k+1)); s=""; n=0; t=""
    while IFS= read -r f; do
      [ -z "$f" ] && continue
      if match_one "$f" "$tests"; then t=1
      elif match_one "$f" "$surface"; then
        case "$nl$added$nl" in *"$nl$f$nl"*) n=$((n+1)); s="$s$f$nl";; esac
      fi
    done <<EOF
$list
EOF
    [ -n "$s" ] && [ -z "$t" ] || continue
    # the exemption: a recorded approval covers EVERY path in S — announced per path, as check_rules does
    # Stamped approved: entries only — never the plan record (approve-once amendment T-435).
    ok=1; exc=""
    while IFS= read -r f; do
      [ -z "$f" ] && continue
      if _ask_entry_covers "$f" "$id"; then exc="$exc$f — stale-tests gate on '$surface' cleared by approved: $POLARIS_ASK_APPROVAL$nl"
      else ok=""; fi
    done <<EOF
$s
EOF
    if [ -n "$ok" ]; then
      while IFS= read -r ln; do
        [ -n "$ln" ] && note "⚠ SURFACES exception used — $ln"
      done <<EOF
$exc
EOF
      continue
    fi
    bad=1; [ -n "$first" ] || first="$surface"
    f="${s%%$nl*}"; [ "$n" -gt 1 ] && f="$f (+$((n-1)) more)"
    printf "⛔ SURFACES stale: %s changed under '%s' but nothing under '%s' did — %s\n" "$f" "$surface" "$tests" "${rnote:-row $k}" >&2
  done <<EOF
$rows
EOF
  if [ "$bad" -ne 0 ]; then
    [ "$id" != "-" ] || id='<ID>'
    printf '⛔ SURFACES violation — a mapped surface changed and its tests did not (ops/SURFACES.tsv). Update the tests, or a human records the exception: polaris approve %s %s -m "why"\n' "$id" "$first" >&2
    return 1
  fi
  say "surfaces clean: $k row(s) checked"
}

cmd_match() { # _match <repo-relative-path> <ID> — internal: hook guard + tooling share
  # the ONE ownership matcher. Exit 0 = allowed for this task, 1 = not.
  local rel="${1:?}" id="${2:?}" tf
  tf="$(task_file "$id" active)" || tf="$(task_file "$id")" || exit 1
  case "$rel" in
    "ops/board/active/$id.md"|"ops/board/backlog/IDEAS.md") exit 0;;   # Notes + ideas are always writable
  esac
  fm_list files_owned "$tf" | owned_match "$rel" && exit 0 || exit 1
}

cmd_guard() { # _guard <repo-relative-path> <ID|-> [payload-file] — internal: BOTH gates in ONE
  # process. The write-guard fires on every Edit/Write; calling `_rules` then `_match` meant two
  # full polaris startups per write, and on Windows/Git Bash each is ~3.8s (forks dominate), so a
  # Builder's write cost ~7.6s against a 10s hook timeout — close enough to the ceiling that under
  # parallel lanes the hook timed out and FAILED OPEN, silently dropping the ownership gate.
  # Same two checks, same order, same exit codes, one startup. `-` for ID = rules gate only
  # (non-Builder session). rc 0 clean · 1 rules deny · 3 ownership deny (distinct so the guard
  # prints the right remedy without re-running anything).
  local rel="${1:?}" id="${2:--}" body="${3:-}"
  rule_scan_path "$rel" "$id" || exit 1     # the ID it already has is what an `ask` rule needs
  [ -n "$body" ] && [ -f "$body" ] && { rule_scan_content_file "$rel" "$body" || exit 1; }
  [ "$id" = "-" ] && exit 0
  local tf
  tf="$(task_file "$id" active)" || tf="$(task_file "$id")" || exit 3
  case "$rel" in
    "ops/board/active/$id.md"|"ops/board/backlog/IDEAS.md") exit 0;;
  esac
  fm_list files_owned "$tf" | owned_match "$rel" && exit 0 || exit 3
}

cmd_rules_check() { # _rules <repo-relative-path> [payload-file] — internal: guard's policy gate.
  # Exit 0 = clean. Exit 1 = a rule denies (message on stderr). Payload file, when
  # given, holds the text about to be written (guard extracts it from tool_input).
  # No ID reaches here and none can — `_rules` is the ID-less gate — so `ask` rules deny. That is
  # the fail-closed default, and it is what keeps this entrypoint honest.
  local rel="${1:?}" body="${2:-}"
  rule_scan_path "$rel" "-" || exit 1
  [ -n "$body" ] && [ -f "$body" ] && { rule_scan_content_file "$rel" "$body" || exit 1; }
  exit 0
}
