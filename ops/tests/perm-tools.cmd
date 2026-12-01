# Auto mode must not stop a POLARIS session on a click the kit can pre-authorize. Every other rule
# the kit ships is a Bash(...)/PowerShell(...) PREFIX, so none of them can cover the harness's own
# tools — which is why five parallel sessions each stalled on the same "proceed with EnterWorktree?"
# prompt. The fix is data, in two places, and both are pinned here: kit/.claude/settings.json is
# what a fresh install writes into the repo, bootstrap.py's PERMS is what arm_machine unions into
# ~/.claude/settings.json. Drift in either one brings the prompt back for half the world.
#
# A name counts only as a bare quoted string. `Bash(Task ...)` is a prefix rule for a command that
# happens to share the name and is NOT the same permission, so the quotes are load-bearing here.
#
# This golden reds in BOTH directions on purpose. Lose a name and the count falls. ADD one of the
# two human gates — the plan approval and the question — and line 3 stops being 0: those two clicks
# are the ones POLARIS keeps forever, and an allow rule for either must never land quietly.
# Line 4 watches the set-if-absent merges that carry the names to a real machine: no code change was
# needed for that, and this is how we find out if someone rewrites one. admin.sh is pinned at 0: the
# update path (refresh_machine_kit) holds NO permission union — an agent-run update never writes
# permission rules (shared-kit.md); only the owner-run installer (bootstrap.py) unions. See
# ops/contracts/permission-rules.md.
S=kit/.claude/settings.json
B=kit/ops/bootstrap.py
for pair in "settings.json|$S" "bootstrap.py PERMS|$B"; do
  label=${pair%%|*}; file=${pair#*|}; found=""; n=0
  for name in EnterWorktree ExitWorktree Workflow Task Agent TodoWrite SendMessage; do
    grep -q "\"$name\"" "$file" && { found="$found $name"; n=$((n+1)); }
  done
  printf '%s:%s → %s of 7\n' "$label" "$found" "$n"
done
# bootstrap.py: only the PERMS list counts — --setup's dispatcher matcher `Agent|ExitPlanMode` (hook-dispatch.md § 3)
# is a hook matcher, not a rule.
# settings.json: only its permission RULES count — the presence hook (away.md § 2.1) must name both tools as matchers, and a matcher is not a rule.
printf 'gates absent (ExitPlanMode AskUserQuestion): settings.json %s · bootstrap.py %s\n' \
  "$(python -c 'import json,sys; p=json.load(open(sys.argv[1],encoding="utf-8")).get("permissions") or {}; print(sum(1 for v in p.values() if isinstance(v,list) for r in v if isinstance(r,str) for g in ("ExitPlanMode","AskUserQuestion") if g in r))' "$S" | tr -d '\r')" \
  "$(awk '/^PERMS = \[/ { f = 1 } f { n += gsub(/ExitPlanMode|AskUserQuestion/, "") } f && /^\]/ { exit } END { print n + 0 }' "$B")"
printf 'union blocks intact: bootstrap.py %s · admin.sh %s\n' \
  "$(grep -c 'added = \[rule for rule in PERMS' "$B")" \
  "$(grep -c 'for rule in rules:' kit/ops/lib/admin.sh)"
# never-stall § 8 at project level (T-366): the settings a per-project install writes pre-approve POLARIS
# one verb at a time, both spellings, mirroring bootstrap.py's _NARROW_VERBS — never the blanket
# `Bash(bash ops/polaris:*)`, which also matched `bg run x -- <anything>` and `watch -- <anything>`, so
# auto mode never judged the command inside them. Probes use Claude Code's prefix model (setup-narrow's).
PYTHONIOENCODING=utf-8 python - "$S" <<'PY' | tr -d '\r'
import json, sys
allow = json.load(open(sys.argv[1], encoding="utf-8"))["permissions"]["allow"]
def match(rule, cmd):
    if not (rule.startswith("Bash(") and rule.endswith(")")):
        return False
    inner = rule[5:-1]
    if inner.endswith(":*"):
        return cmd == inner[:-2] or cmd.startswith(inner[:-2] + " ")
    return cmd == inner
print("blanket POLARIS rules: %d · verb rules: %d (bash ops/polaris) · %d (ops/polaris)" % (
    sum(1 for r in allow if r in ("Bash(bash ops/polaris:*)", "Bash(ops/polaris:*)")),
    sum(1 for r in allow if r.startswith("Bash(bash ops/polaris ")),
    sum(1 for r in allow if r.startswith("Bash(ops/polaris "))))
for cmd in ("bash ops/polaris bg run x -- rm -rf x", "ops/polaris watch -- rm -rf x",
            "bash ops/polaris approve T-1 merge -m x", "bash ops/polaris uninstall --yes",
            "bash ops/polaris next", "ops/polaris bg wait x --max 150"):
    hit = [r for r in allow if match(r, cmd)]
    print("  %-40s %s" % (cmd, "allowed by " + hit[0] if hit else "no allow rule"))
PY
