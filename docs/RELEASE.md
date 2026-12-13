# Releasing the kit

How a new kit version goes out, step by step. The last three steps are one script,
`tools/release.sh`, so they are reviewed code and not something typed by hand. The golden
`release-steps` tests that script.

The version is `version:` in `kit/ops/VERSION`. Raising it is what tells every installed kit to
update, so every step below is careful: it checks first, and it stops with one plain line when
something is wrong. That line says what to do. Run the step again after you fix it.

## The steps, in order

| # | step | what it changes | what it pushes or publishes |
|---|---|---|---|
| 1 | the version and changelog card | `kit/ops/VERSION` (`python kit/ops/pack.py --bump`) and a `## <version>` entry at the top of `CHANGELOG.md`, landed like any card | nothing yet |
| 2 | `bash ops/polaris finish` | the sprint's cards land on the base | pushes the base |
| 3 | the proof on three systems | nothing | nothing; CI runs on Linux, macOS and Windows for the pushed base. `bash tools/proof.sh --await <job>` reads each one |
| 4 | `bash tools/release.sh tag` | makes the tag `v<version>` here | pushes **only that tag**. The release workflow then builds `polaris-v5.zip` and publishes it on GitHub |
| 5 | `bash tools/release.sh dogfood` | installs the published zip into this repo (the root `ops/`, `CLAUDE.md`, `.claude/`) and re-pins `ops/tests/cli-help.expected`, then commits only those files | pushes the base |
| 6 | `bash tools/release.sh cache` | this machine's kit store, `~/.claude/skills/polaris-install/` | nothing |

Add `--dry-run` to any part to see every command it would run. A dry run changes nothing. It still
runs the checks that only read (like "is the tree clean?"), so it also tells you whether the real
run would stop.

## What each part checks, and what it does

**`tag`** stops unless all of these hold:
- the tree has no changes;
- the base here is the same commit as the base on `origin`, and you are on it;
- `kit/ops/VERSION` on that commit is the version in your tree;
- `CHANGELOG.md` on that commit has a `## <version>` heading;
- CI is green on all three systems for that exact commit. This is `tools/proof.sh --await` for
  `ubuntu-latest`, `windows-latest` and `macos-latest`. It is the same check the proof uses.

It asks CI every time, also when the tag is already on `origin`. A green job answers at once.

Then it makes an annotated tag, the same kind as v7.3.1. Its message is `POLARIS <version> — <the
first bold line of the changelog entry>`. It pushes only that tag, waits up to 20 minutes for the
release workflow to publish the zip, and checks that the zip is there.

It never force-pushes and never moves a tag. A tag already on this commit is fine: it is reused,
and a tag already on `origin` is not pushed again: after the CI check it goes on to the wait. A tag on any other commit stops it. A
version that was tagged wrong is never fixed by moving the tag. Raise the version and release
again.

**`dogfood`** stops unless the tree is clean, you are on the base, the base on `origin` has nothing
you lack, the tag is here and on the base, CI is green on all three systems for the tagged commit,
and the zip for this version is published. Then it runs `python kit/ops/pack.py --dogfood` and
`bash ops/polaris check --only cli-help --update`. Then it looks at every changed file. A file may
be committed only when it is:
- inside the kit's footprint. The kit decides this itself, with `_kit_footprint_paths` in
  `kit/ops/lib/admin.sh`, the same list `update` uses;
- `ops/tests/cli-help.expected`;
- a file on the `RETIRED` list in `tools/release.sh`, and only when it was deleted. Today that list
  is `.claude/agents/polaris-runner.md`, which the 7.4.0 install removes.

If any other file changed, it commits nothing. It puts all of the install's changes in a stash
named `release dogfood <version> refused`, so the tree is clean again and nothing is lost. The
refusal line names the stash and the commands to look at it and drop it. Otherwise it prints the
list, commits only those files and pushes the base.

**`cache`** stops unless the tag is here and the machine has a `~/.claude` folder. It reads the
zip's SHA-256 that GitHub publishes. It downloads the zip and checks it has that SHA-256. If
`ops/VERSION` is on this version and names a `zip_sha256:`, that must match too. Then it runs the
kit's own `refresh_machine_kit` (from `kit/ops/lib/admin.sh` of the tag). Last, it checks the store
holds the same SHA-256. It hands `refresh_machine_kit` the copy it already checked, as a file
address, so nothing is downloaded twice. If the store does not hold that SHA-256 afterwards, it puts
back every file the refresh writes: the zip and `SKILL.md` in `~/.claude/skills/polaris-install/`,
`~/.claude/output-styles/polaris.md`, the three files of `~/.claude/skills/i-have-adhd/`, and
`awake-hook.sh` and `awake-press.ps1` in the POLARIS machine folder. It prints the store's version
before and after.

## Recording the steps for a plan

A plan records each release step once, under the plan's own slug, so `finish` runs them in order
after the proof. The first word after `step add` is the plan slug, never the step's name:

```bash
bash ops/polaris step add <plan-slug> --kind publish -m "wait for CI on three systems" -- bash tools/proof.sh --await macos-latest
bash ops/polaris step add <plan-slug> --kind publish -m "tag v<version>, push the tag, wait for the zip" -- bash tools/release.sh tag
bash ops/polaris step add <plan-slug> --kind publish -m "install the published zip here, re-pin cli-help, push" -- bash tools/release.sh dogfood
bash ops/polaris step add <plan-slug> --kind publish -m "check the zip's SHA-256, refresh this machine's kit store" -- bash tools/release.sh cache
```

Two facts about the step runner:
- A row is approved only when `approve --plan <plan-slug>` is given while the row exists. A row
  added after that approval waits for the next one.
- `step run <plan-slug>` stops at the first row that fails. The next run tries that failed row
  again before any later row, so the tag never runs past a failed CI wait.

## When a step stops halfway

Every part is safe to run twice. Read the `⛔ release:` line, do what it says, then run the same
part again.

- **`tag` made the tag but the push failed.** The tag stays here. The next run sees it on this
  commit, skips making it again, and pushes it.
- **`tag` pushed the tag but the wait ran out.** Look at the release workflow on GitHub. When the
  zip is there, run `tag` again: it sees the tag on `origin` and goes straight to the wait.
- **The release workflow failed.** Do not delete or move the tag. Fix the cause, raise the version
  in a new card, and release that version.
- **`dogfood` stopped at the file check.** Nothing was committed, and the tree is clean. The
  install's changes are in the stash the line names. Look at them with
  `git stash show -p <stash>`, and new files with `git show --stat <stash>^3` (that works on any
  git; there is no `^3` when the install added no file). If a file was deleted on purpose by the install,
  add it to `RETIRED` in `tools/release.sh` in a reviewed card. Drop the stash with
  `git stash drop <stash>`, then run `dogfood` again.
- **`dogfood` committed but the push failed.** The commit is kept. Pull the base, then run
  `dogfood` again. It finds nothing new to commit and pushes.
- **A step stopped at once with a gh line.** `gh is not signed in` means run `gh auth login`.
  `GitHub did not answer` shows gh's own first error line. `GitHub shows no SHA-256` means the zip is
  on the release without its digest; look at the release on GitHub. None of these waits 20 minutes.
- **A throwaway worktree is left behind.** If the step runner's watchdog kills the CI check with a
  hard kill, the worktree the check used can stay registered under the temp folder. Run
  `git worktree prune` to clear it.
- **`cache` stopped.** If it stopped before the refresh, nothing changed. If it stopped after, the
  files listed above were put back. Run `cache` again later.

## The test stand-ins

The golden runs the script in a throwaway repo whose `origin` is a folder on disk. It does not
reach GitHub. Some environment values stand in for the outside world there:

| value | stands in for |
|---|---|
| `RELEASE_CI` | `bash tools/proof.sh --await <job>` |
| `RELEASE_AUTH` | `gh auth status` |
| `RELEASE_DIGEST` | asking GitHub for the published zip's SHA-256 |
| `RELEASE_ZIP` | downloading the zip |
| `RELEASE_DOGFOOD` | `python kit/ops/pack.py --dogfood` |
| `RELEASE_POLL` | the seconds between asks while waiting |

**The rule: they work only when `origin` is a local path.** Every one of its configured, fetch
and push addresses must start with `/`, `./`, `../` or a drive letter. A remote can list several
push addresses, and a push goes to each of them, so one web
address (`https://`, `ssh://`, `file://`) or `host:path` turns them all off. It also turns off the
proof's own test values (`PROOF_*`) and `POLARIS_DOGFOOD_ZIP`. The script then says
`test stand-ins ignored: origin is not a local path`. So in a real release, nothing can skip a
check. The golden shows this with a real-looking address.
