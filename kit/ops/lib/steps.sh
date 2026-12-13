# POLARIS lib/steps.sh — release steps the plan's one yes covers (ops/contracts/never-stall.md § 14.1).
# A release step is work the run takes after its code lands that used to wait for a separate yes:
# `prod` (production migrations, server deploys, feature switches), `publish` (store/registry upload,
# release tag, public release) and `content` (user-facing text or screenshots that ship as drafted).
# They live on the board, one file per plan: ops/board/steps/<slug>.tsv, one TAB-separated row each:
#   <n>  <kind>  <what>  <cmd or ->  <state>
# state: `recorded` (added, not approved) · `approved: <who>, <date>` (the plan's yes was recorded
# while the row existed) · `done` · `failed: <rc>`. Only the first word of state is ever matched.
# Every write is ONE board commit through mutex_on + board_commit, like note/grant. Two paths approve a
# row, both through _steps_approve: `approve --plan` (a human's yes, refused on feat/*), and `new` when
# it creates the plan record from a plan-mode session mark (approve-once.md § 2.1). Auto-mode arming
# approves none: no plan was shown, so no step was listed.

_steps_file() { # _steps_file <slug> — the plan's step file path; refuses a slug outside [A-Za-z0-9._-]
  case "${1:-}" in ''|*[!A-Za-z0-9._-]*) die "step: '${1:-}' is not a plan slug (letters, digits, . _ -)";; esac
  printf '%s/steps/%s.tsv\n' "$BOARD" "$1"
}

_steps_fold() { # _steps_fold <text> — TABs and newlines folded to one space, CRs dropped
  local s="${1//$'\r'/}"; s="${s//$POLARIS_TAB/ }"; printf '%s' "${s//$'\n'/ }"
}

_steps_set() { # _steps_set <file> <n> <state> — rewrite row <n>'s state in place. Caller holds the mutex.
  local tmp="$1.tmp.$$"
  awk -F '\t' -v OFS='\t' -v n="$2" -v st="$3" '$1 == n { $5 = st } { print }' "$1" > "$tmp" \
    && mv -f "$tmp" "$1" || { rm -f "$tmp"; die "step: could not write $1"; }
}

_steps_approve() { # _steps_approve <slug> <who> <day> — the plan yes's half (§ 14.1; approve --plan, or new
  # creating the plan record from a plan-mode mark — approve-once.md § 2.1): every row that
  # is `recorded` or `failed` right now becomes `approved: <who>, <day>`. Caller holds the mutex and
  # makes the board commit. Sets _STEPS_K (rows approved). A missing file → 0, nothing written.
  local f; f="$(_steps_file "$1")"; _STEPS_K=0
  [ -f "$f" ] || return 0
  _STEPS_K="$(awk -F '\t' '$5 ~ /^(recorded|failed)/ { k++ } END { print k + 0 }' "$f")"
  [ "$_STEPS_K" -gt 0 ] || return 0
  local tmp="$f.tmp.$$"
  awk -F '\t' -v OFS='\t' -v st="approved: $2, $3" '$5 ~ /^(recorded|failed)/ { $5 = st } { print }' "$f" > "$tmp" \
    && mv -f "$tmp" "$f" || { rm -f "$tmp"; die "approve: could not write $f"; }
}

_steps_add() { # step add <slug> --kind prod|publish|content -m "<what>" [-- <cmd…>]
  local u='usage: polaris step add <slug> --kind prod|publish|content -m "<what>" [-- <cmd…>]'
  local slug="${1:-}" kind="" what="" cmd="-" f n
  case "$slug" in ''|-*) die "$u";; esac
  shift
  while [ $# -gt 0 ]; do case "$1" in
    --kind) kind="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    -m)     what="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    --)     shift; break;;
    *)      die "unknown argument $1 — $u";;
  esac; done
  case "$kind" in prod|publish|content) ;; *) die "step add: --kind is prod, publish or content — $u";; esac
  [ -n "$what" ] || die "step add: -m \"<what, plain words>\" is required — $u"
  [ $# -gt 0 ] && cmd="$(_steps_fold "$*")"
  [ "$cmd" != "-" ] || [ "$kind" = content ] \
    || die "step add: a $kind step needs its command — $u"
  what="$(_steps_fold "$what")"
  f="$(_steps_file "$slug")"
  mutex_on
  mkdir -p "${f%/*}" || die "step add: could not make ${f%/*}"
  n=1; [ -f "$f" ] && n=$(( $(awk -F '\t' '$1 + 0 > m { m = $1 + 0 } END { print m + 0 }' "$f") + 1 ))
  printf '%s\t%s\t%s\t%s\trecorded\n' "$n" "$kind" "$what" "$cmd" >> "$f" || die "step add: could not write $f"
  evt step-add "$slug" "$n $kind"
  board_commit "chore(board): step add $slug $n"
  sync_board
  mutex_off; trap - EXIT
  say "release step $n ($kind) recorded on plan $slug: $what"
  note "approve --plan $slug covers it; a step added after that approval waits for the next one"
}

_steps_list() { # step list [<slug>] — every row, one line each: <slug> <n> <kind> <state> — <what> · <cmd>
  local f any="" s
  if [ -n "${1:-}" ]; then set -- "$(_steps_file "$1")"; else set -- "$BOARD/steps/"*.tsv; fi
  for f in "$@"; do
    [ -f "$f" ] || continue
    s="${f##*/}"; s="${s%.tsv}"; any=1
    awk -F '\t' -v s="$s" 'NF >= 5 { printf "%s %s %s %s — %s · %s\n", s, $1, $2, $5, $3, $4 }' "$f"
  done
  [ -n "$any" ] || printf 'no release steps recorded%s\n' "${1:+ for this plan}"
}

_steps_run() { # step run <slug> — every `approved` row in file order: content with no command → done at
  # once; any other row runs as the watched job step-<slug>-<n> (bg run + bg wait --done: budget and
  # no-progress watchdog), then done or failed: <rc>. Stops at the first failure (rc 1). A `failed` row
  # is taken like an `approved` one, in file order — retried (same job name) before any later row, so
  # nothing ever runs past a standing failure (never-stall § 18.2). A `recorded` row is never run — it
  # waits for approve --plan — and is named on one line.
  local slug="${1:-}" f n kind what cmd st job r ran=0 wait=0 todo
  [ -n "$slug" ] || die "usage: polaris step run <slug>"
  f="$(_steps_file "$slug")"
  [ -f "$f" ] || { printf 'no release steps recorded for plan %s\n' "$slug"; return 0; }
  cd "$PRIMARY" || die "step run: cannot enter $PRIMARY"
  while :; do
    todo="$(awk -F '\t' '$5 ~ /^(approved|failed)/ { print; exit }' "$f")"
    [ -n "$todo" ] || break
    IFS="$POLARIS_TAB" read -r n kind what cmd st <<EOF
$todo
EOF
    r=0
    if [ "$cmd" != "-" ]; then
      job="step-$slug-$n"
      bg_run "$job" --force -- bash -c "$cmd" || r=$?
      [ "$r" -ne 0 ] || bg_wait "$job" --done || r=$?
      if [ "$r" -ne 0 ]; then
        r="$(tr -d ' \r\n' < "$PRIMARY/.polaris/bg/$job/rc" 2>/dev/null || true)"
        case "$r" in ''|0|*[!0-9]*) r="?";; esac
      fi
    fi
    mutex_on
    if [ "$r" = 0 ]; then _steps_set "$f" "$n" done; else _steps_set "$f" "$n" "failed: $r"; fi
    evt step-run "$slug" "$n $( [ "$r" = 0 ] && echo done || echo "failed $r")"
    board_commit "chore(board): step $slug $n $( [ "$r" = 0 ] && echo done || echo failed)"
    sync_board
    mutex_off; trap - EXIT
    if [ "$r" != 0 ]; then
      printf '⛔ release step %s (%s) failed: rc %s — %s · the rest wait\n' "$n" "$kind" "$r" "$what"
      return 1
    fi
    ran=$((ran+1))
    say "release step $n ($kind) done: $what"
  done
  wait="$(awk -F '\t' '$5 ~ /^recorded/ { k++ } END { print k + 0 }' "$f")"
  [ "$ran" -gt 0 ] || printf 'nothing approved to run on plan %s\n' "$slug"
  [ "$wait" -eq 0 ] || note "$wait release step(s) not approved — they wait for: approve --plan $slug"
  return 0
}

cmd_step() { # polaris step <add|list|run> … — release steps the plan's one yes covers (§ 14.1)
  local sub="${1:-}"
  [ $# -gt 0 ] && shift
  case "$sub" in
    add)  _steps_add "$@";;
    list) _steps_list "${1:-}";;
    run)  _steps_run "${1:-}";;
    *)    die "usage: polaris step add <slug> --kind prod|publish|content -m \"<what>\" [-- <cmd…>] · step list [<slug>] · step run <slug>";;
  esac
}
