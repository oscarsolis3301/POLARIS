# Every tracked kit PowerShell file holds only plain ASCII bytes (contract no-dead-ends, section 17).
# Windows PowerShell 5.1 reads a file with no byte-order mark in the system code page, so one
# non-ASCII character - even a dash in a comment - can be misread, and a project's own test failed
# on exactly that. The count below must stay 0 for every file; a new .ps1 is listed here by itself.
git ls-files 'kit/*.ps1' | LC_ALL=C sort | while IFS= read -r f; do
  echo "$f: $(LC_ALL=C grep -c '[^ -~	]' "$f") line(s) with a non-ASCII byte"
done
