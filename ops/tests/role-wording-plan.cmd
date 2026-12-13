# role-wording-plan — the planner and conductor role files carry the faster-lanes wording
# (ops/contracts/faster-lanes.md § 9, T-466). 1. every § 9 sentence for PLANNER.md and CONDUCTOR.md
# appears verbatim in its file; 2. neither file still says `--max 120`, `--max 540`, `polaris-runner`
# or `route --role RUNNER`; 3. every spawn brief in CONDUCTOR.md (a run of `> ` lines) ends with the
# report line. Reads kit/ops/roles/ in the tree it runs in; writes nothing.
P=kit/ops/roles/PLANNER.md
C=kit/ops/roles/CONDUCTOR.md
D="Deliver your report before your turns run out, and name any job still running."
has() { # has <file> <sentence> — prints found/MISSING and the sentence's first 60 characters
  if tr -d '\r' < "$1" | grep -qF -e "$2"; then r=found; else r=MISSING; fi
  printf '%s %s: %s\n' "$r" "${1##*/}" "$(printf '%s' "$2" | cut -c1-60)"
}
echo '== 1. the § 9 sentences =='
has "$P" "Your report prints the card map from speed --plan <slug> — each card, each dependency marked same-files or contract-only, and the longest chain; finish time is set by the longest chain, not by the lane count."
has "$P" "A dependency that is only a data shape goes on the contract, never in depends_on."
has "$P" "Give every card its own test file; two open cards never own the same test file (drift advises when they do)."
has "$P" "Resolve every line of new's \"files that touch these cards' files\" block: own the file on the card, or write in the card's Notes why it stays off. A golden or self-test that pins a line, a settings row or a printed word your card changes is the card's to own."
has "$P" "Before planning work that hardens a feature, ask whether the feature is staying, and offer switching it off instead."
has "$P" "Conductor-entered with more than one wave: file wave 1's cards as soon as they are carved — the conductor releases them while you plan the rest."
has "$C" "Release the first wave as soon as its cards are filed; plan the rest beside it."
has "$C" "A builder that landed a card is continued into the next card of its chain — resume the same agent, never a fresh spawn."
has "$C" "$D"
has "$C" "The plan gate shows preflight <slug> --covers whole, including its autonomy and lane cap lines — the two settings a run cannot change later."
has "$C" "A long wait is one bash ops/polaris bg wait <name> call with the tool's longest timeout; rc 2 → call it again. No helper is spawned to wait."
echo '== 2. the retired words =='
for f in "$P" "$C"; do
  for w in '--max 120' '--max 540' 'polaris-runner' 'route --role RUNNER'; do
    printf '%s %s: %s\n' "${f##*/}" "$w" "$(tr -d '\r' < "$f" | grep -cF -e "$w")"
  done
done
echo '== 3. every spawn brief ends with the report line =='
tr -d '\r' < "$C" | awk -v d="$D" '
  /^[ ]*> / { inb = 1; last = $0; next }
  inb { n++; if (index(last, d)) ok++; else print "brief ending without it: " substr(last, 1, 70); inb = 0 }
  END { if (inb) { n++; if (index(last, d)) ok++ } printf "briefs: %d · ending with the report line: %d\n", n, ok }'
