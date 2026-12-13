# agent-lists — T-461 (ops/contracts/faster-lanes.md § 7, the kit's agent lists): the kit ships
# .claude/agents/polaris-reviewer.md (review-gate, T-452) and no longer polaris-runner.md, so the two
# lists in admin.sh that name the kit's agent file name the reviewer: _kit_footprint_paths (what counts
# as the kit's own dirt for update and the pending record) and uninstall (removes ONLY ours).
#
# HERMETIC: the footprint is called straight from kit/ops/lib/admin.sh in a subshell; uninstall's
# .claude/ agent lines are cut from its own body and run against a fixture under mktemp -d.
F="$(mktemp -d)"
trap 'rm -rf "$F"' EXIT
echo "== 1. the footprint names the reviewer file, not the runner =="
( export HOME="$F/home" USERPROFILE="$F/home"; . kit/ops/lib/core.sh >/dev/null 2>&1; . kit/ops/lib/admin.sh
  printf ' M .claude/agents/polaris-reviewer.md\n?? .claude/agents/polaris-runner.md\n?? .claude/agents/mine.md\n M ops/polaris\n' \
    | _kit_footprint_paths | sed 's/^/   kit path: /' )
echo "== 2. uninstall removes the reviewer file and leaves another agent file in place =="
mkdir -p "$F/repo/.claude/agents"
printf 'ours\n' > "$F/repo/.claude/agents/polaris-reviewer.md"
printf 'theirs\n' > "$F/repo/.claude/agents/mine.md"
sed -n '/^cmd_uninstall()/,/^}/p' kit/ops/lib/admin.sh | grep -e '\.claude/agents' > "$F/lines.sh"
sed 's/^ */   line: /' "$F/lines.sh"
PRIMARY="$F/repo" bash "$F/lines.sh"
( cd "$F/repo" && find .claude -type f | LC_ALL=C sort | sed 's/^/   left: /' )
