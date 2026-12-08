# POLARIS lib/bgwatch.sh — job budgets for lib/bg.sh (ops/contracts/walk-away.md § 2.1): every
# detached job gets a budget and ONE watchdog beside its runner; past the budget the watchdog kills
# the command's whole process tree, retries once (bg_retries), then writes <dir>/overrun + rc 124 and
# `bg wait` answers exit 4. Only budgets and the idle rule (progress.sh) kill — pulse, keep-awake and
# the Stop gate reap through bgwatch_reap, never by name and never across cwds. Loaded after bg.sh.

bgwatch_budget() { # bgwatch_budget <name> [<cmd…>] — the job's budget in whole seconds. 3 × the longest
  # GREEN run of that name (its .prev slot and .archive/<name>-<epoch>/), else the name's class —
  # lint/typecheck/build 900, anything else 3 × .polaris/last-suite-seconds (field 1) when present,
  # else 1800. Floor 300, then capped at job_cap_minutes (60) × 60; + POLARIS_HEAVY_WAIT (1800, at
  # most 900) when the command is a kit command (it can queue for the heavy slot). `bg run --budget
  # <s>` never reaches here: it is written verbatim.
  local name="${1:-}" root="$PRIMARY/.polaris/bg" b=0 d r s e x l=""
  [ $# -gt 0 ] && shift
  for d in "$root/$name.prev" "$root/.archive/$name-"*; do
    [ -f "$d/rc" ] || continue
    x="${d##*/}"; case "$x" in "$name.prev") ;; *) x="${x#"$name"-}"; case "$x" in ''|*[!0-9]*) continue;; esac;; esac
    r=""; s=""; e=""
    read -r r 2>/dev/null < "$d/rc" || true; [ "${r%$'\r'}" = 0 ] || continue
    read -r s 2>/dev/null < "$d/start" || true; read -r e 2>/dev/null < "$d/end" || true
    s="${s%$'\r'}"; e="${e%$'\r'}"
    case "$s$e" in ''|*[!0-9]*) continue;; esac
    [ $(( e - s )) -gt "$b" ] && b=$(( e - s ))
  done
  if [ "$b" -gt 0 ]; then b=$(( b * 3 ))
  else
    read -r l x 2>/dev/null < "$PRIMARY/.polaris/last-suite-seconds" || true
    case "$name" in
      lint|typecheck|build) b=900;;
      *) case "$l" in ''|*[!0-9]*) b=1800;; *) b=$(( l * 3 ));; esac;;
    esac
  fi
  [ "$b" -lt 300 ] && b=300
  x="$(cfg job_cap_minutes 60)"; case "$x" in ''|*[!0-9]*) x=60;; esac
  [ "$b" -gt $(( x * 60 )) ] && b=$(( x * 60 ))
  x="${POLARIS_HEAVY_WAIT:-1800}"; case "$x" in ''|*[!0-9]*) x=1800;; esac
  [ "$x" -gt 900 ] && x=900
  case " $* " in *ops/polaris*) b=$(( b + x ));; esac
  printf '%s\n' "$b"
}

_bgwatch_launch() { # _bgwatch_launch <dir> <cmd…> — THE runner (bg_run's first attempt, the watchdog's
  # retry). pid semantics from birth: spawn, the caller writes the pid, nothing in between. The runner
  # writes end THEN rc, rc LAST — its existence means "finished" — unless the watchdog is killing it
  # (<dir>/killing): a killed attempt never writes a verdict. set +e inside: the subshell inherits
  # set -e and must survive the command failing. POSIX: the job gets its OWN process group (set -m)
  # so a budget kill reaches every grandchild; Git Bash kills the tree by winpid instead.
  local dir="$1" cwd=""; shift
  IFS= read -r cwd 2>/dev/null < "$dir/cwd" || true; cwd="${cwd%$'\r'}"
  case "${OSTYPE:-}" in msys*|cygwin*) ;; *) set -m 2>/dev/null || true;; esac
  (
    set +e
    rc=127
    if cd "$cwd" 2>/dev/null; then
      "$@"
      rc=$?
    else
      echo "bg: cannot cd to $cwd"
    fi
    [ -f "$dir/killing" ] && exit 0
    date +%s > "$dir/end"
    printf '%s\n' "$rc" > "$dir/rc"
  ) </dev/null >>"$dir/log" 2>&1 &
  _BGW_PID=$!
  set +m 2>/dev/null || true
  return 0
}

_bgwatch_tree() { # _bgwatch_tree <pid> — the pid and every descendant, parents first, from ONE ps
  # listing (PID = $2, PPID = $3 on Git Bash, Linux and macOS alike). Taken BEFORE any kill: once a
  # parent dies its children are re-parented and the link is gone.
  ps -ef 2>/dev/null | awk -v r="$1" 'NR > 1 { pp[$2] = $3; o[++n] = $2 }
    END { t[r] = 1; print r; ch = 1
      while (ch) { ch = 0; for (i = 1; i <= n; i++) { p = o[i]; if (!(p in t) && (pp[p] in t)) { t[p] = 1; print p; ch = 1 } } } }'
}

_bgwatch_stamp() { # _bgwatch_stamp <pid> — the process's start stamp, empty when it is gone: /proc/<pid>/stat
  # field 22 (Git Bash, Linux; builtin read, counted after the last `)`), else `ps -o lstart=`.
  local s="" a
  case "${1:-}" in ''|*[!0-9]*) return 0;; esac
  if [ -r "/proc/$1/stat" ]; then
    read -r s 2>/dev/null < "/proc/$1/stat" || true; s="${s##*) }"
    read -r -a a <<< "$s"; printf '%s\n' "${a[19]:-}"
  else s="$(ps -o lstart= -p "$1" 2>/dev/null)" || true; printf '%s\n' "${s// /}"; fi
}

_bgwatch_mine() { # _bgwatch_mine <pid> <stampfile> — rc 0 when <pid> is still the process recorded there
  # (Windows reuses pid numbers fast, T-372). No file (a job from before stamps) → yes; empty → no.
  local r="" n
  [ -f "$2" ] || return 0
  read -r r 2>/dev/null < "$2" || true; r="${r%$'\r'}"
  n="$(_bgwatch_stamp "$1")"
  [ -n "$r" ] && [ "$r" = "$n" ]
}

_bgwatch_kill() { # _bgwatch_kill <pid> [<stampfile> [<log>]] — kill the runner's whole process tree. With a
  # stampfile: only if the pid is still that process — else `not ours any more` (to <log>), rc 1. Git
  # Bash: each pid's /proc/<pid>/winpid → taskkill //T //F (the Windows tree), then kill -9 the MSYS
  # pids. POSIX: TERM the group and every descendant, up to 5 s for them to go, then KILL.
  local root="${1:-}" t p w i=0 left
  case "$root" in ''|*[!0-9]*) return 0;; esac
  if [ -n "${2:-}" ] && ! _bgwatch_mine "$root" "$2"; then
    [ -n "${3:-}" ] && printf 'bg: pid %s not ours any more — left alone\n' "$root" >> "$3"
    return 1
  fi
  t="$(_bgwatch_tree "$root")" || true
  case "${OSTYPE:-}" in
    msys*|cygwin*)
      for p in $t; do
        w=""; read -r w 2>/dev/null < "/proc/$p/winpid" || true
        case "$w" in ''|*[!0-9]*) ;; *) taskkill //PID "$w" //T //F >/dev/null 2>&1 || true;; esac
      done
      for p in $t; do kill -9 "$p" 2>/dev/null || true; done;;
    *)
      kill -TERM -"$root" 2>/dev/null || true
      for p in $t; do kill -TERM "$p" 2>/dev/null || true; done
      command -v pkill >/dev/null 2>&1 && { for p in $t; do pkill -TERM -P "$p" 2>/dev/null || true; done; }
      while [ "$i" -lt 25 ]; do
        left=""; for p in $t; do kill -0 "$p" 2>/dev/null && left=1; done
        [ -n "$left" ] || break
        sleep 0.2; i=$(( i + 1 ))
      done
      kill -KILL -"$root" 2>/dev/null || true
      for p in $t; do kill -KILL "$p" 2>/dev/null || true; done;;
  esac
  return 0
}

_bgwatch_over() { # _bgwatch_over <dir> <budget> <attempts> [idle <names> | cap] — the timed-out
  # verdict: overrun (two fields after a budget kill), end, rc 124
  if [ -n "${4:-}" ]; then printf '%s\t%s\t%s%s\n' "$2" "$3" "$4" "${5:+$POLARIS_TAB$5}" > "$1/overrun"
  else printf '%s\t%s\n' "$2" "$3" > "$1/overrun"; fi
  date +%s > "$1/end"
  printf '124\n' > "$1/rc"
}

_bgwatch_loop() { # _bgwatch_loop <dir> <nonce> <cmd…> — the watchdog body. Polls rc every 5 s (every
  # second under a budget below 10 s or an idle kill ≤ 120 s — the drills' size), writes <dir>/wtick;
  # exits once rc exists, or when <dir>/watch no longer names its nonce (a --force rerun or a reap took
  # the folder over). Signs of work (progress.sh) every 60 s (every poll under a small idle kill): none
  # for the idle kill → hung. Past the budget → the budget kill, or `cap` with no retry when the job
  # was busy the whole attempt. Hung and budget kills retry while attempts ≤ bg_retries, else the
  # overrun verdict. A --serve job is never killed. cwd is / (Windows cannot delete a folder in use).
  set +e
  local dir="$1" nonce="$2" b="" a=1 r t0="" now pid="" w poll=5 iw="" ik="" ev=60 cwd="" sv="" why
  shift 2
  cd / 2>/dev/null || true
  read -r b < "$dir/budget" 2>/dev/null; b="${b%$'\r'}"; case "$b" in ''|*[!0-9]*) b=1800;; esac
  read -r pid < "$dir/pid" 2>/dev/null; pid="${pid%$'\r'}"
  read -r t0 < "$dir/start" 2>/dev/null; t0="${t0%$'\r'}"; case "$t0" in ''|*[!0-9]*) t0="$(date +%s)";; esac
  IFS="$POLARIS_TAB" read -r iw ik < "$dir/idle" 2>/dev/null; ik="${ik%$'\r'}"
  case "$iw" in ''|*[!0-9]*) iw=300;; esac; case "$ik" in ''|*[!0-9]*) ik=600;; esac
  IFS= read -r cwd < "$dir/cwd" 2>/dev/null; cwd="${cwd%$'\r'}"
  [ -f "$dir/serve" ] && sv=1
  r="$(cfg bg_retries 1)"; case "$r" in ''|*[!0-9]*) r=1;; esac
  [ "$b" -lt 10 ] && poll=1
  [ "$ik" -le 120 ] && { poll=1; ev=0; }
  _progress_reset "$dir" "$t0"
  while :; do
    [ -f "$dir/rc" ] && return 0
    w=""; read -r w < "$dir/watch" 2>/dev/null; [ "${w%$'\r'}" = "$nonce" ] || return 0
    now="$(date +%s)"
    printf '%s\n' "$now" > "$dir/wtick"
    why=""
    if [ -z "$sv" ]; then
      _progress_tick "$dir" "$pid" "$cwd" "$now" "$iw" "$ik" "$ev"
      if [ "$PROG_V" = kill ]; then why=idle
      elif [ $(( now - t0 )) -ge "$b" ]; then why=budget; fi
    fi
    if [ -n "$why" ]; then
      : > "$dir/killing"
      if [ -f "$dir/rc" ]; then rm -f "$dir/killing"; return 0; fi
      _bgwatch_kill "$pid" "$dir/stamp" "$dir/log"
      if [ "$why" = idle ]; then _progress_hung "$dir" "$ik" "$PROG_FLAT" "$now"
      else
        printf 'bg: budget %ss passed — killed the process tree (attempt %s)\n' "$b" "$a" >> "$dir/log"
        [ "$PROG_NS" -gt 0 ] && [ -z "$PROG_WA" ] && why=cap
      fi
      if [ "$why" = cap ]; then _bgwatch_over "$dir" "$b" "$a" cap; rm -f "$dir/killing"; return 0; fi
      if [ "$a" -gt "$r" ]; then
        if [ "$why" = idle ]; then _bgwatch_over "$dir" "$b" "$a" idle "$PROG_FLAT"; else _bgwatch_over "$dir" "$b" "$a"; fi
        rm -f "$dir/killing"; return 0
      fi
      a=$(( a + 1 )); printf '%s\n' "$a" > "$dir/attempt"
      t0="$(date +%s)"; printf '%s\n' "$t0" > "$dir/astart"
      _bgwatch_launch "$dir" "$@"; pid="$_BGW_PID"
      printf '%s\n' "$pid" > "$dir/pid"; _bgwatch_stamp "$pid" > "$dir/stamp"
      rm -f "$dir/killing"
      _progress_reset "$dir" "$t0"
    fi
    sleep "$poll"
  done
}

bgwatch_start() { # bgwatch_start <dir> [<cmd…>] — launch ONE detached watchdog for the job in <dir>
  # (its runner already started, pid and budget already written). The command rides along so a retry
  # re-runs exactly what bg_run ran. Writes watch (the nonce), attempt (1), wpid, and the start stamps
  # of both (stamp, wstamp) so no later kill reaches a process that took over a reused pid number.
  local dir="${1:-}" nonce p=""
  [ $# -gt 0 ] && shift
  [ -d "$dir" ] || return 0
  nonce="$$.$RANDOM.$RANDOM"
  printf '%s\n' "$nonce" > "$dir/watch"
  printf '1\n' > "$dir/attempt"
  read -r p 2>/dev/null < "$dir/pid" || true; _bgwatch_stamp "${p%$'\r'}" > "$dir/stamp"
  ( _bgwatch_loop "$dir" "$nonce" "$@" ) </dev/null >/dev/null 2>&1 &
  printf '%s\n' "$!" > "$dir/wpid"; _bgwatch_stamp "$!" > "$dir/wstamp"
  return 0
}

_bgwatch_gone() { # _bgwatch_gone <dir> <pid> — rc 0 only when the job is truly dead with no verdict:
  # no rc, the pid not alive, no kill in flight, and the pid file still names <pid> (a retry that has
  # just relaunched is running, not crashed). bg_wait and bg_status ask this instead of bg_alive alone.
  local p=""
  [ -f "$1/rc" ] && return 1
  bg_alive "$2" && return 1
  [ -f "$1/killing" ] && return 1
  read -r p 2>/dev/null < "$1/pid" || true
  [ "${p%$'\r'}" = "$2" ]
}

_bgwatch_said() { # _bgwatch_said <name> <dir> — rc 0 + the ONE timed-out line when <dir>/overrun
  # exists (the exit-4 verdict: budget, or the third field idle · cap); rc 1 and silent otherwise.
  local b="" a="" c="" y="" f="" w="" k="" p
  [ -f "$2/overrun" ] || return 1
  IFS="$POLARIS_TAB" read -r b a y f 2>/dev/null < "$2/overrun" || true
  IFS= read -r c 2>/dev/null < "$2/cmd" || true
  a="${a%$'\r'}"; y="${y%$'\r'}"; f="${f%$'\r'}"; c="${c%$'\r'}"
  p="· log: $2/log · park it: bash ops/polaris defer -m \"$1 hung\" -- $c"
  case "$y" in
    idle) IFS="$POLARIS_TAB" read -r w k 2>/dev/null < "$2/idle" || true
          printf '⛔ %s hung — no sign of work for %s (flat: %s), %s attempts %s\n' "$1" "$(bg_age "${k%$'\r'}")" "$f" "$a" "$p";;
    cap)  printf '⛔ %s ran past its %s cap while busy %s\n' "$1" "$(bg_age "$b")" "$p";;
    *)    printf '⛔ %s timed out — killed after %ss, %s attempts %s\n' "$1" "${b:-?}" "$a" "$p";;
  esac
  return 0
}

_bgwatch_join() { # _bgwatch_join <file> — a --steps file's command lines (non-blank, non-#) joined
  # with " && ": the job's cmd record, re-runnable as one line. No line → rc 1.
  [ -f "${1:-}" ] || { printf '⛔ bg run: --steps file not found: %s\n' "${1:-<none>}" >&2; return 1; }
  awk '{ sub(/\r$/, ""); l = $0; sub(/^[ \t]+/, "", l) } l == "" || l ~ /^#/ { next }
    { o = o (n++ ? " && " : "") l } END { if (!n) exit 1; print o }' "$1" \
    || { printf '⛔ bg run: --steps file has no command line: %s\n' "$1" >&2; return 1; }
}

_bgwatch_steps() { # _bgwatch_steps <file> — the --steps job body: each command line in order, ONE job,
  # stopping at the first red; that line's rc is the job's rc and the log names the line.
  local l i=0 r
  while IFS= read -r l || [ -n "$l" ]; do
    l="${l%$'\r'}"; l="${l#"${l%%[! 	]*}"}"
    case "$l" in ''|'#'*) continue;; esac
    i=$(( i + 1 ))
    printf 'bg: step %s — %s\n' "$i" "$l"
    bash -c "$l" </dev/null; r=$?
    if [ "$r" -ne 0 ]; then printf 'bg: step %s red (rc %s) — %s\n' "$i" "$r" "$l"; return "$r"; fi
  done < "$1"
  return 0
}

bgwatch_reap() { # bgwatch_reap [<name>] — `bg reap`: for every rc-less job of THIS cwd whose runner is
  # still alive and whose attempt is past its budget, do the watchdog's kill + overrun write — when the
  # watchdog is dead, or overdue by 15 s (stuck: a slept laptop). Inside the budget, the idle rule
  # (never-stall § 2.6): watchdog dead or its wtick over 180 s old, and no sign of work (prog/silent,
  # else the attempt's start) for the idle kill → the hung line + the idle verdict, never a retry. A
  # live watchdog owns its job; a --serve job is never reaped. One `reaped: <name>` line per job;
  # nothing to reap → silent, rc 0. A crashed job (dead runner) has nothing to kill: bare `bg reap`
  # leaves it rc 3; `bg reap <name>` closes it red (_bgwatch_crashed, kit-gaps.md § 3).
  local root="$PRIMARY/.polaris/bg" d n c me b s a p wp now="" t k m x f B='\'
  me="${PWD//"$B"//}"
  for d in "$root"/*/; do
    case "$d" in *.prev/) continue;; esac
    [ -e "$d" ] || break
    d="${d%/}"; n="${d##*/}"
    [ -z "${1:-}" ] || [ "$n" = "$1" ] || continue
    [ -f "$d/rc" ] || [ -f "$d/serve" ] && continue
    p=""; read -r p 2>/dev/null < "$d/pid" || true; p="${p%$'\r'}"
    if ! { bg_alive "$p" && _bgwatch_mine "$p" "$d/stamp"; }; then
      [ -n "${1:-}" ] && _bgwatch_crashed "$d" "$n"
      continue
    fi
    c=""; IFS= read -r c 2>/dev/null < "$d/cwd" || true; c="${c%$'\r'}"; c="${c//"$B"//}"
    _bgwatch_same "$c" "$me" || continue
    b=""; read -r b 2>/dev/null < "$d/budget" || true; b="${b%$'\r'}"
    case "$b" in ''|*[!0-9]*) c=""; IFS= read -r c 2>/dev/null < "$d/cmd" || true; b="$(bgwatch_budget "$n" "${c%$'\r'}")";; esac
    s=""; read -r s 2>/dev/null < "$d/astart" || read -r s 2>/dev/null < "$d/start" || true; s="${s%$'\r'}"
    case "$s" in ''|*[!0-9]*) continue;; esac
    a=""; read -r a 2>/dev/null < "$d/attempt" || true; a="${a%$'\r'}"; case "$a" in ''|*[!0-9]*) a=1;; esac
    [ -n "$now" ] || now="$(date +%s)"
    wp=""; read -r wp 2>/dev/null < "$d/wpid" || true; wp="${wp%$'\r'}"
    if [ $(( now - s )) -le "$b" ]; then
      t=""; read -r t 2>/dev/null < "$d/wtick" || true; t="${t%$'\r'}"; case "$t" in ''|*[!0-9]*) t="$now";; esac
      bg_alive "$wp" && [ $(( now - t )) -le 180 ] && continue
      k=""; IFS="$POLARIS_TAB" read -r x k 2>/dev/null < "$d/idle" || true; k="${k%$'\r'}"; case "$k" in ''|*[!0-9]*) k=600;; esac
      m="$s"
      for f in prog silent; do
        x=""; IFS="$POLARIS_TAB" read -r x t 2>/dev/null < "$d/$f" || true; x="${x%$'\r'}"
        case "$x" in ''|*[!0-9]*) ;; *) [ "$x" -gt "$m" ] && m="$x";; esac
      done
      [ $(( now - m )) -gt "$k" ] || continue
      f=""; IFS="$POLARIS_TAB" read -r x f 2>/dev/null < "$d/warn" || true; f="${f%$'\r'}"; f="${f:-watchdog lost}"
      printf 'reaped\n' > "$d/watch"; : > "$d/killing"
      _bgwatch_kill "$p" "$d/stamp" "$d/log"
      _progress_hung "$d" "$k" "$f" "$now"
      _bgwatch_over "$d" "$b" "$a" idle "$f"
    else
      if bg_alive "$wp" && [ $(( now - s )) -le $(( b + 15 )) ]; then continue; fi
      printf 'reaped\n' > "$d/watch"; : > "$d/killing"
      _bgwatch_kill "$p" "$d/stamp" "$d/log"
      printf 'bg: budget %ss passed — killed the process tree (attempt %s)\n' "$b" "$a" >> "$d/log"
      _bgwatch_over "$d" "$b" "$a"
    fi
    rm -f "$d/killing"
    printf 'reaped: %s\n' "$n"
  done
  return 0
}

_bgwatch_crashed() { # _bgwatch_crashed <dir> <name> — `bg reap <name>` on an rc-less, non-serve job whose
  # runner is already gone (kit-gaps.md § 3): when its watchdog is not alive either and its attempt
  # started over 10 s ago, write rc 1 + a log line and say so. Nothing is killed; the job's cwd is not
  # checked (a dead runner has no owner left to protect). Anything else → silent, nothing written.
  local d="$1" w="" s="" now
  read -r w 2>/dev/null < "$d/wpid" || true; w="${w%$'\r'}"
  bg_alive "$w" && return 0
  read -r s 2>/dev/null < "$d/astart" || read -r s 2>/dev/null < "$d/start" || true; s="${s%$'\r'}"
  case "$s" in ''|*[!0-9]*) return 0;; esac
  now="$(date +%s)"
  [ $(( now - s )) -gt 10 ] || return 0
  printf 'bg: runner gone with no verdict — closed as crashed by bg reap\n' >> "$d/log"
  printf '1\n' > "$d/rc"
  printf 'reaped: %s (crashed — runner gone, no verdict; closed red)\n' "$2"
  return 0
}

_bgwatch_same() { # _bgwatch_same <path> <path> — the same folder? `\` already folded to `/`; a leading
  # /<letter>/ reads as <letter>:/, and the compare ignores case (Windows spells one folder both ways).
  local x="$1" y="$2" m=0 k=1
  case "$x" in /[A-Za-z]/*) x="${x:1:1}:/${x:3}";; esac
  case "$y" in /[A-Za-z]/*) y="${y:1:1}:/${y:3}";; esac
  shopt -q nocasematch && m=1; shopt -s nocasematch
  case "$x" in "$y") k=0;; esac
  [ "$m" -eq 1 ] || shopt -u nocasematch
  return "$k"
}

_bgwatch_reaper() { # _bgwatch_reaper [--dry-run] — `polaris reap` (never-stall § 12.3): stops ONLY what
  # POLARIS started and marked, each whole tree through _bgwatch_kill, never by name, never this shell or
  # a caller of it: (1) a job of THIS repo (its dir's pid/wpid) — runner alive with no rc and its
  # watchdog gone, or either still alive a minute past the rc (a --serve job never); (2) a golden — its
  # POLARIS_GOLDEN_TAG=<name>-<epoch>-<n> older than any check deadline (1 h); (3) a dead lane — started
  # in (PWD) this repo's .polaris/wt/<ID> while card <ID> is not active. Only the top of each marked tree
  # is named. One `reaped: <why> (pid <p>)` line each, appended to .polaris/bg/reaped.tsv as
  # <epoch>\t<pid>\t<why>; --dry-run says `would reap:` and stops nothing. Nothing → silent, rc 0.
  local dry="" now me d n p w x e s v t id h="" sp="" L="" T="$POLARIS_TAB" N=$'\n' B='\' o="$PRIMARY/.polaris/bg"
  [ "${1:-}" = --dry-run ] && dry=1
  now="$(date +%s)"; _BGW_PS="$(ps -ef 2>/dev/null)"; export _BGW_PS
  me=" $(awk -v r="$$" 'BEGIN { n = split(ENVIRON["_BGW_PS"], a, "\n"); for (i = 2; i <= n; i++) { split(a[i], f, " "); pp[f[2]] = f[3] }
    while (r != "" && !(r in s)) { s[r] = 1; printf "%s ", r; r = pp[r] } }')"
  for d in "$o"/*/; do
    [ -e "$d" ] || break
    d="${d%/}"; n="${d##*/}"; [ -f "$d/serve" ] && continue
    e=""; read -r e 2>/dev/null < "$d/end" || true; e="${e%$'\r'}"; case "$e" in ''|*[!0-9]*) e="$now";; esac
    w=""; read -r w 2>/dev/null < "$d/wpid" || true; w="${w%$'\r'}"
    for x in pid wpid; do
      p=""; read -r p 2>/dev/null < "$d/$x" || true; p="${p%$'\r'}"
      bg_alive "$p" || continue
      t=stamp; [ "$x" = wpid ] && t=wstamp; _bgwatch_mine "$p" "$d/$t" || continue
      if [ -f "$d/rc" ]; then [ $(( now - e )) -gt 60 ] && L="$L$p${T}job $n: its $x still runs $(bg_age $(( now - e ))) after the job ended$N"
      elif [ "$x" = pid ] && ! bg_alive "$w"; then L="$L$p${T}job $n: running with no watchdog and no verdict$N"; fi
    done
  done
  sp="$PRIMARY$N/${PRIMARY:0:1}${PRIMARY:2}$N${PRIMARY:1:1}:${PRIMARY:2}"
  command -v cygpath >/dev/null 2>&1 && sp="$sp$N$(cygpath -u "$PRIMARY" 2>/dev/null)"
  if [ -d /proc/self ]; then
    for d in /proc/[0-9]*; do
      p="${d#/proc/}"
      while IFS= read -r -d '' v; do case "$v" in POLARIS_GOLDEN_TAG=*|PWD=*) h="$h$p$T$v$N";; esac; done 2>/dev/null < "$d/environ" || true
    done
  else h="$(ps eww -A -o pid= -o command= 2>/dev/null | awk '{ for (i = 2; i <= NF; i++) if ($i ~ /^(POLARIS_GOLDEN_TAG|PWD)=/) print $1 "\t" $i }')"; fi
  while IFS="$T" read -r p v; do
    case "$v" in
      POLARIS_GOLDEN_TAG=*) t="${v#*=}"; x="${t%-*}"; x="${x##*-}"
        case "$x" in ''|*[!0-9]*) ;; *) [ $(( now - x )) -gt 3600 ] && L="$L$p${T}golden ${t%%-[0-9]*} left behind $(bg_age $(( now - x ))) ago$N";; esac;;
      PWD=*) x="${v#PWD=}"; x="${x//"$B"//}/"; shopt -s nocasematch
        while IFS= read -r s; do case "$x" in "$s/.polaris/wt/"?*) id="${x:$(( ${#s} + 13 ))}"; id="${id%%/*}"
          task_file "$id" active >/dev/null || L="$L$p${T}lane $id: its card is not active$N"; break;; esac; done <<< "$sp"
        shopt -u nocasematch;;
    esac
  done <<< "$h"
  [ -n "$L" ] || return 0
  mkdir -p "$o"
  printf '%s' "$L" | awk -F "$T" -v me="$me" 'BEGIN { n = split(ENVIRON["_BGW_PS"], a, "\n"); for (i = 2; i <= n; i++) { split(a[i], f, " "); pp[f[2]] = f[3] } }
    !($1 in w) && index(me, " " $1 " ") == 0 { w[$1] = $2; o[++k] = $1 }
    END { for (i = 1; i <= k; i++) { p = o[i]; q = pp[p]; up = 0; split("", v)
      while (q != "" && !(q in v)) { v[q] = 1; if (q in w) up = 1; q = pp[q] }
      if (!up) print p "\t" w[p] } }' > "$o/.reap.$$"
  while IFS="$T" read -r p x; do
    if [ -n "$dry" ]; then printf 'would reap: %s (pid %s)\n' "$x" "$p"; continue; fi
    _bgwatch_kill "$p"
    printf '%s\t%s\t%s\n' "$now" "$p" "$x" >> "$o/reaped.tsv"
    printf 'reaped: %s (pid %s)\n' "$x" "$p"
  done < "$o/.reap.$$"
  rm -f "$o/.reap.$$"; unset _BGW_PS
  return 0
}
