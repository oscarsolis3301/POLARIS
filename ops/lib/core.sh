# POLARIS lib/core.sh — shared plumbing sourced by ops/polaris (the lib loader): die/say, cfg,
# telemetry, frontmatter parsing, board mutex/commit/sync, locks, worktree helpers.

die() { printf '⛔ %s\n' "$*" >&2; exit 1; }
say() { printf '✅ %s\n' "$*"; }
note() { printf '   %s\n' "$*"; }

# The one machine home (ops/contracts/machine-prefs.md § 1, doc-server.md § 3): a variable, zero forks.
# CLAUDE_CONFIG_DIR moves it with Claude Code's own home; unset, it is ~/.claude/polaris as always.
POLARIS_HOME="${CLAUDE_CONFIG_DIR:-${HOME:-.}/.claude}/polaris"

cfg() { # cfg <key> <default>  — repo ops/CONVENTIONS.md > this machine's preferences > <default>
  # ONE awk, never a pipeline. The old shape was sed|head|sed|tr|sed — five forks per call, and on
  # Windows/Git Bash a fork costs ~240ms, so every cfg read took ~1.2s. The globals block calls cfg
  # 4+ times on EVERY polaris invocation, and the PreToolUse write-guard invokes polaris TWICE per
  # edit: that alone was ~8s per write against a 10s hook timeout, i.e. the guard was on the edge of
  # failing OPEN and silently dropping the ownership gate. One fork instead of five fixes it.
  # Semantics, per file: first match wins; a blank key carrying only a trailing comment
  # ("lint:   # none") reads EMPTY, not the comment text.
  # The machine layer (ops/contracts/machine-prefs.md § 2-3): a blank or absent repo line falls
  # through to $POLARIS_HOME/preferences (POLARIS_PREFS overrides the path; set-but-empty = off) for
  # the allowlisted person-level keys only — the `ok` literal below, tied to KEYS.tsv's `machine`
  # rows by golden cfg-layers. A repo's non-blank `autonomy:` masks the machine trio. No machine file
  # → no extra fork and the old answer; with one, the SAME single awk reads it by ARGV position (a
  # path through -v loses its backslashes on Windows).
  local v="" c="" m="${POLARIS_PREFS-$POLARIS_HOME/preferences}"
  [ -f "$CONV" ] && c="$CONV"
  [ -n "$m" ] && [ -f "$m" ] || m=""
  [ -n "$c$m" ] && v="$(awk -v k="$1" -v two="${m:+1}" '
    function val(s) { sub(/\r$/,"",s); sub(/^[ \t]*/,"",s); if (s ~ /^#/) return ""
                      sub(/[ \t]#.*$/,"",s); sub(/[ \t]*$/,"",s); return s }
    BEGIN { mf = two ? ARGV[ARGC-1] : ""
            ok = index(" voice adhd autolaunch autolaunch_max builders model_strong model_mid model_cheap effort_strong effort_mid effort_cheap autonomy plan_gate builder_questions evolve_apply drain drain_slices run_max_tasks run_max_minutes run_max_agents run_fix_waves qa_scout qa_parallel landing handover express auto_update notify heavy_slots target_minutes runner model_runner stall_minutes flatline_minutes pulse_minutes reentry reentry_hours reentry_max away_gate bg_retries auto_setup owners idle_warn_minutes idle_minutes job_cap_minutes pace auto_major ", " " k " ")
            trio = index(" plan_gate builder_questions evolve_apply ", " " k " ") }
    mf != "" && FILENAME == mf {
      if (!ok || mask) exit
      if (index($0, k":") == 1) { s = val(substr($0, length(k)+2)); if (s != "") { print s; exit } }
      next }
    trio && index($0, "autonomy:") == 1 && val(substr($0, 10)) != "" { mask = 1 }
    got { next }
    index($0, k":") == 1 { s = val(substr($0, length(k)+2)); if (s != "") { print s; exit }; got = 1; next }
  ' ${c:+"$c"} ${m:+"$m"})"
  [ -n "$v" ] && printf '%s' "$v" || printf '%s' "$2"
}

cfg_boot() { # the three keys the globals block needs, in ONE awk pass — emits shell assignments.
  # Traced 2026-07-25 (Windows/Git Bash): `cfg base` 683ms + `cfg claim` 95ms + `cfg stale_hours`
  # 67ms = 845ms paid by EVERY polaris invocation, including the write-guard on every edit. cfg is
  # already one fork per call (see above); this is one fork for all three. Same first-match-wins and
  # blank-key-with-comment semantics as cfg, so the values are byte-identical to three cfg calls.
  # Values are single-quoted for eval and any embedded quote is stripped: CONVENTIONS.md is repo
  # data, and repo data must never be able to inject shell into the startup path.
  if [ ! -f "$CONV" ]; then
    printf "BASE='main'; CLAIM_MODE='local-lock'; STALE_H='4'\n"; return
  fi
  awk '
    function val(s) {
      sub(/\r$/, "", s); sub(/^[ \t]*/, "", s)
      if (s ~ /^#/) return ""
      sub(/[ \t]#.*$/, "", s); sub(/[ \t]*$/, "", s)
      gsub(/'\''/, "", s)
      return s
    }
    index($0, "base:")        == 1 && b == "" { b = val(substr($0, 6))  }
    index($0, "claim:")       == 1 && c == "" { c = val(substr($0, 7))  }
    index($0, "stale_hours:") == 1 && s == "" { s = val(substr($0, 13)) }
    END {
      printf "BASE='\''%s'\''; CLAIM_MODE='\''%s'\''; STALE_H='\''%s'\''\n",
             (b == "" ? "main" : b), (c == "" ? "local-lock" : c), (s == "" ? "4" : s)
    }
  ' "$CONV"
}

kit_file() { # kit_file <rel> — a KIT file: this repo's copy when it has one, else the kit beside the CLI
  # (ops/contracts/machine-prefs.md § 6, doc-server.md § 2). Repo-first on purpose: the interview,
  # keys-drift and adopt-stub goldens plant a fake ops/KEYS.tsv. Never fails. STATE files (board,
  # CONVENTIONS, MAP, contracts, RULES, SURFACES, SPRINT, tests) stay on $OPS — never this.
  if [ -e "$OPS/$1" ]; then printf '%s\n' "$OPS/$1"; else printf '%s\n' "$OPS_DIR/$1"; fi
}

prefs_put() { # prefs_put <key> <value> — write ONE key into this computer's preferences file
  # (machine-prefs.md § 1, § 6). An existing live `key:` line keeps its place and its ` # …` tail and
  # only its value changes; else `key: value` is appended (awk prints every record with its newline,
  # so a missing trailing newline is ensured first). No file → it and its folder are created, headed
  # by the one comment line below. Temp file + mv, never sed -i; the written line is LF.
  # rc 1 and NO write: the layer is off (POLARIS_PREFS set but empty), or the key is not a
  # `machine`/`seed` row of KEYS.tsv (column 6). Validating the VALUE is the caller's job.
  local key="${1:?usage: prefs_put <key> <value>}" m="${POLARIS_PREFS-$POLARIS_HOME/preferences}" keys src hdr="" tmp
  [ -n "$m" ] || return 1
  keys="$(kit_file KEYS.tsv)"
  [ -f "$keys" ] || return 1
  case "$(awk -F'\t' -v k="$key" '{ sub(/\r$/, "") } $1 == k { print $6; exit }' "$keys")" in
    machine|seed) ;;
    *) return 1;;
  esac
  if [ -f "$m" ]; then src="$m"
  else
    mkdir -p "$(dirname -- "$m")" 2>/dev/null || return 1
    src=/dev/null; hdr=1
  fi
  tmp="$m.polaris-tmp.$$"
  # the value and the header ride ENVIRON, never -v (which would eat a backslash); the machine file
  # rides ARGV for the same reason
  if PP_V="${2-}" PP_H="# POLARIS machine preferences — one key: value per line; a repo's ops/CONVENTIONS.md line beats this file" \
     awk -v k="$key" -v hdr="$hdr" '
    BEGIN { v = ENVIRON["PP_V"]; if (hdr) print ENVIRON["PP_H"] }
    !done && index($0, k":") == 1 {
      r = substr($0, length(k) + 2); sub(/\r$/, "", r); t = ""
      if (match(r, /[ \t]+#.*$/)) t = substr(r, RSTART)
      else { sub(/^[ \t]*/, "", r); if (r ~ /^#/) t = " " r }
      print k ": " v t; done = 1; next }
    { print }
    END { if (!done) print k ": " v }
  ' "$src" > "$tmp" && mv -f "$tmp" "$m"; then return 0; fi
  rm -f "$tmp"
  return 1
}

who() { # memoize the actor id — `hostname` costs ~524ms on Windows/Git Bash.
  # It used to be computed eagerly in the globals block, so every `find`, every `check` and every
  # write-guard invocation paid half a second for a string only the MUTATION paths ever read
  # (evt, lock_take, claim_branch, set_fm owner, the release note). Call who() before using $WHO.
  [ -n "${WHO:-}" ] || WHO="${USER:-${USERNAME:-unknown}}@$(hostname 2>/dev/null || echo host)"
}

# ------------------------------------------------------------- model routing
tier_for() { # tier_for <points> <risk> — echo exactly ONE tier word (ops/contracts/model-routing.md):
  # risk ≠ normal → strong (risk dominates points) · points ≥5 → strong · ≤1 → cheap · else mid.
  # Empty or non-numeric points → mid, NEVER an error — callers pass frontmatter as-is. Pure bash,
  # zero forks: core.sh rides the write-guard's hot path.
  local p="${1:-}" r="${2:-normal}"
  [ "$r" = "normal" ] || { printf 'strong'; return 0; }
  case "$p" in ''|*[!0-9]*) printf 'mid'; return 0;; esac
  if [ "$p" -ge 5 ]; then printf 'strong'
  elif [ "$p" -le 1 ]; then printf 'cheap'
  else printf 'mid'; fi
  return 0
}
# --------------------------------------------------------------- test depth
_depth_globs() { # _depth_globs <skip|look|ui> — the ONE place the test_skip / test_look / test_ui
  # defaults are spelled (walk-away § 6). Prints the composed list on one line, never expanded:
  # unset → the default · `-` → nothing · `+ <globs>` → the default, then <globs> · anything else →
  # that value verbatim, as before. ui's default is the ui file types plus the COMPOSED look list.
  # Callers word-split it under `set -f`. rc 0 always.
  local k="${1:-}" d v
  case "$k" in
    skip) d='*.md docs/** *.txt LICENSE*';;
    look) d='*.css *.scss *.less *.svg *.png *.jpg *.jpeg *.gif *.webp *.ico *.avif *.bmp *.woff *.woff2 *.ttf *.otf *.eot *.sass *.styl *.pcss';;
    ui)   v="$(_depth_globs look)"; d="*.tsx *.jsx *.vue *.svelte *.html *.astro${v:+ $v}";;
    *)    return 0;;
  esac
  v="$(cfg "test_$k" "")"
  case "$v" in
    '') v="$d";;
    -)  v="";;
    +)  v="$d";;
    '+ '*) v="${v#+ }"; v="$d${v:+ $v}";;
  esac
  printf '%s' "$v"
  return 0
}
_depth_test_globs() { # _depth_test_globs — every SURFACES.tsv row's `tests` column, space-joined,
  # in file order (nothing when there are no rows). One read of the memoized table.
  local row rest t out=""
  while IFS= read -r row; do
    [ -n "$row" ] || continue
    rest="${row#*$POLARIS_TAB}"; [ "$rest" != "$row" ] || continue
    t="${rest%%$POLARIS_TAB*}"
    [ -n "$t" ] && [ "$t" != "-" ] || continue
    case " $out " in *" $t "*) ;; *) out="${out:+$out }$t";; esac
  done <<EOF
$(surfaces_lines)
EOF
  printf '%s' "$out"
  return 0
}
_depth_is_test() { # _depth_is_test <path> [<tests glob>…] — rc 0 when <path> is a test file:
  # `*.test.*`, `*.spec.*`, or under one of the given SURFACES tests globs (walk-away § 6). Zero forks.
  local p="${1:-}"; shift
  case "$p" in *.test.*|*.spec.*) return 0;; esac
  [ $# -gt 0 ] || return 1
  owned_match "$p" "$@"
}
depth_for() { # depth_for [<taskfile>…] < <paths, one per line> — ONE line "<depth><TAB><why>" on
  # stdout (ops/contracts/test-depth.md § 2, § v2.2); depth ∈ none | look | ui | scoped | full. rc 0 ALWAYS —
  # never dies, callers pass board data as-is. PURE: no writes to the repo, no git — stdin + the
  # (read-only) task files are the whole input; the one temp file below is scratch for
  # surface_select_cmd's paths-file argument and never touches tracked state.
  # `risk: high` no longer forces depth (one-yes.md § 3). A taskfile's `test_depth:` can only RAISE depth — anything but `full` is a
  # no-op here, same as unset — except `ui`, which lets a bigger task qualify for ui (§ v2.2 rule 4).
  local tf id td skip_raw look_raw p nl nonskip="" nonlook="" lookn=0 csf sel rc ui_raw uin uiok uinf uitf uiid
  local tglobs hastest=0
  nl=$'\n'
  for tf in "$@"; do
    [ -f "$tf" ] || continue
    id="$(fm_get id "$tf")"; [ -n "$id" ] || id="$(basename "$tf" .md)"
    td="$(fm_get test_depth "$tf")"
    [ "$td" = "full" ] && { printf 'full\t%s\n' "test_depth: full on $id"; return 0; }
  done
  skip_raw="$(_depth_globs skip)"
  look_raw="$(_depth_globs look)"
  tglobs="$(_depth_test_globs)"
  # every glob list below is word-split unexpanded: a root README.md must not turn `*.md` into itself
  case $- in *f*) uinf=1;; *) uinf=0; set -f;; esac
  # walk-away § 6: an edited test file is never small — it skips neither test_skip nor test_look nor
  # qualifies for ui; it goes to test_select_for like any code path (scoped when that can narrow it)
  while IFS= read -r p || [ -n "$p" ]; do
    [ -z "$p" ] && continue
    if _depth_is_test "$p" $tglobs; then hastest=1
    elif [ -n "$skip_raw" ] && owned_match "$p" $skip_raw; then continue; fi
    nonskip="${nonskip:+$nonskip$nl}$p"
  done
  [ -n "$nonskip" ] || { [ "$uinf" -eq 1 ] || set +f; printf 'none\t%s\n' "only test_skip paths"; return 0; }
  while IFS= read -r p; do
    [ -z "$p" ] && continue
    if [ -n "$look_raw" ] && owned_match "$p" $look_raw && ! _depth_is_test "$p" $tglobs; then
      lookn=$((lookn+1)); continue
    fi
    nonlook="${nonlook:+$nonlook$nl}$p"
  done <<EOF
$nonskip
EOF
  [ -n "$nonlook" ] || { [ "$uinf" -eq 1 ] || set +f; printf 'look\t%s\n' "only look paths ($lookn)"; return 0; }
  # depth ui (test-depth.md § v2.2): every remaining path is a UI file AND every task is 1-2 points
  # (or carries test_depth: ui) with risk: normal. No taskfile = unbounded ⇒ never ui. Task fields
  # are read only once the paths qualify, so every other verdict costs exactly what it did.
  ui_raw="$(_depth_globs ui)"
  [ "$hastest" -eq 0 ] || ui_raw=""
  if [ -n "$ui_raw" ]; then
    uin=0; uiok=1
    while IFS= read -r p; do
      [ -z "$p" ] && continue
      if owned_match "$p" $ui_raw; then uin=$((uin+1)); else uiok=0; break; fi
    done <<EOF
$nonlook
EOF
  fi
  [ "$uinf" -eq 1 ] || set +f
  if [ -n "$ui_raw" ]; then
    # the ui floor (walk-away § 6): ui stands in for the suite only when something still checks the
    # change — lint: or typecheck: set, or a before/after look (visual: AND shot:). Else today's verdict.
    if [ "$uiok" -eq 1 ] && [ "$uin" -gt 0 ] && { [ -n "$(cfg lint "")" ] || [ -n "$(cfg typecheck "")" ] \
         || { [ -n "$(cfg visual "")" ] && [ -n "$(cfg shot "")" ]; }; }; then
      uitf=0; uiid=""
      for tf in "$@"; do
        [ -f "$tf" ] || continue
        uitf=$((uitf+1))
        [ "$(fm_get risk "$tf")" = normal ] || { uiok=0; break; }
        case "$(fm_get points "$tf")" in
          1|2) ;;
          *) if [ "$(fm_get test_depth "$tf")" = ui ]; then
               if [ -z "$uiid" ]; then uiid="$(fm_get id "$tf")"; [ -n "$uiid" ] || uiid="$(basename "$tf" .md)"; fi
             else uiok=0; break; fi;;
        esac
      done
      if [ "$uiok" -eq 1 ] && [ "$uitf" -gt 0 ]; then
        if [ -n "$uiid" ]; then printf 'ui\t%s\n' "only ui paths ($uin), test_depth: ui on $uiid"
        else printf 'ui\t%s\n' "only ui paths ($uin) in 1-2 point work"; fi
        return 0
      fi
    fi
  fi
  csf="$(mktemp)"
  printf '%s\n' "$nonlook" > "$csf"
  if sel="$(test_select_for "$csf")"; then rc=0; else rc=1; fi
  rm -f "$csf"
  if [ "$rc" -eq 0 ]; then
    nsel="$(printf '%s
' "$sel" | grep -E '^(cd [^ ]+ && )?\./node_modules/\.bin/' || true)"
    psel="$(printf '%s
' "$sel" | grep -E '(^|[ /])pytest( |$)' | grep -vE '^(cd [^ ]+ && )?\./node_modules/\.bin/' || true)"
    if [ -n "$nsel" ] || [ -n "$psel" ]; then
      # via related (change-sized.md § 3, one-yes.md § 5): node's string, then ` + pytest (N file(s))`
      w=""
      if [ -n "$nsel" ]; then
        w="$(printf '%s
' "$nsel" | awk 'NR==1{c=$0} {n++} END{
          pk="."; if (c ~ /^cd /) { split(c, a, " "); pk=a[2] }
          rn=(c ~ /vitest/) ? "vitest" : "jest"
          w="related tests via " rn " in " pk "/"
          if (n>1) w=w " (+" (n-1) " more)"
          print w }')"
      fi
      if [ -n "$psel" ]; then
        pn="$(printf '%s
' "$psel" | tr ' ' '
' | grep -c '\.py$' || true)"
        if [ -n "$w" ]; then w="$w + pytest ($pn file(s))"; else w="related tests via pytest ($pn file(s))"; fi
      fi
      printf 'scoped	%s
' "$w"
    else
      printf 'scoped	%s
' "every code path mapped in SURFACES.tsv"
    fi
  else
    printf 'full\t%s\n' "$sel"
  fi
  return 0
}
decision_log() { # decision_log <kind> <plan> <task> <depth> <why> <secs> <rc> [<path>…] — append
  # ONE line to $PRIMARY/.polaris/decisions.ndjson (test-depth.md § 5), AFTER the caller's work is
  # done so secs/rc are real. <kind> is `test_depth` (carries depth/why/paths) or `finish` (pass ""
  # for depth and why, no paths). Gitignored dir, best-effort, NEVER fails or changes the caller's
  # rc — every write is swallowed on error, same discipline as the suite stamp. <path>… capped at
  # 20 (the contract's own cap). The ONE helper the plan licenses for this append (§ E).
  local kind="${1:-}" plan="${2:-}" task="${3:-}" depth="${4:-}" why="${5:-}" secs="${6:-0}" rc="${7:-0}"
  shift 7 2>/dev/null || shift $#
  case "$secs" in ''|*[!0-9]*) secs=0;; esac
  case "$rc" in ''|*[!0-9]*) rc=0;; esac
  local f="$PRIMARY/.polaris/decisions.ndjson" n=0 p pjs="" sep=""
  mkdir -p "$PRIMARY/.polaris" 2>/dev/null || return 0
  for p in "$@"; do
    [ -z "$p" ] && continue
    n=$((n+1)); [ "$n" -gt 20 ] && break
    pjs="$pjs$sep\"$(jesc "$p")\""; sep=","
  done
  {
    printf '{"ts":%s,"plan":"%s","task":"%s","kind":"%s"' "$(date +%s)" "$(jesc "$plan")" "$(jesc "$task")" "$(jesc "$kind")"
    if [ "$kind" = test_depth ]; then
      printf ',"depth":"%s","why":"%s","paths":[%s]' "$(jesc "$depth")" "$(jesc "$why")" "$pjs"
    fi
    printf ',"secs":%s,"rc":%s}\n' "$secs" "$rc"
  } >> "$f" 2>/dev/null || true
  return 0
}
model_denied() { # model_denied <name> — rc 0 when <name> is a FORBIDDEN model.
  # OWNER DECISION 2026-09-15, absolute: POLARIS never selects Fable or Haiku, in any repo, on any
  # machine. Fable bills against a SEPARATE and much smaller weekly limit — one day of routing
  # `strong` to it took that limit to 87% on work the owner never asked to run there. Haiku was
  # already refused for this repo's bash/board work (owner, 2026-08-02) and was simply never enforced.
  # This list is a KIT CONSTANT on purpose: no CONVENTIONS key reads it, so no repo can widen, weaken
  # or switch it off, and updating the kit on ANY machine carries the ban with it. That is the whole
  # point — a knob would have drifted back exactly like the prose that caused this.
  # Substring, with the realistic capitalisations spelled out rather than lowercasing: matching costs
  # ZERO forks and core.sh rides the write-guard's hot path. Catches claude-fable-5, claude-fable-5-1,
  # claude-haiku-4-5-20251001 and whatever either family is named next.
  case "${1:-}" in
    '') return 1;;
    *fable*|*Fable*|*FABLE*|*haiku*|*Haiku*|*HAIKU*) return 0;;
  esac
  return 1
}
model_for_tier() { # model_for_tier <tier> — the matching CONVENTIONS knob's value (model_strong: /
  # model_mid: / model_cheap:), or nothing when unset. cfg already strips the knobs' trailing `#`
  # owner comments. Unknown tier → nothing: an unset mapping must change NOTHING downstream.
  # A FORBIDDEN value (model_denied) is NEVER returned: MODEL_DENIED carries the refused name so
  # cmd_route can say why, and the empty result is not a new code path — the contract already defines
  # absent → the caller omits the spawn's model param and the platform default runs. So a repo still
  # naming fable/haiku degrades to exactly "unset", loudly, instead of spending the owner's quota.
  local m=""
  MODEL_DENIED=""
  case "${1:-}" in
    strong) m="$(cfg model_strong "")";;
    mid)    m="$(cfg model_mid "")";;
    cheap)  m="$(cfg model_cheap "")";;
  esac
  if model_denied "$m"; then MODEL_DENIED="$m"; return 0; fi
  printf '%s' "$m"
  return 0
}
_model_runner_ok() { # _model_runner_ok <name> — rc 0 when <name> is one of the ONLY values the job
  # runner may take (walk-away § 3.4): haiku|sonnet|inherit. A kit constant, like model_denied's
  # list: no key widens it. cmd_route maps any other model_runner value to sonnet. This is the one
  # place Haiku is named as allowed; model_denied itself is unchanged and still refuses it elsewhere.
  case "${1:-}" in haiku|sonnet|inherit) return 0;; esac
  return 1
}

# ------------------------------------------------------------------ telemetry
jesc() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' | tr -d '\n\r'; }
evt() { # evt <ev> <id> [note] [pts] — append one ndjson line. Call INSIDE the board
  # mutex, BEFORE board_commit, so the line rides the same board commit.
  # EVENTS.ndjson is append-only and union-merged (.gitattributes) so parallel
  # machines never conflict on it. Never edit it by hand.
  # v5: claim/done lines carry "pts" so `metrics` can calibrate per point bucket.
  local pts="${4:-}"; case "$pts" in ''|*[!0-9.]*) pts="";; esac
  who
  local ts; ts="$(date +%s)"
  printf '{"ts":%s,"ev":"%s","id":"%s","who":"%s","note":"%s"%s}\n' \
    "$ts" "$(jesc "$1")" "$(jesc "$2")" "$(jesc "$WHO")" "$(jesc "${3:-}")" \
    "${pts:+,\"pts\":$pts}" >> "$EVENTS"
  # session state (ops/contracts/role-handover.md § session state): the handover hook and
  # `polaris next` read .polaris/handover/<sid>/last-event to decide whether this session's turn
  # should hop into the next role, and `avoid` to stop it re-taking what it just put down. Per
  # checkout, gitignored, never the board. Every line best-effort — telemetry that cannot be
  # written must never fail a board mutation. No session id (a plain shell, CI) ⇒ nothing written.
  local hs
  if [ -n "${CLAUDE_CODE_SESSION_ID:-}" ]; then
    hs="$PRIMARY/.polaris/handover/$CLAUDE_CODE_SESSION_ID"
    mkdir -p "$hs" 2>/dev/null || true
    printf '%s %s %s\n' "$ts" "$1" "$2" > "$hs/last-event" 2>/dev/null || true
    [ -e "$hs/started" ] || printf '%s\n' "$ts" > "$hs/started" 2>/dev/null || true
    case "$1" in
      release|blocked|kickback) printf '%s\n' "$2" >> "$hs/avoid" 2>/dev/null || true;;
    esac
  fi
  # optional notify hook: CONVENTIONS `notify: <cmd>` — background, output discarded,
  # failures ignored. It observes the board; it must never be able to stall or fail it.
  # v2 (ops/contracts/hands-free-knobs.md): POLARIS_SEVERITY rides along — ev "blocked"
  # means the run waits on a human (gate); every other board event is FYI (info).
  local sev="info"; [ "$1" = "blocked" ] && sev="gate"
  notify_fire "$1" "$2" "${3:-}" "$sev"
  return 0
}
notify_fire() { # notify_fire <ev> <id> <note> <severity> — invoke the CONVENTIONS `notify: <cmd>`
  # hook: background subshell, output discarded, failures ignored, rc 0 always. Shared by evt()
  # and cmd_notify_gate so the shim invokes the hook EXACTLY as board events do. Pure observation:
  # writes nothing, takes no lock, can never stall a run. No notify: configured → silent no-op.
  # never-stall § 14.2 — TOLD ONCE: a `gate` notice (the owner is being asked for something) fires
  # once per (event, id, note) per run — the run = the newest armed file's epoch, else the session
  # id; neither → no memory, today's every-call behaviour. The one write: .polaris/run/notified/<hash>.
  local ncmd; ncmd="$(cfg notify "")"
  [ -n "$ncmd" ] || return 0
  if [ "${4:-}" = gate ]; then
    local nrk="" nf nd="$PRIMARY/.polaris/run/notified"
    if declare -F _run_armed >/dev/null 2>&1 && nf="$(_run_armed 2>/dev/null)"; then
      read -r nrk 2>/dev/null < "$nf" || true; nrk="${nrk%$'\r'}"; nrk="armed:$nrk"
    elif [ -n "${CLAUDE_CODE_SESSION_ID:-${CLAUDE_SESSION_ID:-}}" ]; then
      nrk="sid:${CLAUDE_CODE_SESSION_ID:-${CLAUDE_SESSION_ID:-}}"
    fi
    if [ -n "$nrk" ]; then
      nf="$(printf '%s\037%s\037%s\037%s' "$nrk" "$1" "$2" "$3" | cksum | tr -c '0-9\n' '-' | tr -d '\n')"
      if mkdir -p "$nd" 2>/dev/null; then ( set -C; : > "$nd/$nf" ) 2>/dev/null || return 0; fi
    fi
  fi
  ( POLARIS_EV="$1" POLARIS_ID="$2" POLARIS_NOTE="$3" POLARIS_SEVERITY="$4" \
      bash -c "$ncmd" ) >/dev/null 2>&1 &
  return 0
}
# RULES.tsv is TAB-separated and every reader loops it with `while IFS="$TAB" read ...`. Written
# inline as `IFS="$(printf '\t')"` that substitution sits in the WHILE CONDITION, so it re-forks
# ONCE PER RULE LINE — 42 rules ≈ 42 forks ≈ 1s, on the write-guard's path, on every single edit.
# Resolve it once per process instead.
POLARIS_TAB="$(printf '\t')"

_RULES_CACHE=""
_RULES_CACHED=""
# ops/SURFACES.tsv (ops/contracts/test-surfaces.md) memoizes the same way, on its OWN pair: the
# startup-budget golden counts the RULES sentinel's lines and must keep finding exactly three.
_SURFACES_CACHE=""
_SURFACES_CACHED=""
rules_lines() { # normalized RULES.tsv: comments/blank/CR stripped. Memoized: check_rules alone
  # called this 4x (each 3 forks), and RULES.tsv cannot change mid-process.
  if [ -z "$_RULES_CACHED" ]; then
    _RULES_CACHED=1
    if [ -f "$RULES" ]; then
      _RULES_CACHE="$(tr -d '\r' < "$RULES" | grep -v '^[[:space:]]*#' | grep -v '^[[:space:]]*$' || true)"
    fi
  fi
  [ -n "$_RULES_CACHE" ] && printf '%s\n' "$_RULES_CACHE"
  return 0
}

# ------------------------------------------------ surfaces: which tests cover which source paths
# ops/SURFACES.tsv is repo data like RULES.tsv — surface<TAB>tests<TAB>cmd<TAB>note, one row per
# (surface, tests) pair (ops/contracts/test-surfaces.md § 1). Two readers share it: the stale-tests
# gate (a mapped surface changed, its tests did not) and change-scoped selection (run only what a
# change can break). Everything below is pure enough for the fast tier — no polaris re-invocation;
# surface_change_set alone runs git. Rows are written ONLY by `polaris done` from a task's
# `surface:` list; nothing here writes a row.
surfaces_lines() { # normalized SURFACES.tsv: comments/blank/CR stripped. Absent file → prints
  # nothing, rc 0. Memoized per process; reset with _SURFACES_CACHED="" ALONE between fixtures —
  # the reload clears the text too, so a reset that lands on an absent file replays nothing stale.
  if [ -z "$_SURFACES_CACHED" ]; then
    _SURFACES_CACHED=1; _SURFACES_CACHE=""
    if [ -f "${SURFACES:-}" ]; then
      _SURFACES_CACHE="$(tr -d '\r' < "$SURFACES" | grep -v '^[[:space:]]*#' | grep -v '^[[:space:]]*$' || true)"
    fi
  fi
  [ -n "$_SURFACES_CACHE" ] && printf '%s\n' "$_SURFACES_CACHE"
  return 0
}
surfaces_seed() { # surfaces_seed [<path>] — write the header iff <path> (default $SURFACES) does
  # not exist; rc 0 always, never rewrites an existing file. init-board seeds fresh repos, `done`
  # seeds before its first row. Comment lines only: a header-only file is zero rows everywhere.
  local f="${1:-${SURFACES:-}}"
  [ -n "$f" ] && [ ! -f "$f" ] || return 0
  { cat <<'SRF'
# POLARIS SURFACES — which tests cover which source paths, as data. TAB-separated:
#   surface<TAB>tests<TAB>cmd<TAB>note
#   surface  glob of source paths, files_owned semantics: exact path · dir/ prefix · glob
#   tests    glob of the test paths covering that surface — a changed surface must change these too
#   cmd      the COMPLETE shell command that exercises just this surface (repo root), or `-` =
#            derive from ops/CONVENTIONS.md test_select: ({tests} becomes this row's tests glob)
#   note     plain English: what this surface is [the task that mapped it]
# Read at verify/handoff/audit/land (the stale-tests gate) and by qa / land --express (which tests a
# change can break). Written ONLY by `polaris done`, from a task's `surface:` list — never by hand: a
# row you could delete when it blocked you would guard nothing. Health: ops/polaris surfaces
SRF
  } > "$f" 2>/dev/null || true
  return 0
}
surface_row_matches() { # surface_row_matches <path> <row> — rc 0 when the row's column 1 (a
  # files_owned-style pattern: exact · dir/ prefix · glob) matches <path>. Column 1 by expansion,
  # match_one with ARGS — no pipe, no fork: this runs per (changed path × row) inside the gates.
  local s="${2:-}"; s="${s%%$POLARIS_TAB*}"
  [ -n "$s" ] || return 1
  match_one "$1" "$s"
}
surface_rows_for() { # surface_rows_for <path> — every row (whole TSV line) whose surface matches
  # <path>, in file order; rc 0 when ≥1, else rc 1 and prints nothing.
  local p="${1:-}" row hit=1
  while IFS= read -r row; do
    surface_row_matches "$p" "$row" || continue
    printf '%s\n' "$row"; hit=0
  done <<EOF
$(surfaces_lines)
EOF
  return $hit
}
surface_row_from_item() { # surface_row_from_item <item> <ID> <title> — one `surface:` frontmatter
  # item (ops/contracts/test-surfaces.md § 3) → ONE TSV row on stdout, rc 0:
  #   <surface> tests: <glob> [cmd: <complete command | ->] [note: <plain English>]
  # first token = the surface · `tests:` required, ONE token · `cmd:` = everything up to ` note:`
  # or the end, empty → `-` · `note:` = the rest, absent → the task's title (quotes stripped). The
  # row's note carries the task: `<note> [<ID>]`. Malformed → rc 1 + ONE reason line on stdout:
  # `needs 'tests: <glob>'` · `empty surface` · `a TAB in the item` · `surface or tests glob is
  # not one token`. Builtins only — drift runs this per ready task, `done` per item.
  local item="${1:-}" id="${2:-}" title="${3:-}" surface="" rest="" tests="" cmd="" note=""
  case "$item" in *"$POLARIS_TAB"*) printf 'a TAB in the item\n'; return 1;; esac
  read -r surface rest <<EOF
$item
EOF
  case "$surface" in ''|tests:|cmd:|note:) printf 'empty surface\n'; return 1;; esac
  case "$rest" in
    'tests: '*)   rest="${rest#tests: }";;
    *' tests: '*) printf 'surface or tests glob is not one token\n'; return 1;;
    *)            printf "needs 'tests: <glob>'\n"; return 1;;
  esac
  read -r tests rest <<EOF
$rest
EOF
  case "$tests" in ''|cmd:|note:) printf "needs 'tests: <glob>'\n"; return 1;; esac
  case "$rest" in
    '') ;;
    cmd:*)  rest="${rest#cmd:}"
            case "$rest" in
              *' note:'*) cmd="${rest%% note:*}"; note="${rest#* note:}";;
              *)          cmd="$rest";;
            esac;;
    note:*) note="${rest#note:}";;
    *)      printf 'surface or tests glob is not one token\n'; return 1;;
  esac
  cmd="${cmd#"${cmd%%[! ]*}"}";   cmd="${cmd%"${cmd##*[! ]}"}"
  note="${note#"${note%%[! ]*}"}"; note="${note%"${note##*[! ]}"}"
  [ -n "$cmd" ] || cmd="-"
  if [ -z "$note" ]; then
    note="$title"
    case "$note" in \"*\") note="${note#\"}"; note="${note%\"}";; esac
  fi
  printf '%s\t%s\t%s\t%s [%s]\n' "$surface" "$tests" "$cmd" "$note" "$id"
  return 0
}
surface_run_landed() { # surface_run_landed — files changed by the commits THIS run landed (the
  # session plan's done/ + review/ tasks, via landed_sha). rc 1 + nothing printed when no plan is
  # recorded, no task of it exists, or any landed_sha is unresolved (change-sized.md § 1).
  local pf plan f st id sha n=0 out="" files
  pf="$(next_dir)/plan"
  [ -f "$pf" ] || return 1
  plan="$(tr -d ' 
' < "$pf" 2>/dev/null)"
  [ -n "$plan" ] || return 1
  for f in "$BOARD"/done/*.md "$BOARD"/review/*.md; do
    [ -f "$f" ] || continue
    st="$(fm_get plan "$f" 2>/dev/null || true)"
    [ "$st" = "$plan" ] || continue
    # no-dead-ends § 16: a note card (type: note, nothing owned) lands nothing — no [ID] commit to find
    if [ "$(fm_get type "$f" 2>/dev/null || true)" = note ] && [ -z "$(fm_list files_owned "$f" 2>/dev/null || true)" ]; then continue; fi
    id="$(fm_get id "$f" 2>/dev/null || true)"; [ -n "$id" ] || id="$(basename "$f" .md)"
    sha="$(landed_sha "$id")" || return 1
    [ -n "$sha" ] || return 1
    files="$(git -C "$PRIMARY" diff-tree --no-commit-id --name-only -r --root "$sha" 2>/dev/null)" || return 1
    out="${out:+$out
}$files"
    n=$((n+1))
  done
  [ "$n" -ge 1 ] || return 1
  [ -z "$out" ] || printf '%s
' "$out" | sort -u
  return 0
}
surface_change_set() { # surface_change_set [--force] — the paths a verdict is about, one per
  # line; rc 0 = BOUNDED. $PRIMARY HEAD off $BASE (a feat/ or integrate/ branch) → the branch's
  # own diff, `git diff --name-only $BASE...HEAD`, the stamp never consulted. On $BASE → the suite
  # stamp's sha when it is an ancestor of HEAD: `git diff --name-only <sha> HEAD`, and
  # SURFACE_BASELINE=<sha> SURFACE_BASELINE_SCOPE=<its scope> for the caller. --force, no stamp,
  # or a non-ancestor sha → rc 1, prints nothing: UNBOUNDED, the caller runs everything. Both
  # cases drop the board-noise paths — the reports dir, ops/MAP.md, ops/SURFACES.tsv — exactly the
  # three suite_stamp_carry allows to change after a suite ran. Also drops test_skip paths
  # (test-depth.md § 4): a docs-only commit then leaves an EMPTY change set, so the existing
  # baseline-carry logic below (and every caller's own "nothing changed" branch) treats it exactly
  # like a board-noise-only change — a green stamp carries across it with no new code path.
  local force=0 cur="" list="" p rel sha="" junk="" stamp skip_raw tglobs nf
  [ "${1:-}" = "--force" ] && force=1
  SURFACE_BASELINE=""; SURFACE_BASELINE_SCOPE=""; SURFACE_BOUND=""
  cur="$(git -C "$PRIMARY" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  if [ "$cur" = "$BASE" ]; then
    [ "$force" -eq 0 ] || return 1
    stamp="$PRIMARY/.polaris/suite-stamp"
    # change-sized.md § 1: no usable stamp ancestor → fall back to what THIS run landed.
    if [ -s "$stamp" ]; then read -r sha junk < "$stamp" || true; fi
    if [ -n "$sha" ] && git -C "$PRIMARY" merge-base --is-ancestor "$sha" HEAD 2>/dev/null; then
      list="$(git -C "$PRIMARY" diff --name-only "$sha" HEAD 2>/dev/null)" || return 1
      SURFACE_BASELINE="$sha"; SURFACE_BASELINE_SCOPE="$(suite_stamp_scope "$stamp" || true)"
    else
      # fix wave 1: uncommitted edits are invisible to a commit diff — a dirty tree stays unbounded.
      [ -z "$(git -C "$PRIMARY" status --porcelain 2>/dev/null)" ] || return 1
      list="$(surface_run_landed)" || return 1
      SURFACE_BOUND=run
    fi
  else
    list="$(git -C "$PRIMARY" diff --name-only "$BASE...HEAD" 2>/dev/null)" || return 1
  fi
  rel="$(cfg reports docs/sprints)"; rel="${rel%/}"; [ -n "$rel" ] || rel="docs/sprints"
  skip_raw="$(_depth_globs skip)"
  tglobs="$(_depth_test_globs)"
  # unexpanded word-split (a root README.md must not stand in for `*.md`); an edited test file is
  # never dropped as test_skip (walk-away § 6) — depth_for must see it
  case $- in *f*) nf=1;; *) nf=0; set -f;; esac
  while IFS= read -r p; do
    [ -z "$p" ] && continue
    case "$p" in "$rel/"*|ops/MAP.md|ops/SURFACES.tsv) continue;; esac
    if [ -n "$skip_raw" ] && ! _depth_is_test "$p" $tglobs && owned_match "$p" $skip_raw; then continue; fi
    printf '%s\n' "$p"
  done <<EOF
$list
EOF
  [ "$nf" -eq 1 ] || set +f
  return 0
}
test_select_for() { # test_select_for <paths-file> — THE one decision for the `test` key
  # (change-sized.md § 3), shared by depth_for, cmd_qa and `land --express`. rc 0: the command(s) to
  # run, one per line (SURFACES rows first, then the runner's own related-tests mode unless
  # test_related is `-`). rc 1 + ONE reason line: run test: verbatim.
  local file="${1:-}" sel rel
  if sel="$(surface_select_cmd "$file")"; then printf '%s\n' "$sel"; return 0; fi
  if [ "$(cfg test_related "")" != "-" ]; then
    if rel="$(related_cmds "$file")"; then printf '%s\n' "$rel"; return 0; fi
    # a path with no package at all is not news (every non-node repo): keep the SURFACES reason so
    # such a repo decides byte-identically; a package that cannot run related tests is worth saying
    case "$rel" in *'(no package.json)') ;; *) printf '%s\n' "$rel"; return 1;; esac
  fi
  printf '%s\n' "$sel"; return 1
}
surface_select_cmd() { # surface_select_cmd <paths-file> — rc 0: the commands to run INSTEAD of
  # test:, one per line — every distinct non-`-` cmd of the rows the changed paths match
  # (first-appearance order), then, if any matched row is `-`, ONE line = test_select with every
  # {tests} replaced by the space-joined distinct tests globs of those rows. rc 1 + ONE reason on
  # stdout, and the caller runs test: verbatim: `test_select unset` · `no rows` · `no changed
  # paths` · `unmapped: <first path with no row> (+<n> more)`. ALL-OR-NOTHING: one unmapped changed
  # path ⇒ the whole suite (D3 — never a gate whose cheapest satisfying move is silence).
  local file="${1:-}" tpl lines p row rest tests cmd hit n=0 first="" more=0 cmds="" globs="" nl
  nl=$'\n'
  tpl="$(cfg test_select "")"
  [ -n "$tpl" ] || { printf 'test_select unset\n'; return 1; }
  lines="$(surfaces_lines)"
  [ -n "$lines" ] || { printf 'no rows\n'; return 1; }
  [ -f "$file" ] || file=/dev/null
  while IFS= read -r p || [ -n "$p" ]; do
    [ -z "$p" ] && continue
    n=$((n+1)); hit=0
    while IFS= read -r row; do
      surface_row_matches "$p" "$row" || continue
      rest="${row#*$POLARIS_TAB}"; [ "$rest" != "$row" ] || rest=""
      tests="${rest%%$POLARIS_TAB*}"
      [ -n "$tests" ] || continue                       # a row without a tests glob maps nothing
      case "$rest" in *"$POLARIS_TAB"*) cmd="${rest#*$POLARIS_TAB}"; cmd="${cmd%%$POLARIS_TAB*}";; *) cmd="";; esac
      hit=1
      if [ -n "$cmd" ] && [ "$cmd" != "-" ]; then
        case "$nl$cmds$nl" in *"$nl$cmd$nl"*) ;; *) cmds="${cmds:+$cmds$nl}$cmd";; esac
      else
        case " $globs " in *" $tests "*) ;; *) globs="${globs:+$globs }$tests";; esac
      fi
    done <<EOF
$lines
EOF
    if [ "$hit" -eq 0 ]; then
      if [ -z "$first" ]; then first="$p"; else more=$((more+1)); fi
    fi
  done < "$file"
  [ "$n" -gt 0 ] || { printf 'no changed paths\n'; return 1; }
  if [ -n "$first" ]; then
    if [ "$more" -gt 0 ]; then printf 'unmapped: %s (+%s more)\n' "$first" "$more"
    else printf 'unmapped: %s\n' "$first"; fi
    return 1
  fi
  [ -z "$cmds" ] || printf '%s\n' "$cmds"
  [ -n "$globs" ] || return 0
  # No ${tpl//pat/rep}: bash 3.2 keeps a quoted replacement's quotes literally, and bash 5.2's
  # patsub_replacement expands an unquoted `&`. Cut on {tests} with # and %% — portable everywhere.
  local k='{tests}' out=""
  while :; do
    case "$tpl" in *"$k"*) ;; *) break;; esac
    out="$out${tpl%%"$k"*}$globs"; tpl=${tpl#*"$k"}
  done
  printf '%s\n' "$out$tpl"
  return 0
}
suite_stamp_scope() { # suite_stamp_scope [<file>] — field 3 of the suite stamp (default
  # $PRIMARY/.polaris/suite-stamp): `none` | `look` | `ui` | `scoped` pass through as written, so qa
  # and finish say what was really proven (walk-away § 6); anything else → `full`. A 2-field
  # (pre-6.4) stamp → `full` — every pre-6.4 writer ran everything. Missing/empty file → prints
  # nothing, rc 1.
  local f="${1:-${PRIMARY:-}/.polaris/suite-stamp}" sha="" epoch="" scope=""
  [ -s "$f" ] || return 1
  read -r sha epoch scope < "$f" || true
  [ -n "$sha" ] || return 1
  scope="${scope%%[!a-z]*}"
  case "$scope" in none|look|ui|scoped) printf '%s\n' "$scope";; *) printf 'full\n';; esac
  return 0
}

# ------------------------------------------------------- frontmatter parsing
fm_get() { # fm_get <key> <file> — scalar value; strips trailing " # comment" and \r
  # The " #" comment goes BEFORE the leading blanks, so a value that is only a comment (TASK.md's
  # `contract:   # ops/contracts/<name>.md …`) reads empty, as YAML means it (frontmatter-lists.md v1.1).
  awk -v k="$1" '
    /^---[\r]?$/ { fs++; next }
    fs==1 && index($0, k":")==1 {
      s=substr($0, length(k)+2)
      sub(/[ \t]#.*$/,"",s); sub(/^[ \t]*/,"",s); sub(/[ \t\r]*$/,"",s)
      print s; exit
    }' "$2"
}
fm_list() { # fm_list <key> <file> — items of a "- x" block list, an inline "[a, b]" flow list, "[]",
  # or an inline scalar; comment/\r stripped. Shapes + edge cases: ops/contracts/frontmatter-lists.md
  # The comment goes first here too, so a scalar or an item that is only a comment (`  -   # exact path …`)
  # is no item. The dash strip needs no blank after the dash: in `- # note` the comment already took it.
  awk -v k="$1" '
    function emit(s,   n, i, parts, item) {
      if (s == "") return
      if (s ~ /^\[.*\]$/) {                 # inline flow list: strip [ ], split on ",", trim, drop empties
        s = substr(s, 2, length(s) - 2)
        n = split(s, parts, ",")
        for (i = 1; i <= n; i++) {
          item = parts[i]
          sub(/^[ \t]*/,"",item); sub(/[ \t]*$/,"",item)
          if (item != "") print item
        }
        return
      }
      print s                               # inline scalar — one item
    }
    /^---[\r]?$/ { fs++; next }
    fs!=1 { next }
    index($0, k":")==1 {
      on=1; s=substr($0, length(k)+2)
      sub(/[ \t]#.*$/,"",s); sub(/^[ \t]*/,"",s); sub(/[ \t\r]*$/,"",s)
      emit(s)
      next
    }
    on && /^[ \t]*-[ \t]/ {
      s=$0; sub(/[ \t]#.*$/,"",s); sub(/^[ \t]*-[ \t]*/,"",s); sub(/[ \t\r]*$/,"",s)
      if (s!="") print s
      next
    }
    on && /^[A-Za-z_]/ { on=0 }' "$2"
}
task_file() { # task_file <ID> [column] — path of the task file, searched or scoped
  local id="$1" col="${2:-}" f
  if [ -n "$col" ]; then f="$BOARD/$col/$id.md"; [ -f "$f" ] && printf '%s' "$f"; return; fi
  for col in active ready review blocked backlog done; do
    f="$BOARD/$col/$id.md"; [ -f "$f" ] && { printf '%s' "$f"; return; }
  done
  return 1
}
task_col() { task_file "$1" >/dev/null || return 1; dirname "$(task_file "$1")" | xargs basename; }

_wave_cut() { # _wave_cut <ID> — safe-landing.md v2: the ref feat/<ID> is cut from. The open wave is
  # today's integrate/<date> (the one land's wave_on uses), else the ONE local integrate/* whose tip is
  # not yet in $BASE (seal's midnight rule). When the card's files_owned overlap (pat_overlap) a path
  # `$BASE...<wave>` changed ⇒ that wave's tip SHA, so a fix card for a red wave can change code that
  # exists only there; anything else (no wave, no overlap, no task file) ⇒ $BASE, exactly as before.
  # Called only by wt_add when it creates feat/<ID> (claim/resume) — one git diff, off every hot path.
  # never-stall § 13.1: a card promoted on a depends_on that sits in review/ and is landed on that wave
  # is cut from its tip too — it builds on code that exists only there.
  local id="$1" tf br list owned p pat d deps=""
  tf="$(task_file "$id")" || { printf '%s\n' "$BASE"; return 0; }
  br="$(_open_wave)"
  [ -n "$br" ] || { printf '%s\n' "$BASE"; return 0; }
  for d in $(fm_list depends_on "$tf" | tr ',[]' '   '); do
    [ -f "$BOARD/review/$d.md" ] && deps="$deps $d"
  done
  if [ -n "$deps" ] && [ -n "$(_wave_landed "$br" $deps)" ]; then
    git -C "$PRIMARY" rev-parse "refs/heads/$br"; return 0
  fi
  # no-dead-ends § 2: a card whose `fixes:` names a card landed on the open wave is cut from its tip —
  # the fix lands on that same wave, so it needs no depends_on and cannot deadlock with the seal.
  deps="$(fm_list fixes "$tf" | tr ',[]' '   ')"
  if [ -n "${deps// /}" ] && [ -n "$(_wave_landed "$br" $deps)" ]; then
    git -C "$PRIMARY" rev-parse "refs/heads/$br"; return 0
  fi
  list="$(git -C "$PRIMARY" diff --name-only --no-renames "$BASE...$br" 2>/dev/null | tr -d '\r')" || list=""
  owned="$(fm_list files_owned "$tf")"
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    while IFS= read -r pat; do
      [ -n "$pat" ] || continue
      if pat_overlap "$pat" "$p"; then git -C "$PRIMARY" rev-parse "refs/heads/$br"; return 0; fi
    done <<EOF
$owned
EOF
  done <<EOF
$list
EOF
  printf '%s\n' "$BASE"
}

_open_wave() { # _open_wave — the open wave's branch name, or nothing: today's integrate/<date> (the one
  # land's wave_on uses), else the ONE local integrate/* whose tip is not yet in $BASE (seal's midnight rule).
  local br ref k=0
  br="integrate/$(date +%F)"
  git -C "$PRIMARY" rev-parse -q --verify "refs/heads/$br" >/dev/null 2>&1 && { printf '%s\n' "$br"; return 0; }
  br=""
  for ref in $(git -C "$PRIMARY" for-each-ref --format='%(refname)' 'refs/heads/integrate/' 2>/dev/null); do
    git -C "$PRIMARY" merge-base --is-ancestor "$ref" "$BASE" 2>/dev/null && continue
    br="${ref#refs/heads/}"; k=$((k+1))
  done
  [ "$k" -eq 1 ] && printf '%s\n' "$br"
  return 0
}

_wave_landed() { # _wave_landed <wave|-> <ID>… — never-stall § 13.1: the IDs whose landed commit (subject
  # ending `[<ID>]`) is on <wave> and not yet in $BASE, space-separated; `-` = _open_wave. ONE git call
  # for all of them (the _sl_landed pattern). No wave or no IDs ⇒ nothing.
  local br="$1" ids id subj out=""; shift; ids="$*"
  [ "$br" = "-" ] && br="$(_open_wave)"
  [ -n "$br" ] && [ -n "$ids" ] || return 0
  set --
  for id in $ids; do set -- "$@" --grep "[$id]"; done
  while IFS= read -r subj; do
    subj="${subj%$'\r'}"
    for id in $ids; do
      case "$subj" in *"[$id]") case " $out " in *" $id "*) ;; *) out="${out:+$out }$id";; esac;; esac
    done
  done <<EOF
$(git -C "$PRIMARY" log --fixed-strings "$@" --format=%s "$BASE..$br" -- 2>/dev/null)
EOF
  printf '%s' "$out"
}

_cut_of() { # _cut_of <ID|feat/ID|ID.md|-> — the ref a card's OWN change is judged from (safe-landing.md v2):
  # the cut wt_add recorded in branch.feat/<ID>.polaris-cut, else $BASE. No recorded cut (every card
  # cut from $BASE) ⇒ "$BASE", so every `<cut>...<ref>` diff is byte-identical to v1's `$BASE...<ref>`.
  local id="${1#feat/}" c=""; id="${id%.md}"
  [ -n "$id" ] && [ "$id" != "-" ] && c="$(git -C "$PRIMARY" config --get "branch.feat/$id.polaris-cut" 2>/dev/null || true)"
  printf '%s\n' "${c:-$BASE}"
}

# --------------------------------------------------- board mutex + commit ops
mutex_off() { # release the board mutex if OURS (the $MUTEX/pid mutex_on wrote matches this
  # process); foreign, missing or unreadable pid → silent no-op, exactly as int_off treats a lease
  # that is not ours. T-057 armed `trap on_die EXIT` for the whole int_on lease lifetime, so an
  # unconditional `rm -rf "$MUTEX"` at exit could delete a mutex a DIFFERENT session legitimately
  # holds and un-serialize two board mutations mid-flight. Removing our OWN mutex is byte-identical
  # to before. Crashed/legacy (pid-less) mutexes are NOT this function's job: the staleness steal in
  # mutex_on remains the one recovery path — and since 6.2.0 it reads this same pid, so a pid-less
  # or dead holder still goes at 120s while a live one keeps it to the 20-minute backstop.
  if [ -d "$MUTEX" ] && [ "$(cat "$MUTEX/pid" 2>/dev/null)" = "$$" ]; then
    rm -rf "$MUTEX" 2>/dev/null || true
  fi
  return 0
}
on_die() {  # EXIT trap while a claim/board op is in flight
  mutex_off
  # T-057: release the integration lease when this process holds it — a crashed holder must not
  # cost integration_stale_minutes of staleness. Only the TAKING frame releases (safe-landing § 1):
  # ${INT_TOOK:-}-guarded, so a child that re-entered by token never drops its parent's lease, and
  # the 2-module guard path (core+ownership — no workspace.sh, so no int_off) never sets it.
  [ "${INT_TOOK:-0}" = 1 ] && int_off || true
  if [ -n "$FAIL_LOCK_ID" ]; then
    lock_drop "$FAIL_LOCK_ID"
    [ "$CLAIM_MODE" = "claim-branch" ] && claim_branch_drop "$FAIL_LOCK_ID" || true
  fi
}
mutex_on() {
  mkdir -p "$LOCKS"
  local i=0
  until mkdir "$MUTEX" 2>/dev/null; do
    i=$((i+1))
    if [ -f "$MUTEX/epoch" ]; then
      # The steal is pid-aware since 6.2.0 (ops/contracts/worktree-liveness.md § steals). Age alone
      # stole the mutex out from under a holder that was merely slow — a board push over a bad
      # network outlives 120s — and two sessions then mutated the board at once. A holder whose pid
      # still answers keeps it until the 20-minute backstop; a dead or pid-less one goes at 120s,
      # so a crashed holder is still recovered without anyone reaching for rm -rf.
      local e age hp; e="$(cat "$MUTEX/epoch" 2>/dev/null || true)"; e="${e:-$(date +%s)}"
      age=$(( $(date +%s) - e ))
      hp="$(cat "$MUTEX/pid" 2>/dev/null || true)"; case "$hp" in ''|*[!0-9]*) hp="";; esac
      if [ "$age" -gt 1200 ] || { [ "$age" -gt 120 ] && { [ -z "$hp" ] || ! kill -0 "$hp" 2>/dev/null; }; }; then
        note "stealing stale board mutex (${age}s)"; rm -rf "$MUTEX"; continue
      fi
    fi
    [ "$i" -gt 150 ] && die "board mutex timeout — is another session stuck? rm -rf '$MUTEX'"
    sleep 0.2
  done
  date +%s > "$MUTEX/epoch"
  # Ownership, beside the epoch: mutex_off removes the mutex only when this pid wrote it. The steal
  # branch above never reads it on purpose — a crashed holder must stay stealable by age alone.
  printf '%s\n' "$$" > "$MUTEX/pid"
  trap on_die EXIT
}
has_remote() { git -C "$PRIMARY" remote get-url origin >/dev/null 2>&1; }
landed_content_ok() { # landed_content_ok <ID> [<ref>] [<feat-sha>] — did the task's files really arrive on <ref>
  # (default $BASE)? ops/contracts/safe-landing.md § 4. PURE READ: no write, no lease (callers hold
  # it). The task's paths are `git diff --name-only --no-renames <merge-base> feat/<ID>` (a rename is
  # a delete + an add); each must be byte- and mode-equal between <ref> and the feat tip, and a path
  # the tip deleted must be absent from <ref>. ONE tree-to-tree diff answers all of that at once, and
  # one awk keeps only the task's own paths from it — never a git call per path.
  # stdout: the mismatching paths, one per line. rc 0 every path arrived (an empty diff is rc 0) ·
  # rc 1 at least one mismatch · rc 2 cannot check (no feat/<ID> locally or on origin, no merge-base
  # — no base is recorded on the task) — callers proceed silently, exactly as before this existed.
  local id="${1:?usage: landed_content_ok <ID> [<ref>] [<feat-sha>]}" ref="${2:-$BASE}" feat mb own diff bad
  # <feat-sha> (review-gate-amend-T-445 § 8): the commit the card LANDED from (its Landed-from: trailer),
  # so a commit made to feat/<ID> after it landed is never read as the card's content. Omitted → the
  # branch tip as before. Given but unresolvable → rc 2, never a fall back to the branch.
  if [ -n "${3:-}" ]; then
    feat="$(git -C "$PRIMARY" rev-parse -q --verify "$3^{commit}" 2>/dev/null)" || return 2
  else
    feat="$(git -C "$PRIMARY" rev-parse -q --verify "refs/heads/feat/$id^{commit}" 2>/dev/null)" \
      || feat="$(git -C "$PRIMARY" rev-parse -q --verify "refs/remotes/origin/feat/$id^{commit}" 2>/dev/null)" \
      || return 2
  fi
  git -C "$PRIMARY" rev-parse -q --verify "$ref^{commit}" >/dev/null 2>&1 || return 2
  mb="$(git -C "$PRIMARY" merge-base "$ref" "$feat" 2>/dev/null)" || return 2
  own="$(git -C "$PRIMARY" -c core.quotepath=off diff --name-only --no-renames "$mb" "$feat" -- 2>/dev/null)" || return 2
  [ -n "$own" ] || return 0
  diff="$(git -C "$PRIMARY" -c core.quotepath=off diff --name-only --no-renames "$ref" "$feat" -- 2>/dev/null)" || return 2
  [ -n "$diff" ] || return 0
  # one stream, the two lists split by an empty line (git never prints an empty path)
  bad="$(printf '%s\n\n%s\n' "$own" "$diff" | awk 'p == 0 && $0 == "" { p = 1; next } p == 0 { o[$0] = 1; next } ($0 in o)')"
  [ -n "$bad" ] || return 0
  # safe-landing v1.4 § K: a mismatching path that a commit in <mb>..<ref> touched under ANOTHER
  # task's [<other ID>] subject is shared wave work — superseded, never re-landed. Paid only on a
  # mismatch: ONE git log over the mismatching paths, one awk splits it (\001 = a subject line).
  local log nl oifs
  nl='
'
  oifs="$IFS"; IFS="$nl"; set -f
  # shellcheck disable=SC2086 # one path per line, split on newlines only, globbing off
  set -- $bad
  IFS="$oifs"; set +f
  log="$(git -C "$PRIMARY" --literal-pathspecs -c core.quotepath=off log --no-renames --format='%x01%s' --name-only "$mb..$ref" -- "$@" 2>/dev/null)" || log=""
  if [ -n "$log" ]; then
    bad="$(printf '%s\n\002\n%s\n' "$log" "$bad" | awk -v id="$id" '
      p == 0 && $0 == "\002" { p = 1; next }
      p == 0 && substr($0, 1, 1) == "\001" {
        t = match($0, /\[[A-Za-z0-9_.-]+\]$/) && substr($0, RSTART + 1, RLENGTH - 2) != id; next }
      p == 0 { if (t && $0 != "") s[$0] = 1; next }
      $0 != "" && !($0 in s)')"
    [ -n "$bad" ] || return 0
  fi
  printf '%s\n' "$bad"
  return 1
}
# publish: direct | pr (ops/contracts/publish-modes.md) — HOW a sealed wave reaches origin's $BASE.
# Read via cfg at command runtime, never cached; unknown value warns ONCE per invocation (stderr,
# so command substitutions never swallow it) and behaves as direct. Sets $PUB — no command
# substitution on purpose (bash 3.2: no `case` inside `$(...)`).
publish_resolve() {
  local p; p="$(cfg publish direct)"
  case "$p" in
    direct|pr) PUB="$p";;
    *) [ -z "$PUBLISH_WARNED" ] && { printf "   ⚠ publish: '%s' unknown (direct | pr) — behaving as direct\n" "$p" >&2; PUBLISH_WARNED=1; }
       PUB="direct";;
  esac
  return 0
}
# push: end | wave (ops/contracts/hour.md § 2) — WHEN code reaches origin under publish: direct. end:
# once, when finish closes the run; wave: every seal. Unset composes to the claim mode's default (one
# machine → end, claim-branch → wave). Unknown warns ONCE per invocation on stderr and behaves as that
# default. Sets $PUSH, never in a `$(...)`; its one fork is the cfg (core.sh rides the guard's hot path).
_push_resolve() {
  local p d="end"; p="$(cfg push "")"
  [ "$CLAIM_MODE" = "claim-branch" ] && d="wave"
  case "$p" in
    end|wave) PUSH="$p";;
    '') PUSH="$d";;
    *) [ -z "$_PUSH_WARNED" ] && { printf "   ⚠ push: '%s' unknown (end | wave) — behaving as %s\n" "$p" "$d" >&2; _PUSH_WARNED=1; }
       PUSH="$d";;
  esac
  return 0
}
# publish: direct base-push-rejected stamp (ops/contracts/publish-modes.md). A protected $BASE keeps
# refusing seal's push; the stamp records date + a running count so doctor can recommend publish: pr
# after >=2 rejections. A successful base push clears it. Lives under $PRIMARY/.polaris (gitignored).
base_push_reject() {
  local f="$PRIMARY/.polaris/base-push-rejected" c=0
  [ -f "$f" ] && c="$(awk 'NR==1{print $2+0}' "$f" 2>/dev/null)"
  mkdir -p "$PRIMARY/.polaris" 2>/dev/null || true
  printf '%s %s\n' "$(date +%F)" "$(( ${c:-0} + 1 ))" > "$f"
}
base_push_clear() { rm -f "$PRIMARY/.polaris/base-push-rejected" 2>/dev/null || true; }
pr_create_url() { # pr_create_url <origin-url> <date> <dest> [<source-branch>] — Bitbucket PR-create URL on stdout
  # (ssh or https origin); non-Bitbucket or unparseable → prints nothing, never dies.
  local url="$1" date="$2" dest="$3" src="${4:-}" path=""
  [ -n "$src" ] || src="integrate/$date"
  case "$url" in
    *bitbucket.org*)
      path="${url#*bitbucket.org}"
      path="${path#:}"; path="${path#/}"
      path="${path%/}"
      case "$path" in *.git) path="${path%.git}";; esac
      case "$path" in
        */*) printf 'https://bitbucket.org/%s/pull-requests/new?source=%s&dest=%s\n' "$path" "$src" "$dest";;
      esac;;
  esac
  return 0
}
# Board history lives on its own ref so $BASE first-parent stays clean product history
# (ops/contracts/quiet-board.md). The moved set — ops/board/** + ops/SPRINT.md — is gitignored on
# base and committed here via secondary-index plumbing: no second worktree, no branch switch.
board_paths() { # the moved set as it exists ON DISK, repo-relative
  ( cd "$PRIMARY" || exit 0
    [ -f ops/SPRINT.md ] && printf 'ops/SPRINT.md\n'
    [ -d ops/board ] && find ops/board -type f
    exit 0 )
}
board_ref_commit() { # board_ref_commit <msg> <parent|""> <idx> — commit the on-disk moved set via a
  # SECONDARY index; prints the new sha. read-tree --empty + update-index --add per path rebuilds
  # the tree from disk every time, so a plain `mv` between columns needs no remove call and the
  # branch's tree always mirrors disk exactly (ONLY the moved set, at on-disk paths). GIT_INDEX_FILE
  # keeps the primary index and working tree untouched, and update-index bypasses gitignore —
  # required, the moved set is ignored on base. Empty <parent> = the parentless (orphan) first commit.
  local msg="$1" parent="$2" idx="$3" tree
  rm -f "$idx"
  GIT_INDEX_FILE="$idx" git -C "$PRIMARY" read-tree --empty || return 1
  # 2>/dev/null: autocrlf's "LF will be replaced by CRLF" advice is per-file noise on Windows
  # (the old `git add` path silenced it the same way); real failures still return 1 and die upstream.
  board_paths | GIT_INDEX_FILE="$idx" git -C "$PRIMARY" update-index --add --stdin 2>/dev/null || return 1
  tree="$(GIT_INDEX_FILE="$idx" git -C "$PRIMARY" write-tree)" || return 1
  if [ -n "$parent" ]; then git -C "$PRIMARY" commit-tree "$tree" -p "$parent" -m "$msg"
  else git -C "$PRIMARY" commit-tree "$tree" -m "$msg"; fi
}
sync_board() { # push polaris/board (NEVER $BASE), bounded retry. A rejection means another machine
  # pushed first: fetch its tip, union-append any EVENTS.ndjson lines it has that we lack into the
  # on-disk file (append-only telemetry — no line is ever lost to a push race), re-commit local
  # state re-parented on the fetched tip, retry. Every other board file: local wins — same-machine
  # writers are mutex-serialized. No remote, or no board ref yet → no-op.
  has_remote || return 0
  git -C "$PRIMARY" rev-parse -q --verify "$BOARD_REF" >/dev/null || return 0
  local i rtip ltip subj new idx line
  for i in 1 2 3 4 5; do
    # Five push/fetch/re-commit rounds over a slow network can outlast the mutex's 120s steal
    # window, and the holder that looks abandoned is us. Re-stamp the epoch each pass — only when
    # the mutex is still ours, so we never refresh someone else's.
    if [ "$(cat "$MUTEX/pid" 2>/dev/null)" = "$$" ]; then date +%s > "$MUTEX/epoch" 2>/dev/null || true; fi
    git -C "$PRIMARY" push -q origin "$BOARD_REF:$BOARD_REF" 2>/dev/null && return 0
    git -C "$PRIMARY" fetch -q origin "$BOARD_REF" 2>/dev/null || true
    # The remote tip BY NAME. FETCH_HEAD is a single shared file: any concurrent fetch of another
    # ref (a sibling session pulling feat/*) overwrites it, and we would re-parent the board onto
    # whatever that was. ls-remote answers for this ref and nothing else.
    rtip="$(git -C "$PRIMARY" ls-remote origin refs/heads/polaris/board 2>/dev/null | cut -f1)"
    [ -n "$rtip" ] || { sleep 0.3; continue; }
    while IFS= read -r line; do
      [ -z "$line" ] && continue
      grep -qxF -- "$line" "$EVENTS" 2>/dev/null || printf '%s\n' "$line" >> "$EVENTS"
    done <<EOF
$(git -C "$PRIMARY" show "$rtip:ops/board/EVENTS.ndjson" 2>/dev/null || true)
EOF
    ltip="$(git -C "$PRIMARY" rev-parse -q --verify "$BOARD_REF" 2>/dev/null || true)"
    subj="$(git -C "$PRIMARY" log -1 --format=%s "$ltip" 2>/dev/null | grep . || echo 'chore(board): sync')"
    idx="$(mktemp)"
    if new="$(board_ref_commit "$subj" "$rtip" "$idx")" && [ -n "$new" ]; then
      git -C "$PRIMARY" update-ref "$BOARD_REF" "$new" 2>/dev/null || true
    fi
    rm -f "$idx"
  done
  die "could not push polaris/board to origin after 5 attempts"
}
board_commit() { # board_commit <msg> — ONE commit of the moved set on refs/heads/polaris/board.
  # Subjects unchanged (chore(board): …). Contention retry kept: the ref advances by
  # compare-and-swap (update-ref <new> <old>), so a racing writer costs one loop iteration,
  # never a lost commit. Working tree, primary index and $BASE gain nothing.
  local msg="$1" i idx tip new
  idx="$(mktemp)"
  for i in 1 2 3 4 5 6 7; do
    tip="$(git -C "$PRIMARY" rev-parse -q --verify "$BOARD_REF" 2>/dev/null || true)"
    if new="$(board_ref_commit "$msg" "$tip" "$idx")" && [ -n "$new" ] \
       && git -C "$PRIMARY" update-ref "$BOARD_REF" "$new" "${tip:-}" 2>/dev/null; then
      rm -f "$idx"; return 0
    fi
    sleep 0.3
  done
  rm -f "$idx"
  die "board commit failed: $msg (could not advance $BOARD_REF — another writer stuck?)"
}
board_materialize() { # fresh clone: the moved set is ignored on base, so a clone's working tree has
  # no ops/board/ — its state lives on polaris/board (ops/contracts/quiet-board.md). When the dir
  # is missing and the ref exists (local, else origin — the local ref is created from origin's),
  # write the set's files into the working tree via plumbing: read-tree into a SECONDARY index +
  # checkout-index. NEVER a branch switch; primary index and checked-out branch untouched.
  # rc 0 = materialized (and said so) · rc 1 = nothing to do (board on disk, or no ref anywhere).
  [ -d "$BOARD" ] && return 1
  if ! git -C "$PRIMARY" rev-parse -q --verify "$BOARD_REF" >/dev/null; then
    git -C "$PRIMARY" rev-parse -q --verify refs/remotes/origin/polaris/board >/dev/null || return 1
    git -C "$PRIMARY" update-ref "$BOARD_REF" \
      "$(git -C "$PRIMARY" rev-parse refs/remotes/origin/polaris/board)" || return 1
  fi
  local idx; idx="$(mktemp)"
  if ! GIT_INDEX_FILE="$idx" git -C "$PRIMARY" read-tree "$BOARD_REF" \
     || ! GIT_INDEX_FILE="$idx" git -C "$PRIMARY" checkout-index -a -f --prefix="$PRIMARY/"; then
    rm -f "$idx"; return 1
  fi
  rm -f "$idx"
  say "materialized ops/board/ + ops/SPRINT.md from polaris/board (fresh clone — board state lives on that ref)"
}

# The READ side of claim: claim-branch (ops/contracts/first-run.md § 5). sync_board pushes the board
# ref after every mutation, but nothing fetched it, so a second machine read ops/board/ frozen at its
# last clone. board_pull fast-forwards the local ref to origin's and writes ONLY the paths that differ
# between the two tips (git diff --no-renames: a task moved between columns is unlinked at its old
# path and written at its new one — never shown twice), through board_materialize's plumbing — a
# SECONDARY index + checkout-index --prefix; never a branch switch, never the primary index. A path
# unchanged between the tips is not touched, so an in-flight task file whose Notes this machine has
# appended but not yet committed survives the pull. Writes land before unlinks and the ref moves LAST
# (compare-and-swap): a failure midway leaves a duplicate at worst, never a task missing from the next
# board commit — which rebuilds its tree from disk anyway: disk is the truth, the ref is its history.
# Both lines go to stderr: this is the first statement of board-fm (a parsed TSV) and next (line 1 is
# the verb), so stdout is not ours to write on. The throttle stamp holds the epoch of the last attempt
# — read back with a builtin, because `find -mmin`/`stat` disagree between GNU and BSD.
board_pull() { # rc 0 always. local-lock · no remote · POLARIS_BOARD_PULL=0 · an attempt <60s ago → nothing, no fork
  [ "$CLAIM_MODE" = "claim-branch" ] && [ "${POLARIS_BOARD_PULL:-1}" != "0" ] || return 0
  has_remote || return 0
  local stamp="$PRIMARY/.polaris/board-pulled" now last="" ltip rtip n idx p
  now="$(date +%s)"
  [ -f "$stamp" ] && { IFS= read -r last < "$stamp" || true; }
  case "$last" in ''|*[!0-9]*) last=0;; esac
  [ $(( now - last )) -ge 60 ] || return 0
  { mkdir -p "$PRIMARY/.polaris" && printf '%s\n' "$now" > "$stamp"; } 2>/dev/null || true   # touched on EVERY attempt
  ltip="$(git -C "$PRIMARY" rev-parse -q --verify "$BOARD_REF" 2>/dev/null)" || return 0    # no local ref: board_materialize's job
  git -C "$PRIMARY" fetch -q origin "$BOARD_REF" 2>/dev/null || return 0
  # the remote tip BY NAME (sync_board's lesson): ls-remote answers for this ref and nothing else
  rtip="$(git -C "$PRIMARY" ls-remote origin refs/heads/polaris/board 2>/dev/null | cut -f1)"
  [ -n "$rtip" ] && [ "$rtip" != "$ltip" ] || return 0
  git -C "$PRIMARY" cat-file -e "$rtip^{commit}" 2>/dev/null || return 0                   # pushed between fetch and ls-remote: next time
  if git -C "$PRIMARY" merge-base --is-ancestor "$ltip" "$rtip" 2>/dev/null; then
    n="$(git -C "$PRIMARY" rev-list --count "$ltip..$rtip" 2>/dev/null || echo '?')"
    idx="$(mktemp)"
    GIT_INDEX_FILE="$idx" git -C "$PRIMARY" read-tree "$rtip" 2>/dev/null \
      && git -C "$PRIMARY" diff -z --no-renames --name-only --diff-filter=d "$ltip" "$rtip" \
         | GIT_INDEX_FILE="$idx" git -C "$PRIMARY" checkout-index -z -q -f --prefix="$PRIMARY/" --stdin 2>/dev/null \
      || { rm -f "$idx"; note "⚠ board pull could not write ops/board/ — left exactly as it was" >&2; return 0; }
    rm -f "$idx"
    git -C "$PRIMARY" diff -z --no-renames --name-only --diff-filter=D "$ltip" "$rtip" 2>/dev/null \
      | while IFS= read -r -d '' p; do [ -n "$p" ] && rm -f "$PRIMARY/$p"; done || true
    git -C "$PRIMARY" update-ref "$BOARD_REF" "$rtip" "$ltip" 2>/dev/null || true             # a local writer raced in: disk is truth, its commit re-parents
    say "board pulled: $n commit(s) from origin (claim-branch)" >&2
  elif ! git -C "$PRIMARY" merge-base --is-ancestor "$rtip" "$ltip" 2>/dev/null; then
    note "⚠ board diverged from origin — local board commits were never pushed; run: ops/polaris sweep" >&2
  fi   # else: local is ahead — the next mutation's sync_board pushes it
  return 0
}

# --------------------------------------------------------------- lock helpers
lock_take() { # lock_take <ID> — atomic; returns 1 if already taken
  # meta is 5 lines since 6.2.0 (ops/contracts/worktree-liveness.md § lock meta): epoch · who · id ·
  # session id · harness pid. Both env vars are exported into every Bash-tool environment and stay
  # put for the whole session, unlike $$, which changes with every command. They decide NOTHING
  # about liveness — the beat file does that — they only let `resume` recognise its own task after a
  # compaction, `sweep` say whether the session is still around, and `next` name whose lock it is.
  # Absent (a plain shell, CI) ⇒ "-". Readers of lines 1-3 are untouched; a missing line reads "-".
  mkdir -p "$LOCKS"
  mkdir "$LOCKS/$1" 2>/dev/null || return 1
  who; { date +%s; echo "$WHO"; echo "$1"; echo "${CLAUDE_CODE_SESSION_ID:--}"; echo "${CLAUDE_PID:--}"; } > "$LOCKS/$1/meta"
}
lock_drop() { rm -rf "${LOCKS:?}/$1" 2>/dev/null || true; }
lock_age() { # seconds since lock creation; 0 if no meta
  local e; e="$(sed -n 1p "$LOCKS/$1/meta" 2>/dev/null | tr -d '\r')"; e="${e:-$(date +%s)}"
  echo $(( $(date +%s) - e ))
}
claim_branch_take() { # multi-machine claim: unique commit via plumbing + push guarded by empty lease
  local id="$1" sha
  who
  sha="$(git -C "$PRIMARY" commit-tree "$BASE^{tree}" -p "$BASE" -m "polaris claim $id by $WHO")" \
    || die "commit-tree failed"
  git -C "$PRIMARY" push -q origin "$sha:refs/heads/claim/$id" \
    --force-with-lease="refs/heads/claim/$id:" 2>/dev/null
}
claim_branch_drop() { git -C "$PRIMARY" push -q origin ":refs/heads/claim/$1" 2>/dev/null || true; }

# ----------------------------------------------------------- worktree helpers
wt_path() { printf '%s/.polaris/wt/%s' "$PRIMARY" "$1"; }
current_task_id() { # infer <ID> from feat/<ID> branch of CWD
  local b; b="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)" || return 1
  case "$b" in feat/*) printf '%s' "${b#feat/}";; *) return 1;; esac
}
set_fm() { # set_fm <key> <value> <file> — replace scalar frontmatter line, portable (no sed -i)
  local tmp="$3.tmp.$$"
  awk -v k="$1" -v v="$2" '
    /^---[\r]?$/ { fs++ }
    fs==1 && index($0, k":")==1 { print k": "v; next }
    { print }' "$3" > "$tmp" && mv "$tmp" "$3"
}
fm_stamp() { # fm_stamp <key> <value> <file> — set_fm that also ADDS the line (before the closing
  # ---) when the key is absent. set_fm only replaces; `done` stamps landed:, a key no task has.
  local tmp="$3.tmp.$$"
  awk -v k="$1" -v v="$2" '
    /^---[\r]?$/ { fs++; if (fs==2 && !hit) { print k": "v; hit=1 } print; next }
    fs==1 && index($0, k":")==1 { print k": "v; hit=1; next }
    { print }' "$3" > "$tmp" && mv "$tmp" "$3"
}
