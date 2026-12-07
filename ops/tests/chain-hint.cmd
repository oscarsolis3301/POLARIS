# chain-hint — arc-speed.md § 5 (T-422): a chain card whose steps name SEPARATE files could build
# side by side as separate cards. triage prints one `hint:` note per such card AFTER line 1 (line 1
# never changes — every lane reader branches on it), and drift prints one ADVISORY line (never a
# finding: rc unchanged, also under --strict). One predicate, route.sh's chain_split_files.
# HERMETIC: a throwaway fixture repo under mktemp -d, the CLI run from INSIDE it.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
card() { # card <steps block> — rewrite the ONE fixture card T-1 (3 points, legal for the ready gate)
  printf -- '---\nid: T-1\ntitle: fixture chain\ntype: feature\npoints: 3\nwsjf: 5\nrisk: normal\nowner: null\nbranch: null\nstatus: ready\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - a/x.sh\n  - b/y.py\nsteps:\n%s\nverify: []\n---\n' "$1" > "$FIX/repo/ops/board/ready/T-1.md"
}
( set -e
  git init -q -b main "$FIX/repo" 2>/dev/null || { git init -q "$FIX/repo"; git -C "$FIX/repo" symbolic-ref HEAD refs/heads/main; }
  cd "$FIX/repo"
  git config user.email t@t; git config user.name t
  mkdir -p a b; echo x > a/x.sh; echo y > b/y.py
  git add -A; git commit -qm init
  bash "$KIT" init-board
  git add -A; git commit -qm board
  printf '# fixture contract\n' > ops/contracts/fix.md
) >/dev/null 2>&1
# 0) baseline: the same card with NO steps — line 1, and drift --strict's rc, to compare against.
card '  - 3 one step only, nothing to split'
BASE1="$(cd "$FIX/repo" && bash "$KIT" triage 2>&1 | sed -n 1p)"
( cd "$FIX/repo" && bash "$KIT" drift >/dev/null 2>&1 ); BRC=$?
( cd "$FIX/repo" && bash "$KIT" drift --strict >/dev/null 2>&1 ); BSRC=$?
echo "base: $BASE1 drift-rc=$BRC strict-rc=$BSRC"
# 1) SPLITTABLE: two steps, separate files (one in backticks) → the hint and the advisory, verbatim.
card '  - 1 the shell half in `a/x.sh`
  - 2 the python half in b/y.py'
OUT="$(cd "$FIX/repo" && bash "$KIT" triage 2>&1)"
printf '%s\n' "$OUT" | sed -n 1p
[ "$(printf '%s\n' "$OUT" | sed -n 1p)" = "$BASE1" ] && echo "line1-unchanged"
printf '%s\n' "$OUT" | grep '^   hint:'
OUT="$(cd "$FIX/repo" && bash "$KIT" triage T-1 2>&1)"
printf '%s\n' "$OUT" | grep -c "^   hint: T-1's steps"
DR="$(cd "$FIX/repo" && bash "$KIT" drift 2>&1)"; echo "drift-rc=$?"
printf '%s\n' "$DR" | grep 'advisory: T-1'
( cd "$FIX/repo" && bash "$KIT" drift --strict >/dev/null 2>&1 ); echo "strict-rc=$?"
# 2) the steps SHARE a file → no hint, no advisory.
card '  - 1 the first half in a/x.sh
  - 2 the second half in a/x.sh and b/y.py'
OUT="$(cd "$FIX/repo" && bash "$KIT" triage 2>&1)"
printf '%s\n' "$OUT" | sed -n 1p
printf '%s\n' "$OUT" | grep -c 'hint:'
( cd "$FIX/repo" && bash "$KIT" drift 2>&1 ) | grep -c 'advisory: T-1'
# 3) the steps name NO files → no hint, no advisory.
card '  - 1 the first half
  - 2 the second half'
OUT="$(cd "$FIX/repo" && bash "$KIT" triage 2>&1)"
printf '%s\n' "$OUT" | sed -n 1p
printf '%s\n' "$OUT" | grep -c 'hint:'
( cd "$FIX/repo" && bash "$KIT" drift 2>&1 ) | grep -c 'advisory: T-1'
# 4) only ONE step names a file → not splittable.
card '  - 1 the first half in a/x.sh
  - 2 the second half'
( cd "$FIX/repo" && bash "$KIT" triage 2>&1 ) | grep -c 'hint:'
exit 0
