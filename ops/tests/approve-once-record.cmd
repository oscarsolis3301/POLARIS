# approve-once-record — `new` writes the plan record (ops/contracts/approve-once.md § 1, § 2.1; T-434).
# The owner's yes is the session mark the presence hook made (<state>/<sid>.approved); the golden writes
# that file itself. Pinned, in order:
#   1. no session mark → no record. A mark (bare epoch = plan mode) and two release steps recorded for
#      plan rel: the first card writes the `approved` + `session` + `card` rows, prints the one stderr
#      approved: line, approves both steps, and all of it rides the call's ONE board commit.
#   2. a second card of rel in the same session adds one `card` row only, silently.
#   3. another session (its own mark) filing under rel adds no row and prints the step 5 line —
#      the record cannot be joined by filing a card under someone else's plan slug.
#   4. `autonomy: standard` writes nothing, mark or not.
#   5. an auto mark (`<epoch> auto`): source auto, and the plan's recorded step stays recorded.
#   6. a mark whose line 1 does not open with an epoch counts as no mark; a session id outside
#      [A-Za-z0-9_-] as none. A `<epoch> walk-away` line 1 is a mark the kit accepts: source plan.
#   7. a mark is needed only to CREATE a record (approve-once-amend-T-437.md § 2.1 step 2): the bound
#      session, its mark removed, files a later card of rel → the card row is added; the same session
#      files the first card of a NEW plan → no record is created.
#   8. amend-T-434 § 2.1, one plan-source mark, one plan: a plan mark approves plan ha; plan hb filed
#      later in the same session gets no record and the line naming ha, and is not bound to the mark;
#      ha filed again is still covered. An auto mark covers every plan of its run: xa and xb both.
#   9. a record whose line 1 is no approved row prints its own line, not "another session".
#  10. a plan: no record can be kept for prints one line instead of nothing.
#  11. a `new` that dies after the record was written (the board ref locked, so the commit fails)
#      leaves no record and puts the release steps back as they were.
#  12. amend-T-434, spent: a plan mark whose first `new` was all refused (here step 5) gains `#spent` on
#      line 2+, and a new plan after it is refused with the used-up line.
# 7.4.0 no-dead-ends: § 14 — case 12's refused call no longer spends the mark (no `#spent`), so the plan
#      filed after it creates its record and is bound; the used-up line is pinned in case 13 instead: the
#      3-hour-old mark it refuses gains `#spent`, and the next plan is refused as used up.
#  13-16. amend-T-434, fresh (the real 7200 s constant — POLARIS_MARK_FRESH_S unset): an unbound plan mark
#      3 hours old refuses a new plan with the 2-hour line; 1 hour old creates the record; a mark 3 hours
#      old that is bound (line 2 names pb) still creates pb's record and adds pb's next card; an auto mark
#      3 hours old still creates. Epochs there are masked (EPOCH).
#  17. stdout is the same with or without a record (only stderr gains the line); drift is clean.
# Cases 1-12 use fixed 2023 epochs, so POLARIS_MARK_FRESH_S (golden-only override of the 2-hour rule) is
# set high for them and unset for 13-16.
# HERMETIC: one mktemp -d repo; HOME, USERPROFILE, CLAUDE_CONFIG_DIR, POLARIS_AWAKE_HOME, POLARIS_HEAVY_DIR
# inside it, POLARIS_PREFS= (machine layer off); actor and dates masked, no sha, time or path printed.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
R="$FIX/repo"
export HOME="$FIX/home" USERPROFILE="$FIX/home" CLAUDE_CONFIG_DIR="$FIX/home/.claude" \
  POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_HEAVY_DIR="$FIX/heavy" POLARIS_PREFS=
unset CLAUDECODE CLAUDE_CODE_SESSION_ID POLARIS_LAUNCHER POLARIS_LAZY POLARIS_ROOT POLARIS_HOME
export POLARIS_MARK_FRESH_S=4000000000
mkdir -p "$HOME/.claude"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  echo x > a.txt; git add -A; git commit -qm init
  bash "$KIT" init-board
  printf '# fixture contract\n' > ops/contracts/fix.md
  printf '# Sprint 1 — fixture\n' > ops/SPRINT.md
  git add -A; git commit -qm board
  printf 'autonomy: trusted\n' > ops/CONVENTIONS.md
) >/dev/null 2>&1
cd "$R"
ST="$CLAUDE_CONFIG_DIR/polaris/model-state"; mkdir -p "$ST"
D="$FIX/drafts"; mkdir -p "$D"
dr() { # dr <name> <plan> — a risk: high draft owning src/<name>.txt
  printf -- '---\ntitle: change %s\nplan: %s\npoints: 1\nrisk: high\nfiles_owned:\n  - src/%s.txt\ndepends_on: []\ncontract: ops/contracts/fix.md\nverify: []\n---\n## Why\nfixture\n' "$1" "$2" "$1" > "$D/$1.md"
}
NEW() { # NEW <sid|-> <draft>… — stdout and stderr apart, both shown
  local sid="$1"; shift
  if [ "$sid" = - ]; then (unset CLAUDE_CODE_SESSION_ID; bash "$KIT" new "$@" > "$FIX/out" 2> "$FIX/err")
  else CLAUDE_CODE_SESSION_ID="$sid" bash "$KIT" new "$@" > "$FIX/out" 2> "$FIX/err"; fi
  echo "   rc=$?"
  sed 's/^/   out: /' "$FIX/out"
  grep -E '^(approved: plan|⚠ T-[0-9]+: not covered|⛔ )' "$FIX/err" | sed 's/^/   err: /'
}
REC() { # REC <slug> — the record, actor and dates masked; or that there is none
  local f="ops/board/approvals/$1.tsv"
  [ -f "$f" ] || { echo "   record $1: none"; return 0; }
  echo "   record $1:"
  awk -F'\t' -v OFS='\t' '$1 == "approved" { $5 = "WHO" } { gsub(/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/, "DATE"); print "     " $0 }' "$f"
}
RECE() { REC "$1" | awk -F'\t' -v OFS='\t' '$1 ~ /approved$/ { $2 = "EPOCH" } { print }'; }
STEPS() { bash "$KIT" step list "$1" 2>&1 | sed -E 's/approved: [^,]+, [0-9-]+/approved: WHO, DATE/; s/^/   /'; }
dr a0 rel; dr a1 rel; dr a2 rel; dr a3 rel; dr s1 std; dr u1 au; dr m1 bad; dr m2 bad2; dr n1 plain; dr a4 rel; dr f1 fresh; dr w1 wa
for x in h1:ha h2:hb h3:ha x1:xa x2:xb v1:inv k1:k f1x:fa b1:rel nb1:nb o1:oa ou1:ou o2:ob pb1:pb pb2:pb ac1:ac; do dr "${x%%:*}" "${x#*:}"; done
sed 's/^plan: k$/plan: no such slug!/' "$D/k1.md" > "$D/k1.tmp" && mv "$D/k1.tmp" "$D/k1.md"

echo "== 1. no mark, then a plan-mode mark: the first card creates the record"
NEW sid-one "$D/a0.md"
REC rel
bash "$KIT" step add rel --kind prod -m "migrate the production database" -- true >/dev/null 2>&1
bash "$KIT" step add rel --kind publish -m "tag the release" -- true >/dev/null 2>&1
printf '1700000000\n' > "$ST/sid-one.approved"
NEW sid-one "$D/a1.md"
REC rel
STEPS rel
echo "   one commit: $(git log -1 --format=%s refs/heads/polaris/board) · approvals in it: $(git show --name-only --format= refs/heads/polaris/board | grep -c '^ops/board/approvals/rel.tsv$') · steps in it: $(git show --name-only --format= refs/heads/polaris/board | grep -c '^ops/board/steps/rel.tsv$')"

echo "== 2. a second card in the same session: one card row, silent"
NEW sid-one "$D/a2.md"
REC rel

echo "== 3. another session files under rel: no row, the step 5 line"
printf '1700000500\n' > "$ST/sid-two.approved"
NEW sid-two "$D/a3.md"
REC rel

echo "== 4. autonomy: standard writes nothing"
printf 'autonomy: standard\n' > ops/CONVENTIONS.md
NEW sid-one "$D/s1.md"
REC std
printf 'autonomy: trusted\n' > ops/CONVENTIONS.md

echo "== 5. an auto mark: source auto, no release step approved"
bash "$KIT" step add au --kind prod -m "deploy the server" -- true >/dev/null 2>&1
printf '1700000900 auto\n' > "$ST/sid-auto.approved"
NEW sid-auto "$D/u1.md"
REC au
STEPS au

echo "== 6. a malformed mark and a malformed session id are no yes"
printf 'yes please\n' > "$ST/sid-bad.approved"
NEW sid-bad "$D/m1.md"
REC bad
NEW 'sid one' "$D/m2.md"
REC bad2
printf '1700001200 walk-away\n' > "$ST/sid-wa.approved"
NEW sid-wa "$D/w1.md"
REC wa

echo "== 7. the bound session with its mark cleared: card rows yes, a new record no"
rm -f "$ST/sid-one.approved"
NEW sid-one "$D/a4.md"
REC rel
NEW sid-one "$D/f1.md"
REC fresh
printf '1700000000\n' > "$ST/sid-one.approved"

echo "== 8. one plan-source mark, one plan; an auto mark covers its run"
printf '1700002000\n' > "$ST/sid-h.approved"
NEW sid-h "$D/h1.md"
NEW sid-h "$D/h2.md"
REC hb
echo "   bound to the mark: $(sed -n '2,$p' "$ST/sid-h.approved" | tr '\n' ' ')"
NEW sid-h "$D/h3.md"
REC ha
printf '1700002100 auto\n' > "$ST/sid-x.approved"
NEW sid-x "$D/x1.md" "$D/x2.md"
REC xa
REC xb

echo "== 9. a record that is not valid says so"
printf 'garbage\n' > ops/board/approvals/inv.tsv
printf '1700002500\n' > "$ST/sid-v.approved"
NEW sid-v "$D/v1.md"
echo "   inv.tsv: $(cat ops/board/approvals/inv.tsv)"
rm -f ops/board/approvals/inv.tsv

echo "== 10. a plan: no record can be kept for says so"
printf '1700002600\n' > "$ST/sid-k.approved"
NEW sid-k "$D/k1.md"
ls ops/board/approvals | sed 's/^/   approvals: /'

echo "== 11. new dies after the record was written: no record, steps put back"
bash "$KIT" step add fa --kind prod -m "flip the switch" -- true >/dev/null 2>&1
printf '1700003000\n' > "$ST/sid-f.approved"
STEPS fa
GD="$(git rev-parse --git-dir)"; : > "$GD/refs/heads/polaris/board.lock"
NEW sid-f "$D/f1x.md" | sed -E 's/(could not advance )[^ ]+/\1REF/'
rm -f "$GD/refs/heads/polaris/board.lock"
REC fa
STEPS fa
echo "   mutex free: $([ -d "$GD/polaris-locks/.board-mutex" ] && echo NO || echo yes)"

echo "== 12. spent: the first new after the yes was all refused, then a new plan"
printf '1700004000\n' > "$ST/sid-b.approved"
NEW sid-b "$D/b1.md"
echo "   mark lines 2+: $(sed -n '2,$p' "$ST/sid-b.approved" | tr '\n' ' ')"
NEW sid-b "$D/nb1.md"
REC nb
echo "   mark lines 2+: $(sed -n '2,$p' "$ST/sid-b.approved" | tr '\n' ' ')"
NOW="$(date +%s)"
echo "== 13. fresh: an unbound plan mark 3 hours old"
printf '%s\n' "$((NOW - 10800))" > "$ST/sid-o.approved"
POLARIS_MARK_FRESH_S= NEW sid-o "$D/o1.md"
REC oa
echo "   mark lines 2+: $(sed -n '2,$p' "$ST/sid-o.approved" | tr '\n' ' ')"
POLARIS_MARK_FRESH_S= NEW sid-o "$D/ou1.md"
REC ou
echo "== 14. fresh: an unbound plan mark 1 hour old"
printf '%s\n' "$((NOW - 3600))" > "$ST/sid-o1.approved"
POLARIS_MARK_FRESH_S= NEW sid-o1 "$D/o2.md"
RECE ob
echo "== 15. fresh: a bound plan mark 3 hours old, its own plan"
printf '%s\npb\n' "$((NOW - 10800))" > "$ST/sid-p.approved"
POLARIS_MARK_FRESH_S= NEW sid-p "$D/pb1.md"
POLARIS_MARK_FRESH_S= NEW sid-p "$D/pb2.md"
RECE pb
echo "== 16. fresh: an auto mark 3 hours old"
printf '%s auto\n' "$((NOW - 10800))" > "$ST/sid-ac.approved"
POLARIS_MARK_FRESH_S= NEW sid-ac "$D/ac1.md"
RECE ac

echo "== 17. stdout is the same either way; drift is clean"
sed 's/src\/n1.txt/src\/n2.txt/; s/plan: plain/plan: plain2/' "$D/n1.md" > "$D/n2.md"
NEW - "$D/n1.md" > "$FIX/without"
NEW sid-one "$D/n2.md" > "$FIX/with"
sed -n 's/^   out: T-[0-9]* //p' "$FIX/without" > "$FIX/w0"; sed -n 's/^   out: T-[0-9]* //p' "$FIX/with" > "$FIX/w1"
cmp -s "$FIX/w0" "$FIX/w1" && echo "   stdout: same shape" || echo "   stdout: DIFFERS"
echo "   stderr line with a record: $(grep -c '^   err: approved: plan plain2' "$FIX/with") · without: $(grep -c '^   err:' "$FIX/without")"
bash "$KIT" drift 2>&1 | tail -1
