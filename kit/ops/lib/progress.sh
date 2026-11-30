# POLARIS lib/progress.sh — signs of work (ops/contracts/never-stall.md § 1-2). A background job's
# watchdog (bgwatch.sh) takes a cheap sample once a minute — log growth, CPU, the process set, a
# beat — and bgidle_judge turns two samples into one word: moved · silent · quiet · warn · kill.
# Two deeper checks (a PowerShell CPU sum over the Windows-native tree, a git status checksum of the
# job's folder) run only after the warn; a deep check that cannot run counts as MOVED, so nothing is
# ever killed by mistake. A CPU-busy silent job is never idle-killed. Loaded right after bgwatch.sh.
# Sample token: <epoch>:<log>:<kids>:<cpu>:<files>:<beat> — an empty field is "not measured" and
# never counts as a change. Signal names, always in this order: log cpu kids files beat.
# Test seam: POLARIS_PROGRESS_FAKE=<file> — every sample reads `<cpu> <kids> <files>` from its first
# line instead of measuring (log and beat stay real); a deep check never fails in fake mode.

_progress_ch() { # _progress_ch <i> — did field <i> change between the caller's _pp and _pc arrays?
  # Both must be non-empty. cpu (3) counts only when it grew by >= 1 s per 60 s of the interval.
  local x="${_pp[$1]:-}" y="${_pc[$1]:-}" t
  [ -n "$x" ] && [ -n "$y" ] || return 1
  if [ "$1" -eq 3 ]; then
    case "$x$y${_pp[0]:-}${_pc[0]:-}" in *[!0-9]*) return 1;; esac
    t=$(( (${_pc[0]} - ${_pp[0]}) * 100 / 60 ))
    [ $(( y - x )) -gt 0 ] && [ $(( y - x )) -ge "$t" ]
    return
  fi
  [ "$x" != "$y" ]
}

bgidle_judge() { # bgidle_judge <prev> <cur> <since> <now> <warn> <kill> — pure, no I/O: ONE word.
  # moved: log, kids, files or beat differ · silent: else the CPU grew by >= 1 s per 60 s · else by
  # flat = now - since: kill (>= kill) · warn (>= warn) · quiet. The caller resets since on moved/silent.
  local IFS=: i
  local -a _pp _pc
  _pp=($1); _pc=($2)
  for i in 1 2 4 5; do _progress_ch "$i" && { echo moved; return 0; }; done
  _progress_ch 3 && { echo silent; return 0; }
  i=$(( ${4:-0} - ${3:-0} ))
  if [ "$i" -ge "${6:-600}" ]; then echo kill
  elif [ "$i" -ge "${5:-300}" ]; then echo warn
  else echo quiet; fi
}

_progress_flat() { # _progress_flat <prev> <cur> [moved] — the names of the fields that did NOT change,
  # space-separated in the § 1 order; with a third word, the names that did.
  local IFS=: n="" w
  local -a _pp _pc
  _pp=($1); _pc=($2)
  for w in 1/log 3/cpu 2/kids 4/files 5/beat; do
    if _progress_ch "${w%/*}"; then [ -n "${3:-}" ] && n="$n ${w#*/}"
    else [ -n "${3:-}" ] || n="$n ${w#*/}"; fi
  done
  printf '%s\n' "${n# }"
}

_progress_cheap() { # _progress_cheap <dir> <pid> <prev> <now> — one cheap sample → PROG_S. log and
  # beat are generation counters: bumped when <dir>/log or <dir>/beat is newer than <dir>/seen
  # (rewritten whenever either moved). Git Bash reads CPU from /proc (builtins; its clock is 1000 Hz),
  # elsewhere ONE ps.
  local d="$1" p="$2" e="$4" lg bt k="" c="" t="" x="" l mv=""
  lg="${3#*:}"; lg="${lg%%:*}"; bt="${3##*:}"
  case "$lg" in ''|*[!0-9]*) lg=0;; esac
  case "$bt" in ''|*[!0-9]*) bt=0;; esac
  [ -f "$d/log" ] && [ "$d/log" -nt "$d/seen" ] && { lg=$(( lg + 1 )); mv=1; }
  [ -f "$d/beat" ] && [ "$d/beat" -nt "$d/seen" ] && { bt=$(( bt + 1 )); mv=1; }
  [ -z "$mv" ] || printf '%s\n' "$4" > "$d/seen"
  if [ -n "${POLARIS_PROGRESS_FAKE:-}" ]; then
    read -r c k x 2>/dev/null < "$POLARIS_PROGRESS_FAKE" || true
    k="${k%$'\r'}"
  else
    case "${OSTYPE:-}" in
      msys*|cygwin*)
        t="$(_bgwatch_tree "$p")"; c=0
        for x in $t; do
          l=""; read -r l 2>/dev/null < "/proc/$x/stat" || continue
          set -- ${l##*)}
          case "${12:-}${13:-}${14:-}${15:-}" in ''|*[!0-9]*) continue;; esac
          c=$(( c + ${12} + ${13} + ${14} + ${15} ))
        done
        c=$(( c / 10 ));;
      *)
        x="$(ps -A -o pid= -o ppid= -o time= 2>/dev/null | awk -v r="$p" '
          function cs(s,  d, n, a, i, v) { d = 0; i = index(s, "-")
            if (i) { d = substr(s, 1, i - 1); s = substr(s, i + 1) }
            n = split(s, a, ":"); v = 0; for (i = 1; i <= n; i++) v = v * 60 + a[i]
            return int((v + d * 86400) * 100) }
          { pp[$1] = $2; tm[$1] = $3; o[++n] = $1 }
          END { if (!(r in pp)) exit; t[r] = 1; c = cs(tm[r]); l = r; ch = 1
            while (ch) { ch = 0; for (i = 1; i <= n; i++) { p = o[i]
              if (!(p in t) && (pp[p] in t)) { t[p] = 1; c += cs(tm[p]); l = l " " p; ch = 1 } } }
            print c; print l }')"
        c="${x%%$'\n'*}"; t="${x#*$'\n'}"; [ "$t" != "$x" ] || t="";;
    esac
    if [ -n "$t" ]; then k="$(printf '%s\n' $t | sort -n | cksum)"; k="${k%% *}"; else c=""; fi
  fi
  case "$c" in *[!0-9]*) c="";; esac
  PROG_S="$e:$lg:$k:$c::$bt"
}

_progress_wincpu() { # _progress_wincpu <winpid> — ONE PowerShell process table: the CPU (100 ns
  # units) summed over the native tree under <winpid>; sees grandchildren the MSYS table does not.
  command -v powershell.exe >/dev/null 2>&1 || return 1
  powershell.exe -NoProfile -NonInteractive -Command "Get-CimInstance Win32_Process | ForEach-Object { '{0} {1} {2}' -f \$_.ProcessId,\$_.ParentProcessId,(\$_.KernelModeTime+\$_.UserModeTime) }" \
    2>/dev/null </dev/null | awk -v r="$1" '{ sub(/\r$/, ""); pp[$1] = $2; tm[$1] = $3; o[++n] = $1 }
    END { if (!(r in pp)) exit 1; t[r] = 1; s = tm[r]; ch = 1
      while (ch) { ch = 0; for (i = 1; i <= n; i++) { p = o[i]
        if (!(p in t) && (pp[p] in t)) { t[p] = 1; s += tm[p]; ch = 1 } } }
      printf "%.0f\n", s }'
}

_progress_deep() { # _progress_deep <pid> <cwd> — the deep sample → PROG_D "<native cpu>:<files>";
  # rc 1 + PROG_WHAT when a check cannot run (no powershell, policy, not a git dir, non-zero rc).
  local w="" n="" f=""
  if [ -n "${POLARIS_PROGRESS_FAKE:-}" ]; then
    read -r n w f 2>/dev/null < "$POLARIS_PROGRESS_FAKE" || true
    PROG_D="$n:${f%$'\r'}"; return 0
  fi
  case "${OSTYPE:-}" in
    msys*|cygwin*)
      read -r w 2>/dev/null < "/proc/$1/winpid" || true
      case "$w" in ''|*[!0-9]*) PROG_WHAT="no Windows pid"; return 1;; esac
      n="$(_progress_wincpu "$w")" && [ -n "$n" ] || { PROG_WHAT="powershell"; return 1; };;
  esac
  f="$(git -C "$2" --no-optional-locks status --porcelain 2>/dev/null)" || { PROG_WHAT="git status"; return 1; }
  f="$(printf '%s' "$f" | cksum)"
  PROG_D="$n:${f%% *}"
}

_progress_say() { # _progress_say <dir> <now> <line…> — the watchdog's own log lines never count as the
  # job moving: <dir>/seen is rewritten after them unless the job had already written something new.
  local d="$1" s="$2" m=""
  shift 2
  [ "$d/log" -nt "$d/seen" ] && m=1
  printf '%s\n' "$@" >> "$d/log"
  [ -n "$m" ] || printf '%s\n' "$s" > "$d/seen"
}

_progress_hung() { # _progress_hung <dir> <kill s> <names> <now> — the § 2.5 hung line, then the log's
  # last 5 lines from before it.
  local t
  t="$(tail -n 5 "$1/log" 2>/dev/null)"
  _progress_say "$1" "$4" "bg: hung — idle $(bg_age "$2") · flat: $3 · last lines:"
  [ -z "$t" ] || _progress_say "$1" "$4" "$t"
}

_progress_idle() { # _progress_idle <dir> [<kill s>] — write <dir>/idle = <warn s>\t<kill s>: --idle <s>
  # → kill s, warn s/2 (floor 1); else cfg idle_warn_minutes (5) and idle_minutes (10), in seconds.
  local w k
  if [ -n "${2:-}" ]; then k="$2"; w=$(( k / 2 )); [ "$w" -ge 1 ] || w=1
  else
    w="$(cfg idle_warn_minutes 5)"; case "$w" in ''|*[!0-9]*) w=5;; esac
    k="$(cfg idle_minutes 10)"; case "$k" in ''|*[!0-9]*) k=10;; esac
    w=$(( w * 60 )); k=$(( k * 60 ))
  fi
  printf '%s\t%s\n' "$w" "$k" > "$1/idle"
}

_progress_reset() { # _progress_reset <dir> <now> — a new attempt: a fresh idle stretch, no samples yet
  PROG_PREV=""; PROG_BASE=""; PROG_SINCE="$2"; PROG_LAST=0; PROG_DEEP=""; PROG_ND=0; PROG_NS=0; PROG_WA=""
  rm -f "$1/warn" "$1/silent"
}

_progress_tick() { # _progress_tick <dir> <pid> <cwd> <now> <warn> <kill> <every> — one poll's idle
  # work → PROG_V: empty (no sample due) · moved · silent · quiet · warn · kill (+ PROG_FLAT names).
  # The first sample of an attempt is the baseline. Deep checks: at the first warn, and at the kill.
  local d="$1" now="$4" v n
  PROG_V=""
  [ $(( now - PROG_LAST )) -ge "$7" ] || return 0
  PROG_LAST="$now"
  _progress_cheap "$d" "$2" "$PROG_PREV" "$now"
  if [ -z "$PROG_PREV" ]; then PROG_PREV="$PROG_S"; PROG_BASE="$PROG_S"; return 0; fi
  PROG_NS=$(( PROG_NS + 1 ))
  v="$(bgidle_judge "$PROG_PREV" "$PROG_S" "$PROG_SINCE" "$now" "$5" "$6")"
  n="$(_progress_flat "$PROG_PREV" "$PROG_S" moved)"
  PROG_PREV="$PROG_S"
  [ "$v" = kill ] && [ ! -f "$d/warn" ] && v=warn   # a kill is always warned first (a slow poll can skip the warn's window)
  if { [ "$v" = warn ] && [ ! -f "$d/warn" ]; } || [ "$v" = kill ] && [ "$PROG_ND" -lt 2 ]; then
    PROG_ND=$(( PROG_ND + 1 ))
    if ! _progress_deep "$2" "$3"; then
      [ -n "${PROG_NOTED:-}" ] || _progress_say "$d" "$now" "bg: deep check unavailable ($PROG_WHAT) — counted as moved"
      PROG_NOTED=1; v=moved; n="unmeasured"
    elif [ -n "$PROG_DEEP" ] && [ "$PROG_DEEP" != "$PROG_D" ]; then
      v=moved; n=""
      [ "${PROG_DEEP%%:*}" = "${PROG_D%%:*}" ] || n="cpu"
      [ "${PROG_DEEP#*:}" = "${PROG_D#*:}" ] || n="${n:+$n }files"
    else PROG_DEEP="$PROG_D"; fi
  fi
  case "$v" in
    moved|silent)
      PROG_SINCE="$now"; PROG_BASE="$PROG_S"; PROG_DEEP=""; PROG_ND=0; rm -f "$d/warn"
      if [ "$v" = moved ]; then printf '%s\t%s\n' "$now" "$n" > "$d/prog"; rm -f "$d/silent"
      else printf '%s\n' "$now" > "$d/silent"; fi;;
    warn|kill)
      PROG_FLAT="$(_progress_flat "$PROG_BASE" "$PROG_S")"
      if [ "$v" = warn ] && [ ! -f "$d/warn" ]; then
        printf '%s\t%s\n' "$now" "$PROG_FLAT" > "$d/warn"; PROG_WA=1
        _progress_say "$d" "$now" "bg: no sign of work for $(bg_age "$5") (flat: $PROG_FLAT) — killed at $(bg_age "$6") unless it moves"
      fi;;
  esac
  PROG_V="$v"
}
