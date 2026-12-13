# POLARIS lib/builder.sh — the Builder lifecycle sourced by ops/polaris (the lib loader): claim/
# verify/handoff/release, the grant files_owned amendment, and resume.

cmd_claim() {
  board_pull   # T-148: before the wsjf pick — a task claimed on another machine has already left ready/ (first-run.md § 5)
  local id="${1:-}" f
  local explicit=1; [ -z "$id" ] && explicit=0
  # Candidate list: an explicit ID is the only candidate; auto-pick is EVERY ready task, sorted
  # by wsjf desc. We then take the first candidate we can lock. That fan-out is what makes N
  # parallel `claim` (no ID) — e.g. a fleet of Builder panes — land on N DISTINCT tasks instead
  # of all grabbing the top one and N-1 dying on its lock.
  local candidates
  if [ "$explicit" = 1 ]; then
    candidates="$id"
  else
    # NO `case` inside this $(...): bash 3.2 (macOS /bin/bash) cannot parse a case pattern's `)`
    # terminator inside command substitution — it reads it as the closing `)` of the `$(`. sort -rn
    # already coerces a blank/non-numeric wsjf to 0, so the ordering is identical without a sanitiser.
    candidates="$( { for f in "$BOARD/ready/"*.md; do
        [ -e "$f" ] || break
        b="${f##*/}"; printf '%s\t%s\n' "$(fm_get wsjf "$f")" "${b%.md}"
      done; } | sort -rn | cut -f2- )"
    [ -n "$candidates" ] || die "ready/ is empty — nothing to claim"
  fi

  local got="" cand
  local ov_id="" ov_cpat="" ov_apat="" ov_col="" ov_msg=""
  local af aid apat cpat
  while IFS= read -r cand; do
    [ -z "$cand" ] && continue
    # T-059 (ops/contracts/shared-checkout.md): branch-ID hygiene BEFORE any lock — a bad ID used
    # to become a bad ref name deep inside worktree add. Explicit → die; auto-pick → id_ok already
    # printed its one ⛔ line, move on to the next candidate.
    id_ok "$cand" || { [ "$explicit" = 1 ] && die "claim refused — invalid task ID (fix the ID and re-run)"; continue; }
    f="$(task_file "$cand" ready)" || { [ "$explicit" = 1 ] && die "$cand is not in ready/ (state: $(task_col "$cand" || echo unknown))"; continue; }
    if [ "$CLAIM_MODE" = "claim-branch" ]; then
      has_remote || die "claim: claim-branch requires an origin remote"
      if claim_branch_take "$cand"; then lock_take "$cand" || true
      elif [ "$explicit" = 1 ]; then die "taken — $cand claimed on another machine; try: polaris claim"
      else continue
      fi
    else
      if lock_take "$cand"; then :
      elif [ "$explicit" = 1 ]; then die "taken — $cand is locked by another session; try: polaris claim"
      else continue
      fi
    fi
    FAIL_LOCK_ID="$cand"; trap on_die EXIT   # we hold the lock from here — any die below must release it
    # smooth.md § 5.5: meta line 6 = the card's worktree, so `next` says resume only from that folder
    { wt_path "$cand"; printf '\n'; } >> "$LOCKS/$cand/meta" 2>/dev/null || true
    # T-059 claim-time disjointness gate, widened to ready ∪ active by T-086 (shared-checkout § v2.3):
    # the locked candidate's files_owned vs EVERY task in ready/ AND active/, both directions via
    # pat_overlap (observe.sh). Two planners racing can put overlapping tasks in ready/, and the
    # ready-gate never re-checks against already-claimed work — without this the overlap surfaces
    # two builds later as an integrator squash conflict. Clean board → zero output, zero extra git
    # work: the scan is frontmatter reads and (since T-086) fork-free pattern matching.
    #
    # The scan runs INSIDE the board mutex, and the placement IS the gate. Where it used to sit —
    # after lock_take, before the mutex — two sessions claiming two overlapping tasks could each
    # scan a board that showed neither of them in active/ yet, both pass, and both mv: the mutex was
    # taken after the decision it exists to protect. Held from here through the ready→active mv
    # below, decision and move are one atomic step. mutex_on is NOT re-entrant, so there is exactly
    # ONE acquisition per candidate and every exit from this iteration releases it — blocked/ below,
    # die (on_die runs mutex_off), or the claim after the loop.
    mutex_on
    ov_id=""; ov_cpat=""; ov_apat=""; ov_col=""
    # active/ FIRST, deliberately: when a candidate collides with both columns the active one is the
    # live conflict — someone is building it right now — and reporting it keeps T-059's message for
    # every board that already had one. ready/ is the addition, not the new precedence.
    for af in "$BOARD/active/"*.md "$BOARD/ready/"*.md; do
      [ -e "$af" ] || continue          # `continue`, not `break`: an empty column must not stop the other
      aid="${af##*/}"; aid="${aid%.md}"
      [ "$aid" = "$cand" ] && continue  # the candidate is still in ready/ — it never overlaps itself
      case "$af" in "$BOARD/ready/"*) ov_col=ready;; *) ov_col=active;; esac
      while IFS= read -r cpat; do
        [ -z "$cpat" ] && continue
        while IFS= read -r apat; do
          [ -z "$apat" ] && continue
          if [ -z "$ov_id" ] && pat_overlap "$cpat" "$apat"; then
            ov_id="$aid"; ov_cpat="$cpat"; ov_apat="$apat"
          fi
        done <<EOF_APAT
$(fm_list files_owned "$af")
EOF_APAT
      done <<EOF_CPAT
$(fm_list files_owned "$f")
EOF_CPAT
      [ -n "$ov_id" ] && break
    done
    if [ -n "$ov_id" ]; then
      # Both phrasings are spelled out here as literals, not composed from $ov_col, so they stay
      # greppable in the source: `overlaps active` (T-059) and `overlaps ready` (T-086) are pinned
      # in the contract and grepped by verify: and the readyoverlap drill. Output is byte-identical
      # to T-059's for the active case.
      if [ "$ov_col" = ready ]; then ov_msg="overlaps ready $ov_id"; else ov_msg="overlaps active $ov_id"; fi
      # explicit ID → refuse, naming the task and both patterns (on_die releases lock AND mutex).
      [ "$explicit" = 1 ] && die "claim refused: $cand files_owned '$ov_cpat' $ov_msg '$ov_apat' — re-groom or wait for $ov_id"
      # auto-pick → park the bad pairing in blocked/ with the remedy ON THE RECORD (ONE board
      # commit), release its lock, and keep claiming — the next candidate gets its own gate pass.
      note "⛔ $cand files_owned '$ov_cpat' $ov_msg '$ov_apat' → blocked/ — claiming the next candidate"
      mv "$BOARD/ready/$cand.md" "$BOARD/blocked/$cand.md"
      set_fm status blocked "$BOARD/blocked/$cand.md"
      printf -- "- ⛔ ownership overlap: files_owned '%s' %s '%s' — re-groom or wait for %s\n" \
        "$ov_cpat" "$ov_msg" "$ov_apat" "$ov_id" >> "$BOARD/blocked/$cand.md"
      evt blocked "$cand" "ownership overlap with $ov_id"
      board_commit "chore(board): block $cand (ownership overlap)"
      sync_board
      mutex_off
      lock_drop "$cand"; [ "$CLAIM_MODE" = "claim-branch" ] && claim_branch_drop "$cand"
      FAIL_LOCK_ID=""; trap - EXIT
      continue
    fi
    got="$cand"; break   # mutex still HELD — released after the ready→active mv below
  done <<EOF
$candidates
EOF
  [ -n "$got" ] || die "every ready task is currently claimed — nothing free to take"
  id="$got"
  FAIL_LOCK_ID="$id"; trap on_die EXIT

  local pts; pts="$(fm_get points "$BOARD/ready/$id.md")"
  # NO mutex_on here: the disjointness gate above took it and still holds it, so the scan that
  # cleared this candidate and the move that acts on it cannot be split by another session.
  mv "$BOARD/ready/$id.md" "$BOARD/active/$id.md"   # plain mv: board paths are untracked on base
  who; set_fm owner "$WHO" "$BOARD/active/$id.md"
  set_fm branch "feat/$id" "$BOARD/active/$id.md"
  set_fm status active "$BOARD/active/$id.md"
  evt claim "$id" "" "$pts"
  # SKILL DELIVERY telemetry (ops/contracts/self-skills.md § 4) — the ONLY thing the skills seam
  # records anywhere. One `skill-hit` per POLARIS-written skill whose `metadata.polaris.paths`
  # overlap what this task owns: eviction (`skill prune`) is a data rule over exactly these lines,
  # so a skill nothing is ever delivered for is a skill that stops costing prompt bytes. Emitted
  # INSIDE the mutex and BEFORE board_commit, so the events ride the SAME board commit as the claim
  # — a second commit would race every other lane's board write for nothing. `command -v` guards it
  # because an older installed lib/ predates skills.sh, and a missing module must never cost a claim.
  if command -v skill_paths >/dev/null 2>&1; then
    local sk_own sk_name sk_globs sk_glob sk_p sk_hit
    sk_own="$(fm_list files_owned "$BOARD/active/$id.md" 2>/dev/null | grep . || true)"
    for sk_name in "$PRIMARY"/.claude/skills/*/; do
      [ -d "$sk_name" ] || continue
      sk_name="${sk_name%/}"; sk_name="${sk_name##*/}"
      sk_globs="$(skill_paths "$sk_name" 2>/dev/null || true)"   # rc 1 = not POLARIS-written = invisible
      [ -n "$sk_globs" ] || continue
      sk_hit=""
      while IFS= read -r sk_glob; do
        [ -n "$sk_glob" ] || continue
        while IFS= read -r sk_p; do
          [ -n "$sk_p" ] || continue
          if pat_overlap "$sk_p" "$sk_glob"; then sk_hit=1; break; fi   # both directions, the claim gate's matcher
        done <<EOF_SKOWN
$sk_own
EOF_SKOWN
        [ -z "$sk_hit" ] || break
      done <<EOF_SKGLOB
$sk_globs
EOF_SKGLOB
      if [ -n "$sk_hit" ]; then evt skill-hit "$sk_name" "$id"; fi
    done
  fi
  board_commit "chore(board): claim $id"
  sync_board
  mutex_off; FAIL_LOCK_ID=""; trap - EXIT

  local wt; wt="$(wt_path "$id")"
  # T-059: wt_add (lib/workspace.sh) replaces the inline retry loop — one shared primitive with
  # cmd_resume. index.lock-only retries, ONE stray-feat repair, and any other failure re-emits
  # git's REAL stderr instead of the old blanket "git index busy" guess.
  wt_add "$id"
  # the worktree beat (ops/contracts/worktree-liveness.md): claim is the first writer, so a session
  # that never runs another command is still provably live for wt_live_minutes. Best-effort, rc 0.
  beat_touch "$id"
  # session state (ops/contracts/role-handover.md § session state): `task` on every claim, `plan`
  # on the first claim (the task's plan: slug, may be empty), re-marked by rider a below — `next` reads `plan` to tell a
  # foreign task from this run's under drain: plan. Per checkout, gitignored, every line best-effort,
  # and nothing without a session id (a plain shell, CI) — the same shape evt() uses for last-event.
  local hs
  if [ -n "${CLAUDE_CODE_SESSION_ID:-}" ]; then
    hs="$PRIMARY/.polaris/handover/$CLAUDE_CODE_SESSION_ID"
    mkdir -p "$hs" 2>/dev/null || true
    printf '%s\n' "$id" 2>/dev/null > "$hs/task" || true
    # Rider a (safe-landing v1.1 § D): a marker naming ANOTHER plan is overwritten with this task's
    # plan once no task of the marked plan is left in active/ or review/ (this task excluded) — so a
    # second plan run in the same session is not held as foreign. Same plan → untouched. One awk; an
    # empty column leaves its glob unexpanded, and BEGIN drops it (active/ always holds this task).
    local hp_new hp_old hp_live
    hp_new="$(fm_get plan "$BOARD/active/$id.md" 2>/dev/null || true)"
    if [ ! -e "$hs/plan" ]; then
      printf '%s\n' "$hp_new" 2>/dev/null > "$hs/plan" || true
    else
      hp_old="$(tr -d '\r\n' < "$hs/plan" 2>/dev/null || true)"
      if [ "$hp_old" != "$hp_new" ]; then
        hp_live="$(awk -v k="$hp_old" -v me="$id.md" '
          BEGIN { for (i = 1; i < ARGC; i++) if (index(ARGV[i], "*")) delete ARGV[i] }
          FNR==1 { fs=0; seen=0; n=split(FILENAME, a, "/"); skip=(a[n]==me) }
          skip { next }
          /^---[\r]?$/ { fs++; if (fs==2 && !seen && k=="") c++; next }
          fs==1 && index($0, "plan:")==1 && !seen {
            seen=1; s=substr($0, 6)
            sub(/[ \t]#.*$/,"",s); sub(/^[ \t]*/,"",s); sub(/[ \t\r]*$/,"",s)
            if (s==k) c++
          }
          END { print c+0 }' "$BOARD/active/"*.md "$BOARD/review/"*.md 2>/dev/null || true)"
        [ "$hp_live" = 0 ] && { printf '%s\n' "$hp_new" 2>/dev/null > "$hs/plan" || true; }
      fi
    fi
  fi
  say "claimed $id → cd \"$wt\""
  # bootstrap: a fresh worktree is a bare checkout — node_modules/.venv/target are gitignored and
  # absent, so a real repo's `verify:`/full suite fails until deps are installed, in a dir the Builder
  # doesn't own. Run the configured install here so the green-gate can actually pass. Opt-in: no key,
  # no-op (unchanged behavior). Failure is a note, not a die — the Builder can install by hand.
  local bootstrap; bootstrap="$(cfg bootstrap "")"
  if [ -n "$bootstrap" ]; then
    note "bootstrap: installing deps in the worktree ($bootstrap)…"
    ( cd "$wt" && bash -c "$bootstrap" ) \
      && note "bootstrap ok — deps ready" \
      || note "⚠ bootstrap failed — install deps in the worktree before verify (cmd: $bootstrap)"
  fi
  # primary-anchored on purpose (ops/contracts/quiet-board.md): the moved set is ignored on base,
  # so the Builder's worktree contains NO ops/board — a repo-relative task path would point at
  # nothing. Contract paths stay repo-relative: contracts live on base, present in every worktree.
  note "read: task file at \"$BOARD/active/$id.md\" + its contract + context_files. Build only inside files_owned."
  note "when green: polaris handoff   ·   to abort: polaris release $id --to ready"
  # T-087 (shared-checkout v2 §4): claim CLOSES with an instruction, not an observation — a printed
  # `cd` is prose a session can skip, and a session that skips it works in the shared primary.
  # TWO callers, two entries, both pinned: a top-level session (the human's parallel-chat workflow,
  # and every fleet pane) enters with EnterWorktree and gets no prompt; a conductor-spawned subagent
  # has its cwd PINNED at launch and EnterWorktree REFUSES there — it only accepts paths under
  # .claude/worktrees/ — so absolute paths under the worktree are that caller's PRIMARY instruction.
  # Each line stays ON ONE LINE, never hard-wrapped: verify: greps them, here and in the role files.
  note "now enter the worktree — every command until handoff runs there"
  note "top-level session: EnterWorktree({path: \".polaris/wt/<ID>\"}) · pinned-cwd subagent or any other CLI: run everything via absolute paths under .polaris/wt/<ID> (or cd there in the SAME call — a subagent's Bash resets its working folder between calls)"
}

_verify_listsum() { # _verify_listsum <taskfile> — the task's verify list as `fm_list verify` prints it,
  # fingerprinted: cksum's two numbers joined by `-` (minutes.md § 12). One pipeline, no per-line fork.
  set -- $(fm_list verify "$1" 2>/dev/null | cksum)
  printf '%s-%s' "${1:-}" "${2:-}"
}
_verify_stamp_write() { # _verify_stamp_write <ID> <taskfile> — after a GREEN verify run in the task's
  # worktree: record `<HEAD sha> <listsum>` in the PRIMARY's .polaris/verify-stamp/<ID> (minutes.md
  # § 12, correcting § 7), so a skip later rests on both facts — this commit was proven, and by this
  # very list. Only a clean tree is stamped — with uncommitted edits the thing proven is not the
  # commit — and a dirty run drops any older stamp. An EMPTY list (cksum's byte count 0) proved
  # nothing, so it is never stamped and an older stamp goes too (minutes.md § 12, v2.4). Best-effort.
  local vs="$PRIMARY/.polaris/verify-stamp" vh vl
  vh="$(git rev-parse HEAD 2>/dev/null || true)"
  vl="$(_verify_listsum "$2")"
  if [ -n "$vh" ] && [ "${vl##*-}" != 0 ] && [ -z "$(git status --porcelain 2>/dev/null | head -1)" ]; then
    mkdir -p "$vs" 2>/dev/null || true
    printf '%s %s\n' "$vh" "$vl" 2>/dev/null > "$vs/$1" || true
  else
    rm -f "$vs/$1" 2>/dev/null || true
  fi
}
_verify_stamp_ok() { # _verify_stamp_ok <ID> <sha> <taskfile> — rc 0 only when the stamp is exactly
  # `<sha> <listsum of the task file NOW>`. No stamp, an old one-field stamp, another commit or an
  # edited list → rc 1, and the caller runs the commands. The list is fingerprinted only once a
  # stamp exists, so the common no-stamp path costs no process at all. An empty list is never
  # proven (minutes.md § 12, v2.4): rc 1 whatever the stamp says, and the caller takes the old path.
  local vf="$PRIMARY/.polaris/verify-stamp/$1" vl="" vn
  [ -n "$2" ] && [ -f "$vf" ] || return 1
  IFS= read -r vl < "$vf" || [ -n "$vl" ] || return 1
  vl="${vl%$'\r'}"
  vn="$(_verify_listsum "$3")"
  [ "${vn##*-}" != 0 ] && [ "$vl" = "$2 $vn" ]
}

cmd_verify() {
  local id="${1:-}"; [ -n "$id" ] || id="$(current_task_id)" || die "not on a feat/<ID> branch — pass the ID"
  local tf; tf="$(task_file "$id" active)" || die "$id is not in active/"
  beat_touch "$id"                 # worktree-liveness: a verifying session is a live one
  check_ownership "$tf" HEAD
  check_rules HEAD "$id"           # ID threaded: an `ask` rule cleared by <ID>'s approved: list
  run_verify_cmds "$tf"
  _verify_stamp_write "$id" "$tf"
  # capture check, the ⚠ twin of handoff's gate (ops/contracts/visual-check.md): the same body in
  # lib/visual.sh and the same sentence, but mid-flight it only warns — a Builder may verify before
  # the shot is taken. The die lives in cmd_handoff.
  visual_gate "$id" warn 2 ""
  # stale-guide ⚠ (ops/contracts/save-hops.md § 6): handoff's twin, read off this worktree's HEAD.
  guide_stale_hint "$tf" HEAD
}

cmd_handoff() { # handoff [ID] [--saw "<text>"] [--no-before "<why>"] [--hold] [--ack-old "<path>: <why>"]…
  # The FIRST non-flag argument is the ID and both flags take a value, in any order, before or after
  # it (ops/contracts/visual-check.md § v2.7). Until 6.6.0 this line was `local id="${1:-}"` with no
  # parsing at all, so `handoff --saw "…"` read as a task literally named `--saw`. Ten call sites
  # across the kit — every selftest drill, every printed ship recipe — pass the ID positionally and
  # keep working byte-identically, which is exactly what the pack-visual golden pins.
  # `--saw` is the caption that goes beside the pictures; the gate checks it for EMPTINESS and
  # nothing else. `--no-before` says there was nothing to photograph yet (a brand-new screen), drops
  # the requirement from two captures to one, and its reason is recorded in the caption so a missing
  # before-shot is visible rather than silent.
  # `--hold` (smooth.md § 5.3) stops at review/: the card is stamped `held: yes` and nothing lands it
  # by itself — not self_land, not next's integrate row, not a sibling's seal — until a typed land.
  # `--ack-old "<path>: <why>"` (faster-lanes § 4, repeatable) keeps a listed file's old words on
  # purpose; the why is text only — written to Notes, never run — and clears no other gate.
  local id="" saw="" nobefore="" need=2 hold="" ackp ackw
  _OW_ACKS=""
  local uho='usage: polaris handoff [ID] [--saw "<what the after shot shows>"] [--no-before "<why there was nothing to photograph>"] [--hold] [--ack-old "<path>: <why>"]'
  while [ $# -gt 0 ]; do case "$1" in
    --hold)      hold=1; shift;;
    --ack-old)   ackp="${2:-}"; [ $# -ge 2 ] && shift 2 || shift
                 case "$ackp" in *": "*) ackw="${ackp#*: }"; ackp="${ackp%%: *}";; *) ackw="";; esac
                 case "$ackp$ackw" in *"
"*|*"	"*) ackw="";; esac
                 [ -n "$ackp" ] && [ -n "$ackw" ] || die "--ack-old needs \"<path>: <why>\" — $uho"
                 _OW_ACKS="$_OW_ACKS$ackp	$ackw
";;
    --saw)       saw="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    --no-before) nobefore="${2:-}"; [ $# -ge 2 ] && shift 2 || shift
                 [ -n "$nobefore" ] || die "--no-before needs the reason — it is what the caption shows in place of the before-shot. $uho"
                 need=1;;
    -*)          die "unknown flag $1 — $uho";;
    *)           [ -n "$id" ] || id="$1"; shift;;
  esac; done
  [ -n "$id" ] || id="$(current_task_id)" || die "not on a feat/<ID> branch — pass the ID"
  local tf; tf="$(task_file "$id" active)" || die "$id is not in active/"
  beat_touch "$id"                 # worktree-liveness: the handoff beats, so done sees a LIVE own lane
  git diff --quiet && git diff --cached --quiet || die "uncommitted changes — commit on feat/$id first"
  check_ownership "$tf" "feat/$id"
  check_rules "feat/$id" "$id"     # ID threaded: an `ask` rule cleared by <ID>'s approved: list
  # faster-lanes § 4 and § 5: two checks that can only refuse, before the verify commands and before
  # any board write — old words this card changed still in files it does not own; a new CLI command
  # that bootstrap.py neither pre-approves nor excludes.
  _OW_KEPT=""; _OW_LEFT=""
  _handoff_old_words "$id" "$tf" || exit 1
  _handoff_new_verbs "$id" || exit 1
  # Verify once (minutes.md § 12): the verify COMMANDS are skipped only when the stamp names this
  # exact HEAD, its list fingerprint matches the task file's verify list now, and the tree is clean
  # — the same code, proven by the same list. Ownership and rules (which carries the surfaces and
  # freshness gates) ran above regardless.
  local vsha
  vsha="$(git rev-parse HEAD 2>/dev/null || true)"
  if _verify_stamp_ok "$id" "$vsha" "$tf" && [ -z "$(git status --porcelain 2>/dev/null | head -1)" ]; then
    say "verify: proven at $(printf '%.7s' "$vsha") — not re-run"
  else
    # review-gate § 8.3: handoff alone prints one `check: verify[<k>] — rc <n> — <last line>` per line
    # it ran; verify and run-verify call the same runner without this and stay byte-unchanged.
    local _RVL_CHECK=1
    run_verify_cmds "$tf"
    _RVL_CHECK=""
    _verify_stamp_write "$id" "$tf"
  fi
  # capture gate (ops/contracts/visual-check.md § v2.6) — body in lib/visual.sh: a diff that touches
  # a visual: path ships with its pictures and a word about them, or not at all, and it dies HERE,
  # before any board write, so the task stays in active/. cmd_verify runs the same body in warn mode.
  visual_gate "$id" die "$need" "$saw"
  # The gate passed, so the captures are real: file any that landed outside this task's shot folder,
  # then write the caption that goes beside them. Both still before the board write, so a refusal
  # above leaves nothing behind, and both no-ops in a repo that sets no visual: key.
  visual_file_strays "$id"
  visual_caption "$id" "$saw" "$nobefore"
  map_delta_hint "$tf" "feat/$id"
  guide_stale_hint "$tf" "feat/$id"   # a removed path some guide it does not own still cites → ⚠, never a refusal
  # publish: pr — feat branches never leave the machine; seal pushes ONE integrate branch instead
  # (ops/contracts/publish-modes.md). Everything else stays byte-identical to direct mode.
  publish_resolve
  # push: end (ops/contracts/hour.md § 2, the default on one machine): nobody ever used the pushed
  # feat/<ID> — land merges the LOCAL branch and done deletes the copy — so the handoff pushes
  # nothing, and no ⚠ Note or push-fail event can arise. pr mode never reads the key at all.
  [ "$PUB" = "pr" ] || _push_resolve
  # T-059 (ops/contracts/shared-checkout.md): the push was ONE unguarded attempt, so one network
  # hiccup stranded a FINISHED task in active/ with its lock held. Now 3 attempts 0.5s apart, ONE
  # stray_feat_repair between attempts when a ref literally named `feat` shadows the push, and a
  # persistent failure DEGRADES below instead of dying — direct-mode landing merges the LOCAL
  # branch, so the work is safe either way.
  local pushed=1
  local perr ptry repaired
  if [ "$PUB" != "pr" ] && [ "$PUSH" = "wave" ] && has_remote; then
    pushed=0
    perr="$(mktemp)"
    ptry=1
    repaired=0
    while :; do
      if git push -q -u origin "feat/$id" 2>"$perr"; then pushed=1; break; fi
      [ "$ptry" -ge 3 ] && break
      if [ "$repaired" -eq 0 ]; then
        if grep -q "refs/heads/feat'" "$perr" 2>/dev/null \
           || [ -n "$(git -C "$PRIMARY" ls-remote --heads origin feat 2>/dev/null | head -1)" ]; then
          repaired=1
          stray_feat_repair
        fi
      fi
      ptry=$((ptry+1))
      sleep 0.5
    done
    if [ "$pushed" -eq 0 ]; then cat "$perr" >&2; fi
    rm -f "$perr"
  fi
  mutex_on
  mv "$BOARD/active/$id.md" "$BOARD/review/$id.md"
  set_fm status review "$BOARD/review/$id.md"
  if [ "$pushed" -eq 0 ]; then
    # a finished task is NEVER stranded by the network: the contract's ⚠ Note + push-fail event
    # ride the same board commit, and land merges the local branch.
    printf -- '- ⚠ push failed at handoff — feat/%s is local-only; land merges the local branch\n' "$id" >> "$BOARD/review/$id.md"
    evt push-fail "$id" "feat/$id local-only after 3 push attempts"
  fi
  if [ -n "$_OW_KEPT" ]; then
    printf '%s' "$_OW_KEPT" | while IFS= read -r ackp; do
      [ -n "$ackp" ] && printf -- '- old words kept: %s\n' "$ackp" >> "$BOARD/review/$id.md"
    done
  fi
  if [ -n "$_OW_LEFT" ]; then        # amend-T-462 § 1b: the advisory's paths, at most 10 lines
    printf '%s' "$_OW_LEFT" | awk 'NF { k++; if (k <= 10) print "- old words left: " $0 } END { if (k > 10) printf "- (+%d more)\n", k - 10 }' >> "$BOARD/review/$id.md"
  fi
  evt handoff "$id"
  if [ -n "$hold" ]; then
    fm_stamp held yes "$BOARD/review/$id.md"
    printf -- '- held: %s waits in review/ — held on purpose, so the plan'"'"'s approval does not land it; to lift the hold: bash ops/polaris approve %s merge -m "<their words>" — it lands by itself\n' "$id" "$id" >> "$BOARD/review/$id.md"
    evt hold "$id"
  fi
  # approve-once § 4: a risk: high card its plan's record covers lands on the plan's approval — here or
  # away, auto or not. Nothing is stamped; the line is printed after the commit, the event rides it.
  local awayl=""
  _handoff_away_yes "$id" "$BOARD/review/$id.md"
  # review-gate § 3.1: a gated (risk: high) card gets its reviewer — `review: pending <n>` rides this
  # commit, the line is printed after handoff's own output. The scalar is display only: the gate reads
  # the record. An unreadable record still stamps (round 1 at worst); the gate fails closed on it.
  local rvl=""
  _handoff_review_stamp "$id" "$BOARD/review/$id.md"
  # Last lane landed? Count inside the mutex (post-mv, pre-commit) so the all-review event
  # rides this same board commit. Without this notice, a fleet of one-task pane sessions
  # ends and the board sits in review/ silently — nobody integrates.
  local nact nrdy notice=""
  nact="$(ls "$BOARD/active" 2>/dev/null | grep -c '\.md$' || true)"
  nrdy="$(ls "$BOARD/ready" 2>/dev/null | grep -c '\.md$' || true)"
  if [ "${nact:-0}" -eq 0 ] && [ "${nrdy:-0}" -eq 0 ]; then
    evt all-review "$id" "last lane landed — board is all review"
    notice="integrate"
  elif [ "${nact:-0}" -eq 0 ]; then
    notice="queue"
  fi
  board_commit "chore(board): handoff $id"
  sync_board
  mutex_off; trap - EXIT
  say "$id → review/. Lock stays until the Integrator lands it. Session may close."
  _SL_YES_LINE="$awayl"   # review round 1: self_land prints it once the land has gone through
  [ "$pushed" -eq 0 ] && note "⚠ push failed ×3 — feat/$id is local-only; the board moved anyway and land merges the local branch"
  if [ -n "$hold" ]; then
    printf 'held: %s waits in review/ — held on purpose, so the plan'"'"'s approval does not land it; to lift the hold: bash ops/polaris approve %s merge -m "<their words>" — it lands by itself\n' "$id" "$id"
    [ -z "$rvl" ] || printf '%s\n' "$rvl"
    return 0
  fi
  case "$notice" in
    integrate) say "all lanes done — nothing left building. Integrate now: \"You are the INTEGRATOR. Land everything in ops/board/review/.\"";;
    queue)     note "$nrdy ready task(s) still queued — the board hands you the next step: bash ops/polaris next";;
  esac
  [ -z "$rvl" ] || printf '%s\n' "$rvl"
  # T-088 (shared-checkout v2 §5): under landing: self the handoff CONTINUES into the landing —
  # the last statement on purpose, so its rc (0, or 3 for a queued lane) is the handoff's rc.
  self_land "$id" "$notice"
}

_handoff_away_yes() { # _handoff_away_yes <ID> <taskfile> — approve-once § 4, called by cmd_handoff INSIDE
  # its board mutex (no second mutex_on). Stamps NOTHING. When the card is risk: high and plan_covers
  # passes THROUGH the plan record (approve-once § 1: its plan's record lists the card), sets handoff's
  # awayl to the § 4 `approved:` line. Presence is not read: the same line here or away, auto mode or
  # not. A held: yes card never reaches the record (amendment T-435), autonomy: standard fails
  # plan_covers, a card covered only by stamped entries gets no line.
  # T-446 (wave 1 review, low): the away-yes event is NOT written here any more — a handoff commit
  # cannot know the land will go through. self_land writes it, beside the printed line, after the land.
  local id="$1" tf="$2"
  [ "$(fm_get risk "$tf" 2>/dev/null || true)" = "high" ] || return 0
  plan_covers "$tf" >/dev/null 2>&1 || return 0
  _plan_record_covers "$tf" || return 0
  awayl="approved: $id lands on plan $_PLAN_REC_SLUG's approval (risk: high) — the close names it"
  return 0
}

_handoff_review_stamp() { # _handoff_review_stamp <ID> <taskfile> — review-gate § 3.1, called by cmd_handoff
  # INSIDE its board mutex. A gated card (risk: high) is stamped `review: pending <last round + 1>` and
  # handoff's rvl gets the § 3.1 line. Every other card: nothing touched, nothing loaded. The review
  # lib is loaded with § 0's one line; missing → no stamp and no line here, and self_land fails closed
  # with § 0's reason (the card waits in review/).
  local id="$1" tf="$2" n
  [ "$(fm_get risk "$tf" 2>/dev/null || true)" = "high" ] || return 0
  declare -F _review_gate >/dev/null 2>&1 || . "$OPS_DIR/lib/review.sh" 2>/dev/null || true
  declare -F _review_last >/dev/null 2>&1 || return 0
  # T-462 (review of the gate, addition 2): a card whose review already passes — a clean round of the
  # tree handed off — is not asked for another round; stamp and line only when the gate fails.
  if declare -F _review_gate >/dev/null 2>&1 && _review_gate "$tf" >/dev/null 2>&1; then return 0; fi
  _review_last "$id" || true       # rc 2 = unreadable: display only here, the gate fails closed on it
  case "${_RV_N:-}" in ''|*[!0-9]*) _RV_N=0;; esac
  n=$((_RV_N + 1))
  fm_stamp review "pending $n" "$tf"
  rvl="review: $id needs a separate reviewer before it lands (round $n of $(_review_rounds)) — conductor: spawn a REVIEWER (bash ops/polaris route --role REVIEWER); no subagent tool: bash ops/polaris next names it"
  return 0
}

_ow_phrases() { # _ow_phrases — faster-lanes § 4: reads `git diff -U0` on stdin (run from the worktree's
  # top, so a changed path is also a readable path), prints the count of changed phrases on line 1 and
  # then at most 40 of them, one per line, in diff order. Pure text: nothing it reads is run. A binary
  # file has no -/+ lines in a diff, so it is never read; the new copy of a file is read only when one
  # of its removed lines gave a phrase. Lengths count characters (UTF-8 continuation bytes skipped).
  LC_ALL=C awk '
    function clen(s,  t, n) { t = s; n = gsub(/[\200-\277]/, "", t); return length(s) - n }
    function trim(s) { sub(/^[ \t\r]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
    function add(p, kind, fld) {
      if ((F SUBSEP p) in seen) return
      seen[F SUBSEP p] = 1; nc++; C[nc] = p; CF[nc] = F; CK[nc] = kind; CD[nc] = fld; want[F] = 1
    }
    function pieces(b,  n, a, i, p) {
      gsub(/\$\{[^}]*\}/, "\001", b); gsub(/\$\([^)]*\)/, "\001", b)
      gsub(/\$[A-Za-z_][A-Za-z0-9_]*/, "\001", b); gsub(/\$[0-9@*#?!$-]/, "\001", b)
      gsub(/%[-+ #0]*[0-9*]*(\.[0-9*]*)?[a-zA-Z%]/, "\001", b); gsub(/\\./, "\001", b)
      n = split(b, a, "\001")
      for (i = 1; i <= n; i++) { p = trim(a[i]); if (clen(p) >= 16 && index(p, " ")) add(p, "t", "") }
    }
    function lits(s,  i, j, L, c, d, q, b) {
      i = 1; L = length(s)
      while (i <= L) {
        c = substr(s, i, 1)
        if (c != "\"" && c != "\047") { i++; continue }
        q = c; j = i + 1; b = ""
        while (j <= L) {
          d = substr(s, j, 1)
          if (q == "\"" && d == "\\" && j < L) { b = b d substr(s, j + 1, 1); j += 2; continue }
          if (d == q) break
          b = b d; j++
        }
        if (j > L) return
        pieces(b); i = j + 1
      }
    }
    /^diff --git / { hunk = 0; F = ""; skip = 1; next }
    !hunk && /^--- / { p = substr($0, 5); sub(/^a\//, "", p); if (p != "/dev/null") F = p; next }
    !hunk && /^\+\+\+ / { p = substr($0, 5); sub(/^b\//, "", p); if (p != "/dev/null") F = p
                         skip = (F == "" || index(F, "ops/tests/") == 1 || index(F, "kit/ops/lib/selftest/") == 1)
                         next }
    /^@@/ { hunk = 1; next }
    !hunk { next }
    /^\+/ { ADD = ADD substr($0, 2) "\n"; next }
    !/^-/ || skip { next }
    { s = substr($0, 2) }
    F ~ /\.md$/ {
      s = trim(s)
      if (substr(s, 1, 2) == "- " || substr(s, 1, 2) == "* " || substr(s, 1, 2) == "> ") s = substr(s, 3)
      else if (s ~ /^#+ /) sub(/^#+ /, "", s)
      s = trim(s)
      if (clen(s) >= 24) add(s, "m", "")
      next
    }
    F ~ /\.tsv$/ {
      t = index(s, "\t"); f = (t ? substr(s, 1, t - 1) : s); sub(/\r$/, "", f)
      if (clen(f) >= 3) add(f ":", "v", f)
      next
    }
    s ~ /(^|[^A-Za-z0-9_])(printf|say|note|die|finding|echo|warn)([^A-Za-z0-9_]|$)/ || index(s, "print(") { lits(s) }
    END {
      for (k = 1; k <= nc; k++) {
        f = CF[k]
        if (!(f in got)) {
          got[f] = 1; NEW[f] = ""
          while ((getline ln < f) > 0) { NEW[f] = NEW[f] ln "\n" }
          close(f)
        }
        p = C[k]
        if (index(ADD, p) || index(NEW[f], p)) continue
        if (CK[k] == "v" && (substr(NEW[f], 1, length(CD[k])) == CD[k] || index(NEW[f], "\n" CD[k]))) continue
        if (p in kept) continue
        kept[p] = 1; n++; O[n] = p
      }
      print n + 0
      for (k = 1; k <= n && k <= 40; k++) print O[k]
    }'
}

_handoff_old_words() { # _handoff_old_words <ID> <taskfile> — faster-lanes § 4 (+ amend-T-462), called by
  # cmd_handoff after check_rules and before the verify commands, so a refusal is rc 1 before any board
  # write. Reads handoff's _OW_ACKS (`<path>TAB<why>` lines); sets _OW_KEPT and _OW_LEFT (`<path>:<line>
  # — <phrase>` lines), the Notes lines handoff writes at the move to review/. In the kit's own project
  # (kit/ops/polaris exists) a listed path refuses; in any other repo the same list is an advisory and
  # the handoff goes on (amend-T-462 § 1b). The phrases go to git grep in a file (-F -f): searched as
  # fixed text, never run, never an option; a search that errors is said once and never blocks.
  local id="$1" tf="$2" top cut mb list n p kit="" owned ctr hits path ln ph pat why o refuse="" left="" kept="" nl='
' pf of ef grc
  _OW_KEPT=""; _OW_LEFT=""
  top="$(git rev-parse --show-toplevel 2>/dev/null)" || return 0
  cut="$(_cut_of "$id")"
  mb="$(git -C "$top" merge-base "$cut" HEAD 2>/dev/null)" || return 0
  list="$(cd "$top" && git -c core.quotepath=off diff -U0 --no-renames --no-color --no-ext-diff --no-textconv "$mb" HEAD -- 2>/dev/null | _ow_phrases)" || return 0
  n="$(printf '%s\n' "$list" | head -1)"
  case "$n" in ''|0|*[!0-9]*) return 0;; esac
  [ -f "$top/kit/ops/polaris" ] && kit=1
  ctr="$(fm_get contract "$tf" 2>/dev/null || true)"
  pf="$(mktemp)"; of="$(mktemp)"; ef="$(mktemp)"
  printf '%s\n' "$list" | sed 1d | grep -v '^$' > "$pf" || true
  if [ ! -s "$pf" ]; then rm -f "$pf" "$of" "$ef"; return 0; fi
  # Never searched (coordinator 2026-12-13, in place of § 4's "except ops/contracts/"): history —
  # ops/contracts/, plans/, docs/, CHANGELOG.md, ops/board/ — and .polaris/; in the kit's own project
  # also the installed copies an install refreshes: ops/ except ops/tests/, .claude/, the root CLAUDE.md.
  grc=0
  ( cd "$top" && git -c core.quotepath=off grep -n -I -F -f "$pf" -- . ':(exclude)ops/board' ':(exclude)docs' \
    ':(exclude).polaris' ':(exclude)CHANGELOG.md' ':(exclude)ops/contracts' ':(exclude)plans' ${ctr:+":(exclude)$ctr"} ) \
    > "$of" 2> "$ef" || grc=$?
  if [ "$grc" -gt 1 ]; then
    printf '   ⚠ handoff %s: the old-words search could not run — %s\n' "$id" "$(head -1 "$ef" | tr -d '\r')"
    rm -f "$pf" "$of" "$ef"; return 0
  fi
  hits="$(OW_PH="$(cat "$pf")" LC_ALL=C awk -v kit="$kit" '
      BEGIN { np = split(ENVIRON["OW_PH"], P, "\n") }
      { if (!match($0, /:[0-9]+:/)) next
        path = substr($0, 1, RSTART - 1); ln = substr($0, RSTART + 1, RLENGTH - 2); t = substr($0, RSTART + RLENGTH)
        if (path in done) next
        if (kit && ((index(path, "ops/") == 1 && index(path, "ops/tests/") != 1) || index(path, ".claude/") == 1 || path == "CLAUDE.md")) next
        for (k = 1; k <= np; k++) if (P[k] != "" && index(t, P[k])) break
        if (k > np) next
        done[path] = 1; print path "\t" ln "\t" P[k] }' "$of" | LC_ALL=C sort -t "$(printf '\t')" -k1,1)"
  rm -f "$pf" "$of" "$ef"
  [ -n "$hits" ] || return 0
  owned="$(fm_list files_owned "$tf" 2>/dev/null || true)"
  while IFS="$(printf '\t')" read -r path ln ph; do
    [ -n "$path" ] || continue
    o=""
    while IFS= read -r pat; do [ -n "$pat" ] && match_one "$path" "$pat" && { o=1; break; }; done <<EOF
$owned
EOF
    [ -z "$o" ] || continue
    why="$(printf '%s\n' "$_OW_ACKS" | OW_P="$path" awk -F '\t' '$1 == ENVIRON["OW_P"] { print substr($0, length($1) + 2); exit }')"
    if [ -n "$why" ]; then kept="$kept$path — $why$nl"; continue; fi
    ph="$(printf '%s' "$ph" | LC_ALL=C awk '{ o = ""; c = 0
      for (i = 1; i <= length($0); i++) { b = substr($0, i, 1); if (b !~ /[\200-\277]/) { c++; if (c > 60) break }; o = o b }
      if (c > 60) o = o "…"; printf "%s", o }')"
    refuse="$refuse$path:$ln — $ph$nl"
    # the review record reads Notes for `negative control: <FID>` (review.sh _review_nc), so a phrase that
    # holds those words never reaches the card's Notes: a fixed marker stands in its place
    case "$path:$ln — $ph" in
      *"negative control:"*) left="$left$path:$ln — (a phrase about a negative control, not copied)$nl";;
      *) left="$left$path:$ln — $ph$nl";;
    esac
  done <<EOF
$hits
EOF
  if [ -n "$refuse" ]; then
    if [ -n "$kit" ]; then
      {
        printf '⛔ handoff %s: old words this card changed are still in files it does not own:\n' "$id"
        printf '%s' "$refuse" | sed 's/^/   /'
        [ "$n" -le 40 ] || printf '   (searched the first 40 of %s changed phrases)\n' "$n"
        printf '   own each one (hand back: NEEDS PATH <path>) or keep it on purpose: bash ops/polaris handoff %s --ack-old "<path>: <why it keeps the old words>"\n' "$id"
      } >&2
      return 1
    fi
    printf '⚠ handoff %s: old words this card changed are still in files it does not own — check them:\n' "$id"
    printf '%s' "$refuse" | sed 's/^/   /'
    [ "$n" -le 40 ] || printf '   (searched the first 40 of %s changed phrases)\n' "$n"
    printf '   own each one (hand back: NEEDS PATH <path>) or keep it on purpose: bash ops/polaris handoff %s --ack-old "<path>: <why it keeps the old words>"\n' "$id"
    _OW_LEFT="$left"
  fi
  while IFS= read -r p; do [ -n "$p" ] && printf 'old words kept: %s\n' "$p"; done <<EOF
$kept
EOF
  _OW_KEPT="$kept"
  return 0
}

_ow_narrow() { # _ow_narrow <tuple> <bootstrap.py text> — the quoted entries of `<tuple> = (` … `)`, one per line
  printf '%s\n' "$2" | awk -v t="$1" '
    !on && index($0, t " = (") == 1 { on = 1; $0 = substr($0, length(t) + 5) }
    !on { next }
    { s = $0; sub(/#.*$/, "", s)
      while (match(s, /"[^"]*"/)) { print substr(s, RSTART + 1, RLENGTH - 2); s = substr(s, RSTART + RLENGTH) }
      if (index($0, ")")) exit }'
}

_handoff_new_verbs() { # _handoff_new_verbs <ID> — faster-lanes § 5: a dispatch arm kit/ops/polaris gained on
  # this card must be named in HEAD's bootstrap.py, in _NARROW_VERBS or _NARROW_EXCLUDED. Reads git only;
  # rc 1 (stderr) on the first new verb named in neither. Never touches what setup writes.
  local id="$1" top cut mb v bs ok e
  top="$(git rev-parse --show-toplevel 2>/dev/null)" || return 0
  cut="$(_cut_of "$id")"
  mb="$(git -C "$top" merge-base "$cut" HEAD 2>/dev/null)" || return 0
  git -C "$top" diff --quiet "$mb" HEAD -- kit/ops/polaris 2>/dev/null && return 0
  bs="$(git -C "$top" show HEAD:kit/ops/bootstrap.py 2>/dev/null)" || return 0
  for v in $(git -C "$top" show HEAD:kit/ops/polaris 2>/dev/null | grep -oE '^  [a-z][a-z-]*\)' | sed 's/^  //; s/)$//' | LC_ALL=C sort -u); do
    git -C "$top" show "$mb:kit/ops/polaris" 2>/dev/null | grep -qE "^  $v\\)" && continue
    ok=""
    while IFS= read -r e; do
      case "$e" in "$v"|"$v "*) ok=1; break;; esac
    done <<EOF
$(_ow_narrow _NARROW_VERBS "$bs")
EOF
    [ -n "$ok" ] || _ow_narrow _NARROW_EXCLUDED "$bs" | grep -qxF -e "$v" || {
      printf '⛔ handoff %s: kit/ops/polaris dispatches a new command '"'"'%s'"'"' — kit/ops/bootstrap.py must name it in _NARROW_VERBS (pre-approved) or _NARROW_EXCLUDED (not pre-approved), with the why in the comment above them\n' "$id" "$v" >&2
      return 1
    }
  done
  return 0
}

_self_land_review() { # _self_land_review <ID> <taskfile> — review-gate § 3.1/§ 4 for self_land: rc 0 = may
  # land (not gated, or _review_gate rc 0) · rc 1 = printed `review: <ID> waits in review/ — <reason>;
  # the rest goes on`. Fail closed: a missing lib, or a gate that refuses with no reason, still refuses.
  local id="$1" tf="$2" why
  [ "$(fm_get risk "$tf" 2>/dev/null || true)" = "high" ] || return 0
  declare -F _review_gate >/dev/null 2>&1 || . "$OPS_DIR/lib/review.sh" 2>/dev/null || true
  if ! declare -F _review_gate >/dev/null 2>&1; then
    why="review lib missing (ops/lib/review.sh) — re-run the installer"
  elif why="$(_review_gate "$tf")"; then
    return 0
  else
    why="$(printf '%s\n' "$why" | head -1)"
    [ -n "$why" ] || why="review record unreadable — fail closed"
  fi
  printf '%s\n' "review: $id waits in review/ — $why; the rest goes on"
  return 1
}

self_land() { # self_land <ID> <notice> — T-088 (ops/contracts/shared-checkout.md v2 §5): under
  # `landing: self` — the DEFAULT IN CODE, because `update` never rewrites an installed
  # CONVENTIONS.md (the 6.0.0 lesson), so unset must compose to the new behavior — a handoff
  # continues into `land <ID>` in this same session. The integration lease already provides
  # wait-your-turn (int_on: atomic lease, 2s poll, stale steal, `queued: ` + rc 3 past the
  # bounded wait) and land/seal/done run as child invocations from the PRIMARY (`land` refuses
  # worktrees), so every one of their gates, parks and rc semantics applies UNCHANGED. Runs
  # AFTER handoff's mutex_off: the lease is OUTERMOST (contract § Lock ordering) and is never
  # taken while the board mutex is held. Self-landing runs NO full suite — `land` is
  # squash + audit; the suite stays per-wave (integration: batch economics unchanged).
  #
  # HARD STOPS no knob softens, gated on the task's OWN frontmatter (no new classifiers):
  # risk: high, and any recorded ask-rule approval on the task (approved: entries mark
  # STOP-AND-ASK surfaces a human had to clear — their merge stays a human-lane decision).
  # FAIL-CLOSED on a task with NO risk: frontmatter at all: an unclassified task cannot prove
  # it is not stop-and-ask material, so it keeps today's integrator path silently — which also
  # keeps every pre-6.1 fixture (none carry risk:) byte-identical. On EVERY refusal or skip,
  # behavior before this call is byte-for-byte today's handoff.
  local id="$1" notice="${2:-}"
  local lk; lk="$(cfg landing self)"
  [ "$lk" = "self" ] || return 0     # landing: integrator (or any other value) → classic handoff
  local tf="$BOARD/review/$id.md"
  [ -f "$tf" ] || return 0
  local rk; rk="$(fm_get risk "$tf" 2>/dev/null || true)"
  local ap; ap="$(fm_list approved "$tf" 2>/dev/null || true)"
  # one-yes.md section 2: the ONE predicate decides - a plan the owner approved covers its own scopes.
  # approve-once § 4: not covered → the card is set aside with plan_covers' reason and the ONE command
  # that covers it — the plan's yes when the card names a plan, else this card's merge.
  local why
  if ! why="$(plan_covers "$tf")"; then
    [ -n "$rk" ] || [ -n "$ap" ] || return 0   # unclassified, nothing approved: silent integrator path
    local spl; spl="$(fm_get plan "$tf" 2>/dev/null || true)"
    if [ -n "$spl" ]; then
      printf '%s\n' "set aside: $id waits in review/ — $why; the rest goes on. The owner's one yes for the plan: bash ops/polaris approve --plan $spl -m \"<their words>\""
    else
      printf '%s\n' "set aside: $id waits in review/ — $why; the rest goes on. The owner's one yes for the plan: bash ops/polaris approve $id merge -m \"<their words>\""
    fi
    return 0
  fi
  [ -n "$rk" ] || return 0           # no risk: frontmatter → unclassified → integrator path
  # review-gate § 3.1: covered, and BEFORE the lease — a gated card lands only on a clean, current
  # review (§ 4). Not clean → the wait line, rc 0, no land call and no "self-land failed" line.
  if ! _self_land_review "$id" "$tf"; then _SL_YES_LINE=""; return 0; fi
  # save-hops.md § 15.3 (F3): about to land — whatever the notice — read the sprint number exactly as
  # seal does. None → no land: the land would go onto a wave no seal can close, which is how the
  # first live tidy pass got stranded. The task waits in review/ and the handoff stays green.
  local sl_hdr; sl_hdr="$(sed -n 's/^# SPRINT //p' "$OPS/SPRINT.md" 2>/dev/null | head -1 | tr -d '\r')"
  if [ -z "${sl_hdr%%[!0-9]*}" ]; then
    note "⚠ $id waits in review/: ops/SPRINT.md has no \"# SPRINT <n> — <goal>\" line, so its wave could not close — add one (bash ops/polaris doc MANUAL \"Board commit by hand\"), then: bash ops/polaris next"
    return 0
  fi
  # hour.md § 7: this card's plan decides which cards are "this run's" — read once, before the lease.
  local slpl; slpl="$(fm_get plan "$tf" 2>/dev/null || true)"
  note "landing: self — continuing into land $id (the lease is the integration lane: this waits its turn)"
  # ONE lease for the whole tail (ops/contracts/safe-landing.md § 2): taken HERE, once, and held
  # through land, seal and the done fan-out. Each of those runs as a child that re-enters by the
  # exported token (§ 1), so no other lane can slip into a gap between them — the reported failure
  # was exactly that gap. Busy past the bounded wait → int_on's `queued: ` line is the last thing
  # printed and the rc is 3, nothing taken. Every return below releases in THIS frame (int_off is
  # a no-op unless we took it); a die on the way releases through on_die, armed by int_on.
  int_on "self-land $id" || return $?
  # The lease can wait minutes: a commit to feat/<ID> in that time makes the review stale, so the gate
  # is asked once more under the lease, right before the land — the card that lands is the tree read.
  if ! _self_land_review "$id" "$tf"; then int_off; _SL_YES_LINE=""; return 0; fi
  local lrc=0
  ( cd "$PRIMARY" && "$SELF" land "$id" ) || lrc=$?
  if [ "$lrc" -eq 3 ]; then
    int_off
    return 3                         # int_on printed the final `queued: ` line — nothing after it
  fi
  # approve-once § 4's approved: line (set by handoff for a record-covered risk: high card) is printed
  # only now, once the land went through — never as a promise a refused or failed land would break.
  # T-446 (wave 1 review, low): the away-yes event rides its own board commit here, after the land —
  # never the handoff's, which a refused or failed land would leave claiming a yes that landed nothing.
  if [ "$lrc" -eq 0 ] && [ -n "${_SL_YES_LINE:-}" ]; then
    printf '%s\n' "$_SL_YES_LINE"
    # T-462 (review of the gate, addition 3): the card has landed, so a failed event commit must not
    # stop the seal tail below. A subshell: its die ends only itself, its on_die frees only the board
    # mutex (INT_TOOK=0 there — the lease this frame holds is never released by it).
    if ! ( INT_TOOK=0; mutex_on; evt away-yes "$id"; board_commit "chore(board): away-yes $id"; sync_board; mutex_off ); then
      note "⚠ the away-yes event of $id was not committed — $id landed; the rest goes on"
    fi
  fi
  _SL_YES_LINE=""
  if [ "$lrc" -ne 0 ]; then
    int_off
    note "⚠ self-land failed (rc $lrc) — the work is safe on feat/$id and $id stays in review/ for the integration lane"
    return 0
  fi
  # "Am I the last lane out" is read from the board NOW, inside the lease — never from the
  # handoff-time notice, which another lane's later land could make stale (§ 2.2).
  if ! _sl_last_out "$id" "$slpl"; then
    # hour.md § 7, seal on demand: a card of this plan that waits only on landed work would otherwise
    # sit until the slowest sibling lands — so this lane seals now and takes the last-out tail below.
    _sl_chain "$slpl" wait
    if [ -z "$_SL_SUCC" ]; then
      int_off
      note "$id landed on the wave — mid-wave lands never seal; the last lane out seals"
      return 0
    fi
    note "seal on demand: $_SL_SUCC waits only on work that just landed — sealing the wave now so it can start"
  fi
  # never-stall § 13.2 (Separate): a handoff never seals inside itself. Seal, the done fan-out and the
  # promote run as ONE watched job, `bg run seal-<date>`, started from the PRIMARY after this lane lets
  # go of the lease (the job takes its own: seal and each done int_on as any lane does, and the token
  # is unset so the job never re-enters this frame's hold). The handoff returns right after the land.
  # The tail the job runs is the one this function ran inline (worktree-liveness v1.3): every LANDED
  # review task gets its done — a refused risk: high task has no landed commit and stays in review/ —
  # the lane's own id LAST (Guard 1 in wt_remove keeps the worktree $SELF lives in, so `done <own-ID>`
  # is safe), its beat quieted once it is in done/ (minutes.md § 7), then `next --do` when a card of
  # this plan waits only on what this seal finishes (hour.md § 7).
  local sd pr=""
  [ -n "${_SL_SUCC:-}" ] || _sl_chain "$slpl" wait
  [ -z "${_SL_SUCC:-}" ] || pr=1
  sd="$(git -C "$PRIMARY" for-each-ref --format='%(refname:short)' refs/heads/integrate/ 2>/dev/null | sed -n 's#^integrate/##p' | tr -d '\r' | sort | tail -1)"
  [ -n "$sd" ] || sd="$(date +%Y-%m-%d)"
  int_off
  # shellcheck disable=SC2016 # the tail's own variables expand in the job, not here
  if ( cd "$PRIMARY" && unset POLARIS_INT_TOKEN && "$SELF" bg run "seal-$sd" --budget 7200 -- bash -c '
S="$1"; B="$2"; own="$3"; bd="$4"; gcd="$5"; pr="$6"; ol=""
POLARIS_SEAL_TAIL=1 "$S" seal || exit $?
for f in "$bd/review/"*.md; do
  [ -f "$f" ] || continue
  t="${f##*/}"; t="${t%.md}"; ok=""
  while IFS= read -r s; do case "$s" in *"[$t]") ok=1;; esac; done <<EOT
$(git log --fixed-strings --grep "[$t]" --format=%s "$B" -- 2>/dev/null | tr -d "\r")
EOT
  [ -n "$ok" ] || continue
  if [ "$t" = "$own" ]; then ol="$t"; continue; fi
  "$S" done "$t" || printf "   ⚠ done %s failed — finish it by hand: bash ops/polaris done %s\n" "$t" "$t"
done
if [ -n "$ol" ]; then
  if "$S" done "$ol"; then
    if [ -f "$bd/done/$ol.md" ] && [ -d "$gcd/worktrees/$ol" ]; then printf "1\n" 2>/dev/null > "$gcd/worktrees/$ol/polaris-beat" || true; fi
  else
    printf "   ⚠ done %s failed — finish it by hand: bash ops/polaris done %s\n" "$ol" "$ol"
  fi
fi
[ -z "$pr" ] || "$S" next --do || true
exit 0' seal-tail "$SELF" "$BASE" "$id" "$BOARD" "$GCD" "$pr" ) >/dev/null 2>&1; then
    say "$id landed — the wave seals as its own job: seal-$sd"
    note "collect: bash ops/polaris bg wait seal-$sd"
    # `wrap` is the one command that carries a card to finish (minutes.md § 14): it collects the job
    # here, in the open, so its `next` reads the sealed board — the seal still runs as its own job.
    case " ${FUNCNAME[*]} " in
      *" cmd_wrap "*) ( cd "$PRIMARY" && "$SELF" bg wait "seal-$sd" --done ) || true;;
    esac
  else
    note "⚠ the seal job did not start (one may already be running: bash ops/polaris bg status seal-$sd) — $id is landed and safe; close the wave with: bash ops/polaris seal"
  fi
  return 0
}

_sl_scan() { # _sl_scan <column>… — ONE awk over those columns' tasks: `col|id|plan|deps` per file (deps
  # space-separated, block or flow list). Keys read as fm_get / fm_list do: first frontmatter block,
  # " # comment" and \r stripped. A file with no frontmatter prints an empty id and plan.
  local c g n=$#
  for c in "$@"; do for g in "$BOARD/$c/"*.md; do [ -f "$g" ] && set -- "$@" "$g"; done; done
  shift "$n"
  [ $# -gt 0 ] || return 0
  awk '
    function clean(s) { sub(/[ \t]#.*$/,"",s); sub(/^[ \t]*/,"",s); sub(/[ \t\r]*$/,"",s); return s }
    function deplist(s) { gsub(/\[/," ",s); gsub(/\]/," ",s); gsub(/,/," ",s); return s }
    function _flush() { if (fn != "") print col "|" id "|" pl "|" deps }
    FNR == 1 { _flush(); fn = FILENAME; col = fn; sub(/\/[^\/]*$/,"",col); sub(/.*\//,"",col)
               id = ""; pl = ""; deps = ""; fs = 0; on = 0; gi = 0; gp = 0; gd = 0 }
    /^---[\r]?$/ { fs++; next }
    fs != 1 { next }
    /^[A-Za-z_]/ { on = 0 }
    !gi && index($0, "id:") == 1 { gi = 1; id = clean(substr($0, 4)); next }
    !gp && index($0, "plan:") == 1 { gp = 1; pl = clean(substr($0, 6)); next }
    !gd && index($0, "depends_on:") == 1 { gd = 1; on = 1; deps = deplist(clean(substr($0, 12))); next }
    on && /^[ \t]*-[ \t]/ { s = $0; sub(/[ \t]#.*$/,"",s); sub(/^[ \t]*-[ \t]*/,"",s); sub(/[ \t\r]*$/,"",s)
                            deps = deps " " deplist(s); next }
    END { _flush() }' "$@" 2>/dev/null
}

_sl_landed() { # _sl_landed <ID>… — the IDs whose [<ID>] commit is on the checked-out wave or $BASE,
  # space-separated. ONE git call for all of them (the _brain_wait_landed pattern).
  local ids="$*" id subj out=""
  [ -n "$ids" ] || return 0
  set --
  for id in $ids; do set -- "$@" --grep "[$id]"; done
  while IFS= read -r subj; do
    for id in $ids; do
      case "$subj" in *"[$id]") case " $out " in *" $id "*) ;; *) out="$out $id";; esac;; esac
    done
  done <<EOF
$(git -C "$PRIMARY" log --fixed-strings "$@" --format=%s HEAD "$BASE" -- 2>/dev/null)
EOF
  printf '%s' "$out"
}

_sl_chain() { # _sl_chain <plan> wait|ready — hour.md § 7. Sets _SL_SUCC to the first backlog/ card of
  # <plan> that is waiting on nothing still building: `wait` = every depends_on in done/ or a review/
  # card already landed, one of them landed; `ready` = every depends_on in done/. A card with no
  # depends_on is not a successor. An empty <plan> never matches — today's path, byte for byte.
  local p="$1" mode="$2" rows col rid rpl rdeps d rv="" landed="" ok hit
  _SL_SUCC=""
  [ -n "$p" ] || return 0
  rows="$(_sl_scan backlog)"
  [ -n "$rows" ] || return 0
  if [ "$mode" = wait ]; then
    while IFS='|' read -r col rid rpl rdeps; do
      [ "$rpl" = "$p" ] || continue
      for d in $rdeps; do [ -f "$BOARD/review/$d.md" ] && rv="$rv $d"; done
    done <<EOF
$rows
EOF
    [ -n "$rv" ] || return 0
    landed="$(_sl_landed $rv)"
  fi
  while IFS='|' read -r col rid rpl rdeps; do
    [ "$rpl" = "$p" ] && [ -n "$rid" ] || continue
    ok=1; hit=""
    for d in $rdeps; do
      if [ -f "$BOARD/done/$d.md" ]; then [ "$mode" = ready ] && hit=1; continue; fi
      if [ "$mode" = wait ] && [ -f "$BOARD/review/$d.md" ]; then
        case " $landed " in *" $d "*) hit=1; continue;; esac
      fi
      ok=""; break
    done
    [ -n "$ok" ] && [ -n "$hit" ] && { _SL_SUCC="$rid"; return 0; }
  done <<EOF
$rows
EOF
  return 0
}

_sl_last_out() { # _sl_last_out <ID> — rc 0 when this lane is the last one out, read from the board
  # by self_land INSIDE its lease (safe-landing.md § 2.2): ready/ and active/ hold nothing (the two
  # counts handoff uses), AND no other review/ task is still on its way to this wave. Without the
  # second half every lane that landed after the last handoff would see an empty board and seal its
  # own wave. "On its way" = not landed (on $BASE or on the checked-out wave), a task self_land would
  # land (plan_covers: classified and covered), and a lane still beating — so a task the integrator
  # owns, or one whose lane has gone quiet, never holds a seal back. Columns are read in the order
  # tasks move (ready → active → review), so a task moving while we read is seen in one of them.
  # hour.md § 7: with <plan> set, a ready/ active/ review/ task of ANOTHER non-empty plan is not this
  # run's and never holds the seal back (one awk for all three columns). No plan → today's count.
  local id="$1" p="${2:-}" nrdy nact f tid skip="" col rid rpl rdeps nl='
'
  if [ -z "$p" ]; then
    nrdy="$(ls "$BOARD/ready" 2>/dev/null | grep -c '\.md$' || true)"
    nact="$(ls "$BOARD/active" 2>/dev/null | grep -c '\.md$' || true)"
  else
    nrdy=0; nact=0
    while IFS='|' read -r col rid rpl rdeps; do
      [ -n "$col" ] || continue
      if [ -n "$rpl" ] && [ "$rpl" != "$p" ]; then
        [ "$col" = review ] && [ -n "$rid" ] && skip="$skip$rid$nl"
        continue
      fi
      case "$col" in ready) nrdy=$((nrdy + 1));; active) nact=$((nact + 1));; esac
    done <<EOF
$(_sl_scan ready active review)
EOF
  fi
  [ "${nrdy:-0}" -eq 0 ] && [ "${nact:-0}" -eq 0 ] || return 1
  # smooth.md § 5.3: a `held: yes` card is never on its way to this wave while it is not landable —
  # never-stall § 17.1: held AND (plan_covers rc 1 OR no approved: entry). A yes on record lands it.
  # The hold is read from the front matter only (fm_get), so a Notes line starting `held: yes` is no hold.
  for f in "$BOARD/review/"*.md; do
    [ -f "$f" ] || continue
    if [ "$(fm_get held "$f" 2>/dev/null || true)" = "yes" ]; then
      { [ -n "$(approved_entries "$f")" ] && plan_covers "$f" >/dev/null 2>&1; } || continue
    fi
    tid="$(fm_get id "$f" 2>/dev/null || true)"
    [ -n "$tid" ] && [ "$tid" != "$id" ] || continue
    case "$nl$skip" in *"$nl$tid$nl"*) continue;; esac
    landed_sha "$tid" HEAD >/dev/null 2>&1 && continue
    landed_sha "$tid" >/dev/null 2>&1 && continue
    plan_covers "$f" >/dev/null 2>&1 || continue
    # T-462 (review of the gate, addition 1): a gated card whose review does not pass waits for a
    # reviewer, not for this wave — it never holds the seal back (a missing review lib: the same).
    if [ "$(fm_get risk "$f" 2>/dev/null || true)" = "high" ]; then
      declare -F _review_gate >/dev/null 2>&1 || . "$OPS_DIR/lib/review.sh" 2>/dev/null || true
      declare -F _review_gate >/dev/null 2>&1 && _review_gate "$f" >/dev/null 2>&1 || continue
    fi
    beat_live "$tid" || continue
    return 1
  done
  return 0
}

cmd_release() { # release <ID> [--to ready|blocked|backlog] [-m "note"]
  local id="${1:?usage: polaris release <ID> [--to ready|blocked|backlog] [-m note]}"; shift
  local to="ready" msg=""
  while [ $# -gt 0 ]; do case "$1" in
    --to) to="$2"; shift 2;; -m) msg="$2"; shift 2;; *) die "unknown flag $1";;
  esac; done
  [ "$to" = "ready" ] || [ "$to" = "blocked" ] || [ "$to" = "backlog" ] \
    || die "--to must be ready, blocked or backlog"
  # --to backlog also parks a task that is UNCLAIMED in ready/ (ops/contracts/stay-on-request.md § 4):
  # no lock, no worktree — a leftover that collides with the run's request can be parked without
  # pretending to claim it first. ready|blocked keep the active/-only behaviour, unchanged.
  # smooth.md § 5.2: --to blocked parks an unclaimed ready/ card exactly the same way (event `blocked`).
  if [ "$to" != "ready" ] && [ -z "$(task_file "$id" active)" ]; then
    local rtf; rtf="$(task_file "$id" ready)" || die "$id is not in active/ or ready/"
    who
    mutex_on
    mv "$BOARD/ready/$id.md" "$BOARD/$to/$id.md"
    set_fm owner null "$BOARD/$to/$id.md"; set_fm status "$to" "$BOARD/$to/$id.md"
    [ -n "$msg" ] && printf -- '- ⛔ released by %s: %s\n' "$WHO" "$msg" >> "$BOARD/$to/$id.md"
    local uev="release"; [ "$to" = "blocked" ] && uev="blocked"
    evt "$uev" "$id" "→ $to: $msg"
    board_commit "chore(board): release $id → $to"
    sync_board
    mutex_off; trap - EXIT
    [ -d "$(wt_path "$id")" ] || _release_branch_gone "$id" || true
    say "$id → $to/ · no lock or worktree held"
    return 0
  fi
  local tf; tf="$(task_file "$id" active)" || die "$id is not in active/"
  local wt; wt="$(wt_path "$id")"
  # the refusal comes FIRST (ops/contracts/worktree-liveness.md, the release rows): from OUTSIDE the
  # worktree, live + dirty means another session may be typing in it — die before any board write,
  # naming the beat so takeover stays explicit. Own lane (cwd inside it) is live by definition and
  # never refused; a clean or idle worktree falls through to wt_remove below, which decides the rest.
  local own=0
  case "$PWD" in */.polaris/wt/"$id"|*/.polaris/wt/"$id"/*) own=1;; esac
  if [ "$own" -eq 0 ] && [ -d "$wt" ] && beat_live "$id" && [ -n "$(git -C "$wt" status --porcelain 2>/dev/null)" ]; then
    die "release refused: .polaris/wt/$id is live (beat $(beat_age "$id")s ago) and dirty — another session may be working there; if you are sure it is dead: rm \"$GCD/worktrees/$id/polaris-beat\" then re-run"
  fi
  mutex_on
  mv "$BOARD/active/$id.md" "$BOARD/$to/$id.md"
  set_fm owner null "$BOARD/$to/$id.md"; set_fm status "$to" "$BOARD/$to/$id.md"
  who
  [ -n "$msg" ] && printf -- '- ⛔ released by %s: %s\n' "$WHO" "$msg" >> "$BOARD/$to/$id.md"
  # v2: --to blocked is its own board event ("blocked", severity gate at the hook) — a recipe can
  # now tell "the run waits on you" from an FYI. --to ready keeps ev "release". Note text unchanged.
  local ev="release"; [ "$to" = "blocked" ] && ev="blocked"
  evt "$ev" "$id" "→ $to: $msg"
  board_commit "chore(board): release $id → $to"
  sync_board
  mutex_off; trap - EXIT
  # wt_remove is THE removal primitive (workspace.sh; never --force): clean ⇒ removed (rc 0) · dirty ⇒
  # archived to .polaris/wt-archive/<ID>-<epoch> (rc 2) · anything git or mv refuses ⇒ LEFT (rc 1)
  # with its own note. The lock drops on every path — the task is claimable again whatever happened
  # to the directory.
  local wrc=0 wst
  wt_remove "$id" release || wrc=$?
  case "$wrc" in 0) wst=removed;; 2) wst=archived;; *) wst=LEFT;; esac
  lock_drop "$id"; [ "$CLAIM_MODE" = "claim-branch" ] && claim_branch_drop "$id"
  local bst="kept"
  [ "$wrc" -eq 0 ] && _release_branch_gone "$id" && bst="removed — it held no commits"
  say "$id → $to/ · lock released · worktree $wst (branch feat/$id $bst)"
}

cmd_unblock() { # unblock <ID> -m "why" — release --to blocked in reverse (ops/contracts/kit-gaps.md § 1).
  # The FULL ready gate `next --do` holds a backlog card to (handover.sh next_promote), drift's helpers
  # reused, never copied: deps in done/ · contract · size (_card_ok) · ask scopes (rules_gate) · no
  # shared file with ready/ ∪ active/ ∪ review/ (pat_overlap, both directions). A pass moves the card
  # in ONE board commit; a fail names each failed check and moves nothing. plan: is not checked — a
  # leftover keeps its slug. Every refusal writes nothing; a leftover feat/<ID> branch is left alone.
  local id="" msg="" u='usage: polaris unblock <ID> -m "why"'
  while [ $# -gt 0 ]; do case "$1" in
    -m) msg="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    -*) die "$u";;
    *)  [ -z "$id" ] || die "$u"; id="$1"; shift;;
  esac; done
  [ -n "$id" ] && [ -n "$msg" ] || die "$u"
  local br; br="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  case "$br" in feat/*) die "unblock: run it from the primary checkout — a builder never unblocks work";; esac
  [ -f "$BOARD/blocked/$id.md" ] || die "$id is not in blocked/ (state: $(task_col "$id" 2>/dev/null || echo unknown))"
  mutex_on
  local tf="$BOARD/blocked/$id.md" d bad="" con pts st cpat apat g gid fails=0 hit
  # 1. depends_on — every listed ID in done/
  while IFS= read -r d; do d="${d%$'\r'}"; [ -z "$d" ] && continue
    [ -f "$BOARD/done/$d.md" ] || bad="${bad:+$bad, }$d"
  done <<EOF_UD
$(dep_ids "$tf")
EOF_UD
  [ -n "$bad" ] && { printf '⛔ unblock %s: depends_on — %s not in done/\n' "$id" "$bad" >&2; fails=1; }
  # 2. contract — a NAMED contract must exist (an absent one is legal, as in next_promote)
  con="$(fm_get contract "$tf" 2>/dev/null || true)"
  case "$con" in null|'~') con="";; esac
  if [ -n "$con" ] && [ ! -f "$PRIMARY/$con" ]; then
    printf '⛔ unblock %s: contract — %s missing\n' "$id" "$con" >&2; fails=1
  fi
  # 3. size — the one size rule
  pts="$(fm_get points "$tf" 2>/dev/null || true)"
  st="$(fm_list steps "$tf" 2>/dev/null || true)"
  _card_ok "$pts" "$st" || { printf '⛔ unblock %s: size — points %s\n' "$id" "${pts:-not set}" >&2; fails=1; }
  # 4. ask scope — no owned pattern under an unapproved ask rule
  hit=""
  while IFS= read -r cpat; do cpat="${cpat%$'\r'}"; [ -z "$cpat" ] && continue
    if [ -z "$hit" ] && rules_gate "$cpat" "$id" && [ "$RULES_GATE" = "ask" ]; then hit="$RULES_GATE_SCOPE"; fi
  done <<EOF_UA
$(fm_list files_owned "$tf" 2>/dev/null)
EOF_UA
  [ -n "$hit" ] && { printf '⛔ unblock %s: ask scope — %s\n' "$id" "$hit" >&2; fails=1; }
  # 5. shared file — disjoint from every card in ready/, active/ and review/
  hit=""
  while IFS= read -r cpat; do cpat="${cpat%$'\r'}"; [ -z "$cpat" ] && continue
    for g in "$BOARD/ready/"*.md "$BOARD/active/"*.md "$BOARD/review/"*.md; do
      [ -e "$g" ] && [ -z "$hit" ] || continue
      gid="${g##*/}"; gid="${gid%.md}"; [ "$gid" = "$id" ] && continue
      while IFS= read -r apat; do apat="${apat%$'\r'}"; [ -z "$apat" ] && continue
        [ -z "$hit" ] && pat_overlap "$cpat" "$apat" && hit="$cpat with $gid"
      done <<EOF_UO
$(fm_list files_owned "$g" 2>/dev/null)
EOF_UO
    done
  done <<EOF_UC
$(fm_list files_owned "$tf" 2>/dev/null)
EOF_UC
  [ -n "$hit" ] && { printf '⛔ unblock %s: shared file — %s\n' "$id" "$hit" >&2; fails=1; }
  [ "$fails" -eq 0 ] || die "unblock $id: the ready gate failed — nothing moved"
  who
  mv "$tf" "$BOARD/ready/$id.md"; tf="$BOARD/ready/$id.md"
  set_fm status ready "$tf"; set_fm owner null "$tf"
  printf -- '- unblocked by %s: %s\n' "$WHO" "$msg" >> "$tf"
  evt unblock "$id" "$msg"
  board_commit "chore(board): unblock $id"
  sync_board
  mutex_off; trap - EXIT
  say "$id → ready/ · $msg"
}

_release_branch_gone() { # _release_branch_gone <ID> — smooth.md § 5.2: delete feat/<ID> when it exists, is
  # checked out nowhere and holds no commits past $BASE. rc 0 only when it was removed; silent either way.
  local b="feat/$1" n
  git -C "$PRIMARY" show-ref --verify --quiet "refs/heads/$b" || return 1
  git -C "$PRIMARY" worktree list --porcelain 2>/dev/null | grep -qxF "branch refs/heads/$b" && return 1
  n="$(git -C "$PRIMARY" rev-list --count "$(_cut_of "$1")..$b" 2>/dev/null)" || return 1   # past its cut (safe-landing v2)
  [ "$n" = "0" ] || return 1
  git -C "$PRIMARY" branch -D "$b" >/dev/null 2>&1
}

fm_append_item() { # fm_append_item <field> <item> <taskfile> — THE append-only front-matter list
  # writer, shared by grant (files_owned) and approve (approved) so the 25 lines of awk exist ONCE
  # (ops/contracts/ask-approval.md § 3). Keeps the list's shape: block list gets a new "  - <item>" ·
  # "[a, b]" flow list gets ", <item>" before the ] · "[]" is filled · an inline scalar becomes a
  # two-item flow list (the item itself passes through verbatim). Append-only by construction:
  # existing entries are never removed or rewritten. rc 1 + file untouched when the named field is
  # missing or malformed — it NEVER invents a field. POSIX awk, bash 3.2.
  local fld="$1" p="$2" tf="$3" tmp="$3.tmp.$$"
  awk -v k="$fld" -v p="$p" '
    inblock && /^[ \t]*-[ \t]/ { print; ind=$0; sub(/-.*$/,"",ind); next }
    inblock { if (ind=="") ind="  "; print ind "- " p; inblock=0; done=1 }
    /^---[\r]?$/ { fs++; print; next }
    fs==1 && !done && !inblock && index($0, k":")==1 {
      t=substr($0, length(k)+2)
      sub(/^[ \t]*/,"",t); sub(/[ \t]#.*$/,"",t); sub(/[ \t\r]*$/,"",t)
      if (t == "") { print; inblock=1; next }             # block list opens on the next lines
      if (t ~ /^\[/) {                                    # inline flow list, incl. []
        i=index($0, "]"); if (i == 0) { print; next }     # no ] → malformed → refuse via !done
        if (t ~ /^\[[ \t]*\]$/) ins=p; else ins=", " p
        print substr($0, 1, i-1) ins substr($0, i)
      } else {
        print k": [" t ", " p "]"                         # inline scalar → flow list, entry kept
      }
      done=1; next
    }
    { print }
    END {
      if (inblock) { if (ind=="") ind="  "; print ind "- " p; done=1 }
      if (!done) exit 3
    }' "$tf" > "$tmp" || { rm -f "$tmp"; return 1; }
  mv "$tmp" "$tf"
}

grant_append_owned() { # grant_append_owned <path> <taskfile> — the files_owned specialization of
  # fm_append_item, kept under its public name (and signature) so cmd_grant and the grant drill are
  # byte-for-byte what they were before the writer was generalized for T-048.
  fm_append_item files_owned "$1" "$2"
}

cmd_grant() { # grant <ID> <path> -m "why" — the SANCTIONED files_owned amendment (ops/contracts/grant.md).
  # Adds one path to a ready or CLAIMED task's ownership, with the why on the record. Disjointness (the
  # ONE IDEA) survives mechanically: any overlap with ANOTHER ready/active/review task's files_owned — checked
  # with the same pattern semantics as verify (exact · dir/ prefix · glob), in BOTH directions via
  # pat_overlap — refuses outright, and a refusal mutates NOTHING: no partial write, no commit.
  # RULES.tsv still binds inside granted paths: granting a danger zone does not make it writable
  # (the guard and verify check RULES independently of ownership).
  # smooth.md § 5.1: FIRST, before the board is read — a card's own lane (a feat/* branch, or a folder
  # inside a card worktree) never widens its own card. Builders return NEEDS PATH; the conductor grants.
  local _gl; _gl="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  case "$_gl" in feat/*) ;; *) case "$PWD" in */.polaris/wt/*) _gl="$PWD";; *) _gl="";; esac;; esac
  [ -z "$_gl" ] || die "grant refused on $_gl — a builder never widens its own card; return NEEDS PATH <path> — <why> and the conductor grants it from the primary checkout"
  local id="${1:-}" path="${2:-}" msg=""
  local u='usage: polaris grant <ID> <path> -m "why"'
  [ -n "$id" ] && [ -n "$path" ] || die "$u"
  shift 2
  while [ $# -gt 0 ]; do case "$1" in
    -m) msg="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    *)  die "unknown flag $1 — $u";;
  esac; done
  [ -n "$msg" ] || die "grant needs -m \"why\" — the reason goes on the task's record ($u)"
  # no-dead-ends § 5: a ready (unclaimed) card too, so the conductor need not wait for its claim
  local tf; tf="$(task_file "$id" active)" || tf="$(task_file "$id" ready)" \
    || die "$id is not in ready/ or active/ (state: $(task_col "$id" || echo unknown)) — grant amends ready or CLAIMED work only; anything else is a Planner edit"
  # the refusal gate: every files_owned entry of every OTHER task in ready/ ∪ active/ (the claimable set)
  # ∪ review/ (built, not yet landed — T-472's acceptance); the card itself is never its own overlap
  local col f oid pat
  for col in ready active review; do
    for f in "$BOARD/$col/"*.md; do
      [ -e "$f" ] || break
      oid="${f##*/}"; oid="${oid%.md}"; [ "$oid" = "$id" ] && continue
      while IFS= read -r pat; do
        [ -z "$pat" ] && continue
        pat_overlap "$path" "$pat" \
          && die "grant refused: '$path' overlaps $oid ($col/) files_owned '$pat' — ownership stays disjoint; chain the tasks (depends_on) or hand back"
      done <<EOF
$(fm_list files_owned "$f")
EOF
    done
  done
  mutex_on
  # a ready card claimed between the read above and the lock moved to active/: write where it is now
  [ -f "$tf" ] || tf="$(task_file "$id" active)" || die "$id moved while grant waited for the board lock — nothing written"
  grant_append_owned "$path" "$tf" \
    || die "grant refused: $tf has no usable files_owned list — planning bug, nothing written"
  printf -- '- grant: %s — %s\n' "$path" "$msg" >> "$tf"
  evt grant "$id" "$path"
  board_commit "chore(board): grant $id $path"
  sync_board
  mutex_off; trap - EXIT
  say "granted: $path → $id files_owned (append-only; why recorded on the task)"
  note "RULES.tsv still binds inside granted paths · prove it when done: polaris verify"
}

cmd_note() { # note <ID> -m "<line>" — append ONE Notes line (an `assumed:` default, a finding for the
  # Planner) to a CLAIMED task in its OWN board commit (ops/contracts/tune.md § 3). Hand-appended lines
  # used to ride whichever lane committed next (plan hour: T-301/T-302's in "release T-300", T-303's in
  # "claim T-300"). A refusal writes nothing.
  [ "${1:-}" != "--plan" ] || { _note_plan "$@"; return; }
  local id="${1:-}" msg="" u='usage: polaris note <ID> -m "<line>"'
  [ -n "$id" ] || die "$u"; shift
  while [ $# -gt 0 ]; do case "$1" in
    -m) msg="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    *)  die "unknown flag $1 — $u";;
  esac; done
  [ -n "$msg" ] || die "$u"
  case "$msg" in *"
"*) die "note takes ONE line — call it once per line";; esac
  local tf; tf="$(task_file "$id" active)"     || die "$id is not in active/ (state: $(task_col "$id" || echo unknown)) — note writes on CLAIMED work only"
  mutex_on
  printf -- '- %s
' "${msg#- }" >> "$tf"
  evt note "$id" ""
  board_commit "chore(board): note $id"
  sync_board
  mutex_off; trap - EXIT
  say "noted on $id: ${msg#- }"
}

_note_plan() { # note --plan <slug> -m "<fact>" — no-dead-ends § 16: a plan fact as a note-only card, filed
  # through `new` (its checks, its board commit, its line): title = the fact cut to 100 characters, ## Why =
  # the whole fact. The draft lives in a temporary folder that is removed whatever `new` answers; `new`
  # refuses on a feat/* branch and every refusal writes nothing.
  local slug="" msg="" u='usage: polaris note --plan <slug> -m "<fact>"' d t rc=0
  while [ $# -gt 0 ]; do case "$1" in
    --plan) slug="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    -m)     msg="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    *)      die "unknown flag $1 — $u";;
  esac; done
  [ -n "$slug" ] && [ -n "$msg" ] || die "$u"
  _plan_record_path "$slug" >/dev/null \
    || die "note --plan refused: $slug is not a plan slug (letters, digits, . _ -) — nothing written"
  case "$msg" in *"
"*) die "note takes ONE line — call it once per line";; esac
  t="${msg//$'\t'/ }"; t="${t//$'\r'/ }"; t="${t:0:100}"; t="${t%"${t##*[! ]}"}"
  d="$(mktemp -d 2>/dev/null)" || die "note --plan: could not make a draft folder"
  printf -- '---\ntitle: %s\ntype: note\nplan: %s\nfiles_owned:\n---\n## Why\n%s\n' "$t" "$slug" "$msg" > "$d/note.md" \
    || { rm -rf "$d"; die "note --plan: could not write the draft"; }
  "$SELF" new "$d/note.md" || rc=$?
  rm -rf "$d"
  return "$rc"
}

cmd_approve() { # approve <ID> <scope> -m "why" — the sibling of grant (ops/contracts/ask-approval.md).
  case " $* " in *" --plan "*) cmd_approve_plan "$@"; return;; *" --denied "*) _approve_denied "$@"; return;; esac
  # Records a HUMAN's yes on ONE task's approved: list — to an `ask` rule, or to an ops/SURFACES.tsv
  # row (the stale-tests gate's exemption, ops/contracts/test-surfaces.md § 5). It records a decision,
  # it never infers one: nothing gating <scope> — no ask rule, no row → refuse and SAY so (approving
  # something ungated is a no-op, never a silent write) · any feat/* branch → refuse (a Builder
  # approving itself must be mechanically impossible, not merely discouraged) · every refusal mutates
  # NOTHING. The approval is per-task and per-scope and expires with the task; `path` and `content`
  # rules consult it never.
  local id="${1:-}" scope="${2:-}" msg=""
  local u='usage: polaris approve <ID> <scope> -m "why"'
  [ -n "$id" ] && [ -n "$scope" ] || die "$u"
  shift 2
  while [ $# -gt 0 ]; do case "$1" in
    -m) msg="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    *)  die "unknown flag $1 — $u";;
  esac; done
  [ -n "$msg" ] || die "approve needs -m \"why\" — the human's reason goes on the task's record ($u)"
  # the load-bearing containment: an approval mechanism is exactly what a stuck agent rationalizes
  # its way into, so the refusal is mechanical — feat/* is where Builders live, and no session on a
  # feat branch can record an approval, its own or anyone else's.
  local br; br="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  case "$br" in feat/*)
    die "approve refused on $br — a Builder never approves its own gate. Hand back instead: the human records their yes from the primary checkout (ops/contracts/ask-approval.md § 3)";;
  esac
  # any board column, deliberately wider than grant's active/-only: the ask belongs at the PLAN
  # gate, so the approval usually lands while the task still sits in backlog/ or ready/.
  local tf; tf="$(task_file "$id")" || die "$id is not on the board — check: ops/polaris board-fm"
  # never-stall § 17.2: the card itself gates `merge` (risk: high, or held: yes) and `need:<v>` (its
  # needs: lists <v>) — the owner's yes to land it. Every other scope keeps the ask-rule / row check.
  local own=""
  case "$scope" in
    merge)  { [ "$(fm_get risk "$tf" 2>/dev/null || true)" = "high" ] \
              || [ "$(fm_get held "$tf" 2>/dev/null || true)" = "yes" ]; } && own=1;;
    need:*) fm_list needs "$tf" 2>/dev/null | tr -d '\r' | grep -qxF -- "${scope#need:}" && own=1;;
    # review-gate § 4.1: the owner's one-off override of a risk: high card's review — gated by the card
    # the way merge is (never-stall § 17.2 list gains review). Owner-only: the feat/* refusal above.
    review) [ "$(fm_get risk "$tf" 2>/dev/null || true)" = "high" ] && own=1;;
  esac
  [ -n "$own" ] || ask_rule_matches "$scope" || surface_rows_for "$scope" | grep -q . \
    || die "approve refused: nothing gates '$scope' — no ask-kind rule in ops/RULES.tsv and no ops/SURFACES.tsv row — approving something ungated is a no-op, nothing written"
  who
  local entry; entry="$scope — $WHO, $(date +%F): $msg"
  mutex_on
  [ -z "$own" ] || _approved_ensure "$tf" || true
  fm_append_item approved "$entry" "$tf" \
    || die "approve refused: $tf has no approved: front-matter field — add the empty field from bash ops/polaris doc templates/TASK first; nothing written"
  printf -- '- approve: %s — %s\n' "$scope" "$msg" >> "$tf"
  # § 17.2: in review/ and now covered → the same commit clears the hold; the land follows mutex_off.
  local lands=""
  case "$tf" in "$BOARD/review/"*) _approve_landing "$tf" "$scope" && lands=1;; esac
  evt approve "$id" "$scope"
  board_commit "chore(board): approve $id $scope"
  sync_board
  mutex_off; trap - EXIT
  say "approved: $scope → $id approved: (a recorded human decision — per-task, per-scope, expires with the task)"
  if [ -n "$lands" ]; then _approve_land "$id"; return 0; fi
  note "verify/handoff will name this approval when it clears the rule or the stale-tests gate, so the Integrator sees the exception"
}

_approve_landing() { # _approve_landing <review taskfile> <label> — never-stall § 17.2, called INSIDE the
  # board mutex: rc 0 when plan_covers passes after the new entry; then the card's `held:` line (if any)
  # is dropped and Notes gain `- yes recorded (<label>) — landing now`, riding the caller's commit.
  # rc 1 = not covered, nothing touched.
  local tf="$1" tmp="$1.tmp.$$" bak
  # review-gate § 4.1: `approve <ID> review` lifts held: yes like merge does — a set-aside card is held,
  # and a held card never reaches the plan record (amend-T-435), so coverage is read with the hold off;
  # not covered → the file is put back byte for byte.
  if [ "$2" = review ] && [ "$(fm_get held "$tf" 2>/dev/null || true)" = "yes" ]; then
    bak="$1.bak.$$"
    cp "$tf" "$bak" || return 1
    awk '/^---[\r]?$/ { fs++ } fs==1 && index($0, "held:")==1 { next } { print }' "$tf" > "$tmp" && mv "$tmp" "$tf"
    if ! plan_covers "$tf" >/dev/null 2>&1; then mv "$bak" "$tf"; return 1; fi
    rm -f "$bak"
  fi
  plan_covers "$tf" >/dev/null 2>&1 || return 1
  if awk '/^---[\r]?$/ { fs++; if (fs==2) exit } fs==1 && index($0, "held:")==1 { f=1; exit } END { exit !f }' "$tf"; then
    awk '/^---[\r]?$/ { fs++ } fs==1 && index($0, "held:")==1 { next } { print }' "$tf" > "$tmp" && mv "$tmp" "$tf"
  fi
  printf -- '- yes recorded (%s) — landing now\n' "$2" >> "$tf"
  return 0
}

_approve_land() { # _approve_land <ID> — never-stall § 17.2, AFTER mutex_off: the self-land tail handoff
  # uses (lease → land → seal → done). A busy lane prints its `queued:` line; the approval stays rc 0
  # (it is recorded, and `next` routes the land). `landing: integrator` → one line, no land.
  if [ "$(cfg landing self)" != "self" ]; then
    printf 'approved — %s is landable; the integrator lands it\n' "$1"
    return 0
  fi
  self_land "$1" "" || true
  return 0
}

_approve_denied() { # approve --denied <n|all> -m "<the owner's words>" — never-stall § 18.3: the owner's
  # answer to a tool call the safety check refused during an armed run. <n> = the row's line number in
  # .polaris/run/denied.tsv, exactly as finish/pulse print it (`approve --denied <n>`). Same containment as
  # approve: refused on feat/*, -m required, every refusal writes nothing. denied.tsv is NEVER edited; each
  # newly answered row appends `<denied ts>\t<who>\t<date>\t<msg>` to .polaris/run/denied-acked.tsv, and
  # _fin_gated skips a denied row whose ts is there. A row already answered adds nothing.
  local n="" msg="" u='usage: polaris approve --denied <n|all> -m "<the owner'"'"'s words>"'
  while [ $# -gt 0 ]; do case "$1" in
    --denied) n="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    -m)       msg="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    -*)       die "unknown flag $1 — $u";;
    *)        die "approve --denied takes no task ID or scope ($1) — $u";;
  esac; done
  case "$n" in all) ;; ''|*[!0-9]*) die "approve --denied takes a row number or all — $u";; esac
  local br; br="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  case "$br" in feat/*)
    die "approve refused on $br — a Builder never approves its own gate. Hand back instead: the human records their yes from the primary checkout (ops/contracts/ask-approval.md § 3)";;
  esac
  [ -n "$msg" ] || die "approve needs -m \"<the owner's words>\" — only the owner's words answer a refused action ($u)"
  msg="$(printf '%s' "$msg" | tr '\t\r\n' '   ')"
  local run="$PRIMARY/.polaris/run" rows new
  [ -f "$run/denied.tsv" ] || die "approve --denied refused: no refused action is recorded (.polaris/run/denied.tsv) — nothing written"
  set -- "$run/denied.tsv"; [ -f "$run/denied-acked.tsv" ] && set -- "$run/denied-acked.tsv" "$@"
  # one awk: `A <ts>` for a row already answered, `N <ts> <n>` for a row to record (a ts once only)
  rows="$(awk -F'\t' -v n="$n" -v ak="$run/denied-acked.tsv" '
    FILENAME == ak { sub(/\r$/, ""); if ($1 != "") a[$1] = 1; next }
    { sub(/\r$/, "") } $1 ~ /^[0-9]+$/ && (n == "all" || FNR == n + 0) {
      if (($1 in a) || s[$1]++) print "A\t" $1; else print "N\t" $1 "\t" FNR }' "$@")"
  [ -n "$rows" ] || die "approve --denied refused: no refused action numbered $n in .polaris/run/denied.tsv — bash ops/polaris finish lists them; nothing written"
  new="$(printf '%s\n' "$rows" | awk -F'\t' '$1 == "N" { o = o (o == "" ? "" : ",") $3 } END { printf "%s", o }')"
  if [ -z "$new" ]; then say "already answered: denied row(s) $n — nothing written"; return 0; fi
  who
  local d; d="$(date +%F)"
  # the words travel in the ENVIRONMENT, never awk -v (which would rewrite a backslash in them)
  printf '%s\n' "$rows" | POLARIS_W="$WHO" POLARIS_D="$d" POLARIS_M="$msg" \
    awk -F'\t' '$1 == "N" { print $2 "\t" ENVIRON["POLARIS_W"] "\t" ENVIRON["POLARIS_D"] "\t" ENVIRON["POLARIS_M"] }' \
    >> "$run/denied-acked.tsv" || die "approve --denied: could not write $run/denied-acked.tsv"
  say "answered: denied row(s) $new — \"$msg\" recorded in .polaris/run/denied-acked.tsv; finish no longer names them"
}

cmd_approve_plan() { # approve --plan <slug> -m "why" — the owner's ONE yes for a plan, by hand
  # (ops/contracts/approve-once.md § 2.2). Same containment as plain approve: never on feat/*, -m
  # required, every refusal mutates nothing. It writes the plan record (§ 1) through presence.sh's
  # _plan_record_* helpers — the `approved` row (source hand) when absent, a `session` row for this
  # session, a `card` row for every card of <slug> in any column — and stamps NO approved: entry on any
  # card. Idempotent: a row already on record is not written again. A review/ card that became covered
  # lands after the mutex, in ID order — never a `held: yes` card: a plan approval, recorded first time
  # or again, never lifts a deliberate hold (only `approve <ID> merge` does).
  local slug="" msg="" u='usage: polaris approve --plan <slug> -m "why"'
  while [ $# -gt 0 ]; do case "$1" in
    --plan) slug="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    -m)     msg="${2:-}"; [ $# -ge 2 ] && shift 2 || shift;;
    -*)     die "unknown flag $1 — $u";;
    *)      die "approve --plan takes no task ID or scope ($1) — $u";;
  esac; done
  [ -n "$slug" ] || die "$u"
  local br; br="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  case "$br" in feat/*)
    die "approve refused on $br — a Builder never approves its own gate. Hand back instead: the human records their yes from the primary checkout (ops/contracts/ask-approval.md § 3)";;
  esac
  [ -n "$msg" ] || die "approve needs -m \"why\" — the human's reason goes on the task's record ($u)"
  local rec l1=""
  rec="$(_plan_record_path "$slug")" \
    || die "approve --plan refused: plan: $slug is not a plan slug (letters, digits, . _ -) — nothing written"
  local col f any=""
  for col in active ready review blocked backlog done; do
    for f in "$BOARD/$col/"*.md; do
      [ -f "$f" ] || continue
      [ "$(fm_get plan "$f" 2>/dev/null || true)" = "$slug" ] && any=1
    done
  done
  [ -f "$(_steps_file "$slug")" ] && any=1   # never-stall § 14.1: a plan's release steps are its too
  [ -n "$any" ] || die "approve --plan refused: no task carries plan: $slug"
  local sid="${CLAUDE_CODE_SESSION_ID:-}"
  case "$sid" in ''|*[!A-Za-z0-9_-]*) sid="-";; esac
  who
  local day; day="$(date +%F)"
  local m=0 w=0 k=0 was tid lids="" lid nl='
'
  # Review round 1 (T-436): every record and steps write is undone if this call dies before its board
  # commit — T-434's undo (author.sh _new_record_keep / _new_record_undo), fed these same locals.
  local _NL="$nl" _nrec_np=0 _nrec_p _nrec_c _nrec_made=""
  mutex_on
  trap '_new_record_undo; on_die' EXIT
  # read inside the mutex: a record whose line 1 is no well-formed approved row is NO record (§ 1) —
  # refused, never appended to (fail closed; amend-T-434 step 3's words)
  if [ -f "$rec" ]; then
    { IFS= read -r l1 < "$rec"; } 2>/dev/null || true
    _plan_record_ok "${l1%$'\r'}" \
      || die "approve --plan refused: the record for plan $slug is not valid (its line 1 is no approved row) — nothing written"
    _new_record_keep "$rec"
  else
    _nrec_made="$rec"
    _plan_record_append "$slug" approved "$(date +%s)" hand "$sid" "$WHO" "$day" "$msg" \
      || die "approve --plan: could not write the plan record for $slug"
    w=$((w + 1))
  fi
  if [ "$sid" != "-" ] && ! _plan_record_lists "$slug" session "$sid"; then
    _plan_record_append "$slug" session "$sid" "$day" || die "approve --plan: could not write the plan record for $slug"
    w=$((w + 1))
  fi
  for col in active ready review blocked backlog done; do
    for f in "$BOARD/$col/"*.md; do
      [ -f "$f" ] || continue
      [ "$(fm_get plan "$f" 2>/dev/null || true)" = "$slug" ] || continue
      tid="$(fm_get id "$f" 2>/dev/null || true)"
      case "$tid" in ""|*[!A-Za-z0-9._-]*) note "⚠ ${f##*/} skipped — no usable id:"; continue;; esac
      if _plan_record_lists "$slug" card "$tid"; then m=$((m + 1)); continue; fi
      # never-stall § 17.2 + approve-once § 2.2: a review/ card this yes newly covers lands after
      # mutex_off — read BEFORE its row is written, so a card already covered is not landed twice,
      # and never a held: yes card (plan_covers does not read the record for it, amend-T-435 § 1)
      was=1
      if [ "$col" = review ]; then plan_covers "$f" >/dev/null 2>&1 && was=0; fi
      _plan_record_append "$slug" card "$tid" "$sid" "$day" || die "approve --plan: could not write the plan record for $slug"
      w=$((w + 1)); m=$((m + 1))
      if [ "$col" = review ] && [ "$was" -ne 0 ] \
         && [ "$(fm_get held "$f" 2>/dev/null || true)" != "yes" ] \
         && _approve_landing "$f" "plan $slug"; then
        lids="$lids${f##*/}$nl"
      fi
    done
  done
  # never-stall § 14.1: every release step row present NOW is approved in this same board commit;
  # a row added later stays `recorded`. Auto-mode arming never reaches here — only this human verb.
  _new_record_keep "$(_steps_file "$slug")"
  _steps_approve "$slug" "$WHO" "$day"; k="$_STEPS_K"
  if [ "$((w+k))" -gt 0 ] || [ -n "$lids" ]; then
    evt approve-plan "$slug"
    board_commit "chore(board): approve plan $slug"
    trap on_die EXIT   # the record is on the board ref: nothing to undo any more
    sync_board
  fi
  # away.md § 4: a slug approved in this session is bound to the approval on record. T-446 (wave 1 review,
  # low): bound only now, after the board commit — a die above leaves no slug on the session mark.
  _presence_bind "$slug"
  mutex_off; trap - EXIT
  say "approved plan $slug: $m card(s) on record — a card filed later in a session bound to it is covered too"
  [ "$k" -eq 0 ] || note "+ $k release step(s) — step run $slug takes them, in order"
  # smooth.md § 5.4: the approved plan is this run's plan, so `drain: plan` takes its cards.
  # no-dead-ends § 6: a slug that shares the run plan's approval (_plan_set) joins it — the run's plan stays.
  if [ -n "${CLAUDE_CODE_SESSION_ID:-}" ]; then
    local pd jset; pd="$(next_dir)"
    if jset="$(_approve_plan_join "$slug" "$pd")"; then
      note "$slug joins this run's plan ($jset) — drain: plan takes its cards"
    else
      mkdir -p "$pd" && printf '%s\n' "$slug" > "$pd/plan" \
        && note "this run's plan is now $slug — drain: plan takes its cards"
    fi
  fi
  # never-stall § 17.2: one self-land tail per newly covered review/ card, in ID order.
  while IFS= read -r lid; do
    [ -n "$lid" ] || continue
    _approve_land "${lid%.md}"
  done <<EOT
$(printf '%s' "$lids" | sort)
EOT
  return 0
}

_approve_plan_join() { # _approve_plan_join <slug> <session dir> — no-dead-ends § 6, read only: rc 0 and the
  # run plan's set (_plan_set P, space-separated) on stdout when the session's run plan P is another slug
  # with a valid record and <slug> is in that set; rc 1 otherwise (the caller switches the plan, as before).
  # A set whose shared source is `hand` never joins: two hand yeses in one second share an epoch, yet each
  # names one slug only — a set is one approved plan, never two decisions that happened to coincide.
  local p="" l="" t s
  [ -f "$2/plan" ] && p="$(tr -d ' \r\n' < "$2/plan")"
  [ -n "$p" ] && [ "$p" != "$1" ] || return 1
  declare -F _plan_set >/dev/null 2>&1 || return 1
  t="$(_plan_record_path "$p")" || return 1
  { IFS= read -r l < "$t"; } 2>/dev/null || return 1
  l="${l%$'\r'}"; _plan_record_ok "$l" || return 1
  t="${l#*"$POLARIS_TAB"}"; t="${t#*"$POLARIS_TAB"}"; t="${t%%"$POLARIS_TAB"*}"
  [ "$t" != hand ] || return 1
  s="$(_plan_set "$p")" || return 1
  printf '%s\n' "$s" | grep -qxF -- "$1" || return 1
  printf '%s' "$s" | tr '\n' ' ' | sed 's/ *$//'
}

_approved_ensure() { # _approved_ensure <taskfile> — one-yes.md v1.1: a task with no `approved:` key in
  # its front matter gains an empty `approved:` line directly above the closing `---`, so the plan's
  # yes can be written onto older tasks (the template calls the line optional). Nothing else in the
  # file changes and the closing line's ending (LF or CRLF) is kept. rc 0 = the key is there now;
  # rc 1 = the file could not be written (untouched). A file that already has the key is not rewritten.
  local tf="$1" tmp="$1.tmp.$$"
  awk '/^---[\r]?$/ { fs++; if (fs==2) exit } fs==1 && index($0, "approved:")==1 { found=1; exit }
    END { exit (found ? 0 : 1) }' "$tf" && return 0
  awk '/^---[\r]?$/ { fs++
      if (fs==2 && !done) { cr=""; if ($0 ~ /\r$/) cr="\r"; print "approved:" cr; done=1 } }
    { print }
    END { if (!done) exit 3 }' "$tf" > "$tmp" 2>/dev/null && mv "$tmp" "$tf" 2>/dev/null && return 0
  rm -f "$tmp" 2>/dev/null; return 1
}

# ------------------------------------------------------------------ pack (5.21.0)
# THE 1-HOP CONTEXT. `ops/contracts/context-pack.md`.
#
# Until now "read the brain first, run `find` before Grep, match the house style, check the
# contract" was PROSE in five role files and every conductor kickoff. Prose is something a model
# can skip, and skipping it is invisible until the diff comes back in the wrong style against an
# interface nobody read. Worse, an agent that DOES follow it spends 6-15 round trips assembling
# facts the CLI could have handed it in one — each round trip a tool call, a result, and a re-read
# of everything above it in the transcript.
#
# `pack` is the same seven things as ONE call. It never touches git refs and never mutates the
# board; its ONE write is a missing brain, built once (ops/contracts/save-hops.md § 3.2) — git-ignored,
# and what three of the sections below read. Every section degrades to a one-line note rather than
# dying, because a missing brain or an unindexed repo must still produce a usable pack.

pack_section() { printf '\n=== %s ===\n' "$1"; }

pack_brain_grep() { # pack_brain_grep <file> <pattern> — WHOLE brain bullets mentioning an owned path.
  # The brain already distills gotchas and co-change; the only new thing here is RELEVANCE — a
  # Builder needs the two lessons about ITS files, not all 60.
  #
  # WHOLE, not the matching line (T-156). The brain's lessons are `- ` bullets with two-space
  # continuation lines, and the best one on this board is NINETEEN lines long — a line-grep handed
  # the Builder ONE of them. That is the learning loop leaking at its last inch: POLARIS records
  # what a sprint cost and then delivers a fragment, and a fragment of a lesson is worse than none
  # because it reads like the whole lesson. A bullet is emitted when ANY of its lines matches.
  # Caps per file: 8 bullets, 40 lines. A bullet that would cross the line cap is SKIPPED rather
  # than cut (a truncated lesson is the bug this fixes) — unless nothing has printed yet, where a
  # single over-long bullet is cut, because printing nothing at all would be worse.
  local bf="$PRIMARY/.polaris/brain/$1" pat="$2"
  [ -f "$bf" ] && [ -n "$pat" ] || return 0
  # The pattern travels in the ENVIRONMENT, never `awk -v`: awk processes escape sequences in a -v
  # value, so the `\.` this pattern is built from (cmd_pack escapes every owned path) arrives as a
  # bare `.` — matching ANY character — with a warning on stderr. ENVIRON is byte-exact.
  POLARIS_BPAT="$pat" awk '
    function flush(   i) {
      if (n && hit && nb < 8 && (np + n <= 40 || np == 0)) {
        for (i = 1; i <= n && np < 40; i++) { print buf[i]; np++ }
        nb++
      }
      n = 0; hit = 0
    }
    BEGIN { pat = ENVIRON["POLARIS_BPAT"] }
    /^- / {                      # a new bullet: close the previous one, open this one
      flush(); buf[++n] = $0; if ($0 ~ pat) hit = 1
      next
    }
    /^[ \t]/ {                   # an indented continuation line belongs to the open bullet
      if (n) { buf[++n] = $0; if ($0 ~ pat) hit = 1 }
      next
    }
    {                            # a heading, a blank line, prose: closes the bullet, prints nothing
      flush()
    }
    END { flush() }
  ' "$bf" 2>/dev/null || true
}

cmd_pack() { # pack <ID> — the whole context for one task, in ONE call. Read-only.
  local id="${1:-}" f owned ctx contract pts risk title dirs d p pat any api g row
  [ -n "$id" ] || id="$(current_task_id 2>/dev/null || true)"
  [ -n "$id" ] || die "usage: polaris pack <ID>   (or run it inside a feat/<ID> worktree)"
  f="$(task_file "$id" 2>/dev/null || true)"
  [ -n "$f" ] && [ -f "$f" ] || die "no task $id on the board — check: ops/polaris board-fm"

  title="$(fm_get title "$f")"; pts="$(fm_get points "$f")"; risk="$(fm_get risk "$f")"
  owned="$(fm_list files_owned "$f" 2>/dev/null | grep . || true)"
  ctx="$(fm_list context_files "$f" 2>/dev/null | grep . || true)"
  contract="$(fm_get contract "$f" 2>/dev/null || true)"
  # tier: route's line 1 for this task (ops/contracts/model-routing.md) — a model: frontmatter
  # tier word wins; a literal model name keeps the derived tier (informational), exactly as route.
  local pov ptier
  pov="$(fm_get model "$f" 2>/dev/null || true)"
  case "$pov" in
    strong|mid|cheap) ptier="$pov";;
    *) ptier="$(tier_for "$pts" "$risk")";;
  esac

  printf 'PACK %s — %s\n' "$id" "$title"
  printf 'points %s · risk %s · column %s · tier %s\n' "${pts:-?}" "${risk:-normal}" "$(task_col "$id" 2>/dev/null || echo '?')" "$ptier"
  printf 'This is your whole context. You should not need to go hunting for more.\n'
  # smooth.md § 1.4: what touches this card's files without being on it — FIRST, so a builder short a
  # path says so in its first minute. _card_reach is T-313's (author.sh); until it is defined, or when
  # it lists nothing, the section is omitted and every other pack stays byte-identical. Under `begin`
  # (POLARIS_BEGIN=1, walk-away § 7) new printed this very list right above, so it is not computed twice.
  if [ "${POLARIS_BEGIN:-}" = 1 ]; then
    printf '   reach: listed above by new\n'
  elif command -v _card_reach >/dev/null 2>&1; then
    local reach; reach="$(_card_reach "$f" 2>/dev/null || true)"
    if [ -n "$reach" ]; then
      printf '\nFILES THAT TOUCH YOURS — not on files_owned. One you will have to change → stop now: return NEEDS PATH <path> — <why> (BUILDER.md), not after the build\n'
      printf '%s\n' "$reach" | awk -F'\t' 'NF >= 3 { printf "   %s — %s %s\n", $2, ($1 == "test" ? "names" : "uses"), $3 }'
    fi
  fi

  # 1. the task itself — Why becomes the commit body, acceptance boxes are the definition of done.
  pack_section "THE TASK  ($f)"
  awk '/^## Why/{on=1} on&&/^## /&&!/^## Why/&&!seen{seen=1} on{print}' "$f" 2>/dev/null \
    | awk 'NR<=60' | grep . || printf '(no ## Why section — ask before coding)\n'

  # 2. the contract, VERBATIM. Invariant 3: never invent an interface.
  pack_section "THE CONTRACT"
  if [ -n "$contract" ] && [ -f "$PRIMARY/$contract" ]; then
    printf '# %s\n' "$contract"; awk 'NR<=120' "$PRIMARY/$contract"
  elif [ -n "$contract" ]; then
    printf '⛔ contract %s is NAMED but MISSING — Invariant 3: park this in blocked/, never guess\n' "$contract"
  else
    printf '(none — a change this size usually has no seam. Do not invent one.)\n'
  fi

  # 3. house style, DETECTED. The point: match what the repo already does without re-inferring it.
  # No brain yet → build it ONCE, quietly, right here (ops/contracts/save-hops.md § 3.2): a cold repo
  # is the session with the least context to spare, and "run: ops/polaris brain" handed it one more
  # hop. HOUSE STYLE, WHERE THIS LIVES and KNOWN TRAPS all read what this writes. Only a MISSING dir
  # triggers it — refreshing an existing brain is done's and seal's job, never pack's — and a failed
  # build changes nothing: the no-brain line below still prints.
  [ -d "$PRIMARY/.polaris/brain" ] || "$SELF" brain >/dev/null 2>&1 || true
  pack_section "HOUSE STYLE — match this, it is what the repo already does"
  if [ -f "$PRIMARY/.polaris/brain/prefs.md" ]; then
    grep -E '^\|' "$PRIMARY/.polaris/brain/prefs.md" 2>/dev/null | head -8 || true
  else
    printf '(no brain yet — run: ops/polaris brain)\n'
  fi

  # 4. what you may touch, and what you may only read. Invariant 1 is the whole job.
  pack_section "FILES YOU OWN — edit ONLY these"
  printf '%s\n' "${owned:-(none declared — that is a bug in the task, stop and ask)}"
  if [ -n "$ctx" ]; then
    printf '\nread-only context:\n%s\n' "$ctx"
  fi

  # 4b. never-stall § 16.2: land the builder ON THE LINE. For each owned and each context FILE (no glob,
  # no dir/, present in the primary): its top 5 symbols as `path:line name` (names from the same ONE
  # `find --api` call PUBLIC SURFACE reads, lines from the file itself; names the card's title or Why
  # say come first, then file order), the files that changed with it in the last 180 days (top 3,
  # ≥ 3 times — _card_siblings, author.sh) and the test files that name it (_card_reach's own rows).
  # Every one of those used to cost a find/show or a Read before the first edit. OMITTED ENTIRELY when
  # no file has anything to say, so every pack golden that slices around it stays byte-identical.
  local sh_x sh_ex="" sh_ctx="" sh_nl='
' sh_text sh_sib="" sh_ct="" sh_tf sh_out="" sh_one sh_n
  while IFS= read -r sh_x; do
    case "$sh_x" in ''|'#'*|*/|*'*'*) continue;; esac
    case "$sh_nl$sh_ex" in *"$sh_nl$sh_x$sh_nl"*) continue;; esac
    [ -f "$PRIMARY/$sh_x" ] && sh_ex="$sh_ex$sh_x$sh_nl"
  done <<EOF_SH
$owned
$ctx
EOF_SH
  set --
  while IFS= read -r p; do [ -n "$p" ] && set -- "$@" "$p"; done <<EOF_SH
$owned
EOF_SH
  sh_n=$#   # the owned patterns, then the context files the owned ones do not already ask for
  while IFS= read -r sh_x; do
    [ -n "$sh_x" ] || continue
    case "$sh_nl$owned$sh_nl" in *"$sh_nl$sh_x$sh_nl"*) ;; *) set -- "$@" "$sh_x"; sh_ctx="$sh_ctx$sh_x$sh_nl";; esac
  done <<EOF_SH
$sh_ex
EOF_SH
  [ "$#" -gt 0 ] && { api="$("$SELF" find --api "$@" 2>/dev/null)" || true; }
  if [ -n "$sh_ex" ]; then
    sh_text="$title$sh_nl$(awk '/^## Why/{on=1;next} on&&/^## /{exit} on{print}' "$f" 2>/dev/null)"
    if command -v _card_siblings >/dev/null 2>&1; then
      # shellcheck disable=SC2086 — exact tracked paths carry no blanks; one word each is the point
      sh_sib="$(_card_siblings $sh_ex 2>/dev/null || true)"
    fi
    if [ -n "$sh_ctx" ] && [ -z "${POLARIS_BEGIN:-}" ] && command -v _card_reach >/dev/null 2>&1 \
       && sh_tf="$(mktemp 2>/dev/null)"; then   # the context files' own tests: a card that owns just them
      { printf -- '---\nfiles_owned:\n'; printf '%s' "$sh_ctx" | sed 's/^/  - /'; printf -- '---\n'; } > "$sh_tf"
      sh_ct="$(_card_reach "$sh_tf" 2>/dev/null || true)"; rm -f "$sh_tf"
    fi
    while IFS= read -r sh_x; do
      [ -n "$sh_x" ] || continue
      sh_one="$(printf '%s\n' "$api" | awk -F'\t' -v p="$sh_x" '$1 == p && NF >= 3 && !s[$3]++ { print $2 "\t" $3 }' \
        | PK_NAMES="$(cat)" PK_TEXT="$sh_text" awk '
          function tok(s, w,   p, i, b, c) {   # where w stands in s as a whole token, 0 when it does not
            p = 0
            while ((i = index(substr(s, p + 1), w)) > 0) {
              p += i; b = (p > 1) ? substr(s, p - 1, 1) : ""; c = substr(s, p + length(w), 1)
              if (b !~ /[A-Za-z0-9_$]/ && c !~ /[A-Za-z0-9_$]/) return p
            }
            return 0
          }
          BEGIN { n = split(ENVIRON["PK_NAMES"], L, "\n"); ct = ENVIRON["PK_TEXT"]
                  for (i = 1; i <= n; i++) { split(L[i], a, "\t"); kd[i] = a[1]; nm[i] = a[2] } }
          { sub(/\r$/, "")
            for (i = 1; i <= n; i++) {
              if (nm[i] == "" || df[i] || !(q = tok($0, nm[i]))) continue
              if (!an[i]) an[i] = NR
              if (kd[i] == "heading") { if ($0 ~ /^#/) df[i] = NR; continue }
              pre = substr($0, 1, q - 1); post = substr($0, q + length(nm[i]))
              # a definition: only words before the name, then a defining keyword right before it, or
              # `name()` / `name =` / `name:` after it. Else a `name(` is a call or a method: second best.
              if (pre ~ /^[ \t]*([A-Za-z@]+[ \t]+)*$/ && (pre ~ /(def|class|function|func|fn|struct|enum|interface|type|trait|module|const|let|var|val|TABLE|table|VIEW|view)[ \t]+$/ || post ~ /^\(\)/ || post ~ /^[ \t]*(=[^=]|:[^:]|:$)/)) df[i] = NR
              else if (!cl[i] && post ~ /^[ \t]*\(/) cl[i] = NR
            }
          }
          END { for (i = 1; i <= n; i++) { ln = df[i] ? df[i] : (cl[i] ? cl[i] : an[i])
                  if (ln) print (tok(ct, nm[i]) ? 0 : 1) "\t" ln "\t" nm[i] } }' "$PRIMARY/$sh_x" 2>/dev/null \
        | LC_ALL=C sort -t "$POLARIS_TAB" -k1,1n -k2,2n | head -5 \
        | awk -F'\t' -v p="$sh_x" '{ printf "   %s:%s %s\n", p, $2, $3 }')"
      sh_one="$sh_one$(printf '%s\n' "$sh_sib" | awk -F'\t' -v p="$sh_x" '
          $1 == p { s = s (s == "" ? "" : " · ") $2 " (" $3 "×)" } END { if (s != "") printf "\n   changes with: %s", s }')"
      sh_one="$sh_one$(printf '%s\n%s\n' "${reach:-}" "$sh_ct" | awk -F'\t' -v p="$sh_x" '
          BEGIN { b = p; sub(/.*\//, "", b); m = b; if (b ~ /.\./) sub(/\.[^.]*$/, "", m) }
          $1 == "test" && ($3 == b || $3 == m) && !s[$2]++ && ++k <= 6 { t = t (t == "" ? "" : " · ") ($2 ~ /^[0-9]+ test files$/ ? $2 " name " $3 : $2) }
          END { if (k > 6) t = t " · +" (k - 6) " more"; if (t != "") printf "\n   tests: %s", t }')"
      sh_one="${sh_one#"$sh_nl"}"
      [ -n "$sh_one" ] && sh_out="$sh_out$sh_x$sh_nl$sh_one$sh_nl"
    done <<EOF_SH
$sh_ex
EOF_SH
  fi
  if [ -n "$sh_out" ]; then
    pack_section "START HERE — where each file's main parts are, what usually changes with it, the tests that name it"
    printf '%s' "$sh_out"
  fi
  set -- "${@:1:$sh_n}"   # PUBLIC SURFACE below walks the owned patterns only

  # 5. the neighbourhood + 6. the public surface you must not break. Both already exist as
  # generated artifacts; pack's only contribution is asking for exactly the owned paths.
  pack_section "WHERE THIS LIVES"
  dirs="$(printf '%s\n' "$owned" | sed -n 's|/[^/]*$||p' | sort -u | grep . || true)"
  any=""
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    if [ -f "$PRIMARY/.polaris/brain/code-map.md" ]; then
      awk -v d="## $d/" '$0==d{on=1;print;next} on&&/^## /{exit} on{print}' \
        "$PRIMARY/.polaris/brain/code-map.md" 2>/dev/null | grep . && any=1
    fi
  done <<EOF
$dirs
EOF
  [ -n "$any" ] || printf '(no code-map entry — run: ops/polaris brain)\n'

  # 5b. FOLDER GUIDES (ops/contracts/save-hops.md § 0.1 + § 3.2): the nearest folder guide for each
  # owned path, carried IN the pack. Claude Code loads a folder's CLAUDE.md only when a session READS
  # a file there, so a lane that only creates files never sees it, and other agents never load it.
  # Per owned pattern, in owned order: start at its folder (a `dir/` = that dir; a glob = the literal
  # prefix before its first `*`, then that prefix's folder) and climb to — never including — the
  # root; the first <d>/CLAUDE.md that holds the marker line AND is tracked wins. ≤ 3 guides,
  # de-duplicated, ≤ 25 body lines each, CRLF read as LF, always from the PRIMARY. A folder some
  # earlier climb already visited ends this one: everything above it is already known. OMITTED
  # ENTIRELY when no guide exists, which keeps pack-visual's golden and every guide-less repo
  # byte-identical (the SKILLS/SURFACES pattern). Inline on purpose: surface-frozen (no new fn).
  local fg_p fg_d fg_b fg_seen="" fg_out="" fg_n=0 fg_nl='
'
  while IFS= read -r fg_p; do
    [ "$fg_n" -lt 3 ] || break
    fg_d="${fg_p%%\**}"                                           # a glob keeps its literal prefix,
    case "$fg_d" in */*) fg_d="${fg_d%/*}";; *) fg_d="";; esac   # then its folder; root-level: none
    while [ -n "$fg_d" ] && [ "$fg_d" != . ]; do
      case "$fg_nl$fg_seen" in *"$fg_nl$fg_d$fg_nl"*) break;; esac
      fg_seen="$fg_seen$fg_d$fg_nl"
      if [ -f "$PRIMARY/$fg_d/CLAUDE.md" ] \
         && fg_b="$(awk 'BEGIN { r = 1 } { sub(/\r$/, "") }
              r && $0 == "<!-- polaris:guide -->" { r = 0; next }
              !r && ($0 == "<!-- /polaris:guide -->" || ++n > 25) { exit }
              !r { print }
              END { exit r }' "$PRIMARY/$fg_d/CLAUDE.md" 2>/dev/null)" \
         && git -C "$PRIMARY" ls-files --error-unmatch -- ":(literal)$fg_d/CLAUDE.md" >/dev/null 2>&1; then
        fg_out="$fg_out# $fg_d/CLAUDE.md$fg_nl${fg_b:+$fg_b$fg_nl}"; fg_n=$((fg_n + 1)); break
      fi
      case "$fg_d" in */*) fg_d="${fg_d%/*}";; *) fg_d="";; esac
    done
  done <<EOF_FG
$owned
EOF_FG
  if [ -n "$fg_out" ]; then
    pack_section "FOLDER GUIDES — read the one for your folder before your first edit"
    printf '%s' "$fg_out"
  fi

  pack_section "PUBLIC SURFACE — do not break these signatures"
  # `find --api` is the same index `check --scaffold` locks goldens from, so what prints here is
  # exactly what a shape regression would flag later. ONE call for every owned path (T-180): one
  # CLI start, one python, one index refresh — not one chain per path. The loop then re-cuts the
  # answer per path with the match index.py's LIKE makes (`*` any run, no `*` = substring, `_` any
  # one character, case-blind), so each path keeps its own 25-row cap, byte for byte as before.
  # The call itself moved up to START HERE (§ 16.2), which asks for the context files in the same call:
  # a row of theirs that an owned pattern matches here, that pattern's own lookup returned anyway.
  any=""
  for p in "$@"; do
    [ -n "$api" ] || break
    g="$p"; case "$g" in *'*'*) ;; *) g="*$g*";; esac; g="${g//_/?}"
    case "$api" in *"$POLARIS_TAB"*) ;; *) g='*';; esac   # no rows: the engine's own note, per path as before
    printf '%s\n' "$api" | { shopt -s nocasematch; while IFS= read -r row; do
        case "${row%%"$POLARIS_TAB"*}" in $g) printf '%s\n' "$row";; esac; done; } \
      | LC_ALL=C sort -u | head -25 | grep . && any=1
  done
  [ -n "$any" ] || printf '(nothing indexed for these paths — new files, or run: ops/polaris brain)\n'

  # 7. the lessons that already cost someone tokens, filtered to THIS task's files.
  pat="$(printf '%s\n' "$owned" | sed -e 's/[].[^$*\\/]/\\&/g' | grep . | tr '\n' '|' | sed 's/|$//')"
  if [ -n "$pat" ]; then
    pack_section "KNOWN TRAPS IN THESE FILES"
    { pack_brain_grep learned.md "$pat"; pack_brain_grep gotchas.md "$pat"; } | grep . \
      || printf '(none recorded for these paths)\n'
  fi

  # 7b-skills. SKILLS (ops/contracts/self-skills.md § 7): what POLARIS already wrote about these
  # exact paths, pinned by name, so the Builder reads it BEFORE its first edit instead of learning
  # the surface a second time. The .claude/rules/ twin fires only when a session READS a matching
  # file (T-150 measured it), so a lane that only CREATES files there never sees the skill at all —
  # this section is how that lane hears about it. OMITTED ENTIRELY when nothing overlaps, which is
  # what keeps pack-visual's golden (and every repo with no skills) byte-identical. Inline on
  # purpose: this seam is surface-frozen (no new fn). `command -v`: an old installed lib/ has none.
  if command -v skill_paths >/dev/null 2>&1; then
    skill_consts
    local pk_name pk_globs pk_glob pk_hit pk_hits pk_out="" pk_nl='
'
    for pk_name in "$PRIMARY"/.claude/skills/*/; do
      [ -d "$pk_name" ] || continue
      pk_name="${pk_name%/}"; pk_name="${pk_name##*/}"
      pk_globs="$(skill_paths "$pk_name" 2>/dev/null || true)"   # rc 1 = not POLARIS-written = invisible here
      [ -n "$pk_globs" ] || continue
      pk_hit=""
      while IFS= read -r pk_glob; do
        [ -n "$pk_glob" ] || continue
        while IFS= read -r p; do
          [ -n "$p" ] || continue
          if pat_overlap "$p" "$pk_glob"; then pk_hit=1; break; fi
        done <<EOF_PKOWN
$owned
EOF_PKOWN
        [ -z "$pk_hit" ] || break
      done <<EOF_PKGLOB
$pk_globs
EOF_PKGLOB
      [ -n "$pk_hit" ] || continue
      pk_hits="$(skill_hits "$pk_name" "$SKILLS_WINDOW")"
      pk_out="$pk_out$(printf 'read: .claude/skills/%s/SKILL.md · tier %s · %s/%s hits · %s lines' \
        "$pk_name" "$(skill_tier "$pk_name")" "${pk_hits%% *}" "$SKILLS_WINDOW" \
        "$(awk 'END{print NR}' "$PRIMARY/.claude/skills/$pk_name/SKILL.md")")$pk_nl"
    done
    if [ -n "$pk_out" ]; then
      pack_section "SKILLS — what POLARIS already knows about these paths"
      printf '%s' "$pk_out"
    fi
  fi

  # 7c. SURFACES (ops/contracts/test-surfaces.md § 5): the tests the stale-tests gate will expect to
  # move when this task changes a mapped surface — one line per ops/SURFACES.tsv row that overlaps an
  # owned pattern — then the rows `done` will write from the task's own surface: items. OMITTED
  # entirely when neither exists, so a pack that never had the section (pack-visual's golden, every
  # repo without rows) stays byte-identical. Overlap is pat_overlap, both directions: a row nested
  # under an owned directory trips the gate exactly as a row covering the owned file does, and the
  # Builder must hear of both before the first edit, not at verify. Inline on purpose (no new fn).
  local srows srow sl="" sitems sout ssurf stests scmd snote nl='
'
  srows="$(surfaces_lines)"
  if [ -n "$srows" ]; then
    while IFS= read -r p; do
      [ -n "$p" ] || continue
      while IFS= read -r srow; do
        [ -n "$srow" ] || continue
        pat_overlap "$p" "${srow%%$POLARIS_TAB*}" || continue
        case "$nl$sl$nl" in *"$nl$srow$nl"*) ;; *) sl="$sl$srow$nl";; esac   # once per row, however many owned patterns hit it
      done <<EOF_ROWS
$srows
EOF_ROWS
    done <<EOF_OWN
$owned
EOF_OWN
  fi
  sitems="$(fm_list surface "$f" 2>/dev/null | grep . || true)"
  if [ -n "$sl" ] || [ -n "$sitems" ]; then
    pack_section "SURFACES — change these, change their tests (ops/SURFACES.tsv)"
    while IFS="$POLARIS_TAB" read -r ssurf stests scmd snote; do
      [ -n "$ssurf" ] || continue
      printf '%s → %s  (%s)  — %s\n' "$ssurf" "$stests" "${scmd:--}" "$snote"
    done <<EOF_SL
$sl
EOF_SL
    if [ -n "$sitems" ]; then
      printf 'rows done will write for this task:\n'
      while IFS= read -r srow; do
        [ -n "$srow" ] || continue
        if sout="$(surface_row_from_item "$srow" "$id" "$title")"; then printf '%s\n' "$sout"
        else printf '⚠ malformed: %s\n' "$sout"; fi
      done <<EOF_ITEMS
$sitems
EOF_ITEMS
    fi
  fi

  # 7b. SEE YOUR WORK (ops/contracts/visual-check.md § cmd_pack) — body in lib/visual.sh: the
  # capture step, driven by real cfg reads of visual:/shot:/serve:/port_base: so each repo plugs in
  # its own tool. Absent by default — no visual: ⇒ one line and nothing else changes.
  visual_pack "$id" "$owned"

  # 8. what will actually be run against you. Knowing this up front is what stops a Builder
  # writing a verify: it cannot pass, or hand-checking something the list already proves.
  pack_section "WHAT PROVES IT — polaris verify runs exactly this"
  fm_list verify "$f" 2>/dev/null | grep . || printf '(no verify: list — add one, narrow, each under ~10s)\n'
  local tf; tf="$(cfg test_fast '')"
  if [ -n "$tf" ]; then
    printf '\nthen the fast tier: %s\n' "$tf"
  else
    printf '\nthen the fast tier: (none set — verify: above is the per-task proof; the suite runs once at the wave gate)\n'
  fi
  # 8a. walk-away § 6: how the finish will check this card, told up front so a CSS change never runs
  # the suite by hand — only for none/look/ui, classified in-process by depth_for from files_owned.
  # A folder entry (ending in /) cannot be classified, so it gets no forecast; neither does any other
  # depth, which keeps every other pack byte-identical.
  local fx fdep="" fdir=""
  while IFS= read -r fx; do case "$fx" in */) fdir=1;; esac; done <<EOF
$owned
EOF
  if [ -n "$owned" ] && [ -z "$fdir" ]; then
    fdep="$(printf '%s\n' "$owned" | depth_for "$f" 2>/dev/null || true)"; fdep="${fdep%%$POLARIS_TAB*}"
  fi
  case "$fdep" in
    ui) printf 'at the finish: ui — lint and typecheck plus the before/after look; no test, build or uat (forecast from files_owned: the files you change decide)\n';;
    look) printf 'at the finish: look — the before/after look; no test run (forecast from files_owned: the files you change decide)\n';;
    none) printf 'at the finish: none — no test run (forecast from files_owned: the files you change decide)\n';;
  esac
  # 8b. a chain card's steps (ops/contracts/hour.md § 6), right after the verify list. A card with no
  # steps: prints nothing here, so every other pack stays byte-identical.
  local steps
  steps="$(fm_list steps "$f" 2>/dev/null | awk 'NF {
      n++; s = $0; p = $1
      if (p ~ /^[0-9]+$/) { sub(/^[^ \t]+[ \t]+/, "", s); printf "  %d. %s pts — %s\n", n, p, s }
      else printf "  %d. %s\n", n, s
    }')"
  [ -z "$steps" ] || printf '\nSTEPS — one commit per step; the verify lines that cover a step are green before the next one starts\n%s\n' "$steps"

  printf '\n--- end of pack. Anything beyond this needs a one-line reason in the task Notes. ---\n'
  return 0
}

cmd_resume() { # resume [ID] — re-enter an already-claimed active task without re-claiming it: after a
  # Builder crash, a kickback, or simply a fresh session. sweep only FLAGS stale locks; this is the
  # action that takes one over — recreates the worktree if it vanished, refreshes the lock's age+owner.
  local id="${1:-}"
  [ -n "$id" ] || id="$(current_task_id)" || die "usage: polaris resume <ID> (or run inside a feat/<ID> worktree)"
  board_materialize || true   # fresh clone: rebuild ops/board/ from polaris/board BEFORE the lookup
  local tf; tf="$(task_file "$id" active)" || die "$id is not in active/ — only a claimed task can be resumed; for a fresh one: polaris claim"
  # the takeover gate (ops/contracts/worktree-liveness.md § die texts): resume used to adopt ANY
  # lock unconditionally — the lock-side twin of the worktree bug. Liveness is the beat alone; the
  # lock's line 4 (session id) decides only the same-session exception: a compacted session
  # re-entering its own task is allowed, a live worktree whose lock carries another session's id is
  # refused, and takeover stays explicit (rm the beat). A missing line reads `-` (the installed 6.1
  # CLI wrote 3-line metas), and so does an unset session id (a plain shell, CI) — two `-` are the
  # same nobody, so a shell with no identity keeps re-entering its own claim. Idle ⇒ adopt, as before.
  local lsid; lsid="$(sed -n 4p "$LOCKS/$id/meta" 2>/dev/null || true)"; [ -n "$lsid" ] || lsid="-"
  if beat_live "$id" && [ "$lsid" != "${CLAUDE_CODE_SESSION_ID:--}" ]; then
    die "resume refused: .polaris/wt/$id is live (beat $(beat_age "$id")s ago) — another session is inside it. Takeover is explicit: rm \"$GCD/worktrees/$id/polaris-beat\" then re-run (or work from inside that worktree)"
  fi
  # adopt + refresh the lock — all five lines (core.sh lock_take is the twin writer) + line 6, the worktree
  who; mkdir -p "$LOCKS/$id"; { date +%s; echo "$WHO"; echo "$id"; echo "${CLAUDE_CODE_SESSION_ID:--}"; echo "${CLAUDE_PID:--}"; wt_path "$id"; printf '\n'; } > "$LOCKS/$id/meta"
  local wt; wt="$(wt_path "$id")"
  if [ ! -d "$wt" ]; then
    note "worktree was gone — recreating it from feat/$id"
    wt_add "$id" resume   # T-059 primitive; `resume` recreates a deleted feat/<ID> from base with ONE ⚠ note (workspace.sh's)
  fi
  beat_touch "$id"                 # worktree-liveness: the resumed lane is live from this moment
  say "resumed $id → cd \"$wt\""
  note "task file: \"$BOARD/active/$id.md\" (primary-anchored — worktrees do not contain ops/board)"
  if grep -q '⛔' "$tf" 2>/dev/null; then note "last note on this task (why it is back in active/):"; grep '⛔' "$tf" | tail -1 | sed 's/^[[:space:]]*/     /'; fi
  note "when green: polaris handoff   ·   to abort: polaris release $id --to ready"
}
