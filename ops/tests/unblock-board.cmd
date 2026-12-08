# `polaris unblock` moves a blocked card back to ready/ after the full ready gate (ops/contracts/kit-gaps.md
# § 1, T-426).
#
# HERMETIC: a throwaway repo under mktemp -d, HOME, USERPROFILE and POLARIS_AWAKE_HOME faked, the CLI run
# from INSIDE it. The fixture board: T-001 done · T-002 backlog · T-003 ready (owns src/shared.txt) ·
# T-004 blocked, clears the gate · T-005 blocked, waits on T-002 · T-006 blocked, owns src/shared.txt ·
# T-007 blocked, its feat branch checked out in a worktree. Pinned, in order:
#   1. refusals: rc 1, the ⛔ line(s), nothing on stdout, the board ref unmoved, board files identical.
#   2. a pass: the line, ONE board commit and its subject, the moved file (status, owner, Notes line),
#      the event.
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"
mkdir -p "$HOME" "$POLARIS_AWAKE_HOME"; : > "$POLARIS_AWAKE_HOME/disabled"
unset CLAUDE_CODE_SESSION_ID
KIT="$(pwd)/kit/ops/polaris"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf '# fixture contract\n' > ops/contracts/fix.md
  git add -A; git commit -qm board
  printf '# Sprint 1 — fixture\n' > ops/SPRINT.md
  t() { # t <col> <ID> <depends_on line> <owned file> — one fixture card
    printf -- '---\nid: %s\ntitle: card %s\nplan: p\npoints: 1\nrisk: normal\nstatus: %s\nowner: null\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/%s.txt\n%s\n---\n## Why\nfixture\n\n## Notes\n' \
      "$2" "$2" "$1" "$4" "$3" > "ops/board/$1/$2.md"
  }
  t done T-001 'depends_on: []' T-001
  t backlog T-002 'depends_on: [T-001]' T-002
  t ready T-003 'depends_on: []' shared
  t blocked T-004 'depends_on: [T-001]' T-004
  t blocked T-005 'depends_on: [T-001, T-002]' T-005
  t blocked T-006 'depends_on: []' shared
  t blocked T-007 'depends_on: []' T-007
  GIT_INDEX_FILE="$FIX/idx" git read-tree --empty
  { echo ops/SPRINT.md; find ops/board -type f; } | GIT_INDEX_FILE="$FIX/idx" git update-index --add --stdin
  git update-ref refs/heads/polaris/board "$(git commit-tree "$(GIT_INDEX_FILE="$FIX/idx" git write-tree)" -m 'chore(board): fixture')"
  git worktree add -q "$FIX/wt7" -b feat/T-007
) >/dev/null 2>&1
cd "$R"
cnt() { git rev-list --count refs/heads/polaris/board 2>/dev/null || echo 0; }
snap() { { find ops/board -type f | sort | xargs cat; git rev-parse refs/heads/polaris/board; } | cksum; }
refuse() { # refuse <label> <args…> — rc, the ⛔ lines, stdout, and whether the board ref moved off $REF0
  local rc=0
  bash "$KIT" unblock "${@:2}" > "$FIX/out" 2> "$FIX/err" || rc=$?
  printf '%s: rc=%s %s| stdout %s | ref %s\n' "$1" "$rc" "$(tr '\n' ' ' < "$FIX/err")" \
    "$([ -s "$FIX/out" ] && echo PRINTED || echo empty)" \
    "$([ "$REF0" = "$(git rev-parse refs/heads/polaris/board)" ] && echo unmoved || echo MOVED)"
}
echo "== 1. refusals"
B0="$(snap)"; REF0="$(git rev-parse refs/heads/polaris/board)"
refuse no-argument
refuse no-why T-004
refuse not-blocked T-003 -m why
refuse unknown T-404 -m why
refuse waits-on-backlog T-005 -m why
refuse shared-file T-006 -m why
rc=0; ( cd "$FIX/wt7" && bash "$KIT" unblock T-007 -m why > "$FIX/out" 2> "$FIX/err" ) || rc=$?
printf 'feat-worktree: rc=%s %s| stdout %s | ref %s\n' "$rc" "$(tr '\n' ' ' < "$FIX/err")" \
  "$([ -s "$FIX/out" ] && echo PRINTED || echo empty)" \
  "$([ "$REF0" = "$(git rev-parse refs/heads/polaris/board)" ] && echo unmoved || echo MOVED)"
[ "$B0" = "$(snap)" ] && echo "board files after the refusals: identical" || echo "board files after the refusals: CHANGED"
echo "== 2. a pass"
C0="$(cnt)"
bash "$KIT" unblock T-004 -m "the cap was lifted" 2>&1
echo "board commits: $C0 -> $(cnt)"
git log -1 --format=%s refs/heads/polaris/board
git ls-tree -r --name-only refs/heads/polaris/board | grep 'T-004'
grep -E '^(status|owner):' ops/board/ready/T-004.md
tail -1 ops/board/ready/T-004.md | sed -E 's/by [^:]*:/by WHO:/'
grep '"ev":"unblock"' ops/board/EVENTS.ndjson | sed -E 's/.*"id":"([^"]*)".*"note":"([^"]*)".*/event unblock \1 \2/'
[ -e ops/board/blocked/T-004.md ] && echo "T-004 still in blocked/" || echo "T-004 left blocked/"
