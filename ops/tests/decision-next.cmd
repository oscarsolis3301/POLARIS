# 7.4.0 one-decision (ops/contracts/one-decision.md § 4, T-484): `next` keeps its line 1 and adds one
# `   decision open: <DID> — <question> (answer by typing: <the § 2 line>)` per open decision, after
# everything else. No decisions folder, an empty one, or only closed/odd files: output byte-for-byte
# unchanged. An unreadable or oddly formed file is skipped silently, `next` never fails on it.
# Hermetic, the review-next pattern: its own fixture repo, HOME faked, no path in the output.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"; mkdir -p "$FIX/home"
( set -e
  git init -q -b main "$FIX/repo" 2>/dev/null || { git init -q "$FIX/repo"; git -C "$FIX/repo" symbolic-ref HEAD refs/heads/main; }
  cd "$FIX/repo"
  git config user.email t@t; git config user.name t
  echo x > a.txt; git add -A; git commit -qm init
  bash "$KIT" init-board
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$FIX/repo"
export CLAUDE_CODE_SESSION_ID=dn-sid
T="$(printf '\t')"
D=ops/board/decisions
op() { # op <DID> <kind> <slug> <risk> <question> — line 1 of a decision file
  mkdir -p "$D"; printf 'open\t1700000000\t2026-01-01T00:00:00Z\t%s\t%s\tdn-sid\t%s\t%s\n' "$2" "$3" "$4" "$5" > "$D/$1.tsv"
}
opt() { printf 'option\t%s\t%s\n' "$2" "$3" >> "$D/$1.tsv"; }
nx() { bash "$KIT" next 2>&1; echo "rc $?"; }
BASE="$(nx)"
echo "--- no decision: the output of a board with no decisions folder"
printf '%s\n' "$BASE"
echo "--- an empty folder, then only a closed decision and odd files: byte-unchanged"
mkdir -p "$D"; [ "$(nx)" = "$BASE" ] && echo same
op D-1-aaaa choice - no "Which colour?"; opt D-1-aaaa red "Red"; opt D-1-aaaa blue "Blue"
printf 'answer\t1700000100\tred\towner\t2026-01-01T00:01:00Z\t2026-01-01\tred it is\n' >> "$D/D-1-aaaa.tsv"
printf 'garbage\n' > "$D/D-2-bbbb.tsv"
printf '' > "$D/D-3-cccc.tsv"
mkdir -p "$D/D-4-dddd.tsv"
[ "$(nx)" = "$BASE" ] && echo same
echo "--- two open decisions: two lines after line 1 (a choice and a plan), the closed one is not shown"
op D-5-eeee choice - yes "Merge the change now?"; opt D-5-eeee yes "Merge"; opt D-5-eeee later "Wait"
op D-6-ffff plan my-plan no "Approve plan my-plan?"; opt D-6-ffff go "Go"; opt D-6-ffff hold "Hold"
printf 'covers\tcard T-1\n' >> "$D/D-6-ffff.tsv"
nx
echo "--- oddly formed files are skipped silently: one option, bad id, bad kind, bad key, plan without go/hold, no slug"
op D-7-gggg choice - no "One option only"; opt D-7-gggg a "A"
op D-8-hhhh choice - no "Dup keys"; opt D-8-hhhh a "A"; opt D-8-hhhh a "B"
op D-9-iiii other - no "Bad kind"; opt D-9-iiii a "A"; opt D-9-iiii b "B"
op D-10-jjjj choice - no "Bad key"; opt D-10-jjjj A "A"; opt D-10-jjjj b "B"
op D-11-kkkk plan p2 no "Plan with odd options"; opt D-11-kkkk yes "Y"; opt D-11-kkkk no "N"
op D-12-llll plan - no "Plan without slug"; opt D-12-llll go "Go"; opt D-12-llll hold "Hold"
op D-13-0000 choice - no "Bad id letters"; opt D-13-0000 a "A"; opt D-13-0000 b "B"
op Dx-14-mmmm choice - no "Bad id prefix"; opt Dx-14-mmmm a "A"; opt Dx-14-mmmm b "B"
op D-15-nnnn choice - maybe "Bad risk"; opt D-15-nnnn a "A"; opt D-15-nnnn b "B"
nx
echo "--- an unreadable file never fails next"
if [ "$(id -u 2>/dev/null)" != 0 ]; then chmod 000 "$D/D-5-eeee.tsv" 2>/dev/null; fi
nx | sed -n '$p'
chmod 644 "$D/D-5-eeee.tsv" 2>/dev/null
echo "--- --do and --brief keep their shapes; --do shows the lines, --brief is not touched"
bash "$KIT" next --do 2>&1 | grep -c 'decision open:'
bash "$KIT" next --brief 2>&1 | grep -c 'decision open:' || true
