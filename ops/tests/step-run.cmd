# step-run — release steps the plan's one yes covers (ops/contracts/never-stall.md § 14.1).
# `step add` records a prod / publish / content step on a plan's board file (state recorded);
# `approve --plan` approves every row present at that moment in its one board commit; `step run` runs the
# approved rows in order as watched jobs step-<slug>-<n>, records done / failed: <rc>, and stops at the
# first failure; a failed row is retried before any later row (§ 18.2). Cases: auto-mode arming alone runs nothing · prod + publish + content approved → all run
# in order and are recorded · a row added after the approval waits · a failing command stops the rest ·
# a failed row is retried first and nothing runs past it.
# HERMETIC: one mktemp -d repo; HOME, USERPROFILE, CLAUDE_CONFIG_DIR, POLARIS_AWAKE_HOME and
# POLARIS_HEAVY_DIR inside it, POLARIS_PREFS= (machine layer off); no sha, time, pid or path printed.
# 7.4.0 approve-once: approve --plan prints § 2.2's line (`<m> card(s) on record — …`); a steps-only plan has 0.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
R="$FIX/repo"
export HOME="$FIX/home" USERPROFILE="$FIX/home" CLAUDE_CONFIG_DIR="$FIX/home/.claude" \
  POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_HEAVY_DIR="$FIX/heavy" POLARIS_PREFS=
unset CLAUDECODE CLAUDE_CODE_SESSION_ID POLARIS_LAUNCHER POLARIS_LAZY POLARIS_ROOT
mkdir -p "$HOME/.claude"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t
  echo x > a.txt; git add -A; git commit -qm init
  bash "$KIT" init-board
  git add -A; git commit -qm board
  printf 'autonomy: trusted\n' > ops/CONVENTIONS.md
) >/dev/null 2>&1
cd "$R"
P() { bash "$KIT" "$@" > "$FIX/o" 2>&1; RC=$?; grep -E 'release step|nothing approved|approved plan|^   \+ |⛔|usage' "$FIX/o" \
  | grep -v ' full log: ' | sed -E 's/^(✅ |   )//; s/approved: [^,]+, [0-9-]+/approved: WHO, DATE/'; }
L() { bash "$KIT" step list "$1" 2>&1 | sed -E 's/approved: [^,]+, [0-9-]+/approved: WHO, DATE/'; }
snap() { { find ops/board -type f | sort | xargs cat; git rev-parse -q --verify refs/heads/polaris/board || echo noref; } 2>/dev/null | cksum; }

echo '== refusals write nothing'
b="$(snap)"
P step add rel --kind prod -m "migrate the production database"; echo "   rc=$RC"
P step add rel --kind deploy -m "x" -- true
P step add rel --kind publish -- true
[ "$b" = "$(snap)" ] && echo "   board identical" || echo "   board CHANGED"

echo '== record three steps'
P step add rel --kind prod -m "migrate the production database" -- 'echo prod >> order.txt'
P step add rel --kind publish -m "upload the build and tag it" -- 'echo publish >> order.txt'
P step add rel --kind content -m "the What's New text ships as drafted"
L rel

echo '== auto-mode arming alone runs nothing'
mkdir -p .polaris/run
printf '1 auto\n\nreentries 0\n' > .polaris/run/s1.approved; : > .polaris/run/s1.armed; printf 'auto\n' > .polaris/run/s1.mode
CLAUDE_CODE_SESSION_ID=s1 P step run rel
[ -f order.txt ] && echo "   ran: $(tr '\n' ' ' < order.txt)" || echo "   nothing ran"
L rel | awk '{ print $4 }' | sort | uniq -c | sed 's/^ */   /'
rm -f .polaris/run/s1.*

echo '== approve --plan approves every row present, in one commit'
P approve --plan rel -m "the release plan, approved"
git log -1 --format=%s refs/heads/polaris/board
L rel

echo '== a row added after the approval waits'
P step add rel --kind content -m "a late screenshot" -- 'echo late >> order.txt'
L rel | tail -1

echo '== step run: approved rows in order, recorded'
P step run rel; echo "   rc=$RC"
echo "   ran: $(tr '\n' ' ' < order.txt)"
L rel
git log -3 --format=%s refs/heads/polaris/board | sort
echo '-- again: nothing left to run'
P step run rel

echo '== a failing command stops the rest'
P step add fail --kind prod -m "a deploy that fails" -- 'exit 3'
P step add fail --kind publish -m "never reached" -- 'echo never >> order.txt'
P approve --plan fail -m "yes"
P step run fail; echo "   rc=$RC"
grep -c never order.txt
L fail

echo '== a failed row is retried first: nothing runs past a standing failure (never-stall § 18.2)'
P step add retry --kind prod -m "a check that fails until ok.txt exists" -- 'test -f ok.txt && echo one >> retry.txt'
P step add retry --kind publish -m "second" -- 'echo two >> retry.txt'
P step add retry --kind content -m "third" -- 'echo three >> retry.txt'
P approve --plan retry -m "yes"
P step run retry; echo "   rc=$RC"
L retry
echo '-- run again, still failing: row 1 is retried, rows 2 and 3 do not run'
P step run retry; echo "   rc=$RC"
[ -f retry.txt ] && echo "   ran: $(tr '\n' ' ' < retry.txt)" || echo "   nothing ran past it"
L retry
echo '-- the cause fixed: row 1 retried, then 2 and 3, in order'
: > ok.txt
P step run retry; echo "   rc=$RC"
echo "   ran: $(tr '\n' ' ' < retry.txt)"
L retry
