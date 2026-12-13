# decision-pulse — one-decision § 4 (T-491 step 1): while a decision is open, the pulse of an armed run
# says `ok` and one note where it would say `parked` (_pulse_gated) or an idle `ok` — the oldest open
# decision, `+ <m> more open` appended — and fires no `notify-gate parked`. Work left is unchanged
# (`act …`), a closed decision counts for nothing, and an unarmed pulse is unchanged.
#
# HERMETIC: a throwaway repo, fake HOME/USERPROFILE, no remote; the notify: hook appends to a file.
unset CLAUDE_CODE_SESSION_ID CLAUDE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT POLARIS_HOME CLAUDE_CONFIG_DIR
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'cd /; rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_PREFS=
export POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_HEAVY_DIR="$FIX/heavy"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\n' > ops/CONVENTIONS.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
export CLAUDE_CODE_SESSION_ID=dp-sid
RUN="$R/.polaris/run"
D="ops/board/decisions"
mkdir -p "$RUN"
printf 'notify: echo "$POLARIS_EV $POLARIS_ID" >> "%s/notified"\n' "$FIX" >> ops/CONVENTIONS.md
git commit -qam notify >/dev/null 2>&1
mask() { sed -E 's/D-([0-9]+)-[a-z2-7]{4}/D-\1-rrrr/g'; }
P() { bash "$KIT" pulse 2>&1 | mask; printf 'rc %s\n' "${PIPESTATUS[0]}"; }
card() { printf -- '---\nid: %s\ntitle: t\nplan: walk\npoints: 1\nrisk: normal\nstatus: %s\nfiles_owned:\n  - src/a.txt\n---\n' "$2" "$1" > "ops/board/$1/$2.md"; }

echo '== not armed, a decision open: unchanged =='
bash "$KIT" defer --ask -m "which colour for the header?" --option red=Red --option blue=Blue 2>&1 | mask
P
printf '%s\nwalk\nreentries 0\n' "$(( $(date +%s) - 60 ))" > "$RUN/dp-sid.armed"

echo '== armed, a card in another lane (idle ok): the decision note instead of next: wait =='
card active T-1
P
rm -f ops/board/active/T-1.md

echo '== armed, a waiting question and nothing else (would park): ok and the note, nobody told =='
bash "$KIT" defer --ask -m "ship the text as drafted?" >/dev/null 2>&1
P
P
sleep 1; echo "told waiting: $(grep -c '^waiting' "$FIX/notified" 2>/dev/null | tr -d ' ')"

echo '== two more open: the oldest, + 2 more open =='
bash "$KIT" defer --ask --plan walk -m "Approve plan walk?" >/dev/null 2>&1
bash "$KIT" defer --ask -m "which font?" --option serif=Serif --option sans=Sans >/dev/null 2>&1
P

echo '== work left: unchanged (act) =='
card ready T-2
P | head -1
rm -f ops/board/ready/T-2.md

echo '== every decision closed: parked again, told once =='
for f in "$D"/D-*.tsv; do printf 'answer\t1\t-\tsuperseded\t-\t2026-01-01\tclosed by the test\n' >> "$f"; done
P
i=0; while ! grep -q '^waiting' "$FIX/notified" 2>/dev/null && [ "$i" -lt 50 ]; do sleep 0.1; i=$(( i + 1 )); done
echo "told waiting: $(grep -c '^waiting' "$FIX/notified" 2>/dev/null | tr -d ' ')"
