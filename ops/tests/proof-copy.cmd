# proof-copy — the proof helpers of ops/contracts/review-gate.md § 8.1-8.3 (T-444).
# A clean copy is a detached worktree of exactly one commit under .polaris/clean/<label>: an
# untracked file and an ignored file in the checkout never reach it, a modified tracked file shows
# its committed content, drop removes the folder AND its worktree entry, a leftover of the same
# label is replaced, a strange label is folded and `.`/`..` are refused, and a copy whose holder is
# killed (TERM) is still dropped by the holder's trap. Then the tested tree (_proof_stamp /
# _proof_tested: exact scope, last green row, rc 1 for an unknown scope or a red row), _proof_retry
# (green-alone and red-again lines, under a scratch heavy slot), _last_line (blank lines skipped,
# CR stripped, cut at 160 characters, linear on a long file), and `check` started inside a copy,
# which tests the copy's ops/tests, not the checkout's.
# HERMETIC: its own fixture repo, HOME and heavy folder; the libs are sourced directly, no loader.
KIT="$(pwd)/kit/ops/polaris"
LIB="$(pwd)/kit/ops/lib"
F="$(mktemp -d)"
R="$F/repo"
trap 'git -C "$R" worktree prune >/dev/null 2>&1; rm -rf "$F"' EXIT
mkdir -p "$F/home" "$F/heavy"
export HOME="$F/home" USERPROFILE="$F/home" POLARIS_PREFS= POLARIS_HEAVY_DIR="$F/heavy"
unset CLAUDE_CONFIG_DIR POLARIS_HEAVY_TOKEN
( set -e
  git init -q "$R"; cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p ops/tests src
  echo tracked > src/a.txt
  printf 'build/\n.polaris/\n' > .gitignore
  echo 'echo committed' > ops/tests/t.cmd; echo committed > ops/tests/t.expected
  git add -A; git commit -qm init
) >/dev/null 2>&1
cd "$R"
. "$LIB/core.sh"; . "$LIB/workspace.sh"; . "$LIB/check.sh"
PRIMARY="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
BASE=main
rel() { printf '%s\n' "${1#"$PRIMARY"/}"; }
wtn() { git -C "$PRIMARY" worktree list --porcelain | grep -c '^worktree .*/\.polaris/clean/'; }

echo '== a clean copy has tracked files only =='
echo stray > untracked.txt; mkdir -p build; echo junk > build/out.o; echo changed > src/a.txt
D="$(_clean_copy_add t1 HEAD)"; echo "add rc=$?"
echo "dir: $(rel "$D")"
[ -f "$D/src/a.txt" ] && echo "tracked: $(cat "$D/src/a.txt")"
[ -e "$D/untracked.txt" ] && echo "untracked: present" || echo "untracked: absent"
[ -e "$D/build" ] && echo "ignored: present" || echo "ignored: absent"
echo "detached: $(git -C "$D" symbolic-ref -q HEAD >/dev/null && echo no || echo yes)"
echo "worktree entries: $(wtn)"

echo '== a leftover of the same label is replaced =='
echo old > "$D/leftover.txt"
D2="$(_clean_copy_add t1 HEAD)"; echo "add rc=$? same dir: $([ "$D2" = "$D" ] && echo yes || echo no)"
[ -e "$D/leftover.txt" ] && echo "leftover: present" || echo "leftover: gone"
echo "worktree entries: $(wtn)"

echo '== drop removes the folder and the worktree entry =='
_clean_copy_drop t1; echo "drop rc=$?"
[ -e "$D" ] && echo "folder: present" || echo "folder: gone"
echo "worktree entries: $(wtn)"
_clean_copy_drop t1; echo "drop again rc=$?"

echo '== labels are folded; . and .. are refused =='
D="$(_clean_copy_add 'seal:2026 12/x' HEAD)"; echo "folded: $(rel "$D")"; _clean_copy_drop 'seal:2026 12/x'
_clean_copy_add .. HEAD 2>&1; echo "rc=$?"
_clean_copy_add '' HEAD 2>&1; echo "rc=$?"
_clean_copy_add t2 no-such-commit >/dev/null 2>&1; echo "bad commit rc=$? left: $([ -e "$PRIMARY/.polaris/clean/t2" ] && echo yes || echo no) entries: $(wtn)"

echo '== a killed holder still drops its copy in its trap =='
( trap '_clean_copy_drop k1' EXIT; trap 'exit 143' TERM
  _clean_copy_add k1 HEAD > "$F/k1.dir"; i=0; while [ "$i" -lt 300 ]; do sleep 0.1; i=$((i+1)); done ) &
hp=$!
i=0; while [ ! -s "$F/k1.dir" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
[ -d "$(cat "$F/k1.dir")" ] && echo "made: yes"
kill -TERM "$hp" 2>/dev/null; wait "$hp" 2>/dev/null
[ -e "$PRIMARY/.polaris/clean/k1" ] && echo "after kill: present" || echo "after kill: gone"
echo "worktree entries: $(wtn)"

echo '== the tested tree =='
git checkout -q -- src/a.txt
TREE="$(git rev-parse HEAD^{tree})"
_proof_tested seal:2026-12-12; echo "unknown scope rc=$?"
_proof_stamp seal:2026-12-12 HEAD 1; echo "stamp rc=$?"
_proof_tested seal:2026-12-12; echo "red row only rc=$?"
_proof_stamp seal:2026-12-12 HEAD 0
t="$(_proof_tested seal:2026-12-12)"; echo "green row rc=$? tree matches: $([ "$t" = "$TREE" ] && echo yes || echo no)"
_proof_tested seal:2026-12; echo "prefix of a scope rc=$?"
_proof_tested seal:2026-12-12x; echo "longer scope rc=$?"
_proof_stamp finish HEAD 0; _proof_stamp finish HEAD 2
echo "last green row wins: $([ "$(_proof_tested finish)" = "$TREE" ] && echo yes || echo no)"
_proof_stamp finish no-such-commit 0; echo "bad commit rc=$?"
_proof_stamp finish HEAD x; echo "bad rc rc=$?"
_proof_stamp '' HEAD 0; echo "empty scope rc=$?"
echo "rows: $(wc -l < "$PRIMARY/.polaris/proof/tested.tsv" | tr -d ' ') fields: $(awk -F '\t' '{print NF}' "$PRIMARY/.polaris/proof/tested.tsv" | sort -u | tr '\n' ' ')"

echo '== re-run alone =='
mkdir -p "$F/rr"
_proof_retry flaky "$F/rr" 'if [ -f seen ]; then echo ok; else touch seen; exit 1; fi' >/dev/null 2>&1
_proof_retry flaky "$F/rr" 'if [ -f seen ]; then echo ok; else touch seen; exit 1; fi'; echo "rc=$?"
_proof_retry broken "$F/rr" 'echo nope; exit 3'; echo "rc=$?"
_proof_retry gone "$F/no-such-dir" 'true'; echo "rc=$?"
echo "heavy slot released: $(ls -A "$F/heavy" | wc -l | tr -d ' ') left"

echo '== last line =='
printf 'first\r\nlast one\r\n\n   \n\t\n' > "$F/o1"; echo "[$(_last_line "$F/o1")]"
printf 'no newline at end' > "$F/o2"; echo "[$(_last_line "$F/o2")]"
: > "$F/o3"; echo "[$(_last_line "$F/o3")] rc=$?"
_last_line "$F/missing"; echo "missing rc=$?"
awk 'BEGIN { for (i = 0; i < 300; i++) printf "x"; printf "\n" }' > "$F/o4"; l="$(_last_line "$F/o4")"; echo "cut: ${#l}"
awk 'BEGIN { for (i = 0; i < 200000; i++) print "line " i; print ""; print "" }' > "$F/o5"
s=$SECONDS; echo "[$(_last_line "$F/o5")] fast: $([ $((SECONDS - s)) -lt 10 ] && echo yes || echo no)"

echo '== check started inside a copy tests the copy =='
echo other > ops/tests/t.expected
D="$(_clean_copy_add c1 HEAD)"
( cd "$D" && bash "$KIT" check --only t 2>&1; echo "in the copy rc=$?" ) | sed 's/^\(⛔ t\) — .*/\1 — red/'
( cd "$R" && bash "$KIT" check --only t 2>&1 | head -1; ) | sed 's/^\(⛔ t\) — .*/\1 — red/'
_clean_copy_drop c1
git checkout -q -- ops/tests/t.expected
echo "copies left: $(ls -A "$PRIMARY/.polaris/clean" 2>/dev/null | wc -l | tr -d ' ') entries: $(wtn)"
