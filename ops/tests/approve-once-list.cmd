# approve-once-list — the plan gate shows what the owner's yes covers (ops/contracts/approve-once.md § 5,
# T-439). `preflight <slug> --covers [<draft.md>…]` prints `## What your yes covers`, then one `- ` line
# per item grouped in the contract's order: high risk · schema change · new dependency · deletion ·
# protected path · step outside the repo · accounts and systems. A plan with nothing risky gets the one
# `- nothing beyond ordinary code changes` line. rc 0, read-only (board ref and board files unchanged).
# Also: preflight's `has no yes for` check counts a card its plan's record (§ 1) lists as covered, and
# a record whose line 1 is malformed is NO record.
#
# 7.4.0 faster-lanes: every --covers output ends with the two § 8 lines (autonomy, lane cap); the
# missing-draft count of `- ` lines goes 10 -> 12 for them. Nothing else changed.
#
# HERMETIC: one throwaway repo with its own board and no remote, HOME/USERPROFILE faked.
unset CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'cd /; rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home"
export POLARIS_AWAKE_HOME="$FIX/awake-home" POLARIS_HEAVY_DIR="$FIX/heavy"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t
  mkdir -p src db; echo x > src/a.txt; echo y > src/b.txt; echo z > db/m.sql
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\n' > ops/CONVENTIONS.md
  printf '# fixture contract\n' > ops/contracts/fix.md
  printf 'db/\task\tschema change\n' >> ops/RULES.tsv
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
mk() { # mk <file> <id> <risk> <owned path> [needs] [affects] [plan]
  printf -- '---\nid: %s\ntitle: fixture %s\ntype: feature\nplan: %s\npoints: 1\nwsjf: 5\nrisk: %s\nowner: null\nbranch: null\nstatus: ready\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - %s\nneeds: [%s]\naffects: [%s]\napproved:\nverify: []\n---\n## Notes\n' \
    "$2" "$2" "${7:-fix}" "$3" "$4" "${5:-}" "${6:-}" > "$1"
}
state() { printf '%s %s\n' "$(git rev-parse refs/heads/polaris/board 2>/dev/null)" "$(find ops/board -type f | LC_ALL=C sort | xargs cat | cksum)"; }

echo '== no card of the plan at all: the one nothing line =='
bash "$KIT" preflight fix --covers 2>&1; echo "rc $?"
echo '== only ordinary cards: the one nothing line =='
mk ops/board/ready/T-A1.md T-A1 normal src/a.txt
bash "$KIT" preflight fix --covers 2>&1; echo "rc $?"

echo '== board cards + one draft + release steps: the § 5 lines, in order =='
mk ops/board/ready/T-A3.md T-A3 high src/b.txt delete "the App Store account"
mk ops/board/backlog/T-A2.md T-A2 normal db/m.sql "schema, dependency"
mk ops/board/done/T-A4.md T-A4 high src/a.txt "" "Stripe, the prod database"
mk ops/board/ready/T-B1.md T-B1 high src/a.txt schema "" other
mkdir -p "$FIX/drafts" ops/board/steps
mk "$FIX/drafts/wizard.md" XXX-000 high src/b.txt dependency
printf '1\tprod\tmigrate the database\tbash migrate.sh\trecorded\n2\tpublish\tthe release tag\tgit tag v1\tapproved someone 2026-12-01\n' > ops/board/steps/fix.tsv
B0="$(state)"
bash "$KIT" preflight fix --covers "$FIX/drafts/wizard.md" 2>&1; echo "rc $?"
echo "read-only: $([ "$(state)" = "$B0" ] && echo yes || echo NO)"
echo '== a missing draft adds nothing; rc 0 =='
bash "$KIT" preflight fix --covers "$FIX/drafts/none.md" 2>&1 | grep -c '^- '; echo "rc ${PIPESTATUS[0]}"

echo '== preflight: no record — the high-risk cards have no yes =='
rm -f ops/board/steps/fix.tsv ops/board/done/T-A4.md ops/board/backlog/T-A2.md
mkdir -p .polaris; printf '1 1700000000\n' > .polaris/last-suite-seconds
bash "$KIT" preflight fix 2>&1 | grep -E 'has no yes|^preflight:'
echo '== a malformed record (line 1 is not an approved row) is no record =='
mkdir -p ops/board/approvals
printf 'card\tT-A3\t-\t2026-12-12\n' > ops/board/approvals/fix.tsv
bash "$KIT" preflight fix 2>&1 | grep -E 'has no yes|^preflight:'
echo '== a valid record listing T-A3: it counts as covered; preflight clear =='
printf 'approved\t1765500000\tplan\tsid-1\tsomeone\t2026-12-12\tthe owner approved the plan in this session\nsession\tsid-1\t2026-12-12\ncard\tT-A3\tsid-1\t2026-12-12\n' > ops/board/approvals/fix.tsv
bash "$KIT" preflight fix 2>&1 | grep -E 'has no yes|nothing in it waits|^preflight:'; echo "rc ${PIPESTATUS[0]}"
