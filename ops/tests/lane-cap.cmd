# lane-cap — T-420 (ops/contracts/arc-speed.md § 3): `autolaunch_max` keeps its default 5 and gains ONE
# opt-in value, `max` = the machine's logical CPUs minus 1, at least 2. `fleet --cap` prints the one line
# the conductor reads; `fleet <N> --launch --dry-run` opens up to that cap; `tune` never compares `max`
# to a number. POLARIS_LANE_CAP_CPUS pins the CPU count so the golden reads the same on every machine.
#
# HERMETIC: a throwaway fixture repo under mktemp -d, the CLI run from INSIDE it, a fake HOME, and stub
# tmux + claude on PATH (never executed — --dry-run only prints) so the launch branch is the same on CI
# and on a dev box. The bin dir sits under mktemp's /tmp path: Git Bash splits a C:/… PATH entry.
KIT="$(pwd)/kit/ops/polaris"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
R="$FIX/repo"
export HOME="$FIX/home" USERPROFILE="$FIX/home"; mkdir -p "$HOME"
unset CLAUDE_CODE_SESSION_ID POLARIS_ROOT CLAUDE_CONFIG_DIR POLARIS_LANE_CAP_CPUS
export POLARIS_PREFS=""
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t; git config core.autocrlf false
  echo v1 > a.dat; git add -A; git commit -qm init
  bash "$KIT" init-board
  printf 'test: true\n' > ops/CONVENTIONS.md
  git add -A; git commit -qm board
  mkdir -p "$FIX/bin"
  printf '#!/bin/sh\nexit 0\n' > "$FIX/bin/tmux";   chmod +x "$FIX/bin/tmux"
  printf '#!/bin/sh\nexit 0\n' > "$FIX/bin/claude"; chmod +x "$FIX/bin/claude"
) >/dev/null 2>&1
cd "$R"
knob() { printf 'test: true\n%s' "${1:+autolaunch_max: $1
}" > ops/CONVENTIONS.md; }
CAP() { bash "$KIT" fleet --cap 2>&1; echo "  rc=$?"; }
# The dry-run line names the resolved claude path (machine-specific) — lift the window count only.
LAUNCH() { PATH="$FIX/bin:$PATH" bash "$KIT" fleet "$1" --launch --dry-run 2>&1 \
  | awk '/\[dry-run\] tmux:/ { sub(/.*\[dry-run\] tmux: /, ""); sub(/ windows.*/, ""); print "  opens: " $0; f=1 }
         /opened [0-9]+ of/   { sub(/^[^o]*opened/, "opened"); print "  " $0 }
         END { if (!f) print "  opens: NO DRY-RUN LINE" }'; }

echo "--- 1. unset → the default 5"
knob ""
CAP
LAUNCH 9
echo "--- 2. autolaunch_max: 3"
knob 3
CAP
LAUNCH 9
echo "--- 3. junk reads as 5"
knob lots
CAP
echo "--- 4. max on 16 CPUs → 15"
knob max
POLARIS_LANE_CAP_CPUS=16 CAP
POLARIS_LANE_CAP_CPUS=16 LAUNCH 20
POLARIS_LANE_CAP_CPUS=16 LAUNCH 9
echo "--- 5. max on 2 CPUs → at least 2"
POLARIS_LANE_CAP_CPUS=2 CAP
POLARIS_LANE_CAP_CPUS=1 CAP
echo "--- 6. max on a real machine is a number ≥ 2"
bash "$KIT" fleet --cap 2>&1 | awk '{ n=$2+0; print (n >= 2 && $0 ~ /^lanes: [0-9]+ \(autolaunch_max: max — [0-9]+ CPUs\)$/) ? "  shape ok" : "  BAD: " $0 }'
echo "--- 7. tune never compares max to a number"
# tune-report's EVENTS fixture: three solo builds, then three pairs side by side → 2 lanes is the best,
# so a numeric autolaunch_max: 5 draws the lanes line (the control) and max must draw none.
mkdir -p .polaris; printf 'checked: %s\nlatest: 9.9.9\n' "$(date +%Y-%m-%d)" > .polaris/update-cache
awk 'BEGIN { t = 100000
  for (i = 1; i <= 3; i++) { printf "{\"ts\":%d,\"ev\":\"claim\",\"id\":\"E-%d\"}\n{\"ts\":%d,\"ev\":\"handoff\",\"id\":\"E-%d\"}\n{\"ts\":%d,\"ev\":\"done\",\"id\":\"E-%d\"}\n", t, i, t + 600, i, t + 900, i; t += 3600 }
  for (i = 4; i <= 9; i += 2) { for (k = 0; k < 2; k++) printf "{\"ts\":%d,\"ev\":\"claim\",\"id\":\"E-%d\"}\n{\"ts\":%d,\"ev\":\"handoff\",\"id\":\"E-%d\"}\n{\"ts\":%d,\"ev\":\"done\",\"id\":\"E-%d\"}\n", t + k * 30, i + k, t + k * 30 + 900, i + k, t + k * 30 + 1200, i + k; t += 3600 }
}' > ops/board/EVENTS.ndjson
TUNE() { knob "$1"; git add -A >/dev/null 2>&1; git commit -qm "knob $1" >/dev/null 2>&1
  printf '  autolaunch_max: %s → lanes lines: %s\n' "$1" "$(bash "$KIT" tune 2>&1 | grep -c 'autolaunch_max')"; }
TUNE 5
TUNE max
