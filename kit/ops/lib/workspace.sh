# POLARIS lib/workspace.sh — shared-checkout mechanics sourced by ops/polaris (the lib loader):
# branch-ID hygiene, worktree add, stray-feat repair, the worktree beat + wt_remove (the ONE
# removal primitive — never forced, dirty ones archived), the integration lease, wave adoption, park.

id_ok() { # id_ok <ID> — rc 0 = usable as feat/<ID>. rc 1 + ONE ⛔ line: empty, literal `feat`,
  # or anything `git check-ref-format refs/heads/feat/<ID>` refuses. cmd_claim runs this BEFORE
  # lock_take. Returns instead of dying so an auto-pick claim can move to the next candidate.
  local id="${1:-}"
  if [ -z "$id" ]; then
    printf '⛔ %s\n' "empty task ID — nothing to make a feat/<ID> branch from" >&2; return 1
  fi
  if [ "$id" = "feat" ]; then
    printf '⛔ %s\n' "'feat' is not a task ID — a ref literally named feat shadows the feat/<ID> namespace" >&2; return 1
  fi
  if ! git check-ref-format "refs/heads/feat/$id" >/dev/null 2>&1; then
    printf '⛔ %s\n' "invalid task ID '$id' — git check-ref-format refuses refs/heads/feat/$id" >&2; return 1
  fi
  return 0
}

wt_add() { # wt_add <ID> [resume] — shared worktree-add for claim/resume: .polaris/wt/<ID> on feat/<ID>
  # (existing branch reused, else -b from its cut: _wave_cut, recorded in branch.feat/<ID>.polaris-cut
  # when it is not $BASE — safe-landing.md v2). stderr is CAPTURED to a temp file — never
  # 2>/dev/null: retry (7 × 0.3s) ONLY when it mentions index.lock (two near-simultaneous claims
  # — exactly a fleet's panes — collide on git's one index.lock, and each adds a DIFFERENT tree,
  # so a brief retry is safe); a stray ref literally named `feat` → ONE stray_feat_repair, then
  # one more try; anything else re-emits the captured stderr verbatim and dies. Prints nothing
  # on success — except `resume` with no local feat/<ID>: the branch is recreated from $BASE and
  # ONE ⚠ note says so (ops/contracts/worktree-liveness.md) — never silently a fresh start.
  local id="$1"
  local mode="${2:-}"
  local wt; wt="$(wt_path "$id")"
  local errf; errf="$(mktemp)"
  local tries=0
  local repaired=0
  local created=0
  local rc
  local cut=""
  mkdir -p "$PRIMARY/.polaris/wt"
  while :; do
    rc=0
    if git -C "$PRIMARY" show-ref --verify -q "refs/heads/feat/$id"; then
      git -C "$PRIMARY" worktree add -q "$wt" "feat/$id" 2>"$errf" || rc=$?
    else
      created=1
      # safe-landing.md v2: the cut, ONCE — a recorded one first (resume reuses it), else _wave_cut
      if [ -z "$cut" ]; then
        cut="$(git -C "$PRIMARY" config --get "branch.feat/$id.polaris-cut" 2>/dev/null || true)"
        if [ -z "$cut" ] || ! git -C "$PRIMARY" rev-parse -q --verify "$cut^{commit}" >/dev/null 2>&1; then
          cut="$(_wave_cut "$id")"
        fi
      fi
      git -C "$PRIMARY" worktree add -q "$wt" -b "feat/$id" "$cut" 2>"$errf" || rc=$?
    fi
    if [ "$rc" -eq 0 ]; then
      rm -f "$errf"
      if [ "$created" -eq 1 ] && [ "$cut" != "$BASE" ]; then
        git -C "$PRIMARY" config "branch.feat/$id.polaris-cut" "$cut"
        note "feat/$id starts from the open wave ($(printf '%.7s' "$cut")) — it owns a path that wave changed"
      fi
      [ "$created" -eq 1 ] && [ "$mode" = resume ] \
        && note "⚠ feat/$id did not exist — recreated from $BASE; earlier commits, if any, are on origin/feat/$id or were deleted by done/release"
      [ "$mode" = resume ] || _wt_guides "$id" "$wt" || true   # never-stall § 16.3 — best-effort, never a claim failure
      return 0
    fi
    if grep -q 'index\.lock' "$errf" 2>/dev/null; then
      tries=$((tries+1))
      if [ "$tries" -lt 7 ]; then sleep 0.3; continue; fi
    elif [ "$repaired" -eq 0 ] && git -C "$PRIMARY" show-ref --verify -q refs/heads/feat; then
      repaired=1
      stray_feat_repair
      continue
    fi
    cat "$errf" >&2
    rm -f "$errf"
    die "worktree add failed for feat/$id — git's real error is above, verbatim"
  done
}

_wt_guides() { # _wt_guides <ID> <worktree> — claim writes the folder guide (never-stall § 16.3). A folder
  # this card owns a path in, holding 5+ tracked files directly inside and no guide, gets <d>/CLAUDE.md
  # written from `hops --facts <d>` ALONE — no exploring, no model — put on the card's files_owned
  # (the grant record, one board commit) and committed on feat/<ID>, so it lands with the card through
  # every gate unchanged. Guides used to come 8 per tidy pass; a 5,000-file repo never caught up.
  # Skipped, silently: `hops: off`; POLARIS's own source (kit/ops/pack.py tracked — hops --due's test:
  # a guide under kit/ would ship in the kit); the root, ops/ and dot-folders (the kit's and tools'
  # own); a guide path another ready/active card can claim, a RULES-guarded one, or one a SURFACES
  # row maps (handoff would refuse it); hops unable to answer (no python). At most 3 per claim.
  # Never a claim failure: every step is best-effort, and a refused grant writes no guide at all.
  local id="$1" wt="$2" tf owned f d dirs="" ls n g gl="" grant="" col of oid pat bad k=0 tmp nl='
'
  [ "$(cfg hops on)" = off ] && return 0
  tf="$BOARD/active/$id.md"; [ -f "$tf" ] || return 0
  ls="$(git -C "$wt" -c core.quotepath=off ls-files 2>/dev/null)" || return 0
  case "$nl$ls$nl" in *"${nl}kit/ops/pack.py$nl"*) return 0;; esac
  owned="$(fm_list files_owned "$tf")"
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    case "$f" in                       # the folder: a `dir/` entry · a glob's literal folder · a path's
      */) d="${f%/}";;
      *[\*\?\[]*) d="${f%%[\*\?\[]*}"; case "$d" in */*) d="${d%/*}";; *) d="";; esac;;
      */*) d="${f%/*}";;
      *) d="";;
    esac
    case "$d" in ''|.|ops|ops/*|.*|*/.*) continue;; esac
    case "$nl$dirs" in *"$nl$d$nl"*) continue;; esac
    dirs="$dirs$d$nl"
  done <<EOF
$owned
EOF
  [ -n "$dirs" ] || return 0
  tmp="$(mktemp -d 2>/dev/null)" || return 0
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    n="$(printf '%s\n' "$ls" | awk -v p="$d/" 'index($0, p) == 1 && index(substr($0, length(p) + 1), "/") == 0 { c++ } END { print c + 0 }')"
    [ "$n" -ge 5 ] || continue
    g="$d/CLAUDE.md"
    if [ -f "$wt/$g" ] && awk '{ sub(/\r$/, "") } $0 == "<!-- polaris:guide -->" { f = 1; exit } END { exit !f }' "$wt/$g" 2>/dev/null; then
      continue                        # it has its guide
    fi
    rule_scan_path "$g" "$id" 2>/dev/null || continue
    surface_rows_for "$g" >/dev/null 2>&1 && continue
    bad=""
    for col in ready active; do
      for of in "$BOARD/$col/"*.md; do
        [ -e "$of" ] || break
        oid="${of##*/}"; oid="${oid%.md}"; [ "$oid" = "$id" ] && continue
        while IFS= read -r pat; do
          if [ -n "$pat" ] && pat_overlap "$g" "$pat"; then bad=1; break; fi
        done <<EOF2
$(fm_list files_owned "$of")
EOF2
        [ -z "$bad" ] || break
      done
      [ -z "$bad" ] || break
    done
    [ -z "$bad" ] || continue
    k=$((k + 1))
    ( cd "$PRIMARY" && "$SELF" hops --facts "$d" ) > "$tmp/$k" 2>/dev/null || { k=$((k - 1)); continue; }
    case "$(head -n 1 "$tmp/$k")" in "facts "*) ;; *) k=$((k - 1)); continue;; esac
    gl="$gl$g$nl"
    printf '%s\n' "$owned" | owned_match "$g" || grant="$grant$g$nl"
    [ "$k" -lt 3 ] || break
  done <<EOF
$dirs
EOF
  # ONE board commit puts every guide the card's own patterns do not cover on its files_owned. In a
  # subshell: a mutex that cannot be had dies THERE, and then no guide is written.
  if [ -n "$grant" ] && ! (
      mutex_on
      while IFS= read -r g; do
        [ -n "$g" ] || continue
        grant_append_owned "$g" "$tf" || exit 1
        printf -- '- grant: %s — folder guide written at claim (never-stall § 16.3)\n' "$g" >> "$tf"
        # the guide is part of the claim: its EVENTS line, never the session's last-event (claim stays last)
        CLAUDE_CODE_SESSION_ID= evt grant "$id" "$g"
      done <<EOF
$grant
EOF
      board_commit "chore(board): $id gets its folder guide"
      sync_board
      mutex_off; trap - EXIT
    ) >/dev/null 2>&1; then
    rm -rf "$tmp"; return 0
  fi
  k=0
  while IFS= read -r g; do
    [ -n "$g" ] || continue
    k=$((k + 1)); d="${g%/CLAUDE.md}"; f=""
    [ -f "$wt/$g" ] && f=1                    # read BEFORE the >> below creates the file
    {
      if [ -n "$f" ]; then printf '\n'; fi    # an owner's CLAUDE.md: the block APPENDED (§ 0.1)
      LC_ALL=C awk -v d="$d" '
        function tick(s,   m, a, i, x, j, o) {   # `name` (why) · … — a citation per name, "+k" kept
          m = split(s, a, " · ")
          for (i = 1; i <= m; i++) {
            x = a[i]; j = index(x, " (")
            if (x ~ /^\+[0-9]+$/) o = o (i > 1 ? " · " : "") x
            else if (j) o = o (i > 1 ? " · " : "") "`" substr(x, 1, j - 1) "`" substr(x, j)
            else o = o (i > 1 ? " · " : "") "`" x "`"
          }
          return o
        }
        { sub(/\r$/, "") }
        NR == 1 { n = $0; sub(/^facts .* — /, "", n); p = n; sub(/^.* · purpose: /, "", p)
                  sub(/ files · purpose: .*$/, "", n); next }
        sub(/^entry files: /, "")  { ent = $0; next }
        sub(/^changes with: /, "") { chg = $0; next }
        sub(/^tests: /, "")        { tst = $0; next }
        sub(/^leave alone: /, "")  { lv = $0; next }
        END {
          print "<!-- polaris:guide -->"
          print "# " d "/ — " (p != "-" && p != "" ? p : n " files, purpose not written yet")
          print "_Written when a card first touched this folder, from its facts alone — sharpen it with what a newcomer needs._"
          print ""
          if (ent != "-" && ent != "") print "**Entry files:** " tick(ent)
          if (chg != "-" && chg != "") print "**Changes together with:** " tick(chg)
          if (tst != "-" && tst != "") print "**Tests:** " tick(tst)
          if (lv != "-" && lv != "")   print "**Leave alone:** " lv
          print "<!-- /polaris:guide -->"
        }' "$tmp/$k"
    } >> "$wt/$g" 2>/dev/null || continue
    git -C "$wt" add -- "$g" 2>/dev/null || continue
    note "folder guide: $g — written from its facts and added to this card; sharpen it while you are here"
  done <<EOF
$gl
EOF
  rm -rf "$tmp"
  git -C "$wt" diff --cached --quiet 2>/dev/null \
    || git -C "$wt" commit -q -m "docs(guide): folder guide written at claim [$id]" >/dev/null 2>&1 || true
  return 0
}

stray_feat_repair() { # a ref literally named `feat` is ownerless junk that shadows the feat/<ID>
  # namespace: rename it out of the way (ARCHIVE, never delete). Local branch feat →
  # stray/feat-<sha7>; origin's feat → pushed to stray/feat-<sha7>, then removed from origin —
  # only after the archive push landed. <sha7> = the ref's own short sha. No such ref anywhere →
  # silent rc 0. One note per repaired ref.
  local sha7
  if git -C "$PRIMARY" show-ref --verify -q refs/heads/feat; then
    sha7="$(git -C "$PRIMARY" rev-parse --short=7 refs/heads/feat)"
    if git -C "$PRIMARY" branch -m feat "stray/feat-$sha7" 2>/dev/null \
       || git -C "$PRIMARY" branch -M feat "stray/feat-$sha7" 2>/dev/null; then
      note "stray local branch 'feat' archived as stray/feat-$sha7 (renamed, never deleted)"
    fi
  fi
  if has_remote; then
    local line
    line="$(git -C "$PRIMARY" ls-remote --heads origin feat 2>/dev/null | head -1 || true)"
    if [ -n "$line" ]; then
      local rsha="${line%%[[:space:]]*}"
      local osha7; osha7="$(printf '%.7s' "$rsha")"
      git -C "$PRIMARY" fetch -q origin refs/heads/feat 2>/dev/null || true
      if git -C "$PRIMARY" push -q origin "$rsha:refs/heads/stray/feat-$osha7" 2>/dev/null; then
        git -C "$PRIMARY" push -q origin ":refs/heads/feat" 2>/dev/null || true
        note "stray origin branch 'feat' archived as stray/feat-$osha7 (renamed, never deleted)"
      fi
    fi
  fi
  return 0
}

beat_touch() { # beat_touch <ID> — write epoch seconds to the beat, git's own per-worktree dir:
  # $GCD/worktrees/<ID>/polaris-beat (the liveness signal; it dies with the worktree). Best-effort,
  # rc 0 always — a beat that cannot be written reads as idle, which is the safe side. The
  # 2>/dev/null comes BEFORE the > on purpose: bash applies redirections left to right, so the
  # other order leaks "No such file or directory" when the dir is missing (T-093 found it live).
  mkdir -p "$GCD/worktrees/$1" 2>/dev/null || true
  date +%s 2>/dev/null > "$GCD/worktrees/$1/polaris-beat" || true
  return 0
}

beat_age() { # beat_age <ID> — print seconds since the beat; 999999 when absent/unreadable; rc 0.
  # Content first (beat_touch writes the epoch); empty or non-numeric (the hooks' mtime-only `: >`
  # touches) → the file's mtime, GNU `stat -c %Y` then BSD `stat -f %m`. `echo 1 > <beat>` backdates.
  local f="$GCD/worktrees/$1/polaris-beat" t="" age
  if [ -r "$f" ]; then
    IFS= read -r t < "$f" 2>/dev/null || true
    case "$t" in ''|*[!0-9]*) t="$(stat -c %Y "$f" 2>/dev/null || stat -f %m "$f" 2>/dev/null || true)";; esac
  fi
  case "$t" in ''|*[!0-9]*) printf '999999\n'; return 0;; esac
  age=$(( $(date +%s) - t )); [ "$age" -lt 0 ] && age=0
  printf '%s\n' "$age"
}

beat_live() { # beat_live <ID> — rc 0 iff the beat is younger than wt_live_minutes × 60 (default 15,
  # non-numeric ⇒ 15): the ONE liveness test every remover asks. Liveness is beat-only — the lock's
  # sid/pid lines inform messages, never a removal. Use in a conditional (set -e is on).
  local m; m="$(cfg wt_live_minutes 15)"
  case "$m" in ''|*[!0-9]*) m=15;; esac
  [ "$(beat_age "$1")" -lt $(( m * 60 )) ]
}

_wt_stood_in() { # _wt_stood_in <ID> — rc 0 when the running command stands in .polaris/wt/<ID>:
  # $SELF (the script executing) inside it, or $PWD inside it — wt_remove's first guard, its two tests
  # moved here unchanged (minutes.md § 14) so `drift` and `finish` can ask the same question. Sets
  # _WT_STOOD to `self` (the $SELF test held — it wins when both do), `pwd`, or empty (rc 1).
  local id="$1" wt; wt="$(wt_path "$id")"
  local wtn sn pn self_in=0 pwd_in=0
  wtn="$(cd "$wt" 2>/dev/null && pwd)"; [ -n "$wtn" ] || wtn="$wt"
  wtn="$(printf '%s' "$wtn" | tr 'A-Z\\' 'a-z/')"
  sn="$(printf '%s' "${SELF:-}" | tr 'A-Z\\' 'a-z/')"
  pn="$(printf '%s' "$PWD" | tr 'A-Z\\' 'a-z/')"
  case "$sn" in "$wtn"/*) self_in=1;; esac
  case "${SELF:-}" in */.polaris/wt/"$id"/*) self_in=1;; esac
  case "$pn" in "$wtn"|"$wtn"/*) pwd_in=1;; esac
  case "$PWD" in */.polaris/wt/"$id"|*/.polaris/wt/"$id"/*) pwd_in=1;; esac
  _WT_STOOD=""
  if [ "$self_in" -eq 1 ]; then _WT_STOOD=self; return 0; fi
  if [ "$pwd_in" -eq 1 ]; then _WT_STOOD=pwd; return 0; fi
  return 1
}

wt_remove() { # wt_remove <ID> <done|release|sweep> — THE removal primitive (ops/contracts/
  # worktree-liveness.md, the caller × dirty × live table). rc 0 removed · 1 LEFT · 2 archived.
  # dirty = `git status --porcelain` prints anything (untracked included) · live = beat_live.
  # LIVE + caller done/sweep → LEFT rc 1 whatever the dirt · `release` from OUTSIDE a live+dirty
  # worktree → LEFT (the caller died before any board write; this only refuses) · `release` from
  # INSIDE (own lane — live by definition) ignores the beat. Then clean → `git worktree remove`,
  # never forced, + prune · dirty → mv to .polaris/wt-archive/<ID>-<epoch>, drop its .git pointer
  # (the bytes stay, git forgets it), prune. Any mv/git failure → rc 1 + ONE note, never a die,
  # never partial: the rename is atomic and a refused remove touches nothing. No worktree dir →
  # prune + rc 0, silent (callers need not pre-check -d). Output prefixes are pinned for drills.
  local id="$1" caller="${2:-sweep}"
  local wt; wt="$(wt_path "$id")"
  if [ ! -d "$wt" ]; then git -C "$PRIMARY" worktree prune 2>/dev/null || true; return 0; fi
  local beat="$GCD/worktrees/$id/polaris-beat"
  # v1.2 (T-114) — never remove the ground you are standing on. This outranks EVERY row of the
  # table and runs BEFORE beat_age/beat_live, so no beat age, no caller and no --fix can lift it:
  # on 2026-09-02 a self-landing lane's tail (lease wait → land → seal → suite → fan-out) outran
  # wt_live_minutes with nothing re-beating, and its own `done` — run from $PRIMARY, so the $PWD
  # test below could not fire — deleted the worktree the running script was executing out of,
  # stranding six landed tasks. Hard refusal: LEFT, rc 1, nothing touched.
  # Paths compare in TWO shapes because one alone is not enough on Windows: the canonical shape
  # ($wt through the same cd+pwd that produced $SELF and $PWD — git hands back `C:/…` while both
  # of those are `/c/…`), case- and separator-folded exactly as next_route folds bg-job cwds; and
  # the `*/.polaris/wt/<ID>` suffix shape, which is what the pre-v1.2 own-lane test used and which
  # holds whatever prefix form a path arrives in. Either shape matching is a refusal.
  _wt_stood_in "$id" || true
  if [ "$_WT_STOOD" = self ]; then                 # the $SELF note wins when both conditions hold
    note "worktree LEFT: .polaris/wt/$id holds the running script — never remove the ground you are standing on; a later sweep --fix finishes it once the session is gone"
    return 1
  fi
  if [ "$_WT_STOOD" = pwd ]; then
    note "worktree LEFT: .polaris/wt/$id is your current directory — cd out and run: bash ops/polaris sweep --fix"
    return 1
  fi
  # past the guard `own` is always 0 (the $PWD arm above covers every case that set it); the two
  # `own` reads below are v1's own-lane rows, kept verbatim so no other cell of the table moves.
  local own=0 live=0 dirty=0 refuse=0 age
  case "$PWD" in */.polaris/wt/"$id"|*/.polaris/wt/"$id"/*) own=1;; esac
  age="$(beat_age "$id")"; beat_live "$id" && live=1
  [ -n "$(git -C "$wt" status --porcelain 2>/dev/null)" ] && dirty=1
  if [ "$live" -eq 1 ]; then
    [ "$caller" != release ] && refuse=1
    [ "$own" -eq 0 ] && [ "$dirty" -eq 1 ] && refuse=1
  fi
  if [ "$refuse" -eq 1 ]; then
    if [ "$dirty" -eq 1 ]; then
      note "worktree LEFT: .polaris/wt/$id is live (beat ${age}s ago) and DIRTY — uncommitted work inside, nothing removed; if you are sure it is dead: rm \"$beat\" then re-run"
    else
      note "worktree LEFT: .polaris/wt/$id is live (beat ${age}s ago)"
    fi
    return 1
  fi
  local errf; errf="$(mktemp)"
  if [ "$dirty" -eq 0 ]; then
    if git -C "$PRIMARY" worktree remove "$wt" 2>"$errf"; then
      rm -f "$errf"; git -C "$PRIMARY" worktree prune 2>/dev/null || true
      note "worktree removed: .polaris/wt/$id"
      return 0
    fi
    note "worktree LEFT: .polaris/wt/$id — git refused to remove it: $(head -1 "$errf" 2>/dev/null || true)"
    rm -f "$errf"; return 1
  fi
  local epoch; epoch="$(date +%s)"
  local arc="$PRIMARY/.polaris/wt-archive/$id-$epoch"
  mkdir -p "$PRIMARY/.polaris/wt-archive" 2>/dev/null || true
  if ! mv "$wt" "$arc" 2>"$errf"; then
    if [ "$own" -eq 1 ]; then
      note "worktree LEFT: .polaris/wt/$id is dirty and you are standing in it — cd out of .polaris/wt/$id and run: bash ops/polaris sweep --fix"
    else
      note "worktree LEFT: .polaris/wt/$id — could not move it to .polaris/wt-archive/: $(head -1 "$errf" 2>/dev/null || true)"
    fi
    rm -f "$errf"; return 1
  fi
  rm -f "$errf" "$arc/.git" 2>/dev/null || true
  git -C "$PRIMARY" worktree prune 2>/dev/null || true
  note "worktree archived → .polaris/wt-archive/$id-$epoch"
  return 2
}

int_on() { # int_on [<why>] — take the integration lease $LOCKS/.int-lease (the board-mutex
  # pattern: atomic mkdir + epoch/who/pid files). Integration is ONE shared lane: whoever holds
  # the lease lands everything; a second session waits briefly or queues. Busy → poll every 2s,
  # progress note ~every 30s naming holder + age; holder epoch older than
  # integration_stale_minutes (default 45) AND (no pid · pid dead · older than TWICE that) → steal
  # with a note — a slow but ALIVE integrator is never stolen from before 2× stale; still busy
  # after integration_wait_minutes (default 10) → print ONE final line beginning `queued: ` +
  # rc 3 — NEVER a question, NEVER a raw die. Re-entrant: already ours (same pid file) → rc 0.
  # LOCK ORDERING: the lease is OUTERMOST — take it BEFORE any mutex_on, never while holding the
  # board mutex. Sets INT_HELD so core.sh::on_die releases a crashed holder's lease.
  # LEASE TOKEN (ops/contracts/safe-landing.md § 1): the taking frame also writes `token`
  # (<pid>:<nonce>) and exports POLARIS_INT_TOKEN, so a CHILD process of the holder re-enters
  # (rc 0, no wait, nothing rewritten) with INT_TOOK=0 and its int_off is a silent no-op. Only the
  # frame that created the lease (INT_TOOK=1) ever removes it. Any other session has no token and
  # queues exactly as before.
  local why="${1:-}"
  local lease="$LOCKS/.int-lease"
  local wm; wm="$(cfg integration_wait_minutes 10)"
  local sm; sm="$(cfg integration_stale_minutes 45)"
  case "$wm" in ''|*[!0-9]*) wm=10;; esac
  case "$sm" in ''|*[!0-9]*) sm=45;; esac
  _run_armed >/dev/null && wm=0   # walk-away § 2.4: armed, never a foreground wait — queued: on the first busy look
  if [ -d "$lease" ] && [ "$(cat "$lease/pid" 2>/dev/null)" = "$$" ]; then INT_HELD=1; return 0; fi
  if [ -n "${POLARIS_INT_TOKEN:-}" ] && [ -d "$lease" ] && [ "$(cat "$lease/token" 2>/dev/null)" = "$POLARIS_INT_TOKEN" ]; then
    INT_HELD=1; INT_TOOK=0; return 0
  fi
  mkdir -p "$LOCKS"
  local waited=0
  local told=0
  local now e hage holder hpid dead
  until mkdir "$lease" 2>/dev/null; do
    now="$(date +%s)"
    e="$(cat "$lease/epoch" 2>/dev/null || true)"
    case "$e" in ''|*[!0-9]*) e="$now";; esac
    hage=$(( now - e ))
    holder="$(cat "$lease/who" 2>/dev/null || true)"; holder="${holder:-unknown}"
    if [ "$hage" -gt $(( sm * 60 )) ]; then
      # dead = `kill -0` fails; on Windows (MSYS pids are invisible to kill -0 across runtimes)
      # = absent from the PID column of ONE `ps -W` listing. Only this stale path ever pays for it.
      hpid="$(cat "$lease/pid" 2>/dev/null || true)"; dead=0
      case "$hpid" in ''|*[!0-9]*) dead=1;;
        *) case "${OSTYPE:-}" in
             msys*|cygwin*) ps -W 2>/dev/null | awk -v p="$hpid" '$1==p{f=1} END{exit !f}' || dead=1;;
             *) kill -0 "$hpid" 2>/dev/null || dead=1;;
           esac;;
      esac
      if [ "$dead" -eq 1 ] || [ "$hage" -gt $(( 2 * sm * 60 )) ]; then
        note "stealing stale integration lease held by $holder ($(( hage / 60 ))m > ${sm}m stale limit)"
        rm -rf "$lease"; continue
      fi
    fi
    if [ "$waited" -ge $(( wm * 60 )) ]; then
      printf 'queued: integration lane busy — %s holds it (%sm) — re-run when the lane frees; a conductor polls at wave boundaries\n' "$holder" "$(( hage / 60 ))"
      return 3
    fi
    if [ $(( waited - told )) -ge 30 ]; then
      note "integration lane busy — $holder holds it ($(( hage / 60 ))m); waited ${waited}s"
      told="$waited"
    fi
    sleep 2
    waited=$(( waited + 2 ))
  done
  who
  date +%s > "$lease/epoch"
  printf '%s\n' "$WHO" > "$lease/who"
  printf '%s\n' "$$" > "$lease/pid"
  if [ -n "$why" ]; then printf '%s\n' "$why" > "$lease/why"; fi
  POLARIS_INT_TOKEN="$$:$(date +%s)$RANDOM"
  printf '%s\n' "$POLARIS_INT_TOKEN" > "$lease/token"
  export POLARIS_INT_TOKEN
  INT_HELD=1
  INT_TOOK=1
  trap on_die EXIT
  return 0
}

int_off() { # release the integration lease only in the frame that TOOK it (INT_TOOK=1) and only
  # while its token still matches; silent no-op otherwise — a re-entering child (token) never
  # releases, and another session's lease is invisible to us and stays exactly where it is.
  local lease="$LOCKS/.int-lease"
  if [ "${INT_TOOK:-0}" = 1 ] && [ -d "$lease" ] && [ -n "${POLARIS_INT_TOKEN:-}" ] \
     && [ "$(cat "$lease/token" 2>/dev/null)" = "$POLARIS_INT_TOKEN" ]; then
    rm -rf "$lease" 2>/dev/null || true
    INT_HELD=""; INT_TOOK=0
    unset POLARIS_INT_TOKEN
  fi
  return 0
}

int_mine() { # int_mine — rc 0 when this process may rely on the integration lease: the lease pid
  # file is ours, or POLARIS_INT_TOKEN matches the lease token (a child of the holder). Pure read.
  local lease="$LOCKS/.int-lease"
  [ -d "$lease" ] || return 1
  [ "$(cat "$lease/pid" 2>/dev/null)" = "$$" ] && return 0
  [ -n "${POLARIS_INT_TOKEN:-}" ] && [ "$(cat "$lease/token" 2>/dev/null)" = "$POLARIS_INT_TOKEN" ]
}

_heavy_dead() { # _heavy_dead <pid> — rc 0 when the pid is gone: `kill -0` fails, or on msys/cygwin it is
  # absent from the PID column of ONE `ps -W` listing (int_on's rule, restated, not shared: int_on is frozen).
  case "$1" in ''|*[!0-9]*) return 0;; esac
  case "${OSTYPE:-}" in
    msys*|cygwin*) ps -W 2>/dev/null | awk -v p="$1" '$1==p{f=1} END{exit f}';;
    *) ! kill -0 "$1" 2>/dev/null;;
  esac
}

_heavy_on() { # _heavy_on <why> — take one machine-wide heavy slot (ops/contracts/hour.md § 3). rc 0 ALWAYS:
  # it never refuses work. Same mechanism as the integration lease — atomic mkdir of
  # $POLARIS_HEAVY_DIR/slot-<i> (default ~/.claude/polaris/heavy, spanning worktrees and projects) +
  # epoch/who/pid/why/repo/token files, the token exported so a CHILD of the holder re-enters
  # without waiting. heavy_slots: N slots (default 1, non-numeric → 1, 0 → no-op). Busy → poll every
  # 2 s; on the first busy look and every ~30 s: steal a slot whose pid is dead or whose epoch is
  # older than 120 min, else one waiting note. Still busy after POLARIS_HEAVY_WAIT (1800) seconds →
  # run without the slot. LOCK ORDER: lease → heavy → board mutex; never called under mutex_on.
  # HEAVY_SLOT names the slot THIS frame took; only that frame's _heavy_off releases it.
  local why="${1:-}" n dir i s tk p e now age wmax waited=0 told=-30 bwho bwhy brepo stole nopid="" nopid2=""
  n="$(cfg heavy_slots 1)"
  case "$n" in ''|*[!0-9]*) n=1;; esac
  [ "$n" -eq 0 ] && return 0
  dir="${POLARIS_HEAVY_DIR:-$POLARIS_HOME/heavy}"
  if [ -d "$dir" ]; then
    for s in "$dir"/slot-*; do
      [ -d "$s" ] || continue
      if [ -n "${POLARIS_HEAVY_TOKEN:-}" ] && [ "$(cat "$s/token" 2>/dev/null)" = "$POLARIS_HEAVY_TOKEN" ]; then return 0; fi
      [ "$(cat "$s/pid" 2>/dev/null)" = "$$" ] && return 0
    done
  fi
  wmax="${POLARIS_HEAVY_WAIT:-1800}"
  case "$wmax" in ''|*[!0-9]*) wmax=1800;; esac
  mkdir -p "$dir" 2>/dev/null || return 0
  while :; do
    i=1
    while [ "$i" -le "$n" ]; do
      s="$dir/slot-$i"
      if mkdir "$s" 2>/dev/null; then
        who
        date +%s > "$s/epoch"
        printf '%s\n' "$WHO" > "$s/who"
        printf '%s\n' "$$" > "$s/pid"
        printf '%s\n' "${why:-unknown}" > "$s/why"
        printf '%s\n' "${PRIMARY:-unknown}" > "$s/repo"
        POLARIS_HEAVY_TOKEN="$$:$(date +%s)$RANDOM"
        printf '%s\n' "$POLARIS_HEAVY_TOKEN" > "$s/token"
        export POLARIS_HEAVY_TOKEN
        HEAVY_SLOT="$s"
        return 0
      fi
      i=$((i+1))
    done
    if [ $(( waited - told )) -ge 30 ]; then
      told="$waited"; now="$(date +%s)"; stole=0; bwho=""; nopid2=""
      i=1
      while [ "$i" -le "$n" ]; do
        s="$dir/slot-$i"; i=$((i+1))
        [ -d "$s" ] || continue
        e="$(cat "$s/epoch" 2>/dev/null || true)"
        case "$e" in ''|*[!0-9]*) e="$now";; esac
        age=$(( now - e ))
        p="$(cat "$s/pid" 2>/dev/null || true)"
        tk="$(cat "$s/token" 2>/dev/null || true)"
        # no pid yet = a taker between its mkdir and its pid write: dead only if still so a look later
        if [ -z "$p" ]; then
          case " $nopid " in *" $s "*) ;; *) nopid2="$nopid2 $s"; p="$$";; esac
        fi
        if [ "$age" -gt 7200 ] || _heavy_dead "$p"; then
          if [ "$age" -gt 7200 ]; then e="held $(( age / 60 ))m, over 120m"; else e="its process is gone"; fi
          if [ "$(cat "$s/token" 2>/dev/null || true)" = "$tk" ]; then
            note "heavy: took a stale slot from $(cat "$s/who" 2>/dev/null || echo unknown) ($e)"
            rm -rf "$s" 2>/dev/null || true
          fi
          stole=1
          continue
        fi
        if [ -z "$bwho" ]; then
          bwho="$(cat "$s/who" 2>/dev/null || true)"; bwho="${bwho:-unknown}"
          bwhy="$(cat "$s/why" 2>/dev/null || true)"; bwhy="${bwhy:-unknown}"
          brepo="$(cat "$s/repo" 2>/dev/null || true)"; brepo="${brepo##*/}"; brepo="${brepo:-unknown}"
          age=$(( age / 60 ))
          bwhy="$bwhy, ${age}m, $brepo"
        fi
      done
      nopid="$nopid2"
      [ "$stole" -eq 1 ] && continue
      if [ -n "$bwho" ] && _run_armed >/dev/null; then   # walk-away § 2.4: armed, run at once, never wait
        note "queued: heavy slot busy — $bwho ($bwhy) — running without it (armed run: no foreground wait)"; return 0
      fi
      [ -n "$bwho" ] && note "heavy: waiting for $bwho ($bwhy) — one heavy job at a time on this machine"
    fi
    if [ "$waited" -ge "$wmax" ]; then
      note "heavy: waited $(( waited / 60 ))m for ${bwho:-another job} — running without the slot"
      return 0
    fi
    sleep 2
    waited=$(( waited + 2 ))
  done
}

_heavy_off() { # _heavy_off — release the heavy slot only in the frame that took it (HEAVY_SLOT set) and
  # only while its token still matches; a silent no-op otherwise (a re-entering child, a stolen slot).
  if [ -n "${HEAVY_SLOT:-}" ] && [ -n "${POLARIS_HEAVY_TOKEN:-}" ] \
     && [ "$(cat "$HEAVY_SLOT/token" 2>/dev/null)" = "$POLARIS_HEAVY_TOKEN" ]; then
    rm -rf "$HEAVY_SLOT" 2>/dev/null || true
  fi
  if [ -n "${HEAVY_SLOT:-}" ]; then HEAVY_SLOT=""; unset POLARIS_HEAVY_TOKEN; fi
  return 0
}

wave_on() { # wave_on — ensure + check out today's integrate/<date> in the primary.
  # PRECONDITION: the caller HOLDS the integration lease (int_on) — wave_on never takes it.
  # Three outcomes, and it says which: absent → create from $BASE · present and fast-forwardable
  # to $BASE → ff + reuse · present with unsealed lands (NOT ff-able) → ADOPT it as-is and keep
  # landing on top (the "finish that wave by hand first" die is dead — any integrator lands any
  # task; files_owned are disjoint, so the lands compose).
  local d; d="$(date +%F)"
  local br="integrate/$d"
  if ! git -C "$PRIMARY" rev-parse -q --verify "refs/heads/$br" >/dev/null; then
    git -C "$PRIMARY" checkout -q -b "$br" "$BASE" || die "could not create $br from $BASE"
    say "wave: created $br from $BASE"
    return 0
  fi
  git -C "$PRIMARY" checkout -q "$br" || die "could not check out $br"
  if git -C "$PRIMARY" merge-base --is-ancestor "refs/heads/$br" "$BASE" 2>/dev/null; then
    git -C "$PRIMARY" merge -q --ff-only "$BASE" >/dev/null || die "could not fast-forward $br to $BASE"
    say "wave: reusing $br (fast-forwarded to $BASE)"
  else
    say "wave: adopting $br as-is — unsealed lands stay, landing continues on top"
  fi
  return 0
}

park() { # park [<why>] — `git stash push --include-untracked` the PRIMARY's dirty tree under a
  # named stash polaris/park-<epoch>-<sid8|pid> (sid8 = first 8 of $CLAUDE_CODE_SESSION_ID; else
  # the parent shell's pid — two CLI calls never share $$, and the shell that ran both IS "this
  # session" when there is no sid): a dirty shared checkout is parked, never asked about, unpark
  # reverses OUR park in one command, and the stashed paths are printed (three-space indent) so
  # whoever's dirt it was can see it went somewhere. Nothing to park → friendly note, rc 0.
  # Stash refused → rc 1 with the tree untouched (the caller falls back to its dirty-tree die).
  local why="${1:-}"
  local epoch; epoch="$(date +%s)"
  local me="${CLAUDE_CODE_SESSION_ID:-}"; me="${me:+${me:0:8}}"; me="${me:-$PPID}"
  local name="polaris/park-$epoch-$me"
  if [ -z "$(git -C "$PRIMARY" status --porcelain 2>/dev/null)" ]; then
    note "nothing to park — the tree is clean"
    return 0
  fi
  git -C "$PRIMARY" stash push -q --include-untracked -m "$name${why:+ — $why}" || return 1
  say "parked as $name — bash ops/polaris unpark returns it"
  { git -C "$PRIMARY" stash show --name-only --include-untracked 2>/dev/null \
    || git -C "$PRIMARY" stash show --name-only 2>/dev/null || true; } | sed 's/^/   /'
  return 0
}

unpark() { # unpark [--any] — pop OUR newest polaris/park-* stash (name suffix = my sid8|pid), the
  # one-command reverse of park. None of ours → says how many parks other sessions left and names
  # --any, rc 0 with nothing popped · --any pops the newest park of anyone (crash recovery,
  # explicit) · nothing parked at all → friendly note, rc 0. A pop conflict preserves the stash
  # and dies honestly with the by-hand remedy.
  local any=0; [ "${1:-}" = "--any" ] && any=1
  local me="${CLAUDE_CODE_SESSION_ID:-}"; me="${me:+${me:0:8}}"; me="${me:-$PPID}"
  local all line n
  all="$(git -C "$PRIMARY" stash list --format='%gd %gs' 2>/dev/null | grep 'polaris/park-' || true)"
  if [ -z "$all" ]; then note "nothing parked"; return 0; fi
  if [ "$any" -eq 1 ]; then
    line="$(printf '%s\n' "$all" | head -1)"
  else
    line="$(printf '%s\n' "$all" | grep -E "polaris/park-[0-9]+-$me( |\$)" | head -1 || true)"
  fi
  if [ -z "$line" ]; then
    n="$(printf '%s\n' "$all" | grep -c .)"
    note "nothing parked by this session — $n park(s) by other sessions exist; bash ops/polaris unpark --any pops the newest of anyone"
    return 0
  fi
  local ref="${line%% *}"
  local what="${line#* }"
  git -C "$PRIMARY" stash pop -q "$ref" \
    || die "unpark failed (conflict?) — the stash is preserved; resolve by hand: git -C \"$PRIMARY\" stash pop $ref"
  say "unparked: restored $what"
  return 0
}

cmd_park() { # polaris park [-m why] — CLI wrapper: park the primary's dirty tree (tracked +
  # untracked) as a named polaris/park-<epoch>-<sid8|pid> stash. Reverse: polaris unpark.
  local why=""
  if [ "${1:-}" = "-m" ]; then why="${2:-}"; fi
  park "$why" || die "park failed — git stash push refused; the tree is untouched"
}

cmd_unpark() { # polaris unpark [--any] — CLI wrapper: restore OUR newest polaris/park-* stash
  # (--any: the newest of anyone).
  unpark "$@"
}

# ---- proof (ops/contracts/review-gate.md § 8.1-8.2): a clean copy of a commit, the tested tree ------
# _clean_copy_dir <label> — prints $PRIMARY/.polaris/clean/<label>, the label folded to [A-Za-z0-9._-]
# (every other char → -). rc 1 + ONE ⛔ line on stderr for a label that folds to nothing, `.` or `..`:
# a copy is always ONE folder of its own under .polaris/clean/, never the folder itself or above it.
_clean_copy_dir() {
  local l="${1:-}"
  l="${l//[!A-Za-z0-9._-]/-}"
  case "$l" in ''|.|..) printf '⛔ %s\n' "clean copy: '${1:-}' is not a usable label" >&2; return 1;; esac
  printf '%s\n' "$PRIMARY/.polaris/clean/$l"
}

# _clean_copy_add <label> <commit> — § 8.1: a detached worktree of exactly <commit> (tracked files only:
# no untracked and no ignored file can reach it) at $PRIMARY/.polaris/clean/<label>; prints that dir.
# A leftover of the same label is dropped first. Same git commands on Git Bash, macOS and Linux; paths
# from $PRIMARY only. Failure → git's error on stderr, nothing left behind, rc 1. The CALLER drops it
# in a trap (EXIT, and INT/TERM/HUP → exit), green or red; a kill -9 leaves it for the next add of the
# same label or `git worktree prune`.
_clean_copy_add() {
  local d errf rc=0
  d="$(_clean_copy_dir "${1:-}")" || return 1
  [ -n "${2:-}" ] || { printf '⛔ %s\n' "clean copy: no commit given" >&2; return 1; }
  _clean_copy_drop "$1" >/dev/null 2>&1
  mkdir -p "$PRIMARY/.polaris/clean" 2>/dev/null || return 1
  errf="$(mktemp 2>/dev/null)" || errf="$PRIMARY/.polaris/clean/.err.$$"
  git -C "$PRIMARY" worktree add --detach --force -q "$d" "$2" >/dev/null 2>"$errf" || rc=$?
  if [ "$rc" -ne 0 ]; then
    cat "$errf" >&2; rm -f "$errf"
    _clean_copy_drop "$1" >/dev/null 2>&1
    return 1
  fi
  rm -f "$errf"
  printf '%s\n' "$d"
}

# _clean_copy_drop <label> — § 8.1: `git worktree remove --force`; on failure rm -rf then
# `git worktree prune`; still there (Windows: a file held open) → the one ⚠ line. rc 0 always: a copy
# that will not go never changes a verdict.
_clean_copy_drop() {
  local d
  d="$(_clean_copy_dir "${1:-}")" || return 0
  if ! git -C "$PRIMARY" worktree remove --force "$d" >/dev/null 2>&1; then
    rm -rf "$d" 2>/dev/null
    git -C "$PRIMARY" worktree prune >/dev/null 2>&1
  fi
  [ -e "$d" ] && printf '⚠ clean copy .polaris/clean/%s could not be removed — git worktree prune clears it next time\n' "${d##*/}"
  return 0
}

# _proof_stamp <scope> <commit> <rc> — § 8.2: appends "<scope> TAB <tree> TAB <commit> TAB <epoch> TAB
# <rc>" to $PRIMARY/.polaris/proof/tested.tsv (local, untracked), the tree and commit resolved from
# <commit>. Silent — the caller prints the `tested:` line. rc 1, nothing written: an empty scope or one
# holding a TAB or newline, a non-numeric rc, a commit that does not resolve.
_proof_stamp() {
  local s="${1:-}" c t r="${3:-}" f="$PRIMARY/.polaris/proof/tested.tsv" nl='
'
  case "$s" in ''|*"	"*|*"$nl"*) return 1;; esac
  case "$r" in ''|*[!0-9]*) return 1;; esac
  c="$(git -C "$PRIMARY" rev-parse -q --verify "${2:-}^{commit}" 2>/dev/null)" || return 1
  t="$(git -C "$PRIMARY" rev-parse -q --verify "$c^{tree}" 2>/dev/null)" || return 1
  mkdir -p "${f%/*}" 2>/dev/null || return 1
  printf '%s\t%s\t%s\t%s\t%s\n' "$s" "$t" "$c" "${EPOCHSECONDS:-$(date +%s)}" "$r" >> "$f"
}

# _proof_tested <scope> — § 8.2: prints the tree of the LAST row of exactly that scope (whole-field
# match, never a prefix) whose rc is 0; rc 1 when there is none. One awk pass, the scope via ENVIRON
# (no -v escape processing).
_proof_tested() {
  local f="$PRIMARY/.polaris/proof/tested.tsv" t
  [ -n "${1:-}" ] && [ -f "$f" ] || return 1
  t="$(_PS="$1" awk -F '\t' 'BEGIN { s = ENVIRON["_PS"] }
    { sub(/\r$/, "") } $1 == s && $5 == "0" && $2 != "" { t = $2 } END { print t }' "$f" 2>/dev/null)"
  [ -n "$t" ] || return 1
  printf '%s\n' "$t"
}
