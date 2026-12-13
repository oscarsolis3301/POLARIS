# POLARIS lib/qa.sh — the closing checks, sourced by ops/polaris (the lib loader): qa and finish.
# Moved out of observe.sh unchanged (ops/contracts/minutes.md § 3).

_qa_key() { # PRIVATE to cmd_qa: _qa_key <key> <cmd> <selection|""> <n> <logfile> — runs ONE suite key
  # from the repo root in $PRIMARY and prints today's green/red lines for it; rc 1 = red. A selection
  # (scoped test) runs each selected command in order and the first red stops, naming that command.
  # review-gate amend-T-453 § 2: in clean mode (QA_ROOT set) every command runs in the clean copy and
  # each key prints its `check:` line (QA_CHK=1) just before the green/red line.
  local k="$1" c="$2" sel="$3" m="$4" log="$5" c2 r=0 root="${QA_ROOT:-$PRIMARY}"
  if [ -n "$sel" ]; then
    while IFS= read -r c2; do
      [ -z "$c2" ] && continue
      r=0; ( cd "$root" && bash -c "$c2" ) >"$log" 2>&1 || r=$?
      [ "$r" -eq 0 ] && continue
      _qa_chk "$k" "$r" "$log"
      printf '⛔ %s — RED: %s
' "$k" "$c2"
      tail -20 "$log" | sed 's/^/     /'
      return 1
    done <<EOF
$sel
EOF
    _qa_chk "$k" 0 "$log"
    say "$k — green (scoped: $m command(s))"
    return 0
  fi
  ( cd "$root" && bash -c "$c" ) >"$log" 2>&1 || r=$?
  _qa_chk "$k" "$r" "$log"
  if [ "$r" -eq 0 ]; then say "$k — green"; return 0; fi
  printf '⛔ %s — RED: %s
' "$k" "$c"
  tail -20 "$log" | sed 's/^/     /'
  return 1
}

_qa_chk() { # PRIVATE to _qa_key: _qa_chk <label> <rc> <log> — review-gate § 8.4's `check:` line, only
  # in clean mode (QA_CHK=1); silent otherwise, so qa without --clean prints exactly what it did.
  [ "${QA_CHK:-0}" = 1 ] || return 0
  printf 'check: %s — rc %s — %s\n' "$1" "$2" "$(_last_line "$3" 2>/dev/null)"
}

_qa_kill_tree() { # PRIVATE to _qa_sig: _qa_kill_tree <pid>… — TERM each pid and, first, every process
  # below it, read from ONE `ps` listing (`ps -A -o pid= -o ppid=`; Git Bash: `ps -e`, its first two
  # columns). Best effort: no listing → only the pids themselves.
  local all p kids
  all="$(ps -A -o pid= -o ppid= 2>/dev/null)" || all=""
  case "$all" in *[0-9]*) ;; *) all="$(ps -e 2>/dev/null | awk '$1 ~ /^[0-9]+$/ { print $1, $2 }')" || all="";; esac
  for p in "$@"; do
    case "$p" in ''|*[!0-9]*) continue;; esac
    kids="$(printf '%s\n' "$all" | awk -v p="$p" '$2 == p && $1 != p { print $1 }')"
    # shellcheck disable=SC2086 # pids, one per word
    [ -z "$kids" ] || _qa_kill_tree $kids
    kill "$p" 2>/dev/null || true
  done
  return 0
}

_qa_sig() { # PRIVATE to cmd_qa's traps (amend-T-453 § 8): _qa_sig <exit code> — stop the keys still
  # running side by side (and what they started), release qa's heavy slot, exit; the EXIT trap then
  # drops the clean copy. INT 130 · TERM 143 · HUP 129.
  trap - INT TERM HUP
  # shellcheck disable=SC2086 # pids, one per word
  [ -z "${_QA_PIDS:-}" ] || _qa_kill_tree $_QA_PIDS
  wait 2>/dev/null || true
  _heavy_off
  exit "$1"
}

_qa_clean_open() { # PRIVATE to cmd_qa (sets its locals qroot qclab qtraps): make the clean copy of
  # qsha (amend-T-453 § 2, § 5: one folder per run — the label plus this process and a random number,
  # so two runs never drop each other's copy), print the `suite:` line, arm the drop on every exit
  # path (EXIT, and INT/TERM/HUP → _qa_sig) after saving the traps it replaces, export
  # POLARIS_CLEAN_COPY. rc 1 = no copy.
  local d
  qclab="qa-${qlabel:-run}-$$-$RANDOM"; _QA_CLAB="$qclab"   # a global: the EXIT trap may run outside cmd_qa's frame
  qtraps="$(trap -p EXIT INT TERM HUP)"
  trap '[ -z "${_QA_CLAB:-}" ] || _clean_copy_drop "$_QA_CLAB" >/dev/null 2>&1' EXIT
  trap '_qa_sig 130' INT
  trap '_qa_sig 143' TERM
  trap '_qa_sig 129' HUP
  if ! d="$(_clean_copy_add "$qclab" "$qsha")"; then
    _qa_clean_close
    printf '⛔ suite — RED: no clean copy of %s could be made\n' "$qref"
    return 1
  fi
  qroot="$d"; QA_ROOT="$d"; QA_CHK=1
  POLARIS_CLEAN_COPY="$d"; export POLARIS_CLEAN_COPY
  printf 'suite: in a clean copy of %s at %.7s (tracked files only)\n' "$qref" "$qsha"
  return 0
}

_qa_clean_close() { # PRIVATE to cmd_qa: drop the clean copy (its ⚠ line, if any, is printed) and put
  # back the traps _qa_clean_open replaced. Safe to call twice.
  [ -n "$qclab" ] || return 0
  _clean_copy_drop "$qclab"
  trap - EXIT INT TERM HUP
  [ -z "$qtraps" ] || eval "$qtraps"
  qclab=""; _QA_CLAB=""; qtraps=""; QA_ROOT=""; QA_CHK=0
  unset POLARIS_CLEAN_COPY
  return 0
}

_qa_cfg_back() { # PRIVATE to cmd_qa (reads its locals qcfg qconv0 qsurf0): put the checkout's settings
  # back after the ref's were used for the suite (amend-T-453 § 6). Safe to call twice.
  [ -n "$qcfg" ] || return 0
  CONV="$qconv0"; SURFACES="$qsurf0"; _SURFACES_CACHED=""
  rm -rf "$qcfg"; qcfg=""
  return 0
}

_qa_drain() { # PRIVATE to cmd_qa (reads and sets its locals qpids qkeys qpd red sred_any): wait for
  # every key started side by side, each by its PID, then replay each key's own lines in the order it
  # was started (today's key order) — a red key keeps its own block, never interleaved.
  # Clean mode (amend-T-453 § 2, review-gate § 8.3): a red key that ran beside another one, unscoped,
  # is re-run ONCE alone; green alone counts green. The retry re-enters the heavy slot qa already holds
  # (HEAVY_SLOT cleared in its subshell, so its _heavy_off never releases qa's slot).
  local kk nk=0
  [ -n "$qpids" ] || return 0
  wait $qpids || true
  _QA_PIDS=""
  for kk in $qkeys; do nk=$((nk+1)); done
  for kk in $qkeys; do
    cat "$qpd/$kk.say" 2>/dev/null || true
    [ "$(cat "$qpd/$kk.rc" 2>/dev/null)" = 0 ] && continue
    if [ -n "${QA_ROOT:-}" ] && [ "$nk" -gt 1 ] && [ -f "$qpd/$kk.unscoped" ] \
       && ( HEAVY_SLOT=""; _proof_retry "$kk" "$QA_ROOT" "$(cfg "$kk" "")" ); then
      continue
    fi
    red=1; sred_any=1
  done
  qpids=""; qkeys=""
}

cmd_qa() { # qa [--force] [--full] — ONE answer to "is everything okay?": the full CONVENTIONS suite
  # (test/lint/typecheck/build, uat if set), then drift --strict, then doctor's env check. Runs EVERY
  # check even after a red — one pass paints the whole picture — and exits 1 if anything was
  # red. The Conductor runs it after integration (a subagent's "green" is never taken on
  # faith), the Integrator runs it before reporting, CI and humans run it whenever.
  # --force ignores the suite stamp (no skip, and on $BASE no baseline either ⇒ the whole suite);
  # --full runs test: verbatim even where test_select: would have scoped it (test-surfaces.md § 6).
  local red=0 ran=0 k c out skip=0 force=0 full=0 a
  local t0 t1 head stamped dirty
  local scope=full carry=0 sel="" csf="" np=0 m=0 why="" p sc bsha c2 sred=0 fflag=""
  # speed.md § 4: red is EVERYTHING; sred_any = a suite key went red; hred = a red that is neither a
  # suite key nor CRUFT-class. The stamp needs sred_any=0 AND hred=0 — the rc still reads red alone.
  local sred_any=0 hred=0
  # test-depth.md § v2.4: uiskip=1 at depth `ui`; qpar/qpd/qpids/qkeys drive the side-by-side keys.
  local uiskip=0 qpar=0 qpd="" qpids="" qkeys=""
  # test-depth.md § 4: depth_skip=1 ⇒ the whole suite loop never runs (none|look). ddepth/dwhy carry
  # whatever depth_for actually answered (any of the four words), empty when the gate never ran
  # (--force, --full, or an unbounded change set) — decision_log below fires only when non-empty.
  local depth_skip=0 ddepth="" dwhy="" dtf="" dcsf="" dline dbaseline dcur dsubj dsid df qf qplan qtaskid qpf dsecs
  # review-gate § 8.2 as amended by amend-T-453 § 2: --clean runs whatever qa decides to run in a clean
  # copy of <ref> (default $BASE); --label stamps the tested tree. qcl=1 ⇔ clean mode is on.
  local qcl=0 qclean=0 qref="" qlabel="" qsha="" qroot="" qclab="" qtraps="" qtree="" qsetup qskey qslog r=0
  local qcfg="" qconv0="" qsurf0=""
  local qu="usage: polaris qa [--force] [--full] [--clean [--ref <ref>] [--label <scope>]]"
  QA_ROOT=""; QA_CHK=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --force) force=1;;
      --full) full=1;;
      --clean) qclean=1;;
      --ref) [ $# -ge 2 ] && [ -n "$2" ] || die "$qu"; qref="$2"; shift;;
      --label) [ $# -ge 2 ] && [ -n "$2" ] || die "$qu"; qlabel="$2"; shift;;
    esac
    shift
  done
  [ "$force" -eq 1 ] && fflag="--force"   # a 0/1 counter, so ${force:+…} would always be true
  head="$(git -C "$PRIMARY" rev-parse HEAD 2>/dev/null || echo none)"
  if [ "$qclean" -eq 1 ] && [ "$(cfg proof_copy clean)" != inplace ]; then
    qcl=1; qref="${qref:-$BASE}"
    qsha="$(git -C "$PRIMARY" rev-parse -q --verify "$qref^{commit}" 2>/dev/null)" || die "qa: --ref $qref is not a commit"
    qtree="$(git -C "$PRIMARY" rev-parse -q --verify "$qsha^{tree}" 2>/dev/null)" || die "qa: --ref $qref is not a commit"
    # the change-size decisions read HEAD: on any other commit everything configured runs, as --full
    [ "$qsha" = "$head" ] || full=1
    # amend-T-453 § 6: every setting that decides what runs (the suite keys, test_select and the depth
    # globs, the test map, proof_setup/bootstrap) is read from <ref>'s own ops/CONVENTIONS.md and
    # ops/SURFACES.tsv, never from the checkout; put back before drift and doctor (_qa_cfg_back).
    qcfg="$(mktemp -d)"; qconv0="$CONV"; qsurf0="${SURFACES:-}"
    if git -C "$PRIMARY" cat-file -e "$qsha:ops/CONVENTIONS.md" 2>/dev/null \
       && git -C "$PRIMARY" show "$qsha:ops/CONVENTIONS.md" > "$qcfg/CONVENTIONS.md" 2>/dev/null; then
      CONV="$qcfg/CONVENTIONS.md"
    else
      note "qa: $qref has no ops/CONVENTIONS.md — its suite settings are read from the checkout"
    fi
    git -C "$PRIMARY" show "$qsha:ops/SURFACES.tsv" > "$qcfg/SURFACES.tsv" 2>/dev/null || : > "$qcfg/SURFACES.tsv"
    SURFACES="$qcfg/SURFACES.tsv"; _SURFACES_CACHED=""
  else
    qlabel=""   # --ref/--label mean nothing without a clean copy (proof_copy: inplace = 7.3.1)
  fi

  # SUITE STAMP. A green suite is a fact about a COMMIT, not about a moment: if HEAD has not moved
  # and the tree is clean, re-running it cannot learn anything new. Measured here: test: 805s and
  # the whole qa loop 1225s — and the old flow paid it TWICE per change, because the integrator
  # ran the full suite inside `land --express` and then the conductor ran `qa` as its finish line
  # over the identical tree. That duplicate was the single largest block of wall-clock in a run.
  # Deliberately conservative: any uncommitted change, any HEAD move, or --force re-runs everything.
  # drift and doctor below are seconds and always run, so the board is still audited every time.
  dirty="$(git -C "$PRIMARY" status --porcelain 2>/dev/null | head -1)"
  # clean mode: the copy holds the commit's tracked files only, so an uncommitted edit changes nothing
  # that runs — gdirty is what the skip and the change-size gates read (amend-T-453 § 2)
  local gdirty="$dirty" qwant="$head"
  [ "$qcl" -eq 0 ] || { gdirty=""; qwant="$qsha"; }
  if [ "$force" -eq 0 ] && [ -z "$gdirty" ] && [ -f "$PRIMARY/.polaris/suite-stamp" ]; then
    stamped="$(cut -d' ' -f1 < "$PRIMARY/.polaris/suite-stamp" 2>/dev/null || true)"
    [ -n "$stamped" ] && [ "$stamped" = "$qwant" ] && skip=1
  fi

  t0="$(date +%s)"
  out="$(mktemp)"
  if [ "$skip" -eq 1 ]; then
    sc="$(suite_stamp_scope "$PRIMARY/.polaris/suite-stamp" || true)"
    say "suite already green at $(printf '%.7s' "$qwant") — skipped, proven ${sc:-full} (qa --force re-runs it)"
  else
  # test-depth.md § 4: decide ONCE whether this change needs the suite at all, before the per-key
  # loop below. --force/--full and an unbounded change set (no proven baseline) never consult
  # depth_for — they mean "run everything", exactly as before. Bounded ⇒ depth_for's verdict:
  # none/look skip the WHOLE loop (no test/lint/typecheck/build/uat); scoped/full fall through to
  # the loop UNCHANGED — its own test_select scoping just below is a separate, finer decision about
  # the `test` key alone, and stays byte-identical to 6.8.0 either way. A dirty tree never consults
  # the gate either: depth_for sees only COMMITTED diffs, and the whole point of `dirty` up top is
  # that an uncommitted edit (a CONVENTIONS.md config change included) might be exactly what the
  # next suite run needs to see — qa's own stated philosophy ("any uncommitted change... re-runs
  # everything"), so the gate defers to it instead of reading a stale, HEAD-only "nothing changed".
  if [ "$force" -eq 0 ] && [ "$full" -eq 0 ] && [ -z "$gdirty" ]; then
    dcsf="$(mktemp)"
    if surface_change_set > "$dcsf"; then
      # task files: every `[<ID>]` subject since the baseline (SURFACE_BASELINE, else $BASE on a
      # branch), plus feat/<ID> when HEAD is on one — the same scan cmd_depth uses for its no-ID
      # case, resolved with task_file in any column; missing files ignored.
      dbaseline="${SURFACE_BASELINE:-}"
      dcur="$(git -C "$PRIMARY" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
      [ -n "$dbaseline" ] || { [ "$dcur" = "$BASE" ] || dbaseline="$BASE"; }
      dtf=""
      if [ -n "$dbaseline" ]; then
        while IFS= read -r dsubj; do
          [ -z "$dsubj" ] && continue
          case "$dsubj" in *'['*']') dsid="${dsubj##*[}"; dsid="${dsid%]}";; *) dsid="";; esac
          [ -n "$dsid" ] || continue
          df="$(task_file "$dsid" 2>/dev/null)" || continue
          case " $dtf " in *" $df "*) ;; *) dtf="${dtf:+$dtf }$df";; esac
        done <<EOF
$(git -C "$PRIMARY" log --format=%s "$dbaseline..HEAD" 2>/dev/null)
EOF
      fi
      case "$dcur" in
        feat/*) df="$(task_file "${dcur#feat/}" 2>/dev/null)" || df=""
                if [ -n "$df" ]; then case " $dtf " in *" $df "*) ;; *) dtf="${dtf:+$dtf }$df";; esac; fi ;;
      esac
      dline="$(depth_for $dtf < "$dcsf")"
      ddepth="${dline%%$POLARIS_TAB*}"; dwhy="${dline#*$POLARIS_TAB}"
    fi
  fi
  if [ "$ddepth" = none ] || [ "$ddepth" = look ]; then
    note "depth: $ddepth — $dwhy"
    scope="$ddepth"; depth_skip=1
  else
  [ -z "$ddepth" ] || depth_line_say "$ddepth" "$dwhy"
  # test-depth.md § v2.4: at `ui` only lint and typecheck run; test, build and uat are skipped, said once.
  if [ "$ddepth" = ui ]; then
    _ui_skip_say
    scope=ui; uiskip=1
  fi
  # qa_parallel (default on; anything but `off` ⇒ on): test, lint and typecheck start together, each in
  # ONE background subshell writing its printed lines, raw output and rc to its own temp files; they are
  # collected (_qa_drain) before build, then uat, run in line — and replayed in today's key order.
  # `off` ⇒ every key runs right here, one after another, exactly as before.
  qpar=1; [ "$(cfg qa_parallel on)" = off ] && qpar=0
  [ "$qpar" -eq 0 ] || qpd="$(mktemp -d)"
  # hour.md § 3: the suite run takes the machine's heavy slot ONCE, at its first real key, and lets
  # it go right after the last key is collected — no suite configured, no slot.
  local qheavy=""
  for k in test lint typecheck build uat; do
    c="$(cfg "$k" "")"
    [ -z "$c" ] && continue
    [ -n "$qheavy" ] || { _heavy_on "qa suite"; qheavy=1; }
    if [ "$uiskip" -eq 1 ]; then case "$k" in test|build|uat) continue;; esac; fi
    # build can write where tests read: everything started side by side is collected first
    case "$k" in build|uat) _qa_drain;; esac
    # change-sized.md § 5: at scoped depth the slow live tier is deferred, said once
    if [ "$k" = uat ] && [ "$ddepth" = scoped ]; then uat_deferred_say; continue; fi
    # test — change-scoped selection (test-surfaces.md § 6), and ONLY when test_select: is set:
    # which of the ops/SURFACES.tsv commands can this change break? The decision itself lives in
    # core.sh (surface_change_set + surface_select_cmd) and is shared with `land --express`, so the
    # two lanes cannot disagree. Unset ⇒ this block is never entered and the loop is 6.3, byte for
    # byte. Selection is all-or-nothing: one changed path without a row ⇒ the whole suite (D3).
    sel=""
    if [ "$k" = test ] && [ "$full" -eq 0 ] && [ -z "$gdirty" ] && { [ -n "$(cfg test_select "")" ] || [ "$(cfg test_related "")" != "-" ]; }; then
      csf="$(mktemp)"
      if surface_change_set $fflag > "$csf"; then
        if [ ! -s "$csf" ] && [ -z "$(cfg test_select "")" ]; then
          # a carry is a test_select feature: unset runs test: verbatim, exactly as 6.8.0 (T-209)
          :
        elif [ ! -s "$csf" ]; then
          # BOUNDED and EMPTY: only board files moved since an ancestor stamp — the batch-wave
          # finish case — so the baseline's verdict carries to HEAD: the whole loop is skipped and
          # HEAD is re-stamped below with the scope that was actually proven.
          if [ "${SURFACE_BOUND:-}" = run ]; then
            scope=none; carry=1
            note "nothing this run changed needs a suite"
            rm -f "$csf"; break
          fi
          bsha="${SURFACE_BASELINE:-$head}"; scope="${SURFACE_BASELINE_SCOPE:-full}"; carry=1
          say "suite already green at $(printf '%.7s' "$bsha") — only board files changed since; skipped, proven $scope (qa --force re-runs it)"
          rm -f "$csf"; break
        fi
        np="$(grep -c . "$csf" || true)"
        if sel="$(test_select_for "$csf")"; then
          m="$(printf '%s\n' "$sel" | grep -c . || true)"
          note "test — scoped to $m command(s): $np changed path(s) all mapped (qa --full runs test: verbatim)"
        else
          why="$sel"; sel=""
          case "$why" in
            'unmapped: '*) p="${why#unmapped: }"
                           case "$p" in
                             *' (+'*) why="${p%% (+*} has no ops/SURFACES.tsv row (+${p##* (+}";;
                             *)       why="$p has no ops/SURFACES.tsv row";;
                           esac;;
            'no rows')     why="ops/SURFACES.tsv has no rows";;
          esac
          # test_select unset: the related attempt alone failed — stay as quiet as before it existed
          if [ -n "$(cfg test_select "")" ]; then note "test — running the whole suite: $why"; fi
        fi
      else
        [ -z "$(cfg test_select "")" ] || note "test — running the whole suite: no proven baseline on $BASE (no stamp, --force, or a stamp that is not an ancestor)"
      fi
      rm -f "$csf"
    fi
    # amend-T-453 § 2: the clean copy is made at the first key that actually runs, then proof_setup
    # runs in it once (red → the check is red, label setup, and no key runs)
    if [ "$qcl" -eq 1 ] && [ -z "$qroot" ]; then
      if ! _qa_clean_open; then red=1; sred_any=1; ran=$((ran+1)); break; fi
      # amend-T-453 § 2: proof_setup, else the project's bootstrap: — run the way a builder's worktree
      # runs it (builder.sh: `( cd <dir> && bash -c "$bootstrap" )`), so a copy gets the same setup
      qsetup="$(cfg proof_setup "")"; qskey=proof_setup
      [ -n "$qsetup" ] || { qsetup="$(cfg bootstrap "")"; qskey=bootstrap; }
      if [ -n "$qsetup" ]; then
        qslog="$(mktemp)"; r=0
        ( cd "$qroot" && bash -c "$qsetup" ) >"$qslog" 2>&1 < /dev/null || r=$?
        printf 'check: setup — rc %s — %s\n' "$r" "$(_last_line "$qslog" 2>/dev/null)"
        if [ "$r" -ne 0 ]; then
          printf '⛔ setup — RED: %s: %s\n' "$qskey" "$qsetup"; tail -20 "$qslog" | sed 's/^/     /'
          rm -f "$qslog"; red=1; sred_any=1; ran=$((ran+1)); break
        fi
        rm -f "$qslog"
      fi
    fi
    ran=$((ran+1))
    [ -z "$sel" ] || scope=scoped
    if [ "$qpar" -eq 1 ] && { [ "$k" = test ] || [ "$k" = lint ] || [ "$k" = typecheck ]; }; then
      [ -n "$sel" ] || : > "$qpd/$k.unscoped"   # only an unscoped key is re-run alone (_qa_drain)
      ( r=0; _qa_key "$k" "$c" "$sel" "$m" "$qpd/$k.log" || r=1; echo "$r" > "$qpd/$k.rc" ) > "$qpd/$k.say" 2>&1 &
      qpids="$qpids $!"; qkeys="$qkeys $k"; _QA_PIDS="$qpids"   # _QA_PIDS: what _qa_sig stops
      continue
    fi
    _qa_key "$k" "$c" "$sel" "$m" "$out" || { red=1; sred_any=1; }
  done
  _qa_drain
  [ -z "$qheavy" ] || _heavy_off
  [ -z "$qpd" ] || rm -rf "$qpd"
  _qa_clean_close
  fi
  fi
  # amend-T-453 § 3-4: clean mode — depth none/look says so with the tree; --label ALWAYS records the
  # tree qa judged (rc 0: green, or nothing needed to run, or no suite configured · rc 1: red). A row
  # that cannot be written is red: no proof, no close.
  if [ "$qcl" -eq 1 ]; then
    [ "$depth_skip" -eq 0 ] || printf 'suite: nothing in this change needs a run (depth %s) — tree %.7s\n' "$ddepth" "$qtree"
    if [ -n "$qlabel" ]; then
      if ! _proof_stamp "$qlabel" "$qsha" "$sred_any" 2>/dev/null; then
        printf '⛔ tested — RED: the tested tree could not be recorded for %s (.polaris/proof/tested.tsv)\n' "$qlabel"
        red=1; hred=1
      elif [ "$sred_any" -eq 0 ]; then
        printf 'tested: tree %.7s recorded for %s\n' "$qtree" "$qlabel"
      fi
    fi
    _qa_cfg_back
  fi
  # T-031 (ops/contracts/verification-tiering.md): stamp how long the suite took — one line,
  # "<seconds> <epoch>", written only when ≥1 suite command actually ran. `land` reads it for
  # the slow-suite hint; purely advisory, never a gate, best-effort write.
  if [ "$ran" -ge 1 ]; then
    t1="$(date +%s)"
    mkdir -p "$PRIMARY/.polaris" 2>/dev/null || true
    printf '%s %s\n' "$((t1 - t0))" "$t1" > "$PRIMARY/.polaris/last-suite-seconds" 2>/dev/null || true
    # ACTIVATION NUDGE (test-surfaces.md v2 § 15): the moment a repo has just paid for the whole
    # suite — a minute or more, test: ran, nothing was scoped — and a map would have let it pay
    # less. Gated like doctor's line: a runner the scaffold can scope AND no rows, so a repo the
    # scaffold cannot help (this one) never hears it, and a mapped repo never hears it again.
    if [ "$scope" = full ] && [ -n "$(cfg test "")" ] && [ $((t1 - t0)) -ge 60 ] && ! surfaces_lines | grep -q .; then
      csf="$(mktemp)"
      git -C "$PRIMARY" ls-files > "$csf" 2>/dev/null || true
      surfaces_runner "$csf" >/dev/null 2>&1 \
        && note "test — ran the whole suite ($((t1 - t0))s). A surface map runs only what a change can break: ops/polaris surfaces --scaffold"
      rm -f "$csf"
    fi
  fi
  [ "$ran" -eq 0 ] && [ "$skip" -eq 0 ] && [ "$carry" -eq 0 ] && [ "$depth_skip" -eq 0 ] && [ "$uiskip" -eq 0 ] && note "no test/lint/typecheck/build/uat in CONVENTIONS.md — only board + env checked"
  # CRUFT (ops/contracts/worktree-liveness.md § v2): clear the provably-landed leftovers BEFORE
  # drift looks at them. This is qa's only mutation besides the stamp, and it is exactly the subset
  # of `sweep --fix` that is lossless by construction — a branch goes only when its commits are
  # already in $BASE under another sha, and never while a lane is still standing in its worktree.
  # The ORDER is the whole point: reported instead of cleared, it reds a run that has just paid for
  # a green suite, withholds the stamp, and hands the next `finish` the full ~12 minutes again for
  # a nit. `finish` inherits this through cmd_qa.
  cruft_clear
  [ "${CRUFT_CLEARED:-0}" -gt 0 ] && say "cruft — cleared $CRUFT_CLEARED branch(es)"
  # drift --strict exits the script on findings, so both sub-checks run in subshells.
  if ( cmd_drift --strict ) >"$out" 2>&1; then
    say "drift — board clean"
  else
    printf '⛔ drift — board hygiene findings:\n'
    grep '^⚠' "$out" | sed 's/^/     /' || true
    red=1
    # speed.md § 4: a finding whose text starts CRUFT (a leftover branch) is still red, but it says
    # nothing about the code the suite just proved, so it alone never withholds the stamp. Any other
    # finding is a hard red, and so is a red drift that printed no finding at all (it died on
    # something we cannot classify). MAP Deltas and LEARNED are advisory since minutes.md § 7.
    if ! grep -q '^⚠' "$out" || grep '^⚠' "$out" | grep -qv '^⚠ \[[0-9]*\] CRUFT'; then hred=1; fi
  fi
  # minutes.md § 7: the doc-overflow notes (MAP deltas, LEARNED bullets) are advice — drift never
  # counts them, so they can never red qa or withhold the stamp; qa only passes them on. The test-map
  # removals since the last finish too (no-dead-ends-amend-T-476 § 7): the close shows each one
  # before that finish's stamp moves past it.
  grep -E '^   advisory: (MAP|LEARNED|SURFACES REMOVED): ' "$out" || true
  if ( cmd_doctor ) >"$out" 2>&1; then
    say "doctor — env OK"
  else
    printf '⛔ doctor — RED:\n'
    tail -20 "$out" | sed 's/^/     /'
    red=1; hred=1
  fi
  rm -f "$out"
  # Stamp only a suite we actually RAN and that was fully green. Never stamp a skipped run (it
  # would just re-write the same sha) and never stamp a dirty tree — the stamp claims "this commit
  # is proven", and an uncommitted edit means the thing proven is not the thing on disk.
  # The stamp is decided BEFORE the red verdict (speed.md § 4): every suite key green and the only
  # other reds CRUFT-class ⇒ stamp, and qa STILL exits 1 below — so the next qa at this HEAD clears
  # the branches without paying the suite again. Any other red withholds it, exactly as before.
  # The AFTER reads are the parallel-wave half of that same claim: a sibling lane lands while the
  # suite is halfway through, HEAD moves under it, and a stamp keyed on the BEFORE sha would green
  # a later `finish` on code nobody has ever tested. So HEAD must be where it started AND the tree
  # must still be clean when the suite ends. Anything else withholds the stamp and says so — the
  # next qa simply runs the suite again, which is cheap next to blessing an untested commit.
  local head2 dirty2
  head2="$(git -C "$PRIMARY" rev-parse HEAD 2>/dev/null || echo none)"
  dirty2="$(git -C "$PRIMARY" status --porcelain 2>/dev/null | head -1)"
  # Stamp v3 (test-surfaces.md § 6): ONE line `<sha> <epoch> <scope>` — scoped iff the test key
  # ran a selection, full otherwise; a carried verdict re-stamps HEAD with the baseline's own scope.
  # Readers go through suite_stamp_scope (a 2-field pre-6.4 stamp reads as full).
  if { [ "$ran" -ge 1 ] || [ "$carry" -eq 1 ] || [ "$depth_skip" -eq 1 ] || [ "$uiskip" -eq 1 ]; } && [ "$head" != "none" ] && [ "$sred_any" -eq 0 ] && [ "$hred" -eq 0 ]; then
    # clean mode: what ran was the commit's tracked files, so dirt does not void it; the commit must be HEAD
    if [ "$qcl" -eq 1 ] && [ "$qsha" != "$head" ]; then
      :
    elif [ "$head2" = "$head" ] && { [ "$qcl" -eq 1 ] || { [ -z "$dirty" ] && [ -z "$dirty2" ]; }; }; then
      mkdir -p "$PRIMARY/.polaris" 2>/dev/null || true
      printf '%s %s %s\n' "$head" "$(date +%s)" "$scope" > "$PRIMARY/.polaris/suite-stamp" 2>/dev/null || true
      [ "$red" -eq 0 ] || note "suite stamp kept at $(printf '%.7s' "$head") — the only reds are leftover branches (CRUFT), so the next qa here skips the suite"
    else
      note "⚠ HEAD moved or the tree is not clean — stamp withheld, so the next qa re-runs the suite"
    fi
  fi
  # decision log (test-depth.md § 5): ONE row per qa that actually reached a depth verdict —
  # AFTER the run, so secs/rc are real; never when the gate didn't run (skip/force/full/unbounded).
  if [ -n "$ddepth" ]; then
    if [ -n "$dtf" ]; then
      qf="${dtf%% *}"
      qplan="$(fm_get plan "$qf" 2>/dev/null)"
      qtaskid="$(fm_get id "$qf" 2>/dev/null)"; [ -n "$qtaskid" ] || qtaskid="$(basename "$qf" .md)"
    else
      qplan=""; qtaskid=""
    fi
    if [ -z "$qplan" ]; then
      qpf="$(next_dir)/plan"
      [ -f "$qpf" ] && qplan="$(tr -d ' \r\n' < "$qpf" 2>/dev/null)"
    fi
    dsecs=$(( $(date +%s) - t0 ))
    set -f   # word-split the paths below on IFS, never glob-expand one that happens to contain * or ?
    decision_log test_depth "$qplan" "$qtaskid" "$ddepth" "$dwhy" "$dsecs" "$red" $([ -s "$dcsf" ] && head -20 "$dcsf")
    set +f
  fi
  [ -z "$dcsf" ] || rm -f "$dcsf"
  [ "$red" -eq 0 ] || die "qa: red — fix the ⛔ lines above before calling the work done"
  say "qa: all green"
}

_fin_landed_gate() { # PRIVATE to cmd_finish (safe-landing.md § 7, as corrected by v1.3 § J): every
  # task in done/ this run — plan: equal to the session's plan record, or all of done/ without one —
  # whose feat/<ID> still exists must have its files on $BASE. A task whose branch is gone is rc 2 to
  # landed_content_ok, nothing to prove, so the candidates are ONE for-each-ref, never a scan of
  # done/. A differing path is MISSING only when no commit on $BASE after the task's newest landed
  # [<ID>] commit touched it under another task's [<other ID>] (chain tasks share files, § C); no
  # landed commit on $BASE at all → every differing path is missing. One `⛔` line per task, counted
  # as pending in the caller's PEND, so qa and the cleanup below never run while one is red.
  # no-dead-ends-amend-T-475 § 3: the content is read through _landed_net (integrate.sh) — a risk: high
  # card is judged by the commit it LANDED from (its Landed-from: trailer), never by a branch tip that
  # moved after its review; its ⚠ note is not repeated here. With `finish --plan` (FIN_PSET), only the
  # plan set's cards are judged.
  local ref id seen=" " tf fplan="" fpf bad rc landed miss nl oifs
  nl='
'
  fpf="$(next_dir)/plan"
  [ -f "$fpf" ] && fplan="$(tr -d ' \r\n' < "$fpf" 2>/dev/null)"
  for ref in $(git -C "$PRIMARY" for-each-ref --format='%(refname)' refs/heads/feat/ refs/remotes/origin/feat/ 2>/dev/null); do
    id="${ref##*/feat/}"
    case "$seen" in *" $id "*) continue;; esac
    seen="$seen$id "
    tf="$BOARD/done/$id.md"
    [ -f "$tf" ] || continue
    if [ -n "${FIN_PSET:-}" ]; then
      _fin_in_set "$tf" || continue
    elif [ -n "$fplan" ] && [ "$(fm_get plan "$tf" 2>/dev/null)" != "$fplan" ]; then continue; fi
    _landed_net "$id" "$tf" >/dev/null 2>&1 || true
    rc="$_LN_RC"; bad="$_LN_BAD"
    [ "$rc" -eq 1 ] || continue
    landed="$(landed_sha "$id" || true)"
    miss="$bad"
    if [ -n "$landed" ]; then
      oifs="$IFS"; IFS="$nl"; set -f
      # shellcheck disable=SC2086 # one path per line, split on newlines only, globbing off
      set -- $bad
      IFS="$oifs"; set +f
      # ONE log over the differing paths: a path touched later by another task's commit was changed
      # on purpose after this one landed — superseded, not lost
      miss="$( { git -C "$PRIMARY" --literal-pathspecs -c core.quotepath=off log --format='%x01%s' --name-only "$landed..$BASE" -- "$@" 2>/dev/null
                 printf '\002\n%s\n' "$bad"; } | awk -v me="[$id]" '
        $0 == "\002" { p = 1; next }
        p == 1 { if ($0 != "" && !($0 in sup)) print; next }
        substr($0, 1, 1) == "\001" { s = substr($0, 2); o = 0
                  if (match(s, /\[[^][]*\]$/) && substr(s, RSTART) != me) o = 1; next }
        $0 != "" && o { sup[$0] = 1 }')"
    fi
    [ -n "$miss" ] || continue
    PEND=$((PEND+1))
    printf '⛔ %s is done but its files are not on %s: %s\n' "$id" "$BASE" \
      "$(printf '%s\n' "$miss" | awk 'NR <= 5 { printf "%s%s", (NR > 1 ? " " : ""), $0 } END { if (NR > 5) printf " +%d more", NR - 5 }')"
  done
  return 0
}

_finish_push() { # PRIVATE to cmd_finish: the run's ONE push (ops/contracts/hour.md § 2). Callers gate
  # it (publish: direct, a remote). ONE ls-remote read of origin's $BASE and sprint tags; ahead =
  # commits in $BASE that origin's $BASE lacks; a tag counts when origin lacks it (plain refspec) or
  # holds another sha (--force-with-lease=<tag>:<origin sha>). Nothing to send → silent rc 0. Else ONE
  # `git push --atomic`, under the heavy slot: green → the pinned line + base_push_clear, rc 0; red →
  # base_push_reject, rc 1. Sets FP_N (the commits still here) for the caller's red line. The board
  # ref is never part of it. No arrays, no fork per tag: one awk joins the two ref lists.
  local rl lt rb="" k=0 specs="" leases="" kind ref osha rc=0
  FP_N=0
  if ! rl="$(git -C "$PRIMARY" ls-remote origin "refs/heads/$BASE" 'refs/tags/sprint/*' 2>/dev/null)"; then
    # origin unreachable: count against the last known tracking ref (all of $BASE without one)
    if git -C "$PRIMARY" show-ref -q --verify "refs/remotes/origin/$BASE" 2>/dev/null; then
      FP_N=$(git -C "$PRIMARY" rev-list --count "origin/$BASE..$BASE" 2>/dev/null || echo 0)
    else
      FP_N=$(git -C "$PRIMARY" rev-list --count "$BASE" 2>/dev/null || echo 0)
    fi
    return 1
  fi
  lt="$(git -C "$PRIMARY" for-each-ref --format='%(objectname) %(refname)' 'refs/tags/sprint/' 2>/dev/null)"
  # origin's lines, a `--` separator, then ours: B <origin base sha> · N <new tag> · M <moved tag> <origin sha>
  lt="$(printf '%s\n--\n%s\n' "$rl" "$lt" | awk -v b="refs/heads/$BASE" '
    $0 == "--" { l = 1; next }
    NF < 2 || $2 ~ /\^\{\}$/ { next }
    !l { if ($2 == b) print "B", $1; else o[$2] = $1; next }
    { if (!($2 in o)) print "N", $2; else if (o[$2] != $1) print "M", $2, o[$2] }')"
  while read -r kind ref osha; do
    case "$kind" in
      B) rb="$ref";;
      N) k=$((k+1)); specs="$specs $ref";;
      M) k=$((k+1)); specs="$specs $ref"; leases="$leases --force-with-lease=$ref:$osha";;
    esac
  done <<EOF
$lt
EOF
  # amend-T-453 § 1: what goes is the TESTED commit by its id (<sha>:refs/heads/<base>), never the
  # branch name — a commit another session lands meanwhile stays here. No tested commit (proof_copy:
  # inplace) → the branch, as before. No force on the base, ever.
  local src="${1:-}"
  [ -n "$src" ] || src="refs/heads/$BASE"
  if [ -z "$rb" ]; then
    FP_N=$(git -C "$PRIMARY" rev-list --count "$src" 2>/dev/null || echo 0)
  elif git -C "$PRIMARY" cat-file -e "$rb^{commit}" 2>/dev/null; then
    FP_N=$(git -C "$PRIMARY" rev-list --count "$rb..$src" 2>/dev/null || echo 0)
  else
    FP_N=$(git -C "$PRIMARY" rev-list --count "$src" --not --remotes=origin 2>/dev/null || echo 0)
  fi
  [ "$FP_N" -gt 0 ] && specs="$src:refs/heads/$BASE$specs"
  [ -n "$specs" ] || return 0
  _heavy_on "finish push $BASE"
  # the heavy slot can take minutes: the base must still hold the tested tree once it is ours
  if ! _fin_same_tree; then _heavy_off; return 2; fi
  ( cd "$PRIMARY" && git push --atomic -q $leases origin $specs ) >/dev/null 2>&1 || rc=1
  _heavy_off
  if [ "$rc" -ne 0 ]; then base_push_reject; return 1; fi
  base_push_clear
  FIN_PUSHED=1   # no-dead-ends-amend-T-475 § 4: a later refusal says the push happened
  say "pushed: $FP_N commit(s) and $k tag(s) to origin in one push"
  return 0
}

_fin_tested_row() { # _fin_tested_row tree|commit — the tree (field 2) or commit (field 3) of the LAST rc-0
  # `finish` row of .polaris/proof/tested.tsv (review-gate § 8.2; scope matched whole). rc 1: none, or
  # not a full hex id — an unreadable record is no record.
  local f="$PRIMARY/.polaris/proof/tested.tsv" v n=2
  [ "${1:-}" = commit ] && n=3
  [ -f "$f" ] || return 1
  v="$(awk -F '\t' -v n="$n" '{ sub(/\r$/, "") } $1 == "finish" && $5 == "0" { v = $n } END { print v }' "$f" 2>/dev/null)" || return 1
  case "$v" in ''|*[!0-9a-f]*) return 1;; esac
  [ "${#v}" -eq 40 ] || [ "${#v}" -eq 64 ] || return 1
  printf '%s\n' "$v"
}

_fin_same_tree() { # _fin_same_tree — rc 0 when there is nothing to compare (fin_tt empty: proof_copy:
  # inplace) or refs/heads/$BASE's tree is still the tested tree fin_tt (cmd_finish's local); rc 1
  # otherwise, with FIN_NT = the tree now (amend-T-453 § 1). Read at every release point.
  FIN_NT=""
  [ -n "${fin_tt:-}" ] || return 0
  FIN_NT="$(git -C "$PRIMARY" rev-parse -q --verify "refs/heads/$BASE^{tree}" 2>/dev/null)" || FIN_NT=""
  [ "$FIN_NT" = "$fin_tt" ]
}

_fin_moved_die() { # _fin_moved_die — the refusal at a release point (amend-T-453 § 1): the finished
  # marker is taken back, rc 1. Nothing pushed yet → nothing was pushed or run; after this finish's own
  # push (FIN_PUSHED, no-dead-ends-amend-T-475 § 4) it says so — the push already happened.
  [ -z "${hsd:-}" ] || rm -f "$hsd/finished" 2>/dev/null || true
  if [ -n "${FIN_PUSHED:-}" ]; then
    die "finish: $BASE moved after its suite (tested tree $(printf '%.7s' "$fin_tt"), now $(printf '%.7s' "${FIN_NT:--}")) — the tested commit was pushed; no release step was run; bash ops/polaris finish"
  fi
  die "finish: $BASE moved after its suite (tested tree $(printf '%.7s' "$fin_tt"), now $(printf '%.7s' "${FIN_NT:--}")) — nothing was pushed or run; bash ops/polaris finish"
}

_fin_gated() { # _fin_gated <armed file> <armed epoch> — walk-away § 5.1: every HUMAN-GATED item of an
  # armed run, one line `<where><TAB><command or click><TAB><reason>`, deduped, in a fixed order:
  # deferred.tsv and denied.tsv rows since the armed epoch · each review/ or blocked/ card of the armed
  # plan(s) (every card when the armed file names none) with a risk: high merge (review/ only) or an
  # `ask` scope its files_owned hits and no approved: entry for it · the stalled marker, when written
  # since the epoch. <where> is `review:<ID>`, `blocked:<ID>` or `run`. ONE awk reads the cards (no
  # fork per card); approved_entries runs only for a card that wants a yes. Read-only; none → silent.
  local a="$1" e="$2" run="$PRIMARY/.polaris/run" sl="" x="" ln f id col pl rk ow want have sc rs kind pat rmsg st sr nl='
'
  { read -r x; IFS= read -r sl; } 2>/dev/null < "$a" || true; sl="${sl%$'\r'}"
  {
    [ -f "$run/deferred.tsv" ] && awk -F'\t' -v e="$e" '$1 + 0 >= e && $3 != "" { sub(/\r$/, "", $3)
      if ($3 == "-") { if ($2 != "") print "run\t" $2 "\ta question for you (defer --ask)" }
      else print "run\t" $3 "\t" ($2 == "" ? "deferred" : $2) }' "$run/deferred.tsv"
    # never-stall § 14.1: every recorded or failed release step of the armed plan(s) — the board file
    # steps/<slug>.tsv, `<n>\t<kind>\t<what>\t<cmd or ->\t<state>`, read directly (one awk, no steps.sh)
    set --
    for x in $sl; do case "$x" in *[!A-Za-z0-9._-]*) ;; *) [ -f "$BOARD/steps/$x.tsv" ] && set -- "$@" "$BOARD/steps/$x.tsv";; esac; done
    [ $# -eq 0 ] || awk -F'\t' '{ sub(/\r$/, "") } $1 ~ /^[0-9]+$/ {
        p = FILENAME; sub(/.*\//, "", p); sub(/\.tsv$/, "", p); st = $5; sub(/^[ \t]+/, "", st)
        if (st ~ /^recorded/) print "run\tbash ops/polaris approve --plan " p " -m \"why\"\tneeds you: release step " $1 " (" $2 "): " $3
        else if (st ~ /^failed/) { r = st; sub(/^failed:?[ \t]*/, "", r)
          print "run\tbash ops/polaris step run " p "\tneeds you: release step " $1 " (" $2 ") failed" (r == "" ? "" : " (rc " r ")") ": " $3 } }' "$@"
    # never-stall § 18.3: a denied row whose ts is in denied-acked.tsv was answered (approve --denied);
    # an unanswered one names that command, numbered by its line in denied.tsv
    set -- "$run/denied.tsv"; [ -f "$run/denied-acked.tsv" ] && set -- "$run/denied-acked.tsv" "$@"
    [ -f "$run/denied.tsv" ] && awk -F'\t' -v e="$e" -v ak="$run/denied-acked.tsv" '
      FILENAME == ak { sub(/\r$/, ""); if ($1 != "") a[$1] = 1; next }
      { sub(/\r$/, "") } $1 + 0 >= e && $3 != "" && !($1 in a) {
        print "run\tbash ops/polaris approve --denied " FNR " -m \"<the owner\047s words>\"\t" ($2 == "" ? "a tool" : $2) " was denied (" $3 ") — it needs a person" }' "$@"
    set --
    for f in "$BOARD/review/"*.md "$BOARD/blocked/"*.md; do [ -f "$f" ] && set -- "$@" "$f"; done
    if [ $# -gt 0 ]; then
      # the ask rules, read ONCE before the card loop (no fork per card)
      x="$(rules_lines | awk -F'	' '$2 == "ask"')"
      # one line per card: path TAB plan TAB risk TAB files_owned items joined by TAB
      while IFS="$POLARIS_TAB" read -r f pl rk ow; do
        [ -n "$f" ] || continue
        [ "$pl" = - ] && pl=""
        if [ -n "$sl" ]; then case " $sl " in *" ${pl:-/} "*) ;; *) continue;; esac; fi
        id="${f##*/}"; id="${id%.md}"; col="${f%/*}"; col="${col##*/}"; want=""
        [ "$col" = review ] && [ "$rk" = high ] && want="merge"
        while IFS="$POLARIS_TAB" read -r rs kind pat rmsg; do
          [ "$kind" = ask ] || continue
          while IFS= read -r pat; do
            [ -n "$pat" ] || continue
            if owned_match "$pat" "$rs"; then want="$want$nl$rs"; break; fi
          done <<EOF
$(printf '%s\n' "$ow" | tr '\t' '\n')
EOF
        done <<EOF
${ow:+$x}
EOF
        [ -n "$want" ] || continue
        have="$nl$(approved_entries "$f")$nl"
        while IFS= read -r sc; do
          [ -n "$sc" ] || continue
          case "$have" in *"$nl$sc|"*) continue;; esac
          # amend-T-453 § 6.11: since approve-once a plan's record covers its cards with nothing stamped
          # on them — the merge yes is already on record (plan_covers' own test; a held card never is)
          if [ "$sc" = merge ] && _plan_record_covers "$f" 2>/dev/null; then continue; fi
          if [ "$sc" = merge ]; then
            if [ -n "$pl" ]; then printf '%s:%s\tbash ops/polaris approve --plan %s -m "why"\t%s is risk: high — it lands only with your yes\n' "$col" "$id" "$pl" "$id"
            else printf '%s:%s\tbash ops/polaris land %s\t%s is risk: high — it lands only with your yes\n' "$col" "$id" "$id" "$id"; fi
          else
            printf '%s:%s\tbash ops/polaris approve %s %s -m "why"\t%s needs your yes for %s (an ask rule)\n' "$col" "$id" "$id" "$sc" "$id" "$sc"
          fi
        done <<EOF
$(printf '%s\n' "$want" | awk 'NF && !seen[$0]++')
EOF
      done <<EOF
$(_fin_cardrows "$@")
EOF
    fi
    if [ -f "$run/stalled" ]; then
      ln=""; IFS= read -r ln 2>/dev/null < "$run/stalled" || true; ln="${ln%$'\r'}"
      st="${ln%%$POLARIS_TAB*}"; sr="${ln#*$POLARIS_TAB}"; [ "$sr" != "$ln" ] || sr=""
      case "$st" in ''|*[!0-9]*) st=0;; esac
      [ "$st" -ge "$e" ] && printf 'run\tbash ops/polaris status\tthe run stalled%s — look, then delete .polaris/run/stalled\n' "${sr:+ ($sr)}"
    fi
  } | awk -F'\t' '!s[$2 FS $3]++'
  return 0
}

_fin_cardrows() { # _fin_cardrows [--held] <card>... — the ONE awk that reads cards for finish (no fork per
  # card). One line per card: path TAB plan TAB risk TAB files_owned items joined by TAB (_fin_gated);
  # --held (never-stall § 17.3): path TAB plan TAB risk TAB held TAB needs (`y` when it lists any).
  # "-" stands for an empty field (read folds empty TAB fields).
  local hm=""
  [ "${1:-}" = --held ] && { hm=1; shift; }
  awk -v hm="$hm" '
  function val(s) { sub(/[ \t]#.*$/, "", s); sub(/^[ \t]*/, "", s); sub(/[ \t\r]*$/, "", s); return s }
  function out(c) { if (c == "") return
    if (hm) print c "\t" (pl == "" ? "-" : pl) "\t" (rk == "" ? "-" : rk) "\t" (hd == "" ? "-" : hd) "\t" (nd == "" ? "-" : nd)
    else print c "\t" (pl == "" ? "-" : pl) "\t" (rk == "" ? "-" : rk) ow }   # "-": read folds empty TAB fields
  FNR == 1 { out(cur); cur = FILENAME; fs = 0; pl = ""; rk = ""; ow = ""; on = 0; hd = ""; nd = ""; non = 0 }
  /^---[\r]?$/ { fs++; next }
  fs != 1 { next }
  non && /^[ \t]*-[ \t]/ { nd = "y"; next }
  /^[A-Za-z_]/ { non = 0 }
  index($0, "held:") == 1 { hd = val(substr($0, 6)); on = 0; next }
  index($0, "needs:") == 1 { on = 0; s = val(substr($0, 7))
    if (s ~ /^\[.*\]$/) { s = substr(s, 2, length(s) - 2); gsub(/[ \t,]/, "", s); if (s != "") nd = "y" }
    else if (s != "") nd = "y"; else non = 1
    next }
  index($0, "plan:") == 1 { pl = val(substr($0, 6)); on = 0; next }
  index($0, "risk:") == 1 { rk = val(substr($0, 6)); on = 0; next }
  index($0, "files_owned:") == 1 {
    on = 1; s = val(substr($0, 13))
    if (s ~ /^\[.*\]$/) { s = substr(s, 2, length(s) - 2); n = split(s, P, ",")
      for (i = 1; i <= n; i++) { t = P[i]; sub(/^[ \t]*/, "", t); sub(/[ \t]*$/, "", t); if (t != "") ow = ow "\t" t }
      on = 0 }
    else if (s != "") { ow = ow "\t" s; on = 0 }
    next
  }
  on && /^[ \t]*-[ \t]/ { s = $0; sub(/[ \t]#.*$/, "", s); sub(/^[ \t]*-[ \t]*/, "", s); sub(/[ \t\r]*$/, "", s); if (s != "") ow = ow "\t" s; next }
  on && /^[A-Za-z_]/ { on = 0 }
  END { out(cur) }' "$@" 2>/dev/null
}

_fin_needs_you() { # never-stall § 17.3 — UNARMED finish: one line `<ID>\t<reason>\t<command>\t<plan or ->\t<held>` per review/
  # card that waits on the owner: plan_covers refuses it, or it is `held: yes` with no approved: entry.
  # Only a card that can wait on a yes (risk: high, held: yes, or a needs: list) is asked — plan_covers
  # and approved_entries never run for any other card. Read-only; none → silent.
  # [<_fin_aside rows>] (amend-T-453 § 4): a set-aside card in review/ ALWAYS gets a row — covered by its
  # plan or not — so it is named (its § 6 line) and never counted as waiting to land.
  local f pl rk hd nd id why sc as=" "
  as=" $(printf '%s\n' "${1:-}" | awk -F'\t' 'NF >= 2 { printf "%s ", $1 }')"
  set --
  for f in "$BOARD/review/"*.md; do [ -f "$f" ] || continue; _fin_in_set "$f" && set -- "$@" "$f"; done
  [ $# -gt 0 ] || return 0
  while IFS="$POLARIS_TAB" read -r f pl rk hd nd; do
    [ -n "$f" ] || continue
    id="${f##*/}"; id="${id%.md}"
    case "$as" in *" $id "*)
      printf '%s\tset aside by its review\tbash ops/polaris approve %s review -m "<their words>"\t%s\t%s\n' "$id" "$id" "$pl" "$hd"
      continue;; esac
    [ "$rk" = high ] || [ "$hd" = yes ] || [ "$nd" = y ] || continue
    if why="$(plan_covers "$f" 2>/dev/null)"; then
      [ "$hd" = yes ] || continue
      [ -z "$(approved_entries "$f")" ] || continue
      why="held: yes and no approval recorded"
    fi
    why="${why%%$'\n'*}"; [ -n "$why" ] || why="it waits for your yes"
    sc=merge
    case "$why" in "needs: "*) sc="${why#needs: }"; sc="need:${sc%% *}";; esac
    printf '%s\t%s\tbash ops/polaris approve %s %s -m "<the owner'"'"'s words>"\t%s\t%s\n' "$id" "$why" "$id" "$sc" "$pl" "$hd"
  done <<EOF
$(_fin_cardrows --held "$@")
EOF
  return 0
}

_fin_ny_lines() { # _fin_ny_lines <_fin_needs_you rows> — approve-once § 6: the cards of one plan share ONE
  # line and ONE `approve --plan` command, printed where the plan's first card stands; a held: yes card
  # and a card with no plan: keep today's per-card `needs you:` line. [<_fin_aside rows>] (review-gate § 6):
  # a set-aside card's per-card line is REPLACED by its review line (ID matched as a whole field).
  printf '%s\n' "$1" | _FA="${2:-}" awk -F'\t' -v q="'" '
    BEGIN { m = split(ENVIRON["_FA"], A, "\n")
      for (j = 1; j <= m; j++) { t = index(A[j], "\t"); if (t > 1) as[substr(A[j], 1, t - 1)] = substr(A[j], t + 1) } }
    NF < 3 { next }
    { n++; id[n] = $1; why[n] = $2; cmd[n] = $3; p = $4; if (p == "-" || $5 == "yes" || ($1 in as)) p = ""; pl[n] = p
      if (p != "") { c[p]++; l[p] = l[p] (c[p] > 1 ? ", " : "") $1 " (" $2 ")" } }
    END { for (i = 1; i <= n; i++) {
        p = pl[i]
        if (p == "" && (id[i] in as)) { print as[id[i]]; continue }
        if (p == "") { print "needs you: " id[i] " — " why[i] " — " cmd[i]; continue }
        if (done[p]++) continue
        print "⛔ needs you: plan " p " — " c[p] " card(s) set aside: " l[p] " — bash ops/polaris approve --plan " p " -m \"<the owner" q "s words>\"" } }'
}

_fin_run_plans() { # _fin_run_plans — review-gate § 13.2: one slug per line, every plan whose record is valid
  # (approve-once § 1: line 1 a well-formed `approved` row, its source word judged by the landing check
  # itself — _fin_rec_ok, one-decision-amend-T-483 § 2) AND was made or extended in THIS run: a row
  # bound to $CLAUDE_CODE_SESSION_ID (the approved row's <sid>, a session row, a card row's <sid>), or,
  # with no valid session id, the approved row or a session or card row dated today — a BEST GUESS
  # (amend-T-453 § 9): it can count another session's plan approved today and miss a run that crossed
  # midnight. Whole-field matches only, never a prefix; the sid and date reach awk through ENVIRON (no
  # -v escape processing). None → silent.
  local f s sid="${CLAUDE_CODE_SESSION_ID:-}" td
  case "$sid" in ''|*[!A-Za-z0-9_-]*) sid="";; esac
  td="$(date +%F)"
  for f in "$BOARD"/approvals/*.tsv; do
    [ -f "$f" ] || continue
    s="${f##*/}"; s="${s%.tsv}"
    case "$s" in ''|*[!A-Za-z0-9._-]*) continue;; esac
    _FS="$sid" _FD="$td" awk -F'\t' 'BEGIN { sid = ENVIRON["_FS"]; td = ENVIRON["_FD"]; bad = 0; ok = 0 }
      { sub(/\r$/, "") }
      NR == 1 { if (!($1 == "approved" && NF == 7 && $2 ~ /^[0-9]+$/ \
          && $3 ~ /^[a-z]+$/ && $4 ~ /^[A-Za-z0-9_-]+$/ \
          && $6 ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/)) { bad = 1; exit }
        if (sid != "" && $4 == sid) ok = 1
        if (sid == "" && $6 == td) ok = 1
        next }
      sid != "" && (($1 == "session" && $2 == sid) || ($1 == "card" && $3 == sid)) { ok = 1 }
      sid == "" && (($1 == "session" && $3 == td) || ($1 == "card" && $4 == td)) { ok = 1 }
      END { if (NR == 0 || bad) exit 1; exit !ok }' "$f" 2>/dev/null || continue
    _fin_rec_ok "$s" || continue   # the close never names a plan the landing check would not accept
    printf '%s\n' "$s"
  done
  return 0
}

_fin_covered() { # _fin_covered — approve-once § 6: `this run's yes covered:`, then _covers_list (pulse.sh)
  # for every plan of THIS run (§ 13.2, _fin_run_plans). None → no block and no heading.
  local s hd=""
  while IFS= read -r s; do
    [ -n "$s" ] || continue
    [ -n "$hd" ] || { printf "this run's yes covered:\n"; hd=1; }
    _covers_list "$s"
  done <<EOF
$(_fin_run_plans)
EOF
  return 0
}

_fin_rec_ask() { # _fin_rec_ask <slug> — one-decision-amend-T-483 § 2: rc 0 iff the LANDING CHECK's own
  # reader (_plan_record_covers, ownership.sh) accepts <slug>'s record. It is asked in a subshell whose
  # $BOARD is a throwaway folder holding a copy of the record plus one `card` row for a probe card, so
  # the question is the record's alone (line 1, its source word, no second approved row) and the real
  # record is never touched. The close then never calls a plan approved, or names it covered, when the
  # landing check would not, whichever source words that check accepts. No file, an unreadable or empty
  # one → rc 1 (the close says less, never more). Never fails under set -e.
  local s="${1:-}" f t rc=1
  f="$(_plan_record_path "$s" 2>/dev/null)" || return 1
  if [ ! -f "$f" ] || [ ! -r "$f" ] || [ ! -s "$f" ]; then return 1; fi
  t="$(mktemp -d 2>/dev/null)" || return 1
  if mkdir -p "$t/approvals" 2>/dev/null \
     && awk '{ print } END { print "card\tfin-probe\t-\t2000-01-01" }' "$f" > "$t/approvals/$s.tsv" 2>/dev/null \
     && printf -- '---\nid: fin-probe\nplan: %s\n---\n' "$s" > "$t/probe.md" 2>/dev/null \
     && ( BOARD="$t"; _plan_record_covers "$t/probe.md" ) >/dev/null 2>&1; then rc=0; fi
  rm -rf "$t" 2>/dev/null || true
  return "$rc"
}

_fin_rec_prime() { # _fin_rec_prime — no-dead-ends-amend-T-475 § 5: ask the landing check ONCE per finish for
  # every plan record on the board; FIN_REC = " <accepted slugs> ", FIN_REC_DONE=1. Called by cmd_finish
  # in its own shell, before any reader runs in a $(…) subshell, so every later _fin_rec_ok reads it.
  local f s
  FIN_REC=" "
  for f in "$BOARD"/approvals/*.tsv; do
    [ -f "$f" ] || continue
    s="${f##*/}"; s="${s%.tsv}"
    case "$s" in ''|*[!A-Za-z0-9._-]*) continue;; esac
    if _fin_rec_ask "$s"; then FIN_REC="$FIN_REC$s "; fi
  done
  FIN_REC_DONE=1
  return 0
}

_fin_rec_ok() { # _fin_rec_ok <slug> — the landing check's answer for <slug>'s record: the primed answer
  # (_fin_rec_prime) when there is one, else asked now.
  if [ "${FIN_REC_DONE:-}" = 1 ]; then
    case "$FIN_REC" in *" ${1:-} "*) return 0;; esac
    return 1
  fi
  _fin_rec_ask "${1:-}"
}

_fin_rec_uncovered() { # _fin_rec_uncovered <slug> — the IDs (space-separated, by ID) of the open cards of plan
  # <slug> (every column but done/) that have no `card` row in its record; none → nothing.
  local f id o=""
  case "${1:-}" in ''|*[!A-Za-z0-9._-]*) return 0;; esac
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    id="${f##*/}"; id="${id%.md}"
    case "$id" in *[!A-Za-z0-9._-]*) continue;; esac
    if ! _plan_record_lists "$1" card "$id"; then o="$o $id"; fi
  done <<EOF
$(_fin_plan_files "$1" backlog ready active review blocked)
EOF
  [ -n "$o" ] || return 0
  printf '%s\n' $o | LC_ALL=C sort -t- -k1,1 -k2,2n | tr '\n' ' ' | sed 's/ $//'
}

_fin_plan_files() { # _fin_plan_files <slug> <column>… — the card files of those columns whose frontmatter
  # `plan:` equals <slug> exactly (a trailing comment and blanks stripped, as fm_get reads it; never a
  # pattern, so `a.b` never matches `axb`). ONE awk over every file.
  local sl="$1" c g cols
  shift; cols="$*"; set --
  for c in $cols; do for g in "$BOARD/$c/"*.md; do if [ -f "$g" ]; then set -- "$@" "$g"; fi; done; done
  [ $# -gt 0 ] || return 0
  _FSL="$sl" awk 'BEGIN { sl = ENVIRON["_FSL"] }
    FNR == 1 { fs = 0; hit = 0 }
    /^---[\r]?$/ { fs++; next }
    fs == 1 && !hit && index($0, "plan:") == 1 { v = substr($0, 6); sub(/[ \t]#.*$/, "", v); sub(/^[ \t]*/, "", v)
      sub(/[ \t\r]*$/, "", v); if (v == sl) { print FILENAME; hit = 1 } }' "$@" 2>/dev/null || true
}

_fin_plan_known() { # _fin_plan_known <slug> — rc 0 when <slug> names a plan: a card of it in any column,
  # or an approval record (no-dead-ends-amend-T-475 § 1)
  [ -f "$BOARD/approvals/$1.tsv" ] && return 0
  [ -n "$(_fin_plan_files "$1" backlog ready active review blocked done | head -1)" ]
}

_fin_in_set() { # _fin_in_set <card file> — rc 0 when `finish --plan` is not given (FIN_PSET empty) or the
  # card's plan: is in the plan set (no-dead-ends § 9)
  local p
  [ -n "${FIN_PSET:-}" ] || return 0
  p="$(fm_get plan "$1" 2>/dev/null || true)"
  case "$p" in ''|*[!A-Za-z0-9._-]*) return 1;; esac
  case "$FIN_PSET" in *" $p "*) return 0;; esac
  return 1
}

_fin_other_plans() { # _fin_other_plans — no-dead-ends § 9: the slugs (sorted, space-separated) of open cards
  # (ready/, active/, review/, blocked/) whose plan is not in FIN_PSET; cards with no plan: are not a plan
  local f p o=" "
  for f in "$BOARD"/ready/*.md "$BOARD"/active/*.md "$BOARD"/review/*.md "$BOARD"/blocked/*.md; do
    [ -f "$f" ] || continue
    p="$(fm_get plan "$f" 2>/dev/null || true)"
    case "$p" in ''|*[!A-Za-z0-9._-]*) continue;; esac
    case "$FIN_PSET$o" in *" $p "*) continue;; esac
    o="$o$p "
  done
  [ "$o" != " " ] || return 0
  printf '%s\n' $o | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//'
}

_fin_pr_text() { # _fin_pr_text <P> — no-dead-ends § 9: rewrite .polaris/pr/<P>.md — `# <P>`, a blank line,
  # `## Cards`, then `- <ID> <title>` per card of the plan set in done/, or in review/ and landed on $BASE,
  # by ID. Only ids and titles from the board, control characters dropped. Best effort, never fails.
  local P="$1" f id t d="$PRIMARY/.polaris/pr" rows=""
  for f in "$BOARD"/done/*.md "$BOARD"/review/*.md; do
    [ -f "$f" ] || continue
    _fin_in_set "$f" || continue
    id="${f##*/}"; id="${id%.md}"
    case "$id" in ''|*[!A-Za-z0-9._-]*) continue;; esac
    case "$f" in */review/*) landed_sha "$id" >/dev/null 2>&1 || continue;; esac
    t="$(fm_get title "$f" 2>/dev/null || true)"; t="${t//[[:cntrl:]]/}"
    rows="$rows$id$POLARIS_TAB$t
"
  done
  # no-dead-ends-amend-T-475 § 8: the branch is the one base branch, so it also carries other plans' landed
  # work — the [<ID>] commits on $BASE that origin's $BASE lacks (all of $BASE without one), by plan
  local rng="refs/heads/$BASE" ids="" o=" " pl
  git -C "$PRIMARY" show-ref -q --verify "refs/remotes/origin/$BASE" 2>/dev/null && rng="refs/remotes/origin/$BASE..refs/heads/$BASE"
  ids="$(git -C "$PRIMARY" log --format='%s' $rng -- 2>/dev/null | sed -n 's/.*\[\([A-Za-z0-9._-]*\)\]$/\1/p')"
  for id in $ids; do
    f="$(task_file "$id" 2>/dev/null)" || continue
    [ -f "$f" ] || continue
    _fin_in_set "$f" && continue
    pl="$(fm_get plan "$f" 2>/dev/null || true)"
    case "$pl" in ''|*[!A-Za-z0-9._-]*) continue;; esac
    case "$o" in *" $pl "*) ;; *) o="$o$pl ";; esac
  done
  mkdir -p "$d" 2>/dev/null || return 0
  { printf '# %s\n\n## Cards\n' "$P"
    printf '%s' "$rows" | LC_ALL=C sort -t- -k1,1 -k2,2n | awk -F'\t' 'NF >= 1 && $1 != "" { print "- " $1 (NF > 1 && $2 != "" ? " " $2 : "") }'
    if [ "$o" != " " ]; then
      printf '\nThis branch also carries landed work of other plans: %s\n' "$(printf '%s\n' $o | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"
    fi
  } > "$d/$P.md" 2>/dev/null || true
  return 0
}

_fin_pr_gh() { # _fin_pr_gh <P> — no-dead-ends § 9: gh signed in and an open PR from ship/<P> → edit its
  # body from the PR text; any other answer, or any failed call → the fallback line. Never fails finish.
  local P="$1" st=""
  if command -v gh >/dev/null 2>&1 && ( cd "$PRIMARY" && gh auth status ) >/dev/null 2>&1; then
    st="$( cd "$PRIMARY" && gh pr view "ship/$P" --json state --jq .state 2>/dev/null )" || st=""
    if [ "$st" = OPEN ] && ( cd "$PRIMARY" && gh pr edit "ship/$P" --body-file ".polaris/pr/$P.md" ) >/dev/null 2>&1; then
      say "ship: PR text updated from .polaris/pr/$P.md"; return 0
    fi
  fi
  note "ship: PR text for this plan is in .polaris/pr/$P.md (gh could not update the PR)"
  return 0
}

_fin_clean_stale() { # _fin_clean_stale — no-dead-ends-amend-T-475 § 6: drop every leftover clean copy
  # .polaris/clean/qa-<label>-<pid>-<random> that is older than 120 minutes AND whose process is gone by
  # the kit's own liveness rule (_heavy_dead: `ps -W` on msys/cygwin, else kill -0). A young folder, a
  # live pid, or a name that does not parse, is kept: a close run by another runtime on the same folder
  # may not be visible from here, and the age rule (the heavy slot's) keeps its copy. Quiet, never fails.
  local d n r pid
  for d in "$PRIMARY"/.polaris/clean/qa-*; do
    [ -d "$d" ] || continue
    n="${d##*/}"; n="${n#qa-}"
    r="${n##*-}"; n="${n%-*}"; pid="${n##*-}"
    case "$r" in ''|*[!0-9]*) continue;; esac
    case "$pid" in ''|*[!0-9]*) continue;; esac
    [ "$n" != "$pid" ] || continue   # no label part: not a name qa writes
    [ -n "$(find "$d" -maxdepth 0 -mmin +120 2>/dev/null)" ] || continue
    _heavy_dead "$pid" || continue
    _clean_copy_drop "${d##*/}" >/dev/null 2>&1 || true
  done
  return 0
}

_fin_clean() { # _fin_clean <text> — the text with every control character dropped (an ESC or CR in a
  # hand-written decision file must not redraw a line of the close; amend-T-483 § 3). Builtins only.
  printf '%s' "${1//[[:cntrl:]]/}"
}

_fin_decisions() { # _fin_decisions — one-decision § 4 (finish) as amended by one-decision-amend-T-483, and § 6:
  # per OPEN decision (_dec_scan, pulse.sh: the one reader of § 1, file order) its `⛔ needs you:` line with
  # the FULL line the owner types (never a bare go: amend § 1); a decision opened in another session (known
  # only with a valid CLAUDE_CODE_SESSION_ID) names the re-open command instead, then says the answer line
  # comes after it; and its newest relay row. A plan decision whose record the landing check accepts
  # (_fin_rec_ok): one line, no ⛔. Then, in the kit's own repo only (kit/ops/VERSION), the parked owner
  # decision. Every printed field goes through _fin_clean. Read-only, rc 0; no decision file → no fork.
  local l id st e x kd sl sd q ks sid="${CLAUDE_CODE_SESSION_ID:-}" ty rl rw rv
  case "$sid" in ''|*[!A-Za-z0-9_-]*) sid="";; esac
  l="$(_dec_scan)"
  if [ -n "$l" ]; then
    while IFS="$POLARIS_TAB" read -r id st e x kd sl sd x q ks; do
      if [ "$st" != open ]; then continue; fi
      q="$(_fin_clean "$q")"
      if [ "$kd" = plan ]; then
        if _fin_rec_ok "$sl"; then
          # no-dead-ends-amend-T-475 § 5: the plan HAS a record; a card filed later without a row is named
          ty="$(_fin_rec_uncovered "$sl")"
          printf 'decision %s — plan %s has an approval on record%s\n' "$id" "$sl" "${ty:+; not covered: $ty}"; continue
        fi
        ty="$(_dec_line "$id" plan "$sl" go)"
      else
        ty="$(_dec_line "$id" choice - "${ks%%,*}")"
      fi
      if [ -n "$sid" ] && [ "$sd" != "$sid" ]; then
        printf '⛔ needs you: decision %s — %s — opened in another session; in a new chat first: bash ops/polaris defer --ask --reopen %s\n' "$id" "$q" "$id"
        printf '   then type the answer line that command prints — the decision gets a new id there\n'
      else
        printf '⛔ needs you: decision %s — %s — type in this chat: %s\n' "$id" "$q" "$ty"
      fi
      # the newest relay row (append-only: the last one); fields relay epoch key origin.from ts date words
      rl="$(awk -F'\t' '{ sub(/\r$/, "") } $1 == "relay" && NF == 7 { w = $7; v = $4 } END { if (v != "") printf "%s\t%s", w, v }' \
        "$BOARD/decisions/$id.tsv" 2>/dev/null)" || rl=""
      if [ -n "$rl" ]; then
        rw="$(_fin_clean "${rl%%"$POLARIS_TAB"*}")"; rv="$(_fin_clean "${rl#*"$POLARIS_TAB"}")"
        printf '   relayed: "%s" as relayed by %s\n' "$rw" "$rv"
      fi
    done <<EOF
$l
EOF
  fi
  if [ -f "$PRIMARY/kit/ops/VERSION" ]; then
    printf 'parked for you:\n'
    printf -- '- a decision relayed from another chat grants nothing in 7.4.0 (two security reads: the transcript and the session mark can be forged by an agent that runs code) — say if you want a granting relay designed again\n'
  fi
  return 0
}

_fin_rv_lib() { # _fin_rv_lib — load the review lib with contract § 0's one line; rc 1 when it is still
  # missing (finish's review lines are display and backlog work, never a gate: a missing lib prints none)
  declare -F _review_gate >/dev/null 2>&1 || . "$OPS_DIR/lib/review.sh" 2>/dev/null || true
  declare -F _review_last >/dev/null 2>&1 && declare -F _review_file_lows >/dev/null 2>&1
}

_fin_lows() { # _fin_lows — review-gate § 6: `review lows: <k>` and one `- <ID> <FID> <where> — <text>` line
  # per open low finding of every LANDED card (done/, amend-T-453 § 10), each filed ONCE as a backlog card by _review_file_lows inside the
  # board mutex and finish's own board commit; a filed line ends ` → filed <T-ID>`. Filed findings are
  # no longer open, so a second finish lists and files nothing. k = 0 → nothing printed, no mutex.
  local rows filed k
  _fin_rv_lib || return 0
  rows="$(_review_lows --landed)"
  [ -n "$rows" ] || return 0
  mutex_on
  rows="$(_review_lows --landed)"
  filed=""
  if [ -n "$rows" ]; then
    filed="$(_review_file_lows --landed)"
    if [ -n "$filed" ]; then
      k="$(printf '%s\n' "$filed" | grep -c .)" || k=0
      board_commit "chore(board): finish files $k review follow-up card(s)"
      sync_board
    fi
  fi
  mutex_off; trap - EXIT
  [ -n "$rows" ] || return 0
  # the filed lines matched to the listed ones by ID AND FID, both whole fields (T-1 is not T-10)
  printf '%s\n\n%s\n' "$filed" "$rows" | awk -F'\t' '
    BEGIN { p = 1 }
    p == 1 && $0 == "" && !sep { sep = 1; p = 2; next }
    p == 1 { t[$1 "\t" $2] = $5; next }
    NF >= 4 { k++; l[k] = "- " $1 " " $2 " " $3 " — " $4 (($1 "\t" $2) in t ? " → filed " t[$1 "\t" $2] : "") }
    END { if (k) { print "review lows: " k; for (i = 1; i <= k; i++) print l[i] } }'
}

_fin_withdrawals() { # _fin_withdrawals — every finding a review round of THIS run's plans (§ 13.2) took
  # back: `review withdrawals: <ID> <FID> <severity> — <why>`. A record whose card (any column, exact
  # file name) is of one of those plans is read through _review_last, the lib's one parser; a record it
  # cannot read says so (fail closed: `review withdrawals: <ID> review record unreadable — fail closed`),
  # never silence. Plans compared as whole words. None → silent.
  local plans p id tf pl f rn sev st where text
  _fin_rv_lib || return 0
  plans="$(_fin_run_plans)"
  [ -n "$plans" ] || return 0
  plans=" $(printf '%s\n' "$plans" | tr '\n' ' ')"
  for p in "$BOARD"/reviews/*.tsv; do
    [ -f "$p" ] || continue
    id="${p##*/}"; id="${id%.tsv}"
    _review_id_ok "$id" || continue
    tf=""
    for f in "$BOARD"/*/"$id.md"; do [ -f "$f" ] && { tf="$f"; break; }; done
    [ -n "$tf" ] || continue
    pl="$(fm_get plan "$tf" 2>/dev/null)" || pl=""
    [ -n "$pl" ] || continue
    case "$plans" in *" $pl "*) ;; *) continue;; esac
    if ! _review_last "$id"; then
      printf 'review withdrawals: %s review record unreadable — fail closed\n' "$id"; continue
    fi
    while IFS="$POLARIS_TAB" read -r f rn sev st where text; do
      case "$st" in "withdrawn "*) printf 'review withdrawals: %s %s %s — %s\n' "$id" "$f" "$sev" "${st#withdrawn }";; esac
    done <<EOT
$_RV_FIND
EOT
  done
  return 0
}

_fin_aside() { # _fin_aside — review-gate § 6: `<ID><TAB><line>` per set-aside card (_review_aside), the line
  # that REPLACES approve-once's held-card line for it in the needs-you block. Each open blocking finding
  # as `<FID> <severity> <where>`, `; `-joined, read back through _review_last. None → silent.
  local id n rest f rn sev st where text lst k
  _fin_rv_lib || return 0
  declare -F _review_aside >/dev/null 2>&1 || return 0
  while IFS="$POLARIS_TAB" read -r id n rest; do
    [ -n "$id" ] || continue
    _review_last "$id" || continue
    lst=""; k=0
    while IFS="$POLARIS_TAB" read -r f rn sev st where text; do
      [ -n "$f" ] && [ "$st" = open ] && [ "$sev" != low ] || continue
      k=$((k+1)); lst="${lst:+$lst; }$f $sev $where"
    done <<EOT
$_RV_FIND
EOT
    printf '%s\t⛔ needs you: %s set aside by its review after %s rounds — %s finding(s) open: %s — read: bash ops/polaris audit %s --review --show · to land it anyway: bash ops/polaris approve %s review -m "<their words>"\n' \
      "$id" "$id" "$n" "$k" "$lst" "$id" "$id"
  done <<EOF
$(_review_aside)
EOF
  return 0
}

_fin_runline() { # _fin_runline <armed epoch> — walk-away § 5.2: the ONE `run:` line an armed run ends
  # on. total = now − the armed epoch; checks = every finished bg job started since the epoch (live
  # dirs, .prev slots, .archive/), end − start, plus decisions.ndjson test_depth/finish rows since the
  # epoch that fall outside every such job (an in-process qa or express land); waiting = what the job
  # logs say they waited (the lease's last `waited <n>s` per log + every `heavy: waited <n>m`);
  # timeouts = the jobs with an overrun file. Durations in bg_age words. Read-only, never fails.
  local e="$1" now d s en chk=0 to=0 q=0 w="" dq=0
  now="$(date +%s)"; case "$e" in ''|*[!0-9]*) e="$now";; esac
  set --
  for d in "$PRIMARY"/.polaris/bg/*/ "$PRIMARY"/.polaris/bg/.archive/*/; do
    [ -d "$d" ] || continue
    s=""; read -r s 2>/dev/null < "$d/start" || true; s="${s%$'\r'}"
    case "$s" in ''|*[!0-9]*) continue;; esac
    [ "$s" -ge "$e" ] || continue
    [ -f "$d/overrun" ] && to=$(( to + 1 ))
    [ -f "$d/log" ] && set -- "$@" "$d/log"
    [ -f "$d/rc" ] || continue
    en=""; read -r en 2>/dev/null < "$d/end" || true; en="${en%$'\r'}"
    case "$en" in ''|*[!0-9]*) continue;; esac
    [ "$en" -ge "$s" ] && { chk=$(( chk + en - s )); w="$w $s:$en"; }
  done
  if [ $# -gt 0 ]; then
    q="$(awk 'FNR == 1 { q += m; m = 0 }
      { if (match($0, /waited [0-9]+s/)) { v = substr($0, RSTART + 7, RLENGTH - 8) + 0; if (v > m) m = v }
        if (match($0, /heavy: waited [0-9]+m/)) q += substr($0, RSTART + 14, RLENGTH - 15) * 60 }
      END { q += m; print q + 0 }' "$@" 2>/dev/null)" || q=0
    case "$q" in ''|*[!0-9]*) q=0;; esac
  fi
  if [ -s "$PRIMARY/.polaris/decisions.ndjson" ]; then
    dq="$(awk -v e="$e" -v w="$w" '
      function num(k,   m) { m = ""; if (match($0, "\"" k "\":[0-9]+")) { m = substr($0, RSTART, RLENGTH); sub("\"" k "\":", "", m) } return m + 0 }
      BEGIN { n = split(w, W, " ") }
      index($0, "\"kind\":\"test_depth\"") || index($0, "\"kind\":\"finish\"") {
        t = num("ts"); if (t < e) next
        for (i = 1; i <= n; i++) { split(W[i], b, ":"); if (t >= b[1] + 0 && t <= b[2] + 0) next }
        o += num("secs")
      }
      END { print o + 0 }' "$PRIMARY/.polaris/decisions.ndjson" 2>/dev/null)" || dq=0
    case "$dq" in ''|*[!0-9]*) dq=0;; esac
    chk=$(( chk + dq ))
  fi
  printf 'run: %s - %s in checks, %s waiting, %s timeouts\n' "$(bg_age $(( now - e )))" "$(bg_age "$chk")" "$(bg_age "$q")" "$to"
}

_fin_parked() { # _fin_parked <gated lines> <armed epoch> — walk-away § 5.1: the `finish: parked` ending.
  # The frozen token, ≤ 5 `⛔ waiting on you:` lines (more → one `… and <m> more` note), <sid>.parked
  # (the token and EVERY line — the file the `… more` note points at; sid = CLAUDE_CODE_SESSION_ID, else CLAUDE_SESSION_ID, else `unknown`),
  # `notify-gate parked` once per parked state (the file's first write), every armed file removed,
  # then the run: line. The caller exits 1 (run-finish.md v3 stands).
  local g="$1" e="$2" n m run="$PRIMARY/.polaris/run" sid pk body
  sid="${CLAUDE_CODE_SESSION_ID:-${CLAUDE_SESSION_ID:-unknown}}"
  n="$(printf '%s\n' "$g" | grep -c .)" || n=0
  body="$(printf '%s\n' "$g" | awk -F'\t' 'NF >= 3 && ++k <= 5 { print "⛔ waiting on you: " $2 " - " $3 }')"
  printf '⛔ finish: parked - %s waiting on you\n%s\n' "$n" "$body"
  m=$(( n - 5 )); [ "$m" -gt 0 ] && note "… and $m more — .polaris/run/"
  pk="$run/$sid.parked"
  mkdir -p "$run" 2>/dev/null || true
  m=0; [ -f "$pk" ] || m=1
  { printf 'finish: parked - %s waiting on you\n' "$n"
    printf '%s\n' "$g" | awk -F'\t' 'NF >= 3 { print "⛔ waiting on you: " $2 " - " $3 }'; } > "$pk" 2>/dev/null || true
  [ "$m" -eq 0 ] || ( cmd_notify_gate parked ) >/dev/null 2>&1 || true
  rm -f "$run"/*.armed 2>/dev/null || true
  _fin_runline "$e"
}

_fin_orphan() { # _fin_orphan <job dir> <pid> — never-stall § 16.6: rc 0 after closing an orphaned record.
  # A job dir with no rc whose pid is gone (no kill in flight) and whose log has not moved for longer
  # than its budget is a record nobody will ever finish — on 2026-11-30 one read "running" for 1,047
  # min and blocked finish for a day. Close it as the watchdog would have: a line in the log, then
  # rc 125 (written LAST — its existence means finished). A service (`serve`) has no budget and is
  # never closed here; no log is no proof of age, so that record stays a pending line.
  local d="${1%/}" p="${2:-}" b="" m
  [ -f "$d/rc" ] && return 1
  [ -f "$d/serve" ] && return 1
  [ -f "$d/killing" ] && return 1
  [ -f "$d/log" ] || return 1
  case "$p" in ''|*[!0-9]*) ;; *) kill -0 "$p" 2>/dev/null && return 1;; esac
  read -r b 2>/dev/null < "$d/budget" || true; b="${b%$'\r'}"
  case "$b" in ''|*[!0-9]*) b=1800;; esac
  m=$(( (b + 59) / 60 ))
  [ -n "$(find "$d/log" -mmin +"$m" 2>/dev/null)" ] || return 1
  printf 'orphaned: closed by finish\n' >> "$d/log" 2>/dev/null || return 1
  printf '125\n' > "$d/rc" 2>/dev/null || return 1
  note "closed orphaned background job ${d##*/} — its pid is gone and its log is older than its budget (rc 125)"
  return 0
}

_fin_own_job() { # _fin_own_job <job dir> — never-stall § 15.4: is this job the one running THIS finish?
  # `bg run <name> -- polaris finish` leaves its own dir with no rc while finish walks the registry, so
  # finish used to refuse itself ("still running — collect it"). Yes when the job's name is
  # $POLARIS_BG_JOB (when bg run exports it) or its recorded pid is an ancestor of this process. The
  # walk reads parents with builtins (/proc/<p>/ppid on Git Bash, /proc/<p>/stat on Linux) and falls
  # back to ONE `ps -o ppid=` per hop elsewhere; at most 32 hops, and only for a job with no rc.
  local d="${1%/}" n jp p q i=0 st
  n="${d##*/}"
  [ -n "${POLARIS_BG_JOB:-}" ] && [ "$n" = "$POLARIS_BG_JOB" ] && return 0
  jp=""; read -r jp 2>/dev/null < "$d/pid" || true; jp="${jp%$'\r'}"; jp="${jp// /}"
  case "$jp" in ''|*[!0-9]*) return 1;; esac
  p="$$"
  while [ "$i" -lt 32 ]; do
    case "$p" in ''|0|1|*[!0-9]*) return 1;; esac
    [ "$p" = "$jp" ] && return 0
    q=""
    if [ -r "/proc/$p/ppid" ]; then read -r q 2>/dev/null < "/proc/$p/ppid" || q=""
    elif [ -r "/proc/$p/stat" ]; then
      st=""; read -r st 2>/dev/null < "/proc/$p/stat" || st=""
      st="${st##*) }"; st="${st#* }"; q="${st%% *}"
    else q="$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' \r\n')"
    fi
    [ "$q" = "$p" ] && return 1
    p="$q"; i=$(( i + 1 ))
  done
  return 1
}

cmd_finish() { # finish [--force] — is the RUN over? (ops/contracts/run-finish.md). The mechanical
  # half of CONDUCTOR.md's "the run is over ONLY when" list, in ONE call: nothing building, nothing
  # waiting to land, ready/ drained per drain:, no unmerged integrate/<date>, no orphan lock, clean
  # tree on <base>, qa green. It knows NOTHING about EVOLVE's proposals or the close report — those
  # are the role's, and they come FIRST.
  #   rc 0 → the run is COMPLETE. This is the ONLY thing that licenses the `# 🎉 Complete!` H1 in an
  #          agent's reply (a command can never print it: terminals do not render markdown, which is
  #          exactly why the signal lives in the REPLY and the verdict lives here). The notify: done
  #          hook fires too, exactly ONCE per finished state — .polaris/finish-stamp, keyed on the
  #          base tip sha, so it self-clears the moment the next run lands a commit.
  #   rc 1 → something is pending, each named on its own `⛔ pending:` line. No H1, no confetti.
  # `caveat:` lines are NEVER gates. They are things the closing message MUST mention — blocked
  # tasks, work parked under drain: plan, cruft — because rc 0 means "the run is over", never
  # "nothing was left behind".
  # The verdict is recomputed on EVERY invocation; only the hook is memoised. That split is what
  # lets an agent re-run finish freely while chasing pendings without muting the signal.
  local force="" PEND=0 CAV=0 CAVS="" br dr n out w it stamp key fired bl rd ib lk f line sc ssha
  local lho lag lsm fp_rc=0
  local fin_t0 fin_plan fin_pf fin_arm="" fin_ae="" fin_g="" fin_grev=0
  local fin_nosteps="" fin_ss="" fin_ny="" fin_nyids="" fin_rc=0 fin_tested="" fin_as="" fin_tc="" fin_tt="" fin_q0=0 fin_se=0 fin_own=""
  fin_t0="$(date +%s)"
  local fin_P="" fin_pflag=""
  FIN_PSET=""; FIN_PUSHED=""; FIN_REC_DONE=""
  while [ $# -gt 0 ]; do
    case "$1" in --force) force=1;; --no-steps) fin_nosteps=1   # never-stall § 14.1: --no-steps
      ;; --plan)   # no-dead-ends § 9: close one plan
        case "${2:-}" in ''|-*|*[!A-Za-z0-9._-]*) die "usage: polaris finish [--force] [--no-steps] [--plan <slug>]";; esac
        fin_P="$2"; fin_pflag=1; shift;;
    esac
    shift
  done
  fin_pending() { PEND=$((PEND+1)); printf '⛔ pending: %s\n' "$1"; }
  fin_caveat()  { CAV=$((CAV+1));  CAVS="$CAVS$1
"; }
  fin_count() { # with finish --plan, only the plan set's cards (_fin_in_set)
    if [ -z "$FIN_PSET" ]; then ls "$BOARD/$1" 2>/dev/null | grep -c '\.md$' || true; return 0; fi
    local g c=0
    for g in "$BOARD/$1/"*.md; do [ -f "$g" ] || continue; _fin_in_set "$g" && c=$((c+1)); done
    printf '%s\n' "$c"
  }
  fin_ids() { # ≤5 ids from a board column, comma-joined, "… +N more" beyond that (PROTOCOL.md § VOICE)
    local d="$1" g i=0 o=""
    for g in "$BOARD/$d/"*.md; do [ -e "$g" ] || break
      _fin_in_set "$g" || continue
      i=$((i+1)); g="${g##*/}"; [ "$i" -le 5 ] && o="${o:+$o, }${g%.md}"
    done
    [ "$i" -gt 5 ] && o="$o … +$((i-5)) more"
    printf '%s' "$o"
  }

  # PHASE 0 — the mechanical half of "a Builder never celebrates". A conductor-spawned builder lives
  # in .polaris/wt/<ID>, so it can never reach rc 0 no matter what its context talked it into.
  in_primary || die "finish runs in the primary checkout — cd \"$PRIMARY\" first (a worktree can never end the run)"
  # no-dead-ends-amend-T-475 § 1: the close's plan P comes ONLY from --plan (a plain finish is today's,
  # byte for byte, bound plan or not), and a slug with no card and no record is refused before anything
  if [ -n "$fin_pflag" ] && ! _fin_plan_known "$fin_P"; then die "finish: no plan $fin_P on the board"; fi
  _fin_clean_stale   # no-dead-ends-amend-T-475 § 6: leftover clean copies whose process is gone
  # With --plan only the plan set's cards (_plan_set P, else P) are judged.
  if [ -n "$fin_pflag" ]; then
    FIN_PSET=" $(_plan_set "$fin_P" 2>/dev/null | tr '\n' ' ')"
    case "$FIN_PSET" in *" $fin_P "*) ;; *) FIN_PSET="$FIN_PSET$fin_P ";; esac
    w="$(_fin_other_plans)"
    [ -z "$w" ] || printf '   other plans still open (not this close): %s\n' "$w"
  fi
  _fin_rec_prime     # no-dead-ends-amend-T-475 § 5: each plan record's answer, once per finish
  [ -z "$fin_P" ] || _fin_pr_text "$fin_P"

  # walk-away § 5: an approved away run is ARMED. Builtins until an armed file exists — unarmed,
  # nothing below forks for it and every line is 6.19.0's. Armed: the human-gated items (_fin_gated)
  # are read once here; a review/ card among them is not "waiting to land" — it waits on the owner.
  for f in "$PRIMARY"/.polaris/run/*.armed; do
    [ -f "$f" ] || continue
    fin_arm="$(_run_armed 2>/dev/null)" || fin_arm=""
    break
  done
  if [ -n "$fin_arm" ]; then
    read -r fin_ae 2>/dev/null < "$fin_arm" || true; fin_ae="${fin_ae%$'\r'}"
    case "$fin_ae" in ''|*[!0-9]*) fin_ae=0;; esac
    fin_g="$(_fin_gated "$fin_arm" "$fin_ae")"
    # amend-T-453 § 4: armed too, every set-aside card prints its § 6 line here and is one of the items
    # only the owner can clear (`review:<ID>`), so the run parks on it instead of "waiting to land"
    fin_as="$(_fin_aside)"
    if [ -n "$fin_as" ]; then
      printf '%s\n' "$fin_as" | cut -f2-
      fin_g="$(printf '%s\n%s\n' "$fin_g" "$(printf '%s\n' "$fin_as" | awk -F'\t' 'NF >= 2 {
        print "review:" $1 "\tbash ops/polaris approve " $1 " review -m \"<their words>\"\t" $1 " was set aside by its review" }')" \
        | awk -F'\t' 'NF >= 3 && !s[$2 FS $3]++')"
    fi
    [ -z "$fin_g" ] || fin_grev="$(printf '%s\n' "$fin_g" | awk -F'\t' '$1 ~ /^review:/ && !s[$1]++ { n++ } END { print n + 0 }')"
  else
    # never-stall § 17.3: unarmed too, a review/ card that waits on the owner is not "waiting to
    # land" — it is named ONCE here, and the rest of finish runs as if it were not in review/.
    fin_as="$(_fin_aside)"
    fin_ny="$(_fin_needs_you "$fin_as")"
    if [ -n "$fin_ny" ]; then
      fin_grev="$(printf '%s\n' "$fin_ny" | grep -c .)" || fin_grev=0
      fin_nyids="$(printf '%s\n' "$fin_ny" | awk -F'\t' 'NF { o = o (o == "" ? "" : ",") $1 } END { printf "%s", o }')"
      _fin_ny_lines "$fin_ny" "$fin_as"
    fi
  fi
  _fin_decisions   # one-decision § 4 and § 6: every open decision, the line the owner types, the parked owner decision
  _fin_covered
  # review-gate § 6 and the T-443 review's addition: the reviewers' leftovers, after the covered block
  _fin_lows
  _fin_withdrawals

  # PHASE A — board + git. Free, and every finding is accumulated: one pass paints the whole picture,
  # the same reason cmd_qa and cmd_drift never short-circuit on the first red.
  br="$(git -C "$PRIMARY" rev-parse --abbrev-ref HEAD 2>/dev/null || echo '?')"
  # walk-away § 5.3: armed, a clean tree on a branch already merged into <base> goes back to <base>
  # here — the one raw switch the plan names. Anything else (unarmed, dirty, unmerged, detached, a
  # refused switch) keeps today's pending line.
  if [ -n "$fin_arm" ] && [ "$br" != "$BASE" ] && [ "$br" != HEAD ] && [ "$br" != '?' ] \
     && [ -z "$(git -C "$PRIMARY" status --porcelain 2>/dev/null | head -1)" ] \
     && git -C "$PRIMARY" merge-base --is-ancestor "refs/heads/$br" "refs/heads/$BASE" 2>/dev/null \
     && git -C "$PRIMARY" switch -q "$BASE" >/dev/null 2>&1; then
    note "switched back to $BASE (armed run)"; br="$BASE"
  fi
  [ "$br" = "$BASE" ] || fin_pending "on branch $br, not $BASE — a run ends on the base branch (git switch $BASE)"
  # Same porcelain read cmd_qa's suite stamp uses, deliberately: if the two disagreed on "clean",
  # finish could bless a tree for which qa silently re-ran the whole suite.
  # The remedy now names the third option. On a SHARED checkout the dirt is often not even this
  # session's, so "commit or discard" asks one chat to make a call about another's work — exactly
  # the git question ops/contracts/shared-checkout.md exists to stop asking. park is reversible.
  [ -z "$(git -C "$PRIMARY" status --porcelain 2>/dev/null | head -1)" ] \
    || fin_pending "uncommitted changes in the working tree — commit or discard them before calling the work done, or park it: bash ops/polaris park"
  n=$(fin_count active); [ "$n" -eq 0 ] || fin_pending "$n building — $(fin_ids active)"
  n=$(fin_count review)
  if [ -n "$fin_ny" ] && [ "$n" -gt "$fin_grev" ]; then
    # § 17.3, unarmed: the count and the list leave out the cards named `needs you:` above
    w=""; it=0
    for f in "$BOARD/review/"*.md; do [ -e "$f" ] || break
      _fin_in_set "$f" || continue
      f="${f##*/}"; f="${f%.md}"
      case ",$fin_nyids," in *",$f,"*) continue;; esac
      it=$((it+1)); [ "$it" -le 5 ] && w="${w:+$w, }$f"
    done
    [ "$it" -gt 5 ] && w="$w … +$((it-5)) more"
    fin_pending "$((n - fin_grev)) waiting to land — $w (audit + land + seal them)"
  else
    [ "$n" -eq 0 ] || [ "$n" -le "$fin_grev" ] || fin_pending "$n waiting to land — $(fin_ids review) (audit + land + seal them)"
  fi
  _fin_landed_gate
  # drain: (ops/contracts/hands-free-knobs.md) decides whether a queued task blocks the close. Under
  # `plan` one "go" authorizes THE PLAN, not the board, so ready/ is legitimately non-empty at the
  # end — gating on it there would make the default run un-finishable. Under queue/backlog it gates.
  rd=$(fin_count ready); dr="$(cfg drain "")"; dr="${dr:-plan}"
  if [ "$rd" -gt 0 ]; then
    case "$dr" in
      plan) fin_caveat "$rd queued in ready/ under drain: plan — say so; \`start\` picks them up";;
      queue|backlog) fin_pending "$rd queued in ready/ and drain: $dr — drain them, or set drain: plan in ops/CONVENTIONS.md";;
      *) note "⚠ unknown drain: '$dr' — treating it as plan (plan | queue | backlog)"
         fin_caveat "$rd queued in ready/ under drain: plan — say so; \`start\` picks them up";;
    esac
  fi
  # An unmerged integrate/<date> is a whole wave that never reached <base> — the single most
  # expensive thing to mistake for done. Merged-but-undeleted is just cruft, and finish clears it
  # itself (minutes.md § 11.2): `branch -d` refuses an unmerged branch (and one checked out
  # anywhere), so it can never lose work. Only a refused delete leaves the old caveat.
  while IFS= read -r ib; do
    [ -n "$ib" ] || continue
    if git -C "$PRIMARY" merge-base --is-ancestor "$ib" "$BASE" 2>/dev/null; then
      if git -C "$PRIMARY" branch -q -d "$ib" >/dev/null 2>&1; then note "cleaned: $ib (merged)"
      else fin_caveat "$ib is merged but the branch is still here — git branch -d $ib"; fi
    else
      n=$(git -C "$PRIMARY" rev-list --count "$BASE..$ib" 2>/dev/null || echo 0)
      publish_resolve
      if [ "$PUB" = "pr" ]; then fin_caveat "$ib is a pushed v1 branch not in $BASE — seal --sync once its PR is merged"
      else fin_pending "$ib is not in $BASE — $n commit(s) unsealed (bash ops/polaris seal ${ib#integrate/})"; fi
    fi
  done <<EOF
$(git -C "$PRIMARY" for-each-ref --format='%(refname:short)' 'refs/heads/integrate/*' 2>/dev/null)
EOF
  # The integration lease (ops/contracts/shared-checkout.md). A land in flight leaves the board
  # looking quiet — the task is out of review/ and not yet in done/ — so nothing else on this list
  # can see it, and a run declared over here would be declared over mid-landing. OURS never gates:
  # a finish nested inside our own landing pass is not a conflict. Past integration_stale_minutes
  # the holder is abandoned by definition and the next `int_on` steals it automatically, so that is
  # a caveat — gating on a crashed session would make the run un-finishable for 45 minutes.
  if [ -d "$LOCKS/.int-lease" ] && ! int_mine; then
    lho="$(cat "$LOCKS/.int-lease/who" 2>/dev/null | tr -d '\r\n')"; lho="${lho:-unknown}"
    lag="$(cat "$LOCKS/.int-lease/epoch" 2>/dev/null | tr -d ' \r\n')"
    case "$lag" in ''|*[!0-9]*) lag="$(date +%s)";; esac
    lag=$(( ( $(date +%s) - lag ) / 60 ))
    lsm="$(cfg integration_stale_minutes 45)"
    case "$lsm" in ''|*[!0-9]*) lsm=45;; esac
    if [ "$lag" -ge "$lsm" ]; then
      fin_caveat "the integration lease is stale — $lho has held it ${lag}m (> ${lsm}m) — the next land steals it automatically"
    else
      fin_pending "$lho holds the integration lease (${lag}m) — a session is landing; wait for it, then run finish again"
    fi
  fi
  for lk in "$LOCKS"/*/; do
    [ -e "$lk" ] || break
    n="${lk%/}"; n="${n##*/}"; [ "$n" = ".board-mutex" ] && continue
    if ! task_file "$n" active >/dev/null && ! task_file "$n" review >/dev/null; then
      fin_pending "orphan lock $n (age $(( $(lock_age "$n") / 3600 ))h) — bash ops/polaris sweep --fix"
    fi
  done
  [ -d "$MUTEX" ] && fin_pending "a board operation still holds the mutex — wait for it, or bash ops/polaris sweep --fix if it is stale"
  # Background jobs (ops/contracts/bg-jobs.md § finish): a job dir with NO rc file is a suite still
  # in flight — or a crash nobody collected — and either way the run is not over. rc-file-FIRST,
  # then the pid, never the reverse (Windows pid reuse). This reads the registry layout ONLY: the
  # bg module may not even be installed yet, and no .polaris/bg/ dir means silence. `.prev` dirs are
  # rotation ARCHIVES (bg-jobs.md § v1.2), never live jobs — skipped here exactly like bg_status/sweep.
  local bgd bgn bgp
  for bgd in "$PRIMARY"/.polaris/bg/*/; do
    [ -e "$bgd" ] || break
    bgn="${bgd%/}"; bgn="${bgn##*/}"
    case "$bgn" in *.prev) continue;; esac
    [ -f "$bgd/rc" ] && continue
    _fin_own_job "$bgd" && continue   # never-stall § 15.4: the job running this finish is not pending
    bgp="$(cat "$bgd/pid" 2>/dev/null | tr -d ' \r\n')"
    _fin_orphan "$bgd" "$bgp" && continue   # never-stall § 16.6: a dead record past its budget is closed, not a gate
    if [ -n "$bgp" ] && kill -0 "$bgp" 2>/dev/null; then
      fin_pending "background job $bgn still running — collect it: bash ops/polaris bg wait $bgn"
    else
      fin_pending "background job $bgn crashed? no verdict recorded — close it: bash ops/polaris bg reap $bgn"
    fi
  done
  # blocked/ is NEVER a gate. CONDUCTOR.md licenses blocked "with a reason the human has been told",
  # and whether they were told is not mechanically knowable — gating here would either make runs
  # un-finishable or force finish to write board state. So: a caveat the close MUST carry.
  # save-hops.md § 2.4: and every parked ID carries its WHY, so the close can tell the owner what
  # each one needs without a `why <ID>` per task — the note of that ID's NEWEST "ev":"blocked"
  # event (highest ts; a tie goes to the later line, because EVENTS.ndjson is union-merged and line
  # order is not time order), JSON escapes undone, whitespace collapsed, cut at 80 characters with
  # `…`; no event, or an empty note → `no reason recorded`. ONE awk pass over the file. Characters
  # are counted by hand under LC_ALL=C: awk's own length() is bytes in some awks and characters in
  # others, and a cut inside a UTF-8 sequence prints garbage. Still fin_ids's list shape — at most
  # five, then "… +N more" (PROTOCOL.md § VOICE).
  local blid="" blw
  bl=$(fin_count blocked)
  if [ "$bl" -gt 0 ]; then
    for f in "$BOARD/blocked/"*.md; do [ -e "$f" ] || break; _fin_in_set "$f" || continue; f="${f##*/}"; blid="$blid ${f%.md}"; done
    blw="$(LC_ALL=C awk -v ids="$blid" -v evf="$EVENTS" '
      function jv(s, k,   p, i, c, o) {        # string field k of the JSON line s, escapes undone
        p = index(s, "\"" k "\":\""); if (p == 0) return ""
        s = substr(s, p + length(k) + 4); o = ""
        for (i = 1; i <= length(s); i++) {
          c = substr(s, i, 1)
          if (c == "\"") break
          if (c == "\\") { c = substr(s, ++i, 1); if (c == "t" || c == "n" || c == "r") c = " " }
          o = o c
        }
        return o
      }
      BEGIN {
        n = split(ids, I, " "); for (k = 1; k <= n; k++) want[I[k]] = 1
        while ((getline ln < evf) > 0) {
          if (index(ln, "\"ev\":\"blocked\"") == 0) continue
          id = jv(ln, "id"); if (!(id in want)) continue
          t = 0; if (match(ln, /"ts":[0-9]+/)) t = substr(ln, RSTART + 5, RLENGTH - 5) + 0
          if ((id in at) && t < at[id]) continue
          at[id] = t; why[id] = jv(ln, "note")
        }
        for (k = 1; k <= n && k <= 5; k++) {
          w = why[I[k]]; gsub(/[ \t]+/, " ", w); sub(/^ /, "", w); sub(/ $/, "", w)
          if (w == "") w = "no reason recorded"
          c = 0
          for (i = 1; i <= length(w); i++) {    # a UTF-8 character starts at any non-continuation byte
            b = substr(w, i, 1)
            if ((b < "\200" || b >= "\300") && ++c > 80) { w = substr(w, 1, i - 1) "…"; break }
          }
          o = o (k > 1 ? " · " : "") I[k] " (" w ")"
        }
        if (n > 5) o = o " … +" (n - 5) " more"
        printf "%s", o
      }')"
    fin_caveat "$bl blocked — $blw (name what is parked, and why, in your close)"
  fi
  # A self-landed lane leaves its own worktree and branch behind by design (it cannot remove the
  # ground it stands on), and any later command run from inside it beats it fresh again. Once
  # nothing is building and nothing waits to land (PEND still 0 here), a CLEAN worktree of a done
  # task is a finished lane: its beat goes quiet and the same lossless pass qa makes (cruft_clear)
  # takes it — the branch only once proven landed, never a worktree holding anything uncommitted,
  # never one the caller stands in — so it never shows up below as a sweep for somebody to run
  # by hand (minutes.md § 7). Anything it leaves keeps today's caveat.
  if [ "$PEND" -eq 0 ]; then
    for f in "$PRIMARY"/.polaris/wt/*/; do
      [ -e "$f" ] || break
      n="${f%/}"; n="${n##*/}"
      if [ -f "$BOARD/done/$n.md" ] && [ -d "$GCD/worktrees/$n" ] && [ -z "$(git -C "$f" status --porcelain 2>/dev/null | head -1)" ]; then
        printf '1\n' 2>/dev/null > "$GCD/worktrees/$n/polaris-beat" || true
      fi
    done
    cruft_clear
  fi
  for f in "$PRIMARY"/.polaris/wt/*/; do
    [ -e "$f" ] || break
    n="${f%/}"; n="${n##*/}"
    { task_file "$n" active >/dev/null || task_file "$n" review >/dev/null; } && continue
    if [ -f "$BOARD/done/$n.md" ] && _wt_stood_in "$n"; then   # minutes.md § 14: it clears from elsewhere
      fin_caveat "worktree .polaris/wt/$n is where this command ran from — the next finish from the project folder clears it"
    else
      fin_caveat "worktree .polaris/wt/$n has no active task — bash ops/polaris sweep --fix"
    fi
  done
  # Parked dirt is NEVER a gate. park exists precisely so a shared checkout never has to ask a git
  # question, so gating on its own remedy would close the loop on itself — but a stash somebody
  # forgot is exactly what rc 0 must still MENTION, on the same rule blocked/ follows: the run is
  # over, and something was left behind. One caveat per park, newest first.
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    fin_caveat "parked work is still stashed: $line — bash ops/polaris unpark restores the newest"
  done <<EOF
$(git -C "$PRIMARY" stash list --format='%gd %gs' 2>/dev/null | grep 'polaris/park-' || true)
EOF
  # hour.md § 2: under publish: direct with a remote, what is still on this machine is no longer a
  # caveat to push by hand — the green path below makes the run's ONE push (_finish_push) and says
  # how many commits it carried, or fails the close naming how many stay here.
  publish_resolve

  # PHASE B — qa, and only once the board is quiet: a suite run while a lane is still building
  # proves nothing about the finished state. finish RUNS it rather than requiring it, because
  # "requiring" means trusting an agent's memory that it ran — the exact class of claim this command
  # exists to replace. Nearly free when HEAD has not moved: cmd_qa's suite stamp skips the suite and
  # drift/doctor are seconds. cmd_qa dies on red, so it goes in a subshell exactly as cmd_qa itself
  # does for drift and doctor.
  if [ "$PEND" -eq 0 ]; then
    note "checking the suite on $BASE (quiet unless red; skipped when already green at this commit)"
    out="$(mktemp)"
    # review-gate § 8.2 as amended (amend-T-453 § 1, § 5): whatever qa decides to run, it runs in a
    # clean copy of $BASE and records the tree as `finish`; never --full. Its proof lines are passed on.
    fin_q0="$(date +%s)"
    fin_rc=0; ( cmd_qa ${force:+--force} --clean --label finish ) >"$out" 2>&1 || fin_rc=1
    # no-dead-ends-amend-T-476 § 7: and the test-map removals since the last finish, before this
    # finish's stamp moves past them
    grep -E '^(suite: |check: |re-run alone: |tested: tree |   advisory: SURFACES REMOVED: )' "$out" || true
    grep -qE '^tested: tree [0-9a-f]+ recorded for finish$' "$out" && fin_tested=1
    if [ "$fin_rc" -eq 0 ]; then
      # Say what was proven (test-surfaces.md § 6): the stamp's scope — full, or scoped to the
      # commands the changed surfaces map to. A scoped green is accepted, never rejected: refusing
      # it would put the full suite back on the one lane a one-line change takes.
      # amend-T-453 § 7: in clean mode the line names the commit the tested record names — never an
      # older suite stamp; its scope only when the suite stamp is about that same commit AND is this
      # qa's own verdict (written by it, or the stamp it skipped on) — else `tested at <c7>`.
      fin_tc=""; [ -z "$fin_tested" ] || fin_tc="$(_fin_tested_row commit)" || fin_tc=""
      # the file is tested first: `< file 2>/dev/null` opens the file before stderr is silenced
      ssha=""; fin_se=""
      if [ -f "$PRIMARY/.polaris/suite-stamp" ]; then
        ssha="$(cut -d' ' -f1 < "$PRIMARY/.polaris/suite-stamp" 2>/dev/null || true)"
        fin_se="$(cut -d' ' -f2 < "$PRIMARY/.polaris/suite-stamp" 2>/dev/null || true)"
      fi
      case "$fin_se" in ''|*[!0-9]*) fin_se=0;; esac
      fin_own=""
      { [ "$fin_se" -ge "$fin_q0" ] || grep -q '^✅ suite already green at ' "$out"; } && fin_own=1
      if [ -n "$fin_tc" ]; then
        if [ -n "$fin_own" ] && [ "$ssha" = "$fin_tc" ] && sc="$(suite_stamp_scope)"; then
          say "qa green on $BASE — proven $sc at $(printf '%.7s' "$fin_tc")"
        else
          say "qa green on $BASE — tested at $(printf '%.7s' "$fin_tc")"
        fi
      elif sc="$(suite_stamp_scope)"; then
        say "qa green on $BASE — proven $sc at $(printf '%.7s' "$ssha")"
      else
        say "qa green on $BASE"
      fi
    else
      # safe-landing.md v1.1 § F: name the red key(s), in qa's order, from qa's `⛔ <key> — ` header
      # lines, then each red key's whole block verbatim (the header and its 5-space-indented lines),
      # indented 5 more. ONE awk pass. No header at all (qa died before any) → today's tail -6.
      w="$(awk '/^⛔ [^ ]+ — / { k = $2; o = o (o == "" ? "" : ", ") k }
                END { printf "%s", o }' "$out")"
      if [ -n "$w" ]; then
        fin_pending "qa is red on $BASE — $w"
        awk '/^⛔ [^ ]+ — / { b = 1; print "     " $0; next }
             b && /^     / { print "     " $0; next }
             { b = 0 }' "$out"
      else
        fin_pending "qa is red on $BASE"
        tail -6 "$out" | sed 's/^/     /'
      fi
    fi
    rm -f "$out"
  fi

  # decision log (test-depth.md § 5): one `finish` row, win or lose, AFTER the checks above so
  # secs/rc are real. plan: the recorded session plan only — finish is about the whole run, never
  # one task. Best-effort, never gates (decision_log swallows its own failures).
  fin_plan=""; fin_pf="$(next_dir)/plan"
  [ -f "$fin_pf" ] && fin_plan="$(tr -d ' \r\n' < "$fin_pf" 2>/dev/null)"
  # walk-away § 5.1: armed, nothing else pending, and something only the owner can do → parked, rc 1.
  # Any non-human-gated pending item above keeps today's ending, byte for byte.
  if [ "$PEND" -eq 0 ] && [ -n "$fin_g" ]; then
    decision_log finish "$fin_plan" "" "" "" "$(( $(date +%s) - fin_t0 ))" 1
    _fin_parked "$fin_g" "$fin_ae"
    exit 1
  fi
  if [ "$PEND" -gt 0 ]; then
    decision_log finish "$fin_plan" "" "" "" "$(( $(date +%s) - fin_t0 ))" 1
    [ "$PEND" -eq 1 ] && { w="thing"; it="it"; } || { w="things"; it="them"; }
    die "finish: not done — $PEND $w pending; fix $it and run finish again"
  fi
  # review-gate § 8.2/8.4 as amended (amend-T-453 § 5): what is released is what was tested. When this
  # finish's qa recorded a tested tree, $BASE's tree must equal it before the done marker, the push,
  # the ship link and the release steps; else refused, rc 1, nothing after this runs. An unreadable
  # stamp or base reads as a mismatch (fail closed). No `tested:` line → no comparison (inplace, no suite).
  # amend-T-453 § 3: in clean mode finish ALWAYS compares — no `tested:` line from this finish's qa, or
  # a record that cannot be read, is a refusal (doubt is a refusal). proof_copy: inplace → 7.3.1.
  fin_tt=""; fin_tc=""
  if [ "$(cfg proof_copy clean)" != inplace ]; then
    if [ -n "$fin_tested" ]; then
      fin_tt="$(_fin_tested_row tree)" || fin_tt=""
      fin_tc="$(_fin_tested_row commit)" || fin_tc=""
    fi
    if [ -z "$fin_tt" ] || [ -z "$fin_tc" ]; then
      decision_log finish "$fin_plan" "" "" "" "$(( $(date +%s) - fin_t0 ))" 1
      die "finish: no tested tree recorded for $BASE — bash ops/polaris finish"
    fi
    if ! _fin_same_tree; then
      decision_log finish "$fin_plan" "" "" "" "$(( $(date +%s) - fin_t0 ))" 1
      die "finish: $BASE moved after its suite (tested tree $(printf '%.7s' "$fin_tt"), now $(printf '%.7s' "${FIN_NT:--}")) — bash ops/polaris finish"
    fi
  fi
  decision_log finish "$fin_plan" "" "" "" "$(( $(date +%s) - fin_t0 ))" 0

  # From here down the verdict is rc 0 — the die above is the only exit. The Stop hook reads this
  # marker to know a session has already ended its RUN (ops/contracts/role-handover.md, the
  # `allow:finished` rung), so a finished session is never hopped into another role and made to
  # start work after its own close. Best-effort and sid-only: without a session id there is no
  # session to hop, and nothing to write. Redirection AFTER 2>/dev/null on purpose — bash opens
  # left to right, and a missing dir would otherwise talk on the way past (worktree-liveness v1.1).
  local hsd
  if [ -n "${CLAUDE_CODE_SESSION_ID:-}" ]; then
    hsd="$PRIMARY/.polaris/handover/$CLAUDE_CODE_SESSION_ID"
    mkdir -p "$hsd" 2>/dev/null || true
    date +%s 2>/dev/null > "$hsd/finished" || true
  fi

  say "board clear — $(fin_count done) done · $bl blocked · $rd queued · nothing building · nothing waiting to land"
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    note "caveat: $line"
  done <<EOF
$CAVS
EOF

  # THE ONE PUSH (hour.md § 2): publish: direct with a remote — push: end makes the run's first and
  # only code push here; push: wave makes the same catch-up push when anything is still ahead
  # (normally nothing). Red → the pinned line, rc 1, no done signal, no finish stamp, and the
  # handover `finished` marker is taken back: the run is not over while its code is on one disk.
  if [ "$PUB" != "pr" ] && has_remote; then
    fp_rc=0; _finish_push "$fin_tc" || fp_rc=$?
    [ "$fp_rc" -ne 2 ] || _fin_moved_die
    if [ "$fp_rc" -ne 0 ]; then
      [ -z "${hsd:-}" ] || rm -f "$hsd/finished" 2>/dev/null || true
      die "finish: the push to origin failed — $FP_N commit(s) stay on this machine only; nothing else changed — run finish again"
    fi
  fi

  # publish: pr (publish-modes.md v2 § ship branch): local $BASE ran ahead of origin by design.
  # Fast-forward it to origin ship/<date> (an open ship/* is reused, so the same PR updates) and
  # print the ONE link. Nothing here ever pushes $BASE itself.
  local shp="" shurl shahead
  if [ "$PUB" = "pr" ] && has_remote; then
    # no-dead-ends § 9: with a plan P the ship branch is ship/<P> and only origin's ship/<P> is reused,
    # never another ship/*; no plan → today's rule (an open ship/* is reused, else ship/<date>)
    if [ -n "$fin_P" ]; then
      shp="$(git -C "$PRIMARY" ls-remote --heads origin "refs/heads/ship/$fin_P" 2>/dev/null | awk '{print $2}' | sed 's#^refs/heads/##' | head -1)"
    else
      shp="$(git -C "$PRIMARY" ls-remote --heads origin 'refs/heads/ship/*' 2>/dev/null | awk '{print $2}' | sed 's#^refs/heads/##' | sort | head -1)"
    fi
    shahead=1
    if [ -z "$shp" ]; then
      git -C "$PRIMARY" show-ref -q --verify "refs/remotes/origin/$BASE" 2>/dev/null \
        && shahead=$(git -C "$PRIMARY" rev-list --count "origin/$BASE..$BASE" 2>/dev/null || echo 0)
      if [ -n "$fin_P" ]; then shp="ship/$fin_P"; else shp="ship/$(date +%F)"; fi
    fi
    if [ "$shahead" -gt 0 ]; then
      _fin_same_tree || _fin_moved_die   # amend-T-453 § 1: the tested commit by its id, never the name
      git -C "$PRIMARY" push -q origin "${fin_tc:-refs/heads/$BASE}:refs/heads/$shp" >/dev/null 2>&1 \
        || die "finish: could not fast-forward origin $shp (diverged? it must only ever grow) — nothing else was touched"
      FIN_PUSHED=1
      mkdir -p "$PRIMARY/.polaris" 2>/dev/null || true
      printf '%s\n' "$shp" > "$PRIMARY/.polaris/ship" 2>/dev/null || true
      shurl="$(pr_create_url "$(git -C "$PRIMARY" remote get-url origin 2>/dev/null)" "${fin_P:-$(date +%F)}" "$BASE" "$shp")"
      if [ -n "$shurl" ]; then say "ship: open this one link, merge it with a MERGE COMMIT (never squash):"; printf '%s\n' "$shurl"
      else say "ship: open a PR from $shp into $BASE on your host (merge commit, never squash)"; fi
    fi
    [ -z "$fin_P" ] || _fin_pr_gh "$fin_P"   # no-dead-ends § 9: the living PR text, when gh can
  fi

  # never-stall § 14.1: the plan's one yes covers its release steps — suite green and base pushed,
  # `step run <slug>` takes every approved row of the run's bound plan (the armed file's line 2, else
  # this session's recorded plan), only when the board's step file has one and the verb exists.
  # `finish --no-steps` skips it. A failed step takes the `finished` marker back and ends rc 1.
  if [ -z "$fin_nosteps" ]; then
    fin_ss=""
    [ -n "$fin_arm" ] && { { read -r line; IFS= read -r fin_ss; } 2>/dev/null < "$fin_arm" || true; fin_ss="${fin_ss%$'\r'}"; }
    if [ -n "$fin_pflag" ]; then
      # no-dead-ends-amend-T-475 § 1: with --plan the steps are the plan set's and nothing else; an armed
      # list only narrows it — never the session's bound plan, never another plan
      w=""
      if [ -n "$fin_ss" ]; then
        for sc in $fin_ss; do case "$FIN_PSET" in *" $sc "*) w="$w $sc";; esac; done
      else
        w="$FIN_PSET"
      fi
      fin_ss="$w"
    fi
    [ -n "$fin_ss" ] || [ -n "$fin_pflag" ] || fin_ss="$fin_plan"
    for sc in $fin_ss; do
      case "$sc" in ''|*[!A-Za-z0-9._-]*) continue;; esac
      [ -f "$BOARD/steps/$sc.tsv" ] || continue
      awk -F'\t' '$1 ~ /^[0-9]+$/ && $5 ~ /^[ \t]*approved/ { f = 1 } END { exit !f }' "$BOARD/steps/$sc.tsv" 2>/dev/null || continue
      declare -F cmd_step >/dev/null 2>&1 || grep -qE '^[[:space:]]+step\)' "$SELF" 2>/dev/null || continue
      _fin_same_tree || _fin_moved_die   # amend-T-453 § 1: a step never runs on an untested base
      say "release steps: $sc (approved with the plan)"
      if ! "$SELF" step run "$sc"; then
        [ -z "${hsd:-}" ] || rm -f "$hsd/finished" 2>/dev/null || true
        die "finish: a release step of $sc failed — the code is pushed; bash ops/polaris step list $sc names it, then run finish again (or finish --no-steps)"
      fi
    done
  fi

  # FIRE-ONCE, keyed on the base tip sha. notify-gate is observe-only by contract (it may not touch
  # the board), so the board carries no record that the signal fired and cannot be made to — a stamp
  # is the only permitted memory. Keying on HEAD makes it self-clearing: the next run lands a commit,
  # the stamp goes stale, the signal fires again. No expiry, no --reset, no session id to plumb.
  # Best-effort writes throughout, exactly as .polaris/suite-stamp — finish can never fail the close.
  stamp="$PRIMARY/.polaris/finish-stamp"
  key="$(git -C "$PRIMARY" rev-parse HEAD 2>/dev/null || echo none)"
  fired=""
  [ -f "$stamp" ] && fired="$(cut -d' ' -f1 < "$stamp" 2>/dev/null || true)"
  if [ "$key" != none ] && [ "$fired" = "$key" ]; then
    say "finish: run complete — done signal already fired"
  else
    cmd_notify_gate done ${fin_nyids:+"$fin_nyids"}   # § 17.3: the done signal names who waits on the owner
    mkdir -p "$PRIMARY/.polaris" 2>/dev/null || true
    printf '%s %s\n' "$key" "$(date +%s)" > "$stamp" 2>/dev/null || true
    say "finish: run complete — done signal fired"
  fi
  # walk-away § 5.2: an armed run ends here — the armed file goes and the run: line is the last line.
  if [ -n "$fin_arm" ]; then
    rm -f "$PRIMARY"/.polaris/run/*.armed 2>/dev/null || true
    _fin_runline "$fin_ae"
  fi
}
