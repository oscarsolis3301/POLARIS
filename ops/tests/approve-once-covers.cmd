# 7.4.0 approve-once: plan_covers and ask_approval_covers read the PLAN RECORD
# (ops/contracts/approve-once.md § 1 format, § 3 predicate, ops/contracts/approve-once-amend-T-435.md).
# A card its plan's record lists is covered for every scope it needs (merge for risk: high, need:<v>
# per needs:) with no approved: entry on it; a card the record does not list keeps the § 3 reason;
# autonomy: standard still refuses; a 7.3.1 stamped card still passes; a malformed record is no record.
# Review round 1 (amendment T-435): a `held: yes` card never reaches the record (a stamped merge still
# lifts the hold); the record clears an `ask` path only where an ask rule meets it and it is owned; the
# stale-tests (SURFACES) gate is never exempted by the record. The record is written BY HAND from the
# contract's format, never by `new`/`approve --plan`, so this golden does not depend on the writer
# card. HERMETIC: a mktemp -d repo, HOME faked, no session id; the live board is never touched.
unset CLAUDE_CODE_SESSION_ID
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home"
export POLARIS_AWAKE_HOME="$FIX/awake-home"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\nlanding: integrator\nautonomy: trusted\n' > ops/CONVENTIONS.md
  printf '# fixture contract\n' > ops/contracts/fix.md
  printf 'src/db/\task\t-\tschema changes wait for a human\nsrc/db2/\task\t-\tschema changes wait for a human\nsrc/g/\task\t-\tg waits for a human\nsrc/api/\task\t-\tapi waits for a human\n' >> ops/RULES.tsv
  printf 'src/api/\ttests/api/\t-\tapi tests\n' >> ops/SURFACES.tsv
  git add -A; git commit -qm board
  printf '# SPRINT 1 — one lane  capacity: 5\n' > ops/SPRINT.md
  mk() { # mk <id> <risk> <plan-line> <extra-lines> <owned> [column]
    printf -- '---\nid: %s\ntitle: fixture\ntype: feature\npoints: 1\nwsjf: 5\nrisk: %s\n%s%sowner: null\nbranch: null\nstatus: active\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - %s\nverify: []\n---\n## Why\nfixture.\n' "$1" "$2" "$3" "$4" "$5" > "ops/board/${6:-active}/$1.md"
  }
  P='plan: p
'
  NS='needs: [schema]
'
  mk T-1  high "$P" "$NS" src/db/
  mk T-2  high "$P" "$NS" src/db2/
  mk T-3  high 'plan: old
' 'approved:
  - merge — owner, 2026-12-01: plan old: approved
  - need:schema — owner, 2026-12-01: plan old: approved
needs: [schema]
' src/T-3.txt
  mk T-4  high 'plan: bad1
' '' src/T-4.txt
  mk T-5  high 'plan: bad2
' '' src/T-5.txt
  mk T-6  high 'plan: bad/slug
' '' src/T-6.txt
  mk T-7  high 'plan: bad3
' '' src/T-7.txt
  mk T-8  normal "$P" "$NS" src/T-8.txt
  mk T-9  normal "$P" "$NS" src/T-9.txt
  mk T-10 high "$P" '' src/T-10.txt
  mk T-11 high 'plan: q
' '' src/T-11.txt
  mk T-12 high 'plan:
' '' src/T-12.txt
  mk T-13 high '' '' src/T-13.txt
  mk T-14 high 'plan: bom
' '' src/T-14.txt
  mk T-15 high 'plan: nonl
' '' src/T-15.txt
  mk T-16 high 'plan: cr1
' '' src/T-16.txt
  mk T-17 high "$P" '' src/T-17.txt
  mk T-18 high "$P" '' 'src/g/*.py'
  mk T-19 high "$P" 'held: yes
approved:
  - src/db/ — owner, 2026-12-01: the schema part
' src/db/
  mk T-21 high "$P" 'held: yes
approved:
  - merge — owner, 2026-12-01: land it
' src/T-21.txt
  mk T-22 high 'plan: bad4
' '' src/T-22.txt
  mk T-23 high 'plan: bad5
' '' src/T-23.txt
  mk T-24 high "$P" '' src/T-24.txt
  mk T-25 normal "$P" '' src/api/ ready
  mk 100 high "$P" '' src/100.txt
  mkdir -p ops/board/approvals
  W='the owner approved the plan in this session'
  # p: approved row, a session row, blank + comment + unknown + CRLF lines readers ignore. It lists
  # T-1 (not T-10), T-20 (not T-2), T-11 (whose plan: is q), T-12 and T-13 (no plan: of their own),
  # "T-17 " with a trailing space, a 2-field row for T-24, 1e2 (not the card 100), and T-8 T-18
  # T-19 T-21 T-25.
  { printf 'approved\t1765500000\tplan\tsid-1\towner\t2026-12-12\t%s\nsession\tsid-1\t2026-12-12\n\n# a comment\nfuture\tT-2\n' "$W"
    printf 'card\tT-1\tsid-1\t2026-12-12\r\ncard\tT-8\tsid-1\t2026-12-12\ncard\tT-20\tsid-1\t2026-12-12\n'
    printf 'card\tT-11\tsid-1\t2026-12-12\ncard\tT-12\tsid-1\t2026-12-12\ncard\tT-13\tsid-1\t2026-12-12\n'
    printf 'card\tT-17 \tsid-1\t2026-12-12\ncard\tT-24\ncard\t1e2\tsid-1\t2026-12-12\n'
    printf 'card\tT-18\tsid-1\t2026-12-12\ncard\tT-19\tsid-1\t2026-12-12\ncard\tT-21\tsid-1\t2026-12-12\ncard\tT-25\tsid-1\t2026-12-12\n'
  } > ops/board/approvals/p.tsv
  printf 'approved\t1765500000\tplan\tsid-1\towner\t2026-12-12\t%s\ncard\tT-1\tsid-1\t2026-12-12\n' "$W" > ops/board/approvals/q.tsv
  # bad1: line 1 has 6 fields (no words) · bad2: line 1 is not the approved row · bad3: two approved
  # rows · bad4: line 1's words field is empty · bad5: an impossible date · bad/slug.tsv: a bad slug
  printf 'approved\t1765500000\tplan\tsid-1\towner\t2026-12-12\ncard\tT-4\tsid-1\t2026-12-12\n' > ops/board/approvals/bad1.tsv
  printf 'card\tT-5\tsid-1\t2026-12-12\napproved\t1765500000\tplan\tsid-1\towner\t2026-12-12\t%s\n' "$W" > ops/board/approvals/bad2.tsv
  printf 'approved\t1765500000\thand\t-\towner\t2026-12-12\tgo\napproved\t1765500001\thand\t-\towner\t2026-12-12\tgo\ncard\tT-7\t-\t2026-12-12\n' > ops/board/approvals/bad3.tsv
  printf 'approved\t1765500000\thand\t-\towner\t2026-12-12\t\ncard\tT-22\t-\t2026-12-12\n' > ops/board/approvals/bad4.tsv
  printf 'approved\t1765500000\thand\t-\towner\t2026-13-40\tgo\ncard\tT-23\t-\t2026-12-12\n' > ops/board/approvals/bad5.tsv
  mkdir -p ops/board/approvals/bad
  printf 'approved\t1765500000\thand\t-\towner\t2026-12-12\tgo\ncard\tT-6\t-\t2026-12-12\n' > ops/board/approvals/bad/slug.tsv
  # bom: a byte-order mark before line 1 (no record) · nonl: no final newline · cr1: CRLF on line 1
  printf '\357\273\277approved\t1765500000\thand\t-\towner\t2026-12-12\tgo\ncard\tT-14\t-\t2026-12-12\n' > ops/board/approvals/bom.tsv
  printf 'approved\t1765500000\thand\t-\towner\t2026-12-12\tgo\ncard\tT-15\t-\t2026-12-12' > ops/board/approvals/nonl.tsv
  printf 'approved\t1765500000\thand\t-\towner\t2026-12-12\tgo\r\ncard\tT-16\t-\t2026-12-12\n' > ops/board/approvals/cr1.tsv
) >/dev/null 2>&1
cd "$R"
cov() { # cov <label> <ID> — rc + the one reason line
  out="$(bash "$KIT" _plan_covers "$2" 2>&1)"; rc=$?
  printf '%s %s rc=%s %s\n' "$1" "$2" "$rc" "$out"
}
ask() { # ask <label> <path> <ID> — the write-guard's RULES+ownership gate: rc, first line
  out="$(bash "$KIT" _guard "$2" "$3" 2>&1)"; rc=$?
  printf '%s %s %s rc=%s %s\n' "$1" "$2" "$3" "$rc" "$(printf '%s' "$out" | head -1)"
}
echo "== plan_covers through the record"
cov listed T-1
cov not-listed T-2
cov stamped-7.3.1 T-3
cov bad-line-1 T-4
cov approved-not-first T-5
cov bad-slug T-6
cov two-approved-rows T-7
cov listed-needs-only T-8
cov not-listed-needs T-9
echo "== ids compare whole, as strings: T-1 listed is not T-10, T-20 is not T-2, 1e2 is not 100"
cov record-lists-T-1 T-10
cov record-lists-T-20 T-2
cov record-lists-1e2 100
echo "== the card's own plan: names the record"
cov listed-in-another-plan T-11
cov empty-plan T-12
cov missing-plan T-13
echo "== record bytes"
cov byte-order-mark T-14
cov no-final-newline T-15
cov cr-on-line-1 T-16
cov trailing-space-in-id T-17
cov empty-words T-22
cov impossible-date T-23
cov two-field-card-row T-24
echo "== held: yes never reaches the record; a stamped merge still lifts the hold"
cov held-listed-ask-entry T-19
cov held-stamped-merge T-21
cov not-held-listed T-1
echo "== ask scope of a listed card is accepted where an ask rule meets an owned path"
ask listed src/db/models.py T-1
ask not-listed src/db2/models.py T-2
ask listed-outside-owned src/db2/models.py T-1
ask glob-owned src/g/m.py T-18
ask glob-not-owned src/g/m.sql T-18
echo "== the stale-tests gate is never exempted by the record (listed card, ask rule cleared)"
bash "$KIT" claim T-25 >/dev/null 2>&1; echo "claim rc=$?"
WT="$R/.polaris/wt/T-25"
( cd "$WT" && mkdir -p src/api && echo 'x = 1' > src/api/x.py && git add -A && git commit -qm 'feat: T-25 api' ) >/dev/null 2>&1
OUT="$(cd "$WT" && bash "$KIT" verify T-25 2>&1)"; echo "verify rc=$?"
printf '%s\n' "$OUT" | grep -E 'SURFACES|RULES exception' | sed 's/^[^A-Z⛔⚠]*//'
echo "== autonomy: standard refuses even when listed"
printf 'base: main\nlanding: integrator\nautonomy: standard\n' > ops/CONVENTIONS.md
cov standard T-1
