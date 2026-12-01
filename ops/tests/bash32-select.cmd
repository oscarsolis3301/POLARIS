# bash32-select — surface_select_cmd fills a test_select template's {tests} with the matched globs,
# byte-for-byte, under whatever bash runs the suite (never-stall § 16.5). macOS /bin/bash 3.2 kept a
# quoted ${var//pat/"rep"} replacement's quotes literally (`a "x/" b`); bash 5.2 expands an unquoted
# `&`. Both are pinned here: plain globs, every {tests} replaced, a glob holding `&` and `\`, a quote
# in the template, and a template without {tests}. Sourced from kit/ops/lib/core.sh (+ ownership.sh, the
# matcher) on throwaway files.
# HERMETIC: mktemp fixture, fake HOME, POLARIS_PREFS= (machine layer off).
F="$(mktemp -d)"
trap 'rm -rf "$F"' EXIT
export HOME="$F/home" USERPROFILE="$F/home" POLARIS_PREFS=
unset CLAUDE_CONFIG_DIR
. kit/ops/lib/core.sh
. kit/ops/lib/ownership.sh
printf 'src/api/\ttests/api/\t-\tapi [T-9]\n' > "$F/S.tsv"
printf 'src/db/\ttests/d&b\\x/\t-\tdb [T-8]\n' >> "$F/S.tsv"
printf 'src/api/x.py\n' > "$F/p-api"
printf 'src/api/x.py\nsrc/db/y.py\n' > "$F/p-two"
SURFACES="$F/S.tsv"; _SURFACES_CACHED=""; _SURFACES_CACHE=""
s() { printf 'test_select: %s\n' "$1" > "$F/conv"; CONV="$F/conv"; printf '[%s] -> [%s]\n' "$1" "$(surface_select_cmd "$F/$2")"; }
s 'a {tests} b' p-api
s 'run {tests} then {tests}' p-api
s '{tests}' p-two
s 'say "{tests}" done' p-two
s 'run-everything' p-two
