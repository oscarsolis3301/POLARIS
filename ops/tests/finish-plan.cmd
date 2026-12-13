# finish-plan — 7.4.0 no-dead-ends § 9 (T-475) and no-dead-ends-amend-T-475: `finish --plan <slug>` closes
# ONE plan. Under publish: pr its ship branch is ship/<slug> (created, then reused; another ship/* is never
# touched), other plans' open cards do not hold the close and are named on one line, and the living PR
# text .polaris/pr/<slug>.md is rewritten and handed to gh when gh can (a fake gh on PATH here). Plus the
# carried fixes: a fresh project's close prints no suite-stamp error; a risk: high card is judged by the
# commit it LANDED from; after this finish's own push a moved base says the push happened; leftover clean
# copies whose process is gone are dropped.
#
# Cases: 1 a fresh project with no suite configured: no `suite-stamp` line on stderr · 2 the flag needs a slug · 3 publish: pr,
# `finish --plan alpha` with plan beta still building: the other-plans line, rc 0, ship/alpha created,
# ship/beta and an old dated ship branch untouched, the PR text, gh updates the PR · 4 a second run reuses
# ship/alpha (fast-forward) and gh is signed out → the fallback line, still rc 0 · 5 the same board with no
# --plan: plan beta's card holds the close · 6 a risk: high card in done/ whose branch gained a commit after
# it landed: no "not on main" line · 7 the base moves while the push lands (an origin hook), a release
# step approved: the refusal says the tested commit was pushed · 8 leftover clean copies: an OLD one whose
# process is gone is dropped; a young one with a gone process, a live one and an odd name stay · 9 an open
# plan decision whose plan (`om.ga`) has a record and a card filed later with no row: `has an approval on
# record; not covered: <ID>` (a card of plan `omxga` is not one of them) · 10 `--plan Q` in a session bound
# to plan R with R still building: only Q's approved release step runs · 11 a session with a bound plan and
# a plain finish under publish: pr: today's dated ship branch and no PR text.
# Case 3 also refuses `--plan nosuch` (no card, no record) before anything, and the PR text names the
# other plan whose landed work the branch carries.
#
# HERMETIC: throwaway repos and bare origins under mktemp -d, fake HOME/USERPROFILE, a fake gh first on
# PATH, made-up names only. No sha, time, path or pid is printed.
unset CLAUDE_CODE_SESSION_ID CLAUDE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT POLARIS_HOME CLAUDE_CONFIG_DIR
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'cd /; rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home" "$FIX/bin"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_HEAVY_DIR="$FIX/heavy"
# the fake gh: `auth status` answers GH_AUTH (0 = signed in), `pr view` says OPEN, `pr edit` logs its args
cat > "$FIX/bin/gh" <<'EOF'
#!/bin/sh
case "$1 $2" in
  "auth status") exit "${GH_AUTH:-0}";;
  "pr view") echo OPEN; exit 0;;
  "pr edit") echo "gh pr edit $3 $4 $5" >> "$GH_LOG"; exit 0;;
esac
exit 1
EOF
chmod +x "$FIX/bin/gh"
export PATH="$FIX/bin:$PATH" GH_LOG="$FIX/gh.log"
mkrepo() { # mkrepo <dir> <conventions> — a repo with its own board, committed
  ( set -e
    git init -q -b main "$1" 2>/dev/null || { git init -q "$1"; git -C "$1" symbolic-ref HEAD refs/heads/main; }
    cd "$1"
    git config user.email t@t; git config user.name t; git config core.autocrlf false
    mkdir -p src; echo x > src/seed.txt
    git add -A; git commit -qm init
    bash "$KIT" init-board
    printf '%s' "$2" > ops/CONVENTIONS.md
    git add -A; git commit -qm board ) >/dev/null 2>&1
}
card() { # card <column> <ID> <plan> <title> [risk]
  printf -- '---\nid: %s\ntitle: %s\npoints: 1\nplan: %s\nrisk: %s\nstatus: %s\napproved: []\nfiles_owned:\n  - src/%s.txt\n---\n' \
    "$2" "$4" "$3" "${5:-normal}" "$1" "$2" > "ops/board/$1/$2.md"
}
code() { echo "$1" > "src/$1.txt"; git add -A; git commit -qm "$2"; }
F() { OUT="$(bash "$KIT" finish "$@" 2>&1)"; RC=$?; echo "finish rc=$RC"; }
show() { printf '%s\n' "$OUT" | grep -E "$1" | sed -E 's/[0-9a-f]{7}\)/<sha>)/g; s/tree [0-9a-f]{7}/tree <sha>/g'; }

echo "== 1. a fresh project: no suite-stamp error =="
mkrepo "$FIX/fresh" 'base: main
'
( cd "$FIX/fresh" && bash "$KIT" finish 2>&1 >/dev/null ) | grep -c 'suite-stamp' | sed 's/^/suite-stamp lines on stderr: /'

echo "== 2. --plan needs a slug =="
( cd "$FIX/fresh" && bash "$KIT" finish --plan 2>&1; echo "rc=$?" )

echo "== 3. publish: pr, finish --plan alpha while plan beta is still building =="
R="$FIX/pr"; OR="$FIX/origin.git"
mkrepo "$R" 'test: true
publish: pr
'
cd "$R"
git init -q --bare "$OR"; git remote add origin "$OR"; git push -q origin main 2>/dev/null
git push -q origin main:refs/heads/ship/beta main:refs/heads/ship/2026-01-01 2>/dev/null
printf '#!/bin/sh\nwhile read old new ref; do\n  if [ "$ref" = "refs/heads/main" ]; then echo "protected branch" >&2; exit 1; fi\ndone\nexit 0\n' > "$OR/hooks/pre-receive"
chmod +x "$OR/hooks/pre-receive"
B0="$(git ls-remote origin refs/heads/ship/beta | cut -f1)"; D0="$(git ls-remote origin refs/heads/ship/2026-01-01 | cut -f1)"
card done T-1 alpha "add the greeting"; code T-1 "feat: the greeting [T-1]"
card done T-2 alpha "add the farewell"; code T-2 "feat: the farewell [T-2]"
card done T-4 beta "a beta card"; code T-4 "feat: a beta change [T-4]"
card active T-3 beta "beta still building"
F --plan nosuch
show '^⛔ '
echo "ship branches on origin: $(git ls-remote origin 'refs/heads/ship/*' | wc -l | tr -d ' ')"
F --plan alpha
show '^(   other plans still open|⛔ pending|✅ (pushed|finish|board clear)|(✅|   ) ?ship: )'
echo "ship/alpha == main: $([ "$(git ls-remote origin refs/heads/ship/alpha | cut -f1)" = "$(git rev-parse main)" ] && echo yes || echo no)"
echo "ship/beta untouched: $([ "$(git ls-remote origin refs/heads/ship/beta | cut -f1)" = "$B0" ] && echo yes || echo no)"
echo "old dated ship untouched: $([ "$(git ls-remote origin refs/heads/ship/2026-01-01 | cut -f1)" = "$D0" ] && echo yes || echo no)"
echo "--- .polaris/pr/alpha.md"; cat .polaris/pr/alpha.md
echo "--- gh calls"; cat "$GH_LOG"

echo "== 4. a second run reuses ship/alpha; gh signed out → the fallback line =="
S1="$(git ls-remote origin refs/heads/ship/alpha | cut -f1)"
card done T-5 alpha "add the welcome"; code T-5 "feat: the welcome [T-5]"
GH_AUTH=1 F --plan alpha
show '^(⛔ pending|(✅|   ) ?ship: )'
S2="$(git ls-remote origin refs/heads/ship/alpha | cut -f1)"
echo "ship/alpha moved forward: $([ "$S1" != "$S2" ] && git merge-base --is-ancestor "$S1" "$S2" && echo yes || echo no)"
echo "ship branches on origin: $(git ls-remote origin 'refs/heads/ship/*' | wc -l | tr -d ' ')"
echo "PR text lists T-5: $(grep -c '^- T-5 add the welcome$' .polaris/pr/alpha.md)"

echo "== 5. no --plan: plan beta's card holds the close =="
F
show '^(   other plans still open|⛔ pending: [0-9]+ building)'

echo "== 6. a risk: high card whose branch gained a commit after it landed =="
L="$FIX/landed"
mkrepo "$L" 'test: true
'
cd "$L"
git branch feat/T-7
git checkout -q feat/T-7; code T-7 "feat: T-7 reviewed"; FT="$(git rev-parse HEAD)"
git checkout -q main
git checkout -q feat/T-7 -- src/T-7.txt
git commit -qm "feat: the reviewed change [T-7]

Landed-from: $FT"
git checkout -q feat/T-7; echo "added after review" > src/T-7.txt; git commit -qam "feat: T-7 after review"; git checkout -q main
card done T-7 gamma "the reviewed change" high
F >/dev/null
printf '%s\n' "$OUT" | grep -c 'T-7 is done but its files are not on' | sed 's/^/"not on main" lines: /'

echo "== 7. the base moves while the push lands: the refusal says the push happened =="
M="$FIX/moved"; MO="$FIX/moved-origin.git"
mkrepo "$M" 'test: true
'
cd "$M"
git init -q --bare "$MO"; git remote add origin "$MO"; git push -q origin main 2>/dev/null
code extra "feat: one more"
X="$(printf 'moved\n' | git commit-tree "$(git rev-parse 'HEAD~1^{tree}')" -p HEAD)"
printf '#!/bin/sh\nGIT_DIR="%s/.git" git update-ref refs/heads/main %s\nexit 0\n' "$M" "$X" > "$MO/hooks/post-receive"
chmod +x "$MO/hooks/post-receive"
export CLAUDE_CODE_SESSION_ID=fp-sid
mkdir -p ".polaris/handover/fp-sid" ops/board/steps
printf 'delta\n' > .polaris/handover/fp-sid/plan
printf '1\tcmd\tsay hello\techo hello\tapproved with the plan\n' > ops/board/steps/delta.tsv
F
show '^(✅ pushed|⛔ finish|✅ release steps)'
unset CLAUDE_CODE_SESSION_ID

echo "== 8. leftover clean copies: only an old one whose process is gone is dropped =="
cd "$FIX/fresh"
GONE="$(sh -c 'echo $$')"
mkdir -p ".polaris/clean/qa-young-$GONE-11" ".polaris/clean/qa-old-$GONE-12" ".polaris/clean/qa-old-$$-22" .polaris/clean/odd-name
touch -t 202001010000 ".polaris/clean/qa-old-$GONE-12" ".polaris/clean/qa-old-$$-22" .polaris/clean/odd-name
bash "$KIT" finish >/dev/null 2>&1
ls .polaris/clean | sed -e "s/-$$-/-<live>-/" -e "s/-$GONE-/-<gone>-/" | LC_ALL=C sort

echo "== 9. a plan with a record and a card filed later: has an approval on record, the uncovered card named =="
mkdir -p ops/board/approvals ops/board/decisions
printf 'approved\t1700000000\tplan\t-\tt\t2026-01-01\tgo\ncard\tT-20\t-\t2026-01-01\n' > ops/board/approvals/om.ga.tsv
card review T-20 om.ga "an omega card"
card ready T-21 om.ga "filed later"
card ready T-23 omxga "another plan's card"
printf 'open\t1700000000\t2026-01-01T00:00:00Z\tplan\tom.ga\tfp-other\tno\tApprove plan om.ga?\noption\tgo\tGo\noption\thold\tHold\n' > ops/board/decisions/D-1-abcd.tsv
bash "$KIT" finish 2>&1 | grep 'decision D-1-abcd'

echo "== 10. --plan Q in a session bound to plan R, R still building: only Q's release step runs =="
S="$FIX/steps"
mkrepo "$S" 'base: main
'
cd "$S"
export CLAUDE_CODE_SESSION_ID=fp-steps
mkdir -p .polaris/handover/fp-steps ops/board/steps
printf 'rplan\n' > .polaris/handover/fp-steps/plan
card done T-30 qplan "a q card"; code T-30 "feat: a q change [T-30]"
card active T-31 rplan "r still building"
printf '1\tprod\tsay q\techo step-of-q\tapproved: t, 2026-01-01\n' > ops/board/steps/qplan.tsv
printf '1\tprod\tsay r\techo step-of-r\tapproved: t, 2026-01-01\n' > ops/board/steps/rplan.tsv
F --plan qplan
show '^(✅ release steps|✅ finish|⛔ )'
printf '%s\n' "$OUT" | grep -c 'step-of-r' | sed 's/^/lines naming the step of r: /'
unset CLAUDE_CODE_SESSION_ID

echo "== 11. a bound plan and a plain finish under publish: pr: today's ship branch, no PR text =="
P2="$FIX/pr2"; O2="$FIX/origin2.git"
mkrepo "$P2" 'test: true
publish: pr
'
cd "$P2"
git init -q --bare "$O2"; git remote add origin "$O2"; git push -q origin main 2>/dev/null
export CLAUDE_CODE_SESSION_ID=fp-bound
mkdir -p .polaris/handover/fp-bound; printf 'kappa\n' > .polaris/handover/fp-bound/plan
card done T-40 kappa "a kappa card"; code T-40 "feat: a kappa change [T-40]"
F
git ls-remote origin 'refs/heads/ship/*' | awk '{print $2}' | sed "s#$(date +%F)#<date>#"
echo "PR text files: $(ls .polaris/pr 2>/dev/null | wc -l | tr -d ' ')"
unset CLAUDE_CODE_SESSION_ID
