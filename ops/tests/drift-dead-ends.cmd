# no-dead-ends (7.4.0 wave 4, T-476): drift.sh's three dead ends, contract ops/contracts/no-dead-ends.md.
#   § 10  test-map rows carry their command and can be removed: `surfaces --remove <glob> -m "why"`
#         takes out every row whose surface EQUALS the glob — refusing without a why, from a
#         worktree or a feat branch, with no such row, or over uncommitted edits — commits the
#         removal in the primary with the why and who, logs an event, and never opens RULES.tsv;
#         `surfaces` says how out of a `-` row while test_select: is unset; --apply never writes `-`.
#   § 11  a done card's leftover branch whose every change is already in main says so — compared
#         by CONTENT (patch-ids, then a merge that changes nothing), never by names or dates. A
#         branch with a change main lacks — never landed, or landed then reverted — stays diverged,
#         and so does one still checked out in a worktree (amend-T-476 § 2: it may hold uncommitted work).
#         amend-T-476: --remove also refuses while any task lock exists (a removal mid-card would
#         switch the stale-tests gate off for the cards in flight) and off the base branch; the why is
#         committed verbatim (a leading `#` survives); drift prints each removal as an advisory until
#         the next finish, read from the removal commits on main since the commit the stamp names.
#   § 12  `rules` in a linked worktree health-checks THAT worktree's ops/RULES.tsv; enforcement —
#         the guard's `_rules` gate and `verify` — keeps reading the primary's, so a rule deleted or
#         weakened in a worktree's copy is still enforced there.
#
# HERMETIC: throwaway repos under mktemp -d, the CLI run from INSIDE them — polaris anchors to the
# fixture's own primary — so no live-board write can red this golden. Nothing printed carries a sha,
# a time, a user or a host.
KIT="$(pwd)/kit/ops/polaris"
KIT_LIB="$(dirname "$KIT")/lib"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
mk() { # mk <name> — a throwaway repo on main with a seeded board, committed
  ( set -e
    git init -q -b main "$FIX/$1" 2>/dev/null || { git init -q "$FIX/$1"; git -C "$FIX/$1" symbolic-ref HEAD refs/heads/main; }
    cd "$FIX/$1"; git config user.email t@t; git config user.name t
    mkdir -p src; echo x > src/a.txt
    git add -A; git commit -qm init
    bash "$KIT" init-board
    git add -A; git commit -qm board
  ) >/dev/null 2>&1
}
P() { ( cd "$1" && shift && bash "$KIT" "$@" 2>&1 ); printf 'rc %s\n' "$?"; }

# ---- § 11 the leftover-branch finding --------------------------------------------------------
mk cr
( set -e; cd "$FIX/cr"
  # T-5: its one change was cherry-picked onto main — a different commit (-x: never the same sha), the same patch.
  git checkout -q -b feat/T-5; echo five > src/five.txt; git add -A; git commit -qm 'feat: T-5 five'
  git checkout -q main; git cherry-pick -x feat/T-5
  # T-6: a change main never took.
  git checkout -q -b feat/T-6; echo six > src/six.txt; git add -A; git commit -qm 'feat: T-6 six'
  git checkout -q main
  # T-7: main took the patch, then reverted it — the patch-id still matches, the change is gone.
  git checkout -q -b feat/T-7; echo seven > src/seven.txt; git add -A; git commit -qm 'feat: T-7 seven'
  git checkout -q main; git cherry-pick -x feat/T-7; git revert --no-edit HEAD
  # T-8: fully applied like T-5, but still checked out in a worktree holding uncommitted work.
  git checkout -q -b feat/T-8; echo eight > src/eight.txt; git add -A; git commit -qm 'feat: T-8 eight'
  git checkout -q main; git cherry-pick -x feat/T-8
  git worktree add -q "$FIX/cr-wt8" feat/T-8; echo 'not committed' > "$FIX/cr-wt8/src/dirt.txt"
  for t in 5 6 7 8; do printf -- '---\nid: T-%s\npoints: 1\nstatus: done\n---\n' "$t" > "ops/board/done/T-$t.md"; done
) >/dev/null 2>&1
echo '== § 11 one fully-applied branch; two real divergences; one applied but checked out in a worktree =='
( cd "$FIX/cr" && bash "$KIT" drift 2>/dev/null ) | grep 'CRUFT'
echo '-- the finding deletes nothing --'
git -C "$FIX/cr" for-each-ref --format='%(refname:short)' 'refs/heads/feat/*'

# ---- § 12 rules health reads the worktree's file; enforcement does not ----------------------
mk ru
( set -e; cd "$FIX/ru"
  printf 'secret/\tpath\t-\ta fixture danger zone\n' >> ops/RULES.tsv
  git add -A; git commit -qm 'rule: secret/'
  printf -- '---\nid: T-1\npoints: 1\nstatus: active\nfiles_owned:\n  - secret/x.txt\n  - ops/RULES.tsv\nverify:\n  - true\n---\n' > ops/board/active/T-1.md
  git worktree add -q -b feat/T-1 "$FIX/ru-wt" main
  cd "$FIX/ru-wt"
  # the card deletes the secret/ rule and adds one of its own
  grep -v '^secret/' ops/RULES.tsv > ops/RULES.tmp; mv ops/RULES.tmp ops/RULES.tsv
  printf 'docs/\tpath\t-\ta rule this card adds\n' >> ops/RULES.tsv
) >/dev/null 2>&1
echo '== § 12 rules in the worktree: its own file, the new row seen, the deleted one gone =='
P "$FIX/ru-wt" rules | grep -E "^rules:|^docs/|^secret/|rule\(s\)|^rc"
echo '== § 12 rules in the primary: the primary file, no reading line =='
P "$FIX/ru" rules | grep -E "^rules:|^docs/|^secret/|rule\(s\)|^rc"
echo '== § 12 the guard gate in the worktree still denies secret/ (the primary rule) =='
P "$FIX/ru-wt" _rules secret/x.txt
echo '== § 12 verify in the worktree still refuses a change under secret/ =='
( set -e; cd "$FIX/ru-wt"; mkdir -p secret; echo s > secret/x.txt; git add -A; git commit -qm 'feat: T-1 secret' ) >/dev/null 2>&1
P "$FIX/ru-wt" verify T-1 | grep -E '⛔|^rc'
echo '== § 12 weakened, not deleted: the rule narrowed to a path nothing touches — still enforced =='
( set -e; cd "$FIX/ru-wt"
  { cat ops/RULES.tsv; printf 'secret/never/\tpath\t-\ta fixture danger zone\n'; } > ops/RULES.tmp; mv ops/RULES.tmp ops/RULES.tsv
  git add -A; git commit -qm 'feat: T-1 weaken' ) >/dev/null 2>&1
P "$FIX/ru-wt" rules | grep -E "^rules:|^secret|rule\(s\)|^rc"
P "$FIX/ru-wt" _rules secret/x.txt
echo '== § 12 a worktree with no ops/RULES.tsv says so, and which file it read =='
( set -e; cd "$FIX/ru"; git worktree add -q -b feat/T-3 "$FIX/ru-wt3" main; cd "$FIX/ru-wt3"; rm -f ops/RULES.tsv ) >/dev/null 2>&1
P "$FIX/ru-wt3" rules | grep -E "^rules:|^secret|rule\(s\)|^rc"

# ---- § 10 the test map: rows removed by command, the advisory, --apply never writes `-` ---------
mk sr
( set -e; cd "$FIX/sr"
  sed 's|^#ops/SURFACES.tsv|ops/SURFACES.tsv|' ops/RULES.tsv > ops/RULES.tmp && mv ops/RULES.tmp ops/RULES.tsv
  printf 'voice: standard\ntest: true\n' > ops/CONVENTIONS.md
  git config commit.cleanup strip   # a repo whose commits strip `#` lines: the why must survive anyway
  mkdir -p src/api tests/api tests/unit; for f in src/api/b.txt tests/t.txt tests/api/t.txt tests/unit/t.txt; do echo t > "$f"; done
  printf 'src/\ttests/\t-\tbroad\n'                           >> ops/SURFACES.tsv
  printf 'src/\ttests/unit/\tpytest tests/unit/\tbroad unit\n' >> ops/SURFACES.tsv
  printf 'src/*\ttests/\t-\tstar\n'                           >> ops/SURFACES.tsv
  printf 'src/api/\ttests/api/\tpytest tests/api/\tapi\n'     >> ops/SURFACES.tsv
  git add -A; git commit -qm map
  git worktree add -q -b feat/T-2 "$FIX/sr-wt" main
) >/dev/null 2>&1
cp -R "$FIX/sr" "$FIX/srfeat"; ( cd "$FIX/srfeat" && git worktree prune && git checkout -q -b feat/T-X ) >/dev/null 2>&1
cp -R "$FIX/sr" "$FIX/srother"; ( cd "$FIX/srother" && git worktree prune && git checkout -q -b release ) >/dev/null 2>&1
cp "$FIX/sr/ops/RULES.tsv" "$FIX/rules0"
rows() { grep -v '^[[:space:]]*#' "$1/ops/SURFACES.tsv" | grep -v '^[[:space:]]*$' || true; }
echo '== § 10 surfaces: a `-` row with test_select: unset gets the advisory, per row =='
P "$FIX/sr" surfaces | grep -E 'advisory|surface row|^rc'
echo '== § 10 --remove refuses: no -m · an empty -m · a worktree · a feat branch · off main · no such row =='
P "$FIX/sr" surfaces --remove src/
P "$FIX/sr" surfaces --remove src/ -m ''
P "$FIX/sr-wt" surfaces --remove src/ -m 'from a worktree'
P "$FIX/srfeat" surfaces --remove src/ -m 'from a feat branch'
P "$FIX/srother" surfaces --remove src/ -m 'from another branch'
P "$FIX/sr" surfaces --remove lib/ -m 'no such row'
P "$FIX/sr" surfaces --remove 'src/a*' -m 'a glob is never matched as a glob'
echo '== § 10 --remove refuses over uncommitted edits to the map =='
printf 'lib/\ttests/\t-\tunreviewed\n' >> "$FIX/sr/ops/SURFACES.tsv"
P "$FIX/sr" surfaces --remove src/ -m 'stale'
git -C "$FIX/sr" checkout -q -- ops/SURFACES.tsv
echo '== § 10 --remove refuses while a card is in flight (a task lock exists): nothing written =='
cp "$FIX/sr/ops/SURFACES.tsv" "$FIX/map-sr0"
mkdir -p "$FIX/sr/.git/polaris-locks/T-2" "$FIX/sr/.git/polaris-locks/T-4"
P "$FIX/sr" surfaces --remove src/ -m 'mid-card'
if cmp -s "$FIX/map-sr0" "$FIX/sr/ops/SURFACES.tsv"; then echo 'ops/SURFACES.tsv: byte-identical'; else echo 'ops/SURFACES.tsv: CHANGED'; fi
echo "events: $(grep -c '"ev":"surfaces-remove"' "$FIX/sr/ops/board/EVENTS.ndjson" 2>/dev/null)"
rm -rf "$FIX/sr/.git/polaris-locks/T-2" "$FIX/sr/.git/polaris-locks/T-4"
echo '== § 10 --remove src/: exactly the two rows whose surface IS src/ — not src/*, not src/api/ =='
P "$FIX/sr" surfaces --remove src/ -m 'the folder moved to another stack'
rows "$FIX/sr"
if cmp -s "$FIX/rules0" "$FIX/sr/ops/RULES.tsv"; then echo 'ops/RULES.tsv: byte-identical'; else echo 'ops/RULES.tsv: CHANGED'; fi
echo '-- committed in the primary, with the why and who --'
git -C "$FIX/sr" log -1 --format=%B | sed 's/^Removed-by: .*/Removed-by: <who>/'
echo "tree clean: $( [ -z "$(git -C "$FIX/sr" status --porcelain -- ops/SURFACES.tsv)" ] && echo yes || echo no)"
echo '-- the board event --'
grep '"ev":"surfaces-remove"' "$FIX/sr/ops/board/EVENTS.ndjson" | sed 's/.*"id":"\([^"]*\)".*"note":"\([^"]*\)".*/id=\1 note=\2/'
echo '== § 10 after the removal: surfaces and drift =='
P "$FIX/sr" surfaces | grep -E 'advisory|surface row|^rc'
drift_sr() { ( cd "$FIX/sr" && bash "$KIT" drift 2>/dev/null ) | grep -E 'SURFACES|board clean|finding' \
  | sed -E 's/ by [^ ]+ at [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2} UTC/ by <who> at <when> UTC/'; }
drift_sr
echo '== § 10 a why with a leading # and a newline: kept verbatim in the commit, one line in the event =='
P "$FIX/sr" surfaces --remove src/api/ -m '# moved out
# a second line that begins with #, kept'
git -C "$FIX/sr" log -1 --format=%B | sed 's/^Removed-by: .*/Removed-by: <who>/'
drift_sr
echo '== § 10 the window is keyed on commits: a forged stamp and a scrubbed EVENTS file hide nothing =='
mkdir -p "$FIX/sr/.polaris"; printf '0 9999999999\n' > "$FIX/sr/.polaris/finish-stamp"
grep -v '"ev":"surfaces-remove"' "$FIX/sr/ops/board/EVENTS.ndjson" > "$FIX/ev.tmp"; cp "$FIX/ev.tmp" "$FIX/sr/ops/board/EVENTS.ndjson"
drift_sr
echo '== § 10 a finish after the removals (its stamp names the commit they are in) closes the window =='
printf '%s %s\n' "$(git -C "$FIX/sr" rev-parse HEAD)" "$(date +%s)" > "$FIX/sr/.polaris/finish-stamp"
drift_sr
echo '== § 10 --apply skips a proposal row whose cmd is `-`; a row with a command is written =='
printf 'RUNNER\tpytest\tpytest {tests}\nROW\tsrc/a/\ttests/a/\t-\ta\nROW\tsrc/b/\ttests/b/\tpytest tests/b/\tb\n' > "$FIX/prop"
( . "$KIT_LIB/core.sh"; . "$KIT_LIB/drift.sh"
  SURFACES="$FIX/ap.tsv"; CONV="$FIX/ap-conv.md"; printf 'voice: standard\n' > "$CONV"
  surfaces_apply "$FIX/prop" >/dev/null 2>&1
  grep -v '^#' "$SURFACES" )

# ---- amend-T-476 § 7: the close prints a removal before that finish's stamp moves past it ------
# A removal, then finish: qa passes drift's SURFACES REMOVED advisory on, so the close shows it; the
# finish stamps the commit the removal is in, so a second finish no longer prints it.
unset CLAUDE_CODE_SESSION_ID
mk fr
( set -e; cd "$FIX/fr"
  printf 'src/\ttests/\tpytest tests/\tbroad\n' >> ops/SURFACES.tsv
  git add -A; git commit -qm map
  bash "$KIT" surfaces --remove src/ -m 'the folder moved'
) >/dev/null 2>&1
fin() { OUT="$(cd "$FIX/fr" && bash "$KIT" finish 2>&1)"; RC=$?
  echo "rc=$RC"
  printf '%s\n' "$OUT" | grep -oE 'finish: (run complete|not done)'
  printf '%s\n' "$OUT" | grep 'SURFACES REMOVED' \
    | sed -E 's/ by [^ ]+ at [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2} UTC/ by <who> at <when> UTC/'
  echo "SURFACES REMOVED lines: $(printf '%s\n' "$OUT" | grep -c 'SURFACES REMOVED')"; }
echo '== § 7 the first finish after a removal prints it in the close =='
fin
echo '== § 7 a second finish does not print it again =='
fin
