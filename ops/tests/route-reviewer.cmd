# route-reviewer — the REVIEWER role (ops/contracts/review-gate.md § 2, T-450).
# 1. `route --role REVIEWER` answers line 1 `strong` with the usual `   model:` / `   effort:` notes —
#    the same arm as INTEGRATOR, which is printed beside it so the two can be read as one.
# 2. `role REVIEWER` serves the kit's role file, byte for byte (CR stripped: a checkout may carry
#    CRLF), and its headings are listed.
# Hermetic like route-tier: its own fixture repo with no model_/effort_ knobs, a fake HOME and no
# session id, so this repo's knobs and the chat's own effort level never move it.
KIT="$(pwd)/kit/ops/polaris"
ROLEF="$(pwd)/kit/ops/roles/REVIEWER.md"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home"
unset CLAUDE_CODE_SESSION_ID
( set -e
  git init -q -b main "$FIX/repo" 2>/dev/null || { git init -q "$FIX/repo"; git -C "$FIX/repo" symbolic-ref HEAD refs/heads/main; }
  cd "$FIX/repo"
  git config user.email t@t; git config user.name t
  echo x > a.txt; git add -A; git commit -qm init
  bash "$KIT" init-board
  if [ -f ops/CONVENTIONS.md ]; then grep -v '^model_\|^effort_' ops/CONVENTIONS.md > conv.tmp; mv conv.tmp ops/CONVENTIONS.md; fi
  git add -A; git commit -qm board
) >/dev/null 2>&1
R() { printf 'route %s\n' "$*"; ( cd "$FIX/repo" && bash "$KIT" route "$@" 2>&1 ); printf 'rc %s\n' "$?"; }

echo '== 1. route =='
R --role REVIEWER
R --role INTEGRATOR

echo '== 2. role REVIEWER =='
( cd "$FIX/repo" && bash "$KIT" role REVIEWER ) > "$FIX/out" 2>&1; echo "rc $?"
tr -d '\r' < "$FIX/out" > "$FIX/out.lf"; tr -d '\r' < "$ROLEF" > "$FIX/file.lf"
cmp -s "$FIX/out.lf" "$FIX/file.lf" && echo 'serves the file: byte-identical' || echo 'serves the file: DIFFERS'
( cd "$FIX/repo" && bash "$KIT" role reviewer ) | head -1 | tr -d '\r'
grep -E '^#{1,4} ' "$FIX/file.lf" | sed 's/^/heading: /'
