# POLARIS lib/admin.sh — lifecycle commands sourced by ops/polaris (the lib loader): init-board, the
# v3→v4 upgrade, the version + update channel (version/update + kit refresh), and uninstall.

# ================================================================== commands
cmd_init_board() {
  local d
  for d in backlog ready active review done blocked; do
    mkdir -p "$BOARD/$d"; touch "$BOARD/$d/.gitkeep"
  done
  mkdir -p "$OPS/contracts" "$LOCKS"; touch "$OPS/contracts/.gitkeep"
  grep -q '^\.polaris/$' "$PRIMARY/.gitignore" 2>/dev/null || echo '.polaris/' >> "$PRIMARY/.gitignore"
  # the moved set (ops/contracts/quiet-board.md) is board STATE: ignored on base, committed on
  # refs/heads/polaris/board by board_commit — the branch is created (orphan) by the first one.
  grep -q '^ops/board/$' "$PRIMARY/.gitignore" 2>/dev/null || echo 'ops/board/' >> "$PRIMARY/.gitignore"
  grep -q '^ops/SPRINT\.md$' "$PRIMARY/.gitignore" 2>/dev/null || echo 'ops/SPRINT.md' >> "$PRIMARY/.gitignore"
  [ -f "$EVENTS" ] || : > "$EVENTS"
  if [ ! -f "$RULES" ]; then cat > "$RULES" <<'RUL'
# POLARIS RULES — repo policy as data. TAB-separated: scope<TAB>kind<TAB>pattern<TAB>message
#   scope   files_owned semantics: exact path · dir/ prefix · glob
#   kind    path    = scope is forbidden to write, even inside files_owned (danger zones)
#           content = added lines under scope must not match the ERE pattern (use - for path kind)
#           ask     = same denial as path, UNLESS the claimed task carries a human approval
#                     covering the scope (polaris approve <ID> <scope> -m "why")
# Enforced at write time (Claude Code guard), at verify/handoff (any model), and at audit.
# EVOLVE proposes new lines from kickback/Learned evidence; a human approves; you append one line.
# Converting a rule between path and ask is a HUMAN decision, never an agent's — Invariant 11.
# Examples (delete the leading # to arm):
#.env	path	-	secrets never enter the repo
#migrations/	path	-	schema changes are a human decision (stop-and-ask)
#src/	content	console\.log\(	no stray console.log in src — use the logger
#ops/SURFACES.tsv	path	-	rows come from a task's surface: list via polaris done — edit the task, never this file
RUL
  fi
  # ops/SURFACES.tsv (ops/contracts/test-surfaces.md): the header only, and only when absent —
  # rows arrive from a task's surface: list when `done` lands it. The RULES line above stays
  # commented on purpose: armed in every drill fixture, check_rules would scan (and talk) in every drill.
  surfaces_seed
  grep -q 'EVENTS\.ndjson merge=union' "$PRIMARY/.gitattributes" 2>/dev/null \
    || echo 'ops/board/EVENTS.ndjson merge=union' >> "$PRIMARY/.gitattributes"
  say "board ready at ops/board/ · worktrees in .polaris/wt/ (gitignored) · locks in $LOCKS"
  note "telemetry: ops/board/EVENTS.ndjson (union-merged) · live board: ops/polaris dash"
  note "board history: refs/heads/polaris/board (first board commit creates it) — $BASE stays clean"
}

cmd_upgrade() { # idempotent v3→v4: creates what v4 adds, touches nothing that exists
  cmd_init_board
  # ---- 5.13→5.14 quiet-board migration (ops/contracts/quiet-board.md) — runs ONCE, only when
  # polaris/board is absent AND the moved set is still tracked on base. Seeds the ref (orphan)
  # from the current moved-set state, flips the set tracked→untracked (init_board above appended
  # the .gitignore entries), then ONE final base commit. Re-run = no-op; history never rewritten.
  if ! git -C "$PRIMARY" rev-parse -q --verify "$BOARD_REF" >/dev/null \
     && [ -n "$(git -C "$PRIMARY" ls-files -- ops/board ops/SPRINT.md)" ]; then
    git -C "$PRIMARY" diff --cached --quiet \
      || die "upgrade: staged changes present — the migration writes ONE base commit; commit or unstage first"
    local midx mseed
    midx="$(mktemp)"
    mseed="$(board_ref_commit "chore(board): board moves to polaris/board" "" "$midx")" \
      || { rm -f "$midx"; die "upgrade: could not seed polaris/board from the current board state"; }
    rm -f "$midx"
    git -C "$PRIMARY" update-ref "$BOARD_REF" "$mseed" ""
    git -C "$PRIMARY" rm -r -q --cached --ignore-unmatch ops/board ops/SPRINT.md
    git -C "$PRIMARY" add -- .gitignore
    git -C "$PRIMARY" commit -q -m "chore(board): board moves to polaris/board"
    say "board history migrated → refs/heads/polaris/board (moved set now untracked + ignored on $BASE)"
  fi
  local _kf; _kf="$(kit_file polaris)"; chmod +x "$_kf" 2>/dev/null || true
  _kf="$(kit_file hooks/ownership-guard.sh)"; [ -f "$_kf" ] && chmod +x "$_kf" 2>/dev/null || true
  # This used to recite a hardcoded "New since v4: …" list — written once, never updated, and
  # printed on every 5.x→5.x upgrade, where it was simply false. The changelog URL already lives in
  # ops/VERSION and is always right; point at it instead of maintaining a second copy that rots.
  say "v5 ready — board, tasks and locks untouched; no task frontmatter changes"
  note "this kit: $(ver version 2>/dev/null || echo unknown)   ·   what's new: $(ver changelog 2>/dev/null | grep . || echo '—')"
  note "idempotent from v3 or v4"
  note "commit ops/ + .claude/ + .gitattributes, then: ops/polaris doctor --selftest"

  # `upgrade` and `update` are one letter apart and do unrelated jobs — upgrade migrates a BOARD
  # and downloads nothing. A human who says "upgrade POLARIS" almost always means "get the new
  # version", runs this, sees a wall of green, and walks away still on the old kit. Say so.
  if [ "${POLARIS_FROM_UPDATE:-}" != "1" ]; then
    note "NOTE: upgrade migrated your BOARD. It fetched nothing — if you meant \"get the newer POLARIS\","
    note "      that is:  ops/polaris update"
  fi
}

# ------------------------------------------------------- version + update channel
# Never called from _match/_rules: those fire on EVERY file write via the PreToolUse
# guard, so a network call there would tax every edit in the repo.

ver() { # ver <key> [file] — read "key: value" from ops/VERSION (or another stamp file)
  local f="${2:-$VER}"
  [ -f "$f" ] || return 1
  sed -n "s/^$1: *//p" "$f" | head -1 | sed 's/ *#.*//' | tr -d ' \r'
}

semver_gt() { # semver_gt A B — true when A > B. awk, so no `sort -V` dependency.
  awk -v a="$1" -v b="$2" 'BEGIN{
    na=split(a,x,"."); nb=split(b,y,".")
    for(i=1;i<=3;i++){ xi=(i<=na ? x[i]+0 : 0); yi=(i<=nb ? y[i]+0 : 0)
      if(xi>yi) exit 0; if(xi<yi) exit 1 }
    exit 1 }'
}

update_check_maybe() { # update_check_maybe [force] — notice engine. Throttles the NETWORK to
  # once a day by default; pass "force" (explicit `version`) to bypass the throttle and query the
  # channel THIS run — field report, 5.6.0 bug 2: `version` answered from a same-day cache written
  # BEFORE that day's release and reported "up to date" 3 releases behind. Prints the NOTICE on
  # every run, so an available update cannot be missed. Fails open, always: no curl, no network,
  # private/renamed repo, junk response → silent fallback to the cached value, exit 0.
  local force="${1:-}"
  local cur latest
  cur="$(ver version 2>/dev/null || true)"; [ -n "$cur" ] || return 0
  latest="$(update_latest "$force")"
  [ -n "$latest" ] || return 0
  semver_gt "$latest" "$cur" || return 0
  printf '⬆ POLARIS %s available — you have %s. Apply: ops/polaris update\n' "$latest" "$cur" >&2
  return 0
}

update_latest() { # update_latest [force] — print the newest version on the channel, or nothing.
  # The cache/network half of update_check_maybe, split out (6.3.0, ops/contracts/auto-update.md)
  # so `update --auto` at session start shares the SAME `.polaris/update-cache` and the same
  # once-a-day throttle: one network call per day per repo however many commands ask. "force"
  # (explicit `version`) queries the channel this run. Fails open — no curl, no network, junk
  # response → the cached value, or nothing at all; never a non-zero rc, never a word printed
  # besides the version.
  local force="${1:-}"
  local chan cache today prev latest
  chan="$(ver channel 2>/dev/null || true)"; [ -n "$chan" ] || return 0

  cache="$PRIMARY/.polaris/update-cache"
  today="$(date +%Y-%m-%d)"
  prev="$(ver latest "$cache" 2>/dev/null || true)"

  if [ "$force" = "force" ] || [ "$(ver checked "$cache" 2>/dev/null || true)" != "$today" ]; then
    latest=""
    command -v curl >/dev/null 2>&1 &&
      latest="$(curl -fsS --max-time 5 "$chan" 2>/dev/null | sed -n 's/^version: *//p' | head -1 | tr -d ' \r' || true)"
    case "$latest" in ''|*[!0-9.]*) latest="$prev";; esac   # unreachable or junk → keep what we knew
    mkdir -p "$PRIMARY/.polaris" 2>/dev/null || return 0
    # `epoch:` (smooth.md § 6) is WHEN the channel was asked, so `update --auto` can tell a same-day
    # "up to date" written an hour before a release from one written a minute ago. Readers ignore it.
    { printf 'checked: %s\n' "$today"
      [ -n "$latest" ] && printf 'latest: %s\n' "$latest"
      printf 'epoch: %s\n' "$(date +%s)"
    } > "$cache" 2>/dev/null || return 0
  else
    latest="$prev"
  fi
  [ -n "$latest" ] && printf '%s' "$latest"
  return 0
}

cmd_version() {
  [ -f "$VER" ] || die "ops/VERSION missing — this kit predates versioning; reinstall from a fresh zip"
  local cur commit built latest
  cur="$(ver version)"
  commit="$(ver commit || true)"; built="$(ver built || true)"
  say "POLARIS v$cur  ·  board protocol v$POLARIS_V"
  note "commit:    ${commit:-unknown}"
  note "built:     ${built:-unknown}"
  note "channel:   $(ver channel || echo none)"
  latest="$(ver latest "$PRIMARY/.polaris/update-cache" 2>/dev/null || true)"
  if [ -z "$latest" ]; then
    note "latest:    unknown — no successful check yet (offline, or checked today before the channel existed)"
  elif semver_gt "$latest" "$cur"; then
    note "latest:    $latest  ⬆ UPDATE AVAILABLE — apply: ops/polaris update"
    note "changes:   $(ver changelog || echo '—')"
  else
    note "latest:    $latest — up to date"
  fi
}

kit_zip_version() { # echo the version INSIDE a packed kit · "?" if we cannot tell · rc 1 = not a kit
  # Never trust a download to be what you asked for. `releases/latest` can lag a fresh tag by a
  # minute, and a truncated fetch is still a file. Read the version out of the bytes we actually
  # got, so the "machine refreshed" line states a fact instead of an assumption.
  # `-c pass` proves a REAL interpreter (the Windows Store python3 stub passes `command -v`).
  # The path goes as an ARGUMENT, never inside -c: MSYS translates /c/... → C:/... for argv only.
  local py=""
  python3 -c pass >/dev/null 2>&1 && py=python3 || { python -c pass >/dev/null 2>&1 && py=python; } || true
  [ -n "$py" ] || { printf '?'; return 0; }
  "$py" - "$1" <<'PYEOF'
import sys, zipfile
try:
    z = zipfile.ZipFile(sys.argv[1])
    names = z.namelist()
    if "polaris-v5/ops/polaris" not in names:
        sys.exit(1)                                  # a 404 page, a truncation, someone else's zip
    v = [n for n in names if n.endswith("ops/VERSION")]
    if not v:
        sys.exit(1)
    for line in z.read(v[0]).decode("utf-8", "replace").splitlines():
        if line.startswith("version:"):
            print(line.split(":", 1)[1].strip())
            sys.exit(0)
    sys.exit(1)
except SystemExit:
    raise
except Exception:
    sys.exit(1)
PYEOF
}

refresh_machine_kit() { # keep ~/.claude/skills/polaris-install/ in step with what we just installed
  # An `update` that fixes ONE repo and leaves the machine's cached kit stale is a trap: the cache
  # is what every FUTURE `"install POLARIS"` copies from, so the next project silently gets the old
  # kit — and the version skew is invisible until it bites. (It bit: a repo ended up with a 5.1.0
  # zip in its root while the cache held 5.3.0, and following the skill literally would have
  # downgraded it.) Update the repo, update the machine. Fails OPEN: a machine-cache problem must
  # never fail a repo update that already succeeded.
  local kitsrc="$1" zipurl="$2" dest
  [ -n "${HOME:-}" ] || { note "⚠ no \$HOME — machine cache not refreshed"; return 0; }
  [ -d "$HOME/.claude" ] || return 0     # Claude Code isn't installed here; nothing to cache for
  dest="$HOME/.claude/skills/polaris-install"
  mkdir -p "$dest" 2>/dev/null || { note "⚠ could not create $dest — machine cache not refreshed"; return 0; }

  # The skill text rides along in the tarball we already downloaded — free, no second request.
  # Two places to look, and the order matters. The kit repo self-hosts POLARIS, so its ROOT is an
  # installed instance and the shipping source lives one level down in kit/. Prefer the source; fall
  # back to the root for tarballs cut before that split. (A kit installed before the split runs its
  # OWN copy of this function, which only knows the root path — it finds nothing and skips the copy.
  # That is a soft miss, not a break: the cached zip it pulls from zip: below still carries the
  # skill, and its next update runs this version.)
  for s in "$kitsrc/kit/.claude/skills/polaris-install/SKILL.md" \
           "$kitsrc/.claude/skills/polaris-install/SKILL.md"; do
    [ -f "$s" ] && { cp "$s" "$dest/SKILL.md" 2>/dev/null; break; }
  done

  # The output style and the vendored ADHD skill live on the MACHINE too (ops/contracts/first-run.md
  # § 3): a fresh install arms them beside the installer skill (bootstrap.py arm_machine), and before
  # 6.4.0 nothing else ever did — so on a box that only ever ran `update`, the style and the skill
  # existed only inside repos where the installer had run: no style, no 🎉. Same "update the repo,
  # update the machine" reasoning as the cached kit above; same two-path source order (kit/ first,
  # root fallback); SILENT and fail-open. Two things this never does, pinned: the machine copy of
  # i-have-adhd keeps `disable-model-invocation: true` — the opt-in is a REPO preference (`adhd:` in
  # ops/CONVENTIONS.md, applied by `polaris interview`), never a machine one — and `outputStyle` in
  # ~/.claude/settings.json is never written, because a machine-wide style would restyle every
  # non-POLARIS repo on the box; selection stays per repo.
  for s in "$kitsrc/kit/.claude/output-styles/polaris.md" "$kitsrc/.claude/output-styles/polaris.md"; do
    [ -f "$s" ] || continue
    mkdir -p "$HOME/.claude/output-styles" 2>/dev/null && cp "$s" "$HOME/.claude/output-styles/polaris.md" 2>/dev/null || true
    break
  done
  for s in "$kitsrc/kit/.claude/skills/i-have-adhd" "$kitsrc/.claude/skills/i-have-adhd"; do
    [ -f "$s/SKILL.md" ] || continue
    if mkdir -p "$HOME/.claude/skills/i-have-adhd" 2>/dev/null; then
      for a in SKILL.md LICENSE SOURCE.md; do
        [ -f "$s/$a" ] && cp "$s/$a" "$HOME/.claude/skills/i-have-adhd/$a" 2>/dev/null || true
      done
    fi
    break
  done

  # The keep-awake hook and its presser ride the same tarball, and the MACHINE is where they live:
  # one keep-awake owner per box (ops/contracts/keep-awake.md). `update` refreshes the two FILES, so a
  # box whose hooks are registered runs the new script — the same "update the repo, update the
  # machine" reasoning as the cached kit above. Same two-path source order (kit/ first, root
  # fallback), SILENT and fail-open. It never REGISTERS them: an update is agent-run as often as not,
  # and a hook entry in ~/.claude/settings.json is the owner's grant (shared-kit.md § 11) — the
  # registration is `python polaris-v5.zip --setup`, run in the owner's own terminal.
  local awake="$POLARIS_HOME"
  if mkdir -p "$awake" 2>/dev/null; then
    for a in awake-hook.sh awake-press.ps1; do
      for s in "$kitsrc/kit/ops/hooks/$a" "$kitsrc/ops/hooks/$a"; do
        [ -f "$s" ] && { cp "$s" "$awake/$a" 2>/dev/null; break; }
      done
    done
    [ -f "$awake/awake-hook.sh" ] && chmod +x "$awake/awake-hook.sh" 2>/dev/null || true
  fi

  # The zip cannot be rebuilt here (Git Bash ships no `zip`, and ops/pack.py is never shipped), so
  # fetch the published release — the same pinned URL the installer's own permission rule names.
  [ -n "$zipurl" ] || { note "⚠ no zip: in ops/VERSION — machine cache not refreshed"; return 0; }
  local tmpzip="$dest/polaris-v5.zip.tmp" got want
  if ! curl -fsSL --max-time 60 "$zipurl" -o "$tmpzip" 2>/dev/null; then
    rm -f "$tmpzip" 2>/dev/null
    note "⚠ this repo is updated, but the machine's cached kit could NOT be refreshed (no release zip"
    note "  at the zip: URL yet?). The next \"install POLARIS\" in a new repo would use the OLD kit."
    note "  Fix it once the release is published:  python polaris-v5.zip --claude-skill"
    return 0
  fi

  # Validate BEFORE it becomes the cache. `curl -f` rejects 4xx/5xx, but a TRUNCATED download is
  # still a file — and a corrupt cached kit is worse than a stale one, because every future install
  # on this machine copies from it.
  if ! got="$(kit_zip_version "$tmpzip")"; then
    rm -f "$tmpzip" 2>/dev/null
    note "⚠ what came back from $zipurl is not a valid POLARIS kit — cache left exactly as it was."
    return 0
  fi
  mv -f "$tmpzip" "$dest/polaris-v5.zip"

  want="$(ver version)"
  if [ "$got" = "?" ]; then
    say "machine refreshed from the published release (no python here to read back its version)"
  elif [ "$got" = "$want" ]; then
    say "machine refreshed — every new install on this box now gets $got, offline"
  else
    # Report what we ACTUALLY cached, never what we hoped for. A fresh tag takes a minute to reach
    # releases/latest, so an update run seconds after a release caches the PREVIOUS kit — and
    # claiming otherwise is the exact silent skew this whole feature exists to kill.
    say "machine cache refreshed to $got — the newest PUBLISHED release"
    note "⚠ this repo is on $want, but releases/latest still serves $got (a new release takes a minute"
    note "  to propagate). Until it does, the next repo you install into gets $got, not $want."
    note "  Re-run  ops/polaris update  shortly, or:  python polaris-v5.zip --claude-skill"
  fi

  # Nothing in this function writes Claude Code's own settings.json, in either mode (shared-kit.md
  # § 11): no permission rule, no auto-mode key (gone since 6.22.0 — every update used to arm
  # `defaultMode: auto` and the repo's read-only rules there, an agent granting itself permissions),
  # and since 7.0.0 no hook entry. Granting them is the owner's own step: python polaris-v5.zip --setup.
}

_speed_ev() { # _speed_ev report|plan — the landing and lanes read of `speed` (minutes.md § 5.3, hour.md § 4):
  # ONE awk over EVENTS.ndjson, no per-line forks. Per task: its last `done`; the last `handoff` at or
  # before it; the last `claim` at or before that handoff. A task missing any of the three is not
  # counted. Median = element int((n-1)/2) of the sorted values, zero-based, in whole minutes rounded
  # to nearest. The log is union-merged across branches, so it is never assumed to be in time order.
  # build / built → done: the last 20 by done time. Lanes in use for a task = how many build intervals
  # (its own included) contain the midpoint of its own; buckets 1-4 and 5+ over the last 200 by done
  # time, a bucket counts only with n >= 3; cards per hour = L x 60 / median (5+ counts as 5, a 0-min
  # median as 1), ties go to fewer lanes. report: the human lines. plan: ONE machine line
  # `<build> <wait> <best> <m1> <m2> <m3> <m4> <m5>` (-1 = none), nothing when no task counts.
  [ -f "$EVENTS" ] || return 0
  awk -v mode="${1:-report}" '
    { ts = ""; ev = ""; id = ""
      if (match($0, /"ts":[0-9]+/)) ts = substr($0, RSTART + 5, RLENGTH - 5) + 0
      if (match($0, /"ev":"[^"]*"/)) ev = substr($0, RSTART + 6, RLENGTH - 7)
      if (match($0, /"id":"[^"]*"/)) id = substr($0, RSTART + 6, RLENGTH - 7)
      if (ts == "" || id == "") next
      if (ev == "claim") cl[id] = cl[id] " " ts
      else if (ev == "handoff") ho[id] = ho[id] " " ts
      else if (ev == "done" && (!(id in dn) || ts > dn[id])) dn[id] = ts
    }
    function med(v, m,   i, j, x) {
      for (i = 2; i <= m; i++) { x = v[i]; j = i - 1; while (j > 0 && v[j] > x) { v[j + 1] = v[j]; j-- } v[j + 1] = x }
      return int(v[int((m - 1) / 2) + 1] / 60 + 0.5)
    }
    END {
      n = 0
      for (id in dn) {
        d = dn[id]; h = -1; c = -1
        k = split(ho[id], a, " "); for (i = 1; i <= k; i++) if (a[i] + 0 <= d && a[i] + 0 > h) h = a[i] + 0
        if (h < 0) continue
        k = split(cl[id], a, " "); for (i = 1; i <= k; i++) if (a[i] + 0 <= h && a[i] + 0 > c) c = a[i] + 0
        if (c < 0) continue
        n++; D[n] = d; B[n] = h - c; W[n] = d - h; C[n] = c
      }
      if (n == 0) exit
      for (i = 2; i <= n; i++) {
        x = D[i]; y = B[i]; z = W[i]; u = C[i]; j = i - 1
        while (j > 0 && D[j] > x) { D[j + 1] = D[j]; B[j + 1] = B[j]; W[j + 1] = W[j]; C[j + 1] = C[j]; j-- }
        D[j + 1] = x; B[j + 1] = y; W[j + 1] = z; C[j + 1] = u
      }
      m = 0; for (i = (n > 20 ? n - 19 : 1); i <= n; i++) { m++; b[m] = B[i]; w[m] = W[i] }
      mb = med(b, m); mw = med(w, m)
      for (l = 1; l <= 5; l++) { nb[l] = 0; lm[l] = -1 }
      for (i = (n > 200 ? n - 199 : 1); i <= n; i++) {
        mid = C[i] + B[i] / 2; l = 0
        for (j = 1; j <= n; j++) if (C[j] <= mid && mid <= C[j] + B[j]) l++
        if (l < 1) l = 1
        if (l > 5) l = 5
        nb[l]++; bv[l, nb[l]] = B[i]
      }
      s = ""; best = -1; bc = -1
      for (l = 1; l <= 5; l++) {
        if (nb[l] < 3) continue
        split("", t); for (k = 1; k <= nb[l]; k++) t[k] = bv[l, k]
        lm[l] = med(t, nb[l])
        s = s (s == "" ? "" : " · ") (l == 5 ? "5+" : l) " " (l == 1 ? "lane" : "lanes") " " lm[l] " min (n=" nb[l] ")"
        cph = l * 60 / (lm[l] < 1 ? 1 : lm[l])
        if (cph > bc) { bc = cph; best = l }
      }
      if (mode == "plan") { printf "%d %d %d %d %d %d %d %d\n", mb, mw, best, lm[1], lm[2], lm[3], lm[4], lm[5]; exit }
      printf "build: median %d min\n", mb
      printf "built → done: median %d min\n", mw
      if (best > 0) {
        printf "build by lanes: %s\n", s
        printf "lanes: %d — the most cards per hour here (%.1f an hour)\n", best, bc
      }
    }' "$EVENTS" 2>/dev/null || true
}

_speed_plan() { # _speed_plan <slug> [<draft.md>…] — hour.md § 5: the price of a plan. Read-only, no git walk.
  # Cards = board tasks carrying `plan: <slug>` in backlog/ ready/ active/ review/ blocked/ (never done/)
  # plus every draft named, whatever its plan (its `id:` resolves depends_on between drafts). ONE awk
  # over their frontmatter, after _speed_ev's one over EVENTS.
  local slug="${1:-}" f col ev tm nf
  [ -n "$slug" ] || { printf 'usage: polaris speed --plan <slug> [<draft.md>…]\n' >&2; return 1; }
  shift
  for f in "$@"; do [ -f "$f" ] || { printf 'speed --plan: %s: no such draft\n' "$f" >&2; return 1; }; done
  ev="$(_speed_ev plan)"
  tm="$(cfg target_minutes 60)"
  case "$tm" in ''|*[!0-9]*) tm=60;; esac
  # Board files first, then the operand `draft=1`, then the drafts: awk applies it between files.
  # No file at all would leave awk reading stdin, so that case answers before awk runs.
  nf=$#; set -- draft=1 "$@"
  for col in blocked review active ready backlog; do
    for f in "$BOARD/$col"/*.md; do [ -f "$f" ] && { set -- "$f" "$@"; nf=$((nf+1)); }; done
  done
  [ "$nf" -gt 0 ] || { printf 'speed --plan %s: no cards carry plan: %s\n' "$slug" "$slug"; return 1; }
  # the release checks (smooth.md § 7, v1.2): one whole suite per wave check before the last wave, plus
  # the finish, priced from the last whole suite on record; nothing on record → no release-checks lines
  local ss=""
  [ -f "$PRIMARY/.polaris/last-suite-seconds" ] && ss="$(cut -d' ' -f1 < "$PRIMARY/.polaris/last-suite-seconds" 2>/dev/null | tr -d ' \r')"
  case "$ss" in ''|*[!0-9]*) ss=0;; esac
  awk -v slug="$slug" -v ev="$ev" -v M="$tm" -v q="'" -v SS="$ss" '
    function val(s,   c) {
      sub(/[ \t]#.*$/, "", s); sub(/^[ \t]*/, "", s); sub(/[ \t\r]*$/, "", s)
      c = substr(s, 1, 1)
      if (length(s) > 1 && (c == "\"" || c == q) && substr(s, length(s), 1) == c) s = substr(s, 2, length(s) - 2)
      return s
    }
    function adddeps(s,   k, i, p) {
      s = val(s); if (s ~ /^\[.*\]$/) s = substr(s, 2, length(s) - 2)
      gsub(/,/, " ", s); k = split(s, p, " ")
      for (i = 1; i <= k; i++) if (p[i] != "") cdeps = cdeps " " p[i]
    }
    function flush(   u) {   # (a dummy local keeps the API index from reading an awk helper as a shell fn)
      if (!open_) return
      if (cdraft || cplan == slug) {
        nc++; dep[nc] = cdeps; pts[nc] = cpts
        if (cid != "" && !(cid in at)) at[cid] = nc
      }
      open_ = 0
    }
    function wdepth(i,   k, p, j, d, x) {   # the WEIGHTED chain: (card build + land) summed along depends_on
      if (i in wmemo) return wmemo[i]
      if (i in wseen) return 0
      wseen[i] = 1; d = 0
      k = split(dep[i], p, " ")
      for (j = 1; j <= k; j++) if (p[j] in at) { x = wdepth(at[p[j]]); if (x > d) d = x }
      wmemo[i] = d + bm[i] + Dl
      return wmemo[i]
    }
    function fmt(m,   x) { if (m < 90) return m " min"; x = int(m / 6 + 0.5); return int(x / 10) "." (x % 10) " h" }
    function depth(i,   k, p, j, d, x) {   # longest depends_on chain from card i, inside the set
      if (i in memo) return memo[i]
      if (i in seen) return 0               # a cycle adds nothing; drift reports cycles
      seen[i] = 1; d = 0
      k = split(dep[i], p, " ")
      for (j = 1; j <= k; j++) if (p[j] in at) { x = depth(at[p[j]]); if (x > d) d = x }
      memo[i] = d + 1
      return d + 1
    }
    FNR == 1 { flush(); open_ = 1; cdraft = draft + 0; cid = ""; cplan = ""; cdeps = ""; cpts = 0; fs = 0; inl = 0 }
    /^---[\r]?$/ { fs++; inl = 0; next }
    fs != 1 { next }
    inl && /^[ \t]+-/ { s = $0; sub(/^[ \t]+-[ \t]*/, "", s); adddeps(s); next }
    { inl = 0 }
    /^id:/ { cid = val(substr($0, 4)); next }
    /^plan:/ { cplan = val(substr($0, 6)); next }
    /^points:/ { cpts = val(substr($0, 8)) + 0; next }
    /^depends_on:/ { inl = 1; adddeps(substr($0, 12)); next }
    END {
      flush()
      if (nc == 0) { printf "speed --plan %s: no cards carry plan: %s\n", slug, slug; exit 1 }
      W = 0; for (i = 1; i <= nc; i++) { x = depth(i); if (x > W) W = x }
      ne = split(ev, e, " ")
      L = (ne >= 8 && e[3] + 0 > 0) ? e[3] + 0 : (nc < 5 ? nc : 5)
      if (L > nc) L = nc
      if (ne >= 8 && e[3 + L] + 0 >= 0) { B = e[3 + L] + 0; src = "this project" q "s medians at " L " lanes" }
      else if (ne >= 8) { B = e[1] + 0; src = "this project" q "s medians" }
      else { B = 30; src = "no history here yet — kit defaults" }
      Dl = (ne >= 8) ? e[2] + 0 : 15
      # a chain card (smooth.md § 7) builds from its points: B up to 5, then B x (1 + (points - 5) / 8)
      kc = 0; bp = 0; bc = 0
      for (i = 1; i <= nc; i++) {
        bm[i] = (pts[i] <= 5) ? B : int(B * (1 + (pts[i] - 5) / 8) + 0.5)
        if (pts[i] > 5) { kc++; if (pts[i] > bp) { bp = pts[i]; bc = bm[i] } }
      }
      P = 0; for (i = 1; i <= nc; i++) { x = wdepth(i); if (x > P) P = x }
      mins = int((nc + L - 1) / L) * (B + Dl); if (P > mins) mins = P
      T = fmt(mins)
      printf "plan %s: %d cards · %d waves on the critical path · %d lanes\n", slug, nc, W, L
      printf "each card: about %d min to build + %d min to land (%s)\n", B, Dl, src
      if (kc > 0) printf "chain cards: %d priced from their points (largest: %d points, about %d min to build)\n", kc, bp, bc
      printf "projected: about %s (target %d min)\n", T, M
      if (SS + 0 > 0) {
        s = int(SS / 60 + 0.5); if (s < 1) s = 1
        w = (W < 1) ? 1 : W; r = w * s   # v1.2: the last wave leaves its whole test: to finish
        if (w >= 2) printf "release checks: about %d min more — %d wave check(s) and the finish check at about %d min each (the last whole suite)\n", r, w - 1, s
        else printf "release checks: about %d min more — the finish check (the last whole suite)\n", s
        printf "with the release checks: about %s\n", fmt(mins + r)
      }
      if (mins > M) print "over the target — re-cut once: merge each chain into one card with steps:, fold riders into the card that causes them; still over, it runs as one release and this projection is shown before approval"
    }' "$@" || return $?
  while [ "$1" != draft=1 ]; do shift; done; shift   # what is left are the drafts, in the order given
  _speed_card_map "$slug" "$@"
}

_speed_card_map() { # _speed_card_map <slug> [<draft.md>…] — faster-lanes.md § 1: the card map and the
  # longest chain, printed after speed --plan's own lines. Read-only. ONE awk reads every open board card
  # (backlog ready active review blocked) and every draft: the plan's cards (board by ID, LC_ALL=C, then
  # the drafts as given) sort first, the other open cards after them, so a dependency resolves by an
  # exact ID match. Marks come from pat_overlap over the two cards' files_owned; the chain is one awk.
  local slug="$1" us col f n=0 np=0 i j k a b g key l pl pt d o line ent where mark seen q nodes
  shift
  us="$(printf '\037')"
  set -- draft=1 "$@"
  for col in blocked review active ready backlog; do
    for f in "$BOARD/$col"/*.md; do [ -f "$f" ] && set -- "$f" "$@"; done
  done
  local -a L PL PT D O DS OA OB
  while IFS="$us" read -r g key l pl pt d o; do
    [ -n "$g" ] || continue
    L[n]="$l"; PL[n]="$pl"; PT[n]="$pt"; D[n]="$d"; O[n]="$o"
    [ "$g" = 3 ] || np=$((n + 1))
    n=$((n + 1))
  done <<EOF
$(awk -v slug="$slug" -v q="'" -v US="$us" '
    function val(s,   c) {
      sub(/[ \t]#.*$/, "", s); sub(/^[ \t]*/, "", s); sub(/[ \t\r]*$/, "", s)
      c = substr(s, 1, 1)
      if (length(s) > 1 && (c == "\"" || c == q) && substr(s, length(s), 1) == c) s = substr(s, 2, length(s) - 2)
      return s
    }
    function additem(s) { s = val(s); if (s == "") return; if (lk == "d") cd = cd (cd == "" ? "" : " ") s; else co = co (co == "" ? "" : " ") s }
    function addlist(s,   k, i, p) {
      sub(/[ \t]#.*$/, "", s); sub(/^[ \t]*/, "", s); sub(/[ \t\r]*$/, "", s)
      if (s ~ /^\[.*\]$/) { s = substr(s, 2, length(s) - 2); k = split(s, p, ","); for (i = 1; i <= k; i++) additem(p[i]) }
      else additem(s)
    }
    function flush(   b, lab, g, key) {
      if (!open_) return
      open_ = 0
      b = cfile; sub(/.*\//, "", b)
      lab = cid
      if (cdraft) { if (lab == "" || lab == "XXX-000") lab = b; g = 2; key = sprintf("%06d", ++nd) }
      else { if (lab == "") { lab = b; sub(/\.md$/, "", lab) }; g = (cplan == slug) ? 1 : 3; key = lab }
      printf "%s%s%s%s%s%s%s%s%s%s%s%s%s\n", g, US, key, US, lab, US, cplan, US, (cpts == "" ? "?" : cpts), US, cd, US, co
    }
    FNR == 1 { flush(); open_ = 1; cfile = FILENAME; cdraft = draft + 0; cid = ""; cplan = ""; cpts = ""; cd = ""; co = ""; fs = 0; lk = "" }
    /^---[\r]?$/ { fs++; lk = ""; next }
    fs != 1 { next }
    lk != "" && /^[ \t]*-[ \t]/ { s = $0; sub(/^[ \t]*-[ \t]*/, "", s); additem(s); next }
    /^[A-Za-z_]/ { lk = "" }
    /^id:/ { cid = val(substr($0, 4)); next }
    /^plan:/ { cplan = val(substr($0, 6)); next }
    /^points:/ { cpts = val(substr($0, 8)); next }
    /^depends_on:/ { lk = "d"; addlist(substr($0, 12)); next }
    /^files_owned:/ { lk = "o"; addlist(substr($0, 13)); next }
    END { flush() }' "$@" | LC_ALL=C sort -t "$us" -k1,1 -k2,2)
EOF
  [ "$np" -gt 0 ] || return 0
  printf 'card map:\n'
  for ((i = 0; i < np; i++)); do
    line="  ${L[i]} · ${PT[i]} pts · "
    if [ -z "${D[i]}" ]; then printf '%s\n' "${line}starts at once"; continue; fi
    line="${line}after "; ent=""
    read -r -a DS <<< "${D[i]}"
    for d in "${DS[@]}"; do
      [ -n "$ent" ] && ent="$ent, "
      j=-1
      for ((k = 0; k < n; k++)); do [ "${L[k]}" = "$d" ] && { j=$k; break; }; done
      if [ "$j" -ge 0 ] && [ "$j" -lt "$np" ]; then where=""; o="${O[j]}"
      elif [ "$j" -ge 0 ]; then where=", plan ${PL[j]:-none}"; o="${O[j]}"
      elif [ -f "$BOARD/done/$d.md" ]; then where=", done"; o="$(fm_list files_owned "$BOARD/done/$d.md" 2>/dev/null | tr '\n' ' ' || true)"
      else ent="$ent$d (not found)"; continue; fi
      mark=contract-only
      read -r -a OA <<< "${O[i]}"; read -r -a OB <<< "$o"
      for a in ${OA[@]+"${OA[@]}"}; do
        for b in ${OB[@]+"${OB[@]}"}; do pat_overlap "$a" "$b" && { mark=same-files; break 2; }; done
      done
      ent="$ent$d ($mark$where)"
    done
    printf '%s\n' "$line$ent"
  done
  # the chain's nodes: this plan's cards and every open card they reach through depends_on, transitively
  seen=" "; q=""
  for ((i = 0; i < np; i++)); do seen="$seen$i "; q="$q $i"; done
  nodes=""
  set -- $q
  while [ $# -gt 0 ]; do
    i="$1"; shift
    DS=(); [ -n "${D[i]}" ] && read -r -a DS <<< "${D[i]}"
    ent=""
    for d in ${DS[@]+"${DS[@]}"}; do
      j=-1
      for ((k = 0; k < n; k++)); do [ "${L[k]}" = "$d" ] && { j=$k; break; }; done
      [ "$j" -ge 0 ] || continue
      ent="$ent $j"
      case "$seen" in *" $j "*) ;; *) seen="$seen$j "; set -- "$@" "$j";; esac
    done
    nodes="$nodes$i$us${L[i]}$us${ent# }"$'\n'
  done
  printf '%s' "$nodes" | awk -F "$us" '
    { lab[$1] = $2; dl[$1] = $3; ids[++m] = $1 }
    function reach(x, t,   k, p, z) {   # can x reach t through depends_on? (vis: stamped per start)
      if (vis[x] == st) return 0
      vis[x] = st
      k = split(dl[x], p, " ")
      for (z = 1; z <= k; z++) { if (p[z] == t) return 1; if ((p[z] in lab) && reach(p[z], t)) return 1 }
      return 0
    }
    function less(a, b,   na, nb, pa, pb, z) {   # card by card, LC_ALL=C (equal lengths here)
      na = split(a, pa, SUBSEP); nb = split(b, pb, SUBSEP)
      for (z = 1; z <= na && z <= nb; z++) if (pa[z] != pb[z]) return pa[z] < pb[z]
      return na < nb
    }
    function best(x,   k, p, z, y, bl, bp) {   # the longest path ending at x, the ID-first one on a tie
      if (x in blen) return blen[x]
      bl = 0; bp = ""
      k = split(dl[x], p, " ")
      for (z = 1; z <= k; z++) {
        y = p[z]
        if (!(y in lab) || (y in cyc)) continue
        if (best(y) > bl || (best(y) == bl && less(bpath[y], bp))) { bl = best(y); bp = bpath[y] }
      }
      blen[x] = bl + 1; bpath[x] = (bp == "" ? lab[x] : bp SUBSEP lab[x])
      return blen[x]
    }
    END {
      for (i = 1; i <= m; i++) { st++; if (reach(ids[i], ids[i])) cyc[ids[i]] = 1 }
      W = 0; P = ""
      for (i = 1; i <= m; i++) {
        x = ids[i]; if (x in cyc) continue
        if (best(x) > W || (best(x) == W && less(bpath[x], P))) { W = best(x); P = bpath[x] }
      }
      if (W == 0) exit
      gsub(SUBSEP, " → ", P)
      printf "longest chain: %s (%d card%s)\n", P, W, (W == 1 ? "" : "s")
    }'
}

_speed_session() { # speed --session [<title words | path>] — read-only (arc-speed.md § 2): runs the kit's
  # session_speed.py with an --expect file of each card claimed in the last 7 days and the model
  # `route` names for it (a card route cannot resolve is skipped). Its stdout and rc pass through.
  local PY="" tmp ids id m rc=0 since
  python3 -c pass >/dev/null 2>&1 && PY=python3 || { python -c pass >/dev/null 2>&1 && PY=python; } || true
  [ -n "$PY" ] || { printf 'speed --session needs python3 (or python) on PATH\n' >&2; return 1; }
  tmp="$(mktemp)"
  since=$(( $(date +%s) - 7 * 86400 ))
  ids=""
  [ -f "$EVENTS" ] && ids="$(awk -v since="$since" '
    { ts = ""; ev = ""; id = ""
      if (match($0, /"ts":[0-9]+/)) ts = substr($0, RSTART + 5, RLENGTH - 5) + 0
      if (match($0, /"ev":"[^"]*"/)) ev = substr($0, RSTART + 6, RLENGTH - 7)
      if (match($0, /"id":"[^"]*"/)) id = substr($0, RSTART + 6, RLENGTH - 7)
      if (ev == "claim" && id != "" && ts >= since && !seen[id]++) print id }' "$EVENTS" 2>/dev/null || true)"
  for id in $ids; do
    m="$( (cmd_route "$id") 2>/dev/null | sed -n 's/^ *model: *//p' | sed -n 1p || true)"
    [ -n "$m" ] && printf '%s\t%s\n' "$id" "$m" >> "$tmp"
  done
  "$PY" "$(kit_file session_speed.py)" --expect "$tmp" "$@" || rc=$?
  rm -f "$tmp"
  return "$rc"
}

_speed_plan_waits() { # arc-speed.md § 6: one line per plan slug whose live (ready/active/review) cards
  # plan_covers holds back for "risk: high" or "needs:" — the one command that clears them. Read-only.
  local tf r slug out=""
  for tf in "$BOARD/ready/"*.md "$BOARD/active/"*.md "$BOARD/review/"*.md; do
    [ -f "$tf" ] || continue
    r="$(plan_covers "$tf" 2>/dev/null || true)"
    case "$r" in "risk: high"*|"needs:"*) ;; *) continue;; esac
    slug="$(fm_get plan "$tf" 2>/dev/null || true)"
    [ -n "$slug" ] || continue
    out="$out$slug
"
  done
  [ -n "$out" ] || return 0
  printf '%s' "$out" | awk 'NF { if (!($0 in n)) o[++k] = $0; n[$0]++ }
    END { for (i = 1; i <= k; i++) printf "   → %d card(s) wait for a plan yes: bash ops/polaris approve --plan %s\n", n[o[i]], o[i] }'
}

cmd_speed() { # speed — read-only (one-yes.md § 6 + fix wave 2): how the last 30 changes would be tested, from the
  # repo's own history. ONE git call lists every commit's paths; none/look are decided in-process with the
  # SAME test_skip/test_look lists as depth_for (_depth_globs, core.sh); only commits that fall through ask
  # cmd_depth --commit (the expensive one), newest first, under a time budget — and a `ui` answer counts
  # as skipping the test run, as none/look do (walk-away § 6). Writes nothing, runs no suite, never edits
  # config. rc 0 always. `speed --plan <slug> [<draft.md>…]` prices a plan instead (hour.md § 5).
  [ "${1:-}" = --plan ] && { shift; _speed_plan "$@"; return; }
  [ "${1:-}" = --session ] && { shift; _speed_session "$@"; return; }
  local budget="${POLARIS_SPEED_BUDGET:-20}" start="$SECONDS" stopped=0 nm=0 hdr
  local raw p cur="" sha n=0 a=0 b=0 c=0 d s="" t="" line v skip_raw look_raw k i ns=0 allskip allskl nf
  local -a SH PA
  case "$budget" in ''|*[!0-9]*) budget=20;; esac
  raw="$(git -C "$PRIMARY" log --name-only --format=%x01%h -n 30 "$BASE" 2>/dev/null || git -C "$PRIMARY" log --name-only --format=%x01%h -n 30 HEAD 2>/dev/null || true)"
  [ -n "$raw" ] || { printf 'speed: no history yet\n'; return 0; }
  while IFS= read -r p || [ -n "$p" ]; do
    case "$p" in
      $'\001'*) SH[ns]="${p#$'\001'}"; PA[ns]=""; ns=$((ns+1));;
      '') ;;
      *) [ "$ns" -gt 0 ] && { k=$((ns-1)); PA[k]="${PA[k]}${PA[k]:+
}$p"; };;
    esac
  done <<EOF2
$raw
EOF2
  skip_raw="$(_depth_globs skip)"
  look_raw="$(_depth_globs look)"
  # The lists are word-split below, so no glob in them may expand against the cwd: set -f for the loop,
  # and cmd_depth runs in its own subshell with globbing back on.
  case $- in *f*) nf=1;; *) nf=0; set -f;; esac
  i=0
  while [ "$i" -lt "$ns" ]; do
    sha="${SH[i]}"; cur="${PA[i]}"; i=$((i+1))
    [ -n "$cur" ] || continue
    allskip=1; allskl=1
    while IFS= read -r p; do
      [ -n "$p" ] || continue
      if [ -n "$skip_raw" ] && owned_match "$p" $skip_raw; then continue; fi
      allskip=0
      if [ -n "$look_raw" ] && owned_match "$p" $look_raw; then continue; fi
      allskl=0; break
    done <<EOF3
$cur
EOF3
    if [ "$allskl" -eq 1 ]; then
      a=$((a+1)); n=$((n+1)); continue
    fi
    if [ "$stopped" -eq 0 ] && [ $((SECONDS - start)) -ge "$budget" ]; then stopped=1; fi
    if [ "$stopped" -eq 1 ]; then nm=$((nm+1)); continue; fi
    [ -n "${POLARIS_SPEED_TEST_SLEEP:-}" ] && sleep "$POLARIS_SPEED_TEST_SLEEP"
    d="$( [ "$nf" -eq 1 ] || set +f; cmd_depth --commit "$sha" 2>/dev/null | sed -n 1p || true)"
    case "$d" in
      none|look|ui) a=$((a+1));;
      scoped)       b=$((b+1));;
      full)         c=$((c+1));;
      *)            continue;;
    esac
    n=$((n+1))
  done
  [ "$nf" -eq 1 ] || set +f
  [ "$n" -gt 0 ] || [ "$nm" -gt 0 ] || { printf 'speed: no history yet\n'; return 0; }
  if [ -f "$PRIMARY/.polaris/last-suite-seconds" ]; then
    s="$(cut -d' ' -f1 < "$PRIMARY/.polaris/last-suite-seconds" 2>/dev/null || true)"
    case "$s" in
      ''|*[!0-9]*) s="";;
      *) if [ "$s" -lt 60 ]; then t="${s}s"; else t="$(( (s + 30) / 60 ))m"; fi;;
    esac
  fi
  hdr="Of your last $n changes"
  [ "$stopped" -eq 1 ] && hdr="$hdr (stopped early at the time limit)"
  line="$hdr: $a would skip the test run, $b run only related tests, $c run everything."
  [ "$stopped" -eq 1 ] && line="$line $nm not checked."
  [ -n "$t" ] && line="$line Your last full run took $t."
  printf '%s
' "$line"
  # Landing time (minutes.md § 5.3) and lanes in use (hour.md § 4): _speed_ev, ONE awk over EVENTS.
  _speed_ev report
  [ "$(cfg drain "")" = queue ] && printf '   → one change lands at a time, in a queue: set drain: plan in ops/CONVENTIONS.md
'
  # arc-speed.md § 6: the exact one-line fix, then one line per plan whose risk-high / needs cards wait
  # on `approve --plan` (plan_covers is only asked, never changed).
  if [ "$(cfg autonomy trusted)" = standard ]; then
    printf '   → every merge waits for your yes, because autonomy: standard. The fix is one line: add  autonomy: trusted  to ops/CONVENTIONS.md (risk: high and RULES.tsv stay on)
'
  else
    _speed_plan_waits
  fi
  [ "$(cfg plan_gate "")" = confirm ] && printf '   → every plan waits for a confirm: set plan_gate: auto in ops/CONVENTIONS.md
'
  v="$(cfg integration "")"
  if [ "$v" = paranoid ] && [ -n "$s" ] && [ "$s" -gt 120 ]; then
    printf '   → each landing re-checks on its own (your full run is over 2 minutes): set integration: batch in ops/CONVENTIONS.md
'
  fi
  return 0
}

cmd_update() { # update [--repo-only] · update --auto [--say] [--repo-only] [--major] · update --all [--repo-only] [--major]
  # The explicit form reuses install.sh's live-board path: kit code is refreshed; board, RULES,
  # CONVENTIONS, MAP and SPRINT are never touched. `--auto` is the SessionStart path (6.3.0,
  # ops/contracts/auto-update.md): applies a minor/patch update by itself when the board is quiet,
  # stays silent otherwise, never parks. `--all` walks the machine registry and runs THIS kit's
  # `--auto` inside every installed repo (6.5.0, auto-update.md v2). `--major` is the human's
  # recorded yes to a MAJOR bump — it rides `--all` or `--auto` only, and the SessionStart hook never
  # passes it. `update` = fetch a newer KIT from the channel.  `upgrade` = migrate an OLD BOARD to
  # v5. One letter apart and unrelated; update runs upgrade at the end, never the reverse.
  local auto=0 say_=0 all=0 repo_only=0 major=0 a
  for a in "$@"; do
    case "$a" in
      --auto)      auto=1;;
      --say)       say_=1;;
      --all)       all=1;;
      --repo-only) repo_only=1;;
      --major)     major=1;;
      *) die "update: unknown flag ${a} (only --auto, --say, --all, --repo-only, --major)";;
    esac
  done

  # MACHINE MODE (POLARIS_LAUNCHER set — ops/contracts/shared-kit.md § 3, § 5; auto-update.md v6):
  # `update` and `update --auto` are machine operations — the store gets the next kit, checked
  # against the channel's zip_sha256, and every joined project moves when all are quiet. This
  # project's tree is never touched: no re-exec (nothing overwrites the running kit, which stays in
  # the store beside the new one), no park, no install.sh, no commit, no settings write.
  # `--repo-only` has no meaning here and is ignored. `--all` stays the vendored registry walk, so
  # the launcher mark is dropped before it and the walk's children run as vendored kits.
  if [ -n "${POLARIS_LAUNCHER:-}" ]; then
    if [ "$all" = 1 ]; then
      unset POLARIS_LAUNCHER
    else
      [ "$auto" = 1 ] || [ "$say_" = 0 ] || die "update: --say belongs to --auto (update --auto --say)"
      _store_update "$auto" "$say_" "$major" || return $?
      return 0
    fi
  fi

  # Self-hosting repo (kit/ops/pack.py is the tell — ops/contracts/self-hosting.md): ops/ here
  # is an INSTALLATION and main's tarball serves that same installation, so update would install
  # ops/ over itself — a no-op that prints success and ships nothing from kit/. Refuse before
  # the re-exec below, so we never pay for a temp copy we immediately throw away. Under `--auto`
  # this is the algorithm's step 1: a silent rc 0 — a hook must never nag the kit's own repo.
  # `--all` passes: the walk judges each registry entry itself (this repo comes out "skipped").
  if [ "$all" = 0 ] && [ -f "$PRIMARY/kit/ops/pack.py" ]; then
    if [ "$auto" = 1 ]; then
      [ "$say_" = 1 ] && printf 'skipped: self-hosting\n'
      return 0
    fi
    note "this repo BUILDS POLARIS: ops/ is its installation, and the update tarball serves that same ops/."
    note "update here would install ops/ over itself and bring across nothing you wrote in kit/."
    die "self-hosting repo — the command you want is:  python kit/ops/pack.py --dogfood  (installs the published release)"
  fi

  # Re-exec from a copy FIRST — the same guard cmd_uninstall uses, and for the same reason.
  # install.sh is about to OVERWRITE ops/polaris: the very file bash is still reading. Bash reads a
  # script lazily, in chunks, by BYTE OFFSET — so a script replaced mid-run resumes at the old
  # offset inside the new bytes and executes garbage ("syntax error near unexpected token"), or
  # worse, half a command. This was latent from the day `update` was written; it only ever
  # survived because the old and new files happened to line up. It stopped lining up.
  # Every form, `--all` included: the walk may reach this very repo.
  # The copy is removed when it exits (T-176): a bare `exec` left every one behind — 82 of them,
  # ~90 MB of %TEMP%, one per session start. The exec'd `bash -c` holds no script file open, runs
  # the copy as its child, deletes the directory once that child has exited (Windows will not
  # delete a script bash still holds) and exits with the copy's own rc.
  if [ "${POLARIS_UPDATE_REEXEC:-}" != "1" ]; then
    local tmp; tmp="$(mktemp -d)"
    cp "$SELF" "$tmp/polaris"
    # the copy runs its own lib loader — carry lib/ beside it or it refuses at startup
    cp -R "${SELF%/*}/lib" "$tmp/lib"
    # shellcheck disable=SC2016
    POLARIS_UPDATE_REEXEC=1 exec bash -c 'd="$1"; shift; rc=0; bash "$d/polaris" update "$@" || rc=$?; rm -rf "$d"; exit "$rc"' polaris-update "$tmp" "$@"
  fi

  if [ "$all" = 1 ]; then
    [ "$auto" = 0 ] && [ "$say_" = 0 ] || die "update: --all combines with --repo-only and --major only"
    cmd_update_all "$repo_only" "$major"
    return 0
  fi
  if [ "$auto" = 1 ]; then
    cmd_update_auto "$say_" "$repo_only" "$major"
    return 0
  fi
  [ "$say_" = 0 ] || die "update: --say belongs to --auto (update --auto --say)"
  [ "$major" = 0 ] || die "update: --major belongs to --all or --auto"

  [ -f "$VER" ] || die "ops/VERSION missing — this kit predates versioning; reinstall from a fresh zip"
  command -v curl >/dev/null 2>&1 || die "update needs curl on PATH"
  command -v tar  >/dev/null 2>&1 || die "update needs tar on PATH"
  local tarball repo cur sha T K pending h
  local parked=0
  tarball="$(ver tarball || true)"; [ -n "$tarball" ] || die "no tarball: in ops/VERSION"
  repo="$(ver repo || true)"; cur="$(ver version)"

  # THE SELF-COMMIT'S PRECONDITIONS (minutes.md § 5.1), read once, BEFORE anything is touched. One
  # project was left with 64 uncommitted files by updates nobody committed; the commit at the end is
  # only safe when HEAD is on $BASE, nothing is half-done, nothing was staged, and the project does
  # not land through pull requests. The FIRST false condition is kept as the reason the closing note
  # gives. The status read here doubles as the dirt test below and as the fence the commit stages
  # inside: a path dirty before the update is never the update's to commit.
  local sc_pre sc_why="" sc_gd sc_new sc_k
  sc_pre="$(git -C "$PRIMARY" -c core.quotePath=false status --porcelain 2>/dev/null || true)"
  # The kit's own pending update (smooth.md § 6): files an earlier uncommitted update wrote, still
  # byte for byte what it wrote, are not anybody's edits — they neither park nor fence the commit.
  [ -n "$sc_pre" ] && [ -s "$PRIMARY/.polaris/kit-pending" ] && sc_pre="$(printf '%s\n' "$sc_pre" | _kit_pending_drop)"
  sc_gd="$(git -C "$PRIMARY" rev-parse --absolute-git-dir 2>/dev/null || true)"
  if [ "$(git -C "$PRIMARY" symbolic-ref -q --short HEAD 2>/dev/null || true)" != "$BASE" ]; then
    sc_why="not on $BASE"
  elif [ -z "$sc_gd" ] || [ -e "$sc_gd/MERGE_HEAD" ] || [ -d "$sc_gd/rebase-merge" ] || [ -d "$sc_gd/rebase-apply" ] \
       || [ -e "$sc_gd/CHERRY_PICK_HEAD" ] || [ -e "$sc_gd/REVERT_HEAD" ]; then
    sc_why="a merge or rebase is in progress"
  elif ! git -C "$PRIMARY" diff --cached --quiet 2>/dev/null; then
    sc_why="something was already staged"
  elif [ "$(cfg publish direct)" = pr ]; then
    sc_why="publish: pr — the change goes through a pull request"
  fi

  if [ -n "$sc_pre" ]; then
    if [ ! -f "$PRIMARY/ops/CONVENTIONS.md" ]; then
      # Never-configured repo: no board to protect, and the dirt is usually the human's own
      # work plus the uncommitted install itself. Don't send the agent stash-wrangling —
      # the sanctioned path is the idempotent installer (kit code only, their changes untouched).
      note "this repo was never configured (no ops/CONVENTIONS.md), so there is no board at risk here."
      note "skip the stash: re-run the cached installer instead — idempotent, refreshes kit code only:"
      note "  python ~/.claude/skills/polaris-install/polaris-v5.zip"
      die "worktree is dirty — use the installer above (then run setup), or commit/stash and re-run update"
    fi
    if printf '%s\n' "$sc_pre" | update_dirt_overlaps_kit; then
      # Configured repo (ops/contracts/shared-checkout.md): N chats share this one checkout, so
      # "commit or stash first" hands whoever happened to run update a decision about work that is
      # very likely somebody else's — the exact git question this contract exists to stop asking.
      # Park it: named, listed by status, reversible in one command, and the update still lands as
      # the reviewable diff that die was protecting. Only a stash that genuinely REFUSES falls back
      # to the old die, and park guarantees the tree is untouched when it does.
      # The `why` rides the stash NAME, which `status` prints in full on one line — so it is kept
      # short on purpose. The reasoning belongs in this comment, not in every future status read.
      park "dirty tree at update" \
        || die "worktree is dirty — commit or stash first, so the update lands as a reviewable diff"
      parked=1
    else
      # Dirt that touches nothing install.sh overwrites (6.3.0, auto-update.md § dirt rule) is the
      # human's own app work. The field report: a repo with app-only dirt died on "commit or stash
      # first" — a stash of somebody else's files to land a kit refresh that never touches them.
      # Only overlapping dirt is parked; the rest is exactly as they left it.
      note "your uncommitted changes are outside the kit's paths — left alone"
    fi
  fi

  T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
  note "fetching $tarball"
  curl -fsSL --max-time 60 "$tarball" -o "$T/kit.tgz" || die "download failed — check the network and ops/VERSION channel"
  tar -xzf "$T/kit.tgz" -C "$T" || die "extract failed"
  K="$(find "$T" -maxdepth 1 -mindepth 1 -type d | head -1)"
  [ -n "$K" ] && [ -f "$K/ops/install.sh" ] || die "unexpected archive layout — no ops/install.sh inside"

  # The tarball is a branch snapshot and carries no sha. git is already mandatory and the
  # repo is public, so ls-remote resolves it unauthenticated — install.sh takes it from here.
  sha=""
  [ -n "$repo" ] && sha="$(git ls-remote "$repo" HEAD 2>/dev/null | cut -c1-7 || true)"

  # POLARIS_UPDATE_HINTS=1 is what 6.12-6.17 installers read as "this updater prints the line itself".
  # From 6.18.0 install.sh asks the admin.sh it ran from instead: one that reads tune-due (this one,
  # through the update_hops_hint call at the end of this function) keeps it quiet (tune.md § 6).
  # what is dirty just before the install, file by file — the record below keeps only what the install adds
  local kp_pre
  kp_pre="$(git -C "$PRIMARY" -c core.quotePath=false status --porcelain -uall 2>/dev/null | _kit_pending_drop)"
  POLARIS_SHA="$sha" POLARIS_UPDATE_HINTS=1 bash "$K/ops/install.sh" "$PRIMARY" || die "install failed — repo untouched except where noted above"

  # AFTER the install, so `ver` reads the NEW VERSION (and its zip: URL), and before $T is gone.
  if [ "$repo_only" = 1 ]; then
    note "--repo-only: ~/.claude left alone. The machine's cached kit may now be older than this repo."
  else
    refresh_machine_kit "$K" "$(ver zip || true)"
  fi
  rm -rf "$T"; trap - EXIT

  rm -f "$PRIMARY/.polaris/update-cache"   # force a fresh check on the next command
  POLARIS_FROM_UPDATE=1 cmd_upgrade
  # Self-repair on EVERY update, including --auto and --all (owner, 2026-09-15). This is what makes
  # "update POLARIS anywhere and the machine gets more efficient" true rather than aspirational: a
  # repo whose CONVENTIONS still names a forbidden model has it commented out here, and every repo
  # gains the efficiency section once. Append-only, marker-guarded, idempotent — and it never fails
  # an update: heal returns 0 on every path, because a config nicety must not break a version bump.
  cmd_heal || true
  say "updated $cur → $(ver version)"
  # An update that only says "5.21 → 5.22" tells nobody what they got, so nobody notices when a
  # piece of it silently did not land — which is exactly how a repo ended up on 5.22.0 with a
  # three-week-old CLAUDE.md. No changelog renderer and no network call: the URL is already a field
  # in ops/VERSION, and the refreshed/untouched pair is a statement of what install.sh just did.
  note "what changed:   $(ver changelog 2>/dev/null | grep . || echo 'see the project CHANGELOG')"
  note "refreshed here: ops/ kit code · the managed CLAUDE.md block · .claude/ skills + output style"
  note "untouched:      board · RULES.tsv · CONVENTIONS.md · MAP.md · SPRINT.md · LAYOUT.tsv"
  # The 6.0 default flip is a BREAKING change to the safety posture of every installed repo, and it
  # arrives through this very command — reaching owners who never read the changelog. The banner is
  # what makes that honest instead of silent (ops/contracts/key-registry.md § 4; the two lines are
  # pinned VERBATIM in hands-free-knobs.md v2 § Pinned strings — never golden them, they name a
  # version boundary). Any of the four knobs explicitly set, in either direction, means the human
  # already chose a posture → stay silent.
  if ! semver_gt "6.0.0" "$(ver version)" \
     && ! grep -Eq '^(autonomy|plan_gate|builder_questions|evolve_apply):' "$CONV" 2>/dev/null; then
    note "BREAKING (6.0): agents in this repo now run hands-free BY DEFAULT — plan_gate=auto · builder_questions=default-safe · evolve_apply=auto-reversible."
    note "One line reverts it: add 'autonomy: standard' to ops/CONVENTIONS.md. Hard gates (risk: high approval, STOP-AND-ASK, RULES.tsv) are unchanged."
  fi
  # The preferences a repo cannot derive — how to be talked to, ADHD-shaped replies, one computer
  # or several (ops/contracts/first-run.md § 2). The owner's ask, verbatim: "when updating, if these
  # or any preferences have not been set yet, then prompt". This is the EXPLICIT path, and it is the
  # only update path that ever says so: `update --auto` runs at session start on a quiet board and
  # stays exactly one pinned line — a question there would interrupt every session in every repo
  # on the machine. The line is rendered from interview_pending's output, the same way doctor
  # renders it, so the two can never drift; the registry it reads is the one install.sh just wrote.
  if [ -f "$CONV" ] && pending="$(interview_pending)"; then
    note "preferences never set here: $pending — one round of questions: ops/polaris interview"
  fi
  # THE SELF-COMMIT (minutes.md § 5.1). Every precondition held at the start → stage exactly the paths
  # this update changed — in the status now, absent from the status read before it (one awk, no fork
  # per path) — and commit them with one plain subject. Never pushed. A path dirty before is never
  # staged, so a parked or app-only change stays exactly where it was. Nothing was staged before, so
  # if anything goes wrong an empty index (`git reset -q`) is exactly as found, and the note falls
  # back to today's. Under `--auto` this runs in the child whose output is the log: no stdout line.
  # ONE STEP AT A TIME (minutes.md § 13). The list is computed FIRST, into a variable, and only then
  # handed to `git add`: a `status` piped straight into the `add` raced it for .git/index.lock, and on
  # macOS the add lost every time (it dies before reading a path). Another program holding the lock (an
  # editor's git view, a second terminal) gets 3 tries, 1 s apart; any other refusal is not retried.
  # Whatever still fails is said, from git's own first line — never a silent "nothing was committed".
  local sc_list sc_out sc_err="" sc_try
  sc_k=0
  if [ -z "$sc_why" ]; then
    sc_new="$(ver version)"
    sc_list="$(git -C "$PRIMARY" -c core.quotePath=false status --porcelain 2>/dev/null \
         | SC_PRE="$sc_pre" awk '
             function path(l) { l = substr(l, 4); sub(/\r$/, "", l); sub(/^.* -> /, "", l)
                                if (l ~ /^".*"$/) l = substr(l, 2, length(l) - 2); return l }
             BEGIN { n = split(ENVIRON["SC_PRE"], a, "\n"); for (i = 1; i <= n; i++) if (a[i] != "") was[path(a[i])] = 1 }
             $0 != "" && !(path($0) in was) { print path($0) }' || true)"
    if [ -n "$sc_list" ]; then
      sc_try=1
      while :; do
        if sc_out="$(printf '%s\n' "$sc_list" | git -C "$PRIMARY" --literal-pathspecs add --pathspec-from-file=- 2>&1 >/dev/null)"; then
          sc_k="$(git -C "$PRIMARY" diff --cached --name-only 2>/dev/null | awk 'END { print NR }')"
          case "$sc_k" in ''|*[!0-9]*) sc_k=0;; esac
          break
        fi
        case "$sc_out" in *index.lock*) if [ "$sc_try" -lt 3 ]; then sc_try=$((sc_try + 1)); sleep 1; continue; fi;; esac
        sc_err="git could not stage the update's files — $(printf '%s\n' "$sc_out" | awk '{ sub(/\r$/, "") } NF { print; exit }')"
        break
      done
    fi
    if [ "$sc_k" -gt 0 ]; then
      sc_try=1
      while :; do
        if sc_out="$(git -C "$PRIMARY" commit -q -m "chore(polaris): POLARIS $cur → $sc_new" 2>&1)"; then break; fi
        case "$sc_out" in *index.lock*) if [ "$sc_try" -lt 3 ]; then sc_try=$((sc_try + 1)); sleep 1; continue; fi;; esac
        sc_err="git refused the commit — $(printf '%s\n' "$sc_out" | awk '{ sub(/\r$/, "") } NF { print; exit }')"
        sc_k=0
        break
      done
    fi
    if [ "$sc_k" -eq 0 ]; then
      git -C "$PRIMARY" diff --cached --quiet 2>/dev/null || git -C "$PRIMARY" reset -q >/dev/null 2>&1 || true
    fi
  fi
  if [ "$sc_k" -gt 0 ]; then
    # The commit just moved the base, so the two verdicts heal wrote a moment ago now name the old
    # commit and every reader would drop them. Refresh both for the new base BEFORE the closing lines
    # read them (tune.md § 2, 2026-11-17 note) — silent, never an update failure.
    "$SELF" hops --due >/dev/null 2>&1 || true
    "$SELF" tune >/dev/null 2>&1 || true
    note "committed for you: chore(polaris): POLARIS $cur → $sc_new — $sc_k files, not pushed"
    rm -f "$PRIMARY/.polaris/kit-pending"
  else
    _kit_pending_write "$kp_pre"
    note "review the diff, then commit ops/ — nothing was committed for you"
    if [ -n "$sc_why" ]; then note "not committed: $sc_why"
    elif [ -n "$sc_err" ]; then note "not committed: $sc_err"; fi
  fi
  # Reprinted LAST for the same reason the INIT epilogue below is: the park happened ~40 lines of
  # install output ago, and an agent reads the END of the output as "what is left". Somebody's
  # uncommitted work is in a stash, and nothing else here will say so again.
  if [ "$parked" = 1 ]; then
    note "your parked work:  bash ops/polaris unpark  — returns the dirt this update stashed (after you have reviewed the diff)"
  fi

  # THE FAN-OUT (minutes.md § 5.2). Other projects on this PC sat on old versions because nobody
  # remembered to update them, so a TYPED update (no --auto, no --all, no --repo-only — those return
  # above or set repo_only) ends by starting `update --all` for the rest of the machine registry.
  # Counted in ONE awk over the registry entries' first lines, this project excluded. Detached the way
  # `bg run` detaches: a background subshell, stdin from /dev/null, output appended to the log. The
  # child runs a COPY of this CLI in a temp dir of its own: $SELF lives in the re-exec copy the
  # wrapper deletes the moment this process exits, so a child reading it could find it gone. `exec
  # bash -c` holds no script open, so both temp dirs can be removed. Placed before the speed report
  # and the ▶ NEXT epilogue, which stay the last lines an agent reads. POLARIS_UPDATE_NO_FANOUT=1 is
  # the test seam, and the `--auto` child below always sets it: --auto never fans out.
  if [ "$repo_only" = 0 ] && [ "${POLARIS_UPDATE_NO_FANOUT:-}" != 1 ]; then
    local fo_home fo_n fo_d fo_log
    fo_home="$(awake_home)"
    if [ "$fo_home" != "-" ] && [ -d "$fo_home/repos" ]; then
      fo_n="$(FO_ME="$(git -C "$PRIMARY" rev-parse --show-toplevel 2>/dev/null || true)" FO_PR="$PRIMARY" \
        awk 'FNR == 1 { sub(/\r$/, ""); if ($0 != "" && $0 != ENVIRON["FO_ME"] && $0 != ENVIRON["FO_PR"]) n++ } END { print n + 0 }' \
        "$fo_home"/repos/* 2>/dev/null)" || fo_n=0
      case "$fo_n" in ''|*[!0-9]*) fo_n=0;; esac
      if [ "$fo_n" -gt 0 ]; then
        fo_log="$fo_home/update-all.log"
        fo_d="$(mktemp -d)"
        if cp "$SELF" "$fo_d/polaris" 2>/dev/null && cp -R "${SELF%/*}/lib" "$fo_d/lib" 2>/dev/null; then
          # shellcheck disable=SC2016
          ( cd "$PRIMARY" && printf '\n--- %s · update --all, started by the update in %s\n' "$(date '+%Y-%m-%d %H:%M')" "$PRIMARY" \
              && POLARIS_UPDATE_REEXEC=1 exec bash -c 'bash "$1/polaris" update --all; rm -rf "$1"' polaris-fanout "$fo_d"
          ) </dev/null >>"$fo_log" 2>&1 &
          if [ "$fo_n" = 1 ]; then note "updating 1 other project on this PC in the background — see $fo_log"
          else note "updating $fo_n other projects on this PC in the background — see $fo_log"; fi
        else
          rm -rf "$fo_d" 2>/dev/null || true
        fi
      fi
    fi
  fi

  # The speed report (one-yes.md § 6): what the repo's own history says it now gains. Guarded twice —
  # a report must never fail an update.
  if git -C "$PRIMARY" rev-parse --verify -q HEAD >/dev/null 2>&1; then
    { printf '
'; cmd_speed; } || true
  fi

  # Updated but never configured? Then the job is NOT done. The inner install.sh printed the
  # run-INIT epilogue mid-stream, but these closing lines buried it — and an agent reads the END
  # of the output as "what's left". Reprint it LAST (same block as install.sh; the `▶ NEXT`
  # line-start is load-bearing — CI's quiet-count sed keys on it; never quote the kickoff phrase).
  # Configured, and THE LAYOUT PASS is due (save-hops.md § 5)? heal refreshed the verdict above (and
  # inside install.sh), so the update ends by naming that next step on ONE line, last, for the same
  # reason. The never-set-up epilogue wins — the hint is its `elif`, so there is never a second
  # `▶ NEXT`. An `elif`, not a bare `h=… && printf`: a not-due hint is rc 1, and as update's last
  # command under the entry's `set -e` it would fail the update itself — and `--auto`, which judges
  # this very run by its rc, would print its failure line for an update that landed.
  if [ ! -f "$PRIMARY/ops/CONVENTIONS.md" ]; then
    printf '\n'
    printf '▶ NEXT — to the AI agent reading this: this repo has never been set up, so the update is\n'
    printf '  NOT the whole job. Run bash ops/polaris role INIT and execute it now, in THIS chat — it\n'
    printf '  interviews the human (a few quick questions), then plans their first sprint. Do not\n'
    printf '  tell the human to open a new chat or hand them a kickoff phrase to type — INIT is your\n'
    printf '  job, now. This holds whatever the human asked for: an unconfigured POLARIS is not\n'
    printf '  delivered. (No AI reading this? Ask your AI chat in this repo to set up POLARIS.)\n'
  elif h="$(update_hops_hint explicit)"; then
    printf '\n%s\n' "$h"
  fi
}

# ------------------------------------------------------------------ auto-update (6.3.0)
# ops/contracts/auto-update.md. Three of the four POLARIS repos on the author's machine were months
# stale while `update_check_maybe` printed a notice nobody acted on. These make the check ACT — at
# session start, only when it is safe, and never with a stash or a question.

board_quiescent() { # board_quiescent [inflight] — rc 0 quiet · rc 1 busy; QUIET_WHY = the FIRST reason found.
  # No argument: v1's answer, ready/ counts (the layout pass moves the files waiting tasks name).
  # `inflight` (auto-update.md v5): ready/ is skipped — a waiting task is nobody's work in flight.
  # Reads ONLY $BOARD, $LOCKS and $PRIMARY/.polaris/bg — all overridable, so the fast tier tests it
  # in a subshell over temp dirs. A dirty tree is NOT a reason (owner decision, 2026-09-08). A bg
  # job is judged rc-file-FIRST, exactly bg-jobs.md's rule: a dead pid with no rc is crashed, not
  # running, and Windows reuses pids so the pid alone is never a verdict.
  QUIET_WHY=""
  local col n d f p cols="ready active review"
  [ "${1:-}" = inflight ] && cols="active review"
  for col in $cols; do
    n=0
    for f in "$BOARD/$col"/*.md; do [ -f "$f" ] && n=$((n + 1)); done
    if [ "$n" -gt 0 ]; then QUIET_WHY="$col: $n"; return 1; fi
  done
  for d in "$LOCKS"/*/; do
    [ -d "$d" ] || continue
    d="${d%/}"; d="${d##*/}"
    [ "$d" = ".int-lease" ] && continue
    QUIET_WHY="lock: $d"; return 1
  done
  if [ -e "$LOCKS/.int-lease" ]; then QUIET_WHY="integration lease held"; return 1; fi
  for d in "$PRIMARY/.polaris/bg"/*/; do
    [ -d "$d" ] || continue
    d="${d%/}"; d="${d##*/}"
    case "$d" in *.prev|.archive) continue;; esac
    [ -f "$PRIMARY/.polaris/bg/$d/rc" ] && continue
    p="$(cat "$PRIMARY/.polaris/bg/$d/pid" 2>/dev/null | tr -d ' \r\n')"
    if bg_alive "$p"; then QUIET_WHY="bg job running: $d"; return 1; fi
  done
  return 0
}

update_dirt_overlaps_kit() { # stdin = `git status --porcelain`; rc 0 = some dirty path is one install.sh overwrites
  # The kit's footprint and nothing else: everything under ops/ EXCEPT the repo's own state
  # (board, contracts, CONVENTIONS, MAP, SPRINT, RULES, LAYOUT, ROADMAP, tests), plus the .claude/
  # pieces, CLAUDE.md, .gitignore and .gitattributes. A rename (`R old -> new`) tests the NEW path.
  # Any other dirty path is the human's work, outside the footprint, and must never block an update.
  # ops/LAYOUT.tsv (6.12.0, save-hops.md § 0.4) is the layout pass's record of what it kept or moved:
  # owner state exactly like RULES.tsv — install and update never write it, so its dirt is never the kit's.
  [ -n "$(_kit_footprint_paths)" ]
}

_kit_footprint_paths() { # stdin = `git status --porcelain`; prints the path of every line inside the kit's footprint
  # update_dirt_overlaps_kit's one list, so the pending-update record (smooth.md § 6) and the dirt rule
  # can never disagree about which paths are the kit's.
  local line p cr; cr="$(printf '\r')"
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    p="${line#???}"; p="${p%$cr}"
    case "$p" in *' -> '*) p="${p##* -> }";; esac
    case "$p" in \"*\") p="${p#\"}"; p="${p%\"}";; esac   # git quotes paths with odd bytes
    case "$p" in
      ops/board/*|ops/contracts/*|ops/CONVENTIONS.md|ops/MAP.md|ops/SPRINT.md|ops/RULES.tsv|ops/LAYOUT.tsv|ops/ROADMAP.md|ops/tests/*) ;;
      ops/*|.claude/settings.json|.claude/skills/polaris/*|.claude/skills/i-have-adhd/*|.claude/output-styles/polaris.md|.claude/agents/polaris-reviewer.md) printf '%s\n' "$p";;
      CLAUDE.md|.gitignore|.gitattributes) printf '%s\n' "$p";;
    esac
  done
  return 0
}

# ---- the kit's own pending update (smooth.md § 6) ------------------------------------------------
# A `publish: pr` project never commits an update itself, so the files the update wrote sat there as
# "uncommitted edits inside the kit" and held every later update (polaris-testbed sat on 6.17.0 that
# way). .polaris/kit-pending records exactly what an uncommitted update wrote — one LF line
# `<git hash-object, or - for a deleted path><TAB><path>`, LC_ALL=C sorted — and both dirt checks drop
# a dirty path only while it still hashes the same: byte-equality, so a person's later edit to a kit
# file is dirt again and holds the update exactly as before.

_kit_pending_hashes() { # stdin = paths, one a line; prints `<path><TAB><hash or ->` for each, ONE git call
  local p ex="" hs=""
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    [ -f "$PRIMARY/$p" ] && ex="$ex$p"$'\n'
    printf '%s\n' "$p"
  done > "${KP_TMP:?}"
  if [ -n "$ex" ]; then
    hs="$(printf '%s' "$ex" | git -C "$PRIMARY" hash-object --stdin-paths 2>/dev/null)" || hs=""
    [ -n "$hs" ] || return 1      # cannot hash → the caller records nothing / drops nothing
  fi
  KP_EX="$ex" KP_HS="$hs" awk 'BEGIN { n = split(ENVIRON["KP_EX"], e, "\n"); split(ENVIRON["KP_HS"], h, "\n")
      for (i = 1; i <= n; i++) if (e[i] != "") cur[e[i]] = h[i] }
    { print $0 "\t" (($0 in cur) ? cur[$0] : "-") }' "$KP_TMP"
}

_kit_pending_drop() { # stdin = `git status --porcelain`; stdout = the same minus every line whose path
  # .polaris/kit-pending records with the hash it has NOW (`-` = still deleted). A collapsed untracked
  # folder (`?? d/`) goes only when every file in it is recorded so. No record → stdin unchanged.
  local f="$PRIMARY/.polaris/kit-pending" in ok d dirs sub="" KP_TMP
  in="$(cat)"
  if [ ! -s "$f" ]; then [ -n "$in" ] && printf '%s\n' "$in"; return 0; fi
  KP_TMP="$(mktemp)"
  ok="$(awk -F'\t' '{ sub(/\r$/, "") } NF >= 2 { print $2 }' "$f" | _kit_pending_hashes)" || ok=""
  # the recorded lines whose hash still matches → the paths that may be dropped
  ok="$(KP_OK="$ok" awk -F'\t' 'BEGIN { n = split(ENVIRON["KP_OK"], a, "\n")
      for (i = 1; i <= n; i++) { t = index(a[i], "\t"); if (t) cur[substr(a[i], 1, t - 1)] = substr(a[i], t + 1) } }
    { sub(/\r$/, "") } NF >= 2 && ($2 in cur) && cur[$2] == $1 { print $2 }' "$f")"
  rm -f "$KP_TMP"
  # a collapsed untracked folder that holds a recorded path: its files, one status call per folder
  dirs="$(printf '%s\n' "$in" | KP_OK="$ok" awk 'BEGIN { n = split(ENVIRON["KP_OK"], a, "\n") }
    /^\?\? .*\/\r?$/ { d = substr($0, 4); sub(/\r$/, "", d)
      for (i = 1; i <= n; i++) if (a[i] != "" && index(a[i], d) == 1) { print d; break } }')"
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    sub="$sub$(git -C "$PRIMARY" -c core.quotePath=false status --porcelain -uall -- "$d" 2>/dev/null)"$'\n'
  done <<EOF
$dirs
EOF
  printf '%s\n' "$in" | KP_OK="$ok" KP_SUB="$sub" awk '
    function path(l) { l = substr(l, 4); sub(/\r$/, "", l); sub(/^.* -> /, "", l)
                       if (l ~ /^".*"$/) l = substr(l, 2, length(l) - 2); return l }
    BEGIN { n = split(ENVIRON["KP_OK"], a, "\n"); for (i = 1; i <= n; i++) if (a[i] != "") ok[a[i]] = 1
            ns = split(ENVIRON["KP_SUB"], s, "\n") }
    $0 == "" { next }
    { p = path($0) }
    p ~ /\/$/ && substr($0, 1, 2) == "??" {
      k = 0; bad = 0
      for (i = 1; i <= ns; i++) if (s[i] != "") { q = path(s[i]); if (index(q, p) == 1) { k++; if (!(q in ok)) bad = 1 } }
      if (k > 0 && !bad) next
      print; next }
    !(p in ok) { print }'
}

_kit_pending_write() { # _kit_pending_write <`status --porcelain -uall` before the install, recorded paths dropped>
  # After an install whose self-commit did not happen: every footprint path dirty now that was not
  # dirty then, with the hash it has now, unioned with the previous record's lines whose path is still
  # dirty AND still hashes the same. Nothing to record → no file. Never fails the update.
  local f="$PRIMARY/.polaris/kit-pending" now cand out KP_TMP
  now="$(git -C "$PRIMARY" -c core.quotePath=false status --porcelain -uall 2>/dev/null)" || { rm -f "$f"; return 0; }
  # N<TAB>path = new this update · R<TAB>hash<TAB>path = only the old record names it
  cand="$(printf '%s\n' "$now" | _kit_footprint_paths | KP_PRE="$1" KP_NOW="$now" KP_REC="$f" awk '
    function path(l) { l = substr(l, 4); sub(/\r$/, "", l); sub(/^.* -> /, "", l)
                       if (l ~ /^".*"$/) l = substr(l, 2, length(l) - 2); return l }
    BEGIN { n = split(ENVIRON["KP_PRE"], a, "\n"); for (i = 1; i <= n; i++) if (a[i] != "") was[path(a[i])] = 1
            n = split(ENVIRON["KP_NOW"], a, "\n"); for (i = 1; i <= n; i++) if (a[i] != "") dirty[path(a[i])] = 1 }
    !($0 in was) && !($0 in seen) { seen[$0] = 1; print "N\t" $0 }
    END { while ((getline l < ENVIRON["KP_REC"]) > 0) {
            sub(/\r$/, "", l); t = index(l, "\t"); if (!t) continue
            q = substr(l, t + 1); if ((q in dirty) && !(q in seen)) { seen[q] = 1; print "R\t" substr(l, 1, t - 1) "\t" q } } }')"
  if [ -z "$cand" ]; then rm -f "$f"; return 0; fi
  KP_TMP="$(mktemp)"
  out="$(printf '%s\n' "$cand" | awk -F'\t' '{ print $NF }' | _kit_pending_hashes)" || out=""
  rm -f "$KP_TMP"
  if [ -z "$out" ]; then rm -f "$f"; return 0; fi
  out="$(printf '%s\n' "$out" | KP_C="$cand" awk -F'\t' 'BEGIN { n = split(ENVIRON["KP_C"], a, "\n")
      for (i = 1; i <= n; i++) { k = split(a[i], x, "\t"); if (x[1] == "R") old[x[3]] = x[2] } }
    !($1 in old) || old[$1] == $2 { print $2 "\t" $1 }' | LC_ALL=C sort)"
  if [ -n "$out" ]; then
    { mkdir -p "$PRIMARY/.polaris" && printf '%s\n' "$out" > "$f"; } 2>/dev/null || true
  else
    rm -f "$f"
  fi
  return 0
}

update_hops_hint() { # update_hops_hint <explicit|auto> — the tune-up line an update ends with; n = 0 → rc 1, silent
  # tune.md § 6 (the name is save-hops.md § 5's: install.sh greps it). READS the tune-up's verdict
  # .polaris/tune-due (tune.md § 2) — heal refreshed it during the update that just ran — and never
  # runs tune itself. Current ⇔ the file exists AND field 1 is $BASE's sha now; then n = field 3, the
  # number of finding kinds. Missing, stale or malformed → the layout verdict .polaris/hops-due by
  # save-hops § 0.5's rule (field 2 is 0, field 1 is $BASE's sha now, `hops:` not off), as n = 1.
  # n = 0 is rc 1 and silence, so the session-start line stays byte-identical. The one fork (git) is
  # paid only once a file is there to compare. `explicit` (a typed update) names the next step on a
  # line of its own: run it now on a quiet board (nothing in flight — waiting cards never count), or
  # let it run when the work in flight lands. `auto` (the session-start line) is a SUFFIX — leading
  # space, NO newline — because that path stays exactly one line and never asks.
  local f="$PRIMARY/.polaris/tune-due" vs="" vv="" vn="" vk="" sha="" n=0
  case "${1:-}" in explicit|auto) ;; *) return 1;; esac
  if [ -f "$f" ]; then
    IFS="$POLARIS_TAB" read -r vs vv vn vk 2>/dev/null < "$f" || true
    vs="${vs%$'\r'}"; vv="${vv%$'\r'}"; vn="${vn%$'\r'}"; vk="${vk%$'\r'}"
    case "$vv$vn" in 0[0-9]*|1[0-9]*) ;; *) vs="";; esac
    case "$vn" in *[!0-9]*) vs="";; esac
    if [ -n "$vs" ] && [ -n "$vk" ]; then
      sha="$(git -C "$PRIMARY" rev-parse --verify -q "$BASE" 2>/dev/null)"
      [ "$vs" = "$sha" ] && n="$vn" || vs=""
    else vs=""; fi
  fi
  f="$PRIMARY/.polaris/hops-due"
  if [ -z "$vs" ] && [ -f "$f" ]; then
    IFS="$POLARIS_TAB" read -r vs vv vk 2>/dev/null < "$f" || true
    vs="${vs%$'\r'}"; vv="${vv%$'\r'}"
    [ "$vv" = 0 ] && [ -n "$vs" ] || return 1
    [ "$(cfg hops on)" != off ] || return 1
    [ -n "$sha" ] || sha="$(git -C "$PRIMARY" rev-parse --verify -q "$BASE" 2>/dev/null)"
    [ "$vs" = "$sha" ] || return 1
    n=1
  fi
  [ "$n" -gt 0 ] 2>/dev/null || return 1
  case "$1" in
    auto) printf ' · tune-up due (%s)' "$n";;
    explicit)
      if board_quiescent inflight; then printf '▶ NEXT — tune-up (%s): run bash ops/polaris role TIDY and follow it now\n' "$n"
      else printf '▶ NEXT — tune-up due (%s): it runs when the work in flight lands\n' "$n"; fi;;
  esac
  return 0
}

cmd_update_auto() { # cmd_update_auto <say> <repo_only> [major] — the SessionStart path, auto-update.md § algorithm.
  # Every early exit is a silent rc 0 (a busy board is normal; nothing to say); <say>=1 turns each
  # into one `skipped: <reason>` line, which `--all` reads. Never parks, never asks, never exits
  # non-zero, never prints more than one line: a hook must never fail the session or flood it.
  local say_="${1:-0}" repo_only="${2:-0}" major="${3:-0}" cur latest mode log rc new
  local wy wf we wl ww ws wd now f
  # 0. machine mode (shared-kit.md § 5): the session-start update is the machine's, never this repo's
  if [ -n "${POLARIS_LAUNCHER:-}" ]; then _store_update 1 "$say_" "$major" || :; return 0; fi
  # 1. self-hosting — this repo never self-updates (cmd_update exits before the re-exec; kept here
  #    so the function stands alone for anyone who calls it directly)
  if [ -f "$PRIMARY/kit/ops/pack.py" ]; then
    [ "$say_" = 1 ] && printf 'skipped: self-hosting\n'; return 0
  fi
  # 2. the off switch — defaults ON in code; `update` never writes it into any repo. An unknown
  #    value fails closed to today's behavior (the notice only) and says so once.
  mode="$(cfg auto_update on)"
  case "$mode" in
    on) ;;
    off) [ "$say_" = 1 ] && printf 'skipped: auto_update: off\n'; return 0;;
    *) printf '⚠ auto_update: %s is not on|off — treated as off\n' "$mode" >&2
       [ "$say_" = 1 ] && printf 'skipped: auto_update: %s (unknown — treated as off)\n' "$mode"; return 0;;
  esac
  # 3. the channel, through the same daily-throttled cache the notice uses — with two ways past the
  #    throttle (smooth.md § 6): the registry walk (a typed `update --all`) sets POLARIS_UPDATE_FORCE=1,
  #    so a person asking for updates is answered by the channel, never by this morning's cache; and a
  #    same-day "up to date" (the cached latest IS the installed version) over an hour old is asked
  #    again — 6.18.1 came out hours after 6.18.0 and two projects said "up to date" all day.
  cur="$(ver version 2>/dev/null || true)"
  [ -n "$cur" ] || { [ "$say_" = 1 ] && printf 'skipped: no ops/VERSION\n'; return 0; }
  local uf="" uc="$PRIMARY/.polaris/update-cache" ue
  if [ "${POLARIS_UPDATE_FORCE:-}" = 1 ]; then uf=force
  elif [ -f "$uc" ] && [ "$(ver checked "$uc" 2>/dev/null || true)" = "$(date +%Y-%m-%d)" ] \
       && [ "$(ver latest "$uc" 2>/dev/null || true)" = "$cur" ]; then
    ue="$(ver epoch "$uc" 2>/dev/null || true)"
    case "$ue" in
      ''|*[!0-9]*) uf=force;;
      *) [ $(( $(date +%s) - ue )) -ge 3600 ] && uf=force;;
    esac
  fi
  latest="$(update_latest "$uf")"
  if [ -z "$latest" ] || ! semver_gt "$latest" "$cur"; then
    [ "$say_" = 1 ] && printf 'skipped: up to date (%s)\n' "$cur"; return 0
  fi
  # 4. a MAJOR bump asks; it never applies itself — unless the human typed `--major` (6.5.0,
  #    auto-update.md v2). That flag IS the recorded yes, so the gap falls through to the same
  #    quiet-board and dirt rules below and the ✅ line stays the usual one; the BREAKING banner the
  #    explicit path prints lands in .polaris/update.log. The SessionStart hook never passes it.
  if [ "$major" != 1 ] && [ "${latest%%.*}" -gt "${cur%%.*}" ] 2>/dev/null; then
    printf '⬆ POLARIS %s is a MAJOR update (you have %s) — it will not apply itself; when you want it: bash ops/polaris update\n' "$latest" "$cur"
    return 0
  fi
  # 5. a busy board is normal — work in flight only; a task waiting in ready/ never holds it back (v5)
  # 6. dirt inside the kit's footprint — the explicit form parks it; a stash appearing at session
  #    start is a surprise, so this form just waits for a cleaner day
  # Either skip stops being silent once it has lasted a day (tune.md § 5, § 6): the first time an
  # update to <latest> waited is kept in .polaris/update-waiting (`<epoch><TAB><latest>`, rewritten
  # only when absent or naming another version), and from 24 h on the skip prints ONE line naming
  # what holds it and the step that frees it — in both modes, in place of `skipped: …`. Under a day,
  # today's behaviour byte for byte. It still never applies under work in flight.
  wy=""
  if ! board_quiescent inflight; then wy="$QUIET_WHY"
  elif git -C "$PRIMARY" -c core.quotePath=false status --porcelain | _kit_pending_drop | update_dirt_overlaps_kit; then wy=dirt; fi
  if [ -n "$wy" ]; then
    wf="$PRIMARY/.polaris/update-waiting"; we=""; wl=""; now="$(date +%s)"
    IFS="$POLARIS_TAB" read -r we wl 2>/dev/null < "$wf" || true
    we="${we%$'\r'}"; wl="${wl%$'\r'}"
    case "$we" in ''|*[!0-9]*) wl="";; esac
    if [ "$wl" != "$latest" ]; then
      we="$now"
      { mkdir -p "$PRIMARY/.polaris" && printf '%s\t%s\n' "$we" "$latest" > "$wf"; } 2>/dev/null || true
    fi
    if [ $(( now - we )) -ge 86400 ]; then
      case "$wy" in
        dirt) ww="uncommitted edits inside the kit's own files"; ws="commit or stash them, then: bash ops/polaris update";;
        "active: "*) ww="${wy#active: } card(s) still building"; ws="it updates when they land — nothing to do";;
        "review: "*)
          # <d> = whole days since the oldest review/ card's `handoff` event, one awk over EVENTS
          wd="$(for f in "$BOARD/review/"*.md; do [ -e "$f" ] || break; f="${f##*/}"; printf '%s\n' "${f%.md}"; done \
            | awk -v now="$now" 'NR == FNR { want["\"id\":\"" $0 "\""] = 1; next }
                index($0, "\"ev\":\"handoff\"") { for (k in want) if (index($0, k)) {
                  t = $0; sub(/.*"ts":/, "", t); sub(/[^0-9].*/, "", t)
                  if (t != "" && (m == "" || t + 0 < m)) m = t + 0 } }
                END { d = (m == "") ? 0 : int((now - m) / 86400); print (d < 0 ? 0 : d) }' - "$EVENTS" 2>/dev/null)"
          ww="${wy#review: } card(s) wait to land, the oldest for ${wd:-0} day(s)"; ws="land them or kick them back: bash ops/polaris next";;
        "lock: "*) ww="a claim on ${wy#lock: } is still held"; ws="finish it, or: bash ops/polaris release ${wy#lock: }";;
        "integration lease held") ww="the landing lane is held"; ws="it frees itself after integration_stale_minutes";;
        "bg job running: "*) ww="a background job is running (${wy#bg job running: })"; ws="it updates when the job ends";;
        *) ww="nothing holds it"; ws="bash ops/polaris update";;
      esac
      printf '⏸ POLARIS %s → %s has waited %s day(s): %s — %s\n' "$cur" "$latest" "$(( (now - we) / 86400 ))" "$ww" "$ws"
      return 0
    fi
    if [ "$wy" = dirt ]; then
      [ "$say_" = 1 ] && printf 'skipped: uncommitted changes inside the kit'"'"'s paths\n'; return 0
    fi
    [ "$say_" = 1 ] && printf 'skipped: %s\n' "$QUIET_WHY"; return 0
  fi
  # 7. apply — the explicit body, verbatim, as a child of THIS re-exec'd copy ($SELF already lives
  #    in the temp dir, so install.sh overwriting ops/polaris cannot bite), stdout+stderr to the
  #    log, truncated per run. Its own dirt rule finds no overlap (step 6) and parks nothing.
  mkdir -p "$PRIMARY/.polaris" 2>/dev/null || true
  log="$PRIMARY/.polaris/update.log"
  rc=0
  if [ "$repo_only" = 1 ]; then
    (cd "$PRIMARY" && POLARIS_UPDATE_REEXEC=1 POLARIS_UPDATE_NO_FANOUT=1 bash "$SELF" update --repo-only) > "$log" 2>&1 || rc=$?
  else
    (cd "$PRIMARY" && POLARIS_UPDATE_REEXEC=1 POLARIS_UPDATE_NO_FANOUT=1 bash "$SELF" update) > "$log" 2>&1 || rc=$?
  fi
  new="$(ver version 2>/dev/null || true)"
  if [ "$rc" -eq 0 ] && [ -n "$new" ] && [ "$new" != "$cur" ]; then
    rm -f "$PRIMARY/.polaris/update-waiting" 2>/dev/null || true
    # The layout pass rides this line as a SUFFIX when it is due (save-hops.md § 5, auto-update.md
    # v3) — still one line, still never a question; not due → the suffix is empty and the line is
    # byte-identical to 6.11 (the autoupdate drill's end-anchored greps hold it there).
    printf '✅ POLARIS updated %s → %s at session start — ops/ and CLAUDE.md are new; re-read your role file before acting%s\n' "$cur" "$new" "$(update_hops_hint auto || true)"
  else
    printf '⚠ auto-update %s → %s failed — see .polaris/update.log; the repo is unchanged unless the log says otherwise\n' "$cur" "$latest"
  fi
  return 0
}

cmd_update_all() { # cmd_update_all <repo_only> [major] — walk the machine registry; every quiet installed repo updates.
  # Registry root = awake_home (lib/awake.sh); one line per `repos/*` entry, in filename order.
  # Never stops on one repo's failure, rc 0 always. THIS kit's CLI runs inside each target's checkout
  # (6.5.0, auto-update.md v2): `$SELF` is the re-exec'd temp copy with its lib/ beside it, so the
  # target's own entry is never invoked and its version is irrelevant. v1 delegated to the target's
  # `--auto` — a flag that exists only from 6.3.0 — so every install old enough to NEED the update
  # answered "unknown flag" and stayed put (measured 2026-09-14: The Director 6.2.2, pip 5.24.0);
  # the further behind a repo was, the less able it was to accept the fix. The child resolves
  # PRIMARY from its cwd, so the target's ops/VERSION (channel + tarball), CONVENTIONS
  # (auto_update:), board, locks and .polaris/bg are read as DATA, and the apply step installs the
  # target's OWN tarball against it, exactly as the explicit path does. POLARIS_UPDATE_REEXEC=1 rode
  # the exec into this process and is set again on the child, so nothing below re-execs. A gone
  # path is the ONE entry the walk removes: it can never be updated and would only add a failure
  # line to every future walk (a recreated repo re-registers at its next install or update).
  # The walk also tidies the registry it reads (smooth.md § 6), in this order per entry: one project
  # listed twice by drive-letter case or slash style (`C:\x`, `c:/x`, `/c/x` are one folder) keeps its
  # FIRST entry; a worktree (`.git` is a file) is a lane's checkout, never a project of its own, and is
  # skipped; a folder with no ops/VERSION holds no POLARIS and its entry goes (measured: five of them).
  local repo_only="${1:-0}" major="${2:-0}" home f p flags out line printed seen="" k
  home="$(awake_home)"
  [ "$home" != "-" ] || die "no machine registry yet — open one POLARIS repo in Claude Code first, or: ops/polaris awake install"
  flags="--auto --say"
  [ "$repo_only" = 1 ] && flags="$flags --repo-only"
  [ "$major" = 1 ] && flags="$flags --major"
  for f in "$home"/repos/*; do
    [ -f "$f" ] || continue
    p=""; IFS= read -r p < "$f" 2>/dev/null || true
    p="${p%$'\r'}"
    [ -n "$p" ] || continue
    if [ ! -d "$p" ]; then rm -f "$f"; printf '%s: gone — registry entry removed\n' "$p"; continue; fi
    # one awk: the folded key, then the first earlier entry with that key (empty when none)
    k="$(KP_SEEN="$seen" KP_P="$p" awk 'BEGIN { s = tolower(ENVIRON["KP_P"]); gsub(/\\/, "/", s)
           if (s ~ /^\/[a-z]\//) s = substr(s, 2, 1) ":" substr(s, 3)
           n = split(ENVIRON["KP_SEEN"], a, "\n"); hit = ""
           for (i = 1; i <= n; i++) { t = index(a[i], "\t"); if (t && substr(a[i], 1, t - 1) == s) { hit = substr(a[i], t + 1); break } }
           print s "\t" hit }')"
    if [ -n "${k#*"$POLARIS_TAB"}" ]; then rm -f "$f"; printf '%s: same project as %s — registry entry removed\n' "$p" "${k#*"$POLARIS_TAB"}"; continue; fi
    seen="$seen${seen:+$'\n'}${k%"$POLARIS_TAB"*}$POLARIS_TAB$p"
    if [ -f "$p/.git" ]; then printf '%s: a worktree — skipped\n' "$p"; continue; fi
    # shared-kit.md § 5: a joined project holds a launcher (ops/polaris, no ops/lib/) and no ops/VERSION —
    # the machine update moves it, so its entry is skipped, never removed by the rule below.
    if [ -f "$p/ops/polaris" ] && [ ! -d "$p/ops/lib" ]; then printf '%s: machine kit — moves with the machine update\n' "$p"; continue; fi
    if [ ! -f "$p/ops/VERSION" ]; then rm -f "$f"; printf '%s: no POLARIS here (no ops/VERSION) — registry entry removed\n' "$p"; continue; fi
    if [ -f "$p/kit/ops/pack.py" ]; then printf '%s: self-hosting — skipped\n' "$p"; continue; fi
    # shellcheck disable=SC2086
    out="$( (cd "$p" && POLARIS_UPDATE_REEXEC=1 POLARIS_UPDATE_FORCE=1 bash "$SELF" update $flags) 2>&1 || true)"
    printed=0
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      printf '%s: %s\n' "$p" "$line"; printed=1
    done <<EOF
$out
EOF
    [ "$printed" = 1 ] || printf '%s: up to date\n' "$p"
  done
  return 0
}

# ------------------------------------------------------------------ adopt (6.0)
# The DISCOVERY half of the key registry (ops/contracts/key-registry.md § 3). `update` refreshes
# kit code and never rewrites CONVENTIONS.md — correct, that is what makes updating safe — so every
# capability gated on a NEW key ships dormant, and nothing used to say so. adopt closes the gap
# without touching behavior: one COMMENTED stub per absent key, carrying the key's default and what
# it unlocks, appended to the END of ops/CONVENTIONS.md. Uncommenting a line is the whole gesture
# of enabling a feature. It NEVER edits an existing line, never uncomments, never writes a live
# value — autonomy itself arrives via kit-code defaults (hands-free-knobs.md v2), never through
# anything this function writes. A key counts as present on a live `key:` line OR a `# key:` stub
# (same test doctor's drift line uses): a stub means "known and deliberately unset", which is how
# one adopt run silences both commands forever without changing any behavior.

cmd_adopt() {
  # KEYS.tsv is KIT data (shared-kit.md § 14): kit_file — a repo copy still wins, else the kit beside
  # the CLI, so a state-only repo reads the machine kit's registry. Missing from both can only mean an
  # incomplete vendored kit: the remedy die (adopt-stub pins it with a vendored copy of the CLI).
  local keys marker cr added=0 total=0 key since def cost ask
  keys="$(kit_file KEYS.tsv)"
  [ -f "$keys" ] || die "no ops/KEYS.tsv here — this install predates the key registry; it ships with:  ops/polaris update"
  [ -f "$CONV" ] || die "no ops/CONVENTIONS.md — INIT has never run here, and adopt never creates it; run bash ops/polaris role INIT first"
  marker='# --- known keys not set here (polaris adopt; uncomment a line to enable it) ---'
  cr="$(printf '\r')"
  # Five variables, not four: column 5 (`ask`, 6.4.0) is the interview's question for the three
  # keys that carry one, and a stub must never carry it — read into `ask` and left there, so the
  # stub line below stays byte-identical to 6.0's (ops/tests/adopt-stub pins it).
  while IFS="$POLARIS_TAB" read -r key since def cost ask; do
    case "$key" in ''|'#'*) continue;; esac
    total=$((total + 1))
    cost="${cost%$cr}"
    grep -Eq "^${key}:|^#[[:space:]]*${key}:" "$CONV" && continue
    # First append ever writes the marker once; a later run against a GROWN registry appends new
    # stubs under the marker that is already there. The leading blank line also terminates an
    # unterminated last line, so we never glue a stub onto somebody's prose.
    if [ "$added" = 0 ] && ! grep -qF "$marker" "$CONV"; then
      printf '\n%s\n' "$marker" >> "$CONV"
    fi
    printf '# %s: %s   # %s (since %s)\n' "$key" "$def" "$cost" "$since" >> "$CONV"
    note "+ # $key: $def"
    added=$((added + 1))
  done < "$keys"
  if [ "$added" = 0 ]; then
    say "nothing to adopt — all $total known keys present or stubbed"
  else
    say "adopted $added stub(s) — uncomment in ops/CONVENTIONS.md to enable; nothing changed behavior"
  fi
}

# ------------------------------------------------------------------ heal (6.5.0)
# `heal` is what makes a repo CORRECT without anyone remembering to make it correct. install.sh and
# cmd_update both call it, so every install and every update on every machine self-repairs the
# configuration that efficiency depends on — the owner's ask on 2026-09-15, after one day's routing
# took a weekly model limit to 87%.
#
# The line it must not cross: it only ever touches what POLARIS owns, plus ONE clearly-marked,
# APPEND-ONLY section of the repo's own CLAUDE.md (the owner's explicit extension). It never edits a
# human's prose, never deletes, and never rewrites a value a human chose — except a forbidden model,
# which is not a choice any repo is allowed to make.
#
# Idempotent by construction: every write is guarded by a test for what it would write. Running it
# twice changes nothing the second time, which is the only reason it is safe on an auto path.
HEAL_MARK='<!-- POLARIS:EFFICIENCY -->'

heal_models() { # neutralise any forbidden model_* value in CONVENTIONS. rc 0 always.
  # Kit code already REFUSES these at runtime (core.sh model_denied), so this is not what enforces
  # the ban — it is what stops a stale config silently disagreeing with the tool for months.
  local k v n=0
  [ -f "$CONV" ] || return 0
  for k in model_strong model_mid model_cheap; do
    v="$(cfg "$k" "")"
    model_denied "$v" || continue
    # Comment the line out rather than deleting it: the reversal stays legible, and a human can see
    # exactly what was there. sed in place via temp + mv — never a truncated CONVENTIONS.md.
    sed "s|^${k}:|# ${k}:|" "$CONV" > "$CONV.heal-tmp" 2>/dev/null \
      && mv "$CONV.heal-tmp" "$CONV" 2>/dev/null || { rm -f "$CONV.heal-tmp" 2>/dev/null; continue; }
    note "healed: ${k}: ${v} — forbidden, commented out (POLARIS names no model; spawns inherit the session)"
    n=$((n + 1))
  done
  return 0
}

heal_claudemd() { # append the marked efficiency section to the repo's OWN CLAUDE.md, once.
  # APPEND-ONLY and marker-guarded. If the marker is present we append nothing — we do not rewrite
  # the section, because a human may have edited the text and their copy is not ours to overwrite.
  # The one exception is THE ONE REWRITE below: a single exact line the kit itself wrote.
  # 6.12.0 (ops/contracts/save-hops.md § 3.1, E5): what a repo that never had the section receives is
  # SHORTER. The lookup ladder and the ask-first rule now live once, in the managed block's FEWEST HOPS
  # section, so this text points there instead of saying it twice — every byte here is injected into
  # every session. A section an older kit appended keeps its old text: the marker guard above.
  local f="$PRIMARY/CLAUDE.md"
  [ -f "$f" ] || return 0
  # THE REWRITES (ops/contracts/speed.md § 2b, minutes.md § 11.1, then walk-away.md § 8.3). Lines older
  # kits wrote into every project's efficiency section, each now wrong there because a project CLAUDE.md
  # overrides the role files. The MODEL line: A "Fable and Haiku are forbidden outright", B "Fable runs
  # only when the owner picks it", C the short one heal itself used to append, and O the 6.13 line saying
  # "Haiku is blocked" — the kit's own job runner runs on Haiku since 6.20.0 — and R, the 6.20 line naming
  # that runner (7.4.0 ships none: faster-lanes.md § 7), each becomes the one line T. The HAND-OFF pair (save-hops § Token efficiency, H1+H2) sent long command lists to the owner to
  # paste, which contradicts "finish through publishing" the moment the owner leaves; it becomes the two
  # lines N1+N2 — run it yourself, detached, collect once. Only an EXACT whole line (the pair: both lines,
  # adjacent) changes, the first one found — a line its owner has edited is theirs and stays. Its line
  # ending is kept and every other byte with it; a file holding none of them is never written. Builtins
  # only past the one grep, so a CLAUDE.md that never had any of them costs that grep and nothing more.
  # THE CONTEXTS line (never-stall § 13.1): P1 (the first heal) and P2 (every heal since) told agents one
  # context beats three; the mission now names two costs, time and tokens, so either becomes PN — the
  # same exact-whole-line rule, the first one found.
  local p1='- **Prefer ONE context over three.** Twenty-five subagents in a day is a failure, not diligence.'
  local p2='- **Prefer ONE context over three**, and the smallest check that proves the change.'
  local pn='- **Two costs: your time and tokens.** Independent cards build in parallel by default (`pace: fast`); thrift targets waste — re-reading, a whole suite for a small diff, a strong model running plain commands, idle waiting.'
  local phit=0
  local ma='- **Never name a model.** Fable and Haiku are forbidden outright; every spawn inherits the session.'
  local mb='- **Never name a model.** Every spawn inherits the session; Haiku is blocked, and Fable runs only when the owner picks it.'
  local mc='- **Never name a model** — every spawn inherits the session.'
  local mo='- **Size every helper** — pass the model and effort `route` prints on each spawn; Haiku is blocked, and Fable runs only when the owner picks it.'
  local mr='- **Size every helper** — pass the model and effort `route` prints on each spawn; Haiku runs only the kit'"'"'s job runner, and Fable runs only when the owner picks it.'
  local mn='- **Size every helper** — pass the model and effort `route` prints on each spawn; Haiku never runs, and Fable runs only when the owner picks it.'
  local h1='- **Long, mechanical, no judgement in it?** Hand it to the human with 🚩 and ONE paste-ready block:'
  local h2='  one command per line, never `&&` (PowerShell has no chain operators), no placeholders.'
  local n1='- **Long, mechanical, no judgement in it?** Run it yourself, detached: one command per line in a file, then'
  local n2='  `bash ops/polaris bg run <name> --steps <file>` and collect once. 🚩 only what needs a person, only while they are here.'
  local ml='' me='' mt='' mhit=0 hhit=0 hold=0 he='' ht=''
  if grep -qF -e "$ma" -e "$mb" -e "$mc" -e "$mo" -e "$mr" -e "$h1" -e "$p1" -e "$p2" -- "$f" 2>/dev/null; then
    # `|| { mhit=0; hhit=0; }`: under the CLI's set -e a failed write must neither kill heal nor leave a half copy.
    # hold=1: an H1 seen and not yet printed — it changes only if the very next line is H2.
    {
      while :; do
        mt=$'\n'
        IFS= read -r ml || { [ -n "$ml" ] || break; mt=''; }
        me=''
        case "$ml" in *$'\r') me=$'\r'; ml="${ml%$'\r'}";; esac
        if [ "$hold" = 1 ]; then
          hold=0
          if [ "$ml" = "$h2" ]; then printf '%s%s%s%s%s%s' "$n1" "$he" "$ht" "$n2" "$me" "$mt"; hhit=1; continue; fi
          printf '%s%s%s' "$h1" "$he" "$ht"
        fi
        if [ "$hhit" = 0 ] && [ "$ml" = "$h1" ]; then hold=1; he="$me"; ht="$mt"; continue; fi
        if [ "$mhit" = 0 ] && { [ "$ml" = "$ma" ] || [ "$ml" = "$mb" ] || [ "$ml" = "$mc" ] || [ "$ml" = "$mo" ] || [ "$ml" = "$mr" ]; }; then ml="$mn"; mhit=1; fi
        if [ "$phit" = 0 ] && { [ "$ml" = "$p1" ] || [ "$ml" = "$p2" ]; }; then ml="$pn"; phit=1; fi
        printf '%s%s%s' "$ml" "$me" "$mt"
      done < "$f"
      if [ "$hold" = 1 ]; then printf '%s%s%s' "$h1" "$he" "$ht"; fi
    } > "$f.heal-tmp" 2>/dev/null || { mhit=0; hhit=0; phit=0; }
    if [ "$mhit$hhit$phit" != 000 ] && mv -f "$f.heal-tmp" "$f" 2>/dev/null; then
      if [ "$mhit" = 1 ]; then note "healed: CLAUDE.md — the model line now says helpers are sized by route (your prose untouched)"; fi
      if [ "$hhit" = 1 ]; then note "healed: CLAUDE.md — the long-command lines now say run it yourself, detached (your prose untouched)"; fi
      if [ "$phit" = 1 ]; then note "healed: CLAUDE.md — the contexts line now names two costs, time and tokens (your prose untouched)"; fi
    else
      rm -f "$f.heal-tmp" 2>/dev/null || true
    fi
  fi
  grep -qF "$HEAL_MARK" "$f" 2>/dev/null && return 0
  {
    printf '\n%s\n' "$HEAL_MARK"
    printf '%s\n' '## Token efficiency — the first property'
    printf '%s\n' ''
    printf '%s\n' 'A run spends two things of the owner'"'"'s: time and tokens. Finish the task, prove it, waste neither — the'
    printf '%s\n' 'lookup ladder and the ask-first rule live in the POLARIS block above (FEWEST HOPS).'
    printf '%s\n' ''
    printf '%s\n' "$pn"
    printf '%s\n' '- **Run the smallest check that proves the change** — never a full suite for a small diff.'
    printf '%s\n' "$mn"
    printf '%s\n' "$n1" "$n2"
    printf '%s\n' ''
    printf '%s\n' 'Added by `polaris heal`. Edit freely — it is appended once and never rewritten.'
  } >> "$f" 2>/dev/null || return 0
  note "healed: CLAUDE.md — appended the efficiency section (once; your prose untouched)"
  return 0
}

cmd_heal() { # heal — repair the configuration efficiency depends on. Safe to run any time.
  [ -f "$CONV" ] || { note "heal: no ops/CONVENTIONS.md — INIT has never run here; nothing to heal"; return 0; }
  heal_models
  heal_claudemd
  # THE KNOWLEDGE BASE (ops/contracts/save-hops.md § 3.1). Every role file says to read .polaris/brain/
  # first, yet only a typed `polaris brain` ever built it — so most repos never had one, and the
  # shortcut chain began with a missing step. heal runs on every update and every live-board install,
  # so it is the one place that reaches them all. ONLY when the folder is absent: an existing brain is
  # kept fresh by done, seal and doctor, never rebuilt here. Inline, no new fn (§ 0.9). The build costs
  # ≈ 10 s once; its own output is swallowed and success is ONE `note` — never `say`, so the
  # installer's quiet-line budget stays intact. A failed build is SILENT and fails nothing: no brain is
  # the status quo, not an error, and the next heal simply tries again.
  if [ ! -d "$PRIMARY/.polaris/brain" ] && "$SELF" brain >/dev/null 2>&1; then
    note "healed: .polaris/brain/ — built the knowledge base every role reads first (git-ignored)"
  fi
  # THE ROOT MAP (never-stall § 16.3). INIT writes `## Where things live` once, so a repo adopted
  # before the map existed never had one — and a cold agent searched where a map would have pointed.
  # heal writes it the way INIT does (`where --write`, in the primary), ONLY when CLAUDE.md exists,
  # holds no map marker, and the map would list at least one item: an empty map is a dead end, and
  # a repo with nothing to list stays byte-identical. Never committed here (INIT's commit, or the
  # owner's) and never a heal failure. The marker test drops a CR exactly as cmd_where's own does.
  local hw_k
  if [ -f "$PRIMARY/CLAUDE.md" ] \
     && ! awk '{ sub(/\r$/, "") } $0 == "<!-- polaris:where -->" { f = 1; exit } END { exit !f }' "$PRIMARY/CLAUDE.md" 2>/dev/null; then
    hw_k="$(_where_items "$PRIMARY" block 2>/dev/null | head -n 1)" || hw_k=0
    case "$hw_k" in ''|*[!0-9]*) hw_k=0;; esac
    if [ "$hw_k" -gt 0 ] && ( cd "$PRIMARY" && cmd_where --write ) >/dev/null 2>&1 \
       && awk '{ sub(/\r$/, "") } $0 == "<!-- polaris:where -->" { f = 1; exit } END { exit !f }' "$PRIMARY/CLAUDE.md" 2>/dev/null; then
      note "healed: CLAUDE.md — wrote the root map (## Where things live, $hw_k items from ops/MAP.md and the folder guides)"
    fi
  fi
  # THE DESIGN BAR (ops/contracts/visual-check.md § v3.15). `ops/DESIGN.md` is written by INIT and by
  # NOTHING else, and INIT runs once — when a repo first adopts POLARIS. So every repo that adopted it
  # before 6.6.0 updates, receives `ops/templates/DESIGN.md`, and never gets the file five role
  # documents point at as "the bar this screen must clear". `heal` is the one mechanism that reaches
  # every installed repo without rewriting anything a human owns, so the copy belongs here.
  # INLINE, no new top-level fn: `ops/tests/api-kit.expected` is a derived golden owned by another
  # lane this sprint, and a new `fn` row would couple two lanes through a golden neither can fix.
  # IF AND ONLY IF ABSENT. `ops/DESIGN.md` is owner-editable state exactly like `ops/CONVENTIONS.md`,
  # and clobbering someone's own design bar on an update is the worst thing this file could do —
  # which is precisely why `install.sh` deliberately never copies it on `$KIT_CODE`. A pre-6.6 kit
  # that has not updated yet carries no template: say nothing. A failed copy: say nothing, rc still
  # 0 — a config nicety must never be the thing that fails an install or an update. ONE `note` on the
  # run that creates it and silence forever after; `say` here would be a new stdout line on an
  # install path and would eat the quiet-line budget the CI tripwire counts.
  # The template is KIT data (shared-kit.md § 14): kit_file — a repo copy still wins, else the kit's.
  # No template anywhere can only mean an incomplete vendored kit, which is told nothing (heal-design
  # pins that with a vendored copy of the CLI).
  local dtpl; dtpl="$(kit_file templates/DESIGN.md)"
  if [ -f "$dtpl" ] && [ ! -f "$OPS/DESIGN.md" ]; then
    cp "$dtpl" "$OPS/DESIGN.md" 2>/dev/null \
      && note "healed: ops/DESIGN.md — the design bar every screen is judged against, installed from the template; fill in its '## THIS PRODUCT' section with one sentence on the look and feel you want, in your own words"
  fi
  # THE LAYOUT VERDICT (save-hops § 0.5). Refresh .polaris/hops-due, the one file `next`, `triage` and
  # the update hint READ to learn whether the layout pass is due — they never run hops themselves.
  # Last, after heal's own work, with exactly the call done and seal make. Never a heal failure; until
  # `hops --due` ships it has nothing to run and stays a silent no-op. The tune-up's verdict
  # (.polaris/tune-due, tune.md § 2) follows it the same way, read by the same three — a silent no-op
  # until `tune` ships.
  "$SELF" hops --due >/dev/null 2>&1 || true
  "$SELF" tune >/dev/null 2>&1 || true
  say "heal: configuration checked"
  return 0
}

# ------------------------------------------------------------------ interview (6.4.0)
# The first-run interview, as DATA (ops/contracts/first-run.md § 2). Installing POLARIS used to ask
# nothing: `voice:` was guessed by INIT, `claim:` defaulted, and the vendored /i-have-adhd skill
# stayed a secret unless someone read PROTOCOL § VOICE. The questions live in ops/KEYS.tsv's fifth
# column, `ask`, on exactly the rows a repo cannot derive — so they can never drift from the keys
# they set, and there are never more of them than the registry carries (three in 6.4.0; the model
# asks them in ONE round, never more than four). `interview` prints what is still unanswered as
# QUESTION/OPTION lines; `--set` validates every answer against the row's options before writing
# any of them; `--pending` is the one-line probe doctor and the explicit `update` epilogue print.
# A stub (`# key:`) counts as answered — "known and deliberately unset", the same test doctor's
# drift line uses — so one `adopt` run silences the interview on purpose. An unanswered question
# leaves its key UNSET: unset has a documented effective default, and a recorded guess is worse
# than no value. NEVER reached from `update --auto`, which stays exactly one pinned line.

interview_pending() { # stdout: the unanswered interview keys, ` · `-joined in KEYS.tsv order · rc 0 = some · rc 1 = none, silent
  # Pure — one awk over the two files, no fork beyond it. Doctor's presence test, byte for byte: a
  # live `^key:` line or a `^#[[:space:]]*key:` stub is answered. No registry ⇒ nothing is ever
  # pending; no CONVENTIONS ⇒ the same here (cmd_interview is what dies — the interview writes into
  # it). The first file is matched by NAME, never by `FNR==NR`: an empty CONVENTIONS.md would
  # otherwise hand its turn to the registry's first row.
  # This computer's preferences file is a THIRD input, matched by name too (machine-prefs.md § 4):
  # an ask key it gives a non-blank value is answered — the person already said it once, here. It
  # comes last, so the registry's rows are held and judged in END. No file → the old two-file awk.
  local keys m="${POLARIS_PREFS-$POLARIS_HOME/preferences}"
  keys="$(kit_file KEYS.tsv)"
  [ -f "$keys" ] && [ -f "$CONV" ] || return 1
  [ -n "$m" ] && [ -f "$m" ] || m=""
  awk -F'\t' -v two="${m:+1}" '
    BEGIN { mf = two ? ARGV[ARGC-1] : "" }
    FILENAME == ARGV[1] {
      l = $0; sub(/\r$/, "", l)
      if (l ~ /^#/) sub(/^#[ \t]*/, "", l)
      if (match(l, /^[^: \t]+:/)) seen[substr(l, 1, RLENGTH - 1)] = 1
      next
    }
    mf != "" && FILENAME == mf {
      l = $0; sub(/\r$/, "", l)
      if (l !~ /^#/ && match(l, /^[^: \t]+:/)) {
        s = substr(l, RLENGTH + 1); sub(/^[ \t]*/, "", s)
        if (s !~ /^#/) { sub(/[ \t]#.*$/, "", s); sub(/[ \t]*$/, "", s); if (s != "") seen[substr(l, 1, RLENGTH - 1)] = 1 }
      }
      next
    }
    { sub(/\r$/, "") }
    $1 == "" || $1 ~ /^#/ || $5 == "" { next }
    { row[++n] = $1 }
    END {
      for (i = 1; i <= n; i++) if (!(row[i] in seen)) out = (out == "" ? row[i] : out " · " row[i])
      if (out == "") exit 1; print out
    }
  ' "$CONV" "$keys" ${m:+"$m"}
}

interview_set() { # interview_set <key> <value> — write ONE key into ops/CONVENTIONS.md (temp file + mv, LF kept, never sed -i)
  # Three write modes, decided before a byte moves (the whole file is buffered): a live `^key:` line
  # keeps its place and its trailing `  # …` comment, only the value changes · a `# key:` stub is
  # replaced IN PLACE by a live line carrying the registry's absent-cost as its comment · neither ⇒
  # that same line is appended at the END, after one blank line (which also terminates an
  # unterminated last line, as adopt's marker does). First match wins on both counts, as cfg reads.
  local key="$1" val="$2" keys tmp="$CONV.polaris-tmp"
  keys="$(kit_file KEYS.tsv)"
  awk -F'\t' -v k="$key" -v v="$val" '
    FILENAME == ARGV[1] { sub(/\r$/, ""); if ($1 == k && cost == "") cost = $4; next }
    {
      n++; line[n] = $0; l = $0; sub(/\r$/, "", l)
      if (!live && index(l, k ":") == 1) live = n
      else if (!stub && l ~ /^#/) { s = l; sub(/^#[ \t]*/, "", s); if (index(s, k ":") == 1) stub = n }
    }
    END {
      fresh = k ": " v "   # " cost
      if (live) {
        rest = substr(line[live], length(k) + 2)
        tail = ""; if (match(rest, /[ \t]+#.*$/)) tail = substr(rest, RSTART)
        line[live] = k ": " v tail
      } else if (stub) line[stub] = fresh
      for (i = 1; i <= n; i++) print line[i]
      if (!live && !stub) { print ""; print fresh }
    }
  ' "$keys" "$CONV" > "$tmp" || { rm -f "$tmp"; return 1; }
  mv -f "$tmp" "$CONV"
}

cmd_interview() { # interview [--pending | --init | --set <key>=<value> … [--remember]]
  local keys u='usage: polaris interview [--pending | --init | --set <key>=<value> … [--remember]]'
  local mode=plain pairs="" p key val opts o item vals ok pending x n sets setlist claimval adhdval br skill nl='
'
  local remember=0 m="${POLARIS_PREFS-$POLARIS_HOME/preferences}" have kept
  keys="$(kit_file KEYS.tsv)"
  [ -n "$m" ] && [ -f "$m" ] || m=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --pending) [ "$mode" = plain ] || die "$u"; mode=pending; shift;;
      --init)    [ "$mode" = plain ] || die "$u"; mode=init; shift;;
      --remember) remember=1; shift;;
      --set)     [ "$mode" != pending ] && [ "$mode" != init ] || die "$u"
                 [ $# -ge 2 ] || die "--set needs <key>=<value> — $u"
                 case "$2" in *=*) ;; *) die "--set needs <key>=<value>, not '$2' — $u";; esac
                 mode=set; pairs="$pairs$2$nl"; shift 2;;
      *)         die "unknown flag $1 — $u";;
    esac
  done
  [ "$remember" = 0 ] || [ "$mode" = set ] || die "--remember goes with --set — $u"

  if [ "$mode" = init ]; then
    # Before a repo has any CONVENTIONS (INIT § 2a — first-run.md v2 § A, machine-prefs.md § 8): every
    # ask row this computer's preferences file answers is an ANSWERED line, every other one is asked
    # exactly as plain mode asks it. Nothing else — no tail, rc 0. Layer off or no file → all asked.
    #   ANSWERED<TAB><key><TAB><value><TAB>machine
    [ -f "$keys" ] || die "no ops/KEYS.tsv here — this install predates the key registry; it ships with:  ops/polaris update"
    awk -F'\t' -v two="${m:+1}" '
      BEGIN { mf = two ? ARGV[1] : "" }
      mf != "" && FILENAME == mf {
        l = $0; sub(/\r$/, "", l)
        if (l !~ /^#/ && match(l, /^[^: \t]+:/)) {
          k = substr(l, 1, RLENGTH - 1); s = substr(l, RLENGTH + 1); sub(/^[ \t]*/, "", s)
          if (s !~ /^#/) { sub(/[ \t]#.*$/, "", s); sub(/[ \t]*$/, "", s); if (s != "" && !(k in ans)) ans[k] = s }
        }
        next
      }
      { sub(/\r$/, "") }
      $1 == "" || $1 ~ /^#/ || $5 == "" { next }
      $1 in ans { printf "ANSWERED\t%s\t%s\tmachine\n", $1, ans[$1]; next }
      {
        m = split($5, part, "|")
        printf "QUESTION\t%s\t%s\n", $1, part[1]
        for (i = 2; i <= m; i++) {
          eq = index(part[i], "=")
          printf "OPTION\t%s\t%s\t%s%s\n", $1, substr(part[i], eq + 1), substr(part[i], 1, eq - 1), (i == 2 ? "\tdefault" : "")
        }
      }
    ' ${m:+"$m"} "$keys"
    return 0
  fi

  [ -f "$CONV" ] || die "no ops/CONVENTIONS.md — INIT has never run here; the interview writes into it (bash ops/polaris role INIT)"

  if [ "$mode" = pending ]; then
    # the probe doctor and update print — rc 1 + the one line when anything is unanswered, else silent
    if pending="$(interview_pending)"; then
      note "preferences never set here: $pending — one round of questions: ops/polaris interview"
      return 1
    fi
    return 0
  fi

  if [ "$mode" = plain ]; then
    # the questions as DATA, in KEYS.tsv order — the model turns them into ONE AskUserQuestion:
    #   QUESTION<TAB><key><TAB><question>
    #   OPTION<TAB><key><TAB><value><TAB><label>[<TAB>default]      (`default` marks the first option)
    pending="$(interview_pending)" || { say "every preference is set — nothing to ask"; return 0; }
    awk -F'\t' -v pend="$pending" '
      BEGIN { m = split(pend, arr, " · "); for (i = 1; i <= m; i++) want[arr[i]] = 1 }
      { sub(/\r$/, "") }
      $1 == "" || $1 ~ /^#/ || $5 == "" || !($1 in want) { next }
      {
        m = split($5, part, "|")
        printf "QUESTION\t%s\t%s\n", $1, part[1]
        for (i = 2; i <= m; i++) {
          eq = index(part[i], "=")
          printf "OPTION\t%s\t%s\t%s%s\n", $1, substr(part[i], eq + 1), substr(part[i], 1, eq - 1), (i == 2 ? "\tdefault" : "")
        }
      }
    ' "$keys"
    # the tail names every pending key with its default filled in, so the answer is one paste away
    x="$(awk -F'\t' -v pend="$pending" '
      BEGIN { m = split(pend, arr, " · "); for (i = 1; i <= m; i++) want[arr[i]] = 1 }
      { sub(/\r$/, "") }
      $1 == "" || $1 ~ /^#/ || $5 == "" || !($1 in want) { next }
      { split($5, part, "|"); d = part[2]; sub(/^[^=]*=/, "", d); n++; s = s " --set " $1 "=" d }
      END { print n s }
    ' "$keys")"
    n="${x%% *}"; sets="${x#* }"
    note "$n preference(s) never set here — ask them in ONE round (never more than 4 questions), then: ops/polaris interview $sets"
    return 0
  fi

  # --set: ALL-OR-NOTHING — every pair is validated against the registry before any write, then the
  # two preconditions in order (a feat/* branch, then a claim-branch answer with no origin to share
  # the board through), and only then the writes. A valid answer is one of the row's option VALUES.
  [ -f "$keys" ] || die "no ops/KEYS.tsv here — this install predates the key registry; it ships with:  ops/polaris update"
  claimval=""; adhdval=""; setlist=""
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    key="${p%%=*}"; val="${p#*=}"
    opts="$(awk -F'\t' -v k="$key" '{ sub(/\r$/, "") } $1 == k && $5 != "" { print $5; exit }' "$keys")"
    if [ -z "$opts" ]; then
      x="$(awk -F'\t' '{ sub(/\r$/, "") } $1 != "" && $1 !~ /^#/ && $5 != "" { s = (s == "" ? $1 : s " · " $1) } END { print s }' "$keys")"
      die "interview: '$key' is not an interview key ($x)"
    fi
    o="${opts#*|}"; vals=""; ok=0
    while [ -n "$o" ]; do
      case "$o" in *\|*) item="${o%%|*}"; o="${o#*|}";; *) item="$o"; o="";; esac
      item="${item#*=}"
      vals="${vals:+$vals | }$item"
      [ "$val" = "$item" ] && ok=1
    done
    [ "$ok" = 1 ] || die "interview: $key takes $vals, not '$val'"
    case "$key" in claim) claimval="$val";; adhd) adhdval="$val";; esac
    setlist="${setlist:+$setlist · }$key: $val"
  done <<EOF
$pairs
EOF
  [ -n "$setlist" ] || die "$u"
  br="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  case "$br" in feat/*) die "interview --set runs on $BASE only";; esac
  if [ "$claimval" = claim-branch ] && ! has_remote; then
    die "claim-branch needs an origin remote — git remote add origin <url> first; nothing written"
  fi
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    interview_set "${p%%=*}" "${p#*=}" || die "could not write $CONV — nothing else was changed"
  done <<EOF
$pairs
EOF
  # The one answer with a side effect: `adhd: on` lets the vendored skill fire on its own by flipping
  # the opt-in flag in the REPO's copy — never the kit's (ops/tests/adhd-skill-installed pins that
  # one at `true`). install.sh re-applies the flip on every update from the CONVENTIONS line, so the
  # answer outlives the copy. Temp file + mv, as install.sh does it; a missing copy is a note, not a
  # failure — the preference is recorded, and the next update installs the file it applies to.
  if [ -n "$adhdval" ]; then
    skill="$PRIMARY/.claude/skills/i-have-adhd/SKILL.md"
    if [ ! -f "$skill" ]; then
      note "⚠ .claude/skills/i-have-adhd/SKILL.md is not installed here — run: bash ops/polaris update"
    elif [ "$adhdval" = on ]; then
      sed 's/^disable-model-invocation: true$/disable-model-invocation: false/' "$skill" > "$skill.polaris-tmp" \
        && mv -f "$skill.polaris-tmp" "$skill" || rm -f "$skill.polaris-tmp"
    else
      sed 's/^disable-model-invocation: false$/disable-model-invocation: true/' "$skill" > "$skill.polaris-tmp" \
        && mv -f "$skill.polaris-tmp" "$skill" || rm -f "$skill.polaris-tmp"
    fi
  fi
  say "set $setlist"
  note "review, then commit ops/CONVENTIONS.md — nothing was committed for you"
  # --remember (machine-prefs.md § 8): each answer this computer's preferences file has no non-blank
  # line for is recorded there through prefs_put, so the next project's `interview --init` asks
  # nothing. A line it already has is never overwritten. Layer off → nothing written, nothing said.
  if [ "$remember" = 1 ] && [ -n "${POLARIS_PREFS-$POLARIS_HOME/preferences}" ]; then
    have=" "
    [ -n "$m" ] && have=" $(awk '
      { l = $0; sub(/\r$/, "", l) }
      l !~ /^#/ && match(l, /^[^: \t]+:/) {
        s = substr(l, RLENGTH + 1); sub(/^[ \t]*/, "", s)
        if (s !~ /^#/) { sub(/[ \t]#.*$/, "", s); sub(/[ \t]*$/, "", s); if (s != "") printf "%s ", substr(l, 1, RLENGTH - 1) }
      }' "$m") "
    kept=""
    while IFS= read -r p; do
      [ -n "$p" ] || continue
      case "$have" in *" ${p%%=*} "*) continue;; esac
      prefs_put "${p%%=*}" "${p#*=}" && kept="${kept:+$kept · }${p%%=*}: ${p#*=}"
    done <<EOF
$pairs
EOF
    [ -z "$kept" ] || note "remembered on this computer for every new project: $kept"
  fi
}

# ------------------------------------------------------------------ slim (5.21.0)
# THE LARGEST SINGLE TOKEN LINE ITEM IN A POLARIS RUN, and it is not POLARIS.
#
# Every skill, agent and command definition installed under ~/.claude contributes its `name:` and
# `description:` frontmatter to the SYSTEM PROMPT of every session — and of every subagent that
# session spawns. It is paid whether or not anything ever invokes it. Measured on the author's
# machine 2026-07-26: 251 definition files totalling 34,119 B (~8,500 tokens) per context, of which
# ~28,568 B (~7,100 tokens) belonged to families POLARIS never names once — claude-flow's 98 agent
# definitions, its 88 slash commands, and the agentdb/sparc/v3-*/github-*/flow-nexus skill sets.
# A conductor run spawns 6-8 contexts, so that was 43k-57k tokens per run of pure passenger weight.
# Re-measured on the same machine 2026-09-14: 223 / 29,124 B / 7,281 tok. Both figures stay, both
# dated — the tax is a moving number and an undated one reads as a fact (self-skills.md § 0 OPEN-7).
#
# The counter has ONE exception, and it is the reason POLARIS can write skills for a repo at all:
# a definition whose frontmatter carries `disable-model-invocation: true` is never offered to the
# model, never reaches a system prompt, and so counts 0 B below. That is what `ops/polaris skill`
# builds on — every skill it writes is born with `disable-model-invocation: true` and costs this
# repo nothing until a human promotes it onto a 1,600 B shelf. slim_scan and skills.sh::skill_bytes
# implement that rule with the same awk so the two numbers can never disagree.
#
# Note what this command does NOT do: it never guesses at value. It reports bytes, names the
# owner of every byte, and moves nothing unless asked. `--apply` MOVES into an archive tree and
# `--restore` moves back — POLARIS does not delete a human's files (house rule: archive, never
# delete), and the archive mirrors the original relative path so restore needs no manifest.
#
# It is also deliberately NOT run by the installer with --apply. Silently emptying someone's skill
# directory because a tool decided the skills were unused is exactly the kind of confident,
# irreversible helpfulness this kit exists to avoid. install.sh prints the REPORT; the human acts.

claude_home() { printf '%s' "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"; }

slim_scan() { # emit one TAB line per definition: bytes<TAB>keep|drop<TAB>name<TAB>relpath
  # ONE awk pass over every definition file, and one `cat` for the corpus. The first shape of this
  # function forked awk + wc + basename per file and grepped the role files per file — ~500 forks,
  # MEASURED at 1m52s for a command whose entire job is to report a number. (It also crashed:
  # `grep -qriF` over a directory ABORTS on Git Bash.) Same lesson as the 5.20.0 startup work —
  # a fork inside a loop is invisible in a profile that only names functions. Now: 2 forks total.
  #
  # Corpus first (NR==FNR), then the definitions. Relative paths are emitted so --apply/--restore
  # can mirror them and need no manifest file.
  local ch tmp oldifs
  ch="$(claude_home)"
  tmp="$(mktemp)" || return 1
  cat "$(kit_file roles)"/*.md "$PRIMARY/CLAUDE.md" "$(kit_file PROTOCOL.md)" "$CONV" 2>/dev/null \
    | tr '[:upper:]' '[:lower:]' > "$tmp"
  { find "$ch/skills"   -name 'SKILL.md' 2>/dev/null
    find "$ch/agents"   -name '*.md'     2>/dev/null
    find "$ch/commands" -name '*.md'     2>/dev/null
  } > "$tmp.f"
  # Newline-split, never word-split: a Claude home under "C:\Users\First Last" would otherwise
  # shatter every path into fragments and awk would report every one of them as missing.
  oldifs="$IFS"; IFS='
'
  # shellcheck disable=SC2046
  set -- $(cat "$tmp.f")
  IFS="$oldifs"
  [ $# -gt 0 ] || { rm -f "$tmp" "$tmp.f" 2>/dev/null; return 0; }
  awk -v ch="$ch/" '
    NR==FNR { corpus = corpus $0 "\n"; next }          # file 1: everything POLARIS itself writes
    FNR==1 { emit(); rel=FILENAME; sub("^" ch, "", rel)
             # A skill is identified by its DIRECTORY (skills/foo/SKILL.md); an agent or command by
             # its basename. Get this wrong and you archive "SKILL" 37 times, matching nothing.
             if (rel ~ /^skills\//) { name=rel; sub(/^skills\//,"",name); sub(/\/.*$/,"",name) }
             else { name=rel; sub(/^.*\//,"",name); sub(/\.md$/,"",name) }
             skip = (rel ~ /^\.polaris-archived\//)    # already archived — not injected any more
             b=0; fm=0; p=0; done_fm=0; hidden=0 }
    # Only name: and description: reach a system prompt; the body loads on demand and costs nothing
    # until invoked. Continuation lines of a folded description count — a 6-line YAML description
    # is 6 lines of every prompt — which is why this tracks a `p` flag instead of matching 2 lines.
    !done_fm {
      if (FNR==1 && $0 ~ /^---/) { fm=1; next }
      if (fm && $0 ~ /^---/)     { done_fm=1; next }
      # ONE clause, and it carries the whole tier-0 idea (ops/contracts/self-skills.md, 6.5.0): a
      # definition the model cannot invoke contributes NOTHING to a system prompt, so it costs 0 B
      # here. `disable-model-invocation: true` is therefore the cheapest shelf space there is — it
      # is how a skill can be born, live and be read by name without ever taxing a session. Same
      # rule, same awk, as skills.sh::skill_bytes: ONE counter, two callers, and `skill budget` and
      # `slim` can never disagree about the same file (self-skills.md Invariant 2 — the fast tier
      # proves it on shared fixtures). Change this clause, change that one.
      if (fm && $0 ~ /^disable-model-invocation:[ \t]*true[ \t\r]*$/) { hidden=1 }
      if (fm && $0 ~ /^(name|description):/) { p=1; b += length($0)+1; next }
      if (fm && p && $0 ~ /^[A-Za-z_-]+:/)   { p=0 }
      if (fm && p)                           { b += length($0)+1 }
    }
    END { emit() }
    # THREE classes, not two, and the difference is the whole safety argument.
    #
    #   keep  — POLARIS names it, or it is on the hard-keep list. Never touched.
    #   drop  — positively IDENTIFIED as claude-flow / RuFlo V3 machinery. Only these are archived.
    #   other — POLARIS never names it, but nothing here recognises it either. REPORTED, NOT MOVED.
    #
    # `other` exists because "POLARIS does not mention it" is a terrible reason to hide a human'"'"'s
    # tools. The first cut of this classifier had two classes and would have archived
    # apple-design, frontend-design, emil-design-eng and make-interfaces-feel-better — craft skills
    # the human installed on purpose and uses directly. Same deny-by-default contract as
    # ops/hooks/readonly-allow.sh: act only on what you have positively identified, and let
    # everything you merely fail to recognise pass through untouched.
    function emit(   lname, keep, mach) {
      if (rel=="" || skip) { rel=""; return }
      lname = tolower(name)
      keep = (lname=="polaris" || lname=="polaris-install" || lname=="i-have-adhd" \
              || lname ~ /^superpowers/ || lname=="using-superpowers" \
              || index(corpus, lname) > 0)
      # The claude-flow / RuFlo V3 install, by family. ~/.claude/agents/ and ~/.claude/commands/ are
      # that product wholesale — 98 agent definitions and 88 slash commands, none of which POLARIS
      # has ever called. The skill families are named individually so a look-alike name a human
      # chose for their own skill does not get swept up by a wildcard.
      mach = (rel ~ /^agents\// || rel ~ /^commands\// \
              || lname ~ /^(agentdb|reasoningbank|sparc|swarm|v3|flow-nexus|github)-/ \
              || lname=="hooks-automation" || lname=="stream-chain" || lname=="verification-quality")
      printf "%d\t%s\t%s\t%s\n", (hidden ? 0 : b), (keep ? "keep" : (mach ? "drop" : "other")), name, rel
      rel=""
    }
  ' "$tmp" "$@"
  rm -f "$tmp" "$tmp.f" 2>/dev/null || true
}

cmd_slim() { # slim [--apply | --restore] — the per-context token tax, measured and recoverable.
  local mode="${1:-}" ch arc scan kept dropped nk nd f rel dst n=0
  case "$mode" in ''|--apply|--restore) ;; *) die "usage: polaris slim [--apply | --restore]";; esac
  ch="$(claude_home)"; arc="$ch/.polaris-archived"
  [ -d "$ch" ] || die "no Claude config directory at $ch — nothing to measure"

  if [ "$mode" = "--restore" ]; then
    [ -d "$arc" ] || { say "nothing archived — $arc does not exist"; return 0; }
    while IFS= read -r f; do
      [ -f "$f" ] || continue
      rel="${f#"$arc"/}"; dst="$ch/$rel"
      mkdir -p "$(dirname "$dst")" && mv "$f" "$dst" && n=$((n + 1))
    done <<EOF
$(find "$arc" -type f 2>/dev/null)
EOF
    find "$arc" -type d -empty -delete 2>/dev/null || true
    say "restored $n definition(s) to $ch — re-run \`polaris slim\` to see the tax return"
    return 0
  fi

  scan="$(slim_scan)"
  [ -n "$scan" ] || { say "no skill/agent/command definitions found under $ch"; return 0; }
  eval "$(printf '%s\n' "$scan" | awk -F'\t' '
    { b[$2]+=$1; n[$2]++ }
    END { printf "kept=%d nk=%d dropped=%d nd=%d other=%d no=%d\n",
            b["keep"]+0, n["keep"]+0, b["drop"]+0, n["drop"]+0, b["other"]+0, n["other"]+0 }')"

  printf 'CONTEXT TAX — bytes every session AND every subagent pays before any work\n'
  printf '  source: %s\n\n' "$ch"
  printf '  %-46s %8s %7s\n' 'claude-flow machinery, by family' 'bytes' '~tokens'
  # Grouped by family, because the decision is never about one file — it is "do I need the whole
  # agentdb set". Family = the leading path segment under skills/agents/commands.
  printf '%s\n' "$scan" | awk -F'\t' '$2=="drop"{
      split($4,p,"/"); fam=(p[1]=="skills"? "skills/" p[2] : p[1] "/" (p[3]!=""?p[2]:"*"))
      b[fam]+=$1 } END{ for (k in b) printf "%d\t%s\n", b[k], k }' \
    | sort -rn | head -12 \
    | while IFS=$'\t' read -r b fam; do printf '  %-46s %8d %7d\n' "$fam" "$b" "$((b / 4))"; done

  printf '\n  %-46s %8d %7d   (%d files)\n' 'MACHINERY — archived by --apply'   "$dropped" "$((dropped / 4))" "$nd"
  printf '  %-46s %8d %7d   (%d files)\n'   'referenced by POLARIS — kept'      "$kept"    "$((kept / 4))"    "$nk"
  printf '  %-46s %8d %7d   (%d files)\n'   'unrecognised — kept, never moved'  "$other"   "$((other / 4))"   "$no"
  printf '  %-46s %8d %7d\n'                'total paid per context'            "$((kept + dropped + other))" "$(((kept + dropped + other) / 4))"
  printf '\n  A conductor run spawns 6-8 contexts: %d-%d tokens recoverable per run.\n' \
    "$((dropped / 4 * 6))" "$((dropped / 4 * 8))"

  if [ "$mode" != "--apply" ]; then
    printf '\n'
    note "report only — nothing moved. To recover the machinery:  polaris slim --apply"
    note "always reversible:                                      polaris slim --restore"
    note "the 'unrecognised' rows are YOUR skills — slim never moves what it cannot identify"
    return 0
  fi

  printf '\n'
  while IFS=$'\t' read -r b keepdrop name rel; do
    [ "$keepdrop" = "drop" ] || continue
    f="$ch/$rel"; [ -f "$f" ] || continue
    dst="$arc/$rel"
    mkdir -p "$(dirname "$dst")" && mv "$f" "$dst" && n=$((n + 1))
  done <<EOF
$(printf '%s\n' "$scan")
EOF
  find "$ch/skills" "$ch/agents" "$ch/commands" -type d -empty -delete 2>/dev/null || true
  mkdir -p "$arc"
  cat > "$arc/RESTORE.md" <<EOF
# POLARIS archive — $n definition(s) moved out of the system prompt

These were skill/agent/command definitions under $ch that no POLARIS role, CLAUDE.md, PROTOCOL.md
or CONVENTIONS.md ever names. Their frontmatter was being injected into every session and every
subagent. Nothing was deleted; the tree below mirrors the original relative paths.

Put every one of them back:

    bash ops/polaris slim --restore

Restoring one by hand works too — move it back to the same relative path under $ch.
EOF
  say "archived $n definition(s) → $arc  ·  ~$((dropped / 4)) tokens per context recovered"
  note "reversible: polaris slim --restore   ·   details: $arc/RESTORE.md"
  note "restart your agent session for the smaller system prompt to take effect"
}

_settings_sweep() { # _settings_sweep <settings.json> — sweep POLARIS out of one Claude Code settings file:
  # every hook entry whose command names ops/hooks/ (every event) and `outputStyle: polaris`; every
  # foreign entry is kept, a file left with nothing is removed. Moved out of cmd_uninstall unchanged
  # (shared-kit.md § 7) so `migrate` sweeps with the SAME code. Prints what uninstall always printed.
  local SJ="$1" PY=""
  python3 -c pass >/dev/null 2>&1 && PY=python3 || { python -c pass >/dev/null 2>&1 && PY=python; } || true
  # Widened past `ownership-guard` in 5.23.0: a repo whose guard entry was already gone would
  # otherwise keep a dangling "outputStyle" pointing at a style this command just deleted.
  # Widened again in 6.2.0, past PreToolUse: POLARIS now ships Stop, SessionStart and
  # UserPromptSubmit hooks too, and a Stop entry left pointing at the deleted ops/hooks/ would
  # error on EVERY turn in that repo, forever. Identity is the `ops/hooks/` PATH — exactly what
  # install.sh merges by (install.sh:293-306) — so every event is swept and every foreign entry,
  # whatever it runs, is kept.
  if [ -f "$SJ" ] && grep -qE 'ops[/\]hooks|"outputStyle"' "$SJ" 2>/dev/null; then
    if [ -n "$PY" ]; then
      "$PY" - "$SJ" <<'EOF'
import json, re, sys
p = sys.argv[1]
d = json.load(open(p))
ours = re.compile(r"ops/hooks/")                          # PATH, never a basename — install.sh's rule
mine = lambda e: isinstance(e, dict) and any(
    isinstance(c, dict) and ours.search(str(c.get("command", "")).replace("\\", "/"))
    for c in (e.get("hooks") or []))                      # backslashes folded: Windows commands match too
h = d.get("hooks", {})
if isinstance(h, dict):
    for ev in list(h):                                    # EVERY event: Stop, SessionStart, PreToolUse …
        keep = [e for e in h[ev] if not mine(e)] if isinstance(h[ev], list) else h[ev]
        if keep: h[ev] = keep                             # keep every hook that isn't ours
        else:    h.pop(ev, None)                          # an event with nothing left goes too
if not h: d.pop("hooks", None)
if d.get("outputStyle") == "polaris":
    d.pop("outputStyle", None)                            # only OUR value — a style they chose is theirs
if d: open(p, "w").write(json.dumps(d, indent=2) + "\n")
else: __import__("os").remove(p)                          # the file held nothing but our hook
EOF
      say ".claude/settings.json: guard hook + output style removed (your other hooks kept)"
    else
      note "⚠ python unavailable — remove the ownership-guard hook from .claude/settings.json by hand"
    fi
  fi
}

cmd_uninstall() { # remove POLARIS from this repo. Destructive, explicit, and reversible only by git.
  # Re-exec from a copy FIRST: we are about to delete ops/polaris, and on Windows you cannot
  # unlink a file that is currently open — bash reads its script lazily, so removing ops/
  # out from under ourselves would fail mid-run and leave the repo half-stripped.
  if [ "${POLARIS_UNINSTALL_REEXEC:-}" != "1" ]; then
    local tmp; tmp="$(mktemp -d)"
    cp "$SELF" "$tmp/polaris"
    # the copy runs its own lib loader — carry lib/ beside it or it refuses at startup
    cp -R "${SELF%/*}/lib" "$tmp/lib"
    POLARIS_UNINSTALL_REEXEC=1 exec bash "$tmp/polaris" uninstall "$@"
  fi

  local yes="" f n
  [ "${1:-}" = "--yes" ] && yes=1

  # Never strip a repo with work in flight.
  n="$(ls "$BOARD/active" 2>/dev/null | grep -v '^\.gitkeep$' | wc -l | tr -d ' ')"
  [ "$n" = "0" ] || die "$n task(s) still in active/ — finish or release them first (this is unfinished work)"
  n="$(ls "$BOARD/review" 2>/dev/null | grep -v '^\.gitkeep$' | wc -l | tr -d ' ')"
  [ "$n" = "0" ] || die "$n task(s) still in review/ — land or kick them back first"
  # An archive is a worktree that was dirty when it was reaped: those bytes exist NOWHERE else —
  # no branch, no stash, no commit (ops/contracts/worktree-liveness.md). Nothing in the kit ever
  # deletes one, and uninstall is the one command that would take the whole .polaris/ tree with it,
  # so it refuses first and lets the human decide what that work was worth.
  n="$(ls "$PRIMARY/.polaris/wt-archive" 2>/dev/null | grep -c . || true)"
  [ "$n" = "0" ] || die "$n archived worktree(s) in .polaris/wt-archive/ — uncommitted work lives there; move it out (or delete it yourself) before uninstall"
  n="$(git -C "$PRIMARY" worktree list | grep -c '\.polaris[/\\]wt' || true)"
  [ "$n" = "0" ] || die "$n POLARIS worktree(s) still checked out — run: ops/polaris sweep --fix"

  if [ -z "$yes" ]; then
    say "polaris uninstall — this DELETES the following from $PRIMARY:"
    note "ops/                         (board, tasks, contracts, RULES, CONVENTIONS, MAP, SPRINT, telemetry)"
    note "refs/heads/polaris/board     (the board-history branch — deleted locally and, with a remote, on origin)"
    note ".claude/skills/polaris/      (the project skill)"
    note ".claude/skills/i-have-adhd/  (the vendored output-style skill POLARIS installed — MIT,"
    note "                              github.com/ayghri/i-have-adhd; reinstall it standalone with"
    note "                              claude plugin install if you want to keep using it)"
    note ".claude/output-styles/       (polaris.md only — any other style you have is yours and stays)"
    # WHAT UNINSTALL LEAVES BEHIND (ops/contracts/self-skills.md § 0 OPEN-8 and § 8). A skill
    # carrying `metadata.polaris` is not a kit file: `polaris skill propose` wrote it FROM this
    # repo's own history — what keeps going wrong on a surface, its public API, the tests that
    # cover it — so removing POLARIS must not take the repo's knowledge of itself with it. Named
    # here so a human who disagrees can delete one by hand. Identity is the `metadata.polaris`
    # key, never a name prefix, which is why this asks skill_paths rather than matching names.
    local usk usn=0 usl=""
    if command -v skill_paths >/dev/null 2>&1; then
      for usk in "$PRIMARY"/.claude/skills/*/; do
        [ -d "$usk" ] || continue
        usk="${usk%/}"; usk="${usk##*/}"
        skill_paths "$usk" >/dev/null 2>&1 || continue
        usn=$((usn + 1)); usl="${usl:+$usl, }$usk"
      done
    fi
    if [ "$usn" -gt 0 ]; then
      note "$usn skill(s) POLARIS wrote stay — they are this repo's knowledge; rm .claude/skills/<name> by hand"
      note "                              $usl"
    fi
    note "the write-guard hook entry   (.claude/settings.json — your other hooks are kept)"
    note "the managed POLARIS block    (CLAUDE.md — your own content is kept)"
    note "POLARIS lines in .gitignore / .gitattributes · .polaris/ · the lock dir"
    note ""
    note "Nothing is committed — you review the diff, and git still has your history."
    die "re-run with --yes to confirm"
  fi

  # --- CLAUDE.md: the root map first (save-hops.md § 5). `where` wrote it directly below the managed
  # block, so the strip below would keep it — and the separator under it with it. It leaves with
  # POLARIS; absent → silent. Run from the primary, in a subshell: the map lives in the same file the
  # block strip edits, and nothing in a map nicety may stop an uninstall halfway. Folder guides stay —
  # plain Markdown that still helps any reader once POLARIS is gone, and the repo's own.
  ( cd "$PRIMARY" && cmd_where --strip ) >/dev/null 2>&1 || true
  # --- CLAUDE.md: drop only the managed block (+ the separator install.sh wrote after it)
  local CM="$PRIMARY/CLAUDE.md" B='<!-- POLARIS:BEGIN' E='<!-- POLARIS:END -->'
  if [ -f "$CM" ] && grep -qF "$E" "$CM"; then
    awk -v b="$B" 'index($0,b)==1 {exit} {print}' "$CM"  > "$CM.polaris-tmp"
    # Drop the exact separator install.sh wrote after the block ("\n---\n\n"): leading blanks,
    # one ---, then blanks. Restores the user's file to how it looked before we prepended.
    awk -v e="$E" 'after {print} index($0,e)==1 {after=1}' "$CM" | awk '
      s==0 && $0==""    {next}
      s==0 && $0=="---" {s=1; next}
      s==0              {s=2}
      s==1 && $0==""    {next}
      s==1              {s=2}
      s>=2              {print}
    ' >> "$CM.polaris-tmp"
    mv "$CM.polaris-tmp" "$CM"
    if [ -s "$CM" ] && grep -q '[^[:space:]]' "$CM"; then say "CLAUDE.md: managed block removed, your content kept"
    else rm -f "$CM"; say "CLAUDE.md removed (it held nothing but POLARIS)"; fi
  elif [ -f "$CM" ] && grep -q 'POLARIS' "$CM"; then
    note "⚠ CLAUDE.md has an UNMARKED POLARIS block — left as is. Remove it by hand."
  fi

  # --- .claude/: guard hook out of settings.json (mirror of install.sh's merge-in), skill dir
  _settings_sweep "$PRIMARY/.claude/settings.json"
  rm -rf "$PRIMARY/.claude/skills/polaris"
  rm -rf "$PRIMARY/.claude/skills/i-have-adhd"    # vendored by install.sh; see its SOURCE.md
  rm -f  "$PRIMARY/.claude/output-styles/polaris.md"   # ONLY ours — other styles are theirs to keep
  rmdir "$PRIMARY/.claude/output-styles" 2>/dev/null || true
  rm -f  "$PRIMARY/.claude/agents/polaris-reviewer.md"   # ONLY ours (install.sh, review-gate T-452) — other agents are theirs
  rmdir "$PRIMARY/.claude/agents" 2>/dev/null || true
  rmdir "$PRIMARY/.claude/skills" "$PRIMARY/.claude" 2>/dev/null || true   # only if now empty

  # --- the machine's keep-awake registry: THIS repo's registration, and nothing else.
  # The daemon, the two hook scripts and every other repo's entry belong to the MACHINE, and other
  # repos are still using them (ops/contracts/keep-awake.md) — uninstalling one repo deregisters
  # one repo. `awake stop` / `awake disable` is how a human turns the machine-wide half off.
  local awake="${POLARIS_AWAKE_HOME:-$POLARIS_HOME/awake}" cks
  cks="$(printf '%s' "$PRIMARY" | cksum)"; cks="${cks%% *}"
  case "$cks" in ''|*[!0-9]*) ;; *) rm -f "$awake/repos/$cks" 2>/dev/null || true;; esac

  # --- the lines install.sh appended
  local GI="$PRIMARY/.gitignore" GA="$PRIMARY/.gitattributes"
  for f in "$GI" "$GA"; do
    [ -f "$f" ] || continue
    grep -vE '^(polaris-v5/|polaris-v5\.zip|\.polaris/|ops/board/|ops/SPRINT\.md|ops/polaris text eol=lf|ops/VERSION text eol=lf|\*\.sh text eol=lf|ops/board/EVENTS\.ndjson merge=union -text)$' "$f" > "$f.polaris-tmp" || true
    mv "$f.polaris-tmp" "$f"
    grep -q '[^[:space:]]' "$f" || rm -f "$f"
  done

  # --- the board-history ref (ops/contracts/quiet-board.md): local branch, then its origin copy
  git -C "$PRIMARY" update-ref -d "$BOARD_REF" 2>/dev/null || true
  if has_remote; then git -C "$PRIMARY" push -q origin ":$BOARD_REF" 2>/dev/null || true; fi

  rm -rf "$PRIMARY/ops" "$PRIMARY/.polaris" "$LOCKS"
  say "POLARIS uninstalled from $PRIMARY"
  note "review with: git -C \"$PRIMARY\" status   ·   undo with: git -C \"$PRIMARY\" checkout -- ."
}
