# 7.4.0 one-decision: typed-covers — § 3: a plan record whose source word is `typed` (the owner's typed go,
# written by `defer --answer`) covers at landing exactly as a `plan` record does (plan_covers and
# ask_approval_covers, kit/ops/lib/ownership.sh). End to end: the owner's full line in a SYNTHETIC
# transcript answers a plan decision, `defer --answer` writes the typed record, and a risk: high card of
# that plan with a clean review of its current tree lands at handoff, nobody typing an approve command.
# The typed record also clears an `ask` path where an ask rule meets an owned path (approve-once
# amendment T-435 § 2). Negative controls: a relayed go writes no record and its card waits; a held card stays held; autonomy:
# standard refuses; an unknown needs: value is not covered; a card of plan walkx is not covered by walk's
# record; a malformed line 1, or a source word other than the exact five letters (relay, Typed, "typed "
# with a trailing space, empty), covers nothing. The hand-written records use the approve-once § 1 shape.
# HERMETIC, the review-handoff pattern: a throwaway repo with the kit INSTALLED, HOME faked, no remote.
KIT_DIR="$(pwd)/kit"
FIX="$(mktemp -d)"
trap 'cd /; rm -rf "$FIX"' EXIT
R="$FIX/repo"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_HEAVY_DIR="$FIX/heavy" POLARIS_PREFS=
mkdir -p "$HOME" "$FIX/proj"
unset POLARIS_SHA POLARIS_UPDATE_HINTS POLARIS_ROOT POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT CLAUDE_CONFIG_DIR POLARIS_HOME POLARIS_MARK_FRESH_S POLARIS_TRANSCRIPT_TAIL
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
export CLAUDE_CODE_SESSION_ID=tc-sid
PD="$HOME/.claude/polaris/model-state"; mkdir -p "$PD" .polaris/drafts ops/board/reviews
T="$FIX/proj/tc-sid.jsonl"
printf '%s\n' "$T" > "$PD/tc-sid.transcript"
draft() { # draft <name> <plan> <risk> [<extra frontmatter lines>] — a card owning <name>/<name>.txt
  printf -- '---\ntitle: change %s\nplan: %s\npoints: 1\nrisk: %s\n%sfiles_owned:\n  - %s/%s.txt\ndepends_on: []\ncontract: ops/contracts/fix.md\napproved: []\nverify:\n  - grep -c y %s/%s.txt\n---\n## Why\nfixture\n' "$1" "$2" "$3" "${4:-}" "$1" "$1" "$1" "$1" > ".polaris/drafts/$1.md"
}
idof() { grep -l "^title: change $1\$" ops/board/*/T-*.md 2>/dev/null | head -1 | sed 's#.*/##; s#\.md$##'; }
build() { # build <ID> <name> — claim and one commit in the worktree
  bash ops/polaris claim "$1" >/dev/null 2>&1
  ( cd ".polaris/wt/$1" && mkdir -p "$2" && echo y > "$2/$2.txt" && git add -A && git commit -qm "change $2" ) >/dev/null 2>&1
}
tree() { git rev-parse "refs/heads/feat/$1^{tree}"; }
rec() { printf 'round\t1\t%s\t%s\t-\treviewer\t-\tclean\n' "$(date +%s)" "$2" > "ops/board/reviews/$1.tsv"; }
handoff() { # handoff <ID> — from its worktree; prints what the landing tail decided
  out="$(cd ".polaris/wt/$1" && bash ops/polaris handoff "$1" 2>&1)"; echo "  handoff rc=$?"
  printf '%s\n' "$out" | grep -E '^(approved: |set aside: |review: .* waits|⛔)' | sed 's/^/  /'
  echo "  landed: $(printf '%s\n' "$out" | grep -c "^✅ landed $1 on ")"
}
cov() { # cov <label> <ID> — plan_covers: rc + the one reason line
  o="$(bash ops/polaris _plan_covers "$2" 2>&1)"; printf '  %s rc=%s %s\n' "$1" "$?" "$o"
}
mask() { sed -E -e 's/D-([0-9]+)-[a-z2-7]{4}/D-\1-rrrr/g' -e 's/[0-9]{9,}/<epoch>/g' -e 's/20[0-8][0-9]-[0-9]{2}-[0-9]{2}/<date>/g'; }
hu() { # hu <uuid> <text> — a human record (one-decision § 0), timestamped after any opening
  printf '{"parentUuid":"-","isSidechain":false,"userType":"external","type":"user","message":{"role":"user","content":"%s"},"uuid":"%s","timestamp":"2099-01-01T00:00:01.000Z","origin":{"kind":"human"}}\n' "$2" "$1"; }
rl() { # rl <uuid> <text> — a relay record (peer, from a bridge session)
  printf '{"parentUuid":"-","isSidechain":false,"type":"user","message":{"role":"user","content":"%s"},"uuid":"%s","timestamp":"2099-01-01T00:00:02.000Z","origin":{"kind":"peer","from":"bridge:session_01ABCdef"}}\n' "$2" "$1"; }
openp() { bash ops/polaris defer --ask --plan "$1" -m "Approve plan $1?" 2>&1 | sed -n 's/^asked: \(D-[0-9]*-[a-z2-7]*\) .*/\1/p'; }

draft h1 walk high; draft h2 walk high 'held: yes
'; draft h3 walk high; draft h4 walk normal 'needs: [schema]
'; draft x1 walkx high; draft r1 relayp high; draft db walk normal
bash ops/polaris new .polaris/drafts/h1.md .polaris/drafts/h2.md .polaris/drafts/h3.md .polaris/drafts/h4.md .polaris/drafts/x1.md .polaris/drafts/r1.md .polaris/drafts/db.md >/dev/null 2>&1
H1="$(idof h1)"; H3="$(idof h3)"
# `new` refuses a needs: value the plan gate does not know, so the card gets one after filing
f="$(ls ops/board/*/"$H3".md)"; awk '{ print } /^risk: / { print "needs: [frobnicate]" }' "$f" > "$FIX/c" && cat "$FIX/c" > "$f"
H2="$(idof h2)"; H4="$(idof h4)"; X1="$(idof x1)"; R1="$(idof r1)"; DB="$(idof db)"
echo "filed: $H1 $H2 $H3 $H4 $X1 $R1 $DB · plan records before any go: $(ls ops/board/approvals 2>/dev/null | wc -l | tr -d ' ')"

echo "== 1. the owner types the full line: defer --answer writes a typed record for walk"
D1="$(openp walk)"
hu u1 "POLARIS decision $D1 for plan walk: go" > "$T"
bash ops/polaris defer --answer "$D1" 2>&1 | mask | sed 's/^/  /'
echo "  line 1: $(head -1 ops/board/approvals/walk.tsv | cut -f1,3,4,7 | tr '\t' '|' | mask)"
echo "  card rows: $(grep -c '^card' ops/board/approvals/walk.tsv | tr -d ' ')"

echo "== 2. what the typed record covers at landing — and every refusal a plan record keeps"
cov listed-high "$H1"
cov listed-held "$H2"
cov listed-unknown-need "$H3"
cov listed-schema-need "$H4"
cov plan-walkx "$X1"

echo "== 3. a relayed go writes no record and covers nothing"
D2="$(openp relayp)"
rl r1 "POLARIS decision $D2 for plan relayp: go" > "$T"
bash ops/polaris defer --answer "$D2" 2>&1 | mask | sed 's/^/  /'
echo "  relayp record: $([ -f ops/board/approvals/relayp.tsv ] && echo written || echo none)"
cov relayed "$R1"

echo "== 4. end to end: a clean review of the current tree, then handoff — the typed go lands it"
build "$H1" h1; rec "$H1" "$(tree "$H1")"; handoff "$H1"
echo "  negative control: the relayed plan's card, same clean review — it waits"
build "$R1" r1; rec "$R1" "$(tree "$R1")"; handoff "$R1"

echo "== 5. an ask path: the typed record clears it where an ask rule meets an owned path; the relay does not"
printf 'db/\task\t-\tdb waits for a human\nr1/\task\t-\tr1 waits for a human\n' >> ops/RULES.tsv
gd() { o="$(bash ops/polaris _guard "$1" "$2" 2>&1)"; printf '  %s %s rc=%s %s\n' "$1" "$2" "$?" "$(printf '%s' "$o" | head -1)"; }
gd db/db.txt "$DB"
gd r1/r1.txt "$R1"

echo "== 6. the source word, exactly: a hand-written record per slug, each listing its one card"
# slugs differ by more than case: a case-blind file system would fold s-typed.tsv and s-Typed.tsv
W='the owner typed go'
for s in s-plan s-typed s-relay s-cap s-space s-empty s-short; do draft "$s" "$s" high; done
bash ops/polaris new .polaris/drafts/s-plan.md .polaris/drafts/s-typed.md .polaris/drafts/s-relay.md .polaris/drafts/s-cap.md .polaris/drafts/s-space.md .polaris/drafts/s-empty.md .polaris/drafts/s-short.md >/dev/null 2>&1
row() { # row <slug> <source> [<words>] — line 1 + the card row
  printf 'approved\t1765500000\t%s\ttc-sid\towner\t2026-12-12\t%s\ncard\t%s\ttc-sid\t2026-12-12\n' "$2" "${3-$W}" "$(idof "$1")" > "ops/board/approvals/$1.tsv"
}
row s-plan plan; row s-typed typed; row s-relay relay; row s-cap Typed; row s-space 'typed '; row s-empty ''
printf 'approved\t1765500000\ttyped\ttc-sid\towner\t2026-12-12\ncard\t%s\ttc-sid\t2026-12-12\n' "$(idof s-short)" > ops/board/approvals/s-short.tsv
for s in s-plan s-typed s-relay s-cap s-space s-empty s-short; do cov "$s" "$(idof "$s")"; done

echo "== 7. autonomy: standard refuses a typed record's card first"
printf 'test: true\nautonomy: standard\n' > ops/CONVENTIONS.md
cov standard-typed "$(idof s-typed)"
cov standard-plan "$(idof s-plan)"
