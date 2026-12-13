# handoff-words — handoff refuses while old words a card changed are still in files it does not own, and
# refuses a new CLI command that bootstrap.py neither pre-approves nor excludes (ops/contracts/
# faster-lanes.md § 4, § 5). Plus three additions from the review of the handoff gate (T-462 Notes):
# a clean review is not asked for again (no `pending <n+1>`, no reviewer line) · a gated card waiting
# for its review never holds the last lane's seal back · a failed away-yes event commit does not stop
# what follows the land.
# 7.4.0 faster-lanes: new golden. HERMETIC, the review-handoff pattern: a throwaway repo under mktemp -d
# with the kit INSTALLED in it, plus a fixture kit/ops/polaris and kit/ops/bootstrap.py, so the repo is
# "the kit's own project" (§ 4 as the coordinator amended it: ops/ is skipped except ops/tests/). HOME, USERPROFILE
# and POLARIS_AWAKE_HOME faked; the golden writes the presence mark and each review record by hand.
# Pinned: a reworded printed line, a removed doc line and a removed settings row still held by unowned
# files → the § 4 refusal (each file once, path order; docs/, CHANGELOG.md, ops/contracts/, plans/, ops/
# outside ops/tests/, .claude/, the root CLAUDE.md and the card's own files never listed), the card stays in active/ · a
# malformed --ack-old dies with the usage · --ack-old for each listed path → the handoff goes through,
# `old words kept:` on stdout and in Notes · a moved line is not listed · no phrase → nothing printed ·
# 41 phrases → the "first 40" line · a new dispatch arm named in neither tuple → the § 5 refusal; named
# in either → passes · (review round 1) in a product repo — no kit/ops/polaris — the same list is an advisory
# (`⚠ handoff …`), the handoff goes on and each path is a `- old words left:` Notes line (10, then
# `(+<n> more)`); keywords match as whole words (audience, notes, essay give no phrase).
KIT_DIR="$(pwd)/kit"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
R="$FIX/repo"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"; mkdir -p "$HOME"
unset POLARIS_SHA POLARIS_UPDATE_HINTS POLARIS_ROOT POLARIS_INT_TOKEN CLAUDE_CONFIG_DIR POLARIS_HOME POLARIS_MARK_FRESH_S
SD="$HOME/.claude/polaris/model-state"
PIN='the widget is ready for its close-out'
HIST='a history-only phrase stays where it is'
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src docs kit/ops
  printf 'say "%s"\nx=1\n' "$PIN" > src/a.sh
  printf '# Guide\n- The lane waits for the reviewer before it lands.\n' > src/guide.md
  printf 'old_key\tthe key that goes\nkept_key\tthe key that stays\n' > src/keys.tsv
  printf 'say "a moved line keeps the same words"\n' > src/c.sh; : > src/d.sh
  printf 'x=1\n' > src/e.sh
  printf 'say "%s"\n' "$HIST" > src/h.sh
  i=1; while [ $i -le 41 ]; do printf 'say "numbered phrase number %s here"\n' "$i"; i=$((i+1)); done > src/many.sh
  printf 'case "$1" in\n  alpha) ;;\n  beta) ;;\nesac\n' > kit/ops/polaris
  printf '_NARROW_VERBS = (\n    "alpha", "beta",\n)\n_NARROW_EXCLUDED = ("bg",)\n' > kit/ops/bootstrap.py
  printf '%s\n' "$PIN" > docs/notes.md; printf '%s\n' "$PIN" > CHANGELOG.md
  git add -A; git commit -qm init
  bash "$KIT_DIR/ops/install.sh" "$R"
  bash ops/polaris init-board
  printf 'test: true\nlanding: integrator\n' > ops/CONVENTIONS.md
  printf '# SPRINT 1 — x\n' > ops/SPRINT.md
  printf '# fixture contract\n%s\n' "$PIN" > ops/contracts/fix.md
  printf '# another plan\nit said: %s\n' "$PIN" > ops/contracts/other.md
  mkdir -p ops/tests
  printf 'x\n%s\n' "$PIN" > ops/tests/pin.expected
  printf 'The lane waits for the reviewer before it lands.\n' > ops/tests/md.expected
  printf 'set old_key: 1\n' > ops/tests/keys.expected
  printf 'a moved line keeps the same words\n' > ops/tests/moved.expected
  printf 'numbered phrase number 1 here\n' > ops/tests/many.expected
  printf '%s\n' "$PIN" > ops/notes.txt
  mkdir -p plans ops/lib .claude
  for f in ops/contracts/other.md plans/p.md docs/notes.md CHANGELOG.md ops/notes.txt ops/lib/x.sh .claude/x.md CLAUDE.md; do
    printf 'say "%s"\n' "$HIST" >> "$f"
  done
  mkdir -p .polaris/brain
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
mkdir -p "$SD" .polaris/drafts ops/board/reviews
draft() { # draft <name> <plan> <risk> <owned…> — one card owning the paths named
  n="$1" p="$2" r="$3"; shift 3
  { printf -- '---\ntitle: change %s\nplan: %s\npoints: 1\nrisk: %s\nfiles_owned:\n' "$n" "$p" "$r"
    for o in "$@"; do printf '  - %s\n' "$o"; done
    printf 'depends_on: []\ncontract: ops/contracts/fix.md\napproved: []\nverify:\n  - echo ok\n---\n## Why\nfixture\n## Notes\n'; } > ".polaris/drafts/$n.md"
}
mark() { printf '%s\n' "$2" > "$SD/$1.mode"; printf '%s%s\n' "$(date +%s)" "${3:+ $3}" > "$SD/$1.approved"; }
col() { f="$(ls ops/board/*/"$1".md 2>/dev/null | head -1)"; f="${f%/*}"; echo "${f##*/}"; }
work() { # work <ID> <shell> — one commit in the card's worktree
  ( cd ".polaris/wt/$1" && sh -c "$2" && git add -A && git commit -qm "work $1" ) >/dev/null 2>&1
}
handoff() { # handoff <ID> [flags…] — from inside its worktree; stdout in $out, stderr in $err, rc echoed
  id="$1"; shift
  ( cd ".polaris/wt/$id" && bash ops/polaris handoff "$id" "$@" ) > "$FIX/o" 2> "$FIX/e"; echo "  handoff rc=$?"
  out="$(tr -d '\r' < "$FIX/o")"; err="$(tr -d '\r' < "$FIX/e")"
}
show() { printf '%s\n%s\n' "$err" "$out" | grep -E '^(⛔|set aside: |   [^ ].*:[0-9]+ — |   \(searched|   own each|old words kept: |check: |review: |approved: |✅ landed |✅ .* landed — |   .*landed on the wave|   ⚠ )' | sed -E 's/[0-9a-f]{7,40}/SHA/g; s/[0-9]{4}-[0-9]{2}-[0-9]{2}/DATE/g; s/^/  | /'; }
tree() { git rev-parse "refs/heads/feat/$1^{tree}"; }
rec() { printf 'round\t1\t%s\t%s\t-\treviewer\t-\t%s\n' "$(date +%s)" "$2" "$3" > "ops/board/reviews/$1.tsv"; }
echo "installed: $([ -f ops/polaris ] && echo yes || echo no)"
export CLAUDE_CODE_SESSION_ID=hw-here
mark hw-here default
draft w1 pw normal src/a.sh src/guide.md src/keys.tsv
draft w2 pw normal src/c.sh src/d.sh
draft w3 pw normal src/e.sh
draft w4 pw normal src/many.sh
draft w5 pw normal kit/ops/polaris kit/ops/bootstrap.py
draft w6 pw normal src/h.sh
bash ops/polaris new .polaris/drafts/w1.md .polaris/drafts/w2.md .polaris/drafts/w3.md .polaris/drafts/w4.md .polaris/drafts/w5.md .polaris/drafts/w6.md 2>&1 | grep -E '^  (T-|approved: plan)' | sed 's/^/  /'
for t in T-001 T-002 T-003 T-004 T-005 T-006; do bash ops/polaris claim "$t" >/dev/null 2>&1; done

echo "== 1. a reworded printed line, a removed doc line and a removed settings row: refused, card stays"
work T-001 "printf 'say \"the widget is set for its close-out\"\nx=1\n' > src/a.sh; printf '# Guide\n' > src/guide.md; printf 'kept_key\tthe key that stays\n' > src/keys.tsv"
handoff T-001; show; echo "  column: $(col T-001) · stdout lines: $(printf '%s' "$out" | grep -c .)"
echo "  a malformed --ack-old:"
handoff T-001 --ack-old "ops/tests/pin.expected"; show
echo "  one path acknowledged, two still listed:"
handoff T-001 --ack-old "ops/tests/pin.expected: pins the line on purpose"; show; echo "  column: $(col T-001)"
echo "  every listed path acknowledged (and one ack for a path never listed, ignored):"
handoff T-001 --ack-old "ops/tests/pin.expected: pins the line on purpose" --ack-old "ops/contracts/other.md: history, never listed" \
  --ack-old "ops/tests/md.expected: an old doc golden" --ack-old "ops/tests/keys.expected: the key's history" --ack-old "src/zz.txt: not listed"
show; echo "  column: $(col T-001)"
grep '^- old words kept: ' ops/board/review/T-001.md | sed 's/^/  notes: /'

echo "== 2. a moved line is not listed"
work T-002 "printf '' > src/c.sh; printf 'say \"a moved line keeps the same words\"\n' > src/d.sh"
handoff T-002; show; echo "  column: $(col T-002) · refusal lines: $(printf '%s\n' "$err" | grep -c '^⛔')"

echo "== 3. no changed phrase: nothing printed"
work T-003 "printf 'x=2\n' > src/e.sh"
handoff T-003; show; echo "  column: $(col T-003) · stderr lines: $(printf '%s' "$err" | grep -c .)"

echo "== 3b. a phrase left only in history and installed copies (ops/contracts/, plans/, docs/, CHANGELOG.md,"
echo "      ops/ outside ops/tests/, .claude/, the root CLAUDE.md): nothing printed"
work T-006 ": > src/h.sh"
handoff T-006; show; echo "  column: $(col T-006) · stderr lines: $(printf '%s' "$err" | grep -c .)"

echo "== 4. 41 changed phrases: only the first 40 are searched, and it says so"
work T-004 ": > src/many.sh"
handoff T-004; show; echo "  column: $(col T-004)"

echo "== 5. a new dispatch arm: refused until bootstrap.py names it"
work T-005 "printf 'case \"\$1\" in\n  alpha) ;;\n  beta) ;;\n  frob) ;;\n  zap) ;;\nesac\n' > kit/ops/polaris"
handoff T-005; show; echo "  column: $(col T-005)"
work T-005 "printf '_NARROW_VERBS = (\n    \"alpha\", \"beta\",\n    \"frob wait\",\n)\n_NARROW_EXCLUDED = (\"bg\",)\n' > kit/ops/bootstrap.py"
echo "  frob pre-approved (as 'frob wait'), zap still in neither:"
handoff T-005; show; echo "  column: $(col T-005)"
work T-005 "printf '_NARROW_VERBS = (\n    \"alpha\", \"beta\",\n    \"frob wait\",\n)\n_NARROW_EXCLUDED = (\"bg\", \"zap\")\n' > kit/ops/bootstrap.py"
echo "  zap excluded:"
handoff T-005; show; echo "  column: $(col T-005)"

echo "== 6. addition 2: a clean review of the tree handed off is not asked for again"
draft r1 rv high r1/r1.txt; draft r2 rv high r2/r2.txt
mark hw-here default; bash ops/polaris new .polaris/drafts/r1.md .polaris/drafts/r2.md 2>&1 | grep -E '^  (T-|approved: plan)' | sed 's/^/  /'
bash ops/polaris claim T-007 >/dev/null 2>&1; bash ops/polaris claim T-008 >/dev/null 2>&1
work T-007 "mkdir -p r1 && echo y > r1/r1.txt"; rec T-007 "$(tree T-007)" clean
handoff T-007; show; echo "  stamp: $(sed -n 's/^review: //p' ops/board/review/T-007.md | head -1)"
echo "  no review yet: stamped and asked for, as before"
work T-008 "mkdir -p r2 && echo y > r2/r2.txt"
handoff T-008; show; echo "  stamp: $(sed -n 's/^review: //p' ops/board/review/T-008.md | head -1)"

printf 'test: true\n' > ops/CONVENTIONS.md; git commit -qm 'landing: self' ops/CONVENTIONS.md
echo "== 7. addition 3: the away-yes event commit fails after the land — what follows still runs"
draft y1 py high y1/y1.txt; draft y2 py normal y2/y2.txt
mark hw-here default; bash ops/polaris new .polaris/drafts/y1.md .polaris/drafts/y2.md 2>&1 | grep -E '^  (T-|approved: plan)' | sed 's/^/  /'
bash ops/polaris claim T-009 >/dev/null 2>&1
work T-009 "mkdir -p y1 && echo y > y1/y1.txt"; rec T-009 "$(tree T-009)" clean
( cd .polaris/wt/T-009 && git update-index --assume-unchanged ops/lib/builder.sh && cat >> ops/lib/builder.sh <<'EOF'
eval "_hw_board_commit() $(declare -f board_commit | sed 1d)"
board_commit() { case "$1" in *away-yes*) die "board commit failed: $1 (injected)";; esac; _hw_board_commit "$@"; }
EOF
)
handoff T-009; show; echo "  column: $(col T-009) · away-yes events: $(grep -c '"ev":"away-yes","id":"T-009"' ops/board/EVENTS.ndjson)"

echo "== 8. addition 1: a gated card waiting for its review does not hold the last lane's seal back"
draft s1 ps high s1/s1.txt; draft s2 ps normal s2/s2.txt
mark hw-here default; bash ops/polaris new .polaris/drafts/s1.md .polaris/drafts/s2.md 2>&1 | grep -E '^  (T-|approved: plan)' | sed 's/^/  /'
bash ops/polaris claim T-011 >/dev/null 2>&1; bash ops/polaris claim T-012 >/dev/null 2>&1
work T-011 "mkdir -p s1 && echo y > s1/s1.txt"; handoff T-011; show
work T-012 "mkdir -p s2 && echo y > s2/s2.txt"; handoff T-012; show
J="$(printf '%s\n' "$out" | sed -n 's/^   collect: bash ops\/polaris bg wait \(seal-[0-9-]*\)$/\1/p' | tail -1)"
if [ -n "$J" ]; then bash ops/polaris bg wait "$J" --done >/dev/null 2>&1; echo "  seal job collected"; fi
echo "  T-011: $(col T-011) · T-012: $(col T-012)"

echo "== 9. a product repo (no kit/ops/polaris): the same finding is an advisory, the handoff goes on"
P="$FIX/product"
( set -e
  git init -q -b main "$P" 2>/dev/null || { git init -q "$P"; git -C "$P" symbolic-ref HEAD refs/heads/main; }
  cd "$P"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src t
  # whole words only: audience, notes and essay hold no keyword; console.warn( and die do
  printf '%s\n' 'const audience = "Something went wrong, please retry";' 'notes = "the notes line is long enough here"' \
    'essay = "the essay line is long enough here"' 'console.warn("the cache is cold and will refill");' \
    'die "the config file could not be read"' > src/app.js
  printf 'Something went wrong, please retry\n' > t/1.txt; printf 'the notes line is long enough here\n' > t/2.txt
  printf 'the essay line is long enough here\n' > t/3.txt; printf 'the cache is cold and will refill\n' > t/4.txt
  printf 'the config file could not be read\n' > t/5.txt
  printf 'say "a shared message that twelve files pin"\n' > src/m.sh
  i=1; while [ $i -le 12 ]; do printf 'a shared message that twelve files pin\n' > "t/m$i.txt"; i=$((i+1)); done
  git add -A; git commit -qm init
  bash "$KIT_DIR/ops/install.sh" "$P"
  bash ops/polaris init-board
  printf 'test: true\nlanding: integrator\n' > ops/CONVENTIONS.md
  printf '# SPRINT 1 — x\n' > ops/SPRINT.md
  printf '# fixture contract\n' > ops/contracts/fix.md
  mkdir -p .polaris/brain .polaris/drafts
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$P"
draft p1 pp normal src/app.js; draft p2 pp normal src/m.sh
bash ops/polaris new .polaris/drafts/p1.md .polaris/drafts/p2.md 2>&1 | grep -E '^  T-' | sed 's/^/  /'
bash ops/polaris claim T-001 >/dev/null 2>&1; bash ops/polaris claim T-002 >/dev/null 2>&1
showp() { printf '%s\n%s\n' "$err" "$out" | grep -E '^(⛔|⚠ handoff|   [^ ].*:[0-9]+ — |   \(searched|   own each|old words kept: |check: )' | sed 's/^/  | /'; }
echo "  the whole-word cases: only console.warn( and die give a phrase"
work T-001 ": > src/app.js"
handoff T-001; showp; echo "  column: $(col T-001)"
grep -E '^- old words (left|kept): ' ops/board/review/T-001.md | sed 's/^/  notes: /'
echo "  twelve files hold one phrase, one acknowledged: Notes keep 10 left lines, then (+n more), and the kept line"
work T-002 ": > src/m.sh"
handoff T-002 --ack-old "t/m1.txt: the first file keeps it on purpose"; showp | sed -n '1,3p;$p'; echo "  column: $(col T-002)"
grep -E '^- (old words (left|kept): |\(\+)' ops/board/review/T-002.md | sed 's/^/  notes: /'
