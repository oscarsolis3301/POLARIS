# fix-and-plan-set — a fix card is cut from the open wave, and _plan_set names every slug of one approval
# (ops/contracts/no-dead-ends.md § 2 claim cut, § 6 helper; T-470).
#   a. T-1 lands on the open wave (landing: integrator, driven by hand), changing f
#   b. T-5 owns h (no wave path) with `fixes: [T-1]` → claim cuts feat/T-5 from the wave tip and records
#      it in branch.feat/T-5.polaris-cut; T-8 the same with a block-list `fixes:`
#   c. T-6 owns k with `fixes: [T-9]` (T-9 is not on the wave) and T-7 owns m with no fixes: → both cut
#      from main, no key
#   d. _plan_set over hand-written records: a and b share epoch AND source (b's line 1 ends CRLF) → both;
#      ab (same epoch, other source), c (other epoch), bad (line 1 no approved row), empty, `bad slug`
#      (a name no slug can have) never join; a prefix never matches; no valid record → nothing, rc 1
# HERMETIC: one throwaway repo under mktemp -d, no remote, no session id, HOME, USERPROFILE and
# POLARIS_AWAKE_HOME faked together, POLARIS_PREFS empty, the CLI run from INSIDE it. No sha, date or path.
unset CLAUDE_CODE_SESSION_ID CLAUDECODE POLARIS_INT_TOKEN POLARIS_SEAL_NOCHECK
KIT="$(pwd)/kit/ops/polaris"
LIB="$(pwd)/kit/ops/lib"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home" CLAUDE_CONFIG_DIR="$FIX/home/.claude" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake-home"
R="$FIX/repo"
task() { # task <ID> <file> [frontmatter-line…] — a ready task owning one file, extra frontmatter lines after
  local id="$1" f="$2"; shift 2
  { printf -- '---\nid: %s\ntitle: lane %s\ntype: feature\npoints: 1\nwsjf: 5\nrisk: normal\nowner: null\nbranch: null\nstatus: ready\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - %s\n' "$id" "$id" "$f"
    for l in "$@"; do printf '%s\n' "$l"; done
    printf 'verify:\n  - grep -q . %s\n---\n## Why\nlane %s.\n' "$f" "$id"; } > "ops/board/ready/$id.md"
}
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  for f in f h k m n; do echo x > "$f"; done
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\nlanding: integrator\n' > ops/CONVENTIONS.md
  printf '# fixture contract\n' > ops/contracts/fix.md
  printf '# SPRINT 1 — fix cards  capacity: 20\n' > ops/SPRINT.md
  task T-1 f
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
yn() { if "$@"; then echo yes; else echo no; fi; }
cutkey() { git config --get "branch.feat/$1.polaris-cut" 2>/dev/null || echo "(none)"; }
wave() { git for-each-ref --format='%(refname:short)' 'refs/heads/integrate/' | head -1; }

echo '== a. T-1 lands on the open wave =='
bash "$KIT" claim T-1 >/dev/null 2>&1
( cd .polaris/wt/T-1 && echo y > f && git commit -qam "feat: T-1 the edit" && bash "$KIT" handoff T-1 ) >/dev/null 2>&1
bash "$KIT" land T-1 >/dev/null 2>&1; echo "land rc=$?"
W="$(wave)"; TIP="$(git rev-parse "$W")"

echo '== b. a fixes: card owning no wave path is cut from the wave tip =='
task T-5 h 'fixes: [T-1]'
task T-8 n 'fixes:' '  - T-1'
for id in T-5 T-8; do
  OUT="$(bash "$KIT" claim "$id" 2>&1)"; echo "$id claim rc=$?"
  printf '%s\n' "$OUT" | tr -d '\r' | grep -c 'starts from the open wave' | sed "s/^/$id cut note: /"
  echo "$id cut from the wave tip: $(yn [ "$(git rev-parse "feat/$id")" = "$TIP" ])"
  echo "$id key = wave tip: $(yn [ "$(cutkey "$id")" = "$TIP" ])"
done

echo '== c. a fixes: card for a card not on the wave, and a card with no fixes:, start from main =='
task T-6 k 'fixes: [T-9]'
task T-7 m
for id in T-6 T-7; do
  bash "$KIT" claim "$id" >/dev/null 2>&1; echo "$id claim rc=$?"
  echo "$id cut from main: $(yn [ "$(git rev-parse "feat/$id")" = "$(git rev-parse main)" ])"
  echo "$id cut key: $(cutkey "$id")"
done

echo '== d. _plan_set =='
A="$FIX/board/approvals"; mkdir -p "$A"
T="$(printf '\t')"
row() { printf 'approved%s%s%s%s%s-%swho%s2023-11-14%swords\n' "$T" "$1" "$T" "$2" "$T" "$T" "$T" "$T"; }
{ row 1700000000 plan; printf 'session%ss1%s2023-11-14\n' "$T" "$T"; } > "$A/a.tsv"
{ row 1700000000 plan | tr -d '\n'; printf '\r\ncard%sT-1%s-%s2023-11-14\n' "$T" "$T" "$T"; } > "$A/b.tsv"
row 1700000000 auto > "$A/ab.tsv"
row 1700000001 plan > "$A/c.tsv"
{ printf 'session%ss1%s2023-11-14\n' "$T" "$T"; row 1700000000 plan; } > "$A/bad.tsv"
: > "$A/empty.tsv"
row 1700000000 plan > "$A/bad slug.tsv"
(
  BOARD="$FIX/board"; POLARIS_TAB="$T"
  . "$LIB/presence.sh"
  for s in a b ab c bad empty missing 'bad slug' '../approvals/a' ''; do
    out="$(_plan_set "$s")"; rc=$?
    echo "  [$s] rc=$rc: $(printf '%s' "$out" | tr '\n' ' ')"
  done
)
