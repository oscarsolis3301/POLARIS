# role-wording-build — the builder, solo and integrator role files and PROTOCOL carry the
# faster-lanes wording (ops/contracts/faster-lanes.md § 9, T-467). 1. both handoff sentences appear
# verbatim in BUILDER.md, SOLO.md and INTEGRATOR.md, and the one wait row in PROTOCOL.md; 2. none of
# the four files still says `--max 120`, `--max 540`, `polaris-runner` or `route --role RUNNER`.
# Reads kit/ops/ in the tree it runs in; writes nothing.
B=kit/ops/roles/BUILDER.md
S=kit/ops/roles/SOLO.md
I=kit/ops/roles/INTEGRATOR.md
P=kit/ops/PROTOCOL.md
W1="Changed or removed a printed line, a setting key or a doc line? Search the repo for the old words before handoff — handoff refuses while a file you do not own still holds them: own it, hand back NEEDS PATH naming it, or keep it on purpose with handoff --ack-old \"<path>: <why>\"."
W2="Added a command to the CLI? Name it in kit/ops/bootstrap.py — _NARROW_VERBS or _NARROW_EXCLUDED — or handoff refuses."
has() { # has <file> <sentence> — prints found/MISSING and the sentence's first 60 characters
  if tr -d '\r' < "$1" | grep -qF -e "$2"; then r=found; else r=MISSING; fi
  printf '%s %s: %s\n' "$r" "${1##*/}" "$(printf '%s' "$2" | cut -c1-60)"
}
echo '== 1. the § 9 sentences =='
for f in "$B" "$S" "$I"; do has "$f" "$W1"; has "$f" "$W2"; done
has "$P" "| any session, a wait over a minute | one bg wait <name> call with the tool's longest timeout (600000 ms); rc 2 → call it again |"
echo '== 2. the retired words =='
for f in "$B" "$S" "$I" "$P"; do
  for w in '--max 120' '--max 540' 'polaris-runner' 'route --role RUNNER'; do
    printf '%s %s: %s\n' "${f##*/}" "$w" "$(tr -d '\r' < "$f" | grep -cF -e "$w")"
  done
done
