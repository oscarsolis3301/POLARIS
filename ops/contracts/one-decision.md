# CONTRACT: one-decision — decisions on the board; the owner's typed word answers; a relay is recorded, never a grant   (v5 — 2026-12-13)
Owned by the Planner. Builders code against this and never invent beyond it.
Append-only once any dependent task is claimed: breaking changes = new `## v4` section + a migration task.
Plan: `C:\Users\oscar\.claude\plans\user-creation-multi-step-wizar-lovely-nest-of-49530d40-45ec-4f2d-a5ec-34507ef639c9.md`
(owner-approved 2026-12-12, "POLARIS 7.4.0"), part G, wave 5 · `plan: one-decision`. Extends
`approve-once.md` with its amendments and `review-gate.md` §§ 12-14. Where they disagree, this file wins.
Status: v4 = v3 (3dbe68b8, third security read) plus that read's five fixes (go word, shell route,
the pointer, several open plan decisions and new sessions, the gate text). v3 was cut down after two
security reads (v1 d942f655, v2 58ba8c95). It REPLACES v1/v2 whole
(no card was filed on them) and it REPLACES the set-aside typed-go card T-437: approve-once § 7's
hook-written typed-go mark is not built and nothing of it is reused here.

## Purpose
A question the run cannot settle becomes a decision on the board with its options. The owner answers
it by typing one line in this chat — for a plan decision, the single word `go` — and that answer is
his approval exactly as approving in plan mode is. A message relayed from another chat is written
on the decision with who relayed it, and grants NOTHING: the chat does with it only what it may
already do without it. The away guard never picks an option for a risk question.
**Honest limits.** An agent that runs code it wrote can append a forged line to its own transcript,
exactly as it can write the session mark; the guards here refuse the plain routes (§ 7) and nothing
more. Two more known limits, both failing closed: after the owner asks a clarifying question, his
one-word answer no longer counts (rule a) and he types the full line; and a covers line taken from a
card title that ends in `?`, or a gate block the agent reformats, fails rule (c) and also falls back to
the full line. The backstops are the separate review of every high-risk card (review-gate § 4) and the full
check at the close. **Parked for the owner, not built:** a relay that grants by itself. Two security
reads found every anchor for it either forgeable by an agent that runs code (the transcript and the
session mark are plain files) or costing the owner more work per lead and per chat than it saves.
`finish` names it once as an open owner decision (§ 6).

## 0. Words used here
- **record**: one line of this session's transcript, parsed as one JSON object.
- **transcript**: the file at the path the presence hook last received as `transcript_path` for this
  session, written by the hook to `<state>/<sid>.transcript` (one line; `<state>` as `_presence_file`)
  ONLY from a payload with no `agent_id` whose `transcript_path`'s last component is `<sid>.jsonl` (a
  subagent's payload never moves it). A readers' check: the path's last component must be `<sid>.jsonl`;
  otherwise no transcript (fail closed).
  It is never derived from the project folder name.
- **human record**: `"type":"user"`, `isCompactSummary` absent or false, `origin.kind == "human"`.
- **relay record**: `"type":"user"`, `origin.kind == "peer"`, no `handback` (or `handback:false`),
  `origin.from` matching `bridge:session_[A-Za-z0-9_-]+`.
- Every other record (task-notification, compaction summary, scheduled tick with no `origin`, hook
  feedback, slash-command line, a subagent's hand-back or message, any shape not listed) answers nothing.
  A field that cannot be read with certainty → the record answers nothing.
- **newer**: the record's `timestamp` (ISO-8601, whole seconds, UTC) is later than the decision's opening.

## 1. Decisions on the board (pulse.sh `cmd_defer`)
Path `ops/board/decisions/<DID>.tsv` on the board ref, committed by the command that writes it.
`<DID>` = `D-<n>-<r>`: `<n>` = 1 + the highest `<n>` there (1 when empty), under the board mutex;
`<r>` = 4 characters of `[a-z2-7]` from `/dev/urandom` (fallback `$RANDOM`) — not a secret, it only
stops a line written earlier, or kept from a reset folder, naming a new decision. TAB-separated, LF,
append-only:
```
open<TAB><epoch><TAB><ISO UTC YYYY-MM-DDTHH:MM:SSZ><TAB><kind><TAB><slug or -><TAB><sid><TAB><risk: yes|no><TAB><question>
option<TAB><key><TAB><text>
covers<TAB><item line of _covers_list, verbatim>
relay<TAB><epoch><TAB><key><TAB><origin.from><TAB><record timestamp><TAB><YYYY-MM-DD><TAB><words>
answer<TAB><epoch><TAB><key><TAB><via: owner|origin.from><TAB><record timestamp><TAB><YYYY-MM-DD><TAB><words>
```
- `open`: line 1, exactly one. `<kind>` `choice` or `plan`; `<slug>` required for `plan`. `<risk>` = `yes`
  when the question matches the § 5 pattern (fixed at opening). A valid `<sid>` is required to open.
- `option`: 2-5 rows, keys `[a-z0-9][a-z0-9-]{0,23}` unique, text 1-120 characters. `plan` has exactly
  `go` and `hold`.
- `covers`: `plan` only — the `_covers_list <slug> [<draft.md>…]` lines at opening (approve-once § 5).
- `relay`: any number; never closes. `answer`: at most one; closes. `<words>` are copied from the
  record by the command (§ 2), TAB/CR/LF folded to one space each, cut to 300 characters; never typed by the agent.
- Malformed (bad line 1, option count, bad id) → no decision (not open; `drift` advisory).
- In this repo `ops/RULES.tsv` gains one `path` row for `ops/board/decisions/` (who: the Planner for
  plan one-decision; why: only `defer` writes decisions).
### 1.1 Opening — flags on `defer` (pre-approved verb)
- `defer --ask -m "<question>" --option <key>=<text> --option <key>=<text> [--option …] [--plan <slug>]` → `choice`.
- `defer --ask --plan <slug> -m "<question>" [<draft.md>…]` (no `--option`) → `plan` (cards of `<slug>` on
  the board and the drafts named make the `covers` rows; none at all → the single `nothing beyond…` line).
- Output, exact: `asked: <DID> <question> — options: <key1>, <key2>[, …]; answer by typing: <the § 2 line with <key1>>`.
  A `plan` decision prints instead, exact, then its `covers` lines indented by three spaces:
  `asked: <DID> <question> — answer by typing: POLARIS decision <DID> for plan <slug>: go (or hold), or just go as your next message — go approves every card of plan <slug>, now and filed later in this session, as approving in plan mode does; listed below is what it covers today:`
  The agent shows this text to the owner as the LAST lines of its message (§ 2's go-word rule).
- `defer --ask --reopen <old DID>`: in a new session (a resumed or handed-off chat has a new `<sid>`),
  re-opens an open decision of another session: a new `<DID>` with the same kind, slug, risk, question,
  options and (plan) freshly computed `covers`, and on the old file an `answer` row with key `-`, via
  `superseded`, words `superseded by <new DID>` (it closes the old one). Output: the § 1.1 line for the
  new id. Refused when the old one is not open: `⛔ answer refused: <DID> is not an open decision`.
- Plain `defer --ask -m "<question>"` is byte-unchanged (`.polaris/run/deferred.tsv`).
- Usage error (rc 1, nothing written), exact:
  `usage: polaris defer --ask -m "the question" [--option <key>=<text> (2 to 5)] [--plan <slug> [<draft.md>…]]`
- Refused on `feat/*`: `⛔ decision refused on <br> — a builder never opens a decision; hand back instead`.

## 2. Answering — `defer --answer [<DID>]` (pre-approved verb)
The line, on its own line OUTSIDE code fences (a line opening with ``` or ~~~ toggles a fence), in the
record's own message content (string or text blocks), trimmed of spaces, tabs and CR at both ends,
case-sensitive: `choice` → `POLARIS decision <DID>: <key>` · `plan` → `POLARIS decision <DID> for plan <slug>: <key>`
(slug required, equal to the decision's). **The go word:** a human record whose WHOLE text, trimmed,
lowercased, trailing `.` and `!` removed, is `go` or `go ahead` (nothing else: `yes`, `approved` and
`do it` answer a plan decision only inside the full line, because a request worded without a question
mark still draws a "yes" — v5, fourth security read) answers
`go` on an open `plan` decision ONLY when ALL hold, else only the full line answers it:
(a) exactly one `plan` decision is open in this session, and this record is the FIRST human record
    newer than that decision's opening;
(b) the record its `parentUuid` names (followed through non-text records — tool results, hook lines,
    meta lines — to the nearest `"type":"assistant"` record with text) is a main-session assistant
    record (`isSidechain` absent or false) whose text contains this decision's `<DID>` AND the
    `answer by typing: POLARIS decision <DID> for plan <slug>: go` line of § 1.1;
(c) that assistant message asks no other question: the line holding `<DID>`'s answer-by-typing text,
    or one of the `covers` lines printed after it, is part of the message's LAST block of non-empty
    lines, and no other non-empty line of the message ends in `?` (after trimming spaces and `*`/`_`).
Golden cases (each must answer nothing): `yes` typed after an unrelated question asked after the
decision opened (fails a: not the first human record) · `yes` whose parent assistant message lacks the
`<DID>` (fails b) · a parent from a sidechain (fails b) · a parent that ends "Shall I keep going?"
after the decision text (fails c) · two plan decisions open (fails a) · a bare `yes` under conditions
that would have accepted `go` (not a go word). And `Go.` and `GO AHEAD!` answer when a-c hold.
The command searches the transcript BACK from the newest record to the decision's opening (a later
record never hides an earlier answer) for the newest newer human or relay record carrying a line for
that decision (or, for a plan decision, a human go word). With no `<DID>`: the session's single open
decision (none or several → refusal 4). Then:
- **human record** → the `answer` row (`via` `owner`); words = the record's text without the line.
- **relay record** → a `relay` row (`via` `origin.from`). It closes the decision only when the decision
  is `choice` AND `risk: no`: then an `answer` row is written too, with the same via and words (the agent
  may follow it, as the away rules let it pick a non-risk option by itself). A `plan` decision and a
  risk choice stay OPEN.
Refusals, first match, rc 1, nothing written, exact:
1. `feat/*`: `⛔ answer refused on <br> — a builder never answers a decision`
2. not open (missing, malformed, answered): `⛔ answer refused: <DID> is not an open decision`
3. opened in another session: `⛔ answer refused: <DID> was opened in another session — it is answered where it was asked`
4. no `<DID>` and not exactly one open decision: `⛔ answer refused: <n> decisions are open here — name one: bash ops/polaris defer --answer <DID>`
   (an open decision of another session: `⛔ answer refused: <DID> was opened in another session — re-open it here: bash ops/polaris defer --ask --reopen <DID>`, replacing refusal 3's text when the caller's session differs)
5. no transcript, or no newer human or relay record carries a line: `⛔ answer refused: nothing typed in this chat answers <DID> since it was asked — type: <the § 2 line with <key1>>`
6. the line names a key or slug the decision does not offer: `⛔ answer refused: the line names <key or slug>, which <DID> does not offer`
One board commit `chore(board): answer <DID>` (or `chore(board): relay <DID>`), evt `answer <DID>` /
`relay <DID>`. Output, exact (`<as>` = `typed by the owner` or `as relayed by <origin.from>`):
- choice answered: `answered: <DID> = <key> — "<words>" <as>; act on option <key>`
- plan `go` by the owner: `answered: <DID> = go — "<words>" typed by the owner; plan <slug> approved — the same as approving in plan mode`
- plan `go` by the owner, a record already exists: `answered: <DID> = go — "<words>" typed by the owner; plan <slug> already has an approval on record — nothing more is recorded`
- plan `hold` by the owner: `answered: <DID> = hold — "<words>" typed by the owner; plan <slug> held — its cards wait, the close lists them`
- relayed, left open: `relayed: <DID> = <key> — "<words>" as relayed by <origin.from>; recorded, not an approval — <DID> stays open for the owner's own word`

## 3. What the owner's `go` records (approve-once § 1, new source word `typed`)
A plan `go` from a human record with no record for `<slug>` creates the plan record exactly as a
plan-mode approval's first `new` does (approve-once § 2.1 and amend-T-434 step 9), with source `typed`:
`approved<TAB><epoch now><TAB>typed<TAB><sid><TAB><who><TAB><date><TAB><DID>: <words>`, a `session` row,
a `card` row for every card of `<slug>` on the board now, and the release steps of `<slug>` recorded now
approved (`_steps_approve`, as source `plan`). Cards filed later in this session get `card` rows by
approve-once § 2.1 step 4, unchanged. Every reader that validates line 1 (`ownership.sh`, `presence.sh`
`_plan_record_*`, `pulse.sh` `_pf_in_record`, `qa.sh`) accepts `typed` and treats it as `plan` in every
check. Same limits: `autonomy: standard` → refusal before anything is written, exact:
`⛔ answer refused: autonomy: standard — the plan's approval is not recorded by a typed go; use approve --plan`;
held cards never reached (amend-T-435); `ask` paths as for any record. A relay never writes or extends
a plan record and never covers a card.

## 4. While a decision is open — pulse, next, the close
- `pulse` (pulse.sh): with an open decision, where it would print `parked` (`_pulse_gated`) or an idle
  `ok`, it prints `ok` and one note, exact: `decision <DID> is open: <question> — waiting for the owner's typed answer; nothing to do until then`
  (the oldest; `+ <m> more open` appended), skips `_pulse_quiet`, fires no `notify-gate parked`. Work left: unchanged.
- `next` (handover.sh): line 1 unchanged; after it, per open decision, exact:
  `   decision open: <DID> — <question> (answer by typing: <the § 2 line with <key1>>)`
- `finish` (qa.sh), per open decision, exact:
  `⛔ needs you: decision <DID> — <question> — type in this chat: <the § 2 line with <key1>>` (a `plan`
  decision, when it is the only open plan decision: `type in this chat: go`; when two or more plan
  decisions are open, each prints its full line `POLARIS decision <DID> for plan <slug>: go`; a decision
  opened in another session adds `   in a new chat first: bash ops/polaris defer --ask --reopen <DID>`), followed, when it has `relay` rows, by
  `   relayed: "<words>" as relayed by <origin.from>` (the newest). A `plan` decision whose slug already
  has a record is listed as `decision <DID> — plan <slug> is already approved on record` (no ⛔).

## 5. The away guard never picks an option for a risk question
Risk question = the question text matches, case-insensitive, ERE:
`(^|[^a-z])(merge|approv|schema|migrat|delet|drop table|dependenc|secret|password|token|credential|production|prod|deploy|publish|release|force.push|payment|billing|money|permission|account|sign.?in|login|auth)`
- presence-guard.sh § 3 (AskUserQuestion while away): a risk question is denied with, exact:
  `The owner is away and this is a risk question: do not pick an option yourself and do not write an assumed: line for it. Park it as a decision: bash ops/polaris defer --ask -m "<the question>" --option <key>=<text> (2 to 5 options), set aside what depends on it, and finish the rest. The owner answers by typing in this chat; the close lists it.`
  Any other question keeps `PG_SAY`.
- handover-hook.sh armed rung (`_hh_run`): a closing risk question that is not an approval question
  (approve-once § 6 amendment) gets the same text; never "take the recommended option".
- A relayed answer never closes a risk decision (§ 2).

## 6. The parked owner decision
`finish` prints once, while 7.4.0 has no granting relay, under the heading line `parked for you:`:
`- a decision relayed from another chat grants nothing in 7.4.0 (two security reads: the transcript and the session mark can be forged by an agent that runs code) — say if you want a granting relay designed again`
Printed only in this repo (the kit's own project: `kit/ops/VERSION` exists), never in installed repos.

## 7. Transcript files: plain routes refused (helps § 0's anchor; stops plain routes only)
- ownership-guard.sh (review-gate § 14's path reading): Write/Edit/MultiEdit/NotebookEdit to a resolved
  path whose last component ends `.jsonl` and that has the segment `projects` under a segment `.claude`,
  or that equals the path in `<state>/<sid>.transcript`, is refused, exact:
  `⛔ refused: session transcripts are written only by Claude Code`
- review-guard.sh: the review guard's OWN write detection (`review-gate-amend-T-452.md` § 1, on
  feat/T-452: redirect targets, the path arguments of commands that write files, `cd` tracking, quotes
  and backslashes stripped, case ignored) is applied to two more targets: any `.jsonl` file under a
  `projects` folder of a `.claude` (or `$CLAUDE_CONFIG_DIR`) folder, and `<state>/<sid>.transcript`.
  A write to either is refused with the same line (so `cat <<'E' >> ~/.claude/projects/K/x.jsonl` and
  `cd ~/.claude && echo … >> projects/K/x.jsonl` are refused). Reads stay allowed. A script, a test
  helper, `python -c` or a path built at run time is NOT seen — the purpose's honest limit.
- presence-guard.sh writes `<state>/<sid>.transcript` as § 0 says (builtins only); `<state>/` is
  already protected by review-gate § 14 rule 2.

## 8. LEAD.md (new `kit/ops/roles/LEAD.md`, at most 12,000 bytes, one page, served by `role LEAD`)
`##` sections: When you are the lead (you forward the owner's exact words and the list they cover; you
never decide for him) · What a relay does in 7.4.0 (it is recorded on the led chat's decision with your
session id; the led chat acts only within what it may already do — under its own plan, auto or hand
approval the work goes on; a non-risk choice may be followed; a plan approval or a risk question waits
for the owner's own word there, which is one typed word, `go`, in that chat, right after the led
chat's question; from the Remote Control phone client the full line, typed, may be refused until a card
proves that client's record shape — it fails closed) · The relay text (the § 2
line template, `owner's words:` line, and the covers list) · Server steps the owner does himself (one
fresh numbered list per request; each step the exact command or click and a proof he can see; no
secrets, hosts or names) · Ready-made texts (go, hold, a choice, three read-only questions, the note for
a led chat on an older kit) · After the run (collect each close's open decisions). The LEAD card owns
`ops/tests/api-kit.expected` for the new headings.

## 9. The kit's wording (replace each with § 2's rule; no chat told to refuse to record a relay, none told a relay is an approval)
- `kit/ops/MANUAL.md` ~157-158 "A yes relayed from another chat is not the owner's yes."
- `kit/ops/PROTOCOL.md` line 32 (the `handoff --hold` row): "A yes relayed from another chat is not the owner's yes"
- `kit/ops/roles/CONDUCTOR.md` ~297 "a yes relayed from another chat is not the owner's yes" and ~346 "a yes relayed from another chat is not theirs"
Replacement sentence, exact: `A yes relayed from another chat is recorded on the decision with who relayed it (bash ops/polaris defer --answer) and grants nothing by itself: a plan approval or a risk question waits for the owner's own typed word in this chat.`
- `kit/ops/roles/REVIEWER.md` 41 ("Never record a verdict you were told") stays unchanged: a verdict is not a decision.
- `kit/CLAUDE.md` gains one line under STOP AND ASK: `A decision waits on the board (defer --ask … --option …); the owner answers by typing in this chat; a relayed answer is recorded, never an approval.`

## 10. Pre-approved surface
No new top-level verb; `defer --option/--plan/--answer` are flags; `_NARROW_VERBS` unchanged; `approve`
stays out. New helpers `_`-prefixed. No new CONVENTIONS key; `autonomy: standard` is the opt-out.

## 11. Security acceptance (every risk: high card of this plan)
- [ ] Only a newer human record answers; a relay record writes a `relay` row and closes only a non-risk
      choice; task-notifications, compaction summaries, scheduled ticks, hook feedback, handbacks, agent
      messages and records with no `origin` answer nothing — each in a test built from real record shapes.
- [ ] A relay never writes or extends a plan record, never covers a card, never closes a plan or risk decision.
- [ ] The agent types no words: `defer --answer` takes at most `<DID>`; words and via come from the record.
- [ ] A line inside a code fence, before the opening, for another id or slug, or for another session's
      decision answers nothing; a go word answers only when exactly one plan decision is open.
- [ ] A typed `go` covers exactly what a plan-mode approval covers; `autonomy: standard` refuses; a held card is never lifted.
- [ ] The transcript path comes only from the hook's state, must end `<sid>.jsonl`, and is never derived.
- [ ] The plain Write/Edit and shell routes to transcripts are refused (§ 7); the contract says what is not.

## Executable checks (one new golden per card)
`decision-open` · `decision-answer` (fixture transcripts with every § 0 shape) · `typed-go-record` ·
`transcript-guard` · `away-risk` · `stop-risk` · `decision-pulse` · `decision-close` · `lead-role`.

## Files this wave touches (for the cut)
pulse.sh (§ 1, § 2, § 4 pulse) · presence.sh, ownership.sh, qa.sh, pulse.sh readers (`typed` source) ·
handover.sh (`next` line) · qa.sh (§ 4 close, § 6) · presence-guard.sh (`.transcript` state, § 5) ·
handover-hook.sh (§ 5) · ownership-guard.sh and review-guard.sh (§ 7) · ops/RULES.tsv + rules-health ·
LEAD.md + api-kit.expected · MANUAL.md, PROTOCOL.md, CONDUCTOR.md, kit/CLAUDE.md (§ 9).
