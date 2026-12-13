#!/usr/bin/env bash
# tools/release.sh — the release steps after the proof: tag, dogfood, cache (docs/RELEASE.md).
# This repo's own tool: it never ships in the kit.
#
#   bash tools/release.sh tag     [--dry-run]   tag v<version> on the base, push only that tag, wait for the zip
#   bash tools/release.sh dogfood [--dry-run]   install the published zip here, re-pin cli-help, commit, push the base
#   bash tools/release.sh cache   [--dry-run]   check the zip's SHA-256, then refresh this machine's kit store
#
# The version is `version:` in kit/ops/VERSION. Every part refuses rather than guesses: one line,
# `⛔ release: <what is wrong> — <the fix>`, exit 1. Every part is safe to run twice. Never a
# force-push, never a moved tag. --dry-run runs only the local, read-only checks (git status,
# rev-parse, show, ls-remote) and prints every other command instead of running it.
#
# Test stand-ins (golden release-steps): RELEASE_CI (replaces `bash tools/proof.sh --await`, given
# the job name) · RELEASE_DIGEST (prints the published zip's SHA-256, given the tag) · RELEASE_ZIP
# (a local file in place of the download) · RELEASE_DOGFOOD (replaces `python kit/ops/pack.py
# --dogfood`) · RELEASE_AUTH (replaces `gh auth status`) · RELEASE_POLL (seconds between waits). THE RULE: they take effect ONLY when the
# remote `origin` is a local path — EVERY one of its configured, fetch and push addresses starts
# with /, ./, ../ or a drive letter. One URL (https://, ssh://, file://) or host:path turns them all
# off, and with them proof.sh's own seams (PROOF_*) and pack.py's (POLARIS_DOGFOOD_ZIP), so no
# stand-in can ever skip a check in a real release.
# bash 3.2-safe: no arrays, no mapfile, no `case` inside $(...), no GNU-only flags.
set -eu

ZIPNAME="polaris-v5.zip"
JOBS="ubuntu-latest windows-latest macos-latest"
WAIT_MAX=1200

usage() { echo "usage: bash tools/release.sh tag|dogfood|cache [--dry-run]"; exit 2; }
say() { printf '%s\n' "$*"; }
refuse() { printf '⛔ release: %s\n' "$*"; exit 1; }

PART=""
DRY=0
for a in "$@"; do
  case "$a" in
    --dry-run) DRY=1 ;;
    tag|dogfood|cache) [ -z "$PART" ] || usage; PART="$a" ;;
    *) usage ;;
  esac
done
[ -n "$PART" ] || usage

# act <shown> <command...> — print, then run (or only print, under --dry-run). Returns the rc.
act() {
  local shown="$1"; shift
  if [ "$DRY" = 1 ]; then say "would run: $shown"; return 0; fi
  say "run: $shown"
  "$@"
}

# ---- where we are -----------------------------------------------------------------------------
top="$(git rev-parse --show-toplevel 2>/dev/null)" || refuse "this is not a git repo — run it from the kit repo's folder"
cd "$top"
[ -f kit/ops/VERSION ] || refuse "there is no kit/ops/VERSION here — run it from the kit repo's folder"
vline() { sed -n "s/^$1: *//p" | head -1 | sed 's/ *#.*//' | tr -d ' \r'; }
KV="$(vline version < kit/ops/VERSION)"
case "$KV" in
  ''|*[!0-9.]*|.*|*.|*..*) refuse "kit/ops/VERSION has no clear version line — fix that file, then run this again" ;;
esac
TAG="v$KV"
BASE=""
if [ -f ops/CONVENTIONS.md ]; then BASE="$(vline base < ops/CONVENTIONS.md)"; fi
[ -n "$BASE" ] || BASE=main
REPO_URL="$(vline repo < kit/ops/VERSION)"
SLUG="${REPO_URL#https://github.com/}"; SLUG="${SLUG%.git}"
case "$SLUG" in
  */*) case "$SLUG" in *:*|*/*/*) SLUG="" ;; esac ;;
  *) SLUG="" ;;
esac
[ -n "$SLUG" ] || refuse "kit/ops/VERSION has no github.com repo: line — fix that file, then run this again"
git remote get-url origin >/dev/null 2>&1 || refuse "there is no remote named origin — add it, then run this again"

# ---- the stand-in rule ------------------------------------------------------------------------
is_local() {
  case "$1" in
    *://*) return 1 ;;
    /*|./*|../*|[A-Za-z]:/*|[A-Za-z]:\\*) return 0 ;;
  esac
  return 1
}
# EVERY address counts: a remote can list several fetch and push addresses, and `git push origin`
# pushes to each one. One address that is not a local path turns the stand-ins off.
all_local() {
  local u n=0
  while IFS= read -r u; do
    u="${u%$(printf '\r')}"
    [ -n "$u" ] || continue
    n=$((n + 1))
    is_local "$u" || return 1
  done
  [ "$n" -gt 0 ]
}
LOCAL=0
if git config --get-all remote.origin.url | all_local \
  && git remote get-url --all origin | all_local \
  && git remote get-url --push --all origin | all_local; then
  if ! git config --get-all remote.origin.pushurl >/dev/null 2>&1 \
    || git config --get-all remote.origin.pushurl | all_local; then LOCAL=1; fi
fi
CI_CMD="bash tools/proof.sh --await"
DIGEST_CMD=""
AUTH_CMD=""
ZIP_FILE=""
DOGFOOD_CMD="python kit/ops/pack.py --dogfood"
POLL=15
asked="${RELEASE_AUTH:-}${RELEASE_CI:-}${RELEASE_DIGEST:-}${RELEASE_ZIP:-}${RELEASE_DOGFOOD:-}${RELEASE_POLL:-}"
if [ "$LOCAL" = 1 ]; then
  if [ -n "${RELEASE_CI:-}" ]; then CI_CMD="$RELEASE_CI"; fi
  if [ -n "${RELEASE_DIGEST:-}" ]; then DIGEST_CMD="$RELEASE_DIGEST"; fi
  if [ -n "${RELEASE_AUTH:-}" ]; then AUTH_CMD="$RELEASE_AUTH"; fi
  if [ -n "${RELEASE_ZIP:-}" ]; then ZIP_FILE="$RELEASE_ZIP"; fi
  if [ -n "${RELEASE_DOGFOOD:-}" ]; then DOGFOOD_CMD="$RELEASE_DOGFOOD"; fi
  case "${RELEASE_POLL:-}" in ''|*[!0-9]*) ;; *) POLL="$RELEASE_POLL" ;; esac
  if [ -n "$asked" ]; then say "test stand-ins on: origin is a local path"; fi
else
  if [ -n "$asked" ]; then say "test stand-ins ignored: origin is not a local path"; fi
  unset PROOF_GH PROOF_GOLDENS PROOF_SELFTEST PROOF_POLL PROOF_FIND_POLL POLARIS_DOGFOOD_ZIP || true
fi
if [ -n "$DIGEST_CMD" ]; then DIGEST_SHOWN="$DIGEST_CMD $TAG"
else DIGEST_SHOWN="gh api repos/$SLUG/releases/tags/$TAG (the digest of $ZIPNAME)"; fi

# ---- shared checks ----------------------------------------------------------------------------
short() { printf '%s' "$1" | cut -c1-7; }

clean_tree() {
  if [ -n "$(git status --porcelain)" ]; then
    refuse "the tree has changes — commit or stash them, then run this again"
  fi
}

# remote_sha <ref> — sets RSHA to the commit origin has for <ref> (a tag is peeled), or nothing.
# Runs in this shell, never inside $(...), so its refusal ends the script.
RSHA=""
remote_sha() {
  local out
  out="$(git ls-remote origin "$1" "$1^{}" 2>/dev/null)" || refuse "could not reach origin — check the network, then run this again"
  RSHA="$(printf '%s\n' "$out" | awk -v r="$1" '$2 == r "^{}" { p = $1 } $2 == r { l = $1 } END { print (p != "" ? p : l) }')"
}

# need_gh — gh is here and signed in, checked before anything waits on GitHub. In real use (no
# stand-ins) this is always `gh auth status`; RELEASE_AUTH replaces it only under the stand-in rule.
need_gh() {
  if [ -n "$AUTH_CMD" ]; then
    eval "$AUTH_CMD" >/dev/null 2>&1 || refuse "gh is not signed in — sign in with gh auth login, then run this again"
    return 0
  fi
  if [ -n "$DIGEST_CMD" ]; then return 0; fi
  command -v gh >/dev/null 2>&1 \
    || refuse "the gh command is not here — install GitHub's gh and sign in, then run this again"
  gh auth status >/dev/null 2>&1 || refuse "gh is not signed in — sign in with gh auth login, then run this again"
}

# ask_digest — asks GitHub once for the published zip's SHA-256 on $TAG. Runs in this shell (never in
# $(...)), so its refusals end the script. 0: found, in DIGEST · 1: not there yet (no release, or no
# zip on it) · refuses at once: gh failed for another reason (its first error line), or the zip is
# there but GitHub shows no SHA-256 for it. A stand-in answers like gh: prints `none`, nothing (no
# digest) or the digest; on failure exits non-zero with its error on stderr.
DIGEST=""
ask_digest() {
  local out rc=0 err d
  mk_tmp
  if [ -n "$DIGEST_CMD" ]; then
    out="$(eval "$DIGEST_CMD \"\$TAG\"" 2>"$T/gh.err")" || rc=$?
  else
    out="$(gh api "repos/$SLUG/releases/tags/$TAG" \
      --jq "[.assets[] | select(.name==\"$ZIPNAME\")] | if length == 0 then \"none\" else (.[0].digest // \"\") end" \
      2>"$T/gh.err")" || rc=$?
  fi
  if [ "$rc" -ne 0 ]; then
    if grep -q "HTTP 404" "$T/gh.err" 2>/dev/null; then return 1; fi
    err="$(head -n 1 "$T/gh.err" | tr -d '\r')"
    refuse "GitHub did not answer about $TAG: ${err:-exit $rc} — fix that, then run this again"
  fi
  out="$(printf '%s' "$out" | tr -d ' \r\n')"
  if [ "$out" = none ]; then return 1; fi
  d="$(printf '%s' "$out" | tr 'A-F' 'a-f')"; d="${d#sha256:}"
  case "$d" in
    ''|null) refuse "$ZIPNAME is on $TAG, but GitHub shows no SHA-256 for it — look at the release on GitHub, then run this again" ;;
    *[!0-9a-f]*) refuse "GitHub's SHA-256 for $ZIPNAME on $TAG is not one — look at the release on GitHub, then run this again" ;;
  esac
  [ "${#d}" -eq 64 ] || refuse "GitHub's SHA-256 for $ZIPNAME on $TAG is not one — look at the release on GitHub, then run this again"
  DIGEST="$d"
}

# ci_green <commit> — CI is green on all three systems for <commit>. tools/proof.sh --await reads the
# CI run of HEAD, so for any other commit it runs in a throwaway worktree checked out at <commit>.
# A green job answers at once, so this is cheap to run every time.
ci_green() {
  local sha="$1" dir="" job
  if [ "$DRY" = 1 ]; then
    for job in $JOBS; do say "would run: $CI_CMD $job   (for $(short "$sha"))"; done
    return 0
  fi
  if [ "$(git rev-parse HEAD)" != "$sha" ]; then
    mk_tmp
    dir="$T/ci"
    git worktree add -q --detach "$dir" "$sha" >/dev/null 2>&1 \
      || refuse "could not check out $(short "$sha") to ask CI about it — read git's message, then run this again"
  fi
  for job in $JOBS; do
    say "run: $CI_CMD $job   (for $(short "$sha"))"
    if ! ( if [ -n "$dir" ]; then cd "$dir"; fi; eval "$CI_CMD \"\$job\"" ); then
      if [ -n "$dir" ]; then git worktree remove --force "$dir" >/dev/null 2>&1 || true; fi
      refuse "CI is not green on $job for $(short "$sha") — fix it and prove it again (bash tools/proof.sh), then run this again"
    fi
  done
  if [ -n "$dir" ]; then git worktree remove --force "$dir" >/dev/null 2>&1 || true; fi
}

T=""
mk_tmp() {
  if [ -z "$T" ]; then
    T="$(mktemp -d)"
    trap 'if [ -d "$T/ci" ]; then git worktree remove --force "$T/ci" >/dev/null 2>&1 || true; fi; rm -rf "$T"' EXIT
  fi
}

# ---- tag ----------------------------------------------------------------------------------------
do_tag() {
  local lsha rsha cver head title msg ltag rtag pushed=0 made=0 d end next job
  clean_tree
  lsha="$(git rev-parse -q --verify "refs/heads/$BASE^{commit}" || true)"
  [ -n "$lsha" ] || refuse "there is no $BASE branch here — fetch it, then run this again"
  remote_sha "refs/heads/$BASE"; rsha="$RSHA"
  if [ "$lsha" != "$rsha" ]; then
    refuse "$BASE here is not the $BASE on origin — push $BASE (or pull it), then run this again"
  fi
  cver="$(git show "$lsha:kit/ops/VERSION" 2>/dev/null | vline version || true)"
  if [ "$cver" != "$KV" ]; then
    refuse "kit/ops/VERSION here says $KV, but $BASE says ${cver:-nothing} — land the version change on $BASE and push it, then run this again"
  fi
  head="$(git rev-parse HEAD)"
  if [ "$head" != "$lsha" ]; then
    refuse "you are not on the newest commit of $BASE — switch to $BASE, then run this again"
  fi
  title="$(git show "$lsha:CHANGELOG.md" 2>/dev/null | tr -d '\r' | awk -v v="$KV" '
    on && /^## / { exit }
    on && /^\*\*.+\*\*$/ { t = $0; gsub(/\*\*/, "", t); sub(/\.$/, "", t); print t; exit }
    $0 == "## " v || index($0, "## " v " ") == 1 { on = 1; found = 1 }
    END { if (!found) print "\001" }')"
  if [ "$title" = "$(printf '\001')" ]; then
    refuse "CHANGELOG.md on $BASE has no heading for $KV — add the \"## $KV\" entry, push it, then run this again"
  fi
  msg="POLARIS $KV"
  if [ -n "$title" ]; then msg="POLARIS $KV — $title"; fi

  ltag="$(git rev-parse -q --verify "refs/tags/$TAG^{commit}" || true)"
  remote_sha "refs/tags/$TAG"; rtag="$RSHA"
  if [ -n "$rtag" ] && [ "$rtag" != "$lsha" ]; then
    refuse "tag $TAG is already on another commit ($(short "$rtag")) on origin — a tag is never moved; bump the version for a new release"
  fi
  if [ -n "$ltag" ] && [ "$ltag" != "$lsha" ]; then
    refuse "tag $TAG is already on another commit ($(short "$ltag")) here — a tag is never moved; bump the version for a new release"
  fi
  if [ -n "$rtag" ]; then
    pushed=1
    say "tag $TAG is already on origin, on this commit — CI is asked again, then the wait"
  fi
  if [ -n "$ltag" ]; then made=1; fi

  if [ "$DRY" = 0 ]; then need_gh; fi
  ci_green "$lsha"
  if [ "$pushed" = 0 ]; then
    if [ "$made" = 0 ]; then
      act "git tag -a $TAG -m \"$msg\" $(short "$lsha")" git tag -a "$TAG" -m "$msg" "$lsha" \
        || refuse "could not make tag $TAG — read the lines above, then run this again"
    else
      say "tag $TAG is already here, on this commit — it is pushed as it is"
    fi
    act "git push origin refs/tags/$TAG" git push -q origin "refs/tags/$TAG:refs/tags/$TAG" \
      || refuse "the push of tag $TAG failed — read the lines above, then run this again (the tag here is kept and reused)"
  fi

  if [ "$DRY" = 1 ]; then
    say "would wait: up to 20 minutes for the release workflow to publish $ZIPNAME on $TAG, asking: $DIGEST_SHOWN"
    return 0
  fi
  say "waiting for the release workflow to publish $ZIPNAME on $TAG"
  end=$((SECONDS + WAIT_MAX)); next=$((SECONDS + 60))
  while ! ask_digest; do
    if [ "$SECONDS" -ge "$end" ]; then
      refuse "$ZIPNAME is not on $TAG after 20 minutes — look at the release workflow on GitHub, then run this again"
    fi
    if [ "$SECONDS" -ge "$next" ]; then
      say "POLARIS-BEAT: still waiting for $ZIPNAME on $TAG"; next=$((SECONDS + 60))
    fi
    sleep "$POLL"
  done
  say "✅ $TAG is published: $ZIPNAME, SHA-256 $DIGEST"
}

# ---- dogfood --------------------------------------------------------------------------------------
# What the install may change is the kit's own answer: _kit_footprint_paths (kit/ops/lib/admin.sh),
# the one list `update` uses for the same question. Two additions, and nothing else:
#  - ops/tests/cli-help.expected, which this step re-pins;
#  - RETIRED: files an install deletes that the footprint no longer names. Only a DELETION of one
#    counts. Add a line here when kit/ops/install.sh starts removing another file.
RETIRED="
.claude/agents/polaris-runner.md
"
# ^ kit/ops/install.sh, the 7.4.0 agents block: rm -f \"\$TARGET/.claude/agents/polaris-runner.md\"

# footprint — stdin: `git status --porcelain` lines; stdout: the paths inside the kit's footprint
footprint() {
  ( set +eu
    . kit/ops/lib/core.sh >/dev/null 2>&1
    . kit/ops/lib/admin.sh >/dev/null 2>&1
    type _kit_footprint_paths >/dev/null 2>&1 || exit 3
    _kit_footprint_paths )
}

do_dogfood() {
  local cur lsha rsha changes line p list="" bad="" d tsha inside st ref
  clean_tree
  cur="$(git symbolic-ref -q --short HEAD || true)"
  [ "$cur" = "$BASE" ] || refuse "you are not on $BASE — switch to $BASE, then run this again"
  lsha="$(git rev-parse HEAD)"
  remote_sha "refs/heads/$BASE"; rsha="$RSHA"
  [ -n "$rsha" ] || refuse "origin has no $BASE — push $BASE first, then run this again"
  if [ "$rsha" != "$lsha" ] && ! git merge-base --is-ancestor "$rsha" "$lsha" 2>/dev/null; then
    refuse "$BASE on origin has commits you do not have — pull $BASE, then run this again"
  fi
  tsha="$(git rev-parse -q --verify "refs/tags/$TAG^{commit}" || true)"
  [ -n "$tsha" ] || refuse "there is no tag $TAG here — run bash tools/release.sh tag first (or git fetch --tags)"
  if [ "$tsha" != "$lsha" ] && ! git merge-base --is-ancestor "$tsha" "$lsha" 2>/dev/null; then
    refuse "tag $TAG is not on $BASE here — pull $BASE, then run this again"
  fi
  if [ "$DRY" = 0 ]; then need_gh; fi
  ci_green "$tsha"
  if [ "$DRY" = 1 ]; then
    say "would check: $ZIPNAME is published on $TAG, asking: $DIGEST_SHOWN"
  else
    ask_digest || refuse "$ZIPNAME is not published on $TAG yet — run bash tools/release.sh tag first"
    say "✅ $ZIPNAME is published on $TAG"
  fi
  # The footprint is read before the install, so if it cannot be read the tree is still untouched.
  : | footprint >/dev/null \
    || refuse "could not read the kit's footprint from kit/ops/lib/admin.sh — nothing was installed; fix that file, then run this again"
  act "$DOGFOOD_CMD" eval "$DOGFOOD_CMD" \
    || refuse "the install failed — read the lines above; nothing was committed"
  act "bash ops/polaris check --only cli-help --update" bash ops/polaris check --only cli-help --update \
    || refuse "the cli-help re-pin failed — read the lines above; nothing was committed"
  if [ "$DRY" = 1 ]; then
    say "would commit only the kit's footprint, the files the install retires, and ops/tests/cli-help.expected — any other changed file stops it, and the install's changes are put in a stash"
    say "would run: git commit -m \"chore(dogfood): refresh the installed copy from the published $TAG zip; re-pin cli-help\""
    say "would run: git push origin refs/heads/$BASE"
    return 0
  fi
  changes="$(git -c core.quotePath=false status --porcelain -uall)"
  inside="$(printf '%s\n' "$changes" | footprint)" || bad=" (the kit's footprint could not be read)"
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    st="${line:0:2}"
    p="${line:3}"
    case "$p" in
      *" -> "*|\"*) bad="$bad $p"; continue ;;
    esac
    if [ "$p" = ops/tests/cli-help.expected ] || printf '%s\n' "$inside" | grep -qxF -- "$p"; then
      list="$list$p
"
    elif printf '%s' "$RETIRED" | grep -qxF -- "$p" && { [ "$st" = " D" ] || [ "$st" = "D " ]; }; then
      list="$list$p
"
    else
      bad="$bad $p"
    fi
  done <<EOF
$changes
EOF
  if [ -n "$bad" ]; then
    # The tree was clean before the install, so every change here came from it: put them all away,
    # named, so nothing is lost and the next run starts from a clean tree.
    git stash push -q -u -m "release dogfood $KV refused" >/dev/null 2>&1 \
      || refuse "these changed files are not the installed copy:$bad — nothing was committed, and the changes could not be put in a stash; look at them (git status)"
    ref="$(git stash list | awk -F: -v m="release dogfood $KV refused" 'index($0, m) { print $1; exit }')"
    [ -n "$ref" ] || ref='stash@{0}'
    refuse "these changed files are not the installed copy:$bad — nothing was committed; the install's changes are in the stash $ref (look: git stash show -p $ref, and new files: git show --stat $ref^3 · drop: git stash drop $ref); a file the install deletes on purpose belongs in RETIRED in tools/release.sh"
  fi
  if [ -z "$list" ]; then
    say "nothing to commit — the installed copy is already $TAG"
  else
    say "will commit:"
    printf '%s' "$list" | sed 's/^/  /'
    while IFS= read -r p; do
      [ -n "$p" ] || continue
      git add -A -- "$p" || refuse "could not stage $p — read the lines above; nothing was committed"
    done <<EOF
$list
EOF
    git commit -q -m "chore(dogfood): refresh the installed copy from the published $TAG zip; re-pin cli-help" \
      || refuse "the commit failed — read the lines above, then run this again"
    say "✅ committed: $(git log -1 --format=%s)"
  fi
  lsha="$(git rev-parse HEAD)"
  if [ "$lsha" = "$rsha" ]; then
    say "✅ $BASE on origin already has it"
  else
    act "git push origin refs/heads/$BASE" git push -q origin "refs/heads/$BASE:refs/heads/$BASE" \
      || refuse "the push of $BASE failed — pull $BASE, then run this again (your commit is kept)"
    say "✅ pushed $BASE"
  fi
}

# ---- cache ----------------------------------------------------------------------------------------
PY=""
find_py() {
  if python3 -c pass >/dev/null 2>&1; then PY=python3
  elif python -c pass >/dev/null 2>&1; then PY=python
  else refuse "python is not here — install it, then run this again"; fi
}
sha_of() { "$PY" -c 'import hashlib, sys; print(hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest())' "$1"; }
# zip_ver <file> — the version inside a kit zip · "none" when there is no file · "unreadable" when not a kit
zip_ver() {
  [ -f "$1" ] || { echo none; return 0; }
  "$PY" - "$1" <<'PYEOF' 2>/dev/null || echo unreadable
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
v = [n for n in z.namelist() if n.endswith("ops/VERSION")]
for line in z.read(v[0]).decode("utf-8", "replace").splitlines():
    if line.startswith("version:"):
        print(line.split(":", 1)[1].strip()); sys.exit(0)
sys.exit(1)
PYEOF
}
file_url() {
  local p="$1"
  case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) p="$(cygpath -m "$p")" ;; esac
  printf 'file:///%s\n' "${p#/}"
}

do_cache() {
  local store before after d got url chan ph keep n f failed
  find_py
  git rev-parse -q --verify "refs/tags/$TAG^{commit}" >/dev/null \
    || refuse "there is no tag $TAG here — run bash tools/release.sh tag first (or git fetch --tags)"
  if [ -z "${HOME:-}" ] || [ ! -d "$HOME/.claude" ]; then
    refuse "this machine has no ~/.claude folder — install Claude Code first; there is nothing to cache"
  fi
  store="$HOME/.claude/skills/polaris-install/$ZIPNAME"
  before="$(zip_ver "$store")"
  say "kit store before: $before"
  if [ -n "$ZIP_FILE" ]; then url="$ZIP_FILE"
  else url="https://github.com/$SLUG/releases/download/$TAG/$ZIPNAME"; fi
  if [ "$DRY" = 1 ]; then
    say "would check: the published SHA-256 of $ZIPNAME on $TAG, asking: $DIGEST_SHOWN"
    if [ -n "$ZIP_FILE" ]; then say "would run: cp $ZIP_FILE <temp>/$ZIPNAME"
    else say "would run: curl -fsSL $url -o <temp>/$ZIPNAME"; fi
    say "would check: the SHA-256 of <temp>/$ZIPNAME is the published one"
    say "would run: refresh_machine_kit <the kit of $TAG> file:///<temp>/$ZIPNAME   (kit/ops/lib/admin.sh: the checked copy, never a second download)"
    say "would check: the kit store holds the same SHA-256, and print its version — else every file the refresh writes is put back"
    return 0
  fi
  need_gh
  ask_digest || refuse "$ZIPNAME is not published on $TAG yet — run bash tools/release.sh tag first"
  d="$DIGEST"
  chan=""
  if [ -f ops/VERSION ]; then chan="$(vline version < ops/VERSION)"; fi
  if [ "$chan" = "$KV" ]; then
    got="$(vline zip_sha256 < ops/VERSION | tr 'A-F' 'a-f')"
    if [ -n "$got" ] && [ "$got" != "$d" ]; then
      refuse "ops/VERSION names another SHA-256 for $TAG than GitHub does — run bash tools/release.sh dogfood again, then this"
    fi
  fi
  mk_tmp
  if [ -n "$ZIP_FILE" ]; then
    act "cp $ZIP_FILE <temp>/$ZIPNAME" cp "$ZIP_FILE" "$T/$ZIPNAME" \
      || refuse "could not copy the zip — check RELEASE_ZIP, then run this again"
  else
    command -v curl >/dev/null 2>&1 || refuse "the curl command is not here — install it, then run this again"
    act "curl -fsSL $url -o <temp>/$ZIPNAME" curl -fsSL --max-time 120 "$url" -o "$T/$ZIPNAME" \
      || refuse "the download of $ZIPNAME failed — check the network, then run this again"
  fi
  got="$(sha_of "$T/$ZIPNAME")"
  if [ "$got" != "$d" ]; then
    refuse "the downloaded $ZIPNAME does not match the published SHA-256 — nothing was changed; run this again later"
  fi
  say "✅ SHA-256 matches the published one"
  mkdir -p "$T/src"
  git archive --format=tar "$TAG" kit | tar -xf - -C "$T/src" \
    || refuse "could not read the kit of $TAG — run git fetch --tags, then run this again"
  # Every file refresh_machine_kit writes (kit/ops/lib/admin.sh), kept so a failure puts them all back.
  ph="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/polaris"
  keep="$store
$HOME/.claude/skills/polaris-install/SKILL.md
$HOME/.claude/output-styles/polaris.md
$HOME/.claude/skills/i-have-adhd/SKILL.md
$HOME/.claude/skills/i-have-adhd/LICENSE
$HOME/.claude/skills/i-have-adhd/SOURCE.md
$ph/awake-hook.sh
$ph/awake-press.ps1"
  mkdir -p "$T/bak"
  n=0
  while IFS= read -r f; do
    n=$((n + 1))
    if [ -f "$f" ]; then cp -p "$f" "$T/bak/$n"; fi
  done <<EOF
$keep
EOF
  url="$(file_url "$T/$ZIPNAME")"
  say "run: refresh_machine_kit <the kit of $TAG> file:///<temp>/$ZIPNAME"
  ( set +eu
    . "$T/src/kit/ops/lib/core.sh"
    . "$T/src/kit/ops/lib/admin.sh"
    VER="$T/src/kit/ops/VERSION"
    refresh_machine_kit "$T/src" "$url" ) || true
  got=""
  if [ -f "$store" ]; then got="$(sha_of "$store")"; fi
  if [ "$got" != "$d" ]; then
    n=0; failed=""
    while IFS= read -r f; do
      n=$((n + 1))
      if [ -f "$T/bak/$n" ]; then cp -p "$T/bak/$n" "$f" 2>/dev/null || failed="$failed $f"
      else rm -f "$f" 2>/dev/null || failed="$failed $f"; fi
    done <<EOF
$keep
EOF
    if [ -n "$failed" ]; then
      refuse "the kit store does not hold the checked zip after the refresh, and these files could not be put back:$failed — put them back by hand or run this again"
    fi
    refuse "the kit store does not hold the checked zip after the refresh — the zip, the installer skill, the output style, the ADHD skill and the keep-awake files were put back as they were; run this again"
  fi
  after="$(zip_ver "$store")"
  say "kit store after: $after"
  say "✅ the kit store holds $TAG"
}

case "$PART" in
  tag) do_tag ;;
  dogfood) do_dogfood ;;
  cache) do_cache ;;
esac
