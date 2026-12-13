# review-record — the review lib (ops/contracts/review-gate.md § 1, § 3.2-3.4, § 4, § 6, § 9; T-443).
# 7.4.0 no-dead-ends: § 13 — _review_nc reads the card's LAST `## Notes` section; a control under an earlier one is no note (end of E)
# Sourced directly, no loader: kit/ops/lib/core.sh + review.sh, plus workspace.sh (id_ok) and
# ownership.sh (approved_entries), the two helpers the lib asks for by name.
# HERMETIC: a throwaway repo under mktemp -d with its own board; HOME faked and the machine
# preferences off (POLARIS_PREFS=""), so nothing reads the live board, the live config or ~/.claude.
# Every case runs in ONE bash (a subshell each), so the golden pays one lib parse, not sixty.
# Pinned:
#   A. the record reader and the gate (§ 1, § 4): N clamped to 1-9; the six reasons in order; the
#      approve review override (exact scope); an ungated card never reads its record; every unreadable
#      shape fails closed; CRLF and a missing final newline read as LF; T-1 never reads T-10's record.
#      A gone feat/<ID> reads as stale.
#   B. the missing-lib line of § 0: the load line with no review.sh leaves _review_gate undefined.
#   C. audit --review (§ 3.2-3.4): an open round (card to active/, one Notes line per open blocking
#      finding, the scalar, the record rows, the board commit, the event); refusal 2 on an active card;
#      round 2 refused while R1-1 is not re-checked; --fixed refused with no negative-control note,
#      with a note for R1-10 only (never a prefix) and with the id only inside a `- ⛔` line; a clean
#      round once the note is there, and the gate then passes until feat/<ID> moves (stale); refusal 1
#      from the builder's worktree and from a primary on a feat/* branch; set-aside at review_rounds
#      (held: yes) and refusal 3 after it; refusal 4; the usage errors; --show. Every refusal and usage
#      error leaves the board ref and the record unmoved.
#   E (amend-T-443): every recording call carries --tree, the full id --show prints on its tree-id:
#      line; a tree the branch has moved past is refused and writes nothing; only a HAND `review`
#      entry overrides (a plan-stamped one does not); a byte-order mark makes the record unreadable;
#      a negative-control line above `## Notes` is no note; --withdraw <FID> -m "<why>" takes a wrong
#      finding back (listed as withdrawn, never filed); set-aside after three real rounds; a filed
#      card's title loses `#` and its files_owned loses a `:3-9` suffix.
#   D. lows and set-aside cards (§ 6): every open low listed (all, by plan, none for an unknown plan);
#      the set-aside card listed; the lows filed as backlog cards numbered above the highest id in any
#      column, retired/ included, each record marked `filed`; a second call files nothing and the
#      listing is then empty; the marked records still read.
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
LIB="$(pwd)/kit/ops/lib"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_PREFS="" CLAUDE_CODE_SESSION_ID=rr-sid
mkdir -p "$HOME"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo base > src/a.txt; echo keep > src/b.txt
  git add -A; git commit -qm init
  for id in T-101 T-1 T-10 T-102 T-103; do git branch "feat/$id"; done
  git worktree add -q .polaris/wt/T-101 feat/T-101
  ( cd .polaris/wt/T-101 && echo one > src/a.txt && git commit -qam "T-101 work" )
  mkdir -p ops/board/review ops/board/active ops/board/ready ops/board/backlog ops/board/done ops/board/retired ops/board/reviews
  printf 'base: main\nreview_rounds: 3\n' > ops/CONVENTIONS.md
) >/dev/null 2>&1
card() { # card <col> <ID> <risk> [extra frontmatter line]
  printf -- '---\nid: %s\ntitle: card %s\ntype: feature\nplan: rg\nrisk: %s\n%sstatus: %s\ncontract: ops/contracts/review-gate.md\n---\n## Why\nx\n## Security acceptance\n- [ ] A builder cannot pass its own review.\n- [ ] A stale review cannot land.\n## Notes\n' \
    "$2" "$2" "$3" "${4:+$4
}" "$1" > "$R/ops/board/$1/$2.md"
}
card review T-101 high; card review T-1 high; card review T-10 high; card review T-102 normal; card review T-103 high; card review T-104 high
T101="$(git -C "$R" rev-parse 'refs/heads/feat/T-101^{tree}')"
TBASE="$(git -C "$R" rev-parse 'refs/heads/main^{tree}')"
cat > "$FIX/env.sh" <<'EOF'
set -eu
. "$LIB/core.sh"; . "$LIB/ownership.sh"; . "$LIB/workspace.sh"; . "$LIB/review.sh"
PRIMARY="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
GCD="$(cd "$(git rev-parse --git-common-dir)" && pwd)"
OPS="$PRIMARY/ops"; BOARD="$OPS/board"; LOCKS="$GCD/polaris-locks"; MUTEX="$LOCKS/.board-mutex"
CONV="$OPS/CONVENTIONS.md"; EVENTS="$BOARD/EVENTS.ndjson"; RULES="$OPS/RULES.tsv"; SURFACES="$OPS/SURFACES.tsv"
BOARD_REF="refs/heads/polaris/board"; BASE=main; WHO="tester@host"; FAIL_LOCK_ID=""; CLAIM_MODE=""
T=$'\t'
G() { # G <label> <taskfile> — one gate call: rc and the reason line
  local o rc=0; o="$(_review_gate "$2")" || rc=$?
  printf '%s: rc=%s %s\n' "$1" "$rc" "$o"
}
rec() { printf '%s\n' "$@" > "$BOARD/reviews/$ID.tsv"; }   # rec <row>… — a hand-built record for ID
EOF
export LIB T101 TBASE
cd "$R"
bash -c '. "$1/env.sh"
echo "== A. reader and gate"
for v in 2 9 0 10 x ""; do printf "review_rounds: [%s] -> " "$v"; printf "base: main\nreview_rounds: %s\n" "$v" > "$CONV"; _review_rounds; done
printf "base: main\nreview_rounds: 3\n" > "$CONV"
TF="$BOARD/review/T-101.md"; ID=T-101
G no-record "$TF"
rec "# only a comment" ""; G comment-only "$TF"
_review_path T-101 | sed "s#^$BOARD/##"; _review_path "../x" || echo "path bad id: rc=$?"; _review_path "T-1/x" || echo "path slash id: rc=$?"
rec "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}clean"; G clean "$TF"
_review_last T-101; echo "last: n=$_RV_N verdict=$_RV_VERDICT open=[$_RV_OPEN] low=[$_RV_LOW]"
printf "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}clean\r\nfinding${T}R1-1${T}1${T}low${T}src/a.txt:3${T}a nit\r\n" > "$BOARD/reviews/T-101.tsv"; G crlf-no-final-newline "$TF"
_review_last T-101; echo "last: n=$_RV_N low=[$_RV_LOW] open=[$_RV_OPEN]"
rec "round${T}1${T}100${T}$TBASE${T}-${T}rev@h${T}s1${T}clean"; G stale-tree "$TF"
ID=T-104; rec "round${T}1${T}100${T}$TBASE${T}-${T}rev@h${T}s1${T}clean"; G feat-branch-gone "$BOARD/review/T-104.md"; ID=T-101
rec "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}open" "finding${T}R1-1${T}1${T}high${T}src/a.txt${T}bad thing" "finding${T}R1-2${T}1${T}medium${T}src/a.txt:9${T}worse" "finding${T}R1-3${T}1${T}low${T}src/b.txt${T}nit"
G open-findings "$TF"
_review_last T-101; echo "last: n=$_RV_N open=[$_RV_OPEN] opens=[$_RV_OPENS] low=[$_RV_LOW]"
printf "%s\n" "mark${T}R1-1${T}1${T}fixed" >> "$BOARD/reviews/$ID.tsv"; G one-fixed-one-open "$TF"
rec "round${T}1${T}100${T}$TBASE${T}-${T}rev@h${T}s1${T}open" "finding${T}R1-1${T}1${T}high${T}src/a.txt${T}bad" \
    "round${T}2${T}200${T}$TBASE${T}$TBASE${T}rev@h${T}s1${T}open" "mark${T}R1-1${T}2${T}open" \
    "round${T}3${T}300${T}$T101${T}$TBASE${T}rev@h${T}s1${T}set-aside" "mark${T}R1-1${T}3${T}open" "finding${T}R3-1${T}3${T}critical${T}src/b.txt${T}worst"
G set-aside "$TF"
rec "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}clean" "finding${T}R1-1${T}1${T}low${T}src/b.txt${T}nit" "mark${T}R1-1${T}1${T}filed T-500"
G low-filed "$TF"
echo "-- unreadable shapes, each fails closed"
U() { rec "$@"; G "$LBL" "$TF"; }
LBL=round-n-not-numeric U "round${T}one${T}100${T}$T101${T}-${T}rev@h${T}s1${T}clean"
LBL=mark-unknown-fid U "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}clean" "mark${T}R1-1${T}1${T}fixed"
LBL=round-out-of-order U "round${T}2${T}100${T}$T101${T}-${T}rev@h${T}s1${T}clean"
LBL=from-not-prev-tree U "round${T}1${T}100${T}$TBASE${T}-${T}rev@h${T}s1${T}open" "finding${T}R1-1${T}1${T}high${T}x${T}y" "round${T}2${T}200${T}$T101${T}$T101${T}rev@h${T}s1${T}clean" "mark${T}R1-1${T}2${T}fixed"
LBL=short-tree U "round${T}1${T}100${T}abc1234${T}-${T}rev@h${T}s1${T}clean"
LBL=bad-verdict U "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}lgtm"
LBL=clean-but-blocking-open U "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}clean" "finding${T}R1-1${T}1${T}high${T}x${T}y"
LBL=open-but-nothing-open U "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}open"
LBL=filed-on-blocking U "round${T}1${T}100${T}$TBASE${T}-${T}rev@h${T}s1${T}open" "finding${T}R1-1${T}1${T}high${T}x${T}y" "round${T}2${T}200${T}$T101${T}$TBASE${T}rev@h${T}s1${T}clean" "mark${T}R1-1${T}2${T}filed T-9"
LBL=fid-out-of-order U "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}open" "finding${T}R1-2${T}1${T}high${T}x${T}y"
LBL=duplicate-fid U "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}open" "finding${T}R1-1${T}1${T}high${T}x${T}y" "finding${T}R1-1${T}1${T}high${T}x${T}y"
LBL=bad-severity U "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}open" "finding${T}R1-1${T}1${T}severe${T}x${T}y"
LBL=pipe-in-where U "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}clean" "finding${T}R1-1${T}1${T}low${T}a|b${T}y"
LBL=round-after-set-aside U "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}set-aside" "finding${T}R1-1${T}1${T}high${T}x${T}y" "round${T}2${T}200${T}$T101${T}$T101${T}rev@h${T}s1${T}set-aside"
LBL=mark-from-later-round U "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}open" "finding${T}R1-1${T}1${T}high${T}x${T}y" "mark${T}R1-1${T}2${T}open"
LBL=too-few-fields U "round${T}1${T}100${T}$T101${T}-${T}rev@h${T}clean"
printf "\357\273\277round${T}1${T}100${T}$T101${T}-${T}rev@h${T}s1${T}clean\n" > "$BOARD/reviews/T-101.tsv"; G bom-on-line-1 "$TF"
rm -f "$BOARD/reviews/T-101.tsv"; mkdir "$BOARD/reviews/T-101.tsv"; G record-is-a-directory "$TF"; rmdir "$BOARD/reviews/T-101.tsv"
_review_last T-101 && echo "last after rmdir: rc=0 n=$_RV_N"
G task-file-missing "$BOARD/review/T-999.md"
echo "-- the override: exact scope review, before every other reason"
printf -- "---\nid: T-103\nrisk: high\napproved:\n  - review — owner, 2026-12-12: land it anyway\n---\n" > "$BOARD/review/T-103.md"
ID=T-103; rec "round${T}x"; G approve-review-over-unreadable "$BOARD/review/T-103.md"
printf -- "---\nid: T-103\nrisk: high\napproved:\n  - reviews — owner, 2026-12-12: near miss\n  - merge — owner, 2026-12-12: not this scope\n---\n" > "$BOARD/review/T-103.md"
G near-miss-scopes "$BOARD/review/T-103.md"
printf -- "---\nid: T-103\nrisk: high\napproved:\n  - review — owner, 2026-12-12: plan rg: an ask rule scoped review\n---\n" > "$BOARD/review/T-103.md"
G plan-stamped-review-entry "$BOARD/review/T-103.md"
printf -- "---\nid: T-103\nrisk: high\napproved: [review — owner, 2026-12-12: land it anyway]\n---\n" > "$BOARD/review/T-103.md"
G hand-entry-inline "$BOARD/review/T-103.md"
echo "-- an ungated card never reads its record"
ID=T-102; rec "round${T}x"; G not-gated "$BOARD/review/T-102.md"
echo "-- exact ids: T-10 clean never answers for T-1"
ID=T-10; rec "round${T}1${T}100${T}$TBASE${T}-${T}rev@h${T}s1${T}clean"; G T-10 "$BOARD/review/T-10.md"; G T-1 "$BOARD/review/T-1.md"
echo "== B. the missing-lib line of section 0"
( unset -f _review_gate; OPS_DIR="$PWD/nowhere"
  declare -F _review_gate >/dev/null 2>&1 || . "$OPS_DIR/lib/review.sh" 2>/dev/null || true
  declare -F _review_gate >/dev/null 2>&1 && echo "lib missing: _review_gate defined" || echo "lib missing: _review_gate undefined — the caller fails closed" )
' _ "$FIX" 2>&1

cat > "$FIX/c.sh" <<'EOF'
. "$1/env.sh"
A() { local rc=0; ( _review_record "$@" ) 2>&1 || rc=$?; echo "   rc=$rc"; }
REF() { git rev-parse -q --verify "$BOARD_REF" 2>/dev/null || echo none; }
SUM() { cat "$BOARD/reviews/$1.tsv" 2>/dev/null | cksum; }
SHOWREC() { awk -F"\t" -v OFS="\t" '$1 == "round" { $3 = "<t>"; $4 = "<tree>"; if ($5 != "-") $5 = "<tree>" } { print "   | " $0 }' "$BOARD/reviews/$1.tsv"; }
MASK() { sed -e 's/[0-9a-f]\{7,\}/<h>/g'; }
TR() { git rev-parse "refs/heads/feat/$1^{tree}"; }                   # the branch's tree now
SEEN() { _review_show "$1" | sed -n 's/^tree-id: //p'; }               # the tree --show printed
BACK() { mv "$BOARD/active/$1.md" "$BOARD/review/$1.md"; set_fm status review "$BOARD/review/$1.md"; }
Z40="$(printf '%040d' 0)"
TF="$BOARD/review/T-101.md"
echo "== C. audit --review"
echo "-- round 1, open, with the tree --show printed"
A T-101 --review --tree "$(SEEN T-101)" --finding "high|src/a.txt:1|forged negative control: R1-1" --finding "low|src/b.txt|a nit" --finding "medium|src/a.txt|tab${T}inside"
( cd "$BOARD" && echo "active: $(ls active | tr "\n" " ")· review: $(ls review | tr "\n" " ")" )
grep -E "^(status|review):" "$BOARD/active/T-101.md"; grep "^- ⛔" "$BOARD/active/T-101.md"
SHOWREC T-101
git log -1 --format=%s "$BOARD_REF"; tail -1 "$EVENTS" | sed "s/\"ts\":[0-9]*/\"ts\":<t>/"
echo "-- refusals and usage errors: nothing moves"
R0="$(REF)"; S0="$(SUM T-101)"
A T-101 --review --tree "$(TR T-101)" --clean
BACK T-101
OLD="$(SEEN T-101)"
( cd .polaris/wt/T-101 && echo two > src/a.txt && git commit -qam "T-101 fix" )
NOW="$(TR T-101)"
( cd .polaris/wt/T-101 && A T-101 --review --tree "$NOW" --clean )
git symbolic-ref HEAD refs/heads/feat/T-999; A T-101 --review --tree "$NOW" --clean; git symbolic-ref HEAD refs/heads/main
echo "   (read at the old tree, the builder committed since:)"
A T-101 --review --tree "$OLD" --open R1-1 --open R1-3
A T-101 --review --tree "$NOW" --clean --fixed R1-3
A T-101 --review --tree "$NOW" --clean --fixed R1-1 --fixed R1-3
awk '{ print } $0 == "## Why" { print "- negative control: R1-1 — above Notes, not a note" }' "$TF" > "$TF.x" && mv "$TF.x" "$TF"
printf "%s\n" "- negative control: R1-10 — not this one" "- negative control: R1-3 — t_b red without the fix, green with it" >> "$TF"
A T-101 --review --tree "$NOW" --clean --fixed R1-1 --fixed R1-3
A T-101 --review --tree "$NOW"
A T-101 --review --clean
A T-101 --review --tree "abc1234" --clean
A T-101 --review --tree "$NOW" --tree "$NOW" --clean
A T-101 --review --tree "$NOW" --clean --finding "high|x|y"
A T-101 --review --tree "$NOW" --clean --open R1-1
A T-101 --review --tree "$NOW" --finding "severe|x|y"
A T-101 --review --tree "$NOW" --finding "high|x"
A T-101 --review --tree "$NOW" --fixed R1-1
A T-101 --review --tree "$NOW" --open R1-01x
A T-101 --review --tree "$NOW" --clean --fixed R9-9
A T-101 --review --tree "$NOW" --clean --fixed R1-1 --open R1-1
A T-101 --review --tree "$NOW" --withdraw R1-1
A T-101 --review --tree "$NOW" --clean -m "no withdraw"
A T-101 --review --tree "$NOW" --withdraw R1-1 --fixed R1-1 -m "twice"
A T-101 --review --show --clean
A T-101 --review --show --tree "$NOW"
A T-101 --bogus
A --review T-101
A "../x" --review --tree "$NOW" --clean
echo "   board ref unmoved: $([ "$(REF)" = "$R0" ] && echo yes || echo NO) · record unmoved: $([ "$(SUM T-101)" = "$S0" ] && echo yes || echo NO)"
echo "-- round 2, clean, with the tree read again"
printf "%s\n" "- negative control: R1-1: t_a red without the fix, green with it" >> "$TF"
A T-101 --review --tree "$(SEEN T-101)" --clean --fixed R1-1 --fixed R1-3 --finding "low|src/b.txt:7-9|see #12 for the nit"
grep -E "^(status|review|held):" "$TF"; SHOWREC T-101
git log -1 --format=%s "$BOARD_REF"
G gate-after-clean "$TF"
A T-101 --review --show | MASK
( cd .polaris/wt/T-101 && echo three > src/a.txt && git commit -qam "T-101 later" )
G gate-after-change "$TF"
echo "-- withdraw: a wrong blocking finding, taken back by the reviewer"
git branch feat/T-109
printf -- "---\nid: T-109\nrisk: high\nplan: rg\nstatus: review\n---\n## Why\nx\n" > "$BOARD/review/T-109.md"
A T-109 --review --tree "$(TR T-109)" --finding "high|src/a.txt:9|unguarded write" --finding "medium|src/b.txt|no bound"
grep -c "^## Notes" "$BOARD/active/T-109.md"
BACK T-109
A T-109 --review --tree "$(TR T-109)" --withdraw R1-1 --withdraw R1-2 -m "misread: line 9 is guarded and src/b.txt is capped"
grep "^mark" "$BOARD/reviews/T-109.tsv"; grep -E "^(status|review):" "$BOARD/review/T-109.md"
G gate-after-withdraw "$BOARD/review/T-109.md"
_review_show T-109 | grep "^- "
echo "-- set-aside at three rounds"
git branch feat/T-108
printf -- "---\nid: T-108\nrisk: high\nplan: rg\nstatus: review\n---\n## Why\nx\n## Notes\n" > "$BOARD/review/T-108.md"
A T-108 --review --tree "$(TR T-108)" --finding "high|src/a.txt|still wrong"
BACK T-108
A T-108 --review --tree "$(TR T-108)" --open R1-1
BACK T-108
A T-108 --review --tree "$(TR T-108)" --open R1-1 --finding "low|src/b.txt|nit"
grep -E "^(status|review|held):" "$BOARD/review/T-108.md"; SHOWREC T-108
G gate-set-aside-3 "$BOARD/review/T-108.md"
A T-108 --review --tree "$(TR T-108)" --open R1-1
echo "-- set-aside at review_rounds 1"
printf "base: main\nreview_rounds: 1\n" > "$CONV"
git branch feat/T-105
printf -- "---\nid: T-105\nrisk: high\nstatus: review\n---\n## Why\nx\n" > "$BOARD/review/T-105.md"
A T-105 --review --tree "$(TR T-105)" --finding "medium|src/a.txt|still wrong" --finding "low|src/b.txt|nit"
grep -E "^(status|review|held):" "$BOARD/review/T-105.md"; ls "$BOARD/review" | tr "\n" " "; echo
G gate-set-aside "$BOARD/review/T-105.md"
A T-105 --review --tree "$(TR T-105)" --clean --fixed R1-1
printf "base: main\nreview_rounds: 3\n" > "$CONV"
printf -- "---\nid: T-106\nrisk: high\nstatus: review\nreview: set-aside 2\n---\n" > "$BOARD/review/T-106.md"
A T-106 --review --tree "$Z40" --clean
printf -- "---\nid: T-107\nrisk: high\nstatus: review\n---\n" > "$BOARD/review/T-107.md"
A T-107 --review --tree "$Z40" --clean
A T-107 --review --show | MASK
echo "-- the last ## Notes section only (no-dead-ends § 13)"
printf -- "---\nid: T-110\n---\n## Notes\n- negative control: R1-1 — under the first Notes\n## Notes\n- negative control: R1-2 — under the last\n" > "$1/nc.md"
for f in R1-1 R1-2; do _review_nc "$1/nc.md" "$f" && echo "   $f: a note" || echo "   $f: no note"; done
echo "== D. lows and set-aside cards"
printf -- "---\nid: T-200\nstatus: retired\n---\n" > "$BOARD/retired/T-200.md"
echo "-- lows, all:"; _review_lows
echo "-- lows, plan rg:"; _review_lows rg
echo "-- lows, plan nope:"; _review_lows nope; echo "   (end)"
echo "-- set aside:"; _review_aside; echo "-- set aside, plan rg:"; _review_aside rg; echo "   (end)"
echo "-- file, first call:"; _review_file_lows
for f in "$BOARD"/backlog/T-2*.md; do echo "   # ${f##*/}"; sed "s/^/   /" "$f"; done
grep "^mark" "$BOARD/reviews/T-101.tsv" "$BOARD/reviews/T-105.tsv" | sed "s#^$BOARD/##"
echo "-- file, second call:"; _review_file_lows; echo "   (end)"; ls "$BOARD/backlog" | tr "\n" " "; echo
echo "-- lows after filing:"; _review_lows; echo "   (end)"
_review_last T-101 && echo "T-101 record reads: n=$_RV_N low=[$_RV_LOW]"
EOF
bash "$FIX/c.sh" "$FIX" 2>&1
