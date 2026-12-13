# card-map — T-461 (ops/contracts/faster-lanes.md § 1): after its own lines, `speed --plan <slug>` prints
# the card map — each card with its points and each depends_on marked same-files (a files_owned pair
# overlaps, pat_overlap) or contract-only, with where an outside dependency lives (done, plan <slug>,
# plan none, not found) — then the longest chain, counted in cards over this plan's cards and every open
# card they reach, transitively; ties go to the path whose IDs compare first, card by card (LC_ALL=C);
# a card in a cycle is left out. Read-only; unknown-slug (rc 1) prints no map.
#
# HERMETIC: a throwaway fixture repo under mktemp -d, the CLI run from INSIDE it.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  printf '.polaris/\n' > .gitignore; echo v1 > a.dat
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'test: true\n' > ops/CONVENTIONS.md
  card() { # card <column> <id> <plan> <points> <depends_on> <files_owned>
    printf -- '---\nid: %s\nplan: %s\n' "$2" "$3" > "ops/board/$1/$2.md"
    [ -n "$4" ] && printf 'points: %s\n' "$4" >> "ops/board/$1/$2.md"
    printf 'depends_on: %s\nfiles_owned: %s\n---\n## Why\nfixture\n' "$5" "$6" >> "ops/board/$1/$2.md"
  }
  # plan tie — the contract's example: T-1 → T-2 and T-90 → T-3 tie at 2 cards; T-1 compares first
  card ready   T-1  tie   3 '[]'            '[src/a.sh]'
  card backlog T-2  tie   2 '[T-1]'         '[src/a.sh, docs/two.md]'
  card backlog T-3  tie   1 '[T-1, T-90]'   '[src/c.sh]'
  card ready   T-90 other 2 '[]'            '[src/]'
  # plan out — every kind of outside dependency; the block list form; points unset
  card done    T-50 old   2 '[]'            '[src/]'
  printf -- '---\nid: T-4\nplan: "out"\ndepends_on:\n  - T-50\n  - T-77\n  - T-60\nfiles_owned:\n  - src/d.sh   # mine\n---\n' > ops/board/blocked/T-4.md
  printf -- '---\nid: T-60\ndepends_on: []\nfiles_owned: [docs/x.md]\n---\n' > ops/board/backlog/T-60.md
  # plan loop — T-5 and T-6 wait on each other (left out of the chain), T-7 waits on T-5
  card ready   T-5  loop  2 '[T-6]'         '[a/]'
  card ready   T-6  loop  2 '[T-5]'         '[b/]'
  card ready   T-7  loop  2 '[T-5]'         '[c/]'
  card ready   T-11 solo  2 '[]'            '[e/]'
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
snap() { { git status --porcelain; git rev-parse HEAD; find . -path ./.git -prune -o -type f -print | sort | xargs cksum 2>/dev/null; } | cksum; }
BEFORE="$(snap)"
M() { sed -n '/^card map:$/,$p'; }   # the map and the chain only — the lines above are speed-plan's
echo "tie:"; bash "$KIT" speed --plan tie 2>&1 | M
echo "outside-dependencies:"; bash "$KIT" speed --plan out 2>&1 | M
echo "cycle-left-out:"; bash "$KIT" speed --plan loop 2>&1 | M
echo "one-card:"; bash "$KIT" speed --plan solo 2>&1 | M
echo "unknown-slug:"; bash "$KIT" speed --plan nope 2>&1; echo "  rc=$?"
# drafts: by file name when there is no id (or XXX-000), in the order given, after the board cards
printf -- '---\nplan: tie\npoints: 1\ndepends_on: [T-2]\nfiles_owned: [docs/two.md]\n---\n' > "$FIX/d1.md"
printf -- '---\nid: XXX-000\nfiles_owned: [w/]\n---\n' > "$FIX/wizard.md"
printf -- '---\nid: T-20\npoints: 2\ndepends_on: [T-2]\nfiles_owned: [z/]\n---\n' > "$FIX/d3.md"
printf -- '---\nid: T-21\ndepends_on: [T-20]\nfiles_owned: [z/one.sh]\n---\n' > "$FIX/d4.md"
echo "drafts:"; bash "$KIT" speed --plan tie "$FIX/d4.md" "$FIX/d1.md" "$FIX/wizard.md" "$FIX/d3.md" 2>&1 | M
[ "$BEFORE" = "$(snap)" ] && echo "read-only: repo byte-identical after" || echo "read-only: REPO CHANGED"
# the chain reaches open cards outside the plan, transitively, and stops at done/: T-90 ← T-91 ← T-92
printf -- '---\nid: T-91\nplan: other\ndepends_on: [T-92]\nfiles_owned: [f/]\n---\n' > ops/board/ready/T-91.md
printf -- '---\nid: T-92\ndepends_on: [T-50]\nfiles_owned: [g/]\n---\n' > ops/board/backlog/T-92.md
sed 's/^depends_on: \[\]$/depends_on: [T-91]/' ops/board/ready/T-90.md > "$FIX/t90" && cat "$FIX/t90" > ops/board/ready/T-90.md
echo "reach-past-the-plan:"; bash "$KIT" speed --plan tie 2>&1 | M
# IDs order bytewise: T-10 sorts between T-1 and T-2
printf -- '---\nid: T-10\nplan: tie\npoints: 1\ndepends_on: [T-3]\nfiles_owned: [h/]\n---\n' > ops/board/backlog/T-10.md
echo "bytewise-order:"; bash "$KIT" speed --plan tie 2>&1 | M
