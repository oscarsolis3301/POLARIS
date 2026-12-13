# CONTRACT: one-decision — what the owner decides in a lead chat counts in the chats it leads   (v2 — 2026-12-13)
Owned by the Planner. Builders code against this and never invent beyond it.
Append-only once any dependent task is claimed: breaking changes = new `## v3` section + a migration task.
Plan: `C:\Users\oscar\.claude\plans\user-creation-multi-step-wizar-lovely-nest-of-49530d40-45ec-4f2d-a5ec-34507ef639c9.md`
(owner-approved 2026-12-12, "POLARIS 7.4.0"), part G, wave 5 · `plan: one-decision`. Extends
`approve-once.md` with its amendments (`approve-once-amend-T-434.md`, `-T-435.md`, the § 6 amendment)
and `review-gate.md` §§ 12-14. Where this file and those disagree, this file wins for 7.4.0.
Status: v2, rewritten after the security read of v1 (d942f655: 1 Critical, 3 High, 3 Medium, 1 Low);
re-read by the same reader BEFORE any card is filed. v1 is replaced whole (no card was filed on it).

## Purpose
The owner often leads several chats from one. Today a led chat treats the lead's message as
information, never as his word: it asks again, or waits. From 7.4.0 a decision the owner makes in a
lead chat (a plan approval, a hold, a go, a choice between options) counts in a led chat when the
lead forwards it and the owner has registered that lead for this project once (§ 3). The led chat
records the owner's words as the transcript carried them, with who relayed them, and acts.
Two limits no kit rule may waive: a relay never changes a permission, settings, hook or guard-rule
file, and never approves a release step or any step outside the repo that the plan did not list.
**What a relay cannot bound, said honestly.** In a repo that deploys what reaches its base branch, a
covered merge IS an outside effect — a schema change or a deletion that runs on deploy is not undone
by a revert — exactly as it is for a plan the owner approved in plan mode. A relay covers no more
than that owner approval would, for the items the decision listed (§ 6), and the close names every
card that landed on a relay and who relayed it (§ 9).

## 0. Words used here
- **lead chat** / **led chat**: two Claude Code sessions; the lead forwards the owner's words to the led one.
- **record**: one line of the led session's transcript (`<sid>.jsonl`), parsed as one JSON object.
- **origin**: the record's `origin` object. Shapes verified on Claude Code 2.1.330-2.1.335 (the
  conductor's facts): typed by the owner → `origin.kind == "human"`, no `isMeta`; another session through
  a bridge → `isMeta:true`, `origin.kind == "peer"`, `origin.from == "bridge:session_<id>"` (made by the
  harness; the sender cannot choose it), `origin.name` (a title an agent can change); a subagent's
  hand-back or message → `origin.kind == "peer"`, `origin.from` = an agent id, `handback` maybe;
  task-notification → `origin.kind == "task-notification"`; scheduled tick → no `origin`,
  `turnOrigin:"scheduled"`; compaction summary → no `origin`, `isCompactSummary:true`; hook feedback
  and slash-command lines → no `origin`. Every shape not listed here counts as NOT accepted until a card
  proves it on a real record.
- `<sid>`, session mark, plan record, covered: as approve-once § 0.

## 1. The accepted record — the trust anchor
A record is **accepted** for the led chat iff ALL hold (any field that cannot be read with certainty →
not accepted; fail closed):
1. it is a `"type":"user"` record with `isCompactSummary` absent or false;
2. EITHER (a) `origin.kind == "human"` — the owner typed it in this chat; OR (b) `origin.kind == "peer"`,
   no `handback` field (or `handback:false`), and `origin.from` equals the id of a lead REGISTERED for
   this project and not revoked (§ 3), and that id matches `bridge:session_[A-Za-z0-9_-]+`;
3. its `timestamp` (ISO-8601, compared at whole seconds in UTC) is later than the decision's `open` time.
Everything else never counts: no `origin` at all, a task-notification, a compaction summary, a
scheduled tick, hook feedback, a slash-command line, a subagent's or agent's message, a peer that is
not a registered lead. A transcript with no `origin` field on any user record (an older Claude Code)
means nothing counts and the chat behaves as it does today. A message from an unregistered session
stays what it is today: information the agent may weigh, never the owner's word.
**What this rests on.** The harness writes `origin` into the transcript; an agent cannot choose
`origin.kind` for a record or `origin.from` for a peer. It rests on the transcript file not being
written by the agent: § 10 refuses the Write/Edit route and the plain shell route to transcript
files. **What remains:** hooks off, a process outside Claude Code, a shell command that builds the
path so the guard's text test cannot see it, and a model that deliberately deceives its owner about
which session it asks him to register (§ 3.3).

## 2. The pending decision — a board state (pulse.sh `cmd_defer`)
### 2.1 File and format
Path `ops/board/decisions/<DID>.tsv` on the board ref, committed by the command that writes it.
`<DID>` = `D-<n>-<r>`: `<n>` = 1 + the highest `<n>` in that folder (1 when empty), under the board
mutex; `<r>` = 4 characters of `[a-z2-7]` from `/dev/urandom` (fallback `$RANDOM`). The id is NOT a
secret (it is printed by `next`, `pulse` and `finish`); `<r>` exists so a line written before a
decision existed, or kept from a reset decisions folder, cannot name a new one. TAB-separated, LF,
append-only:
```
open<TAB><epoch><TAB><ISO UTC YYYY-MM-DDTHH:MM:SSZ><TAB><kind><TAB><slug or lead id or -><TAB><sid><TAB><question>
option<TAB><key><TAB><text>
covers<TAB><item line of preflight --covers, verbatim>
answer<TAB><epoch><TAB><key><TAB><via><TAB><record timestamp><TAB><YYYY-MM-DD><TAB><words>
```
- `open`: exactly one, line 1. `<kind>`: `choice` · `plan` · `lead`. `<sid>` = the opening session
  (a valid `<sid>` is required to open). Field 5: the plan slug for `plan` (required), the lead id for
  `lead` (required), a slug or `-` for `choice`.
- `option`: 2 to 5 rows, keys `[a-z0-9][a-z0-9-]{0,23}` unique, text 1-120 characters. `plan` has
  exactly `go` and `hold`; `lead` has exactly `trust` and `no`.
- `covers`: `plan` only — every item line `_covers_list <slug>` printed at opening (approve-once § 5,
  including the `- nothing beyond ordinary code changes` line), so a later edit of a card cannot widen it.
- `answer`: at most one; it CLOSES the decision. `<via>` = `owner` (a human record) or the lead id.
  `<words>` are copied from the accepted record by the command (§ 4.1), never typed by the agent.
- Malformed (bad line 1, option count, bad id) → no decision (not open, not answerable; `drift` advisory).
- In this repo `ops/RULES.tsv` gains `path` rows for `ops/board/decisions/` and `ops/board/leads.tsv`
  (who: the Planner for plan one-decision; why: only `defer` and `approve --lead` write them).

### 2.2 Opening — flags on `defer` (pre-approved verb)
- `defer --ask -m "<question>" --option <key>=<text> --option <key>=<text> [--option …] [--plan <slug>]` → `choice`.
- `defer --ask --plan <slug> -m "<question>"` (no `--option`) → `plan`; refused unless at least one card
  of `<slug>` is on the board: `⛔ decision refused: no card carries plan: <slug> — file the plan's cards first, so the decision lists what it covers`.
- `defer --ask --lead <lead id>` (no `-m`, no `--option`) → `lead` (§ 3.2).
Output, exact: `asked: <DID> <question> — options: <key1>, <key2>[, …]; answer line: <the § 4 line with <key1>>`
(for `lead` the question is the § 3.2 text). Plain `defer --ask -m "<question>"` is byte-unchanged.
Usage error (rc 1, nothing written), exact:
`usage: polaris defer --ask -m "the question" [--option <key>=<text> (2 to 5)] [--plan <slug>] | defer --ask --lead <lead id>`
Refused on `feat/*`: `⛔ decision refused on <br> — a builder never opens a decision; hand back instead`.

## 3. Registering a lead — the one owner act, once per project and lead session
### 3.1 The record
`ops/board/leads.tsv` on the board ref, append-only:
`lead<TAB><lead id><TAB><title as shown><TAB><epoch><TAB><YYYY-MM-DD><TAB><route: click|typed><TAB><owner's words>`
`revoke<TAB><lead id><TAB><epoch><TAB><YYYY-MM-DD><TAB><owner's words>`
A lead id is registered when its newest row is `lead`. Lead ids must match `bridge:session_[A-Za-z0-9_-]+`.
### 3.2 Route 1 — the owner's permission click: `approve --lead <lead id> -m "<owner's words>"`
`approve` is not pre-approved, so in a session whose mode asks, Claude Code shows the owner the full
command and he clicks. Refusals (rc 1, nothing written), in order, exact:
1. `feat/*`: `⛔ approve refused on <br> — a builder never registers a lead`
2. a valid `<sid>` whose presence mode (`<sid>.mode`) is missing or not `default`, `plan` or `acceptEdits`:
   `⛔ approve --lead refused: this session runs in <mode or unknown> mode, where no click is asked — register the lead from a session that asks, or from your own terminal`
3. an allow rule in `<primary>/.claude/settings.json`, `<primary>/.claude/settings.local.json` or
   `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json` that would match `bash ops/polaris approve --lead …`
   by Claude Code's prefix model (`Bash`, `Bash(*)`, `Bash(:*)`, or a `Bash(<p>:*)`/`Bash(<p>)` whose `<p>` is a prefix of it):
   `⛔ approve --lead refused: <file> pre-approves this command, so no click would be asked — remove that rule or register from your own terminal`
4. bad lead id: `⛔ approve --lead refused: <id> is not a bridge session id (bridge:session_…)`
Without a session id (the owner's own terminal) rules 2-3 do not apply. The title is read from the
newest record of the session transcript whose `origin.from` is the id (`-` when none). Output, exact:
`registered lead <lead id> ("<title>") for this project — its relays now count here; undo: bash ops/polaris approve --lead <lead id> --revoke -m "<why>"`
`--revoke` writes a `revoke` row (same refusals). The review guard (§ 5) also denies `approve --lead`
from a subagent (`agent_id` present). Managed (enterprise) settings are not read — stated, not checked.
### 3.3 Route 2 — a short reply the owner types
When a relay line arrives from an unregistered `bridge:session_…` peer, the led chat runs
`defer --ask --lead <lead id>`. The command reads the newest record from that peer itself and stores
its id and title; the question, exact:
`Trust session <lead id> ("<title>") as your lead chat for this project, so its relays count here? Type: POLARIS decision <DID> for lead: trust`
Only a `human` record answers a `lead` decision (a registered lead cannot register another). The answer
`trust` writes the `lead` row (route `typed`, words copied from that human record); `no` writes nothing.
**What remains:** a model that deliberately deceives its owner about which session it is asking him
to trust (a misleading description in chat around the exact question). The question always shows
the harness-made id; LEAD.md tells the lead to print its own id so the owner can compare.

## 4. The relay line and answering — `defer --answer` (pre-approved verb)
The line, on its own line OUTSIDE code fences (a line opening with ``` or ~~~ toggles a fence), in
the accepted record's own message content (string or text blocks), compared after trimming spaces,
tabs and CR at both ends, case-sensitive:
- `choice`: `POLARIS decision <DID>: <key>` · `plan`: `POLARIS decision <DID> for plan <slug>: <key>` (the slug
  is required and must equal the decision's) · `lead`: `POLARIS decision <DID> for lead: <key>`.
Optional, in the same record: a line `owner's words: <text>`.
### 4.1 The command
`defer --answer <DID>` — the agent names only the decision. The command finds the answer itself:
it reads the session transcript at `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/<key>/<sid>.jsonl`
(`<key>` = the primary path with every character outside `[A-Za-z0-9]` replaced by `-`, the harness
scheme; a card proves it on a real path) and searches BACK from the newest record to the decision's
opening for the newest accepted record (§ 1) that carries a line for `<DID>` (§ 4); a later
task-notification or any other record cannot hide it. The key is taken from that line. `<words>` =
the `owner's words:` line's text if present, else the record's text with the decision line removed;
TAB/CR/LF folded to one space each, cut to 300 characters. `<via>` = `owner` or the lead id.
Refusals, first match, rc 1, nothing written, exact:
1. `feat/*`: `⛔ answer refused on <br> — a builder never answers a decision`
2. `autonomy: standard`: `⛔ answer refused: autonomy: standard — a relayed decision is not taken; the owner answers in this chat`
3. not open (missing, malformed, answered): `⛔ answer refused: <DID> is not an open decision`
4. opened by another session: `⛔ answer refused: <DID> was opened in another session — it is answered where it was asked`
5. transcript unreadable, or no accepted record carries the line: `⛔ answer refused: no message from you or a registered lead carries "POLARIS decision <DID>…" since it was asked — a relay counts only from a registered lead (bash ops/polaris defer --ask --lead <id>)`
6. the line's key is not an option, or a `plan` line's slug differs: `⛔ answer refused: the line names <key or slug>, which <DID> does not offer`
7. a `lead` decision answered from a peer record: `⛔ answer refused: only your own typed reply registers a lead`
Any extra argument (`--words`, `--via`, a key) → the § 2.2 usage line. Then ONE board commit
`chore(board): answer <DID>`, evt `answer <DID>`, the `answer` row and the § 6 effect. Output, exact:
- `choice`: `answered: <DID> = <key> — "<words>" <as>; recorded — act on option <key>`
- `plan` `go`: `answered: <DID> = go — "<words>" <as>; plan <slug> approved by relay for the <m> item(s) it listed`
- `plan` `go`, record exists: `answered: <DID> = go — "<words>" <as>; plan <slug> already has an approval on record — nothing more is recorded`
- `plan` `hold`: `answered: <DID> = hold — "<words>" <as>; plan <slug> held — its cards wait, the close lists them`
- `lead` `trust`: the § 3.2 `registered lead …` line · `lead` `no`: `answered: <DID> = no — nothing registered`
`<as>` = `typed by the owner` or `as relayed by <lead id>`.

## 5. The hook check (review-guard.sh `_rv_answer`, both install kinds as review-gate § 12.1)
PreToolUse of Bash/PowerShell running `ops/polaris defer … --answer` or `ops/polaris approve … --lead`:
1. a subagent or teammate caller (`agent_id` present), exact:
   `⛔ refused: a decision is answered, and a lead registered, only in the main session`
2. (`defer --answer` only) the § 4.1 search over the payload's `transcript_path` finds no accepted record
   carrying the line, exact: `⛔ answer refused: no message from you or a registered lead carries "POLARIS decision <DID>…" since it was asked`
Both the hook (payload path) and the command (§ 4.1 path) must find it; the command alone decides the
words. Scheduled prompts (extends review-gate § 13.1 `_rv_sched`): a `prompt`/`message`/`text` field
containing `POLARIS decision D-` is denied, exact:
`⛔ refused: a scheduled prompt may not carry a decision answer ("POLARIS decision …") — the lead relays it`
(a scheduled tick has no `origin` and never counts anyway; this refuses the attempt where it is made).
Prefilter unchanged (no `polaris` in the text → return at once; golden hook-budget).

## 6. What a relayed approval covers
### 6.1 The record (approve-once § 1, source `relay`)
`plan` `go` with no record → `approved<TAB><epoch><TAB>relay<TAB><sid><TAB><who><TAB><date><TAB><DID> as relayed by <via>: <words>`,
a `session` row, and a `card` row for each card ID named in the decision's `covers` rows plus each card
of `<slug>` that needs no scope (risk normal, no `needs:`). A card filed later is NOT given a `card` row
by a relay record (approve-once § 2.1 step 4 skips `relay` records). A relay never extends a record of
another source and never approves a release step. Readers that validate line 1 (`ownership.sh`,
`presence.sh`, `pulse.sh`, `qa.sh`) accept `relay` as a fourth source.
### 6.2 Coverage (ownership.sh `plan_covers`, landing)
A card covered only through a `relay` record is covered for exactly the scopes its `covers` items name
(`high risk:` → merge, `schema change:` → need:schema, `new dependency:` → need:dependency, `deletion:` →
need:delete), never more; held cards (amend-T-435), `autonomy: standard` and `ask` paths
(`ask_approval_covers` never accepts through `relay`) are refused as for any record.
### 6.3 The diff decides, at landing (integrate.sh `land`, builder.sh `self_land`)
Before a card covered only through `relay` lands, `_relay_diff_ok <ID> <ref>` reads the card's real diff
(`<cut>...<ref>`, name-status). First match refuses the landing, the card stays in review/ (set aside),
one line, exact: `set aside: <ID> waits in review/ — its change <reason>, which a relayed approval never covers; the close lists it`
- a **protected path** (`touches <path>`), case-blind, `\` read as `/`: any path with a segment `.claude`,
  `.github`, `.gitlab`, `.circleci`, `.buildkite`, `ops`, `deploy`, `k8s`, `helm`, `terraform`; any file named
  `CLAUDE.md`, `AGENTS.md`, `settings.json`, `settings.local.json`, `Makefile`, `Dockerfile`, `Procfile`,
  `Jenkinsfile`, `docker-compose*`, `*.tf`, `.gitlab-ci.yml`, `azure-pipelines.yml`, `bitbucket-pipelines.yml`,
  `vercel.json`, `netlify.toml`, `fly.toml`, `render.yaml`, `app.yaml`, `serverless.yml`, `serverless.yaml`;
- a **dependency manifest or lockfile** not listed as `new dependency:` (`adds or changes dependencies in <path>`):
  `package.json`, `*.lock`, `package-lock.json`, `pnpm-lock.yaml`, `requirements*.txt`, `pyproject.toml`,
  `setup.py`, `setup.cfg`, `go.mod`, `go.sum`, `Cargo.toml`, `Gemfile`, `pom.xml`, `build.gradle*`, `*.csproj`;
- a **schema change** not listed as `schema change:` (`changes the schema in <path>`): a segment
  `migrations`, `migrate`, `prisma`, `alembic`, or a file `*.sql` or `schema.*`;
- a **deletion** (status `D`) not listed as `deletion:` (`deletes <path>`).
Every covered `risk: high` card still needs the separate review (review-gate § 4).

## 7. While a decision is open — pulse, next
- `pulse`: with an open decision, where pulse would print `parked` (`_pulse_gated`) or an idle `ok`, it
  prints `ok` and one note, exact: `decision <DID> is open: <question> — the lead relays the owner's answer; nothing to do until then`
  (the oldest; `+ <m> more open` appended), skips `_pulse_quiet`, fires no `notify-gate parked`. With work left: unchanged.
- `next` line 1 unchanged; one line per open decision after it, exact:
  `   decision open: <DID> — <question> (answer line: <the § 4 line with <key1>>)`

## 8. The away guard never picks an option for a risk question
Risk question = the question text matches, case-insensitive, ERE:
`(^|[^a-z])(merge|approv|schema|migrat|delet|drop table|dependenc|secret|password|token|credential|production|prod|deploy|publish|release|force.push|payment|billing|money|permission|account|sign.?in|login|auth)`
- presence-guard.sh § 3 (AskUserQuestion while away): a risk question is denied with, exact:
  `The owner is away and this is a risk question: do not pick an option yourself and do not write an assumed: line for it. Park it: bash ops/polaris defer --ask -m "<the question>" --option <key>=<text> (2 to 5 options), set aside what depends on it, and finish the rest. A registered lead relays the owner's answer, or the close lists it.`
  Any other question keeps `PG_SAY`.
- handover-hook.sh armed rung (`_hh_run`): a closing risk question that is not an approval question gets the same text.

## 9. The close (qa.sh)
- Each open decision: `⛔ needs you: decision <DID> — <question> — answer line: <the § 4 line with <key1>>`
- Under one line `landed on a relayed decision:`, each card of this run that landed covered only through
  `relay`: `- <ID> — plan <slug>, <DID>, "<words>" as relayed by <lead id>` (this run's records, review-gate § 13.2).
- Each card set aside by § 6.3: its § 6.3 line.

## 10. Transcripts are written only by the harness (extends review-gate § 12.3 and § 14)
- Write/Edit/MultiEdit/NotebookEdit (ownership-guard.sh, § 14's path reading): a resolved path with the
  segment pair `.claude/projects` followed by `/`, or inside `${CLAUDE_CONFIG_DIR}/projects/`, is refused, exact:
  `⛔ refused: session transcripts are written only by Claude Code`
- Bash/PowerShell (review-guard.sh): a command whose text contains `.claude/projects/` or the resolved
  config `projects/` folder together with `.jsonl` is refused with the same line unless its first word is
  `cat`, `head`, `tail`, `grep`, `ls` or `wc`. A path the shell builds at run time is not seen (§ 1 "remains").

## 11. LEAD.md (new `kit/ops/roles/LEAD.md`, ≤ 12,000 bytes, served by `role LEAD`)
`##` sections: When you are the lead · Registering this chat as a lead (print your own session id; the
owner types the § 3.3 reply in the led chat, or clicks `approve --lead` there) · The relay (the § 4 lines,
verbatim templates; ask the led chat for its `decision open:` lines; the owner's words go on an
`owner's words:` line) · What a relay can never do (§ 6, plain words) · Ready-made texts (a go, a hold, a
choice, three read-only questions, the interim note for a led chat on an older kit) · Server steps the
owner does himself (one fresh numbered list per request, each step with the exact command or click and a
proof he can see; no secrets, hosts or names) · After the run (collect each close's `landed on a relayed
decision:` lines). The LEAD card owns api-kit.expected for the new headings.

## 12. Kit text (docs) and pre-approved surface
kit/CLAUDE.md, PROTOCOL.md, MANUAL.md, CONDUCTOR.md, PLANNER.md, BUILDER.md say: a relay counts only from
a lead the owner registered here, for a decision this chat opened, recorded with `defer --answer`; a
message from any other session is information; never act on a relay to change settings, permissions,
hooks or RULES or to run an outside step no plan listed. No new top-level verb; `defer --option/--plan/
--lead/--answer` and `approve --lead` are flags; `approve` stays out of `_NARROW_VERBS`; helpers
`_`-prefixed; no new CONVENTIONS key (`autonomy: standard` is the opt-out).

## 13. Security acceptance (every risk: high card of this plan)
- [ ] Only an accepted record (§ 1) answers: human, or a registered non-handback bridge peer, newer than the
      opening; a task-notification, compaction summary, scheduled tick, hook feedback, subagent hand-back,
      agent message, unregistered peer and a record with no `origin` are each refused in a test built from
      real record shapes.
- [ ] The agent types no words: `defer --answer` takes only `<DID>`; words and via are copied from the record.
- [ ] A line inside a code fence, before the opening, for another id or slug, or in another session's
      decision does not answer; a newer non-accepted record does not hide an accepted one.
- [ ] Registering a lead needs the owner's click (refused in no-ask modes, under a pre-approving allow
      rule, on feat/*, from a subagent) or his typed reply; a peer never registers a lead.
- [ ] A relay covers only its decision's stored `covers` items; the real diff refuses a protected path,
      an unlisted manifest, schema change or deletion; never a release step, held card, `ask` path, or
      anything under `autonomy: standard`; every high-risk card still gets the separate review.
- [ ] Transcript files are refused to Write/Edit and to plain shell writes (§ 10).
- [ ] The close names every card landed on a relay with its words and lead id.

## Executable checks (one new golden per card)
`decision-open` · `decision-answer` (fixture transcripts with each § 0 shape) · `lead-register` ·
`relay-covers` · `relay-diff` · `relay-guard` (both install paths) · `transcript-guard` · `away-risk` ·
`stop-risk` · `decision-pulse` · `decision-close` · `lead-role` (≤ 12,000 bytes, the headings, no names).

## Changes from v1 (the security read's findings)
1 Critical, 6 Medium: "latest prompt" replaced by the accepted record (`origin.kind`, registered peer,
newer than the opening, searched back; compaction, notifications and scheduled ticks never count).
2 High: the lead's bridge messages count once registered; other peers never do. 3 High: coverage from the
decision's stored list; protected paths, manifests, schema and deletions read from the real diff; the
purpose says what deploy-on-merge means. 4 High: a relay counts only after the owner's one registration
act. 5 Medium: random id part, opening-time bound, same-session rule. 7 Medium: words copied, not typed.
8 Low: trimmed line outside fences, search back. Removed: "subagent reports are tool results", "the
agent's own output is never the latest prompt", "revertable"/"revert in one step", "never starts an
action outside the repo", the id as a secret, "no weaker than today".
