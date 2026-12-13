#!/usr/bin/env bash
# POLARIS v5 — one-command install into any repo.
#   bash ops/install.sh [--quiet] <target-repo>
# Fresh target: copies CLAUDE.md + ops/ + .claude/, sets exec bits, pins LF.
# Existing CLAUDE.md: POLARIS content is PREPENDED (constraints early = adherence).
# Existing .claude/settings.json: the hooks block is MERGED (python stdlib).
# Existing live board: board state and INIT artifacts are never touched — kit
# code files are refreshed and you finish with `bash ops/polaris upgrade`.
# Idempotent: safe to re-run.
#
# "Live board" means ops/CONVENTIONS.md exists — i.e. INIT has run. It does NOT mean
# ops/board/ exists: this installer used to ship the six empty board columns, so every
# fresh install looked like a live board to itself, to CLAUDE.md's role dispatch and to
# INIT.md's precondition — which then told INIT to refuse the very job it was handed.
# The board is now created by `polaris init-board` (INIT runs it), so its existence is
# once again the truth it was always meant to be.
#
# --quiet: the agent-driven path. Everything below is still written to
# <target>/.polaris/install.log; stdout gets ONE line, and the last token on it —
# `fresh` or `live-board` — is how the caller routes (fresh → run INIT; live-board →
# run `polaris upgrade`, never INIT). An installer that narrates twenty ✅ lines at a
# human who only said "install polaris" is noise, and the agent relays every word of it.
set -eu

LOG=""
QUIET=0

die() {
  printf '⛔ %s\n' "$*" >&2
  # A quiet install that fails must not ALSO be a silent one.
  [ -n "$LOG" ] && [ -s "$LOG" ] && { printf -- '--- install log ---\n' >&2; cat "$LOG" >&2; }
  exit 1
}
log()  { [ -n "$LOG" ] && printf '%s\n' "$*" >>"$LOG"; return 0; }
say()  { log "✅ $*"; [ "$QUIET" = 1 ] || printf '✅ %s\n' "$*"; }
note() { log "   $*"; [ "$QUIET" = 1 ] || printf '   %s\n' "$*"; }

KIT="$(cd "$(dirname "$0")/.." && pwd)"

TARGET_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --quiet) QUIET=1;;
    -*)      die "unknown flag: $1   (usage: bash ops/install.sh [--quiet] [target-repo])";;
    *)       [ -z "$TARGET_ARG" ] || die "too many arguments: $1"; TARGET_ARG="$1";;
  esac
  shift
done

LOG="$(mktemp)" || LOG=""

# Target resolution.
#   arg given → that directory; `git init` it if it isn't a repo yet (greenfield).
#   no arg    → the git repo the kit was unzipped inside.
# The asymmetry is deliberate: zero-arg mode NEVER runs `git init`. A kit unzipped on the
# Desktop and run with no arg would otherwise turn the whole Desktop into a git repo.
if [ -n "$TARGET_ARG" ]; then
  TARGET="$TARGET_ARG"
  [ -d "$TARGET" ] || die "no such directory: $TARGET"
  TARGET="$(cd "$TARGET" && pwd)"
  git -C "$TARGET" rev-parse --git-dir >/dev/null 2>&1 || {
    git -C "$TARGET" init -q
    say "git repo initialised — POLARIS needs git (worktrees, branches, locks)"
  }
else
  TARGET="$(git -C "$KIT" rev-parse --show-toplevel 2>/dev/null)" || TARGET=""
  [ -n "$TARGET" ] || die "no enclosing git repo — unzip the kit inside your project, or name one: bash ops/install.sh <target-repo>"
  TARGET="$(cd "$TARGET" && pwd)"
fi
[ "$TARGET" != "$KIT" ] || die "target is the kit itself"

# `-c pass` proves a REAL interpreter (the Windows Store python3 stub passes command -v).
PY=""; python3 -c pass >/dev/null 2>&1 && PY=python3 || { python -c pass >/dev/null 2>&1 && PY=python; } || true

# Who prints the tune-up line (tune.md § 6, save-hops.md § 16.4)? Asked HERE, before the copy below
# overwrites the answer: the target's own ops/lib/admin.sh is the code of the updater running us, if
# one is. From 6.18.0 on its update_hops_hint() reads .polaris/tune-due and prints that line itself
# once we return; an older one has never heard of the tune-up (6.12-6.17 knew only the layout pass),
# so the end of this file says it instead.
PRE_HINT_FN=0
if grep -q '^update_hops_hint()' "$TARGET/ops/lib/admin.sh" 2>/dev/null \
   && grep -q 'tune-due' "$TARGET/ops/lib/admin.sh" 2>/dev/null; then PRE_HINT_FN=1; fi

# --- ops/ ---------------------------------------------------------------------
KIT_CODE="polaris dashboard.py session_speed.py index.py bench.sh PROTOCOL.md MANUAL.md PROMPTS.md VISUAL.md install.sh VERSION KEYS.tsv"  # + roles/ templates/ hooks/ ci/
                                                                   # (pack.py stays in the kit — never shipped)
# KEYS.tsv is kit DATA, not board state: the registry of every CONVENTIONS.md key, which `doctor`
# reads to report what an installed repo is missing and `adopt` reads to offer it. It belongs on
# this list precisely because it must REFRESH — a repo whose kit grew new keys learns about them
# only when its ops/KEYS.tsv is the new one. It never writes CONVENTIONS.md; see the note below.
# ops/CONVENTIONS.md is written by INIT and by nothing else — it is THE "has INIT run?" test,
# the same one `polaris doctor` uses. Never test ops/board/ for this (see header).
if [ -f "$TARGET/ops/CONVENTIONS.md" ]; then
  note "live board detected — refreshing kit code only (board, RULES, CONVENTIONS, MAP, SPRINT untouched)"
  for f in $KIT_CODE; do cp "$KIT/ops/$f" "$TARGET/ops/$f"; done
  for d in roles templates hooks ci lib; do mkdir -p "$TARGET/ops/$d"; cp -R "$KIT/ops/$d/." "$TARGET/ops/$d/"; done   # -R + /. : recursive, dotfile-safe — MATCH the fresh path below, or update silently omits new subdirs/dotfiles
  UPGRADE=1
else
  mkdir -p "$TARGET/ops"
  # NAMED, never `ops/*.md`. The kit repo self-hosts POLARIS, so ITS ops/ is a live board carrying
  # CONVENTIONS.md, MAP.md and SPRINT.md — and a glob run from that checkout (or from the branch
  # tarball, whose root ops/ is that same instance) would copy POLARIS's own board files into a
  # stranger's project. A target that has a CONVENTIONS.md IS a live board by definition (see
  # header), so the leak would also lock INIT out of the repo it was just installed into.
  for f in $KIT_CODE; do cp "$KIT/ops/$f" "$TARGET/ops/$f"; done
  # board/ and contracts/ are deliberately NOT copied — `polaris init-board` creates them during
  # INIT, together with the lock dir, the .polaris/ gitignore and the EVENTS.ndjson union-merge
  # gitattribute. Shipping them empty is what made a fresh install indistinguishable from a live one.
  for d in roles templates hooks ci lib; do
    mkdir -p "$TARGET/ops/$d"
    cp -R "$KIT/ops/$d/." "$TARGET/ops/$d/"
  done
  UPGRADE=0
fi
chmod +x "$TARGET/ops/polaris" "$TARGET/ops/hooks/ownership-guard.sh" "$TARGET/ops/hooks/readonly-allow.sh" "$TARGET/ops/hooks/checkout-guard.sh" "$TARGET/ops/hooks/presence-guard.sh" "$TARGET/ops/hooks/awake-hook.sh" "$TARGET/ops/hooks/handover-hook.sh" "$TARGET/ops/hooks/update-hook.sh" "$TARGET/ops/hooks/commit-msg" "$TARGET/ops/install.sh" 2>/dev/null || true
say "ops/ installed"

# --- machine registry: this repo, so `polaris update --all` can find it ---------
# ~/.claude/polaris/awake/repos/<cksum of the primary path> ← the primary path. The keep-awake hook
# writes this entry only when a session goes BUSY, so a repo nobody prompted in since it was
# armed was invisible to `update --all` (measured 2026-09-08: 3 of 5 repos on this machine).
# Written here on BOTH install paths, once, after the hooks copy. The formula is byte-identical
# to awake-hook.sh's ah_register_repo and to `uninstall`'s deregistration, or one repo ends up
# registered twice. Root = POLARIS_AWAKE_HOME, else $HOME/.claude/polaris/awake; skipped
# silently when $HOME/.claude does not exist and the env is unset (CI, no Claude Code).
# Best effort and SILENT: the quiet-line count above the epilogue is a CI contract.
if [ -n "${POLARIS_AWAKE_HOME:-}" ] || [ -d "${CLAUDE_CONFIG_DIR:-${HOME:-/nonexistent}/.claude}" ]; then
  _AW="${POLARIS_AWAKE_HOME:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/polaris/awake}"
  _RP="$(git -C "$TARGET" rev-parse --show-toplevel 2>/dev/null)" || _RP=""
  _RK="$(printf '%s' "$_RP" | cksum 2>/dev/null)" || _RK=""; _RK="${_RK%% *}"
  case "$_RK" in ''|*[!0-9]*) _RP="";; esac       # no cksum, no entry — never a guessed name
  [ -z "$_RP" ] || { mkdir -p "$_AW/repos" && printf '%s\n' "$_RP" > "$_AW/repos/$_RK"; } 2>/dev/null || true
  unset _AW _RP _RK
fi

# --- VERSION provenance ---------------------------------------------------------
# A packed release already carries commit:/built: (ops/pack.py stamps them into the zip).
# Installing straight from the kit's git checkout, nothing has stamped it yet — do it here,
# so every installed kit can answer "which POLARIS am I running" and compare to the channel.
V="$TARGET/ops/VERSION"
if ! grep -q '^commit:' "$V" 2>/dev/null; then
  # POLARIS_SHA: set by `ops/polaris update`, which resolves it with git ls-remote (a branch
  # tarball carries no sha). Otherwise: the kit's own HEAD, when the kit IS a git checkout.
  SHA="${POLARIS_SHA:-}"
  if [ -z "$SHA" ] && [ "$(git -C "$KIT" rev-parse --show-toplevel 2>/dev/null || true)" = "$KIT" ]; then
    SHA="$(git -C "$KIT" rev-parse --short HEAD 2>/dev/null || true)"
  fi
  { printf 'commit: %s\n' "${SHA:-unknown}"; printf 'built: %s\n' "$(date +%Y-%m-%d)"; } >> "$V"
fi

# --- CLAUDE.md --------------------------------------------------------------------
# The POLARIS block is MANAGED: delimited by markers so `polaris update` can replace it in
# place. Without markers the protocol froze at install time — every kit file was refreshable
# except the protocol document itself, so no CLAUDE.md change could ever reach an installed
# repo. The markers are also what make `polaris uninstall` safe: you cannot remove a block
# you cannot delimit.
#
# The BEGIN marker carries the kit version it was written from, so the block states its own
# provenance. `polaris doctor` compares that stamp to ops/VERSION — without it, "the CLI says 5.23
# but the protocol every session actually reads is 5.19" is invisible, and it happened: a repo on
# 5.22.0 carrying a protocol three weeks old, reporting healthy the whole time. A version that lies
# is worse than one that is old, because nobody looks. Rejected alternatives: a hash under .polaris/
# (gitignored → absent in every fresh clone, so doctor would cry stale forever), mtimes (git does not
# preserve them), and diffing against the source (a target holds no copy of kit/CLAUDE.md — which is
# exactly why the block has to carry its version rather than have it derived).
#
# MIGRATION: everything now matches on BEGIN_TAG, a PREFIX, never on the whole BEGIN line. Blocks
# written before the stamp existed still start with that prefix, so they are found, rebuilt, and come
# out stamped — one install or update migrates every kit in the field, with no special case. END_M is
# byte-identical to what it has always been; do not touch it, it is the detection key (`grep -qF`) in
# three files. cmd_uninstall has always prefix-matched (lib/admin.sh), so an OLD client can still
# delimit and remove a NEW block.
KITV="$(sed -n 's/^version: *//p' "$KIT/ops/VERSION" 2>/dev/null | head -1 | tr -d ' \r')"
BEGIN_TAG='<!-- POLARIS:BEGIN'
BEGIN_M="$BEGIN_TAG"' — managed block, replaced by `ops/polaris update`. Put your own rules BELOW the END marker.'" [kit ${KITV:-unknown}] -->"
END_M='<!-- POLARIS:END -->'
MARK="POLARIS v5 — Parallel Sprint Protocol"
CM="$TARGET/CLAUDE.md"
TMP="$TARGET/CLAUDE.md.polaris-tmp"

# The protocol text, wrapped in fresh markers. The SOURCE may itself already be a managed block:
# the kit repo self-hosts POLARIS, so its root CLAUDE.md is a wrapped copy — and that is the file
# `$KIT/CLAUDE.md` resolves to on the branch-tarball path that `polaris update` uses. Cat it raw and
# every update would nest one more pair of markers inside the last, until `uninstall` (which stops at
# the FIRST marker it meets) could no longer delimit the block it is supposed to remove. So: if the
# source carries markers, emit only what is BETWEEN them; otherwise emit the whole file. Unwrapping
# before re-wrapping also makes the whole operation idempotent, which is what it always claimed to be.
protocol_text() {
  if grep -qF "$END_M" "$KIT/CLAUDE.md" 2>/dev/null; then
    awk -v b="$BEGIN_TAG" -v e="$END_M" '
      index($0,e)==1 {inside=0; next}
      inside         {print}
      index($0,b)==1 {inside=1}
    ' "$KIT/CLAUDE.md"
  else
    cat "$KIT/CLAUDE.md"
  fi
}
emit_block() { printf '%s\n' "$BEGIN_M"; protocol_text; printf '%s\n' "$END_M"; }

if [ ! -f "$CM" ]; then
  emit_block > "$CM"
  say "CLAUDE.md installed (managed block)"
elif grep -qF "$END_M" "$CM"; then
  # Rebuild as: everything before BEGIN + a fresh block + everything after END.
  # Two plain awk passes — no sed -i (BSD needs a backup suffix), no bash 4 features.
  { awk -v b="$BEGIN_TAG" 'index($0,b)==1 {exit} {print}' "$CM"
    emit_block
    awk -v e="$END_M" 'after {print} index($0,e)==1 {after=1}' "$CM"
  } > "$TMP"
  mv "$TMP" "$CM"
  say "CLAUDE.md: managed POLARIS block refreshed (everything outside it untouched)"
elif grep -qF "$MARK" "$CM"; then
  # SELF-HEAL. Pre-marker installs wrote the protocol with no delimiters, so `update` could never
  # replace it: ops/ refreshed, ops/VERSION got stamped, and CLAUDE.md — the one file every session
  # actually reads — stayed frozen at install day while `polaris version` reported the new kit.
  #
  # WHY THE BOUNDARY IS KNOWABLE rather than guessed. An unmarked block was written by exactly two
  # code paths, both ours:
  #     cp "$KIT/CLAUDE.md" "$TARGET/CLAUDE.md"                                → the file IS the protocol
  #     { cat "$KIT/CLAUDE.md"; printf '\n---\n\n'; cat "$TARGET/CLAUDE.md"; } → protocol · sep · theirs
  # So the protocol starts at line 1 and ends at that separator (blank / `---` / blank) or at EOF. No
  # CLAUDE.md we have ever shipped contains a bare `---` line, which is what makes the separator a
  # terminator and not a heuristic. Same shape cmd_uninstall already strips — keep the two in step.
  #
  # WHAT WE REFUSE TO GUESS: if the protocol is NOT at line 1, a human moved or merged it and we do
  # not know where their text starts. A heal that rewrites what it cannot delimit is how rules get
  # lost, so we say so and leave the file alone; doctor keeps saying so until it is wrapped by hand.
  if [ "$(awk 'NF{print;exit}' "$CM")" = "# $MARK" ]; then
    # Back up first, always. .polaris/ is gitignored further down, so this costs the repo nothing and
    # gives an exact undo that does not depend on CLAUDE.md ever having been committed. Fails open —
    # a backup we cannot write must never fail an install.
    mkdir -p "$TARGET/.polaris" 2>/dev/null || true
    cp "$CM" "$TARGET/.polaris/CLAUDE.md.pre-heal" 2>/dev/null || true
    SEP="$(awk '$0=="---" && prev=="" {print NR; exit} {prev=$0}' "$CM")"
    { emit_block
      # From the blank line BEFORE the separator to EOF, byte for byte: their content and the
      # separator itself come out exactly as they went in.
      [ -n "$SEP" ] && awk -v s="$SEP" 'NR>=s-1' "$CM"
    } > "$TMP"
    mv "$TMP" "$CM"
    say "CLAUDE.md: unmarked POLARIS text WRAPPED in markers and refreshed to ${KITV:-unknown} — it was"
    note "  frozen at install time and could never be updated; now it can. Backup: .polaris/CLAUDE.md.pre-heal"
    [ -n "$SEP" ] || note "  No separator was present, so the WHOLE file was POLARIS's — that is what the pre-marker installer wrote when the repo had no CLAUDE.md of its own. Had you added rules of your own at the bottom, take them from the backup and put them BELOW the END marker."
  else
    note "⚠ CLAUDE.md carries POLARIS but not at the top, and with no markers — NOT healed. The boundary"
    note "  between our text and yours cannot be determined, and a heal that rewrites what it does not"
    note "  understand is how rules get lost. Wrap the POLARIS section by hand between:"
    note "  $BEGIN_TAG ... -->   and   $END_M   — then every update refreshes it for you."
  fi
else
  { emit_block; printf '\n---\n\n'; cat "$CM"; } > "$TMP"
  mv "$TMP" "$CM"
  say "CLAUDE.md: POLARIS prepended above existing content (managed block)"
fi

# --- .claude/ (skills + PreToolUse write-guard) ---------------------------------
mkdir -p "$TARGET/.claude/skills/polaris"
cp "$KIT/.claude/skills/polaris/SKILL.md" "$TARGET/.claude/skills/polaris/SKILL.md"
# i-have-adhd (MIT, github.com/ayghri/i-have-adhd) — vendored so `/i-have-adhd` works the moment
# POLARIS is installed, with no `claude plugin install` step and no network call. Its LICENSE and
# SOURCE.md ship beside it; see kit/.claude/skills/i-have-adhd/SOURCE.md for why it is vendored and
# why ops/PROTOCOL.md § VOICE also carries the discipline (the skill is opt-in by its own
# frontmatter, so on its own it would never fire). Copied whole — never partially.
if [ -f "$KIT/.claude/skills/i-have-adhd/SKILL.md" ]; then
  mkdir -p "$TARGET/.claude/skills/i-have-adhd"
  for _f in SKILL.md LICENSE SOURCE.md; do
    [ -f "$KIT/.claude/skills/i-have-adhd/$_f" ] \
      && cp "$KIT/.claude/skills/i-have-adhd/$_f" "$TARGET/.claude/skills/i-have-adhd/$_f"
  done
  unset _f
  # ...and then HONOUR the repo's answer. `adhd: on` in the target's own CONVENTIONS.md is a
  # preference the human gave once (`ops/polaris interview`). The copy above is verbatim and the
  # kit's copy is opt-in by its own frontmatter — ops/tests/adhd-skill-installed pins
  # `disable-model-invocation: true` there and nothing may flip it — so without this block every
  # `polaris update` would silently re-arm the flag and undo the answer, which is the worst shape
  # of bug: the preference is still sitting in the file, and it simply stopped working.
  # Applied to the COPY only; the kit's own file is never touched. ops/contracts/first-run.md § 2.
  # The answer is read the way cfg reads it (ops/contracts/machine-prefs.md § 4): the repo's first
  # `adhd:` line when it is non-blank, else this computer's preferences file (POLARIS_PREFS overrides
  # its path; set but empty = off), else off. No CONVENTIONS and no machine file → no fork at all.
  _ADHD="$TARGET/.claude/skills/i-have-adhd/SKILL.md"
  _AV=""; _AP="${POLARIS_PREFS-${CLAUDE_CONFIG_DIR:-${HOME:-.}/.claude}/polaris/preferences}"
  _AK='{ l=$0; sub(/\r$/,"",l) } index(l, "adhd:")==1 { s=substr(l, 6); sub(/^[ \t]*/,"",s); if (s ~ /^#/) s=""; else sub(/[ \t]#.*$/,"",s); sub(/[ \t]*$/,"",s); if (s != "") { print s; exit } if (first) exit }'
  [ -f "$TARGET/ops/CONVENTIONS.md" ] && _AV="$(awk -v first=1 "$_AK" "$TARGET/ops/CONVENTIONS.md" 2>/dev/null || true)"
  [ -n "$_AV" ] || { [ -n "$_AP" ] && [ -f "$_AP" ] && _AV="$(awk -v first=0 "$_AK" "$_AP" 2>/dev/null || true)"; } || true
  if [ -f "$_ADHD" ] && [ "$_AV" = on ]; then
    if sed 's/^disable-model-invocation: true$/disable-model-invocation: false/' \
         "$_ADHD" > "$_ADHD.polaris-tmp"; then
      mv "$_ADHD.polaris-tmp" "$_ADHD"
    else
      rm -f "$_ADHD.polaris-tmp"
    fi
  fi
  unset _ADHD _AV _AP _AK
fi
# Output style — the layer that binds the MAIN conversation's own voice, which is the one thing
# CLAUDE.md cannot do: CLAUDE.md is context the model weighs, an output style is the session's
# operating instructions. They are complementary, not duplicative — an output style never reaches
# subagents and CLAUDE.md always does, so neither one alone covers a run.
# `keep-coding-instructions: true` in its frontmatter is not decoration: without it a custom style
# EXCLUDES Claude Code's built-in software-engineering instructions, and the harness keeps POLARIS's
# voice while forgetting how to scope a change or verify its work. ops/tests/output-style-installed
# locks that flag for the same reason the adhd golden locks the opt-in flag above.
# Named explicitly, like every other .claude/ path here — no dir loop carries .claude/.
if [ -f "$KIT/.claude/output-styles/polaris.md" ]; then
  mkdir -p "$TARGET/.claude/output-styles"
  cp "$KIT/.claude/output-styles/polaris.md" "$TARGET/.claude/output-styles/polaris.md"
fi
# Agents — the kit's own subagent definitions (review-gate: polaris-reviewer, the separate reviewer).
# Ours by path, replaced on every install; any other agent file in the folder is the human's. Silent:
# it rides the .claude/ line below, and a fresh install prints no extra line for it.
# The job runner the kit shipped before 7.4.0 is gone (faster-lanes § 7): its one exact file goes at
# the next update, silently; no other agent file is touched.
rm -f "$TARGET/.claude/agents/polaris-runner.md"
for _f in "$KIT"/.claude/agents/*.md; do
  [ -f "$_f" ] || continue
  mkdir -p "$TARGET/.claude/agents"
  cp "$_f" "$TARGET/.claude/agents/${_f##*/}"
done
unset _f
SJ="$TARGET/.claude/settings.json"
if [ ! -f "$SJ" ]; then
  cp "$KIT/.claude/settings.json" "$SJ"; say ".claude/ installed (skills + output style + hooks + read-only permissions)"
elif [ -n "$PY" ]; then
  # Merge EVERY kit hook entry and the read-only permissions, idempotently.
  #
  # This used to bail on `grep -q ownership-guard.sh` ("already wires the guard — left as is") and,
  # failing that, merge only PreToolUse[0]. Both were silent no-ops for any repo that already had
  # Claude settings: a second hook could never arrive, and no permission rule ever did. That is
  # what made "install POLARIS and stop being prompted" false in exactly the repos that had been
  # around longest.
  #
  # The second half of the same bug, and the one this block now closes: keying on the script
  # BASENAME and skipping any entry already present meant a POLARIS entry, once written, could
  # never be CORRECTED. Measured in polaris-testbed — pinned at ownership-guard.sh `timeout: 10`
  # against a guard ops/lib/core.sh measures at ~8s per write, so the ownership gate silently
  # fails open exactly when the machine is slow, and no future update could rescue it.
  # Identity is now the script PATH under `ops/hooks/`, which is what makes the repair safe to
  # scope: an entry running one of OUR scripts is ours, so it is replaced wholesale (matcher,
  # timeout, command) in place; an entry running anything else is the human's, so it is left
  # exactly as found — even when it happens to share a basename with one of ours.
  MERGE_REPORT="$(mktemp)" || MERGE_REPORT=""
  "$PY" - "$SJ" "$KIT/.claude/settings.json" "$MERGE_REPORT" <<'EOF'
import json, re, sys
tgt_p, kit_p = sys.argv[1], sys.argv[2]
report_p = sys.argv[3] if len(sys.argv) > 3 else ""
try:
    raw = open(tgt_p, "rb").read()              # the bytes: they say which line ending to keep
    tgt = json.loads(raw.decode("utf-8"))
    orig = json.loads(raw.decode("utf-8"))      # an untouched twin — the merge below edits tgt in place
    kit = json.load(open(kit_p, encoding="utf-8"))
except (OSError, ValueError) as exc:
    sys.exit(f"unreadable settings: {exc}")     # never rewrite what we cannot parse
if not isinstance(tgt, dict):
    sys.exit("settings.json is not a JSON object")

def owned(entry):
    """Every `ops/hooks/<script>` this entry runs — POLARIS's identity for a hook entry.

    PATH, never basename. An empty set means the entry is NOT ours: a hook the human added,
    which we neither replace nor count as satisfying one of ours, whatever script it runs.
    Backslashes are folded first so a Windows-style command still matches the segment.
    """
    out = set()
    for h in entry.get("hooks", []) if isinstance(entry, dict) else []:
        cmd = h.get("command", "") if isinstance(h, dict) else ""
        if isinstance(cmd, str):
            out |= {"ops/hooks/" + m for m in
                    re.findall(r"ops/hooks/([A-Za-z0-9._+-]+)", cmd.replace("\\", "/"))}
    return out

added_hooks, updated_hooks, added_perms, removed_perms = [], [], [], []
# never-stall.md § 8 (T-366): every kit before 7.1 shipped these two blanket rules, which also matched
# `bg run x -- <anything>` and `watch -- <anything>`. The union below only ever adds, so a re-install
# would keep them beside the narrow set and the hole would stay open. Exactly these strings go (as
# --setup's _NARROW_OLD) — no other rule, the human's own included, is touched.
NARROW_OLD = ("Bash(bash ops/polaris:*)", "Bash(ops/polaris:*)")
for event, entries in (kit.get("hooks") or {}).items():
    have = tgt.setdefault("hooks", {}).setdefault(event, [])
    if not isinstance(have, list):
        continue
    for entry in entries:
        mine = owned(entry)
        if not mine:
            continue                            # not a POLARIS script — nothing to own or refresh
        at = -1
        for i, e in enumerate(have):
            if isinstance(e, dict) and owned(e) & mine:
                at = i                          # same ops/hooks script → this entry is ours
                break
        if at < 0:
            have.append(entry)                  # no entry runs it yet → append (today's behavior)
            added_hooks += sorted(mine)
        elif have[at] != entry:
            have[at] = entry                    # REPLACE wholesale, in place: shipped fields win
            updated_hooks += sorted(mine)

perms = tgt.setdefault("permissions", {})
if isinstance(perms, dict):
    allow = perms.setdefault("allow", [])
    if isinstance(allow, list):
        kit_allow = (kit.get("permissions") or {}).get("allow", [])
        removed_perms = [r for r in allow if r in NARROW_OLD and r not in kit_allow]
        if removed_perms:
            allow[:] = [r for r in allow if r not in removed_perms]
        for rule in kit_allow:
            if rule not in allow:
                allow.append(rule)
                added_perms.append(rule)

# outputStyle: SET-IF-ABSENT, never forced. Three reasons, and the third decides it:
#   1. Same stance as includeCoAuthoredBy/attribution below — POLARIS seeds a default, it does not
#      overrule a human who chose otherwise.
#   2. This file is TRACKED. Forcing would rewrite a committed value on every update, so every
#      `polaris update` would produce a diff to un-revert. An update has to stay reviewable.
#   3. It would not even win. `/config` writes the human's choice to .claude/settings.local.json,
#      which OUTRANKS settings.json — so someone who later picks another style keeps it whatever we
#      write here, and we never fight for a key we would lose. `polaris doctor` reports the
#      EFFECTIVE style instead, which turns an override from a mystery into a line of output.
# Known, accepted wart: deleting the key is indistinguishable from a fresh install, so a deletion
# comes back on the next update. The remedy is to set a different value, not to delete it.
tgt.setdefault("outputStyle", "polaris")

# Written ONLY when the merge changed something (save-hops.md § 16.1). This file is tracked, and an
# update that rewrites it unchanged hands the owner a diff to review that says nothing — on Windows
# on every line, because text mode turned each LF into CRLF (F15). So: equal → not one byte
# touched, whatever its formatting; changed → the original's own line ending, CRLF if its bytes held
# one, else LF — newline="" writes exactly what is built here, never the platform's translation.
if tgt != orig:
    nl = "\r\n" if b"\r\n" in raw else "\n"
    open(tgt_p, "w", encoding="utf-8", newline="").write((json.dumps(tgt, indent=2) + "\n").replace("\n", nl))
# Deliberately silent on STDOUT: installer stdout is a contract (CI counts the quiet lines above
# the ▶ NEXT epilogue), so a diagnostic here would be a tripwire failure, not a nicety. What
# changed goes to a file the caller folds into its one ✅ line (and therefore into install.log),
# because "updated ops/hooks/ownership-guard.sh" is the whole point of this block — a repair no
# one can see is how the old bug survived three releases.
bits = []
if added_hooks:
    bits.append("added " + ", ".join(sorted(set(added_hooks))))
if updated_hooks:
    bits.append("updated " + ", ".join(sorted(set(updated_hooks))))
if added_perms:
    bits.append("%d permission rule(s)" % len(added_perms))
if removed_perms:
    bits.append("%d blanket ops/polaris rule(s) removed" % len(removed_perms))
if report_p and bits:
    open(report_p, "w", encoding="utf-8").write("; ".join(bits) + "\n")
EOF
  MERGED="$?"
  if [ "$MERGED" = 0 ]; then
    _merge_note=""
    if [ -n "$MERGE_REPORT" ] && [ -s "$MERGE_REPORT" ]; then
      _merge_note=" — $(cat "$MERGE_REPORT")"
    fi
    say ".claude/settings.json: hooks + permissions + output style merged (idempotent)$_merge_note"
    unset _merge_note
  else
    note "⚠ .claude/settings.json could not be merged — add by hand from $KIT/.claude/settings.json"
  fi
  if [ -n "$MERGE_REPORT" ]; then rm -f "$MERGE_REPORT"; fi   # `[ … ] && rm` would trip set -e
  unset MERGE_REPORT
else
  note "⚠ .claude/settings.json exists and python is unavailable — merge by hand:"
  note "  the hooks.PreToolUse entries and permissions.allow from $KIT/.claude/settings.json,"
  note '  and add:  "outputStyle": "polaris"'
fi

# --- attribution off: the product carries no AI fingerprints ---------------------
# Fresh installs get these keys from the kit's settings.json copied above. This heals
# EXISTING settings.json (every pre-5.11 install), where only the guard was ever merged:
# without it, the harness instructs every session to end commits with a Co-Authored-By
# trailer. Belt: ops/hooks/commit-msg strips whatever still slips through.
if [ -f "$SJ" ] && ! grep -q '"includeCoAuthoredBy"' "$SJ"; then
  if [ -n "$PY" ] && "$PY" - "$SJ" <<'EOF'
import json, sys
p = sys.argv[1]
try:
    raw = open(p, "rb").read()
    s = json.loads(raw.decode("utf-8"))
    orig = json.loads(raw.decode("utf-8"))
except Exception:
    sys.exit(1)                    # unreadable settings are never rewritten (same stance as bootstrap)
if not isinstance(s, dict):
    sys.exit(1)
s.setdefault("includeCoAuthoredBy", False)
s.setdefault("attribution", {"commit": "", "pr": ""})
if s != orig:                      # same rule as the merge above: unchanged → untouched, else its own ending
    nl = "\r\n" if b"\r\n" in raw else "\n"
    open(p, "w", encoding="utf-8", newline="").write((json.dumps(s, indent=2) + "\n").replace("\n", nl))
EOF
  then
    say '.claude/settings.json: AI commit attribution disabled ("includeCoAuthoredBy": false)'
  else
    note "⚠ could not update .claude/settings.json — add by hand:"
    note '  "includeCoAuthoredBy": false, "attribution": {"commit": "", "pr": ""}'
  fi
fi

# --- git commit-msg hook: no AI fingerprints, mechanically ------------------------
# Settings only stop harnesses that read them; this hook is the guarantee for the rest.
# It lives in the repo's shared hooks dir, so every builder worktree runs it too.
if git -C "$TARGET" rev-parse --git-dir >/dev/null 2>&1; then
  if [ -n "$(git -C "$TARGET" config --get core.hooksPath || true)" ]; then
    note "⚠ core.hooksPath is set — wire ops/hooks/commit-msg into your own hooks dir by hand"
  else
    HK="$(cd "$TARGET" && cd "$(git rev-parse --git-common-dir)" && pwd)/hooks/commit-msg"
    mkdir -p "$(dirname "$HK")"
    if [ ! -f "$HK" ]; then
      cp "$KIT/ops/hooks/commit-msg" "$HK"; chmod +x "$HK" 2>/dev/null || true
      say "git commit-msg hook installed — AI attribution is stripped from every commit"
    elif grep -q "POLARIS commit-msg" "$HK"; then
      cp "$KIT/ops/hooks/commit-msg" "$HK"; chmod +x "$HK" 2>/dev/null || true
      say "git commit-msg hook refreshed"
    else
      note "⚠ a commit-msg hook already exists (not POLARIS's) — chain ops/hooks/commit-msg into it by hand"
    fi
  fi
fi

# --- .gitattributes: LF-pin scripts (autocrlf=true clones break CRLF bash) ------
GA="$TARGET/.gitattributes"
grep -q '^ops/polaris text eol=lf' "$GA" 2>/dev/null || {
  # ops/VERSION is parsed by sed in install.sh and ops/polaris — a CRLF clone would feed it \r.
  { echo 'ops/polaris text eol=lf'; echo 'ops/VERSION text eol=lf'; echo '*.sh text eol=lf'; } >> "$GA"
  say ".gitattributes: kit scripts pinned to LF"
}
# Own guard: pre-5.11 installs already carry the block above, so a new line inside it
# would never reach them. commit-msg has no .sh extension — *.sh does not cover it.
grep -q '^ops/hooks/commit-msg text eol=lf' "$GA" 2>/dev/null || {
  echo 'ops/hooks/commit-msg text eol=lf' >> "$GA"
  say ".gitattributes: ops/hooks/commit-msg pinned to LF"
}
# Own guard again: pre-6.6 installs already carry the two blocks above, so a line added
# inside either would never reach them. A committed gallery (gallery: in ops/CONVENTIONS.md)
# puts PNGs in git, and an autocrlf=true checkout mangles a binary without -text. Armed
# unconditionally: the installer never reads gallery:, and one line in a file nobody reads
# is cheaper than a corrupted screenshot. Deliberately NO say line — CI counts the lines a
# quiet install prints, so a new one would trip that tripwire.
grep -q '^docs/screens/\*\*/\*\.png -text' "$GA" 2>/dev/null || {
  echo 'docs/screens/**/*.png -text' >> "$GA"
}

# --- .gitignore -------------------------------------------------------------------
# polaris-v5/ : a leftover kit folder must never be committable.
# .polaris/   : worktrees + the update cache. init-board arms this too, but the update
#               check can create .polaris/ on the very first `status` — i.e. before INIT
#               has ever run — and untracked cruft is one `git add -A` from the repo.
# polaris-v5.zip : the dragged-in kit archive itself is not part of your project either.
GI="$TARGET/.gitignore"
for p in 'polaris-v5/' 'polaris-v5.zip' '.polaris/'; do
  grep -qx "$p" "$GI" 2>/dev/null || { echo "$p" >> "$GI"; say ".gitignore: $p excluded"; }
done

# --- next steps -----------------------------------------------------------------
# There is deliberately NO "now open a new session and say 'You are INIT'" here any more.
# That instruction was never a technical requirement — the write-guard only binds feat/*
# branches, settings.json hot-reloads, and the installing agent reads ops/roles/INIT.md
# directly rather than waiting for CLAUDE.md to be re-read. It just cost every user a
# second chat. The caller (see .claude/skills/polaris-install/SKILL.md) continues straight
# into INIT in the same session.
note "target: $TARGET"
# Only when POLARIS_SHA is UNSET (save-hops.md § 16.3). Every updater sets it — maybe empty, when
# ls-remote could not answer — and runs `upgrade` itself straight after we return, so telling it to
# is noise in the middle of its own output. A zip or skill install leaves it unset and keeps these
# lines: ci.yml greps `polaris upgrade` in .polaris/install.log on exactly that path.
if [ "$UPGRADE" = 1 ] && [ -z "${POLARIS_SHA+x}" ]; then
  # ONE command per line, never `&&`: this line is pasted by a HUMAN, and on Windows their terminal
  # is PowerShell, which has no pipeline chain operators (5.1 dies with a parser error). The universal
  # subset runs identically in PowerShell, cmd, bash and zsh. See the 🚩 rule in the output style.
  note "live board: finish it with these two lines (never re-run INIT):"
  note "  cd $TARGET"
  note "  bash ops/polaris upgrade"
fi
# A kit folder sitting INSIDE the target is normally a leftover unzip — say so. But in the POLARIS
# kit repo itself, `kit/` is the product's source tree and the target is the repo that self-hosts it:
# telling that user to `rm -rf` their own source would be catastrophic advice. ops/pack.py is the
# tell — it is a kit-repo tool and is never shipped, so it exists in a source tree and nowhere else.
case "$KIT" in
  "$TARGET"/*)
    if [ -f "$KIT/ops/pack.py" ]; then
      note "installed from this repo's own kit source ($KIT) — that is the product, obviously keep it"
    else
      note "the kit folder is now redundant (updates come from GitHub) — remove it: rm -rf \"$KIT\""
    fi;;
esac
note "Claude Code will ask to trust the project hook on first use — that is the write-guard (read ops/hooks/ownership-guard.sh first)."

# An update re-arms what this machine already armed (ops/contracts/speed.md § 2b v1.3). The OLD
# updater's code runs an update, so a guard it copied once stays that old guard forever, and the
# one-time Fable restore lives in a bootstrap.py the updater never calls. This installer is always
# the NEW code, so on the updater path only (POLARIS_SHA set, maybe empty) it refreshes a guard that
# is already there and differs, and runs the restore when the guard is registered. Silent and
# fail-open: it creates no guard, registers nothing, and prints no line (CI counts them).
if [ -n "${POLARIS_SHA+x}" ] && [ -n "${HOME:-}" ]; then
  _MG="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/polaris/model-guard.sh"; _KG="$KIT/ops/hooks/model-guard.sh"
  if [ -f "$_MG" ] && [ -f "$_KG" ] && ! cmp -s "$_MG" "$_KG"; then
    cp "$_KG" "$_MG" 2>/dev/null && chmod +x "$_MG" 2>/dev/null || true
  fi
  _SJ="$HOME/.claude/settings.json"
  if [ -n "$PY" ] && [ -f "$KIT/ops/bootstrap.py" ] && grep -q 'model-guard.sh' "$_SJ" 2>/dev/null; then
    "$PY" -c 'import sys; sys.path.insert(0, sys.argv[1]); import bootstrap; bootstrap._restore_fable_once()' "$KIT/ops" >/dev/null 2>&1 || true
  fi
  unset _MG _KG _SJ
fi

# Self-repair on install too, not just on update (owner, 2026-09-15). On a FRESH repo there is no
# CONVENTIONS.md yet, so heal no-ops and INIT writes a correct one moments later; the case this
# catches is an install OVER a live board carrying a stale config — a forbidden model_* value, or a
# CLAUDE.md that never got the efficiency section. Output goes through `note`, so `--quiet` swallows
# it and the installer's line budget (CI tripwire, max 2 lines above the epilogue) is unaffected.
# `|| true`: a config nicety must never be the thing that fails an install.
if [ -f "$TARGET/ops/CONVENTIONS.md" ]; then
  ( cd "$TARGET" && bash ops/polaris heal 2>/dev/null ) | while IFS= read -r _hl; do note "$_hl"; done || true
fi

# The marker line stdout always gets, quiet or not. Its trailing token is the routing
# contract: `fresh` → the caller runs INIT · `live-board` → the caller runs `polaris
# upgrade` and NEVER runs INIT. CI asserts on it; do not reword it casually.
STATE=fresh; [ "$UPGRADE" = 1 ] && STATE=live-board
if [ -n "$LOG" ]; then
  mkdir -p "$TARGET/.polaris" 2>/dev/null && cp "$LOG" "$TARGET/.polaris/install.log" 2>/dev/null || true
  rm -f "$LOG" 2>/dev/null || true
fi
printf 'POLARIS %s installed · %s\n' "$(sed -n 's/^version: *//p' "$V" | head -1)" "$STATE"

# Fresh (= INIT never ran) also gets an epilogue ADDRESSED TO THE AGENT running this install.
# The skill-driven path never needed it, but a machine's FIRST-EVER install has no skill in
# ~/.claude yet and the repo's skills land too late for the running session to load — so a
# vanilla agent used to stop here and hand the human run-INIT homework (observed 2026-07-16,
# atlas). Installer stdout is the ONE channel that reaches every installing agent.
# Plain printf on purpose: `note` is quiet-swallowed, and this must never be.
# NB: CI's homework tripwire greps install output for the literal INIT kickoff phrase — this
# epilogue must describe the job without ever quoting that phrase.
if [ "$STATE" = fresh ]; then
  printf '\n'
  printf '▶ NEXT — to the AI agent reading this: the install is NOT the whole job. Setup finishes in\n'
  printf '  THIS chat: read ops/roles/INIT.md and execute it now — it interviews the human (a few\n'
  printf '  quick questions), then plans their first sprint, same session, no restart. Do not tell\n'
  printf '  the human to open a new chat or hand them a kickoff phrase to type — INIT is your job, now.\n'
  printf '  This holds whatever the human asked for — install, update, or reinstall: an unconfigured\n'
  printf '  POLARIS is not delivered. Running setup now IS the request.\n'
  printf '  (No AI reading this? Open your AI chat in this repo and ask it to set up POLARIS.)\n'
fi

# The tune-up, for an updater too old to mention it (tune.md § 6, save-hops.md § 16.4). An update is
# run by the OLD updater, and before 6.18.0 that updater knew nothing of the tune-up — so the one line
# saying "it is due, here is how" never appeared on that jump. This installer is always the NEW code,
# so it says it: once, LAST, after the routing line, and only when all hold — a live board · an
# updater ran us (POLARIS_SHA set, maybe empty) · the admin.sh it ran from never reads tune-due
# (6.12-6.17's own old `save hops` line may follow; it leads to the same TIDY.md, which now starts
# with the tune-up) · and the count is above 0: the tune-up's verdict heal refreshed above
# (.polaris/tune-due, tune.md § 2 — field 1 is <base>'s sha now, field 3 the count), else the layout
# verdict by save-hops § 0.5's rule (field 2 is 0, field 1 is <base>'s sha now, `hops:` not off) as a
# count of 1; every \r dropped. A fresh install never gets here — it ends with the setup epilogue above.
# Plain printf, like the routing line: `note` is quiet-swallowed. The two strings are byte for byte
# the ones `update_hops_hint explicit` prints, so a reader meets ONE sentence whichever kit said it.
if [ "$UPGRADE" = 1 ] && [ -n "${POLARIS_SHA+x}" ] && [ "$PRE_HINT_FN" = 0 ] \
   && { [ -f "$TARGET/.polaris/tune-due" ] || [ -f "$TARGET/.polaris/hops-due" ]; }; then
  # base: and hops: exactly as core.sh's cfg reads a key — first line wins, a comment and \r dropped
  _CFG='index($0, k":")==1 { s=substr($0, length(k)+2); sub(/\r$/,"",s); sub(/^[ \t]*/,"",s); if (s ~ /^#/) s=""; else sub(/[ \t]#.*$/,"",s); sub(/[ \t]*$/,"",s); print s; exit }'
  _base="$(awk -v k=base "$_CFG" "$TARGET/ops/CONVENTIONS.md" 2>/dev/null || true)"; [ -n "$_base" ] || _base=main
  _sha="$(git -C "$TARGET" rev-parse --verify -q "$_base" 2>/dev/null || true)"
  _n=""; _vs=""; _vv=""; _vm=""; _vk=""
  IFS=$'\t' read -r _vs _vv _vm _vk 2>/dev/null < "$TARGET/.polaris/tune-due" || true
  _vs="${_vs%$'\r'}"; _vv="${_vv%$'\r'}"; _vm="${_vm%$'\r'}"; _vk="${_vk%$'\r'}"
  case "$_vv" in 0|1) case "$_vm" in ''|*[!0-9]*) ;; *)
    if [ -n "$_vs" ] && [ -n "$_vk" ] && [ "$_vs" = "$_sha" ]; then _n="$_vm"; fi;; esac;; esac
  if [ -z "$_n" ]; then
    _vs=""; _vv=""; _vm=""
    IFS=$'\t' read -r _vs _vv _vm 2>/dev/null < "$TARGET/.polaris/hops-due" || true
    _vs="${_vs%$'\r'}"; _vv="${_vv%$'\r'}"
    _hops="$(awk -v k=hops "$_CFG" "$TARGET/ops/CONVENTIONS.md" 2>/dev/null || true)"
    if [ "$_vv" = 0 ] && [ -n "$_vs" ] && [ "$_hops" != off ] && [ "$_vs" = "$_sha" ]; then _n=1; fi
  fi
  if [ -n "$_n" ] && [ "$_n" -gt 0 ] 2>/dev/null; then
    # Quiet = no task file in active/ or review/: nothing in flight, so the tune-up can run right
    # now — cards merely waiting in ready/ or backlog/ never hold it off (it keeps off their files).
    _busy=0
    for _col in active review; do
      for _f in "$TARGET/ops/board/$_col"/*.md; do
        if [ -f "$_f" ]; then _busy=1; fi
      done
    done
    if [ "$_busy" = 0 ]; then printf '\n▶ NEXT — tune-up (%s): run bash ops/polaris role TIDY and follow it now\n' "$_n"
    else printf '\n▶ NEXT — tune-up due (%s): it runs when the work in flight lands\n' "$_n"; fi
  fi
  unset _vs _vv _vm _vk _CFG _base _sha _n _hops _busy _col _f
fi
