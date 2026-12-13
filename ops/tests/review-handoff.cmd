# review-handoff — a risk: high card gets a separate reviewer at handoff and lands only on a clean, current
# review (ops/contracts/review-gate.md § 3.1, § 4, § 4.1, § 8.3-8.4; approve-once.md § 4).
# HERMETIC, the approve-once pattern: a throwaway repo under mktemp -d with the kit INSTALLED in it, so
# every command runs the fixture's own ops/polaris; default landing (self); HOME, USERPROFILE and
# POLARIS_AWAKE_HOME faked; the golden writes the presence hook's session mark itself and writes each
# review record (ops/board/reviews/<ID>.tsv) by hand, as the review lib would. All high cards share one
# plan, so a land is mid-wave and never seals (fast). Pinned: a normal card's handoff output in full
# (only the `check:` line is new) · a gated handoff's output in full: `review: pending 1`, the § 3.1
# line, the wait line, no land · after handoff the gate refuses no review, a stale review, an open
# finding, a set-aside round and an unreadable record, each with the contract's reason · a clean current
# review lands at handoff, here and away, with approve-once's approved: line and ONE away-yes event
# (a land that does not go through — the lane busy — writes neither),
# and no new stamp is written (a clean review is not asked for again) · autonomy: standard still refuses first · a missing review lib fails
# closed for a gated card and changes nothing for a normal one · `approve <ID> review` lands a waiting
# high card and is refused on a normal card · a red verify line prints `check: verify[1] — rc 1 — …`.
# 7.4.0 faster-lanes: a card whose review already passes gets no `pending <n+1>` stamp and no reviewer line (T-462,
# review addition 2), so cases 4, 4-queued, 5 and 6 lose that line and their stamp is empty.
KIT_DIR="$(pwd)/kit"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
R="$FIX/repo"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"; mkdir -p "$HOME"
unset POLARIS_SHA POLARIS_UPDATE_HINTS POLARIS_ROOT POLARIS_INT_TOKEN CLAUDE_CONFIG_DIR POLARIS_HOME POLARIS_MARK_FRESH_S
SD="$HOME/.claude/polaris/model-state"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/seed.txt
  git add -A; git commit -qm init
  bash "$KIT_DIR/ops/install.sh" "$R"
  bash ops/polaris init-board
  printf 'test: true\n' > ops/CONVENTIONS.md
  printf '# SPRINT 1 — x\n' > ops/SPRINT.md
  printf '# fixture contract\n' > ops/contracts/fix.md
  mkdir -p .polaris/brain
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
mkdir -p "$SD" .polaris/drafts ops/board/reviews
draft() { # draft <name> <plan> <risk> [<verify line>] — a card owning <name>/<name>.txt
  v="${4:-grep -c y $1/$1.txt}"
  printf -- '---\ntitle: change %s\nplan: %s\npoints: 1\nrisk: %s\nfiles_owned:\n  - %s/%s.txt\ndepends_on: []\ncontract: ops/contracts/fix.md\napproved: []\nverify:\n  - %s\n---\n## Why\nfixture\n' "$1" "$2" "$3" "$1" "$1" "$v" > ".polaris/drafts/$1.md"
}
mark() { # mark <sid> <mode> [auto] — what the presence hook writes when the owner approves (or auto mode arms)
  printf '%s\n' "$2" > "$SD/$1.mode"
  printf '%s%s\n' "$(date +%s)" "${3:+ $3}" > "$SD/$1.approved"
}
col() { f="$(ls ops/board/*/"$1".md 2>/dev/null | head -1)"; f="${f%/*}"; echo "${f##*/}"; }
build() { # build <ID> <name> — claim and one commit in the worktree
  bash ops/polaris claim "$1" >/dev/null 2>&1
  ( cd ".polaris/wt/$1" && mkdir -p "$2" && echo y > "$2/$2.txt" && git add -A && git commit -qm "change $2" ) >/dev/null 2>&1
}
tree() { git rev-parse "refs/heads/feat/$1^{tree}"; }
rec() { # rec <ID> <tree> <verdict> [<finding row>] — one review round as the review lib writes it
  printf 'round\t1\t%s\t%s\t-\treviewer\t-\t%s\n' "$(date +%s)" "$2" "$3" > "ops/board/reviews/$1.tsv"
  [ -z "${4:-}" ] || printf '%s\n' "$4" >> "ops/board/reviews/$1.tsv"
}
handoff() { # handoff <ID> — from inside its worktree; output in $out, rc echoed
  out="$(cd ".polaris/wt/$1" && bash ops/polaris handoff "$1" 2>&1)"; echo "  handoff rc=$?"
}
mask() { sed -E 's/[0-9a-f]{7,40}/SHA/g; s/[0-9]{4}-[0-9]{2}-[0-9]{2}/DATE/g' | sed 's/^/  | /'; }
tally() { # tally <ID> — what the handoff did, by line, and where the card is
  printf '%s\n' "$out" | grep -E '^(check: |review: |approved: |set aside: |⛔)' | sed 's/^/  /'
  echo "  landed: $(printf '%s\n' "$out" | grep -c "^✅ landed $1 on ") · self-land: $(printf '%s\n' "$out" | grep -c "landing: self — continuing into land $1") · failed: $(printf '%s\n' "$out" | grep -c 'self-land failed')"
  c="$(col "$1")"
  echo "  column: $c · stamp: $(sed -n 's/^review: //p' "ops/board/$c/$1.md" | head -1) · away-yes events: $(grep -c "\"ev\":\"away-yes\",\"id\":\"$1\"" ops/board/EVENTS.ndjson)"
}
echo "installed: $([ -f ops/polaris ] && [ -f ops/lib/review.sh ] && echo yes || echo no)"
export CLAUDE_CODE_SESSION_ID=rh-here
mark rh-here default
for n in n1 h2 h3 h4 h5 h6 h7; do rk=high; [ "$n" = n1 ] && rk=normal; draft "$n" rv "$rk"; done
bash ops/polaris new .polaris/drafts/n1.md .polaris/drafts/h2.md .polaris/drafts/h3.md .polaris/drafts/h4.md .polaris/drafts/h5.md .polaris/drafts/h6.md .polaris/drafts/h7.md 2>&1 | sed 's/^/  /'

echo "== 1. a normal card: the handoff as before, plus one check: line per verify line (landing: integrator)"
printf 'test: true\nlanding: integrator\n' > ops/CONVENTIONS.md
build T-001 n1; handoff T-001
printf '%s\n' "$out" | mask
echo "  stamp lines: $(grep -c '^review:' ops/board/review/T-001.md)"
printf 'test: true\n' > ops/CONVENTIONS.md

echo "== 2. a gated card, no review yet: stamped pending 1, the reviewer asked for, it waits"
build T-002 h2; handoff T-002
printf '%s\n' "$out" | mask
tally T-002

echo "== 3. the gate after handoff: stale, open finding, set aside, unreadable — none lands"
build T-003 h3; rec T-003 "$(git rev-parse 'main^{tree}')" clean; handoff T-003; tally T-003
build T-004 h4; rec T-004 "$(tree T-004)" open "$(printf 'finding\tR1-1\t1\tmedium\th4/h4.txt:1\tthe check is missing')"; handoff T-004; tally T-004
build T-005 h5; rec T-005 "$(tree T-005)" set-aside "$(printf 'finding\tR1-1\t1\thigh\th5/h5.txt\tstill wrong')"; handoff T-005; tally T-005
build T-006 h6; printf 'round\tone\t1\t%s\t-\tr\t-\tclean\n' "$(tree T-006)" > ops/board/reviews/T-006.tsv; handoff T-006; tally T-006

echo "== 4. here: a clean review of the tree that is handed off lands at handoff"
build T-007 h7; rec T-007 "$(tree T-007)" clean; handoff T-007; tally T-007
echo "  the lane busy (queued, nothing landed): no approved: line and no away-yes event"
draft q1 rv high
bash ops/polaris new .polaris/drafts/q1.md 2>&1 | sed 's/^/  /'
LK="$(cd "$(git rev-parse --git-common-dir)" && pwd)/polaris-locks/.int-lease"
printf 'test: true\nintegration_wait_minutes: 0\n' > ops/CONVENTIONS.md
mkdir -p "$LK"; date +%s > "$LK/epoch"; echo other@host > "$LK/who"; echo 1 > "$LK/pid"
build T-008 q1; rec T-008 "$(tree T-008)" clean; handoff T-008
printf '%s\n' "$out" | grep -E '^queued: ' | sed -e 's/ ([0-9]*m)/ (Nm)/' -e 's/^/  /'
tally T-008
rm -rf "$LK"; printf 'test: true\n' > ops/CONVENTIONS.md

echo "== 5. away (auto mode): a clean current review lands at handoff too"
export CLAUDE_CODE_SESSION_ID=rh-away
mark rh-away auto auto
echo "presence: $(bash ops/polaris presence | head -1)"
draft a1 rva high; draft a2 rva high
bash ops/polaris new .polaris/drafts/a1.md .polaris/drafts/a2.md 2>&1 | sed 's/^/  /'
build T-009 a1; rec T-009 "$(tree T-009)" clean; handoff T-009; tally T-009
echo "  and with no review, away: it waits"
build T-010 a2; handoff T-010; tally T-010

echo "== 6. autonomy: standard refuses first, even with a clean review"
export CLAUDE_CODE_SESSION_ID=rh-here
draft s1 rv high
bash ops/polaris new .polaris/drafts/s1.md 2>&1 | sed 's/^/  /'
printf 'test: true\nautonomy: standard\n' > ops/CONVENTIONS.md
build T-011 s1; rec T-011 "$(tree T-011)" clean; handoff T-011; tally T-011
printf 'test: true\n' > ops/CONVENTIONS.md

echo "== 7. the review lib missing: a gated card fails closed, a normal card is untouched"
draft m1 rv high; draft m2 rv normal; draft r1 rv normal 'echo nope; false'
bash ops/polaris new .polaris/drafts/m1.md .polaris/drafts/m2.md .polaris/drafts/r1.md 2>&1 | sed 's/^/  /'
off() { # off <ID> — the lib gone from the primary AND the card's worktree (git told to look away there)
  ( cd ".polaris/wt/$1" && git update-index --assume-unchanged ops/lib/review.sh && rm -f ops/lib/review.sh )
}
mv ops/lib/review.sh "$FIX/review.sh.off"
build T-012 m1; off T-012; rec T-012 "$(tree T-012)" clean; handoff T-012; tally T-012
printf 'test: true\nlanding: integrator\n' > ops/CONVENTIONS.md
build T-013 m2; off T-013; handoff T-013; tally T-013
printf 'test: true\n' > ops/CONVENTIONS.md
mv "$FIX/review.sh.off" ops/lib/review.sh

echo "== 8. approve <ID> review: the owner's override lands a waiting high card; refused on a normal card"
out="$(bash ops/polaris approve T-002 review -m "I read it myself" 2>&1)"; echo "  approve rc=$?"
printf '%s\n' "$out" | grep -E '^(✅ approved|review: |⛔)' | sed -e 's/ — [^,]*, [0-9-]*:/ — WHO, DATE:/' -e 's/^/  /'
echo "  landed: $(printf '%s\n' "$out" | grep -c '^✅ landed T-002 on ') · column: $(col T-002)"
b="$(git rev-parse refs/heads/polaris/board)"
out="$(bash ops/polaris approve T-001 review -m "no" 2>&1)"; echo "  approve normal rc=$? $(printf '%s\n' "$out" | sed 's/ — .*//' | head -1) | board $([ "$b" = "$(git rev-parse refs/heads/polaris/board)" ] && echo identical || echo CHANGED)"

echo "== 9. a red verify line: its check: line carries the rc and the last line, and handoff stops"
build T-014 r1; handoff T-014
printf '%s\n' "$out" | grep -E '^(check: |⛔)' | sed 's/^/  /'
echo "  column: $(col T-014)"
