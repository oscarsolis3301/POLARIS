# wave-baseline — a wave is red only for failures its base does not already have (never-stall § 16.4).
# Real case: a repo with 308 tests red on main failed every seal, and each one cost an extra hour of two
# full suites diffed by hand. Now, when a wave-check command fails, the seal runs THAT command once on the
# base (the wave's merge base) in a scratch worktree, caches the base's failure ids per base commit and
# command, and goes red only on the new ones. Safe by construction: no scratch worktree, another exit code
# or nothing to compare → red, with the why. Never green by default.
# The fixture's runners write `wave` or `base` to $WCLOG per run (by where they ran), so "did the base run,
# and how often" is a line count, never a time. main carries one old failure (src/old.sh) from the start.
# HERMETIC: one throwaway repo under mktemp -d, no remote, HOME, USERPROFILE and POLARIS_AWAKE_HOME faked
# together. No sha, date or absolute path printed.
# 7.4.0 review-gate: the wave check runs in a clean copy of the wave's tip (review-gate.md § 8.1) — one
# `in a clean copy` line per check, and a runner's rootdir is that copy (.polaris/clean/seal-<date>).
unset CLAUDE_CODE_SESSION_ID POLARIS_INT_TOKEN POLARIS_SEAL_NOCHECK POLARIS_HEAVY_TOKEN POLARIS_HEAVY_DIR POLARIS_SEAL_LIMIT
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
mkdir -p "$FIX/home"
export HOME="$FIX/home" USERPROFILE="$FIX/home"
export POLARIS_AWAKE_HOME="$FIX/awake-home"
export WCLOG="$FIX/runs"; : > "$WCLOG"
R="$FIX/repo"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  mkdir -p src t
  echo bad > src/old.sh; echo good > src/a.sh
  # a pytest-shaped runner: FAILED/ERROR node ids, a rootdir line that differs per checkout, rc 2 on a crash
  cat > t/pt.sh <<'EOF'
case "$(pwd)" in *"/.polaris/baseline/"*) echo base >> "$WCLOG";; *) echo wave >> "$WCLOG";; esac
echo "rootdir: $(pwd)"
rc=0
for f in src/*.sh; do
  n="$(basename "$f" .sh)"
  if grep -q crash "$f"; then echo "ERROR tests/test_$n.py"; rc=2; fi
  if grep -q bad "$f"; then echo "FAILED tests/test_$n.py::test_it - assert 'bad' == 'good'"; [ "$rc" -ne 0 ] || rc=1; fi
done
echo "== short test summary, rc $rc =="
exit $rc
EOF
  # a golden-shaped runner: `⛔ <name> — output differs:` and its diff lines
  cat > t/gold.sh <<'EOF'
case "$(pwd)" in *"/.polaris/baseline/"*) echo base >> "$WCLOG";; *) echo wave >> "$WCLOG";; esac
rc=0
for f in src/*.sh; do
  n="$(basename "$f" .sh)"
  if grep -q bad "$f"; then printf '⛔ %s — output differs:\n-good\n+bad (in %s)\n' "$n" "$(pwd)"; rc=1; fi
done
exit $rc
EOF
  git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'base: main\nlanding: integrator\ntest: bash t/pt.sh\nwave_check: 0\n' > ops/CONVENTIONS.md
  git add -A; git commit -qm board
  printf '# SPRINT 1 — wave baseline  capacity: 20\n' > ops/SPRINT.md
) >/dev/null 2>&1
cd "$R"
D="$(date +%F)"
mask() { tr -d '\r' | sed -e "s,integrate/$D,integrate/<date>,g" -e "s,seal-$D,seal-<date>,g" -e "s,$FIX,<fix>,g" -e 's/ at [0-9a-f]\{7\} (tracked/ at <sha> (tracked/' -e 's/([0-9a-f]\{7\})/(<sha>)/' -e 's/cached at [0-9a-f]\{7\}/cached at <sha>/'; }
runs() { grep -c "^$1\$" "$WCLOG" || true; }
open() { if git merge-base --is-ancestor "integrate/$D" main 2>/dev/null; then echo merged; else echo open; fi; }
wave() { # wave <ID> <file> <text> — one card's commit on today's wave, cut fresh from main when sealed
  if git rev-parse -q --verify "refs/heads/integrate/$D" >/dev/null && [ "$(open)" = open ]; then
    git checkout -q "integrate/$D"
  else
    git checkout -q -B "integrate/$D" main
  fi
  echo "$3" > "$2"; git add -A; git commit -qm "feat: $1 changes $2 [$1]"
  git checkout -q main
  [ -f "ops/board/done/$1.md" ] || printf -- '---\nid: %s\nplan: w\nstatus: done\n---\n' "$1" > "ops/board/done/$1.md"
}
conv() { printf "base: main\nlanding: integrator\n$1" > ops/CONVENTIONS.md; git commit -qam "conventions" >/dev/null; }
seal() { OUT="$(bash "$KIT" seal "$@" 2>&1)"; echo "seal rc=$?"; OUT="$(printf '%s\n' "$OUT" | mask)"; }
show() { printf '%s\n' "$OUT" | grep -E 'wave check|sealed —|^     |^   (cards|fix):' | sed 's/ — integrate\/<date> merged.*//'; }
cache() { echo "cached results: $(ls .polaris/baseline/*/*.ids 2>/dev/null | grep -c . || true) · scratch left: $(git worktree list | grep -c '/baseline/' || true)"; }

echo '== a. main is already red — the same failure on the wave is not the wave'"'"'s: green, sealed'
wave T-1 src/a.sh one
seal; show
echo "wave: $(open) · wave runs: $(runs wave) · base runs: $(runs base)"
cache

echo '== b. a card adds a NEW failure — red, and only the new one is listed'
wave T-2 src/a.sh bad
seal; show
echo "on: $(git rev-parse --abbrev-ref HEAD) · wave: $(open) · base runs: $(runs base)"
cache

echo '== c. the fix card lands on the same wave — the base result is cached, not run again'
wave T-3 src/a.sh good
seal; show
echo "wave: $(open) · base runs: $(runs base)"

echo '== d. wave_baseline: off — the old failure makes the wave red, the base never runs'
conv 'test: bash t/pt.sh\nwave_check: 0\nwave_baseline: off\n'
wave T-4 src/b.sh two
seal; show
echo "wave: $(open) · base runs: $(runs base)"
seal --no-check -m "known red on main" >/dev/null 2>&1; echo "closed by hand: $(open)"

echo '== e. the command errors differently on the wave (exit 2 vs 1) — red, not compared'
conv 'test: bash t/pt.sh\nwave_check: 0\n'
wave T-5 src/c.sh crash
seal; show
echo "wave: $(open) · base runs: $(runs base)"
wave T-6 src/c.sh good
seal; show
echo "wave: $(open) · base runs: $(runs base)"

echo '== f. no scratch worktree can be made — red with the why, never green by default'
rm -rf .polaris/baseline; : > .polaris/baseline
wave T-7 src/d.sh four
seal; show
echo "wave: $(open) · base runs: $(runs base)"
rm -f .polaris/baseline
seal; show
echo "wave: $(open) · base runs: $(runs base)"
cache

echo '== g. golden-shaped output — compared by golden name, not by its lines'
conv 'test: bash t/gold.sh\nwave_check: 0\n'
wave T-8 src/e.sh five
seal; show
echo "wave: $(open) · base runs: $(runs base)"
wave T-9 src/e.sh bad
seal; show
echo "wave: $(open)"
