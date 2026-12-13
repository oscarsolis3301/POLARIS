# CONTRACT AMENDMENT: review-gate, card T-492 — the review guard, conservative detection   (v1 — 2026-12-13)
Adds to `ops/contracts/review-gate.md` §§ 12-14 and replaces, where they differ, the verdict-write and
override detection of `ops/contracts/review-gate-amend-T-452.md` (version 3, branch `feat/T-452` at
7da22d5b). Everything else in that amendment stands unchanged. T-452 was set aside after three review
rounds: precise shell parsing kept trading one gap for another. This card trades precision for a rule
that cannot be talked around.

## 0. Starting point
Copy from `feat/T-452` at 7da22d5b: `kit/ops/hooks/review-guard.sh`, `kit/ops/hooks/checkout-guard.sh`,
`kit/.claude/agents/polaris-reviewer.md`, `kit/ops/hooks/dispatch.sh`, `kit/.claude/settings.json`,
the goldens `review-guard`, `hook-dispatch`, `checkout-guard-denies`, `hook-budget`, and
`ops/contracts/review-gate-amend-T-452.md` (v3). Change only what §§ 1-4 below say. Kept as reviewed:
the builder record, the writes to the two protected folders, the file-API and `find -delete`
refusals, the scheduled go-word refusal, the transcript window, the speed work.

## 1. Reading a call (no part splitting)
The call's text is read once, whole: backslash-newline pairs joined, then every `'`, `"` and `\`
removed. Nothing splits it on `;`, `&&`, `|`, newlines, `bash -c` or `$(…)`. "Names X" below means X
appears as a word anywhere in that text.

## 2. A verdict write (conservative)
A call is a verdict write when its text names a polaris word (any word that is or ends in
`ops/polaris`, or `polaris`), `audit`, `--review`, and at least one of `--clean`, `--finding`,
`--fixed`, `--open`, `--withdraw` — each ANYWHERE in the call.
- The card id = the first word matching `[A-Za-z][A-Za-z0-9]*-[0-9]+` after the first `audit` that
  follows a polaris word. Several DIFFERENT such ids anywhere after that `audit`, or none, read as `?`.
- `?` → refused: `⛔ review refused: cannot tell which card this verdict is for — run one audit <ID> --review call by itself`
- With an id, § 12.3's rules 1-4 apply unchanged, with their exact lines.
- Accepted by design: a call that mixes a read (`audit <ID> --review --show`) with a recording-flag
  word elsewhere in the same call (a grep pattern, a commit message) is a verdict write. When the call
  also holds `--show`, every refusal line above gains the tail
  ` — to read, run audit <ID> --review --show by itself`.

## 3. An override (conservative)
A call is refused when its text names polaris anywhere (inside quotes or not) AND it assigns or
unsets any of `CLAUDE_CODE_SESSION_ID`, `CLAUDE_CONFIG_DIR`, `POLARIS_HOME`, `HOME`,
`POLARIS_MARK_FRESH_S` anywhere: `NAME=` or `NAME+=` (any position), `export NAME`, `declare`/
`typeset`/`readonly`/`local NAME`, `env NAME=`, `env -u NAME`, `unset NAME`, `$env:NAME` (case-blind),
`Set-Item`/`New-Item`/`Set-Content`/`si`/`ni`/`sc` on `env:NAME`, `[Environment]::SetEnvironmentVariable`
naming it. Exact line:
`⛔ refused: ops/polaris runs under this session's own id and folders — this call sets CLAUDE_CODE_SESSION_ID, CLAUDE_CONFIG_DIR, POLARIS_HOME, HOME or POLARIS_MARK_FRESH_S; run that part and the polaris part as separate calls`
Accepted by design: `HOME=/tmp/x git status; bash ops/polaris status` is refused.

## 4. Relative writes after `cd` into a protected folder
After a `cd <dir>` in the call, a relative write target is resolved against `<dir>` (the folding of
§ 14: `..` removes a segment). It is refused only when the RESOLVED target is inside a protected
folder. So `cd .polaris/agents && cat T-1.tsv > ../../out.txt` is allowed, and
`cd .polaris/agents && echo x > T-1.tsv` is refused.

## 5. Executable check (golden `review-guard`, extended)
Refused: a line continuation before `--clean` (`bash ops/polaris audit T-1 --review \` newline
`--clean`); `--tree "$(git rev-parse feat/T-1^{tree})"` beside `--clean`; a finding text holding `|`
with `--review` after it; an override before a `bash -c` wrapper (`CLAUDE_CODE_SESSION_ID=x bash -c "bash ops/polaris audit T-1 --review --clean"`);
an override inside a `bash -c` wrapper. Allowed: the two commit-message examples from round 2 of
T-452's review (copy them from its golden). Refused by design, each pinned with its reason in the
.cmd header: a `--show` call that also greps for `--clean`, and `HOME=/tmp/x git status; bash ops/polaris status`.
Allowed: `cd .polaris/agents && cat T-1.tsv > ../../out.txt`.

## 6. How to judge it (for the reviewer)
Detection is conservative on purpose. Refusing a call that holds BOTH things — an `audit --review`
call and a recording-flag word, or an override name and polaris — is by design and is not a finding.
A finding is only: a plain route that gets a verdict, a builder row, a mark or an override through; a
refusal of a call that does not hold both; or a time-out on ordinary input.

## 7. After the review (2026-12-13, the review of a0a5cbb2)
Four decisions, replacing §§ 2-3 where they differ:
1. **The card.** The card id is the word right after each `audit` that follows a polaris word. The call
   reads as `?` only when no such word is a card id or two of them name different cards. Id-shaped words
   anywhere else (a finding's text: `UTF-8`, `SHA-256`, `bash-3`, `T-443`) are never read. The CLI reads
   the card only in that place, so nothing gets past this. The § 2 `?` line is unchanged:
   `⛔ review refused: cannot tell which card this verdict is for — run one audit <ID> --review call by itself`
2. **A bare name.** A name with no `=` counts only as the next word (after any `-flags`) of `export`,
   `declare`, `typeset`, `readonly`, `local`, `unset` or `let`; after `env -u` / `-uNAME` / `--unset=NAME`;
   and as `env:NAME` after `Set-Item`/`New-Item`/`Set-Content`/`si`/`ni`/`sc`. `$env:NAME` counts only
   when `=` or `+=` follows it. Assignment-shaped text (`NAME=`, `NAME+=`, `NAME[k]=`) anywhere beside
   polaris, inside quotes too, stays refused, and so does `SetEnvironmentVariable` beside a name. The § 3
   line is unchanged.
3. **Run-time forms.** A name among the next six words of `read`, `mapfile` or `readarray`, and
   `printf -v NAME` (or `-vNAME`), also count. Known limit: `V=audit; bash ops/polaris $V …` (a verb
   held in a variable) is not read as a verdict write.
4. **Case.** No test relies on `nocasematch` (bash 3.2's `=~` may ignore it). Names, the polaris word,
   `$env:` and the PowerShell words are spelled out in both cases in brackets (`[Hh][Oo][Mm][Ee]`), so
   `Claude_Code_Session_Id=old bash ops/POLARIS …` is refused on every bash.
