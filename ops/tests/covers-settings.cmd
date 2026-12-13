# covers-settings — the plan gate shows the two settings a run cannot change later
# (ops/contracts/faster-lanes.md § 8, T-463). `preflight <slug> --covers` ends, after its last `- `
# line (the nothing line included), with exactly two lines: the effective autonomy (`cfg autonomy
# trusted`) and the lane cap (`lane_cap`, the number `fleet --cap` prints). Pinned for autonomy
# unset/standard x autolaunch_max unset/3/max (max with the CPU count faked to 8 → 7), plus a plan
# with a high-risk card (the two lines follow its last `- ` line) and `fleet --cap` agreeing. rc 0.
#
# HERMETIC: one throwaway repo with its own board and no remote, HOME/USERPROFILE faked.
unset CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN POLARIS_HEAVY_TOKEN POLARIS_HEAVY_WAIT
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'cd /; rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home"
export POLARIS_AWAKE_HOME="$FIX/awake-home" POLARIS_HEAVY_DIR="$FIX/heavy"
export POLARIS_LANE_CAP_CPUS=8
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t
  mkdir -p src; echo x > src/a.txt
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\n' > ops/CONVENTIONS.md
  printf '# fixture contract\n' > ops/contracts/fix.md
  git add -A; git commit -qm board
) >/dev/null 2>&1
cd "$R"
for a in unset standard; do
  for m in unset 3 max; do
    { printf 'base: main\n'
      [ "$a" = unset ] || printf 'autonomy: %s\n' "$a"
      [ "$m" = unset ] || printf 'autolaunch_max: %s\n' "$m"; } > ops/CONVENTIONS.md
    echo "== autonomy $a · autolaunch_max $m: the nothing line, then the two lines =="
    bash "$KIT" preflight fix --covers 2>&1; echo "rc $?"
    bash "$KIT" fleet --cap 2>&1
  done
done
echo '== a high-risk card: the two lines follow the last - line =='
printf 'base: main\n' > ops/CONVENTIONS.md
printf -- '---\nid: T-C1\ntitle: fixture T-C1\ntype: feature\nplan: fix\npoints: 1\nwsjf: 5\nrisk: high\nowner: null\nbranch: null\nstatus: ready\ncontract: ops/contracts/fix.md\nfiles_owned:\n  - src/a.txt\nneeds: [delete]\napproved:\nverify: []\n---\n## Notes\n' > ops/board/ready/T-C1.md
bash "$KIT" preflight fix --covers 2>&1; echo "rc $?"
