# 7.4.0 no-dead-ends (ops/contracts/no-dead-ends.md §§ 6-8, T-473): `drain: plan` takes every slug of
# the run's approved plan. A card belongs to the run when its plan: is in _plan_set of the run's plan
# (the plan alone when it has no valid record) — for picking, promoting and the foreign note alike. A
# foreign slug, a slug that only shares a prefix, and a slug whose record is unreadable never join.
# § 7: under publish: pr, once the run's set has nothing left but its PR merge (no card in backlog/,
# ready/ or active/, every review/ card sealed in the base and not on the open wave), the oldest other
# approved plan with a backlog card starts — `next --do` writes the run plan, the note prints once.
# § 8: the anchor names CONDUCTOR for a lock whose builder record rows of this session all carry an
# agent id; a row without one, only another session's rows, or no record keeps BUILDER.
# Review round 1: § 7 starts no next plan without a session plan file (a guessed plan goes empty once two
# plans are in flight), nor while a held or set-aside card of the set waits, and `--do` writes the run
# plan only once a card of the next plan was promoted.
# Plus three reads of the same file made strict: a hold is the frontmatter `held:` only, never a Notes
# line; the being-reviewed mark takes a 64-hex tree (a SHA-256 repository) as well as a 40-hex one.
# Hermetic, the handover-route pattern: its own fixture repo, HOME faked, no path or sha in the output.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"; mkdir -p "$FIX/home"
mkrepo() { # mkrepo <dir> [git init flag] — a fixture repo with an empty board and one contract
  ( set -e
    git init -q -b main ${2:-} "$1" 2>/dev/null || { git init -q ${2:-} "$1"; git -C "$1" symbolic-ref HEAD refs/heads/main; }
    cd "$1"
    git config user.email t@t; git config user.name t
    mkdir -p src; echo x > src/a.txt
    git add -A; git commit -qm init
    bash "$KIT" init-board
    printf '# fixture contract\n' > ops/contracts/fix.md
    git add -A; git commit -qm board
  ) >/dev/null 2>&1
}
mkrepo "$FIX/repo"
cd "$FIX/repo"
export CLAUDE_CODE_SESSION_ID=dps-sid
T="$(printf '\t')"
mkdir -p ".polaris/handover/$CLAUDE_CODE_SESSION_ID" ops/board/approvals
printf 'alpha\n' > ".polaris/handover/$CLAUDE_CODE_SESSION_ID/plan"
card() { # card <column> <id> <plan> <wsjf> — an unclaimed card of that plan
  printf -- '---\nid: %s\ntitle: fixture %s\ntype: feature\npoints: 1\nwsjf: %s\nrisk: normal\nowner: null\nbranch: null\nstatus: %s\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/%s.txt\nplan: %s\nverify: []\n---\n' \
    "$2" "$2" "$4" "$1" "$2" "$3" > "ops/board/$1/$2.md"
}
rec() { # rec <slug> <epoch> <source> — a plan record whose line 1 is its approved row
  printf 'approved%s%s%s%s%s%s%sowner%s2026-12-13%sfixture\n' "$T" "$2" "$T" "$3" "$T" "$CLAUDE_CODE_SESSION_ID" "$T" "$T" "$T" > "ops/board/approvals/$1.tsv"
}
nx() { bash "$KIT" next 2>&1; }
rec alpha 1700000000 plan
rec alpha-two 1700000000 plan
rec beta 1700000500 plan
rec gamma 1700000000 hand
printf 'approved%s1700000000%splan%s-%s%s2026-12-13%sbad\n' "$T" "$T" "$T" "$T" "$T" "$T" > ops/board/approvals/delta.tsv
echo "--- § 6 pick: a ready card of another slug of the same approval is built; a foreign one is not"
card ready A-1 alpha-two 1
card ready B-1 beta 9
nx
echo "--- § 6 foreign note: with the sibling gone only the foreign slug is queued"
rm ops/board/ready/A-1.md
nx
rm ops/board/ready/B-1.md
echo "--- § 6 promote: the sibling slug is eligible; another approval, another source, a broken record and a prefix are held"
card backlog A-2 alpha-two 5
card backlog B-2 beta 4
card backlog G-2 gamma 3
card backlog D-2 delta 2
card backlog P-2 alph 1
nx
echo "--- § 6 the run's own record unreadable: the run's plan stands alone, the sibling is held"
cp ops/board/approvals/alpha.tsv "$FIX/alpha.tsv"
printf 'not a record\n' > ops/board/approvals/alpha.tsv
nx | grep -E '^(promote|finish|held|   held: A-2)'
cp "$FIX/alpha.tsv" ops/board/approvals/alpha.tsv
rm -f ops/board/backlog/*-2.md
echo "--- a hold is the frontmatter held: only — a Notes line that begins held: yes is no hold"
mkrev() { # mkrev <id> [frontmatter line] — a normal-risk review/ card with no approved: entry
  printf -- '---\nid: %s\ntitle: fixture %s\ntype: feature\npoints: 1\nwsjf: 1\nrisk: normal\n%sstatus: review\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/%s.txt\nverify: []\n---\n## Notes\nheld: yes was the old note\n' \
    "$1" "$1" "${2:-}" "$1" > "ops/board/review/$1.md"
}
mkrev H-1
nx
mkrev H-1 "held: yes
"
nx
rm -f ops/board/review/H-1.md
echo "--- § 7 publish: direct — the run's set waits for nothing, the next plan never starts here"
PF=".polaris/handover/$CLAUDE_CODE_SESSION_ID/plan"
rec epsilon 1600000000 auto
card review R-1 alpha 1
sed 's/^risk: normal$/risk: high/' ops/board/review/R-1.md > "$FIX/r1" && mv "$FIX/r1" ops/board/review/R-1.md   # waits for the owner, never landable here
card backlog B-3 beta 2
card backlog E-3 epsilon 1
card backlog Z-3 zeta 3
git commit -q --allow-empty -m "feat: fixture [R-1]"
nx | grep -E '^[a-z]|next plan'
echo "--- § 7 publish: pr, R-1 not landed yet: no next plan"
printf 'publish: pr\n' >> ops/CONVENTIONS.md
git reset -q --soft HEAD~1
nx | grep -E '^[a-z]|next plan'
echo "--- § 7 R-1 on the open wave, not sealed: no next plan (two plans never land into one wave)"
git branch -q "integrate/$(date +%F)"
git checkout -q "integrate/$(date +%F)"; git commit -q --allow-empty -m "feat: fixture [R-1]"; git checkout -q main
nx | grep -E '^[a-z]|next plan'
git branch -q -D "integrate/$(date +%F)"
echo "--- § 7 R-1 sealed in the base, only the PR merge left: the oldest other approved plan with a backlog card starts"
git commit -q --allow-empty -m "feat: fixture [R-1]"
nx
echo "run plan after a bare next: $(cat "$PF")"
echo "--- § 7 a card of the set still in ready/: no next plan"
card ready A-3 alpha-two 1
nx | grep -E '^[a-z]|next plan'
rm ops/board/ready/A-3.md
echo "--- § 7 a held card of the set (held: yes, not landed): no next plan"
card review R-2 alpha 1
printf -- '---\nid: R-2\ntitle: fixture R-2\ntype: feature\npoints: 1\nwsjf: 1\nrisk: normal\nheld: yes\nstatus: review\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/R-2.txt\nplan: alpha\nverify: []\n---\n' > ops/board/review/R-2.md
nx | grep -E '^[a-z]|next plan'
echo "--- § 7 a card of the set set aside by review: no next plan"
printf -- '---\nid: R-2\ntitle: fixture R-2\ntype: feature\npoints: 1\nwsjf: 1\nrisk: high\nheld: yes\nstatus: review\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/R-2.txt\napproved:\n  - merge — owner, 2026-12-12: fixture\nplan: alpha\nverify: []\n---\n' > ops/board/review/R-2.md
git branch -q feat/R-2
mkdir -p ops/board/reviews
printf 'round%s1%s100%s%s%s-%srev@h%ss1%sset-aside\nfinding%sR1-1%s1%smedium%ssrc/R-2.txt:1%sa bug\n' "$T" "$T" "$T" "$(git rev-parse 'refs/heads/feat/R-2^{tree}')" "$T" "$T" "$T" "$T" "$T" "$T" "$T" "$T" "$T" "$T" > ops/board/reviews/R-2.tsv
nx | grep -E '^[a-z]|next plan'
rm -f ops/board/review/R-2.md ops/board/reviews/R-2.tsv
echo "--- § 7 every card of the next plan held by the gate: no next plan, no run-plan write"
sed 's#^contract: .*#contract: ops/contracts/missing.md#' ops/board/backlog/E-3.md > "$FIX/e3" && cp ops/board/backlog/E-3.md "$FIX/e3.keep" && mv "$FIX/e3" ops/board/backlog/E-3.md
bash "$KIT" next --do 2>&1 | grep -E '^[a-z]|next plan|promoted:|nothing to promote|held: E-3'
echo "run plan: $(cat "$PF")"
mv "$FIX/e3.keep" ops/board/backlog/E-3.md
echo "--- § 7 next --do: the run-plan write, the note once, the next plan's card promoted"
bash "$KIT" next --do 2>&1 | grep -E '^[a-z]|next plan|promoted:'
echo "run plan after next --do: $(cat "$PF")"
rm -f ops/board/ready/E-3.md ops/board/backlog/*-3.md ops/board/review/R-1.md ops/board/approvals/epsilon.tsv
printf 'alpha\n' > "$PF"
echo "--- § 8 the anchor: a lock whose builder record rows of this session all carry an agent id names CONDUCTOR"
L="$(git rev-parse --git-common-dir)/polaris-locks"
card active C-1 alpha 1
mkdir -p "$L/C-1" .polaris/agents
printf '%s\nsomeone\nC-1\n%s\n-\n%s\n' "$(date +%s)" "$CLAUDE_CODE_SESSION_ID" "$FIX/elsewhere" > "$L/C-1/meta"
role() { bash "$KIT" next --brief 2>&1 | grep -E '^(role:|task:|run )'; }
printf 'claim\t%s\tag1\tgeneral-purpose\t100\npack\t%s\tag1\tgeneral-purpose\t110\nclaim\tother-sid\t-\t-\t120\n' "$CLAUDE_CODE_SESSION_ID" "$CLAUDE_CODE_SESSION_ID" > .polaris/agents/C-1.tsv
role
echo "--- § 8 one row of this session with no agent id: BUILDER"
printf 'verify\t%s\t-\t-\t130\n' "$CLAUDE_CODE_SESSION_ID" >> .polaris/agents/C-1.tsv
role | sed -n 1p
echo "--- § 8 only another session's rows: BUILDER"
printf 'claim\tother-sid\tag2\tgeneral-purpose\t100\n' > .polaris/agents/C-1.tsv
role | sed -n 1p
echo "--- § 8 no builder record: BUILDER"
rm -f .polaris/agents/C-1.tsv
role | sed -n 1p
rm -rf "$L/C-1" ops/board/active/C-1.md
echo "--- § 7 no session id: the run's plan is only a guess from the cards in flight, so no next plan starts"
mkrepo "$FIX/nosid"
( cd "$FIX/nosid"
  printf 'publish: pr\n' >> ops/CONVENTIONS.md
  mkdir -p ops/board/approvals
  rec alpha 1700000000 plan; rec beta 1700000500 plan   # valid records: they name the approving session
  unset CLAUDE_CODE_SESSION_ID
  card review A-1 alpha 1
  sed 's/^risk: normal$/risk: high/' ops/board/review/A-1.md > ../a1 && mv ../a1 ops/board/review/A-1.md
  git commit -q --allow-empty -m "feat: fixture [A-1]"
  card backlog B-1 beta 2
  card backlog C-1 gamma 1
  for n in 1 2; do echo "next --do #$n"; bash "$KIT" next --do 2>&1 | grep -E 'next plan|promoted:|nothing to promote|held: [BC]-1'; done
)
echo "--- the being-reviewed mark takes a 64-hex tree: a SHA-256 repository waits, never names the card again"
mkrepo "$FIX/s256" --object-format=sha256
cd "$FIX/s256"
printf -- '---\nid: T-S1\ntitle: fixture T-S1\ntype: feature\npoints: 1\nwsjf: 1\nrisk: high\nstatus: review\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/T-S1.txt\napproved:\n  - merge — owner, 2026-12-12: fixture\nverify: []\n---\n## Notes\n' > ops/board/review/T-S1.md
git branch feat/T-S1
TS="$(git rev-parse 'refs/heads/feat/T-S1^{tree}')"
echo "tree length: ${#TS}"
nx | sed -n 1p
mkdir -p .polaris/reviewing
printf '%s\t%s\n' "$(date +%s)" "$TS" > .polaris/reviewing/T-S1
nx
printf '%s\t%s\n' "$(date +%s)" "$(printf '%s' "$TS" | cut -c1-63)" > .polaris/reviewing/T-S1
nx | sed -n 1p
cd "$FIX/repo"
unset CLAUDE_CODE_SESSION_ID
