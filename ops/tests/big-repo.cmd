# big-repo: big and old repos reach their files in fewer hops (ops/contracts/never-stall.md § 16.3).
# An 80-folder fixture — more than the old 300-line code map could hold — where EVERY folder gets its
# code-map entry (each capped per folder, none cut alphabetically) and `pack` finds the last one;
# `heal` writes the root `## Where things live` map a repo adopted before the map existed never got
# (once — the second heal changes nothing); and `claim` writes the folder guide for a folder of 5+
# files with no guide, from `hops --facts` alone, puts it on the card and commits it on feat/<ID>, so
# `verify` stays green. A folder of fewer files, a folder that has its guide, and a guide path another
# card owns are all left alone.
#
# HERMETIC: one mktemp repo, fake HOME/USERPROFILE/CLAUDE_CONFIG_DIR, POLARIS_PREFS= (machine layer
# off), CLAUDECODE unset, no session id. Nothing printed carries a sha, a time or a path.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" CLAUDE_CONFIG_DIR="$FIX/home/.claude" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_HEAVY_DIR="$FIX/heavy" PYTHONIOENCODING=utf-8 PYTHONDONTWRITEBYTECODE=1
unset CLAUDECODE CLAUDE_CODE_SESSION_ID POLARIS_ROOT
mkdir -p "$HOME"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  i=1
  while [ "$i" -le 80 ]; do
    d="mod/m$(printf '%02d' "$i")"; mkdir -p "$d"
    printf 'run_%s() {\n  :\n}\n' "$i" > "$d/a.sh"; printf 'help_%s() {\n  :\n}\n' "$i" > "$d/b.sh"
    i=$((i + 1))
  done
  mkdir -p big busy small guided notes
  for f in x1 x2 x3 x4 x5 x6; do printf '%s_main() {\n  :\n}\n' "$f" > "big/$f.sh"; done
  for f in y1 y2 y3 y4 y5; do printf 'y\n' > "busy/$f.sh"; done
  for f in s1 s2; do printf 's\n' > "small/$f.sh"; done
  for f in g1 g2 g3 g4 g5; do printf 'g\n' > "guided/$f.sh"; done
  for f in n1 n2 n3 n4; do printf 'n\n' > "notes/$f.sh"; done
  printf '# notes — my own words\n' > notes/CLAUDE.md
  printf '<!-- polaris:guide -->\n# guided/ — already has its guide\n<!-- /polaris:guide -->\n' > guided/CLAUDE.md
  printf '# Fixture project\n\nOur own words — heal never rewrites a byte of them.\n' > CLAUDE.md
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\nvoice: standard\n' > ops/CONVENTIONS.md
  printf '# MAP — fixture\n\n## Modules\n- `big/` — the busy folder\n- `mod/` — eighty small modules\n' > ops/MAP.md
  printf '# fixture contract\n' > ops/contracts/fix.md
  printf '# FIXTURE BAR\n\n## THIS PRODUCT\nPlain.\n' > ops/DESIGN.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
mk() { # mk <id> <owned path>
  printf -- '---\nid: %s\ntitle: fixture %s\ntype: feature\npoints: 1\nwsjf: 5\nrisk: normal\nowner: null\nbranch: null\nstatus: ready\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - %s\nverify: []\n---\n## Notes\n' \
    "$1" "$1" "$2" > "ops/board/ready/$1.md"
}
CM=".polaris/brain/code-map.md"

echo '--- 1. the code map: every folder has its entry, each capped per folder, no overall cut'
bash "$KIT" brain >/dev/null 2>&1
printf 'mod folders with an entry: %s of 80\n' "$(grep -c '^## mod/m[0-9][0-9]/$' "$CM")"
printf 'the last one (mod/m80/): %s\n' "$(grep -qx '## mod/m80/' "$CM" && echo yes || echo no)"
printf 'longer than the old 300-line cut: %s\n' "$([ "$(wc -l < "$CM")" -gt 300 ] && echo yes || echo no)"
printf 'longest entry: %s\n' "$(awk '/^## /{ if (n > m) m = n; n = 0 } { n++ } END { if (n > m) m = n; print (m <= 12 ? "<= 12 lines" : m " lines") }' "$CM")"

echo '--- 2. pack finds a folder that sorted past the old cut'
mk T-M80 mod/m80/a.sh
bash "$KIT" pack T-M80 2>/dev/null | awk '/^=== WHERE THIS LIVES/{on=1;next} on&&/^===/{exit} on'

echo '--- 3. heal writes the root map an old repo never had, once'
cp CLAUDE.md "$FIX/owner.md"
( bash "$KIT" heal ) > "$FIX/heal.out" 2>&1; printf 'heal rc: %s\n' "$?"
sed -n 's/^   \(healed: CLAUDE.md — wrote the root map.*\)$/\1/p' "$FIX/heal.out"
printf 'markers: %s · heading: %s\n' "$(grep -c '^<!-- /\{0,1\}polaris:where -->$' CLAUDE.md)" "$(grep -c '^## Where things live$' CLAUDE.md)"
grep '^- `' CLAUDE.md
head -n 3 CLAUDE.md > "$FIX/head.md"
printf 'owner prose: %s\n' "$(cmp -s "$FIX/head.md" "$FIX/owner.md" && echo intact || echo CHANGED)"
cp CLAUDE.md "$FIX/after1.md"
( bash "$KIT" heal ) > "$FIX/heal.out" 2>&1; printf 'second heal rc: %s · root map lines: %s · file: %s\n' "$?" \
  "$(grep -c 'wrote the root map' "$FIX/heal.out")" "$(cmp -s CLAUDE.md "$FIX/after1.md" && echo unchanged || echo CHANGED)"
git add -A >/dev/null 2>&1; git commit -qm healed >/dev/null 2>&1

echo '--- 4. claim writes the guide for a folder of 5+ files with none, on the card, committed'
mk T-B1 big/x1.sh
bash "$KIT" claim T-B1 2>&1 | grep -E '^(✅ claimed T-B1|   folder guide:)' | sed 's/ → cd .*$//'
WT="$R/.polaris/wt/T-B1"
cat "$WT/big/CLAUDE.md"
printf 'last commit: %s · worktree clean: %s\n' "$(git -C "$WT" log -1 --format=%s)" \
  "$([ -z "$(git -C "$WT" status --porcelain)" ] && echo yes || echo no)"
printf 'files_owned: %s\n' "$(awk '/^files_owned:/{on=1;next} on&&/^  - /{sub(/^  - /,"");printf "%s ", $0;next} on{exit}' ops/board/active/T-B1.md)"
grep '^- grant:' ops/board/active/T-B1.md
printf 'board commit: %s\n' "$(git log -1 --format=%s polaris/board)"
( cd "$WT" && bash "$KIT" verify T-B1 ) > "$FIX/verify.out" 2>&1; printf 'verify rc: %s\n' "$?"
grep -o 'ownership clean: diff ⊆ files_owned' "$FIX/verify.out"

echo '--- 4b. an owner'"'"'s folder CLAUDE.md with no marker: the block is appended, its text untouched'
mk T-N1 notes/n1.sh
bash "$KIT" claim T-N1 2>&1 | grep -c '   folder guide: notes/CLAUDE.md'
sed -n 1,4p "$R/.polaris/wt/T-N1/notes/CLAUDE.md"

echo '--- 5. left alone: fewer than 5 files · a folder with its guide · a guide path another card owns'
mk T-S1 small/s1.sh; mk T-G1 guided/g1.sh; mk T-O1 busy/CLAUDE.md; mk T-C1 busy/y1.sh
for id in T-S1 T-G1 T-C1; do
  n="$(bash "$KIT" claim "$id" 2>&1 | grep -c '   folder guide:')"
  printf '%s: guide lines %s · commits on feat %s\n' "$id" "$n" "$(git rev-list --count "main..feat/$id")"
done
printf 'busy/CLAUDE.md in T-C1: %s\n' "$([ -e "$R/.polaris/wt/T-C1/busy/CLAUDE.md" ] && echo yes || echo no)"
