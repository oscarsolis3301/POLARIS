# review-mark — no-dead-ends § 13 (T-477): `audit <ID> --review --show` also writes the being-reviewed
# mark of approve-once-amend-T-448 § 3, and `_review_nc` reads the card's LAST `## Notes` section.
# Sourced directly, no loader: core.sh + ownership.sh + workspace.sh + review.sh, and handover.sh for
# `_nx_being`, the reader `next` uses, so the mark is proven by the reader that consumes it.
# HERMETIC: a throwaway repo under mktemp -d, HOME faked, machine preferences off.
# Pinned:
#   1. --show from the primary checkout writes <primary>/.polaris/reviewing/<ID>: exactly one line,
#      `<epoch><TAB><tree>`, the tree equal to the tree-id: line --show printed; _nx_being accepts it
#      for that tree and refuses it for another.
#   2. The mark is advisory: after --show the gate still says `no review yet`, no record file exists,
#      the board ref has not moved, and a recording call without --tree is still refused.
#   3. A failed mark write (reviewing/ is a plain file) leaves --show's output and rc unchanged.
#   4. No mark from a builder: --show from the card's worktree, or from a primary on feat/*, writes none.
#   5. A card whose feat/<ID> does not resolve gets the `-` tree, which _nx_being never accepts.
#   6. _review_nc: a control in the last `## Notes` section (to the end of the file, where `note`
#      appends) is found; one under an earlier `## Notes`, in `## Why`, or in a `- ⛔` line is not.
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
LIB="$(pwd)/kit/ops/lib"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_PREFS="" CLAUDE_CODE_SESSION_ID=rm-sid
mkdir -p "$HOME"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo base > src/a.txt
  git add -A; git commit -qm init
  git branch feat/T-301; git branch feat/T-302
  git worktree add -q .polaris/wt/T-301 feat/T-301
  ( cd .polaris/wt/T-301 && echo one > src/a.txt && git commit -qam "T-301 work" )
  mkdir -p ops/board/review ops/board/active ops/board/ready ops/board/backlog ops/board/done ops/board/retired ops/board/reviews
  printf 'base: main\nreview_rounds: 3\n' > ops/CONVENTIONS.md
  for id in T-301 T-302 T-303; do
    printf -- '---\nid: %s\ntitle: card %s\nplan: rm\nrisk: high\nstatus: review\ncontract: ops/contracts/review-gate.md\n---\n## Why\nx\n## Security acceptance\n- [ ] A builder cannot pass its own review.\n## Notes\n' "$id" "$id" > "ops/board/review/$id.md"
  done
) >/dev/null 2>&1
cat > "$FIX/env.sh" <<'EOF'
set -eu
. "$LIB/core.sh"; . "$LIB/ownership.sh"; . "$LIB/workspace.sh"; . "$LIB/review.sh"; . "$LIB/handover.sh"
PRIMARY="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
GCD="$(cd "$(git rev-parse --git-common-dir)" && pwd)"
OPS="$PRIMARY/ops"; BOARD="$OPS/board"; LOCKS="$GCD/polaris-locks"; MUTEX="$LOCKS/.board-mutex"
CONV="$OPS/CONVENTIONS.md"; EVENTS="$BOARD/EVENTS.ndjson"; RULES="$OPS/RULES.tsv"; SURFACES="$OPS/SURFACES.tsv"
BOARD_REF="refs/heads/polaris/board"; BASE=main; WHO="tester@host"; FAIL_LOCK_ID=""; CLAIM_MODE=""
EOF
export LIB
cd "$R"
bash -c '. "$1/env.sh"
MK="$PRIMARY/.polaris/reviewing"
SHOW() { local rc=0; ( _review_record "$1" --review --show ) 2>&1 || rc=$?; echo "   rc=$rc"; }
MASK() { sed -e "s/[0-9a-f]\{7,\}/<h>/g"; }
MARK() { # MARK <ID> — the mark, masked: line count, epoch shape, tree vs the branch tree now
  local f="$MK/$1" e t now
  [ -f "$f" ] || { echo "   mark $1: none"; return 0; }
  now="$(git rev-parse -q --verify "refs/heads/feat/$1^{tree}" 2>/dev/null)" || now="<no branch>"
  IFS="$(printf "\t")" read -r e t < "$f"
  case "$e" in [1-9]*[0-9]) e="<epoch>";; esac
  [ "$t" = "$now" ] && t="<tree of feat/$1>"
  echo "   mark $1: lines=$(wc -l < "$f" | tr -d " ") epoch=$e tree=$t"
}
BEING() { if _nx_being "$1" "$2"; then echo "   _nx_being $1: being reviewed"; else echo "   _nx_being $1: no mark"; fi; }
TR() { git rev-parse "refs/heads/feat/$1^{tree}"; }
echo "== 1. --show from the primary writes the mark"
OUT1="$(SHOW T-301)"; printf "%s\n" "$OUT1" | MASK
MARK T-301
SEEN="$(printf "%s\n" "$OUT1" | sed -n "s/^tree-id: //p")"
[ "$SEEN" = "$(TR T-301)" ] && echo "   tree-id printed = branch tree now"
t=""; { IFS="$(printf "\t")" read -r e t < "$MK/T-301"; } 2>/dev/null || :; [ "$t" = "$SEEN" ] && echo "   mark tree = tree-id printed (${#t} chars)"
BEING T-301 "$(TR T-301)"
BEING T-301 "$(TR T-302)"
echo "== 2. the mark is advisory"
R0="$(git rev-parse -q --verify "$BOARD_REF" 2>/dev/null || echo none)"
o="$(_review_gate "$BOARD/review/T-301.md")" && echo "   gate: rc=0 $o" || echo "   gate: rc=$? $o"
[ -e "$BOARD/reviews/T-301.tsv" ] && echo "   record: exists" || echo "   record: none"
echo "   board ref: $R0"
( _review_record T-301 --review --clean ) 2>&1 | sed "s/ — usage:.*//" || true
echo "== 3. a failed mark write changes nothing"
rm -rf "$MK"; printf "x\n" > "$MK"
OUT3="$(SHOW T-301)"
[ "$OUT3" = "$OUT1" ] && echo "   output and rc unchanged" || { echo "   CHANGED:"; printf "%s\n" "$OUT3"; }
echo "   reviewing is still a file: $([ -f "$MK" ] && echo yes || echo no)"
rm -f "$MK"
echo "== 4. no mark from a builder"
( cd .polaris/wt/T-301 && SHOW T-301 | tail -1 ); MARK T-301
git symbolic-ref HEAD refs/heads/feat/T-999; SHOW T-301 | tail -1; git symbolic-ref HEAD refs/heads/main; MARK T-301
echo "== 5. no branch: the - tree, never accepted"
SHOW T-303 | MASK | sed -n "1,3p"; MARK T-303
BEING T-303 "-"
echo "== 6. _review_nc reads the last Notes section"
NC="$1/nc.md"
printf -- "---\nid: T-304\n---\n## Why\n- negative control: R1-4 — quoted in Why\n## Notes\n- negative control: R1-1 — under the first Notes\n## Rules\n- negative control: R1-5 — another section, between the two\n## Notes\n- ⛔ negative control: R1-6 — a kickback line\n- negative control: R1-2 — under the last Notes\n## After\n- negative control: R1-3 — below the last Notes, where note appends\n" > "$NC"
for f in R1-1 R1-2 R1-3 R1-4 R1-5 R1-6; do _review_nc "$NC" "$f" && echo "   $f: found" || echo "   $f: not found"; done
printf -- "---\nid: T-305\n---\n## Why\n- negative control: R1-1\n" > "$NC"
_review_nc "$NC" R1-1 && echo "   no Notes heading: found" || echo "   no Notes heading: not found"
printf -- "---\nid: T-306\n---\n## Notes\r\n- negative control: R1-1 — crlf\r\n" > "$NC"
_review_nc "$NC" R1-1 && echo "   crlf: found" || echo "   crlf: not found"
' _ "$FIX" 2>&1
