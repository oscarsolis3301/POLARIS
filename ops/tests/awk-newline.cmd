# awk-newline — a value that can hold a newline reaches awk through ENVIRON, never -v (never-stall § 16.7).
# Real case, 2026-12-01 on the owner's Mac: `new` printed `awk: newline in string`. BSD awk (macOS) refuses a
# literal newline in a `-v name=value` assignment, prints that error and DROPS the newline, so a list arrives
# as one run-together string: `new`'s "what touches these files" advisory treated owned files as not owned,
# and the known-failures baseline never cut its two checkout roots. GNU awk and mawk accept it, so this golden
# puts a stand-in `awk` first on PATH that refuses a newline in any -v value, as BSD awk does — the check holds
# on every OS. Under it: (1) _wc_ids cuts both roots; (2) _card_reach on a card owning three files lists the
# test that names an owned file and is not owned, and not the owned test; (3) no `newline in string` anywhere.
# Sourced from kit/ops/lib on throwaway files. HERMETIC: mktemp fixture, fake HOME, POLARIS_PREFS= (machine
# layer off), no absolute path printed.
F="$(mktemp -d)"
trap 'rm -rf "$F"' EXIT
export HOME="$F/home" USERPROFILE="$F/home" POLARIS_PREFS=
unset CLAUDE_CONFIG_DIR
. kit/ops/lib/core.sh
. kit/ops/lib/ownership.sh
. kit/ops/lib/author.sh
. kit/ops/lib/integrate.sh
REAL_AWK="$(command -v awk)"
mkdir -p "$F/bin"
cat > "$F/bin/awk" <<SHIM
#!/usr/bin/env bash
nl='
'
prev=""
for a in "\$@"; do
  v=""
  case "\$prev" in -v) v="\$a";; esac
  case "\$a" in -v?*) v="\${a#-v}";; esac
  case "\$v" in *"\$nl"*) echo "awk: newline in string \${v%%\$nl*}..." >&2; exit 2;; esac
  prev="\$a"
done
exec "$REAL_AWK" "\$@"
SHIM
chmod +x "$F/bin/awk"
export PATH="$F/bin:$PATH"
echo "== 1. the stand-in refuses a -v newline, as BSD awk does"
awk -v x="a
b" 'BEGIN { print x }' 2>&1; echo "rc $?"
echo "== 2. _wc_ids cuts both roots"
printf 'FAILED /r/wave/tests/test_a.py::t - boom\nFAILED /r/base/tests/test_b.py::t - boom\n' > "$F/out"
_wc_ids "$F/out" /r/wave /r/base 2>&1
echo "== 3. _card_reach: a test naming an owned file, not on the card, is listed; the owned one is not"
R="$F/repo"
git init -q "$R"; git -C "$R" config core.autocrlf false
mkdir -p "$R/src" "$R/tests"
echo 'x = 1' > "$R/src/alpha.py"; echo 'y = 2' > "$R/src/beta.py"
echo 'import alpha' > "$R/tests/test_alpha.py"; echo 'import beta' > "$R/tests/test_beta.py"
git -C "$R" add -A
printf -- '---\nid: T-1\nfiles_owned:\n  - src/alpha.py\n  - src/beta.py\n  - tests/test_alpha.py\n---\n' > "$F/card.md"
: > "$F/S.tsv"
PRIMARY="$R" SURFACES="$F/S.tsv" SELF="$F/no-such-cli" _SURFACES_CACHED="" _SURFACES_CACHE=""
_card_reach "$F/card.md" 2>&1 | tr '\t' '|'
echo "== done"
