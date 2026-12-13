# new-note-card — `new` files a note-only card and the approval record's two low findings (T-474,
# ops/contracts/no-dead-ends.md § 14, § 16; § 15's placeholders are pinned in new-task case 12).
# Pinned, in order:
#   1. § 16: a draft with type: note, a plan: and an empty files_owned: (no points, risk or contract) is
#      filed straight to done/ in the one board commit, with its line; a fresh plan-mode mark of the same
#      session is left alone by it — no record, no card row, nothing bound, nothing spent — so the plan's
#      first real card after it still creates the record. The note card is never claimable.
#   2. § 16: a note draft beside a normal draft in one call: one commit, the note in done/, the other
#      placed as usual. A note draft that says risk: high, carries an approved: entry, or lists needs: is
#      refused and writes nothing. type: note WITH files_owned is no note card: it is checked and placed like any card.
#   3. § 14: no #spent when every card of the call was refused by steps 2-5 (a plan: that is no slug,
#      another session's record) — the mark then still approves the next plan; and none when every card
#      was a follow-up of a plan the session is bound to.
#   4. § 14, the opposite error: a mark that should be spent still is — an unbound plan mark over 2 hours
#      old refuses its plan and gains #spent.
#   5. § 14: a session mark more than 300 s ahead of now is no mark (plan or auto, and an epoch too long for
#      any clock): no record, no line, nothing spent, nothing bound. 200 s ahead (a clock a little off)
#      still counts.
#   6. drift is clean with a note card in done/.
# 7.4.0 no-dead-ends review round 1 (assumed lines, recorded on the card):
#   5 also pins the one ⚠ line a mark dated ahead of the clock prints (once per call).
#   7. a follow-up of a bound plan never binds onto a fresh, unbound plan mark: bound to R, a fresh mark,
#      R's follow-up filed first, then A's card still creates A's record.
#   8. a note card takes no points: and no depends_on:; no card may wait on a note card (on the board, or
#      a draft of the same call), and a note card replaces nothing (new --retire, and retire --by).
#   9. a note card of the run's plan in done/ leaves the run-landed change set bounded (depth reads it),
#      and report --all never lists it under (unsealed).
# HERMETIC: one mktemp -d repo; HOME, USERPROFILE, CLAUDE_CONFIG_DIR, POLARIS_AWAKE_HOME, POLARIS_HEAVY_DIR
# inside it, POLARIS_PREFS= (machine layer off); actor and dates masked, no sha, time or path printed.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
R="$FIX/repo"
export HOME="$FIX/home" USERPROFILE="$FIX/home" CLAUDE_CONFIG_DIR="$FIX/home/.claude" \
  POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_HEAVY_DIR="$FIX/heavy" POLARIS_PREFS=
unset CLAUDECODE CLAUDE_CODE_SESSION_ID POLARIS_LAUNCHER POLARIS_LAZY POLARIS_ROOT POLARIS_HOME POLARIS_MARK_FRESH_S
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
dr() { # dr <name> <plan> — a normal draft owning src/<name>.txt
  printf -- '---\ntitle: change %s\nplan: %s\npoints: 1\nrisk: normal\nfiles_owned:\n  - src/%s.txt\ndepends_on: []\ncontract: ops/contracts/fix.md\nverify: []\n---\n## Why\nfixture\n' "$1" "$2" "$1" > "$D/$1.md"
}
nd() { # nd <name> <plan> [extra frontmatter] — a note draft: type: note, a plan, nothing owned
  printf -- '---\ntitle: a fact for %s\ntype: note   # a plan fact\nplan: %s\nfiles_owned:\n%b---\n## Why\nthe whole fact\n' "$2" "$2" "${3:-}" > "$D/$1.md"
}
NEW() { # NEW <sid|-> <draft>… — stdout and stderr apart, both shown
  local sid="$1"; shift
  if [ "$sid" = - ]; then (unset CLAUDE_CODE_SESSION_ID; bash "$KIT" new "$@" > "$FIX/out" 2> "$FIX/err")
  else CLAUDE_CODE_SESSION_ID="$sid" bash "$KIT" new "$@" > "$FIX/out" 2> "$FIX/err"; fi
  echo "   rc=$?"
  sed 's/^/   out: /' "$FIX/out"
  grep -E '^(approved: plan|⚠ T-[0-9]+: not covered|⚠ this session|⛔ )' "$FIX/err" | sed 's/^/   err: /'
}
REC() { # REC <slug> — the record's row kinds and ids, or that there is none
  local f="ops/board/approvals/$1.tsv"
  [ -f "$f" ] || { echo "   record $1: none"; return 0; }
  echo "   record $1: $(awk -F'\t' '{ printf "%s%s ", $1, ($1 == "card" ? ":" $2 : "") }' "$f")"
}
MARK() { echo "   mark $1 lines 2+: [$(sed -n '2,$p' "$ST/$1.approved" | tr '\n' ' ')]"; }
NOW="$(date +%s)"
nd n1 nf; dr c1 nf; nd n2 mix; dr c2 mix; nd n3 hi 'risk: high\n'; nd n4 ap 'approved:\n  - src/db/ — the owner, 2026-12-13: fixture\n'
nd n6 nn 'needs: [delete]\n'
printf -- '---\ntitle: a note that owns a file\ntype: note\nplan: own\npoints: 1\nrisk: normal\nfiles_owned:\n  - src/own.txt\n---\n' > "$D/n5.md"
dr k1 k; sed 's/^plan: k$/plan: no such slug!/' "$D/k1.md" > "$D/k1.tmp" && mv "$D/k1.tmp" "$D/k1.md"
dr g1 good; dr r1 rel; dr r2 rel; dr o1 other; dr f1 fol; dr f2 fol; dr s1 stale; dr s2 stale2
dr t1 fut; dr t2 futa; dr t3 futb; dr t4 near

echo "== 1. a note card: done/, its line, the mark left alone, never claimable"
printf '%s\n' "$NOW" > "$ST/sid-n.approved"
C0="$(git rev-list --count refs/heads/polaris/board 2>/dev/null || echo 0)"
NEW sid-n "$D/n1.md"
echo "   board commits: +$(( $(git rev-list --count refs/heads/polaris/board) - C0 )) · $(git log -1 --format=%s refs/heads/polaris/board)"
ls ops/board/*/T-001.md | sed 's/^/   file: /'
grep -E '^(id|status|files_owned|risk|points):' ops/board/done/T-001.md | sed 's/^/   /'
grep '"id":"T-001"' ops/board/EVENTS.ndjson | sed -E 's/.*"ev":"([^"]*)".*"note":"([^"]*)".*/   event \1 \2/'
REC nf
MARK sid-n
NEW sid-n "$D/c1.md"
REC nf
CLAUDE_CODE_SESSION_ID=sid-n bash "$KIT" claim T-001 > "$FIX/out" 2>&1; echo "   claim T-001: rc=$? · in ready/ or active/: $(ls ops/board/ready ops/board/active | grep -c '^T-001')"

echo "== 2. a note beside a card; a note with risk: high, an approval or a need; a note that owns a file"
NEW - "$D/n2.md" "$D/c2.md"
git log -1 --format='   %s' refs/heads/polaris/board
REF0="$(git rev-parse refs/heads/polaris/board)"
NEW - "$D/n3.md" | sed -E 's|[^ ]*/drafts/n[0-9]\.md|DRAFT|'
NEW - "$D/c2.md" "$D/n4.md" | sed -E 's|[^ ]*/drafts/n[0-9]\.md|DRAFT|'
NEW - "$D/n6.md" | sed -E 's|[^ ]*/drafts/n[0-9]\.md|DRAFT|'
echo "   board ref after the refusals: $([ "$REF0" = "$(git rev-parse refs/heads/polaris/board)" ] && echo unmoved || echo MOVED)"
NEW - "$D/n5.md"

echo "== 3. no #spent for a call refused by steps 2-5, nor for follow-ups of a bound plan"
printf '%s\n' "$NOW" > "$ST/sid-k.approved"
NEW sid-k "$D/k1.md"
MARK sid-k
NEW sid-k "$D/g1.md"
REC good
printf '%s\n' "$NOW" > "$ST/sid-r.approved"
NEW sid-r "$D/r1.md"
printf '%s\n' "$NOW" > "$ST/sid-o.approved"
NEW sid-o "$D/r2.md"
MARK sid-o
NEW sid-o "$D/o1.md"
REC other
printf '%s\n' "$NOW" > "$ST/sid-f.approved"
NEW sid-f "$D/f1.md"
printf '%s\n' "$NOW" > "$ST/sid-f.approved"    # a fresh mark again, as a later yes would write it
NEW sid-f "$D/f2.md"
REC fol
MARK sid-f

echo "== 4. a mark that should be spent still is: unbound, over 2 hours old"
printf '%s\n' "$((NOW - 10800))" > "$ST/sid-s.approved"
NEW sid-s "$D/s1.md"
MARK sid-s
NEW sid-s "$D/s2.md"

echo "== 5. a mark dated ahead of now"
printf '%s\n' "$((NOW + 1000))" > "$ST/sid-t.approved"
NEW sid-t "$D/t1.md"
REC fut
MARK sid-t
printf '%s auto\n' "$((NOW + 1000))" > "$ST/sid-ta.approved"
NEW sid-ta "$D/t2.md"
REC futa
MARK sid-ta
printf '99999999999999999999999\n' > "$ST/sid-tb.approved"
NEW sid-tb "$D/t3.md"
REC futb
printf '%s\n' "$((NOW + 200))" > "$ST/sid-tn.approved"
NEW sid-tn "$D/t4.md"
REC near

echo "== 6. drift"
bash "$KIT" drift 2>&1 | tail -1

echo "== 7. a follow-up of a bound plan leaves a fresh mark for the plan it was given for"
dr rm1 rr; dr rm2 rr; dr am1 aa
printf '%s\n' "$NOW" > "$ST/sid-m.approved"
NEW sid-m "$D/rm1.md"
rm -f "$ST/sid-m.approved"; printf '%s\n' "$NOW" > "$ST/sid-m.approved"   # plan mode again, a new yes
NEW sid-m "$D/rm2.md"
REC rr
MARK sid-m
NEW sid-m "$D/am1.md"
REC aa
MARK sid-m

echo "== 8. a note takes no points or depends_on; nothing waits on a note; a note replaces nothing"
nd n7 nf 'points: 13\n'
nd n8 nf 'depends_on: [T-002]\n'
dr dn1 nf; sed 's/^depends_on: \[\]$/depends_on: [T-001]/' "$D/dn1.md" > "$D/dn1.tmp" && mv "$D/dn1.tmp" "$D/dn1.md"
printf -- '---\nid: T-200\ntitle: a preset note\ntype: note\nplan: nf\nfiles_owned:\n---\n' > "$D/n9.md"
dr dn2 nf; sed 's/^depends_on: \[\]$/depends_on: [T-200]/' "$D/dn2.md" > "$D/dn2.tmp" && mv "$D/dn2.tmp" "$D/dn2.md"
REF0="$(git rev-parse refs/heads/polaris/board)"
M='s|[^ ]*/drafts/[a-z0-9]*\.md|DRAFT|'
NEW - "$D/n7.md" | sed -E "$M"
NEW - "$D/n8.md" | sed -E "$M"
NEW - "$D/dn1.md" | sed -E "$M"
NEW - "$D/n9.md" "$D/dn2.md" | sed -E "$M"
printf 'T-004\tT-001\n' > "$FIX/map1.tsv"; printf 'T-004\tT-200\n' > "$FIX/map2.tsv"
NEW - --retire "$FIX/map1.tsv" "$D/c1.md"
NEW - --retire "$FIX/map2.tsv" "$D/n9.md"
bash "$KIT" retire T-004 --by T-001 -m "fixture" 2>&1 | grep '^⛔' | sed 's/^/   retire: /'
echo "   board ref after the refusals: $([ "$REF0" = "$(git rev-parse refs/heads/polaris/board)" ] && echo unmoved || echo MOVED)"
echo "   T-004 still in: $(ls ops/board/*/T-004.md | sed 's|ops/board/||; s|/T-004.md||')"

echo "== 9. a note card in done/: the run-landed change set stays bounded; report --all leaves it out"
R2="$FIX/r2"
( set -e
  git init -q -b main "$R2" 2>/dev/null || { git init -q "$R2"; git -C "$R2" symbolic-ref HEAD refs/heads/main; }
  cd "$R2"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p docs; echo 'doc v1' > docs/readme.md; git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'test: true\nlint: true\ntest_select: true {tests}\n' > ops/CONVENTIONS.md
  printf '# SPRINT 1 — fixture\n' > ops/SPRINT.md
  git add -A; git commit -qm board
  mkdir -p .polaris/handover/-; printf 'p1\n' > .polaris/handover/-/plan
  mkdir -p src; echo 'code v1' > src/a.dat; git add -A; git commit -qm "feat: T-9 [T-9]"
  mkdir -p ops/board/done
  printf -- '---\nid: T-9\nplan: p1\n---\n' > ops/board/done/T-9.md
  printf -- '---\nid: T-10\ntitle: a plan fact\ntype: note\nplan: p1\nfiles_owned:\n---\n' > ops/board/done/T-10.md
  git add -A; git commit -qm "board"
) >/dev/null 2>&1
( cd "$R2" && unset CLAUDE_CODE_SESSION_ID && bash "$KIT" depth 2>&1 | sed 's/^ */   depth: /' )
( cd "$R2" && unset CLAUDE_CODE_SESSION_ID && bash "$KIT" report --all >/dev/null 2>&1
  f="$(grep -rl '(unsealed)' docs/sprints 2>/dev/null | head -1)"
  echo "   unsealed section: $([ -n "$f" ] && echo yes || echo no) · T-9 in it: $(sed -n '/(unsealed)/,$p' "$f" 2>/dev/null | grep -c '^## T-9 ') · T-10 in it: $(sed -n '/(unsealed)/,$p' "$f" 2>/dev/null | grep -c '^## T-10 ')" )
