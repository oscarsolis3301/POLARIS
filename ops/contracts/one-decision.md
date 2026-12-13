# CONTRACT: one-decision — what the owner decides in a lead chat counts in the chats it leads   (v1 — 2026-12-13)
Owned by the Planner. Builders code against this and never invent beyond it.
Append-only once any dependent task is claimed: breaking changes = new `## v2` section + a migration task.
Plan: `C:\Users\oscar\.claude\plans\user-creation-multi-step-wizar-lovely-nest-of-49530d40-45ec-4f2d-a5ec-34507ef639c9.md`
(owner-approved 2026-12-12, "POLARIS 7.4.0"), part G, wave 5 · `plan: one-decision`. Extends
`approve-once.md` with its amendments (`approve-once-amend-T-434.md`, `-T-435.md`, the § 6 amendment)
and `review-gate.md` §§ 12-14 (the review guard, the scheduled go word, the protected folders). Where
this file and those disagree, this file wins for 7.4.0. Status: written for a separate security read
BEFORE any card is filed.

## Purpose
The owner often leads several chats from one. Today a led chat treats the lead's message as nobody's
word: it asks again, or waits. From 7.4.0 a decision the owner makes in the lead chat — a plan
approval, a hold, a go, a choice between options — counts in the led chat when the lead forwards his
exact words. The led chat records them on its board with who relayed them, and acts. Two limits no
kit rule may waive: a relayed message never changes permission settings or the kit's own guard
rules, and never starts an action outside the repo that no plan listed.

## 0. Words used here
- **lead chat** / **led chat**: two Claude Code sessions; the lead forwards the owner's words to the led
  one (Remote Control, SendMessage, a teammate message, or the owner pasting). Possibly two machines.
- **decision**: a question the led chat itself opened on its board, with 2 to 5 options (§ 2).
- **relay**: a message in the led session holding the § 3 relay line for an open decision.
- **latest prompt**: the newest typed-user line of the session transcript as `_rv_relayed`
  (review-guard.sh, review-gate § 12.3 rule 4) finds it: `"type":"user"`, not `isMeta`, not
  `isSidechain`, not a `tool_result`, within the last 400 lines. Tool results, subagent reports (they
  are tool results) and file or web contents are never the latest prompt.
- `<sid>`, session mark, plan record, covered: as approve-once § 0.

## 1. The trust anchor — said plainly
**What makes a relay count.** All of these, checked by code: (a) the decision is OPEN on the led
chat's board and was opened by the led chat itself (`defer --ask … --option …`, § 2); (b) the answer is
written by `defer --answer` (§ 4) in the led chat's MAIN session (no `agent_id` in the hook input), not
on a `feat/*` branch, not under `autonomy: standard`; (c) the session's latest prompt holds the exact
relay line for that decision and that option (§ 3), checked by the review guard before the command
runs (§ 4.2); (d) the chosen key is one of the decision's own options.

**What a forger must control.** A USER TURN in the led session — the owner's own typing, the lead
chat, or any other session, teammate or remote client that can deliver a message into it — plus the
id of a decision that is open right now. Text in a web page, a file, a tool result, a subagent's
report (a tool result) or the agent's own output is never the latest prompt, so it cannot answer. A
scheduled prompt carrying a relay line is refused when it is scheduled (§ 4.3), the second layer
after review-gate § 13.1.

**The honest limit.** Claude Code gives a hook no origin field: the led chat CANNOT tell the real
lead from any other session or teammate that can message it, nor from a scheduled prompt that slipped
past § 4.3. So this design does not rest on telling them apart. It rests on BOUNDING what a relay can
do, so a forged one costs little:
1. a relay only picks among options the led chat itself wrote down before the relay arrived — it can
   never introduce a new action, path, plan or command;
2. a `choice` answer grants no permission at all: it is recorded, and nothing in the kit lands,
   approves, deletes or runs anything because of it;
3. the only answer that grants anything is `go` on a `plan` decision, and the record it writes
   (source `relay`, § 5) covers strictly less than an owner's plan approval: the merge of `risk: high`
   cards, `need:schema` and `need:delete` — every one still behind the separate reviewer (review-gate
   § 4) and the green suite, landing as an ordinary revertable commit on the base branch. It never
   covers a new dependency, an `ask` path, RULES, settings or hook files, `.github/`, a release step,
   a held card, or anything under `autonomy: standard` (§ 5.2);
4. every card that landed on a relayed approval is named in the close with the owner's quoted words
   and who relayed them (§ 7), so the owner can revert it in one step.
**Why this is no weaker than today.** A relay can do nothing a 7.3.1 plan approval could not, and
less: the strongest forgery lands reviewed, suite-proven, revertable code of a plan the led chat
itself drafted and parked for approval. Today's holes outside any hook (an agent's shell writing the
session mark or the plan record with hooks off; approve-once-amend-T-434 § 8, review-gate § 12.4) are
unchanged and not widened: this card set adds no writer to either, and a relay record is refused by
every check that refuses a relay (§ 5.2) whoever wrote the file.

## 2. The pending decision — a board state (pulse.sh `cmd_defer`)
### 2.1 File and format
Path `ops/board/decisions/D-<n>.tsv` on the board ref, one file per decision, committed by the
command that writes it. `<n>` = 1 + the highest `D-<n>` in that folder (1 when empty), under the
board mutex. TAB-separated, LF, append-only:
```
open<TAB><epoch><TAB><kind><TAB><slug or -><TAB><sid or -><TAB><YYYY-MM-DD><TAB><question>
option<TAB><key><TAB><text>
answer<TAB><epoch><TAB><key><TAB><via><TAB><sid or -><TAB><YYYY-MM-DD><TAB><words>
```
- `open`: exactly one, line 1. `<kind>` is `choice` or `plan`. `<slug>` is `[A-Za-z0-9._-]+` for
  `plan` (required) and `choice` (optional, `-` when none).
- `option`: 2 to 5 rows, lines 2+, before any `answer`. `<key>` matches `[a-z0-9][a-z0-9-]{0,23}`,
  unique in the file; `<text>` 1 to 120 characters. A `plan` decision has exactly the two options
  `go` (`approve plan <slug>`) and `hold` (`hold plan <slug>: its cards wait and the close lists them`).
- `answer`: at most one; its presence CLOSES the decision. `<via>` = who relayed, `<words>` = the
  owner's exact words, both 1 to 300 characters after TAB/CR/LF are turned into one space each.
- A file whose line 1 is not a well-formed `open` row, or with fewer than 2 or more than 5 options,
  is no decision (fail closed: not open, not answerable, listed by `drift` as an advisory).
- In this repo `ops/RULES.tsv` gains one `path` row for `ops/board/decisions/` (who: the Planner for
  plan one-decision; why: only `defer` writes decisions). Installed repos: same trust as the board
  text around it (approve-once § 1), no weaker.

### 2.2 Opening one — new flags on `defer` (pre-approved verb)
- `defer --ask -m "<question>" --option <key>=<text> --option <key>=<text> [--option …] [--plan <slug>]`
  → kind `choice`. Output, exact:
  `asked: D-<n> <question> — options: <key1>, <key2>[, …]; the lead relays the owner's answer, finish lists it until then`
- `defer --ask --plan <slug> -m "<question>"` with NO `--option` → kind `plan`, options `go`/`hold`.
  Output as above with `options: go, hold`.
- `defer --ask -m "<question>"` alone keeps today's behaviour byte for byte (`.polaris/run/deferred.tsv`,
  `asked: <question> — finish lists it`).
- Usage errors (rc 1, nothing written), exact:
  `usage: polaris defer --ask -m "the question" [--option <key>=<text> (2 to 5)] [--plan <slug>]`
  for: one `--option` only · more than 5 · a bad or repeated key · empty or over-long text · a bad slug ·
  `--option` together with `--` and a command.
- Refused on `feat/*`: `⛔ decision refused on <br> — a builder never opens a decision; hand back instead`.
- Opening is allowed under every presence and every autonomy (it only records a question).

## 3. The relay line — what the lead sends (LEAD.md's ready-made text)
One line, anywhere in the message, matched case-sensitively on the led side, ERE:
`^POLARIS decision D-<n>( for plan <slug>)?: <key>$` — e.g. `POLARIS decision D-3 for plan billing-v2: go`.
Followed (recommended, not matched) by `owner's words: <exact words>` and `relayed by: <lead chat name>`.
The led chat's agent copies those two values into `--words` and `--via`.

## 4. Answering — `defer --answer` (pre-approved verb, new flag)
### 4.1 The command (pulse.sh)
`defer --answer D-<n> <key> --words "<the owner's exact words>" --via "<who relayed>"`
Checks in order; the first failure prints its line, rc 1, nothing written:
1. on `feat/*`: `⛔ answer refused on <br> — a builder never answers a decision`
2. `autonomy: standard`: `⛔ answer refused: autonomy: standard — a relayed decision is not taken; the owner answers in this chat`
3. no `--words` or no `--via`: `⛔ answer refused: --words and --via are required — the owner's exact words and who relayed them`
4. not open (missing, malformed, already answered): `⛔ answer refused: D-<n> is not an open decision`
5. key not an option: `⛔ answer refused: <key> is not an option of D-<n> (options: <key1>, <key2>[, …])`
Then, under the board mutex, ONE board commit `chore(board): answer D-<n>`, evt `answer D-<n>`:
the `answer` row, plus the § 5 effect. Output, exact, one line:
- `choice`: `answered: D-<n> = <key> — "<words>", relayed by <via>; recorded — act on option <key>`
- `plan`, `go`, no record yet: `answered: D-<n> = go — "<words>", relayed by <via>; plan <slug> approved by relay (merge, schema, delete; never a new dependency, a protected path or a release step)`
- `plan`, `go`, a record already exists: `answered: D-<n> = go — "<words>", relayed by <via>; plan <slug> already has an approval on record — nothing more is recorded`
- `plan`, `hold`: `answered: D-<n> = hold — "<words>", relayed by <via>; plan <slug> held — its cards wait, the close lists them`
`approve` stays OUT of `_NARROW_VERBS`; `defer` is already in it. No new top-level verb.

### 4.2 The hook check — why an agent cannot answer for itself (review-guard.sh, `_rv_answer`)
PreToolUse of a Bash or PowerShell call running `ops/polaris defer` (either spelling) with
`--answer`: the guard reads `D-<n>` and `<key>` from the command (an unparsable `--answer` call is
denied: rule 3). In order, the first match denies (permission decision reason and stderr, exact):
1. a subagent or teammate caller (`agent_id` present):
   `⛔ answer refused: a decision is answered only in the main session, from the lead's relayed message`
2. the transcript cannot be read, or holds no latest prompt:
   `⛔ answer refused: no message in this session's recent transcript — only the lead's relayed message answers a decision`
3. the latest prompt holds no line `POLARIS decision D-<n>` + optional ` for plan <slug>` + `: <key>`
   exactly (the § 3 ERE, `<n>` and `<key>` taken from the command):
   `⛔ answer refused: the latest message holds no "POLARIS decision D-<n>: <key>" line — only the lead's relayed message answers a decision`
The prompt may be typed or relayed (starting with `<` is allowed HERE, unlike § 12.3 rule 4 — a relay
arrives wrapped). An agent alone cannot pass rule 3: its own tool calls and outputs never become the
latest prompt; it would need a user turn (§ 1). Prefilter unchanged: a command without `polaris` returns
at once (golden hook-budget). Same placement as review-gate § 12.1 (checkout-guard's `_cg_hook`, both
install kinds, no settings change).

### 4.3 A scheduled relay line is refused (review-guard.sh `_rv_sched`, extends review-gate § 13.1)
The same scheduling-tool test as § 13.1; a `prompt`, `message` or `text` field that contains
`POLARIS decision D-` anywhere is denied, exact:
`⛔ refused: a scheduled prompt may not carry a decision answer ("POLARIS decision …") — the lead relays it`
§ 13.1's go-word refusal is unchanged.

## 5. What a relayed approval records and covers
### 5.1 The record (approve-once § 1, new source `relay`)
`plan` + `go` + no record for `<slug>` → the plan record is created with
`approved<TAB><epoch now><TAB>relay<TAB><sid or -><TAB><who><TAB><date><TAB>relayed by <via> (D-<n>): <words>`
then a `session` row for a valid `<sid>`, then a `card` row for every card of `<slug>` on the board now.
Cards filed later in that session get `card` rows by approve-once § 2.1 step 4 (a valid record that
lists the session), unchanged. A relay NEVER extends a record of another source (no `session` or
`card` row added to it) and never approves a release step. Every reader that validates line 1
(`ownership.sh`, `presence.sh`, `pulse.sh` `_pf_in_record`, `qa.sh`) accepts `relay` as a fourth
source; nothing else in their checks changes.

### 5.2 `plan_covers` and `ask_approval_covers` with a `relay` record (ownership.sh)
On top of approve-once § 3 and amend-T-435 (held cards never reach the record; standard first), a
card covered ONLY through a `relay` record is refused, first match, one reason line:
- `needs:` lists `dependency`: `needs: dependency and a relayed approval never covers need:dependency`
- a `files_owned` entry is a protected path — it contains the segment `.claude/`, `.github/`,
  `ops/hooks/` or `ops/lib/`, or is or ends with `ops/RULES.tsv`, `ops/CONVENTIONS.md`, `settings.json`
  or `settings.local.json` (case-blind, `\` read as `/`):
  `<path> is a settings, hook or guard-rule path and a relayed approval never covers it`
- `ask_approval_covers` never accepts through a `relay` record (an `ask` path needs a stamped entry
  or a non-relay record).
`merge` and `need:schema` / `need:delete` are covered as by any record. A stamped `approved:` entry
covers as today, whatever the record says.

### 5.3 Hold
`plan` + `hold` writes no record. If a record exists, nothing changes. The plan's uncovered cards are
set aside as for any uncovered card (approve-once § 4/§ 6); `finish` names them (§ 7).

## 6. While a decision is open — pulse and next
- `pulse` (pulse.sh): when at least one decision is open AND pulse would otherwise print `parked`
  (`_pulse_gated`) or an idle `ok` (next says wait/stop), it prints `ok` and ONE note, exact:
  `decision D-<n> is open: <question> — the lead relays the owner's answer; nothing to do until then`
  (the oldest open one; `+ <m> more open` appended when more), skips `_pulse_quiet`, and fires no
  `notify-gate parked`. With work left (`act …`) pulse is unchanged.
- `next` (handover.sh): line 1 unchanged; after it, one line per open decision, exact:
  `   decision open: D-<n> — <question> (options: <key1>, <key2>[, …])`
  The Stop hook reads only its existing prefixes, so this line changes no hook verdict.
- `finish` (qa.sh, § 7) lists open decisions; an open decision never blocks finish's exit by itself
  beyond today's needs-you rules.

## 7. The close (qa.sh)
- Each open decision, exact:
  `⛔ needs you: decision D-<n> — <question> — answer in the lead chat: POLARIS decision D-<n>[ for plan <slug>]: <key1>|<key2>[|…]`
- Each card that landed in this run while covered only through a `relay` record, under one heading
  line `landed on a relayed decision:`, one line each, exact:
  `- <ID> — plan <slug>, D-<n>, relayed by <via>: "<words>" — undo: git revert <landed sha>`
  (this run's records only, as review-gate § 13.2).

## 8. The away guard never picks an assumed option for a risk question
**Risk question** = the question text (AskUserQuestion's `question` fields; or the Stop hook's closing
question as approve-once § 6 amendment extracts it) matches, case-insensitive, ERE:
`(^|[^a-z])(merge|approv|schema|migrat|delet|drop table|dependenc|secret|password|token|credential|production|prod|deploy|publish|release|force.push|payment|billing|money|permission|account|sign.?in|login|auth)`
- presence-guard.sh, § 3 (AskUserQuestion while away): a risk question is denied with this reason
  instead of `PG_SAY`, exact:
  `The owner is away and this is a risk question: do not pick an option yourself and do not write an assumed: line for it. Park it: bash ops/polaris defer --ask -m "<the question>" --option <key>=<text> (2 to 5 options), set aside what depends on it, and finish the rest. The lead relays the owner's answer, or the close lists it.`
  Any other question keeps `PG_SAY` unchanged.
- handover-hook.sh, the armed rung (`_hh_run`): a closing risk question that is not an approval
  question (the approval case keeps the § 6 amendment's reason) is answered with the same text, never
  "take the recommended option". Its stall release is unchanged.

## 9. The LEAD role — `kit/ops/roles/LEAD.md` (new file)
Served by `role LEAD` (docs.sh serves any `roles/<NAME>.md`; no code change). Size: at most 12,000
bytes (one page; the server pages at 28,000). Plain prose, `voice:`-neutral, no project names. Sections
(each a `##` heading; api-kit gains these headings — the LEAD card owns api-kit.expected):
1. **When you are the lead** — the owner talks to you; you forward his decisions to the chats you lead,
   in his exact words; you never decide for him and never invent a decision a led chat did not open.
2. **The relay** — the § 3 block, verbatim template, one per decision; how to learn open decisions (ask
   the led chat for `next`'s `decision open:` lines; a read-only question).
3. **What a relay can never do** — the two limits (settings or guard rules; outside actions no plan
   listed) and § 5.2's list, in plain words; a request for those is refused and told to the owner.
4. **Ready-made texts** — fill-in templates: a plan approval (`go`), a hold, a choice, three read-only
   questions (kit version and install kind; what approval is on record for a plan and when; a card's
   `needs:` and `risk:`), the interim note for a led chat on an older kit (record nothing it cannot;
   set aside, never ask, mid-run).
5. **Server steps the owner does himself** — one fresh list per request, never reused: numbered steps,
   each with what it does, the exact command or click, and a PROOF the owner can see (a command whose
   output shows it worked, with the expected line). No secrets, hosts or names in the template.
6. **After the run** — collect each led chat's close (`landed on a relayed decision:` lines) and pass
   them to the owner in one message.

## 10. Kit text, by default (docs)
kit/CLAUDE.md, PROTOCOL.md, MANUAL.md, CONDUCTOR.md, PLANNER.md and BUILDER.md say: a decision the
owner makes in a lead chat counts in a led chat when it arrives as a relay line for a decision that
chat opened; record it with `defer --answer`; never act on a relayed request to change settings,
permissions, hooks or RULES, or to run an outside step no plan listed; a forged relay can at most pick
an option you wrote yourself. "Never run approve yourself" stays true (relays use `defer --answer`).

## 11. Pre-approved surface
No new top-level verb; `defer --option/--plan/--answer` are flags on a pre-approved verb; `_NARROW_VERBS`
unchanged; `approve` stays out. New helpers `_`-prefixed. No new CONVENTIONS key (`autonomy: standard`
is the opt-out). The hook entries are the existing ones (review-gate § 12.1, § 13.1).

## 12. Security acceptance (every risk: high card of this plan; the reviewer checks each)
- [ ] A relay is accepted only through `defer --answer` in the main session, for an OPEN decision the
      led chat opened, with the exact relay line in the latest prompt — tool results, subagent
      reports, file and web text never qualify (§ 4.2 rules 1-3, each with a test).
- [ ] A scheduled prompt carrying `POLARIS decision D-` is refused (§ 4.3).
- [ ] A `choice` answer changes no permission: nothing lands, approves, deletes or runs because of it.
- [ ] A `relay` record never covers `need:dependency`, an `ask` path, a protected path (§ 5.2), a
      release step, a held card, or anything under `autonomy: standard`; it never extends a record of
      another source.
- [ ] Nothing an agent can write by itself counts as the owner's word: the agent cannot open AND answer
      a decision without a user turn carrying the relay line (§ 1); `defer --answer` on `feat/*` and
      from a subagent is refused.
- [ ] A relayed message never changes settings, permission lists, hooks or RULES (no code path writes
      them; docs say refuse), and never starts a step outside the repo no plan listed.
- [ ] Every card landed on a relay is named in the close with words, relayer and an undo command.

## Executable checks (one new golden per card; each card's `verify:` names its own)
- `decision-open` (pulse card): open choice/plan decisions, every usage error, ids increment, plain
  `--ask` byte-unchanged, feat/* refused.
- `decision-answer` (pulse card or its own): every § 4.1 refusal and output line; the relay record
  rows; a second `go` on an existing record records nothing more; `hold` writes no record.
- `relay-covers` (ownership card): relay-only card with `needs: [schema]` → rc 0; `dependency` → rc 1
  with the line; a protected path → rc 1; `ask` path not accepted; held card not covered; standard rc 1.
- `relay-guard` (review-guard card): § 4.2 rules 1-3 and § 4.3, both install paths.
- `away-risk` (presence-hook card) and `stop-risk` (Stop-hook card): § 8, risk vs ordinary question.
- `decision-pulse` (pulse/next card), `decision-close` (finish card), `lead-role` (LEAD card: size ≤
  12,000 bytes, the six headings, no project names).
