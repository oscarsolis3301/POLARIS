# shots-base — the picture check judges a card by its OWN base (ops/contracts/no-dead-ends.md § 19).
# A card cut from an open wave's tip used to be diffed $BASE...feat/<ID>, so a visual sibling already
# on that wave made it look like a screen change and its handoff was refused for pictures it never
# needed. The check now diffs from the cut claim recorded (branch.feat/<ID>.polaris-cut), else from
# merge-base(feat/<ID>, $BASE) — today's comparison; its printed lines are unchanged.
#
# One fixture, the integrator lane driven by hand (landing: integrator):
#   a. T-1 lands on the open wave, changing web/a.txt (a visual: path) and g. visual: is switched on
#      only AFTER it lands, so T-1 itself needs no pictures — this golden is about its siblings
#   b. T-2 owns g (a wave path, not visual) → cut from the wave tip; no captures, no --saw: verify
#      warns nothing and handoff is green (from $BASE it would carry web/a.txt and be refused)
#   c. T-3 owns web/a.txt → cut from the wave tip too; its own visual change is still gated, with the
#      same refusal line as ever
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
task() { # task <ID> <file>... — a ready task owning the files
  local id="$1"; shift
  { printf -- '---\nid: %s\ntitle: lane %s\ntype: feature\npoints: 1\nwsjf: 5\nrisk: normal\nowner: null\nbranch: null\nstatus: ready\ncontract: ops/contracts/fix.md\n' "$id" "$id"
    printf 'files_owned:\n'
    for f in "$@"; do printf '  - %s\n' "$f"; done
    printf 'verify: []\n---\n## Why\nlane %s.\n' "$id"; } > "ops/board/ready/$id.md"
}
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p web; echo x > web/a.txt; echo x > g
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\nlanding: integrator\n' > ops/CONVENTIONS.md
  printf '# fixture contract\n' > ops/contracts/fix.md
  printf '# SPRINT 1 — shots base  capacity: 20\n' > ops/SPRINT.md
  task T-1 web/a.txt g
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
yn() { if "$@"; then echo yes; else echo no; fi; }
wave() { git for-each-ref --format='%(refname:short)' 'refs/heads/integrate/' | head -1; }
# H <ID> — the handoff from the card's worktree, every printed line and the rc
H() { out="$( cd ".polaris/wt/$1" && bash "$KIT" handoff "$1" 2>&1 )"; rc=$?; printf '%s\n' "$out" | tr -d '\r'; echo "handoff rc=$rc"; }

echo '== a. T-1 lands on the open wave, changing web/a.txt and g =='
bash "$KIT" claim T-1 >/dev/null 2>&1
( cd .polaris/wt/T-1 && echo y > web/a.txt && echo y > g && git commit -qam "feat: T-1 the edit" && bash "$KIT" handoff T-1 ) >/dev/null 2>&1
bash "$KIT" land T-1 >/dev/null 2>&1; echo "land rc=$?"
W="$(wave)"
printf 'base: main\nlanding: integrator\nvisual: web/*\nshot: snap {ID}\n' > ops/CONVENTIONS.md
task T-2 g; task T-3 web/a.txt
git add -A >/dev/null 2>&1; git commit -qm "two lanes" >/dev/null 2>&1

echo '== b. T-2 owns g, cut from the wave: no pictures asked for =='
bash "$KIT" claim T-2 >/dev/null 2>&1; echo "claim rc=$?"
echo "cut from the wave tip: $(yn [ "$(git rev-parse feat/T-2)" = "$(git rev-parse "$W")" ])"
echo "diff from main names web/a.txt: $(yn [ -n "$(git diff --name-only main...feat/T-2 -- web/a.txt)" ])"
( cd .polaris/wt/T-2 && echo z > g && git commit -qam "feat: T-2 the fix" ) >/dev/null 2>&1
OUT="$( cd .polaris/wt/T-2 && bash "$KIT" verify T-2 2>&1 )"; echo "verify rc=$?"
printf '%s\n' "$OUT" | tr -d '\r' | grep -c 'visual: path' | sed 's/^/visual warnings: /'
H T-2

echo '== c. T-3 owns web/a.txt, cut from the wave: its own screen change is still gated =='
bash "$KIT" claim T-3 >/dev/null 2>&1; echo "claim rc=$?"
( cd .polaris/wt/T-3 && echo w > web/a.txt && git commit -qam "feat: T-3 the screen" ) >/dev/null 2>&1
H T-3
