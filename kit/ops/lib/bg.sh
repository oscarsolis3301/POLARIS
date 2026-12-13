# POLARIS lib/bg.sh — background job runner sourced by ops/polaris (the lib loader): detach a
# suite-length command past the harness's 600s tool cap, collect it in bounded chunks (ops/contracts/bg-jobs.md).

bg_resolve() { # bg_resolve <name> — validate the name grammar (bg-jobs.md: [A-Za-z0-9._-]+) and
  # echo the job's registry dir. ALWAYS under the PRIMARY checkout — one registry every session
  # and worktree sees. Existence is the CALLER's question: run creates, status/tail/wait require.
  local n="${1:-}"
  case "$n" in ''|*[!A-Za-z0-9._-]*) die "bad job name '${n:-<empty>}' — allowed: A-Z a-z 0-9 . _ -";; esac
  printf '%s/.polaris/bg/%s' "$PRIMARY" "$n"
}

bg_alive() { # bg_alive <pid> — is the pid a live process (kill -0)? NEVER a verdict by itself:
  # Windows reuses pids, so every caller checks the rc file FIRST — this only splits "running"
  # from "unknown" AFTER the rc file said nothing. Empty/garbage pid → not alive.
  local p="${1:-}"
  case "$p" in ''|*[!0-9]*) return 1;; esac
  kill -0 "$p" 2>/dev/null
}

bg_age() { # bg_age <seconds> — humanize a second count for one-line reports: 42s · 7m · 3h.
  local s="${1:-0}"
  case "$s" in ''|*[!0-9]*) s=0;; esac
  if [ "$s" -ge 3600 ]; then printf '%sh' "$(( s / 3600 ))"
  elif [ "$s" -ge 60 ]; then printf '%sm' "$(( s / 60 ))"
  else printf '%ss' "$s"; fi
}

bg_rotate() { # bg_rotate <name> — archive a job dir to its ONE .prev slot (bg-jobs.md v2:
  # rotation NEVER deletes). The .prev an earlier run left behind is moved aside into
  # .archive/<name>-<epoch> — a dot-dir, so every `*/` reader (bg status, sweep, the finish guard)
  # keeps ignoring it for free, and `sweep --fix` prunes it by age. No dir → silent rc 0. Windows
  # can hold the dir open while a runner still writes its log — die honestly.
  local root="$PRIMARY/.polaris/bg"
  local n="${1:-}"
  local now a an ae e x keep=$(( 7 * 86400 ))   # retention: 7 days, in code on purpose — no KEYS row (speed.md § 5)
  [ -d "$root/$n" ] || return 0; now="$(date +%s)"
  if [ -d "$root/$n.prev" ]; then
    mkdir -p "$root/.archive"
    mv "$root/$n.prev" "$root/.archive/$n-$now" 2>/dev/null || true
  fi
  mv "$root/$n" "$root/$n.prev" 2>/dev/null \
    || die "could not rotate '$n' to $n.prev — still running? bash ops/polaris bg status $n"
  # RETENTION (T-178): rotation alone grows .archive/, so it trims it — an archived run that FINISHED
  # over 7 days ago goes. Never a `<name>.prev` slot (conductor: each name keeps its last result),
  # never an entry without rc (live, killed, crashed) or a readable end, never a name's newest run.
  for a in "$root/.archive"/*/; do
    [ -e "$a" ] || break
    a="${a%/}"; an="${a##*/}"; ae="${an##*-}"; an="${an%-*}"
    case "$ae" in "${a##*/}"|''|*[!0-9]*) continue;; esac          # not a <name>-<epoch> we wrote
    [ -f "$a/rc" ] || continue; e=""; read -r e 2>/dev/null < "$a/end" || true; e="${e%$'\r'}"
    case "$e" in ''|*[!0-9]*) continue;; *) [ $(( now - e )) -gt "$keep" ] || continue;; esac
    if [ ! -d "$root/$an.prev" ]; then                              # newest unless a later archive exists
      for x in "$root/.archive/$an-"*/; do
        x="${x%/}"; x="${x##*/}"; [ "${x%-*}" = "$an" ] || { x=""; continue; }
        case "${x##*-}" in ''|*[!0-9]*) x="";; *) [ "${x##*-}" -gt "$ae" ] && break; x="";; esac
      done
      [ -n "$x" ] || continue
    fi
    rm -rf "$a"
  done
  return 0
}

bg_run() { # bg run <name> [--force] [--budget <s>] [--idle <s>] [--serve] [--steps <file>] [-- <cmd…>] — a detached
  # job (bg-jobs.md; --idle sets this job's no-progress kill, never-stall § 2.4; --serve marks a
  # long-lived service such as a dev server: no budget, never idle-killed, `serving` in status). A bare
  # SUITE-KEY name runs that CONVENTIONS value in the CALLER's cwd (a builder proves its own
  # worktree); `qa` ALWAYS runs in the PRIMARY, so its green stamps .polaris/suite-stamp and a
  # later `finish` rides the existing fast path — zero new code, that is the point. `--` runs an
  # arbitrary command under that name. The launch is the notify_fire idiom — a plain `( … ) &`
  # subshell, no nohup/setsid: MSYS children survive the parent tool call ending, and stdin is
  # /dev/null so nothing ever waits on a tty. Lock-free by design: no board, no events, no lock.
  local force="" budget="" steps="" idle="" serve="" name dir
  [ "${1:-}" = --serve ] && { serve=1; shift; }   # `bg run --serve <name> -- <cmd>` reads naturally too
  name="${1:-}"; [ $# -gt 0 ] && shift
  dir="$(bg_resolve "$name")"
  case "$name" in *.prev) die "'$name' — .prev is the rotation-slot suffix (bg-jobs.md), not a job name";; esac
  while [ $# -gt 0 ]; do
    case "$1" in
      --force) force=1; shift;;
      --budget) budget="${2:-}"; case "$budget" in ''|*[!0-9]*) die "bg run: --budget takes seconds, got '${budget}'";; esac; shift 2;;
      --idle)  idle="${2:-}"; case "$idle" in ''|0|*[!0-9]*) die "bg run: --idle takes seconds, got '${idle}'";; esac; shift 2;;
      --serve) serve=1; shift;;
      --steps) steps="${2:-}"; [ -n "$steps" ] || die "bg run: --steps takes a file"; shift 2;;
      --)      shift; break;;
      *)       die "bg run: unexpected '$1' — usage: bg run <name> [--force] [--budget <s>] [--idle <s>] [--serve] [--steps <file>] [-- <cmd…>]";;
    esac
  done
  [ -z "$serve" ] || [ -z "$budget$idle" ] || die "bg run: --serve has no budget and no idle kill — drop --budget/--idle"
  local cwd="$PWD" cmdline=""
  if [ -n "$steps" ]; then   # walk-away § 2.1: one job, one budget, stops at the first red line
    [ $# -eq 0 ] || die "bg run: --steps or -- <cmd…>, not both"
    cmdline="$(_bgwatch_join "$steps")" || exit 1; set -- _bgwatch_steps "$steps"
  elif [ $# -gt 0 ]; then
    cmdline="$*"
  else
    local val=""
    case "$name" in
      qa)  cwd="$PRIMARY"; cmdline="bash $SELF qa"; set -- bash "$SELF" qa;;
      test|test_fast|lint|typecheck|build|uat)
           val="$(cfg "$name" "")"
           [ -n "$val" ] || die "CONVENTIONS '${name}:' is empty — nothing to run (set it, or: bg run $name -- <cmd…>)"
           cmdline="$val"; set -- bash -c "$val";;
      *)   die "'$name' is not a suite key (test test_fast lint typecheck build uat · qa) — arbitrary commands: bg run $name -- <cmd…>";;
    esac
  fi
  local pid=""
  if [ -d "$dir" ]; then
    pid="$(cat "$dir/pid" 2>/dev/null | tr -d ' \r\n')"
    if [ ! -f "$dir/rc" ] && bg_alive "$pid"; then
      # OWNERSHIP = the job's cwd, never its pid (bg-jobs.md v2). Five sessions on one machine share
      # ONE registry, so a live same-name job started elsewhere belongs to somebody else: refuse it
      # WITH or WITHOUT --force, because --force kills a pid Windows may already have handed on.
      # Compare normalized (\ → /, case-folded) — the same dir reaches us spelled both ways. `qa`
      # records $PRIMARY on every session, so two `bg run qa` are same-cwd and hit the v1 refusal.
      local owner=""
      owner="$(cat "$dir/cwd" 2>/dev/null | tr -d ' \r\n')"
      if [ -n "$owner" ] \
         && [ "$(printf '%s' "$owner" | tr 'A-Z\\' 'a-z/')" != "$(printf '%s' "$cwd" | tr 'A-Z\\' 'a-z/')" ]; then
        die "job '$name' is RUNNING from another session (cwd $owner) — pick a distinct name (bg run $name-<ID>); --force never kills a foreign live job"
      fi
      [ -n "$force" ] || die "job '$name' is already RUNNING (pid $pid) — bash ops/polaris bg status $name · rerun anyway: bg run $name --force"
      # best-effort kill: the direct children first (ps: PID=$2 PPID=$3 on Git Bash), then the
      # runner — grandchildren may survive; the rotate below dies honestly if they hold the log.
      local kids=""
      kids="$(ps -ef 2>/dev/null | awk -v p="$pid" '$3 == p { print $2 }')" || true
      local k
      for k in $kids; do kill "$k" 2>/dev/null || true; done
      kill "$pid" 2>/dev/null || true
      local w=0
      while bg_alive "$pid" && [ "$w" -lt 20 ]; do sleep 0.2; w=$(( w + 1 )); done
      note "killed running '$name' (pid $pid) — --force"
    fi
    bg_rotate "$name"   # finished, crashed or just killed: the old run archives to <name>.prev
  fi
  mkdir -p "$dir"
  date +%s > "$dir/start"
  printf '%s\n' "$cmdline" > "$dir/cmd"
  printf '%s\n' "$cwd" > "$dir/cwd"
  printf '%s\n' "${CLAUDE_CODE_SESSION_ID:--}" > "$dir/sid"   # informational only — cwd is the ownership key (it also works in CI, where no sid exists)
  : > "$dir/log"
  _progress_idle "$dir" "$idle"
  if [ -n "$serve" ]; then : > "$dir/serve"   # a service has no budget: never killed by budget, idle or cap
  else printf '%s\n' "${budget:-$(bgwatch_budget "$name" "$cmdline")}" > "$dir/budget"; fi
  # pid semantics from birth (the T-064 lesson): spawn, write the pid, nothing in between — the
  # runner itself (rc written LAST, its EXISTENCE means "finished") is bgwatch.sh's _bgwatch_launch.
  _bgwatch_launch "$dir" "$@"
  pid="$_BGW_PID"
  printf '%s\n' "$pid" > "$dir/pid"
  bgwatch_start "$dir" "$@"   # ONE watchdog per job: past the budget it kills the tree (walk-away § 2.1)
  say "bg: '$name' started (pid $pid) — log: $dir/log · collect: bash ops/polaris bg wait $name"
}

bg_status() { # bg status [<name>] — rc-file-FIRST, then the pid, NEVER the reverse (bg-jobs.md):
  # rc exists → the job's verdict (content 0 → rc 0 green · else rc 1 red); no rc + pid alive →
  # rc 2 running; no rc + pid dead → rc 3 unknown (crashed — or a Windows pid was reused; bash
  # cannot tell which, only order around it, which is what rc-file-first does). Bare form: one
  # line per job dir (name · verdict · age); `.prev` dirs are rotation ARCHIVES, not live jobs —
  # addressable by explicit name, skipped in the listing and by sweep.
  local root="$PRIMARY/.polaris/bg"
  local now
  now="$(date +%s)"
  local name="${1:-}"
  if [ -z "$name" ]; then
    local d n v s r p any=""
    # builtins only, `.prev` first (T-178): a fork per folder cost seconds on a 150-folder registry
    for d in "$root"/*/; do
      case "$d" in *.prev/) continue;; esac
      [ -e "$d" ] || break
      n="${d%/}"; n="${n##*/}"; any=1; r=""; p=""; v="unknown"
      if [ -f "$d/rc" ]; then read -r r 2>/dev/null < "$d/rc" || true; v="red"; [ "${r%$'\r'}" = "0" ] && v="green"
      else read -r p 2>/dev/null < "$d/pid" || true; bg_alive "${p%$'\r'}" && { v="running"; [ -f "$d/serve" ] && v="serving"; }; fi
      s=""; read -r s 2>/dev/null < "$d/start" || true; s="${s%$'\r'}"
      case "$s" in ''|*[!0-9]*) s="$now";; esac
      printf '%s\t%s\t' "$n" "$v"; bg_age $(( now - s )); printf '\n'
    done
    [ -n "$any" ] || printf 'no background jobs\n'
    return 0
  fi
  local d
  d="$(bg_resolve "$name")"
  [ -d "$d" ] || die "no background job '$name' — bash ops/polaris bg status lists them"
  local p
  p="$(cat "$d/pid" 2>/dev/null | tr -d ' \r\n')"
  if [ -f "$d/rc" ]; then
    _bgwatch_said "$name" "$d" && return 4
    local r s e
    r="$(tr -d ' \r\n' < "$d/rc")"
    s="$(cat "$d/start" 2>/dev/null | tr -d ' \r\n')"
    e="$(cat "$d/end" 2>/dev/null | tr -d ' \r\n')"
    case "$s" in ''|*[!0-9]*) s="";; esac
    case "$e" in ''|*[!0-9]*) e="";; esac
    local dur="?"
    [ -n "$s" ] && [ -n "$e" ] && dur="$(bg_age $(( e - s )))"
    if [ "$r" = "0" ]; then
      say "'$name' green — rc 0 in $dur · log: $d/log"
      return 0
    fi
    printf '⛔ %s red — rc %s in %s · tail: bash ops/polaris bg tail %s\n' "$name" "$r" "$dur" "$name"
    return 1
  fi
  if ! _bgwatch_gone "$d" "$p"; then
    local s2 v=running
    s2="$(cat "$d/start" 2>/dev/null | tr -d ' \r\n')"
    case "$s2" in ''|*[!0-9]*) s2="$now";; esac
    [ -f "$d/serve" ] && v=serving
    printf '%s %s — pid %s · %s · collect: bash ops/polaris bg wait %s\n' "$name" "$v" "$p" "$(bg_age $(( now - s2 )))" "$name"
    return 2
  fi
  printf '%s unknown — no rc and pid %s is dead: crashed, or a Windows pid was reused · log: %s/log\n' "$name" "${p:-?}" "$d"
  return 3
}

bg_tail() { # bg tail <name> [-n N] — last N (default 20) log lines, read-only: bounded collection
  # for chunk-polling agents (never the whole log — a suite log runs long).
  local name="${1:-}"
  [ $# -gt 0 ] && shift
  local n=20
  if [ "${1:-}" = "-n" ]; then
    n="${2:-}"
    case "$n" in ''|*[!0-9]*) die "bg tail: -n takes a number, got '${n:-}'";; esac
  fi
  local d
  d="$(bg_resolve "$name")"
  [ -d "$d" ] || die "no background job '$name' — bash ops/polaris bg status lists them"
  tail -n "$n" "$d/log" 2>/dev/null || true
}

bg_wait() { # bg wait <name> [--max <s> | --done] — poll ~2s until the rc file exists; no flag waits
  # 540 s: the harness's 600 s tool cap less a 60 s margin, so one call collects a long job (faster-lanes
  # § 6; the caller gives the call the tool's longest timeout). POLARIS_BG_WAIT_MAX (digits only,
  # anything else ignored) replaces the 540 — for goldens, never a settings key.
  # Finished → last log lines + verdict, exit 0 green / 1 red (the verdict, never the raw job rc:
  # a job that exited 2 must stay distinguishable from "still running"). Expired → ONE resumable
  # line, exit 2, NEVER a question. Dead pid with no rc mid-wait → the unknown story, exit 3.
  local name="${1:-}"
  [ $# -gt 0 ] && shift
  local max=540   # --done: no cap — the job's budget bounds the wait (walk-away § 2.1); exit 4 = timed out
  case "${POLARIS_BG_WAIT_MAX:-}" in ''|*[!0-9]*) ;; *) max="$POLARIS_BG_WAIT_MAX";; esac
  case "${1:-}" in
    --done) max="";;
    --max)  max="${2:-}"; case "$max" in ''|*[!0-9]*) die "bg wait: --max takes seconds, got '${max:-}'";; esac;;
  esac
  local d
  d="$(bg_resolve "$name")"
  [ -d "$d" ] || die "no background job '$name' — bash ops/polaris bg status lists them"
  local waited=0
  local told=0
  local p=""
  while :; do
    if [ -f "$d/rc" ]; then
      _bgwatch_said "$name" "$d" && return 4
      local r s e
      r="$(tr -d ' \r\n' < "$d/rc")"
      s="$(cat "$d/start" 2>/dev/null | tr -d ' \r\n')"
      e="$(cat "$d/end" 2>/dev/null | tr -d ' \r\n')"
      case "$s" in ''|*[!0-9]*) s="";; esac
      case "$e" in ''|*[!0-9]*) e="";; esac
      local dur="?"
      [ -n "$s" ] && [ -n "$e" ] && dur="$(bg_age $(( e - s )))"
      bg_tail "$name"
      if [ "$r" = "0" ]; then
        _progress_long "$name" "$d"   # never-stall § 4.3: a green run over 100 s is remembered in long.tsv
        say "'$name' green — rc 0 in $dur"
        return 0
      fi
      printf '⛔ %s red — rc %s in %s · full log: %s/log\n' "$name" "$r" "$dur" "$d"
      return 1
    fi
    p="$(cat "$d/pid" 2>/dev/null | tr -d ' \r\n')"
    if _bgwatch_gone "$d" "$p"; then
      # the runner writes rc BEFORE exiting, so the [ ! -f ] re-check above closes the race —
      # a dead pid still without rc is a crash, or Windows reused the pid (rc-file-first honesty).
      printf '%s unknown — no rc and pid %s is dead: crashed, or a Windows pid was reused · log: %s/log\n' "$name" "${p:-?}" "$d"
      return 3
    fi
    if [ -n "$max" ] && [ "$waited" -ge "$max" ]; then
      printf 'still running — bash ops/polaris bg wait %s\n' "$name"
      return 2
    fi
    sleep 2
    waited=$(( waited + 2 ))
    if [ $(( waited - told )) -ge 30 ]; then
      note "waiting on '$name' — ${waited}s (pid ${p:-?})"
      told="$waited"
    fi
  done
}

cmd_bg() { # polaris bg <run|status|tail|wait> … — dispatch (bg-jobs.md). Workspace machinery,
  # like park: NEVER writes the board, EVENTS.ndjson, or any lock; the registry is per-job-dir,
  # so two jobs of DIFFERENT names cannot interact by construction.
  local sub="${1:-}"
  [ $# -gt 0 ] && shift
  case "$sub" in
    run)    bg_run "$@";;
    status) bg_status "${1:-}";;
    tail)   bg_tail "$@";;
    wait)   bg_wait "$@";;
    reap)   bgwatch_reap "${1:-}";;
    *)      die "usage: polaris bg run <name> [--force] [--budget <s>] [--idle <s>] [--serve] [--steps <file>] [-- <cmd…>] · bg status [<name>] · bg tail <name> [-n N] · bg wait <name> [--max <s> | --done] · bg reap [<name>]";;
  esac
}
