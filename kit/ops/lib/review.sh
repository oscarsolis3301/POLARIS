# POLARIS lib/review.sh — the review record of a risk: high card (ops/contracts/review-gate.md):
# the record's reader, the landing gate, `audit --review` and the low findings the close files.
# NOT in the loader list: every caller loads it on first use with the one line in contract § 0, and a
# caller that still finds _review_gate undefined fails closed for a gated card. Every function is
# `_`-prefixed (api-kit and lib-census do not move). Builtins and one awk per read; bash 3.2 and any
# POSIX awk (macOS ships both); CR line endings and a missing final newline read as LF.

_RV_TAB=$'\t'
_RV_NL=$'\n'

_review_id_ok() { # _review_id_ok <ID> — rc 0 = id_ok passes AND the id is one path segment of
  # [A-Za-z0-9._-]. git check-ref-format alone lets a `/` through, and a record path must never leave
  # ops/board/reviews/. No id_ok loaded → the same git test inline (never a pass by default).
  local id="${1:-}"
  case "$id" in ''|feat|*[!A-Za-z0-9._-]*|.*) return 1;; esac
  if declare -F id_ok >/dev/null 2>&1; then id_ok "$id" 2>/dev/null || return 1
  else git check-ref-format "refs/heads/feat/$id" >/dev/null 2>&1 || return 1; fi
  return 0
}

_review_path() { # _review_path <ID> — prints $BOARD/reviews/<ID>.tsv; rc 1 on a bad id (§ 1.1)
  _review_id_ok "${1:-}" || return 1
  printf '%s\n' "$BOARD/reviews/$1.tsv"
}

_review_rounds() { # _review_rounds — N = cfg review_rounds 3: an integer 1-9, anything else reads as 3
  local v; v="$(cfg review_rounds 3 2>/dev/null)" || v=3
  case "$v" in [1-9]) ;; *) v=3;; esac
  printf '%s\n' "$v"
}

_review_parse() { # _review_parse <file> — ONE awk pass over a record (§ 1). Prints `BAD` when any row
  # does not parse, else `OK<TAB><n><TAB><tree><TAB><from><TAB><verdict>` (`-` fields when no round)
  # and one `F<TAB><FID><TAB><round><TAB><severity><TAB><state><TAB><where><TAB><text>` per finding in
  # record order. Fail-closed rules beyond § 1's two examples, all of them shapes no writer produces:
  # a field count off, rounds out of order, a `<from>` that is not the previous round's tree, a tree
  # that is not a full hex id, a round after a set-aside, a finding outside its round or numbered out
  # of order, a duplicate FID, a mark on an unknown FID or a later round, `filed` on a blocking
  # finding, a `withdrawn` mark with no reason, a byte-order mark on line 1 (no writer emits one: it
  # is a hand edit), and a last verdict that disagrees with the findings (clean ⇔ no blocking finding
  # open). Each pattern runs on its own field only; blank, `#` and unknown-first-field rows are skipped.
  awk '
    BEGIN { FS = "\t"; nr = 0; nf = 0; bad = 0; lt = "-"; lf = "-"; lv = "-"; k = 0 }
    NR == 1 && index($0, "\357\273\277") == 1 { bad = 1; exit }
    { sub(/\r$/, "") }
    $0 == "" { next }
    substr($0, 1, 1) == "#" { next }
    $1 == "round" {
      if (NF != 8 || $2 !~ /^[0-9]+$/ || $2 + 0 != nr + 1 || $3 !~ /^[0-9]+$/ \
          || $4 !~ /^[0-9a-f]+$/ || (length($4) != 40 && length($4) != 64) || $5 != lt \
          || $6 == "" || $7 == "" || ($8 != "clean" && $8 != "open" && $8 != "set-aside") \
          || lv == "set-aside") { bad = 1; exit }
      nr++; lf = $5; lt = $4; lv = $8; k = 0; next
    }
    $1 == "finding" {
      if (NF != 6 || nr == 0 || $3 !~ /^[0-9]+$/ || $3 + 0 != nr || $2 != ("R" nr "-" (k + 1)) \
          || ($4 != "critical" && $4 != "high" && $4 != "medium" && $4 != "low") \
          || $5 == "" || index($5, "|") > 0 || $6 == "" || ($2 in sv)) { bad = 1; exit }
      k++; nf++; ord[nf] = $2; sv[$2] = $4; st[$2] = "open"; rn[$2] = nr; wh[$2] = $5; tx[$2] = $6; next
    }
    $1 == "mark" {
      if (NF != 4 || !($2 in sv) || $3 !~ /^[0-9]+$/ || $3 + 0 < 1 || $3 + 0 > nr) { bad = 1; exit }
      ok = 0
      if ($4 == "fixed" || $4 == "open") ok = 1
      else if (substr($4, 1, 6) == "filed " && substr($4, 7) ~ /^[A-Za-z0-9._-]+$/ && sv[$2] == "low") ok = 1
      else if (substr($4, 1, 10) == "withdrawn " && substr($4, 11) ~ /[^ ]/) ok = 1
      if (!ok) { bad = 1; exit }
      st[$2] = $4; next
    }
    END {
      if (bad) { print "BAD"; exit }
      nb = 0
      for (i = 1; i <= nf; i++) { f = ord[i]; if (st[f] == "open" && sv[f] != "low") nb++ }
      if (nr > 0 && ((lv == "clean") != (nb == 0))) { print "BAD"; exit }
      printf "OK\t%d\t%s\t%s\t%s\n", nr, lt, lf, lv
      for (i = 1; i <= nf; i++) {
        f = ord[i]; printf "F\t%s\t%s\t%s\t%s\t%s\t%s\n", f, rn[f], sv[f], st[f], wh[f], tx[f]
      }
    }' "$1" 2>/dev/null
}

_review_last() { # _review_last <ID> — sets _RV_N (last round, 0 if none), _RV_TREE, _RV_FROM,
  # _RV_VERDICT, _RV_OPEN (open blocking FIDs), _RV_LOW (open low FIDs), _RV_OPENS (`<FID> <severity>`
  # of each open blocking finding, `, `-joined) and _RV_FIND (one TAB line per finding: FID, round,
  # severity, state, where, text). rc 0 · rc 2 unreadable: a bad id, a record that is not a readable
  # file, or one _review_parse calls BAD. No record = readable with no rounds.
  _RV_N=0; _RV_TREE=""; _RV_FROM=""; _RV_VERDICT=""; _RV_OPEN=""; _RV_LOW=""; _RV_OPENS=""; _RV_FIND=""
  local p out tag a b c d e f
  _review_id_ok "${1:-}" || return 2
  p="$BOARD/reviews/$1.tsv"
  [ -e "$p" ] || [ -L "$p" ] || return 0
  { [ -f "$p" ] && [ -r "$p" ]; } || return 2
  out="$(_review_parse "$p")" || return 2
  case "$out" in "OK$_RV_TAB"*) ;; *) return 2;; esac
  while IFS="$_RV_TAB" read -r tag a b c d e f; do
    case "$tag" in
      OK) _RV_N="$a"; _RV_TREE="$b"; _RV_FROM="$c"; _RV_VERDICT="$d";;
      F)  _RV_FIND="$_RV_FIND$a$_RV_TAB$b$_RV_TAB$c$_RV_TAB$d$_RV_TAB$e$_RV_TAB$f$_RV_NL"
          if [ "$d" = open ]; then
            if [ "$c" = low ]; then _RV_LOW="${_RV_LOW:+$_RV_LOW }$a"
            else _RV_OPEN="${_RV_OPEN:+$_RV_OPEN }$a"; _RV_OPENS="${_RV_OPENS:+$_RV_OPENS, }$a $c"; fi
          fi;;
    esac
  done <<EOF
$out
EOF
  case "$_RV_N" in ''|*[!0-9]*) _RV_N=0; return 2;; esac
  [ "$_RV_N" != 0 ] || { _RV_TREE=""; _RV_FROM=""; _RV_VERDICT=""; }
  return 0
}

_review_count() { # _review_count <words> — how many space-separated words (FIDs carry no glob chars)
  local n=0 w
  for w in ${1:-}; do n=$((n+1)); done
  printf '%s\n' "$n"
}

_review_gate() { # _review_gate <taskfile> — THE landing predicate (§ 4). rc 0: not gated, or every
  # check holds · rc 1 + ONE reason line on stdout, the FIRST that fails, in § 4's order. It reads the
  # record and feat/<ID>, never the `review:` scalar. A task file it cannot read is unreadable: the
  # gate cannot tell it is ungated, so it fails closed.
  local tf="${1:-}" id rk ap ent now N
  if [ -z "$tf" ] || [ ! -f "$tf" ] || [ ! -r "$tf" ]; then
    printf '%s\n' "review record unreadable — fail closed"; return 1
  fi
  rk="$(fm_get risk "$tf" 2>/dev/null)" || rk=""
  [ "$rk" = high ] || return 0
  id="${tf##*/}"; id="${id%.md}"
  # 1. the owner's one-off override (§ 4.1, amend-T-443 § 2): a HAND approved: entry whose scope is
  # exactly `review` — plan field `-`, as `approve <ID> review` writes it. A plan-stamped entry (an
  # ask rule that happens to be scoped `review`) is not the owner's word on this card's review.
  if declare -F approved_entries >/dev/null 2>&1; then
    ap="$(approved_entries "$tf" 2>/dev/null)" || ap=""
    while IFS= read -r ent; do
      [ "$ent" = "review|-" ] && return 0
    done <<EOF
$ap
EOF
  fi
  N="$(_review_rounds)"
  _review_last "$id" || { printf '%s\n' "review record unreadable — fail closed"; return 1; }
  if [ "$_RV_N" = 0 ]; then printf 'no review yet (round 1 of %s)\n' "$N"; return 1; fi
  if [ "$_RV_VERDICT" = set-aside ]; then
    printf 'set aside after %s review rounds — %s finding(s) open\n' "$_RV_N" "$(_review_count "$_RV_OPEN")"; return 1
  fi
  if [ -n "$_RV_OPEN" ]; then
    printf 'review round %s: %s finding(s) open (%s)\n' "$_RV_N" "$(_review_count "$_RV_OPEN")" "$_RV_OPENS"; return 1
  fi
  now="$(git -C "$PRIMARY" rev-parse -q --verify "refs/heads/feat/$id^{tree}" 2>/dev/null)" || now=""
  if [ -z "$now" ] || [ "$now" != "$_RV_TREE" ]; then
    printf 'review is stale — feat/%s changed since round %s was read\n' "$id" "$_RV_N"; return 1
  fi
  return 0
}

_review_fid_ok() { # _review_fid_ok <FID> — rc 0 for R<round>-<k>, both parts digits, nothing else
  local r="${1:-}" a b
  case "$r" in R[1-9]*-[1-9]*) ;; *) return 1;; esac
  r="${r#R}"; a="${r%%-*}"; b="${r#*-}"
  case "$a$b" in *[!0-9]*) return 1;; esac
  return 0
}

_review_has() { # _review_has <word> <space-separated words> — exact membership, never a prefix
  case " ${2:-} " in *" $1 "*) return 0;; esac
  return 1
}

_review_nc() { # _review_nc <taskfile> <FID> — rc 0 when a Notes line holds `negative control: <FID>`
  # with no id character after it (R1-1 is not R1-10). A Notes line (amend-T-443 § 4) is a `- ` line
  # BELOW the body's LAST `## Notes` heading (no-dead-ends § 13), to the end of the file (`note`
  # appends there), and never a `- ⛔` line, whose text a review or a kickback wrote. A line under an
  # earlier `## Notes` heading is no note. No `## Notes` heading → no notes.
  awk -v key="negative control: $2" '
    fs < 2 { if ($0 ~ /^---\r?$/) fs++; next }
    { sub(/\r$/, ""); n++; L[n] = $0; if ($0 ~ /^## Notes[ \t]*$/) h = n }
    END {
      if (!h) exit 1
      for (j = h + 1; j <= n; j++) {
        t = L[j]
        if (substr(t, 1, 2) != "- " || index(t, "- ⛔") == 1) continue
        while ((i = index(t, key)) > 0) {
          c = substr(t, i + length(key), 1)
          if (c == "" || c !~ /[A-Za-z0-9_-]/) exit 0
          t = substr(t, i + length(key))
        }
      }
      exit 1 }' "$1" 2>/dev/null
}

_review_card() { # _review_card <ID> — the card's file in ANY board column (retired/ included); rc 1 none
  local f
  for f in "$BOARD"/*/"$1.md"; do [ -f "$f" ] && { printf '%s\n' "$f"; return 0; }; done
  return 1
}

_review_refuse() { # _review_refuse <msg> — a § 3.3 refusal inside the mutex: release it, one ⛔ line
  mutex_off; trap - EXIT
  printf '⛔ %s\n' "$*" >&2
}

_review_record() { # _review_record <ID> <args…> — the body of `audit <ID> --review …` (§ 3.2-3.4).
  # Checks in this order (assumed on the card, conductor-confirmed; amend-T-443 § 1): flag syntax
  # (die; a recording call without --tree is one) · refusal 1 (primary checkout) · inside the board
  # mutex: refusal 2 (column), an unreadable record (die), refusals 3-4, the --tree refusal (the branch
  # moved since the reviewer read it) · a --fixed/--open/--withdraw FID that is not an open finding
  # (die) · refusals 5-6. Every one of them writes nothing. Then ONE round appended and ONE board
  # commit. The round row's tree is the --tree the reviewer read, equal to the branch's tree now.
  local u='usage: polaris audit <ID> --review --show | --tree <tree> --clean [--fixed <FID>]… [--withdraw <FID>… -m "<why>"] [--finding "low|<where>|<text>"]… | --tree <tree> --finding "<severity>|<where>|<text>"… [--fixed <FID>]… [--open <FID>]… [--withdraw <FID>… -m "<why>"]'
  local id="${1:-}"
  case "$id" in ''|-*) die "$u";; esac
  shift
  _review_id_ok "$id" || die "invalid task ID '$id' — no review record is read or written"
  local show=0 clean=0 any=0 fixed="" opens="" wdr="" why="" wm=0 rtree="" finds="" a sev rest where text nblk=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --review) shift;;
      --show)   show=1; shift;;
      --clean)  clean=1; any=1; shift;;
      --fixed|--open)
        [ $# -ge 2 ] || die "$1 needs a finding id — $u"
        _review_fid_ok "$2" || die "'$2' is not a finding id (R<round>-<k>) — $u"
        { _review_has "$2" "$fixed" || _review_has "$2" "$opens" || _review_has "$2" "$wdr"; } && die "$2 is named twice — $u"
        if [ "$1" = --fixed ]; then fixed="${fixed:+$fixed }$2"; else opens="${opens:+$opens }$2"; any=1; fi
        shift 2;;
      --withdraw)
        [ $# -ge 2 ] || die "$1 needs a finding id — $u"
        _review_fid_ok "$2" || die "'$2' is not a finding id (R<round>-<k>) — $u"
        { _review_has "$2" "$fixed" || _review_has "$2" "$opens" || _review_has "$2" "$wdr"; } && die "$2 is named twice — $u"
        wdr="${wdr:+$wdr }$2"; any=1
        shift 2;;
      -m)
        [ $# -ge 2 ] || die "-m needs the reason a finding is withdrawn — $u"
        [ "$wm" = 0 ] || die "-m is given twice — $u"
        why="${2:0:200}"; why="${why//$_RV_TAB/ }"; why="${why//$'\r'/ }"; why="${why//$_RV_NL/ }"; wm=1
        shift 2;;
      --tree)
        [ $# -ge 2 ] || die "--tree needs the full tree id --show printed — $u"
        [ -z "$rtree" ] || die "--tree is given twice — $u"
        rtree="$2"
        case "$rtree" in *[!0-9a-f]*|'') die "--tree needs the full tree id --show printed — $u";; esac
        [ "${#rtree}" = 40 ] || [ "${#rtree}" = 64 ] || die "--tree needs the full tree id --show printed — $u"
        shift 2;;
      --finding)
        [ $# -ge 2 ] || die "--finding needs \"<severity>|<where>|<text>\" — $u"
        a="$2"; sev="${a%%|*}"; rest="${a#*|}"
        [ "$rest" != "$a" ] || die "--finding needs \"<severity>|<where>|<text>\" — $u"
        where="${rest%%|*}"; text="${rest#*|}"
        [ "$text" != "$rest" ] || die "--finding needs \"<severity>|<where>|<text>\" — $u"
        case "$sev" in critical|high|medium) nblk=$((nblk+1));; low) ;; *) die "severity '$sev' is not one of critical high medium low — $u";; esac
        case "$where" in ''|*"$_RV_TAB"*|*$'\r'*|*"$_RV_NL"*) die "--finding needs a <where> (path[:line], no TAB) — $u";; esac
        text="${text:0:200}"; text="${text//$_RV_TAB/ }"; text="${text//$'\r'/ }"; text="${text//$_RV_NL/ }"
        case "$text" in *[!\ ]*) ;; *) die "--finding needs a <text> — $u";; esac
        finds="$finds$sev$_RV_TAB$where$_RV_TAB$text$_RV_NL"; any=1
        shift 2;;
      *) die "unknown flag $1 — $u";;
    esac
  done
  if [ "$show" = 1 ]; then
    [ "$any" = 0 ] && [ -z "$fixed" ] && [ "$wm" = 0 ] && [ -z "$rtree" ] || die "--show reads only — $u"
    _review_show "$id"; return 0
  fi
  [ "$clean" = 1 ] || [ -n "$finds" ] || [ -n "$opens" ] || [ -n "$wdr" ] || die "$u"
  [ -n "$rtree" ] || die "--tree <tree> is missing: record only what you read — bash ops/polaris audit $id --review --show prints it — $u"
  if [ -n "$wdr" ]; then
    case "$why" in *[!\ ]*) ;; *) die "--withdraw needs -m \"<why>\" — $u";; esac
  else
    [ "$wm" = 0 ] || die "-m goes with --withdraw — $u"
  fi
  if [ "$clean" = 1 ] && { [ "$nblk" -gt 0 ] || [ -n "$opens" ]; }; then
    die "--clean takes no critical, high or medium --finding and no --open — $u"
  fi
  # 1. the primary checkout, never a worktree or a feat/* branch
  local top head
  top="$(git rev-parse --show-toplevel 2>/dev/null)" || top=""
  head="$(git symbolic-ref -q --short HEAD 2>/dev/null)" || head=""
  case "$head" in feat/*) top="";; esac
  if [ -z "$top" ] || [ "$top" != "$PRIMARY" ]; then
    printf '⛔ %s\n' "review refused: run it from the primary checkout — a builder's worktree or branch never records a review" >&2
    return 1
  fi
  mutex_on
  # 2. a handed-off card
  local tf col
  tf="$(_review_card "$id")" || die "no task file for $id"
  col="${tf%/*}"; col="${col##*/}"
  if [ "$col" != review ]; then _review_refuse "review refused: $id is in $col/ — a review is recorded on a handed-off card"; return 1; fi
  _review_last "$id" || die "review record unreadable — fail closed"
  # 3. not set aside already (the record or the scalar: either one refuses)
  local sc an
  sc="$(fm_get review "$tf" 2>/dev/null)" || sc=""
  an=""
  if [ "$_RV_VERDICT" = set-aside ]; then an="$_RV_N"
  else case "$sc" in set-aside|"set-aside "*) an="${sc#set-aside}"; an="${an# }"; an="${an:-$_RV_N}";; esac; fi
  if [ -n "$an" ]; then _review_refuse "review refused: $id was set aside after $an rounds — the close lists it"; return 1; fi
  # 4. something to read
  local tree
  tree="$(git -C "$PRIMARY" rev-parse -q --verify "refs/heads/feat/$id^{tree}" 2>/dev/null)" || tree=""
  if [ -z "$tree" ]; then _review_refuse "review refused: feat/$id is gone — nothing to read"; return 1; fi
  # the tree the reviewer read is the tree of the branch now — else it moved under the reviewer
  if [ "$rtree" != "$tree" ]; then
    _review_refuse "review refused: $id changed since you read it (${rtree:0:7} → ${tree:0:7}) — read it again, then record with the new tree"; return 1
  fi
  # a --fixed/--open/--withdraw FID must be an open finding of this card (usage error)
  local f
  for f in $fixed $opens $wdr; do
    _review_has "$f" "$_RV_OPEN $_RV_LOW" || die "$f is not an open finding of $id — $u"
  done
  # 5. round 2 on: every earlier blocking finding still open is named again
  local n miss=""
  n=$((_RV_N + 1))
  if [ "$n" -ge 2 ]; then
    for f in $_RV_OPEN; do
      _review_has "$f" "$fixed $opens $wdr" || miss="${miss:+$miss }$f"
    done
    if [ -n "$miss" ]; then
      _review_refuse "review round $n: earlier finding(s) not re-checked: $miss — name each with --fixed <FID> or --open <FID>"; return 1
    fi
  fi
  # 6. every fix is backed by the builder's negative-control note
  for f in $fixed; do
    if ! _review_nc "$tf" "$f"; then
      _review_refuse "$f has no negative-control note — the builder proves the fix first: bash ops/polaris note $id -m \"negative control: $f — <test> red without the fix, green with it\""; return 1
    fi
  done
  # § 3.4: the round, its findings, its marks — written to a temp file, read back, then moved in
  local N blk="" k=0 verdict from sid p tmp last rows=""
  N="$(_review_rounds)"
  for f in $_RV_OPEN; do _review_has "$f" "$fixed $wdr" || blk="${blk:+$blk }$f"; done
  while IFS="$_RV_TAB" read -r sev where text; do
    [ -n "$sev" ] || continue
    k=$((k+1))
    rows="${rows}finding$_RV_TAB""R$n-$k$_RV_TAB$n$_RV_TAB$sev$_RV_TAB$where$_RV_TAB$text$_RV_NL"
    [ "$sev" = low ] || blk="${blk:+$blk }R$n-$k"
  done <<EOT
$finds
EOT
  for f in $fixed; do rows="${rows}mark$_RV_TAB$f$_RV_TAB$n${_RV_TAB}fixed$_RV_NL"; done
  for f in $opens; do rows="${rows}mark$_RV_TAB$f$_RV_TAB$n${_RV_TAB}open$_RV_NL"; done
  for f in $wdr; do rows="${rows}mark$_RV_TAB$f$_RV_TAB$n${_RV_TAB}withdrawn $why$_RV_NL"; done
  if [ -z "$blk" ]; then verdict=clean; elif [ "$n" -lt "$N" ]; then verdict=open; else verdict=set-aside; fi
  from="-"; [ "$_RV_N" = 0 ] || from="$_RV_TREE"
  sid="${CLAUDE_CODE_SESSION_ID:-}"; case "$sid" in ''|*[!A-Za-z0-9_-]*) sid="-";; esac
  who; local w="${WHO//$_RV_TAB/ }"
  p="$BOARD/reviews/$id.tsv"; tmp="$p.tmp.$$"
  mkdir -p "$BOARD/reviews"
  : > "$tmp"
  if [ -s "$p" ]; then
    cat "$p" >> "$tmp"
    last="$(tail -c 1 "$p")"; [ -z "$last" ] || printf '\n' >> "$tmp"
  fi
  printf 'round\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n%s' "$n" "$(date +%s)" "$tree" "$from" "${w:-unknown}" "$sid" "$verdict" "$rows" >> "$tmp"
  case "$(_review_parse "$tmp")" in "OK$_RV_TAB"*) ;; *) rm -f "$tmp"; die "review record unreadable — fail closed";; esac
  mv -f "$tmp" "$p"
  _review_last "$id" || die "review record unreadable — fail closed"
  local lows; lows="$(_review_count "$_RV_LOW")"
  case "$verdict" in
    clean)
      fm_stamp review "clean $n" "$tf";;
    open)
      mv "$tf" "$BOARD/active/$id.md"; tf="$BOARD/active/$id.md"
      set_fm status active "$tf"
      fm_stamp review "open $n" "$tf"
      grep -q '^## Notes[[:space:]]*$' "$tf" 2>/dev/null || printf '## Notes\n' >> "$tf"
      while IFS="$_RV_TAB" read -r f a sev rest where text; do
        [ -n "$f" ] && _review_has "$f" "$_RV_OPEN" || continue
        printf -- '- ⛔ review round %s: %s %s %s — %s\n' "$n" "$f" "$sev" "$where" "$text" >> "$tf"
      done <<EOT
$_RV_FIND
EOT
      ;;
    set-aside)
      fm_stamp held yes "$tf"
      fm_stamp review "set-aside $n" "$tf";;
  esac
  evt review "$id" "$verdict"
  board_commit "chore(board): review $id round $n $verdict"
  sync_board
  mutex_off; trap - EXIT
  local ko; ko="$(_review_count "$_RV_OPEN")"
  case "$verdict" in
    clean) printf 'review: %s clean (round %s of %s) — %s low finding(s) for the close; it lands on the next integrate step: bash ops/polaris next\n' "$id" "$n" "$N" "$lows";;
    open) printf 'review: %s round %s of %s — %s finding(s) open (%s); back to active/ for its builder: bash ops/polaris resume %s\n' "$id" "$n" "$N" "$ko" "$_RV_OPENS" "$id";;
    set-aside) printf 'set aside: %s after %s review rounds — %s finding(s) open (%s); it waits in review/, the rest goes on, the close lists it\n' "$id" "$n" "$ko" "$_RV_OPENS";;
  esac
  return 0
}

_review_show() { # _review_show <ID> — the body of `audit <ID> --review --show` (§ 3.2). Read-only, rc 0;
  # an unreadable record dies (fail closed) rather than show a reviewer a partial history.
  local id="${1:-}" N n now t7 base tf c f rn sev st where text
  _review_last "$id" || die "review record unreadable — fail closed"
  N="$(_review_rounds)"; n=$((_RV_N + 1))
  now="$(git -C "$PRIMARY" rev-parse -q --verify "refs/heads/feat/$id^{tree}" 2>/dev/null)" || now=""
  t7="${now:0:7}"
  printf 'review: %s round %s of %s\n' "$id" "$n" "$N"
  if [ "$_RV_N" = 0 ]; then
    printf 'tree: %s (first round)\n' "${t7:--}"
    printf 'tree-id: %s\n' "${now:--}"
    base="$(git -C "$PRIMARY" merge-base "$BASE" "refs/heads/feat/$id" 2>/dev/null)" || base="$BASE"
  else
    printf 'tree: %s (from %s)\n' "${t7:--}" "${_RV_TREE:0:7}"
    printf 'tree-id: %s\n' "${now:--}"
    base="$_RV_TREE"
  fi
  printf 'read: git diff %s..feat/%s\n' "$base" "$id"
  while IFS="$_RV_TAB" read -r f rn sev st where text; do
    [ -n "$f" ] || continue
    case "$st" in
      "withdrawn "*) printf -- '- %s %s withdrawn %s — %s — withdrawn: %s\n' "$f" "$sev" "$where" "$text" "${st#withdrawn }";;
      *) printf -- '- %s %s %s %s — %s\n' "$f" "$sev" "$st" "$where" "$text";;
    esac
  done <<EOT
$_RV_FIND
EOT
  tf="$(_review_card "$id")" || tf=""
  if [ -n "$tf" ]; then
    awk '
      { sub(/\r$/, "") }
      /^## / { on = ($0 == "## Security acceptance"); if (on) print "security acceptance:"; next }
      on && $0 != "" { print }' "$tf" 2>/dev/null || true
    c="$(fm_get contract "$tf" 2>/dev/null)" || c=""
  else c=""; fi
  printf 'contract: %s\n' "${c:--}"
  _review_mark "$id" "${now:--}"
  return 0
}

_review_mark() { # _review_mark <ID> <tree> — no-dead-ends § 13: --show also writes the being-reviewed mark
  # (approve-once-amend-T-448 § 3) <primary>/.polaris/reviewing/<ID>, one line `<epoch><TAB><tree>`, the
  # tree id --show printed (`-` when feat/<ID> does not resolve, as the Stop hook writes it). Advisory:
  # it only tells `next` a reviewer is reading; no gate, round or finding reads it. Written only from
  # the primary checkout off feat/* (where a reviewer reads, refusal 1's test), so a builder showing
  # its own card from its worktree never marks it. Best effort: never prints, never fails --show.
  local top head now
  _review_id_ok "$1" || return 0
  top="$(git rev-parse --show-toplevel 2>/dev/null)" || top=""
  head="$(git symbolic-ref -q --short HEAD 2>/dev/null)" || head=""
  case "$head" in feat/*) return 0;; esac
  [ -n "$top" ] && [ -n "${PRIMARY:-}" ] && [ "$top" = "$PRIMARY" ] || return 0
  now="${EPOCHSECONDS:-$(date +%s 2>/dev/null)}"
  { mkdir -p "$PRIMARY/.polaris/reviewing" && printf '%s\t%s\n' "$now" "$2" > "$PRIMARY/.polaris/reviewing/$1"; } 2>/dev/null || :
  return 0
}

_review_lows_raw() { # _review_lows_raw [--landed] [<slug>] — `<ID> <FID> <where> <text> <round> <plan>` (TAB)
  # per open low finding of every card with a readable record (of plan <slug> when given), record-file
  # order. --landed (amend-T-453 § 10): only cards whose file is exactly $BOARD/done/<ID>.md — a card
  # still under review may fix or withdraw the finding next round. Without it: every column, as before.
  # A record that does not read is skipped: lows are display and backlog work, never a gate.
  local landed=""
  [ "${1:-}" = --landed ] && { landed=1; shift; }
  local slug="${1:-}" p id tf pl f rn sev st where text
  for p in "$BOARD"/reviews/*.tsv; do
    [ -f "$p" ] || continue
    id="${p##*/}"; id="${id%.tsv}"
    _review_id_ok "$id" || continue
    [ -z "$landed" ] || [ -f "$BOARD/done/$id.md" ] || continue
    pl=""; tf="$(_review_card "$id")" && { pl="$(fm_get plan "$tf" 2>/dev/null)" || pl=""; }
    [ -z "$slug" ] || [ "$pl" = "$slug" ] || continue
    _review_last "$id" || continue
    [ -n "$_RV_LOW" ] || continue
    while IFS="$_RV_TAB" read -r f rn sev st where text; do
      [ -n "$f" ] && [ "$sev" = low ] && [ "$st" = open ] || continue
      printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$f" "$where" "$text" "$_RV_N" "${pl:--}"
    done <<EOT
$_RV_FIND
EOT
  done
  return 0
}

_review_lows() { # _review_lows [--landed] [<slug>] — one line per open low finding (§ 1.1): <ID> <FID> <where> <text>
  local id f where text rn pl
  while IFS="$_RV_TAB" read -r id f where text rn pl; do
    [ -n "$id" ] || continue
    printf '%s\t%s\t%s\t%s\n' "$id" "$f" "$where" "$text"
  done <<EOT
$(_review_lows_raw "$@")
EOT
  return 0
}

_review_file_lows() { # _review_file_lows [--landed] [<slug>] — § 6: each open low finding becomes ONE backlog card,
  # and its record gains `mark <FID> <n> filed <T-ID>`, so a second call files nothing. The caller holds
  # the board mutex and makes the board commit. Prints one line per filed card (assumed on the card,
  # conductor-confirmed): <ID><TAB><FID><TAB><where><TAB><text><TAB><T-ID>.
  local rows id f where text rn pl top=0 v g nid path p last tt
  rows="$(_review_lows_raw "$@")"
  [ -n "$rows" ] || return 0
  for g in "$BOARD"/*/T-*.md; do
    [ -e "$g" ] || continue
    v="${g##*/T-}"; v="${v%.md}"
    case "$v" in ''|*[!0-9]*) continue;; esac
    [ $((10#$v)) -gt "$top" ] && top=$((10#$v))
  done
  mkdir -p "$BOARD/backlog"
  while IFS="$_RV_TAB" read -r id f where text rn pl; do
    [ -n "$id" ] || continue
    top=$((top+1))
    case "${#top}" in 1) nid="T-00$top";; 2) nid="T-0$top";; *) nid="T-$top";; esac
    # files_owned takes the path: any `:<line…>` suffix goes (`src/a:3`, `src/a:3-9`, `src/a:3:5`)
    path="$where"
    while :; do
      case "$path" in *:*) ;; *) break;; esac
      case "${path##*:}" in [0-9]*) path="${path%:*}";; *) break;; esac
    done
    # a `#` would read as a comment in the title (fm_get cuts at ` #`): it becomes `No.`
    tt="${text:0:80}"; tt="${tt//#/No.}"
    [ "$pl" != "-" ] && pl="$pl-followups" || pl="review-followups"
    printf -- '---\nid: %s\ntitle: review follow-up (%s %s): %s\ntype: chore\npoints: 1\nwsjf: 1\nrisk: normal\nplan: %s\nfiles_owned:\n  - %s\ncontract: ops/contracts/review-gate.md\nstatus: backlog\nverify: []\n---\n## Why\n%s %s low %s — %s\n' \
      "$nid" "$id" "$f" "$tt" "$pl" "$path" "$id" "$f" "$where" "$text" > "$BOARD/backlog/$nid.md"
    p="$BOARD/reviews/$id.tsv"
    last="$(tail -c 1 "$p" 2>/dev/null)" || last=""
    [ -z "$last" ] || printf '\n' >> "$p"
    printf 'mark\t%s\t%s\tfiled %s\n' "$f" "$rn" "$nid" >> "$p"
    printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$f" "$where" "$text" "$nid"
  done <<EOT
$rows
EOT
  return 0
}

_review_aside() { # _review_aside [<slug>] — one line per set-aside card still in review/ (§ 1.1):
  # <ID><TAB><n><TAB><FID> <severity>[, …] of its open blocking findings.
  local slug="${1:-}" p id pl
  for p in "$BOARD"/reviews/*.tsv; do
    [ -f "$p" ] || continue
    id="${p##*/}"; id="${id%.tsv}"
    _review_id_ok "$id" && [ -f "$BOARD/review/$id.md" ] || continue
    if [ -n "$slug" ]; then pl="$(fm_get plan "$BOARD/review/$id.md" 2>/dev/null)" || pl=""; [ "$pl" = "$slug" ] || continue; fi
    _review_last "$id" || continue
    [ "$_RV_VERDICT" = set-aside ] || continue
    printf '%s\t%s\t%s\n' "$id" "$_RV_N" "$_RV_OPENS"
  done
  return 0
}
