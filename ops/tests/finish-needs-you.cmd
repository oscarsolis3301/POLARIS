# finish-needs-you — never-stall § 17.3 (T-410). Armed or not, a review/ card that waits on the owner
# (plan_covers refuses it, or held: yes with no approved: entry) is named ONCE as `needs you: <ID> —
# <reason> — <the approve command>` and is NOT "waiting to land": with everything else clear, finish
# pushes and exits 0. The armed path is unchanged (finish-parked pins it); case 4 shows it here too.
#
# Cases: 1 an unarmed risk: high card with NO approved: entry, a commit ahead of origin → rc 0, pushed,
# one needs-you line, the done signal names the card · 2 plus a normal-risk card in review/ → today's
# `1 waiting to land` (only the gated one is left out), no push · 3 a held: yes card with no approval
# and a needs: card → two needs-you lines (merge, need:<v>), rc 0 · 4 armed with the same gated card →
# the armed `finish: parked` ending, no needs-you line.
# 7.4.0 approve-once: the uncovered cards of one plan (T-1, T-4 of plan walk) now share ONE
# `⛔ needs you: plan walk — <n> card(s) set aside: … — approve --plan walk` line (contract § 6); the
# held card T-3 keeps its own per-card line.
#
# HERMETIC: a throwaway repo + bare origin under mktemp -d, fake HOME/USERPROFILE, POLARIS_PREFS= off,
# the heavy-slot dir inside the fixture, no session id, no test: key, no sha/time/path printed.
unset CLAUDE_CODE_SESSION_ID CLAUDE_SESSION_ID
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" CLAUDE_CONFIG_DIR="$FIX/home/.claude" POLARIS_PREFS= \
  POLARIS_HEAVY_DIR="$FIX/heavy" POLARIS_AWAKE_HOME="$FIX/awake"
mkdir -p "$HOME"
R="$FIX/repo"
( set -e
  git init -q --bare "$FIX/origin.git"
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'notify: echo "$POLARIS_EV $POLARIS_ID" >> "%s/notified"\n' "$FIX" >> ops/CONVENTIONS.md
  git add -A; git commit -qm board
  git remote add origin "$FIX/origin.git"
  git push -q origin main
) >/dev/null 2>&1
cd "$R"
card() { # card <ID> <risk> <owned> [extra frontmatter line]
  printf -- '---\nid: %s\ntitle: t\npoints: 1\nplan: walk\nrisk: %s\nstatus: review\napproved: []\n%sfiles_owned:\n  - %s\n---\n' "$1" "$2" "${4:+$4
}" "$3" > "ops/board/review/$1.md"
}
ahead() { echo "$1" >> src/a.txt; git commit -qam "$1"; }
F() { OUT="$(bash "$KIT" finish 2>&1)"; RC=$?
  echo "rc=$RC"
  printf '%s\n' "$OUT" | grep -E '^(⛔ |needs you: |✅ (pushed|finish|board clear))' \
    | sed -E 's/^(✅ board clear) — [0-9]+ done/\1 — <n> done/'
  echo "origin behind: $(git rev-list --count origin/main..main 2>/dev/null)"
}

echo "== 1. unarmed: a risk: high card with no yes, one commit ahead — rc 0, pushed, named once =="
card T-1 high src/b.txt
ahead one
F
echo "done signal: $(grep run-done "$FIX/notified" 2>/dev/null)"

echo "== 2. plus a normal-risk card in review/ — it still waits to land =="
card T-2 normal src/c.txt
ahead two
F
rm -f ops/board/review/T-2.md

echo "== 3. a held card with no approval and a needs: card — both named, rc 0 =="
card T-3 normal src/d.txt 'held: yes'
card T-4 normal src/e.txt 'needs: [stripe]'
F

echo "== 4. armed, the same gated cards — the armed ending, no needs-you line =="
rm -f ops/board/review/T-3.md ops/board/review/T-4.md
mkdir -p .polaris/run
printf '%s\nwalk\nreentries 0\n' "$(date +%s)" > .polaris/run/s1.armed
F | grep -vE '^origin behind'
