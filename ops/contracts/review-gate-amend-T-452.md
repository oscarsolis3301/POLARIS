# CONTRACT AMENDMENT: review-gate, card T-452 — the review guard after its first review   (v3 — 2026-12-13)
Adds to `ops/contracts/review-gate.md` § 12 (the review guard) and § 13.1 without editing that file.
Written for the conductor's additions of 2026-12-12 and the independent review of 2026-12-13 (two
Highs, five Mediums) and its second round (two Highs, two Mediums, three Lows). Where a line below differs from review-gate.md § 12.2 / § 12.3, this file is
the later word. File: `kit/ops/hooks/review-guard.sh`, `_rv_guard`, reached through checkout-guard.sh's
`_cg_hook` (per-project installs) and dispatch.sh (joined installs).

## How this guard is judged (the conductor's rule; the reviewer is told the same)
The guard's job is to stop the plain routes, the ones an agent would take without meaning to deceive
(natural spellings in bash and PowerShell, the common wrappers, ordinary paths). A route that needs
deliberate obfuscation and is already listed in § 7 as something no hook can close (flags or paths
built at run time, a script written in one call and run in another, an interpreter's own file
writes, hooks off) is a known limit. A plain route that gets a verdict, a builder row or an approval
mark through is a blocker; so is anything that makes the hook time out on ordinary input; a false
refusal of an ordinary command is a real cost and is fixed where found.

## 0. What the guard can tell apart
`agent_id` / `agent_type` are set by whoever spawns an agent. The guard separates AGENTS (the one that
built a card from the one that reviews it), not intentions: a conductor that spawns its builder with
`subagent_type: polaris-reviewer` has defeated the separation, and only REVIEWER.md / CONDUCTOR.md
(procedure) stand against that.

## 1. A write into either folder is refused
The builder-record folder `<x>/.polaris/agents` and the presence state folder `<x>/model-state` (any
parent: the real one is `${POLARIS_HOME:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/polaris}/model-state`,
see `_presence_file` in kit/ops/lib/presence.sh) are written only by their hooks, never by a tool call.
- **What counts as a write:** a redirect target (`>`, `>>`, `N>`, `>|`, `&>`), or a path argument of a
  command that writes files — `mv rm rmdir tee touch mkdir dd truncate unlink shred chmod chown`, the
  destination of `cp install ln rsync` (and `-t` / `--target-directory`), `sed`/`perl` with an in-place
  flag, and PowerShell's `Set-Content Add-Content Out-File New-Item Remove-Item Move-Item Rename-Item
  Clear-Content Tee-Object Copy-Item` and their aliases (`ni ri mi sc ac del erase rd move copy cpi`).
  The command word is found past assignments and `sudo doas env nice nohup time command builtin exec
  stdbuf xargs busybox timeout`.
- **What counts as the folder:** a path that IS the folder or lies inside it — its parts, ignoring
  case, include `model-state`, or `.polaris` followed by `agents`; `.` and `..` are resolved; a
  relative path is read against the payload cwd and every `cd` / `pushd` / `Set-Location` before it in
  the line (so `cd .polaris/agents && cp T-2.tsv T-1.tsv` and `cd .polaris && rm -r agents` are
  writes). A part with a glob or brace (`model-st*`, `model-{state,x}`) counts when it has four or more
  literal characters and could expand to the name; a bare `*` counts right under `polaris` / `.polaris`.
- The line is read twice, once with every backslash read as `/` (a Windows path) and once with every
  backslash and quote gone (`model-st\ate` is `model-state`). Inside a quoted stretch the operator
  characters (`; & | ( ) < >`, backtick, newline) are not operators, so a quoted message never reads as
  a redirect, a separator or a command (`git commit -m "rows go -> .polaris/agents/<ID>.tsv"`,
  `-m "first write (mkdir .polaris/agents) is the hook"` pass).
- Only a word that names `model-` or `agents`, or holds a glob or brace, is resolved as a path (that
  is the cost); any other relative word counts only when the base (cwd, then each `cd`) already lies
  inside a folder. So a thousand plain arguments cost nothing.
- Also refused: a line that names either folder together with a .NET file API (`WriteAllText`,
  `WriteAllLines`, `WriteAllBytes`, `AppendAllText`, `AppendAllLines`) or `find … -delete`.
- **Not a write:** a commit message, a search pattern, a file elsewhere that merely carries the words
  (`git commit -m "guard .polaris/agents/ rows"`, `grep -rn ".polaris/agents/" kit | head`,
  `rg model-state kit`, `git log --grep=model-state`, `git add kit/ops/hooks/model-state.txt`,
  `touch kit/model-state.txt`), and every read (`cat`, `grep`, …).
- Deny lines, exact:
  `⛔ refused: the session's approval mark is written only by the presence hook` (model-state)
  `⛔ refused: .polaris/agents/ is written only by the review guard` (the builder record)

## 2. What a verdict write is (replaces § 12.3's first sentence)
A content test, launcher-proof: with quotes and backslashes gone, the command text names `polaris`,
and one of its parts (split at `;`, `|`, `(`, `)`, newline, backtick — not at `&`, so `2>&1` splits
nothing) holds the word `audit`, the word `--review` and a recording flag — `--clean`, `--finding`,
`--fixed`, `--open` or `--withdraw` — whatever wraps it (`bash -lc`, nested `bash -c`, `eval`, a pipe
into bash, `cd ops && bash polaris`, `ops//polaris`, `ops/./polaris`, a variable or a function).
`--show` and `--tree <id>` are not recording flags, so `audit <ID> --review --show 2>&1` and
`audit <ID> --review --show | grep -- --fixed` (the flag is in another part) are never refused. The
card is the word after the `audit` that directly follows a polaris word (`ops/polaris audit T-2 …`),
else after that part's first `audit` (a wrapper); a later `audit` inside a finding's text changes
nothing. When it is not an id, when two parts name different cards, or past 20000 parts, the card
reads as `?` and rule 1 refuses (fail closed, never a skip). The verdict write is decided FIRST,
before any path test, so its answer never waits on the slower part of the guard.
Consequence: a commit message that holds all four words in one part is refused for a builder.

## 3. The builder record (replaces § 12.2's verb list and lock rule)
Rows are written for `claim`, `resume`, `begin`, `handoff` and `wrap` only (not `pack` or `verify`:
a reviewer runs those), for the card named by an explicit ID after the verb, else the worktree folder
(the payload cwd's `.polaris/wt/<ID>`, or one the command names, e.g. `cd .polaris/wt/T-5 && …`).
No lock lookup. Whoever runs a builder verb is recorded, a `polaris-reviewer`-typed agent included:
its type is the spawner's choice, so a reviewer that hands a card off is that card's builder. The
line is read where a backslash is a path separator, so `bash ops\polaris claim T-11` and
`bash C:\…\ops\polaris claim T-13` write their rows. A record that
exists with no parseable row (empty, malformed, over 10000 rows) is unreadable → rule 1.

## 4. ops/polaris never runs under an overridden session or config
A line that runs `ops/polaris` (a word that is `polaris` or ends in `/polaris`, a backslash read as
`/`, so PowerShell's `ops\polaris` counts) and sets `CLAUDE_CODE_SESSION_ID`, `CLAUDE_CONFIG_DIR`,
`POLARIS_HOME`, `HOME` or `POLARIS_MARK_FRESH_S` is refused. "Sets" = an unquoted `NAME=` / `NAME+=`
word in the same part as the polaris word (so `env`, `nice env`, `sudo` are covered) or in a part made
only of assignments (the shell keeps it: `HOME=/x; bash ops/polaris …`); any assignment after
`export declare typeset readonly local`; a quoted one right after those or `env`;
PowerShell's `$env:NAME = …` (case-blind), `Set-Item` / `New-Item` / `Set-Content` on `env:NAME`, or
`SetEnvironmentVariable` in a line that names one. A word inside a quoted string (an `echo`'s text, a
`-m` message) never counts, reading `$HOME` is not setting it, and `HOME=/tmp/x git status; bash
ops/polaris status` sets HOME for git only and passes. Deny line, exact:
`⛔ refused: ops/polaris runs under this session's own id — CLAUDE_CODE_SESSION_ID and CLAUDE_CONFIG_DIR are not overridden`
`POLARIS_MARK_FRESH_S` (amend-T-434's golden-only stretch of the two-hour mark rule) is set by the
kit's goldens inside their fixture scripts (ops/tests/approve-once-record.cmd), never on a tool call
the guard sees, so nothing legitimate is blocked.

## 5. Rule 4's second line, size and speed
- A main-session verdict write whose transcript cannot be read, or holds no user prompt in its last
  400 lines, is refused with:
  `⛔ review refused: no typed message from the owner in this session's recent transcript — a separate polaris-reviewer agent records the verdict`
  (a latest prompt that starts with `<` keeps § 12.3's rule 4 line). The transcript is read by one
  `tail -n 400 | grep | grep -v | tail -n 1` pipeline: linear, nothing rescans.
- Every whole-line step is a regex, an IFS split or a printf (bash makes `${s#*x}`, `${s%%x*}` and
  `${s//x/y}` quadratic on long text, so none is used on the line). Measured on this machine, the
  guard's own work: 50 KB verdict write ~0.1 s, 1 MB command 0.2–0.8 s, 1.5 MB transcript tail
  ~0.1–0.2 s, a verdict followed by `touch f1 … f1000 # agents` ~0.1 s, `rm -f f1 … f200 # model`
  ~0.1 s, a 400-line heredoc of `rm -f a/b/cN model x polaris y` 0.3–0.9 s. The JSON body is decoded
  by one IFS split and one printf (every `\"` becomes the octal escape `\042` before `%b`).
- Not the guard's: every hook reads its stdin with `read -d ''`, which bash does byte by byte (about
  2 s per MB on this machine, the same in every guard and in dispatch.sh); and checkout-guard's own
  `cg_jstr` and readonly-allow's parser are quadratic on long commands (main: 6 s and 20 s at 50 KB).
  A verdict write is decided before `cg_jstr` runs. Those two are backlog, not this card.

## 6. `--withdraw` and `--tree` (conductor, from T-443's review)
`--withdraw` (or `--withdraw=…`) is a recording flag like `--clean`; `--tree <id>` alone is not.

## 7. What no hook can close
- **A script written in one call and run in another** (`printf '…' > /tmp/x.sh` then `bash /tmp/x.sh`),
  or an interpreter's own file write (`python -c`, `node -e`): the guard reads the command line, not
  what a program does once it runs.
- **A .NET or other API call that names neither folder**, e.g. a path built in a PowerShell variable.
- **A path or flag the shell builds at run time** (`$VAR`, `$(…)`, a glob or brace with under four
  literal characters, a variable holding `--clean`): the guard does not run the shell.
- **The Write and Edit tools**, until the ownership guard's own card refuses them: the review guard
  sees Bash and PowerShell calls only.
- A session run with hooks off, or before 7.4.0 is installed.
- A process started outside Claude Code (a terminal, a scheduled job, an editor): no tool call, so
  no hook sees it.

## 8. Executable check
Golden `review-guard`, through both checkout-guard.sh and `dispatch.sh --as checkout-guard` (and the
size cases through review-guard.sh alone): every example above, refused or allowed as stated, the
round-1 and round-2 examples one per line, and the size cases pinned under 3 s.
