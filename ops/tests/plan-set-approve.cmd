# plan-set-approve — 7.4.0 no-dead-ends (ops/contracts/no-dead-ends.md § 5, § 6, § 16, § 18; T-472).
# Pinned, in order:
#   1. § 6: approve --plan <slug> acts only on cards of plan: <slug>. A slug in _plan_set of the run's plan
#      joins it (its line, the run's plan stays, the run plan's record is not touched); a slug of another
#      approval, and a slug of a set whose shared source is `hand` (two hand yeses in one second are two
#      decisions, never one plan), become the run's plan with today's line. A held card and an uncovered
#      card of the run's plan stay in review/; only the newly covered card of <slug> becomes landable.
#   2. § 5: grant takes a ready card (it stays in ready/), the card itself is never its own overlap, and an
#      overlap with another ready, active or review card refuses and writes nothing; any other column
#      prints § 5's line.
#   3. § 16: note --plan <slug> -m files a note-only card in done/ through new, with new's line (title =
#      the fact cut to 100 characters, ## Why = the whole fact); refusals write nothing; never on feat/*.
#   4. § 18: the source kit's help lines (bg wait 540, the new usages, grant says ready or claimed).
#   5. review of tonight: outside the kit's own project, an old-words phrase that holds `negative control:`
#      never reaches the card's Notes — a fixed marker stands in its place; other phrases are written.
# HERMETIC, the builder-cmds pattern: a throwaway repo, its own board, the source CLI run from inside it,
# HOME faked; no sha, date, path or time is printed.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake" CLAUDE_CONFIG_DIR="$FIX/home/.claude"
unset CLAUDECODE POLARIS_LAUNCHER POLARIS_LAZY POLARIS_ROOT POLARIS_HOME POLARIS_INT_TOKEN POLARIS_MARK_FRESH_S
mkdir -p "$HOME/.claude"
( set -e
  git init -q -b main "$FIX/repo" 2>/dev/null || { git init -q "$FIX/repo"; git -C "$FIX/repo" symbolic-ref HEAD refs/heads/main; }
  cd "$FIX/repo"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src lib
  printf 'say "negative control: the old check words here"\n' > src/nc.sh
  printf 'say "negative control: the old check words here"\n' > src/o1.sh
  printf 'say "an ordinary phrase that stays behind"\n' > src/ord.sh
  printf 'say "an ordinary phrase that stays behind"\n' > src/o2.sh
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf '# fixture contract\n' > ops/contracts/fix.md
  printf '# SPRINT 1 — fixture\n' > ops/SPRINT.md
  printf 'landing: integrator\n' > ops/CONVENTIONS.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$FIX/repo"
export CLAUDE_CODE_SESSION_ID=psa-sid
T="$(printf '\t')"
PD=".polaris/handover/$CLAUDE_CODE_SESSION_ID"
mkdir -p "$PD" ops/board/approvals
mk() { # mk <column> <id> <plan> <risk> <owned path> [frontmatter line]
  printf -- '---\nid: %s\ntitle: fixture %s\ntype: feature\npoints: 1\nwsjf: 5\nrisk: %s\nplan: %s\n%sowner: null\nbranch: null\nstatus: %s\ncontract: ops/contracts/fix.md\napproved: []\nfiles_owned:\n  - %s\nverify:\n  - echo ok\n---\n## Notes\n' \
    "$2" "$2" "$4" "$3" "${6:-}" "$1" "$5" > "ops/board/$1/$2.md"
}
rec() { # rec <slug> <epoch> <source> — a plan record whose line 1 is its approved row
  printf 'approved%s%s%s%s%s-%sowner%s2026-12-13%sfixture\n' "$T" "$2" "$T" "$3" "$T" "$T" "$T" "$T" > "ops/board/approvals/$1.tsv"
}
bc() { git rev-list --count refs/heads/polaris/board 2>/dev/null || echo 0; }
sum() { cksum < "ops/board/approvals/$1.tsv" | tr -d ' \t'; }
col() { f="$(ls ops/board/*/"$1".md 2>/dev/null | head -1)"; f="${f%/*}"; echo "${f##*/}"; }
AP() { bash "$KIT" approve --plan "$1" -m "the owner said yes" 2>&1 | grep -E '^(✅|   this run|   [a-z].* joins|approved — |⛔)'; }

echo '--- 1. approve --plan: a slug of the same approved plan joins; another slug switches; other slugs untouched'
rec alpha 1700000000 plan; rec alpha-two 1700000000 plan; rec beta 1700000500 plan
printf 'alpha\n' > "$PD/plan"
mk review T-H1 alpha high src/h1.txt 'held: yes\n'
mk review T-U1 alpha high src/u1.txt
mk review T-A2 alpha-two high src/a2.txt
mk backlog T-A3 alpha-two normal src/a3.txt
mk backlog T-B1 beta normal src/b1.txt
a0="$(sum alpha)"
AP alpha-two
printf 'run plan: %s · alpha record untouched: %s\n' "$(cat "$PD/plan")" "$([ "$(sum alpha)" = "$a0" ] && echo yes || echo NO)"
printf 'alpha-two rows: %s\n' "$(cut -f1,2 ops/board/approvals/alpha-two.tsv | sed 1d | tr '\t\n' ': ')"
printf 'T-H1: %s %s · T-U1: %s · T-A2: %s\n' "$(col T-H1)" "$(grep -c '^held: yes' ops/board/review/T-H1.md)" "$(col T-U1)" "$(col T-A2)"
printf 'yes lines: T-A2 %s · T-H1 %s · T-U1 %s\n' "$(grep -c '^- yes recorded' ops/board/review/T-A2.md)" "$(grep -c '^- yes recorded' ops/board/review/T-H1.md)" "$(grep -c '^- yes recorded' ops/board/review/T-U1.md)"
echo 'again (idempotent) — still joins, nothing landed twice:'
AP alpha-two
AP beta
printf 'run plan: %s · alpha record untouched: %s\n' "$(cat "$PD/plan")" "$([ "$(sum alpha)" = "$a0" ] && echo yes || echo NO)"
echo 'a set of two hand yeses in one second never joins:'
rec gamma 1700000900 hand; rec gamma-two 1700000900 hand
mk backlog T-G2 gamma-two normal src/g2.txt
printf 'gamma\n' > "$PD/plan"
AP gamma-two
printf 'run plan: %s\n' "$(cat "$PD/plan")"
echo 'the run plan with no valid record: the slug becomes the run plan:'
printf 'nothing-on-record\n' > "$PD/plan"
AP alpha-two
printf 'run plan: %s\n' "$(cat "$PD/plan")"
rm -f ops/board/review/*.md ops/board/backlog/*.md

echo '--- 2. grant takes a ready card; disjointness with ready, active and review cards, the card itself excluded'
mk ready T-R1 p normal lib/r1.txt
mk ready T-R2 p normal src/r2/
mk active T-R3 p normal src/r3.txt
mk review T-R4 p normal src/r4.txt
mk backlog T-R5 p normal src/r5.txt
git add -A >/dev/null 2>&1; git commit -qm cards >/dev/null 2>&1
n0="$(bc)"
bash "$KIT" grant T-R1 lib/ -m "the whole folder" 2>&1 | grep -E '^(✅|⛔)'
printf 'T-R1: %s · owns: %s · note: %s\n' "$(col T-R1)" "$(awk '/^files_owned:/{f=1;next} f&&/^  - /{printf "%s ", $2; next} f{f=0}' ops/board/ready/T-R1.md)" "$(grep '^- grant: ' ops/board/ready/T-R1.md)"
printf 'board commits added: %s\n' "$(( $(bc) - n0 ))"
n0="$(bc)"; s0="$(cksum < ops/board/ready/T-R1.md)"
for p in src/r2/x.txt src/r3.txt src/r4.txt; do bash "$KIT" grant T-R1 "$p" -m why 2>&1 | grep -E '^⛔'; done
bash "$KIT" grant T-R5 src/free.txt -m why 2>&1 | grep -E '^⛔'
bash "$KIT" grant T-R9 src/free.txt -m why 2>&1 | grep -E '^⛔'
printf 'after five refusals — board commits added: %s · T-R1 unchanged: %s\n' "$(( $(bc) - n0 ))" "$([ "$(cksum < ops/board/ready/T-R1.md)" = "$s0" ] && echo yes || echo NO)"
rm -f ops/board/ready/*.md ops/board/active/*.md ops/board/review/*.md ops/board/backlog/*.md

echo '--- 3. note --plan files a note card through new; refusals write nothing'
LONG='a plan fact: the second wave waits for the first one to merge, and this sentence runs well past one hundred characters on purpose'
bash "$KIT" note --plan alpha -m "$LONG" 2>&1 | grep -E '^(T-|⛔)'
f="$(ls ops/board/done/*.md | tail -1)"
printf 'file: %s · type: %s · plan: %s\n' "${f#ops/board/}" "$(sed -n 's/^type: //p' "$f")" "$(sed -n 's/^plan: //p' "$f")"
t="$(sed -n 's/^title: //p' "$f")"; printf 'title (%s chars): %s\n' "${#t}" "$t"
printf 'why is the whole fact: %s\n' "$(awk '/^## Why/{getline; print; exit}' "$f" | grep -qxF -- "$LONG" && echo yes || echo NO)"
printf 'claimable: %s\n' "$(bash "$KIT" claim "$(basename "$f" .md)" >/dev/null 2>&1 && echo YES || echo no)"
n0="$(bc)"
bash "$KIT" note --plan alpha 2>&1 | grep -E '^⛔'
bash "$KIT" note --plan 'no such slug!' -m "a fact" 2>&1 | grep -E '^⛔'
bash "$KIT" note --plan alpha -m "$(printf 'two\nlines')" 2>&1 | grep -E '^⛔'
git checkout -q -b feat/T-NN
bash "$KIT" note --plan alpha -m "a fact" 2>&1 | grep -E '^⛔'
git checkout -q main
printf 'after four refusals — board commits added: %s\n' "$(( $(bc) - n0 ))"
bash "$KIT" note T-404 -m "a line" 2>&1 | grep -E '^⛔'

echo '--- 4. help: bg wait 540, the new usages, grant says ready or claimed'
bash "$KIT" help 2>&1 | grep -E 'default 540|^  grant |ready or CLAIMED|^  note --plan|^  seal --undo|^  finish \[--plan|^  surfaces --remove|same approved plan as the|default 300'

echo '--- 5. old words left outside the kit: a negative-control phrase never reaches Notes'
mk ready T-W1 pw normal src/nc.sh
printf -- '  - src/ord.sh\n' > "$FIX/own"
awk -v add="$(cat "$FIX/own")" '{ print } /^  - src\/nc.sh$/ { print add }' ops/board/ready/T-W1.md > "$FIX/w1" && cp "$FIX/w1" ops/board/ready/T-W1.md
git add -A >/dev/null 2>&1; git commit -qm card >/dev/null 2>&1
bash "$KIT" claim T-W1 >/dev/null 2>&1
( cd .polaris/wt/T-W1 && printf 'say "a new check"\n' > src/nc.sh && printf 'say "a new plain line"\n' > src/ord.sh && git commit -qam work ) >/dev/null 2>&1
( cd .polaris/wt/T-W1 && bash "$KIT" handoff T-W1 2>&1; echo "rc $?" ) | grep -E '^(⚠ handoff|   src/|rc )'
printf 'column: %s\n' "$(col T-W1)"
grep -E '^- old words left: ' ops/board/review/T-W1.md
printf 'Notes lines holding negative control: %s\n' "$(grep -c 'negative control:' ops/board/review/T-W1.md)"
