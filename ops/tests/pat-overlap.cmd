# pat_overlap compares the FULL literal prefixes of two globs (text up to the first `*`): they can
# overlap only when one is a prefix of the other. Directory prefixes alone held unrelated
# ops/tests/<name>.* globs apart (T-401). Pure function, no repo needed.
. kit/ops/lib/ownership.sh; . kit/ops/lib/drift.sh
t() { if pat_overlap "$1" "$2"; then echo "yes $1 | $2"; else echo "no  $1 | $2"; fi; }
t 'ops/tests/new-task.*' 'ops/tests/tune-report.*'
t 'ops/tests/tune-report.*' 'ops/tests/new-task.*'
t 'src/api/*' 'src/*/handler.js'
t 'src/*/handler.js' 'src/api/*'
t 'a/b*' 'a/bc*'
t 'a/bc*' 'a/b*'
t 'a/b*' 'a/c*'
t 'ops/tests/x.*' 'ops/tests/x.*'
t 'src/a.js' 'src/*'
t 'src/db/' 'src/db/*.sql'
