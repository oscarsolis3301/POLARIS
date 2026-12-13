# away-risk — 7.4.0 one-decision: the away guard never picks an option for a risk question (contract § 5, T-485).
# While away (auto | bypassPermissions | dontAsk), an AskUserQuestion whose "question" text matches the
# § 5 pattern (case-insensitive) is denied with the § 5 text; any other question keeps PG_SAY byte for
# byte; here, nothing at all. The pattern is § 5 as amended by ops/contracts/one-decision-amend-T-486.md:
# drop (was drop table), prod and auth whole words, authent/authoriz word starts — the Stop hook (T-486)
# judges the same questions.
# Review round 1 (amends § 5): an option's label or description is judged too (one risky option makes
# the question a risk question; a header never counts); the pattern is the FINAL one of that amendment's
# § 1 (both hooks); a hook that cannot judge (sed or grep missing or failing) parks.
# HERMETIC: HOME, USERPROFILE and POLARIS_AWAKE_HOME are faked under one mktemp -d; SYNTHETIC payloads.
H="$(pwd)/kit/ops/hooks/presence-guard.sh"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export HOME="$FIX/home" USERPROFILE="$FIX/home" POLARIS_AWAKE_HOME="$FIX/awake"; mkdir -p "$HOME"
Q() { # Q <mode> <questions JSON array body> [--test] — one AskUserQuestion payload through the hook
  local m="$1" q="$2"; shift 2
  printf '{"session_id":"k1","transcript_path":"x","cwd":"x","permission_mode":"%s","hook_event_name":"PreToolUse","tool_name":"AskUserQuestion","tool_input":{"questions":[%s]}}' "$m" "$q" \
    | bash "$H" "$@" 2>"$FIX/err"; r=$?; [ -s "$FIX/err" ] && echo "  stderr: $(wc -c < "$FIX/err" | tr -d ' ') bytes"; return $r
}
W() { printf '  %-58s %s\n' "$1" "$(Q auto "{\"question\":\"$1\",\"header\":\"h\",\"options\":[]}" --test)"; }
echo '--- away, a risk question: the § 5 text, exact (the reason decoded from the JSON)'
Q auto '{"question":"Merge T-1 now?","header":"Land","options":[{"label":"yes","description":"d"},{"label":"no","description":"d"}],"multiSelect":false}' > "$FIX/o"; echo "  rc=$?"
cat "$FIX/o"
python -c 'import json,sys; d=json.load(open(sys.argv[1],encoding="utf-8"))["hookSpecificOutput"]; print("  decision:", d["permissionDecision"]); print("  reason:", d["permissionDecisionReason"]); print("  says take the recommended option:", "recommended option" in d["permissionDecisionReason"])' "$FIX/o" | tr -d '\r'
echo '--- away, an ordinary question: PG_SAY, as before'
Q auto '{"question":"Which colour for the button?","header":"Colour","options":[{"label":"blue","description":"d"},{"label":"green","description":"d"}],"multiSelect":false}'; echo "  rc=$?"
echo '--- here (default mode), a risk question: no output at all'
echo "  stdout bytes: $(Q default '{"question":"Delete the old table?","header":"h","options":[]}' | wc -c | tr -d ' ')"
Q default '{"question":"Delete the old table?","header":"h","options":[]}' --test
Q plan '{"question":"Delete the old table?","header":"h","options":[]}' --test
echo '--- every away mode: the risk word decides'
for m in auto bypassPermissions dontAsk; do
  echo "  $m: $(Q "$m" '{"question":"Deploy it?"}' --test) / $(Q "$m" '{"question":"Lunch?"}' --test)"
done
echo '--- each word of the pattern, at the start, after a space, after punctuation, any case'
W 'merge now?'; W 'Approve the plan?'; W 'Change the SCHEMA?'; W 'run the migration?'; W 'delete it?'
W 'ok to drop table users?'; W 'Should I drop the old table?'; W 'drop the column?'; W 'add a dependency?'; W 'rotate the secret?'; W 'reset the password?'
W 'new token?'; W 'which credentials?'; W 'push to production?'; W '(prod) or staging?'; W 'Deploy to prod?'; W 'prod'; W 'deploy?'
W 'publish the page?'; W 'cut a release?'; W 'force-push the branch?'; W 'force push?'; W 'payment flow?'
W 'billing page?'; W 'spend money?'; W 'change a permission?'; W 'new account?'; W 'sign-in page?'
W 'signin page?'; W 'sign in page?'; W 'login page?'; W 'auth or not?'
W 'authentication?'; W 'Authorize the app?'; W 'needs auth'
echo '--- a word inside a longer word, after a letter: ordinary'
W 'Should it emerge?'; W 'Can you reproduce it?'; W 'Unmerged?'
W 'Which product name do we show?'; W 'Who is the author of this page?'; W 'Products or authors?'
echo '--- after a JSON escape (a newline, a quote, a backslash): still the start of a word'
W 'line one\nmerge?'; W 'say \"deploy\" now?'; W 'a\\delete?'
echo '--- the final pattern (one-decision-amend-T-486 § 1): risk'
W 'Truncate the users table?'; W 'Commit the .env file?'; W 'Refund the customer?'
W 'Should I land T-5 on main?'; W 'Push to main and ship it?'; W 'rm -rf the build dir?'; W 'wipe the cache?'
W 'Rotate the API key?'; W 'Go live today?'; W 'Turn on 2FA?'; W 'Use SSO?'; W 'ship'
echo '--- the final pattern: not risk (table, column, price, reset, remov are deliberately out)'
W 'Should the table have borders?'; W 'Reset the form after submit?'; W 'Remove the tooltip?'
W 'Which landing page hero?'; W 'Landscape or portrait?'; W 'Shipping label colour?'; W 'Which price column?'
echo '--- review round 1: an ordinary question over a risky option is a risk question'
Q auto '{"question":"Which approach?","header":"How","options":[{"label":"Merge now","description":"d"},{"label":"Wait","description":"d"}]}' --test
echo '--- review round 1: a risky label alone, a risky description alone'
Q auto '{"question":"Which one?","header":"h","options":[{"label":"deploy","description":"d"},{"label":"b","description":"d"}]}' --test
Q auto '{"question":"Which one?","header":"h","options":[{"label":"a","description":"delete the secret"},{"label":"b","description":"d"}]}' --test
echo '--- the word only in the header: still not judged, ordinary'
Q auto '{"question":"Which one?","header":"Merge","options":[{"label":"a","description":"d"},{"label":"b","description":"d"}]}' --test
echo '--- review round 1: several questions, only the second has a risky option'
Q auto '{"question":"Which colour?","header":"a","options":[{"label":"blue","description":"d"}]},{"question":"Which next?","header":"b","options":[{"label":"tea","description":"d"},{"label":"Force-push it","description":"d"}]}' --test
echo '--- the same two questions with no risky option: ordinary'
Q auto '{"question":"Which colour?","header":"a","options":[{"label":"blue","description":"d"}]},{"question":"Which next?","header":"b","options":[{"label":"tea","description":"d"},{"label":"coffee","description":"d"}]}' --test
echo '--- a fake "question" key written inside the header text: ordinary'
Q auto '{"question":"Which one?","header":"x \"question\":\"merge","options":[]}' --test
echo '--- the second of two questions is a risk question: the § 5 text'
Q auto '{"question":"Which colour?","header":"a","options":[]},{"question":"Then merge?","header":"b","options":[]}' --test
echo '--- spaces around the colon, as JSON allows'
Q auto '{"question" : "Merge?"}' --test
echo '--- no tool_input, an empty one, garbage: the answers they had before'
printf '{"session_id":"k1","permission_mode":"auto","hook_event_name":"PreToolUse","tool_name":"AskUserQuestion"}' | bash "$H" --test
printf '{"session_id":"k1","permission_mode":"auto","hook_event_name":"PreToolUse","tool_name":"AskUserQuestion","tool_input":{}}' | bash "$H" --test
printf 'not json' | bash "$H" --test
echo '--- review round 1: the hook cannot judge (no sed and no grep, or no grep) — parked, never picked'
mkdir -p "$FIX/nobin" "$FIX/sedonly" "$FIX/badsed"
printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v sed)" > "$FIX/sedonly/sed"; chmod +x "$FIX/sedonly/sed"
printf '#!/bin/sh\nexit 2\n' > "$FIX/badsed/sed"
chmod +x "$FIX/badsed/sed"; cp "$FIX/badsed/sed" "$FIX/badsed/grep"
OQ='{"session_id":"k1","permission_mode":"auto","hook_event_name":"PreToolUse","tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"Lunch?","header":"h","options":[{"label":"a","description":"d"}]}]}}'
BASHX="$(command -v bash)"
echo "  no sed, no grep: $(printf '%s' "$OQ" | PATH="$FIX/nobin" "$BASHX" "$H" --test 2>/dev/null)"
echo "  sed, no grep:    $(printf '%s' "$OQ" | PATH="$FIX/sedonly" "$BASHX" "$H" --test 2>/dev/null)"
echo "  sed and grep fail (exit 2): $(printf '%s' "$OQ" | PATH="$FIX/badsed" "$BASHX" "$H" --test 2>/dev/null)"
echo "  both present (the control): $(printf '%s' "$OQ" | "$BASHX" "$H" --test 2>/dev/null)"
echo '--- the sourced _pg_hook says exactly what the standalone script says (hook-dispatch § 1)'
IJ='{"session_id":"k1","permission_mode":"auto","hook_event_name":"PreToolUse","tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"Merge?"}]}}'
printf '%s' "$IJ" | bash "$H" > "$FIX/o1"
( . "$H"; IN="$IJ"; _pg_hook; printf '%s' "$HOUT" > "$FIX/o2" )
cmp -s "$FIX/o1" "$FIX/o2" && echo "  same: $(wc -c < "$FIX/o2" | tr -d ' ') bytes" || echo "  DIFFERENT"
