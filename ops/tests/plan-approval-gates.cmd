# ONE YES, the callers (ops/contracts/one-yes.md section 2): `next` and `land --express` ask the SAME
# predicate, plan_covers, that self_land asks. A plan-approved risk: high task is landable and passes
# the express gate; the same task unapproved is the human lane and express refuses; autonomy: standard
# refuses even with the approval. HERMETIC: a throwaway repo built with mktemp -d; the live board is
# never touched. Express is proved to have PASSED the gate by `express: off` speaking next (the knob
# is checked right after plan_covers), so nothing is ever landed.
# 7.4.0 approve-once: the plan's yes now reaches T-1 through the plan record (approve-once.md § 1,
# § 3), written here by hand from the contract's format, instead of `approve --plan` stamping an
# approved: entry on the card; T-1 carries no entry. The stamped hand entry (T-2) still covers.
# 7.4.0 review-gate (T-445): a risk: high card is landable only past its review (review-gate.md § 4, § 5.1),
# so T-1 and T-2 get a real feat branch and a clean review recorded through `audit <ID> --review` before
# `next` is asked; a new case pins the approved-but-unreviewed card: `next` names `review T-1`, and
# `land --express` (express on) refuses it with `land refused: T-1` — the review gate after the knob.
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
  git checkout -q -b feat/T-1; echo one > src/T-1.txt; git add src/T-1.txt; git commit -qm "T-1 work"; git checkout -q main
  printf 'autonomy: trusted\nexpress: off\n' > ops/CONVENTIONS.md
) >/dev/null 2>&1
cd "$R"
export CLAUDE_CODE_SESSION_ID=gates-sid
nx() { bash "$KIT" next 2>&1 | sed -n '1,3p'; }
ex() { bash "$KIT" land --express "${1:-T-1}" 2>&1 | sed 's/^[^a-z]*//' | sed -n 1p | sed 's/ — .*//'; }
review() { # review <ID> — a reviewer reads the card from the primary and records one clean round
  bash "$KIT" audit "$1" --review --tree "$(bash "$KIT" audit "$1" --review --show 2>/dev/null | sed -n 's/^tree-id: //p')" --clean >/dev/null 2>&1
  echo "review $1: rc=$?"
}
echo "== unapproved: human lane, express refuses"
nx
ex
echo "== the plan record of p lists T-1"
mkdir -p ops/board/approvals
printf 'approved\t1765500000\thand\t-\towner\t2026-12-12\tthe plan, approved\ncard\tT-1\t-\t2026-12-12\n' > ops/board/approvals/p.tsv
echo "== approved but not yet reviewed: it waits for its reviewer, and express (on) refuses it"
nx
printf 'autonomy: trusted\nexpress: auto\n' > ops/CONVENTIONS.md
ex
printf 'autonomy: trusted\nexpress: off\n' > ops/CONVENTIONS.md
review T-1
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
git checkout -q -b feat/T-2; echo two > src/T-2.txt; git add src/T-2.txt; git commit -qm "T-2 work"; git checkout -q main
review T-2
nx
ex T-2
