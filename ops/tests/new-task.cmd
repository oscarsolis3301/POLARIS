# `polaris new` files drafts as board tasks in ONE command (ops/contracts/task-author.md § 10, T-262).
#
# HERMETIC: a throwaway repo under mktemp -d, the CLI run from INSIDE it, so the live board is never
# read or written. The fixture board holds T-007 in done/, T-009 in review/ owning src/shared.txt and
# T-010 in ready/ owning src/ready.txt, beside a contract, an `ask` rule over src/db/ and a sprint
# header — all on the board ref before the first `new`. Pinned, in order:
#   1. one call, four drafts (the last written from the real TASK.md, its comments kept): the four
#      lines; ONE board commit naming all four; each file's id/status/depends_on and everything else
#      that changed; one event per task; drift clean.
#   2. the ask gate: no approval → backlog with the needs-a-yes line, alone and beside a wait; an
#      approved: entry written in the draft counts.
#   3. ids: a preset free id is kept, a later draft may depend on it, and an assigned id skips past
#      every preset of the call — an earlier blank draft can never take a later draft's preset.
#   4. refusals, one per § 3 line: rc 1, the one ⛔ line, nothing on stdout, the board ref unmoved after
#      each and the board's files identical after all of them. Three stand behind a valid draft (the
#      first check a whole draft passes, a preset taken earlier in the call, the last check), so what
#      is proven is all or nothing — a refusal files none of the drafts, not just the bad one.
#   5. the plan bind (ops/contracts/away.md § 4): HOME, USERPROFILE and POLARIS_AWAKE_HOME are faked
#      from the first line, so no call can reach the real ~/.claude. Cases 1-4 run with a session id and
#      no approval on record: no state file appears. Then an approval on record: the plan: slug of every
#      task filed is appended once to <sid>.approved, and a second task of a plan already bound adds nothing.
#      7.4.0 approve-once: those calls also write ops/board/approvals/<slug>.tsv in the same board commit,
#      one stderr approved: line per new record, stdout unchanged (ops/contracts/approve-once.md § 2.1).
#      7.4.0 approve-once (amend-T-434 § 2.1): one plan-mode mark creates ONE plan's record — q, filed in the
#      same call as p, gets no record and the not-covered line instead, and is not bound to the mark.
# 7.4.0 approve-once (amend-T-434): an unbound plan-mode mark creates a record only within 2 hours of its
# epoch; this golden's marks carry fixed epochs, so it sets the golden-only override POLARIS_MARK_FRESH_S high.
#   6. a chain card (ops/contracts/hour.md § 6, T-303): 13 points with three valid steps is filed ready
#      with its steps kept, and drift has nothing to say. Its four refusals (no steps, steps adding to 12,
#      a step of 8, points 21) sit in 4 with the rest.
#   7. a card owns its tests and guides (ops/contracts/smooth.md § 1.1, T-313; v1.2): a SURFACES row maps
#      lib/core.sh to tests/core.* and lib/CLAUDE.md is tracked. A draft owning lib/core.sh gains the test
#      glob on its board file, one stderr line after its ID line, and no guide — the file is tracked; a
#      second draft owning lib/util.sh, another tracked file of that folder, gains nothing, so BOTH file
#      ready, never chained; a third (preset T-005) owning lib/fresh.sh, a file git does not track yet,
#      gains the guide and says so; a fourth that already owns lib/ and the glob, plus a root file, gains
#      nothing — a dir/ entry adds no guide and the root CLAUDE.md never joins. (2>&1)
#   8. what touches a card's files (smooth.md § 1.2-1.3): a draft owning src/alpha.py with replaces: [omega]
#      prints ONE stderr block after its ID line — tests/test_alpha.py names alpha, src/gamma.py uses
#      alpha.py (the index, kit/ops/index.py copied into the fixture), and 26 test files that all say
#      omega fold into one line. The card's files_owned gains nothing from it. Every earlier case
#      printed no block (their stderr above is empty, or holds only § 1.1 lines). (2>&1)
#      Since 7.2.1 the owned list and the globs reach that awk through ENVIRON, never -v (never-stall
#      § 16.7, T-407); golden awk-newline pins it under a stand-in for macOS awk, which drops a -v newline.
#   9. drafts sort themselves (smooth.md § 2.3): named waiting-draft first, they file in depends_on order —
#      the ID lines and the commit subject follow it. A cycle among drafts sits in 4 with the refusals.
#  10. new --retire (smooth.md § 2.3): T-071 is retired for the draft T-090 that owns the same file, so
#      T-090 files ready — it is never chained to the card it replaces; T-072, which waited on T-071, now
#      waits on T-090; a draft that named T-071 waits on T-090 too. The retired lines first, then the ID
#      lines; ONE commit. A map naming a card that is not on the board sits in 4 with the refusals.
#  11. the usual sibling (never-stall.md § 16.2, T-396): src/pair.txt and src/mate.txt changed together in
#      3 commits, src/lone.txt with them in 1 (the 30-odd-file first commit is a mass edit and counts for
#      nothing). A card owning pair.txt hears ONE stderr line naming mate.txt, 3 times; a card owning both
#      hears nothing. Advice only: files_owned gains nothing. Every earlier card heard nothing. (2>&1)
# 7.4.0 faster-lanes: case 3's T-052 waits on preset T-050 with no shared file, so the drift run after
# case 6 prints the DEPENDENCY, NO SHARED FILE advisory (faster-lanes.md § 2.1); case 8's test line names
# its pinned line and the resolve line follows the block (§ 3.2).
# 7.4.0 no-dead-ends: § 15 — an id: of TBD, new, NEW, T- and only zeros, or T- and no digit at all is blank
# like XXX-000: case 12 files seven such drafts in one call and each gets the next id; T-1a, T-X1 and
# XXX-001 are still refused in 4. needs: (assumed, the plan gate's own list in pulse.sh): a value other
# than schema, dependency or delete is refused in 4 (a typo, an unknown one, a block-list item); case 12
# files a draft holding all three known values.
# Then, over every call: the drafts byte-identical, SPRINT.md and main untouched, and every success
# line held to the plain-voice bar with plain-voice.cmd's own alternation.
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"; mkdir -p "$HOME"
export POLARIS_MARK_FRESH_S=4000000000
export CLAUDE_CODE_SESSION_ID=new-task-sid
ST="$HOME/.claude/polaris/model-state/$CLAUDE_CODE_SESSION_ID"
KIT="$(pwd)/kit/ops/polaris"
TPL="$(pwd)/kit/ops/templates/TASK.md"
ALT="$(sed -n "s/.*grep -ciE '\([^']*\)'.*/\1/p" ops/tests/plain-voice.cmd)"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t
  mkdir -p src lib tests; echo x > src/a.txt; echo x > lib/core.sh; echo x > lib/util.sh; echo g > lib/CLAUDE.md; echo g > CLAUDE.md
  printf 'def run():\n    return 1\n' > src/alpha.py; printf 'import alpha\n\nalpha.run()\n' > src/gamma.py
  printf 'from src import alpha\n' > tests/test_alpha.py
  for k in $(seq 1 26); do echo omega > "tests/many_${k}_test.txt"; done
  git add -A; git commit -qm init
  for k in 1 2 3; do
    echo "$k" >> src/pair.txt; echo "$k" >> src/mate.txt; [ "$k" != 1 ] || echo 1 > src/lone.txt
    git add -A; git commit -qm "pair $k"
  done
  bash "$KIT" init-board
  printf 'lib/core.sh\ttests/core.*\t-\tthe core\n' >> ops/SURFACES.tsv
  printf '# fixture contract\n' > ops/contracts/fix.md
  printf 'src/db/\task\t-\tschema changes wait for a human\n' >> ops/RULES.tsv
  git add -A; git commit -qm board
  cp "${KIT%/*}/index.py" ops/index.py; echo ops/index.py >> .git/info/exclude   # the index the uses kind asks
  printf '# Sprint 1 — fixture\n' > ops/SPRINT.md
  printf -- '---\nid: T-007\ntitle: finished work\npoints: 1\nstatus: done\nfiles_owned:\n  - src/old.txt\n---\n' > ops/board/done/T-007.md
  printf -- '---\nid: T-009\ntitle: waiting to land\npoints: 2\nrisk: normal\nstatus: review\nfiles_owned:\n  - src/shared.txt\ndepends_on: []\n---\n' > ops/board/review/T-009.md
  printf -- '---\nid: T-010\ntitle: ready work\npoints: 1\nrisk: normal\nstatus: ready\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/ready.txt\ndepends_on: []\n---\n' > ops/board/ready/T-010.md
  # the board ref's first commit, by board_commit's own plumbing (a secondary index, no checkout)
  GIT_INDEX_FILE="$FIX/idx" git read-tree --empty
  { echo ops/SPRINT.md; find ops/board -type f; } | GIT_INDEX_FILE="$FIX/idx" git update-index --add --stdin
  git update-ref refs/heads/polaris/board "$(git commit-tree "$(GIT_INDEX_FILE="$FIX/idx" git write-tree)" -m 'chore(board): fixture')"
  D=.polaris/drafts; mkdir -p "$D"
  printf -- '---\nid:\ntitle: first draft\ntype: feature\nplan: p\npoints: 2\nvalue: 8\ntime_criticality: 5\nrisk_opportunity: 3\nwsjf:\nrisk: normal\nstatus: backlog\nowner: null\nbranch: null\nfiles_owned:\n  - src/a.txt\ndepends_on: []\ncontract: ops/contracts/fix.md\nverify:\n  - true\n---\n## Why\nfixture\n' > "$D/a.md"
  printf -- '---\nid: XXX-000\ntitle: shares a file with work in review\nplan: p\npoints: 1\nrisk: normal\nstatus: backlog\nfiles_owned:\n  - src/shared.txt\ndepends_on:\n  - T-007\n---\n' > "$D/b.md"
  printf -- '---\ntitle: after finished work\nplan: p\npoints: 3\nrisk: high\nfiles_owned:\n  - src/c.txt\ndepends_on: [T-007]\n---\n' > "$D/c.md"
  sed -e 's/^title:.*/title: straight from the template/' -e 's/^points:.*/points: 1/' -e 's/^# plan:.*/plan: p/' \
      -e 's|^  - *# exact path.*|  - src/a.txt|' "$TPL" > "$D/d.md"
  dr() { printf -- '---\nid: %s\ntitle: %s\nplan: p\npoints: %s\nrisk: %s\nfiles_owned:\n%bdepends_on: %s\ncontract: %s\n%b---\n' "$@"; }
  dr '' 'owns the schema' 1 normal '  - src/db/schema.sql\n' '[]' '' '' > "$D/e.md"
  dr '' 'the schema and a shared file' 1 normal '  - src/db/seed.sql\n  - src/shared.txt\n' '[]' '' '' > "$D/f.md"
  dr '' 'already approved' 1 normal '  - src/db/fixtures.sql\n' '[]' '' 'approved:\n  - src/db/ — the owner, 2026-11-07: fixture\n' > "$D/g.md"
  dr '' 'blank before a preset' 1 normal '  - src/i.txt\n' '[]' '' '' > "$D/i.md"
  dr T-050 'a preset free id' 1 normal '  - src/k.txt\n' '[]' '' '' > "$D/k.md"
  dr '' 'depends on the preset' 1 normal '  - src/h.txt\n' '[T-050]' '' '' > "$D/h.md"
  dr '' 'valid' 1 normal '  - src/ok.txt\n' '[]' '' '' > "$D/ok.md"
  dr '' 'too big' 8 normal '  - src/p8.txt\n' '[]' '' '' > "$D/p8.md"
  printf -- '---\ntitle: no plan\n# plan: p\npoints: 1\nrisk: normal\nfiles_owned:\n  - src/np.txt\n---\n' > "$D/noplan.md"
  dr '' 'missing contract' 1 normal '  - src/mc.txt\n' '[]' 'ops/contracts/nope.md' '' > "$D/nocontract.md"
  dr '' 'owns nothing' 1 normal '  -\n' '[]' '' '' > "$D/noown.md"
  dr T-009 'a taken id' 1 normal '  - src/tk.txt\n' '[]' '' '' > "$D/taken.md"
  dr T-060 'a preset' 1 normal '  - src/t60.txt\n' '[]' '' '' > "$D/p60.md"
  dr T-060 'the same preset again' 1 normal '  - src/t60b.txt\n' '[]' '' '' > "$D/p60b.md"
  dr '' 'unknown dependency' 1 normal '  - src/ud.txt\n' '[T-404]' '' '' > "$D/nodep.md"
  dr X-1 'a bad id' 1 normal '  - src/x1.txt\n' '[]' '' '' > "$D/badid.md"
  dr '' 'odd risk' 1 medium '  - src/rk.txt\n' '[]' '' '' > "$D/risk.md"
  dr '' '' 1 normal '  - src/nt.txt\n' '[]' '' '' > "$D/notitle.md"
  printf 'title: no frontmatter\n' > "$D/nofm.md"
  dr '' 'bound one' 1 normal '  - src/b1.txt\n' '[]' '' '' > "$D/b1.md"
  dr '' 'bound two' 1 normal '  - src/b2.txt\n' '[]' '' '' > "$D/b2.md"
  printf -- '---\ntitle: another plan\nplan: q\npoints: 1\nrisk: normal\nfiles_owned:\n  - src/q1.txt\n---\n' > "$D/q1.md"
  ch() { printf -- '---\ntitle: %s\nplan: p\npoints: %s\nrisk: normal\nfiles_owned:\n  - src/%s.txt\n%b---\n' "$@"; }
  ch 'a chain card' 13 ch13 'steps:\n  - 5 the first step\n  - 5 the second step\n  - 3 the last step\n' > "$D/ch13.md"
  ch 'thirteen with no steps' 13 ns13 '' > "$D/ns13.md"
  ch 'steps short of points' 13 s12 'steps:\n  - 5 one\n  - 5 two\n  - 2 three\n' > "$D/s12.md"
  ch 'a step too big' 13 s8 'steps:\n  - 5 one\n  - 8 two\n' > "$D/s8.md"
  ch 'far too big' 21 p21 'steps:\n  - 5 one\n  - 5 two\n' > "$D/p21.md"
  dr '' 'owns the core' 1 normal '  - lib/core.sh\n' '[]' '' '' > "$D/m1.md"
  dr '' 'beside the core' 1 normal '  - lib/util.sh\n' '[]' '' '' > "$D/m3.md"
  dr T-005 'adds a file to the folder' 1 normal '  - lib/fresh.sh\n' '[]' '' '' > "$D/m4.md"
  dr '' 'owns it all already' 1 normal '  - lib/\n  - tests/core.*\n  - NOTES.md\n' '[]' '' '' > "$D/m2.md"
  printf -- '---\ntitle: the alpha card\nplan: p\npoints: 1\nrisk: normal\nfiles_owned:\n  - src/alpha.py\nreplaces: [omega]\ndepends_on: []\n---\n' > "$D/r1.md"
  dr T-071 'waited on' 1 normal '  - src/x1.txt\n' '[]' '' '' > "$D/x1.md"
  dr '' 'waits on a later draft' 1 normal '  - src/x2.txt\n' '[T-071]' '' '' > "$D/x2.md"
  dr T-080 'one half of a cycle' 1 normal '  - src/y1.txt\n' '[T-081]' '' '' > "$D/y1.md"
  dr T-081 'the other half' 1 normal '  - src/y2.txt\n' '[T-080]' '' '' > "$D/y2.md"
  dr T-090 'replaces T-071' 1 normal '  - src/x1.txt\n' '[]' '' '' > "$D/z1.md"
  dr '' 'waited on the old card' 1 normal '  - src/z2.txt\n' '[T-071]' '' '' > "$D/z2.md"
  dr '' 'owns the pair' 1 normal '  - src/pair.txt\n' '[]' '' '' > "$D/s1.md"
  dr '' 'owns both halves' 1 normal '  - src/pair.txt\n  - src/mate.txt\n' '[]' '' '' > "$D/s2.md"
  for x in TBD:ph1 new:ph2 NEW:ph3 T-:ph4 T-000:ph5 T-0:ph6 T-NEW:ph7; do
    dr "${x%%:*}" "placeholder ${x%%:*}" 1 normal "  - src/${x#*:}.txt\n" '[]' '' '' > "$D/${x#*:}.md"
  done
  dr T-1a 'a digit and a letter' 1 normal '  - src/b1a.txt\n' '[]' '' '' > "$D/bad1a.md"
  dr T-X1 'a letter then a digit' 1 normal '  - src/bx1.txt\n' '[]' '' '' > "$D/badx1.md"
  dr XXX-001 'not the placeholder' 1 normal '  - src/bxx.txt\n' '[]' '' '' > "$D/badxx.md"
  dr '' 'a typo in needs' 1 normal '  - src/nd1.txt\n' '[]' '' 'needs: [schemas]\n' > "$D/nd1.md"
  dr '' 'an unknown need' 1 normal '  - src/nd2.txt\n' '[]' '' 'needs: [schema, secrets]\n' > "$D/nd2.md"
  dr '' 'a block-list need' 1 normal '  - src/nd3.txt\n' '[]' '' 'needs:\n  - prod-config\n' > "$D/nd3.md"
  dr '' 'every known need' 1 normal '  - src/nd4.txt\n' '[]' '' 'needs: [schema, dependency, delete]\n' > "$D/nd4.md"
  printf 'T-071\tT-090\n' > "$FIX/recut.tsv"; printf 'T-404\tT-090\n' > "$FIX/recut-bad.tsv"
  mkdir -p "$FIX/orig"; cp "$D"/*.md "$FIX/orig/"
) >/dev/null 2>&1
cd "$R"
D=.polaris/drafts
cnt() { git rev-list --count refs/heads/polaris/board 2>/dev/null || echo 0; }
fm3() { printf '%s: %s\n' "$1" "$(grep -E '^(id|status|depends_on):' "ops/board/$1.md" | tr '\n' '|')"; }
snap() { { find ops/board -type f | sort | xargs cat; cat ops/SPRINT.md; git rev-parse refs/heads/polaris/board; } | cksum; }
run() { # run <drafts…> — one call: its stdout (kept for the plain-voice bar), then rc + stderr
  local rc=0
  bash "$KIT" new "$@" > "$FIX/out" 2> "$FIX/err" || rc=$?
  cat "$FIX/out"; cat "$FIX/out" >> "$FIX/said"
  printf 'rc=%s stderr=[%s]\n' "$rc" "$(tr '\n' ' ' < "$FIX/err")"
}
refuse() { # refuse <label> <args…> — rc, the ⛔ line, stdout, and whether the board ref moved off $REF0
  local rc=0
  bash "$KIT" new "${@:2}" > "$FIX/out" 2> "$FIX/err" || rc=$?
  printf '%s: rc=%s %s| stdout %s | ref %s\n' "$1" "$rc" "$(tr '\n' ' ' < "$FIX/err")" \
    "$([ -s "$FIX/out" ] && echo PRINTED || echo empty)" \
    "$([ "$REF0" = "$(git rev-parse refs/heads/polaris/board)" ] && echo unmoved || echo MOVED)"
}
BASE0="$(git rev-parse main)"; C0="$(cnt)"
echo "== 1. one call, four drafts"
run "$D/a.md" "$D/b.md" "$D/c.md" "$D/d.md"
echo "board commits: $C0 -> $(cnt)"
git log -1 --format=%s refs/heads/polaris/board
git ls-tree -r --name-only refs/heads/polaris/board | grep -E 'T-01[1-4]\.md$'
for t in ready/T-011 backlog/T-012 ready/T-013 backlog/T-014; do fm3 "$t"; done
echo "-- a.md -> T-011"; diff "$D/a.md" ops/board/ready/T-011.md
echo "-- b.md -> T-012"; diff "$D/b.md" ops/board/backlog/T-012.md
echo "-- c.md -> T-013"; diff "$D/c.md" ops/board/ready/T-013.md
grep '"ev":"new"' ops/board/EVENTS.ndjson | sed -E 's/.*"id":"([^"]*)".*"note":"([^"]*)".*"pts":([0-9]+).*/event new \1 \2 \3/'
bash "$KIT" drift 2>/dev/null
echo "== 2. the ask gate"
run "$D/e.md" "$D/f.md" "$D/g.md"
grep '^  - src/db/ ' ops/board/ready/T-017.md
echo "== 3. ids"
run "$D/i.md" "$D/k.md" "$D/h.md"
git log -1 --format=%s refs/heads/polaris/board
echo "== 4. refusals"
B0="$(snap)"; REF0="$(git rev-parse refs/heads/polaris/board)"
refuse no-argument
refuse no-such-file "$D/missing.md"
refuse in-the-board ops/board/ready/T-010.md
refuse no-frontmatter "$D/nofm.md"
refuse no-title "$D/notitle.md"
refuse points-8 "$D/ok.md" "$D/p8.md"
refuse no-plan "$D/noplan.md"
refuse odd-risk "$D/risk.md"
refuse owns-nothing "$D/noown.md"
refuse missing-contract "$D/nocontract.md"
refuse bad-id "$D/badid.md"
refuse taken-id "$D/taken.md"
refuse taken-in-call "$D/p60.md" "$D/p60b.md"
refuse unknown-dep "$D/ok.md" "$D/nodep.md"
refuse steps-none "$D/ns13.md"
refuse steps-sum "$D/ok.md" "$D/s12.md"
refuse steps-big "$D/s8.md"
refuse points-21 "$D/p21.md"
refuse cycle "$D/ok.md" "$D/y1.md" "$D/y2.md"
refuse placeholder-1a "$D/bad1a.md"
refuse placeholder-x1 "$D/badx1.md"
refuse placeholder-xx1 "$D/badxx.md"
refuse needs-typo "$D/ok.md" "$D/nd1.md"
refuse needs-unknown "$D/nd2.md"
refuse needs-block "$D/nd3.md"
refuse retire-unknown --retire "$FIX/recut-bad.tsv" "$D/ok.md"
git worktree add -q "$FIX/wt" -b feat/T-099 >/dev/null 2>&1
rc=0; ( cd "$FIX/wt" && bash "$KIT" new "$R/$D/ok.md" > "$FIX/out" 2> "$FIX/err" ) || rc=$?
printf 'feat-worktree: rc=%s %s| stdout %s | ref %s\n' "$rc" "$(tr '\n' ' ' < "$FIX/err")" \
  "$([ -s "$FIX/out" ] && echo PRINTED || echo empty)" \
  "$([ "$REF0" = "$(git rev-parse refs/heads/polaris/board)" ] && echo unmoved || echo MOVED)"
[ "$B0" = "$(snap)" ] && echo "board files after the refusals: identical" || echo "board files after the refusals: CHANGED"
echo "== 5. the plan bind"
[ -e "$HOME/.claude" ] && echo "no approval on record: STATE WRITTEN" || echo "no approval on record: no state file"
mkdir -p "${ST%/*}"; printf '1\n' > "$ST.approved"
run "$D/b1.md" "$D/q1.md"
run "$D/b2.md"
echo "approval file:"; sed 's/^/  /' "$ST.approved"
# 7.4.0 approve-once: the same calls now write the plan record (approve-once.md § 2.1) — stdout above is
# byte-unchanged, the one approved: line per plan is stderr, and the rows ride the call's one board commit
echo "plan records:"; for s in p q; do echo "  $s:"; awk -F'\t' -v OFS='\t' '$1 == "approved" { $5 = "WHO" } { sub(/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/, "DATE"); print "    " $0 }' "ops/board/approvals/$s.tsv"; done
echo "in the last board commit: $(git show --name-only --format= refs/heads/polaris/board | grep -c '^ops/board/approvals/')"
echo "== 6. a chain card (ops/contracts/hour.md § 6)"
run "$D/ch13.md"
f="$(grep -l '^title: a chain card$' ops/board/*/T-*.md)"; echo "filed in: ${f%/*}"; sed -n '/^steps:/,/^---/p' "$f"
grep '"ev":"new"' ops/board/EVENTS.ndjson | tail -1 | sed -E 's/.*"note":"([^"]*)".*"pts":([0-9]+).*/event new \1 \2/'
bash "$KIT" drift 2>/dev/null
echo "== 7. a card owns its tests and guides (ops/contracts/smooth.md § 1.1)"
bash "$KIT" new "$D/m1.md" "$D/m3.md" "$D/m4.md" 2>&1 | tee -a "$FIX/said"
for t in T-057 T-058 T-005; do f="$(ls ops/board/*/$t.md)"; echo "$t files_owned:"; sed -n '/^files_owned:/,/^depends_on:/p' "$f" | sed '1d;$d'; done
bash "$KIT" new "$D/m2.md" 2>&1 | tee -a "$FIX/said"
f="$(ls ops/board/*/T-059.md)"; echo "T-059 files_owned:"; sed -n '/^files_owned:/,/^depends_on:/p' "$f" | sed '1d;$d'
echo "== 8. what touches a card's files (smooth.md § 1.2-1.3)"
bash "$KIT" new "$D/r1.md" 2>&1 | tee -a "$FIX/said"
sed -n '/^files_owned:/,/^replaces:/p' ops/board/ready/T-060.md
echo "== 9. drafts sort themselves (smooth.md § 2.3)"
run "$D/x2.md" "$D/x1.md"
git log -1 --format=%s refs/heads/polaris/board
echo "== 10. new --retire (smooth.md § 2.3)"
run --retire "$FIX/recut.tsv" "$D/z1.md" "$D/z2.md"
git log -1 --format=%s refs/heads/polaris/board
for t in retired/T-071 backlog/T-072 ready/T-090 backlog/T-091; do fm3 "$t"; done
grep "^retired_by:" ops/board/retired/T-071.md; tail -1 ops/board/retired/T-071.md
echo "== 11. the usual sibling (never-stall.md § 16.2)"
bash "$KIT" new "$D/s1.md" 2>&1 | tee -a "$FIX/said"
bash "$KIT" new "$D/s2.md" 2>&1 | tee -a "$FIX/said"
f="$(grep -l '^title: owns the pair$' ops/board/*/T-*.md)"; sed -n '/^files_owned:/,/^depends_on:/p' "$f"
echo "== 12. placeholder ids are assigned; the known needs: values are filed (no-dead-ends § 15)"
run "$D/ph1.md" "$D/ph2.md" "$D/ph3.md" "$D/ph4.md" "$D/ph5.md" "$D/ph6.md" "$D/ph7.md" "$D/nd4.md"
for x in ph1 ph2 ph3 ph4 ph5 ph6 ph7 nd4; do f="$(grep -l "^  - src/$x.txt$" ops/board/*/T-*.md)"; echo "$x -> ${f#ops/board/} · $(grep -E '^(id|needs):' "$f" | tr '\n' '|')"; done
echo "== over every call"
n=0; for f in "$FIX"/orig/*.md; do cmp -s "$f" "$D/${f##*/}" || n=$((n+1)); done; echo "drafts changed: $n"
printf '# Sprint 1 — fixture\n' | cmp -s - ops/SPRINT.md && echo "SPRINT.md untouched" || echo "SPRINT.md CHANGED"
[ "$(git rev-parse main)" = "$BASE0" ] && [ -z "$(git status --porcelain)" ] && echo "main untouched" || echo "main CHANGED"
echo "trade words in the success lines: $(grep -ciE "$ALT" "$FIX/said")"
