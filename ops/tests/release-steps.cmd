# release-steps — tools/release.sh tag | dogfood | cache [--dry-run] (T-495, docs/RELEASE.md).
#
# A throwaway repo with a bare `origin` that is a local path, so the test stand-ins switch on:
# RELEASE_CI (the CI wait, red when the job is listed in $FIX/ci-red), RELEASE_DIGEST (the published
# zip's SHA-256 — printed only once the tag is in the bare origin), RELEASE_ZIP (a made-up kit zip),
# RELEASE_DOGFOOD (writes the installed copy; also a stray file when $FIX/stray exists), RELEASE_POLL=0.
# HOME is a temp folder, so `cache` refreshes a made-up kit store with the real refresh_machine_kit
# (kit/ops/lib/core.sh + admin.sh are copied into the fixture's kit). No network: case 2 gives origin a
# real-looking https address that git rewrites to the bare path (url.<path>.insteadOf), and shows the
# stand-ins are ignored there, also when only a second push address is a web address. Review round 1:
# CI is asked on every tag and dogfood run (11, 11c; dogfood asks for the TAGGED commit, 15); a refused
# dogfood puts the install's changes in a stash and a second run refuses the same way (13); an install
# that deletes a RETIRED file passes, the deletion in the commit (14). Commit ids, SHA-256s and temp
# paths are masked.
TOOL="$(pwd)/tools/release.sh"
LIB="$(pwd)/kit/ops/lib"
FIX="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$FIX"' EXIT
WFIX="$FIX"; command -v cygpath >/dev/null 2>&1 && WFIX="$(cygpath -m "$FIX")"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_PREFS= GIT_CONFIG_NOSYSTEM=1
unset CLAUDE_CONFIG_DIR POLARIS_DOGFOOD_ZIP PROOF_GH 2>/dev/null || true
mkdir -p "$HOME"
PY=python3; python3 -c pass >/dev/null 2>&1 || PY=python
export PYTHONIOENCODING=utf-8

mkzip() { # mkzip <version> — a made-up kit zip at $FIX/polaris-v5.zip, and its SHA-256 in $FIX/digest
  "$PY" - "$FIX/polaris-v5.zip" "$1" <<'PY'
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1], "w")
z.writestr("polaris-v5/ops/polaris", "echo made-up kit\n")
z.writestr("polaris-v5/ops/VERSION", "version: %s\n" % sys.argv[2])
z.close()
PY
  "$PY" -c 'import hashlib, sys; print(hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest())' "$FIX/polaris-v5.zip" | tr -d '\r' > "$FIX/digest"
}

cat > "$FIX/ci.sh" <<'SH'
if grep -qx "$1" "$FIX/ci-red" 2>/dev/null; then echo "ci: $1 red"; exit 1; fi
echo "ci: $1 green, asked at: $(git log -1 --format=%s)"
SH
cat > "$FIX/digest.sh" <<'SH'
if git --git-dir="$FIX/origin.git" rev-parse -q --verify "refs/tags/$1" >/dev/null; then cat "$FIX/digest"; else echo none; fi
SH
# answers like gh does: no zip on the release · a zip with no digest · gh failing · gh not signed in
echo 'echo none' > "$FIX/none.sh"
echo 'exit 0' > "$FIX/nodigest.sh"
echo 'echo "HTTP 502: Bad Gateway (made-up)" >&2; exit 1' > "$FIX/gherr.sh"
echo 'echo "You are not logged into any GitHub hosts." >&2; exit 1' > "$FIX/auth-no.sh"
cat > "$FIX/dogfood.sh" <<'SH'
echo "made-up install of $(sed -n 's/^version: *//p' kit/ops/VERSION)"
cp kit/ops/polaris ops/polaris
if [ -f "$FIX/stray" ]; then echo note > notes.txt; echo 'made-up rule' >> ops/RULES.tsv; fi
if [ -f "$FIX/retire" ]; then rm -f .claude/agents/polaris-runner.md; fi
exit 0
SH
export FIX RELEASE_CI="bash $FIX/ci.sh" RELEASE_DIGEST="bash $FIX/digest.sh" RELEASE_ZIP="$FIX/polaris-v5.zip" \
  RELEASE_DOGFOOD="bash $FIX/dogfood.sh" RELEASE_POLL=0

R="$FIX/repo"
( set -e
  git init -q --bare "$FIX/origin.git"
  git --git-dir="$FIX/origin.git" symbolic-ref HEAD refs/heads/main
  git init -q "$R"; cd "$R"
  git symbolic-ref HEAD refs/heads/main
  git config user.email maker@example.com; git config user.name maker; git config core.autocrlf false
  mkdir -p kit/ops/lib kit/.claude/skills/polaris-install ops/tests
  printf 'version: 1.2.0\nrepo: https://github.com/example/kit.git\n' > kit/ops/VERSION
  printf '%s\n' '# made-up CLI' 'case "$*" in "check --only cli-help --update") echo "re-pinned cli-help"; echo "help $(sed -n "s/^version: *//p" kit/ops/VERSION)" > ops/tests/cli-help.expected;; esac' > kit/ops/polaris
  cp "$LIB/core.sh" "$LIB/admin.sh" kit/ops/lib/
  echo 'made-up skill' > kit/.claude/skills/polaris-install/SKILL.md
  printf '# Changelog\n\n## 1.2.0 — 2026-01-01\n\n**Small fixes.**\n' > CHANGELOG.md
  echo 'base: main' > ops/CONVENTIONS.md
  echo '# the installed CLI of 1.1.0' > ops/polaris
  echo 'help 1' > ops/tests/cli-help.expected
  echo '# made-up rules' > ops/RULES.tsv
  mkdir -p .claude/agents; echo 'the retired job runner' > .claude/agents/polaris-runner.md
  git add -A; git commit -qm init
  git remote add origin "$FIX/origin.git"
  git push -q origin main
) >/dev/null 2>&1
cd "$R"
M() { sed "s#$FIX#<fix>#g; s#$WFIX#<fix>#g" | sed -E 's/[0-9a-f]{64}/<sha256>/g; s/[0-9a-f]{40}/<sha>/g; s/(^|[^0-9A-Za-z])[0-9a-f]{7}([^0-9A-Za-z]|$)/\1<s7>\2/g'; }
P() { ( bash "$TOOL" "$@" 2>&1; echo "rc=$?" ) | tr -d '\r' | M; }
echo '== 1. tag --dry-run: the checks pass, the commands are printed, nothing changes =='
P tag --dry-run
git tag -l | sed 's/^/local tag: /'; git ls-remote --tags origin | M

echo '== 2. a real-looking remote address: the stand-ins are ignored =='
O="$(git config remote.origin.url)"
git config "url.$O.insteadOf" https://example.invalid/kit.git
git remote set-url origin https://example.invalid/kit.git
P tag --dry-run
git remote set-url origin "$O"
echo '-- a second push address that is a web address also turns them off --'
git remote set-url --add --push origin "$O"
git remote set-url --add --push origin https://example.invalid/kit.git
git config --get-all remote.origin.pushurl | M
P tag --dry-run
git config --unset-all remote.origin.pushurl
git config --unset "url.$O.insteadOf"

echo '== 4. refusal: the tree has changes =='
echo x > junk.txt; P tag; rm -f junk.txt

echo '== 5. refusal: the base is not pushed =='
echo one > one.txt; git add one.txt; git commit -qm one
P tag
git push -q origin main 2>/dev/null

echo '== 6. refusal: kit/ops/VERSION here is not the version on the base =='
git checkout -q -b bump
printf 'version: 1.3.0\nrepo: https://github.com/example/kit.git\n' > kit/ops/VERSION
git commit -qam 'version 1.3.0'
P tag

echo '== 7. refusal: CHANGELOG.md has no heading for the version =='
git checkout -q main; git merge -q --ff-only bump; git push -q origin main 2>/dev/null
P tag
printf '# Changelog\n\n## 1.3.0 — 2026-02-01\n\n**One step at a time.**\n\n## 1.2.0 — 2026-01-01\n' > CHANGELOG.md
git commit -qam 'changelog 1.3.0'; git push -q origin main 2>/dev/null

echo '== 8. refusal: CI is not green =='
echo macos-latest > "$FIX/ci-red"; P tag; rm -f "$FIX/ci-red"

echo '== 9. refusal: the tag is already on another commit =='
git tag -a v1.3.0 -m old HEAD~1; P tag; git tag -d v1.3.0 >/dev/null

echo '== 10. tag for real: CI green on three systems, an annotated tag, only the tag pushed, the zip waited for =='
mkzip 1.3.0
P tag
echo "tag type: $(git cat-file -t v1.3.0) · message: $(git tag -l --format='%(contents:subject)' v1.3.0)"
git ls-remote origin | sed 's#^[0-9a-f]*[[:space:]]*##' | sort

echo '== 11. tag again: the tag is on this commit already, so it goes on to the wait =='
P tag

echo '== 11a. dogfood --dry-run (the tag is here now): the commands are printed, nothing changes =='
P dogfood --dry-run
echo "tree: [$(git status --porcelain)]"

echo '== 11b. cache --dry-run (the tag is here now) =='
mkdir -p "$HOME/.claude"
P cache --dry-run

echo '== 11c. refusal: the tag is on origin already but CI is not green — tag and dogfood both stop =='
echo windows-latest > "$FIX/ci-red"; P tag; P dogfood; git status --porcelain; rm -f "$FIX/ci-red"

echo '== 12. refusal: dogfood before the zip is published =='
RELEASE_DIGEST="bash $FIX/none.sh" P dogfood

echo '== 12b. refusal: gh is not signed in — at once, before CI or the install =='
RELEASE_AUTH="bash $FIX/auth-no.sh" P dogfood
RELEASE_AUTH="bash $FIX/auth-no.sh" P tag

echo '== 12c. refusal: the zip is on the release but GitHub shows no SHA-256 — at once, no 20-minute wait =='
RELEASE_DIGEST="bash $FIX/nodigest.sh" P tag
RELEASE_DIGEST="bash $FIX/nodigest.sh" P cache

echo '== 12d. refusal: gh fails for another reason — its first error line, at once =='
RELEASE_DIGEST="bash $FIX/gherr.sh" P tag

echo '== 13. refusal: the install adds a file and changes one outside the footprint: put in a stash, the tree stays clean =='
touch "$FIX/stray"
P dogfood
echo "tree: [$(git status --porcelain)]"
git stash list | sed 's/^stash@{[0-9]*}: On [^:]*: /stash: /'
{ git stash show --name-only stash@{0}; git show --name-only --format= "stash@{0}^3"; } | sort | sed 's/^/  stashed: /'
echo '-- run again: the same refusal, not "the tree has changes" --'
P dogfood
echo "tree: [$(git status --porcelain)] · stashes: $(git stash list | wc -l | tr -d ' ')"
git stash clear; rm -f "$FIX/stray"

echo '== 14. dogfood for real: the install retires a file; it lists what it commits, commits only that, pushes the base =='
touch "$FIX/retire"
P dogfood
rm -f "$FIX/retire"
git show --name-status --format= HEAD | sed 's/^/  in the commit: /'
git --git-dir="$FIX/origin.git" log -1 --format='origin has: %s' main
git status --porcelain

echo '== 15. dogfood again: nothing to commit, nothing to push =='
P dogfood

echo "worktrees left: $(git worktree list | wc -l | tr -d ' ')"

echo '== 16. refusal: cache when the zip does not match the published SHA-256 =='
echo 'echo 0000000000000000000000000000000000000000000000000000000000000000' > "$FIX/bad.sh"
RELEASE_DIGEST="bash $FIX/bad.sh" P cache
ls "$HOME/.claude/skills/polaris-install" 2>/dev/null | sed 's/^/store has: /'

echo '== 16b. refusal: cache when ops/VERSION names another SHA-256 for this version =='
printf 'version: 1.3.0\nzip_sha256: 1111111111111111111111111111111111111111111111111111111111111111\n' > ops/VERSION
P cache
rm -f ops/VERSION

echo '== 17. cache for real, then again =='
P cache
P cache
ls "$HOME/.claude/skills/polaris-install" | sed 's/^/store has: /'
