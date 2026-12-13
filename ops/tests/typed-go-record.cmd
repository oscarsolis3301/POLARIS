# typed-go-record — one-decision § 3 (T-491 step 3): the owner's typed go on an open plan decision writes
# the plan record exactly as a plan-mode approval's first `new` does, with the source word `typed`:
# the approved row (<DID>: <words>), a session row, a card row for every card of the plan on the board
# now (the slug matched exactly, never by prefix), and the plan's release steps approved. The readers
# take `typed` as `plan`: preflight counts the cards covered, and a card filed later in this session gets
# its card row. A held card stays held. A second go on a plan with a record writes no plan row;
# `autonomy: standard` refuses before anything is written; a record whose line 1 is no approved row is
# never appended to.
#
# SYNTHETIC transcripts built from the contract's field shapes; no real transcript is read. HERMETIC: a
# throwaway repo, fake HOME/USERPROFILE, no remote. Ids print as D-<n>-rrrr; epochs, dates, actor masked.
unset CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT POLARIS_HOME CLAUDE_CONFIG_DIR POLARIS_TRANSCRIPT_TAIL
unset CLAUDECODE POLARIS_LAUNCHER POLARIS_LAZY POLARIS_ROOT
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'cd /; rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home" "$FIX/proj" "$FIX/drafts"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_HEAVY_DIR="$FIX/heavy"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf '# fixture contract\n' > ops/contracts/fix.md
  printf '# Sprint 1 — fixture\n' > ops/SPRINT.md
  git add -A; git commit -qm board
  printf 'base: main\nautonomy: trusted\n' > ops/CONVENTIONS.md
) >/dev/null 2>&1
cd "$R"
export CLAUDE_CODE_SESSION_ID=tg-sid
D="ops/board/decisions"
T="$FIX/proj/tg-sid.jsonl"
PD="$HOME/.claude/polaris/model-state"; mkdir -p "$PD"; printf '%s\n' "$T" > "$PD/tg-sid.transcript"
mask() { sed -E -e 's/D-([0-9]+)-[a-z2-7]{4}/D-\1-rrrr/g' -e 's/[0-9]{9,}/<epoch>/g' -e 's/20[0-8][0-9]-[0-9]{2}-[0-9]{2}/<date>/g'; }
mk() { # mk <column> <id> <plan> [held]
  printf -- '---\nid: %s\ntitle: fixture %s\ntype: feature\nplan: %s\npoints: 1\nwsjf: 5\nrisk: high\nowner: null\nbranch: null\nstatus: %s\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/%s.txt\nneeds: []\n%sapproved:\nverify: []\n---\n## Notes\n' \
    "$2" "$2" "$3" "$1" "$2" "${4:+held: yes
}" > "ops/board/$1/$2.md"
}
hu() { printf '{"parentUuid":"%s","isSidechain":false,"type":"user","message":{"role":"user","content":"%s"},"uuid":"%s","timestamp":"2099-01-01T00:00:%02d.000Z","origin":{"kind":"human"}}\n' "$2" "$4" "$1" "$3"; }
as() { printf '{"parentUuid":"%s","isSidechain":false,"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"%s"}]},"uuid":"%s","timestamp":"2099-01-01T00:00:%02d.000Z"}\n' "$2" "$4" "$1" "$3"; }
rl() { printf '{"parentUuid":"%s","isSidechain":false,"type":"user","message":{"role":"user","content":"%s"},"uuid":"%s","timestamp":"2099-01-01T00:00:%02d.000Z","origin":{"kind":"peer","from":"bridge:session_01ABCdef"}}\n' "$2" "$4" "$1" "$3"; }
jesc() { sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' | awk '{ printf "%s%s", (NR > 1 ? "\\n" : ""), $0 }'; }
openp() { bash "$KIT" defer --ask --plan "$1" -m "Approve plan $1?" > "$FIX/gate" 2>&1; sed -n 's/^asked: \(D-[0-9]*-[a-z2-7]*\) .*/\1/p' "$FIX/gate"; }
says() { { as a1 - 1 "Here is the plan.\\n\\n$(jesc < "$FIX/gate")"; hu h1 a1 2 "$1"; } > "$T"; }
ANS() { bash "$KIT" defer --answer "$@" 2>&1 | mask; printf 'rc %s\n' "${PIPESTATUS[0]}"; }
REC() { local f="ops/board/approvals/$1.tsv"
  [ -f "$f" ] || { echo "record $1: none"; return 0; }
  echo "record $1:"; awk -F'\t' -v OFS='|' '$1 == "approved" { $5 = "WHO" } { $1 = $1; print "  " $0 }' "$f" | mask; }

mk ready T-1 walk
mk review T-2 walk held
mk done T-3 walk
mk ready T-4 walkx
bash "$KIT" step add walk --kind content -m "post the release note" >/dev/null 2>&1

echo '== a relayed go writes no record =='
P1="$(openp walk)"
{ as a1 - 1 "$(jesc < "$FIX/gate")"; rl r1 a1 2 "POLARIS decision $P1 for plan walk: go"; } > "$T"
ANS "$P1"
REC walk

echo '== autonomy: standard: the typed go is refused before anything is written =='
printf 'base: main\nautonomy: standard\n' > ops/CONVENTIONS.md
says go
ANS "$P1"
REC walk
grep -c '^answer' "$D/$P1.tsv"
echo '-- hold is still recorded under standard (it grants nothing): shown on a second decision below'
printf 'base: main\nautonomy: trusted\n' > ops/CONVENTIONS.md

echo '== the owner'"'"'s go: the record with source typed, session and card rows (walk only, not walkx), the step approved =='
ANS "$P1"
REC walk
printf 'step state: %s\n' "$(cut -f5 ops/board/steps/walk.tsv | sed 's/:.*//')"
printf 'board commit: %s\n' "$(git log -1 --format=%s polaris/board | mask)"
printf 'committed record: %s\n' "$(git show polaris/board:ops/board/approvals/walk.tsv 2>/dev/null | head -1 | cut -f1,3,4)"
echo '-- the held card stays held and in review/'
printf 'T-2: %s, %s\n' "$(ls ops/board/review/T-2.md 2>/dev/null)" "$(grep '^held:' ops/board/review/T-2.md)"
echo '-- the readers take typed as plan: preflight counts the cards covered'
bash "$KIT" preflight walk 2>&1 | grep -E 'plan walk|has no yes'
echo '-- a card filed later in this session gets its card row'
printf -- '---\ntitle: later card\nplan: walk\npoints: 1\nrisk: high\nfiles_owned:\n  - src/later.txt\ndepends_on: []\ncontract: ops/contracts/fix.md\nverify: []\n---\n## Why\nfixture\n' > "$FIX/drafts/later.md"
bash "$KIT" new "$FIX/drafts/later.md" >/dev/null 2>&1; echo "new rc $?"
REC walk | tail -1

echo '== a second go on a plan that has a record: the decision closes, no plan row is written =='
cks() { cksum < ops/board/approvals/walk.tsv | tr -d ' \t'; }
B="$(cks)"
P2="$(openp walk)"
says "GO"
ANS "$P2"
printf 'record unchanged: %s\n' "$([ "$(cks)" = "$B" ] && echo yes || echo no)"
grep '^answer' "$D/$P2.tsv" | cut -f3,4 | tr '\t' '|'

echo '== hold under autonomy: standard: recorded, nothing approved =='
printf 'base: main\nautonomy: standard\n' > ops/CONVENTIONS.md
mk ready T-5 calm
P3="$(openp calm)"
says "POLARIS decision $P3 for plan calm: hold"
ANS "$P3"
REC calm
printf 'base: main\nautonomy: trusted\n' > ops/CONVENTIONS.md

echo '== a record whose line 1 is no approved row: refused, never appended to, the decision stays open =='
mk ready T-6 odd
mkdir -p ops/board/approvals; printf 'approved\tnot-an-epoch\tplan\ttg-sid\tWHO\t2026-01-01\twords\n' > ops/board/approvals/odd.tsv
P4="$(openp odd)"
says go
ANS "$P4"
printf 'odd record lines: %s\n' "$(wc -l < ops/board/approvals/odd.tsv | tr -d ' ')"
printf 'answer rows (0 = still open): %s\n' "$(grep -c '^answer' "$D/$P4.tsv" | tr -d ' ')"
