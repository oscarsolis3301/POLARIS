# yes-lands — one yes lands the card (ops/contracts/never-stall.md § 17.2, § 17.5).
# HERMETIC, the away-yes pattern: a throwaway repo under mktemp -d with the kit INSTALLED in it, so every
# command runs the fixture's own ops/polaris; default landing (self); HOME, USERPROFILE and
# POLARIS_AWAKE_HOME faked, no session id (the owner's chat is "here"). Each card is its own plan, so each
# one is the last lane out of its run and its land seals the wave. Pinned: a HELD risk: high card →
# `approve <ID> merge -m yes` drops `held:`, notes the yes, lands, seals and moves it to done/ with its
# commit on the base — no `land` typed · the lane busy → the `queued:` line, approve rc 0, the yes kept,
# then the routed land lands it · risk: high with no yes stays in review/ · a normal-risk card whose ask
# scope the owner approved by hand self-lands at handoff · `approve` on feat/* refuses · `approve <ID>
# merge` on a normal-risk, unheld card refuses · `approve <ID> need:<v>` is gated by the card's needs: ·
# `landing: integrator` prints one line and lands nothing · `approve --plan` lands the review/ cards
# it now covers. Every refusal writes nothing. No sha, path or time is printed.
# 7.4.0 approve-once: the self_land refusal is § 4's `set aside: <ID> waits in review/ — <reason>; …` line
# (counted by its opening words); the --hold stdout and Notes lines are § 4's `held: <ID> … held on purpose`
# line; approve --plan prints § 2.2's `<m> card(s) on record` and, writing the plan record, lands T-008.
# 7.4.0 review-gate (T-445): a risk: high card lands only past a clean review of exactly the tree it lands
# (review-gate.md § 4) — so T-001, T-002 and T-008 are each read by a reviewer from the primary
# (`audit <ID> --review --show`, then `--clean --tree <id>`) after their handoff and before the yes that
# lands them; case 10 pins the refusal (T-446's `review: <ID> waits in review/` line): the owner's yes
# alone, with no review, lands nothing.
KIT_DIR="$(pwd)/kit"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
R="$FIX/repo"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"; mkdir -p "$HOME"
unset POLARIS_SHA POLARIS_UPDATE_HINTS POLARIS_ROOT CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src/vault; echo x > src/seed.txt
  git add -A; git commit -qm init
  bash "$KIT_DIR/ops/install.sh" "$R"
  bash ops/polaris init-board
  printf 'test: true\n' > ops/CONVENTIONS.md
  printf '# SPRINT 1 — x\n' > ops/SPRINT.md
  printf '# fixture contract\n' > ops/contracts/fix.md
  printf 'src/vault/\task\t-\tthe vault needs a yes\n' >> ops/RULES.tsv
  mkdir -p .polaris/brain
  git add -A; git commit -qm board
  D=.polaris/drafts; mkdir -p "$D"
  # <name> <risk> <owned path> <needs line>
  while read -r s rk own nd; do
    [ "$nd" = "-" ] && nd="" || nd="needs: [$nd]
"
    printf -- '---\ntitle: change %s\nplan: %s\npoints: 1\nrisk: %s\nfiles_owned:\n  - %s\ndepends_on: []\ncontract: ops/contracts/fix.md\n%sapproved: []\nverify: []\n---\n## Why\nfixture\n' "$s" "$s" "$rk" "$own" "$nd" > "$D/$s.md"
  done <<EOF
a high src/a.txt -
b high src/b.txt -
c high src/c.txt -
d normal src/vault/d.txt -
e normal src/e.txt -
f normal src/f.txt schema
g high src/g.txt -
h high src/h.txt -
EOF
) >/dev/null 2>&1
cd "$R"
LK="$(cd "$(git rev-parse --git-common-dir)" && pwd)/polaris-locks/.int-lease"
snap() { { find ops/board -type f | sort | xargs cat; git rev-parse refs/heads/polaris/board 2>/dev/null || echo noref; } | cksum; }
col() { f="$(ls ops/board/*/"$1".md 2>/dev/null | head -1)"; f="${f%/*}"; echo "${f##*/}"; }
collect() { # collect <output> — the seal job the land started, folded into the output
  J="$(printf '%s\n' "$1" | tr -d '\r' | sed -n 's/^   collect: bash ops\/polaris bg wait \(seal-[0-9-]*\)$/\1/p' | tail -1)"
  printf '%s\n' "$1"
  if [ -n "$J" ]; then bash ops/polaris bg wait "$J" --done >/dev/null 2>&1; tr -d '\r' < ".polaris/bg/$J/log" 2>/dev/null; fi
}
tally() { # tally <ID> <output> — what the run did, by line count
  echo "  self-land: $(printf '%s\n' "$2" | grep -c "landing: self — continuing into land $1")"
  echo "  landed: $(printf '%s\n' "$2" | grep -c "^✅ landed $1 on ")"
  echo "  sealed: $(printf '%s\n' "$2" | grep -cE '^✅ sprint [0-9]+ (re-)?sealed — ')"
  echo "  refusal: $(printf '%s\n' "$2" | grep -c '^set aside: ')"
  echo "  queued: $(printf '%s\n' "$2" | grep -c '^queued: ')"
  echo "  column: $(col "$1") · held: $(grep -c '^held:' "ops/board/$(col "$1")/$1.md") · on main: $(git log --format=%s main | grep -cF "[$1]")"
  grep -E '^- (yes recorded|held: )' "ops/board/$(col "$1")/$1.md" | sed 's/^/  note: /'
}
ship() { # ship <ID> <file> [--hold] — claim, one commit in the worktree, handoff from inside it
  bash ops/polaris claim "$1" >/dev/null 2>&1
  ( cd ".polaris/wt/$1" && mkdir -p "$(dirname "$2")" && echo y > "$2" && git add -A && git commit -qm "change $1" ) >/dev/null 2>&1
  out="$(cd ".polaris/wt/$1" && bash ops/polaris handoff "$1" $3 2>&1)"; echo "handoff rc=$?"
  out="$(collect "$out")"
  printf '%s\n' "$out" | grep '^held: ' | sed 's/^/  /'
  tally "$1" "$out"
}
apr() { # apr <args…> — approve from the primary, its output and rc, the seal collected
  out="$(bash ops/polaris approve "$@" 2>&1)"; rc=$?
  out="$(collect "$out")"
  printf '%s\n' "$out" | grep -E '^(✅ approved|approved — |queued: |⛔|review: .* waits in review/)' | sed -e 's/ — [^,]*, [0-9-]*:/ — WHO, DATE:/' -e 's/ ([0-9]*m)/ (Nm)/' -e 's/^/  /'
  echo "  approve rc=$rc"
}
refuse() { # refuse <label> <args…> — the refusal's first clause, rc, and whether the board moved
  local b out rc=0
  b="$(snap)"
  out="$(bash ops/polaris approve "${@:2}" 2>&1)" || rc=$?
  printf '%s: rc=%s %s | board %s\n' "$1" "$rc" "$(printf '%s' "$out" | sed 's/ — .*//' | head -1)" "$([ "$b" = "$(snap)" ] && echo identical || echo CHANGED)"
}
review() { # review <ID> — a separate reviewer reads the card from the primary and records one clean round
  bash ops/polaris audit "$1" --review --tree "$(bash ops/polaris audit "$1" --review --show 2>/dev/null | sed -n 's/^tree-id: //p')" --clean >/dev/null 2>&1
  echo "  review $1: rc=$?"
}
echo "installed: $([ -f ops/polaris ] && echo yes || echo no)"
bash ops/polaris new .polaris/drafts/a.md .polaris/drafts/b.md .polaris/drafts/c.md .polaris/drafts/d.md .polaris/drafts/e.md .polaris/drafts/f.md .polaris/drafts/g.md .polaris/drafts/h.md 2>&1 | sed 's/^/  /'
echo "== 1. a held risk: high card: one approve lands it — no land typed"
ship T-001 src/a.txt --hold
review T-001
apr T-001 merge -m yes
tally T-001 "$out"
echo "events: $(grep -c '"ev":"approve"' ops/board/EVENTS.ndjson)"
echo "== 2. the lane busy: queued, the yes is kept, the routed land lands it"
ship T-002 src/b.txt
review T-002
mkdir -p "$LK"; date +%s > "$LK/epoch"; echo other@host > "$LK/who"; echo 1 > "$LK/pid"
printf 'test: true\nintegration_wait_minutes: 0\n' > ops/CONVENTIONS.md
apr T-002 merge -m yes
echo "  column: $(col T-002) · merge lines (entry + note): $(grep -cF 'merge — ' ops/board/review/T-002.md) · notes: $(grep -c '^- yes recorded (merge) — landing now' ops/board/review/T-002.md)"
rm -rf "$LK"; printf 'test: true\n' > ops/CONVENTIONS.md
echo "next: $(bash ops/polaris next 2>&1 | sed -n '1,2p' | tr '\n' '|')"
out="$(bash ops/polaris land T-002 2>&1; bash ops/polaris seal 2>&1; bash ops/polaris done T-002 2>&1)"
tally T-002 "$out"
echo "== 3. risk: high with no yes stays in review/"
ship T-003 src/c.txt
echo "== 4. a normal-risk card whose ask scope the owner approved by hand self-lands at handoff"
apr T-004 src/vault/ -m "the vault change is fine"
echo "  promoted: $(bash ops/polaris next --do >/dev/null 2>&1; col T-004)"
ship T-004 src/vault/d.txt
echo "== 5. refusals write nothing"
git checkout -q -b feat/T-099
refuse feat-branch T-003 merge -m yes
git checkout -q main
refuse no-m T-003 merge
refuse normal-unheld T-005 merge -m yes
refuse need-unlisted T-005 need:schema -m yes
echo "== 6. need:<v> is gated by the card's needs: — f (needs: schema) lands on its yes"
ship T-006 src/f.txt
apr T-006 need:schema -m "schema change approved"
tally T-006 "$out"
echo "== 7. landing: integrator: one line, nothing landed"
printf 'test: true\nlanding: integrator\n' > ops/CONVENTIONS.md
ship T-007 src/g.txt --hold
apr T-007 merge -m yes
tally T-007 "$out"
printf 'test: true\n' > ops/CONVENTIONS.md
echo "== 8. approve --plan lands the review/ cards it now covers"
ship T-008 src/h.txt
review T-008
out="$(bash ops/polaris approve --plan h -m "the plan, approved" 2>&1)"; echo "approve rc=$?"
out="$(collect "$out")"
printf '%s\n' "$out" | grep -E '^✅ approved plan' | sed 's/^/  /'
tally T-008 "$out"
echo "== 9. the held card with no yes is still in review/ (T-003)"
echo "  column: $(col T-003)"
echo "== 10. the owner's yes with no review lands nothing (T-003)"
apr T-003 merge -m yes
echo "  column: $(col T-003) · on main: $(git log --format=%s main | grep -cF "[T-003]")"
