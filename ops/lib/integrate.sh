# POLARIS lib/integrate.sh — the Integrator machinery sourced by ops/polaris (the lib loader):
# audit/kickback/done, the landed-commit message, land/land --express, seal/seal --sync, history, rollback.

cmd_kickback() { # Integrator: red merge → review→active with the failure note; lock+branch stay
  local id="${1:?usage: polaris kickback <ID> -m \"failure\"}"; shift
  local msg=""; [ "${1:-}" = "-m" ] && msg="$2"
  local tf; tf="$(task_file "$id" review)" || die "$id is not in review/"
  mutex_on
  mv "$BOARD/review/$id.md" "$BOARD/active/$id.md"
  set_fm status active "$BOARD/active/$id.md"
  [ -n "$msg" ] && printf -- '- ⛔ kicked back by Integrator: %s\n' "$msg" >> "$BOARD/active/$id.md"
  evt kickback "$id" "$msg"
  board_commit "chore(board): kickback $id"
  sync_board
  mutex_off; trap - EXIT
  say "$id → active/ (lock, worktree, branch untouched — Builder resumes there)"
}

cmd_audit() { # Integrator: ownership check of a review branch, from anywhere
  # review-gate.md § 3.2: `audit <ID> --review …` is the reviewer's one way to record a round — the body
  # is the review lib's; a missing lib fails closed (nothing is recorded without it).
  case " $* " in *" --review "*)
    declare -F _review_gate >/dev/null 2>&1 || . "$OPS_DIR/lib/review.sh" 2>/dev/null || true
    declare -F _review_record >/dev/null 2>&1 || die "review lib missing (ops/lib/review.sh) — re-run the installer"
    _review_record "$@"; return;; esac
  local id="${1:?usage: polaris audit <ID>}"
  local tf; tf="$(task_file "$id")" || die "no task file for $id"
  check_ownership "$tf" "feat/$id"
  check_rules "feat/$id" "$id"     # ID threaded: an `ask` rule cleared by <ID>'s approved: list
  # ops/contracts/visual-check.md: NAME the Builder's captures so the Integrator opens them before
  # landing — a green suite shipped a broken page once. Read-only, one line each; no shots ⇒ nothing.
  local shot
  for shot in "$PRIMARY/.polaris/shots/$id"-*.png; do
    [ -e "$shot" ] || continue
    note "capture: $shot"
  done
}

cmd_run_verify() { # Integrator: re-run a task's verify commands in CWD (e.g. on integrate branch)
  local id="${1:?usage: polaris run-verify <ID>}"
  local tf; tf="$(task_file "$id")" || die "no task file for $id"
  # minutes.md § 12 (corrects § 7): skip only when this is the very tree of the task branch, nothing
  # here is modified, AND a green verify stamped that branch's tip with the list the task file holds
  # NOW. Trees, not commits, for the first test — a squash-land makes a new commit over the same
  # tree — but the same tree alone proves nothing: it says neither that a green verify ran on it nor
  # that the list is still the one that ran. No stamp, a one-field stamp, a moved branch or an
  # edited list → the commands run.
  local rvh rvf
  rvh="$(git rev-parse -q --verify 'HEAD^{tree}' 2>/dev/null || true)"
  rvf="$(git rev-parse -q --verify "feat/$id^{tree}" 2>/dev/null || true)"
  if [ -n "$rvh" ] && [ "$rvh" = "$rvf" ] && git diff --quiet HEAD 2>/dev/null \
     && _verify_stamp_ok "$id" "$(git rev-parse -q --verify "feat/$id^{commit}" 2>/dev/null || true)" "$tf"; then
    say "run-verify: same tree the builder proved — not re-run"
    return 0
  fi
  run_verify_cmds "$tf"
}

amend_verify() { # amend_verify <taskfile> <n|add> <newline|-> — the PURE verify: list surgery behind
  # cmd_amend, and the only writer that touches an EXISTING front-matter item (fm_append_item only
  # appends). Block-list shape — the "  - <cmd>" lines the TASK template and the Planner emit — with
  # the item's own indentation kept and every other byte of the file untouched, because the express
  # drill diffs task files. <n> is 1-based: `add` appends through fm_append_item (which keeps
  # whatever shape the list already has), `-` as <newline> drops the line, anything else replaces it
  # verbatim. rc 1 and the file byte-identical when <n> is out of range, or verify: is absent or not
  # a block list — no board side-effects at all, which is what lets the fast tier prove it on a
  # fixture file. ENVIRON, not -v: -v backslash-processes its value and a verify command is full of
  # backslashes. POSIX awk, bash 3.2, no awk functions (`find --api` indexes a nested
  # `function x() {` as a symbol of the file).
  local tf="$1" n="$2" new="$3" tmp="$1.tmp.$$"
  if [ "$n" = add ]; then fm_append_item verify "$new" "$tf" || return 1; return 0; fi
  POLARIS_AMEND_NEW="$new" awk -v n="$n" '
    BEGIN { new = ENVIRON["POLARIS_AMEND_NEW"] }
    /^---[\r]?$/ { fs++; print; next }
    fs==1 && !on && !done && index($0, "verify:")==1 {
      t=substr($0, 8)                                   # length("verify")+2 — fm_list stripping, exactly
      sub(/^[ \t]*/,"",t); sub(/[ \t]#.*$/,"",t); sub(/[ \t\r]*$/,"",t)
      print
      if (t == "") on=1                                 # the block list opens on the next lines
      next
    }
    on && /^[ \t]*-[ \t]/ {
      i++
      if (i != n) { print; next }
      done=1
      if (new == "-") next                              # drop: the line simply does not come out
      ind=$0; sub(/-.*$/,"",ind); print ind "- " new    # replace, the item indentation kept
      next
    }
    on && /^[A-Za-z_]/ { on=0 }
    { print }
    END { if (!done) exit 3 }
  ' "$tf" > "$tmp" || { rm -f "$tmp"; return 1; }
  mv "$tmp" "$tf"
}

cmd_amend() { # amend <ID> --verify <n> -m "why" -- <cmd…> — the SANCTIONED verify: amendment
  # (ops/contracts/grant.md v2), and grant's sibling: grant widens a claimed task's OWNERSHIP, amend
  # corrects its ACCEPTANCE LIST. Four times across two sprints (T-122, T-125, T-136, T-139) a
  # cross-lane golden owner was handed a verify line unsatisfiable BY CONSTRUCTION — its branch is
  # based on <base>, so a row its contract REQUIRES it to write can only read as a diff hunk until
  # the sibling lands — and each one cost a round trip to a human or a conductor hand-editing a
  # board file. A calibration note fixes the NEXT wave's carves and can do nothing for work already
  # planned; a command can.
  # It lives in the INTEGRATOR's module because the two refusals are the point, not guard rails:
  #   - any feat/* branch refuses, exactly as approve does and for the same reason. A Builder
  #     EXECUTING a recorded decision is legitimate; a Builder CHOOSING one is not, and that
  #     distinction has to be structural rather than conventional. It is also what keeps an
  #     amendment legible AS an amendment — who decided, and why — instead of reading like a lane
  #     quietly lowering its own bar.
  #   - a bare full-suite command refuses, through run_verify_cmds' own predicate (_norm_cmd against
  #     CONVENTIONS test:/build:). An amendment that could install one would be a hole in a gate
  #     that already exists.
  # Every refusal mutates NOTHING — no partial write, no commit (grant's rule) — and a success is
  # ONE board commit. --verify is the only field in v2; the flag is there so a later one can join
  # without a new command.
  local id="${1:-}" n="" msg="" newcmd="" drop=0 add=0 tok="" old="" len nc st sb br tf vflag=0 deps=""
  local u='usage: polaris amend <ID> --verify <n> -m "why" -- <cmd…>  |  amend <ID> --verify <n> --drop -m "why"  |  amend <ID> --verify --add -m "why" -- <cmd…>  |  amend <ID> --deps +<ID>|-<ID> -m "why"'
  [ -n "$id" ] || die "$u"
  shift
  while [ $# -gt 0 ]; do case "$1" in
    --verify) vflag=1; case "${2:-}" in ''|-*) ;; *) n="$2"; shift;; esac; shift;;   # --verify --add carries no <n>
    --deps)   [ -z "$deps" ] || die "amend: one --deps value per call ($u)"
              deps="${2:-}"; [ -n "$deps" ] || deps="?"; [ $# -ge 2 ] && shift 2 || shift;;
    --drop)   drop=1; shift;;
    --add)    add=1; shift;;
    -m)       msg="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    --)       shift; newcmd="$*"; break;;
    *)        die "unknown flag $1 — $u";;
  esac; done
  # FIRST, before anything reads the board: the containment IS the command. A Builder standing in
  # its own worktree must hit this and nothing else, whatever else is wrong with the invocation.
  br="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  case "$br" in feat/*)
    die "amend refused on $br — a Builder never rewrites its own gate; run it from the primary checkout";;
  esac
  [ -n "$msg" ] || die "amend needs -m \"why\" — the reason the acceptance list changed goes on the task's record ($u)"
  if [ -n "$deps" ]; then
    { [ "$vflag" -eq 0 ] && [ "$drop" -eq 0 ] && [ "$add" -eq 0 ] && [ -z "$newcmd" ]; } \
      || die "amend: --deps and --verify are separate amendments — one per call"
    _amend_deps "$id" "$deps" "$msg" "$u"
    return 0
  fi
  if [ "$drop" -eq 1 ] && [ "$add" -eq 1 ]; then die "amend: --drop and --add are opposites — pick one ($u)"; fi
  if [ "$add" -eq 1 ]; then
    [ -z "$n" ]      || die "amend --add appends; it takes no line number ($u)"
    [ -n "$newcmd" ] || die "amend --add needs the command after -- ($u)"
    n=add; tok='+'
  elif [ "$drop" -eq 1 ]; then
    [ -n "$n" ]      || die "amend --drop needs the line: --verify <n> --drop ($u)"
    newcmd='-'; tok="$n"
  else
    [ -n "$n" ]      || die "$u"
    [ -n "$newcmd" ] || die "amend replaces verify line $n with the command after -- ($u)"
    tok="$n"
  fi
  case "$n" in add) ;; ''|*[!0-9]*) die "amend: <n> is the 1-based verify: line, got '$n' ($u)";; esac
  # no-dead-ends § 5: an unclaimed ready/ card too, so a conductor never waits for a claim to fix a list
  tf="$(task_file "$id" ready)" || tf="$(task_file "$id" active)" || tf="$(task_file "$id" review)" \
    || die "$id is not in ready/, active/ or review/ (state: $(task_col "$id" || echo unknown)) — amend corrects a ready or CLAIMED task's acceptance list; anything else is a Planner edit"
  len="$(fm_list verify "$tf" | awk 'END{print NR+0}')"
  if [ "$n" != add ]; then
    { [ "$n" -ge 1 ] && [ "$n" -le "$len" ]; } || die "amend: verify has $len line(s), no line $n"
  fi
  # run_verify_cmds' predicate, reused rather than restated: verify: runs 2-3x per task ON TOP of
  # the wave gate, so the suite belongs in exactly one of those places and it is not this one.
  if [ "$newcmd" != '-' ]; then
    nc="$(_norm_cmd "$newcmd")"
    st="$(_norm_cmd "$(cfg test "")")"
    sb="$(_norm_cmd "$(cfg build "")")"
    if { [ -n "$st" ] && [ "$nc" = "$st" ]; } || { [ -n "$sb" ] && [ "$nc" = "$sb" ]; }; then
      die "amend refused: that is the wave gate, never a verify: line — \"$newcmd\" is CONVENTIONS test:/build:, which the wave already pays once and verify:/handoff/run-verify would pay three times over. Nothing written."
    fi
  fi
  [ "$n" = add ] || old="$(fm_list verify "$tf" | sed -n "${n}p")"
  mutex_on
  amend_verify "$tf" "$n" "$newcmd" \
    || die "amend refused: $id has no verify: block list (\"  - <cmd>\" lines) to amend — nothing written"
  if [ "$n" = add ]; then
    printf -- '- amend: verify[%s] "%s" — %s\n' "$tok" "$newcmd" "$msg" >> "$tf"
  elif [ "$newcmd" = '-' ]; then
    printf -- '- amend: verify[%s] "%s" → dropped — %s\n' "$tok" "$old" "$msg" >> "$tf"
  else
    printf -- '- amend: verify[%s] "%s" → "%s" — %s\n' "$tok" "$old" "$newcmd" "$msg" >> "$tf"
  fi
  evt amend "$id" "verify[$tok]"
  rm -f "$PRIMARY/.polaris/verify-stamp/$id" 2>/dev/null || true   # a changed list was never proven (minutes.md § 7, § 12)
  board_commit "chore(board): amend $id verify"
  sync_board
  mutex_off; trap - EXIT
  if [ "$n" = add ]; then        say "amended: $id verify[+] \"$newcmd\" (appended)"
  elif [ "$newcmd" = '-' ]; then say "amended: $id verify[$tok] dropped — was \"$old\""
  else                           say "amended: $id verify[$tok] → \"$newcmd\" (was \"$old\")"
  fi
  note "the why is on the task's record, so this reads as an amendment and not as a lane lowering its own bar · re-prove: polaris verify $id"
}

_amend_deps() { # _amend_deps <ID> <+X|-X> <why> <usage> — amend --deps (ops/contracts/smooth.md § 4): ONE
  # depends_on edit on a waiting or claimed card, the end of hand-edited depends_on. Every refusal
  # writes nothing. A ready/ card that gains a dependency not in done/ moves to backlog/ in the same
  # commit — the ready gate; dropping one never promotes (`next --do` / promote does that).
  local id="$1" dep="$2" msg="$3" u="$4" op x c tf="" col="" cur v="" d
  case "$dep" in
    +?*) op=+; x="${dep#+}";;
    -?*) op=-; x="${dep#-}";;
    *)   die "amend: --deps takes +<ID> or -<ID>, got '$dep' ($u)";;
  esac
  for c in backlog ready blocked active; do
    if tf="$(task_file "$id" "$c")" && [ -n "$tf" ]; then col="$c"; break; fi
    tf=""
  done
  [ -n "$tf" ] || die "$id is not waiting or claimed (state: $(task_col "$id" || echo unknown))"
  task_file "$x" >/dev/null || die "amend: depends_on: $x is no task on the board"
  [ "$x" != "$id" ] || die "amend: a card cannot wait on itself"
  cur="$(dep_ids "$tf")"
  if [ "$op" = + ]; then
    if printf '%s\n' "$cur" | grep -qxF -- "$x"; then die "amend: $id already waits on $x"; fi
    if dep_reaches "$x" "$id" "$x"; then die "amend refused: $x already waits on $id — that would be a cycle"; fi
  else
    printf '%s\n' "$cur" | grep -qxF -- "$x" || die "amend: $id does not wait on $x"
  fi
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    [ "$op" = - ] && [ "$d" = "$x" ] && continue
    v="$v${v:+, }$d"
  done <<EOF
$cur
EOF
  [ "$op" = - ] || v="$v${v:+, }$x"
  mutex_on
  _new_deps "[$v]" "$tf"
  printf -- '- amend: deps %s%s — %s\n' "$op" "$x" "$msg" >> "$tf"
  evt amend "$id" "deps $op$x"
  if [ "$col" = ready ] && [ "$op" = + ] && ! task_file "$x" done >/dev/null; then
    mv "$tf" "$BOARD/backlog/$id.md"
    set_fm status backlog "$BOARD/backlog/$id.md"
  fi
  board_commit "chore(board): amend $id deps $op$x"
  sync_board
  mutex_off; trap - EXIT
  say "amended $id: depends_on $op$x"
}

landed_sha() { # landed_sha <ID> [ref] — SHA of the squash commit in <ref> (default $BASE) whose
  # subject ENDS with [<ID>] (what `land` writes). --fixed-strings so the grep is literal; the
  # suffix check below is what keeps [T-1] from ever matching [T-10]. rc 1 = no landed commit.
  # The ref parameter lets `report`/`seal` grep integrate/<date> before a wave reaches base.
  local id="$1" ref="${2:-$BASE}" line sha subj
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    sha="${line%% *}"; subj="${line#* }"
    case "$subj" in *"[$id]") printf '%s' "$sha"; return 0;; esac
  done <<EOF
$(git -C "$PRIMARY" log --fixed-strings --grep "[$id]" --format='%H %s' "$ref" -- 2>/dev/null)
EOF
  return 1
}

_brain_wait_landed() { # _brain_wait_landed [<skip-ID>] — away.md § 7: rc 0 when a task in review/
  # (other than <skip-ID>) already has its [<ID>] commit on $BASE, i.e. a `done` is still to come
  # under this lease, so the brain refresh can wait for it. ONE git call for the whole column.
  local skip="${1:-}" f id ids="" subj
  for f in "$BOARD/review/"*.md; do
    [ -f "$f" ] || continue
    id="${f##*/}"; id="${id%.md}"
    [ "$id" = "$skip" ] && continue
    ids="$ids $id"
  done
  [ -n "$ids" ] || return 1
  set --
  for id in $ids; do set -- "$@" --grep "[$id]"; done
  while IFS= read -r subj; do
    for id in $ids; do
      case "$subj" in *"[$id]") return 0;; esac
    done
  done <<EOF
$(git -C "$PRIMARY" log --fixed-strings "$@" --format='%s' "$BASE" -- 2>/dev/null)
EOF
  return 1
}

_verdicts_refresh() { # _verdicts_refresh — walk-away § 7: the layout verdict (.polaris/hops-due, save-hops.md
  # § 0.5) then the tune-up's (.polaris/tune-due, tune.md § 2), IN THIS PROCESS: the engine through
  # index_fast (its exec ends only the subshell) and cmd_tune in a subshell, so neither pays a full
  # CLI start, and a die inside either stays there. Never fails the caller; output goes nowhere.
  ( index_fast hops --due ) >/dev/null 2>&1 || true
  ( cmd_tune ) >/dev/null 2>&1 || true
}

_landed_from() { # _landed_from <ID> [<ref>] — review-gate-amend-T-445 § 8: the `Landed-from:` TRAILER of the
  # newest [<ID>] commit on <ref> (default $BASE) that carries one — the commit the card was landed FROM,
  # the one its gate checked. Read by git's own trailer parser (the message's last paragraph), never by
  # a line match: the body copies the card's `## Why` verbatim, and a Why line `Landed-from: <x>` must
  # never count. A re-land commit carries none, so the squash's own trailer is found below it. rc 1 =
  # none. One git log, one awk; the subject must END with [<ID>]; the value must be a full hex id.
  local id="$1" ref="${2:-$BASE}" lf
  lf="$(git -C "$PRIMARY" log --fixed-strings --grep "[$id]" \
      --format='%x01%s%x02%(trailers:key=Landed-from,valueonly,separator=%x20)' "$ref" -- 2>/dev/null | tr -d '\r' \
    | awk -v k="[$id]" '
      substr($0, 1, 1) != "\001" { next }
      { i = index($0, "\002"); s = substr($0, 2, i - 2); v = substr($0, i + 1)
        if (length(s) < length(k) || substr(s, length(s) - length(k) + 1) != k) next
        n = split(v, w, " "); if (n == 0) next
        x = w[n]; if (x ~ /^[0-9a-f]+$/ && (length(x) == 40 || length(x) == 64)) { print x; exit } }')"
  [ -n "$lf" ] || return 1
  printf '%s\n' "$lf"
}

_landed_net() { # _landed_net <ID> [<taskfile>] — review-gate-amend-T-445 § 8: sets _LN_FROM (the commit
  # to read the card's content from, or empty = the branch as before) and _LN_BAD/_LN_RC from
  # landed_content_ok. A card that is not `risk: high` is untouched (part F): the branch tip, as before,
  # so a fix handed off after the squash still heals (safe-landing v1.1 § E). A GATED card whose branch
  # moved after it landed: the later commit is read only when the land gate passes for it NOW (approved,
  # reviewed clean at exactly that tree); otherwise ONE line says so and only the landed commit
  # (Landed-from:) counts — the unread commit is never re-landed onto the base.
  local id="$1" tf="${2:-}" t lf r
  _LN_BAD=""; _LN_RC=0; _LN_FROM=""
  [ -n "$tf" ] || tf="$(task_file "$id" 2>/dev/null)" || tf=""
  if [ -n "$tf" ] && [ "$(fm_get risk "$tf" 2>/dev/null || true)" = high ]; then
    # amend-T-445 § 8 (round 2): a gated card with no Landed-from: trailer has nothing to prove — never
    # the branch, which may hold commits nobody reviewed
    lf="$(_landed_from "$id")" || { _LN_RC=2; return 0; }
    t="$(git -C "$PRIMARY" rev-parse -q --verify "refs/heads/feat/$id^{commit}" 2>/dev/null)" \
      || t="$(git -C "$PRIMARY" rev-parse -q --verify "refs/remotes/origin/feat/$id^{commit}" 2>/dev/null)" || t=""
    if [ -n "$t" ] && [ "$t" != "$lf" ]; then
      # the gate, then the review record's tree = <t>'s tree even under the owner's override: the
      # override passed the gate for the version that landed, never for a commit nobody read
      if r="$(_land_gate "$tf" "$t" plain 2>/dev/null)" && _land_read_tree "$tf" "$t"; then
        _LN_FROM="$t"
      else
        _LN_FROM="$lf"
        printf '⚠ feat/%s moved after it landed (landed %.7s, now %.7s) — only what landed counts; the later commit lands only through its own review\n' "$id" "$lf" "$t"
      fi
    else
      _LN_FROM="$lf"
    fi
    _LN_BAD="$(landed_content_ok "$id" "$BASE" "$_LN_FROM")" || _LN_RC=$?
    return 0
  fi
  _LN_BAD="$(landed_content_ok "$id")" || _LN_RC=$?
  return 0
}

_done_reland() { # _done_reland <ID> <task-file> <paths> [<feat-sha>] — safe-landing.md § 5.2, PRIVATE to cmd_done.
  # Runs in a subshell cd'd to the primary, under the lease cmd_done holds: wave_on and cmd_seal both
  # re-enter it, and INT_TOOK=0 here means nothing in this subshell can ever release it. Restores each
  # mismatching path from the feat tip on today's wave (git rm for a path the tip deleted), makes ONE
  # commit whose subject ends [<ID>] (so landed_sha still finds it; the first squash stays in history)
  # with a `re-land:` body line, then seals. Runs NO suite. rc ≠ 0 → the caller's re-check decides;
  # every failure after wave_on puts the wave back where it stood and returns to $BASE. The seal is a
  # child (`$SELF seal`, re-entering by the exported token) exactly as self_land runs it: this body
  # sits in cmd_done's `( … ) || rc`, where bash ignores set -e for anything run in-process.
  # <feat-sha> (review-gate-amend-T-445 § 8): restore from the commit the card LANDED from, never the
  # branch tip — a commit made to feat/<ID> after the land never rides a re-land onto the base.
  local id="$1" tf="$2" bad="$3" feat subj n keep gone pre nl oifs
  INT_TOOK=0
  nl='
'
  if [ -n "${4:-}" ]; then
    feat="$(git rev-parse -q --verify "$4^{commit}" 2>/dev/null)" || return 1
  else
    feat="$(git rev-parse -q --verify "refs/heads/feat/$id^{commit}" 2>/dev/null)" \
      || feat="$(git rev-parse -q --verify "refs/remotes/origin/feat/$id^{commit}" 2>/dev/null)" || return 1
  fi
  # dirty tree → park + caveat, exactly as land does (the wave checkout needs the dirt gone)
  if ! git diff --quiet || ! git diff --cached --quiet; then
    park "re-land $id" || return 1
    note "⚠ parked your dirt — bash ops/polaris unpark returns it"
  fi
  oifs="$IFS"; IFS="$nl"; set -f
  # shellcheck disable=SC2086 # one path per line, split on newlines only, globbing off
  set -- $bad
  IFS="$oifs"; set +f
  n=$#
  # ONE ls-tree splits the list: what the tip still has is restored, the rest is removed
  keep="$(git --literal-pathspecs -c core.quotepath=off ls-tree -r --name-only "$feat" -- "$@" 2>/dev/null)" || return 1
  gone="$(printf '%s\n\n%s\n' "$keep" "$bad" | awk 'p == 0 && $0 == "" { p = 1; next } p == 0 { k[$0] = 1; next } $0 != "" && !($0 in k)')"
  subj="$(cmd_task_commit_msg "$tf" | sed -n 1p)"
  wave_on
  pre="$(git rev-parse HEAD)"
  if [ -n "$keep" ]; then
    IFS="$nl"; set -f
    # shellcheck disable=SC2086
    set -- $keep
    IFS="$oifs"; set +f
    git --literal-pathspecs checkout -q "$feat" -- "$@" || { git reset -q --hard "$pre"; git checkout -q "$BASE" 2>/dev/null || true; return 1; }
  fi
  if [ -n "$gone" ]; then
    IFS="$nl"; set -f
    # shellcheck disable=SC2086
    set -- $gone
    IFS="$oifs"; set +f
    git --literal-pathspecs rm -q --ignore-unmatch -- "$@" >/dev/null || { git reset -q --hard "$pre"; git checkout -q "$BASE" 2>/dev/null || true; return 1; }
  fi
  if git diff --cached --quiet \
     || ! git commit -q -m "$subj" -m "re-land: $n path(s) did not arrive"; then
    git reset -q --hard "$pre"; git checkout -q "$BASE" 2>/dev/null || true
    return 1
  fi
  # POLARIS_SEAL_NOCHECK: this seal must not run § 6's check again — the caller re-checks itself,
  # and a second mismatch there is the caller's one ⛔ line, never another re-land.
  POLARIS_SEAL_NOCHECK=1 "$SELF" seal
}

cmd_done() { # Integrator only, after the task is landed (squash) or merged (legacy) into BASE
  local id="${1:?usage: polaris done <ID>}"
  # no-dead-ends § 4: a second done on a finished card is a no-op, never a failure — nothing written
  if task_file "$id" done >/dev/null 2>&1; then say "already done — skipped ($id is in done/)"; return 0; fi
  local tf; tf="$(task_file "$id" review)" || die "$id is not in review/"
  # merged? A squash landing (polaris land) is NEVER an ancestor of $BASE, so ancestry alone
  # went blind the day land shipped. Rule 1: the landed commit record — subject suffix [<ID>]
  # in $BASE history. Rule 2 (legacy fallback): feat-branch ancestry, so hand --no-ff merges
  # per MANUAL.md keep working. Both fail → not merged.
  local landed; landed="$(landed_sha "$id" || true)"
  if [ -z "$landed" ]; then
    git -C "$PRIMARY" merge-base --is-ancestor "feat/$id" "$BASE" 2>/dev/null \
      || die "$id is not in $BASE — land it (or merge it), then done"
  fi
  local deltas; deltas="$(fm_list map_delta "$tf" 2>/dev/null || true)"   # BEFORE the mv — path vanishes after
  local pts; pts="$(fm_get points "$tf")"
  # T-169 (ops/contracts/visual-check.md § v2.11): the screen this task changed, read BEFORE the mv
  # for the same reason map_delta is, and the gallery: key that decides whether ANY of it runs. Unset
  # — the house default — and nothing below changes for this repo.
  local gscreen; gscreen="$(fm_get screen "$tf" 2>/dev/null || true)"
  local gal; gal="$(cfg gallery "")"
  # T-137 (ops/contracts/test-surfaces.md § 9): `done` is the ONE writer of ops/SURFACES.tsv, and
  # the task's `surface:` items are the ONE channel into it. Parsed HERE, BEFORE the mv — the
  # review/ path vanishes after it, exactly as map_delta's does. Writing the map from the
  # single-threaded integrator lane is what keeps ops/SURFACES.tsv off every task's files_owned,
  # so invariant 2 never has to reason about a file every task would otherwise share.
  # A bad item is a ⚠ and nothing more — NEVER a die: a coverage row must not be the thing that
  # blocks a landing, and drift already flags the same item while the task sits in ready/.
  local sitems; sitems="$(fm_list surface "$tf" 2>/dev/null || true)"
  local sitem srow rows="" sfirst="" ssurf stests spairs="" stitle="" snl
  snl='
'
  if [ -n "$sitems" ]; then
    stitle="$(fm_get title "$tf" 2>/dev/null || true)"
    while IFS= read -r srow; do                       # the pairs already mapped — the dup test
      [ -z "$srow" ] && continue
      ssurf="${srow%%$POLARIS_TAB*}"; stests="${srow#*$POLARIS_TAB}"; stests="${stests%%$POLARIS_TAB*}"
      spairs="$spairs$ssurf$POLARIS_TAB$stests$snl"
    done <<EOF
$(surfaces_lines)
EOF
    while IFS= read -r sitem; do
      [ -z "$sitem" ] && continue
      if ! srow="$(surface_row_from_item "$sitem" "$id" "$stitle")"; then
        note "⚠ surface row skipped: $sitem — $srow"; continue      # rc 1 puts the reason on stdout
      fi
      ssurf="${srow%%$POLARIS_TAB*}"; stests="${srow#*$POLARIS_TAB}"; stests="${stests%%$POLARIS_TAB*}"
      if match_one "$ssurf" "$stests"; then           # § 7's health check, applied before the write
        note "⚠ surface row skipped: $sitem — tests glob covers its own surface"; continue
      fi
      case "$snl$spairs" in
        *"$snl$ssurf$POLARIS_TAB$stests$snl"*)
          note "⚠ surface row skipped: $sitem — already mapped to $stests"; continue;;
      esac
      spairs="$spairs$ssurf$POLARIS_TAB$stests$snl"
      [ -n "$rows" ] || sfirst="$ssurf"
      rows="$rows$srow$snl"
    done <<EOF
$sitems
EOF
  fi
  # A non-empty map_delta lands as ONE separate docs(map) commit on $BASE (quiet-board contract) —
  # the only base commit any board mutation makes. Require the checkout BEFORE mutating anything,
  # so a wrong branch aborts clean; empty delta commits nothing on $BASE. Surface rows ride the
  # SAME commit and so need the same checkout — the die names whichever of the two you carry, and
  # since 6.6.0 the gallery rides it too. That last one is why the whole block is gated on gallery:
  # being non-empty: a repo that never opted in can still never reach this die.
  if [ -n "$deltas" ] || [ -n "$rows" ] || [ -n "$gal" ]; then
    local br; br="$(git -C "$PRIMARY" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
    if [ "$br" != "$BASE" ]; then
      # no rows ⇒ the 6.3 line, byte for byte; rows ⇒ the die names them, because "map_delta"
      # alone would send the human looking for a map entry the task does not have.
      if [ -z "$rows" ] && [ -z "$gal" ]; then
        die "done: $id carries a map_delta — it lands as a docs(map) commit on $BASE; check out $BASE in the primary first (currently on ${br:-?})"
      fi
      local carries=""
      [ -z "$deltas" ] || carries="a map_delta"
      if [ -n "$rows" ]; then if [ -n "$carries" ]; then carries="$carries + surface rows"; else carries="surface rows"; fi; fi
      if [ -n "$gal" ]; then if [ -n "$carries" ]; then carries="$carries + screens"; else carries="screens"; fi; fi
      die "done: $id carries $carries — they land as ONE docs commit on $BASE; check out $BASE in the primary first (currently on ${br:-?})"
    fi
  fi
  # The lease covers the base commit below, the worktree removal and the branch deletion
  # (ops/contracts/safe-landing.md § 3) — OUTERMOST, before the board mutex. The self-land tail's
  # child `done` re-enters it by token (§ 1); a standalone `done` queues for the lane exactly as
  # `land` does (busy past the bounded wait → the `queued: ` line + rc 3, nothing touched).
  local done_had=""
  if int_mine; then done_had=1; fi
  int_on "done $id" || return $?
  # THE NET (safe-landing.md § 5): inside the lease and BEFORE anything moves or is deleted — the
  # task, the verify stamp, the worktree, the branch — prove the task's files are on $BASE. rc 0 or
  # 2 (nothing to prove) → nothing printed, nothing committed: the normal path, byte for byte. A
  # mismatch re-lands only the missing paths through a wave + seal, then re-checks; still missing →
  # ONE ⛔ line and rc 1, with the task left in review/ and feat/$id kept, because it is the only copy.
  local lc_bad lc_rc=0 lc_from
  _landed_net "$id" "$tf"; lc_bad="$_LN_BAD"; lc_rc="$_LN_RC"; lc_from="$_LN_FROM"
  if [ "$lc_rc" -eq 1 ]; then
    printf '⚠ %s did not fully arrive — re-landing
' "$id"
    ( cd "$PRIMARY" && _done_reland "$id" "$tf" "$lc_bad" "$lc_from" ) || true
    lc_rc=0
    if [ -n "$lc_from" ]; then lc_bad="$(landed_content_ok "$id" "$BASE" "$lc_from")" || lc_rc=$?
    else lc_bad="$(landed_content_ok "$id")" || lc_rc=$?; fi
    if [ "$lc_rc" -eq 1 ]; then
      die "$id still missing from $BASE: $(printf '%s
' "$lc_bad" | awk 'NR <= 5 { printf "%s%s", (NR > 1 ? " " : ""), $0 } END { if (NR > 5) printf " +%d more", NR - 5 }') — branch feat/$id kept"
    fi
  fi
  mutex_on
  mv "$BOARD/review/$id.md" "$BOARD/done/$id.md"
  set_fm status done "$BOARD/done/$id.md"
  # stamp the landed commit onto the task — the durable, human-readable record (rollback's fast
  # path; sweep's stray test). Rides this same board commit; legacy merges have no SHA to stamp.
  [ -n "$landed" ] && fm_stamp landed "$landed" "$BOARD/done/$id.md"
  # apply map_delta so MAP.md never rots (Integrator is its only writer → no conflict)
  local d applied=0 first=""
  while IFS= read -r d; do
    [ -z "$d" ] && continue
    if [ $applied -eq 0 ]; then printf '\n' >> "$OPS/MAP.md"; first="$d"; fi
    printf -- '- %s  (%s, %s)\n' "$d" "$id" "$(date +%F)" >> "$OPS/MAP.md"; applied=1
  done <<EOF
$deltas
EOF
  # T-243 (ops/contracts/save-hops.md § 4): the root map in CLAUDE.md is a projection of MAP.md, so it
  # follows the delta at this same moment and rides the SAME docs(map) commit below — zero new base
  # commits, so the spine's QUIET MAP COUNT stays 1. Three gates, each one needed: a delta was applied;
  # the repo already carries a root map (no marker → CLAUDE.md is never touched, because `where --write`
  # on its own would make a first write); and nobody has uncommitted edits in CLAUDE.md — committing a
  # person's unfinished work is never acceptable, so then MAP.md lands alone. The marker test drops a
  # CR exactly as cmd_where's own does. `where` picks its tree by the current directory, hence the cd:
  # run from inside a worktree it would rewrite that worktree's copy instead of the primary's.
  local wmap=0
  if [ "$applied" -eq 1 ] && [ -f "$PRIMARY/CLAUDE.md" ] \
     && awk '{ sub(/\r$/, "") } $0 == "<!-- polaris:where -->" { f = 1; exit } END { exit !f }' "$PRIMARY/CLAUDE.md" 2>/dev/null \
     && git -C "$PRIMARY" diff --quiet HEAD -- CLAUDE.md 2>/dev/null; then
    ( cd "$PRIMARY" && "$SELF" where --write >/dev/null 2>&1 ) || true
    git -C "$PRIMARY" diff --quiet HEAD -- CLAUDE.md 2>/dev/null || wmap=1   # changed → it joins the commit
  fi
  # T-137 (§ 9): the rows go down beside the map delta — seed the header first (a header-only file
  # is still zero rows everywhere), then append. Plain redirects, so neither the write-time guard
  # (Edit/Write tools) nor check_rules (feat-branch diffs) ever sees this; the RULES `path` rule on
  # ops/SURFACES.tsv guards every OTHER writer, which is the whole point of the guard.
  local sapplied=0 srn=0
  if [ -n "$rows" ]; then
    surfaces_seed
    while IFS= read -r srow; do
      [ -z "$srow" ] && continue
      printf '%s\n' "$srow" >> "$SURFACES"; sapplied=1; srn=$((srn+1))
    done <<EOF
$rows
EOF
    _SURFACES_CACHED=""            # a batch close calls done per task — the next dup test re-reads
  fi
  # T-169 (visual-check.md § v2.11): the curated gallery is published HERE — inside the mutex this
  # function ALREADY holds, under the integration lease cmd_done took above. The self-land tail runs
  # `done` as a SUBPROCESS with a different $$, and it re-enters that lease by token instead of
  # waiting on it: ops/contracts/safe-landing.md § 1. visual_publish writes through a temp name in
  # the same directory so a half-copied PNG is never stageable. Its paths ride the commit below.
  local gapplied=0
  if [ -n "$gal" ]; then
    if visual_publish "$id"; then gapplied=1; fi
  fi
  # ONE base commit for all of them (quiet-board contract). The pathspec goes through the positional
  # params so a path with a space still arrives as one argument; cmd_done is finished with "$@"
  # by here — $1 became $id at the top.
  if [ "$applied" -eq 1 ] || [ "$sapplied" -eq 1 ] || [ "$gapplied" -eq 1 ]; then   # stays on $BASE — pathspec-limited commit, index.lock retry
    local mi mok=0 msubj mkind="docs(map)"
    if [ "$applied" -eq 1 ]; then
      msubj="docs(map): $id $first"; set -- "$OPS/MAP.md"
      if [ "$wmap" -eq 1 ]; then set -- "$@" "$PRIMARY/CLAUDE.md"; fi
      if [ "$sapplied" -eq 1 ]; then set -- "$@" "$SURFACES"; fi
      if [ "$gapplied" -eq 1 ]; then set -- "$@" "$PRIMARY/$gal"; fi
    elif [ "$sapplied" -eq 1 ]; then
      mkind="docs(surfaces)"; msubj="docs(surfaces): $id $sfirst"; set -- "$SURFACES"
      if [ "$gapplied" -eq 1 ]; then set -- "$@" "$PRIMARY/$gal"; fi
    else
      mkind="docs(screens)"; msubj="docs(screens): $id ${gscreen:-misc}"; set -- "$PRIMARY/$gal"
    fi
    for mi in 1 2 3 4 5; do
      if git -C "$PRIMARY" add -- "$@" 2>/dev/null \
         && git -C "$PRIMARY" commit -q -m "$msubj" -- "$@" 2>/dev/null; then mok=1; break; fi
      sleep 0.3
    done
    [ "$mok" -eq 1 ] || { git -C "$PRIMARY" add -- "$@" && git -C "$PRIMARY" commit -q -m "$msubj" -- "$@"; } \
      || die "$mkind commit failed for $id (error above)"
  fi
  evt done "$id" "" "$pts"
  board_commit "chore(board): done $id"
  sync_board
  mutex_off; trap - EXIT
  [ -n "$done_had" ] || trap on_die EXIT    # we took the lease: a die from here still frees it
  rm -f "$PRIMARY/.polaris/verify-stamp/$id" 2>/dev/null || true   # in done/: nothing left to skip (minutes.md § 12)
  board_changed_touch   # freshness beacon for the brain (ops/contracts/brain.md) — best-effort
  # away.md § 7: under an inherited lease (the self-land tail) with another landed task still
  # waiting for its done, the LAST done refreshes — this one only keeps the marker.
  local dwait=""
  [ -n "$done_had" ] && _brain_wait_landed "$id" && dwait=1
  if [ -n "$dwait" ]; then
    touch "$PRIMARY/.polaris/brain-due" 2>/dev/null || true
  else
    brain_refresh_if_present  # v1.1: done mirrors seal — refresh AFTER the touch so the wave close
                              # (land → seal → run-verify → done) ends fresh; ⚠ note on failure, never a red done
  fi
  # THE LAYOUT VERDICT (save-hops.md § 0.5): .polaris/hops-due follows the new base the way the brain
  # does — it is the one file `next` and `triage` READ at the end of a run to learn whether the layout
  # pass is due. Exactly heal's call, after the board commit; never a red done, and until `hops --due`
  # ships (or where no engine is installed) it is a silent no-op. The tune-up's verdict
  # (.polaris/tune-due, tune.md § 2) right after it, the same way. walk-away § 7: in-process, and
  # ONCE per landing — inside the self-land tail with another landed done still to come, that last
  # done writes both (the brain's rule, read once above).
  [ -n "$dwait" ] || _verdicts_refresh
  # THE removal goes through wt_remove (ops/contracts/worktree-liveness.md, the `done` row) — this
  # is the line that killed ARC-428 back when it forced the removal. clean+idle ⇒ removed,
  # rc 0 · dirty+idle ⇒ archived to .polaris/wt-archive/<ID>-<epoch>, rc 2 · LIVE ⇒ LEFT, rc 1,
  # whatever the dirt: a session is typing in there and nothing of ours is worth its work.
  local wtrc=0
  wt_remove "$id" done || wtrc=$?
  # LOCAL tip before the branch dies — a squash-landed branch is never an ancestor of $BASE,
  # so remote cleanup proves the remote is ours by TIP EQUALITY with this SHA instead.
  local ltip; ltip="$(git -C "$PRIMARY" rev-parse -q --verify "refs/heads/feat/$id" 2>/dev/null || true)"
  # the local branch dies ONLY after a removal (rc 0) or an archive (rc 2). A LEFT worktree keeps
  # it: git cannot delete a checked-out branch anyway, and the builder standing in it may still
  # need it. sweep --fix finishes both once the beat goes quiet.
  if [ "$wtrc" -eq 1 ]; then
    note "branch feat/$id kept — checked out in a live worktree; sweep --fix finishes the cleanup once idle"
  else
    git -C "$PRIMARY" branch -q -D "feat/$id" 2>/dev/null || true
  fi
  # handoff pushed feat/<ID> to origin; a landed task must not leave a dead branch there —
  # that is how a sprint turns into a wall of stale branches on the host. Delete only when the
  # remote tip == the local tip we just landed from (squash landings), or is provably in $BASE
  # (legacy merges); a diverged tip is left for sweep to flag, never lost.
  # push: end (hour.md § 2) pushed no feat/<ID>, so there is nothing to ask origin about or delete:
  # no ls-remote, no remote delete. pr mode and push: wave keep today's cleanup byte for byte.
  local remote_note=""
  publish_resolve; [ "$PUB" = "pr" ] || _push_resolve
  if has_remote && { [ "$PUB" = "pr" ] || [ "$PUSH" != "end" ]; }; then
    local rsha; rsha="$(git -C "$PRIMARY" ls-remote origin "refs/heads/feat/$id" 2>/dev/null | cut -f1)"
    if [ -n "$rsha" ]; then
      if [ -n "$ltip" ] && [ "$rsha" = "$ltip" ]; then
        git -C "$PRIMARY" push -q origin ":refs/heads/feat/$id" 2>/dev/null && remote_note=" (local+remote)" || true
      elif git -C "$PRIMARY" cat-file -e "$rsha" 2>/dev/null \
         && git -C "$PRIMARY" merge-base --is-ancestor "$rsha" "$BASE" 2>/dev/null; then
        git -C "$PRIMARY" push -q origin ":refs/heads/feat/$id" 2>/dev/null && remote_note=" (local+remote)" || true
      else
        # Two lines, never `&&` — a human pastes this, and PowerShell has no chain operators.
        note "⚠ origin/feat/$id tip is not in $BASE — left in place. Inspect with these two lines:"
        note "  git fetch origin feat/$id"
        note "  git log $BASE..FETCH_HEAD"
      fi
    fi
  fi
  lock_drop "$id"; [ "$CLAIM_MODE" = "claim-branch" ] && claim_branch_drop "$id"
  [ -n "$done_had" ] || int_off     # the lane work is over — release only what we took
  # the closing line tells the truth about the two outcomes — under landing: self a builder's own
  # worktree is live by definition, so "cleaned" would be a lie on the commonest path of all.
  local swept="lock, worktree, branch$remote_note cleaned"
  [ "$wtrc" -eq 1 ] && swept="lock cleaned · live worktree + branch feat/$id left for sweep --fix" || true
  say "$id → done/ · $swept$( [ $applied -eq 1 ] && echo ' · map_delta applied')$( [ $sapplied -eq 1 ] && echo " · $srn surface row(s) written")"
}

# ------------------------------------------------- clean history (land · seal)
# The history model: one rich squash commit per task (`land`), one tagged --no-ff summary merge
# per sprint (`seal`). `history` reads it back; `rollback` reverts it. Contract:
# ops/contracts/clean-history.md — applies forward only; existing history is never rewritten.

cmd_task_commit_msg() { # task-commit-msg <task-file> — the task's landed-commit message on stdout.
  # PURE: reads one file, mutates NOTHING. `land` is the consumer — commit quality is authored at
  # grooming time (## Why, scope:, checkboxes, Notes), not improvised at merge time.
  local tf="${1:?usage: polaris task-commit-msg <task-file>}"
  [ -f "$tf" ] || die "no such task file: $tf"
  local id title ttype ctype scope first why crit notes files
  id="$(fm_get id "$tf")"; [ -n "$id" ] || die "no id: in frontmatter — not a task file? $tf"
  title="$(fm_get title "$tf")"
  ttype="$(fm_get type "$tf")"
  case "$ttype" in            # type map per clean-history v2.2; spike/missing/unknown → chore
    feature) ctype=feat;;
    bug)     ctype=fix;;
    test)    ctype=test;;
    docs)    ctype=docs;;
    *)       ctype=chore;;
  esac
  scope="$(fm_get scope "$tf")"
  if [ -z "$scope" ]; then    # fallback: first path component of the first files_owned entry
    first="$(fm_list files_owned "$tf" | head -1)"
    scope="${first%%/*}"
  fi
  # Why body: between the ## Why heading (legacy ## Why this exists accepted — pre-5.12 boards)
  # and the next ## heading, blank edges trimmed. Lands in the commit body VERBATIM.
  why="$(awk '
    /^## Why[ \t\r]*$/ || /^## Why this exists[ \t\r]*$/ { on=1; next }
    on && /^## / { exit }
    on { sub(/\r$/,""); if (!got && $0 ~ /^[ \t]*$/) next; got=1; print }
  ' "$tf")"
  # What changed: the acceptance checkboxes, "- [ ] "/"- [x] " marker stripped
  crit="$(awk '
    /^## Acceptance/ { on=1; next }
    on && /^## / { on=0 }
    on && /^[ \t]*- \[[ xX]\]/ { sub(/\r$/,""); sub(/^[ \t]*- \[[ xX]\][ \t]*/,""); print "- " $0 }
  ' "$tf")"
  # Notes: the Builder discoveries — "- " lines only, comment lines and ⛔ traffic filtered out
  notes="$(awk '
    /^## Notes/ { on=1; next }
    on && /^## / { on=0 }
    on && /^[ \t]*- / {
      sub(/\r$/,"")
      if (index($0, "<!--")) next
      if (index($0, "⛔")) next
      sub(/^[ \t]*/,""); print
    }
  ' "$tf")"
  files="$(fm_list files_owned "$tf" | awk 'NR>1 {printf ", "} {printf "%s", $0} END {printf "\n"}')"
  printf '%s(%s): %s [%s]\n\n' "$ctype" "$scope" "$title" "$id"
  [ -n "$why" ] && printf '%s\n\n' "$why"
  printf 'What changed:\n'
  [ -n "$crit" ] && printf '%s\n' "$crit"
  printf '\n'
  [ -n "$notes" ] && printf 'Notes:\n%s\n\n' "$notes"
  printf 'Files: %s\n' "$files"
}

in_primary() { # land/seal mutate the branch checked out in CWD — only the primary checkout
  # qualifies (in a Builder worktree they would mangle a feat branch). Both sides go through the
  # same `cd && pwd -P`, so macOS /tmp symlinks and Git Bash drive-style paths compare equal.
  local top; top="$(git rev-parse --show-toplevel 2>/dev/null)" || return 1
  [ "$(cd "$top" 2>/dev/null && pwd -P)" = "$(cd "$PRIMARY" 2>/dev/null && pwd -P)" ]
}


suite_stamp_carry() { # suite_stamp_carry <tested-sha> <scope> — T-123 (verification-tiering.md
  # § v2): express runs the suite at step 3 and used to throw the verdict away, so the next
  # `finish` re-ran the identical suite over the identical tree — measured at ~20 wasted minutes per
  # task. This carries the verdict forward: it writes .polaris/suite-stamp in exactly the shape
  # cmd_qa writes and reads ("<HEAD-sha> <epoch> <scope>", T-137 / test-surfaces.md § 6 D5), and
  # ONLY when the carry is provably honest — tree clean · <tested-sha> an ancestor of HEAD ·
  # nothing changed since it outside the reports dir, ops/MAP.md and ops/SURFACES.tsv (the three
  # things seal and done write AFTER the suite ran). Anything else withholds the stamp and says so:
  # finish then re-runs the suite, which is cheap next to blessing a commit nobody tested.
  # <scope> is `full` | `scoped` — WHAT the suite proved, not merely that it was green. An EMPTY
  # scope withholds too: a caller with a tested sha but nothing to say about its breadth would
  # otherwise write a 2-field stamp, which every reader charitably reads as `full`. Fail closed —
  # the field is being ADDED here, no existing conservatism is being relaxed.
  # NEVER changes the caller's exit status.
  local tested="${1:-}" scope="${2:-}" head dirty rel changed extra
  [ -n "$tested" ] || return 0
  head="$(git -C "$PRIMARY" rev-parse HEAD 2>/dev/null || echo none)"
  [ "$head" = "none" ] && return 0
  dirty="$(git -C "$PRIMARY" status --porcelain 2>/dev/null | head -1)"
  rel="$(cfg reports docs/sprints)"; rel="${rel%/}"; [ -n "$rel" ] || rel="docs/sprints"
  if [ -n "$scope" ] && [ -z "$dirty" ] && git -C "$PRIMARY" merge-base --is-ancestor "$tested" "$head" 2>/dev/null; then
    changed="$(git -C "$PRIMARY" diff --name-only "$tested" "$head" 2>/dev/null || true)"
    extra="$(printf '%s\n' "$changed" | grep -v '^[[:space:]]*$' | grep -v "^$rel/" | grep -vx 'ops/MAP.md' | grep -vx 'ops/SURFACES.tsv' || true)"
    if [ -z "$extra" ]; then
      mkdir -p "$PRIMARY/.polaris" 2>/dev/null || true
      printf '%s %s %s\n' "$head" "$(date +%s)" "$scope" > "$PRIMARY/.polaris/suite-stamp" 2>/dev/null || true
      return 0
    fi
  fi
  note "⚠ suite stamp withheld — HEAD gained more than the sprint report since the suite ran; finish will re-run it"
  return 0
}

_land_hand() { # _land_hand <taskfile> <scope> — rc 0 when the card carries the owner's HAND-recorded
  # entry for <scope>: approved_entries prints it as exactly `<scope>|-` (the shape `approve <ID>
  # <scope> -m` writes). A plan-stamped entry never counts (review-gate-amend-T-443 § 2, amend-T-445).
  local ap ent
  declare -F approved_entries >/dev/null 2>&1 || return 1
  ap="$(approved_entries "$1" 2>/dev/null)" || return 1
  while IFS= read -r ent; do
    [ "$ent" = "$2|-" ] && return 0
  done <<EOF
$ap
EOF
  return 1
}

_land_announce() { # _land_announce <taskfile> <ID> — prints approve-once § 4's `approved:` line when <ID> is
  # risk: high and plan_covers passes THROUGH its plan's record (the same test as builder.sh
  # _handoff_away_yes), unless the lease was taken by self_land for this card — it prints the line and
  # writes the event itself. Nothing otherwise (a hand-entry card, autonomy: standard, an ungated card).
  local tf="$1" id="$2" why=""
  [ "$(fm_get risk "$tf" 2>/dev/null || true)" = high ] || return 0
  plan_covers "$tf" >/dev/null 2>&1 || return 0
  _plan_record_covers "$tf" || return 0
  read -r why < "$LOCKS/.int-lease/why" 2>/dev/null || why=""
  [ "$why" = "self-land $id" ] && return 0
  printf 'approved: %s lands on plan %s'"'"'s approval (risk: high) — the close names it\n' "$id" "$_PLAN_REC_SLUG"
}

_land_refuse() { # _land_refuse <ID> <reasons> — one `⛔ land refused: <ID> — <reason>` line per reason, exit 1
  local l
  while IFS= read -r l; do
    [ -n "$l" ] && printf '⛔ land refused: %s — %s\n' "$1" "$l" >&2
  done <<EOF
$2
EOF
  exit 1
}

_land_gate() { # _land_gate <taskfile> <tip> <plain|express> — review-gate.md § 4 + amend-T-445: rc 0 =
  # may land · rc 1 + ONE reason line on stdout (the caller prints `land refused: <ID> — <reason>`).
  # A card that is not `risk: high` returns 0 at once, nothing asked (part F: byte-unchanged). A gated
  # card: the approval first — plan_covers rc 0; for plain land ONLY, when plan_covers refused with
  # exactly `autonomy: standard`, the owner's hand-recorded `merge` entry also counts — then
  # _review_gate, then the tree the review read must be the tree of <tip>, the exact commit the caller
  # merges. Every doubt (no lib, no temp file, an empty record tree) is a refusal.
  local tf="$1" tip="$2" mode="${3:-plain}" id r tt nl=$'\n'
  [ "$(fm_get risk "$tf" 2>/dev/null || true)" = high ] || return 0
  id="${tf##*/}"; id="${id%.md}"
  if ! r="$(plan_covers "$tf" 2>/dev/null)"; then
    if [ "$mode" = plain ] && [ "$r" = "autonomy: standard" ]; then
      # amend-T-445 § 2: the owner's hand entries stand in for plan_covers here — `merge`, and one
      # `need:<v>` per known value of the card's needs: list (schema, dependency, delete). One reason
      # line per missing entry, all of them at once.
      tt=""
      _land_hand "$tf" merge || tt="autonomy: standard — the owner's yes is needed: bash ops/polaris approve $id merge -m \"<their words>\""
      while IFS= read -r r; do
        case "$r" in schema|dependency|delete) ;; *) continue;; esac
        _land_hand "$tf" "need:$r" && continue
        tt="${tt:+$tt$nl}autonomy: standard — the owner's yes is needed for need:$r: bash ops/polaris approve $id need:$r -m \"<their words>\""
      done <<EOF
$(fm_list needs "$tf" 2>/dev/null || true)
EOF
      [ -z "$tt" ] || { printf '%s\n' "$tt"; return 1; }
    else
      printf '%s\n' "${r:-plan_covers refused — fail closed}"; return 1
    fi
  fi
  declare -F _review_gate >/dev/null 2>&1 || . "$OPS_DIR/lib/review.sh" 2>/dev/null || true
  declare -F _review_gate >/dev/null 2>&1 || { printf '%s\n' "review lib missing (ops/lib/review.sh) — re-run the installer"; return 1; }
  _RV_TREE=""; _RV_N=""
  r="$(mktemp 2>/dev/null)" || { printf '%s\n' "review record unreadable — fail closed"; return 1; }
  # a STATEMENT, never $( ): the _RV_* the gate read must survive into this frame
  if ! _review_gate "$tf" > "$r" 2>/dev/null; then
    tt="$(sed -n 1p "$r" 2>/dev/null)"; rm -f "$r"
    printf '%s\n' "${tt:-review record unreadable — fail closed}"; return 1
  fi
  rm -f "$r"
  # the owner's override (§ 4.1) passes before any record is read: there is no reviewed tree to match
  _land_hand "$tf" review && return 0
  tt="$(git -C "$PRIMARY" rev-parse -q --verify "$tip^{tree}" 2>/dev/null)" || tt=""
  if [ -z "$tt" ] || [ -z "${_RV_TREE:-}" ] || [ "$tt" != "$_RV_TREE" ]; then
    printf 'review is stale — feat/%s changed since round %s was read\n' "$id" "${_RV_N:-?}"
    return 1
  fi
  return 0
}

_land_read_tree() { # _land_read_tree <taskfile> <tip> — rc 0 when the card is not `risk: high`, or its review
  # record's last round read exactly <tip>'s tree. Asked AFTER _land_gate passed, wherever a LATER commit
  # than the one that landed would reach the base (the update land, done, the seal's net): the owner's
  # review override (§ 4.1) skips the gate's tree match, and it answered for the landed version only.
  local tf="$1" tip="$2" id tt
  _RV_N=""
  [ "$(fm_get risk "$tf" 2>/dev/null || true)" = high ] || return 0
  id="${tf##*/}"; id="${id%.md}"
  declare -F _review_last >/dev/null 2>&1 || . "$OPS_DIR/lib/review.sh" 2>/dev/null || true
  declare -F _review_last >/dev/null 2>&1 || return 1
  _RV_TREE=""
  _review_last "$id" >/dev/null 2>&1 || return 1
  tt="$(git -C "$PRIMARY" rev-parse -q --verify "$tip^{tree}" 2>/dev/null)" || return 1
  [ -n "${_RV_TREE:-}" ] && [ "$tt" = "$_RV_TREE" ]
}

cmd_land() { # land <ID> — Integrator, primary checkout, ON the integrate branch: audit, then
  # squash feat/<ID> into exactly ONE commit whose message comes from the task file. Makes NO
  # board write, NO evt, NO board commit — a red task unwinds with a single
  # `git reset --hard HEAD~1`, nothing uncommitted at stake. The landed record IS the commit
  # (subject suffix [<ID>] + Landed-from trailer); `done` stamps it onto the task later.
  # land --express <ID> routes to the one-pass lane (ops/contracts/express-lane.md).
  # shared-checkout v1 (T-058): the body runs under the integration lease — ONE shared lane,
  # int_on first (a busy lane past the bounded wait → its `queued: ` line + rc 3, nothing
  # mutated), released on every exit. A dirty tree parks instead of dying; on $BASE wave_on
  # creates/ff-reuses/adopts today's integrate/<date>; a re-land of an already-landed ID skips
  # with rc 0 — two integrators never die on each other's completed work.
  if [ "${1:-}" = "--express" ]; then
    shift
    cmd_land_express "${1:?usage: polaris land --express <ID>}" || return $?
    return 0
  fi
  local id="${1:?usage: polaris land <ID>}"
  in_primary || die "land mutates the checked-out branch — run it in the primary checkout, never a worktree"
  # lease is OUTERMOST (shared-checkout lock ordering). Nested calls (express) re-enter rc 0;
  # only the frame that took it releases on success paths — a die releases regardless, because
  # the process is over either way. STATEMENT-LEVEL call, never $( ): the EXIT trap it arms
  # would self-release inside a subshell.
  local land_had=""
  if int_mine; then land_had=1; fi
  int_on "land $id" || return $?
  # idempotence gate 1: already in $BASE (a sealed earlier wave — the task may even be done/) →
  # skip BEFORE the review/ gate can die on another integrator's completed work. Nothing mutated.
  local lold lnew
  if landed_sha "$id" >/dev/null; then
    [ -n "$land_had" ] || int_off
    say "already landed — skipped ($id is in $BASE history)"
    # no-dead-ends § 1: the card's branch moved after the version in $BASE landed — the rest is a fix
    # card's job (that wave is sealed); nothing lands here, so no gate is asked
    lold="$(_landed_from "$id")" || lold=""
    lnew="$(git rev-parse -q --verify "refs/heads/feat/$id^{commit}" 2>/dev/null)" || lnew=""
    if [ -n "$lold" ] && [ -n "$lnew" ] && [ "$lold" != "$lnew" ]; then
      printf '   feat/%s moved since it landed (%.7s → %.7s) — file a fix card for the rest (fixes: %s)\n' "$id" "$lold" "$lnew" "$id"
    fi
    return 0
  fi
  local tf; tf="$(task_file "$id" review)" || { int_off; die "$id is not in review/ — only handed-off work lands"; }
  local tip; tip="$(git rev-parse -q --verify "refs/heads/feat/$id")" || { int_off; die "no local branch feat/$id"; }
  # review-gate.md § 4: a gated card is refused here, before park/wave_on, so nothing moves. The gate
  # checks the reviewed tree against $tip — the sha resolved ONCE above — and everything below (audit,
  # squash) reads $tip, never the name feat/<ID>: a commit made to the branch after this answer cannot land.
  local lgr; lgr="$(_land_gate "$tf" "$tip" plain)" || { int_off; _land_refuse "$id" "$lgr"; }
  # dirty tree → park + caveat + proceed (BEFORE wave_on — the checkout needs the dirt gone);
  # park refused → the old die verbatim, tree untouched.
  if ! git diff --quiet || ! git diff --cached --quiet; then
    if park "land $id"; then
      note "⚠ parked your dirt — bash ops/polaris unpark returns it"
    else
      int_off
      die "working tree not clean — a conflict must be able to reset --hard safely"
    fi
  fi
  local br; br="$(git rev-parse --abbrev-ref HEAD)"
  if [ "$br" = "$BASE" ]; then
    wave_on      # create · ff-reuse · adopt today's integrate/<date> — replaces the on-$BASE die
    br="$(git rev-parse --abbrev-ref HEAD)"
  fi
  # idempotence gate 2: already on THIS wave branch (an adopted wave, or a re-run mid-wave) →
  # skip; the earlier landing pass already did the work.
  # no-dead-ends § 1: the version on this wave (its Landed-from:) is compared with $tip. The same tip,
  # or no trailer → today's skip. A newer tip lands ON TOP as an update commit — it already passed
  # _land_gate above against $tip, and below it passes the same audit, rules and squash as any land.
  local lupd=""
  if landed_sha "$id" HEAD >/dev/null; then
    lold="$(_landed_from "$id" HEAD)" || lold=""
    if [ -z "$lold" ] || [ "$lold" = "$tip" ]; then
      [ -n "$land_had" ] || int_off
      say "already landed — skipped ($id is on $br)"
      return 0
    fi
    # the owner's review override (§ 4.1) answered for the version that landed, never for a later one:
    # an update of a gated card needs a review record of exactly $tip's tree
    if ! _land_read_tree "$tf" "$tip"; then
      int_off
      case "${_RV_N:-0}" in
        0) _land_refuse "$id" "no review yet (round 1 of $(_review_rounds 2>/dev/null || echo '?'))";;
        *) _land_refuse "$id" "review is stale — feat/$id changed since round $_RV_N was read";;
      esac
    fi
    lupd=1
  fi
  # audit BEFORE any merge — ownership + rules on the feat branch, exactly as `polaris audit`
  check_ownership "$tf" "$tip"
  check_rules "$tip" "$id"         # ID threaded: an `ask` rule cleared by <ID>'s approved: list
  # build the message BEFORE the merge, so no failure path can strand staged state
  local msgf; msgf="$(mktemp)"
  if [ -n "$lupd" ]; then
    # ` (update)` joins the first line BEFORE the [<ID>] suffix: every reader of a landing (landed_sha,
    # _landed_from, the seal's bullets) keys on a subject that ENDS with [<ID>]
    cmd_task_commit_msg "$tf" | awk -v k=" [$id]" 'NR == 1 && length($0) > length(k) && substr($0, length($0) - length(k) + 1) == k {
        $0 = substr($0, 1, length($0) - length(k)) " (update)" k } { print }' > "$msgf"
  else
    cmd_task_commit_msg "$tf" > "$msgf"
  fi
  printf '\nLanded-from: %s\n' "$tip" >> "$msgf"
  # git 2.53 narrates a squash even under -q: "Squash commit -- not updating HEAD" on stdout AND, on a
  # divergent merge, "Automatic merge went well; stopped before committing as requested" on STDERR.
  # Silence BOTH on success; on a real conflict re-emit the captured stderr so the failure still
  # surfaces, then kick back. --express shares this path (one fix, both). (clean-history v2.2)
  local mergeerr mok=0
  mergeerr="$(mktemp)"
  if [ -n "$lupd" ]; then
    # an update: the wave already holds the landed version, so only the step from it to $tip is applied
    # (amend-T-471 § 2) — grown from it or not. A squash would merge from the old base and keep lines only
    # the landed version had, a mix nobody reviewed. A step that does not apply is refused, never mixed.
    if git diff --quiet "$lold" "$tip" -- 2>/dev/null; then mok=1
    elif git diff --binary "$lold" "$tip" -- 2>/dev/null | git apply -q --index --3way >/dev/null 2>"$mergeerr"; then mok=1
    else
      rm -f "$mergeerr" "$msgf"
      git reset -q --hard                 # the wave as it was, tree clean
      int_off
      _land_refuse "$id" "its current tip $(printf '%.7s' "$tip") does not apply on top of the landed version $(printf '%.7s' "$lold") — file a fix card for the rest (fixes: $id)"
    fi
  elif git merge --squash -q "$tip" >/dev/null 2>"$mergeerr"; then
    mok=1
  fi
  if [ "$mok" -eq 0 ]; then
    cat "$mergeerr" >&2                 # real conflict output stays visible on the failure path
    rm -f "$mergeerr"
    git reset -q --hard                 # restore the integrate HEAD, tree clean
    rm -f "$msgf"
    cmd_kickback "$id" -m "squash conflict — planning bug"
    int_off      # kickback's `trap - EXIT` disarmed the on_die net — release the lease by hand
    die "squash conflict — $br restored, $id kicked back to active/"
  fi
  rm -f "$mergeerr"
  if git diff --cached --quiet; then
    git reset -q --hard; rm -f "$msgf"
    if [ -n "$lupd" ]; then
      [ -n "$land_had" ] || int_off
      say "already landed — skipped ($id is on $br; its current tip $(printf '%.7s' "$tip") adds nothing)"
      return 0
    fi
    int_off
    die "feat/$id brings no changes over $br — nothing to land (your call: kickback it, or done it by hand)"
  fi
  [ -z "$lupd" ] || printf 'landed an older version of %s (%.7s) — landing its current tip %.7s on top\n' "$id" "$lold" "$tip"
  git commit -q -F "$msgf" || { rm -f "$msgf"; git reset -q --hard; int_off; die "commit failed — squash unwound, $br clean"; }
  rm -f "$msgf"
  # re-stamp the lease after the land (worktree-liveness.md § steals): a drain of many tasks, or a
  # slow suite around this one, must never let an ALIVE integrator look abandoned to the steal.
  [ -n "${INT_HELD:-}" ] && date +%s > "$LOCKS/.int-lease/epoch" 2>/dev/null || true
  # amend-T-445 § 9: a covered high-risk card landed by the lane (after its clean review) gets approve-once
  # § 4's line and ONE away-yes event here, after the land went through. self_land prints both itself on
  # the handoff path, so under its lease (why `self-land <ID>`) land stays silent — once per landing.
  local ann; ann="$(_land_announce "$tf" "$id")"
  if [ -n "$ann" ]; then
    mutex_on
    evt away-yes "$id"
    board_commit "chore(board): away-yes $id"
    sync_board
    mutex_off              # the EXIT trap stays: int_on armed on_die for the lease still held
  fi
  [ -n "$land_had" ] || int_off        # our lane work is done; a nested (express) hold stays held
  say "landed $id on $br — $(git log -1 --format=%s)"
  [ -z "$ann" ] || printf '%s\n' "$ann"
  note "goes red on the suite? unwind: git reset --hard HEAD~1   ·   bounce: polaris kickback $id -m \"<why>\""
}

cmd_land_express() { # land --express <ID> — ops/contracts/express-lane.md: the integrator's whole
  # long path for the SINGLE-task case, in one pass: integrate branch → audit+land → ONE full
  # CONVENTIONS suite → run-verify → seal → done → branch cleanup. Express collapses SESSIONS,
  # never checks — every gate of the long path runs exactly as it does there. Four pinned
  # refusals below die BEFORE step 1, mutating nothing; `finish` stays the mandatory finish line.
  local id="$1"
  local tf other f ex
  # refusal: express lands exactly one task — <ID> must be review/'s ONLY occupant
  tf="$(task_file "$id" review)" || die "express lands exactly one task — $id is not in review/; hand it off first"
  other=""
  for f in "$BOARD/review/"*.md; do
    [ -e "$f" ] || continue
    case "$f" in */"$id".md) ;; *) other="$(basename "$f" .md)";; esac
  done
  [ -z "$other" ] || die "express lands exactly one task — review/ also holds $other; run the full integrate/land/seal path"
  # refusal: plan_covers (one-yes.md section 2) — the human gate stays human unless the approved plan covers it
  ex="$(plan_covers "$tf" 2>/dev/null)" || die "express refused: $ex — integrate it by hand with the human in the loop"
  # refusal: the express: knob — auto (default; unset = auto) | off; unknown warns once and
  # fails to the full ceremony (off is the safe side)
  ex="$(cfg express auto)"
  case "$ex" in
    auto) ;;
    off)  die "express: off — CONVENTIONS disables the express lane; run the full ceremony";;
    *)    printf "   ⚠ express: '%s' unknown (auto | off) — behaving as off\n" "$ex" >&2
          die "express: off (an unknown value behaves as off) — run the full ceremony";;
  esac
  # context — the same preconditions land/seal enforce: primary checkout, ON <base>
  in_primary || die "express runs in the primary checkout — cd \"$PRIMARY\" first"
  local br; br="$(git rev-parse --abbrev-ref HEAD)"
  [ "$br" = "$BASE" ] || die "express starts ON $BASE — you are on $br"
  # review-gate.md § 4: after every express refusal, the review gate — before the lease and the wave, so a refused card moves
  # nothing. cmd_land asks it again against the one tip it merges (the tree match lives there).
  ex="$(_land_gate "$tf" "$(git rev-parse -q --verify "refs/heads/feat/$id" 2>/dev/null || true)" express)" \
    || _land_refuse "$id" "$ex"
  # step 0 (express-lane v2, shared-checkout): the integration lease. The four refusals above
  # stay BEFORE it on purpose — a doomed express must refuse instantly, never queue on a busy
  # lane. Busy past the bounded wait → int_on's `queued: ` line + rc 3, nothing mutated.
  local ex_had=""
  if int_mine; then ex_had=1; fi
  int_on "land --express $id" || return $?
  # dirty tree → park + caveat + proceed; park refused → v1's die verbatim, tree untouched
  if ! git diff --quiet || ! git diff --cached --quiet; then
    if park "land --express $id"; then
      note "⚠ parked your dirt — bash ops/polaris unpark returns it"
    else
      int_off
      die "working tree not clean — commit or stash first"
    fi
  fi
  # step 1 (express-lane v2): today's wave via wave_on — create from $BASE · ff-reuse · ADOPT an
  # open non-ff wave. The v1 "finish that wave by hand first" die is deleted.
  local date; date="$(date +%F)"
  wave_on
  # step 2: audit + land — existing cmd_land semantics, unchanged (re-enters the lease, rc 0;
  # an already-landed <ID> skips there and express continues to the still-pending steps)
  # The wave tip BEFORE the land is what a red unwinds to (safe-landing.md § 3) — never HEAD~1, which
  # drops someone else's commit when the land was skipped as already landed.
  local pre; pre="$(git rev-parse HEAD)"
  cmd_land "$id"
  # step 3: the CONVENTIONS suite, ONCE (same set as qa). Red → unwind the land, kick the
  # task back carrying the failing tail, die — the board never keeps a green it didn't earn.
  # T-137 (ops/contracts/test-surfaces.md § 6): the `test` iteration — and ONLY it — asks the same
  # two core.sh functions cmd_qa asks, so a scoped `qa` and an express land can never disagree
  # about what was proven. The two loops stay SEPARATE on purpose — express re-stamps the lease
  # per command and unwinds the land on red, which qa does neither of; it is the SELECTION that is
  # shared, never the loop. `test_select:` unset (every repo until it maps a surface) ⇒ this block
  # is inert and express is byte-identical to 6.3. Express never takes --full — it takes no flags
  # at all; `qa --full` afterwards is the escape hatch.
  local k c out tailtxt
  local ex_ran=0 ex_t0 ex_t1 ex_tested="" ex_scope="" ex_cmds ex_paths ex_why ex_p ex_m=0 ex_n ex_selected
  local ex_depth="" ex_dwhy="" ex_depth_skip=0 ex_dcsf="" ex_dline ex_plan ex_taskid ex_pf ex_uiskip=0
  ex_t0="$(date +%s)"
  out="$(mktemp)"
  ex_paths="$(mktemp)"
  # test-depth.md § 4: the SAME whole-suite gate `qa` runs, ahead of the per-key loop below —
  # <ID>'s own task file is the one taskfile (express lands exactly one). none/look skip the WHOLE
  # loop; scoped/full fall through UNCHANGED — the loop's own test_select scoping just below stays
  # the separate, finer decision it always was.
  ex_dcsf="$(mktemp)"
  if surface_change_set > "$ex_dcsf"; then
    ex_dline="$(depth_for "$tf" < "$ex_dcsf")"
    ex_depth="${ex_dline%%$POLARIS_TAB*}"; ex_dwhy="${ex_dline#*$POLARIS_TAB}"
  fi
  if [ "$ex_depth" = none ] || [ "$ex_depth" = look ]; then
    note "depth: $ex_depth — $ex_dwhy"
    ex_scope="$ex_depth"; ex_depth_skip=1
  else
  [ -z "$ex_depth" ] || depth_line_say "$ex_depth" "$ex_dwhy"
  # walk-away § 6: at `ui` only lint and typecheck run — test, build and uat are skipped, said once
  # (the same _ui_skip_say qa uses), and the stamp says `proven ui`.
  if [ "$ex_depth" = ui ]; then _ui_skip_say; ex_scope=ui; ex_uiskip=1; fi
  # hour.md § 3: the suite loop takes the machine's heavy slot ONCE, at its first real key, and lets
  # it go right after the loop (or before the red unwind) — lease → heavy, never the other way.
  local ex_heavy=""
  for k in test lint typecheck build uat; do
    c="$(cfg "$k" "")"
    [ -z "$c" ] && continue
    if [ "$ex_uiskip" -eq 1 ]; then case "$k" in test|build|uat) continue;; esac; fi
    [ -n "$ex_heavy" ] || { _heavy_on "land --express $id suite"; ex_heavy=1; }
    if [ "$k" = uat ] && [ "$ex_depth" = scoped ]; then uat_deferred_say; continue; fi
    ex_cmds="$c"; ex_selected=0
    if [ "$k" = "test" ] && { [ -n "$(cfg test_select "")" ] || [ "$(cfg test_related "")" != "-" ]; }; then
      if surface_change_set > "$ex_paths"; then
        if ex_why="$(test_select_for "$ex_paths")"; then
          ex_cmds="$ex_why"; ex_m=0; ex_n=0; ex_selected=1
          while IFS= read -r ex_p; do if [ -n "$ex_p" ]; then ex_m=$((ex_m+1)); fi; done <<EOF
$ex_cmds
EOF
          while IFS= read -r ex_p; do if [ -n "$ex_p" ]; then ex_n=$((ex_n+1)); fi; done < "$ex_paths"
          note "test — scoped to $ex_m command(s): $ex_n changed path(s) all mapped (qa --full runs test: verbatim)"
        else
          # the reason comes back in surface_select_cmd's vocabulary — say it in the human's
          case "$ex_why" in
            'no rows')     ex_why='ops/SURFACES.tsv has no rows';;
            'unmapped: '*) ex_why="${ex_why#unmapped: }"; ex_p="${ex_why%% *}"
                           ex_why="$ex_p has no ops/SURFACES.tsv row${ex_why#"$ex_p"}";;
          esac
          if [ -n "$(cfg test_select "")" ]; then note "test — running the whole suite: $ex_why"; fi
        fi
      else
        [ -z "$(cfg test_select "")" ] || note "test — running the whole suite: no proven baseline on $BASE (no stamp, --force, or a stamp that is not an ancestor)"
      fi
    fi
    while IFS= read -r c; do
      [ -z "$c" ] && continue
      ex_ran=$((ex_ran+1))
      if ( cd "$PRIMARY" && bash -c "$c" ) >"$out" 2>&1; then
        # the suite is the longest thing the lane ever does — re-stamp after EACH command so a
        # 13-minute test run stays visibly alive to the pid-aware steal (worktree-liveness.md)
        [ -n "${INT_HELD:-}" ] && date +%s > "$LOCKS/.int-lease/epoch" 2>/dev/null || true
      else
        printf '⛔ %s — RED: %s\n' "$k" "$c" >&2
        tail -15 "$out" | sed 's/^/     /' >&2
        tailtxt="$(tail -3 "$out" | tr '\n' ' ' | cut -c1-200)"
        rm -f "$out" "$ex_paths"
        _heavy_off
        git reset -q --hard "$pre"        # unwind the land — integrate/<date> back where it stood
        cmd_kickback "$id" -m "express suite red on $k: $tailtxt"
        int_off    # kickback's `trap - EXIT` disarmed the on_die net — release the lease by hand
        die "express: $k red — land unwound on integrate/$date, $id kicked back with the failing tail"
      fi
    done <<EOF
$ex_cmds
EOF
    if [ "$ex_selected" -eq 1 ]; then
      ex_scope=scoped                  # only a `test` key that RAN a selection makes the stamp scoped
      say "test — green (scoped: $ex_m command(s))"
    else
      say "$k — green"
    fi
  done
  [ -z "$ex_heavy" ] || _heavy_off
  fi
  rm -f "$out" "$ex_paths"
  # decision log (test-depth.md § 5): one row when the gate above actually reached a depth.
  # AFTER the run, so secs/rc are real — express only reaches here on a green suite (a red one
  # dies from inside the loop, above, via kickback). Best-effort, never gates.
  if [ -n "$ex_depth" ]; then
    ex_plan="$(fm_get plan "$tf" 2>/dev/null)"
    ex_taskid="$(fm_get id "$tf" 2>/dev/null)"; [ -n "$ex_taskid" ] || ex_taskid="$id"
    if [ -z "$ex_plan" ]; then
      ex_pf="$(next_dir)/plan"
      [ -f "$ex_pf" ] && ex_plan="$(tr -d ' \r\n' < "$ex_pf" 2>/dev/null)"
    fi
    set -f
    decision_log test_depth "$ex_plan" "$ex_taskid" "$ex_depth" "$ex_dwhy" "$(( $(date +%s) - ex_t0 ))" 0 $([ -s "$ex_dcsf" ] && head -20 "$ex_dcsf")
    set +f
  fi
  rm -f "$ex_dcsf"
  # T-123 (verification-tiering v2): the commit the suite just proved — captured HERE, on
  # integrate/<date>, right after the last green, before seal/done move anything. Plus the
  # suite duration, same "<seconds> <epoch>" line qa writes, so the slow-suite hint works after
  # an express land too. Both best-effort; neither can fail the lane.
  if [ "$ex_ran" -ge 1 ] || [ "$ex_depth_skip" -eq 1 ] || [ "$ex_uiskip" -eq 1 ]; then
    ex_tested="$(git rev-parse HEAD 2>/dev/null || true)"   # nothing ran ⇒ nothing proven ⇒ no carry
    # T-137 (§ 6, stamp v3): WHAT it proved, not just that it was green. `full` for every path but
    # one — selection off, no baseline, an unmapped path, or no `test:` key at all.
    [ -n "$ex_scope" ] || ex_scope=full
    ex_t1="$(date +%s)"
    mkdir -p "$PRIMARY/.polaris" 2>/dev/null || true
    printf '%s %s\n' "$((ex_t1 - ex_t0))" "$ex_t1" > "$PRIMARY/.polaris/last-suite-seconds" 2>/dev/null || true
  fi
  # step 3b (speed.md § 4): the task's verify: lines, BEFORE the seal. After it, a red verify was
  # found only once the wave was already merged and tagged — nothing left to unwind. Here it is a
  # red exactly like step 3's: same unwind, same kickback carrying the failing tail, same die. In a
  # subshell, so a die inside run-verify is a red rc rather than an exit with the lease held.
  out="$(mktemp)"
  if ( cmd_run_verify "$id" ) >"$out" 2>&1; then
    cat "$out"; rm -f "$out"
  else
    printf '⛔ verify — RED\n' >&2
    tail -15 "$out" | sed 's/^/     /' >&2
    tailtxt="$(tail -3 "$out" | tr '\n' ' ' | cut -c1-200)"
    rm -f "$out"
    git reset -q --hard "$pre"        # unwind the land — integrate/<date> back where it stood
    cmd_kickback "$id" -m "express verify red: $tailtxt"
    int_off    # kickback's `trap - EXIT` disarmed the on_die net — release the lease by hand
    die "express: verify red — land unwound on integrate/$date, $id kicked back with the failing tail"
  fi
  # step 4: seal — existing cmd_seal semantics (tag sprint/<n>, pushes when remoted). Step 3 already ran
  # the suite on this very tip, so the seal's wave check (smooth.md § 3) reads it as already green.
  _WC_PROVEN="$ex_tested"
  cmd_seal "$date"
  _WC_PROVEN=""
  # step 5: close — done (landed: stamp + cleanup; verify: already ran in step 3b, on the tree this
  # seal merged), then the wave branch goes (its job is finished; a fresh one is cheap tomorrow)
  cmd_done "$id"
  git branch -q -D "integrate/$date" 2>/dev/null || true
  [ -n "$ex_had" ] || int_off          # the lane's work is over — free it before the closing notes
  # T-123: carry step 3's verdict to `finish` — the LAST thing express does before its closing say
  suite_stamp_carry "$ex_tested" "$ex_scope"
  say "express: $id landed · sealed · done — one pass, integrate/$date cleaned"
  note "finish line: bash ops/polaris finish — it runs qa for you, proves the RUN is over, and signals done"
}

tag_push_recovery_note() { # tag_push_recovery_note <n> — convergent recovery when a moved-tag CAS
  # push is rejected (clean-history v2.1). The stale LOCAL old-sha lease can NEVER win once origin
  # missed a prior wave's tag move — so lease from origin's ACTUAL current tag instead. ls-remote
  # yields the origin value (empty = tag absent → the empty lease correctly expects "not present").
  local n="$1"
  note "⚠ tag push failed — origin's sprint/$n lags a prior wave; the local lease can't win. Lease from origin and retry:"
  note "   git push --force-with-lease=refs/tags/sprint/$n:\$(git ls-remote origin refs/tags/sprint/$n | cut -f1) origin refs/tags/sprint/$n"
}

seal_burndown_row() { # seal_burndown_row <n> <date> <ids> — sprint-report.md v3 (T-153): the wave's
  # burndown row, written by the seal that already holds its numbers. Three sprints of empty tables
  # were the tell: the Integrator was the only writer of ops/SPRINT.md, and that pen went silent the
  # day integration became a command nobody sits behind. The seal is the one step every lane passes
  # through, so the row lives here. <ids> = the wave's task IDs (the [<ID>] suffixes of the sealed
  # subjects), whitespace-separated; at seal time their files still sit in review/ (done/ is the
  # fallback for a re-seal). done_pts = Σ their points. remaining = Σ points over backlog ∪ ready ∪
  # active ∪ review MINUS the wave (no numeric points: ⇒ 0; IDEAS.md has no frontmatter and is
  # skipped). The row goes in as the LAST row of the TOP sprint's ## Burndown table, the table
  # created at the end of the top section when the Planner wrote none, then ONE board commit
  # (`chore(board): burndown <date>`) + sync — BEFORE done's commit, so the drills that pin the
  # board ref's last subject as `chore(board): done <ID>` stay true. Best-effort end to end: every
  # failure is a ⚠ note and rc 0 — a seal never fails on its own bookkeeping. Counts are the half a
  # command CAN write honestly; the closing nudge is for the half it cannot: the lesson.
  local n="$1" date="$2" ids id tf f b col wave_ids="" done_pts remaining pts row sf tmp ok=1
  ids=" $(printf '%s' "${3:-}" | tr '\n\t' '  ') "
  # walk-away § 7: the files are picked with builtins, then ONE awk reads every card's points (as
  # fm_get reads them: first frontmatter block, " # comment" and \r stripped; no number ⇒ 0) and
  # sums the wave apart from the rest by the card's ID — never one fork per card.
  set --
  for id in $ids; do
    tf="$BOARD/review/$id.md"; [ -f "$tf" ] || tf="$BOARD/done/$id.md"; [ -f "$tf" ] || continue
    set -- "$@" "$tf"
    wave_ids="$wave_ids${wave_ids:+ }$id"
  done
  for col in backlog ready active review; do
    for f in "$BOARD/$col/"*.md; do
      [ -f "$f" ] || continue
      b="${f##*/}"; b="${b%.md}"
      [ "$b" = IDEAS ] && continue
      case "$ids" in *" $b "*) continue;; esac
      set -- "$@" "$f"
    done
  done
  pts="0 0"
  if [ $# -gt 0 ]; then
    pts="$(awk -v ids="$ids" '
      FNR == 1 { fs = 0; got = 0; id = FILENAME; sub(/.*[\/\\]/, "", id); sub(/\.md$/, "", id)
                 inw = index(ids, " " id " ") > 0 }
      /^---[\r]?$/ { fs++; next }
      fs == 1 && !got && index($0, "points:") == 1 {
        s = substr($0, 8); sub(/[ \t]#.*$/, "", s); sub(/^[ \t]*/, "", s); sub(/[ \t\r]*$/, "", s)
        split(s, p, /[ \t]+/); got = 1
        if (inw) w += p[1] + 0; else r += p[1] + 0
      }
      END { printf "%s %s", w + 0, r + 0 }' "$@" 2>/dev/null)" || pts="0 0"
  fi
  done_pts="${pts%% *}"; remaining="${pts#* }"
  row="| $date | $done_pts | $remaining |"
  # The rewrite, one awk pass: the top section runs from the first '# SPRINT ' header to the next.
  # Its first ## Burndown opens a table = the contiguous '|' lines under it; the row is appended
  # after the last of them. No table ⇒ created where the section ends (before the next header,
  # else at EOF) as a blank line + heading + header row + separator + the row. Blank lines inside
  # the top section are held (pend) and re-emitted AFTER whatever the boundary inserts, so the
  # new table sits between the section's text and the blank line that already preceded the next
  # header — the shape the hand-written sprints have. Every other byte passes through untouched.
  # (Plain rules, no awk functions: `find --api` would index `function x() {` as a nested fn.)
  sf="$OPS/SPRINT.md"; tmp="$(mktemp)"
  mutex_on
  if [ -f "$sf" ] && POLARIS_ROW="$row" awk '
      BEGIN { row = ENVIRON["POLARIS_ROW"]; body = "| date | done pts | remaining |\n|---|---|---|\n" row; tbl = "\n## Burndown\n" body }
      /^# SPRINT / { if (top && !done) { out = (intab && rows) ? row : (intab ? body : tbl); print out; done = 1 }
                     intab = 0; top = (seen ? 0 : 1); seen = 1; while (pend) { print ""; pend-- }; print; next }
      !top { print; next }
      !done && !intab && /^## Burndown/ { while (pend) { print ""; pend-- }; print; intab = 1; rows = 0; next }
      intab && /^\|/ { while (pend) { print ""; pend-- }; print; rows++; next }
      /^[ \t\r]*$/ { if (intab && rows) { print row; done = 1; intab = 0 }; pend++; next }
      { if (intab) { out = rows ? row : body; print out; done = 1; intab = 0 }; while (pend) { print ""; pend-- }; print; next }
      END { if (!done) { out = (intab && rows) ? row : (intab ? body : tbl); print out }; while (pend) { print ""; pend-- } }
    ' "$sf" > "$tmp"; then
    cat "$tmp" > "$sf"
    # commit + sync in subshells: both `die` on a stuck ref or a rejected push, and a die in the
    # seal's own shell would fail the seal. A subshell inherits no EXIT trap, so nothing here can
    # release the lease or the mutex the seal is holding (the T-058 trap is int_on/mutex_on INSIDE
    # a subshell, never a plain command in one).
    if ( board_commit "chore(board): burndown $date" ); then
      ( sync_board ) || note "⚠ board push failed — the next board mutation carries the burndown row with it"
    else
      ok=0
    fi
  else
    ok=0
  fi
  rm -f "$tmp"
  mutex_off
  if [ "$ok" -eq 1 ]; then
    say "burndown: $date · sprint $n · $done_pts pts landed (${wave_ids:-no task IDs}) · $remaining pts still on the board — ops/SPRINT.md"
  else
    note "⚠ burndown row not recorded — add it by hand to ops/SPRINT.md § Burndown (sprint $n): $row"
  fi
  note 'learned anything? bash ops/polaris learned -m "…" — ≤3 per wave; EVOLVE reads them'
  return 0
}

_seal_wave_cards() { # _seal_wave_cards <date> — "<ID><TAB><path>" for every file a wave card's own commits
  # changed (ops/contracts/smooth.md § 3.3): ONE git log over the wave, board commits and subjects
  # without an [<ID>] suffix skipped. rc 0 always. Plain awk rules, no functions.
  git log --reverse --no-renames --name-only --format='%x01%s' "$BASE..integrate/$1" 2>/dev/null | tr -d '\r' | awk '
    /^\001/ { s = substr($0, 2); id = ""
              if (s !~ /^chore\(board\):/ && s ~ /\]$/) {
                i = length(s); while (i > 0 && substr(s, i, 1) != "[") i--
                if (i > 0) id = substr(s, i + 1, length(s) - i - 1)
              }
              next }
    id != "" && $0 != "" { print id "\t" $0 }'
  return 0
}

_seal_wave_red() { # _seal_wave_red <date> <r|w> <command> <output-file> <pending IDs> <wave IDs> — the red
  # half of the wave check (smooth.md § 3.3): name the cards, say so on stderr, ONE board commit of
  # wave-red events, the primary back on $BASE, the lease freed, exit 1. Nothing merged, tagged or
  # reported; integrate/<date> keeps every landed card, so a fix card lands on this same wave.
  local date="$1" kind="$2" c="$3" out="$4" pend="$5" ids="$6" named="" id surfs="" row rest rc nl cid cp s list
  nl=$'\n'
  if [ "$kind" = w ]; then
    # the whole test: → every card sealed since the last whole-suite green, then this wave's cards
    for id in $pend $ids; do
      case " $named " in *" $id "*) ;; *) named="$named${named:+ }$id";; esac
    done
  else
    # a row command → the rows that produced it: an explicit cmd equal to it, else the `-` rows
    # (test_select's one line); then the wave cards whose own files match one of those surfaces
    list="$(surfaces_lines)"
    while IFS= read -r row; do
      [ -n "$row" ] || continue
      rest="${row#*$POLARIS_TAB}"; [ "$rest" != "$row" ] || rest=""
      case "$rest" in *"$POLARIS_TAB"*) rc="${rest#*$POLARIS_TAB}"; rc="${rc%%$POLARIS_TAB*}";; *) rc="";; esac
      [ "$rc" = "$c" ] && surfs="${surfs:+$surfs$nl}${row%%$POLARIS_TAB*}"
    done <<EOF
$list
EOF
    if [ -z "$surfs" ]; then
      while IFS= read -r row; do
        [ -n "$row" ] || continue
        rest="${row#*$POLARIS_TAB}"; [ "$rest" != "$row" ] || rest=""
        case "$rest" in *"$POLARIS_TAB"*) rc="${rest#*$POLARIS_TAB}"; rc="${rc%%$POLARIS_TAB*}";; *) rc="";; esac
        { [ -z "$rc" ] || [ "$rc" = "-" ]; } && surfs="${surfs:+$surfs$nl}${row%%$POLARIS_TAB*}"
      done <<EOF
$list
EOF
    fi
    while IFS="$POLARIS_TAB" read -r cid cp; do
      [ -n "$cid" ] && [ -n "$cp" ] || continue
      case " $named " in *" $cid "*) continue;; esac
      while IFS= read -r s; do
        [ -n "$s" ] || continue
        if match_one "$cp" "$s"; then named="$named${named:+ }$cid"; break; fi
      done <<EOF
$surfs
EOF
    done <<EOF
$(_seal_wave_cards "$date")
EOF
    [ -n "$named" ] || named="$(printf '%s ' $ids)"; named="${named% }"
  fi
  {
    printf '⛔ wave check red — integrate/%s stays open: %s\n' "$date" "$c"
    tail -15 "$out" | sed 's/^/     /'
    printf '   cards: %s\n' "$(printf '%s' "$named" | sed 's/ /, /g')"
    printf '   fix: file a fix card for them (it lands on this wave), then: bash ops/polaris seal\n'
  } >&2
  rm -f "$out"
  # board: one wave-red event per named card, ONE commit. Commit + sync in subshells — both die on a
  # stuck ref or a rejected push, and the red exit below must stay the one way this ends.
  mutex_on
  for id in $named; do evt wave-red "$id" "$(printf '%s' "$c" | cut -c1-200)"; done
  if ( board_commit "chore(board): wave check red integrate/$date — $named" ); then
    ( sync_board ) >/dev/null 2>&1 || true
  fi
  mutex_off
  git checkout -q "$BASE" 2>/dev/null || true   # never strand the primary on the wave (save-hops § 15.2)
  int_off
  exit 1
}

_wc_remaining() { # _wc_remaining [<wave task file>…] — smooth.md § 3.1 v1.2: how many cards of this run
  # are still to build. The card files in ready/, backlog/ and active/ whose plan: is the plan: of any wave
  # card; when no wave card carries a plan:, every card file in ready/ + active/. ONE awk, prints a number.
  local d f g=0
  case $- in *f*) g=1; set +f;; esac
  set -- "$@" side=1
  for d in ready backlog active; do
    for f in "$BOARD/$d"/T-*.md; do [ -f "$f" ] && set -- "$@" "$f"; done
  done
  [ "$g" -eq 0 ] || set -f
  awk -v side=0 '
    { sub(/\r$/, "") }
    FNR == 1 { fm = ($0 == "---"); if (side) F[++nf] = FILENAME; next }
    fm && $0 == "---" { fm = 0; next }
    fm && /^plan:/ {
      v = $0; sub(/^plan:[ \t]*/, "", v); sub(/[ \t]+#.*$/, "", v); sub(/[ \t]+$/, "", v)
      gsub(/^["\047]|["\047]$/, "", v)
      if (v == "") next
      if (side) PL[FILENAME] = v; else { P[v] = 1; np++ }
    }
    END {
      n = 0
      for (i = 1; i <= nf; i++) {
        f = F[i]
        if (np) { if ((f in PL) && (PL[f] in P)) n++ }
        else if (f !~ /\/backlog\/[^\/]*$/) n++
      }
      print n
    }' "$@" </dev/null 2>/dev/null || echo 1   # unreadable → work remains, the window decides
}

_wc_ids() { # _wc_ids <output-file> <root>… — never-stall § 16.4: the failure identifiers in one test run's
  # output, sorted unique, one per line. pytest node ids from `FAILED <id>` / `ERROR <id>` lines; else golden
  # names from `⛔ <name> —` lines; else the lines saying fail / error / not ok; else every non-empty line.
  # Each `<root>/` is cut out first, so the wave's checkout and the scratch worktree read alike. rc 0 always.
  local f="$1"; shift
  # the roots ride ENVIRON, never -v: BSD awk (macOS) drops a -v newline (never-stall § 16.7)
  tr -d '\r' < "$f" 2>/dev/null | POLARIS_ROOTS="$(printf '%s\n' "$@")" awk '
    BEGIN { nr = split(ENVIRON["POLARIS_ROOTS"], R, "\n") }
    { s = $0
      for (r = 1; r <= nr; r++) {
        if (R[r] == "") continue
        k = R[r] "/"
        while ((i = index(s, k)) > 0) s = substr(s, 1, i - 1) substr(s, i + length(k))
      }
      sub(/[ \t]+$/, "", s)
      if (s == "") next
      L[++nl] = s
      if (s ~ /^(FAILED|ERROR) /) {
        id = s; sub(/^(FAILED|ERROR) /, "", id); i = index(id, " - "); if (i) id = substr(id, 1, i - 1)
        P[++np] = id
      } else if (index(s, "⛔ ") == 1) {
        id = substr(s, length("⛔ ") + 1); i = index(id, " —"); if (i) id = substr(id, 1, i - 1)
        G[++ng] = id
      } else if (tolower(s) ~ /fail|error|not ok/) F[++nf] = s
    }
    END {
      if (np) for (i = 1; i <= np; i++) print P[i]
      else if (ng) for (i = 1; i <= ng; i++) print G[i]
      else if (nf) for (i = 1; i <= nf; i++) print F[i]
      else for (i = 1; i <= nl; i++) print L[i]
    }' | LC_ALL=C sort -u
  return 0
}

_wc_baseline() { # _wc_baseline <date> <command> <output-file> <wave rc> <limit s> — never-stall § 16.4: is
  # every failure of this wave-check command already on the base? The command runs ONCE per base sha (the
  # merge base of $BASE and the wave) in a scratch worktree, cached in .polaris/baseline/<sha>/<cmd-hash>.ids
  # (line 1 `# rc <n>`, then its failure ids). rc 0 = nothing new (the note is said) · rc 1 = new failures,
  # listed at the end of <output-file> · rc 2 = not compared, the why at the end of <output-file>. Never
  # green by default: no merge base, no scratch worktree, a base run that timed out, another exit code or
  # an output with no failure in it all stay red.
  local date="$1" c="$2" out="$3" wrc="$4" lim="$5" root="${6:-}" sha h dir bf wt bo bp t0 tl tm late="" brc=0 why="" iw nw nn
  sha="$(git merge-base "$BASE" "integrate/$date" 2>/dev/null)" || sha=""
  if [ -z "$sha" ]; then
    printf 'baseline: not compared — no merge base of %s and the wave\n' "$BASE" >> "$out"; return 2
  fi
  h="$(printf '%s' "$c" | cksum | awk '{ print $1 }')"
  dir="$PRIMARY/.polaris/baseline/$sha"; bf="$dir/$h.ids"
  if [ -s "$bf" ] && head -1 "$bf" | grep -q '^# rc [0-9][0-9]*$'; then
    note "wave check: comparing with $BASE's failures (cached at $(printf '%.7s' "$sha"))"
  else
    note "wave check: it failed — running it once on $BASE ($(printf '%.7s' "$sha")) to compare (wave_baseline: on)"
    wt="$PRIMARY/.polaris/baseline/wt"
    if [ -e "$wt" ]; then git worktree remove --force "$wt" >/dev/null 2>&1 || rm -rf "$wt"; fi
    git worktree prune >/dev/null 2>&1 || true
    if ! mkdir -p "$dir" 2>/dev/null; then
      why="no scratch worktree (cannot create .polaris/baseline)"
    elif ! git worktree add -q --detach "$wt" "$sha" >/dev/null 2>&1; then
      why="no scratch worktree (git worktree add failed)"
    else
      bo="$dir/$h.out"; : > "$bo"
      ( cd "$wt" && exec bash -c "$c" ) </dev/null >"$bo" 2>&1 &
      bp=$!; t0=$SECONDS; tl=$SECONDS; tm=$SECONDS
      while kill -0 "$bp" 2>/dev/null; do
        sleep 1
        if [ $((SECONDS - t0)) -ge "$lim" ]; then _bgwatch_kill "$bp"; late=1; break; fi
        if [ $((SECONDS - tl)) -ge 60 ]; then
          tl=$SECONDS
          [ -n "${INT_HELD:-}" ] && date +%s > "$LOCKS/.int-lease/epoch" 2>/dev/null || true
        fi
        if [ $((SECONDS - tm)) -ge 300 ]; then
          tm=$SECONDS; note "wave check: still running on $BASE ($(( (SECONDS - t0) / 60 )) min)"
        fi
      done
      [ -n "$late" ] || wait "$bp" 2>/dev/null || brc=$?
      if [ -n "$late" ]; then
        why="the run on $BASE timed out after ${lim}s"
      else
        { printf '# rc %s\n' "$brc"; _wc_ids "$bo" "$wt" "$PRIMARY"; } > "$bf.tmp" && mv -f "$bf.tmp" "$bf" \
          || why="the base result could not be written to .polaris/baseline"
      fi
      rm -f "$bo" "$bf.tmp"
      git worktree remove --force "$wt" >/dev/null 2>&1 || rm -rf "$wt"
      git worktree prune >/dev/null 2>&1 || true
    fi
    if [ -n "$why" ]; then printf 'baseline: not compared — %s\n' "$why" >> "$out"; return 2; fi
  fi
  brc="$(head -1 "$bf" | sed 's/^# rc //')"
  iw="$(mktemp)"; _wc_ids "$out" ${root:+"$root"} "$PRIMARY" > "$iw"   # the copy first: it sits under $PRIMARY
  nw="$(grep -c . "$iw" || true)"
  if [ "$nw" -eq 0 ]; then
    why="its output names no failure"
  elif [ "$brc" -ne 0 ] && [ "$brc" -ne "$wrc" ]; then
    why="it exits $wrc on the wave and $brc on $BASE"
  fi
  if [ -n "$why" ]; then
    rm -f "$iw"; printf 'baseline: not compared — %s\n' "$why" >> "$out"; return 2
  fi
  if [ "$brc" -eq 0 ]; then
    cp "$iw" "$iw.new"
  else
    tail -n +2 "$bf" | LC_ALL=C comm -23 "$iw" - > "$iw.new"
  fi
  nn="$(grep -c . "$iw.new" || true)"
  if [ "$nn" -eq 0 ]; then
    rm -f "$iw" "$iw.new"
    note "wave check: $nw failure(s) already on $BASE — not this wave's"
    return 0
  fi
  {
    printf 'new on this wave — %s of %s failure(s) not on %s:\n' "$nn" "$nw" "$BASE"
    head -10 "$iw.new" | sed 's/^/  /'
    [ "$nn" -le 10 ] || printf '  + %s more\n' "$((nn - 10))"
  } >> "$out"
  rm -f "$iw" "$iw.new"
  return 1
}

_wc_copy_on() { # _wc_copy_on <label> <commit> — review-gate.md § 8.1 for the wave check: a clean copy of
  # <commit> (workspace.sh _clean_copy_add), its dir in _WC_DIR and exported as POLARIS_CLEAN_COPY. Every
  # way out drops it: _wc_copy_off on the green and red paths; INT/TERM/HUP through _wc_sig; and any
  # other exit (a die anywhere while it is up) through _wc_exit, which wraps the EXIT trap already set
  # (the lease's on_die) and then runs it. rc 1, nothing left behind, when the copy cannot be made.
  local f
  _WC_DIR="$(_clean_copy_add "$1" "$2")" || { _WC_DIR=""; return 1; }
  _WC_COPY="$1"; _WC_TRAP=""; _WC_EXIT_CMD=""
  export POLARIS_CLEAN_COPY="$_WC_DIR"
  # the EXIT trap as it stands, read in THIS shell (a redirect, never $( ): a subshell resets traps)
  f="$_WC_DIR.trap"
  if trap -p EXIT > "$f" 2>/dev/null; then _WC_TRAP="$(cat "$f" 2>/dev/null)"; fi
  rm -f "$f"
  # `trap -- '<cmd>' EXIT` → <cmd>, unquoted by the shell itself (eval of the line trap -p printed)
  [ -z "$_WC_TRAP" ] || eval "_wc_grab ${_WC_TRAP#trap }"
  trap '_wc_exit' EXIT
  trap '_wc_sig 130' INT; trap '_wc_sig 143' TERM; trap '_wc_sig 129' HUP
  return 0
}

_wc_grab() { _WC_EXIT_CMD="${2:-}"; } # _wc_grab -- <cmd> EXIT — the command part of a `trap -p` line

_wc_copy_off() { # _wc_copy_off — drop the wave check's clean copy, if one is up, and put the traps back
  [ -n "${_WC_COPY:-}" ] || return 0
  trap - INT TERM HUP
  if [ -n "${_WC_TRAP:-}" ]; then eval "$_WC_TRAP"; else trap - EXIT; fi
  _clean_copy_drop "$_WC_COPY"
  _WC_COPY=""; _WC_DIR=""; _WC_TRAP=""; unset POLARIS_CLEAN_COPY
  return 0
}

_wc_exit() { # the EXIT trap while the copy is up: drop it, then run the trap it replaced
  local c="${_WC_EXIT_CMD:-}"
  _wc_copy_off >&2
  _WC_EXIT_CMD=""
  [ -z "$c" ] || eval "$c"
}

_wc_sig() { # _wc_sig <rc> — a signal while the copy is up: stop the running command, drop the copy, exit
  [ -z "${_WC_PID:-}" ] || _bgwatch_kill "$_WC_PID" 2>/dev/null || true
  _WC_PID=""
  _wc_copy_off >&2
  exit "$1"
}

_seal_wave_check() { # _seal_wave_check <date> <subjects> [<no-check why>] — THE WAVE CHECK
  # (ops/contracts/smooth.md § 3). Before a wave merges, the tests covering what it changed run ONCE,
  # from $PRIMARY with integrate/<date> checked out, under the lease cmd_seal holds and the machine's
  # heavy slot — never per card. The commands SURFACES maps to the changed paths run at every seal; the
  # whole `test:` (a changed path no row covers, or a selection that failed) runs only when due.
  # Green → one line, and _WC_LINE holds the stamp's fields 2-3 for cmd_seal to write after the report
  # commit, so a re-seal of that same tip skips. Red → _seal_wave_red: the wave stays open, exit 1.
  # `test:` unset → returns at once, silent: every seal without it is byte-identical to 6.18.1.
  local date="$1" subjects="$2" why="${3:-}" tcmd tip sf wf s1="" s2="" s3="" w1="" w2="" w3="" junk bad=0
  local ids id tf csf mf rel skip_raw nf p dline depth dwhy unm=0 ecmds="" rows row rest c nl sel="" selok=0 need=0
  local newest=0 now pend="" pids="" it ie run="" line kind out k=0 nr=0 whole="" heavy="" f2 pnew wc m
  local lss="" lim wp t0 tl off sz late wrc wdir setup label
  nl=$'\n'
  _WC_LINE=""; _WC_RAN=""
  tcmd="$(cfg test "")"
  if [ -n "$why" ]; then
    # review-gate.md § 8.3: a seal waived by hand still runs the TARGETED checks — the SURFACES-selected
    # commands for the wave's changed paths, never the whole test: — and a red one keeps the wave open.
    if [ -z "$tcmd" ] || [ -n "${POLARIS_SEAL_NOCHECK:-}" ]; then
      printf 'wave check: skipped by hand — %s; the targeted checks still run (0)\n' "$why"; return 0
    fi
  else
    [ -n "$tcmd" ] || return 0
    [ -z "${POLARIS_SEAL_NOCHECK:-}" ] || return 0       # the re-land child seal: its parent checked
  fi
  tip="$(git rev-parse -q --verify "refs/heads/integrate/$date^{commit}" 2>/dev/null || true)"
  sf="$PRIMARY/.polaris/suite-stamp"; wf="$PRIMARY/.polaris/wave-check"
  if [ -s "$sf" ]; then read -r s1 s2 s3 junk < "$sf" || true; fi
  if [ -s "$wf" ]; then
    IFS="$POLARIS_TAB" read -r w1 w2 w3 junk <<EOF
$(head -1 "$wf" | tr -d '\r')
EOF
    case "$w1" in ''|*[!0-9a-f]*) bad=1;; esac
    case "$w2" in ''|*[!0-9]*) bad=1;; esac
    [ -n "$w3" ] && [ -z "$junk" ] || bad=1
  else
    bad=1
  fi
  [ "$bad" -eq 0 ] || { w1=""; w2=0; w3="-"; }          # malformed = no stamp
  if [ -z "$why" ] && [ -z "${_WC_FORCE:-}" ] && [ -n "$tip" ] && { [ "$tip" = "$s1" ] || [ "$tip" = "$w1" ] || [ "$tip" = "${_WC_PROVEN:-}" ]; }; then
    say "wave check — already green at $(printf '%.7s' "$tip")"
    return 0
  fi
  ids="$(printf '%s\n' "$subjects" | sed -n 's/.*\[\([^][]*\)\]$/\1/p' | awk '!s[$0]++')"
  set --
  for id in $ids; do tf="$(task_file "$id")" && set -- "$@" "$tf"; done
  # the change set: the wave's own diff, minus the board-noise paths and test_skip — the paths
  # surface_change_set drops, so a docs-only wave reads as depth none and costs nothing
  csf="$(mktemp)"; mf="$(mktemp)"
  rel="$(cfg reports docs/sprints)"; rel="${rel%/}"; [ -n "$rel" ] || rel="docs/sprints"
  skip_raw="$(_depth_globs skip)"                    # walk-away § 6: the one composed list (`-` → empty)
  case $- in *f*) nf=1;; *) nf=0; set -f;; esac       # the glob list is word-split unexpanded
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    case "$p" in "$rel/"*|ops/MAP.md|ops/SURFACES.tsv) continue;; esac
    if [ -n "$skip_raw" ] && owned_match "$p" $skip_raw; then continue; fi
    printf '%s\n' "$p"
  done > "$csf" <<EOF
$(git diff --name-only --no-renames "$BASE...integrate/$date" 2>/dev/null | tr -d '\r')
EOF
  [ "$nf" -eq 1 ] || set +f
  dline="$(depth_for "$@" < "$csf")"
  depth="${dline%%$POLARIS_TAB*}"; dwhy="${dline#*$POLARIS_TAB}"
  case "$depth" in none|look|ui)
    rm -f "$csf" "$mf"
    if [ -n "$why" ]; then printf 'wave check: skipped by hand — %s; the targeted checks still run (0)\n' "$why"; return 0; fi
    note "wave check: skipped — $depth: $dwhy"; return 0;;
  esac
  # mapped vs unmapped: a path with ≥ 1 SURFACES row is mapped; the explicit (non-`-`) cmd of every
  # row a mapped path matches is kept, because a whole test: still runs those beside it
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    rows="$(surface_rows_for "$p")" || { unm=$((unm+1)); continue; }
    printf '%s\n' "$p" >> "$mf"
    while IFS= read -r row; do
      rest="${row#*$POLARIS_TAB}"; [ "$rest" != "$row" ] || rest=""
      case "$rest" in *"$POLARIS_TAB"*) c="${rest#*$POLARIS_TAB}"; c="${c%%$POLARIS_TAB*}";; *) c="";; esac
      { [ -n "$c" ] && [ "$c" != "-" ]; } || continue
      case "$nl$ecmds$nl" in *"$nl$c$nl"*) ;; *) ecmds="${ecmds:+$ecmds$nl}$c";; esac
    done <<EOF
$rows
EOF
  done < "$csf"
  if [ -s "$mf" ]; then
    if sel="$(test_select_for "$mf")"; then selok=1; else need=1; fi
  fi
  rm -f "$csf" "$mf"
  [ "$unm" -eq 0 ] || need=1
  # the newest whole-suite green: the wave-check stamp's field 2, or a full qa/finish stamp's time
  newest="$w2"
  if [ "$s3" = full ]; then case "$s2" in ''|*[!0-9]*) ;; *) [ "$s2" -le "$newest" ] || newest="$s2";; esac; fi
  # pending = the cards sealed since that green (items not after it are dropped on read)
  if [ "$w3" != "-" ]; then
    for it in $(printf '%s' "$w3" | tr ',' ' '); do
      ie="${it##*:}"; id="${it%:*}"
      case "$ie" in ''|*[!0-9]*) continue;; esac
      [ -n "$id" ] && [ "$ie" -gt "$newest" ] || continue
      pend="${pend:+$pend,}$it"; pids="$pids${pids:+ }$id"
    done
  fi
  # the whole-test window (§ 3.1, § 3.5): with seal on demand a chained plan seals at almost every card,
  # so a whole suite at each seal would put it back on every chain link's critical path. The whole
  # test: runs when due — wave_check: 0, no whole-suite green on record, or the newest one at least
  # wave_check: minutes old; `off` leaves it to finish. The rows above run at every seal regardless.
  now="$(date +%s)"
  [ -z "$why" ] || need=0                            # waived: the whole test: never runs, nothing to say about it
  if [ "$need" -eq 1 ] && [ -z "${_WC_FORCE:-}" ]; then   # a re-check after a move (cmd_seal) is never "not due"
    wc="$(cfg wave_check 60)"
    case "$wc" in off) ;; ''|*[!0-9]*) wc=60;; esac
    if [ "$wc" = off ]; then
      need=0
      note "wave check: whole test: off at the seal (wave_check: off) — finish runs it"
    elif [ "$wc" -gt 0 ] && [ "$(_wc_remaining "$@")" -eq 0 ]; then
      # v1.2: the check catches a red BEFORE more is built on it — nothing left to build, finish is next
      need=0
      note "wave check: whole test: left to finish — nothing of this run is left to build"
    elif [ "$wc" -gt 0 ] && [ "$newest" -gt 0 ] && [ $((now - newest)) -lt $((wc * 60)) ]; then
      need=0; m=$(( (now - newest) / 60 ))
      note "wave check: whole test: not due — last green $m min ago; it runs at the first seal after $((wc - m)) more min (wave_check: $wc)"
    else
      # never-stall § 13.2: the whole test: runs at a seal only when the last suite was short
      read -r lss junk 2>/dev/null < "$PRIMARY/.polaris/last-suite-seconds" || true
      case "$lss" in ''|*[!0-9]*) lss="";; esac
      if [ -n "$lss" ] && [ "$lss" -ge 600 ]; then
        need=0
        note "wave check: whole test: left to finish — last suite took $(( (lss + 59) / 60 )) min"
      fi
    fi
  fi
  # each run line: <kind r|w> TAB <label> TAB <command>. The label names the line in the check:/re-run
  # lines (review-gate.md § 8.4): the whole test: is `test`, a test_select: line `test_select`, a SURFACES
  # row's own command `surface`.
  if [ -n "$why" ]; then
    # the targeted checks: the test_select: lines when the selection worked, else the rows' own commands
    if [ "$selok" -eq 1 ]; then run="$(printf '%s\n' "$sel" | sed "s/^/r${POLARIS_TAB}test_select$POLARIS_TAB/")"
    elif [ -n "$ecmds" ]; then run="$(printf '%s\n' "$ecmds" | sed "s/^/r${POLARIS_TAB}surface$POLARIS_TAB/")"; fi
    m=0; while IFS= read -r line; do [ -z "$line" ] || m=$((m+1)); done <<EOF
$run
EOF
    printf 'wave check: skipped by hand — %s; the targeted checks still run (%s)\n' "$why" "$m"
  elif [ "$need" -eq 1 ]; then
    [ -z "$ecmds" ] || run="$(printf '%s\n' "$ecmds" | sed "s/^/r${POLARIS_TAB}surface$POLARIS_TAB/")"
    run="${run:+$run$nl}w${POLARIS_TAB}test$POLARIS_TAB$tcmd"
  elif [ "$selok" -eq 1 ]; then
    run="$(printf '%s\n' "$sel" | sed "s/^/r${POLARIS_TAB}test_select$POLARIS_TAB/")"
  fi
  out="$(mktemp)"
  # review-gate.md § 8.1: the commands run in a clean copy of the tip — tracked files of exactly that
  # commit — unless proof_copy: inplace (7.3.1: in the primary, nothing printed). The copy is dropped on
  # every way out: green below, red before _seal_wave_red, a signal through _wc_sig.
  wdir="$PRIMARY"
  if [ -n "$run" ] && [ "$(cfg proof_copy clean)" != inplace ]; then
    _wc_copy_on "seal-$date" "$tip" || {
      rm -f "$out"
      printf '⛔ %s\n' "wave check: no clean copy of integrate/$date could be made — the wave stays open" >&2
      _seal_wave_red "$date" w "clean copy" /dev/null "$pids" "$ids"
    }
    wdir="$_WC_DIR"
    printf 'wave check: in a clean copy of integrate/%s at %.7s (tracked files only)\n' "$date" "$tip"
    setup="$(cfg proof_setup "")"; wrc=0
    if [ -n "$setup" ]; then
      _heavy_on "seal wave check"; heavy=1
      ( cd "$wdir" && exec bash -c "$setup" ) </dev/null >"$out" 2>&1 || wrc=$?
      printf 'check: setup — rc %s — %s\n' "${wrc:-0}" "$(_last_line "$out")"
      if [ "${wrc:-0}" -ne 0 ]; then
        cat "$out"; _heavy_off; _wc_copy_off
        _proof_stamp "seal:$date" "$tip" 1 || true
        _seal_wave_red "$date" w "$setup" "$out" "$pids" "$ids"
      fi
    fi
  fi
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    kind="${line%%$POLARIS_TAB*}"; c="${line#*$POLARIS_TAB}"
    label="${c%%$POLARIS_TAB*}"; c="${c#*$POLARIS_TAB}"
    [ -n "$c" ] || continue
    [ -n "$heavy" ] || { _heavy_on "seal wave check"; heavy=1; }
    # never-stall § 13.2 — visible and bounded, the check.sh _check_run pattern: the command writes to
    # the FILE $out (never a pipe a leaked process could hold open), the seal polls it once a second,
    # streams what is new under one header, re-stamps the lease every 60 s, and past the deadline stops
    # the command's whole tree (_bgwatch_kill). Deadline: 3x the measured time (last-suite-seconds for
    # the whole test:, else 1800 s), floor 300, cap 3600; POLARIS_SEAL_LIMIT=<s> overrides.
    note "wave check: $c"
    lim="${POLARIS_SEAL_LIMIT:-}"
    case "$lim" in ''|*[!0-9]*|0)
      lim=1800
      if [ "$kind" = w ]; then
        lss=""; read -r lss junk 2>/dev/null < "$PRIMARY/.polaris/last-suite-seconds" || true
        case "$lss" in ''|*[!0-9]*|0) ;; *) lim=$((lss * 3));; esac
      fi
      [ "$lim" -ge 300 ] || lim=300
      [ "$lim" -le 3600 ] || lim=3600;;
    esac
    : > "$out"
    ( cd "$wdir" && exec bash -c "$c" ) </dev/null >"$out" 2>&1 &
    wp=$!; _WC_PID="$wp"; t0=$SECONDS; tl=$SECONDS; off=0; late=""; wrc=0
    while kill -0 "$wp" 2>/dev/null; do
      sleep 1
      sz="$(wc -c < "$out" 2>/dev/null | tr -d ' \n')"
      case "$sz" in ''|*[!0-9]*) sz=0;; esac
      if [ "$sz" -gt "$off" ]; then tail -c +"$((off + 1))" "$out" 2>/dev/null | head -c "$((sz - off))"; off="$sz"; fi
      if [ $((SECONDS - t0)) -ge "$lim" ]; then
        _bgwatch_kill "$wp"; late=1; break
      fi
      if [ $((SECONDS - tl)) -ge 60 ]; then
        tl=$SECONDS
        [ -n "${INT_HELD:-}" ] && date +%s > "$LOCKS/.int-lease/epoch" 2>/dev/null || true
      fi
    done
    [ -n "$late" ] || wait "$wp" 2>/dev/null || wrc=$?
    _WC_PID=""
    sz="$(wc -c < "$out" 2>/dev/null | tr -d ' \n')"
    case "$sz" in ''|*[!0-9]*) sz=0;; esac
    [ "$sz" -le "$off" ] || tail -c +"$((off + 1))" "$out" 2>/dev/null
    [ "$sz" -eq 0 ] || [ -z "$(tail -c 1 "$out" 2>/dev/null)" ] || echo
    if [ -n "$late" ]; then
      printf 'timed out after %ss (killed)\n' "$lim" >> "$out"
      printf '   timed out after %ss (killed)\n' "$lim"
      wrc=1
    fi
    printf 'check: %s — rc %s — %s\n' "$label" "$wrc" "$(_last_line "$out")"
    # never-stall § 16.4: a red that the base already has is not this wave's — a timed-out run never compared
    if [ "$wrc" -ne 0 ] && [ -z "$late" ] && [ "$(cfg wave_baseline on)" != off ]; then
      ! _wc_baseline "$date" "$c" "$out" "$wrc" "$lim" "$wdir" || wrc=0
    fi
    # review-gate.md § 8.3: a NEW failure (not on the base) is re-run ONCE, alone, in the same copy. The
    # retry takes the heavy slot itself, so this frame lets go of it first (re-taken by the next command).
    if [ "$wrc" -ne 0 ] && [ -z "$late" ]; then
      [ -z "$heavy" ] || { _heavy_off; heavy=""; }
      ! _proof_retry "$label" "$wdir" "$c" || wrc=0
    fi
    if [ "$wrc" -eq 0 ]; then
      k=$((k+1))
      if [ "$kind" = w ]; then whole=1; else nr=$((nr+1)); fi
      # the longest thing a seal ever does — re-stamp after EACH command, as express does
      [ -n "${INT_HELD:-}" ] && date +%s > "$LOCKS/.int-lease/epoch" 2>/dev/null || true
    else
      [ -z "$heavy" ] || _heavy_off
      _wc_copy_off
      _proof_stamp "seal:$date" "$tip" 1 || true
      [ -z "$why" ] || printf '⛔ wave check (waived): targeted check red — %s\n' "$label" >&2
      _seal_wave_red "$date" "$kind" "$c" "$out" "$pids" "$ids"
    fi
  done <<EOF
$run
EOF
  rm -f "$out"
  [ -z "$heavy" ] || _heavy_off
  _wc_copy_off
  # review-gate.md § 8.2: the tree that was tested, for cmd_seal to match against what it merges
  if [ "$k" -gt 0 ]; then
    if _proof_stamp "seal:$date" "$tip" 0; then
      printf 'tested: tree %.7s recorded for seal:%s\n' "$(git rev-parse -q --verify "$tip^{tree}" 2>/dev/null)" "$date"
    fi
    _WC_RAN=1
  fi
  # waived: no whole-suite bookkeeping — the wave-check stamp stays as it was (a skipped check proves no window)
  [ -z "$why" ] || return 0
  [ "$k" -eq 0 ] || say "wave check — $k command(s) green (rows: $nr${whole:+, whole test:})"
  now="$(date +%s)"   # the end of the run: the green's own time
  if [ -n "$whole" ]; then
    f2="$now"; pnew="-"
  else
    f2="$newest"; pnew="$pend"
    for id in $ids; do
      case ",$pnew," in *",$id:"*) ;; *) pnew="${pnew:+$pnew,}$id:$now";; esac
    done
    [ -n "$pnew" ] || pnew="-"
  fi
  _WC_LINE="$f2$POLARIS_TAB$pnew"
  return 0
}

_seal_fix_open() { # _seal_fix_open <subjects> <date> — no-dead-ends § 2 as amend-T-471 § 1 leaves it: one notice
  # line per open fix card (any column but done/, or review/ and not landed on this wave) whose `fixes:` names a
  # card landed on this wave (a subject of <subjects> ending [<ID>]). It NEVER makes the seal wait: the rule
  # "a fix card lands before the seal" was set aside after three review rounds each found a new way for it
  # to stall a run; the seal names the card and goes on, and the fix lands on a later wave.
  local wids c f fid x where
  wids=" $(printf '%s\n' "$1" | sed -n 's/.*\[\([^][]*\)\]$/\1/p' | tr '\n' ' ')"
  for c in backlog ready active review blocked; do
    for f in "$BOARD/$c/"*.md; do
      [ -f "$f" ] || continue
      fid="${f##*/}"; fid="${fid%.md}"
      if [ "$c" = review ]; then case "$wids " in *" $fid "*) continue;; esac; fi
      for x in $(fm_list fixes "$f" 2>/dev/null | tr ',[]' '   '); do
        case "$wids " in *" $x "*) ;; *) continue;; esac
        where="in $c/"
        case "$c" in
          ready) where="in ready/, not claimed yet";;
          review)
            if [ "$(fm_get held "$f" 2>/dev/null || true)" = yes ]; then where="in review/, held"
            else
              declare -F _review_last >/dev/null 2>&1 || . "$OPS_DIR/lib/review.sh" 2>/dev/null || true
              if declare -F _review_last >/dev/null 2>&1 && _review_last "$fid" >/dev/null 2>&1 \
                 && [ "${_RV_VERDICT:-}" = set-aside ]; then where="in review/, set aside by its review"; fi
            fi;;
        esac
        printf '⛔ needs you: fix card %s for %s is not landed (%s) — the seal goes on without it; it lands on a later wave (or bash ops/polaris seal --undo %s -m "why")\n' "$fid" "$x" "$where" "$2"
      done
    done
  done
}

_seal_undo() { # _seal_undo <date> <why> — no-dead-ends § 3: `seal --undo`. A wave not yet in $BASE is set
  # aside by a RENAME to undone/<date>-<epoch>: no branch is deleted, $BASE is never touched, no commit
  # is removed. The review/ cards landed on it wait to land again; their next land opens a fresh wave
  # (wave_on finds no integrate/<date>), through the same gates as any land.
  local date="$1" why="$2" had="" ids="" s x new
  in_primary || die "seal --undo runs in the primary checkout — cd \"$PRIMARY\" first"
  if int_mine; then had=1; fi
  int_on "seal --undo $date" || return $?
  if ! git rev-parse -q --verify "refs/heads/integrate/$date" >/dev/null; then
    printf '⛔ seal --undo: no wave integrate/%s\n' "$date" >&2
    [ -n "$had" ] || int_off
    exit 1
  fi
  if git merge-base --is-ancestor "refs/heads/integrate/$date" "$BASE" 2>/dev/null; then
    printf '⛔ seal --undo: wave %s is already in %s — undo it with a revert on %s, never here\n' "$date" "$BASE" "$BASE" >&2
    [ -n "$had" ] || int_off
    exit 1
  fi
  while IFS= read -r s; do
    x="$(printf '%s\n' "$s" | sed -n 's/.*\[\([^][]*\)\]$/\1/p')"
    [ -n "$x" ] && [ -f "$BOARD/review/$x.md" ] || continue
    case " $ids " in *" $x "*) ;; *) ids="${ids:+$ids }$x";; esac
  done <<EOF
$(git log --reverse --no-merges --format=%s "$BASE..integrate/$date" 2>/dev/null | tr -d '\r')
EOF
  if [ "$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)" = "integrate/$date" ]; then
    if ! git diff --quiet || ! git diff --cached --quiet; then
      if park "seal --undo $date"; then note "⚠ parked your dirt — bash ops/polaris unpark returns it"
      else [ -n "$had" ] || int_off; die "working tree not clean — commit or stash first"; fi
    fi
    git checkout -q "$BASE" || { [ -n "$had" ] || int_off; die "could not check out $BASE — the wave is left as it was"; }
  fi
  new="undone/$date-$(date +%s)"
  # two undos of one date inside the same second: the next second's name, never an overwrite
  while git rev-parse -q --verify "refs/heads/$new" >/dev/null; do sleep 1; new="undone/$date-$(date +%s)"; done
  git branch -m "integrate/$date" "$new" || { [ -n "$had" ] || int_off; die "could not rename integrate/$date — the wave is left as it was"; }
  mutex_on
  evt undo "integrate/$date" "$why"
  board_commit "chore(board): undo wave $date"
  sync_board
  mutex_off              # the EXIT trap stays: int_on armed on_die for the lease still held
  [ -n "$had" ] || int_off
  say "wave $date undone — kept as $new; back to waiting to land: ${ids:-none}"
}

cmd_seal() { # seal [<date>] [--no-check -m "why"] | seal --sync [<date>] — close an integration wave: ONE --no-ff merge
  # of integrate/<date> into $BASE, tagged sprint/<n>. Message = sprint header + a bullet per landed
  # commit — the changelog entry `history` shows forever. sprint/<n> always marks the sprint's
  # LATEST sealed checkpoint (contract v2, multi-wave): the first seal of sprint n creates the tag,
  # a later seal of the same n moves it forward. A merge conflict aborts; a human resolves — never
  # auto-resolved. publish: pr (ops/contracts/publish-modes.md): NO local merge — the wave leaves
  # as ONE pushed integrate branch + a PR-create URL, and `seal --sync` finishes after the human
  # merges the PR (merge-commit strategy, never squash).
  # shared-checkout v1 (T-058): the sealing pass runs under the integration lease (int_on first,
  # statement-level; busy lane → `queued: ` + rc 3), a dirty tree parks instead of dying, and a
  # wave with only board noise closes idempotently — `nothing new to seal`, rc 0.
  # smooth.md § 3: before the merge the seal runs the wave check (_seal_wave_check) — the tests that
  # cover what the wave changed; a red keeps the wave open. `--no-check -m "why"` is the recorded way
  # past a red that is not the wave's code: refused on any feat/* branch and without -m.
  local sync="" typed=1 date="" nocheck="" ncwhy="" ncbr undo=""
  local su='usage: polaris seal [<date>] [--no-check -m "why"] | seal --sync [<date>] | seal --undo <date> -m "why"'
  while [ $# -gt 0 ]; do case "$1" in
    --sync)     sync=1; shift;;
    --no-check) nocheck=1; shift;;
    --undo)     undo=1; shift;;
    -m)         ncwhy="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    -*)         die "unknown flag $1 — $su";;
    *)          date="$1"; shift;;
  esac; done
  if [ -n "$undo" ]; then
    { [ -z "$sync" ] && [ -z "$nocheck" ]; } || die "seal --undo goes alone — $su"
    [ -n "$date" ] || die "seal --undo needs the wave's date — $su"
    [ -n "$ncwhy" ] || die 'seal --undo needs -m "why" — the reason goes on the record'
    _seal_undo "$date" "$ncwhy" || return $?
    return 0
  fi
  if [ -n "$nocheck" ]; then
    ncbr="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
    case "$ncbr" in feat/*) die "seal --no-check refused on $ncbr — run it from the primary checkout";; esac
    [ -z "$sync" ] || die "seal --sync takes no --no-check — $su"
    [ -n "$ncwhy" ] || die "seal --no-check needs -m \"why\" — the reason the wave check was skipped goes on the record ($su)"
  elif [ -n "$ncwhy" ]; then
    die "-m goes with --no-check — $su"
  fi
  [ -n "$date" ] || { date="$(date +%F)"; typed=""; }
  publish_resolve
  [ "$PUB" = "pr" ] || _push_resolve   # hour.md § 2: push: end | wave — pr mode never reads it
  if [ -n "$sync" ]; then
    [ "$PUB" = "pr" ] || die "publish: direct seals locally — nothing to sync"
    seal_sync "$date" || return $?
    return 0
  fi
  in_primary || die "seal runs in the primary checkout — cd \"$PRIMARY\" first"
  local seal_had=""
  if int_mine; then seal_had=1; fi
  int_on "seal $date" || return $?
  # dirty tree → park + caveat + proceed; park refused → the old die verbatim, tree untouched
  if ! git diff --quiet || ! git diff --cached --quiet; then
    if park "seal $date"; then
      note "⚠ parked your dirt — bash ops/polaris unpark returns it"
    else
      int_off
      die "working tree not clean — commit or stash first"
    fi
  fi
  # save-hops.md § 15.1 — a wave that crosses midnight still closes: with no date typed and no wave
  # started today, the ONE open wave (a local integrate/* whose tip is not yet in $BASE) is the one
  # to seal — the self-landing tail never types a date. None → today's die, word for word; two or
  # more → a die naming them, oldest first, because picking one would be a guess.
  if ! git rev-parse -q --verify "refs/heads/integrate/$date" >/dev/null; then
    local open="" k=0 ref
    if [ -z "$typed" ]; then
      for ref in $(git for-each-ref --sort=refname --format='%(refname)' 'refs/heads/integrate/' 2>/dev/null); do
        git merge-base --is-ancestor "$ref" "$BASE" 2>/dev/null && continue
        open="$open${open:+ · }${ref#refs/heads/}"; k=$((k+1))
      done
    fi
    if [ "$k" -eq 1 ]; then
      date="${open#integrate/}"
      note "no wave was started today — sealing integrate/$date"
    elif [ "$k" -ge 2 ]; then
      int_off; die "no branch integrate/$date — $k waves are open ($open); name one: bash ops/polaris seal <date>"
    else
      int_off; die "no branch integrate/$date — land tasks on it first (a different day's branch? seal <date>)"
    fi
  fi
  local subjects
  subjects="$(git log --reverse --format=%s "$BASE..integrate/$date" | grep -v '^chore(board):' || true)"
  # idempotent close (shared-checkout): an already-sealed or board-noise-only wave costs nothing —
  # a second integrator's seal after the first one finished is rc 0, board untouched.
  if [ -z "$subjects" ]; then
    [ -n "$seal_had" ] || int_off
    say "nothing new to seal — $BASE..integrate/$date has only board commits"
    return 0
  fi
  # <n> + <goal> from the ops/SPRINT.md header: "# SPRINT <n> — <goal>" (goal ends at 2+ spaces
  # or capacity:; — or - both accepted)
  local hdr n goal
  hdr="$(sed -n 's/^# SPRINT //p' "$OPS/SPRINT.md" 2>/dev/null | head -1 | tr -d '\r')"
  n="${hdr%%[!0-9]*}"
  # save-hops.md § 15.2 — the two refusals below strand nobody: `land` leaves the primary ON the wave
  # on purpose and only a seal moves it back, so a seal that refuses moves it back first (best-effort)
  # and then dies word for word. A good seal is unchanged — it checks the wave out itself.
  local onwave=""
  [ "$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)" = "integrate/$date" ] && onwave=1
  # no-dead-ends § 2 (amend-T-471 § 1): every open fix card of this wave is named, and the seal goes on —
  # it never waits for one. A re-land's own child seal (POLARIS_SEAL_NOCHECK) only puts back what landed.
  [ -n "${POLARIS_SEAL_NOCHECK:-}" ] || _seal_fix_open "$subjects" "$date" || true
  [ -n "$n" ] || { [ -z "$onwave" ] || git checkout -q "$BASE" 2>/dev/null || true
    int_off; die "cannot read the sprint number — ops/SPRINT.md needs a '# SPRINT <n> — <goal>' header"; }
  goal="$(printf '%s' "${hdr#"$n"}" | sed -e 's/^[[:space:]]*//' -e 's/^—[[:space:]]*//' -e 's/^-[[:space:]]*//' \
      -e 's/[[:space:]][[:space:]].*$//' -e 's/[[:space:]]*capacity:.*$//' -e 's/[[:space:]]*$//')"
  # tag gate (contract v2): absent → first wave of sprint n. Present AND an ancestor of $BASE →
  # a previous wave's checkpoint; the tag moves to this wave's merge below. Neither → the number
  # was REUSED on unrelated history — refuse before anything mutates.
  local oldtag
  oldtag="$(git rev-parse -q --verify "refs/tags/sprint/$n" || true)"
  if [ -n "$oldtag" ] && ! git merge-base --is-ancestor "$oldtag" "$BASE" 2>/dev/null; then
    [ -z "$onwave" ] || git checkout -q "$BASE" 2>/dev/null || true
    int_off
    die "sprint/$n exists and is not in $BASE history — reused sprint number; bump the ops/SPRINT.md header"
  fi
  # T-023: the sprint report rides the wave. Commit it on integrate/<date> BEFORE the merge (direct)
  # / the push (pr). $subjects was captured above, so the report never appears in the merge bullets;
  # it is a docs(sprint-N) commit with no [<ID>] suffix (ID resolution ignores it).
  git checkout -q "integrate/$date"
  # smooth.md § 3.1: the wave check, after every gate above and before the report and the merge. A red
  # exits from inside it with the wave open and the primary back on $BASE.
  _seal_wave_check "$date" "$subjects" "$ncwhy"
  # review-gate.md § 8.2: when a check ran in this seal, the tree that merges must be the tree it tested.
  # A move → ONE more check on the new tip; a second mismatch refuses, the wave open, nothing merged.
  # The flag is THIS seal's own (amend-T-445 § 6): once any check ran, the merge needs the tested tree
  # to equal the tree now, whatever a re-check does; a re-check runs its commands regardless of the
  # whole-test window or an earlier green stamp (_WC_FORCE), and one that runs nothing proves nothing.
  local wtree wnow wtries=0 wpre wsha wran=""
  [ -z "${_WC_RAN:-}" ] || wran=1
  while [ -n "$wran" ]; do
    wtree="$(_proof_tested "seal:$date" 2>/dev/null)" || wtree=""
    wnow="$(git rev-parse -q --verify "refs/heads/integrate/$date^{tree}" 2>/dev/null)" || wnow=""
    [ -n "$wtree" ] && [ "$wtree" = "$wnow" ] && break
    wtries=$((wtries+1))
    if [ "$wtries" -ge 2 ]; then
      git checkout -q "$BASE" 2>/dev/null || true
      int_off
      die "seal refused: the tree it would merge is not the tree that was tested ($(printf '%.7s' "${wtree:--}") ≠ $(printf '%.7s' "${wnow:--}")) — bash ops/polaris seal $date"
    fi
    printf '⛔ seal: integrate/%s moved after its check (tested tree %.7s, now %.7s) — checking again\n' "$date" "${wtree:--}" "${wnow:--}"
    subjects="$(git log --reverse --format=%s "$BASE..integrate/$date" | grep -v '^chore(board):' || true)"
    _WC_FORCE=1; _seal_wave_check "$date" "$subjects" "$ncwhy"; _WC_FORCE=""
  done
  # the seal's own report commit is the one thing allowed on top of the tested tip: it may add only the
  # sprint report (the same exemption suite_stamp_carry makes). The merge then names that exact commit.
  wpre="$(git rev-parse HEAD)"
  seal_report_commit "$n" "$date"
  wsha="$(git rev-parse HEAD)"
  if [ -n "$wran" ] && [ "$wsha" != "$wpre" ]; then
    wnow="$(git diff --name-only "$wpre" "$wsha" 2>/dev/null | grep -vxF "$(report_rel "$n")" || true)"
    if [ "$(git rev-parse -q --verify "$wsha^" 2>/dev/null)" != "$wpre" ] || [ -n "$wnow" ]; then
      git checkout -q "$BASE" 2>/dev/null || true
      int_off
      die "seal refused: the tree it would merge is not the tree that was tested ($(printf '%.7s' "$(git rev-parse "$wpre^{tree}")") ≠ $(printf '%.7s' "$(git rev-parse "$wsha^{tree}")")) — bash ops/polaris seal $date"
    fi
  fi
  # § 3.2: the stamp names the tip that merges (the report commit included), so a re-seal of that same
  # tip — a merge conflict resolved on $BASE, say — skips the check. Best-effort.
  if [ -n "${_WC_LINE:-}" ]; then
    mkdir -p "$PRIMARY/.polaris" 2>/dev/null || true
    printf '%s\t%s\n' "$(git rev-parse HEAD)" "$_WC_LINE" > "$PRIMARY/.polaris/wave-check" 2>/dev/null || true
  fi
  local msg
  msg="Sprint $n — $goal

$(printf '%s\n' "$subjects" | sed 's/^/- /')"
  git checkout -q "$BASE"
  if ! git merge --no-ff -q "$wsha" -m "$msg"; then     # the exact commit checked above, never the name
    git merge --abort 2>/dev/null || true
    int_off
    die "merge conflict sealing integrate/$date into $BASE — resolve by hand; seal never auto-resolves"
  fi
  # T-153 (sprint-report.md v3): the wave's burndown row, right after the merge — the sealed
  # subjects name the wave and the board holds the rest, so the numbers need no one to remember
  # them. $subjects was captured before the report commit, so the [<ID>] suffixes are the tasks
  # and nothing else. Best-effort inside: a ⚠ at worst, never a failed seal.
  # smooth.md § 3.4: a check skipped by hand leaves its why on the board — the event rides the
  # burndown's board commit just below.
  if [ -n "$ncwhy" ]; then mutex_on; evt wave-check-skipped "integrate/$date" "$ncwhy"; mutex_off; fi
  seal_burndown_row "$n" "$date" "$(printf '%s\n' "$subjects" | sed -n 's/.*\[\([^][]*\)\]$/\1/p' | tr '\n' ' ')"
  # the merge is behind us and the pushes below are the network-slow stretch — re-stamp so the
  # lease reads fresh across them (worktree-liveness.md § steals)
  [ -n "${INT_HELD:-}" ] && date +%s > "$LOCKS/.int-lease/epoch" 2>/dev/null || true
  local old7="" new7=""
  if [ -n "$oldtag" ]; then
    old7="$(git rev-parse --short "$oldtag")"
    git tag -f "sprint/$n" >/dev/null       # move the checkpoint to this wave's merge
    new7="$(git rev-parse --short "refs/tags/sprint/$n")"
  else
    git tag "sprint/$n"
  fi
  if [ "$PUB" = "pr" ]; then
    : # publish: pr (publish-modes v2): local staging seal — merge + tag stay on this machine; `finish` ships ONE ship/<date> link
  elif has_remote && [ "$PUSH" = "end" ]; then
    # push: end (hour.md § 2): merge + tag stay on this machine; finish makes the run's ONE push
    note "seal: kept on this machine — finish pushes base and tags in one push (push: end)"
  elif has_remote; then
    # push: wave — $BASE and its tag in ONE atomic push, so a pre-push check runs once and the two
    # can never part: success clears the protected-branch stamp, rejection records it (doctor reads
    # the count). A moved tag rides as a compare-and-swap, leased against the wave we know we're
    # replacing: the ONLY forced ref update POLARIS ever makes. Heavy slot around it (§ 3).
    local slease=""
    [ -z "$oldtag" ] || slease="--force-with-lease=refs/tags/sprint/$n:$oldtag"
    _heavy_on "seal push $BASE"
    if git push --atomic -q $slease origin "refs/heads/$BASE:refs/heads/$BASE" "refs/tags/sprint/$n" 2>/dev/null; then
      _heavy_off
      base_push_clear
    else
      _heavy_off
      base_push_reject
      if [ -n "$oldtag" ]; then
        note "⚠ push failed — push $BASE by hand: git push origin $BASE"
        tag_push_recovery_note "$n"
      else
        note "⚠ push failed — push by hand: git push origin $BASE sprint/$n"
      fi
      note "origin keeps rejecting $BASE? protected branch — set publish: pr in ops/CONVENTIONS.md and seal opens a PR instead"
    fi
  fi
  board_changed_touch   # fold succeeded (ops/contracts/brain.md): beacon first, then the brain
  # away.md § 7: a seal inside the self-land tail, with sealed tasks still waiting for their done,
  # leaves the refresh to the last done of that tail and marks it due.
  local swait=""
  # never-stall § 13.2: the self-land tail's seal job (POLARIS_SEAL_TAIL) is that same tail, in its own lease
  { [ -n "$seal_had" ] || [ -n "${POLARIS_SEAL_TAIL:-}" ]; } && _brain_wait_landed && swait=1
  if [ -n "$swait" ]; then
    touch "$PRIMARY/.polaris/brain-due" 2>/dev/null || true
  else
    brain_refresh_if_present  # follows the new base — a refresh failure notes ⚠, never fails the seal
  fi
  # the layout verdict follows it too (save-hops.md § 0.5), now that the merge and the tag stand —
  # done's call, word for word; never a failed seal, and a silent no-op until `hops --due` ships —
  # and the tune-up's verdict right after it (tune.md § 2). walk-away § 7: in-process, and left to
  # the tail's last done exactly when the brain refresh is (once per landing).
  [ -n "$swait" ] || _verdicts_refresh
  if [ -n "$oldtag" ]; then
    say "sprint $n re-sealed — integrate/$date merged into $BASE (--no-ff); sprint/$n: $old7 → $new7"
  else
    say "sprint $n sealed — integrate/$date merged into $BASE (--no-ff), tagged sprint/$n"
  fi
  # THE SEAL CHECK (safe-landing.md § 6): every task whose [<ID>] commit this seal just merged must
  # have its files on $BASE now. Still under the lease, so a mismatch re-lands in the same lane
  # (done's _done_reland: a wave, one [<ID>] commit, a child seal that skips this check), then the
  # next task. All green prints nothing. rc 2 (no feat branch left) is nothing to prove.
  if [ -z "${POLARIS_SEAL_NOCHECK:-}" ]; then
    local sid stf sbad src
    for sid in $(printf '%s\n' "$subjects" | sed -n 's/.*\[\([^][]*\)\]$/\1/p'); do
      _landed_net "$sid"; sbad="$_LN_BAD"; src="$_LN_RC"
      [ "$src" -eq 1 ] || continue
      stf="$(task_file "$sid")" || continue
      printf '⚠ %s did not fully arrive — re-landing\n' "$sid"
      ( cd "$PRIMARY" && _done_reland "$sid" "$stf" "$sbad" "$_LN_FROM" ) || true
    done
  fi
  [ -n "$seal_had" ] || int_off   # last mutation of the sealing pass is behind us — free the lane
  # A wave is not a run: a sprint may seal several times (INTEGRATOR.md § 4). So this POINTS at the
  # run-level verdict rather than calling it — an auto-called finish would print `⛔ pending:` inside
  # two successful seals out of three, and would put the whole suite between the merge and the push.
  if [ "$PUB" = "pr" ]; then note "wave staged locally — nothing pushed; finish ships the run as ONE link"
  else note "wave sealed. run over? bash ops/polaris finish"; fi
}

seal_sync() { # seal --sync <date> — pr mode only: finish the wave AFTER the human merges the PR
  # (ops/contracts/publish-modes.md). Steps: ff-only pull of $BASE · every [<ID>] subject of the
  # wave verified in $BASE (an unmerged OR squash-merged PR dies here, by name — the per-task
  # commits must survive) · sprint/<n> tag create-or-move per clean-history v2 (compare-and-swap
  # push; failure → by-hand note) · integrate/<date> deleted local+remote · per-task next step.
  # shared-checkout v1 (T-058): the sync leg is lane work too — int_on first (statement-level;
  # rc 3 `queued: ` propagates), dirty tree parks + proceeds, released on every exit.
  local date="$1"
  in_primary || die "seal --sync runs in the primary checkout — cd \"$PRIMARY\" first"
  local ss_had="${INT_HELD:-}"
  int_on "seal --sync $date" || return $?
  # dirty tree → park + caveat + proceed; park refused → the old die verbatim, tree untouched
  if ! git diff --quiet || ! git diff --cached --quiet; then
    if park "seal --sync $date"; then
      note "⚠ parked your dirt — bash ops/polaris unpark returns it"
    else
      int_off
      die "working tree not clean — commit or stash first"
    fi
  fi
  has_remote || { int_off; die "seal --sync needs an origin remote — the PR merge lives there"; }
  git rev-parse -q --verify "refs/heads/integrate/$date" >/dev/null \
    || { int_off; die "no branch integrate/$date — nothing to sync (a different day's wave? seal --sync <date>)"; }
  local hdr n goal
  hdr="$(sed -n 's/^# SPRINT //p' "$OPS/SPRINT.md" 2>/dev/null | head -1 | tr -d '\r')"
  n="${hdr%%[!0-9]*}"
  [ -n "$n" ] || { int_off; die "cannot read the sprint number — ops/SPRINT.md needs a '# SPRINT <n> — <goal>' header"; }
  # the wave's commits = integrate past its branch point — capture BEFORE the pull moves $BASE
  local mb; mb="$(git merge-base "$BASE" "integrate/$date")"
  # 1. base catches up to the merged PR — ff-only, never rebase, never merge
  git checkout -q "$BASE"
  git pull -q --ff-only origin "$BASE" \
    || { int_off; die "cannot fast-forward $BASE from origin — resolve by hand (--sync never rebases, never merges)"; }
  # 2. every task subject of the wave must now be in $BASE history (rule 1: subject suffix [<ID>]).
  #    A squash-merged PR collapsed them into one foreign subject → die naming the missing.
  local subj sid ids="" missing=""
  while IFS= read -r subj; do
    [ -n "$subj" ] || continue
    case "$subj" in
      *\[*\]) sid="${subj##*\[}"; sid="${sid%]}";;
      *) continue;;
    esac
    if landed_sha "$sid" >/dev/null; then ids="$ids $sid"; else missing="$missing $sid"; fi
  done <<EOF
$(git log --no-merges --format=%s "$mb..integrate/$date" | grep -v '^chore(board):' || true)
EOF
  [ -z "$missing" ] || { int_off; die "not in $BASE:$missing — the PR is unmerged, or was squash-merged (per-task commits must survive; merge with the MERGE COMMIT strategy). $BASE is already fast-forwarded to the PR merge; the sprint/$n tag, integrate/$date and the board are untouched"; }
  # T-153 (sprint-report.md v3): every task of the wave is proven in $BASE — the pr-mode moment
  # that matches direct mode's "right after the merge". Same row, same board commit, best-effort.
  seal_burndown_row "$n" "$date" "$ids"
  # 3. tag on the new $BASE HEAD — clean-history v2: create, or move an ancestor tag (CAS push)
  local oldtag old7 new7
  oldtag="$(git rev-parse -q --verify "refs/tags/sprint/$n" || true)"
  if [ -n "$oldtag" ] && ! git merge-base --is-ancestor "$oldtag" "$BASE" 2>/dev/null; then
    int_off
    die "sprint/$n exists and is not in $BASE history — reused sprint number; bump the ops/SPRINT.md header"
  fi
  if [ -n "$oldtag" ]; then
    old7="$(git rev-parse --short "$oldtag")"
    git tag -f "sprint/$n" >/dev/null
    new7="$(git rev-parse --short "refs/tags/sprint/$n")"
    git push -q --force-with-lease="refs/tags/sprint/$n:$oldtag" origin "refs/tags/sprint/$n" 2>/dev/null \
      || tag_push_recovery_note "$n"
    say "sprint $n synced — $BASE fast-forwarded to the PR merge; sprint/$n: $old7 → $new7"
  else
    git tag "sprint/$n"
    git push -q origin "refs/tags/sprint/$n" 2>/dev/null \
      || note "⚠ tag push failed — push by hand: git push origin sprint/$n"
    say "sprint $n synced — $BASE fast-forwarded to the PR merge, tagged sprint/$n"
  fi
  # 4. the wave is folded into $BASE — the integrate branch is done on both sides
  git branch -q -D "integrate/$date" 2>/dev/null || true
  git push -q origin ":refs/heads/integrate/$date" 2>/dev/null \
    || note "⚠ could not delete origin integrate/$date — by hand: git push origin :refs/heads/integrate/$date"
  board_changed_touch   # the fold completed here in pr mode (ops/contracts/brain.md)
  brain_refresh_if_present  # existing brain follows the fast-forwarded base; failure = ⚠ note only
  _verdicts_refresh   # and so do the layout and tune-up verdicts (save-hops.md § 0.5, tune.md § 2) — in-process, never a failed sync
  [ -n "$ss_had" ] || int_off   # fold complete — free the lane before the per-task next steps
  # 5. the [<ID>]-in-$BASE gate now passes — walk each task out
  if [ -n "$ids" ]; then
    note "next, per task:$ids — bash ops/polaris run-verify <ID> · bash ops/polaris done <ID>"
  else
    note "next: per landed task — bash ops/polaris run-verify <ID> · bash ops/polaris done <ID>"
  fi
}

cmd_history() { # history [--tasks <n>] — read-only changelog view of $BASE: first-parent, board
  # noise hidden. Sealed sprints read as one line each; a never-sealed board degrades to its
  # plain log minus chore(board): — it never dies.
  local n
  if [ "${1:-}" = "--tasks" ]; then
    n="${2:?usage: polaris history --tasks <n>}"
    git -C "$PRIMARY" rev-parse -q --verify "refs/tags/sprint/$n" >/dev/null \
      || die "no tag sprint/$n — only sealed sprints have a task view (polaris history lists them)"
    # multi-wave sprints (contract v2): the tag marks the LATEST wave's merge, so the range
    # starts at the OLDEST first-parent "Sprint <n> — " merge — every wave's tasks show. A
    # single-wave sprint finds its own merge → identical to the old sprint/<n>^1..sprint/<n>.
    local start
    start="$(git -C "$PRIMARY" log --first-parent --format='%H %s' "$BASE" -- 2>/dev/null \
      | awk -v n="$n" 'BEGIN{p="Sprint " n " — "} index(substr($0,42),p)==1 {sha=$1} END{if (sha) print sha}')"
    [ -n "$start" ] || start="$(git -C "$PRIMARY" rev-parse "refs/tags/sprint/$n")"
    git -C "$PRIMARY" log --no-merges --date=short --format='%h %ad %s' "$start^1..sprint/$n" \
      | grep -Ev '^[0-9a-f]+ [0-9-]+ (chore\(board\):|docs\(sprint-[0-9]+\): report)' || true
    return 0
  fi
  [ -z "${1:-}" ] || die "usage: polaris history [--tasks <n>]"
  git -C "$PRIMARY" log --first-parent --date=short --format='%h %ad %s' "$BASE" -- 2>/dev/null \
    | grep -Ev '^[0-9a-f]+ [0-9-]+ chore\(board\):' || true
  return 0
}

cmd_rollback() { # rollback <ID | sprint/<n>> — one forward revert commit on $BASE. Never resets,
  # never force-pushes; a conflicted revert aborts with the tree restored.
  # shared-checkout v1 (T-058): reverting $BASE is lane work — int_on first (statement-level;
  # rc 3 `queued: ` propagates), dirty tree parks + proceeds, released on every exit.
  local target="${1:?usage: polaris rollback <ID | sprint/<n>>}"
  local br; br="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)" || die "cannot resolve the current branch"
  [ "$br" = "$BASE" ] || die "rollback reverts on $BASE — you are on $br"
  local rb_had="${INT_HELD:-}"
  int_on "rollback $target" || return $?
  # dirty tree → park + caveat + proceed; park refused → the old die verbatim, tree untouched
  if ! git diff --quiet || ! git diff --cached --quiet; then
    if park "rollback $target"; then
      note "⚠ parked your dirt — bash ops/polaris unpark returns it"
    else
      int_off
      die "working tree not clean — commit or stash first"
    fi
  fi
  local sha
  case "$target" in
    sprint/*)
      git rev-parse -q --verify "refs/tags/$target" >/dev/null || { int_off; die "no tag $target — sealed sprints only"; }
      if ! git revert --no-edit -m 1 "$target" >/dev/null; then
        git revert --abort 2>/dev/null || true
        int_off
        die "conflicted revert of $target — aborted, tree restored; resolve by hand"
      fi
      ;;
    *)
      sha=""
      [ -f "$BOARD/done/$target.md" ] && sha="$(fm_get landed "$BOARD/done/$target.md" 2>/dev/null || true)"
      [ -n "$sha" ] || sha="$(landed_sha "$target" || true)"
      [ -n "$sha" ] || { int_off; die "no landed commit for $target — no landed: stamp in done/ and nothing in $BASE with subject suffix [$target]"; }
      if ! git revert --no-edit "$sha" >/dev/null; then
        git revert --abort 2>/dev/null || true
        int_off
        die "conflicted revert of $target ($sha) — aborted, tree restored; resolve by hand"
      fi
      ;;
  esac
  [ -n "$rb_had" ] || int_off
  say "reverted $target — one forward commit on $BASE: $(git log -1 --format=%s)"
}

_sync_close() { # _sync_close — no-dead-ends § 4: after sync fast-forwarded $BASE, every review/ card whose
  # [<ID>] subject is in $BASE history closes through `done <ID>` (a child, so one card's ⛔ never stops the
  # next), in ID order. Prints the closed count when any closed, then one line per card that did not, its
  # own ⛔ first. Never changes sync's rc.
  local f id ids="" closed="" n=0 o fails=""
  for f in "$BOARD/review/"*.md; do
    [ -f "$f" ] || continue
    id="${f##*/}"; id="${id%.md}"
    landed_sha "$id" >/dev/null || continue
    ids="$ids$id
"
  done
  [ -n "$ids" ] || return 0
  for id in $(printf '%s' "$ids" | LC_ALL=C sort -t- -k1,1 -k2,2n); do
    if o="$(cd "$PRIMARY" && "$SELF" done "$id" 2>&1)"; then
      closed="${closed:+$closed }$id"; n=$((n+1))
    else
      fails="$fails$(printf '%s\n' "$o" | tr -d '\r' | grep '^⛔' || true)
sync: $id did not close — bash ops/polaris done $id says why
"
    fi
  done
  [ "$n" -eq 0 ] || printf 'sync: closed %s landed card(s): %s\n' "$n" "$closed"
  [ -z "$fails" ] || printf '%s' "$fails" | sed '/^$/d'
  return 0
}

cmd_sync() { # sync — publish: pr only, silent unless it acts (ops/contracts/publish-modes.md v2).
  # ONE fetch. A ship/* branch merged (merge commit) into origin's $BASE → ff the local $BASE, push
  # sprint tags, delete the ship branch local + remote, one line. Not merged → nothing. Squash-merged
  # or diverged → one ⛔ line, nothing touched. Offline → one ⚠ line. publish: direct → no-op.
  publish_resolve
  [ "$PUB" = "pr" ] || return 0
  has_remote || return 0
  git -C "$PRIMARY" fetch -q origin 2>/dev/null || { printf '   ⚠ sync: origin unreachable — left everything as it was\n'; return 0; }
  local ob="refs/remotes/origin/$BASE" lb="refs/heads/$BASE" ships s sh merged="" open=""
  git -C "$PRIMARY" rev-parse -q --verify "$ob" >/dev/null || return 0
  ships="$(git -C "$PRIMARY" for-each-ref --format='%(refname)' 'refs/remotes/origin/ship/*' 2>/dev/null)"
  [ -n "$ships" ] || return 0
  for s in $ships; do
    if git -C "$PRIMARY" merge-base --is-ancestor "$s" "$ob" 2>/dev/null; then merged="$merged ${s#refs/remotes/origin/}"
    else open="$open $s"; fi
  done
  if [ -n "$merged" ]; then
    if ! git -C "$PRIMARY" merge-base --is-ancestor "$lb" "$ob" 2>/dev/null; then
      printf '⛔ sync: origin %s moved past your local %s — nothing touched, reconcile by hand\n' "$BASE" "$BASE"; return 0
    fi
    if [ "$(git -C "$PRIMARY" rev-parse --abbrev-ref HEAD 2>/dev/null)" = "$BASE" ]; then
      git -C "$PRIMARY" merge -q --ff-only "$ob" >/dev/null 2>&1 \
        || { printf '⛔ sync: could not fast-forward %s — nothing touched, reconcile by hand\n' "$BASE"; return 0; }
    else
      git -C "$PRIMARY" update-ref "$lb" "$ob" "$(git -C "$PRIMARY" rev-parse "$lb")" \
        || { printf '⛔ sync: could not fast-forward %s — nothing touched, reconcile by hand\n' "$BASE"; return 0; }
    fi
    local tg lt rt rtags   # new sprint tag → plain push; a moved one → compare-and-swap, as seal does
    rtags="$(git -C "$PRIMARY" ls-remote origin 'refs/tags/sprint/*' 2>/dev/null)"
    for tg in $(git -C "$PRIMARY" tag -l 'sprint/*'); do
      lt="$(git -C "$PRIMARY" rev-parse "refs/tags/$tg")"
      rt="$(printf '%s\n' "$rtags" | awk -v r="refs/tags/$tg" '$2==r{print $1}')"
      [ "$lt" = "$rt" ] && continue
      if [ -z "$rt" ]; then git -C "$PRIMARY" push -q origin "refs/tags/$tg" >/dev/null 2>&1 || true
      else git -C "$PRIMARY" push -q --force-with-lease="refs/tags/$tg:$rt" origin "refs/tags/$tg" >/dev/null 2>&1 || true; fi
    done
    for sh in $merged; do
      git -C "$PRIMARY" branch -q -D "$sh" >/dev/null 2>&1 || true
      git -C "$PRIMARY" push -q origin ":refs/heads/$sh" >/dev/null 2>&1 || true
    done
    board_changed_touch 2>/dev/null || true
    say "sync: ${merged# } merged — $BASE caught up, tags pushed, ship branch removed"
    _sync_close
    return 0
  fi
  # nothing merged: origin $BASE strictly ahead/behind/equal is fine; neither (a squash merge or a
  # rewritten base) means the ship branch can never be recognised as merged.
  if ! git -C "$PRIMARY" merge-base --is-ancestor "$ob" "$lb" 2>/dev/null \
     && ! git -C "$PRIMARY" merge-base --is-ancestor "$lb" "$ob" 2>/dev/null; then
    printf '⛔ sync: origin %s diverged from local (squash-merged? the ship PR needs a MERGE COMMIT) — nothing touched\n' "$BASE"
  fi
  return 0
}
