#!/usr/bin/env python3
"""Drag-and-run entry point. pack.py copies this to the ZIP ROOT as __main__.py, which
makes polaris-v5.zip a Python zipapp — so the whole install is one command, no unzip:

    cd your-project
    python polaris-v5.zip                    # install here, and ARM THIS MACHINE (see below)
    python polaris-v5.zip <target-repo>      # or name one (git init'd if greenfield)
    python polaris-v5.zip --verbose          # the full install log on stdout, not just the result
    python polaris-v5.zip --no-machine-setup # install into the repo ONLY; ~/.claude untouched
    python polaris-v5.zip --claude-skill     # arm the machine ONLY; install into no repo
                          --no-permissions   #   ...without touching ~/.claude/settings.json
    python polaris-v5.zip --setup            # the OWNER's setup, in their own terminal: the arm above
                                             #   plus the kit store and the one hook dispatcher

RUN BY AN AGENT (CLAUDECODE set), nothing here writes Claude Code's permission rules, auto-mode keys
or hooks: every install acts as --no-permissions and prints one `⛔ needs you:` line, and --setup
refuses outright. Granting permissions is the owner's own step (ops/contracts/shared-kit.md §§ 10-11).

ARMING THE MACHINE is what makes the SECOND install — and every one after it, in any repo —
free. It writes five things to ~/.claude/: the polaris-install skill (so Claude Code knows the
procedure), the kit itself (so installing is a local file copy, never a download), the
keep-awake hooks (so the box stays awake while any session is still working), six
pinned Bash rules in permissions.allow (so nothing gets denied), and the VOICE — the POLARIS
output style plus the vendored i-have-adhd skill, so the warm plain voice and its closing 🎉 are
selectable in any repo on the box and not only where the installer ran. It is idempotent and it
is now the DEFAULT, not a flag you had to know existed.

That default reverses an earlier call in this file — "it writes outside the project, so it must
never be implicit". The reasoning changed: a per-machine setup command nobody runs is a setup
command that doesn't exist, and its absence is what made "install POLARIS" fail on fresh
machines. The user still explicitly approved the `python polaris-v5.zip` run that writes them,
the curl URL is pinned in full rather than wildcarded, and --no-machine-setup opts out.

Self-extracts to a temp dir, restores the exec bits the archive carries, and hands off to
the same ops/install.sh that a manual unzip would run. Nothing is left behind but the install.

Why the target is resolved HERE and not by install.sh: install.sh's zero-arg mode looks for the
git repo enclosing *the kit*, which — once we've extracted to a temp dir — is not your project.
So resolve from the CWD and always pass it explicitly. The safety rule still holds: we `git init`
only a directory you named, never one you merely happened to be standing in.
"""
import filecmp
import json
import os
import shutil
import subprocess
import sys
import tempfile
import zipfile

# Windows encodes piped stdout with the SYSTEM LOCALE (cp1252 on most machines), not UTF-8, so a
# plain print("✅ …") dies with UnicodeEncodeError. Without this, `python polaris-v5.zip` — the
# whole point of the kit — crashed on any Windows box that doesn't have UTF-8 mode enabled.
for _stream in (sys.stdout, sys.stderr):
    try:
        _stream.reconfigure(encoding="utf-8", errors="replace")
    except (AttributeError, ValueError):    # pre-3.7, or already-wrapped stream
        pass

PREFIX = "polaris-v5/"
ZIP_NAME = "polaris-v5.zip"

# Quiet is the default. A human who said four words ("install polaris") should not be handed
# twenty lines of ✅, and an AGENT relays every one of them — which is exactly how a one-command
# install turned into a wall of text. --verbose brings it all back; failures always print in full.
VERBOSE = False


def out(msg="", always=False):
    if VERBOSE or always:
        print(msg)

# The exact commands the skill runs, pre-authorized in the user's OWN settings.
#
# Claude Code's permission classifier refuses to fetch code from a source the user never named and
# execute it — so a kit that has to be curl'd before it can run is a kit that gets DENIED in every
# fresh repo, forever. Caching the zip (below) removes the download from the normal path; these
# rules cover what's left: the `python polaris-v5.zip` run itself, the one-time fetch on a machine
# with no cache, and `ops/polaris update`, which curls a tarball internally.
#
# A rule in ~/.claude/settings.json IS the user naming the source. The curl URL is pinned in full
# for exactly that reason — a wildcard would authorize fetching code from anywhere.
#
# The READ block below is the second half of the "never prompt me again in plan mode" guarantee.
# It carries ONLY verbs that cannot write or execute in ANY invocation, because a prefix rule sees
# no flags: `sed` is absent because of `-i`, `find` because of `-exec`, `sort` because of `-o`,
# `awk` because of `print >`, and python/node/bash because they run arbitrary code. Those — and
# every pipeline, which prefix rules cannot match at all — are handled by the far stricter parser
# in ops/hooks/readonly-allow.sh. These rules exist so the commonest one-word reads never even
# spawn that hook. Adding a verb here is a real decision: it authorizes every flag it will ever have.
#
# POLARIS's own CLI is pre-approved ONE VERB AT A TIME (never-stall.md § 8), never as the blanket
# `Bash(bash ops/polaris:*)` it was until 7.1: that prefix also matched `bg run x -- <anything>` and
# `watch -- <anything>`, so the command INSIDE them was never judged by auto mode. Every dispatched
# verb of ops/polaris is here, plus find/show/hops/help/version/init-board/beat, EXCEPT the ones that
# run or grant something of the caller's choosing: `bg` (only its wait/status/tail), `watch`,
# `approve` (a human's yes), `unblock` (moving a blocked card back to work is a human's call), `reap` (the owner decides its pre-approval), `step` (its `run` executes
# the release commands a plan recorded — production, store, tag — never-stall § 14.1) and `uninstall`; `_`-prefixed and hidden verbs are internal. A literal
# list, read off the dispatch case when it was written: a new verb is a new decision, and the
# setup-narrow golden reds until it is made here.
_NARROW_VERBS = (
    "init-board", "new", "begin", "wrap", "claim", "pack", "resume", "verify", "handoff", "release",
    "park", "unpark", "tune", "fold", "retire", "grant", "note", "amend", "kickback", "audit",
    "run-verify", "done", "task-commit-msg", "land", "seal", "sync", "history", "report", "learned",
    "rollback", "status", "brain", "where", "check", "harness", "board-fm", "sweep", "doctor",
    "metrics", "why", "triage", "route", "drift", "rules", "surfaces", "shots", "qa", "speed",
    "depth", "presence", "pulse", "preflight", "defer", "awake", "next", "promote", "finish",
    "notify-gate", "dash", "fleet", "upgrade", "adopt", "heal", "interview", "slim", "skill",
    "version", "role", "doc", "router", "prefs", "update", "migrate", "join",
    "find", "show", "hops", "help", "beat",
    "bg wait", "bg status", "bg tail",
)
# The dispatched verbs deliberately NOT pre-approved — each one's why is in the comment above
# _NARROW_VERBS. A new verb goes in one of the two tuples (handoff refuses one named in neither).
# Data only: no setup code reads it, so --setup writes exactly what it wrote before.
_NARROW_EXCLUDED = ("bg", "watch", "approve", "unblock", "uninstall", "reap", "step")
# The two blanket rules every kit before 7.1 wrote. --setup removes exactly these strings, nothing else.
_NARROW_OLD = ("Bash(bash ops/polaris:*)", "Bash(ops/polaris:*)")

PERMS = [
    "Bash(python polaris-v5.zip)",
    "Bash(python polaris-v5.zip:*)",
    "Bash(cp ~/.claude/skills/polaris-install/polaris-v5.zip:*)",
    "Bash(curl -fsSLO https://github.com/oscarsolis3301/POLARIS/releases/latest/download/polaris-v5.zip)",
    # --- POLARIS's own verbs, both spellings (see _NARROW_VERBS above) ---
    *[f"Bash({cli} {verb}:*)" for verb in _NARROW_VERBS for cli in ("bash ops/polaris", "ops/polaris")],
    # --- read-only verbs: safe under every flag they accept ---
    "Bash(grep:*)", "Bash(egrep:*)", "Bash(fgrep:*)", "Bash(rg:*)",
    "Bash(cat:*)", "Bash(head:*)", "Bash(tail:*)", "Bash(wc:*)", "Bash(ls:*)",
    "Bash(cut:*)", "Bash(tr:*)", "Bash(uniq:*)", "Bash(comm:*)", "Bash(nl:*)", "Bash(rev:*)",
    "Bash(diff:*)", "Bash(cmp:*)", "Bash(file:*)", "Bash(stat:*)", "Bash(du:*)", "Bash(tree:*)",
    "Bash(basename:*)", "Bash(dirname:*)", "Bash(realpath:*)", "Bash(readlink:*)", "Bash(pwd:*)",
    "Bash(echo:*)", "Bash(printf:*)", "Bash(seq:*)", "Bash(date:*)", "Bash(jq:*)", "Bash(column:*)",
    "Bash(which:*)", "Bash(whoami:*)", "Bash(hostname:*)", "Bash(uname:*)", "Bash(strings:*)",
    # --- git: read subcommands only, never a bare `Bash(git:*)` ---
    "Bash(git log:*)", "Bash(git diff:*)", "Bash(git show:*)", "Bash(git status:*)",
    "Bash(git blame:*)", "Bash(git grep:*)", "Bash(git shortlog:*)", "Bash(git describe:*)",
    "Bash(git rev-parse:*)", "Bash(git rev-list:*)", "Bash(git ls-files:*)", "Bash(git ls-tree:*)",
    "Bash(git cat-file:*)", "Bash(git show-ref:*)", "Bash(git for-each-ref:*)",
    "Bash(git merge-base:*)", "Bash(git worktree list:*)", "Bash(git branch --list:*)",
    # --- PowerShell is the primary shell on Windows and had zero prefix rules ---
    "PowerShell(Get-Content:*)", "PowerShell(Get-ChildItem:*)", "PowerShell(Get-Item:*)",
    "PowerShell(Get-Location:*)", "PowerShell(Get-Command:*)", "PowerShell(Test-Path:*)",
    "PowerShell(Select-String:*)", "PowerShell(Select-Object:*)", "PowerShell(Where-Object:*)",
    "PowerShell(Measure-Object:*)", "PowerShell(Sort-Object:*)", "PowerShell(Resolve-Path:*)",
    "PowerShell(Split-Path:*)", "PowerShell(Join-Path:*)", "PowerShell(ConvertFrom-Json:*)",
    # --- the harness's OWN tools: bare names, no parenthesised argument ---
    # A rule with no specifier matches EVERY invocation of that tool, which is exactly what these
    # need. Auto mode was still stopping five parallel sessions on the same "do you want to proceed
    # with EnterWorktree?" click, because every rule above is a Bash/PowerShell PREFIX and none of
    # them can pre-authorize a harness tool. Entering the worktree is step 1b of the Builder role —
    # the kit's own instruction — so it must never arrive as a question.
    #
    # Two names are missing on purpose and must STAY missing: the plan-approval gate and the
    # ask-the-human gate are the only two clicks POLARIS keeps, and allowing either would hand the
    # loop the one thing it may never grant itself. The notebook editor is absent for a different
    # reason — the ownership guard denies it whatever this list says, so a rule here would only
    # pretend otherwise.
    #
    # A name this build has no tool for is INERT, not an error, so both spellings of the
    # worktree/workflow tool ship and an older harness simply ignores the one it lacks.
    "EnterWorktree", "ExitWorktree", "Workflow", "Task", "Agent", "TodoWrite", "SendMessage",
]


def die(msg):
    sys.exit(f"⛔ {msg}")


def find_bash():
    """The one that actually runs — not the one PATH hands you.

    On Windows, `bash` on PATH is usually C:\\Windows\\System32\\bash.exe: that is WSL's
    launcher, and with no distro installed it dies instantly. Python is a native Windows
    process, so shutil.which() walks straight into it. Derive Git Bash from git's own
    install root instead, and PROVE each candidate runs before trusting it — the same
    "make it execute something" probe the kit uses to unmask the Windows Store python stub.
    """
    cands = []
    if os.name == "nt":
        git = shutil.which("git")
        if git:
            # git.exe lives at <root>\cmd\, <root>\bin\ or <root>\mingw64\bin\
            here = os.path.dirname(os.path.abspath(git))
            for root in (os.path.dirname(here), os.path.dirname(os.path.dirname(here))):
                cands += [os.path.join(root, "bin", "bash.exe"),
                          os.path.join(root, "usr", "bin", "bash.exe")]
        for pf in (os.environ.get("ProgramFiles"), os.environ.get("ProgramFiles(x86)")):
            if pf:
                cands.append(os.path.join(pf, "Git", "bin", "bash.exe"))
    cands.append(shutil.which("bash"))      # last on Windows: may well be WSL
    if os.name != "nt":
        cands.append("/bin/bash")

    seen = set()
    for cand in cands:
        if not cand or cand in seen or not os.path.isfile(cand):
            continue
        seen.add(cand)
        try:
            probe = subprocess.run([cand, "-c", "printf polaris_ok"],
                                   capture_output=True, timeout=20)
        except (OSError, subprocess.SubprocessError):
            continue
        if probe.returncode == 0 and b"polaris_ok" in probe.stdout:
            return cand
    return None


def git_toplevel(path):
    try:
        out = subprocess.run(
            ["git", "-C", path, "rev-parse", "--show-toplevel"],
            capture_output=True, text=True, check=True,
        ).stdout.strip()
        return out or None
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None


def perm_snippet(why=None):
    """Print the rules for a human to paste. The fallback whenever we won't (or can't) write.

    Always prints, even when quiet: this is the one case where the user MUST act, and swallowing
    it would leave them with an install that mysteriously gets denied later.
    """
    if why:
        print(f"⚠ {why}")
    print("   Add these to permissions.allow in ~/.claude/settings.json by hand — without them")
    print("   Claude Code's permission classifier can block a POLARIS install:")
    for rule in PERMS:
        print(f'     "{rule}",')
    print("   ...and for seamless non-destructive commands, set in the same file:")
    print('     permissions.defaultMode = "auto"')
    print('     "skipAutoPermissionPrompt": true,   "useAutoModeDuringPlan": true')
    return False


def merge_permissions(settings, prune=False):
    """Append POLARIS's Bash rules to permissions.allow AND arm auto mode. Both set-if-absent.

    prune (--setup only, never-stall.md § 8): also remove the two blanket rules an older kit wrote
    (_NARROW_OLD, matched as exact strings) — no other rule, the user's own included, is touched.

    Fails OPEN, always. This file is the user's entire Claude Code config — other people's hooks,
    statusline, permissions. If we cannot parse it we do NOT rewrite it: an unreadable settings
    file is a bad reason to destroy a good one. Print the snippet and carry on; the skill install
    itself still succeeded.
    """
    data = {}
    if os.path.isfile(settings):
        try:
            with open(settings, encoding="utf-8") as fh:
                data = json.load(fh)
        except (OSError, ValueError) as exc:
            return perm_snippet(f"could not read {settings} — {exc}")
    if not isinstance(data, dict):
        return perm_snippet(f"{settings} is not a JSON object — left untouched")

    perms = data.setdefault("permissions", {})
    if not isinstance(perms, dict):
        return perm_snippet(f'{settings}: "permissions" is not an object — left untouched')
    allow = perms.setdefault("allow", [])
    if not isinstance(allow, list):
        return perm_snippet(f'{settings}: "permissions.allow" is not a list — left untouched')

    removed = [rule for rule in allow if prune and rule in _NARROW_OLD]
    if removed:
        allow[:] = [rule for rule in allow if rule not in _NARROW_OLD]
    added = [rule for rule in PERMS if rule not in allow]
    allow.extend(added)

    # Auto mode makes non-destructive commands (grep, git status, python -c that only reads) run
    # WITHOUT a prompt — in plan AND execute mode — while destructive/irreversible actions still
    # stop and ask. That is the smart classifier POLARIS's hands-free loop wants: the board can
    # read the repo freely to plan, and the ownership guard / RULES / verify still bind (auto mode
    # decides only whether to PROMPT, never whether hooks run). Set-if-absent, so a user who
    # deliberately chose a stricter defaultMode keeps it; useAutoModeDuringPlan is already the
    # default true, set explicitly so plan mode stays seamless if that default ever changes. Only an
    # owner-run arm gets here: the update path writes no permission config (shared-kit.md § 11).
    auto_changed = False
    if "defaultMode" not in perms:
        perms["defaultMode"] = "auto"
        auto_changed = True
    for key in ("skipAutoPermissionPrompt", "useAutoModeDuringPlan"):
        if key not in data:
            data[key] = True
            auto_changed = True

    if not added and not removed and not auto_changed:
        out(f"✅ permissions:           already authorized in {settings}")
        return False

    # Temp file + os.replace: an interrupted write must never leave a truncated settings.json.
    # Same reason install.sh rebuilds CLAUDE.md through a tmp file rather than editing in place.
    os.makedirs(os.path.dirname(settings), exist_ok=True)
    tmp = settings + ".polaris-tmp"
    try:
        with open(tmp, "w", encoding="utf-8") as fh:
            fh.write(json.dumps(data, indent=2) + "\n")
        os.replace(tmp, settings)
    except OSError as exc:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        return perm_snippet(f"could not write {settings} — {exc}")

    if removed:
        out(f"✅ permissions:           {len(removed)} blanket POLARIS rule(s) removed from {settings}")
        for rule in removed:
            out(f"   - {rule}")
    if added:
        out(f"✅ permissions:           {len(added)} rule(s) added to {settings}")
        verbs = [rule for rule in added if rule.startswith(("Bash(bash ops/polaris ", "Bash(ops/polaris "))]
        for rule in added:
            if rule not in verbs:
                out(f"   + {rule}")
        if verbs:
            out(f"   + {len(verbs)} POLARIS verb rules — Bash(bash ops/polaris <verb>:*), both spellings")
    if auto_changed:
        out(f"✅ auto mode:             armed in {settings} — non-destructive commands run unprompted")
    return True


def merge_awake_hooks(archive, bash_path):
    """Land the keep-awake hook + its presser under ~/.claude/polaris/ and register the four hooks.

    ONE keep-awake owner per MACHINE: awake while any session is still working, silent once they
    are all done, never nudging a human who is typing. It has to be machine-level — the hooks live
    in ~/.claude/settings.json and no repo setting can gate them — so the installer is the only
    place that can arm it. ops/contracts/keep-awake.md pins every path and default; the CLI face is
    `ops/polaris awake status|start|stop|disable|enable|install`.

    Fails OPEN, with ONE ⚠ line. A box that sleeps mid-run is a nuisance; an install that died over
    a machine-level extra is a disaster, and the repo being installed is not the thing at fault.

    The success path is SILENT unless --verbose, so the hook's own stdout is captured rather than
    let through: a quiet install prints at most two lines above the epilogue and that count is a CI
    tripwire (ops/contracts/install-parity.md).
    """
    dest_dir = os.path.join(os.path.expanduser("~"), ".claude", "polaris")
    hook = os.path.join(dest_dir, "awake-hook.sh")
    try:
        os.makedirs(dest_dir, exist_ok=True)
        with zipfile.ZipFile(archive) as z:
            for name in ("awake-hook.sh", "awake-press.ps1"):
                with open(os.path.join(dest_dir, name), "wb") as fh:
                    fh.write(z.read(f"{PREFIX}ops/hooks/{name}"))
        os.chmod(hook, 0o755)          # the .ps1 is read by powershell, never executed as a program
        if not bash_path:
            raise OSError("no working bash on this machine")
        # Forward slashes, for main()'s reason: bash reads `C:\Users\x` as escape sequences.
        done = subprocess.run([bash_path, hook.replace("\\", "/"), "install"],
                              capture_output=True, text=True, timeout=60)
        if done.returncode != 0:
            raise OSError(f"awake-hook.sh install exited {done.returncode}")
    except (KeyError, OSError, ValueError, subprocess.SubprocessError) as exc:
        print(f"⚠ keep-awake not armed on this machine ({exc}) — arm it later: ops/polaris awake install")
        return
    out(f"✅ keep-awake armed:      {hook}")
    for line in done.stdout.splitlines():
        out(f"   {line}")


def _restore_fable_once():
    """The ONE-TIME Fable restore to availableModels. True when it changed the list; never raises.

    availableModels is the HUMAN's list. Kit code never adds to it, removes from it or creates it —
    with ONE exception, run once per machine: older kits stripped Fable from it on every arm, so the
    first run that finds no marker gives "fable" back to a LIST that has no Fable entry, then writes
    the marker whatever the key held. Every later run leaves the value alone, so an owner who takes
    Fable out again keeps it out. A missing key stays missing (no list means every model).
    Unreadable settings are never rewritten and get no marker, so the restore waits for a file it
    can read (merge_permissions reports that file on an install). Written only when the list
    changed, through tmp + os.replace.

    Private and argument-free on purpose (ops/contracts/speed.md § 2b v1.3): merge_model_guard calls
    it on an install, and install.sh calls it on an UPDATE — where the OLD updater's code runs, so a
    machine that only ever updates still gets Fable back. It prints nothing; callers report.
    """
    changed = False
    try:
        settings = os.path.join(os.path.expanduser("~"), ".claude", "settings.json")
        marker = os.path.join(os.path.expanduser("~"), ".claude", "polaris", "fable-restored")
        if os.path.exists(marker):
            return False
        data = {}
        if os.path.isfile(settings):
            with open(settings, encoding="utf-8") as fh:
                data = json.load(fh)
        if isinstance(data, dict):
            have = data.get("availableModels")
            if isinstance(have, list) and not any("fable" in str(m).lower() for m in have):
                data["availableModels"] = have + ["fable"]
                tmp = settings + ".polaris-tmp"
                with open(tmp, "w", encoding="utf-8") as fh:
                    fh.write(json.dumps(data, indent=2) + "\n")
                os.replace(tmp, settings)
                changed = True
            os.makedirs(os.path.dirname(marker), exist_ok=True)
            with open(marker, "w", encoding="utf-8") as fh:
                fh.write("Fable went back into availableModels once; POLARIS never touches "
                         "that list again (ops/contracts/speed.md § 2b).\n")
    except Exception:
        pass
    return changed


def merge_model_guard(archive, bash_path, register=True, fold=False):
    """Land model-guard.sh under ~/.claude/polaris/, register its five hooks, and give Fable back once.

    Owner decision 2026-09-15: Haiku is forbidden in every project. core.sh's model_denied stops
    POLARIS ever NAMING it; this stops a session that is already RUNNING it from spending anything —
    it refuses every tool call with a reason until the human switches. Fable was banned the same day
    and is the owner's to pick again since 2026-11-09 (ops/contracts/speed.md § 2b): routing still
    never names it, but a session the owner starts on it runs, and the guard leaves it alone.

    Machine-level for the same reason keep-awake is: the hooks live in ~/.claude/settings.json and no
    repo setting can gate them. That is also the only way this reaches projects which have never had
    POLARIS installed.

    Two things are written here: the ONE-TIME Fable restore to `availableModels`
    (_restore_fable_once, which install.sh also runs on an update), and the script's own `install`,
    which registers PreToolUse "*" plus the four v2 events — SessionStart, PreModelSwitch,
    PostModelSwitch and PostToolUse "Agent" — merged by script identity, so this function and a
    hand-run `model-guard.sh install` can never disagree about what is armed.

    The SCRIPT is copied even when register=False, so `--no-permissions` still leaves a machine one
    command away from armed rather than empty-handed. register=False writes NOTHING — not the hooks,
    not availableModels and not the restore's marker: that flag is a promise, and CI asserts it.

    Fails OPEN with one ⚠ line, exactly like keep-awake: an install that died over a machine-level
    extra is worse than the extra being missing, and the kit-code ban applies either way.

    fold=True is --setup's form (hook-dispatch.md § 3): the one dispatcher runs the ban in-process, so
    the script is copied and Fable restored once, but no entry of its own is registered — _setup_hooks
    removes any it finds.
    """
    if register and _restore_fable_once():
        settings = os.path.join(os.path.expanduser("~"), ".claude", "settings.json")
        try:
            with open(settings, encoding="utf-8") as fh:
                have = json.load(fh).get("availableModels")
            out(f"✅ availableModels:       {json.dumps(have)} in {settings}"
                " — Fable restored")
        except (OSError, ValueError, AttributeError):
            pass

    dest_dir = os.path.join(os.path.expanduser("~"), ".claude", "polaris")
    hook = os.path.join(dest_dir, "model-guard.sh")
    try:
        os.makedirs(dest_dir, exist_ok=True)
        with zipfile.ZipFile(archive) as z:
            with open(hook, "wb") as fh:
                fh.write(z.read(f"{PREFIX}ops/hooks/model-guard.sh"))
        os.chmod(hook, 0o755)
        if fold:
            out(f"✅ model guard copied:    {hook} — the dispatcher runs it, no entry of its own")
            return
        if not register:
            out(f"   model-guard copied (not registered): {hook}")
            return
        if not bash_path:
            raise OSError("no working bash on this machine")
        done = subprocess.run([bash_path, hook.replace("\\", "/"), "install"],
                              capture_output=True, text=True, timeout=60)
        if done.returncode != 0:
            raise OSError(f"model-guard.sh install exited {done.returncode}")
    except (KeyError, OSError, ValueError, subprocess.SubprocessError) as exc:
        print(f"⚠ Haiku session guard not armed ({exc}) — arm it later: "
              f"bash ~/.claude/polaris/model-guard.sh install")
        return
    out(f"✅ model guard armed:     {hook}")
    for line in done.stdout.splitlines():
        out(f"   {line}")


def arm_file(z, member, dest):
    """Copy ONE archive member into ~/.claude, and only when the bytes differ. True if it wrote.

    The write-if-different half is the SKILL.md `existing != body` guard above, generalized — and
    it is not a micro-optimisation: `changed` drives the one-off "machine armed" epilogue, so a
    copy that rewrites an identical file makes that line nag on every install forever (the same
    mistake the cmp guard on the cached kit exists to undo).

    A member the archive does not carry is skipped SILENTLY. An older zip predates whatever we are
    arming; refusing to install over it would punish the user for our release order.
    """
    try:
        body = z.read(member)
    except KeyError:
        return False
    existing = None
    if os.path.isfile(dest):
        try:
            with open(dest, "rb") as fh:
                existing = fh.read()
        except OSError:
            pass
    if existing == body:
        return False
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    with open(dest, "wb") as fh:
        fh.write(body)
    return True


def arm_machine(archive, permissions=True, setup=False, repo=None):
    """Teach Claude Code, on THIS machine, how to install POLARIS into ANY repo.

    The project skill (.claude/skills/polaris/) only exists once POLARIS is installed, so it
    cannot help you install it. This one is USER-level (~/.claude/skills/).

    Five things land, and the first three are needed for "install POLARIS" to just work:
      1. the skill      — teaches Claude the install procedure
      2. the kit itself — cached, so installing is a LOCAL file copy and not a download
      3. the rules      — so the commands in (1) are pre-authorized and never prompt
      4. keep-awake     — one machine-wide owner that keeps the box awake while sessions work
      5. the voice      — the output style and the vendored i-have-adhd skill, so a repo on THIS
                          machine can select the POLARIS voice even when the installer never ran
                          in it. Copied outside the (3)/(4) gate on purpose: they touch no
                          settings file, so --no-permissions has nothing to promise about them.

    Without (2) and (3) the skill told Claude to curl a zip from GitHub and run it, which the
    permission classifier denies whenever the user didn't name that URL themselves. It looked
    like a broken installer. It was a blocked one.

    This used to be reachable ONLY via --claude-skill, on the reasoning that writing outside the
    project must never be implicit. But the failure it prevents is invisible until it bites, in a
    DIFFERENT repo, weeks later — so nobody ran it, and "install POLARIS" kept dying on fresh
    machines. It now runs on every install (--no-machine-setup opts out). Returns True if it
    changed anything, so a repeat install can stay silent.
    """
    src = f"{PREFIX}.claude/skills/polaris-install/SKILL.md"
    dest_dir = os.path.join(os.path.expanduser("~"), ".claude", "skills", "polaris-install")
    with zipfile.ZipFile(archive) as z:
        try:
            body = z.read(src)
        except KeyError:
            die("this archive carries no polaris-install skill — rebuild it with ops/pack.py")
    os.makedirs(dest_dir, exist_ok=True)
    dest = os.path.join(dest_dir, "SKILL.md")
    existing = None
    if os.path.isfile(dest):
        try:
            with open(dest, "rb") as fh:
                existing = fh.read()
        except OSError:
            pass
    changed = existing != body
    if changed:
        with open(dest, "wb") as fh:
            fh.write(body)
    out(f"✅ Claude skill installed: {dest}")

    # The kit, cached next to the skill. Two distinct guards, and they are not the same guard:
    #   samefile — re-running FROM the cached copy would open the source for writing and truncate
    #              it to nothing (the 5.3.0 bug).
    #   cmp      — an identical cache is not a change. Without this, `changed` came back True on
    #              EVERY install and the "machine armed" line nagged forever.
    cached = os.path.join(dest_dir, ZIP_NAME)
    if os.path.exists(cached) and os.path.samefile(archive, cached):
        pass
    elif not (os.path.exists(cached) and filecmp.cmp(archive, cached, shallow=False)):
        shutil.copyfile(archive, cached)
        changed = True
    out(f"✅ kit cached:            {cached}")
    if not setup:                  # --setup stores (and flips) on its own, right after this arm
        _arm_store(archive, repo)

    # (5) the VOICE — the half of "installed" that was only ever per-repo.
    # install.sh copies the output style and the vendored i-have-adhd skill into <repo>/.claude,
    # so on a SECOND computer — or in any repo where the installer never ran — there is no style
    # to select and no /i-have-adhd to invoke. The human sees plain harness voice, never the 🎉
    # that `finish` earns, and has no way to tell which of the two is missing. Landing both here
    # makes them reachable from any repo on the machine, exactly like the installer skill above.
    #
    # Two NON-goals, pinned as hard as the goals (ops/contracts/first-run.md § 3):
    #   - ~/.claude/settings.json is never created or touched by this step at all — not to select
    #     the style, not for anything (ops/tests/machine-armed asserts the file's absence after
    #     an arming run, which is the stronger claim and the cheaper one to check). A
    #     machine-wide style selection would restyle every non-POLARIS repo on the box.
    #     Selection stays per repo (install.sh seeds it set-if-absent, and `polaris doctor`
    #     reports the EFFECTIVE one) or per session (`/output-style polaris`).
    #   - the machine copy of i-have-adhd keeps `disable-model-invocation: true`. That flag is the
    #     only thing stopping the skill loading into EVERY session on this machine, which is a
    #     token cost on every context the human ever opens. The opt-in is a REPO preference
    #     (`adhd:` in ops/CONVENTIONS.md, applied by install.sh), never a machine-wide one.
    home_claude = os.path.join(os.path.expanduser("~"), ".claude")
    style_dest = os.path.join(home_claude, "output-styles", "polaris.md")
    adhd_dir = os.path.join(home_claude, "skills", "i-have-adhd")
    with zipfile.ZipFile(archive) as z:
        if arm_file(z, f"{PREFIX}.claude/output-styles/polaris.md", style_dest):
            changed = True
        for name in ("SKILL.md", "LICENSE", "SOURCE.md"):
            if arm_file(z, f"{PREFIX}.claude/skills/i-have-adhd/{name}",
                        os.path.join(adhd_dir, name)):
                changed = True
    out(f"✅ output style armed:   {style_dest}")
    out(f"✅ ADHD skill armed:     {adhd_dir}")

    # (4) keep-awake, INSIDE the same gate as (3), because the two write the SAME file:
    # `awake-hook.sh install` registers four hooks in ~/.claude/settings.json, exactly where
    # merge_permissions puts the allow rules. --no-permissions promises that file is not touched,
    # so it has to skip both. This call sat ABOVE the gate until 6.2.1 and quietly broke that
    # promise on every OS (CI: "--no-permissions wrote to settings.json anyway"). --no-machine-setup
    # is the wider opt-out and is unaffected either way — it never calls arm_machine at all.
    #
    # Still deliberately NOT folded into `changed`: the two hook files are rewritten on every
    # install, so counting them as a change would make the one-off "machine armed" line nag
    # forever — the same mistake the cmp guard above exists to undo.
    if permissions:
        merge_awake_hooks(archive, find_bash())
        merge_model_guard(archive, find_bash(), fold=setup)
        if merge_permissions(os.path.join(os.path.expanduser("~"), ".claude", "settings.json"), prune=setup):
            changed = True
    elif _agent_run():
        # Run by an agent (shared-kit.md § 11): the settings file is the owner's to grant, so no rule
        # block to paste either — an agent handed one would paste it. never-stall.md § 15.2: the
        # owner hears about --setup only when it would change something; ⛔ only when the hook
        # dispatcher is not registered at all (or the file cannot be judged).
        merge_model_guard(archive, find_bash(), register=False)
        delta = _setup_delta()
        if delta is None or not delta[2]:
            print(_NEEDS_YOU.format(zip=archive))
        elif delta[0]:
            print(_OPTIONAL.format(zip=archive, n=delta[0], what=delta[1]))
    else:
        out("   --no-permissions: ~/.claude/settings.json not touched (keep-awake included).")
        # The Haiku ban is the owner's rule, but --no-permissions is a documented promise about
        # THIS file that CI asserts, and quietly breaking it would be its own mistake. So: copy the
        # script, skip the registration (and the one-time Fable restore), and say plainly what is
        # and is not in force. The kit-code half (core.sh model_denied) is unaffected — POLARIS
        # still never NAMES Fable or Haiku here; only the guard against a Haiku session is missing.
        merge_model_guard(archive, find_bash(), register=False)
        out("   ⚠ Haiku SESSION guard not armed (it writes settings.json). One command arms it:")
        out("     bash ~/.claude/polaris/model-guard.sh install")
        perm_snippet()

    out()
    out('   In any repo from now on, just say:  "install POLARIS"')
    out("   Claude installs from the cached kit above — offline, no download.")
    return changed


FLAGS = ("--claude-skill", "--no-permissions", "--no-machine-setup", "--verbose", "--setup")

# shared-kit.md §§ 10-11 — the two lines an agent-run call prints, byte-exact.
_SETUP_REFUSED = ("⛔ --setup changes Claude Code's own settings — run it in your own terminal, "
                  "not through an agent")
_NEEDS_YOU = ('⛔ needs you: python "{zip}" --setup in your own terminal '
              "(permissions and hooks are yours to grant)")
# never-stall.md § 15.2 — the dispatcher is there, and --setup would still change something.
_OPTIONAL = ('   optional: python "{zip}" --setup in your own terminal — {n} rule(s)/hook(s) would change '
             "({what}); nothing waits on it")

# hook-dispatch.md § 3: one dispatcher entry per event — (event, matcher, timeout, first). The two
# refusing events go FIRST, where the model-guard entries they fold sat.
_DISPATCH = (("PreToolUse", "*", 20, True), ("PostToolUse", "Agent|ExitPlanMode", 10, False),
             ("SessionStart", None, 120, False), ("PreModelSwitch", None, 10, True),
             ("PostModelSwitch", None, 10, False), ("UserPromptSubmit", None, 10, False),
             ("Stop", None, 30, False), ("SubagentStop", None, 10, False),
             ("StopFailure", None, 10, False), ("PermissionRequest", None, 10, False),
             ("PermissionDenied", None, 10, False))


def _agent_run():
    """True when an agent runs us: Claude Code sets CLAUDECODE in every shell it starts."""
    return bool(os.environ.get("CLAUDECODE"))


def _polaris_home():
    """$POLARIS_HOME, the shell's resolution (core.sh): ${CLAUDE_CONFIG_DIR:-~/.claude}/polaris."""
    base = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.join(os.path.expanduser("~"), ".claude")
    return os.path.join(base, "polaris")


def _write_atomic(path, data):
    """Bytes to <path> through a temp file + os.replace: never a half-written file."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = f"{path}.polaris-tmp-{os.getpid()}"
    with open(tmp, "wb") as fh:
        fh.write(data)
    os.replace(tmp, path)


def _setup_store(archive):
    """Store THIS zip as $POLARIS_HOME/kit/<ver> and make it `current` (shared-kit.md § 1, in python).

    The zip verbatim with its polaris-v5/ folder hoisted, the zip itself beside it as polaris-v5.zip,
    `.stored` (<epoch> <sha256>) written LAST — its presence is what "complete" means, and a complete
    kit/<ver> is kept as found. Then `current` (temp + replace); a `next` naming <ver> is spent.
    Returns (<ver>, <kit dir>).
    """
    ver, dest = _store_put(archive)
    _store_flip(ver)
    return ver, dest


def _store_put(archive):
    """_setup_store's first half: kit/<ver> complete (`.stored` last), `current` untouched."""
    import hashlib
    import time
    with zipfile.ZipFile(archive) as z:
        try:
            body = z.read(f"{PREFIX}ops/VERSION").decode("utf-8", "replace")
        except KeyError:
            die("this archive carries no ops/VERSION — rebuild it with ops/pack.py")
    ver = ""
    for line in body.splitlines():
        if line.startswith("version:"):
            ver = line.split(":", 1)[1].strip()
            break
    parts = ver.split(".")
    if len(parts) != 3 or not all(p.isdigit() for p in parts):
        die(f"this archive's ops/VERSION names no version token ({ver or 'none'})")
    kit = os.path.join(_polaris_home(), "kit")
    dest = os.path.join(kit, ver)
    if not os.path.isfile(os.path.join(dest, ".stored")):
        with open(archive, "rb") as fh:
            sha = hashlib.sha256(fh.read()).hexdigest()
        tmp = os.path.join(kit, f".tmp-{ver}-{os.getpid()}")
        shutil.rmtree(tmp, ignore_errors=True)
        os.makedirs(tmp)
        try:
            with zipfile.ZipFile(archive) as z:
                for info in z.infolist():
                    got = z.extract(info, tmp)
                    mode = (info.external_attr >> 16) & 0o777
                    if mode and not info.is_dir():
                        os.chmod(got, mode)
            inner = os.path.join(tmp, PREFIX.rstrip("/"))
            if os.path.isdir(inner):
                for name in os.listdir(inner):
                    os.rename(os.path.join(inner, name), os.path.join(tmp, name))
                os.rmdir(inner)
            shutil.copyfile(archive, os.path.join(tmp, ZIP_NAME))
            if os.path.isdir(dest):            # an incomplete one: a put that died before `.stored`
                shutil.rmtree(dest)
            os.rename(tmp, dest)
        except BaseException:
            shutil.rmtree(tmp, ignore_errors=True)
            raise
        _write_atomic(os.path.join(dest, ".stored"), f"{int(time.time())} {sha}\n".encode())
    return ver, dest


def _store_flip(ver):
    """`current` ← <ver> (temp + replace); a `next` naming <ver> — or any older one — is spent."""
    kit = os.path.join(_polaris_home(), "kit")
    _write_atomic(os.path.join(kit, "current"), f"{ver}\n".encode())
    nxt = os.path.join(kit, "next")
    try:
        with open(nxt, encoding="utf-8") as fh:
            staged = _store_tok(fh.readline().strip())
        if staged is None or staged <= _store_tok(ver):
            os.unlink(nxt)
    except OSError:
        pass


def _store_tok(s):
    """A version token as a comparable tuple, or None (store.sh's _store_tok / _store_newer)."""
    parts = (s or "").strip().split(".")
    if len(parts) != 3 or not all(p.isdigit() for p in parts):
        return None
    return tuple(int(p) for p in parts)


def _cfg_line(path, key):
    """cfg's per-file rule: the first `<key>:` line, value trimmed, a trailing `# …` dropped; '' = blank."""
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            for line in fh:
                if line.startswith(key + ":"):
                    v = line[len(key) + 1:].strip()
                    if v.startswith("#"):
                        return ""
                    for sep in (" #", "\t#"):
                        v = v.split(sep, 1)[0]
                    return v.strip()
    except OSError:
        pass
    return ""


def _auto_major(repo):
    """`auto_major` as cfg reads it: the run's ops/CONVENTIONS.md, else the machine prefs
    (POLARIS_PREFS overrides the path; set-but-empty = the layer off). Default off."""
    repo = repo or git_toplevel(os.getcwd())          # --claude-skill: the repo it was run in, if any
    v = _cfg_line(os.path.join(repo, "ops", "CONVENTIONS.md"), "auto_major") if repo else ""
    if not v:
        m = os.environ.get("POLARIS_PREFS", os.path.join(_polaris_home(), "preferences"))
        v = _cfg_line(m, "auto_major") if m else ""
    return v == "on"


def _store_switch_sh(old, new):
    """`update`'s step 4, run by the NEW stored kit's own store.sh `_store_switch` (one bash): every
    registered joined project asked with that kit's `__quiet`; all quiet → `current` flipped, else
    `kit/next` staged. The registry holds bash paths, so bash reads it. Returns None when flipped, else
    the reason it was staged. No bash → staged, nothing asked."""
    bash = find_bash()
    if not bash:
        _write_atomic(os.path.join(_polaris_home(), "kit", "next"), f"{new}\n".encode())
        return "no bash here to ask the projects — `bash ops/polaris update --auto` switches it"
    lib = os.path.join(_polaris_home(), "kit", new, "ops", "lib", "store.sh").replace("\\", "/")
    env = dict(os.environ, POLARIS_HOME=_polaris_home().replace("\\", "/"))
    try:
        r = subprocess.run([bash, "-c", '. "$1" && _store_switch "$2" "$3" ""', "_", lib, old, new],
                           env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                           stderr=subprocess.DEVNULL, timeout=600)
        said = r.stdout.decode("utf-8", "replace").replace("\r", "").strip()
    except (OSError, subprocess.SubprocessError) as exc:
        said = f"the switch did not run ({exc})"
    try:
        with open(os.path.join(_polaris_home(), "kit", "current"), encoding="utf-8") as fh:
            if fh.readline().strip() == new:
                return None
    except OSError:
        pass
    lead = f"kit {new} is ready — "
    return said[len(lead):] if said.startswith(lead) else (said or "the switch did not answer")


def _arm_store(archive, repo):
    """never-stall.md § 15.1 — the store step an arm runs on a machine set up once (kit/current there).

    _setup_store's put (zip verbatim, `.stored` last, the archive's SHA-256), then the flip through
    `update`'s rules: a MAJOR is stored but never staged unless auto_major: on (`update --auto` flips
    any `next`); every joined project quiet → `current`, else `next` is staged. An older zip is stored and `current` kept. Writes no settings file, no
    permission rule, no auto-mode key and no hook — so an agent may run it.
    """
    kit = os.path.join(_polaris_home(), "kit")
    try:
        with open(os.path.join(kit, "current"), encoding="utf-8") as fh:
            cur = fh.readline().strip()
    except OSError:
        out("   store: not set up on this machine — skipped")
        return
    ver, dest = _store_put(archive)
    new, old = _store_tok(ver), _store_tok(cur)
    why = None
    if old is not None and new <= old:
        if new == old:
            _store_flip(ver)
        out(f"✅ kit stored:            {dest} (current: {cur if new < old else ver})")
        return
    if old is not None and new[0] > old[0] and not _auto_major(repo):
        # Stored, never staged: `update --auto` flips any `next`, so a staged MAJOR would apply itself.
        print(f"⬆ POLARIS {ver} is a MAJOR update (you have {cur}) — it will not apply itself; "
              "when you want it: bash ops/polaris update --major")
        return
    why = _store_switch_sh(cur, ver)
    if why:
        print(f"   kit staged: {ver} (next — {why})")
        return
    out(f"✅ kit stored:            {dest} (current: {ver})")


def _perm_delta(data):
    """merge_permissions(prune=True)'s answer, read-only: (added, removed, auto keys) — or None when
    the settings data is not something it would write."""
    if not isinstance(data, dict):
        return None
    perms = data.get("permissions", {})
    if not isinstance(perms, dict):
        return None
    allow = perms.get("allow", [])
    if not isinstance(allow, list):
        return None
    removed = [r for r in allow if r in _NARROW_OLD]
    added = [r for r in PERMS if r not in allow]
    auto = int("defaultMode" not in perms) + sum(k not in data for k in
                                                 ("skipAutoPermissionPrompt", "useAutoModeDuringPlan"))
    return added, removed, auto


def _setup_delta():
    """never-stall.md § 15.2 — what `--setup` WOULD change in ~/.claude/settings.json, read-only:
    (<count>, <summary>, <dispatcher registered>) — or None when the file cannot be judged."""
    import copy
    settings = os.path.join(os.path.expanduser("~"), ".claude", "settings.json")
    data = {}
    if os.path.isfile(settings):
        try:
            with open(settings, encoding="utf-8") as fh:
                data = json.load(fh)
        except (OSError, ValueError):
            return None
    delta = _perm_delta(data)
    if delta is None:
        return None
    added, removed, auto = delta
    hooks = copy.deepcopy(data.get("hooks", {}))
    if not isinstance(hooks, dict):
        return None
    ents = _hook_ents(os.path.join(_polaris_home(), "hook"))
    if any(not isinstance(hooks.get(ev, []), list) for ev, _, _ in ents):
        return None
    registered = any(_hook_mine(e) for have in hooks.values() if isinstance(have, list) for e in have)
    h = _hooks_merge(hooks, ents)
    said = []
    if removed:
        said.append("narrows bash ops/polaris:* to POLARIS verbs")
    if added:
        said.append(f"adds {len(added)} permission rule(s)")
    if auto:
        said.append("arms auto mode")
    if h:
        said.append("registers the hook dispatcher" if not registered else f"updates {h} hook entr"
                    + ("y" if h == 1 else "ies"))
    return len(added) + len(removed) + auto + h, ", ".join(said), registered


def _hook_ents(shim_dest):
    """The dispatcher entries, one per event: [(event, entry, first)] (hook-dispatch.md § 3)."""
    shim = shim_dest.replace("\\", "/")
    ents = []
    for ev, matcher, timeout, first in _DISPATCH:
        hook = {"type": "command", "command": f'bash "{shim}" {ev}', "timeout": timeout}
        ents.append((ev, {"matcher": matcher, "hooks": [hook]} if matcher else {"hooks": [hook]}, first))
    return ents


def _hook_cmd(h):
    return str(h.get("command", "")).replace("\\", "/") if isinstance(h, dict) else ""


def _hook_mine(e):
    """True when settings entry <e> runs the dispatcher shim (by script identity)."""
    import re
    return isinstance(e, dict) and isinstance(e.get("hooks"), list) and any(
        re.search(r'polaris/hook(?:"|\s|$)', _hook_cmd(h)) for h in e["hooks"])


def _hooks_merge(hooks, ents):
    """Merge <ents> into the `hooks` object in place, by script identity; returns the change count."""
    import re
    guard = re.compile(r"polaris/model-guard\.sh")
    n = 0
    for name, have in list(hooks.items()):     # the folded model-guard entries go, by script identity
        if not isinstance(have, list):
            continue
        keep = []
        for e in have:
            hs = e.get("hooks") if isinstance(e, dict) else None
            if isinstance(hs, list) and any(guard.search(_hook_cmd(h)) for h in hs):
                n += 1
                rest = [h for h in hs if not guard.search(_hook_cmd(h))]
                if not rest:
                    continue
                e = dict(e, hooks=rest)
            keep.append(e)
        hooks[name] = keep
    for ev, ent, first in ents:
        have = hooks.setdefault(ev, [])
        at = [i for i, e in enumerate(have) if _hook_mine(e)]
        if not at:
            if first:
                have.insert(0, ent)
            else:
                have.append(ent)
            n += 1
            continue
        if have[at[0]] != ent:
            have[at[0]] = ent
            n += 1
        for i in reversed(at[1:]):           # one entry per event, never two
            del have[i]
            n += 1
    return n


def _setup_hooks(archive, settings):
    """The shim, the trust tier and the dispatcher registration (hook-dispatch.md §§ 3-4).

    $POLARIS_HOME/hook ← the kit's shim.sh; $POLARIS_HOME/trust/readonly-allow.sh ← the kit's
    readonly-allow.sh (this is the trust tier's only writer). Then one entry per event in <settings>,
    command `bash "<POLARIS_HOME>/hook" <event>`, merged BY SCRIPT IDENTITY: ours replaced in place,
    the user-level model-guard entries it folds removed, keep-awake's and every other entry left as
    found. Written only when something changed, so a second run is byte-identical. Fails OPEN like
    merge_permissions: a settings file it cannot read is never rewritten — the entries are printed.
    """
    home = _polaris_home()
    shim_dest = os.path.join(home, "hook")
    trust_dest = os.path.join(home, "trust", "readonly-allow.sh")
    with zipfile.ZipFile(archive) as z:
        for member, dest in ((f"{PREFIX}ops/hooks/shim.sh", shim_dest),
                             (f"{PREFIX}ops/hooks/readonly-allow.sh", trust_dest)):
            if member not in z.namelist():
                die(f"this archive carries no {member[len(PREFIX):]} — rebuild it with ops/pack.py")
            arm_file(z, member, dest)
    os.chmod(shim_dest, 0o755)
    out(f"✅ hook shim:             {shim_dest}")
    out(f"✅ trust tier:            {trust_dest}")

    ents = _hook_ents(shim_dest)

    def _bail(why):
        print(f"⚠ {settings} {why} — left untouched. Add these hook entries by hand:")
        for ev, ent, _ in ents:
            print(f"     {ev}: {json.dumps(ent)}")
        return False

    data = {}
    if os.path.isfile(settings):
        try:
            with open(settings, encoding="utf-8") as fh:
                data = json.load(fh)
        except (OSError, ValueError) as exc:
            return _bail(f"could not be read ({exc})")
    if not isinstance(data, dict):
        return _bail("is not a JSON object")
    hooks = data.setdefault("hooks", {})
    if not isinstance(hooks, dict):
        return _bail('has a non-object "hooks"')
    for ev, _, _ in ents:
        if not isinstance(hooks.get(ev, []), list):
            return _bail(f'has a non-list "{ev}"')
    n = _hooks_merge(hooks, ents)
    if n:
        # Text mode, the platform's own line ends — exactly how merge_permissions and the keep-awake
        # install write this file, so a second --setup (which re-runs them) changes not one byte.
        tmp = settings + ".polaris-tmp"
        try:
            with open(tmp, "w", encoding="utf-8") as fh:
                fh.write(json.dumps(data, indent=2) + "\n")
            os.replace(tmp, settings)
        except OSError as exc:
            return _bail(f"could not be written ({exc})")
    out(f"✅ dispatcher registered: {len(ents)} events in {settings}"
        f"{'' if n else ' — already current'}")
    return bool(n)


def _setup(archive):
    """`--setup` (shared-kit.md § 10) — the ONE owner-run writer of Claude Code's own settings.

    Refused under CLAUDECODE (rc 2, nothing written). Otherwise: today's --claude-skill arm with
    permissions (skill, cached zip, voice, keep-awake, rules, auto-mode keys; the model guard copied
    but folded), then the store (this zip as `current`), the shim, the trust tier and the dispatcher
    registration. Idempotent: a second run writes nothing.
    """
    if _agent_run():
        print(_SETUP_REFUSED, file=sys.stderr)
        sys.exit(2)
    arm_machine(archive, permissions=True, setup=True)
    ver, dest = _setup_store(archive)
    out(f"✅ kit stored:            {dest} (current: {ver})")
    _setup_hooks(archive, os.path.join(os.path.expanduser("~"), ".claude", "settings.json"))


def main():
    global VERBOSE

    archive = sys.path[0]          # running as a zipapp, sys.path[0] IS the archive
    if not os.path.isfile(archive) or not zipfile.is_zipfile(archive):
        die("run me as:  python polaris-v5.zip [target-repo]")

    args = sys.argv[1:]

    # Flags are matched by name, not position — so a typo'd flag is caught here rather than being
    # silently taken for a target directory ("no such directory: --clade-skill" helps nobody).
    unknown = [a for a in args if a.startswith("-") and a not in FLAGS]
    if unknown:
        die(f"unknown flag: {unknown[0]}\n"
            "   python polaris-v5.zip [target-repo] [--verbose] [--no-machine-setup]\n"
            "   python polaris-v5.zip --claude-skill [--no-permissions]\n"
            "   python polaris-v5.zip --setup")

    VERBOSE = "--verbose" in args
    # An agent never grants Claude Code permissions or hooks (shared-kit.md § 11): under CLAUDECODE
    # every path is --no-permissions, whatever the flags. A human and CI (which never sets it) get
    # exactly the behaviour they had before 7.0.0.
    permissions = "--no-permissions" not in args and not _agent_run()

    if "--setup" in args:
        VERBOSE = True
        _setup(archive)
        return

    # --claude-skill: arm the machine and install into NO repo. Still an explicit, standalone
    # command (and still what a blocked install prescribes) — it just isn't the only way in any more.
    if "--claude-skill" in args:
        VERBOSE = True
        arm_machine(archive, permissions=permissions)
        return

    if not shutil.which("git"):
        die("git not found on PATH — POLARIS is built on git worktrees and branches")
    bash = find_bash()
    if not bash:
        die("no working bash found — on Windows, install Git for Windows (it ships Git Bash).\n"
            "   Note: System32\\bash.exe is WSL, not a shell POLARIS can use.")

    positional = [a for a in args if not a.startswith("-")]
    if len(positional) > 1:
        die(f"too many arguments: {positional[1]}")
    if positional:
        target = os.path.abspath(positional[0])
        if not os.path.isdir(target):
            die(f"no such directory: {target}")
    else:
        target = git_toplevel(os.getcwd())
        if not target:
            die("not inside a git repo — cd into your project first, "
                "or name one:  python polaris-v5.zip <target-repo>")

    # Arm the machine BEFORE the repo install, so the one-line install marker stays the LAST
    # thing on stdout — that line is the caller's routing contract (`fresh` | `live-board`).
    # git/bash/target are already validated above, so nothing here fires on a doomed install.
    if "--no-machine-setup" not in args:
        # Only announce it the first time it actually changes something — on every install after
        # that it is a no-op, and a no-op does not deserve a line of the user's attention.
        if arm_machine(archive, permissions=permissions, repo=target) and not VERBOSE:
            print('   machine armed — "install polaris" now works in any repo here, offline')

    tmp = tempfile.mkdtemp(prefix="polaris-kit-")
    try:
        with zipfile.ZipFile(archive) as z:
            for info in z.infolist():
                if not info.filename.startswith(PREFIX):
                    continue          # skip __main__.py itself
                dest = z.extract(info, tmp)
                mode = (info.external_attr >> 16) & 0o777
                if mode and not info.is_dir():
                    os.chmod(dest, mode)   # the exec bits the archive preserved

        install = os.path.join(tmp, "polaris-v5", "ops", "install.sh")
        if not os.path.isfile(install):
            die("archive is malformed — no ops/install.sh inside")

        # Forward slashes: bash reads `C:\Users\x` as escape sequences, but takes `C:/Users/x`.
        posix = lambda p: p.replace("\\", "/")
        cmd = [bash, posix(install), posix(target)]
        if not VERBOSE:
            cmd.insert(2, "--quiet")
        rc = subprocess.run(cmd).returncode
        if rc != 0:
            die("install failed — see the error above; your repo was not left half-installed")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    # stdout carries `POLARIS <v> installed · fresh|live-board` — the caller's routing contract —
    # and, on `fresh`, install.sh appends an epilogue ADDRESSED TO THE INSTALLING AGENT: continue
    # into INIT in THIS session. The epilogue exists because a machine's first-ever install has no
    # polaris-install skill to carry that instruction (the repo's skills land too late for the
    # running session) — without it, vanilla agents stopped and handed the human "say 'You are
    # INIT'" homework. Still deliberately NO "open a new session" text anywhere: the restart was
    # never a technical requirement (the write-guard only binds feat/* branches, settings.json
    # hot-reloads, and the installing agent reads ops/roles/INIT.md directly).


if __name__ == "__main__":
    main()
