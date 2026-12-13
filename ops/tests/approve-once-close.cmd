# approve-once-close — the close names set-aside cards by plan (ops/contracts/approve-once.md § 6, T-440).
# Unarmed finish: the uncovered review/ cards of one plan share ONE `⛔ needs you: plan <slug> — <n>
# card(s) set aside: <ID> (<reason>), … — bash ops/polaris approve --plan <slug> …` line; a held: yes card
# keeps its own `needs you: <ID> … approve <ID> merge` line, and so does a card with no plan:. A plan
# with a valid record (§ 1) gets the § 5 list once under `this run's yes covered:`; a malformed record
# prints nothing.
#
# HERMETIC: a throwaway repo + bare origin under mktemp -d, fake HOME/USERPROFILE, POLARIS_PREFS= off,
# the heavy-slot dir inside the fixture, no session id, no sha/time/path printed.
# 7.4.0 review-gate: the covered block names only this run's plans (review-gate.md § 13.2) — with no
# session id a record counts when a session or card row carries today's date, so the dates are
# computed (TD) and case 4 shows a record dated another day prints no block and no heading.
unset CLAUDE_CODE_SESSION_ID CLAUDE_SESSION_ID
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" CLAUDE_CONFIG_DIR="$FIX/home/.claude" POLARIS_PREFS= \
  POLARIS_HEAVY_DIR="$FIX/heavy" POLARIS_AWAKE_HOME="$FIX/awake"
mkdir -p "$HOME"
R="$FIX/repo"
TD="$(date +%F)"
( set -e
  git init -q --bare "$FIX/origin.git"
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  git add -A; git commit -qm board
  git remote add origin "$FIX/origin.git"
  git push -q origin main
) >/dev/null 2>&1
cd "$R"
card() { # card <ID> <risk> <owned> <plan line or empty> [extra frontmatter line]
  printf -- '---\nid: %s\ntitle: card %s\npoints: 1\n%srisk: %s\nstatus: review\napproved: []\n%sfiles_owned:\n  - %s\n---\n' \
    "$1" "$1" "${4:+$4
}" "$2" "${5:+$5
}" "$3" > "ops/board/review/$1.md"
}
F() { OUT="$(bash "$KIT" finish 2>&1)"; RC=$?
  echo "rc=$RC"
  printf '%s\n' "$OUT" | grep -E "^(⛔ |needs you: |this run's yes covered:|## What your yes covers|- )"
}

echo "== 1. two uncovered cards of plan walk, a held card, a card with no plan — one line for walk =="
card T-1 high src/b.txt 'plan: walk'
card T-2 normal src/c.txt 'plan: walk' 'needs: [stripe]'
card T-3 normal src/d.txt 'plan: walk' 'held: yes'
card T-4 high src/e.txt ''
F

echo "== 2. a malformed record for walk: nothing under this run's yes covered =="
rm -f ops/board/review/T-*.md
mkdir -p ops/board/approvals ops/board/done
printf 'card\tT-5\t-\t%s\n' "$TD" > ops/board/approvals/walk.tsv
F

echo "== 3. a valid record for walk: the covered list, once =="
printf 'approved\t1765500000\thand\t-\tsomeone\t%s\tgo\ncard\tT-5\t-\t%s\n' "$TD" "$TD" > ops/board/approvals/walk.tsv
printf -- '---\nid: T-5\ntitle: card T-5\npoints: 1\nplan: walk\nrisk: high\nstatus: done\nfiles_owned:\n  - src/f.txt\n---\n' > ops/board/done/T-5.md
F

echo "== 4. a valid record whose rows are dated another day: not this run, no block and no heading =="
printf 'approved\t1765500000\thand\t-\tsomeone\t2026-01-01\tgo\ncard\tT-5\t-\t2026-01-01\n' > ops/board/approvals/walk.tsv
F
true   # case 4 prints no matching line, so the filter above ends rc 1
