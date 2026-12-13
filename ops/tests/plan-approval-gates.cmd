# ONE YES, the callers (ops/contracts/one-yes.md section 2): `next` and `land --express` ask the SAME
# predicate, plan_covers, that self_land asks. A plan-approved risk: high task is landable and passes
# the express gate; the same task unapproved is the human lane and express refuses; autonomy: standard
# refuses even with the approval. HERMETIC: a throwaway repo built with mktemp -d; the live board is
# never touched. Express is proved to have PASSED the gate by `express: off` speaking next (the knob
# is checked right after plan_covers), so nothing is ever landed.
# 7.4.0 approve-once: the plan's yes now reaches T-1 through the plan record (approve-once.md § 1,
# § 3), written here by hand from the contract's format, instead of `approve --plan` stamping an
# approved: entry on the card; T-1 carries no entry. The stamped hand entry (T-2) still covers.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  git add -A; git commit -qm board
  printf '# fixture contract\n' > ops/contracts/fix.md
  mk() { # mk <id> <risk> <plan>
    printf -- '---\nid: %s\ntitle: fixture\ntype: feature\npoints: 1\nwsjf: 5\nrisk: %s\nplan: %s\nowner: null\nbranch: null\nstatus: review\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/%s.txt\napproved: []\nverify: []\n---\n' "$1" "$2" "$3" "$1" > "ops/board/review/$1.md"
  }
  mk T-1 high p
  printf 'autonomy: trusted\nexpress: off\n' > ops/CONVENTIONS.md
) >/dev/null 2>&1
cd "$R"
export CLAUDE_CODE_SESSION_ID=gates-sid
nx() { bash "$KIT" next 2>&1 | sed -n '1,3p'; }
ex() { bash "$KIT" land --express "${1:-T-1}" 2>&1 | sed 's/^[^a-z]*//' | sed -n 1p | sed 's/ — .*//'; }
echo "== unapproved: human lane, express refuses"
nx
ex
echo "== the plan record of p lists T-1"
mkdir -p ops/board/approvals
printf 'approved\t1765500000\thand\t-\towner\t2026-12-12\tthe plan, approved\ncard\tT-1\t-\t2026-12-12\n' > ops/board/approvals/p.tsv
echo "== approved: landable, express passes the gate (the knob speaks next)"
nx
ex
echo "== autonomy: standard refuses even with the approval"
printf 'autonomy: standard\nexpress: off\n' > ops/CONVENTIONS.md
nx
ex
echo "== a hand approved: merge on a risk: high card is landable too (never-stall 17.1)"
printf 'autonomy: trusted
express: off
' > ops/CONVENTIONS.md
rm -f ops/board/review/T-1.md
printf -- '---
id: T-2
title: fixture
type: feature
points: 1
wsjf: 5
risk: high
owner: null
branch: null
status: review
contract: ops/contracts/fix.md
files_owned:
  - src/T-2.txt
approved:
  - merge — owner, 2026-12-01: land it
verify: []
---
' > ops/board/review/T-2.md
nx
ex T-2
