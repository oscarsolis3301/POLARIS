# seal-bounded — a seal is visible, bounded and its own job (ops/contracts/never-stall.md § 13.2).
# On 2026-11-30 three handoffs sat silent 74-180 min: the seal ran inside them, each wave-check command's
# output hidden in a temp file and no time limit on it. Pinned:
#   a. a wave-check command that hangs is stopped at its deadline (POLARIS_SEAL_LIMIT=2): its output so
#      far streams under one `   wave check: <cmd>` header, the wave is red with `timed out after 2s`,
#      rc 1, the wave stays open and the command's whole tree (a background sleeper too) is gone
#   b. a last suite of 600 s or more leaves the whole test: to finish — one note, the seal goes on
#   c. a self-landing handoff that makes a seal due returns right after the land, with seal-<date>
#      started as a job; collecting that job seals the wave and finishes the task
# HERMETIC: one throwaway repo under mktemp -d, no remote, no session id, HOME, USERPROFILE and
# POLARIS_AWAKE_HOME faked together. The hanging test writes its sleeper's pid to a file the golden
# polls; no fixed sleep. No sha, date, pid or path printed.
# 7.4.0 review-gate: each wave-check command ends with one `check: <label> — rc <n> — <last line>` line
# (review-gate.md § 8.4); a timed-out command is never re-run alone.
unset CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN POLARIS_SEAL_NOCHECK POLARIS_HEAVY_TOKEN POLARIS_HEAVY_DIR POLARIS_SEAL_LIMIT
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home"
export POLARIS_AWAKE_HOME="$FIX/awake-home"
export HPID="$FIX/sleeper"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src t
  echo one > src/u.sh; echo one > src/z.sh
  printf 'echo started\nsleep 120 &\necho $! > "$HPID"\nwait\necho never\n' > t/hang.sh
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\nlanding: integrator\ntest: bash t/hang.sh\n' > ops/CONVENTIONS.md
  printf '# fixture contract\n' > ops/contracts/fix.md
  printf '# SPRINT 1 — seal bounded  capacity: 20\n' > ops/SPRINT.md
  printf -- '---\nid: T-50\nplan: w\nstatus: backlog\n---\n' > ops/board/backlog/T-50.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
D="$(date +%F)"
mask() { tr -d '\r' | sed -e "s,integrate/$D,integrate/<date>,g" -e "s,seal-$D,seal-<date>,g"; }
open() { if git merge-base --is-ancestor "integrate/$D" main 2>/dev/null; then echo merged; else echo open; fi; }
col() { for c in backlog ready active review done blocked; do [ -f "ops/board/$c/$1.md" ] && { echo "$c"; return; }; done; echo none; }

echo '== a. a hanging wave-check command is stopped at its deadline, its output in the seal'
git checkout -q -B "integrate/$D" main
echo two > src/u.sh; git commit -qam "feat: T-1 changes src/u.sh [T-1]"
git checkout -q main
printf -- '---\nid: T-1\nplan: w\nstatus: done\n---\n' > ops/board/done/T-1.md
OUT="$(POLARIS_SEAL_LIMIT=2 bash "$KIT" seal 2>&1)"; echo "seal rc=$?"
printf '%s\n' "$OUT" | mask | grep -E '^   wave check: |^started$|^never$|timed out after|^⛔ wave check red|^     (started|timed)'
echo "wave: $(open) · on: $(git rev-parse --abbrev-ref HEAD)"
p=""; i=0
while [ -z "$p" ] && [ "$i" -lt 50 ]; do IFS= read -r p 2>/dev/null < "$HPID" || true; [ -n "$p" ] || { sleep 0.1; i=$((i + 1)); }; done
i=0
while [ -n "$p" ] && kill -0 "$p" 2>/dev/null && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
echo "sleeper left running: $([ -n "$p" ] && kill -0 "$p" 2>/dev/null && echo yes || echo no)"

echo '== b. a last suite of 600 s or more: the whole test: is left to finish'
mkdir -p .polaris; printf '900 1\n' > .polaris/last-suite-seconds
OUT="$(POLARIS_SEAL_LIMIT=2 bash "$KIT" seal 2>&1)"; echo "seal rc=$?"
printf '%s\n' "$OUT" | mask | grep -E 'wave check|sealed —' | sed 's/ — integrate\/<date> merged.*//'
echo "wave: $(open)"

echo '== c. a self-landing handoff returns right after the land; the seal is its own job'
printf 'base: main\nlanding: self\ntest: bash t/hang.sh\n' > ops/CONVENTIONS.md
printf -- '---\nid: T-9\ntitle: one lane\ntype: feature\npoints: 1\nwsjf: 5\nrisk: normal\nowner: null\nbranch: null\nstatus: ready\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/z.sh\nverify: []\n---\n## Why\nthe one lane.\n' > ops/board/ready/T-9.md
git add -A >/dev/null 2>&1; git commit -qm "the lane" >/dev/null 2>&1
bash "$KIT" claim T-9 >/dev/null 2>&1; echo "claim rc=$?"
( cd .polaris/wt/T-9 && echo two > src/z.sh && git commit -qam 'feat: T-9 the edit' ) >/dev/null 2>&1
OUT="$(cd .polaris/wt/T-9 && bash "$KIT" handoff T-9 2>&1)"; echo "handoff rc=$?"
OUT="$(printf '%s\n' "$OUT" | mask)"
echo "landed: $(printf '%s\n' "$OUT" | grep -c '^✅ landed T-9 on ' || true)"
echo "sealed inside the handoff: $(printf '%s\n' "$OUT" | grep -cE '^✅ sprint [0-9]+ (re-)?sealed' || true)"
echo "last two lines:"; printf '%s\n' "$OUT" | tail -2
echo "T-9 is in: $(col T-9)"
J="$(printf '%s\n' "$OUT" | sed -n 's/^   collect: bash ops\/polaris bg wait seal-<date>$/seal-'"$D"'/p' | tail -1)"
[ -n "$J" ] && bash "$KIT" bg wait "$J" --done >/dev/null 2>&1; echo "seal job rc=$?"
echo "seal job log: $(grep -cE '^✅ sprint [0-9]+ (re-)?sealed' ".polaris/bg/$J/log" 2>/dev/null || true) sealed line, $(grep -c 'whole test: left to finish' ".polaris/bg/$J/log" 2>/dev/null || true) left-to-finish note"
echo "T-9 is in: $(col T-9)"
