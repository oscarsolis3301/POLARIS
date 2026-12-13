# pulse-run — the away run's three small verbs (ops/contracts/walk-away.md § 2.2-2.3). `pulse` is what
# a timer-woken session runs: line 1 is ONE word it can branch on blind — ok · act <next line 1> ·
# done · parked — and rc is 0 always. `--reenter` counts and refuses past reentry_max. `preflight`
# lists what needs a person before the run starts; `defer` parks a command for the close.
#
# 7.4.0 approve-once: one case added at the end (preflight --covers); every line above it is byte-unchanged.
# 7.4.0 faster-lanes: --covers ends with the two § 8 lines (autonomy, lane cap); one case added at the
# end (autonomy: standard, autolaunch_max: 3).
# 7.4.0 one-decision: one case added at the end — a decision form of defer adds no deferred.tsv row, and
# preflight counts a card listed in a plan record whose source is `typed` (the owner's typed go) as covered.
#
# HERMETIC: one throwaway repo with its own board and no remote, HOME/USERPROFILE faked, the armed file
# written by hand (T-319's presence-guard writes it for real). No sha, time, path or pid is printed.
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
  mkdir -p src; echo x > src/a.txt; echo y > src/b.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\n' > ops/CONVENTIONS.md
  printf '# fixture contract\n' > ops/contracts/fix.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
export CLAUDE_CODE_SESSION_ID=pr-sid
RUN="$R/.polaris/run"
mk() { # mk <column> <id> <risk> <owned path> [needs]
  printf -- '---\nid: %s\ntitle: fixture %s\ntype: feature\nplan: fix\npoints: 1\nwsjf: 5\nrisk: %s\nowner: null\nbranch: null\nstatus: %s\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - %s\nneeds: [%s]\napproved:\nverify: []\n---\n## Notes\n' \
    "$2" "$2" "$3" "$1" "$4" "${5:-}" > "ops/board/$1/$2.md"
}
arm() { mkdir -p "$RUN"; printf '%s\nfix\nreentries %s\n' "${2:-$(date +%s)}" "${1:-0}" > "$RUN/pr-sid.armed"; }
P() { printf 'pulse%s\n' "${*:+ $*}"; bash "$KIT" pulse "$@" 2>&1; printf 'rc %s\n' "$?"; }

echo '== not armed: ok, and the pulse says why it does nothing =='
P
echo '== armed, an empty board: done =='
arm
P
echo '== armed, a ready card: act + next line 1 =='
mk ready T-P1 normal src/a.txt
P
echo '== armed, a card in another lane: ok, next says wait =='
mv ops/board/ready/T-P1.md ops/board/active/T-P1.md
P
echo '== the stalled marker, then this session parked: parked =='
printf '1700000000\tthree blocks on one line\n' > "$RUN/stalled"
P
rm -f "$RUN/stalled"; : > "$RUN/pr-sid.parked"
P
rm -f "$RUN/pr-sid.parked" "$RUN/pr-sid.armed" ops/board/active/T-P1.md
echo '== the armed file gone after a green finish: done =='
mkdir -p .polaris/handover/pr-sid; : > .polaris/handover/pr-sid/finished
P
rm -rf .polaris/handover/pr-sid

echo '== --reenter counts to reentry_max, then refuses =='
arm 0
P --reenter
P --reenter
P --reenter
printf 'armed line 3: %s\n' "$(sed -n 3p "$RUN/pr-sid.armed" | tr -d '\r')"
P --reenter
echo '== --reenter past reentry_hours, or with nothing armed: refused =='
arm 0 1000
P --reenter
rm -f "$RUN/pr-sid.armed"
P --reenter

echo '== preflight: no remote, a risk: high card with no yes, an unknown needs: value =='
mk ready T-P2 high src/a.txt
mk backlog T-P3 normal src/b.txt telepathy
mk ready T-P4 normal src/b.txt
bash "$KIT" preflight fix 2>&1; echo "rc $?"
echo '== preflight: the plan says yes, a suite time is measured: clear =='
rm -f ops/board/backlog/T-P3.md
sed -i.bak 's/^approved:$/approved: [merge — someone, 2026-11-24: plan fix: go]/' ops/board/ready/T-P2.md; rm -f ops/board/ready/T-P2.md.bak
printf '125 1700000000\n' > .polaris/last-suite-seconds
bash "$KIT" preflight fix 2>&1; echo "rc $?"
bash "$KIT" preflight 2>&1; echo "rc $?"

echo '== defer: usage refusals write nothing; a park writes one line =='
bash "$KIT" defer -- echo hi 2>&1; echo "rc $?"
bash "$KIT" defer -m "why" 2>&1; echo "rc $?"
echo "deferred.tsv exists: $([ -f "$RUN/deferred.tsv" ] && echo yes || echo no)"
bash "$KIT" defer -m "the dashboard needs a sign-in" -- gh auth login --web 2>&1; echo "rc $?"
awk -F'\t' '{ print "row: <epoch> | " $2 " | " $3 " | fields " NF }' "$RUN/deferred.tsv"

echo '== not armed, a card in active/: the pulse acts (never-stall § 7.1) — ok, and where to look =='
mk active T-P5 normal src/a.txt
P
rm -f ops/board/active/T-P5.md

echo '== defer --ask: a waiting question, command - ; with a command, or with no -m: usage =='
bash "$KIT" defer --ask -m "ship it?" -- echo hi 2>&1; echo "rc $?"
bash "$KIT" defer --ask 2>&1; echo "rc $?"
bash "$KIT" defer --ask -m "ship the What's New text as drafted?" 2>&1; echo "rc $?"
awk -F'\t' 'NR > 1 { print "row: <epoch> | " $2 " | " $3 " | fields " NF }' "$RUN/deferred.tsv"

echo '== preflight (never-stall § 14): a recorded release step needs a yes; armed with no notify: warns =='
mkdir -p ops/board/steps
printf '1\tprod\tmigrate the database\tbash migrate.sh\tapproved someone 2026-12-01\n2\tpublish\tthe release tag\tgit tag v1\trecorded\n3\tcontent\tthe What'"'"'s New text\t-\trecorded\n' > ops/board/steps/fix.tsv
arm
bash "$KIT" preflight fix 2>&1; echo "rc $?"
rm -f "$RUN/pr-sid.armed" ops/board/steps/fix.tsv
echo '== preflight: the plan text from $HOME/.claude/plans naming the slug (it names gh) =='
mkdir -p "$HOME/.claude/plans"; printf '# plan fix\nopen the PR with gh pr create\n' > "$HOME/.claude/plans/some-plan.md"
bash "$KIT" preflight fix 2>&1 | grep -c 'gh '
rm -rf "$HOME/.claude/plans"
echo '== pulse --brief (arc-speed § 7): a flatline whose beat is no longer the newest prints nothing; a standing one prints its line =='
mkdir -p "$RUN" "$FIX/tx" "$POLARIS_AWAKE_HOME/sessions"; TP="$FIX/tx/s.jsonl"; : > "$TP"; touch -d @1900000000 "$TP"
printf 'busy 1\n%s\n-\n%s\n' "$TP" "$(git worktree list --porcelain | sed -n '1s/^worktree //p')" > "$POLARIS_AWAKE_HOME/sessions/s1"
mk active T-F1 normal src/a.txt
printf '1900000000\t1800000000\tno output for 10 min with 1 card(s) active\n' > "$RUN/flatline"
printf 'flatline lines: %s\n' "$(POLARIS_PULSE_NOW=1900000660 bash "$KIT" pulse --brief 2>&1 | grep -c '^flatline')"
printf '1900000660\t1900000000\tno output for 10 min with 1 card(s) active\n' > "$RUN/flatline"
POLARIS_PULSE_NOW=1900000660 bash "$KIT" pulse --brief 2>&1 | grep '^flatline'
rm -f "$RUN/flatline" ops/board/active/T-F1.md "$POLARIS_AWAKE_HOME/sessions/s1"
echo '== preflight --covers (7.4.0 approve-once § 5): the list of what the yes covers, rc 0; the checks above are unchanged =='
bash "$KIT" preflight fix --covers 2>&1; echo "rc $?"
echo '== preflight --covers (7.4.0 faster-lanes § 8): autonomy: standard and autolaunch_max: 3 show in the last two lines =='
printf 'base: main\nautonomy: standard\nautolaunch_max: 3\n' > ops/CONVENTIONS.md
bash "$KIT" preflight fix --covers 2>&1 | tail -2; echo "rc ${PIPESTATUS[0]}"
echo '== 7.4.0 one-decision: defer --ask with --option opens a decision, not a deferred.tsv row; a typed record covers in preflight =='
printf 'base: main\n' > ops/CONVENTIONS.md
n0="$(wc -l < "$RUN/deferred.tsv" | tr -d ' ')"
bash "$KIT" defer --ask -m "which colour?" --option red=Red --option blue=Blue 2>&1 | sed -E 's/D-1-[a-z2-7]{4}/D-1-rrrr/g'; echo "rc ${PIPESTATUS[0]}"
printf 'deferred.tsv rows unchanged: %s\n' "$([ "$(wc -l < "$RUN/deferred.tsv" | tr -d ' ')" = "$n0" ] && echo yes || echo no)"
mk ready T-P6 high src/b.txt
mkdir -p ops/board/approvals
printf 'approved\t1700000000\ttyped\tpr-sid\tsomeone\t2026-12-13\tD-1-aaaa: go\nsession\tpr-sid\t2026-12-13\ncard\tT-P6\tpr-sid\t2026-12-13\n' > ops/board/approvals/fix.tsv
printf 'T-P6 lines (typed record): %s\n' "$(bash "$KIT" preflight fix 2>&1 | grep -c 'T-P6')"
echo '-- an unknown source word is no record: T-P6 needs a yes again'
sed 's/\ttyped\t/\ttipped\t/' ops/board/approvals/fix.tsv > "$FIX/r" && mv "$FIX/r" ops/board/approvals/fix.tsv
bash "$KIT" preflight fix 2>&1 | grep 'T-P6'
