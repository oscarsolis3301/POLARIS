# away-yes — away, the approved plan's yes is the yes (ops/contracts/away.md § 4, § Executable checks B3).
# HERMETIC: a throwaway repo under mktemp -d with the kit INSTALLED in it, so every command runs the
# fixture's own ops/polaris; default landing (self). HOME, USERPROFILE and POLARIS_AWAKE_HOME are faked
# together and the golden writes the two state files itself to play "away" and "here". A plan is bound
# two ways: `approve --plan <slug>` in the session after the approval, and `new` filing a task of the
# plan in the session after the approval (§ 4). The first cases file their tasks from ANOTHER session,
# so `approve --plan` alone binds there. Pinned: away + a bound risk: high task ⇒ its handoff writes the
# `merge` entry ending `approved plan, owner away`, prints the `away:` line, records one away-yes event
# and self-lands (plan_covers passed) · `default` mode ⇒ no entry, today's refusal · a slug never bound
# ⇒ no entry · a hand entry on the task ⇒ no away entry, the hand yes covers and it self-lands (never-stall § 17.1) · `autonomy: standard` ⇒ no entry · `claim` never
# binds · `new` binds: a task filed after the approval with no `approve --plan` at all is covered, one
# filed before the approval is not.
# `landed:` counts the land line every land prints, whichever tail follows it; `sealed:` pins that
# tail (hour.md § 7): a lane whose plan still has cards in ready/ lands mid-wave (0), and a lane whose
# only leftovers belong to other plans is the last lane out and seals the wave (1).
# No sha, path or time is printed: the entry's actor and date are masked.
# 7.4.0 approve-once: `new` after the approval now also prints the one stderr `approved: plan <slug> — …`
# line as it writes the plan record (ops/contracts/approve-once.md § 2.1); nothing else moved.
# 7.4.0 approve-once (amend-T-434): an unbound plan-mode mark creates a record only within 2 hours of its
# epoch; this golden's marks carry fixed epochs, so it sets the golden-only override POLARIS_MARK_FRESH_S high.
# 7.4.0 approve-once (T-436, § 2.2 and § 4): handoff stamps nothing. A risk: high card its plan's record
# lists prints `approved: <ID> lands on plan <slug>'s approval (risk: high) — the close names it` and lands,
# here or away, auto or not — so the "here" card and the auto-mode needs: delete card now land, and no
# entry is ever stamped (entries stay as filed). A card the record does not cover is set aside with § 4's
# line instead of the old refusal. approve --plan writes the record (§ 2.2's output line); cards a c d e
# are now filed in the approving session (a card filed from another session is not covered, § 2.1 step 5),
# so b's refusal is new's `⚠ … plan b needs its own yes` line. The auto-mode cards own more/<s>.txt, a fresh
# folder: a src/ card would share src/CLAUDE.md with the set-aside T-007 and wait in backlog/.
# 7.4.0 review-gate (T-445): a risk: high card lands only past a clean review of exactly the tree it lands
# (review-gate.md § 4), and a review is recorded only on a handed-off card (§ 3.3) — so a covered card's
# handoff can no longer land it: it waits in review/ (T-446's `review: <ID> waits in review/ — …` line), a
# separate reviewer then reads it from the primary (`audit <ID> --review --show`, `--clean --tree <id>`), and the
# integrator lane lands it (`land`; the last lane of its plan also `seal` and `done`), so `landed:` and
# `sealed:` keep their meaning. The first case pins the wait line itself.
# The lane's own `land` prints the approved: line and writes the one away-yes event once the land went
# through (amend-T-445 § 9), so `approved line:` and `events:` read as before; `self-land:` reads 0
# (handoff never tries), and the first case also pins `next` naming the lane after the review. No
# `approve` is typed for any card.
KIT_DIR="$(pwd)/kit"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
R="$FIX/repo"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"; mkdir -p "$HOME"
export POLARIS_MARK_FRESH_S=4000000000
unset POLARIS_SHA POLARIS_UPDATE_HINTS POLARIS_ROOT
export CLAUDE_CODE_SESSION_ID=away-yes-sid
ST="$HOME/.claude/polaris/model-state/$CLAUDE_CODE_SESSION_ID"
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
  D=.polaris/drafts; mkdir -p "$D"
  for s in seed a b c d e; do
    ap="[]"; pl=a; rk=high
    [ "$s" = d ] && ap="
  - merge — owner, 2026-01-01: I decide this one myself"
    [ "$s" = b ] && pl=b
    [ "$s" = seed ] && rk=normal
    printf -- '---\ntitle: change %s\nplan: %s\npoints: 1\nrisk: %s\nfiles_owned:\n  - src/%s.txt\ndepends_on: []\ncontract: ops/contracts/fix.md\napproved: %s\nverify: []\n---\n## Why\nfixture\n' "$s" "$pl" "$rk" "$s" "$ap" > "$D/$s.md"
  done
) >/dev/null 2>&1
cd "$R"
mkdir -p "${ST%/*}"
mask() { sed -e 's/— [^,]*, [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]:/— WHO, DATE:/'; }
entries() { # entries <ID> — the task's approved: entries, wherever it sits now
  f="$(ls ops/board/*/"$1".md 2>/dev/null | head -1)"
  awk '/^---/{n++; next} n==1 && /^approved:/{a=1; sub(/^approved:[ ]*/,""); if ($0!="") print "  " $0; next} n==1 && a && /^[ \t]*- /{print "  " $0; next} n==1 && a{a=0}' "$f" | mask
}
ship() { # ship <ID> <name> [<dir>] — claim, one commit in the worktree (<dir>/<name>.txt, src by default), handoff from inside it
  bash ops/polaris claim "$1" >/dev/null 2>&1
  ( cd ".polaris/wt/$1" && mkdir -p "${3:-src}" && echo y > "${3:-src}/$2.txt" && git add -A && git commit -qm "change $2" ) >/dev/null 2>&1
  out="$(cd ".polaris/wt/$1" && bash ops/polaris handoff "$1" 2>&1)"; echo "handoff rc=$?"
  # never-stall § 13.2: a due seal runs as its own job (seal-<date>) — collected here, so `sealed:`
  # reads the handoff and that job together and the next ship starts from the sealed board
  J="$(printf '%s\n' "$out" | tr -d '\r' | sed -n 's/^   collect: bash ops\/polaris bg wait \(seal-[0-9-]*\)$/\1/p' | tail -1)"
  if [ -n "$J" ]; then bash ops/polaris bg wait "$J" --done >/dev/null 2>&1; out="$out
$(tr -d '\r' < ".polaris/bg/$J/log" 2>/dev/null)"; fi
  HREF="$(printf '%s\n' "$out" | grep '^review: .* waits in review/' | head -1)"
  if printf '%s\n' "$out" | grep -q '^review: .* waits in review/'; then
    # the review the handoff could not have yet, then the integrator lane
    review "$1"
    NXL="$(bash ops/polaris next 2>&1 | sed -n 1p)"
    lane="$(bash ops/polaris land "$1" 2>&1)"
    pl="$(sed -n 's/^plan: //p' "ops/board/review/$1.md")"
    if ! grep -lx "plan: $pl" ops/board/ready/*.md >/dev/null 2>&1; then
      lane="$lane
$(bash ops/polaris seal 2>&1)
$(bash ops/polaris done "$1" 2>&1)"
    fi
    out="$out
$lane"
  fi
  echo "approved line: $(printf '%s\n' "$out" | grep -c '^approved: ')"
  printf '%s\n' "$out" | grep '^approved: ' | sed 's/^/  /'
  echo "refusal: $(printf '%s\n' "$out" | grep -c '^set aside: ')"
  printf '%s\n' "$out" | grep '^set aside: ' | sed 's/^/  /'
  echo "self-land: $(printf '%s\n' "$out" | grep -c 'landing: self — continuing into land')"
  echo "landed: $(printf '%s\n' "$out" | grep -c "^✅ landed $1 on ")"
  echo "sealed: $(printf '%s\n' "$out" | grep -cE '^✅ sprint [0-9]+ (re-)?sealed — ')"
  echo "entries:"; entries "$1"
}
review() { # review <ID> — a separate reviewer reads the card from the primary and records one clean round
  bash ops/polaris audit "$1" --review --tree "$(bash ops/polaris audit "$1" --review --show 2>/dev/null | sed -n 's/^tree-id: //p')" --clean >/dev/null 2>&1
  echo "review $1: rc=$?"
}
record() { # record <slug> — the plan record, epoch, who and date masked
  sed -E 's/\t[0-9]{10,}\t/\tEPOCH\t/; s/\t1\tplan\t/\tEPOCH\tplan\t/; s/\t[0-9]{4}-[0-9]{2}-[0-9]{2}/\tDATE/; s/^(approved\tEPOCH\t[a-z]+\t[^\t]*\t)[^\t]*/\1WHO/' "ops/board/approvals/$1.tsv" 2>/dev/null | tr '\t' '|' | sed 's/^/  /'
}
echo "installed: $([ -f ops/polaris ] && echo yes || echo no)"
echo "== the plan is approved in this session, and approve --plan a writes its record"
printf 'auto\n' > "$ST.mode"
printf '1\n' > "$ST.approved"
CLAUDE_CODE_SESSION_ID=away-yes-other bash ops/polaris new .polaris/drafts/seed.md 2>&1 | sed 's/^/  /'
bash ops/polaris approve --plan a -m "the plan, approved" 2>&1 | sed 's/^/  /'
echo "== a c d e (plan a) and b (plan b, never approved) filed after it, in this session"
bash ops/polaris new .polaris/drafts/a.md .polaris/drafts/b.md .polaris/drafts/c.md .polaris/drafts/d.md .polaris/drafts/e.md 2>&1 | sed 's/^/  /'
echo "bound slugs:"; sed -n '2,$p' "$ST.approved" | sed 's/^/  /'
echo "record a:"; record a
echo "record b:"; record b
echo "presence: $(bash ops/polaris presence | head -1)"
echo "== away, plan a recorded: the plan's yes is the yes"
ship T-002 a
echo "at its handoff, before the review: $HREF"
echo "after the review, next: $NXL"
echo "events: $(grep -c '"away-yes"' ops/board/EVENTS.ndjson 2>/dev/null)"
echo "== here (default mode), plan a recorded: the same line, it lands (presence is not read)"
printf 'default\n' > "$ST.mode"
ship T-004 c
printf 'auto\n' > "$ST.mode"
echo "== away, plan b never approved: set aside"
ship T-003 b
echo "== away, d carries a hand entry: it covers, d self-lands (never-stall 17.1)"
ship T-005 d
echo "== away, autonomy: standard: set aside"
printf 'test: true\nautonomy: standard\n' > ops/CONVENTIONS.md
ship T-006 e
echo "events: $(grep -c '"away-yes"' ops/board/EVENTS.ndjson 2>/dev/null)"
echo "== claim never binds: still only the approved plan"
echo "bound slugs:"; sed -n '2,$p' "$ST.approved" | sed 's/^/  /'
echo "== new binds: f filed before the approval, g after it, no approve --plan at all"
printf 'test: true\n' > ops/CONVENTIONS.md
rm -f "$ST.approved"
for s in f g; do
  printf -- '---\ntitle: change %s\nplan: %s\npoints: 1\nrisk: high\nfiles_owned:\n  - src/%s.txt\ndepends_on: []\ncontract: ops/contracts/fix.md\napproved: []\nverify: []\n---\n## Why\nfixture\n' "$s" "$s" "$s" > ".polaris/drafts/$s.md"
done
bash ops/polaris new .polaris/drafts/f.md 2>&1 | sed 's/^/  /'
printf '1\n' > "$ST.approved"
bash ops/polaris new .polaris/drafts/g.md 2>&1 | sed 's/^/  /'
echo "bound slugs:"; sed -n '2,$p' "$ST.approved" | sed 's/^/  /'
echo "presence: $(bash ops/polaris presence | head -1)"
echo "== away, g bound by new: the plan's yes is the yes"
ship T-008 g
echo "events: $(grep -c '"away-yes"' ops/board/EVENTS.ndjson 2>/dev/null)"
echo "== away, f filed before the approval: set aside"
ship T-007 f
echo "== away, g bound, h (plan g) has no approved: line at all: the record covers it, nothing is stamped, it lands"
grep -v '^approved:' .polaris/drafts/g.md | sed 's/change g/change h/; s#src/g.txt#src/h.txt#' > .polaris/drafts/h.md
bash ops/polaris new .polaris/drafts/h.md 2>&1 | sed 's/^/  /'
echo "approved line before: $(grep -c '^approved:' ops/board/ready/T-009.md)"
ship T-009 h
# never-stall § 11.3 (T-364): a run in auto mode with no approved plan is armed by the presence guard at
# its first new/claim/begin — <sid>.approved line 1 `<epoch> auto`. A risk: high card filed after that
# merges on the run's approval: a `merge` entry ONLY, the § 11.3 away: line, one away-yes event. A card
# filed before the arming is not bound, and a `needs: delete` card still waits for a human.
echo "== auto mode, no approval: i filed before the arming, then armed, then j and k (needs: delete)"
rm -f "$ST.approved"; printf 'auto\n' > "$ST.mode"
for s in i j k; do
  pl=run; nd=''; [ "$s" = i ] && pl=pre; [ "$s" = k ] && nd='needs:\n  - delete\n'
  printf -- "---\ntitle: change %s\nplan: %s\npoints: 1\nrisk: high\nfiles_owned:\n  - more/%s.txt\ndepends_on: []\ncontract: ops/contracts/fix.md\n${nd}approved: []\nverify: []\n---\n## Why\nfixture\n" "$s" "$pl" "$s" > ".polaris/drafts/$s.md"
done
bash ops/polaris new .polaris/drafts/i.md 2>&1 | sed 's/^/  /'
printf '1700000000 auto\n' > "$ST.approved"
bash ops/polaris new .polaris/drafts/j.md .polaris/drafts/k.md 2>&1 | sed 's/^/  /'
echo "bound slugs:"; sed -n '2,$p' "$ST.approved" | sed 's/^/  /'
echo "presence: $(bash ops/polaris presence | head -1)"
echo "== away by auto mode, j created during the run: lands on the run's approval"
ship T-011 j more
echo "events: $(grep -c '"away-yes"' ops/board/EVENTS.ndjson 2>/dev/null)"
echo "== k needs: delete: the run's record covers it too (auto mode no longer limits to merge)"
ship T-012 k more
echo "== i filed before the arming: set aside"
ship T-010 i more
echo "events: $(grep -c '"away-yes"' ops/board/EVENTS.ndjson 2>/dev/null)"
