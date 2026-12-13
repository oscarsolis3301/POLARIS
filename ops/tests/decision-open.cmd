# decision-open — one-decision § 1 and § 1.1 (T-491 step 1): a question the run cannot settle becomes a
# board file ops/board/decisions/D-<n>-<r>.tsv, committed on the board ref. `defer --ask … --option` opens a
# choice, `--plan <slug>` (no --option) a plan decision whose covers rows are _covers_list's lines, and
# `--reopen` moves an open decision into a new session. Usage errors, feat/* and no session write nothing;
# plain `defer --ask -m` keeps its deferred.tsv line. The random part of each id prints as `rrrr`.
#
# HERMETIC: a throwaway repo with its own board and no remote, HOME/USERPROFILE faked. No sha, time,
# path or pid is printed; epochs and ISO times print as their shapes.
unset CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT POLARIS_HOME CLAUDE_CONFIG_DIR
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'cd /; rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_HEAVY_DIR="$FIX/heavy"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/a.txt; echo y > src/b.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\n' > ops/CONVENTIONS.md
  printf '# fixture contract\n' > ops/contracts/fix.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
D="ops/board/decisions"
mk() { # mk <column> <id> <risk> <owned path> [needs]
  printf -- '---\nid: %s\ntitle: fixture %s\ntype: feature\nplan: walk\npoints: 1\nwsjf: 5\nrisk: %s\nowner: null\nbranch: null\nstatus: %s\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - %s\nneeds: [%s]\napproved:\nverify: []\n---\n## Notes\n' \
    "$2" "$2" "$3" "$1" "$4" "${5:-}" > "ops/board/$1/$2.md"
}
mask() { sed -E -e 's/D-([0-9]+)-[a-z2-7]{4}/D-\1-rrrr/g' -e 's/[0-9]{9,}/<epoch>/g' \
  -e 's/[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z/<iso>/g' -e 's/[0-9]{4}-[0-9]{2}-[0-9]{2}/<date>/g'; }
A() { bash "$KIT" defer "$@" 2>&1 | mask; printf 'rc %s\n' "${PIPESTATUS[0]}"; }
files() { printf 'decision files: %s\n' "$(ls "$D" 2>/dev/null | grep -c '\.tsv$' | tr -d ' ')"; }
show() { for f in "$D"/D-*.tsv; do [ -f "$f" ] || continue; printf -- '-- %s\n' "${f##*/}" | mask; tr '\t' '|' < "$f" | mask; done; }

echo '== no session id: refused, nothing written =='
A --ask -m "which colour?" --option red=Red --option blue=Blue
files
export CLAUDE_CODE_SESSION_ID=do-sid

echo '== usage errors: one option, six options, a bad key, a duplicate key, no question, drafts on a choice, a bad slug =='
A --ask -m "which colour?" --option red=Red
A --ask -m "q" --option a=1 --option b=2 --option c=3 --option d=4 --option e=5 --option f=6
A --ask -m "q" --option Red=1 --option blue=2
A --ask -m "q" --option red=1 --option red=2
A --ask -m "q" --option red= --option blue=2
A --ask --option red=1 --option blue=2
A --ask -m "q" --option red=1 --option blue=2 draft.md
A --ask -m "q" --plan 'bad slug'
A -m "q" --option red=1 --option blue=2
files

echo '== a choice: the decision file, the exact line, one board commit =='
A --ask -m "which colour for the header?" --option red="Red, as drafted" --option blue=Blue --option green=Green
show
printf 'board commit: %s\n' "$(git log -1 --format=%s polaris/board | mask)"
printf 'evt: %s\n' "$(tail -1 ops/board/EVENTS.ndjson | sed -E 's/.*"ev":"([^"]*)","id":"([^"]*)".*/\1 \2/' | mask)"

echo '== a risk question is marked risk: yes at opening; --plan with options is still a choice =='
A --ask -m "Merge the schema change now?" --option yes="merge it" --option no="leave it" --plan walk
sed -n 1p "$D"/D-2-*.tsv | cut -f4,5,7 | tr '\t' '|'
echo '-- the § 5 pattern as amended (one-decision-amend-T-486.md § 1), judged on the question and every option'
bash "$KIT" defer --ask -m "Should I drop the old table?" --option yes=y --option no=n >/dev/null 2>&1
bash "$KIT" defer --ask -m "Which product name do we show?" --option a=A --option b=B >/dev/null 2>&1
bash "$KIT" defer --ask -m "Which way for the header?" --option keep="keep it" --option now="ship it now" >/dev/null 2>&1
for f in "$D"/D-3-*.tsv "$D"/D-4-*.tsv "$D"/D-5-*.tsv; do printf '%s | risk %s\n' "$(sed -n 1p "$f" | cut -f8)" "$(sed -n 1p "$f" | cut -f7)"; done
rm -f "$D"/D-3-*.tsv "$D"/D-4-*.tsv "$D"/D-5-*.tsv

echo '== a plan decision: options go and hold, covers from the cards of the plan and a draft named =='
mk ready T-W1 high src/a.txt
mk backlog T-W2 normal src/b.txt schema
printf -- '---\nid: null\ntitle: drafted card\nplan: walk\nrisk: high\nfiles_owned:\n  - src/c.txt\n---\n' > "$FIX/draft.md"
A --ask --plan walk -m "Approve plan walk?" "$FIX/draft.md"
show | sed -n '/D-3-/,$p'
echo '== a plan with nothing in it: the single nothing-beyond line =='
A --ask --plan empty -m "Approve plan empty?"
grep '^covers' "$D"/D-4-*.tsv | tr '\t' '|'

echo '== feat/* refuses, nothing written =='
git checkout -q -b feat/T-9
A --ask -m "q" --option red=1 --option blue=2
git checkout -q main
files

echo '== --reopen from a new session: a new id, the old one closed as superseded =='
OLD="$(ls "$D" | grep '^D-3-' | sed 's/\.tsv$//')"
export CLAUDE_CODE_SESSION_ID=do-sid-2
A --ask --reopen "$OLD"
grep '^answer' "$D/$OLD.tsv" | tr '\t' '|' | mask
sed -n 1p "$D"/D-5-*.tsv | cut -f4,5,6,7,8 | tr '\t' '|'
grep -c '^option' "$D"/D-5-*.tsv
echo '== --reopen of a closed or unknown decision: refused =='
A --ask --reopen "$OLD"
A --ask --reopen D-99-aaaa
A --ask --reopen D-1-x
A --ask --reopen "$OLD" -m "extra"

echo '== malformed decision files are no decision (scanned as nothing) =='
printf 'open\t1\tnot-a-time\tchoice\t-\tdo-sid\tno\tq\noption\ta\t1\noption\tb\t2\n' > "$D/D-20-aaaa.tsv"
printf 'open\t1\t2026-01-01T00:00:00Z\tchoice\t-\tdo-sid\tno\tq\noption\ta\t1\n' > "$D/D-21-aaaa.tsv"
printf 'open\t1\t2026-01-01T00:00:00Z\tplan\twalk\tdo-sid\tno\tq\noption\tgo\t1\noption\tyes\t2\n' > "$D/D-22-aaaa.tsv"
printf 'open\t1\t2026-01-01T00:00:00Z\tchoice\t-\tdo-sid\tno\tq\noption\ta\t1\noption\tb\t2\nanswer\t1\ta\towner\t-\t2026-01-01\tw\nanswer\t1\tb\towner\t-\t2026-01-01\tw\n' > "$D/D-23-aaaa.tsv"
printf 'open\t1\t2026-01-01T00:00:00Z\tchoice\t-\tdo-sid\tno\tq\noption\ta\t1\noption\tb\t2\nstray\n' > "$D/D-24-aaaa.tsv"
printf 'open\t1\t2026-01-01T00:00:00Z\tchoice\t-\tdo-sid\tno\tq\noption\ta\t1\noption\tb\t2\n' > "$D/D-25-AAAA.tsv"
printf 'open\t1\t2026-01-01T00:00:00Z\tchoice\t-\tdo-sid\tno\tq\noption\ta\t1\noption\tb\t2\r\n' > "$D/D-26-aaaa.tsv"
for x in 20 21 22 23 24; do A --ask --reopen "D-$x-aaaa"; done
A --ask --reopen D-25-AAAA
echo 'the control, well formed (a CR on its last line): re-opens'
A --ask --reopen D-26-aaaa | head -1
rm -f "$D"/D-2[0-6]-*.tsv "$D"/D-27-*.tsv

echo '== plain defer --ask -m keeps its deferred.tsv line, no decision file =='
n0="$(ls "$D" | wc -l | tr -d ' ')"
A --ask -m "ship the text as drafted?"
A --ask -m "--plan"
printf 'decision files unchanged: %s\n' "$([ "$(ls "$D" | wc -l | tr -d ' ')" = "$n0" ] && echo yes || echo no)"
awk -F'\t' '{ print "row: <epoch> | " $2 " | " $3 }' .polaris/run/deferred.tsv
