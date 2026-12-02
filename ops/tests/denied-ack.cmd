# denied-ack — never-stall § 18.3 (T-416). A tool call the safety check refused during an armed run is
# a row in .polaris/run/denied.tsv; finish parks on it and names the owner's answer, `approve --denied <n>
# -m "<the owner's words>"`. The answer appends `<denied ts>\t<who>\t<date>\t<msg>` to denied-acked.tsv,
# never edits denied.tsv, and finish stops naming that row. Same containment as approve: refused on
# feat/*, -m required, every refusal writes nothing.
#
# Cases: 1 armed, one denied row → parked, the line names `approve --denied 1` · 2 refusals (no -m, a row
# that does not exist, not a number, feat/*) write nothing · 3 `approve --denied 1 -m yes` → one acked row,
# denied.tsv byte-identical · 4 the same again adds nothing · 5 re-armed → finish rc 0, no denied line ·
# 6 a second denied row (its own ts — the ts is the key) → finish names `--denied 2` only; `--denied
# all` answers it; finish rc 0.
#
# HERMETIC: a throwaway repo under mktemp -d, fake HOME/USERPROFILE, the heavy-slot dir inside the
# fixture, no session id. Epochs are planted relative to `date +%s` so no time prints; who/date masked.
unset CLAUDE_CODE_SESSION_ID CLAUDE_SESSION_ID
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_HEAVY_DIR="$FIX/heavy" POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_PREFS=
mkdir -p "$HOME"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
RUN=.polaris/run
NOW="$(date +%s)"
mkdir -p "$RUN"
arm() { printf '%s\nwalk\nreentries 0\n' "$NOW" > "$RUN/s1.armed"; }
F() { OUT="$(bash "$KIT" finish 2>&1)"; RC=$?
  echo "rc=$RC"
  printf '%s\n' "$OUT" | grep -E '^(⛔ |✅ finish: )' | sed -E 's/^run: .*/run: …/'
}
A() { bash "$KIT" approve "$@" 2>&1 | sed -E 's/^/  /'; echo "  rc=${PIPESTATUS[0]}"; }
acked() { if [ -f "$RUN/denied-acked.tsv" ]; then
    sed -E 's/\t[^\t]*@[^\t]*\t[0-9]{4}-[0-9]{2}-[0-9]{2}\t/\t<who>\t<date>\t/; s/^[0-9]+/<ts>/; s/\t/|/g; s/^/  acked: /' "$RUN/denied-acked.tsv"
  else echo "  acked: (no file)"; fi; }

echo "== 1. armed, one denied row — finish parks and names the answer =="
printf '%s\tBash\trm -rf build\n' "$NOW" > "$RUN/denied.tsv"
SUM="$(cksum < "$RUN/denied.tsv")"
arm
F

echo "== 2. refusals write nothing =="
A --denied 1
A --denied 9 -m yes
A --denied x -m yes
git switch -q -c feat/T-9
A --denied 1 -m yes
git switch -q main
acked

echo "== 3. approve --denied 1 -m yes — recorded; denied.tsv untouched =="
A --denied 1 -m yes
acked
echo "  denied.tsv: $([ "$(cksum < "$RUN/denied.tsv")" = "$SUM" ] && echo byte-identical || echo CHANGED)"

echo "== 4. the same answer again adds nothing =="
A --denied 1 -m yes
echo "  acked rows: $(wc -l < "$RUN/denied-acked.tsv" | tr -d ' ')"

echo "== 5. re-armed — finish no longer names it =="
arm
F

echo "== 6. a second denied row — only it is named; --denied all answers it =="
printf '%s\tWrite\tsrc/vault/key.txt\n' "$(( NOW + 1 ))" >> "$RUN/denied.tsv"
arm
F
arm
A --denied all -m "go ahead"
acked
F
