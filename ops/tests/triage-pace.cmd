# triage-pace — `pace: fast | thrifty` (ops/contracts/never-stall.md § 13.1). Independent work builds
# side by side by default; thrifty keeps the solo budget deciding exactly as before.
#
# One fixture: three 1-point ready tasks owning one file each, no depends_on.
#   a. no pace key (default fast) → full, with the pace note
#   b. pace: thrifty → solo, the budget note unchanged
#   c. pace: fast, but T-3 depends_on T-2 → not independent, the budget decides (solo)
#   d. one task named → unchanged (solo), whatever the pace
# HERMETIC: one throwaway repo under mktemp -d, HOME/USERPROFILE faked, POLARIS_PREFS empty.
unset CLAUDE_CODE_SESSION_ID CLAUDECODE
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home" CLAUDE_CONFIG_DIR="$FIX/home/.claude" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake-home"
R="$FIX/repo"
task() { # task <ID> <file> [dep]
  { printf -- '---\nid: %s\ntitle: lane %s\ntype: feature\npoints: 1\nwsjf: 5\nrisk: normal\nowner: null\nbranch: null\nstatus: ready\n' "$1" "$1"
    [ -n "${3:-}" ] && printf 'depends_on: [%s]\n' "$3"
    printf 'files_owned:\n  - %s\nverify: []\n---\n' "$2"; } > "$R/ops/board/ready/$1.md"
}
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t
  mkdir -p src; for f in a b c; do echo x > "src/$f.txt"; done
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\n' > ops/CONVENTIONS.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
task T-1 src/a.txt; task T-2 src/b.txt; task T-3 src/c.txt
T() { ( cd "$R" && bash "$KIT" triage "$@" 2>&1 ) | tr -d '\r'; }

echo '== a. three independent tasks, pace unset (fast) =='
T
echo '== b. pace: thrifty =='
printf 'base: main\npace: thrifty\n' > "$R/ops/CONVENTIONS.md"
T
echo '== c. pace: fast, T-3 depends_on T-2 =='
printf 'base: main\npace: fast\n' > "$R/ops/CONVENTIONS.md"
task T-3 src/c.txt T-2
T
echo '== d. one task named =='
T T-1
