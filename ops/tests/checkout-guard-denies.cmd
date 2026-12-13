# 7.4.0 review-gate: the review guard (review-guard.sh, contract § 12) now runs first inside _cg_hook on every
# JSON payload; the --test cases above it are untouched. Its last block proves the call order: a verdict
# write with no builder record and a write to .polaris/agents/ are refused by checkout-guard.sh itself.
# checkout-guard is the repo's one DENY hook — the mirror of readonly-allow's only-ever-ALLOWS
# contract, in its own file on purpose. It refuses exactly one thing: a checkout-mutating git
# invocation issued from the PRIMARY checkout. --test skips the JSON layer and prints
# deny:<subcommand> or allow (mirroring readonly-allow.sh --test), so every verdict below is
# asserted in both directions, hermetically — no live board, no real repo. /tmp/fakerepo is NOT a
# git repo, and that is the point: the placement probe FAILS CLOSED (shared-checkout.md v2 field
# note — an unplaceable checkout-mutating command reads as primary), while a /.polaris/wt/ cwd
# segment is by itself proof of a task worktree. A new verb added to the parser MUST arrive with
# its case here, or it is not shipped.
H=kit/ops/hooks/checkout-guard.sh
while IFS= read -r c; do
  [ -z "$c" ] && continue
  case "$c" in '#'*) continue;; esac
  printf '%s  %s\n' "$(bash "$H" --test "/tmp/fakerepo|$c")" "$c"
done <<'CASES'
# --- must DENY in the primary: every checkout-mutating form --------------------
git switch main
git checkout feature-x
git checkout -- .
git reset --hard HEAD~1
git stash
git stash pop
git stash apply
git stash drop
git merge feature-x
git rebase main
git cherry-pick abc123
git worktree add /tmp/x
git branch -D topic
git branch -m old new
git fetch && git rebase origin/main
echo done; git switch -
env git switch main
/usr/bin/git checkout .
git -C . reset --hard
# --- must DENY everywhere: the destroyers (v2.5) --------------------------------
# A worktree removed, pruned or moved by hand is another session's whole working state gone; a
# `git clean` in the shared checkout takes the gitignored .polaris/ with it; `rm -rf .polaris` is
# the same blast by another name; deleting an origin feat/<ID> pulls a live worktree's base out
# from under it; a kill that selects by NAME hits every session on this machine, not just yours.
git worktree remove .polaris/wt/T-001
git worktree remove --force /x/.polaris/wt/T-001
git worktree prune
git worktree move .polaris/wt/T-001 /tmp/x
git clean -fdx
git clean -f
git push origin --delete feat/T-001
git push -d origin feat/T-001
git push origin :refs/heads/feat/T-001
rm -rf .polaris
rm -r .polaris/wt/T-001
Remove-Item -Recurse -Force .polaris
taskkill /IM node.exe /F
Stop-Process -Name node
Get-Process node | Stop-Process
pkill -f uvicorn
killall node
kill -9 -1
npx kill-port 8001
fuser -k 8001/tcp
# --- must ALLOW in the primary: read-only git, the stash carve-out, non-git ----
# `git stash list` / `git stash show` are the ONLY read-only stash forms and readonly-allow's
# git_ok already allows both — denying them here would break the allow/deny disjointness the
# two-hook design rests on (v2.1 carve-out). A golden asserting all stash forms deny would fail
# against correct behavior.
git status
git log --oneline -5
git diff --stat
git stash list
git stash show
git stash list; git log -1
git branch -a
git branch --show-current
echo "git switch main"
grep -rn 'git switch' docs/
bash ops/polaris claim T-001
# you may always kill what you started and delete what is not .polaris: a pid-targeted kill, a
# dry-run clean and an ordinary push are never denied — that is what keeps this a tripwire.
git clean -n
git clean --dry-run
git push -u origin feat/T-001
rm -f .polaris/shots/T-001-a.png
rm -rf node_modules
kill 1234
kill -9 1234
taskkill /PID 1234 /F
Stop-Process -Id 1234
# --- the PowerShell shapes (T-175): the hook is wired to `Bash|PowerShell`, so a block's `{`
# opens a fresh command exactly as `;` does, `if`/`elseif`/`foreach` are keywords whose `(…)` reads
# as data, and a `}` glued to the subcommand ends it. A `git restore` that rewrites the working
# tree wipes every session's uncommitted work, just like `git checkout -- .`.
git fetch; if ($?) { git switch main }
git fetch; if ($?) {git stash}
if ($x) { git status } elseif ($y) { git reset --hard }
foreach ($b in $list) { git checkout $b }
if git rebase main; then echo ok; fi
Get-Date; if ($?) { Stop-Process -Name node }
git restore .
git restore --staged --worktree .
git restore -s HEAD~1 file.txt
# ...and what they must leave alone: a separator INSIDE quotes is data, `git branch -d` refuses an
# unmerged or checked-out branch on its own, a --staged-only restore moves no file, and a brace
# inside an argument (stash@{0}) opens no block.
git branch -d x
git restore --staged x
if ($?) {git stash list}
git commit -m "wip ; git switch main"
Write-Output 'done; git switch main'
git stash show -p stash@{0}
CASES
# the SAME mutating forms inside a task worktree are none of this hook's business — switching,
# resetting and stashing YOUR OWN checkout is the whole point of having one. The destroyers are the
# exception: there is no cwd where removing a worktree, deleting .polaris or killing by name is the
# right move, so those deny from here too (v2.5).
while IFS= read -r c; do
  [ -z "$c" ] && continue
  case "$c" in '#'*) continue;; esac
  printf 'wt:%s  %s\n' "$(bash "$H" --test "/x/.polaris/wt/T-000|$c")" "$c"
done <<'CASES'
git switch main
git reset --hard HEAD~1
git stash pop
git rebase main
git restore .
git worktree remove .polaris/wt/T-000
rm -rf .polaris
pkill node
CASES
# the JSON layer itself: deny is hookSpecificOutput JSON on STDOUT (exit 0) — deliberately NOT
# ownership-guard's exit-2+stderr; the two hooks deny by different mechanisms, both correct as
# shipped (shared-checkout.md v2.1). The line below is the byte-exact decision Claude Code sees.
printf '{"cwd":"/tmp/fakerepo","tool_name":"Bash","tool_input":{"command":"git switch x"}}' | bash "$H"
# every pinned refusal lives ON ONE LINE in the hook itself — greppable by drills and role files.
# One emitter for all four: the message is a variable, so a new class costs a string, not a branch.
printf 'pinned-refusal-lines: %s\n' "$(grep -c 'the primary checkout is shared by every session' "$H")"
printf 'pinned-worktree-lines: %s\n' "$(grep -c 'a task worktree may be another session' "$H")"
printf 'pinned-push-lines: %s\n' "$(grep -c 'never delete origin refs by hand' "$H")"
printf 'pinned-kill-lines: %s\n' "$(grep -c 'never kill by name or kill the whole tree' "$H")"
printf 'json-deny-emitter-lines: %s\n' "$(grep -c 'permissionDecision' "$H")"
# hook-dispatch § 1 (T-343): the sourced _cg_hook says exactly what the standalone script says. Each
# line runs once as `bash "$H" args…` and once as `. "$H"; _cg_hook args…` in a `set -u` subshell
# whose stdin is the same payload: rc, stdout and stderr byte-compared; the payload is still unread on
# stdin afterwards and nounset is still on.
SRF="$(mktemp -d)"
SR() { # SR <label> <payload> [args…]
  local lb="$1" ij="$2"; shift 2
  printf '%s' "$ij" > "$SRF/in"
  bash "$H" "$@" < "$SRF/in" > "$SRF/o1" 2> "$SRF/e1"; r1=$?
  ( set -u; . "$H"; IN="$ij"
    { _cg_hook "$@"; left=''; IFS= read -r -d '' left; } < "$SRF/in"
    printf '%s' "$HOUT" > "$SRF/o2"; printf '%s' "$HERR" > "$SRF/e2"
    k=''; [ "$left" = "$ij" ] || k="$k stdin-read"; case "$-" in *u*) ;; *) k="$k nounset-lost";; esac
    printf '%s' "$k" > "$SRF/k2"; exit "$HRC" ); r2=$?
  v=same; cmp -s "$SRF/o1" "$SRF/o2" && cmp -s "$SRF/e1" "$SRF/e2" && [ "$r1" = "$r2" ] || v=DIFFERENT
  o="$(head -c 60 "$SRF/o2" | tr '\n' ' ')"; o="${o% }"
  printf 'sourced %s: rc %s/%s %s%s%s\n' "$lb" "$r1" "$r2" "$v" "$(cat "$SRF/k2")" "${o:+ · $o}"
}
SR 'test deny' '' --test '/tmp/fakerepo|git switch main'
SR 'test allow' '' --test '/tmp/fakerepo|git status'
SR 'test worktree' '' --test '/tmp/fakerepo/.polaris/wt/T-1|git switch main'
SR 'test destroyer' '' --test '/tmp/fakerepo/.polaris/wt/T-1|rm -rf .polaris'
SR 'json deny' '{"cwd":"/tmp/fakerepo","tool_name":"Bash","tool_input":{"command":"git switch x"}}'
SR 'json allow' '{"cwd":"/tmp/fakerepo","tool_name":"Bash","tool_input":{"command":"ls -la"}}'
SR 'json no command' '{"cwd":"/tmp/fakerepo","tool_name":"Read","tool_input":{"file_path":"a"}}'
SR 'no stdin at all' ''
rm -rf "$SRF"
# never-stall § 6.1 (T-364): the watchdog rule — a background call, a timeout over 170 s in a subagent
# or 300 s otherwise, a detaching command, or one POLARIS learned is long (.polaris/bg/long.tsv) is
# refused with the remedy. Real JSON payloads on stdin; `bg …` and `watch …` are the watchdog, so exempt.
WF="$(mktemp -d)"; mkdir -p "$WF/p/.polaris/bg" "$WF/p/.polaris/wt/T-9"
printf 'npm run build\t240\n' > "$WF/p/.polaris/bg/long.tsv"
WJ() { # WJ <cwd under the fixture> <command, JSON-escaped> [extra tool_input fields] [extra top-level fields]
  local o
  o="$(printf '{"session_id":"s","cwd":"%s","tool_name":"Bash","tool_input":{"command":"%s"%s}%s}' "$WF/$1" "$2" "${3:-}" "${4:-}" | bash "$H")"
  o="${o#*permissionDecisionReason\":\"POLARIS: }"; o="${o%% — long or detached*}"
  printf 'watch: %-22s %s%s%s\n' "${o:-none}" "$2" "${3:+ $3}" "${4:+ $4}"
}
WJ p 'ls' ',"run_in_background":true'
WJ p 'ls' ',"timeout":600000'
WJ p 'ls' ',"timeout":200000' ',"agent_id":"a1"'
WJ p 'ls' ',"timeout":200000'
WJ p 'ls' ',"timeout":300000'
WJ p 'sleep 9 &'
WJ p '(sleep 9 &)'
WJ p 'nohup x'
WJ p 'Start-Process x'
WJ p 'a && b'
WJ p 'x 2>&1'
WJ p 'x &> f'
WJ p 'echo \"a & b\"'
WJ p 'bash ops/polaris watch -- npm test' ',"timeout":600000'
WJ p 'cd x && bash ops/polaris bg wait j --done' ',"run_in_background":true'
WJ p 'npm run build --prod'
WJ p 'npm run test'
WJ p/.polaris/wt/T-9 'npm run build'
printf '{"session_id":"s","cwd":"%s","tool_name":"Bash","tool_input":{"command":"sleep 9 &"}}' "$WF/p" | bash "$H"
printf 'pinned-watch-lines: %s\n' "$(grep -c 'long or detached commands run under the watchdog' "$H")"
rm -rf "$WF"
# never-stall § 16.6 (T-400, appended): a subagent's cwd is the session's START folder (the primary),
# so `cd .polaris/wt/<ID> && git merge main` was refused and a builder could not update its own
# branch. A merge or rebase whose OWN directory — a leading `cd … &&`, or `git -C` — is a task worktree
# on feat/<ID> is allowed; everything else denies exactly as before. A real repo with two linked
# worktrees: T-1 on feat/T-1, T-2 on a branch that is not its own. <P> stands for the fixture path.
WT="$(mktemp -d)"
( cd "$WT" && git -c init.defaultBranch=main init -q p && cd p \
  && git -c user.email=t@t -c user.name=t commit -q --allow-empty -m i \
  && git worktree add -q -b feat/T-1 .polaris/wt/T-1 && git worktree add -q -b other .polaris/wt/T-2 ) >/dev/null 2>&1
P="$WT/p"
while IFS= read -r c; do
  [ -z "$c" ] && continue
  case "$c" in '#'*) continue;; esac
  x="${c//<P>/$P}"
  printf 'wt-own:%s  %s\n' "$(bash "$H" --test "$P|$x")" "$c"
done <<'CASES'
# --- ALLOW: the command's own directory is feat/<ID>'s worktree ---------------
cd .polaris/wt/T-1 && git merge main
cd "<P>/.polaris/wt/T-1" && git fetch && git rebase main
cd <P>/.polaris/wt/T-1/sub && git rebase --continue
git -C .polaris/wt/T-1 merge main
Set-Location .polaris/wt/T-1 && git merge main
cd .polaris/wt/T-1 && git merge main 2>&1 | tail -3
# --- DENY, unchanged: another branch's switch, the wrong branch, the primary, any doubt ---
git -C .polaris/wt/T-1 rebase --onto main x
git -C .polaris/wt/T-1 rebase main other
cd .polaris/wt/T-2 && git merge main
cd .polaris/wt/T-9 && git merge main
git merge main
cd .polaris/wt/T-1 && git merge main && git checkout main
cd .polaris/wt/T-1 && git merge main && rm -rf .polaris
cd .polaris/wt/T-1/../../.. && git merge main
cd .polaris/wt/T-1 && git merge $(git checkout x)
cd .polaris/wt/T-1 && cd .. && git merge main
cd .polaris/wt/T-1; git merge main
cd .polaris/wt/T-1 && git fetch || git merge main
Set-Location .polaris/wt/T-1; git merge main
git -C .polaris/wt/T-1 -c core.worktree=. merge main
CASES
# the JSON layer: the allowed line is silence on stdout, exactly like every other allow
o="$(printf '{"cwd":"%s","tool_name":"Bash","tool_input":{"command":"cd .polaris/wt/T-1 && git merge main"}}' "$P" | bash "$H")"
printf 'wt-own json: [%s]\n' "$o"
# the watchdog reason with a double quote in it (a learned prefix): bash <= 4.2 left a backslash before
# the ' from a quoted ${//} operand — an invalid JSON escape. Now a plain ' with no backslash.
mkdir -p "$P/.polaris/bg"; printf 'say "hi"\t200\n' > "$P/.polaris/bg/long.tsv"
o="$(printf '{"cwd":"%s","tool_name":"Bash","tool_input":{"command":"say \\"hi\\" now"}}' "$P" | bash "$H")"
printf 'quote-json: %s\n' "${o#*permissionDecisionReason\":\"}"
case "$o" in *\\\'*) echo 'quote-json: INVALID backslash-quote';; *) echo 'quote-json: no backslash-quote';; esac
# kit-gaps § 4.1 (T-429, appended): gate 3b also lets cherry-pick, reset, restore and stash through when
# their OWN directory is the task worktree on feat/<ID> — a subagent builder brings a commit into its own
# worktree. The primary, another branch's worktree, and switch/checkout stay denied.
while IFS= read -r c; do
  [ -z "$c" ] && continue
  case "$c" in '#'*) continue;; esac
  printf 'wt-own2:%s  %s\n' "$(bash "$H" --test "$P|${c//<P>/$P}")" "$c"
done <<'CASES'
# --- ALLOW: feat/<ID>'s own worktree ---------------------------------------------
cd .polaris/wt/T-1 && git cherry-pick X
git -C .polaris/wt/T-1 cherry-pick X
git -C .polaris/wt/T-1 reset --hard
git -C .polaris/wt/T-1 stash
git -C .polaris/wt/T-1 stash pop
git -C .polaris/wt/T-1 restore .
cd <P>/.polaris/wt/T-1 && git reset --hard HEAD~1
# --- DENY: the primary, another branch's worktree, a switch, a chained switch ----
git cherry-pick X
git -C . reset --hard
git stash
git -C .polaris/wt/T-2 cherry-pick X
git -C .polaris/wt/T-2 reset --hard
git -C .polaris/wt/T-2 stash
cd .polaris/wt/T-2 && git cherry-pick X
git -C .polaris/wt/T-1 switch main
git -C .polaris/wt/T-1 checkout main
cd .polaris/wt/T-1 && git cherry-pick X && git switch main
cd .polaris/wt/T-1; git cherry-pick X
git -C .polaris/wt/T-1 branch -D feat/T-1
git -C .polaris/wt/T-1 clean -fdx
CASES
rm -rf "$WT"
# kit-gaps § 4.2/§ 4.3 (T-429): `git branch -D feat/<ID>` alone, its card in done/ and no worktree → allow;
# anything else in the branch class keeps denying, now with its own message. A plain fixture folder (not a
# repo): T-1 done, no worktree · T-2 done, worktree present · T-3 only in ready/.
BF="$(mktemp -d)"; mkdir -p "$BF/ops/board/done" "$BF/ops/board/ready" "$BF/.polaris/wt/T-2"
: > "$BF/ops/board/done/T-1.md"; : > "$BF/ops/board/done/T-2.md"; : > "$BF/ops/board/ready/T-3.md"
while IFS= read -r c; do
  [ -z "$c" ] && continue
  case "$c" in '#'*) continue;; esac
  printf 'branch:%s  %s\n' "$(bash "$H" --test "$BF|$c")" "$c"
done <<'CASES'
git branch -D feat/T-1
git branch -D feat/T-2
git branch -D feat/T-3
git branch -D feat/T-9
git branch -D topic
git branch -m feat/T-1 x
git branch -M feat/T-1 x
git branch -D feat/T-1 feat/T-3
git branch -D feat/T-1 && git switch main
git branch -D feat/T-1 2>&1
git branch -D feat/../T-1
CASES
o="$(printf '{"cwd":"%s","tool_name":"Bash","tool_input":{"command":"git branch -D feat/T-3"}}' "$BF" | bash "$H")"
printf 'branch json: %s\n' "${o#*permissionDecisionReason\":\"}"
o="$(printf '{"cwd":"%s","tool_name":"Bash","tool_input":{"command":"git branch -D feat/T-1"}}' "$BF" | bash "$H")"
printf 'branch json allow: [%s]\n' "$o"
rm -rf "$BF"
printf 'pinned-branch-lines: %s\n' "$(grep -c 'a branch can hold work no card has landed' "$H")"
# --- 7.4.0 review-gate § 12.1: the review guard is called first (its own golden: review-guard) ---------
RG="$(mktemp -d)"
o="$(printf '{"session_id":"s","cwd":"%s","tool_name":"Bash","tool_input":{"command":"bash ops/polaris audit X-1 --review --clean"},"agent_id":"a","agent_type":"polaris-reviewer"}' "$RG" | bash "$H" 2>/dev/null)"
r="${o#*permissionDecisionReason\":\"}"; printf 'review guard first: %s\n' "${r%%—*}"
o="$(printf '{"session_id":"s","cwd":"%s","tool_name":"Bash","tool_input":{"command":"rm .polaris/agents/T-1.tsv"}}' "$RG" | bash "$H" 2>/dev/null)"
r="${o#*permissionDecisionReason\":\"}"; printf 'agents dir: %s\n' "${r%%\"*}"
o="$(printf '{"session_id":"s","cwd":"%s","tool_name":"Bash","tool_input":{"command":"bash ops/polaris status"}}' "$RG" | bash "$H" 2>&1)"
printf 'a polaris call the guard does not judge: [%s]\n' "$o"
rm -rf "$RG"
