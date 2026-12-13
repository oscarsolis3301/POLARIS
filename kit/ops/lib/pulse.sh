# POLARIS lib/pulse.sh — `pulse` (walk-away § 2.2; never-stall § 7, § 12.1: reap, then ONE word on line 1;
# --brief the progress lines), `preflight <slug>` (the needs-you checks), `defer` (park a command for the
# close; with --option/--plan/--reopen/--answer a decision on the board, one-decision.md), and _run_armed.
# Writes only deferred.tsv, the armed file's line 3 (--reenter), run/stall/<ID>, ops/board/decisions/ (defer).

_run_armed() { # _run_armed — rc 0 when some <primary>/.polaris/run/*.armed has a line-1 epoch within
  # reentry_hours (default 12) of now, printing the NEWEST such file's path; rc 1 otherwise. Never
  # dies. Builtins until a file exists: the unarmed path (every command, every day) costs no fork.
  local f e newest="" ne=-1 now="" h=12
  for f in "$PRIMARY"/.polaris/run/*.armed; do
    [ -f "$f" ] || continue
    e=""; read -r e 2>/dev/null < "$f" || true; e="${e%$'\r'}"
    case "$e" in ''|*[!0-9]*) continue;; esac
    if [ -z "$now" ]; then
      now="$(date +%s 2>/dev/null)" || now=""; case "$now" in ''|*[!0-9]*) return 1;; esac
      h="$(cfg reentry_hours 12 2>/dev/null)" || h=12; case "$h" in ''|*[!0-9]*) h=12;; esac
    fi
    [ $(( now - e )) -le $(( h * 3600 )) ] || continue
    [ "$e" -ge "$ne" ] && { ne="$e"; newest="$f"; }
  done
  [ -n "$newest" ] || return 1
  printf '%s\n' "$newest"
}

cmd_pulse() { # pulse [--reenter|--brief] — reap first (only budgets kill); line 1: ok · act <…> · done · parked,
  # lines 2+ notes, rc 0 always. Armed OR a card in active/ (never-stall § 7.1): parked, done, the stall ladder,
  # act overdue|stop <step> (§ 12.1), then today's rules. --brief: line 1, then § 7.2's progress lines.
  local br=""
  case "${1:-}" in '') ;; --brief) br=1;; --reenter) _pulse_reenter; return $?;;
    *) die "usage: polaris pulse [--reenter|--brief]";; esac
  local run="$PRIMARY/.polaris/run" sid="${CLAUDE_CODE_SESSION_ID:-}" rp="" a="" out="" l1 pk="" f act="" sc="" now
  rp="$(bgwatch_reap 2>/dev/null)" || true
  if [ -n "$sid" ]; then [ -f "$run/$sid.parked" ] && pk="parked: $sid.parked"
  else for f in "$run"/*.parked; do [ -f "$f" ] && { pk="parked: ${f##*/}"; break; }; done; fi
  [ -z "$pk" ] && [ -f "$run/stalled" ] && pk="stalled: $(cut -f2- "$run/stalled" 2>/dev/null | tr -d '\r' | head -1)"
  for f in "$BOARD"/active/*.md; do [ -f "$f" ] && { act=1; break; }; done
  a="$(_run_armed)" || a=""
  now="${POLARIS_PULSE_NOW:-}"; case "$now" in ''|*[!0-9]*) now="";; esac   # the test seam: a faked clock
  [ -z "$act$a$br" ] || { [ -n "$now" ] || now="$(date +%s)"; sc="$(_pulse_scan)"; }
  if [ -n "$br" ]; then out="$(_pulse_say)"; printf '%s\n' "${out%%$'\n'*}"; _pulse_flat; _pulse_brief; return 0; fi
  _pulse_say
  [ -z "$rp" ] || printf '%s\n' "$rp" | sed 's/^/   /'
  return 0
}

_pulse_say() { # _pulse_say — cmd_pulse's verdict line and notes (its locals: pk a act sc run sid now).
  if [ -n "$pk" ]; then
    printf 'parked\n'; note "$pk"; note "what waits on you: bash ops/polaris finish"
  elif [ -n "$a" ] && _pulse_gated; then
    return 0
  elif [ -n "$a" ]; then
    out="$(cmd_next 2>/dev/null)" || true
    l1="${out%%$'\n'*}"
    [ "$l1" = finish ] && [ "$out" = "$l1" ] && { printf 'done\n'; note "the run is over — run bash ops/polaris finish, then delete the pulse"; return 0; }
    _pulse_ladder && return 0
    case "$l1" in
      ''|wait|wait\ *|stop|stop\ *) _dec_pulse && return 0; printf 'ok\n'; note "next: ${l1:-nothing}"; _pulse_quiet;;
      finish) printf 'act finish\n';;
      *) printf 'act %s\n' "$l1";;
    esac
  elif [ -n "$act" ]; then
    _pulse_ladder && return 0
    printf 'ok\n'; note "not armed — lanes are out: bash ops/polaris pulse --brief shows each one"
  elif [ -n "$sid" ] && [ -f "$PRIMARY/.polaris/handover/$sid/finished" ]; then
    printf 'done\n'; note "the run finished — delete the pulse"
  else
    printf 'ok\n'; note "not armed — the pulse only acts on an approved away run"
  fi
}

_pulse_gated() { # _pulse_gated — never-stall § 14.2 (cmd_pulse's locals: a act run): armed, nothing active,
  # ready or running, every review/ card owner-gated, and finish's gated list (_fin_gated) non-empty →
  # print `parked` + notes, fire `notify-gate parked` (told once: notify_fire remembers it), rc 0. Else rc 1,
  # silent. Builtins until the board is quiet; _fin_gated runs only then.
  local f g e="" n id
  [ -z "$act" ] || return 1
  for f in "$BOARD"/ready/*.md; do [ -f "$f" ] && return 1; done
  for f in "$PRIMARY"/.polaris/bg/*/; do
    [ -d "$f" ] || continue; case "${f%/}" in *.prev) continue;; esac
    [ -f "${f}rc" ] || return 1
  done
  declare -F _fin_gated >/dev/null 2>&1 || return 1
  read -r e 2>/dev/null < "$a" || true; e="${e%$'\r'}"; case "$e" in ''|*[!0-9]*) e=0;; esac
  g="$(_fin_gated "$a" "$e" 2>/dev/null)" || g=""
  [ -n "$g" ] || return 1
  for f in "$BOARD"/review/*.md; do
    [ -f "$f" ] || continue; id="${f##*/}"; id="${id%.md}"
    case $'\n'"$g" in *$'\n'"review:$id$POLARIS_TAB"*) ;; *) return 1;; esac
  done
  _dec_pulse && return 0   # one-decision § 4: an open decision waits on the owner's typed answer — no park, no notify
  n="$(printf '%s\n' "$g" | grep -c .)" || n=0
  printf 'parked\n'
  note "$n waiting on you — bash ops/polaris finish lists them"
  note "everything left needs the owner — told once; delete this check-in (CronDelete) and stop"
  ( cmd_notify_gate parked ) >/dev/null 2>&1 || true
  return 0
}

_pulse_scan() { # _pulse_scan — ONE stat + ONE awk (EVENTS, job dirs, active cards): \037 lines W <id> <rung> ·
  # V <verb> <note> · O <age> <what> · R <plan> <age> · B <brief line>. Stalled (§ 7.3): every sign older than
  # idle_minutes. Expected (§ 12.1): claim → done median for the points, check-times sum, else 30 min.
  local f id jobs="" ae="" slug="" im ev="$EVENTS" st=""
  local -a ps=()
  for f in "$BOARD"/active/*.md; do
    [ -f "$f" ] || continue; ps[${#ps[@]}]="$f"; id="${f##*/}"; id="${id%.md}"
    [ -f "$GCD/worktrees/$id/polaris-beat" ] && ps[${#ps[@]}]="$GCD/worktrees/$id/polaris-beat"
  done
  for f in "$PRIMARY"/.polaris/bg/*/; do f="${f%/}"; f="${f##*/}"; case "$f" in '*'|*.prev) ;; *) jobs="$jobs $f";; esac; done
  [ -n "$a" ] && { { read -r ae; IFS= read -r slug; } 2>/dev/null < "$a" || true; ae="${ae%$'\r'}"; slug="${slug%$'\r'}"; }
  im="$(cfg idle_minutes 10)"; case "$im" in ''|*[!0-9]*) im=10;; esac
  [ -f "$ev" ] || ev=/dev/null
  [ ${#ps[@]} -eq 0 ] || st="$(stat -c '%Y %n' "${ps[@]}" 2>/dev/null || stat -f '%m %N' "${ps[@]}" 2>/dev/null)" || true
  printf '%s\n' "$st" | awk -v now="$now" -v idle=$(( im * 60 )) -v jobs="$jobs" -v bg="$PRIMARY/.polaris/bg" -v ae="$ae" \
    -v rn="$PRIMARY/.polaris/run" -v ct="$PRIMARY/.polaris/check-times" -v slug="$slug" '
    function rd(f,   l, r) { r = ""; if ((getline l < f) > 0) r = l; close(f); sub(/\r$/, "", r); return r }
    function ag(s) { s = int(s); if (s < 0) s = 0; return s >= 3600 ? int(s / 3600) "h" : (s >= 60 ? int(s / 60) "m" : s "s") }
    function mx(x, y) { return (y + 0 > x + 0) ? y + 0 : x + 0 }
    function step(id, el, e, hi) { if (o ~ /^stop/) return
      if ((hi && el >= 3 * e) || (!hi && el >= 3600)) { o = "stop " id; on = id " at " ag(el) " — past 3x its expected " ag(e) " (60m with no history): stop it, fix the cause" }
      else if (o == "" && el >= 2 * e) { o = "overdue " id; on = id " at " ag(el) " of ~" ag(e) " expected — find the cause, then restart or park it" } }
    FILENAME != "-" { ts = ""; ev = ""; id = ""; pt = ""
      if (match($0, /"ts":[0-9]+/)) ts = substr($0, RSTART + 5, RLENGTH - 5) + 0; if (match($0, /"ev":"[^"]*"/)) ev = substr($0, RSTART + 6, RLENGTH - 7)
      if (match($0, /"id":"[^"]*"/)) id = substr($0, RSTART + 6, RLENGTH - 7); if (match($0, /"pts":[0-9]+/)) pt = substr($0, RSTART + 6, RLENGTH - 6)
      if (ts == "" || id == "") next
      if (ev == "claim") { cl[id] = cl[id] " " ts; if (ts > lc[id]) lc[id] = ts }
      else if (ev == "done" && ts >= dn[id]) { dn[id] = ts; dp[id] = pt; if (ts >= od) { od = ts; ow = id " done" } }
      next }
    $0 != "" { p = substr($0, index($0, " ") + 1); q = p
      if (p ~ /\/polaris-beat$/) { sub(/\/polaris-beat$/, "", q); sub(/.*\//, "", q); wb[q] = $1 + 0 }
      else { sub(/.*\//, "", q); sub(/\.md$/, "", q); n++; ids[n] = q; cf[q] = p; cm[q] = $1 + 0 } }
    END {
      for (id in dn) { c = -1; k = split(cl[id], a, " "); for (i = 1; i <= k; i++) if (a[i] + 0 <= dn[id] && a[i] + 0 > c) c = a[i] + 0
        if (c >= 0 && dp[id] != "") { h = dp[id]; nh[h]++; hv[h, nh[h]] = dn[id] - c } }
      cs = 0; while ((getline l < ct) > 0) { split(l, a, " "); cs += a[2] + 0 } close(ct)
      k = split(jobs, jl, " "); nj = 0
      for (i = 1; i <= k; i++) { j = jl[i]; d = bg "/" j; rc = rd(d "/rc"); en = rd(d "/end") + 0
        if (rc != "") { if (rc == "0" && j ~ /^(seal|finish|release)/ && en >= od) { od = en; ow = (j ~ /^seal/ ? "wave sealed" : j " finished") } continue }
        cw = rd(d "/cwd"); js = rd(d "/start") + 0; split(rd(d "/prog"), x, "\t"); pe = x[1] + 0; si = rd(d "/silent") + 0; wa = rd(d "/warn")
        ln = ""; if (match(cw, /\/\.polaris\/wt\/[^\/]+/)) ln = substr(cw, RSTART + 13, RLENGTH - 13)
        if (ln != "") { sg[ln] = mx(mx(mx(sg[ln], js), pe), si)
          if (js >= jt[ln]) { jt[ln] = js; lt = (pe > 0 ? pe : js)
            jd[ln] = "job " j " " ag(now - js) " " (si > 0 ? "silent (cpu)" : (wa != "" ? "⚠ quiet " ag(now - lt) : "moved " ag(now - lt) " ago")) } }
        if (j ~ /^(ship|seal|qa|finish|check)/) { e = (j ~ /^(seal|qa|check)/ && cs > 0) ? cs : 0
          sj[++nj] = j; se[nj] = now - js; sx[nj] = (e > 0 ? e : 1800); sh[nj] = (e > 0); sl[nj] = ln } }
      ra = ae + 0; w = ""
      for (i = 1; i <= n; i++) { id = ids[i]; pt = ""; pl = ""
        while ((getline l < cf[id]) > 0) { if (l ~ /^points:/) { pt = l; sub(/^points:[ \t]*/, "", pt); sub(/[ \t\r].*$/, "", pt) }
          if (l ~ /^plan:/ && pl == "") { pl = l; sub(/^plan:[ \t]*/, "", pl); sub(/[ \t\r#].*$/, "", pl) } } close(cf[id])
        if (slug == "" && pl != "") slug = pl
        en = (lc[id] > 0 ? lc[id] : cm[id]); if (ae == "" && (ra == 0 || en < ra)) ra = en
        split(rd(rn "/beat/" id), b, "\t"); be = b[1] + 0; s = mx(mx(mx(en, wb[id]), be), sg[id])
        e = 1800; hi = 0; if (pt != "" && nh[pt] > 0) { m = nh[pt]; for (u = 1; u <= m; u++) t[u] = hv[pt, u]
          for (u = 2; u <= m; u++) { y = t[u]; v = u - 1; while (v > 0 && t[v] > y) { t[v + 1] = t[v]; v-- } t[v + 1] = y }
          e = t[int((m - 1) / 2) + 1]; hi = 1; if (e < 60) e = 60 }
        split(rd(rn "/stall/" id), x, "\t"); r = x[1] + 0
        if (now - s >= idle && w == "") { if (r < 3) r++; printf "W\037%s\037%d\n", id, r
          w = (r == 1 ? "nudge " id : (r == 2 ? "release " id : "release " id " --to blocked"))
          wn = "stalled " ag(now - s) " — no beat, no job progress past idle_minutes (rung " r " of 3)" }
        else if (now - s < idle && r == 1) printf "W\037%s\0370\n", id
        step(id, now - en, e, hi)
        printf "B\037%s · %s of ~%s · %s · %s\n", id, ag(now - en), ag(e), (be > 0 ? "beat \"" substr(b[2], 1, 60) "\" " ag(now - be) " ago" : "beat none"), (jd[id] != "" ? jd[id] : "no job") }
      for (i = 1; i <= nj; i++) { step(sj[i], se[i], sx[i], sh[i]); if (!(sl[i] in cf)) printf "B\037%s · %s of ~%s\n", sj[i], ag(se[i]), ag(sx[i]) }
      if (w != "") printf "V\037%s\037%s\n", w, wn; else if (o != "") printf "V\037%s\037%s\n", o, on
      printf "O\037%s\037%s\n", (od > 0 ? ag(now - od) : ""), ow
      printf "R\037%s\037%s\n", slug, (ra > 0 ? ag(now - ra) : "-")
    }' "$ev" - 2>/dev/null || true
}

_pulse_ladder() { # _pulse_ladder — § 7.3, § 12.1: apply the scan's run/stall writes (rung 1 → 0 on a move, rung 2
  # kept), drop a done/ card's stall file, print `act <verb>` + note (rc 0); rc 1 when nothing stalled or overdue.
  local k x y v="" vn="" sd="$run/stall" f
  for f in "$sd"/*; do [ -f "$f" ] && [ -f "$BOARD/done/${f##*/}.md" ] && rm -f "$f"; done
  while IFS=$'\037' read -r k x y; do
    case "$k" in W) mkdir -p "$sd" && printf '%s\t%s\n' "$y" "$now" > "$sd/$x";; V) v="$x"; vn="$y";; esac
  done <<EOF
$sc
EOF
  [ -n "$v" ] || return 1
  printf 'act %s\n' "$v"; note "$vn"
}

_pulse_brief() { # _pulse_brief — never-stall § 7.2 + § 12.1 lines 2+: the last outcome, landed n of m (ONE grep
  # over the board, retired/ not counted), plan, run age; then the B lines — past 10, nine and `+<k> more`.
  local k x y o="last outcome none" pl="-" ra="-" n=0 m=0 i=0 f b=""
  while IFS=$'\037' read -r k x y; do
    case "$k" in O) [ -n "$x" ] && o="last outcome $x ago ($y)";; B) i=$(( i + 1 )); b="$b$x"$'\n';;
      R) [ -n "$x" ] && pl="$x"; ra="${y:--}";; esac
  done <<EOF
$sc
EOF
  [ "$pl" = - ] || while IFS= read -r f; do
    case "$f" in */retired/*|'') ;; */done/*) n=$(( n + 1 )); m=$(( m + 1 ));; *) m=$(( m + 1 ));; esac
  done <<EOF
$(grep -lE "^plan:[[:space:]]*$pl[[:space:]]*(#.*)?$" "$BOARD"/*/*.md 2>/dev/null)
EOF
  printf '%s · landed %s of %s · %s · %s\n' "$o" "$n" "$m" "$pl" "$ra"
  if [ "$i" -le 10 ]; then printf '%s' "$b"
  else printf '%s' "$b" | head -n 9; printf '+%s more\n' "$(( i - 9 ))"; fi
}

_pulse_flat() { # _pulse_flat — arc-speed § 7: keep-awake's .polaris/run/flatline, while it stands — its beat
  # (field 2) still equals the repo's newest session beat in the keep-awake registry — prints one line.
  local f="$PRIMARY/.polaris/run/flatline" fb="" x k=0 sf l1 tp pid rp b m j beat=0 aw
  [ -f "$f" ] || return 0
  IFS=$'\t' read -r x fb x < "$f" 2>/dev/null || true
  fb="${fb%$'\r'}"; case "$fb" in ''|*[!0-9]*) return 0;; esac
  aw="${POLARIS_AWAKE_HOME:-$POLARIS_HOME/awake}"
  for sf in "$aw"/sessions/*; do
    [ -f "$sf" ] || continue
    l1=""; tp=""; pid=""; rp=""; { read -r l1; read -r tp; read -r pid; read -r rp; } < "$sf" 2>/dev/null || true
    rp="${rp%$'\r'}"; tp="${tp%$'\r'}"; [ "$rp" = "$PRIMARY" ] || continue
    for j in "$tp" "${tp%/*}/${sf##*/}/subagents"/*.jsonl; do
      [ -f "$j" ] || continue
      m="$(stat -c %Y "$j" 2>/dev/null || stat -f %m "$j" 2>/dev/null)" || m=0
      case "$m" in ''|*[!0-9]*) m=0;; esac; [ "$m" -gt "$beat" ] && beat="$m"
    done
  done
  [ "$beat" = "$fb" ] || return 0
  for b in "$BOARD"/active/*.md; do [ -f "$b" ] && k=$(( k + 1 )); done
  printf 'flatline: no output for %s with %s card(s) active — the owner was told\n' "$(bg_age $(( ${now:-$(date +%s)} - fb )))" "$k"
}

_pulse_quiet() { # _pulse_quiet — armed and nothing to do: one note when the board has been quiet past
  # stall_minutes (default 20) — the newest of EVENTS.ndjson and the armed epoch. A report, never a kill.
  local m t now
  m="$(cfg stall_minutes 20)"; case "$m" in ''|*[!0-9]*) m=20;; esac
  t="$(stat -c %Y "$EVENTS" 2>/dev/null || stat -f %m "$EVENTS" 2>/dev/null || true)"
  case "$t" in ''|*[!0-9]*) t=0;; esac
  [ -n "${a:-}" ] && { read -r now 2>/dev/null < "$a" || true; now="${now%$'\r'}"; case "$now" in ''|*[!0-9]*) ;; *) [ "$now" -gt "$t" ] && t="$now";; esac; }
  now="$(date +%s)"
  [ "$t" -gt 0 ] && [ $(( now - t )) -ge $(( m * 60 )) ] || return 0
  note "quiet $(bg_age $(( now - t ))) — past stall_minutes ($m): the Stop gate and keep-awake mark a stall"
}

_pulse_reenter() { # pulse --reenter — armed within reentry_hours and reentries < reentry_max (3) → line 3
  # becomes `reentries <n+1>` and ONE reenter line; else `refused: <why>` rc 1, nothing written.
  local a="" e="" s="" r="" n mx
  if ! a="$(_run_armed)"; then
    printf 'refused: not armed — no approved away run within reentry_hours\n'; return 1
  fi
  { read -r e; IFS= read -r s; IFS= read -r r; } 2>/dev/null < "$a" || true
  e="${e%$'\r'}"; s="${s%$'\r'}"; r="${r%$'\r'}"
  n="${r#reentries }"; case "$n" in ''|*[!0-9]*) n=0;; esac
  mx="$(cfg reentry_max 3)"; case "$mx" in ''|*[!0-9]*) mx=3;; esac
  if [ "$n" -ge "$mx" ]; then
    printf 'refused: re-entered %s times — reentry_max is %s\n' "$n" "$mx"; return 1
  fi
  printf '%s\n%s\nreentries %s\n' "$e" "$s" "$(( n + 1 ))" > "$a.tmp.$$" && mv -f "$a.tmp.$$" "$a" \
    || { rm -f "$a.tmp.$$" 2>/dev/null; printf 'refused: could not write %s\n' "${a##*/}"; return 1; }
  printf 'reenter %s — run: bash ops/polaris next and follow line 1\n' "${s:--}"
  return 0
}

_pf_timed() { # _pf_timed <seconds> <cmd…> — a hard budget (no macOS `timeout`): its rc, or 124 after a kill
  local s="$1" p i=0 r=0; shift
  ( "$@" ) </dev/null >/dev/null 2>&1 &
  p=$!
  while kill -0 "$p" 2>/dev/null; do
    if [ "$i" -ge $(( s * 5 )) ]; then _bgwatch_kill "$p"; wait "$p" 2>/dev/null || true; return 124; fi
    sleep 0.2; i=$(( i + 1 ))
  done
  wait "$p" || r=$?
  return "$r"
}

_pf_in_record() { # _pf_in_record <slug> <ID> — rc 0 iff ops/board/approvals/<slug>.tsv is a valid plan
  # record (approve-once § 1: line 1 a well-formed `approved` row — source plan|auto|hand, or typed as plan
  # (one-decision § 3) — else NO record) with a `card` row
  # for <ID>. Its own awk, no presence.sh helper; no file → no fork.
  local r="$BOARD/approvals/$1.tsv"
  case "$1" in ''|*[!A-Za-z0-9._-]*) return 1;; esac
  [ -f "$r" ] || return 1
  awk -F'\t' -v id="$2" '{ sub(/\r$/, "") }
    NR == 1 { if ($1 == "approved" && NF == 7 && $2 ~ /^[0-9]+$/ && ($3 == "plan" || $3 == "auto" || $3 == "hand" || $3 == "typed") \
                  && $4 ~ /^[A-Za-z0-9_-]+$/ && $6 ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) ok = 1
              else exit 1
              next }
    $1 == "card" && $2 == id { hit = 1 }
    END { exit !(ok && hit) }' "$r" 2>/dev/null
}

_covers_list() { # _covers_list <slug> [<draft.md>…] — approve-once § 5: what the owner's yes covers.
  # `## What your yes covers`, then `- ` lines grouped in the contract's order: high risk · schema
  # change · new dependency · deletion · protected path (an ask scope a card's files_owned meet) · step
  # outside the repo (each release step of <slug>) · accounts and systems (`affects:`); nothing → the
  # one `- nothing beyond ordinary code changes` line. Cards: the board's cards of <slug> in every
  # column (done/ too — the close lists what the yes covered), by ID, then each draft named, whatever
  # its plan, labelled by its file name. Read-only, rc 0; a missing draft adds nothing.
  local slug="${1:-}" f id t v rs kind pat rmsg hi="" sc="" dp="" dl="" pp="" st="" af="" files nl='
'
  printf '## What your yes covers\n'
  case "$slug" in ''|*[!A-Za-z0-9._-]*) printf -- '- nothing beyond ordinary code changes\n'; return 0;; esac
  shift
  files="$(grep -lE "^plan:[[:space:]]*$slug[[:space:]]*(#.*)?$" "$BOARD"/backlog/*.md "$BOARD"/ready/*.md "$BOARD"/active/*.md \
           "$BOARD"/review/*.md "$BOARD"/blocked/*.md "$BOARD"/done/*.md 2>/dev/null \
           | awk '{ n = $0; sub(/^.*\//, "", n); print n "\t" $0 }' | LC_ALL=C sort | cut -f2-)" || true
  for f in "$@"; do [ -f "$f" ] && files="$files${files:+$nl}$f"; done
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    id="${f##*/}"
    case "$f" in "$BOARD"/*) id="${id%.md}";; esac
    t="$(fm_get title "$f" 2>/dev/null || true)"
    [ "$(fm_get risk "$f" 2>/dev/null || true)" = high ] && hi="$hi- high risk: $id — $t$nl"
    while IFS= read -r v; do
      case "$v" in
        schema) sc="$sc- schema change: $id — $t$nl";;
        dependency) dp="$dp- new dependency: $id — $t$nl";;
        delete) dl="$dl- deletion: $id — $t$nl";;
      esac
    done <<EOF
$(fm_list needs "$f" 2>/dev/null || true)
EOF
    while IFS="$POLARIS_TAB" read -r rs kind pat rmsg; do
      [ "$kind" = ask ] || continue
      while IFS= read -r pat; do
        [ -n "$pat" ] || continue
        if owned_match "$pat" "$rs"; then pp="$pp- protected path: $rs — $id$nl"; break; fi
      done <<EOF
$(fm_list files_owned "$f" 2>/dev/null || true)
EOF
    done <<EOF
$(rules_lines)
EOF
    v="$(fm_list affects "$f" 2>/dev/null | awk 'NF { printf "%s%s", (n++ ? ", " : ""), $0 }')" || v=""
    [ -n "$v" ] && af="$af- accounts and systems: $id — $v$nl"
  done <<EOF
$files
EOF
  [ -f "$BOARD/steps/$slug.tsv" ] && st="$(awk -F'\t' '{ sub(/\r$/, "") } $1 ~ /^[0-9]+$/ && NF >= 3 { printf "- step outside the repo: %s — %s\n", $2, $3 }' \
    "$BOARD/steps/$slug.tsv" 2>/dev/null)"
  [ -n "$st" ] && st="$st$nl"
  v="$hi$sc$dp$dl$pp$st$af"
  if [ -n "$v" ]; then printf '%s' "$v"; else printf -- '- nothing beyond ordinary code changes\n'; fi
  return 0
}

_covers_settings() { # _covers_settings — faster-lanes § 8: the two settings a run cannot change, after the
  # last `- ` line of `preflight --covers` (only there: the close's _fin_covered stays as it is).
  # Effective autonomy (cfg autonomy trusted) and lane_cap (observe.sh, the number fleet --cap prints).
  printf -- '- autonomy: %s — fixed for this run; autonomy: standard in ops/CONVENTIONS.md brings the stops back\n' "$(cfg autonomy trusted)"
  printf -- '- lane cap: %s lanes at once — fixed for this run (autolaunch_max: in ops/CONVENTIONS.md)\n' "$(lane_cap)"
  return 0
}

cmd_preflight() { # preflight <slug> [--covers [<draft.md>…]] — read-only: one line per mechanical check, `✅ <what>` or
  # `⛔ needs you: <what> — <the command or click>`; last line `preflight: clear` (rc 0) or
  # `preflight: <n> need you` (rc 1). Checks: origin answers (20 s) · gh signed in (only under
  # publish: pr or when the plan names gh) · every risk: high card and ask scope of the plan with no
  # yes from approve --plan (a card its plan's record lists counts as covered, approve-once § 3) · the
  # measured suite time. `--covers` prints _covers_list instead (approve-once § 5), rc 0.
  local slug="${1:-}" need=0 r=0 pf="" files f id rk v sc want have miss n=0 pat rs kind rmsg nl='
'
  case "$slug" in ''|*[!A-Za-z0-9._-]*) die "usage: polaris preflight <slug> — the plan's slug, as its cards' plan: names it";; esac
  [ "${2:-}" = --covers ] && { shift 2; _covers_list "$slug" "$@"; _covers_settings; return 0; }
  if git -C "$PRIMARY" remote get-url origin >/dev/null 2>&1; then
    GIT_TERMINAL_PROMPT=0 _pf_timed 20 git -C "$PRIMARY" ls-remote --heads origin || r=$?
    if [ "$r" -eq 0 ]; then printf '✅ origin answers\n'
    elif [ "$r" -eq 124 ]; then printf '⛔ needs you: origin did not answer within 20s — git ls-remote --heads origin (sign in, or check the network)\n'; need=$(( need + 1 ))
    else printf '⛔ needs you: origin refused — git ls-remote --heads origin (sign in, or fix the remote)\n'; need=$(( need + 1 )); fi
  else
    printf '✅ no origin remote — nothing to reach\n'
  fi
  pf="$PRIMARY/plans/$slug.md"   # never-stall § 14.1: else the approved plan in $HOME/.claude/plans naming the slug
  if [ ! -f "$pf" ]; then
    for f in "$HOME"/.claude/plans/*.md; do
      [ -f "$f" ] && grep -qF -- "$slug" "$f" 2>/dev/null && { pf="$f"; break; }
    done
  fi
  if [ "$(cfg publish direct)" = pr ] || { [ -f "$pf" ] && grep -qE '(^|[^A-Za-z0-9_./-])gh([^A-Za-z0-9_-]|$)' "$pf" 2>/dev/null; }; then
    if ! command -v gh >/dev/null 2>&1; then printf '⛔ needs you: gh is not installed — install the GitHub CLI, then gh auth login\n'; need=$(( need + 1 ))
    elif _pf_timed 20 gh auth status; then printf '✅ gh is signed in\n'
    else printf '⛔ needs you: gh is not signed in — gh auth login\n'; need=$(( need + 1 )); fi
  fi
  # the plan's cards: ONE grep finds them; the per-card reads below run only for those few files
  files="$(grep -lE "^plan:[[:space:]]*$slug[[:space:]]*(#.*)?$" "$BOARD"/backlog/*.md "$BOARD"/ready/*.md "$BOARD"/active/*.md \
           "$BOARD"/review/*.md "$BOARD"/blocked/*.md 2>/dev/null)" || true
  for f in $files; do
    n=$(( n + 1 )); id="${f##*/}"; id="${id%.md}"; want=""
    rk="$(fm_get risk "$f" 2>/dev/null || true)"
    [ "$rk" = high ] && want="merge"
    while IFS= read -r v; do
      [ -n "$v" ] || continue
      case "$v" in
        schema|dependency|delete) want="$want${nl}need:$v";;
        *) printf '⛔ needs you: %s needs: %s — approve --plan cannot record it; edit the card\n' "$id" "$v"; need=$(( need + 1 ));;
      esac
    done <<EOF
$(fm_list needs "$f" 2>/dev/null || true)
EOF
    while IFS="$POLARIS_TAB" read -r rs kind pat rmsg; do
      [ "$kind" = ask ] || continue
      while IFS= read -r pat; do
        [ -n "$pat" ] || continue
        if owned_match "$pat" "$rs"; then want="$want$nl$rs"; break; fi
      done <<EOF
$(fm_list files_owned "$f" 2>/dev/null || true)
EOF
    done <<EOF
$(rules_lines)
EOF
    _pf_in_record "$slug" "$id" && continue
    have="$nl$(approved_entries "$f")$nl"; miss=""
    while IFS= read -r sc; do
      [ -n "$sc" ] || continue
      case "$have" in *"$nl$sc|$slug$nl"*) ;; *) miss="${miss:+$miss, }$sc";; esac
    done <<EOF
$(printf '%s\n' "$want" | awk 'NF && !seen[$0]++')
EOF
    [ -z "$miss" ] && continue
    printf '⛔ needs you: %s has no yes for %s — bash ops/polaris approve --plan %s -m "why"\n' "$id" "$miss" "$slug"
    need=$(( need + 1 ))
  done
  # never-stall § 14.1: a release step recorded after (or without) approve --plan waits on a yes
  if [ -f "$BOARD/steps/$slug.tsv" ]; then
    v="$(awk -F'\t' '{ sub(/\r$/, "") } $1 ~ /^[0-9]+$/ && $5 ~ /^[ \t]*recorded/ { k++ } END { print k + 0 }' "$BOARD/steps/$slug.tsv" 2>/dev/null)" || v=0
    case "$v" in ''|*[!0-9]*|0) ;; *) printf '⛔ needs you: %s release step(s) not approved\n' "$v"; need=$(( need + 1 ));; esac
  fi
  [ "$need" -eq 0 ] && printf '✅ plan %s: %s card(s) — nothing in it waits on a yes\n' "$slug" "$n"
  # never-stall § 14.2: an away run with no notify: hook tells nobody when it parks
  if [ -z "$(cfg notify "")" ] && { _run_armed >/dev/null 2>&1 || { declare -F _presence_away >/dev/null 2>&1 && _presence_away; }; }; then
    printf '⚠ no notify: set — the owner hears about a parked run only when they look\n'
  fi
  v=""; read -r v rk 2>/dev/null < "$PRIMARY/.polaris/last-suite-seconds" || true; v="${v%$'\r'}"
  case "$v" in ''|*[!0-9]*) printf '✅ suite time: unknown — the first wave gate will measure it\n';;
    *) printf '✅ suite time: %s (the last full run)\n' "$(bg_age "$v")";; esac
  if [ "$need" -eq 0 ]; then printf 'preflight: clear\n'; return 0; fi
  printf 'preflight: %s need you\n' "$need"
  return 1
}

cmd_defer() { # defer -m "<why>" -- <cmd…> | defer --ask -m "<question>" — park a command (or, with
  # --ask, a waiting question: command `-`, never-stall § 14.2) for the close: ONE line
  # `<epoch><TAB><why><TAB><cmd>` in .polaris/run/deferred.tsv (TABs and newlines folded to spaces),
  # then `deferred: <cmd> — finish lists it` (`asked: <question> — finish lists it`). No -m, no
  # command without --ask, or a command with --ask → usage, rc 1, nothing written.
  local why="" cmd ask="" run="$PRIMARY/.polaris/run" u='usage: polaris defer -m "why" -- <cmd…>' a sk=""
  # one-decision § 1.1 / § 2: --option, --plan, --reopen and --answer are the decision forms; every other
  # call takes the unchanged path below (-m's value is skipped, so a question naming a flag stays plain)
  for a in "$@"; do
    [ -n "$sk" ] && { sk=""; continue; }
    case "$a" in -m) sk=1;; --) break;; --answer) _dec_answer "$@"; return $?;;
      --option|--plan|--reopen) _dec_open "$@"; return $?;; esac
  done
  while [ $# -gt 0 ]; do
    case "$1" in
      -m) why="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
      --ask) ask=1; u='usage: polaris defer --ask -m "the question" (no command)'; shift;;
      --) shift; break;;
      *)  die "$u";;
    esac
  done
  if [ -n "$ask" ]; then [ -n "$why" ] && [ $# -eq 0 ] || die "$u"; cmd="-"
  else [ -n "$why" ] && [ $# -gt 0 ] || die "$u"; cmd="$*"; fi
  cmd="${cmd//$POLARIS_TAB/ }"; cmd="${cmd//$'\n'/ }"; why="${why//$POLARIS_TAB/ }"; why="${why//$'\n'/ }"
  mkdir -p "$run" || die "defer: could not make $run"
  printf '%s\t%s\t%s\n' "$(date +%s)" "$why" "$cmd" >> "$run/deferred.tsv" || die "defer: could not write $run/deferred.tsv"
  if [ -n "$ask" ]; then printf 'asked: %s — finish lists it\n' "$why"; else printf 'deferred: %s — finish lists it\n' "$cmd"; fi
}

# ---- decisions on the board (ops/contracts/one-decision.md): ops/board/decisions/<DID>.tsv, TAB-separated,
# append-only — `open` (line 1), 2-5 `option` rows, `covers` rows (plan), then `relay` rows and at most one
# `answer` row. Written only by `defer` (--ask … --option/--plan, --reopen, --answer), inside the board mutex.
# § 5 as amended by one-decision-amend-T-486.md § 1 (the final pattern, given by the conductor): a decision is
# a risk question when its question OR any option's text matches, case-insensitive
_DEC_RISK='(^|[^a-z])(merge|approv|schema|migrat|delet|drop|wipe|truncat|purg|erase|overwrit|rm -rf|database|not null|dependenc|secret|password|token|credential|\.env|api.?key|ssh|private key|production|prod([^a-z]|$)|deploy|publish|release|go live|ship([^a-z]|$)|land([^a-z]|$)|push|force.push|payment|billing|money|refund|charg|invoice|subscri|permission|account|sign.?in|login|auth([^a-z]|$)|authent|authoriz|oauth|sso([^a-z]|$)|2fa|mfa([^a-z]|$))'
_DEC_U='usage: polaris defer --ask -m "the question" [--option <key>=<text> (2 to 5)] [--plan <slug> [<draft.md>…]]'

_dec_scan() { # _dec_scan [<file>…] — § 1: ONE awk over the decision files (default every
  # $BOARD/decisions/D-*.tsv) prints, per WELL-FORMED decision, one TAB line:
  # <DID> open|closed <epoch> <iso> <kind> <slug|-> <sid> <risk> <question> <key1,key2,…>
  # A malformed file (bad name or line 1, option count or keys, unknown row, two answers) prints
  # nothing: it is no decision (fail closed). Read-only; no file → no fork.
  local f
  local -a fs=()
  [ $# -gt 0 ] || set -- "$BOARD"/decisions/D-*.tsv
  for f in "$@"; do [ -f "$f" ] && [ -r "$f" ] && fs[${#fs[@]}]="$f"; done
  [ ${#fs[@]} -gt 0 ] || return 0
  LC_ALL=C awk -F'\t' -v OFS='\t' '
    BEGIN { CB = "[" sprintf("%c", 128) "-" sprintf("%c", 191) "]"
            ISO = "^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$" }
    function ulen(s,   t) { t = s; return length(s) - gsub(CB, "", t) }
    function fin() {
      if (fn != "" && ok && no >= 2 && no <= 5 && na <= 1 && (kd != "plan" || ks == ",go,hold,"))
        print id, (na ? "closed" : "open"), ep, iso, kd, sl, sd, rk, q, keys
      fn = "" }
    FNR == 1 { fin(); fn = FILENAME; id = fn; sub(/^.*\//, "", id)
      ok = (id ~ /^D-[1-9][0-9]*-[a-z2-7][a-z2-7][a-z2-7][a-z2-7]\.tsv$/); sub(/\.tsv$/, "", id)
      no = 0; na = 0; keys = ""; ks = "," }
    { sub(/\r$/, "") }
    FNR == 1 { if ($1 != "open" || NF != 8 || $2 !~ /^[0-9]+$/ || $3 !~ ISO || ($4 != "choice" && $4 != "plan") \
                   || $6 !~ /^[A-Za-z0-9_-]+$/ || ($7 != "yes" && $7 != "no") || $8 == "") ok = 0
      if ($4 == "plan" && $5 !~ /^[A-Za-z0-9._-]+$/) ok = 0
      if ($4 == "choice" && $5 != "-" && $5 !~ /^[A-Za-z0-9._-]+$/) ok = 0
      ep = $2; iso = $3; kd = $4; sl = $5; sd = $6; rk = $7; q = $8; next }
    $1 == "option" { if (NF != 3 || $2 !~ /^[a-z0-9][a-z0-9-]*$/ || length($2) > 24 || index(ks, "," $2 ",") \
                         || ulen($3) < 1 || ulen($3) > 120) ok = 0
      else { no++; ks = ks $2 ","; keys = keys (keys == "" ? "" : ",") $2 }
      next }
    $1 == "covers" { if (kd != "plan" || NF != 2 || $2 == "") ok = 0; next }
    $1 == "relay" { if (NF != 7 || $2 !~ /^[0-9]+$/) ok = 0; next }
    $1 == "answer" { if (NF != 7 || $2 !~ /^[0-9]+$/) ok = 0; else na++; next }
    { ok = 0 }
    END { fin() }' "${fs[@]}" 2>/dev/null || true
}

_dec_get() { # _dec_get <DID> — sets DEC_ID DEC_STATE DEC_EPOCH DEC_ISO DEC_KIND DEC_SLUG DEC_SID DEC_RISK DEC_Q
  # DEC_KEYS (comma list) and DEC_F from _dec_scan; rc 1 (DEC_STATE empty) when <DID> names no
  # well-formed decision. An id outside D-<n>-<r> never reaches a path.
  local l x
  DEC_ID=""; DEC_STATE=""; DEC_EPOCH=""; DEC_ISO=""; DEC_KIND=""; DEC_SLUG=""; DEC_SID=""; DEC_RISK=""; DEC_Q=""; DEC_KEYS=""; DEC_F=""
  case "${1:-}" in D-[1-9]*-????) ;; *) return 1;; esac
  case "$1" in *[!A-Za-z0-9-]*) return 1;; esac
  DEC_F="$BOARD/decisions/$1.tsv"
  l="$(_dec_scan "$DEC_F")"
  [ -n "$l" ] || return 1
  IFS="$POLARIS_TAB" read -r DEC_ID DEC_STATE DEC_EPOCH DEC_ISO DEC_KIND DEC_SLUG DEC_SID DEC_RISK DEC_Q DEC_KEYS x <<EOF
$l
EOF
  [ "$DEC_ID" = "$1" ] || { DEC_STATE=""; return 1; }
}

_dec_line() { # _dec_line <DID> <kind> <slug> <key> — the § 2 line the owner types
  if [ "$2" = plan ]; then printf 'POLARIS decision %s for plan %s: %s' "$1" "$3" "$4"
  else printf 'POLARIS decision %s: %s' "$1" "$4"; fi
}

_dec_rand() { # _dec_rand — § 1: 4 characters of [a-z2-7] from /dev/urandom, else $RANDOM. Not a secret.
  local r="" a=abcdefghijklmnopqrstuvwxyz234567 i
  r="$(head -c 256 /dev/urandom 2>/dev/null | LC_ALL=C tr -dc 'abcdefghijklmnopqrstuvwxyz234567' 2>/dev/null)" || r=""
  r="${r:0:4}"
  if [ "${#r}" -ne 4 ]; then r=""; for i in 1 2 3 4; do r="$r${a:$((RANDOM % 32)):1}"; done; fi
  printf '%s' "$r"
}

_dec_undo() { # EXIT trap while a decision write is in flight (then on_die): every board file this call made
  # is removed and every one it changed is put back from its kept copy — a died write leaves nothing behind.
  local f k
  while IFS= read -r f; do
    case "$f" in "$BOARD"/?*) rm -f "$f";; esac
  done <<EOF
${_DEC_MADE:-}
EOF
  while IFS="$POLARIS_TAB" read -r f k; do [ -n "$f" ] && [ -f "$k" ] && mv -f "$k" "$f"; done <<EOF
${_DEC_KEPT:-}
EOF
  return 0
}

_dec_keep() { # _dec_keep <file> — keep <file>'s bytes once, before this call first changes it (a file
  # that does not exist yet is noted as made, so _dec_undo removes it)
  local k="$1.keep.$$"
  case "$_DEC_KEPT$_DEC_MADE" in *"$1"$'\n'*|*"$1$POLARIS_TAB"*) return 0;; esac
  if [ -f "$1" ]; then cp -p "$1" "$k" || die "defer: could not keep $1"
    _DEC_KEPT="$_DEC_KEPT$1$POLARIS_TAB$k"$'\n'
  else _DEC_MADE="$_DEC_MADE$1"$'\n'; fi
}

_dec_done() { # _dec_done — the board commit holds the writes: drop the kept copies, the trap and the mutex
  local f k
  while IFS="$POLARIS_TAB" read -r f k; do
    case "$k" in "$BOARD"/?*.keep.*) rm -f "$k";; esac
  done <<EOF
${_DEC_KEPT:-}
EOF
  _DEC_MADE=""; _DEC_KEPT=""
  mutex_off; trap - EXIT
}

_dec_create() { # _dec_create <kind> <slug|-> <risk> <question> — INSIDE the board mutex: a new decision
  # file from the caller's ok/ot arrays (option keys and texts) and cv (covers lines); sets _DEC_NEW.
  # <n> = 1 + the highest <n> there; a name already taken draws a new <r>.
  local d="$BOARD/decisions" f x n=0 r e iso i=0 tmp
  mkdir -p "$d" || die "defer: could not make $d"
  for f in "$d"/D-*-*.tsv; do
    [ -f "$f" ] || continue
    x="${f##*/D-}"; x="${x%%-*}"; case "$x" in ''|*[!0-9]*) continue;; esac
    [ "$x" -gt "$n" ] && n="$x"
  done
  n=$(( n + 1 ))
  r="$(_dec_rand)"; while [ -e "$d/D-$n-$r.tsv" ]; do r="$(_dec_rand)"; done
  _DEC_NEW="D-$n-$r"; f="$d/D-$n-$r.tsv"; tmp="$d/.D-$n-$r.tmp.$$"
  read -r e iso <<EOF
$(date -u '+%s %Y-%m-%dT%H:%M:%SZ')
EOF
  _dec_keep "$f"
  { printf 'open\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$e" "$iso" "$1" "$2" "$CLAUDE_CODE_SESSION_ID" "$3" "$4"
    while [ "$i" -lt "${#ok[@]}" ]; do printf 'option\t%s\t%s\n' "${ok[$i]}" "${ot[$i]}"; i=$(( i + 1 )); done
    [ "$1" != plan ] || while IFS= read -r x; do [ -n "$x" ] && printf 'covers\t%s\n' "$x"; done <<EOF2
$cv
EOF2
  } > "$tmp" && mv -f "$tmp" "$f" || { rm -f "$d/.D-$n-$r.tmp.$$"; die "defer: could not write $f"; }
}

_dec_asked() { # _dec_asked <DID> <kind> <slug> <question> <keys,> — § 1.1's output, exact (plan: the covers
  # lines follow, indented by three spaces)
  local x
  if [ "$2" = plan ]; then
    printf 'asked: %s %s — answer by typing: %s (or hold), or just go as your next message — go approves every card of plan %s, now and filed later in this session, as approving in plan mode does; listed below is what it covers today:\n' \
      "$1" "$4" "$(_dec_line "$1" plan "$3" go)" "$3"
    while IFS= read -r x; do [ -n "$x" ] && printf '   %s\n' "$x"; done <<EOF
$cv
EOF
  else
    x="${5%,}"
    printf 'asked: %s %s — options: %s; answer by typing: %s\n' "$1" "$4" "${x//,/, }" "$(_dec_line "$1" choice "$3" "${x%%,*}")"
  fi
}

_dec_open() { # defer --ask -m "<q>" --option <k>=<t> … [--plan <slug>] | --ask --plan <slug> -m "<q>" [<draft.md>…]
  # | --ask --reopen <DID> — one-decision § 1.1. Usage errors and refusals write nothing (rc 1).
  local q="" qs="" slug="" ps="" ro="" ask="" kv k t keys="," br sid kind="" risk="no" cv="" x
  local -a ok=() ot=() dr=()
  while [ $# -gt 0 ]; do
    case "$1" in
      --ask) ask=1; shift;;
      -m) [ $# -ge 2 ] || die "$_DEC_U"; q="$2"; qs=1; shift 2;;
      --option) [ $# -ge 2 ] || die "$_DEC_U"; kv="$2"; shift 2
        case "$kv" in *=*) ;; *) die "$_DEC_U";; esac
        k="${kv%%=*}"; t="${kv#*=}"; t="${t//$POLARIS_TAB/ }"; t="${t//$'\r'/ }"; t="${t//$'\n'/ }"
        case "$k" in ''|-*|*[!abcdefghijklmnopqrstuvwxyz0123456789-]*) die "$_DEC_U";; esac
        [ "${#k}" -le 24 ] && [ -n "$t" ] && [ "${#t}" -le 120 ] || die "$_DEC_U"
        case "$keys" in *",$k,"*) die "$_DEC_U";; esac
        keys="$keys$k,"; ok[${#ok[@]}]="$k"; ot[${#ot[@]}]="$t";;
      --plan) [ $# -ge 2 ] || die "$_DEC_U"; slug="$2"; ps=1; shift 2;;
      --reopen) [ $# -ge 2 ] || die "$_DEC_U"; ro="$2"; shift 2;;
      -*) die "$_DEC_U";;
      *) dr[${#dr[@]}]="$1"; shift;;
    esac
  done
  [ -n "$ask" ] || die "$_DEC_U"
  if [ -n "$ro" ]; then
    [ -z "$qs$ps" ] && [ ${#ok[@]} -eq 0 ] && [ ${#dr[@]} -eq 0 ] || die "$_DEC_U"
  else
    q="${q//$POLARIS_TAB/ }"; q="${q//$'\r'/ }"; q="${q//$'\n'/ }"
    [ -n "$q" ] || die "$_DEC_U"
    if [ ${#ok[@]} -eq 0 ]; then [ -n "$ps" ] || die "$_DEC_U"; kind=plan
    else { [ ${#ok[@]} -ge 2 ] && [ ${#ok[@]} -le 5 ] && [ ${#dr[@]} -eq 0 ]; } || die "$_DEC_U"; kind=choice; fi
    if [ -n "$ps" ]; then case "$slug" in ''|*[!A-Za-z0-9._-]*) die "$_DEC_U";; esac; else slug=-; fi
  fi
  br="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  case "$br" in feat/*) die "decision refused on $br — a builder never opens a decision; hand back instead";; esac
  sid="${CLAUDE_CODE_SESSION_ID:-}"
  case "$sid" in ''|*[!A-Za-z0-9_-]*) die "decision refused: no session id — a decision is asked and answered in one chat";; esac
  if [ -n "$ro" ]; then _dec_reopen "$ro"; return $?; fi
  if [ "$kind" = plan ]; then
    ok=(go hold); ot=("approve every card of plan $slug, as approving in plan mode does" "hold the cards of plan $slug; the close lists them")
    cv="$(_covers_list "$slug" ${dr[@]+"${dr[@]}"} | tr '\t\r' '  ')"
    keys=",go,hold,"
  fi
  if { printf '%s\n' "$q"; printf '%s\n' "${ot[@]}"; } | grep -Eiq "$_DEC_RISK"; then risk=yes; fi
  _DEC_MADE=""; _DEC_KEPT=""
  mutex_on; trap '_dec_undo; on_die' EXIT
  _dec_create "$kind" "$slug" "$risk" "$q"
  evt ask "$_DEC_NEW"
  board_commit "chore(board): ask $_DEC_NEW"
  sync_board
  _dec_done
  _dec_asked "$_DEC_NEW" "$kind" "$slug" "$q" "${keys#,}"
}

_dec_reopen() { # _dec_reopen <old DID> — § 1.1 --reopen: the same kind, slug, risk, question and options
  # under a new id in this session (plan: covers computed now); the old file gains `answer - superseded`.
  local old="$1" k t x cv=""
  local -a ok=() ot=()
  { _dec_get "$old" && [ "$DEC_STATE" = open ]; } || die "answer refused: $old is not an open decision"
  while IFS="$POLARIS_TAB" read -r x k t; do
    [ "$x" = option ] || continue; ok[${#ok[@]}]="$k"; ot[${#ot[@]}]="${t%$'\r'}"
  done < "$DEC_F"
  [ "$DEC_KIND" != plan ] || cv="$(_covers_list "$DEC_SLUG" | tr '\t\r' '  ')"
  _DEC_MADE=""; _DEC_KEPT=""
  mutex_on; trap '_dec_undo; on_die' EXIT
  { _dec_get "$old" && [ "$DEC_STATE" = open ]; } || die "answer refused: $old is not an open decision"
  _dec_create "$DEC_KIND" "$DEC_SLUG" "$DEC_RISK" "$DEC_Q"
  _dec_keep "$DEC_F"
  printf 'answer\t%s\t-\tsuperseded\t-\t%s\tsuperseded by %s\n' "$(date +%s)" "$(date +%F)" "$_DEC_NEW" >> "$DEC_F" \
    || die "defer: could not write $DEC_F"
  evt ask "$_DEC_NEW" "reopens $old"
  board_commit "chore(board): reopen $old as $_DEC_NEW"
  sync_board
  _dec_done
  _dec_asked "$_DEC_NEW" "$DEC_KIND" "$DEC_SLUG" "$DEC_Q" "$DEC_KEYS,"
}

_dec_pulse() { # _dec_pulse — § 4: an open decision on the board → `ok` and ONE note (the oldest; `+ <m> more
  # open` appended), rc 0; none → rc 1, silent. No decision file → no fork.
  local l n=0 o="" oe="" id st e x q
  l="$(_dec_scan)"; [ -n "$l" ] || return 1
  while IFS="$POLARIS_TAB" read -r id st e x x x x x q x; do
    [ "$st" = open ] || continue
    n=$(( n + 1 ))
    if [ -z "$oe" ] || [ "$e" -lt "$oe" ]; then oe="$e"; o="decision $id is open: $q — waiting for the owner's typed answer; nothing to do until then"; fi
  done <<EOF
$l
EOF
  [ "$n" -gt 0 ] || return 1
  [ "$n" -gt 1 ] && o="$o + $(( n - 1 )) more open"
  printf 'ok\n'; note "$o"
  return 0
}

_DEC_TAIL=4194304   # § 2: the transcript is read back at most this many bytes (4 MiB) from its end;
                    # POLARIS_TRANSCRIPT_TAIL (digits, 1 KiB to 64 MiB) overrides it for goldens only

_dec_transcript() { # _dec_transcript — § 0: sets DEC_TP to this session's transcript, the ONE path the presence
  # hook wrote to <state>/<sid>.transcript (one line); rc 1 (DEC_TP empty) when there is no session, no
  # pointer, a second line, a last component other than <sid>.jsonl, or no readable file. Never derived.
  local p="" x="" b
  DEC_TP=""
  _presence_file
  [ -n "$PRESENCE_F" ] && [ -f "$PRESENCE_F.transcript" ] || return 1
  { IFS= read -r p || [ -n "$p" ]; IFS= read -r x || true; } < "$PRESENCE_F.transcript" 2>/dev/null || return 1
  p="${p%$'\r'}"; x="${x%$'\r'}"
  [ -n "$p" ] && [ -z "$x" ] || return 1
  b="${p##*/}"   # the hook stores forward slashes only (T-485): a backslash path names no <sid>.jsonl
  [ "$b" = "$CLAUDE_CODE_SESSION_ID.jsonl" ] || return 1
  [ -f "$p" ] && [ -r "$p" ] || return 1
  DEC_TP="$p"
}

_dec_search() { # _dec_search <nplan> — § 0 and § 2 over DEC_TP for the decision in DEC_*: prints ONE line,
  # `none`, or `<human|relay> TAB <1 ok|2 names what is not offered|3 two different lines> TAB <key or the name>
  # TAB <origin.from or -> TAB <record timestamp> TAB <words>`. The last _DEC_TAIL bytes are read (a cut first
  # line is dropped): one stat, one tail, ONE awk (POSIX: no gawk), so the cost is bounded by the window,
  # not the transcript. Each line is parsed as JSON by that awk (strings split out on their quotes, then a
  # strict grammar walk; any doubt → the record answers nothing). The newest newer human record carrying a
  # line wins (a go word only under rules a-c); with none, the newest relay record carrying one.
  local w="$_DEC_TAIL" sz full=1 cv
  case "${POLARIS_TRANSCRIPT_TAIL:-}" in ''|*[!0-9]*) ;; *)
    [ "${#POLARIS_TRANSCRIPT_TAIL}" -le 9 ] && [ "$POLARIS_TRANSCRIPT_TAIL" -ge 1024 ] && [ "$POLARIS_TRANSCRIPT_TAIL" -le 67108864 ] \
      && w="$POLARIS_TRANSCRIPT_TAIL";; esac
  sz="$(stat -c %s "$DEC_TP" 2>/dev/null || stat -f %z "$DEC_TP" 2>/dev/null)" || sz=""
  case "$sz" in ''|*[!0-9]*) printf 'none\n'; return 0;; esac
  [ "$sz" -le "$w" ] || full=0
  cv="$(awk -F'\t' '{ sub(/\r$/, "") } $1 == "covers" { print substr($0, 8) }' "$DEC_F" 2>/dev/null)" || cv=""
  { if [ "$full" = 1 ]; then cat "$DEC_TP"; else tail -c "$w" "$DEC_TP"; fi; } 2>/dev/null \
  | POLARIS_DEC_COVERS="$cv" LC_ALL=C awk -v DID="$DEC_ID" -v KIND="$DEC_KIND" -v SLUG="$DEC_SLUG" -v KEYS="$DEC_KEYS" \
      -v OPEN="$DEC_ISO" -v NPLAN="$1" -v FULL="$full" '
    BEGIN { S = "\034"; CB = "[" sprintf("%c", 128) "-" sprintf("%c", 191) "]"
      TSRE = "^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9](\\.[0-9]+)?Z$"
      for (i = 32; i < 127; i++) ASC[sprintf("%02x", i)] = sprintf("%c", i)
      n = split(KEYS, x, ","); for (i = 1; i <= n; i++) OFFER[x[i]] = 1
      PRE = "POLARIS decision " DID; GATE = "answer by typing: POLARIS decision " DID " for plan " SLUG ": go"
      n = split(ENVIRON["POLARIS_DEC_COVERS"], x, "\n"); for (i = 1; i <= n; i++) { t = trim(x[i]); if (t != "") CV[t] = 1 }
      N = 0 }
    function trim(s) { sub(/^[ \t\r\n]+/, "", s); sub(/[ \t\r\n]+$/, "", s); return s }
    function rep(s, a, b,   n, P, i, o) { n = split(s, P, a); o = P[1]; for (i = 2; i <= n; i++) o = o b P[i]; return o }
    # ---- JSON: one line → K[path] (kind s o a t f n d) and V[path] (raw string or literal); path = keys and
    # array indexes joined by \034. Escaped \\ and \" become \001 \002 first, so every quote left splits a string.
    function place(kind, raw,   p) {
      if (ST[D] != "V" && ST[D] != "VA") return 0
      if (D == 0) p = ""; else if (CT[D] == "a") { p = PP[D] S IX[D]; IX[D]++ } else p = PP[D] S KY[D]
      if (p in K) return 0
      K[p] = kind; V[p] = raw; LP = p; ST[D] = (D == 0 ? "END" : "N"); return 1 }
    function punct(c) {
      if (c == "{" || c == "[") { if (!place(c == "{" ? "o" : "a", "")) return 0
        D++; CT[D] = (c == "{" ? "o" : "a"); PP[D] = LP; IX[D] = 0; ST[D] = (c == "{" ? "K0" : "VA"); return 1 }
      if (c == "}") { if (D < 1 || CT[D] != "o" || (ST[D] != "K0" && ST[D] != "N")) return 0; D--; return 1 }
      if (c == "]") { if (D < 1 || CT[D] != "a" || (ST[D] != "VA" && ST[D] != "N")) return 0; D--; return 1 }
      if (c == ":") { if (ST[D] != "C") return 0; ST[D] = "V"; return 1 }
      if (c == ",") { if (ST[D] != "N") return 0; ST[D] = (CT[D] == "o" ? "K" : "V"); return 1 }
      return 0 }
    function lit(l) {
      if (l == "true") return place("t", l); if (l == "false") return place("f", l); if (l == "null") return place("n", l)
      if (l ~ /^-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][-+]?[0-9]+)?$/) return place("d", l)
      return 0 }
    function jparse(s,   n, T, i, k, L, l, c) {
      split("", K); split("", V); D = 0; ST[0] = "V"
      if (index(s, "\001") || index(s, "\002") || index(s, "\003")) return 0
      gsub(/\\\\/, "\001", s); gsub(/\\"/, "\002", s)
      n = split(s, T, "\""); if (n % 2 == 0) return 0
      for (i = 1; i <= n; i++) {
        if (i % 2 == 0) {
          if (ST[D] == "K0" || ST[D] == "K") {
            if (index(T[i], "\\") || index(T[i], "\001") || index(T[i], "\002")) return 0
            KY[D] = T[i]; ST[D] = "C"
          } else if (!place("s", T[i])) return 0
          continue }
        L = length(T[i]); l = ""
        for (k = 1; k <= L; k++) { c = substr(T[i], k, 1)
          if (c ~ /[A-Za-z0-9.+-]/) { l = l c; continue }
          if (l != "") { if (!lit(l)) return 0; l = "" }
          if (c == " " || c == "\t" || c == "\r" || c == "\n") continue
          if (!punct(c)) return 0 }
        if (l != "" && !lit(l)) return 0 }
      return (D == 0 && ST[0] == "END" && K[""] == "o") }
    function jdec(s,   n, P, i, o, c, h, lo) {
      gsub(/\\/, "\003", s); n = split(s, P, "\003"); o = P[1]
      for (i = 2; i <= n; i++) { c = substr(P[i], 1, 1)
        if (c == "n") o = o "\n" substr(P[i], 2); else if (c == "t") o = o "\t" substr(P[i], 2)
        else if (c == "r") o = o "\r" substr(P[i], 2); else if (c == "b" || c == "f") o = o " " substr(P[i], 2)
        else if (c == "/") o = o "/" substr(P[i], 2)
        else if (c == "u") { h = tolower(substr(P[i], 2, 4)); if (h !~ /^[0-9a-f][0-9a-f][0-9a-f][0-9a-f]$/) return "\001"
          lo = substr(h, 3, 2)
          if (h == "0000") return "\001"
          if (substr(h, 1, 2) == "00" && (lo in ASC)) o = o ASC[lo]
          else if (substr(h, 1, 2) == "00" && lo < "20") o = o " "
          else o = o "\\u" h
          o = o substr(P[i], 6) }
        else return "\001" }
      return rep(rep(o, "\001", "\\"), "\002", "\"") }
    function sr(p) { if (K[p] != "s") return ""; if (index(V[p], "\001") || index(V[p], "\002") || index(V[p], "\\")) return "\001"; return V[p] }
    function fa(p) { return !(p in K) || K[p] == "f" }
    function ctext(p,   j, b, bt, x) { CTX = ""; NTX = 0; NTR = 0; NOT = 0
      if (K[p] == "s") { x = jdec(V[p]); if (x == "\001") { NOT = 1; return } CTX = x; NTX = 1; return }
      if (K[p] != "a") { NOT = 1; return }
      for (j = 0; (p S j) in K; j++) { b = p S j
        if (K[b] != "o") { NOT++; continue }
        bt = sr(b S "type")
        if (bt == "text" && K[b S "text"] == "s") { x = jdec(V[b S "text"]); if (x == "\001") { NOT++; continue }
          CTX = CTX (NTX ? "\n" : "") x; NTX++ }
        else if (bt == "tool_result") NTR++
        else NOT++ } }
    function rec(i, line,   ty, ts, uu, ok, fr, role, base) {
      if (!jparse(line)) { BAD[i] = 1; return }
      ty = sr(S "type"); ts = sr(S "timestamp"); TR[i] = ts
      if (ts ~ TSRE) TS[i] = substr(ts, 1, 19) "Z"
      uu = sr(S "uuid"); if (uu != "" && uu != "\001") { if (uu in UI) DUP[uu] = 1; UI[uu] = i }
      PU[i] = sr(S "parentUuid"); if (PU[i] == "\001") PU[i] = ""
      ok = sr(S "origin" S "kind"); fr = sr(S "origin" S "from"); role = sr(S "message" S "role")
      HU[i] = (ty == "user" && K[S "origin"] == "o" && ok == "human")
      ctext(S "message" S "content")
      if (ty == "user") {
        base = (TS[i] != "" && role == "user" && fa(S "isSidechain") && fa(S "isCompactSummary") && NTX > 0 && NTR == 0 && NOT == 0 \
                && !((S "agentId") in K) && (!((S "turnOrigin") in K) || sr(S "turnOrigin") == "human"))
        if (HU[i] && base && fa(S "isMeta") && substr(trim(CTX), 1, 1) != "<") { CL[i] = "H"; TX[i] = CTX }
        else if (base && K[S "origin"] == "o" && ok == "peer" && fr ~ /^bridge:session_[A-Za-z0-9_-]+$/ && fa(S "handback") \
                 && fa(S "origin" S "handback") && !((S "origin" S "agentId") in K) && !((S "origin" S "agent_id") in K)) {
          CL[i] = "Y"; TX[i] = CTX; FR[i] = fr }
        else if ((NTR > 0 && NTX == 0 && NOT == 0) || K[S "isMeta"] == "t") CL[i] = "P"
        else CL[i] = "X"
      } else if (ty == "assistant") {
        if (role == "assistant" && NTX > 0 && trim(CTX) != "") { CL[i] = "A"; TX[i] = CTX; SD[i] = (fa(S "isSidechain") && !((S "agentId") in K)) }
        else CL[i] = "P"
      } else if (ty == "system" || ty == "attachment") CL[i] = "P"
      else CL[i] = "X" }
    # ---- § 2: the answering line, outside code fences; the go word and its rules a-c
    function cut(w,   i, k, c) { if (length(w) <= 300) return w
      k = 0; for (i = 1; i <= length(w); i++) { c = substr(w, i, 1); if (c !~ CB && ++k > 300) break }
      return substr(w, 1, i - 1) }
    function fold(w) { gsub(/[\t\r\n]/, " ", w); return trim(w) }
    function scan(t,   n, L, i, f, tl, r, k, sl, st, nm, got, gs, gk, gl, ws) {
      n = split(t, L, "\n"); f = 0; got = 0; ws = ""
      for (i = 1; i <= n; i++) { tl = L[i]; sub(/^[ \t\r]+/, "", tl); sub(/[ \t\r]+$/, "", tl)
        if (tl ~ /^(```|~~~)/) { f = !f; ws = ws "\n" L[i]; continue }
        if (f || substr(tl, 1, length(PRE)) != PRE) { ws = ws "\n" L[i]; continue }
        r = substr(tl, length(PRE) + 1)
        if (KIND == "choice") { if (r !~ /^: [a-z0-9][a-z0-9-]*$/) { ws = ws "\n" L[i]; continue }
          k = substr(r, 3); sl = "" }
        else { if (r !~ /^ for plan [A-Za-z0-9._-]+: [a-z0-9][a-z0-9-]*$/) { ws = ws "\n" L[i]; continue }
          sl = substr(r, 11); sub(/: .*$/, "", sl); k = substr(r, 11); sub(/^[^:]*: /, "", k) }
        if (length(k) > 24) { ws = ws "\n" L[i]; continue }
        if (KIND == "plan" && sl != SLUG) { st = 2; nm = sl } else { st = ((k in OFFER) ? 1 : 2); nm = k }
        if (got && (st != gs || nm != gk)) return 3
        got = 1; gs = st; gk = nm; gl = tl }
      if (!got) return 0
      LK = gk; ws = fold(ws); if (ws == "") ws = gl; LW = cut(ws)
      return gs }
    function goword(t,   x) { x = tolower(trim(t)); sub(/[.!]+$/, "", x); return (x == "go" || x == "go ahead") }
    function gook(g,   j, p, pv, s, t, n, L, i, le, lb, gi, ob, x) {
      if (NPLAN != 1 || !(FULL || LO > 0)) return 0                       # (a) one plan decision; the opening read
      for (j = LO + 1; j < g; j++) if (BAD[j] || (HU[j] && (TS[j] == "" || TS[j] > OPEN))) return 0   # (a) the first
      for (j = g + 1; j <= N; j++) if (BAD[j] || HU[j]) return 0          # and the newest: anything typed after it retracts it
      p = PU[g]; pv = g                                                    # (b) the parent, through non-text records
      for (s = 0; s < 1000; s++) { if (p == "" || !(p in UI) || (p in DUP)) return 0
        j = UI[p]; if (j >= pv || BAD[j]) return 0
        if (CL[j] == "A") break
        if (CL[j] != "P") return 0
        p = PU[j]; pv = j }
      if (CL[j] != "A" || !SD[j]) return 0
      t = TX[j]; if (!index(t, DID) || !index(t, GATE)) return 0
      n = split(t, L, "\n"); le = 0; gi = 0                                # (c) the last block; no other question
      for (i = n; i >= 1; i--) if (trim(L[i]) != "") { le = i; break }
      for (i = le; i >= 1 && trim(L[i]) != ""; i--) ; lb = i + 1
      for (i = 1; i <= n; i++) if (index(L[i], GATE)) { gi = i; break }
      ob = 0; for (i = lb; i <= le; i++) if (i == gi || (gi && i > gi && (trim(L[i]) in CV))) ob = 1
      if (!gi || !ob) return 0
      for (i = 1; i <= n; i++) { x = L[i]; sub(/^[ \t\r*_]+/, "", x); sub(/[ \t\r*_]+$/, "", x)
        if (x != "" && substr(x, length(x)) == "?") return 0 }
      return 1 }
    { sub(/\r$/, "") }
    !FULL && NR == 1 { next }
    $0 == "" { next }
    { rec(++N, $0) }
    END { LO = 0
      for (i = 1; i <= N; i++) if (!BAD[i] && TS[i] != "" && TS[i] <= OPEN) LO = i
      h = 0; y = 0
      for (i = N; i >= 1; i--) {
        if (BAD[i] || TS[i] == "" || TS[i] <= OPEN) continue
        if (CL[i] == "H") { r = scan(TX[i])
          if (r > 0) { h = i; hs = r; hk = LK; hw = LW; break }
          if (KIND == "plan" && goword(TX[i]) && gook(i)) { h = i; hs = 1; hk = "go"; hw = cut(fold(TX[i])); break } }
        else if (CL[i] == "Y" && !y) { r = scan(TX[i]); if (r > 0) { y = i; ys = r; yk = LK; yw = LW } } }
      if (h) printf "human\t%d\t%s\t-\t%s\t%s\n", hs, hk, TR[h], hw
      else if (y) printf "relay\t%d\t%s\t%s\t%s\t%s\n", ys, yk, FR[y], TR[y], yw
      else print "none" }' 2>/dev/null || printf 'none\n'
}

_dec_answer() { # defer --answer [<DID>] — one-decision § 2: the owner's typed line (or, for a plan decision, a
  # bare go under rules a-c) answers; a relayed line is written down and grants nothing (it closes only a
  # non-risk choice). The agent types no words: the key, words and via come from the transcript record.
  local did="" a br sid="" l id st x sd k n=0 np=0 res who stt key from ts words ep day as line1
  for a in "$@"; do
    case "$a" in --answer) ;; -*) die "usage: polaris defer --answer [<DID>]";;
      *) [ -z "$did" ] || die "usage: polaris defer --answer [<DID>]"; did="$a";; esac
  done
  br="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  case "$br" in feat/*) die "answer refused on $br — a builder never answers a decision";; esac
  case "${CLAUDE_CODE_SESSION_ID:-}" in ''|*[!A-Za-z0-9_-]*) ;; *) sid="$CLAUDE_CODE_SESSION_ID";; esac
  l="$(_dec_scan)"
  while IFS="$POLARIS_TAB" read -r id st x x k x sd x x x; do
    [ "$st" = open ] && [ -n "$sid" ] && [ "$sd" = "$sid" ] || continue
    n=$(( n + 1 )); [ "$k" = plan ] && np=$(( np + 1 ))
    [ -n "$did" ] || line1="$id"
  done <<EOF
$l
EOF
  if [ -n "$did" ]; then
    { _dec_get "$did" && [ "$DEC_STATE" = open ]; } || die "answer refused: $did is not an open decision"
    if [ "$DEC_SID" != "$sid" ]; then
      [ -n "$sid" ] && die "answer refused: $did was opened in another session — re-open it here: bash ops/polaris defer --ask --reopen $did"
      die "answer refused: $did was opened in another session — it is answered where it was asked"
    fi
  else
    [ "$n" -eq 1 ] || die "answer refused: $n decisions are open here — name one: bash ops/polaris defer --answer <DID>"
    did="$line1"; _dec_get "$did" || die "answer refused: $did is not an open decision"
  fi
  line1="$(_dec_line "$did" "$DEC_KIND" "$DEC_SLUG" "${DEC_KEYS%%,*}")"
  res="none"
  if _dec_transcript; then res="$(_dec_search "$np")"; fi
  IFS="$POLARIS_TAB" read -r who stt key from ts words <<EOF
$res
EOF
  case "$who:$stt" in human:1|relay:1) ;; human:2|relay:2) die "answer refused: the line names $key, which $did does not offer";;
    *) die "answer refused: nothing typed in this chat answers $did since it was asked — type: $line1";; esac
  _dec_write "$who" "$key" "$from" "$ts" "$words"
}

_dec_write() { # _dec_write <human|relay> <key> <origin.from|-> <record timestamp> <words> — § 2's rows, one board
  # commit, the exact output. A plan `go` by the owner also records the plan (§ 3, _dec_plan_go).
  local who="$1" key="$2" from="$3" ts="$4" words="$5" ep day close="" via as msg="answer" ev=answer
  ep="$(date +%s)"; day="$(date +%F)"
  if [ "$who" = human ]; then via=owner; as="typed by the owner"; close=1
  else via="$from"; as="as relayed by $from"; msg=relay; ev=relay
    [ "$DEC_KIND" = choice ] && [ "$DEC_RISK" = no ] && { close=1; msg=answer; ev=answer; }
  fi
  # § 3: the opt-out stays a full opt-out — refused before anything is written
  if [ "$DEC_KIND" = plan ] && [ "$who" = human ] && [ "$key" = go ] && [ "$(cfg autonomy trusted)" = standard ]; then
    die "answer refused: autonomy: standard — the plan's approval is not recorded by a typed go; use approve --plan"
  fi
  _DEC_MADE=""; _DEC_KEPT=""
  mutex_on; trap '_dec_undo; on_die' EXIT
  { _dec_get "$DEC_ID" && [ "$DEC_STATE" = open ]; } || die "answer refused: $DEC_ID is not an open decision"
  if [ "$who" = relay ] && awk -F'\t' -v k="$key" -v f="$from" -v t="$ts" '{ sub(/\r$/, "") }
       $1 == "relay" && $3 == k && $4 == f && $5 == t { e = 1 } END { exit !e }' "$DEC_F" 2>/dev/null && [ -z "$close" ]; then
    mutex_off; trap - EXIT
    printf 'relayed: %s = %s — "%s" as relayed by %s; recorded, not an approval — %s stays open for the owner'"'"'s own word\n' "$DEC_ID" "$key" "$words" "$from" "$DEC_ID"
    return 0
  fi
  _dec_keep "$DEC_F"
  [ "$who" = human ] || printf 'relay\t%s\t%s\t%s\t%s\t%s\t%s\n' "$ep" "$key" "$from" "$ts" "$day" "$words" >> "$DEC_F" \
    || die "defer: could not write $DEC_F"
  [ -z "$close" ] || printf 'answer\t%s\t%s\t%s\t%s\t%s\t%s\n' "$ep" "$key" "$via" "$ts" "$day" "$words" >> "$DEC_F" \
    || die "defer: could not write $DEC_F"
  _DEC_OUT=""
  if [ "$DEC_KIND" = plan ] && [ "$who" = human ] && [ "$key" = go ]; then _dec_plan_go "$words"; fi
  evt "$ev" "$DEC_ID"
  board_commit "chore(board): $msg $DEC_ID"
  sync_board
  _dec_done
  if [ -z "$close" ]; then
    printf 'relayed: %s = %s — "%s" as relayed by %s; recorded, not an approval — %s stays open for the owner'"'"'s own word\n' "$DEC_ID" "$key" "$words" "$from" "$DEC_ID"
  elif [ "$DEC_KIND" = choice ]; then
    printf 'answered: %s = %s — "%s" %s; act on option %s\n' "$DEC_ID" "$key" "$words" "$as" "$key"
  elif [ "$key" = go ]; then
    printf 'answered: %s = go — "%s" typed by the owner; %s\n' "$DEC_ID" "$words" "$_DEC_OUT"
  else
    printf 'answered: %s = hold — "%s" typed by the owner; plan %s held — its cards wait, the close lists them\n' "$DEC_ID" "$words" "$DEC_SLUG"
  fi
}

_dec_plan_go() { # _dec_plan_go <words> — § 3, INSIDE the board mutex, after the answer row: the owner's typed go
  # creates the plan record as a plan-mode approval's first `new` does (approve-once § 2.1, amend-T-434 step 9),
  # source `typed`: approved, session, a card row per card of <slug> on the board now (plan: equal, never a
  # prefix), and the release steps recorded now approved. A valid record already there → nothing more; a file
  # whose line 1 is no approved row → refused (the trap puts the answer row back). Holds are not read or
  # touched: a held card's row never lifts it (amend-T-435 § 1). Sets _DEC_OUT.
  local w="$1" f l1="" day ep col c ids="" id nl='
'
  f="$(_plan_record_path "$DEC_SLUG")" || die "answer refused: plan $DEC_SLUG is not a plan slug"
  if [ -e "$f" ]; then
    { IFS= read -r l1 < "$f"; } 2>/dev/null || true
    _plan_record_ok "${l1%$'\r'}" \
      || die "answer refused: the record for plan $DEC_SLUG is not valid (its line 1 is no approved row) — nothing is recorded"
    _DEC_OUT="plan $DEC_SLUG already has an approval on record — nothing more is recorded"
    return 0
  fi
  who; day="$(date +%F)"; ep="$(date +%s)"
  for col in active ready review blocked backlog done; do
    for c in "$BOARD/$col/"*.md; do
      [ -f "$c" ] || continue
      [ "$(fm_get plan "$c" 2>/dev/null || true)" = "$DEC_SLUG" ] || continue
      id="${c##*/}"; ids="$ids${id%.md}$nl"
    done
  done
  _dec_keep "$f"; _dec_keep "$(_steps_file "$DEC_SLUG")"
  _plan_record_append "$DEC_SLUG" approved "$ep" typed "$CLAUDE_CODE_SESSION_ID" "$WHO" "$day" "$DEC_ID: $w" \
    && _plan_record_append "$DEC_SLUG" session "$CLAUDE_CODE_SESSION_ID" "$day" \
    || die "defer: could not write the plan record for $DEC_SLUG"
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    _plan_record_append "$DEC_SLUG" card "$id" "$CLAUDE_CODE_SESSION_ID" "$day" || die "defer: could not write the plan record for $DEC_SLUG"
  done <<EOF
$(printf '%s' "$ids" | LC_ALL=C sort -u)
EOF
  _steps_approve "$DEC_SLUG" "$WHO" "$day"
  _DEC_OUT="plan $DEC_SLUG approved — the same as approving in plan mode"
}
