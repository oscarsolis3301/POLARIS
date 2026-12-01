# pack lands the builder on the line (ops/contracts/never-stall.md § 16.2, T-396). For each owned file
# and each context file, pack's START HERE section names its top 5 symbols as `path:line name` (the ones
# the card's title or Why name first, then file order), the files that changed with it in the last 180
# days (top 3, 3 times or more) and the test files that name it — so the first edit needs no find, no
# show and no Read. Pinned:
#   1. a python file: the definition line wins over an earlier call; the name the title says comes
#      first; private names never print. Siblings: schema.json (4 commits, the first one included) prints,
#      notes.txt (2, plus a 17-file mass commit that does not count) does not, gone.txt (4, then deleted)
#      does not. The test file that names it prints.
#   2. a shell file given as a context file: its functions by their `name()` lines, not the comment that
#      mentions one first; the owned file that is not there yet, a glob and a dir/ entry print nothing.
#   3. a card whose files have nothing to say: no section at all, so every other pack stays as it was.
#
# HERMETIC (the pack-steps pattern): one throwaway repo under mktemp -d with its own board, the CLI run
# from inside it; only the START HERE section is sliced out of pack.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export POLARIS_AWAKE_HOME="$FIX/awake-home"   # never the real ~/.claude/polaris
( set -e
  git init -q -b main "$FIX/repo" 2>/dev/null || { git init -q "$FIX/repo"; git -C "$FIX/repo" symbolic-ref HEAD refs/heads/main; }
  cd "$FIX/repo"
  git config user.email t@t; git config user.name t
  mkdir -p src tests
  printf 'import os\n\n\ndef main():\n    return run_job(1)\n\n\ndef _private():\n    return 0\n\n\ndef run_job(x):\n    return x\n\n\nclass Worker:\n    pass\n' > src/worker.py
  printf '# tool_main runs tool_step\nhelper_count=2\ntool_main() {\n  tool_step\n}\n\ntool_step() { :; }\n_tool_private() { :; }\n' > src/tool.sh
  printf 'from src import worker\n' > tests/test_worker.py
  echo p > src/plain.txt; echo 0 > src/schema.json; echo 0 > src/notes.txt; echo 0 > src/gone.txt
  git add -A; git commit -qm init
  for k in 1 2 3; do
    echo "# $k" >> src/worker.py; echo "$k" >> src/schema.json; echo "$k" >> src/gone.txt
    [ "$k" = 1 ] && echo "$k" >> src/notes.txt
    git add -A; git commit -qm "pair $k"
  done
  for k in $(seq 1 15); do echo m > "src/mass_$k.txt"; done
  echo "# mass" >> src/worker.py; echo mass >> src/notes.txt
  git add -A; git commit -qm "mass edit"
  git rm -q src/gone.txt; git commit -qm "drop gone"
  bash "$KIT" init-board
  printf 'base: main\nlanding: integrator\n' > ops/CONVENTIONS.md
  git add -A; git commit -qm board
  mkdir -p .polaris/brain   # an empty brain: pack builds a missing one first (~30s here), no section reads it
  printf -- '---\nid: T-801\ntitle: move run_job out of the worker\ntype: feature\npoints: 2\nwsjf: 5\nrisk: normal\nowner: null\nbranch: null\nstatus: backlog\nfiles_owned:\n  - src/worker.py\n  - src/brandnew.py\n  - docs/*.md\n  - lib/\ncontext_files:\n  - src/tool.sh\nverify: []\n---\n## Why\nfixture\n' > ops/board/backlog/T-801.md
  printf -- '---\nid: T-802\ntitle: a plain card\ntype: feature\npoints: 1\nwsjf: 5\nrisk: normal\nowner: null\nbranch: null\nstatus: backlog\nfiles_owned:\n  - src/plain.txt\nverify: []\n---\n## Why\nfixture\n' > ops/board/backlog/T-802.md
) >/dev/null 2>&1
R="$FIX/repo"
S() { ( cd "$R" && bash "$KIT" pack "$1" 2>/dev/null ) | tr -d '\r' | awk '/^=== START HERE/{on=1} on&&/^=== /&&!/^=== START HERE/{exit} on&&NF{print}'; }

echo '== 1+2. an owned python file and a context shell file =='
S T-801
echo '== 3. nothing to say: no section =='
printf 'T-802: %s\n' "$(S T-802 | grep -c . || true) lines"
