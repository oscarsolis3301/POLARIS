# POLARIS lib/pulse.sh — `pulse` (walk-away § 2.2; never-stall § 7, § 12.1: reap, then ONE word on line 1;
# --brief the progress lines), `preflight <slug>` (the needs-you checks), `defer` (park a command for the
# close), and _run_armed. Writes only deferred.tsv, the armed file's line 3 (--reenter), run/stall/<ID>.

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
      ''|wait|wait\ *|stop|stop\ *) printf 'ok\n'; note "next: ${l1:-nothing}"; _pulse_quiet;;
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
  # record (approve-once § 1: line 1 a well-formed `approved` row, else NO record) with a `card` row
  # for <ID>. Its own awk, no presence.sh helper; no file → no fork.
  local r="$BOARD/approvals/$1.tsv"
  case "$1" in ''|*[!A-Za-z0-9._-]*) return 1;; esac
  [ -f "$r" ] || return 1
  awk -F'\t' -v id="$2" '{ sub(/\r$/, "") }
    NR == 1 { if ($1 == "approved" && NF == 7 && $2 ~ /^[0-9]+$/ && ($3 == "plan" || $3 == "auto" || $3 == "hand") \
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
  local why="" cmd ask="" run="$PRIMARY/.polaris/run" u='usage: polaris defer -m "why" -- <cmd…>'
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
