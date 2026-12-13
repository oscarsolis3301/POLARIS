# lead-role — the LEAD role page (ops/contracts/one-decision.md § 8, T-488): 1. `role LEAD` serves
# kit/ops/roles/LEAD.md byte-identical, at most 12,000 bytes (measured as doc-server measures a page:
# wc -c of what `role` prints) and so one page under the 28,000-byte cap; 2. its `##` headings are
# exactly § 8's six, in order; 3. it says what a relay does and never that a relay is a yes;
# 4. every `bash ops/polaris <verb>` it names is a verb the CLI's help lists today.
# Reads kit/ops/ in the tree it runs in; writes nothing outside mktemp.
F="$(mktemp -d)"
trap 'rm -rf "$F"' EXIT
L=kit/ops/roles/LEAD.md
echo '== 1. served, one page =='
bash kit/ops/polaris role LEAD > "$F/out" 2>&1; echo "rc=$?"
cmp -s "$F/out" "$L" && echo 'role LEAD: byte-identical' || echo 'role LEAD: DIFFERS'
b=$(wc -c < "$F/out" | tr -d ' ')
[ "$b" -le 12000 ] && echo 'bytes ≤ 12000: yes' || echo "bytes ≤ 12000: NO ($b)"
echo '== 2. the § 8 headings =='
tr -d '\r' < "$L" | awk '/^```/ { f = !f; next } !f && /^#{1,2} / { print }'
echo '== 3. what a relay does =='
for s in 'recorded, never a grant.' 'It is not the owner'"'"'s yes, and it does not stand in for one.' \
  'recorded, not an approval' 'one typed word, `go`' 'It fails closed' \
  'A relay never writes or extends a plan record and never covers a card.'; do
  tr -d '\r' < "$L" | grep -qF -e "$s" && echo "found: $s" || echo "MISSING: $s"
done
for w in 'relay approves' 'relay unlocks' 'counts as the owner' 'counts as his'; do
  printf '%s: %s\n' "$w" "$(tr -d '\r' < "$L" | grep -ciF -e "$w")"
done
echo '== 4. every command it names exists =='
bash kit/ops/polaris help 2>&1 | awk '/^  [a-z]/ { print $1 }' | sort -u > "$F/verbs"
tr -d '\r' < "$L" | grep -o 'bash ops/polaris [a-z-]*' | awk '{ print $3 }' | sort -u | while read -r v; do
  grep -qx -e "$v" "$F/verbs" && echo "$v: in help" || echo "$v: NOT IN HELP"
done
