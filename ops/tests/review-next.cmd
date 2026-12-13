# 7.4.0 review-gate (ops/contracts/review-gate.md § 5, T-448): `next` names the reviewer. Row 0.5
# prints `review <ID>` and its REVIEWER note for a gated (risk: high) review/ card that waits for a
# reviewer (no review yet, or a stale one) — never to a caller standing in that card's own worktree
# (approve-once-amend-T-448.md § 2 corrects § 5.1's wording). A clean-reviewed card routes to
# integrate; an open blocking finding keeps it out of the landable list and row 1 names it; a
# set-aside (held) card is skipped; a missing review lib fails closed for gated cards only. The
# anchor maps `review` to REVIEWER. The Stop hook blocks on `review <ID>` with the § 5.2 line, and
# lets the stop through right after this session's own handoff of that card.
# 7.4.0 review-gate, T-448 review round 1 (approve-once-amend-T-448 §§ 2-5): "own card" is the builder
# record's main-thread row (else the lock's session), never the latest event · a conductor is still
# named and blocked · the hook's being-reviewed mark holds the run at wait (no false stall) and expires
# after 20 minutes · a held card with its yes waits for review · wait/finish name what waits · a branch
# that is not here is listed, never named.
# 7.4.0 review-gate, T-448 review round 2: the mark is read strictly (one line, epoch 1-11 digits with
# no leading zero and at most now + 60, a 40-hex tree) — any other file is no mark and `next` never
# fails on it · the hook's lock fallback finds the git common dir when the primary's .git is a file.
# Hermetic, the handover-route pattern: its own fixture repo, HOME faked, no path in the output.
KIT="$(pwd)/kit/ops/polaris"
HOOK="$(pwd)/kit/ops/hooks/handover-hook.sh"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"; mkdir -p "$FIX/home"
( set -e
  git init -q -b main "$FIX/repo" 2>/dev/null || { git init -q "$FIX/repo"; git -C "$FIX/repo" symbolic-ref HEAD refs/heads/main; }
  cd "$FIX/repo"
  git config user.email t@t; git config user.name t
  mkdir -p src; echo x > src/a.txt; echo y > src/b.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf '# fixture contract\n' > ops/contracts/fix.md
  git add -A; git commit -qm board
  git branch feat/T-RN1; git branch feat/T-RN2; git branch feat/T-RN3
) >/dev/null 2>&1
cd "$FIX/repo"
export CLAUDE_CODE_SESSION_ID=rn-sid
L="$(git rev-parse --git-common-dir)/polaris-locks"
T="$(printf '\t')"
mk() { # mk <id> <risk> [extra frontmatter line] — a review/ card with the owner's hand merge entry
  printf -- '---\nid: %s\ntitle: fixture %s\ntype: feature\npoints: 1\nwsjf: 1\nrisk: %s\n%sstatus: review\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/%s.txt\napproved:\n  - merge — owner, 2026-12-12: fixture\nverify: []\n---\n## Notes\n' \
    "$1" "$1" "$2" "${3:-}" "$1" > "ops/board/review/$1.md"
}
tree() { git rev-parse "refs/heads/feat/$1^{tree}"; }
rec() { # rec <id> <tree> <verdict> [finding row] — one review round, straight into the record
  mkdir -p ops/board/reviews
  printf 'round%s1%s100%s%s%s-%srev@h%ss1%s%s\n' "$T" "$T" "$T" "$2" "$T" "$T" "$T" "$T" "$3" > "ops/board/reviews/$1.tsv"
  [ -z "${4:-}" ] || printf '%s\n' "$4" >> "ops/board/reviews/$1.tsv"
}
nx() { bash "$KIT" next 2>&1; }
echo "--- no review yet: row 0.5 names the reviewer, before the landable row"
mk T-RN1 high
mk T-RN3 normal
nx
echo "--- the anchor maps review to REVIEWER"
bash "$KIT" next --brief 2>&1 | grep -E '^(next|run):'
echo "--- a builder standing in that card's worktree is not sent there; another gated card is named"
WT="$FIX/repo/.polaris/wt/T-RN1"; mkdir -p "$WT/sub" "$L/T-RN1"
printf '%s\nsomeone\nT-RN1\nother-sid\n-\n%s\n' "$(date +%s)" "$WT" > "$L/T-RN1/meta"
( cd "$WT/sub" && bash "$KIT" next 2>&1 | sed -n 1p )
mk T-RN2 high
( cd "$WT" && bash "$KIT" next 2>&1 | sed -n 1p )
echo "--- from the primary the same card is named: the primary is not inside the worktree"
nx | sed -n 1p
rm -f ops/board/review/T-RN2.md
echo "--- a clean review of the card's tree now: it lands on the integrate row"
rec T-RN1 "$(tree T-RN1)" clean
nx
echo "--- a stale review (feat/T-RN1 moved since round 1): back to the reviewer"
git -C "$FIX/repo" update-ref refs/heads/feat/T-RN1 "$(git -C "$FIX/repo" commit-tree -p main -m moved "$(printf '100644 blob %s\tz.txt\n' "$(echo z | git hash-object -w --stdin)" | git mktree)")"
nx | sed -n 1p
echo "--- an open medium finding: not landable, not the reviewer's, row 1 names it"
rec T-RN1 "$(tree T-RN1)" open "finding${T}R1-1${T}1${T}medium${T}src/T-RN1.txt:1${T}a bug"
nx
echo "--- set aside after its rounds (held: yes): skipped, never named"
rec T-RN1 "$(tree T-RN1)" set-aside "finding${T}R1-1${T}1${T}medium${T}src/T-RN1.txt:1${T}a bug"
mk T-RN1 high "held: yes
"
nx
echo "--- held with the owner's yes recorded, no review yet: waits for review, the reviewer is named (finding 4)"
rm -f ops/board/reviews/T-RN1.tsv
nx
mk T-RN1 high
echo "--- an unreadable record fails closed: neither landable nor the reviewer's"
printf 'round%sx%s100%s-%s-%sr%ss%sclean\n' "$T" "$T" "$T" "$T" "$T" "$T" "$T" > ops/board/reviews/T-RN1.tsv
nx
echo "--- a missing review lib: the gated card fails closed, the normal card still lands"
rm -f ops/board/reviews/T-RN1.tsv
cp -R "${KIT%/polaris}" "$FIX/kit"; rm -f "$FIX/kit/lib/review.sh"
bash "$FIX/kit/polaris" next 2>&1
rm -f ops/board/review/T-RN3.md
echo "--- the finish row names what waits for review (finding 6)"
bash "$FIX/kit/polaris" next 2>&1
echo "--- own card (findings 1-2): the builder record's main-thread row, wherever the caller stands"
mkdir -p .polaris/agents
printf 'claim\trn-sid\t-\t-\t100\nhandoff\trn-sid\t-\t-\t200\n' > .polaris/agents/T-RN1.tsv
nx
echo "--- a conductor (every row of this session carries an agent id) is named"
printf 'claim\trn-sid\tag1\tgeneral-purpose\t100\nhandoff\trn-sid\tag1\tgeneral-purpose\t200\nhandoff\tother-sid\t-\t-\t300\n' > .polaris/agents/T-RN1.tsv
nx | sed -n 1p
echo "--- no builder record: the lock's session decides"
rm -f .polaris/agents/T-RN1.tsv
printf '%s\nsomeone\nT-RN1\nrn-sid\n-\n%s\n' "$(date +%s)" "$FIX/elsewhere" > "$L/T-RN1/meta"
nx
printf '%s\nsomeone\nT-RN1\nother-sid\n-\n%s\n' "$(date +%s)" "$FIX/elsewhere" > "$L/T-RN1/meta"
nx | sed -n 1p
echo "--- feat/T-RN1 not here: listed, never named (finding 8)"
git branch -m feat/T-RN1 gone/T-RN1
nx
git branch -m gone/T-RN1 feat/T-RN1
echo "--- the Stop hook: blocks on review <ID> with the § 5.2 line, and marks the card"
D="$FIX/repo/.polaris/handover/rn-sid"; TR="$FIX/tr/session.jsonl"; mkdir -p "$D" "$FIX/tr"
printf "handover: auto\nrun_max_tasks: 0\n" >> ops/CONVENTIONS.md
tr_text() { printf '{"type":"assistant","message":{"content":[{"type":"text","text":"%s"}]}}\n' "$1" > "$TR"; }
J="{\"session_id\":\"rn-sid\",\"transcript_path\":\"$TR\",\"cwd\":\"$FIX/repo\",\"stop_hook_active\":false,\"hook_event_name\":\"Stop\"}"
JT="{\"session_id\":\"rn-sid\",\"transcript_path\":\"$TR\",\"cwd\":\"$FIX/repo\",\"stop_hook_active\":true,\"hook_event_name\":\"Stop\"}"
st() { rm -f "$D/hops" "$D/hopped-event"; printf '%s' "${2:-$J}" | POLARIS_HANDOVER_NEXT="$1" bash "$HOOK" ${3---test} stop; }
rst() { rm -f "$D/hops" "$D/hopped-event"; printf '%s' "${1:-$J}" | POLARIS_HANDOVER_CLI="$KIT" bash "$HOOK" --test stop; }
MK="$FIX/repo/.polaris/reviewing/T-RN1"
mark() { if [ -f "$MK" ]; then IFS="$T" read -r me mt < "$MK"; printf 'mark: epoch %s · tree %s\n' "$(case "$me" in ''|*[!0-9]*) echo bad;; *) echo ok;; esac)" "$([ "$mt" = "$(tree T-RN1)" ] && echo current || echo "$mt")"; else echo "mark: none"; fi; rm -f "$MK"; }
RV="$(printf 'review T-RN1\n   REVIEWER: a separate context reads T-RN1 from the primary checkout')"
tr_text "done"
printf '%s\n' "100 done T-RN9" > "$D/last-event"
st "$RV"; mark
st "$RV" "$J" ''; mark
printf '%s\n' "100 handoff T-RN2" > "$D/last-event"
st "$RV"; mark
echo "--- the hop's next stop sees the mark: wait while the reviewer reads, named again after 20 minutes"
st "$RV" >/dev/null
nx
printf '%s\t%s\n' "$(( $(date +%s) - 1300 ))" "$(tree T-RN1)" > "$MK"; nx | sed -n 1p
printf '%s\t%s\n' "$(date +%s)" "0123456789abcdef0123456789abcdef01234567" > "$MK"; nx | sed -n 1p
rec T-RN1 "0123456789abcdef0123456789abcdef01234567" clean
sed -i "s/${T}100${T}/${T}$(( $(date +%s) + 60 ))${T}/" ops/board/reviews/T-RN1.tsv
printf '%s\t%s\n' "$(date +%s)" "$(tree T-RN1)" > "$MK"; nx | sed -n 1p
rm -f "$MK" ops/board/reviews/T-RN1.tsv
echo "--- a mark that is not the hook's: no mark, the card is named and next never fails (N1, N2)"
TN="$(tree T-RN1)"; NOW="$(date +%s)"
for c in lead0 digits30 letters empty dir future twolines uppertree; do
  rm -rf "$MK"
  case "$c" in
    lead0)     printf '08\t%s\n' "$TN" > "$MK";;
    digits30)  printf '123456789012345678901234567890\t%s\n' "$TN" > "$MK";;
    letters)   printf 'abc\t%s\n' "$TN" > "$MK";;
    empty)     : > "$MK";;
    dir)       mkdir -p "$MK";;
    future)    printf '%s\t%s\n' "$((NOW + 3600))" "$TN" > "$MK";;
    twolines)  printf '%s\t%s\nx\n' "$NOW" "$TN" > "$MK";;
    uppertree) printf '%s\t%s\n' "$NOW" "$(printf '%s' "$TN" | tr a-f A-F)" > "$MK";;
  esac
  o="$(bash "$KIT" next 2>&1)"; rc=$?
  printf '%s → %s (rc %s) · brief %s\n' "$c" "$(printf '%s\n' "$o" | sed -n 1p)" "$rc" "$(bash "$KIT" next --brief 2>&1 | sed -n 's/^next: //p')"
done
printf '08\t%s\n' "$TN" > "$MK"
printf '%s\n' "100 handoff T-RN2" > "$D/last-event"
printf 'hook, a leading-zero mark → '; rst
rm -rf "$MK"
echo "--- own card (findings 1-2): the stop goes through whatever event came last"
printf 'claim\trn-sid\t-\t-\t100\nhandoff\trn-sid\t-\t-\t200\n' > .polaris/agents/T-RN1.tsv
for ev in "1 handoff T-RN1" "1 all-review T-RN1" "1 handoff T-RN6" "1 done T-RN6"; do
  printf '%s\n' "$ev" > "$D/last-event"; printf '%s → ' "$ev"; st "$RV"
done
printf '%s\n' "1 all-review T-RN1" > "$D/last-event"
echo "(real output: $(st "$RV" "$J" '' | wc -c | tr -d ' ') bytes)"; mark
tr_text "May I merge T-RN1?"
st "$RV"; st "$RV" "$JT"
tr_text "Which colour do you prefer?"
st "$RV"
tr_text "done"
echo "--- a conductor whose builder agent handed it off is blocked (finding 3)"
printf 'handoff\trn-sid\tag1\tgeneral-purpose\t200\n' > .polaris/agents/T-RN1.tsv
st "$RV"; mark
echo "--- an armed away run: its own card goes through, no stall (finding 1)"
printf 'handoff\trn-sid\t-\t-\t200\n' > .polaris/agents/T-RN1.tsv
printf '%s\n' "1 away-yes T-RN1" > "$D/last-event"
mkdir -p "$FIX/home/.claude/polaris/model-state" .polaris/run
printf '1700000000\n' > "$FIX/home/.claude/polaris/model-state/rn-sid.approved"
printf '%s\nwalk-away\nreentries 0\n' "$(date +%s)" > .polaris/run/rn-sid.armed
AJ="{\"session_id\":\"rn-sid\",\"transcript_path\":\"$TR\",\"cwd\":\"$FIX/repo\",\"permission_mode\":\"auto\",\"stop_hook_active\":false,\"hook_event_name\":\"Stop\",\"background_tasks\":[],\"session_crons\":[]}"
rm -f "$D/run-blocks"; st "$RV" "$AJ"; st "$RV" "$AJ"; st "$RV" "$AJ"
echo "stalled: $([ -f .polaris/run/stalled ] && echo yes || echo no)"
echo "--- an armed conductor (finding 3): blocked once with the spawn sentence, then the real next says wait"
printf 'handoff\trn-sid\tag1\tgeneral-purpose\t200\n' > .polaris/agents/T-RN1.tsv
printf '%s\n' "1 handoff T-RN1" > "$D/last-event"
rm -f "$D/run-blocks"; st "$RV" "$AJ" ''
rst "$AJ"; rst "$AJ"; rst "$AJ"
echo "stalled: $([ -f .polaris/run/stalled ] && echo yes || echo no)"
echo "--- the lock fallback where the primary's .git is a file (N5)"
rm -f .polaris/run/rn-sid.armed
git init -q --separate-git-dir "$FIX/sepgit" "$FIX/sep" >/dev/null 2>&1
mkdir -p "$FIX/sep/ops/board/review" "$FIX/sep/.polaris/handover/rn-sid" "$FIX/sepgit/polaris-locks/T-SP1"
printf '%s\n' "1 handoff T-SP1" > "$FIX/sep/.polaris/handover/rn-sid/last-event"
SJ="{\"session_id\":\"rn-sid\",\"transcript_path\":\"$TR\",\"cwd\":\"$FIX/sep\",\"stop_hook_active\":false,\"hook_event_name\":\"Stop\"}"
sst() { rm -f "$FIX/sep/.polaris/handover/rn-sid/hops" "$FIX/sep/.polaris/handover/rn-sid/hopped-event"; printf '%s' "$SJ" | POLARIS_HANDOVER_NEXT="review T-SP1" bash "$HOOK" --test stop; }
echo ".git is a file: $([ -f "$FIX/sep/.git" ] && echo yes || echo no)"
printf '1\nsomeone\nT-SP1\nrn-sid\n-\n-\n' > "$FIX/sepgit/polaris-locks/T-SP1/meta"; sst
printf '1\nsomeone\nT-SP1\nother-sid\n-\n-\n' > "$FIX/sepgit/polaris-locks/T-SP1/meta"; sst
