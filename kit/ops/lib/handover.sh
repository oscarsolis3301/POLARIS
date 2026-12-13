# POLARIS lib/handover.sh — `polaris next` sourced by ops/polaris (the lib loader): the eight-verb
# router read off the board, `--do` promotes backlog under the board lock, `--brief` re-anchors a
# compacted chat (ops/contracts/role-handover.md). A session ends with its task (Invariant 5), so
# every next role used to need a human kickoff; `next` names the next context's role from disk.
# Read-only by contract but for ONE file, the tidy marker (save-hops.md § 0.6); `--do` alone writes
# the board. bash 3.2: no mapfile, no assoc arrays, no `case` inside `$(...)`. Exactly EIGHT fns,
# no more — api-kit pins every name.

next_dir() { # next_dir — this session's state dir: $PRIMARY/.polaris/handover/<sid>/ (gitignored,
  # per checkout, never the board). Never created here — evt() and the hooks write it, `next` reads.
  # No sid (a plain shell, CI) ⇒ `-`, which matches no lock.
  printf '%s/.polaris/handover/%s' "$PRIMARY" "${CLAUDE_CODE_SESSION_ID:--}"
}

next_landable() { # next_landable — row 1's predicate, ONE pass over review/ and the lease.
  # NX_REV_OK = landable IDs (plan_covers rc 0) · NX_REV_HUMAN = the rest, whose
  # merge only a human may license · NX_LEASE = absent | mine | stale | live, on int_on's OWN steal
  # predicate (worktree-liveness.md § steals). rc 0 iff something is landable AND the lane is open —
  # under BOTH landing modes, since a self-land tail that queued leaves its task for nobody.
  # NX_REV_HELD (smooth.md § 5.3) = `held: yes` cards that wait for a typed land — unless a yes is on
  # record: plan_covers rc 0 AND ≥1 approved: entry lands it like any other (never-stall § 17.1).
  # NX_REV_REVIEW (review-gate.md § 5.1) = gated (risk: high) cards plan_covers lets through whose
  # review gate (_review_gate, § 4) fails: never landable. NX_REV_WHY keeps each one's reason, one
  # `<nl><ID><TAB><reason>` per card, so row 0.5 never asks the gate again (approve-once-amend-T-448
  # § 5). A held card with its yes recorded that fails only for want of a current review (no review
  # yet, or a stale one) waits for review too (§ 4); failing any other way it stays held.
  local f id rk ap lease now e hp sm dead held="-" hnl='
'
  NX_REV_OK=""; NX_REV_HUMAN=""; NX_REV_HELD=""; NX_REV_REVIEW=""; NX_REV_WHY=""; NX_LEASE=absent; NX_LEASE_WHO=""; NX_LEASE_M=0
  for f in "$BOARD/review/"*.md; do [ -e "$f" ] || break
    id="${f##*/}"; id="${id%.md}"
    # the hold is the card's frontmatter `held:` (fm_get, as the landing code reads it), never a Notes
    # line that begins `held: yes`. ONE grep names the files that could hold; fm_get runs only on those.
    if [ "$held" = "-" ]; then
      held="$hnl"
      while IFS= read -r e; do
        [ -n "$e" ] && [ "$(fm_get held "$e" 2>/dev/null || true)" = yes ] && held="$held$e$hnl"
      done <<EOF_HELD
$(grep -lE '^held:[[:space:]]*yes' "$BOARD/review/"*.md 2>/dev/null)
EOF_HELD
    fi
    case "$held" in *"$hnl$f$hnl"*)
      ap="$(approved_entries "$f")"
      if [ -n "$ap" ] && plan_covers "$f" >/dev/null 2>&1; then
        if _nx_gate "$f"; then NX_REV_OK="${NX_REV_OK:+$NX_REV_OK }$id"
        else
          case "$NX_WHY" in
            "no review yet "*|"review is stale "*)
              NX_REV_REVIEW="${NX_REV_REVIEW:+$NX_REV_REVIEW }$id"; NX_REV_WHY="$NX_REV_WHY$hnl$id$POLARIS_TAB$NX_WHY";;
            *) NX_REV_HELD="${NX_REV_HELD:+$NX_REV_HELD }$id";;
          esac
        fi
      else NX_REV_HELD="${NX_REV_HELD:+$NX_REV_HELD }$id"; fi
      continue;; esac
    # one-yes.md section 2: the ONE predicate (ownership.sh) — rc 0 is landable, else the human lane
    if ! plan_covers "$f" >/dev/null 2>&1; then NX_REV_HUMAN="${NX_REV_HUMAN:+$NX_REV_HUMAN }$id"
    elif ! _nx_gate "$f"; then NX_REV_REVIEW="${NX_REV_REVIEW:+$NX_REV_REVIEW }$id"; NX_REV_WHY="$NX_REV_WHY$hnl$id$POLARIS_TAB$NX_WHY"
    else NX_REV_OK="${NX_REV_OK:+$NX_REV_OK }$id"; fi
  done
  lease="$LOCKS/.int-lease"
  if [ -d "$lease" ]; then
    who; now="$(date +%s)"
    # `read`, never `cat | tr`: two forks per file on a hook's clock (T-178). `2>/dev/null` sits
    # BEFORE the `<` so a missing file stays silent (redirections apply left to right), and
    # `|| true` because set -e would die on a missing file or a last line with no newline.
    e=""; read -r e 2>/dev/null < "$lease/epoch" || true; e="${e%$'\r'}"; case "$e" in ''|*[!0-9]*) e="$now";; esac
    NX_LEASE_M=$(( (now - e) / 60 ))
    NX_LEASE_WHO=""; IFS= read -r NX_LEASE_WHO 2>/dev/null < "$lease/who" || true
    NX_LEASE_WHO="${NX_LEASE_WHO%$'\r'}"; NX_LEASE_WHO="${NX_LEASE_WHO:-unknown}"
    hp=""; read -r hp 2>/dev/null < "$lease/pid" || true; hp="${hp%$'\r'}"
    sm="$(cfg integration_stale_minutes 45)"; case "$sm" in ''|*[!0-9]*) sm=45;; esac
    NX_LEASE=live
    if [ "$hp" = "$$" ] || [ "$NX_LEASE_WHO" = "$WHO" ]; then NX_LEASE=mine
    elif [ $(( now - e )) -gt $(( sm * 60 )) ]; then
      dead=0
      case "$hp" in ''|*[!0-9]*) dead=1;;
        *) case "${OSTYPE:-}" in
             msys*|cygwin*) ps -W 2>/dev/null | awk -v p="$hp" '$1==p{f=1} END{exit !f}' || dead=1;;
             *) kill -0 "$hp" 2>/dev/null || dead=1;;
           esac;;
      esac
      { [ "$dead" -eq 1 ] || [ $(( now - e )) -gt $(( 2 * sm * 60 )) ]; } && NX_LEASE=stale
    fi
  fi
  [ -n "$NX_REV_OK" ] || return 1
  case "$NX_LEASE" in absent|mine|stale) return 0;; esac
  return 1
}

_nx_gate() { # _nx_gate <taskfile> — the review gate (review-gate.md § 4) as next asks it, ONCE per card
  # per call: rc 0 for a card that is not risk: high, without loading the review lib; for a gated card
  # the lib's _review_gate, its one reason line in NX_WHY on rc 1. The lib is loaded with § 0's one
  # line, in THIS shell; still missing → fail closed for the gated card with § 0's reason.
  local rk
  NX_WHY=""
  rk="$(fm_get risk "$1" 2>/dev/null)" || rk=""
  [ "$rk" = high ] || return 0
  declare -F _review_gate >/dev/null 2>&1 || . "$OPS_DIR/lib/review.sh" 2>/dev/null || true
  if ! declare -F _review_gate >/dev/null 2>&1; then
    NX_WHY="review lib missing (ops/lib/review.sh) — re-run the installer"; return 1
  fi
  NX_WHY="$(_review_gate "$1")" && return 0
  NX_WHY="${NX_WHY%%$'\n'*}"; NX_WHY="${NX_WHY:-review record unreadable — fail closed}"
  return 1
}

_nx_own() { # _nx_own <ID> — rc 0 when this session's MAIN thread built the card (approve-once-amend-T-448
  # § 2): its builder record <primary>/.polaris/agents/<ID>.tsv (review-gate.md § 12.2) has a row with
  # this session id and agent id `-`. No record → the card's lock meta line 4 is this session. A session
  # whose rows all carry an agent id is a conductor, never the builder. Builtins only.
  local sid="${CLAUDE_CODE_SESSION_ID:--}" f="$PRIMARY/.polaris/agents/$1.tsv" v r a m=""
  [ "$sid" != "-" ] || return 1
  if [ -f "$f" ]; then
    while IFS="$POLARIS_TAB" read -r v r a m; do
      [ "$r" = "$sid" ] && [ "$a" = - ] && return 0
    done < "$f" 2>/dev/null
    return 1
  fi
  { read -r m && read -r m && read -r m && IFS= read -r m; } 2>/dev/null < "$LOCKS/$1/meta" || return 1
  [ "${m%$'\r'}" = "$sid" ]
}

_nx_sub() { # _nx_sub <ID> — rc 0 when this session's rows in the card's builder record (review-gate.md
  # § 12.2, <primary>/.polaris/agents/<ID>.tsv) ALL carry an agent id: its subagents built the card, the
  # session did not (no-dead-ends § 8). Any row of this session with agent id `-` (or none), no row of
  # this session, or no record ⇒ rc 1, today's answer. Builtins only: the anchor hook's 10 s clock.
  local sid="${CLAUDE_CODE_SESSION_ID:--}" f="$PRIMARY/.polaris/agents/$1.tsv" v r a m seen=1
  [ "$sid" != "-" ] && [ -f "$f" ] || return 1
  while IFS="$POLARIS_TAB" read -r v r a m; do
    [ "$r" = "$sid" ] || continue
    case "${a%$'\r'}" in ''|-) return 1;; esac
    seen=0
  done < "$f" 2>/dev/null
  return "$seen"
}

_nx_being() { # _nx_being <ID> <tree now> — rc 0 when a reviewer is reading the card now (amend-T-448
  # § 3): the Stop hook's mark <primary>/.polaris/reviewing/<ID> is a regular file of exactly ONE line
  # `<epoch><TAB><tree>` — epoch 1-11 digits, no leading zero, at most now + 60; tree 40 lowercase hex
  # (SHA-1) or 64 (a SHA-256 repository) —
  # younger than NX_REVIEWING_SECS, naming the branch's tree now, newer than the record's latest round.
  # Anything else is no mark (the card is named), so this file can never fail `next` (§ 3.1).
  local f="$PRIMARY/.polaris/reviewing/$1" e="" t="" x="" now r n c re=0
  [ -f "$f" ] && [ -r "$f" ] || return 1
  { IFS= read -r e || [ -n "$e" ]; } 2>/dev/null < "$f" || return 1
  { read -r x; x=""; read -r x || [ -n "$x" ]; } 2>/dev/null < "$f" && return 1   # a second line: no mark
  e="${e%$'\r'}"; t="${e#*$POLARIS_TAB}"; [ "$t" != "$e" ] || return 1; e="${e%%$POLARIS_TAB*}"
  case "$e" in [1-9]|[1-9]*[0-9]) ;; *) return 1;; esac
  case "$e" in *[!0-9]*) return 1;; esac
  [ "${#e}" -le 11 ] || return 1
  [ "${#t}" -eq 40 ] || [ "${#t}" -eq 64 ] || return 1
  case "$t" in *[!0-9a-f]*) return 1;; esac
  [ "$t" = "$2" ] || return 1
  now="${EPOCHSECONDS:-$(date +%s)}"
  [ "$e" -le $(( now + 60 )) ] || return 1
  [ $(( now - e )) -lt "$NX_REVIEWING_SECS" ] || return 1
  if [ -f "$BOARD/reviews/$1.tsv" ]; then
    while IFS="$POLARIS_TAB" read -r r n x c; do
      [ "$r" = round ] || continue
      case "$x" in [1-9]*) case "$x" in *[!0-9]*) ;; *) [ "${#x}" -le 11 ] && re="$x";; esac;; esac
    done < "$BOARD/reviews/$1.tsv" 2>/dev/null
  fi
  [ "$e" -gt "$re" ]
}
NX_REVIEWING_SECS=1200   # a reviewer that died is named again after 20 minutes (amend-T-448 § 3)

_nx_inwt() { # _nx_inwt <worktree path> — rc 0 when $PWD is that folder or below it. Folded on both
  # sides, builtins only: `\` → `/`, a leading /<letter>/ → <letter>:/, no case (smooth.md § 5.5).
  local vv vs="${1//\\//}" vm=0 vk=1
  [ -n "$vs" ] || return 1
  vv="${PWD//\\//}"
  case "$vv" in /[A-Za-z]/*) vv="${vv:1:1}:/${vv:3}";; esac
  case "$vs" in /[A-Za-z]/*) vs="${vs:1:1}:/${vs:3}";; esac
  shopt -q nocasematch && vm=1; shopt -s nocasematch
  case "$vv/" in "${vs%/}"/*) vk=0;; esac
  [ "$vm" -eq 1 ] || shopt -u nocasematch
  return "$vk"
}

_nx_pset() { # _nx_pset <slug> — no-dead-ends § 6: NX_PSET = the run's plan set, space-wrapped: every slug
  # _plan_set (presence.sh) prints for <slug>, which shares its approval; a slug with no valid record —
  # or no record file at all, checked first so it costs no fork — stands alone. Cached per slug for the
  # process: one `next` reads the record once, for picking and promoting alike.
  local s
  [ -n "${NX_PSET_OF+x}" ] && [ "$NX_PSET_OF" = "$1" ] && return 0
  NX_PSET_OF="$1"; NX_PSET=" $1 "
  [ -n "$1" ] && [ -f "$BOARD/approvals/$1.tsv" ] && declare -F _plan_set >/dev/null 2>&1 || return 0
  s="$(_plan_set "$1" 2>/dev/null)" || return 0
  s=" ${s//$'\n'/ } "
  case "$s" in *" $1 "*) NX_PSET="$s";; esac
  return 0
}

_nx_inset() { # _nx_inset <plan> — rc 0 when a card's plan: belongs to the run's plan set (NX_PSET, set by
  # _nx_pset): the run's plan itself, exactly as before, or a slug of its set — matched whole, and only
  # a well-formed slug (no blank, no glob) can match a set member.
  [ -n "$1" ] || return 1
  [ "$1" = "$NX_PSET_OF" ] && return 0
  case "$1" in *[!A-Za-z0-9._-]*) return 1;; esac
  case "$NX_PSET" in *" $1 "*) return 0;; esac
  return 1
}

next_claimable() { # next_claimable — row 3's predicate: the top-wsjf ready task (ties by ID) that is
  # unlocked, not in this session's `avoid` list and not foreign. Foreign = drain: plan AND a
  # recorded session plan (<dir>/plan exists and is non-empty) AND the task's plan: is EMPTY or ≠
  # that plan (stay-on-request.md § 2 — a leftover with no plan: is foreign too, not just a
  # mismatched one). No plan file, or an empty one ⇒ nothing is foreign — a bare `start` on an
  # untagged board keeps taking the top task, exactly as before. NX_BUILD + NX_BUILD_NOTE ·
  # NX_FOREIGN (finish names them) · NX_READY_N.
  local d f id w pl drain myplan="" have="" cands="" title pts
  d="$(next_dir)"; drain="$(cfg drain plan)"
  if [ -f "$d/plan" ]; then myplan="$(tr -d ' \r\n' < "$d/plan")"; [ -n "$myplan" ] && have=1; fi
  # no-dead-ends § 6: "≠ that plan" reads "not in that plan's set" — the slugs one approval covers
  [ "$drain" = "plan" ] && [ -n "$have" ] && _nx_pset "$myplan"
  NX_BUILD=""; NX_BUILD_NOTE=""; NX_FOREIGN=""; NX_READY_N=0
  for f in "$BOARD/ready/"*.md; do [ -e "$f" ] || break
    id="${f##*/}"; id="${id%.md}"; NX_READY_N=$(( NX_READY_N + 1 ))
    [ -d "$LOCKS/$id" ] && continue
    grep -qx "$id" "$d/avoid" 2>/dev/null && continue
    pl="$(fm_get plan "$f" 2>/dev/null || true)"
    if [ "$drain" = "plan" ] && [ -n "$have" ] && ! _nx_inset "$pl"; then
      NX_FOREIGN="${NX_FOREIGN:+$NX_FOREIGN }$id"; continue
    fi
    w="$(fm_get wsjf "$f")"; case "$w" in ''|*[!0-9.]*) w=0;; esac
    cands="$cands$w$POLARIS_TAB$id
"
  done
  [ -n "$cands" ] || return 1
  NX_BUILD="$(printf '%s' "$cands" | sort -t "$POLARIS_TAB" -k1,1rn -k2,2 | sed -n 1p | cut -f2)"
  f="$BOARD/ready/$NX_BUILD.md"
  title="$(fm_get title "$f")"; title="${title#\"}"; title="${title%\"}"
  pts="$(fm_get points "$f")"; w="$(fm_get wsjf "$f")"
  NX_BUILD_NOTE="$title (${pts:-?} pts, wsjf ${w:-0})"
  return 0
}

next_promote() { # next_promote [--do] — row 4's scan, and `--do`'s worker. Every backlog/ task (wsjf
  # desc; files without frontmatter such as IDEAS.md skipped) is held to the FULL ready gate, drift's
  # checks reused: every depends_on in done/ · contract file exists · the size rule (_card_ok) · no
  # unapproved `ask` scope (rules_gate) · files_owned disjoint from ready/ ∪ active/ BOTH directions
  # (pat_overlap — claim's loop, builder.sh) INCLUDING tasks accepted earlier in this pass. Scan
  # fills NX_ELIGIBLE and writes nothing; `--do` re-checks INSIDE the mutex, moves each passer
  # (mv + set_fm + evt promote), lands ONE board_commit + sync_board, and returns NX_PROMOTED.
  # v2: under `drain: plan` a candidate carrying a DIFFERENT plan slug than this run's is HELD by
  # name, never adopted — one "go" authorises one plan, and the refusal is reported, not silent.
  local mode="${1:-}" f id w cands="" acc="" pts v d g gid cpat apat over deps others
  local drain myplan="" pl pdir wt dc have="" row con dl st cl mpf="" nxw="" nl='
'
  NX_ELIGIBLE=""; NX_PROMOTED=""; NX_HELD=""; NX_NEXT_PLAN=""
  set --
  for f in "$BOARD/backlog/"*.md; do [ -e "$f" ] || break
    v=""; IFS= read -r v 2>/dev/null < "$f" || true
    [ "${v%$'\r'}" = "---" ] && { have=1; set -- "$@" "$f"; }
  done
  [ -n "$have" ] || return 1
  [ "$mode" = "--do" ] && mutex_on
  # hour.md § 8: every gate key of every backlog/ task in ONE awk pass, read after the mutex so `--do`
  # still judges what it moves. Each key reads as its old per-file reader did (_np_rows says how), one
  # row per task: wsjf TAB id TAB points TAB contract TAB plan TAB deps (space-led) TAB steps (US-joined).
  cands="$(_np_rows "$@")"
  # P, this run's plan (contract v2): the session's `plan` file, stamped at its first claim; else the
  # single distinct slug the in-flight tasks carry; else none. `drain: plan` AND P known is the only
  # state that filters, so a repo that never uses plan slugs — and a board between two runs — promotes
  # exactly as v1 did. The two reads are next_claimable's, so "foreign" means one thing in both passes.
  drain="$(cfg drain plan)"; pdir="$(next_dir)"
  [ -f "$pdir/plan" ] && myplan="$(tr -d ' \r\n' < "$pdir/plan")"
  [ -n "$myplan" ] && [ -n "${CLAUDE_CODE_SESSION_ID:-}" ] && mpf=1   # read, never guessed (§ 7 needs it)
  if [ -z "$myplan" ] && [ "$drain" = plan ]; then
    set --
    for g in "$BOARD/ready/"*.md "$BOARD/active/"*.md "$BOARD/review/"*.md; do [ -e "$g" ] && set -- "$@" "$g"; done
    if [ $# -gt 0 ]; then
      while IFS= read -r pl; do [ -z "$pl" ] && continue
        case "$myplan" in '') myplan="$pl";; "$pl") ;; *) myplan=""; break;; esac  # two slugs in flight ⇒ none
      done <<EOF_PL
$(_np_plans "$@")
EOF_PL
    fi
  fi
  # one listing per column the deps resolve against (ids space-wrapped), instead of a probe per dep
  local c_done c_active c_review c_ready c_blocked c_backlog
  for g in done active review ready blocked backlog; do
    cl=" "; for f in "$BOARD/$g/"*.md; do [ -e "$f" ] || break; f="${f##*/}"; cl="$cl${f%.md} "; done
    case "$g" in
      done) c_done="$cl";; active) c_active="$cl";; review) c_review="$cl";;
      ready) c_ready="$cl";; blocked) c_blocked="$cl";; *) c_backlog="$cl";;
    esac
  done
  # never-stall § 13.1: a review/ card whose [<ID>] commit is on the open wave counts as done for the
  # gate — building never stops for a seal. ONE git call, and only when review/ holds anything.
  local c_landed=" "
  [ "$c_review" = " " ] || c_landed=" $(_wave_landed - $c_review) "
  # no-dead-ends § 6: a card is this run's when its plan: is in the set of P's approval (P alone without one)
  if [ "$drain" = plan ] && [ -n "$myplan" ]; then
    _nx_pset "$myplan"
    [ -n "$mpf" ] && _np_next "$cands" "$c_landed" && myplan="$NX_NEXT_PLAN"
  fi
  while IFS= read -r row; do
    [ -n "$row" ] || continue
    row="${row#*$POLARIS_TAB}"; id="${row%%$POLARIS_TAB*}"; row="${row#*$POLARIS_TAB}"
    pts="${row%%$POLARIS_TAB*}"; row="${row#*$POLARIS_TAB}"
    con="${row%%$POLARIS_TAB*}"; row="${row#*$POLARIS_TAB}"
    pl="${row%%$POLARIS_TAB*}"; row="${row#*$POLARIS_TAB}"
    dl="${row%%$POLARIS_TAB*}"; st="${row#*$POLARIS_TAB}"; st="${st//$'\037'/$nl}"
    f="$BOARD/backlog/$id.md"; [ -f "$f" ] || continue
    # EVERY gate failure is HELD with its reason, one line naming the task — the first failure wins.
    # These three used to `continue` in silence, so a planned task could fall out of both the
    # eligible and the held list and vanish from the run without a word (T-178, audit quality-5).
    # Which tasks pass is unchanged: only the silence is gone.
    # a contract is OPTIONAL (SOLO.md step 1: most small tasks have no seam). Only a contract that
    # is NAMED but MISSING fails the gate — Invariant 3 forbids a missing one, never an absent one.
    over=""
    [ -n "$con" ] && [ ! -f "$PRIMARY/$con" ] && over="held: $id — contract $con missing"
    # the size rule (hour.md § 6): the one predicate `new` and drift use; an empty points: keeps its
    # own line, so a board with no chain card prints what it always did.
    if [ -z "$over" ] && ! _card_ok "$pts" "$st"; then
      if [ -z "$pts" ]; then over="held: $id — points not set (must be 1-5)"
      else over="held: $id — points $pts must be 1-5, or up to 13 with steps: — split it"; fi
    fi
    deps=""; wt=""
    while IFS= read -r d; do [ -z "$d" ] && continue
      deps="${deps:+$deps, }$d"
      case "$c_done" in *" $d "*) continue;; esac
      case "$c_landed" in *" $d "*) continue;; esac
      dc=""
      for g in active review ready blocked backlog; do
        case "$g" in
          active) cl="$c_active";; review) cl="$c_review";; ready) cl="$c_ready";;
          blocked) cl="$c_blocked";; *) cl="$c_backlog";;
        esac
        case "$cl" in *" $d "*) dc="$g"; break;; esac
      done
      wt="${wt:+$wt, }$d (${dc:-no such task})"
    done <<EOF_DEP
${dl// /$nl}
EOF_DEP
    [ -z "$over" ] && [ -n "$wt" ] && over="held: $id — waits on $wt"
    # the plan gate, ahead of the disjointness loop: a candidate with NO plan: is never foreign (the
    # rule next_claimable applies to ready/, so riders still flow), and a foreign one is held WITH ITS
    # REASON — a silent drop lands in neither the eligible nor the held list and reads as a bug (T-130).
    if [ -z "$over" ] && [ "$drain" = plan ] && [ -n "$myplan" ] && [ -n "$pl" ] && ! _nx_inset "$pl"; then
      over="held: $id — plan $pl is not this run's ($myplan) — drain: plan"
    fi
    # already held: skip the disjointness walk — it can never overwrite a reason once one is set
    [ -n "$over" ] && { NX_HELD="$NX_HELD   $over
"; continue; }
    others="$(for g in "$BOARD/active/"*.md "$BOARD/ready/"*.md; do [ -e "$g" ] && printf '%s\n' "$g"; done; printf '%s' "$acc")"
    while IFS= read -r cpat; do [ -z "$cpat" ] && continue
      if [ -z "$over" ] && rules_gate "$cpat" "$id" && [ "$RULES_GATE" = "ask" ]; then
        over="held: $id — ask scope $RULES_GATE_SCOPE needs a human's yes"
      fi
      while IFS= read -r g; do [ -e "$g" ] || continue
        gid="${g##*/}"; gid="${gid%.md}"; [ "$gid" = "$id" ] && continue
        while IFS= read -r apat; do [ -z "$apat" ] && continue
          if [ -z "$over" ] && pat_overlap "$cpat" "$apat"; then over="held: $id — overlaps $gid on '$cpat'"; fi
        done <<EOF_APAT
$(fm_list files_owned "$g")
EOF_APAT
      done <<EOF_OTH
$others
EOF_OTH
    done <<EOF_CPAT
$(fm_list files_owned "$f")
EOF_CPAT
    [ -n "$over" ] && { NX_HELD="$NX_HELD   $over
"; continue; }
    NX_ELIGIBLE="${NX_ELIGIBLE:+$NX_ELIGIBLE }$id"
    [ -n "$NX_NEXT_PLAN" ] && _nx_inset "$pl" && nxw=1   # § 7: a card of the next plan passed the gate
    if [ "$mode" = "--do" ]; then
      mv "$f" "$BOARD/ready/$id.md"; set_fm status ready "$BOARD/ready/$id.md"
      evt promote "$id" "deps done: ${deps:-none}" "$pts"; f="$BOARD/ready/$id.md"
      # the listings follow the move, so a later task waiting on this one names ready/, as it did
      c_backlog="${c_backlog/ $id / }"; c_ready="$c_ready$id "
    fi
    acc="$acc$f
"
  done <<EOF_CAND
$(printf '%s\n' "$cands" | sort -t "$POLARIS_TAB" -k1,1rn -k2,2)
EOF_CAND
  # § 7: a next plan none of whose cards passed the gate does not start — its note (NX_HELD's first
  # line, written by _np_next) goes, and nothing is written
  if [ -n "$NX_NEXT_PLAN" ] && [ -z "$nxw" ]; then
    NX_HELD="${NX_HELD#*$nl}"; NX_NEXT_PLAN=""
  fi
  if [ "$mode" = "--do" ]; then
    NX_PROMOTED="$NX_ELIGIBLE"
    # § 7: the run-plan write approve --plan makes — only once a card of the next plan was promoted, so
    # a next plan whose every card is held never takes the run over. Inside the mutex, before the commit.
    if [ -n "$nxw" ]; then
      { mkdir -p "$pdir" && printf '%s\n' "$NX_NEXT_PLAN" > "$pdir/plan"; } 2>/dev/null || true
    fi
    # ONE commit for the pass; the moved set carries EVENTS.ndjson, so every `evt promote` rides it.
    [ -n "$NX_PROMOTED" ] && { board_commit "chore(board): promote $NX_PROMOTED"; sync_board; }
    mutex_off; trap - EXIT
  fi
  [ -n "$NX_ELIGIBLE" ]
}

_np_next() { # _np_next <rows> <landed> — no-dead-ends § 7, asked by next_promote under `drain: plan` only
  # when the run's plan was READ from this session's plan file (a session id set, never the guess from
  # the cards in flight: once two plans are in flight that guess is empty and nothing would filter), with
  # NX_PSET set: rc 0 when the next approved plan starts now, its slug in NX_NEXT_PLAN and NX_PSET widened
  # to its set. Only under `publish: pr`, and only when the run's set has nothing left but its PR merge:
  # no card of the set in backlog/ (<rows>, _np_rows'), ready/ or active/, and every one in review/ landed
  # on a sealed wave — its `[<ID>]` subject in $BASE and not on the open wave (<landed>, the caller's
  # _wave_landed list) — so two plans never land into one wave. The next plan = the valid record (line 1
  # a well-formed approved row) with the oldest epoch, not in the set, that has a card in backlog/; never
  # inferred from a card. Its note rides NX_HELD, so `next` prints it once; next_promote --do writes the
  # run-plan file only after a card of it was promoted. Forks: none while a card of the set is in
  # backlog/, ready/ or active/ (the normal state mid-run) — the columns are read with builtins; then
  # one cfg, and one git log when the set has review/ cards.
  local rows="$1" landed="$2" row pl bpl=" " g id rv="" s l e best="" be="" subj old nl='
'
  NX_NEXT_PLAN=""
  while IFS= read -r row; do
    [ -n "$row" ] || continue
    row="${row#*$POLARIS_TAB}"; row="${row#*$POLARIS_TAB}"; row="${row#*$POLARIS_TAB}"; row="${row#*$POLARIS_TAB}"
    pl="${row%%$POLARIS_TAB*}"
    _nx_inset "$pl" && return 1   # the run's set still has a card in backlog/
    case "$pl" in ''|*[!A-Za-z0-9._-]*) continue;; esac
    case "$bpl" in *" $pl "*) ;; *) bpl="$bpl$pl ";; esac
  done <<EOF_NR
$rows
EOF_NR
  [ "$bpl" != " " ] || return 1
  for g in "$BOARD/ready/"*.md "$BOARD/active/"*.md "$BOARD/review/"*.md; do
    [ -f "$g" ] || continue
    _nx_plan_of "$g"; _nx_inset "$NX_PL" || continue
    case "$g" in "$BOARD/review/"*) id="${g##*/}"; rv="$rv ${id%.md}";; *) return 1;; esac
  done
  [ "$(cfg publish direct)" = pr ] || return 1
  if [ -n "$rv" ]; then
    set --
    for id in $rv; do
      case "$landed" in *" $id "*) return 1;; esac
      set -- "$@" --grep "[$id]"
    done
    subj="$(git -C "$PRIMARY" log --fixed-strings "$@" --format=%s "$BASE" -- 2>/dev/null)" || return 1
    subj="${subj//$'\r'/}"
    for id in $rv; do
      case "$subj$nl" in *"[$id]$nl"*) ;; *) return 1;; esac
    done
  fi
  for g in "$BOARD"/approvals/*.tsv; do
    [ -f "$g" ] && [ -r "$g" ] || continue
    s="${g##*/}"; s="${s%.tsv}"
    _plan_record_path "$s" >/dev/null 2>&1 || continue
    case "$NX_PSET" in *" $s "*) continue;; esac
    case "$bpl" in *" $s "*) ;; *) continue;; esac
    l=""; { IFS= read -r l || [ -n "$l" ]; } 2>/dev/null < "$g" || continue
    l="${l%$'\r'}"; _plan_record_ok "$l" 2>/dev/null || continue
    e="${l#*$POLARIS_TAB}"; e="${e%%$POLARIS_TAB*}"
    [ "${#e}" -le 18 ] || continue
    if [ -z "$best" ] || [ "$e" -lt "$be" ]; then best="$s"; be="$e"; fi
  done
  [ -n "$best" ] || return 1
  old="${NX_PSET# }"; old="${old% }"
  NX_NEXT_PLAN="$best"; _nx_pset "$best"
  NX_HELD="$NX_HELD   next plan: $best starts while $old wait for the PR
"
  return 0
}

_nx_plan_of() { # _nx_plan_of <task.md> — NX_PL = the file's frontmatter plan: as fm_get reads it (first
  # match inside the first --- block, the " #" comment stripped, blanks trimmed), builtins only.
  local l fs=0
  NX_PL=""
  while IFS= read -r l || [ -n "$l" ]; do
    l="${l%$'\r'}"
    if [ "$l" = "---" ]; then fs=$((fs + 1)); [ "$fs" -lt 2 ] || return 0; continue; fi
    [ "$fs" -eq 1 ] || continue
    case "$l" in plan:*) ;; *) continue;; esac
    l="${l#plan:}"
    case "$l" in *[[:blank:]]#*) l="${l%%[[:blank:]]#*}";; esac
    l="${l#"${l%%[![:blank:]]*}"}"; l="${l%"${l##*[![:blank:]]}"}"
    NX_PL="$l"; return 0
  done < "$1" 2>/dev/null
  return 0
}

_np_rows() { # _np_rows <task.md…> — next_promote's one pass (hour.md § 8): per file one row
  # wsjf TAB id TAB points TAB contract TAB plan TAB deps TAB steps. Scalars read as fm_get reads them
  # (first match, the " #" comment stripped before the blanks), a non-number wsjf as 0; deps as dep_ids
  # gives them (fm_list items, [ ] , and blanks as separators) space-joined; steps as fm_list, \037-joined.
  awk '
    function trim(s) { sub(/[ \t]#.*$/, "", s); sub(/^[ \t]*/, "", s); sub(/[ \t\r]*$/, "", s); return s }
    function dep(s,   n, j, p) {
      gsub(/\[/, " ", s); gsub(/\]/, " ", s); gsub(/[,\t]/, " ", s); n = split(s, p, " ")
      for (j = 1; j <= n; j++) if (p[j] != "") dl = dl " " p[j]
    }
    function item(k, s) { if (k == "depends_on") dep(s); else st = st (st == "" ? "" : "\037") s }
    function emit(k, s,   n, j, p, it) {
      if (s == "") return
      if (s ~ /^\[.*\]$/) {
        s = substr(s, 2, length(s) - 2); n = split(s, p, ",")
        for (j = 1; j <= n; j++) { it = p[j]; sub(/^[ \t]*/, "", it); sub(/[ \t]*$/, "", it); if (it != "") item(k, it) }
        return
      }
      item(k, s)
    }
    function flush(   id, w) {
      if (fn == "") return
      id = fn; sub(/.*[\/\\]/, "", id); sub(/\.md$/, "", id)
      w = v["wsjf"]; if (w == "" || w ~ /[^0-9.]/) w = "0"
      printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\n", w, id, v["points"], v["contract"], v["plan"], dl, st
    }
    BEGIN { split("wsjf points contract plan", sk, " ") }
    FNR == 1 { flush(); fn = FILENAME; fs = 0; on = ""; dl = ""; st = ""; split("", v); split("", got) }
    /^---[\r]?$/ { fs++; next }
    fs != 1 { next }
    {
      for (j = 1; j <= 4; j++) if (!(sk[j] in got) && index($0, sk[j] ":") == 1) {
        v[sk[j]] = trim(substr($0, length(sk[j]) + 2)); got[sk[j]] = 1
      }
      if (index($0, "depends_on:") == 1) { on = "depends_on"; emit(on, trim(substr($0, 12))); next }
      if (index($0, "steps:") == 1) { on = "steps"; emit(on, trim(substr($0, 7))); next }
      if (on != "" && $0 ~ /^[ \t]*-[ \t]/) {
        s = $0; sub(/[ \t]#.*$/, "", s); sub(/^[ \t]*-[ \t]*/, "", s); sub(/[ \t\r]*$/, "", s)
        if (s != "") item(on, s)
        next
      }
      if (on != "" && $0 ~ /^[A-Za-z_]/) on = ""
    }
    END { flush() }' "$@" 2>/dev/null || true
}

_np_plans() { # _np_plans <task.md…> — each file's plan: as fm_get reads it, one line per file, in order
  awk '
    FNR == 1 { if (seen) print p; seen = 1; p = ""; fs = 0; got = 0 }
    /^---[\r]?$/ { fs++; next }
    fs == 1 && !got && index($0, "plan:") == 1 {
      p = substr($0, 6); sub(/[ \t]#.*$/, "", p); sub(/^[ \t]*/, "", p); sub(/[ \t\r]*$/, "", p); got = 1
    }
    END { if (seen) print p }' "$@" 2>/dev/null || true
}

next_inplan() { # next_inplan <ID...> — 0 only when this session recorded a plan AND every task named
  # carries that plan: slug (T-230: run caps count only work OUTSIDE the plan; fix waves, scouts and
  # foreign drain carry another slug, or none, so they still count).
  local d mp="" id f pl
  d="$(next_dir)"; [ -f "$d/plan" ] && mp="$(tr -d ' \r\n' < "$d/plan")"
  [ -n "$mp" ] && [ "$#" -gt 0 ] || return 1
  for id in "$@"; do
    f="$(task_file "$id" 2>/dev/null)" || return 1
    pl="$(fm_get plan "$f" 2>/dev/null || true)"; [ "$pl" = "$mp" ] || return 1
  done
  return 0
}

next_budget() { # next_budget <N> — row 2's predicate, asked ONLY when a build or a promote would
  # otherwise fire: hops ≥ run_max_tasks (cap ≠ 0), or minutes since max(started, prompted-at) ≥
  # run_max_minutes (cap ≠ 0). NX_CAP names the cap that hit; NX_BUDGET_NOTE is the CONDUCTOR's
  # verbatim budget line, N = ready + eligible backlog. Caps default as ops/KEYS.tsv does.
  local d hops mt mm now s p base
  d="$(next_dir)"; NX_CAP=""; NX_BUDGET_NOTE=""
  mt="$(cfg run_max_tasks 12)"; case "$mt" in ''|*[!0-9]*) mt=12;; esac
  mm="$(cfg run_max_minutes 90)"; case "$mm" in ''|*[!0-9]*) mm=90;; esac
  hops=""; read -r hops 2>/dev/null < "$d/hops" || true; hops="${hops%$'\r'}"; case "$hops" in ''|*[!0-9]*) hops=0;; esac
  [ "$mt" -ne 0 ] && [ "$hops" -ge "$mt" ] && NX_CAP=run_max_tasks
  if [ -z "$NX_CAP" ] && [ "$mm" -ne 0 ]; then
    now="$(date +%s)"; base=0
    for p in started prompted-at; do
      s=""; read -r s 2>/dev/null < "$d/$p" || true; s="${s%$'\r'}"; case "$s" in ''|*[!0-9]*) continue;; esac
      [ "$s" -gt "$base" ] && base="$s"
    done
    [ "$base" -gt 0 ] && [ $(( (now - base) / 60 )) -ge "$mm" ] && NX_CAP=run_max_minutes
  fi
  [ -n "$NX_CAP" ] || return 1
  NX_BUDGET_NOTE="budget: $NX_CAP reached — ${1:-0} tasks left on the board; say start to continue"
  return 0
}

next_route() { # next_route — the decision table (role-handover.md), first match wins, one read of
  # the board: line 1 = `<verb>[ <ID>]`, every other line a three-space note (the `triage` shape).
  # Writes nothing. `wait` is NEVER emitted with nothing in flight; `stop` fires only where a build
  # or promote would otherwise have, so a budget stops work rather than inventing it.
  local d sid lk id f n can=0 pro=0 mine="" active="" blocked="" bgs="" p own cwds m vs vv vm vk bn bsha="" tdue="" nl='
' crs="" lcw="" dd="" al land=0 rvw rvb
  d="$(next_dir)"; sid="${CLAUDE_CODE_SESSION_ID:--}"
  # 0 — my own live lock on an active task: never a second task mid-task
  if [ "$sid" != "-" ]; then
    for lk in "$LOCKS"/*/; do [ -e "$lk" ] || break
      lk="${lk%/}"; id="${lk##*/}"
      m=""; vs=""; { read -r m && read -r m && read -r m && IFS= read -r m && read -r vs && IFS= read -r vs; } 2>/dev/null < "$lk/meta" || true   # meta line 4 = the sid
      [ "${m%$'\r'}" = "$sid" ] || continue
      mine="${mine:+$mine }$id"
      # smooth.md § 5.5: line 6 = the card's worktree. Builder subagents share the conductor's sid, so
      # with line 6 present only a caller standing in that folder (or below it) is told to resume.
      # Folded on both sides, builtins only: `\` → `/`, a leading /<letter>/ → <letter>:/, no case.
      vs="${vs%$'\r'}"
      if [ -n "$vs" ]; then
        vv="${PWD//\\//}"; vs="${vs//\\//}"
        case "$vv" in /[A-Za-z]/*) vv="${vv:1:1}:/${vv:3}";; esac
        case "$vs" in /[A-Za-z]/*) vs="${vs:1:1}:/${vs:3}";; esac
        vm=0; shopt -q nocasematch && vm=1; shopt -s nocasematch
        vk=0; case "$vv/" in "${vs%/}"/*) vk=1;; esac
        [ "$vm" -eq 1 ] || shopt -u nocasematch
        [ "$vk" -eq 1 ] || continue
      fi
      if task_file "$id" active >/dev/null; then printf 'resume %s\n' "$id"
        note "mid-task: your own lock is live — finish or release before anything else"; return 0; fi
    done
  fi
  # 0.5 — a gated review/ card waiting for a REVIEWER (review-gate.md § 5.1, approve-once-amend-T-448
  # §§ 2-5): ID order, its gate reason (computed once, in next_landable) `no review yet …` or `review is
  # stale …`. Not named, and listed `waiting for review:` instead: a card waiting on anything else ·
  # a card whose feat/<ID> does not resolve here · this session's own card (_nx_own, or the caller
  # stands in its worktree — lock meta line 6 — or below it, row 0's fold). A card a reviewer is reading
  # now (_nx_being) is listed `being reviewed:` and holds the run at `wait`, never `finish`.
  next_landable && land=1
  rvw=""; rvb=""
  for id in $NX_REV_REVIEW; do
    vk="${NX_REV_WHY#*$nl$id$POLARIS_TAB}"; vk="${vk%%$nl*}"
    case "$vk" in "no review yet "*|"review is stale "*) ;; *) rvw="${rvw:+$rvw }$id"; continue;; esac
    vm="$(git -C "$PRIMARY" rev-parse -q --verify "refs/heads/feat/$id^{tree}" 2>/dev/null)" || vm=""
    [ -n "$vm" ] || { rvw="${rvw:+$rvw }$id (branch feat/$id not found here)"; continue; }
    _nx_own "$id" && { rvw="${rvw:+$rvw }$id"; continue; }
    vs=""; { read -r vs && read -r vs && read -r vs && read -r vs && read -r vs && IFS= read -r vs; } 2>/dev/null < "$LOCKS/$id/meta" || vs=""
    vs="${vs%$'\r'}"
    [ -n "$vs" ] && _nx_inwt "$vs" && { rvw="${rvw:+$rvw }$id"; continue; }
    _nx_being "$id" "$vm" && { rvb="${rvb:+$rvb }$id"; continue; }
    printf 'review %s\n' "$id"
    note "REVIEWER: a separate context reads $id from the primary checkout — bash ops/polaris role REVIEWER, then bash ops/polaris audit $id --review --show"
    return 0
  done
  # 1 — landable review/ work and an open lane (absent · stale · mine), under both landing modes
  if [ "$land" -eq 1 ]; then
    # 1a (role-handover.md v6) — under `landing: self` each lane lands its own card, so while any
    # active/ card still holds a lock with a live beat (beat_live, the one liveness test) the answer
    # is `wait`. Once no lane is live row 1 fires as before: a queued self-land tail is never stranded.
    if [ "$(cfg landing self)" = self ]; then
      al=""
      for f in "$BOARD/active/"*.md; do [ -e "$f" ] || break
        id="${f##*/}"; id="${id%.md}"
        if [ -d "$LOCKS/$id" ] && beat_live "$id"; then al="${al:+$al }$id"; fi
      done
      if [ -n "$al" ]; then
        printf 'wait\n'; note "review/: $NX_REV_OK — landing: self, each lane lands its own"; note "active: $al"
        return 0
      fi
    fi
    printf 'integrate\n'; note "review/: $NX_REV_OK"
    [ -n "$NX_REV_HUMAN" ] && note "risk: high, human approves: $NX_REV_HUMAN"
    [ -n "$NX_REV_HELD" ] && note "held for a yes: $NX_REV_HELD"
    [ -n "$rvb" ] && note "being reviewed: $rvb"
    [ -n "$rvw" ] && note "waiting for review: $rvw"
    return 0
  fi
  # rows 3 and 4 are ASKED here, before rows 1.5 and 2: a budget stops only what would otherwise
  # start, and its note counts what is left, so both predicates must have answered before the cap is
  # consulted. Asking is not printing — row 1.5 still outranks them.
  next_claimable && can=1
  next_promote && pro=1
  n="$(printf '%s' "$NX_ELIGIBLE" | wc -w | tr -d ' ')"
  # 1.5 — the tune-up (tune.md § 6, save-hops.md § 2.1): its CACHED verdict is due for the current
  # base — .polaris/tune-due (tune's, § 2) or .polaris/hops-due (the layout pass's, § 0.5) — and
  # nothing is building or waiting to land: no task file in active/ or review/ (a human-gated one
  # included), the lease not live, no own live bg job. Cards waiting in ready/ or backlog/ NEVER hold
  # it off: the pass keeps off their files (index.py's hold rule). Files only, never `tune` or `hops`
  # itself — this runs on the anchor hook's 10 s clock — and the one fork (git) is paid only once a
  # file already says due. The marker <dir>/tidy is written in the call that prints the verb, so a
  # session is routed to it at most once (§ 0.6) — never named `hops`: that is the Stop hook's counter.
  for f in "$BOARD/active/"*.md; do [ -e "$f" ] || break; f="${f##*/}"; active="${active:+$active }${f%.md}"; done
  # smooth.md § 5.6: a cache that names another commit is STALE, not "nothing due" — with the gate
  # passed and nothing due, ONE refresh (hops --due, then tune) and one more read by the same rules.
  # The refresh names the new base, so it is paid at most once per base; `--brief` never pays it, and
  # a missing cache is never computed here. `p` = refreshed already · `lk` = a cache is stale.
  if [ ! -e "$d/tidy" ] && [ -z "$active$NX_REV_OK$NX_REV_HUMAN$NX_REV_HELD$NX_REV_REVIEW" ] && [ "$NX_LEASE" != live ]; then
    p=0
    while :; do
      lk=""
      vs=""; vv=""; vm=""; vk=""
      IFS="$POLARIS_TAB" read -r vs vv vm vk 2>/dev/null < "$PRIMARY/.polaris/tune-due" || true
      vs="${vs%$'\r'}"; vv="${vv%$'\r'}"; vk="${vk%$'\r'}"
      if [ "$vv" = 0 ] && [ -n "$vs" ] && [ -n "$vk" ] \
         && [ "$vs" = "${bsha:=$(git -C "$PRIMARY" rev-parse --verify -q "$BASE" 2>/dev/null)}" ]; then tdue="$vk"
      else
        [ "$p" -eq 0 ] && [ "${NX_BRIEF:-}" != 1 ] && [ -f "$PRIMARY/.polaris/tune-due" ] \
          && [ -n "${bsha:=$(git -C "$PRIMARY" rev-parse --verify -q "$BASE" 2>/dev/null)}" ] && [ "$vs" != "$bsha" ] && lk=1
        if [ -f "$PRIMARY/.polaris/hops-due" ]; then
          vs=""; vv=""; vm=""
          IFS="$POLARIS_TAB" read -r vs vv vm 2>/dev/null < "$PRIMARY/.polaris/hops-due" || true
          vs="${vs%$'\r'}"; vv="${vv%$'\r'}"; vm="${vm%$'\r'}"
          if [ "$vv" = 0 ] && [ -n "$vs" ] && [ "$(cfg hops on)" != off ] \
             && [ "$vs" = "${bsha:=$(git -C "$PRIMARY" rev-parse --verify -q "$BASE" 2>/dev/null)}" ]; then
            tdue="${vm#layout pass due — }"
          elif [ "$p" -eq 0 ] && [ "${NX_BRIEF:-}" != 1 ] && [ -z "$lk" ] \
             && [ -n "${bsha:=$(git -C "$PRIMARY" rev-parse --verify -q "$BASE" 2>/dev/null)}" ] && [ "$vs" != "$bsha" ] \
             && [ "$(cfg hops on)" != off ]; then lk=1
          fi
        fi
      fi
      [ -z "$tdue" ] && [ -n "$lk" ] || break
      p=1
      "$SELF" hops --due >/dev/null 2>&1 || true
      "$SELF" tune >/dev/null 2>&1 || true
    done
  fi
  # Own live bg jobs, scanned only where an answer needs them: row 1.5 once due, row 5 once nothing
  # would build or promote. Ownership = the job's cwd, never its pid (bg-jobs.md v2).
  if [ -n "$tdue" ] || { [ "$can" -eq 0 ] && [ "$pro" -eq 0 ]; }; then
    cwds="$(printf '%s\n%s\n' "$PRIMARY" "$PWD"; for id in $mine; do wt_path "$id"; printf '\n'; done)"
    cwds="$nl$(printf '%s' "$cwds" | tr 'A-Z\\' 'a-z/')$nl"
    # ZERO forks per folder until a job is proven live (T-178): the registry is never pruned of its
    # `.prev` archives, and one `basename` per folder was 24 s of this route on a 153-folder box —
    # past the anchor hook's 10 s limit. So `.prev` goes first, before any other work, then the rc
    # file, then `kill -0` (a builtin). Only a live rc-less job pays the one `tr` that case-folds.
    for f in "$PRIMARY"/.polaris/bg/*/; do
      case "$f" in *.prev/) continue;; esac
      [ -e "$f" ] || break
      f="${f%/}"; bn="${f##*/}"
      [ -f "$f/rc" ] && continue
      p=""; read -r p 2>/dev/null < "$f/pid" || true
      # walk-away § 2.4: a dead rc-less job is CRASHED (named below), unless a budget kill is mid-retry
      al=1; bg_alive "${p%$'\r'}" || al=0
      [ "$al" -eq 1 ] || [ ! -f "$f/killing" ] || continue
      p=""; IFS= read -r p 2>/dev/null < "$f/cwd" || true
      p="${p%$'\r'}"; p="${p// /}"; [ -n "$p" ] || continue
      p="$(printf '%s' "$p" | tr 'A-Z\\' 'a-z/')"; own=0
      [ "$al" -eq 1 ] && lcw="$lcw$nl$p"
      case "$cwds" in *"$nl$p$nl"*) own=1;; esac
      [ "$own" -eq 1 ] || continue
      if [ "$al" -eq 1 ]; then bgs="${bgs:+$bgs }$bn"; else crs="${crs:+$crs }$bn"; fi
    done
  fi
  if [ -n "$tdue" ] && [ -z "$bgs" ]; then
    { mkdir -p "$d" && date +%s > "$d/tidy"; } 2>/dev/null || true
    NX_HELD=""
    printf 'tidy\n'
    note "tune-up due: $tdue"
    note "run bash ops/polaris role TIDY — one context, it lands at most one task; then bash ops/polaris next"
    return 0
  fi
  if [ "$can" -eq 1 ] || [ "$pro" -eq 1 ]; then
    if ! { { [ "$can" -eq 1 ] && next_inplan $NX_BUILD; } || { [ "$can" -eq 0 ] && next_inplan $NX_ELIGIBLE; }; } && next_budget $(( NX_READY_N + n )); then printf 'stop\n'; note "$NX_BUDGET_NOTE"; return 0; fi
  fi
  if [ "$can" -eq 1 ]; then printf 'build %s\n' "$NX_BUILD"; note "$NX_BUILD_NOTE"; return 0; fi
  if [ "$pro" -eq 1 ]; then printf 'promote\n'
    note "eligible: $NX_ELIGIBLE — bash ops/polaris next --do promotes them under the board lock"; return 0; fi
  # 5 — wait, only with work genuinely in flight: others' lanes · a live foreign lease · an OWN live
  # bg job (scanned above). review/ work only a human can land is NOT in flight (role-handover.md
  # v3): it no longer holds a run open mid-way — row 6 closes the run and names it, and the merge
  # still waits for the human's recorded yes (Invariant 9).
  if [ -n "$active" ] || [ "$NX_LEASE" = live ] || [ -n "$bgs" ] || [ -n "$rvb" ]; then
    printf 'wait\n'
    [ -n "$rvb" ] && note "being reviewed: $rvb"
    [ -n "$rvw" ] && note "waiting for review: $rvw"
    [ -n "$active" ] && note "active: $active"
    [ "$NX_LEASE" = live ] && note "lease: $NX_LEASE_WHO (${NX_LEASE_M}m)"
    for n in $bgs; do note "bg: $n running"; done
    [ -n "$NX_REV_HUMAN" ] && note "review/ awaits a human: $NX_REV_HUMAN"
    [ -n "$NX_REV_HELD" ] && note "held for a yes: $NX_REV_HELD"
    # walk-away § 2.4 — stall lines, armed or not, after every other note: an active card whose beat is
    # older than wt_live_minutes with no live job in its worktree is DEAD; ONE stat for every
    # mtime-only beat (the hooks' `: >` touches), never one fork per card.
    if [ -n "$active" ]; then
      m="$(cfg wt_live_minutes 15)"; case "$m" in ''|*[!0-9]*) m=15;; esac
      vv="$(date +%s)"; vs=""
      for id in $active; do
        f="$GCD/worktrees/$id/polaris-beat"; p=""
        [ -r "$f" ] && { IFS= read -r p 2>/dev/null < "$f" || true; }
        p="${p%$'\r'}"
        case "$p" in ''|*[!0-9]*) [ -e "$f" ] && vs="$vs$nl$f";; *) dd="$dd$nl$id $p";; esac
      done
      if [ -n "$vs" ]; then
        set --
        while IFS= read -r f; do [ -n "$f" ] && set -- "$@" "$f"; done <<EOF_DD
$vs
EOF_DD
        vm="$(stat -c '%Y %n' "$@" 2>/dev/null)" || [ -n "$vm" ] || vm="$(stat -f '%m %N' "$@" 2>/dev/null)" || true
        while IFS=' ' read -r p f; do f="${f%/polaris-beat}"; dd="$dd$nl${f##*/} $p"; done <<EOF_DD
$vm
EOF_DD
      fi
      vm=0; shopt -q nocasematch && vm=1; shopt -s nocasematch
      for id in $active; do
        vk=0
        while IFS=' ' read -r f p; do
          [ "$f" = "$id" ] || continue
          case "$p" in ''|*[!0-9]*) continue;; esac
          [ $(( vv - p )) -lt $(( m * 60 )) ] && vk=1
        done <<EOF_DD
$dd
EOF_DD
        [ "$vk" -eq 1 ] && continue
        case "$lcw$nl" in *"/.polaris/wt/$id$nl"*|*"/.polaris/wt/$id/"*) continue;; esac
        note "dead: $id"
      done
      [ "$vm" -eq 1 ] || shopt -u nocasematch
    fi
    for n in $crs; do note "crashed: $n"; done
    return 0
  fi
  # 6 — otherwise the run's board is done; name what is parked, each only when non-empty. Human-gated
  # review/ work lands here too (v3), carrying the approval note: the close names what waits on you.
  printf 'finish\n'
  [ -n "$NX_FOREIGN" ] && note "foreign queued (drain: plan): $NX_FOREIGN"
  for f in "$BOARD/blocked/"*.md; do [ -e "$f" ] || break; f="${f##*/}"; blocked="${blocked:+$blocked }${f%.md}"; done
  [ -n "$blocked" ] && note "blocked/: $blocked"
  [ -n "$NX_REV_HUMAN" ] && note "risk: high awaiting approval: $NX_REV_HUMAN"
  [ -n "$NX_REV_HELD" ] && note "held for a yes: $NX_REV_HELD"
  [ -n "$rvw" ] && note "waiting for review: $rvw"
  for n in $crs; do note "crashed: $n"; done
  return 0
}

next_brief() { # next_brief — `--brief`: ≤8 lines, no `|` anywhere, markers verbatim, so a compacted
  # chat re-anchors from disk: role (my live lock on an active task ⇒ BUILDER, or CONDUCTOR when its
  # builder record says this session's subagents built it (_nx_sub, no-dead-ends § 8) · lease mine ⇒
  # INTEGRATOR · else none) · task and worktree (only with a lock, and only when the dir exists) ·
  # up to three of MY last events, newest first · line 1 of `next` · the role file it implies (omitted at `role: none`).
  local sid lk id="" col="" role=none wt n line1 rfile now ts ev eid line m
  sid="${CLAUDE_CODE_SESSION_ID:--}"
  if [ "$sid" != "-" ]; then
    for lk in "$LOCKS"/*/; do [ -e "$lk" ] || break
      lk="${lk%/}"
      m=""; { read -r m && read -r m && read -r m && IFS= read -r m; } 2>/dev/null < "$lk/meta" || true   # meta line 4 = the sid
      [ "${m%$'\r'}" = "$sid" ] || continue
      id="${lk##*/}"; col="$(task_col "$id" 2>/dev/null || true)"; break
    done
  fi
  # no-dead-ends § 8: a lock its subagents took (the builder record names an agent id) is a CONDUCTOR's
  if [ -n "$id" ] && [ "$col" = active ]; then role=BUILDER; _nx_sub "$id" && role=CONDUCTOR; fi
  if [ "$role" = none ]; then next_landable >/dev/null 2>&1 || true; [ "$NX_LEASE" = mine ] && role=INTEGRATOR; fi
  printf 'role: %s\n' "$role"
  [ -n "$id" ] && printf 'task: %s (%s, yours)\n' "$id" "${col:-unknown}"
  if [ -n "$id" ] && [ -d "$(wt_path "$id")" ]; then
    wt="$(wt_path "$id")"; n="$(git -C "$wt" status --porcelain 2>/dev/null | wc -l | tr -d ' ')"
    printf 'worktree: .polaris/wt/%s — %s uncommitted\n' "$id" "${n:-0}"
  fi
  who; now="$(date +%s)"
  while IFS= read -r line; do [ -n "$line" ] || continue
    # parameter expansion, not three `printf | sed` pairs per event: this runs on the anchor
    # hook's 10 s clock (T-178). A JSON key appears once per line — an escaped one in a note
    # reads `\"id\"` — so the first match is the key's.
    ts=""; ev=""; eid=""
    case "$line" in *'"ts":'*)  ts="${line#*\"ts\":}";   ts="${ts%%[!0-9]*}";; esac
    case "$line" in *'"ev":"'*) ev="${line#*\"ev\":\"}";  ev="${ev%%\"*}";; esac
    case "$line" in *'"id":"'*) eid="${line#*\"id\":\"}"; eid="${eid%%\"*}";; esac
    printf 'last: %s %s %sm ago\n' "$ev" "$eid" "$(( (now - ${ts:-$now}) / 60 ))"
  done <<EOF_EV
$(grep -F "\"who\":\"$WHO\"" "$EVENTS" 2>/dev/null | tail -3 | sed '1!G;h;$!d')
EOF_EV
  line1="$(NX_BRIEF=1 next_route | sed -n 1p)"   # smooth.md § 5.6: the anchor never recomputes a verdict
  printf 'next: %s\n' "$line1"
  case "${line1%% *}" in
    resume|build)      rfile=BUILDER;;
    integrate|promote) rfile=INTEGRATOR;;
    tidy)              rfile=TIDY;;
    review)            rfile=REVIEWER;;
    *)                 rfile="$role";;
  esac
  [ "$rfile" = none ] || printf 'run bash ops/polaris role %s if this context lost it\n' "$rfile"
  return 0
}

_next_decisions() { # _next_decisions — one-decision.md § 4: a `   decision open:` line per open decision, in
  # file order, after everything else. Builtins only: no folder, no forks, no lines. A file that is not
  # a well-formed decision (§ 1), unreadable, or already answered is skipped silently; never fails.
  local f did T=$'\t' line k a b kind slug sid risk q nopt keys key1 ans ok ln out=""
  for f in "$BOARD/decisions/"D-*.tsv; do [ -f "$f" ] || continue
    did="${f##*/}"; did="${did%.tsv}"
    case "$did" in D-[0-9]*-????) ;; *) continue;; esac
    k="${did#D-}"; case "${k%%-*}" in *[!0-9]*) continue;; esac
    case "${k#*-}" in *-*|*[!a-z2-7]*) continue;; esac
    nopt=0; keys=" "; key1=""; ans=0; ok=1; ln=0; kind=""; slug=""; q=""
    { while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"; ln=$((ln + 1))
        if [ "$ln" -eq 1 ]; then
          IFS="$T" read -r k a b kind slug sid risk q <<< "$line"
          [ "$k" = open ] || { ok=0; break; }
          case "$a" in ''|*[!0-9]*) ok=0; break;; esac
          case "$kind" in choice) ;; plan) { [ -n "$slug" ] && [ "$slug" != "-" ]; } || { ok=0; break; };; *) ok=0; break;; esac
          case "$risk" in yes|no) ;; *) ok=0; break;; esac
          { [ -n "$sid" ] && [ -n "$q" ]; } || { ok=0; break; }
          continue
        fi
        case "$line" in
          option"$T"*)
            IFS="$T" read -r k a b <<< "$line"
            case "$a" in ''|[!a-z0-9]*|*[!a-z0-9-]*) ok=0; break;; esac
            [ "${#a}" -le 24 ] || { ok=0; break; }
            case "$keys" in *" $a "*) ok=0; break;; esac
            { [ -n "$b" ] && [ "${#b}" -le 120 ]; } || { ok=0; break; }
            keys="$keys$a "; nopt=$((nopt + 1)); [ -n "$key1" ] || key1="$a";;
          answer|answer"$T"*) ans=1;;
        esac
      done; } < "$f" 2>/dev/null || continue
    { [ "$ok" -eq 1 ] && [ "$ans" -eq 0 ] && [ "$nopt" -ge 2 ] && [ "$nopt" -le 5 ] && [ "$ln" -ge 1 ]; } || continue
    if [ "$kind" = plan ]; then
      case "$keys" in " go hold "|" hold go ") ;; *) continue;; esac
      out="$out   decision open: $did — $q (answer by typing: POLARIS decision $did for plan $slug: go)"$'\n'
    else
      out="$out   decision open: $did — $q (answer by typing: POLARIS decision $did: $key1)"$'\n'
    fi
  done
  [ -z "$out" ] || printf '%s' "$out"
  return 0
}
cmd_next() { # next [--do|--brief] — dispatch. Bare: the route, read-only. --do: promote under the
  # board lock, then the FRESH route on line 1 (a verb under every flag, so a caller never parses),
  # the promote notes (`promoted:` · `held:` · `nothing to promote`), and `drift` as the audit any
  # board mutation earns — findings printed, rc still 0. --brief: the anchor. Bad flag = the ONLY rc 1.
  board_pull   # T-148: a route is only as fresh as the board — fetch origin's first under claim-branch (first-run.md § 5)
  local promoted held
  case "${1:-}" in
    # bare: the route, then every `held:` line the promote scan wrote — after the row's own notes,
    # so line 2 stays the row's note for the hook. Rows 0 and 1 never scan, so they print none.
    '')      NX_HELD=""; next_route; [ -n "$NX_HELD" ] && printf '%s' "$NX_HELD"; _next_decisions;;
    --brief) next_brief;;
    --do)
      next_promote --do || true
      promoted="$NX_PROMOTED"; held="$NX_HELD"
      next_route
      if [ -n "$promoted" ]; then note "promoted: $promoted"; else note "nothing to promote"; fi
      [ -n "$held" ] && printf '%s' "$held"
      _next_decisions
      [ -n "$promoted" ] && ( cmd_drift ) 2>&1 | sed 's/^/   /'
      ;;
    *) die "usage: polaris next [--do|--brief]";;
  esac
  return 0
}
