# ONE YES at the plan gate (ops/contracts/one-yes.md sections 1-2): `approve --plan <slug> -m` records the
# owner's approval on every task of the plan, and ONE predicate, plan_covers, reads those entries
# back. HERMETIC: the whole drill runs in a throwaway repo built with mktemp -d; the live board is
# never touched, so running it twice from any board state is byte-identical.
# T-5 has no approved: line at all (one-yes.md v1.1).
# 7.4.0 approve-once: approve --plan writes the plan record (ops/board/approvals/<slug>.tsv: approved
# row, source hand, then a card row per card of the plan) and stamps NO approved: entry on any card; the
# output line is § 2.2's. Two new refusals, both write nothing: a plan: that is no plan slug, and a
# record whose line 1 is no approved row.
# 7.4.0 approve-once, review round 1 (T-436): the record covers merge and ONLY the needs values the plan
# gate lists (schema, dependency, delete): T-3's unknown value, T-8's `secrets` and T-9's typo `schemas`
# stay rc=1, and T-12 (high, needs: [schema, secrets]) is refused on `secrets` although the record covers
# its merge and schema. Ids match exactly: a record listing T-1 does not cover T-10, one listing T-110
# does not cover T-11, and approve --plan z adds T-10's own row beside T-1's. A die before the board
# commit (a held board ref lock) undoes every record write: a new record is removed, an existing one is
# put back byte for byte.
unset CLAUDE_CODE_SESSION_ID   # hermetic: no session row, and the caller's own presence mark is never bound
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  git add -A; git commit -qm board
  printf '# fixture contract\n' > ops/contracts/fix.md
  mk() { # mk <id> <risk> <plan> <needs-line>
    printf -- '---\nid: %s\ntitle: fixture\ntype: feature\npoints: 1\nwsjf: 5\nrisk: %s\nplan: %s\n%sowner: null\nbranch: null\nstatus: ready\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/%s.txt\napproved: []\nverify: []\n---\n' "$1" "$2" "$3" "$4" "$1" > "ops/board/ready/$1.md"
  }
  mk T-1 high  p ''
  mk T-2 normal p 'needs: [schema]
'
  mk T-3 normal p 'needs: [bogus]
'
  mk T-4 normal q ''
  mk T-6 normal 'p+x' ''
  mk T-8 normal p 'needs: [secrets]
'
  mk T-9 normal p 'needs: [schemas]
'
  mk T-12 high p 'needs: [schema, secrets]
'
  mk T-10 high z ''
  mk T-11 high y ''
  mk T-13 high u ''
  mkdir -p ops/board/approvals
  printf 'approved\t1\thand\t-\towner\t2026-01-01\tby hand\ncard\tT-1\t-\t2026-01-01\n' > ops/board/approvals/z.tsv
  printf 'approved\t1\thand\t-\towner\t2026-01-01\tby hand\ncard\tT-110\t-\t2026-01-01\n' > ops/board/approvals/y.tsv
  mk T-7 high r ''
  mkdir -p ops/board/approvals
  printf 'not an approved row\ncard\tT-7\t-\t2026-01-01\n' > ops/board/approvals/r.tsv
  printf -- '---\nid: T-5\ntitle: noapproved\ntype: feature\npoints: 1\nrisk: normal\nplan: p\nowner: null\nbranch: null\nstatus: ready\ncontract: ops/contracts/fix.md\nneeds: [delete]\nfiles_owned:\n  - src/T-5.txt\nverify: []\n---\n' > ops/board/ready/T-5.md
  printf 'autonomy: trusted\n' > ops/CONVENTIONS.md
) >/dev/null 2>&1
cd "$R"
snap() { { find ops/board -type f | sort | xargs cat; git rev-parse refs/heads/polaris/board 2>/dev/null || echo noref; } | cksum; }
norm() { sed -E 's/, [0-9]{4}-[0-9]{2}-[0-9]{2}: plan/, DATE: plan/; s/ — [^,]+, DATE/ — WHO, DATE/'; }
cov() { # cov <label> <ID> — rc + the one reason line
  out="$(bash "$KIT" _plan_covers "$2" 2>&1)"; rc=$?
  printf '%s %s rc=%s %s\n' "$1" "$2" "$rc" "$out"
}
refuse() { # refuse <label> <args…> — the refusal text, rc, and whether the board moved
  local before after out rc=0
  before="$(snap)"
  out="$(bash "$KIT" approve "${@:2}" 2>&1)" || rc=$?
  after="$(snap)"
  printf '%s: rc=%s %s | board %s\n' "$1" "$rc" "$(printf '%s' "$out" | sed 's/ — .*//' | head -1)" "$([ "$before" = "$after" ] && echo identical || echo CHANGED)"
}
echo "== before approval"
cov unapproved T-1
cov unapproved T-2
cov plain T-4
echo "== refusals mutate nothing"
refuse no-m --plan p
refuse unknown-slug --plan nope -m why
refuse positional --plan p T-1 merge -m why
refuse bad-slug --plan 'p+x' -m why
refuse bad-record --plan r -m why
cov bad-record T-7
git checkout -q -b feat/T-9
refuse feat-branch --plan p -m why
git checkout -q main
echo "== approve --plan p"
bash "$KIT" approve --plan p -m "the plan, approved" 2>&1 | sed 's/^[^a]*approved plan/approved plan/' | grep -E 'approved plan|skipped'
echo "== after approval"
cov covered T-1
cov covered T-2
cov unknown-needs T-3
cov other-plan T-4
cov needs-delete T-5
cov needs-secrets T-8
cov needs-typo T-9
cov high-schema-secrets T-12
grep -h -A1 '^approved:' ops/board/ready/T-1.md ops/board/ready/T-2.md ops/board/ready/T-5.md | grep -v '^--' | norm
sed -E 's/\t[0-9]{10,}\t/\tEPOCH\t/; s/\t[0-9]{4}-[0-9]{2}-[0-9]{2}/\tDATE/; s/^(approved\tEPOCH\thand\t[^\t]*\t)[^\t]*/\1WHO/' ops/board/approvals/p.tsv | tr '\t' '|'
git log -1 --format=%s refs/heads/polaris/board
grep -c '"ev":"approve-plan"' ops/board/EVENTS.ndjson
echo "== idempotent re-run"
b="$(snap)"
bash "$KIT" approve --plan p -m "again" 2>&1 | grep 'approved plan' | sed 's/^[^a]*approved plan/approved plan/'
[ "$b" = "$(snap)" ] && echo "board identical" || echo "board CHANGED"
echo "== a hand approval covers like a plan entry (never-stall 17.1)"
sed -i 's/^approved: \[\]/approved: [src\/T-4.txt — hand, 2026-01-01: by hand]/' ops/board/ready/T-4.md
cov hand T-4
echo "== autonomy: standard keeps the per-merge stop"
printf 'autonomy: standard\n' > ops/CONVENTIONS.md
cov standard T-1
printf 'autonomy: trusted\n' > ops/CONVENTIONS.md
cov trusted T-1
echo "== release steps ride the same yes (never-stall § 14.1)"
bash "$KIT" step add p --kind publish -m "tag the release" -- true >/dev/null 2>&1
bash "$KIT" approve --plan p -m "the plan, with its release" 2>&1 | grep -E 'approved plan|release step' | sed -E 's/^[^a+]*(approved plan|\+)/\1/'
git log -1 --format=%s refs/heads/polaris/board
bash "$KIT" step list p | sed -E 's/approved: [^,]+, [0-9-]+/approved: WHO, DATE/'
bash "$KIT" step add p --kind content -m "a later line" >/dev/null 2>&1
bash "$KIT" step list p | tail -1
echo "== ids match exactly, never by prefix"
cov listed-T-1 T-10
cov listed-T-110 T-11
bash "$KIT" approve --plan z -m "plan z" 2>&1 | grep 'approved plan' | sed 's/^[^a]*approved plan/approved plan/'
cut -f1,2 ops/board/approvals/z.tsv | tr '\t' '|'
cov after-approve T-10
echo "== a die before the board commit undoes every record write"
LOCKREF="$(git rev-parse --git-common-dir)/refs/heads/polaris/board.lock"
ysum="$(cksum < ops/board/approvals/y.tsv)"
: > "$LOCKREF"
out="$(bash "$KIT" approve --plan u -m "plan u" 2>&1)"; echo "new record: rc=$? $(printf '%s\n' "$out" | grep -c 'board commit failed') die · record $([ -f ops/board/approvals/u.tsv ] && echo LEFT || echo removed)"
out="$(bash "$KIT" approve --plan y -m "plan y" 2>&1)"; echo "existing record: rc=$? $(printf '%s\n' "$out" | grep -c 'board commit failed') die · record $([ "$ysum" = "$(cksum < ops/board/approvals/y.tsv)" ] && echo "put back" || echo CHANGED)"
rm -f "$LOCKREF"
cov after-undo T-13
