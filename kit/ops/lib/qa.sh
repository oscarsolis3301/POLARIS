# POLARIS lib/qa.sh — the closing checks, sourced by ops/polaris (the lib loader): qa and finish.
# Moved out of observe.sh unchanged (ops/contracts/minutes.md § 3).

_qa_key() { # PRIVATE to cmd_qa: _qa_key <key> <cmd> <selection|""> <n> <logfile> — runs ONE suite key
  # from the repo root in $PRIMARY and prints today's green/red lines for it; rc 1 = red. A selection
  # (scoped test) runs each selected command in order and the first red stops, naming that command.
  local k="$1" c="$2" sel="$3" m="$4" log="$5" c2
  if [ -n "$sel" ]; then
    while IFS= read -r c2; do
      [ -z "$c2" ] && continue
      if ( cd "$PRIMARY" && bash -c "$c2" ) >"$log" 2>&1; then continue; fi
      printf '⛔ %s — RED: %s
' "$k" "$c2"
      tail -20 "$log" | sed 's/^/     /'
      return 1
    done <<EOF
$sel
EOF
    say "$k — green (scoped: $m command(s))"
    return 0
  fi
  if ( cd "$PRIMARY" && bash -c "$c" ) >"$log" 2>&1; then say "$k — green"; return 0; fi
  printf '⛔ %s — RED: %s
' "$k" "$c"
  tail -20 "$log" | sed 's/^/     /'
  return 1
}

_qa_drain() { # PRIVATE to cmd_qa (reads and sets its locals qpids qkeys qpd red sred_any): wait for
  # every key started side by side, each by its PID, then replay each key's own lines in the order it
  # was started (today's key order) — a red key keeps its own block, never interleaved.
  local kk
  [ -n "$qpids" ] || return 0
  wait $qpids || true
  for kk in $qkeys; do
    cat "$qpd/$kk.say" 2>/dev/null || true
    [ "$(cat "$qpd/$kk.rc" 2>/dev/null)" = 0 ] || { red=1; sred_any=1; }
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
  for a in "$@"; do
    case "$a" in --force) force=1;; --full) full=1;; esac
  done
  [ "$force" -eq 1 ] && fflag="--force"   # a 0/1 counter, so ${force:+…} would always be true

  # SUITE STAMP. A green suite is a fact about a COMMIT, not about a moment: if HEAD has not moved
  # and the tree is clean, re-running it cannot learn anything new. Measured here: test: 805s and
  # the whole qa loop 1225s — and the old flow paid it TWICE per change, because the integrator
  # ran the full suite inside `land --express` and then the conductor ran `qa` as its finish line
  # over the identical tree. That duplicate was the single largest block of wall-clock in a run.
  # Deliberately conservative: any uncommitted change, any HEAD move, or --force re-runs everything.
  # drift and doctor below are seconds and always run, so the board is still audited every time.
  head="$(git -C "$PRIMARY" rev-parse HEAD 2>/dev/null || echo none)"
  dirty="$(git -C "$PRIMARY" status --porcelain 2>/dev/null | head -1)"
  if [ "$force" -eq 0 ] && [ -z "$dirty" ] && [ -f "$PRIMARY/.polaris/suite-stamp" ]; then
    stamped="$(cut -d' ' -f1 < "$PRIMARY/.polaris/suite-stamp" 2>/dev/null || true)"
    [ -n "$stamped" ] && [ "$stamped" = "$head" ] && skip=1
  fi

  t0="$(date +%s)"
  out="$(mktemp)"
  if [ "$skip" -eq 1 ]; then
    sc="$(suite_stamp_scope "$PRIMARY/.polaris/suite-stamp" || true)"
    say "suite already green at $(printf '%.7s' "$head") — skipped, proven ${sc:-full} (qa --force re-runs it)"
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
  if [ "$force" -eq 0 ] && [ "$full" -eq 0 ] && [ -z "$dirty" ]; then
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
    if [ "$k" = test ] && [ "$full" -eq 0 ] && [ -z "$dirty" ] && { [ -n "$(cfg test_select "")" ] || [ "$(cfg test_related "")" != "-" ]; }; then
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
    ran=$((ran+1))
    [ -z "$sel" ] || scope=scoped
    if [ "$qpar" -eq 1 ] && { [ "$k" = test ] || [ "$k" = lint ] || [ "$k" = typecheck ]; }; then
      ( r=0; _qa_key "$k" "$c" "$sel" "$m" "$qpd/$k.log" || r=1; echo "$r" > "$qpd/$k.rc" ) > "$qpd/$k.say" 2>&1 &
      qpids="$qpids $!"; qkeys="$qkeys $k"
      continue
    fi
    _qa_key "$k" "$c" "$sel" "$m" "$out" || { red=1; sred_any=1; }
  done
  _qa_drain
  [ -z "$qheavy" ] || _heavy_off
  [ -z "$qpd" ] || rm -rf "$qpd"
  fi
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
  # counts them, so they can never red qa or withhold the stamp; qa only passes them on.
  grep -E '^   advisory: (MAP|LEARNED): ' "$out" || true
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
    if [ "$head2" = "$head" ] && [ -z "$dirty" ] && [ -z "$dirty2" ]; then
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
    if [ -n "$fplan" ] && [ "$(fm_get plan "$tf" 2>/dev/null)" != "$fplan" ]; then continue; fi
    rc=0; bad="$(landed_content_ok "$id")" || rc=$?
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
  if [ -z "$rb" ]; then
    FP_N=$(git -C "$PRIMARY" rev-list --count "$BASE" 2>/dev/null || echo 0)
  elif git -C "$PRIMARY" cat-file -e "$rb^{commit}" 2>/dev/null; then
    FP_N=$(git -C "$PRIMARY" rev-list --count "$rb..$BASE" 2>/dev/null || echo 0)
  else
    FP_N=$(git -C "$PRIMARY" rev-list --count "$BASE" --not --remotes=origin 2>/dev/null || echo 0)
  fi
  [ "$FP_N" -gt 0 ] && specs="refs/heads/$BASE:refs/heads/$BASE$specs"
  [ -n "$specs" ] || return 0
  _heavy_on "finish push $BASE"
  ( cd "$PRIMARY" && git push --atomic -q $leases origin $specs ) >/dev/null 2>&1 || rc=1
  _heavy_off
  if [ "$rc" -ne 0 ]; then base_push_reject; return 1; fi
  base_push_clear
  say "pushed: $FP_N commit(s) and $k tag(s) to origin in one push"
  return 0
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
  local f pl rk hd nd id why sc
  set --
  for f in "$BOARD/review/"*.md; do [ -f "$f" ] && set -- "$@" "$f"; done
  [ $# -gt 0 ] || return 0
  while IFS="$POLARIS_TAB" read -r f pl rk hd nd; do
    [ -n "$f" ] || continue
    [ "$rk" = high ] || [ "$hd" = yes ] || [ "$nd" = y ] || continue
    id="${f##*/}"; id="${id%.md}"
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
  # and a card with no plan: keep today's per-card `needs you:` line.
  printf '%s\n' "$1" | awk -F'\t' -v q="'" '
    NF < 3 { next }
    { n++; id[n] = $1; why[n] = $2; cmd[n] = $3; p = $4; if (p == "-" || $5 == "yes") p = ""; pl[n] = p
      if (p != "") { c[p]++; l[p] = l[p] (c[p] > 1 ? ", " : "") $1 " (" $2 ")" } }
    END { for (i = 1; i <= n; i++) {
        p = pl[i]
        if (p == "") { print "needs you: " id[i] " — " why[i] " — " cmd[i]; continue }
        if (done[p]++) continue
        print "⛔ needs you: plan " p " — " c[p] " card(s) set aside: " l[p] " — bash ops/polaris approve --plan " p " -m \"<the owner" q "s words>\"" } }'
}

_fin_covered() { # _fin_covered — approve-once § 6: `this run's yes covered:`, then _covers_list (pulse.sh)
  # for every plan with a valid record (§ 1: line 1 a well-formed `approved` row). None → silent, no fork.
  local f s hd=""
  for f in "$BOARD"/approvals/*.tsv; do
    [ -f "$f" ] || continue
    s="${f##*/}"; s="${s%.tsv}"
    case "$s" in ''|*[!A-Za-z0-9._-]*) continue;; esac
    awk -F'\t' '{ sub(/\r$/, "") } NR == 1 { exit !($1 == "approved" && NF == 7 && $2 ~ /^[0-9]+$/ \
      && ($3 == "plan" || $3 == "auto" || $3 == "hand") && $4 ~ /^[A-Za-z0-9_-]+$/ \
      && $6 ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) } END { if (NR == 0) exit 1 }' "$f" 2>/dev/null || continue
    [ -n "$hd" ] || { printf "this run's yes covered:\n"; hd=1; }
    _covers_list "$s"
  done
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
  local lho lag lsm
  local fin_t0 fin_plan fin_pf fin_arm="" fin_ae="" fin_g="" fin_grev=0
  local fin_nosteps="" fin_ss="" fin_ny="" fin_nyids=""
  fin_t0="$(date +%s)"
  while [ $# -gt 0 ]; do
    case "$1" in --force) force=1;; --no-steps) fin_nosteps=1;; esac   # never-stall § 14.1: --no-steps
    shift
  done
  fin_pending() { PEND=$((PEND+1)); printf '⛔ pending: %s\n' "$1"; }
  fin_caveat()  { CAV=$((CAV+1));  CAVS="$CAVS$1
"; }
  fin_count() { ls "$BOARD/$1" 2>/dev/null | grep -c '\.md$' || true; }
  fin_ids() { # ≤5 ids from a board column, comma-joined, "… +N more" beyond that (PROTOCOL.md § VOICE)
    local d="$1" g i=0 o=""
    for g in "$BOARD/$d/"*.md; do [ -e "$g" ] || break
      i=$((i+1)); g="${g##*/}"; [ "$i" -le 5 ] && o="${o:+$o, }${g%.md}"
    done
    [ "$i" -gt 5 ] && o="$o … +$((i-5)) more"
    printf '%s' "$o"
  }

  # PHASE 0 — the mechanical half of "a Builder never celebrates". A conductor-spawned builder lives
  # in .polaris/wt/<ID>, so it can never reach rc 0 no matter what its context talked it into.
  in_primary || die "finish runs in the primary checkout — cd \"$PRIMARY\" first (a worktree can never end the run)"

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
    [ -z "$fin_g" ] || fin_grev="$(printf '%s\n' "$fin_g" | awk -F'\t' '$1 ~ /^review:/ && !s[$1]++ { n++ } END { print n + 0 }')"
  else
    # never-stall § 17.3: unarmed too, a review/ card that waits on the owner is not "waiting to
    # land" — it is named ONCE here, and the rest of finish runs as if it were not in review/.
    fin_ny="$(_fin_needs_you)"
    if [ -n "$fin_ny" ]; then
      fin_grev="$(printf '%s\n' "$fin_ny" | grep -c .)" || fin_grev=0
      fin_nyids="$(printf '%s\n' "$fin_ny" | awk -F'\t' 'NF { o = o (o == "" ? "" : ",") $1 } END { printf "%s", o }')"
      _fin_ny_lines "$fin_ny"
    fi
  fi
  _fin_covered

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
    for f in "$BOARD/blocked/"*.md; do [ -e "$f" ] || break; f="${f##*/}"; blid="$blid ${f%.md}"; done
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
    if ( cmd_qa ${force:+--force} ) >"$out" 2>&1; then
      # Say what was proven (test-surfaces.md § 6): the stamp's scope — full, or scoped to the
      # commands the changed surfaces map to. A scoped green is accepted, never rejected: refusing
      # it would put the full suite back on the one lane a one-line change takes.
      if sc="$(suite_stamp_scope)"; then
        ssha="$(cut -d' ' -f1 < "$PRIMARY/.polaris/suite-stamp" 2>/dev/null || true)"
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
    if ! _finish_push; then
      [ -z "${hsd:-}" ] || rm -f "$hsd/finished" 2>/dev/null || true
      die "finish: the push to origin failed — $FP_N commit(s) stay on this machine only; nothing else changed — run finish again"
    fi
  fi

  # publish: pr (publish-modes.md v2 § ship branch): local $BASE ran ahead of origin by design.
  # Fast-forward it to origin ship/<date> (an open ship/* is reused, so the same PR updates) and
  # print the ONE link. Nothing here ever pushes $BASE itself.
  local shp="" shurl shahead
  if [ "$PUB" = "pr" ] && has_remote; then
    shp="$(git -C "$PRIMARY" ls-remote --heads origin 'refs/heads/ship/*' 2>/dev/null | awk '{print $2}' | sed 's#^refs/heads/##' | sort | head -1)"
    shahead=1
    if [ -z "$shp" ]; then
      git -C "$PRIMARY" show-ref -q --verify "refs/remotes/origin/$BASE" 2>/dev/null \
        && shahead=$(git -C "$PRIMARY" rev-list --count "origin/$BASE..$BASE" 2>/dev/null || echo 0)
      shp="ship/$(date +%F)"
    fi
    if [ "$shahead" -gt 0 ]; then
      git -C "$PRIMARY" push -q origin "refs/heads/$BASE:refs/heads/$shp" >/dev/null 2>&1 \
        || die "finish: could not fast-forward origin $shp (diverged? it must only ever grow) — nothing else was touched"
      mkdir -p "$PRIMARY/.polaris" 2>/dev/null || true
      printf '%s\n' "$shp" > "$PRIMARY/.polaris/ship" 2>/dev/null || true
      shurl="$(pr_create_url "$(git -C "$PRIMARY" remote get-url origin 2>/dev/null)" "$(date +%F)" "$BASE" "$shp")"
      if [ -n "$shurl" ]; then say "ship: open this one link, merge it with a MERGE COMMIT (never squash):"; printf '%s\n' "$shurl"
      else say "ship: open a PR from $shp into $BASE on your host (merge commit, never squash)"; fi
    fi
  fi

  # never-stall § 14.1: the plan's one yes covers its release steps — suite green and base pushed,
  # `step run <slug>` takes every approved row of the run's bound plan (the armed file's line 2, else
  # this session's recorded plan), only when the board's step file has one and the verb exists.
  # `finish --no-steps` skips it. A failed step takes the `finished` marker back and ends rc 1.
  if [ -z "$fin_nosteps" ]; then
    fin_ss=""
    [ -n "$fin_arm" ] && { { read -r line; IFS= read -r fin_ss; } 2>/dev/null < "$fin_arm" || true; fin_ss="${fin_ss%$'\r'}"; }
    [ -n "$fin_ss" ] || fin_ss="$fin_plan"
    for sc in $fin_ss; do
      case "$sc" in ''|*[!A-Za-z0-9._-]*) continue;; esac
      [ -f "$BOARD/steps/$sc.tsv" ] || continue
      awk -F'\t' '$1 ~ /^[0-9]+$/ && $5 ~ /^[ \t]*approved/ { f = 1 } END { exit !f }' "$BOARD/steps/$sc.tsv" 2>/dev/null || continue
      declare -F cmd_step >/dev/null 2>&1 || grep -qE '^[[:space:]]+step\)' "$SELF" 2>/dev/null || continue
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
