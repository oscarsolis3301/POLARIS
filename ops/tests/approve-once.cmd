# approve-once — one yes runs the whole plan, end to end (ops/contracts/approve-once.md, Executable
# checks `approve-once`; § 2.1 new writes the record, § 2.2 approve --plan, § 3 plan_covers, § 4 handoff).
# 7.4.0 approve-once: new golden. HERMETIC, the away-yes pattern: a throwaway repo under mktemp -d with the
# kit INSTALLED in it, so every command runs the fixture's own ops/polaris; default landing (self); HOME,
# USERPROFILE and POLARIS_AWAKE_HOME faked; the golden writes the presence hook's session mark itself
# (`<epoch>` = the plan approved in plan mode, `<epoch> auto` = an auto-mode run) and the mode file.
# Every card has its own plan and its own new folder, so each land is its run's last lane out.
# Pinned, and nowhere an `approve` call or a prompt:
# 1. here (mode default): the mark → `new` files a plan's first card (the record is created) → a later
#    `new` files a risk: high card with needs: [schema] → the first card lands mid-wave, then the high
#    card's handoff prints § 4's approved: line and it lands, seals, both reach done/; no approve event,
#    no approved: entry stamped.
# 2. the same in auto mode (`<epoch> auto`, mode auto): needs: no longer limits auto mode to merge.
# 3. a `handoff --hold` card filed with no mark stays in review/ held across `approve --plan`, run once
#    (it writes the record, source hand, and the card's row) and again; its hold and Notes line are § 4's,
#    nothing lands. (7.3.1's approve --plan stamped `merge` and lifted the hold: the card landed.)
# 4. autonomy: standard: `new` writes no record and the handoff sets the card aside with § 4's line.
# Review round 1 (T-436): 5. a review/ sibling whose Notes line starts `held: yes` is no hold — it is
#    covered and beating, so it still holds back the seal (the hold is read from the front matter only);
# a real front-matter hold does not (case 3's sibling seals past it); 6. the approved: line is printed
#    only once the land went through (case 6 rewritten in review round 2, see above).
# No sha, path or time is printed; the record's epoch, who and date are masked.
# 7.4.0 review-gate (T-445): a risk: high card lands only past a clean review of exactly the tree it lands
# (review-gate.md § 4), and a review is recorded only on a handed-off card (§ 3.3), so a covered card's
# handoff now prints T-446's wait line (`review: <ID> waits in review/ — no review yet …`, pinned) instead
# of § 4's approved: line. A separate reviewer then reads it from the primary (`audit <ID> --review --show`, `--clean --tree
# <id>`) and the integrator lane lands it: `land`, and — when no other card of its plan waits in ready/
# or (unheld) in review/ — `seal` and `done` for every landed card, as the self-land tail did.  The
# lane's own `land` prints § 4's approved: line and writes the one away-yes event once the land went
# through (amend-T-445 § 9). Case 6 (round 2) is the whole unattended path with no landing command from
# the owner: handoff (the wait line) → a clean review → the branch moves, `next` sends it back to the
# reviewer and the lane's land is refused with no approved: line and no event → read again, `next` names
# the lane, which lands it: ONE approved: line, ONE event, the card in done/ after the seal.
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
mkdir -p "$SD" .polaris/drafts
draft() { # draft <name> <plan> <risk> [<needs>] — a card owning <name>/<name>.txt, a folder of its own
  nd=""; [ -n "${4:-}" ] && nd="needs: [$4]
"
  printf -- '---\ntitle: change %s\nplan: %s\npoints: 1\nrisk: %s\nfiles_owned:\n  - %s/%s.txt\ndepends_on: []\ncontract: ops/contracts/fix.md\n%sapproved: []\nverify: []\n---\n## Why\nfixture\n' "$1" "$2" "$3" "$1" "$1" "$nd" > ".polaris/drafts/$1.md"
}
mark() { # mark <sid> <mode> [auto] — what the presence hook writes when the owner approves (or auto mode arms)
  printf '%s\n' "$2" > "$SD/$1.mode"
  printf '%s%s\n' "$(date +%s)" "${3:+ $3}" > "$SD/$1.approved"
}
record() { # record <slug> — the plan record, epoch, who and date masked
  sed -E 's/\t[0-9]+\t(plan|auto|hand)\t/\tEPOCH\t\1\t/; s/\t[0-9]{4}-[0-9]{2}-[0-9]{2}/\tDATE/; s/^(approved\tEPOCH\t[a-z]+\t[^\t]*\t)[^\t]*/\1WHO/' "ops/board/approvals/$1.tsv" 2>/dev/null | tr '\t' '|' | sed 's/^/  /'
  [ -f "ops/board/approvals/$1.tsv" ] || echo "  (no record)"
}
col() { f="$(ls ops/board/*/"$1".md 2>/dev/null | head -1)"; f="${f%/*}"; echo "${f##*/}"; }
ship() { # ship <ID> <name> [--hold] — claim, one commit in the worktree, handoff from inside it
  bash ops/polaris claim "$1" >/dev/null 2>&1
  ( cd ".polaris/wt/$1" && mkdir -p "$2" && echo y > "$2/$2.txt" && git add -A && git commit -qm "change $2" ) >/dev/null 2>&1
  out="$(cd ".polaris/wt/$1" && bash ops/polaris handoff "$1" $3 2>&1)"; echo "  handoff rc=$?"
  J="$(printf '%s\n' "$out" | tr -d '\r' | sed -n 's/^   collect: bash ops\/polaris bg wait \(seal-[0-9-]*\)$/\1/p' | tail -1)"
  if [ -n "$J" ]; then bash ops/polaris bg wait "$J" --done >/dev/null 2>&1; out="$out
$(tr -d '\r' < ".polaris/bg/$J/log" 2>/dev/null)"; fi
  printf '%s\n' "$out" | grep -E '^(approved: |set aside: |held: |⛔)' | sed 's/^/  /'
  printf '%s\n' "$out" | grep '^review: .* waits in review/' | sed 's/^/  /'
  if [ -z "${NOLANE:-}" ] && printf '%s\n' "$out" | grep -q '^review: .* waits in review/'; then lane "$1"; fi
  echo "  landed: $(printf '%s\n' "$out" | grep -c "^✅ landed $1 on ")"
  tally "$1"
}
review() { # review <ID> — a separate reviewer reads the card from the primary and records one clean round
  bash ops/polaris audit "$1" --review --tree "$(bash ops/polaris audit "$1" --review --show 2>/dev/null | sed -n 's/^tree-id: //p')" --clean >/dev/null 2>&1
  echo "  review $1: rc=$?"
}
lane() { # lane <ID> — the review, then the integrator lane; its output joins $out
  local pl f busy="" l
  review "$1"
  l="$(bash ops/polaris land "$1" 2>&1)"
  pl="$(sed -n 's/^plan: //p' "ops/board/review/$1.md")"
  for f in ops/board/ready/*.md ops/board/review/*.md; do
    [ -f "$f" ] && [ "${f##*/}" != "$1.md" ] && grep -qx "plan: $pl" "$f" || continue
    case "$f" in */review/*) awk '/^---/{n++; next} n==1 && /^held:/{h=1} END{exit !h}' "$f" && continue
      git log --all --format=%s | grep -qF "[$(basename "$f" .md)]" && continue;; esac   # held, or already landed
    busy=1
  done
  if [ -z "$busy" ]; then
    l="$l
$(bash ops/polaris seal 2>&1)"
    for f in ops/board/review/*.md; do [ -f "$f" ] && l="$l
$(bash ops/polaris done "$(basename "$f" .md)" 2>&1)"; done
  fi
  out="$out
$l"
}
tally() { # tally <ID> — where the card is, its hold, entries, and whether its commit is on main
  c="$(col "$1")"
  echo "  column: $c · held: $(grep -c '^held:' "ops/board/$c/$1.md") · stamped entries: $(grep -c ' — [^,]*, [0-9-]*: plan ' "ops/board/$c/$1.md") · on main: $(git log --format=%s main | grep -cF "[$1]")"
}
echo "installed: $([ -f ops/polaris ] && echo yes || echo no)"

echo "== 1. here: the plan approved in plan mode, cards filed before and after, no approve call"
export CLAUDE_CODE_SESSION_ID=ao-here
mark ao-here default
echo "presence: $(bash ops/polaris presence | head -1)"
draft p1 here normal; draft p2 here high schema
bash ops/polaris new .polaris/drafts/p1.md 2>&1 | sed 's/^/  /'
bash ops/polaris new .polaris/drafts/p2.md 2>&1 | sed 's/^/  /'
echo "record here:"; record here
ship T-001 p1
ship T-002 p2
echo "  the first card, after the high card's seal:"; tally T-001

echo "== 2. auto mode: the run armed with no plan shown, a risk: high card with needs: [schema]"
export CLAUDE_CODE_SESSION_ID=ao-auto
mark ao-auto auto auto
echo "presence: $(bash ops/polaris presence | head -1)"
draft q1 run high schema
bash ops/polaris new .polaris/drafts/q1.md 2>&1 | sed 's/^/  /'
echo "record run:"; record run
ship T-003 q1

echo "== 3. a held card stays held across approve --plan, run once and again"
export CLAUDE_CODE_SESSION_ID=ao-hold   # no mark in this session: new writes no record, approve --plan writes it
draft r1 hold high; draft r2 hold high
bash ops/polaris new .polaris/drafts/r1.md .polaris/drafts/r2.md 2>&1 | sed 's/^/  /'
ship T-004 r1 --hold
grep -E '^- held: ' ops/board/review/T-004.md | sed 's/^/  note: /'
for n in once again; do
  out="$(env -u CLAUDE_CODE_SESSION_ID bash ops/polaris approve --plan hold -m "the owner's yes, $n" 2>&1)"; echo "  approve --plan ($n) rc=$?"
  printf '%s\n' "$out" | grep -E '^(✅ approved plan|⛔)' | sed 's/^/  /'
  echo "  landing lines: $(printf '%s\n' "$out" | grep -c 'landing: self — continuing into land')"
  tally T-004
done
echo "record hold:"; record hold
echo "  a real front-matter hold does not hold back the seal: r2 lands and seals, T-004 stays"
ship T-005 r2
echo "  sealed: $(printf '%s\n' "$out" | grep -cE '^✅ sprint [0-9]+ (re-)?sealed — ') · mid-wave: $(printf '%s\n' "$out" | grep -c 'mid-wave lands never seal')"
tally T-004

echo "== 4. autonomy: standard: no record, the card is set aside"
printf 'test: true\nautonomy: standard\n' > ops/CONVENTIONS.md
export CLAUDE_CODE_SESSION_ID=ao-std
mark ao-std default
draft s1 std high
bash ops/polaris new .polaris/drafts/s1.md 2>&1 | sed 's/^/  /'
echo "record std:"; record std
ship T-006 s1
printf 'test: true\n' > ops/CONVENTIONS.md

echo "== 5. a Notes line that starts held: yes is no hold: the sibling still holds back the seal"
export CLAUDE_CODE_SESSION_ID=ao-pair
mark ao-pair default
draft u1 pair high; draft u2 pair normal
bash ops/polaris new .polaris/drafts/u1.md .polaris/drafts/u2.md 2>&1 | sed 's/^/  /'
printf 'test: true\nlanding: integrator\n' > ops/CONVENTIONS.md
ship T-008 u2
printf 'test: true\n' > ops/CONVENTIONS.md
printf 'held: yes\n' >> ops/board/review/T-008.md
echo "  T-008 front matter held: $(awk '/^---/{n++; next} n==1 && /^held:/' ops/board/review/T-008.md | wc -l | tr -d ' ') · lines starting held: $(grep -c '^held:' ops/board/review/T-008.md)"
ship T-007 u1
echo "  sealed: $(printf '%s\n' "$out" | grep -cE '^✅ sprint [0-9]+ (re-)?sealed — ') · mid-wave: $(printf '%s\n' "$out" | grep -c 'mid-wave lands never seal')"

echo "== 6. the approved: line is printed only once the land went through — the owner types nothing"
export CLAUDE_CODE_SESSION_ID=ao-lane
mark ao-lane default
draft x1 lane high
bash ops/polaris new .polaris/drafts/x1.md 2>&1 | sed 's/^/  /'
ev() { grep -c '"ev":"away-yes"' ops/board/EVENTS.ndjson || true; }
nx() { bash ops/polaris next 2>&1 | grep -E '^(integrate|review |finish)|review/: |waiting for review' | sed 's/^ *//' | tr '\n' '|' | sed 's/|$//'; }
e0="$(ev)"
NOLANE=1 ship T-009 x1
review T-009
( cd .polaris/wt/T-009 && echo late > x1/x1.txt && git commit -qam "a late change" ) >/dev/null 2>&1
echo "  the branch moved after the review — next: $(nx)"
out="$(bash ops/polaris land T-009 2>&1)"; echo "  land rc=$?"
printf '%s\n' "$out" | grep -E '^(⛔ land refused|approved: )' | sed 's/^/  /'
echo "  approved lines: $(printf '%s\n' "$out" | grep -c '^approved: ') · away-yes events: $(( $(ev) - e0 ))"
review T-009
echo "  read again — next: $(nx)"
out="$(bash ops/polaris land T-009 2>&1; bash ops/polaris seal 2>&1; bash ops/polaris done T-009 2>&1)"
printf '%s\n' "$out" | grep -E '^(✅ landed T-009|approved: )' | sed -e 's/ on integrate\/[0-9-]* — .*//' -e 's/^/  /'
echo "  approved lines: $(printf '%s\n' "$out" | grep -c '^approved: ') · away-yes events: $(( $(ev) - e0 ))"
tally T-009

echo "== nobody typed approve for a card"
echo "approve events: $(grep -c '"ev":"approve"' ops/board/EVENTS.ndjson) · approve-plan events: $(grep -c '"ev":"approve-plan"' ops/board/EVENTS.ndjson) · away-yes events: $(grep -c '"ev":"away-yes"' ops/board/EVENTS.ndjson)"
