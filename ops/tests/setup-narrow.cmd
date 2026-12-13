# setup-narrow — `--setup` pre-approves POLARIS one verb at a time (ops/contracts/never-stall.md § 8).
# The blanket `Bash(bash ops/polaris:*)` an older kit wrote also matched `bg run x -- <anything>` and
# `watch -- <anything>`, so auto mode never judged the command inside them. A fake machine seeded with
# the two old strings and two rules of the user's own runs --setup as the owner (CLAUDECODE unset):
# the old strings go, the user's rules stay, and each probe command below is matched against the
# resulting allow list with Claude Code's prefix model — `Bash(<p>:*)` matches `<p>` or `<p> …`,
# `Bash(<c>)` matches exactly `<c>`. A second --setup changes no byte; run by an agent (CLAUDECODE=1)
# it is refused and writes nothing. Last: every verb the CLI dispatches is either pre-approved or one
# of the named exclusions — a new verb reds this line until bootstrap.py decides about it.
# 7.4.0 faster-lanes: the exclusions are read from bootstrap.py's _NARROW_EXCLUDED, not a hard-coded case.
# 7.4.0 faster-lanes (T-462 review): every _NARROW_EXCLUDED verb is probed, both spellings, for "no allow rule".
# HERMETIC: one mktemp -d; HOME, USERPROFILE, CLAUDE_CONFIG_DIR, POLARIS_AWAKE_HOME are fakes,
# POLARIS_PREFS= (machine layer off), PYTHONIOENCODING=utf-8, python output through tr -d '\r'.
W="$(pwd)"
F="$(mktemp -d)"
trap 'rm -rf "$F"' EXIT
export POLARIS_PREFS= PYTHONIOENCODING=utf-8 PYTHONDONTWRITEBYTECODE=1
unset POLARIS_LAUNCHER POLARIS_LAZY POLARIS_ROOT CI POLARIS_BOOTSTRAP POLARIS_KIT_SRC CLAUDE_PROJECT_DIR
PY=python; python -c pass >/dev/null 2>&1 || PY=python3

# the release shape: polaris-v5/<this tree's kit, LF> + __main__.py = bootstrap.py
"$PY" - "$W/kit" "$F/polaris-v5.zip" <<'PY'
import os, sys, zipfile
kit, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, dirs, fs in os.walk(kit):
        dirs[:] = [d for d in dirs if d != "__pycache__"]
        for f in fs:
            p = os.path.join(root, f)
            rel = os.path.relpath(p, kit).replace(os.sep, "/")
            b = open(p, "rb").read()
            b = b if b"\0" in b else b.replace(b"\r\n", b"\n")
            i = zipfile.ZipInfo("polaris-v5/" + rel, date_time=(2026, 1, 1, 0, 0, 0))
            i.create_system = 3
            i.external_attr = (0o100000 | (0o755 if rel in ("ops/polaris", "ops/install.sh") else 0o644)) << 16
            z.writestr(i, b)
    z.writestr(zipfile.ZipInfo("__main__.py", date_time=(2026, 1, 1, 0, 0, 0)),
               open(os.path.join(kit, "ops", "bootstrap.py"), "rb").read())
PY

H="$F/home"; C="$H/.claude"; S="$C/settings.json"
export HOME="$H" USERPROFILE="$H" CLAUDE_CONFIG_DIR="$C" POLARIS_AWAKE_HOME="$C/polaris/awake"
mkdir -p "$C"
printf '{\n  "permissions": {\n    "allow": [\n      "Bash(bash ops/polaris:*)",\n      "Bash(make:*)",\n      "Bash(ops/polaris:*)",\n      "Bash(bash ops/polaris status:*)"\n    ]\n  }\n}\n' > "$S"
cp "$S" "$F/seed"

echo '== --setup run by an agent (CLAUDECODE=1) =='
rc=0; ( cd "$F" && CLAUDECODE=1 "$PY" "$F/polaris-v5.zip" --setup ) > "$F/o0" 2>&1 || rc=$?
echo "   rc=$rc · settings.json: $(cmp -s "$F/seed" "$S" && echo byte-identical || echo CHANGED)"

echo '== --setup run by the owner =='
rc=0; ( cd "$F" && CLAUDECODE= "$PY" "$F/polaris-v5.zip" --setup ) > "$F/o1" 2>&1 || rc=$?
echo "   rc=$rc"
"$PY" - "$S" "$W/kit/ops/bootstrap.py" <<'PY' | tr -d '\r'
import ast, json, sys
allow = json.load(open(sys.argv[1], encoding="utf-8"))["permissions"]["allow"]
def match(rule, cmd):
    if not (rule.startswith("Bash(") and rule.endswith(")")):
        return False
    inner = rule[5:-1]
    if inner.endswith(":*"):
        p = inner[:-2]
        return cmd == p or cmd.startswith(p + " ")
    return cmd == inner
for cmd in ("bash ops/polaris bg run x -- rm -rf x", "bash ops/polaris watch -- rm -rf x",
            "ops/polaris bg run x -- rm -rf x", "ops/polaris watch -- rm -rf x",
            "bash ops/polaris approve T-1 merge -m x", "bash ops/polaris uninstall --yes",
            "bash ops/polaris next", "bash ops/polaris bg wait x --max 150",
            "bash ops/polaris beat T-1 -m x", "ops/polaris next", "bash ops/polaris bg status",
            "bash ops/polaris bg tail x"):
    hit = [r for r in allow if match(r, cmd)]
    print("   %-42s %s" % (cmd, "allowed by " + " ".join(hit) if hit else "no allow rule"))
excluded = []
for n in ast.parse(open(sys.argv[2], encoding="utf-8").read()).body:
    if isinstance(n, ast.Assign) and any(getattr(t, "id", "") == "_NARROW_EXCLUDED" for t in n.targets):
        excluded = list(ast.literal_eval(n.value))
for verb in excluded:   # every excluded verb, both spellings, must reach no allow rule
    for cmd in ("bash ops/polaris %s x" % verb, "ops/polaris %s x" % verb):
        hit = [r for r in allow if match(r, cmd)]
        print("   excluded %-33s %s" % (cmd, "allowed by " + " ".join(hit) if hit else "no allow rule"))
for rule in ("Bash(bash ops/polaris:*)", "Bash(ops/polaris:*)"):
    print("   old %-28s %s" % (rule, "STILL THERE" if rule in allow else "gone"))
for rule in ("Bash(make:*)", "Bash(bash ops/polaris status:*)"):
    print("   user %-27s %d time(s)" % (rule, allow.count(rule)))
print("   POLARIS verb rules: %d (bash ops/polaris) · %d (ops/polaris)" % (
    sum(1 for r in allow if r.startswith("Bash(bash ops/polaris ")),
    sum(1 for r in allow if r.startswith("Bash(ops/polaris "))))
PY
cp "$S" "$F/after1"

echo '== a second --setup =='
rc=0; ( cd "$F" && CLAUDECODE= "$PY" "$F/polaris-v5.zip" --setup ) > "$F/o2" 2>&1 || rc=$?
echo "   rc=$rc · settings.json: $(cmp -s "$F/after1" "$S" && echo byte-identical || echo CHANGED)"

echo '== every dispatched verb is decided =='
# the CLI's dispatch arms (`  <verb>)` at two spaces) minus bootstrap.py's _NARROW_EXCLUDED and the
# internal `_` verbs; what is left must each have its `Bash(bash ops/polaris <verb>:*)` rule
excluded="$("$PY" -c 'import ast, sys
for n in ast.parse(open(sys.argv[1], encoding="utf-8").read()).body:
    if isinstance(n, ast.Assign) and any(getattr(t, "id", "") == "_NARROW_EXCLUDED" for t in n.targets):
        print(" ".join(ast.literal_eval(n.value)))' "$W/kit/ops/bootstrap.py" | tr -d '\r')"
undecided=""
for v in $(grep -oE '^  [a-z][a-z-]*\)' "$W/kit/ops/polaris" | sed 's/^  //; s/)$//' | sort -u); do
  case " $excluded " in *" $v "*) continue ;; esac
  grep -qF "\"Bash(bash ops/polaris $v:*)\"" "$S" || undecided="$undecided $v"
done
echo "   dispatched, neither pre-approved nor excluded:${undecided:- none}"
