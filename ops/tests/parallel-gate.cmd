# parallel-gate — a card starts as soon as what it needs has LANDED (ops/contracts/never-stall.md § 13.1).
#
# One fixture, the integrator lane driven by hand (landing: integrator), no seal:
#   a. T-1 (owns f) lands on the open wave and waits in review/; T-4 (owns h) is handed off, NOT landed
#   b. promote: T-2 (depends_on T-1) is promoted; T-3 (depends_on T-4) is still held, its line unchanged
#   c. drift reports no ready-gate finding for T-2
#   d. claim T-2: cut from the wave tip (T-1's f is there), recorded in branch.feat/T-2.polaris-cut
# HERMETIC: one throwaway repo under mktemp -d, no remote, no session id, HOME, USERPROFILE and
# POLARIS_AWAKE_HOME faked together, POLARIS_PREFS empty, the CLI run from INSIDE it. No sha, date or path.
unset CLAUDE_CODE_SESSION_ID CLAUDECODE POLARIS_INT_TOKEN POLARIS_SEAL_NOCHECK
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home" CLAUDE_CONFIG_DIR="$FIX/home/.claude" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake-home"
R="$FIX/repo"
task() { # task <col> <ID> <dep|-> <file> — a task owning one file
  local col="$1" id="$2" dep="$3" f="$4"
  { printf -- '---\nid: %s\ntitle: lane %s\ntype: feature\npoints: 1\nwsjf: 5\nrisk: normal\nowner: null\nbranch: null\nstatus: %s\n' "$id" "$id" "$col"
    [ "$dep" = - ] || printf 'depends_on: [%s]\n' "$dep"
    printf 'files_owned:\n  - %s\nverify:\n  - grep -q . %s\n---\n## Why\nlane %s.\n' "$f" "$f" "$id"; } > "ops/board/$col/$id.md"
}
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  for f in f g h k; do echo x > "$f"; done
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\nlanding: integrator\n' > ops/CONVENTIONS.md
  printf '# SPRINT 1 — parallel gate  capacity: 20\n' > ops/SPRINT.md
  task ready T-1 - f; task ready T-4 - h
  task backlog T-2 T-1 g; task backlog T-3 T-4 k
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
yn() { if "$@"; then echo yes; else echo no; fi; }
cutkey() { git config --get "branch.feat/$1.polaris-cut" 2>/dev/null || echo "(none)"; }
wave() { git for-each-ref --format='%(refname:short)' 'refs/heads/integrate/' | head -1; }
col() { for c in backlog ready active review done; do [ -f "ops/board/$c/$1.md" ] && { echo "$c"; return; }; done; echo "?"; }

echo '== a. T-1 lands on the open wave, T-4 is handed off only =='
for id in T-1 T-4; do
  bash "$KIT" claim "$id" >/dev/null 2>&1
  f=f; [ "$id" = T-4 ] && f=h
  ( cd ".polaris/wt/$id" && echo y > "$f" && git commit -qam "feat: $id the edit" && bash "$KIT" handoff "$id" ) >/dev/null 2>&1
done
bash "$KIT" land T-1 >/dev/null 2>&1; echo "land rc=$?"
W="$(wave)"; TIP="$(git rev-parse "$W")"
echo "T-1: $(col T-1) · T-4: $(col T-4) · T-1 on main: $(yn git merge-base --is-ancestor "$TIP" main)"

echo '== b. promote =='
OUT="$(bash "$KIT" promote 2>&1)"; echo "promote rc=$?"
printf '%s\n' "$OUT" | tr -d '\r' | grep -o 'held: T-[0-9]* — .*' | sort
echo "T-2: $(col T-2) · T-3: $(col T-3)"

echo '== c. drift =='
bash "$KIT" drift 2>&1 | tr -d '\r' | grep -c 'READY GATE' | sed 's/^/ready-gate findings: /'

echo '== d. claim T-2: cut from the wave tip =='
bash "$KIT" claim T-2 >/dev/null 2>&1; echo "claim rc=$?"
echo "cut from the wave tip: $(yn [ "$(git rev-parse feat/T-2)" = "$TIP" ])"
echo "key = wave tip: $(yn [ "$(cutkey T-2)" = "$TIP" ])"
echo "T-1's f in the worktree: $(tr -d '\r' < .polaris/wt/T-2/f)"
