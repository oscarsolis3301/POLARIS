# relay-wording — 7.4.0 one-decision: the kit's text says a relayed yes is recorded and grants
# nothing (ops/contracts/one-decision.md § 9, T-489). 1. the old sentence ("… is not the owner's
# yes" / "… is not theirs") appears nowhere under kit/, even across a line break; 2. the replacement
# sentence stands verbatim, on one line, in MANUAL.md once, PROTOCOL.md once and CONDUCTOR.md twice;
# 3. kit/CLAUDE.md carries the STOP AND ASK line, inside that section; 4. the router still fits.
# Reads kit/ in the tree it runs in; writes nothing.
NEW="A yes relayed from another chat is recorded on the decision with who relayed it (bash ops/polaris defer --answer) and grants nothing by itself: a plan approval or a risk question waits for the owner's own typed word in this chat."
LINE="A decision waits on the board (defer --ask … --option …); the owner answers by typing in this chat; a relayed answer is recorded, never an approval."
echo '== 1. the old sentence is gone =='
# join every file into one line so a sentence wrapped across lines is still caught
for f in $(git ls-files kit | grep '\.md$'); do
  tr -d '\r' < "$f" | tr '\n' ' ' | sed 's/  */ /g' | grep -qiE 'relayed from another chat is not (the owner.s yes|theirs)' && echo "old wording: $f"
done
echo 'old wording search done'
echo '== 2. the replacement sentence =='
for f in kit/ops/MANUAL.md kit/ops/PROTOCOL.md kit/ops/roles/CONDUCTOR.md; do
  printf '%s: %s\n' "${f##*/}" "$(tr -d '\r' < "$f" | grep -cF -e "$NEW")"
done
echo '== 3. the router line =='
tr -d '\r' < kit/CLAUDE.md | awk '/^## /{s=$0} {print s "\t" $0}' | grep -F -e "$LINE" | cut -f1 | sed 's/^/found under: /'
echo '== 4. the router fits =='
[ "$(bash kit/ops/polaris router | tr -d '\r' | wc -c)" -le 8000 ] && echo 'router ≤ 8000: yes' || echo 'router ≤ 8000: NO'
