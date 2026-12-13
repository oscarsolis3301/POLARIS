# 7.4.0 no-dead-ends: the close says a plan "has an approval on record" (was "is already approved on record",
# no-dead-ends-amend-T-475 § 5); case 7 greps the new words, its meaning unchanged.
# decision-close — 7.4.0 one-decision § 4 (finish) as amended by one-decision-amend-T-483, and § 6, T-483:
# the close lists every OPEN decision as `⛔ needs you: decision <DID> — <question> — type in this chat:
# <the full line>` (never a bare go, amend § 1), names the re-open command for a decision opened in another
# session, shows the newest relay row under it with control characters removed (amend § 3), lists a plan
# whose record the LANDING CHECK accepts without ⛔ (amend § 2), and prints the `parked for you:` block only
# where kit/ops/VERSION exists. An empty approvals file or a malformed decision file never stops the close.
#
# Cases: 0 no decision, no kit/ops/VERSION → nothing new · 1 END TO END: a real choice opened by
# `defer --ask … --option`, read by `next`, listed by the close (zero plan decisions) · 2 one plan decision
# (real `defer --ask --plan`) → its full line · 3 two plan decisions → each full line · 4 a risk choice with
# two relay rows, the newest carrying an ESC and a CR → the newest, cleaned · 5 a decision opened in another
# session → the re-open lines · 6 an empty approvals file and a malformed decision file → finish still ends
# with its verdict line (its exit code pinned) · 7 the rule, not a source list: for a record of each source
# (plan, auto, hand, typed), the close's "has an approval on record" agrees with plan_covers on a high-risk card of
# that plan (`agree: yes` before and after `typed` reaches the landing check) · 8 an answered choice leaves
# the list · 9 kit/ops/VERSION present → the parked block.
#
# HERMETIC: a throwaway repo with its own board and no remote, HOME/USERPROFILE faked, made-up names only.
# The random part of each id prints as `rrrr`. Relay rows, cards and plan records are written by hand (data shape).
unset CLAUDE_CODE_SESSION_ID CLAUDE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT POLARIS_HOME CLAUDE_CONFIG_DIR
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'cd /; rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_HEAVY_DIR="$FIX/heavy"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\n' > ops/CONVENTIONS.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
D="ops/board/decisions"
mask() { sed -E -e 's/D-([0-9]+)-[a-z2-7]{4}/D-\1-rrrr/g'; }
did() { ls "$D" | grep "^D-$1-" | sed 's/\.tsv$//'; }   # did <n> — the full id of decision <n>
F() { bash "$KIT" finish 2>&1 | grep -E "^(⛔ needs you: decision|decision D-|   then type the answer line|   relayed: |parked for you:|- a decision relayed|this run's yes covered:|## What your yes covers|- nothing beyond)" | mask; }
export CLAUDE_CODE_SESSION_ID=dc-sid

echo '== 0. no decision, not the kit repo: nothing new =='
F; echo "(end)"

echo '== 1. end to end: a real choice, read by next, listed by the close =='
bash "$KIT" defer --ask -m "which colour for the header?" --option red=Red --option blue=Blue 2>&1 | mask
bash "$KIT" next 2>&1 | grep 'decision open:' | mask
F

echo '== 2. one plan decision: its full line, never a bare go =='
bash "$KIT" defer --ask --plan walk -m "Approve plan walk?" 2>&1 | head -1 | mask
F

echo '== 3. two plan decisions: each full line =='
bash "$KIT" defer --ask --plan trail -m "Approve plan trail?" >/dev/null 2>&1
F | grep 'plan'

echo '== 4. a risk choice with two relay rows: the newest is shown, control characters removed =='
bash "$KIT" defer --ask -m "merge the change now?" --option now=Now --option later=Later >/dev/null 2>&1
D4="$(did 4)"
printf 'relay\t1700000100\tnow\tbridge:session_leadA\t2026-01-01T00:01:40Z\t2026-01-01\tsoon please\n' >> "$D/$D4.tsv"
printf 'relay\t1700000200\tnow\tbridge:session_leadB\t2026-01-01T00:03:20Z\t2026-01-01\tmerge \033[2Kit now\r\n' >> "$D/$D4.tsv"
F | grep -A1 'decision D-4-' | od -c | grep -cE '033|\\r' | sed 's/^/rows with an escape or CR byte: /'
F | grep -A1 'decision D-4-'

echo '== 5. a decision opened in another session: the re-open lines =='
CLAUDE_CODE_SESSION_ID=other-sid bash "$KIT" defer --ask -m "which font?" --option serif=Serif --option sans=Sans >/dev/null 2>&1
F | grep -A1 'decision D-5-'

echo '== 6. an empty approvals file and a malformed decision file: finish still ends with its verdict =='
mkdir -p ops/board/approvals; : > ops/board/approvals/walk.tsv
printf 'open\tnot-an-epoch\n' > "$D/D-9-zzzz.tsv"
OUT="$(bash "$KIT" finish 2>&1)"; echo "finish rc=$?"
printf '%s\n' "$OUT" | grep -E '^⛔ needs you: decision D-2-' | mask
printf '%s\n' "$OUT" | grep -cE '^(⛔|✅) finish: ' | sed 's/^/verdict lines: /'
printf '%s\n' "$OUT" | grep -c 'D-9-' | sed 's/^/malformed listed: /'

echo '== 7. the rule: for each source the close and the landing check agree =='
for src in plan auto hand typed; do
  printf -- '---\nid: T-%s\ntitle: t\npoints: 1\nplan: p-%s\nrisk: high\nstatus: review\napproved: []\nfiles_owned:\n  - src/%s.txt\n---\n' \
    "$src" "$src" "$src" > "ops/board/review/T-$src.md"
  printf 'approved\t1700000300\t%s\tdc-sid\tt\t2026-01-01\tyes\nsession\tdc-sid\t2026-01-01\ncard\tT-%s\tdc-sid\t2026-01-01\n' \
    "$src" "$src" > "ops/board/approvals/p-$src.tsv"
  bash "$KIT" defer --ask --plan "p-$src" -m "Approve plan p-$src?" >/dev/null 2>&1
done
OUT="$(bash "$KIT" finish 2>&1)"
for src in plan auto hand typed; do
  ap=no; cv=no
  printf '%s\n' "$OUT" | grep -q "plan p-$src has an approval on record" && ap=yes
  printf '%s\n' "$OUT" | grep -q "needs you: plan p-$src " || cv=yes
  if [ "$ap" = "$cv" ]; then echo "$src: agree: yes"; else echo "$src: agree: no (close $ap, landing check $cv)"; fi
done
rm -f ops/board/review/T-*.md

echo '== 8. an answered choice leaves the list =='
printf 'answer\t1700000400\tred\towner\t2026-01-01T00:06:40Z\t2026-01-01\tred it is\n' >> "$D/$(did 1).tsv"
F | grep -c 'D-1-'

echo '== 9. the kit repo (kit/ops/VERSION): the parked block =='
mkdir -p kit/ops; echo 7.4.0 > kit/ops/VERSION
F | grep -A1 '^parked for you:'
