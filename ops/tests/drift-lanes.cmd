# drift-lanes — plan shapes that cost lanes (ops/contracts/faster-lanes.md § 2-3, T-460).
# HERMETIC: a throwaway repo under mktemp -d, the CLI run from INSIDE it.
# Pinned: 1. drift's two advisories, byte for byte and in order — DEPENDENCY, NO SHARED FILE (T-1 waits on
#   T-2 and shares no file; T-3 waits on T-1 and shares src/a.sh: no line; T-6 waits on done T-9: no line)
#   and SHARED TEST FILE (T-3 and T-6 over ops/tests/x.cmd vs ops/tests/x.*; T-4 and T-5 over
#   tests/foo_test.py vs tests/*, the first such entry of T-4 only; T-1 and T-3 share src/a.sh, no test
#   path: no line) — plus the § 2.3 READY GATE finding for each quoted verify item of ready T-2 (a quote
#   inside an item, or a lone quote, is not quoting). 2. with T-2's verify unquoted: the advisories still
#   print, the verdict is clean and --strict is rc 0.
unset CLAUDE_CODE_SESSION_ID
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"
R="$FIX/repo"
card() { # card <column> <id> <files_owned block> <depends_on> [verify block]
  printf -- '---\nid: %s\ntitle: fixture %s\npoints: 1\nrisk: normal\nstatus: %s\nfiles_owned:\n%s\ndepends_on: %s\nverify:\n%s\n---\n' \
    "$2" "$2" "$1" "$3" "$4" "${5:-  - true}" > "$R/ops/board/$1/$2.md"
}
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/a.sh
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\nlanding: integrator\n' > ops/CONVENTIONS.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
card backlog T-1 '  - src/a.sh' '[T-2]'
card ready T-2 '  - src/b.sh' '[]' '  - bash ops/polaris check
  - "bash ops/polaris doctor --fast"
  - echo "inner quotes"
  - '"'"'true'"'"'
  - "'
card backlog T-3 '  - src/a.sh
  - ops/tests/x.cmd' '[T-1]'
card active T-4 '  - src/c.sh
  - tests/foo_test.py
  - tests/bar_test.py' '[]'
card review T-5 '  - tests/*' '[]'
card backlog T-6 '  - ops/tests/x.*' '[T-9]'
card done T-9 '  - src/old.sh' '[]'
echo '== 1. the advisories and the quoted verify lines'
( cd "$R" && bash "$KIT" drift 2>/dev/null ) | tr -d '\r'
( cd "$R" && bash "$KIT" drift --strict >/dev/null 2>&1 ); echo "strict-rc=$?"
echo '== 2. T-2 unquoted: the advisories alone never count'
card ready T-2 '  - src/b.sh' '[]' '  - bash ops/polaris check
  - echo "inner quotes"'
( cd "$R" && bash "$KIT" drift 2>/dev/null ) | tr -d '\r'
( cd "$R" && bash "$KIT" drift --strict >/dev/null 2>&1 ); echo "strict-rc=$?"
# 3. new (§ 3.1): a draft whose verify line 2 is quoted is refused with the unquoted form — rc 1, nothing
#   on stdout, the board's files identical. 4. new (§ 3.2): the reach block's one-file test lines name the first
#   line holding the name — trimmed, a TAB as one space, cut to 80 characters with … (one line carries a
#   multi-byte character before the cut, so the cut counts characters) — and the resolve line follows.
( set -e
  cd "$R"
  mkdir -p tests .polaris/drafts
  printf '# header\n\t  import alpha\tnow  \n' > tests/test_alpha.py
  printf 'x\nconst beta = "\303\251' > tests/beta.test.js
  i=0; while [ "$i" -lt 90 ]; do printf 'b' >> tests/beta.test.js; i=$((i+1)); done
  printf '"\n' >> tests/beta.test.js
  echo y > src/alpha.py; echo z > src/beta.js
  git add -A; git commit -qm tests
  printf -- '---\ntitle: quoted\nplan: p\npoints: 1\nrisk: normal\nfiles_owned:\n  - src/q.sh\ndepends_on: []\nverify:\n  - true\n  - "bash ops/polaris check --only q"\n---\n## Why\nfixture\n' > .polaris/drafts/q.md
  printf -- '---\ntitle: alpha and beta\nplan: p\npoints: 1\nrisk: normal\nfiles_owned:\n  - src/alpha.py\n  - src/beta.js\ndepends_on: []\nverify:\n  - true\n---\n## Why\nfixture\n' > .polaris/drafts/a.md
) >/dev/null 2>&1
cd "$R"
echo '== 3. new refuses a quoted verify line'
snap() { find ops/board -type f | LC_ALL=C sort | while IFS= read -r f; do printf '%s ' "$f"; cksum < "$f"; done; }
B0="$(snap)"
rc=0; bash "$KIT" new .polaris/drafts/q.md > "$FIX/out" 2> "$FIX/err" || rc=$?
printf 'rc=%s %s| stdout %s | board %s\n' "$rc" "$(tr -d '\r' < "$FIX/err" | tr '\n' ' ')" \
  "$([ -s "$FIX/out" ] && echo PRINTED || echo empty)" \
  "$([ "$B0" = "$(snap)" ] && echo identical || echo CHANGED)"
echo '== 4. the reach block names the pinned line, then the resolve line'
bash "$KIT" new .polaris/drafts/a.md 2>&1 >/dev/null | tr -d '\r'
