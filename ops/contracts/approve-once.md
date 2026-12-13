# CONTRACT: approve-once — one yes runs the whole plan                    (v1 — 2026-12-12)
Owned by the Planner. Builders code against this and never invent beyond it.
Append-only once any dependent task is claimed: breaking changes = new `## v2` section + a migration task.
Plan: `C:\Users\oscar\.claude\plans\user-creation-multi-step-wizar-lovely-nest-of-49530d40-45ec-4f2d-a5ec-34507ef639c9.md`
(owner-approved 2026-12-12, "POLARIS 7.4.0: one yes runs the whole plan, and runs get faster"), wave 1,
parts A to E · `plan: approve-once`. Extends `one-yes.md` (§ 1 `approve --plan`, § 2 `plan_covers`),
`away.md` (§ 2.3-2.4 presence, § 4 handoff), `never-stall.md` (§ 11 auto arming, § 14.1 release steps,
§ 17 held cards) and `ask-approval.md`. Where this file and those disagree, this file wins for 7.4.0.

## Purpose
Today the owner's plan approval is a timestamp in a session file; a `risk: high` card lands only
when an `approved:` entry was stamped on THAT card by `approve --plan` (run after the cards exist) or
by the away path at handoff. Cards filed later, sessions that count as "here", and auto-mode runs with
a `needs:` card all wait for a typed command. From 7.4.0 the approval is recorded ONCE, for the PLAN,
by commands that are already pre-approved, and every card of that plan is covered whenever it is filed.

## 0. Words used here
- `<sid>` = `$CLAUDE_CODE_SESSION_ID` (`[A-Za-z0-9_-]+`; anything else = no session). Subagents of a
  session share it — the planner, builders and fix cards a conductor runs are the same `<sid>`.
- **session mark** = the existing file `<state>/<sid>.approved` (`_presence_file`, presence.sh), line 1
  `<epoch>` (plan mode / typed go) or `<epoch> auto` (auto-mode arming, never-stall § 11.2). ONLY the
  presence hook (`kit/ops/hooks/presence-guard.sh`) creates it. Nothing in this contract adds a writer.
- **plan record** = the new board file of § 1. **covered** = `plan_covers` rc 0 (§ 3).

## 1. The plan record — format and place
Path: `ops/board/approvals/<slug>.tsv` on the board ref (`refs/heads/polaris/board`), committed by the
same board commit as the command that writes it. `<slug>` must match `[A-Za-z0-9._-]+`; any other
slug → no record is read or written (rc 1 / silent). TAB-separated, LF, one row per line, append-only:
```
approved<TAB><epoch><TAB><source><TAB><sid or -><TAB><who><TAB><YYYY-MM-DD><TAB><words>
session<TAB><sid><TAB><YYYY-MM-DD>
card<TAB><ID><TAB><sid or -><TAB><YYYY-MM-DD>
```
- `approved` row: exactly one, always line 1, never rewritten. `<source>` is one of
  `plan` (session mark line 1 is a bare epoch) · `auto` (line 1 ends ` auto`) · `hand` (`approve --plan`).
  `<epoch>` = the session mark's epoch (`hand`: now). `<words>`, fixed per source (no TAB, one line):
  `plan` → `the owner approved the plan in this session` · `auto` → `a run started in auto mode with no
  plan shown` · `hand` → the `-m` text with every TAB/CR/LF turned into one space.
- `session` rows: every `<sid>` bound to this plan's approval; the first is written with the
  `approved` row (when `<sid>` is not `-`). A `<sid>` appears at most once.
- `card` rows: every card the approval covers; an `<ID>` appears at most once.
- Readers: ignore blank lines, `#` lines, unknown first fields and a trailing CR; a file whose line 1
  is not a well-formed `approved` row is NO record (fail closed).
- Helpers (presence.sh, builtins + one awk at most, `_`-prefixed so api-kit/lib-census do not move):
  `_plan_record_path <slug>` prints `$BOARD/approvals/<slug>.tsv`, rc 1 on a bad slug ·
  `_plan_record_lists <slug> <kind> <value>` rc 0 iff the record is valid and holds a row whose first
  two fields are `<kind>` and `<value>` · `_plan_record_append <slug> <field>…` joins the fields with
  TAB and appends one row (mkdir as needed; the caller holds the board mutex and commits).
  `new` and `approve --plan` use these. `plan_covers`/`ask_approval_covers` (ownership.sh) read the
  file with their own awk, so the predicate card builds beside the writer card (data shape only).
- Hand edits are refused in this repo: `ops/RULES.tsv` gains one `path` row for `ops/board/approvals/`
  (who: the Planner for plan approve-once; why: only `new` and `approve --plan` write the plan record).
  RULES.tsv is owner state the kit never ships, so in an installed repo the record has the same trust
  as 7.3.1's `approved:` entries on cards (board text written by POLARIS commands) — no weaker.

## 2. Who writes it, and when
### 2.1 `new` (author.sh) — the automatic path (part B)
Inside `cmd_new`'s board mutex, BEFORE the ready gate is applied to the drafts, for each filed card
whose `plan:` is `<slug>`, in filing order:
1. `cfg autonomy trusted` = `standard` → write nothing (the opt-out stays a full opt-out).
2. No valid `<sid>`, or no session mark → write nothing for that card.
3. Record absent → create it: the `approved` row (source from the mark, `<sid>`, `$WHO`, today,
   the fixed words), the `session` row, then the card's `card` row. If source is `plan`, every
   release step of `<slug>` recorded NOW is approved in the same commit (`_steps_approve`, steps.sh);
   source `auto` approves no step (never-stall § 14.1 unchanged: no plan was shown, so none listed).
   One stderr line: `approved: plan <slug> — the owner's yes (<source>) is on record; it covers every card of this plan, whenever it is filed`
4. Record present and `<sid>` has a `session` row → append the card's `card` row. Silent.
5. Record present and `<sid>` has NO `session` row → no row. One stderr line:
   `⚠ <ID>: not covered — plan <slug> was approved in another session; it is set aside when it needs a yes, the rest goes on`
The existing `_presence_bind` call stays. Stdout of `new` is byte-unchanged (goldens pin it).
### 2.2 `approve --plan <slug> -m "why"` (builder.sh) — the hand path, kept
Same refusals as today (feat/* · no `-m` · `approve --plan refused: no task carries plan: <slug>`).
Effect, one board commit `chore(board): approve plan <slug>`, one evt `approve-plan <slug>`:
record absent → `approved` row with source `hand`; then a `session` row for a valid `<sid>` not yet
listed; then a `card` row (`<sid>` or `-`) for every card of `<slug>`, in any column, not yet listed;
then the release steps present now are approved (as today). It writes NO `approved:` entry on any
card any more. A review/ card that became covered lands after the mutex (as today, ID order) —
EXCEPT a `held: yes` card: a plan approval, recorded first time or again, never lifts a deliberate
hold. Output, replacing `approved plan <slug>: <n> scope(s) on <m> task(s)`:
`approved plan <slug>: <m> card(s) on record — a card filed later in a session bound to it is covered too`
`approve <ID> <scope> -m "why"` (one-off) is byte-unchanged and still lifts a hold.
`approve` stays OUT of `_NARROW_VERBS` (bootstrap.py): agents never need it for a plan.

## 3. What `plan_covers <taskfile>` checks (ownership.sh)
rc 0 iff ALL hold, checked in this order; rc 1 prints the FIRST failing reason, one line:
1. `cfg autonomy trusted` ≠ `standard` — else `autonomy: standard` (unchanged).
2. `risk:` non-empty — else `no risk: classification` (unchanged).
3. Every scope the card needs is covered. Needed scopes: `merge` if `risk: high`; `need:<v>` per
   `needs:` value. A scope is covered by EITHER (a) an `approved:` entry for that scope on the card
   (plan entry or hand entry — 7.3.1 entries keep working) OR (b) the plan record: the card's `plan:`
   names a record (§ 1) whose `card` rows list the card's `id:`. A record covers every needed scope.
   Reasons (unchanged text): `risk: high and the plan did not approve merge` ·
   `needs: <v> and the plan did not approve need:<v>`.
Presence (here / away / auto) is NOT read. `held:` is NOT read (callers keep their hold logic).
`ask` scopes: `ask_approval_covers` (ownership.sh) treats a card listed in its plan's record as
approved for every `ask` scope its `files_owned` meet — so the ready gate, `drift`, `next --do`, the
guard hook and `rule_scan_path` accept it with no stamped entry.

## 4. Handoff, landing and holds (builder.sh)
- `_handoff_away_yes` stamps nothing. When the card is `risk: high` and `plan_covers` rc 0 through the
  plan record, handoff prints (replacing both `away:` lines):
  `approved: <ID> lands on plan <slug>'s approval (risk: high) — the close names it`
  and appends evt `away-yes <ID>`. Same line here or away, auto or not; auto mode no longer limits
  coverage to `merge`.
- `self_land` refusal line (plan_covers rc 1), replacing `risk: high never self-lands — …`:
  `set aside: <ID> waits in review/ — <reason>; the rest goes on. The owner's one yes for the plan: bash ops/polaris approve --plan <slug> -m "<their words>"`
  (no `plan:` on the card → `bash ops/polaris approve <ID> merge -m "<their words>"` in that slot).
- `handoff --hold` (deliberate) keeps `held: yes`; its two lines say:
  `held: <ID> waits in review/ — held on purpose, so the plan's approval does not land it; to lift the hold: bash ops/polaris approve <ID> merge -m "<their words>" — it lands by itself`

## 5. The plan gate shows what the yes covers (part C)
- `preflight <slug> --covers [<draft.md>…]` (pulse.sh; a flag, not a command) prints the list for the
  cards of `<slug>` on the board plus any drafts named; read-only, rc 0. The body is the private
  helper `_covers_list <slug> [<draft.md>…]` (pulse.sh), which `finish` (qa.sh) also calls. First line
  `## What your yes covers`, then one line per item, in this order, each prefixed `- `:
  `high risk: <ID or draft file> — <title>` (one per card) · `schema change: <ID> — <title>` ·
  `new dependency: <ID> — <title>` · `deletion: <ID> — <title>` · `protected path: <scope> — <ID>` ·
  `step outside the repo: <kind> — <what>` (each release step of `<slug>`) ·
  `accounts and systems: <ID> — <values>` (cards with the new optional `affects:` list) ·
  nothing at all → the single line `- nothing beyond ordinary code changes`.
- `affects:` = new optional task-template list (templates/TASK.md): the accounts and systems a sign-in
  or account card touches, plain words. Read with `fm_list affects`.
- The planner sets `risk:` and `needs:` (and `affects:`) on the drafts BEFORE the plan is shown, and
  the gate shows this list verbatim. When approval came before the cards existed, the conductor's first
  progress line after filing is this list, and `finish` prints it in the close (§ 6).
- The heading line `## What your yes covers` is also the presence hook's marker (§ 7).

## 6. Nothing waits mid-run, and the close (part D)
- Stop hook (`handover-hook.sh`): a closing **approval question** while `next` names work left
  (build | integrate | promote) is blocked on EVERY stop, never "ask again and you will be let
  through". Approval question = the closing question matches, case-insensitive,
  `approv|permission|go ahead|ok to (merge|land|proceed)|may i (merge|land|proceed)|shall i (merge|land|proceed)|do you want me to (merge|land)`.
  Block reason (one line, replaces nothing else):
  `The plan's approval covers this run: merges, needs and protected paths of its cards. Do not ask. Not covered? Set that card aside: bash ops/polaris defer --ask -m "<the question>" - the close lists it. Work left - next says <line 1>; do it.`
  Other closing questions keep today's once-bounce. The integrate hop's tail
  ` — the human approves those, never you.` becomes
  ` are not covered by the plan's approval: leave them in review/, the close lists them.` `finish`/`tidy`/`wait`/`stop`/`resume` unchanged.
- `finish` (qa.sh): the `needs you` block names cards by plan, ONE command per plan:
  `⛔ needs you: plan <slug> — <n> card(s) set aside: <ID> (<reason>)[, <ID> (<reason>)…] — bash ops/polaris approve --plan <slug> -m "<the owner's words>"`
  A `held: yes` card keeps its own line with `approve <ID> merge`. A card with no `plan:` keeps today's
  per-card line. The close also prints the § 5 list once, under the line `this run's yes covered:`,
  for every plan with a record (none → nothing).
- `defer --ask` and `preflight` (pulse.sh) keep their behaviour; `preflight`'s `has no yes for` check
  counts a card covered by the record as covered.

## 7. How the session mark is made (part B, presence-guard.sh)
Unchanged: ExitPlanMode went through, or the mode left `plan` → `pg_approve`; auto mode's first board
verb → `<epoch> auto`. NEW, the typed go: on `UserPromptSubmit`, when no session mark exists, the
prompt is the owner's go AND the last assistant message in the transcript contains the line
`## What your yes covers` → `pg_approve`. The owner's go = the prompt text, trimmed, lowercased,
trailing `.!` removed, is one of `yes` `y` `go` `ok` `okay` `approved` `approve` `do it` `go ahead`
`start` `build it` `ship it` `lgtm` `yes go` `yes, go`. A prompt that starts with `<` (a wrapped
teammate, channel, tool or relayed message) NEVER counts. The hook's verdict output is unchanged.

## 8. What stays refused (security acceptance for every risk: high card of this plan)
- Nothing an agent or a peer message can write counts as the owner's approval: the record is written
  only by `new`/`approve --plan`, and `new` only on a session mark the presence hook made; a prompt
  starting with `<` never makes a mark; a direct edit of `ops/board/approvals/` is refused by RULES
  in this repo (§ 1).
- The record cannot be forged by filing a card under someone else's plan slug: a session with no
  `session` row on an existing record adds no `card` row (§ 2.1 step 5), and it cannot add itself.
- `autonomy: standard` still refuses (`plan_covers` rc 1 first; `new` writes no record).
- A relayed message never changes settings, RULES or permission lists, and never starts a release
  step the plan did not record (E: a step added after the record waits for the next yes, unchanged).
- Still asked, at the plan gate only: a RULES conversion between `path` and `ask`, force-push,
  anything under `.github/`, secrets. Never mid-run: an uncovered item is set aside and listed at close.

## 9. Pre-approved surface (no "needs you" on update)
No new top-level verb. New capability is: `preflight --covers`, new behaviour of `new`, `approve
--plan`, `handoff`, `finish` and the hooks. `_NARROW_VERBS` is unchanged; `approve` stays out. New
helpers are `_`-prefixed (api-kit and lib-census list only public names). No new CONVENTIONS key.

## Executable checks (one new golden per card; each card's `verify:` names its own)
- `approve-once-record` (author/presence card): record created on first `new` after a mark, `card` rows
  for later cards, foreign session refused, standard writes nothing, `auto` approves no step.
- `approve-once-covers` (ownership card): a record-listed high/needs card rc 0; not listed rc 1 with
  the § 3 reason; standard rc 1; old stamped entries still rc 0; ask scope accepted via record.
- `approve-once-gate-yes` (presence-hook card): typed go after the marker → mark; without the marker,
  or a `<`-wrapped prompt → no mark.
- `stop-approval` (Stop-hook card): approval question blocked every stop while work is left.
- `approve-once-list` (preflight card): the § 5 list for board cards and drafts.
- `approve-once-close` (finish card): one line per plan, held card keeps its own.
- `approve-once` (builder card): end to end — plan approved once, a `risk: high` card with
  `needs: [schema]` filed AFTER the approval lands with no further command, here and away; a held card
  stays held when `approve --plan` runs again.

## § 6 amendment (review round 1, T-438) — replaces § 6's pattern and integrate tail; the rest of § 6 stands
- **Approval question** = the closing question asks leave to merge, land, approve, ship or push work —
  not any question that happens to contain those letters. The closing question is the TEXT of the
  transcript line's last `{"type":"text","text":"…"}` block (never the line's metadata: cwd, gitBranch,
  usage …), its final sentence ending in `?`, cut at the last line break, `? ` or `! ` (never `. `, so
  "e.g." cannot cut it). Matched case-insensitive, ERE:
  `(^|[^a-z])((may|can|could|shall|should) (i|we)( go ahead and| [a-z]+)?|ok(ay)? to|(do|would) you (want|like) me to|(permission|approval|go-ahead|green light) to) (merge|land|approve|ship|push)([^a-z]|$)`
  Approval: "May I merge T-1?" · "Can I merge T-1?" · "Should I merge it?" · "Okay to merge?" ·
  "Shall I merge, e.g. now?" · "Do you want me to merge T-1?" · "Do I have your permission to merge?".
  Not approval (today's once-bounce): "Should I go ahead with option A or B?" · "Should T-5 also fix
  the file permission bits?" · "Do you approve of this name?" · "Which colour do you prefer?".
- Armed away runs are NOT exempt: the armed rung (`_hh_run`) checks the same pattern first and answers
  an approval question with the § 6 block reason (plus its pulse hint), never "take the recommended
  option" — an away agent must not be told to decide a merge itself. Its 3-block stall release stands.
- The integrate hop's risk: high sentence (only when any) becomes:
  ` Not covered by the plan's approval (risk: high): <IDs> — leave them in review/, the close lists them.`
