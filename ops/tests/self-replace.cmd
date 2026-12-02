# self-replace — the CLI survives its own replacement (ops/contracts/never-stall.md § 18.1).
# 7.3.0's release: a step replaced ops/polaris while `step run`, running that same file, waited on it;
# when the step returned, bash read the NEW file at the OLD offset — `command not found`, rc 127 after
# every step had succeeded. The whole body is one compound command bash parses before it runs, so
# nothing is read after the replacement. Case: a copied kit, one approved step whose command
# overwrites that kit's ops/polaris in place with a longer, different file → rc 0, no
# `command not found`, the step done, the replacement never ran.
# HERMETIC: one mktemp -d fixture; HOME, USERPROFILE, CLAUDE_CONFIG_DIR, POLARIS_AWAKE_HOME and
# POLARIS_HEAVY_DIR inside it, POLARIS_PREFS= (machine layer off); no sha, time, pid or path printed.
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
mkdir -p "$FIX/kit"; cp -R kit/ops "$FIX/kit/ops"
R="$FIX/repo"
export HOME="$FIX/home" USERPROFILE="$FIX/home" CLAUDE_CONFIG_DIR="$FIX/home/.claude" \
  POLARIS_AWAKE_HOME="$FIX/awake" POLARIS_HEAVY_DIR="$FIX/heavy" POLARIS_PREFS=
unset CLAUDECODE CLAUDE_CODE_SESSION_ID POLARIS_LAUNCHER POLARIS_LAZY POLARIS_ROOT
mkdir -p "$HOME/.claude"
SR_KIT="$FIX/kit/ops/polaris" SR_NEW="$FIX/new-polaris"
export SR_KIT SR_NEW
# the replacement: longer than the kit's file, every line a command that would show if it ran
i=0; while [ $i -lt 3000 ]; do echo 'echo REPLACEMENT-RAN; exit 9'; i=$((i+1)); done > "$SR_NEW"
( set -e
  git init -q -b main "$R" 2>/dev/null || { git init -q "$R"; git -C "$R" symbolic-ref HEAD refs/heads/main; }
  cd "$R"
  git config user.email t@t; git config user.name t
  echo x > a.txt; git add -A; git commit -qm init
  bash "$SR_KIT" init-board
  git add -A; git commit -qm board
  printf 'autonomy: trusted\n' > ops/CONVENTIONS.md
  bash "$SR_KIT" step add rel --kind publish -m "replace the kit's own CLI" -- 'cp "$SR_NEW" "$SR_KIT"'
  bash "$SR_KIT" approve --plan rel -m "the release plan, approved"
) >/dev/null 2>&1
cd "$R"

echo '== step run replaces the file it is running from'
bash "$SR_KIT" step run rel > "$FIX/o" 2>&1; RC=$?
echo "   rc=$RC"
grep -E 'release step' "$FIX/o" | sed -E 's/^(✅ |   )//'
grep -c 'command not found' "$FIX/o"
grep -c 'REPLACEMENT-RAN' "$FIX/o"
cmp -s "$SR_NEW" "$SR_KIT" && echo "   the file was replaced" || echo "   the file was NOT replaced"
