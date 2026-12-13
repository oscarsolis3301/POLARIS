# lib/selftest/remote.sh — selftest drills: remote syncrace notify upgrade. Bodies verbatim from the pre-split spine;
# spine state reaches them by bash dynamic scoping — NO local declarations in these functions.
drill_remote() {
    # --- v5.11: remote hygiene — done deletes the pushed feat branch; sweep --fix removes strays
    # (T-C is deliberately merged --no-ff, NOT landed: it is the ONE legacy drill proving the
    #  gate's rule-2 fallback — hand merges per MANUAL.md still pass done + remote cleanup.)
    ensure_origin   # T-033: scratch bare origin (self-provisions under --only remote; spine no longer)
    # T-301 (ops/contracts/hour.md § 2): every assertion down to the end of T-059 is about a handoff
    # that PUSHES feat/<ID>, which is `push: wave` now — unset composes to `end` on one machine. Set
    # explicitly here (uncommitted, like T-148's claim: flip) and restored byte-for-byte after.
    if [ -f ops/CONVENTIONS.md ]; then cp ops/CONVENTIONS.md "$T/rm-conv.bak"; else rm -f "$T/rm-conv.bak"; fi
    { grep -v '^push:' ops/CONVENTIONS.md 2>/dev/null || true; printf 'push: wave\n'; } > "$T/rm-conv"
    cp "$T/rm-conv" ops/CONVENTIONS.md; rm -f "$T/rm-conv"
    printf -- '---\nid: T-C\npoints: 1\nwsjf: 4\nowner: null\nbranch: null\nstatus: ready\nfiles_owned:\n  - src/c.txt\nverify: []\n---\n' > ops/board/ready/T-C.md
    "$SELF" claim T-C >/dev/null
    ( cd .polaris/wt/T-C && echo c > src/c.txt && git add -A && git commit -qm ok && "$SELF" handoff T-C >/dev/null )
    git ls-remote --exit-code origin refs/heads/feat/T-C >/dev/null || { echo "REMOTE PUSH FAIL (handoff must push feat branch)"; exit 1; }
    git merge -q --no-ff feat/T-C -m merge
    "$SELF" done T-C >/dev/null
    git ls-remote --exit-code origin refs/heads/feat/T-C >/dev/null 2>&1 && { echo "REMOTE CLEANUP FAIL (done must delete the origin branch)"; exit 1; }
    git push -q origin main:refs/heads/feat/T-C     # resurrect a merged stray, as a pre-5.11 board would have left it
    "$SELF" sweep | grep -q 'REMOTE stray: feat/T-C' || { echo "SWEEP STRAY FAIL"; exit 1; }
    "$SELF" sweep --fix >/dev/null
    git ls-remote --exit-code origin refs/heads/feat/T-C >/dev/null 2>&1 && { echo "SWEEP FIX FAIL (merged stray must be deleted)"; exit 1; }
    # --- v5.13 T-024: sweep flags a MERGED integrate/* branch as a stray (--fix deletes it) but
    # KEEPS a diverged one (tip not in $BASE). Same bare origin as the feat/* drill above.
    git push -q origin main:refs/heads/integrate/2030-01-01                                  # merged wave: tip is in main
    idvg="$(git commit-tree "$(git rev-parse 'main^{tree}')" -p main -m 'diverged wave')"    # a child of main → tip NOT in main
    git push -q origin "$idvg:refs/heads/integrate/2030-02-02"
    "$SELF" sweep > "$T/isweep.out"
    grep -q 'REMOTE stray: integrate/2030-01-01' "$T/isweep.out" || { echo "SWEEP INTEGRATE STRAY FAIL (merged wave must flag)"; exit 1; }
    grep -q 'REMOTE diverged: integrate/2030-02-02' "$T/isweep.out" || { echo "SWEEP INTEGRATE DIVERGED FAIL (unmerged wave must flag)"; exit 1; }
    "$SELF" sweep --fix >/dev/null
    git ls-remote --exit-code origin refs/heads/integrate/2030-01-01 >/dev/null 2>&1 && { echo "SWEEP INTEGRATE FIX FAIL (merged wave must be deleted)"; exit 1; }
    git ls-remote --exit-code origin refs/heads/integrate/2030-02-02 >/dev/null || { echo "SWEEP INTEGRATE KEEP FAIL (diverged wave must be kept)"; exit 1; }
    git push -q origin :refs/heads/integrate/2030-02-02    # clean up so later drills see a bare origin
    # ---- T-059 handoff push resilience (ops/contracts/shared-checkout.md) ----
    # (1) a stray ref literally named `feat` on origin D/F-blocks EVERY feat/<ID> push: handoff must
    # repair it BETWEEN attempts (archive as stray/feat-<sha7>, never delete) and land the push.
    printf -- '---\nid: T-PU\npoints: 1\nwsjf: 4\nowner: null\nbranch: null\nstatus: ready\nfiles_owned:\n  - src/pu.txt\nverify: []\n---\n' > ops/board/ready/T-PU.md
    git push -q origin main:refs/heads/feat
    straysha="$(git rev-parse main)"
    "$SELF" claim T-PU >/dev/null
    ( cd .polaris/wt/T-PU && echo pu > src/pu.txt && git add -A && git commit -qm ok && "$SELF" handoff T-PU > "$T/pu.out" 2>&1 ) \
      || { echo "HANDOFF REPAIR RC FAIL (a stray feat ref must not sink the handoff)"; exit 1; }
    git ls-remote --exit-code origin refs/heads/feat/T-PU >/dev/null || { echo "HANDOFF REPAIR PUSH FAIL (the repaired push must land)"; exit 1; }
    git ls-remote origin refs/heads/feat | grep -q . && { echo "HANDOFF REPAIR STRAY FAIL (origin's stray feat must be archived away)"; exit 1; }
    git ls-remote --exit-code origin "refs/heads/stray/feat-$(printf '%.7s' "$straysha")" >/dev/null \
      || { echo "HANDOFF REPAIR ARCHIVE FAIL (the stray must be RENAMED to stray/feat-<sha7>, never deleted)"; exit 1; }
    grep -q 'push failed' "$T/pu.out" && { echo "HANDOFF REPAIR DEGRADE FAIL (a repaired push must not report failure)"; exit 1; }
    git merge -q --no-ff feat/T-PU -m merge
    "$SELF" done T-PU >/dev/null
    git push -q origin ":refs/heads/stray/feat-$(printf '%.7s' "$straysha")"   # bare origin for later drills
    # (2) a push that keeps failing DEGRADES: 3 attempts, then the board move PROCEEDS with the
    # contract's ⚠ Note + a push-fail event — a finished task is never stranded in active/ again.
    # (refs/heads/feat/T-PF/x on origin D/F-blocks pushing feat/T-PF while polaris/board still syncs.)
    printf -- '---\nid: T-PF\npoints: 1\nwsjf: 4\nowner: null\nbranch: null\nstatus: ready\nfiles_owned:\n  - src/pf.txt\nverify: []\n---\n## Notes\n' > ops/board/ready/T-PF.md
    git push -q origin main:refs/heads/feat/T-PF/x
    "$SELF" claim T-PF >/dev/null
    ( cd .polaris/wt/T-PF && echo pf > src/pf.txt && git add -A && git commit -qm ok && "$SELF" handoff T-PF > "$T/pf.out" 2>&1 ) \
      || { echo "HANDOFF DEGRADE RC FAIL (a failing push must not strand the task in active/)"; exit 1; }
    [ -f ops/board/review/T-PF.md ] || { echo "HANDOFF DEGRADE MOVE FAIL (the board move must proceed)"; exit 1; }
    grep -qxF -- '- ⚠ push failed at handoff — feat/T-PF is local-only; land merges the local branch' ops/board/review/T-PF.md \
      || { echo "HANDOFF DEGRADE NOTE FAIL (the contract Note must append to the task)"; exit 1; }
    grep -q '"ev":"push-fail","id":"T-PF"' ops/board/EVENTS.ndjson || { echo "HANDOFF DEGRADE EVENT FAIL (evt push-fail must emit)"; exit 1; }
    grep -q 'local-only' "$T/pf.out" || { echo "HANDOFF DEGRADE SAY FAIL (the degrade must say so)"; exit 1; }
    git ls-remote origin refs/heads/feat/T-PF | grep -q . && { echo "HANDOFF DEGRADE PUSH FAIL (feat/T-PF must stay local-only)"; exit 1; }
    git push -q origin ":refs/heads/feat/T-PF/x"
    git merge -q --no-ff feat/T-PF -m merge
    "$SELF" done T-PF >/dev/null
    # ---- end T-059 handoff push resilience ----
    if [ -f "$T/rm-conv.bak" ]; then cp "$T/rm-conv.bak" ops/CONVENTIONS.md; else rm -f ops/CONVENTIONS.md; fi
    rm -f "$T/rm-conv.bak"
    # (c) T-301: push unset (→ end on one machine) — the handoff pushes nothing: origin gains no
    # feat/<ID>, no ⚠ Note lands on the task and no push-fail event is logged.
    printf -- '---\nid: T-PE\npoints: 1\nwsjf: 4\nowner: null\nbranch: null\nstatus: ready\nfiles_owned:\n  - src/pe.txt\nverify: []\n---\n## Notes\n' > ops/board/ready/T-PE.md
    "$SELF" claim T-PE >/dev/null
    ( cd .polaris/wt/T-PE && echo pe > src/pe.txt && git add -A && git commit -qm ok && "$SELF" handoff T-PE > "$T/pe.out" 2>&1 ) \
      || { cat "$T/pe.out"; echo "PUSH END RC FAIL (a handoff under push: end must succeed)"; exit 1; }
    [ -f ops/board/review/T-PE.md ] || { cat "$T/pe.out"; echo "PUSH END MOVE FAIL (the board move must happen)"; exit 1; }
    git ls-remote origin refs/heads/feat/T-PE | grep -q . && { echo "PUSH END PUSH FAIL (push: end must leave origin without feat/T-PE)"; exit 1; }
    grep -q '"ev":"push-fail","id":"T-PE"' ops/board/EVENTS.ndjson && { echo "PUSH END EVENT FAIL (no push was tried, so no push-fail)"; exit 1; }
    grep -q 'push failed' "$T/pe.out" ops/board/review/T-PE.md && { cat "$T/pe.out"; echo "PUSH END NOTE FAIL (no ⚠ push note under push: end)"; exit 1; }
    git merge -q --no-ff feat/T-PE -m merge
    "$SELF" done T-PE >/dev/null
    rm -f "$T/pe.out"
    # ---- T-304 the one push (ops/contracts/hour.md § 2) ----
    # A `git` stand-in first on PATH (the T-285 pattern, drill_autoupdate case 10) logs every `push`
    # whose arguments name anything but polaris/board — the board keeps syncing as it goes and is
    # never part of the one push — then hands the call to the real git, resolved BEFORE PATH changes.
    # PATH changes for the counted calls only; the heavy slot lives in the scratch dir, never ~/.claude.
    rm -rf "$T/T-304"; rm4_gd="$T/T-304/git"; mkdir -p "$rm4_gd"
    command -v git > "$rm4_gd/real"
    cat > "$rm4_gd/git" <<'RM4GIT'
#!/bin/sh
d="$(dirname "$0")"; s=""; sk=0; b=0
for x in "$@"; do
  if [ "$sk" = 1 ]; then sk=0; continue; fi
  case "$x" in -C|-c) sk=1;; -*) ;; *) s="$x"; break;; esac
done
for x in "$@"; do case "$x" in *polaris/board*) b=1;; esac; done
[ "$s" = push ] && [ "$b" = 0 ] && printf '%s\n' "$*" >> "$d/pushes"
exec "$(cat "$d/real")" "$@"
RM4GIT
    chmod +x "$rm4_gd/git"
    rm4_p="$rm4_gd:$PATH"; rm4_hd="${POLARIS_HEAVY_DIR:-}"; export POLARIS_HEAVY_DIR="$T/T-304/heavy"
    rm4_gcd="$(git rev-parse --git-common-dir)"
    # finish must be able to go green: the lanes above handed off seconds before their done, so their
    # worktrees still beat — say those sessions are gone, and let the shipped tidy reap them.
    for rm4_f in ops/board/done/*.md; do [ -e "$rm4_f" ] || break
      rm -f "$rm4_gcd/worktrees/$(basename "$rm4_f" .md)/polaris-beat"
    done
    "$SELF" sweep --fix >/dev/null 2>&1 || true
    for rm4_f in ops/board/done/*.md; do [ -e "$rm4_f" ] || break
      git branch -q -D "feat/$(basename "$rm4_f" .md)" 2>/dev/null || true
    done
    [ -f ops/SPRINT.md ] && cp ops/SPRINT.md "$T/T-304/sprint.bak" || rm -f "$T/T-304/sprint.bak"
    # (a) push unset (→ end on one machine): handoff, land, seal and done leave origin's refs alone
    printf '# SPRINT 30 — push end drill  capacity: 5\n' > ops/SPRINT.md   # moved set: disk-only, ignored on base
    printf -- '---\nid: T-PN\npoints: 1\nwsjf: 4\nowner: null\nbranch: null\nstatus: ready\nfiles_owned:\n  - src/pn.txt\nverify: []\n---\n' > ops/board/ready/T-PN.md
    "$SELF" claim T-PN >/dev/null
    rm4_refs="$(git ls-remote origin | grep -v polaris/board | sort)"
    ( cd .polaris/wt/T-PN && echo pn > src/pn.txt && git add -A && git commit -qm ok && PATH="$rm4_p" "$SELF" handoff T-PN > "$T/T-304/a1.out" 2>&1 ) \
      || { cat "$T/T-304/a1.out"; echo "ONE PUSH HANDOFF FAIL"; exit 1; }
    git checkout -q -b integrate/2030-03-03
    PATH="$rm4_p" "$SELF" land T-PN > "$T/T-304/a2.out" 2>&1 || { cat "$T/T-304/a2.out"; echo "ONE PUSH LAND FAIL"; exit 1; }
    PATH="$rm4_p" "$SELF" seal 2030-03-03 > "$T/T-304/a3.out" 2>&1 || { cat "$T/T-304/a3.out"; echo "ONE PUSH SEAL FAIL"; exit 1; }
    grep -qxF '   seal: kept on this machine — finish pushes base and tags in one push (push: end)' "$T/T-304/a3.out" \
      || { cat "$T/T-304/a3.out"; echo "ONE PUSH SEAL NOTE FAIL (push: end seals say the code stays here)"; exit 1; }
    git checkout -q main
    rm -f "$rm4_gcd/worktrees/T-PN/polaris-beat"
    PATH="$rm4_p" "$SELF" done T-PN > "$T/T-304/a4.out" 2>&1 || { cat "$T/T-304/a4.out"; echo "ONE PUSH DONE FAIL"; exit 1; }
    [ ! -s "$rm4_gd/pushes" ] || { cat "$rm4_gd/pushes"; echo "ONE PUSH EARLY FAIL (under push: end nothing but the board reaches origin before finish)"; exit 1; }
    [ "$(git ls-remote origin | grep -v polaris/board | sort)" = "$rm4_refs" ] || { echo "ONE PUSH REFS FAIL (origin's refs moved before finish)"; exit 1; }
    "$SELF" status > "$T/T-304/a5.out" 2>&1 || { cat "$T/T-304/a5.out"; echo "ONE PUSH STATUS RC FAIL"; exit 1; }
    grep -qE '^   on this machine only: [0-9]+ commit\(s\) — finish pushes them in one push \(push: end\)$' "$T/T-304/a5.out" \
      || { cat "$T/T-304/a5.out"; echo "ONE PUSH STATUS LINE FAIL (status names what is still on this machine)"; exit 1; }
    PATH="$rm4_p" "$SELF" finish > "$T/T-304/a6.out" 2>&1 || { cat "$T/T-304/a6.out"; echo "ONE PUSH FINISH RC FAIL"; exit 1; }
    [ "$(grep -c . "$rm4_gd/pushes" 2>/dev/null)" = 1 ] || { cat "$rm4_gd/pushes" "$T/T-304/a6.out"; echo "ONE PUSH COUNT FAIL (finish makes exactly ONE push)"; exit 1; }
    grep -q -- '--atomic' "$rm4_gd/pushes" && grep -qF "$(git rev-parse main):refs/heads/main" "$rm4_gd/pushes" && grep -qF 'refs/tags/sprint/30' "$rm4_gd/pushes" \
      || { cat "$rm4_gd/pushes"; echo "ONE PUSH CARGO FAIL (one atomic push carrying base and the sprint tag)"; exit 1; }
    grep -qE '^✅ pushed: [0-9]+ commit\(s\) and [0-9]+ tag\(s\) to origin in one push$' "$T/T-304/a6.out" \
      || { cat "$T/T-304/a6.out"; echo "ONE PUSH GREEN LINE FAIL"; exit 1; }
    [ "$(git ls-remote origin refs/heads/main | cut -f1)" = "$(git rev-parse main)" ] || { echo "ONE PUSH BASE FAIL (origin's base equals local after finish)"; exit 1; }
    [ "$(git ls-remote origin refs/tags/sprint/30 | cut -f1)" = "$(git rev-parse refs/tags/sprint/30)" ] || { echo "ONE PUSH TAG FAIL (the sprint tag reached origin)"; exit 1; }
    "$SELF" status > "$T/T-304/a7.out" 2>&1
    grep -q 'on this machine only' "$T/T-304/a7.out" && { cat "$T/T-304/a7.out"; echo "ONE PUSH STATUS AFTER FAIL (nothing is left on this machine)"; exit 1; }
    rm -f "$rm4_gd/pushes"
    PATH="$rm4_p" "$SELF" finish > "$T/T-304/a8.out" 2>&1 || { cat "$T/T-304/a8.out"; echo "ONE PUSH REFINISH RC FAIL"; exit 1; }
    [ ! -s "$rm4_gd/pushes" ] || { cat "$rm4_gd/pushes"; echo "ONE PUSH REFINISH FAIL (a second finish has nothing to push)"; exit 1; }
    # (b) push: wave — each seal makes exactly ONE push carrying base and its tag; the second wave of
    # the sprint moves the tag, so it rides as a compare-and-swap. Committed (land and seal park a
    # dirty tracked file), restored and committed back after, with the file's tracked state kept.
    rm4_trk=0; git ls-files --error-unmatch ops/CONVENTIONS.md >/dev/null 2>&1 && rm4_trk=1
    if [ -f ops/CONVENTIONS.md ]; then cp ops/CONVENTIONS.md "$T/T-304/conv.bak"; else rm -f "$T/T-304/conv.bak"; fi
    { grep -v '^push:' ops/CONVENTIONS.md 2>/dev/null || true; printf 'push: wave\n'; } > "$T/T-304/conv"
    cp "$T/T-304/conv" ops/CONVENTIONS.md
    git add -f ops/CONVENTIONS.md; git commit -qm 'drill: push wave'
    printf '# SPRINT 31 — push wave drill  capacity: 5\n' > ops/SPRINT.md
    for rm4_i in 4 5; do
      printf -- '---\nid: T-PW%s\npoints: 1\nwsjf: 4\nowner: null\nbranch: null\nstatus: ready\nfiles_owned:\n  - src/pw%s.txt\nverify: []\n---\n' "$rm4_i" "$rm4_i" > "ops/board/ready/T-PW$rm4_i.md"
      "$SELF" claim "T-PW$rm4_i" >/dev/null
      ( cd ".polaris/wt/T-PW$rm4_i" && echo pw > "src/pw$rm4_i.txt" && git add -A && git commit -qm ok && "$SELF" handoff "T-PW$rm4_i" > "$T/T-304/b1.out" 2>&1 ) \
        || { cat "$T/T-304/b1.out"; echo "ONE PUSH WAVE HANDOFF FAIL ($rm4_i)"; exit 1; }
      git checkout -q -b "integrate/2030-03-0$rm4_i"
      "$SELF" land "T-PW$rm4_i" > "$T/T-304/b2.out" 2>&1 || { cat "$T/T-304/b2.out"; echo "ONE PUSH WAVE LAND FAIL ($rm4_i)"; exit 1; }
      rm -f "$rm4_gd/pushes"
      PATH="$rm4_p" "$SELF" seal "2030-03-0$rm4_i" > "$T/T-304/b3.out" 2>&1 || { cat "$T/T-304/b3.out"; echo "ONE PUSH WAVE SEAL FAIL ($rm4_i)"; exit 1; }
      [ "$(grep -c . "$rm4_gd/pushes" 2>/dev/null)" = 1 ] || { cat "$rm4_gd/pushes" "$T/T-304/b3.out"; echo "ONE PUSH WAVE COUNT FAIL ($rm4_i: a wave seal makes exactly ONE push)"; exit 1; }
      grep -q -- '--atomic' "$rm4_gd/pushes" && grep -qF 'refs/heads/main:refs/heads/main' "$rm4_gd/pushes" && grep -qF 'refs/tags/sprint/31' "$rm4_gd/pushes" \
        || { cat "$rm4_gd/pushes"; echo "ONE PUSH WAVE CARGO FAIL ($rm4_i: base and tag ride together)"; exit 1; }
      if [ "$rm4_i" = 5 ]; then
        grep -qF -- '--force-with-lease=refs/tags/sprint/31:' "$rm4_gd/pushes" || { cat "$rm4_gd/pushes"; echo "ONE PUSH WAVE LEASE FAIL (a moved tag rides as a compare-and-swap)"; exit 1; }
      fi
      [ "$(git ls-remote origin refs/heads/main | cut -f1)" = "$(git rev-parse main)" ] \
        && [ "$(git ls-remote origin refs/tags/sprint/31 | cut -f1)" = "$(git rev-parse refs/tags/sprint/31)" ] \
        || { echo "ONE PUSH WAVE ORIGIN FAIL ($rm4_i: origin holds base and tag after the seal)"; exit 1; }
      git checkout -q main
      rm -f "$rm4_gcd/worktrees/T-PW$rm4_i/polaris-beat"
      "$SELF" done "T-PW$rm4_i" >/dev/null || { echo "ONE PUSH WAVE DONE FAIL ($rm4_i)"; exit 1; }
      git branch -q -D "integrate/2030-03-0$rm4_i" 2>/dev/null || true
    done
    if [ -f "$T/T-304/conv.bak" ]; then cp "$T/T-304/conv.bak" ops/CONVENTIONS.md; else rm -f ops/CONVENTIONS.md; fi
    if [ "$rm4_trk" = 1 ]; then git add -A -f ops/CONVENTIONS.md; else git rm -q --cached --ignore-unmatch ops/CONVENTIONS.md; fi
    git commit -qm 'drill: push wave restored'
    if [ -f "$T/T-304/sprint.bak" ]; then cp "$T/T-304/sprint.bak" ops/SPRINT.md; else rm -f ops/SPRINT.md; fi
    if [ -n "$rm4_hd" ]; then export POLARIS_HEAVY_DIR="$rm4_hd"; else unset POLARIS_HEAVY_DIR; fi   # back to the selftest's scratch slot, never the real one
    rm -rf "$T/T-304"
    # ---- end T-304 the one push ----
    # ---- T-148 board_pull (ops/contracts/first-run.md § 5): the READ side of claim: claim-branch ----
    # Two checkouts of one origin. The second claims (its sync_board pushes the board ref); the first's
    # status must FETCH it: active/ gains the task, the throttle stamp appears, the local ref lands on
    # origin's tip. Then POLARIS_BOARD_PULL=0 keeps a later remote move stale; a plain status applies the
    # move at the NEW path only (never twice); a stamp seconds old skips the fetch; a diverged local ref
    # earns the pinned ⚠ note and not one file moves. rc + files, never prose alone (T-089). claim: is
    # flipped UNCOMMITTED in both checkouts and the fixture's CONVENTIONS.md is restored byte-for-byte
    # (or left absent) before the next step — every other drill runs under local-lock, and must.
    if [ -f ops/CONVENTIONS.md ]; then cp ops/CONVENTIONS.md "$T/bp-conv.bak"; else rm -f "$T/bp-conv.bak"; fi
    { grep -v '^claim:' ops/CONVENTIONS.md 2>/dev/null || true; printf 'claim: claim-branch\n'; } > "$T/bp-conv"
    cp "$T/bp-conv" ops/CONVENTIONS.md
    rm -rf "$T/T-148"; mkdir -p "$T/T-148"
    git clone -q -b main "$T/origin.git" "$T/T-148/clone" 2>/dev/null     # -b: the bare origin's HEAD names no branch
    ( set -e; cd "$T/T-148/clone"; git config user.email c@c; git config user.name c
      mkdir -p ops; cp "$T/bp-conv" ops/CONVENTIONS.md
      "$SELF" doctor > "$T/bp-doc.out" 2>&1 || { cat "$T/bp-doc.out"; echo "BOARD PULL CLONE DOCTOR FAIL"; exit 1; }   # materializes ops/board/ from origin's ref
      [ -d ops/board/ready ] || { echo "BOARD PULL CLONE SHAPE FAIL (doctor must materialize the clone's board)"; exit 1; }
      printf -- '---\nid: T-BP\npoints: 1\nwsjf: 4\nowner: null\nbranch: null\nstatus: ready\nfiles_owned:\n  - src/bp.txt\nverify: []\n---\n' > ops/board/ready/T-BP.md
      "$SELF" claim T-BP > "$T/bp-claim.out" 2>&1 || { cat "$T/bp-claim.out"; echo "BOARD PULL CLONE CLAIM FAIL (a claim-branch claim in the second checkout must land)"; exit 1; } ) || exit 1
    [ "$(git ls-remote origin refs/heads/polaris/board | cut -f1)" != "$(git rev-parse refs/heads/polaris/board)" ] \
      || { echo "BOARD PULL SETUP FAIL (the other checkout's claim must move origin's board ref ahead of ours)"; exit 1; }
    rm -f .polaris/board-pulled
    "$SELF" status > "$T/bp1.out" 2>&1 || { cat "$T/bp1.out"; echo "BOARD PULL STATUS RC FAIL"; exit 1; }
    [ -f ops/board/active/T-BP.md ] || { echo "BOARD PULL FF FAIL (a task claimed on the other machine must appear under active/)"; exit 1; }
    [ -f .polaris/board-pulled ] || { echo "BOARD PULL STAMP FAIL (.polaris/board-pulled must exist after an attempt)"; exit 1; }
    [ "$(git ls-remote origin refs/heads/polaris/board | cut -f1)" = "$(git rev-parse refs/heads/polaris/board)" ] \
      || { echo "BOARD PULL REF FAIL (the local board ref must fast-forward to origin's tip)"; exit 1; }
    grep -q 'board pulled: [0-9][0-9]* commit(s) from origin (claim-branch)' "$T/bp1.out" || { echo "BOARD PULL SAY FAIL (the pull must say so)"; exit 1; }
    # the other machine moves it back to ready/ — env-skipped, the column stays stale and the ref stays put
    ( cd "$T/T-148/clone" && "$SELF" release T-BP --to ready -m drill >/dev/null 2>&1 ) || { echo "BOARD PULL CLONE RELEASE FAIL"; exit 1; }
    bptip="$(git rev-parse refs/heads/polaris/board)"
    rm -f .polaris/board-pulled
    POLARIS_BOARD_PULL=0 "$SELF" status >/dev/null 2>&1 || { echo "BOARD PULL SKIP RC FAIL"; exit 1; }
    [ -f ops/board/active/T-BP.md ] && [ ! -f ops/board/ready/T-BP.md ] && [ "$(git rev-parse refs/heads/polaris/board)" = "$bptip" ] \
      || { echo "BOARD PULL SKIP FAIL (POLARIS_BOARD_PULL=0 must leave board and ref exactly as they were)"; exit 1; }
    # a plain status applies the move: the task sits at its NEW path only — the old path is unlinked
    rm -f .polaris/board-pulled
    "$SELF" status >/dev/null 2>&1 || { echo "BOARD PULL MOVE RC FAIL"; exit 1; }
    [ -f ops/board/ready/T-BP.md ] && [ ! -f ops/board/active/T-BP.md ] \
      || { echo "BOARD PULL MOVE FAIL (a task moved between columns on origin must show up ONCE, at the new path)"; exit 1; }
    # throttle: the stamp is seconds old, so the other machine's next move is not fetched yet
    ( cd "$T/T-148/clone" && "$SELF" claim T-BP >/dev/null 2>&1 ) || { echo "BOARD PULL CLONE RECLAIM FAIL"; exit 1; }
    "$SELF" status >/dev/null 2>&1 || { echo "BOARD PULL THROTTLE RC FAIL"; exit 1; }
    [ -f ops/board/ready/T-BP.md ] && [ ! -f ops/board/active/T-BP.md ] \
      || { echo "BOARD PULL THROTTLE FAIL (a stamp under 60s old must skip the fetch)"; exit 1; }
    # diverged: a local-only board commit beside origin's newer tip → the pinned note, no write, ref untouched
    bptip="$(git rev-parse refs/heads/polaris/board)"
    bpdvg="$(git commit-tree "$bptip^{tree}" -p "$bptip" -m 'chore(board): local-only, never pushed')"
    git update-ref refs/heads/polaris/board "$bpdvg" "$bptip"
    rm -f .polaris/board-pulled
    "$SELF" status > "$T/bp3.out" 2>&1 || { cat "$T/bp3.out"; echo "BOARD PULL DIVERGED RC FAIL (a diverged board must not fail status)"; exit 1; }
    grep -q 'board diverged from origin' "$T/bp3.out" || { echo "BOARD PULL DIVERGED NOTE FAIL (the ⚠ note must print)"; exit 1; }
    [ -f ops/board/ready/T-BP.md ] && [ ! -f ops/board/active/T-BP.md ] && [ "$(git rev-parse refs/heads/polaris/board)" = "$bpdvg" ] \
      || { echo "BOARD PULL DIVERGED WRITE FAIL (a diverged board must be left exactly as it was)"; exit 1; }
    # restore: drop the local-only commit, let one more pull fast-forward, then take the drill's task off the board
    git update-ref refs/heads/polaris/board "$bptip" "$bpdvg"
    rm -f .polaris/board-pulled
    "$SELF" status >/dev/null 2>&1 || { echo "BOARD PULL RESTORE RC FAIL"; exit 1; }
    [ -f ops/board/active/T-BP.md ] && [ ! -f ops/board/ready/T-BP.md ] || { echo "BOARD PULL RESTORE FAIL (the fast-forward must land once the divergence is lifted)"; exit 1; }
    rm -f ops/board/active/T-BP.md .polaris/board-pulled
    git push -q origin ":refs/heads/claim/T-BP" 2>/dev/null || true
    rm -rf "$T/T-148"
    if [ -f "$T/bp-conv.bak" ]; then cp "$T/bp-conv.bak" ops/CONVENTIONS.md; else rm -f ops/CONVENTIONS.md; fi
    # ---- end T-148 board_pull ----
}
drill_syncrace() {
    ensure_origin   # T-033: --only syncrace skips the remote drill above — self-provision origin (+ polaris/board)
    # ============ T-020 quiet-board sync race (EVENTS union — ops/contracts/quiet-board.md) ============
    # origin/polaris/board moves AHEAD with a foreign machine's EVENTS line; the next local
    # mutation's push is rejected → sync_board must union the line into the on-disk file,
    # re-parent on the fetched tip, and land the push — no line lost to the race.
    git clone -q "$T/origin.git" "$T/peer" 2>/dev/null   # bare origin's HEAD names no branch — harmless
    ( cd "$T/peer" && git config user.email p@p && git config user.name p
      ptip="$(git rev-parse origin/polaris/board)"
      git cat-file -p "$ptip:ops/board/EVENTS.ndjson" > "$T/peer.ev"
      printf '{"ts":1,"ev":"claim","id":"T-PEER","who":"peer","note":""}\n' >> "$T/peer.ev"
      pblob="$(git hash-object -w "$T/peer.ev" 2>/dev/null)"
      GIT_INDEX_FILE="$T/peer.idx" git read-tree "$ptip"
      GIT_INDEX_FILE="$T/peer.idx" git update-index --add --cacheinfo "100644,$pblob,ops/board/EVENTS.ndjson"
      ptree="$(GIT_INDEX_FILE="$T/peer.idx" git write-tree)"
      pnew="$(git commit-tree "$ptree" -p "$ptip" -m 'chore(board): peer claim')"
      git push -q origin "$pnew:refs/heads/polaris/board" ) || { echo "SYNC RACE SETUP FAIL"; exit 1; }
    printf -- '---\nid: T-Q\npoints: 1\nwsjf: 4\nowner: null\nbranch: null\nstatus: ready\nfiles_owned:\n  - src/q.txt\nverify: []\n---\n' > ops/board/ready/T-Q.md
    "$SELF" claim T-Q >/dev/null || { echo "SYNC RACE CLAIM FAIL (rejected push must recover via union + re-parent)"; exit 1; }
    grep -q '"id":"T-PEER"' ops/board/EVENTS.ndjson || { echo "SYNC UNION FAIL (remote-only EVENTS line must append locally)"; exit 1; }
    [ "$(git ls-remote origin refs/heads/polaris/board | cut -f1)" = "$(git rev-parse refs/heads/polaris/board)" ] \
      || { echo "SYNC PUSH FAIL (local polaris/board must land on origin)"; exit 1; }
    git log -1 --format=%s refs/heads/polaris/board | grep -qx 'chore(board): claim T-Q' || { echo "SYNC SUBJECT FAIL (re-parented commit must keep its subject)"; exit 1; }
    "$SELF" release T-Q --to ready -m drill >/dev/null
    rm -f ops/board/ready/T-Q.md
    # ============ end T-020 quiet-board sync race ============
}
drill_notify() {
    # ================== v5.13 notify v2 drills (hands-free-knobs) ==================
    # shim listed in help · no notify: configured → rc 0 and SILENT · unknown/missing kind (and a
    # missing required ID) → usage error, rc≠0
    "$SELF" help | grep -q 'notify-gate' || { echo "USAGE FAIL: notify-gate missing from help"; exit 1; }
    "$SELF" notify-gate plan > "$T/ng.out" 2>&1 || { echo "NOTIFY-GATE RC FAIL (no hook must rc 0)"; exit 1; }
    [ -s "$T/ng.out" ] && { echo "NOTIFY-GATE SILENCE FAIL (no hook must print nothing)"; exit 1; }
    "$SELF" notify-gate bogus >/dev/null 2>&1 && { echo "NOTIFY-GATE KIND FAIL (unknown kind must rc!=0)"; exit 1; }
    "$SELF" notify-gate >/dev/null 2>&1 && { echo "NOTIFY-GATE KIND FAIL (missing kind must rc!=0)"; exit 1; }
    "$SELF" notify-gate risk >/dev/null 2>&1 && { echo "NOTIFY-GATE ID FAIL (risk without ID must rc!=0)"; exit 1; }
    # a notify: hook that logs its env as EV/SEVERITY/ID/NOTE lines. The shim BACKGROUNDS the
    # hook, so every assertion polls for its line (bounded, ≤2s) — never races it.
    # Hermetic (selftest-sharding.md v1.1, T-254): keep the entry bytes of CONVENTIONS.md (or the
    # fact that it was absent) and the blob main holds for it, so the teardown puts exactly that back.
    if [ -f ops/CONVENTIONS.md ]; then cp ops/CONVENTIONS.md "$T/ng-conv.bak"; else rm -f "$T/ng-conv.bak"; fi
    ng_blob="$(git rev-parse -q --verify HEAD:ops/CONVENTIONS.md || true)"
    printf 'notify: printf "%%s/%%s/%%s/%%s\\n" "$POLARIS_EV" "$POLARIS_SEVERITY" "$POLARIS_ID" "$POLARIS_NOTE" >> %s\n' "$T/notify.log" > ops/CONVENTIONS.md
    git add ops/CONVENTIONS.md; git commit -qm notify-hook   # this file only: -A would sweep a neighbour's stray change into main
    evn="$(wc -l < ops/board/EVENTS.ndjson)"
    "$SELF" notify-gate plan
    "$SELF" notify-gate risk T-42
    "$SELF" notify-gate question T-43
    "$SELF" notify-gate done
    ngwait '^waiting/gate//plan-gate$' || { echo "NOTIFY-GATE PLAN FAIL (waiting/gate env line missing)"; exit 1; }
    ngwait '^waiting/gate/T-42/risk-approval$' || { echo "NOTIFY-GATE RISK FAIL (waiting/gate/<ID> env line missing)"; exit 1; }
    ngwait '^waiting/gate/T-43/builder-question$' || { echo "NOTIFY-GATE QUESTION FAIL"; exit 1; }
    ngwait '^run-done/done//run-done$' || { echo "NOTIFY-GATE DONE FAIL (run-done/done env line missing)"; exit 1; }
    [ "$(wc -l < ops/board/EVENTS.ndjson)" = "$evn" ] || { echo "NOTIFY-GATE EVENTS FAIL (shim must never append EVENTS.ndjson)"; exit 1; }
    [ -z "$(git status --porcelain)" ] || { echo "NOTIFY-GATE CLEAN FAIL (shim must never touch the work tree)"; exit 1; }
    # blocked is a distinct board event: --to blocked → ev "blocked" + SEVERITY=gate at the hook ·
    # an ordinary event (claim) carries SEVERITY=info · --to ready keeps ev "release" · `why`
    # surfaces blocked lines as bounce history
    printf -- '---\nid: T-D\npoints: 1\nwsjf: 4\nowner: null\nbranch: null\nstatus: ready\nfiles_owned:\n  - src/d.txt\nverify: []\n---\n' > ops/board/ready/T-D.md
    "$SELF" claim T-D >/dev/null
    ngwait '^claim/info/T-D/' || { echo "SEVERITY INFO FAIL (ordinary event must export SEVERITY=info)"; exit 1; }
    "$SELF" release T-D --to blocked -m stuck >/dev/null
    grep -q '"ev":"blocked","id":"T-D"' ops/board/EVENTS.ndjson || { echo "BLOCKED EVENT FAIL (--to blocked must emit ev blocked)"; exit 1; }
    ngwait '^blocked/gate/T-D/' || { echo "SEVERITY GATE FAIL (blocked must export SEVERITY=gate)"; exit 1; }
    "$SELF" why T-D | grep -q 'ago  blocked' || { echo "WHY BLOCKED FAIL (why must surface blocked telemetry lines)"; exit 1; }
    printf -- '---\nid: T-E\npoints: 1\nwsjf: 4\nowner: null\nbranch: null\nstatus: ready\nfiles_owned:\n  - src/e.txt\nverify: []\n---\n' > ops/board/ready/T-E.md
    "$SELF" claim T-E >/dev/null
    "$SELF" release T-E --to ready -m drill >/dev/null
    grep -q '"ev":"release","id":"T-E"' ops/board/EVENTS.ndjson || { echo "RELEASE EVENT FAIL (--to ready must keep ev release)"; exit 1; }
    grep -q '"ev":"blocked","id":"T-E"' ops/board/EVENTS.ndjson && { echo "RELEASE EVENT FAIL (--to ready must not emit blocked)"; exit 1; }
    rm -f ops/board/blocked/T-D.md ops/board/ready/T-E.md
    # doctor knob awareness: explicit knob beats autonomy: trusted, trusted fills the unset
    # knobs, unknown values warn and behave as the default
    printf 'autonomy: trusted\nplan_gate: confirm\ndrain: bogus\n' > ops/CONVENTIONS.md
    "$SELF" doctor > "$T/doc.out" 2>&1 || { echo "DOCTOR KNOB RC FAIL"; exit 1; }
    grep -q 'plan_gate=confirm' "$T/doc.out" || { echo "KNOB PRECEDENCE FAIL (explicit knob must beat autonomy: trusted)"; exit 1; }
    grep -q 'builder_questions=default-safe' "$T/doc.out" || { echo "KNOB TRUSTED FAIL (autonomy: trusted must fill unset knobs)"; exit 1; }
    grep -q "drain: 'bogus' unknown" "$T/doc.out" || { echo "KNOB WARN FAIL (unknown value must warn + behave as default)"; exit 1; }
    # v6.0 THE FLIP (hands-free-knobs.md § v2), the release's whole claim and the one thing prose
    # cannot hold: an UNSET knob now composes the autonomous defaults, and `autonomy: standard` is
    # the one-line opt-out that restores 5.13's confirm/ask/confirm exactly.
    : > ops/CONVENTIONS.md
    "$SELF" doctor > "$T/doc-def.out" 2>&1 || { echo "DOCTOR DEFAULT RC FAIL"; exit 1; }
    grep -q 'plan_gate=auto · builder_questions=default-safe · evolve_apply=auto-reversible' "$T/doc-def.out" \
      || { echo "KNOB DEFAULT FAIL (an empty CONVENTIONS must compose the 6.0 autonomous defaults)"; exit 1; }
    printf 'autonomy: standard\n' > ops/CONVENTIONS.md
    "$SELF" doctor > "$T/doc-std.out" 2>&1 || { echo "DOCTOR STANDARD RC FAIL"; exit 1; }
    grep -q 'plan_gate=confirm · builder_questions=ask · evolve_apply=confirm' "$T/doc-std.out" \
      || { echo "KNOB STANDARD FAIL (autonomy: standard must restore confirm/ask/confirm)"; exit 1; }
    # precedence's OTHER direction: an explicit knob beats `autonomy: standard` too, and standard
    # still fills the rest (the first assertion above proves explicit beating `trusted`)
    printf 'autonomy: standard\nplan_gate: auto\n' > ops/CONVENTIONS.md
    "$SELF" doctor > "$T/doc-mix.out" 2>&1 || { echo "DOCTOR MIX RC FAIL"; exit 1; }
    grep -q 'plan_gate=auto · builder_questions=ask · evolve_apply=confirm' "$T/doc-mix.out" \
      || { echo "KNOB PRECEDENCE FAIL (an explicit knob must beat autonomy: standard, both directions)"; exit 1; }
    # A TYPO MUST NEVER GRANT AUTONOMY. An unknown value on an individual knob falls back to that
    # knob's STANDARD value — even under `autonomy: trusted`, where both the dial AND the 6.0
    # default would otherwise say auto. Mistakes degrade toward asking the human, never toward
    # acting without them (v2 fails SAFE, deliberately diverging from v1's fail-to-default).
    printf 'autonomy: trusted\nplan_gate: bogus\nbuilder_questions: bogus\nevolve_apply: bogus\n' > ops/CONVENTIONS.md
    "$SELF" doctor > "$T/doc-typo.out" 2>&1 || { echo "DOCTOR TYPO RC FAIL"; exit 1; }
    grep -q 'plan_gate=confirm · builder_questions=ask · evolve_apply=confirm' "$T/doc-typo.out" \
      || { echo "KNOB TYPO FAIL (an unknown knob value must fail SAFE to standard, never grant autonomy)"; exit 1; }
    grep -q "plan_gate: 'bogus' unknown" "$T/doc-typo.out" || { echo "KNOB TYPO WARN FAIL (the safe fallback must say so)"; exit 1; }
    grep -q "builder_questions: 'bogus' unknown" "$T/doc-typo.out" || { echo "KNOB TYPO WARN FAIL (builder_questions)"; exit 1; }
    grep -q "evolve_apply: 'bogus' unknown" "$T/doc-typo.out" || { echo "KNOB TYPO WARN FAIL (evolve_apply)"; exit 1; }
    # ...and a typo in the DIAL itself degrades the same way: standard, never the autonomous default
    printf 'autonomy: trustd\n' > ops/CONVENTIONS.md
    "$SELF" doctor > "$T/doc-dial.out" 2>&1 || { echo "DOCTOR DIAL RC FAIL"; exit 1; }
    grep -q 'plan_gate=confirm · builder_questions=ask · evolve_apply=confirm' "$T/doc-dial.out" \
      || { echo "KNOB DIAL TYPO FAIL (an unknown autonomy: value must behave as standard)"; exit 1; }
    grep -q "autonomy: 'trustd' unknown" "$T/doc-dial.out" || { echo "KNOB DIAL WARN FAIL"; exit 1; }
    # hermetic teardown: the saved copy goes back byte for byte, never via `git checkout` (that hands
    # back the drill's own commit, in the box's line endings: CRLF under Windows autocrlf, which a
    # drill pinning autocrlf off reads as modified, so park swept it into feat/T-PK). Then commit
    # the restore, so main holds its entry blob again and the tree is clean.
    if [ -f "$T/ng-conv.bak" ]; then cp "$T/ng-conv.bak" ops/CONVENTIONS.md; else rm -f ops/CONVENTIONS.md; fi
    git add -A -- ops/CONVENTIONS.md 2>/dev/null || true   # 2>: autocrlf chatter on Windows
    git commit -qm 'notify drill cleanup' >/dev/null 2>&1 || true
    { if [ -f "$T/ng-conv.bak" ]; then cmp -s ops/CONVENTIONS.md "$T/ng-conv.bak"; else [ ! -e ops/CONVENTIONS.md ]; fi; } \
      && [ "$(git rev-parse -q --verify HEAD:ops/CONVENTIONS.md || true)" = "$ng_blob" ] && [ -z "$(git status --porcelain)" ] \
      || { git status --porcelain; echo "NOTIFY HERMETIC FAIL (ops/CONVENTIONS.md must come back byte-identical, committed as main held it, tree clean)"; exit 1; }
    rm -f "$T/ng-conv.bak"
}
drill_upgrade() {
    # ================== T-021 upgrade-migration drill (ops/contracts/quiet-board.md) ==================
    # A 5.13-shaped repo: moved set TRACKED on base, chore(board) history on base, no polaris/board.
    # upgrade must migrate ONCE (orphan seed → untrack → ignore → ONE base commit), re-run as a
    # no-op, and the board must run QUIET afterwards. Then: claim/resume print PRIMARY-anchored
    # task paths · a fresh clone materializes the board via doctor and via resume · uninstall
    # deletes the board-history branch locally and on origin.
    git init -q -b main "$T/mig" 2>/dev/null || { git init -q "$T/mig"; git -C "$T/mig" symbolic-ref HEAD refs/heads/main; }
    ( set -e; cd "$T/mig"; git config user.email t@t; git config user.name t
      mkdir -p src ops/board/ready ops/board/active ops/board/review ops/board/done ops/board/blocked ops/board/backlog
      echo x > src/m0.txt
      : > ops/board/EVENTS.ndjson
      printf '# SPRINT 0 — migration drill  capacity: 1\n' > ops/SPRINT.md
      printf -- '---\nid: T-M\ntitle: migrated task\ntype: feature\npoints: 1\nwsjf: 5\nowner: null\nbranch: null\nstatus: ready\nfiles_owned:\n  - src/m.txt\nverify: []\n---\n' > ops/board/ready/T-M.md
      git add -A; git commit -qm init
      echo bump >> ops/SPRINT.md; git add -A; git commit -qm 'chore(board): claim T-OLD'   # 5.13-shaped: tracked set, chore history on base
      pre="$(git rev-list --count main)"
      "$SELF" upgrade > "$T/mig-up.out" 2>&1 || { cat "$T/mig-up.out"; echo "MIGRATION RUN FAIL"; exit 1; }
      git rev-parse -q --verify refs/heads/polaris/board >/dev/null || { echo "MIGRATION REF FAIL (upgrade must seed polaris/board)"; exit 1; }
      git ls-tree -r --name-only refs/heads/polaris/board | grep -qx 'ops/board/ready/T-M.md' || { echo "MIGRATION SEED FAIL (current board state must ride the orphan seed)"; exit 1; }
      git ls-tree -r --name-only refs/heads/polaris/board | grep -v '^ops/board/' | grep -v '^ops/SPRINT\.md$' | grep -q . && { echo "MIGRATION TREE FAIL (seed tree = ONLY the moved set)"; exit 1; }
      [ "$(git rev-list --max-parents=0 refs/heads/polaris/board | wc -l | tr -d ' ')" = "1" ] || { echo "MIGRATION ORPHAN FAIL"; exit 1; }
      [ -z "$(git ls-files -- ops/board ops/SPRINT.md)" ] || { echo "MIGRATION UNTRACK FAIL (the set must leave the base index)"; exit 1; }
      git check-ignore -q ops/SPRINT.md && git check-ignore -q ops/board/ready/T-M.md || { echo "MIGRATION IGNORE FAIL"; exit 1; }
      [ "$(git rev-list --count main)" = "$((pre+1))" ] || { echo "MIGRATION COMMIT COUNT FAIL (exactly ONE new base commit)"; exit 1; }
      git log -1 --format=%s main | grep -qx 'chore(board): board moves to polaris/board' || { echo "MIGRATION SUBJECT FAIL"; exit 1; }
      mig="$(git rev-parse main)"; mtip="$(git rev-parse refs/heads/polaris/board)"
      "$SELF" upgrade > "$T/mig-up2.out" 2>&1 || { cat "$T/mig-up2.out"; echo "MIGRATION RERUN FAIL"; exit 1; }
      [ "$(git rev-parse main)" = "$mig" ] || { echo "MIGRATION IDEMPOTENT FAIL (re-run must add no base commit)"; exit 1; }
      [ "$(git rev-parse refs/heads/polaris/board)" = "$mtip" ] || { echo "MIGRATION IDEMPOTENT FAIL (re-run must not move the ref)"; exit 1; }
      # claim/resume on the migrated board: green, and the printed task path is PRIMARY-anchored
      # (the worktree contains no ops/board). mp = PRIMARY exactly as the script computes it.
      mp="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
      "$SELF" claim T-M > "$T/mig-claim.out" || { echo "MIGRATED CLAIM FAIL"; exit 1; }
      grep -qF "task file at \"$mp/ops/board/active/T-M.md\"" "$T/mig-claim.out" || { echo "CLAIM PATH FAIL (read: hint must name the primary-anchored task file)"; exit 1; }
      "$SELF" resume T-M > "$T/mig-resume.out" || { echo "MIGRATED RESUME FAIL"; exit 1; }
      grep -qF "task file: \"$mp/ops/board/active/T-M.md\"" "$T/mig-resume.out" || { echo "RESUME PATH FAIL (resume must print the primary-anchored task file)"; exit 1; }
      # fresh clones: doctor materializes the board from origin's ref (creating the local ref);
      # resume does the same BEFORE its task lookup — an active task survives the machine hop.
      git clone -q . "$T/mig2" 2>/dev/null
      ( set -e; cd "$T/mig2"; git config user.email t@t; git config user.name t
        [ ! -d ops/board ] || { echo "CLONE SHAPE FAIL (moved set must be absent from a fresh clone)"; exit 1; }
        "$SELF" doctor > "$T/mig-doc.out" 2>&1 || { cat "$T/mig-doc.out"; echo "DOCTOR MATERIALIZE RC FAIL"; exit 1; }
        grep -q 'materialized ops/board/' "$T/mig-doc.out" || { echo "DOCTOR MATERIALIZE SAY FAIL (doctor must say what it did)"; exit 1; }
        [ -f ops/board/active/T-M.md ] && [ -f ops/SPRINT.md ] || { echo "DOCTOR MATERIALIZE FAIL (moved set must land on disk)"; exit 1; }
        git rev-parse -q --verify refs/heads/polaris/board >/dev/null || { echo "DOCTOR REF FAIL (local ref must be created from origin's)"; exit 1; } ) || exit 1
      git clone -q . "$T/mig3" 2>/dev/null
      ( set -e; cd "$T/mig3"; git config user.email t@t; git config user.name t
        "$SELF" resume T-M >/dev/null 2>&1 || { echo "RESUME MATERIALIZE FAIL (fresh clone must resume an active task)"; exit 1; }
        [ -f ops/board/active/T-M.md ] || { echo "RESUME MATERIALIZE DISK FAIL"; exit 1; } ) || exit 1
      # quiet after migration: handoff → legacy merge → done; base first-parent gains ZERO
      # chore(board) commits after the migration commit (the migration commit is the LAST)
      ( set -e; cd .polaris/wt/T-M; echo m > src/m.txt; git add -A; git commit -qm ok
        "$SELF" handoff T-M >/dev/null ) || exit 1
      git merge -q --no-ff feat/T-M -m merge
      # T-113: the builder session walked away. handoff beats its own worktree (builder.sh, T-098),
      # so inside a drill that runs in seconds .polaris/wt/T-M is still LIVE at `done` — wt_remove
      # LEAVES it (rc 1) and `uninstall` below then dies on its "worktrees still checked out" guard
      # before printing the summary line 240 greps for. Backdate the beat through the contract's own
      # seam (ops/contracts/worktree-liveness.md § the beat: `echo 1 > <beat>` fakes idle) so `done`
      # takes the idle path and reaps the worktree itself. NEVER remove a worktree by hand here.
      echo 1 > "$(git rev-parse --git-common-dir)/worktrees/T-M/polaris-beat"
      "$SELF" done T-M >/dev/null || { echo "MIGRATED DONE FAIL"; exit 1; }
      git log --first-parent --format=%s "$mig..main" | grep -q '^chore(board):' && { echo "MIGRATED QUIET FAIL (no chore(board) on base after the migration commit)"; exit 1; }
      # uninstall: names the branch pre-confirm, deletes it locally AND on origin
      git init -q --bare "$T/mig-origin.git"
      git remote add origin "$T/mig-origin.git"
      git push -q origin main refs/heads/polaris/board
      "$SELF" uninstall > "$T/mig-un.out" 2>&1 && { echo "UNINSTALL CONFIRM FAIL (no --yes must refuse)"; exit 1; }
      grep -q 'polaris/board' "$T/mig-un.out" || { echo "UNINSTALL SUMMARY FAIL (pre-confirm must name the board-history branch)"; exit 1; }
      "$SELF" uninstall --yes > "$T/mig-un2.out" 2>&1 || { cat "$T/mig-un2.out"; echo "UNINSTALL RUN FAIL"; exit 1; }
      git rev-parse -q --verify refs/heads/polaris/board >/dev/null && { echo "UNINSTALL LOCAL REF FAIL (the branch must be deleted)"; exit 1; }
      git ls-remote "$T/mig-origin.git" refs/heads/polaris/board | grep -q . && { echo "UNINSTALL REMOTE REF FAIL (the deletion must push)"; exit 1; }
      : ) || exit 1
}
drill_adopt() {
    # ============ T-080 adopt stub-writer drill (ops/contracts/key-registry.md § 3) ============
    # `update` refreshes kit code and NEVER rewrites CONVENTIONS.md — that is what makes updating
    # safe — so every key-gated capability ships dormant and adopt is the discovery half. Its whole
    # promise is that discovery can never become activation: it appends COMMENTED stubs and nothing
    # else. Drilled against the REAL shipped registry (kit/ops/KEYS.tsv), never a fixture — a
    # stub-writer proven only on invented keys says nothing about the file that actually ships.
    adst="$(git status --porcelain)"
    [ -f ops/CONVENTIONS.md ] && cp ops/CONVENTIONS.md "$T/ad-conv.bak" || rm -f "$T/ad-conv.bak"
    [ -f "$OPS_DIR/KEYS.tsv" ] || { echo "ADOPT REGISTRY MISSING (kit/ops/KEYS.tsv must ship)"; exit 1; }
    # the two refusals, first: no registry → die naming the remedy · no CONVENTIONS.md (INIT never
    # ran) → die, and NEVER create the file it was asked to extend
    # adopt reads KEYS.tsv through kit_file (shared-kit.md § 14): beside this kit the registry is always
    # found, so the refusal is drilled with a VENDORED copy of the CLI whose kit lacks it — the one case left.
    rm -f ops/KEYS.tsv
    printf 'voice: plain\n' > ops/CONVENTIONS.md
    rm -rf "$T/ad-kit"; mkdir -p "$T/ad-kit/ops"; cp "$OPS_DIR/polaris" "$T/ad-kit/ops/polaris"; cp -R "$OPS_DIR/lib" "$T/ad-kit/ops/lib"
    bash "$T/ad-kit/ops/polaris" adopt > "$T/ad-nokeys.out" 2>&1 && { echo "ADOPT REGISTRY RC FAIL (no KEYS.tsv must die)"; exit 1; }
    rm -rf "$T/ad-kit"
    grep -q 'polaris update' "$T/ad-nokeys.out" || { echo "ADOPT REGISTRY REMEDY FAIL (the refusal must name the remedy)"; exit 1; }
    cp "$OPS_DIR/KEYS.tsv" ops/KEYS.tsv
    rm -f ops/CONVENTIONS.md
    "$SELF" adopt > "$T/ad-noconv.out" 2>&1 && { echo "ADOPT CONV RC FAIL (no CONVENTIONS.md must die)"; exit 1; }
    [ -f ops/CONVENTIONS.md ] && { echo "ADOPT CREATE FAIL (adopt must never create CONVENTIONS.md)"; exit 1; }
    grep -q 'INIT' "$T/ad-noconv.out" || { echo "ADOPT CONV REMEDY FAIL (the refusal must point at INIT)"; exit 1; }
    # a live value AND an existing stub, both pre-set: both must survive exactly as found — the stub
    # is what says "known and deliberately unset", so re-stubbing it would itself be an edit
    printf 'voice: plain\ndrain: plan\n# builder_questions: ask   # deliberately unset\n' > ops/CONVENTIONS.md
    cp ops/CONVENTIONS.md "$T/ad-pre.md"
    adbytes="$(wc -c < "$T/ad-pre.md" | tr -d ' ')"
    "$SELF" adopt > "$T/ad1.out" 2>&1 || { cat "$T/ad1.out"; echo "ADOPT RUN RC FAIL"; exit 1; }
    # APPEND-ONLY, proven in bytes: everything that was there is still there, unchanged and in order
    head -c "$adbytes" ops/CONVENTIONS.md > "$T/ad-head"
    cmp -s "$T/ad-pre.md" "$T/ad-head" || { echo "ADOPT APPEND-ONLY FAIL (adopt must never edit, reorder or uncomment an existing line)"; exit 1; }
    # ...and nothing appended is LIVE: every added line is a comment (the blank separator aside)
    tail -c "+$((adbytes+1))" ops/CONVENTIONS.md | grep -v '^#' | grep -q . \
      && { echo "ADOPT LIVE VALUE FAIL (every appended line must be a comment — adopt never activates a key)"; exit 1; }
    grep -qxF '# --- known keys not set here (polaris adopt; uncomment a line to enable it) ---' ops/CONVENTIONS.md \
      || { echo "ADOPT MARKER FAIL (the first append writes the marker)"; exit 1; }
    # the stub carries the key's default and absent-cost out of the REGISTRY — read back from
    # KEYS.tsv so this asserts the shipped data itself, not a hand-copy of it that can drift
    adline="$(awk -F'\t' '$1=="plan_gate"{printf "# %s: %s   # %s (since %s)\n",$1,$3,$4,$2}' ops/KEYS.tsv)"
    [ -n "$adline" ] || { echo "ADOPT REGISTRY ROW FAIL (plan_gate must have a KEYS.tsv row)"; exit 1; }
    grep -qxF "$adline" ops/CONVENTIONS.md || { echo "ADOPT STUB SHAPE FAIL (the stub must carry the registry's default + absent-cost)"; exit 1; }
    grep -q '^plan_gate:' ops/CONVENTIONS.md && { echo "ADOPT UNCOMMENT FAIL (a stubbed key must never become a live value)"; exit 1; }
    grep -qx 'drain: plan' ops/CONVENTIONS.md || { echo "ADOPT LIVE SURVIVE FAIL (a pre-set live value must survive untouched)"; exit 1; }
    [ "$(grep -c '^# builder_questions:' ops/CONVENTIONS.md)" = "1" ] || { echo "ADOPT RESTUB FAIL (an existing stub counts as present)"; exit 1; }
    grep -q 'nothing changed behavior' "$T/ad1.out" || { echo "ADOPT SAY FAIL (the run must say it changed no behavior)"; exit 1; }
    # second run: rc 0, byte-identical file, and the no-op line names the whole registry
    cp ops/CONVENTIONS.md "$T/ad-1.md"
    "$SELF" adopt > "$T/ad2.out" 2>&1 || { cat "$T/ad2.out"; echo "ADOPT RERUN RC FAIL"; exit 1; }
    cmp -s "$T/ad-1.md" ops/CONVENTIONS.md || { echo "ADOPT IDEMPOTENT FAIL (a second run must leave CONVENTIONS.md byte-identical)"; exit 1; }
    grep -q "nothing to adopt — all $(grep -c '^[a-z]' ops/KEYS.tsv) known keys present or stubbed" "$T/ad2.out" \
      || { echo "ADOPT NOOP LINE FAIL (the no-op must count every registry row)"; exit 1; }
    # a GROWN registry appends under the marker that is already there — never a second marker
    printf 'zz_drill_key\t9.9.9\tnope\tnothing at all\n' >> ops/KEYS.tsv
    "$SELF" adopt > "$T/ad3.out" 2>&1 || { cat "$T/ad3.out"; echo "ADOPT GROWN RC FAIL"; exit 1; }
    grep -qxF '# zz_drill_key: nope   # nothing at all (since 9.9.9)' ops/CONVENTIONS.md \
      || { echo "ADOPT GROWN STUB FAIL (a new registry row must stub on the next run)"; exit 1; }
    [ "$(grep -cF '# --- known keys not set here' ops/CONVENTIONS.md)" = "1" ] \
      || { echo "ADOPT MARKER ONCE FAIL (a grown registry must append under the existing marker)"; exit 1; }
    # hermetic (T-046): every fixture file leaves with the drill
    rm -f ops/KEYS.tsv
    if [ -f "$T/ad-conv.bak" ]; then cp "$T/ad-conv.bak" ops/CONVENTIONS.md; else rm -f ops/CONVENTIONS.md; fi
    [ "$(git status --porcelain)" = "$adst" ] || { echo "ADOPT HERMETIC FAIL (the drill must leave the tree exactly as it found it)"; exit 1; }
}
drill_pushdegrade() {
    # ---- T-062 pushdegrade drill (ops/contracts/shared-checkout.md § Executable check) ----
    # handoff push resilience, end to end: (1) a planted ref literally named `feat` on the scratch
    # origin D/F-blocks every feat/<ID> push → handoff retries, repairs BETWEEN attempts (archive
    # as stray/feat-<sha7>, NEVER delete) and the push lands clean. (2) push forced dead — an
    # unrepairable D/F blocker with no stray `feat` to fix — → the board move STILL happens, with
    # the contract's ⚠ Note on the task + the push-fail event: a finished task is never stranded
    # in active/ by the network.
    ensure_origin
    # T-301: these assertions are about a handoff that pushes — `push: wave` (unset is `end` now),
    # set uncommitted and restored byte-for-byte at the end.
    if [ -f ops/CONVENTIONS.md ]; then cp ops/CONVENTIONS.md "$T/pd-conv.bak"; else rm -f "$T/pd-conv.bak"; fi
    { grep -v '^push:' ops/CONVENTIONS.md 2>/dev/null || true; printf 'push: wave\n'; } > "$T/pd-conv"
    cp "$T/pd-conv" ops/CONVENTIONS.md; rm -f "$T/pd-conv"
    printf -- '---\nid: T-PD\npoints: 1\nwsjf: 4\nowner: null\nbranch: null\nstatus: ready\nfiles_owned:\n  - src/pd.txt\nverify: []\n---\n## Notes\n' > ops/board/ready/T-PD.md
    git push -q origin main:refs/heads/feat
    pd_sha="$(git rev-parse main)"
    "$SELF" claim T-PD >/dev/null
    ( cd .polaris/wt/T-PD && echo pd > src/pd.txt && git add -A && git commit -qm ok && "$SELF" handoff T-PD > "$T/pd1.out" 2>&1 ) \
      || { echo "PUSHDEGRADE REPAIR RC FAIL (a stray feat ref must not sink the handoff)"; exit 1; }
    git ls-remote --exit-code origin refs/heads/feat/T-PD >/dev/null || { echo "PUSHDEGRADE REPAIR PUSH FAIL (the repaired push must land)"; exit 1; }
    git ls-remote origin refs/heads/feat | grep -q . && { echo "PUSHDEGRADE REPAIR STRAY FAIL (origin's stray feat must be archived away)"; exit 1; }
    git ls-remote --exit-code origin "refs/heads/stray/feat-$(printf '%.7s' "$pd_sha")" >/dev/null \
      || { echo "PUSHDEGRADE REPAIR ARCHIVE FAIL (the stray must be RENAMED stray/feat-<sha7>, never deleted)"; exit 1; }
    grep -q 'push failed' "$T/pd1.out" && { echo "PUSHDEGRADE REPAIR DEGRADE FAIL (a repaired push must not report failure)"; exit 1; }
    git merge -q --no-ff feat/T-PD -m merge
    "$SELF" done T-PD >/dev/null
    git push -q origin ":refs/heads/stray/feat-$(printf '%.7s' "$pd_sha")"   # bare origin for later drills
    # (2) push forced dead: refs/heads/feat/T-PD2/x D/F-blocks feat/T-PD2 and no stray `feat`
    # exists to repair — 3 attempts, then the DEGRADE: board moves, Note + event land, branch local
    printf -- '---\nid: T-PD2\npoints: 1\nwsjf: 4\nowner: null\nbranch: null\nstatus: ready\nfiles_owned:\n  - src/pd2.txt\nverify: []\n---\n## Notes\n' > ops/board/ready/T-PD2.md
    git push -q origin main:refs/heads/feat/T-PD2/x
    "$SELF" claim T-PD2 >/dev/null
    ( cd .polaris/wt/T-PD2 && echo pd2 > src/pd2.txt && git add -A && git commit -qm ok && "$SELF" handoff T-PD2 > "$T/pd2.out" 2>&1 ) \
      || { echo "PUSHDEGRADE DEAD RC FAIL (a dead push must degrade, never strand the task in active/)"; exit 1; }
    [ -f ops/board/review/T-PD2.md ] || { echo "PUSHDEGRADE DEAD MOVE FAIL (the board move must proceed)"; exit 1; }
    grep -qxF -- '- ⚠ push failed at handoff — feat/T-PD2 is local-only; land merges the local branch' ops/board/review/T-PD2.md \
      || { echo "PUSHDEGRADE DEAD NOTE FAIL (the contract Note must append to the task)"; exit 1; }
    grep -q '"ev":"push-fail","id":"T-PD2"' ops/board/EVENTS.ndjson || { echo "PUSHDEGRADE DEAD EVENT FAIL (evt push-fail must emit)"; exit 1; }
    grep -q 'local-only' "$T/pd2.out" || { echo "PUSHDEGRADE DEAD SAY FAIL (the degrade must say so)"; exit 1; }
    git ls-remote origin refs/heads/feat/T-PD2 | grep -q . && { echo "PUSHDEGRADE DEAD PUSH FAIL (feat/T-PD2 must stay local-only)"; exit 1; }
    git push -q origin ":refs/heads/feat/T-PD2/x"
    git merge -q --no-ff feat/T-PD2 -m merge
    "$SELF" done T-PD2 >/dev/null
    if [ -f "$T/pd-conv.bak" ]; then cp "$T/pd-conv.bak" ops/CONVENTIONS.md; else rm -f ops/CONVENTIONS.md; fi
    rm -f "$T/pd-conv.bak"
}
drill_autoupdate() {
    # ============ T-126 auto-update drill (ops/contracts/auto-update.md § Executable check) ============
    # An update that applies itself is proven by a test, never a promise. The fixture is THIS repo
    # with a real kit installed into it — built from the CLI under test ($OPS_DIR + the .claude/ and
    # CLAUDE.md beside it), pinned to 0.0.1 and committed — and a file:// channel + tarball that
    # say 0.0.2. Every assertion reads rc AND file state (ops/VERSION, .polaris/update.log, the
    # stash list), never a message alone; `--repo-only` on every apply so the owner's ~/.claude is
    # never touched; git ls-remote and the machine cache are never reached (no repo:, no zip:).
    # Hermetic (selftest-sharding.md v1.1): the installed tree lives in ONE commit that the teardown
    # resets away; ops/VERSION, CONVENTIONS.md and src/a.txt come back exactly as found.
    # Windows: curl is a native binary and cannot open `file:///tmp/…` — cygpath -m turns $T into
    # `C:/Users/…`, and `file:///C:/…` reads; POSIX hosts use file://$T verbatim.
    local au_pre au_st au_base au_url au_mp au_home au_v au_d au_br au_s0 au_fh au_fo au_w au_r0 au_k0 au_kn au_sub au_rg au_gd
    au_sub="chore(polaris): POLARIS 0.0.1 → 0.0.2"
    au_pre="$(git rev-parse HEAD)"
    au_st="$(git status --porcelain)"
    [ -f ops/VERSION ] && cp ops/VERSION "$T/au-ver.bak" || rm -f "$T/au-ver.bak"
    [ -f ops/CONVENTIONS.md ] && cp ops/CONVENTIONS.md "$T/au-conv.bak" || rm -f "$T/au-conv.bak"
    # earlier drills may leave stashes behind: every stash check below compares against this entry
    # listing (and count), so it holds in any drill order and still catches a stash the update made.
    au_k0="$(git stash list)"; au_kn="$(git stash list | wc -l | tr -d " ")"
    for au_d in ready active review; do
      for au_v in ops/board/$au_d/*.md; do [ -f "$au_v" ] && { echo "AUTOUPDATE PRECONDITION FAIL ($au_v — the board must be quiet here)"; exit 1; }; done
    done
    # the kit behind the channel: the loaded kit's ops/ (+ .claude/, CLAUDE.md when present) at 0.0.2
    au_url="$T"; command -v cygpath >/dev/null 2>&1 && au_url="/$(cygpath -m "$T")"
    rm -rf "$T/polaris-v5" "$T/chan" "$T/kit.tgz"; mkdir -p "$T/polaris-v5" "$T/chan"
    cp -R "$OPS_DIR" "$T/polaris-v5/ops"
    [ -d "$OPS_DIR/../.claude" ] && cp -R "$OPS_DIR/../.claude" "$T/polaris-v5/.claude"
    [ -f "$OPS_DIR/../CLAUDE.md" ] && cp "$OPS_DIR/../CLAUDE.md" "$T/polaris-v5/CLAUDE.md"
    printf 'version: 0.0.2\nchannel: file://%s/chan/VERSION\ntarball: file://%s/kit.tgz\n' "$au_url" "$au_url" > "$T/polaris-v5/ops/VERSION"
    printf 'version: 0.0.2\n' > "$T/chan/VERSION"
    tar -czf "$T/kit.tgz" -C "$T" polaris-v5 || { echo "AUTOUPDATE FIXTURE FAIL (tar)"; exit 1; }
    # the fixture: an INSTALLED repo (install.sh's own live-board path — CONVENTIONS.md marks it),
    # then pinned back to 0.0.1 and committed, so every apply changes only TRACKED files and one
    # `git reset --hard` is the whole reset between assertions.
    [ -f ops/CONVENTIONS.md ] || printf 'voice: plain\n' > ops/CONVENTIONS.md
    bash "$T/polaris-v5/ops/install.sh" --quiet "$(pwd)" > "$T/au-inst.out" 2>&1 || { cat "$T/au-inst.out"; echo "AUTOUPDATE FIXTURE FAIL (install)"; exit 1; }
    printf 'version: 0.0.1\nchannel: file://%s/chan/VERSION\ntarball: file://%s/kit.tgz\n' "$au_url" "$au_url" > ops/VERSION
    # stage ONLY what the install created or changed: paths in the status now that were not in the
    # entry snapshot. A blanket `git add ops` would sweep up whatever a neighbour left untracked and
    # the teardown's reset would then DELETE it — the entry snapshot is the fence.
    if [ -n "$au_st" ]; then printf '%s
' "$au_st" > "$T/au-st0"; else : > "$T/au-st0"; fi
    git status --porcelain | grep -vxF -f "$T/au-st0" | cut -c4- | sed 's/^.* -> //' > "$T/au-new"
    [ -s "$T/au-new" ] || { echo "AUTOUPDATE FIXTURE FAIL (the install changed nothing)"; exit 1; }
    while IFS= read -r au_v; do git add -- "$au_v" 2>/dev/null; done < "$T/au-new"   # 2>: autocrlf chatter on Windows
    git commit -qm 'autoupdate fixture: installed kit pinned at 0.0.1'
    au_base="$(git rev-parse HEAD)"
    au_mp="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
    # (1) quiet board + --auto --say → applied: VERSION 0.0.2, the log, the ONE ✅ line on stdout, no stash
    rm -f .polaris/update-cache .polaris/update.log
    "$SELF" update --auto --say --repo-only > "$T/au1.out" 2> "$T/au1.err" || { cat "$T/au1.out" "$T/au1.err"; echo "AUTOUPDATE (1) RC FAIL (--auto must exit 0)"; exit 1; }
    au_v="$(sed -n 's/^version: *//p' ops/VERSION | head -1 | tr -d ' \r')"
    [ "$au_v" = "0.0.2" ] || { cat "$T/au1.out" "$T/au1.err"; echo "AUTOUPDATE (1) APPLY FAIL (quiet board: ops/VERSION must read 0.0.2, got '$au_v')"; exit 1; }
    [ -f .polaris/update.log ] || { echo "AUTOUPDATE (1) LOG FAIL (.polaris/update.log must exist after an apply)"; exit 1; }
    grep -q 'POLARIS 0.0.2 installed' .polaris/update.log || { cat .polaris/update.log; echo "AUTOUPDATE (1) LOG BODY FAIL (the install's output must land in the log)"; exit 1; }
    [ "$(wc -l < "$T/au1.out" | tr -d ' ')" = "1" ] || { cat "$T/au1.out"; echo "AUTOUPDATE (1) ONE-LINE FAIL (--auto prints exactly one line)"; exit 1; }
    grep -q '^✅ POLARIS updated 0.0.1 → 0.0.2 at session start — ops/ and CLAUDE.md are new; re-read your role file before acting$' "$T/au1.out" \
      || { cat "$T/au1.out"; echo "AUTOUPDATE (1) SAY FAIL (the pinned ✅ line)"; exit 1; }
    [ "$(git rev-parse HEAD^ 2>/dev/null)" = "$au_base" ] && [ "$(git log -1 --format=%s)" = "$au_sub" ] \
      || { cat .polaris/update.log; git log --oneline -3; echo "AUTOUPDATE (1) COMMIT FAIL (exactly one new commit on top of where the update started, the pinned subject)"; exit 1; }
    [ "$(git stash list)" = "$au_k0" ] || { echo "AUTOUPDATE (1) STASH FAIL (--auto never parks)"; exit 1; }
    # (2) a task in active/ → unchanged, `skipped: active: 1`
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache .polaris/update.log
    printf -- '---\nid: T-AU\ntitle: someone is mid-task\ntype: feature\npoints: 1\nstatus: active\nfiles_owned:\n  - src/au.txt\n---\n' > ops/board/active/T-AU.md
    "$SELF" update --auto --say --repo-only > "$T/au2.out" 2> "$T/au2.err" || { cat "$T/au2.out" "$T/au2.err"; echo "AUTOUPDATE (2) RC FAIL"; exit 1; }
    rm -f ops/board/active/T-AU.md
    [ "$(sed -n 's/^version: *//p' ops/VERSION | head -1 | tr -d ' \r')" = "0.0.1" ] || { echo "AUTOUPDATE (2) APPLY FAIL (a busy board must leave ops/VERSION at 0.0.1)"; exit 1; }
    [ "$(cat "$T/au2.out")" = "skipped: active: 1" ] || { cat "$T/au2.out"; echo "AUTOUPDATE (2) SAY FAIL (--say must print 'skipped: active: 1')"; exit 1; }
    [ -f .polaris/update.log ] && { echo "AUTOUPDATE (2) LOG FAIL (a skip writes no update.log)"; exit 1; }
    # (2b) kit dirt under --auto → skipped, never parked
    echo dirt >> ops/PROTOCOL.md
    "$SELF" update --auto --say --repo-only > "$T/au2b.out" 2> "$T/au2b.err" || { cat "$T/au2b.out" "$T/au2b.err"; echo "AUTOUPDATE (2b) RC FAIL"; exit 1; }
    [ "$(sed -n 's/^version: *//p' ops/VERSION | head -1 | tr -d ' \r')" = "0.0.1" ] || { echo "AUTOUPDATE (2b) APPLY FAIL (kit dirt must leave ops/VERSION at 0.0.1)"; exit 1; }
    [ "$(cat "$T/au2b.out")" = "skipped: uncommitted changes inside the kit's paths" ] || { cat "$T/au2b.out"; echo "AUTOUPDATE (2b) SAY FAIL"; exit 1; }
    [ "$(git stash list)" = "$au_k0" ] || { echo "AUTOUPDATE (2b) STASH FAIL (--auto never parks)"; exit 1; }
    # (11) a task only WAITING in ready/, nothing else (auto-update.md v5) → applies: the ✅ line,
    # VERSION 0.0.2, one new commit with the pinned subject, and the waiting task never enters it
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache .polaris/update.log
    printf -- '---
id: T-AU
title: planned, nobody on it yet
type: feature
points: 1
status: ready
files_owned:
  - src/au.txt
---
' > ops/board/ready/T-AU.md
    "$SELF" update --auto --say --repo-only > "$T/au11.out" 2> "$T/au11.err" || { rm -f ops/board/ready/T-AU.md; cat "$T/au11.out" "$T/au11.err"; echo "AUTOUPDATE (11) RC FAIL"; exit 1; }
    [ "$(sed -n 's/^version: *//p' ops/VERSION | head -1 | tr -d ' ')" = "0.0.2" ] || { rm -f ops/board/ready/T-AU.md; cat "$T/au11.out" "$T/au11.err"; echo "AUTOUPDATE (11) APPLY FAIL (a task waiting in ready/ must not hold the update back)"; exit 1; }
    grep -qx '✅ POLARIS updated 0.0.1 → 0.0.2 at session start — ops/ and CLAUDE.md are new; re-read your role file before acting' "$T/au11.out"       || { rm -f ops/board/ready/T-AU.md; cat "$T/au11.out"; echo "AUTOUPDATE (11) SAY FAIL (the pinned ✅ line)"; exit 1; }
    [ "$(git rev-parse HEAD^ 2>/dev/null)" = "$au_base" ] && [ "$(git log -1 --format=%s)" = "$au_sub" ]       || { rm -f ops/board/ready/T-AU.md; cat .polaris/update.log; git log --oneline -3; echo "AUTOUPDATE (11) COMMIT FAIL (exactly one new commit on top of where the update started, the pinned subject)"; exit 1; }
    git diff-tree --no-commit-id --name-only -r HEAD | grep -qx 'ops/board/ready/T-AU.md' && { rm -f ops/board/ready/T-AU.md; echo "AUTOUPDATE (11) COMMIT BOARD FAIL (the waiting task must never enter the update's commit)"; exit 1; }
    [ -f ops/board/ready/T-AU.md ] || { echo "AUTOUPDATE (11) BOARD FAIL (the waiting task must still be there)"; exit 1; }
    rm -f ops/board/ready/T-AU.md
    # (3) auto_update: off → unchanged, `skipped: auto_update: off`
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache
    printf 'auto_update: off\n' >> ops/CONVENTIONS.md
    "$SELF" update --auto --say --repo-only > "$T/au3.out" 2> "$T/au3.err" || { cat "$T/au3.out" "$T/au3.err"; echo "AUTOUPDATE (3) RC FAIL"; exit 1; }
    [ "$(sed -n 's/^version: *//p' ops/VERSION | head -1 | tr -d ' \r')" = "0.0.1" ] || { echo "AUTOUPDATE (3) APPLY FAIL (auto_update: off must leave ops/VERSION at 0.0.1)"; exit 1; }
    [ "$(cat "$T/au3.out")" = "skipped: auto_update: off" ] || { cat "$T/au3.out"; echo "AUTOUPDATE (3) SAY FAIL"; exit 1; }
    # (4) a MAJOR on the channel → unchanged, the ask line, rc 0
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache
    printf 'version: 1.0.0\n' > "$T/chan/VERSION"
    "$SELF" update --auto --say --repo-only > "$T/au4.out" 2> "$T/au4.err" || { cat "$T/au4.out" "$T/au4.err"; echo "AUTOUPDATE (4) RC FAIL (a MAJOR bump must still exit 0)"; exit 1; }
    printf 'version: 0.0.2\n' > "$T/chan/VERSION"
    [ "$(sed -n 's/^version: *//p' ops/VERSION | head -1 | tr -d ' \r')" = "0.0.1" ] || { echo "AUTOUPDATE (4) APPLY FAIL (a MAJOR bump must never apply itself)"; exit 1; }
    [ "$(cat "$T/au4.out")" = "⬆ POLARIS 1.0.0 is a MAJOR update (you have 0.0.1) — it will not apply itself; when you want it: bash ops/polaris update" ] \
      || { cat "$T/au4.out"; echo "AUTOUPDATE (4) ASK FAIL (the pinned MAJOR line, and nothing else)"; exit 1; }
    # (5) explicit update with app-only dirt → applies WITHOUT a stash, the left-alone note, dirt intact
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache
    echo dirt >> src/a.txt
    POLARIS_UPDATE_NO_FANOUT=1 "$SELF" update --repo-only > "$T/au5.out" 2>&1 || { cat "$T/au5.out"; echo "AUTOUPDATE (5) RC FAIL (app-only dirt must not stop an explicit update)"; exit 1; }
    [ "$(sed -n 's/^version: *//p' ops/VERSION | head -1 | tr -d ' \r')" = "0.0.2" ] || { cat "$T/au5.out"; echo "AUTOUPDATE (5) APPLY FAIL (ops/VERSION must read 0.0.2)"; exit 1; }
    [ "$(git rev-parse HEAD^ 2>/dev/null)" = "$au_base" ] && [ "$(git log -1 --format=%s)" = "$au_sub" ] \
      || { cat "$T/au5.out"; git log --oneline -3; echo "AUTOUPDATE (5) COMMIT FAIL (exactly one new commit on top of where the update started, the pinned subject)"; exit 1; }
    [ "$(git stash list)" = "$au_k0" ] || { echo "AUTOUPDATE (5) STASH FAIL (app-only dirt is never parked)"; exit 1; }
    grep -q "outside the kit's paths — left alone" "$T/au5.out" || { cat "$T/au5.out"; echo "AUTOUPDATE (5) NOTE FAIL (the left-alone note)"; exit 1; }
    [ "$(tail -1 src/a.txt | tr -d '\r')" = "dirt" ] || { echo "AUTOUPDATE (5) DIRT FAIL (src/a.txt must keep its uncommitted line)"; exit 1; }
    git diff-tree --no-commit-id --name-only -r HEAD | grep -qx 'src/a.txt' && { echo "AUTOUPDATE (5) COMMIT DIRT FAIL (a file dirty before the update must never enter its commit)"; exit 1; }
    # (5b) explicit update with dirt on a kit path → parked as today, and the update still lands
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache
    echo dirt >> ops/PROTOCOL.md
    POLARIS_UPDATE_NO_FANOUT=1 "$SELF" update --repo-only > "$T/au5b.out" 2>&1 || { cat "$T/au5b.out"; echo "AUTOUPDATE (5b) RC FAIL (kit dirt parks, then proceeds)"; exit 1; }
    [ "$(sed -n 's/^version: *//p' ops/VERSION | head -1 | tr -d ' \r')" = "0.0.2" ] || { cat "$T/au5b.out"; echo "AUTOUPDATE (5b) APPLY FAIL"; exit 1; }
    [ "$(git rev-parse HEAD^ 2>/dev/null)" = "$au_base" ] && [ "$(git log -1 --format=%s)" = "$au_sub" ] \
      || { cat "$T/au5b.out"; git log --oneline -3; echo "AUTOUPDATE (5b) COMMIT FAIL (exactly one new commit on top of where the update started, the pinned subject)"; exit 1; }
    [ "$(git stash list | wc -l | tr -d ' ')" = "$((au_kn + 1))" ] || { echo "AUTOUPDATE (5b) PARK FAIL (kit dirt must be parked in exactly one NEW stash)"; exit 1; }
    grep -q '^✅ parked as polaris/park-' "$T/au5b.out" || { cat "$T/au5b.out"; echo "AUTOUPDATE (5b) PARK SAY FAIL (the park must announce itself)"; exit 1; }
    git stash list -1 | grep -q 'dirty tree at update' || { git stash list; echo "AUTOUPDATE (5b) PARK NAME FAIL (the stash must carry the why)"; exit 1; }
    tail -1 ops/PROTOCOL.md | grep -qx 'dirt' && { echo "AUTOUPDATE (5b) DIRT FAIL (the parked line must have left the file)"; exit 1; }
    git diff-tree --no-commit-id --name-only -r HEAD | grep -qx 'ops/PROTOCOL.md' && { echo "AUTOUPDATE (5b) COMMIT DIRT FAIL (a parked path must never enter the update's commit)"; exit 1; }
    git stash drop -q
    # (7) the self-commit (minutes.md § 5.1): on base, nothing staged, nothing half-done, not publish: pr →
    # ONE commit on top of au_base, the plain subject, no body, never pushed, the tree as it was before.
    # Every typed update here carries the no-fan-out seam (and --repo-only): none may reach a registry.
    au_br="$(git symbolic-ref -q --short HEAD)"
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache
    au_s0="$(git status --porcelain)"
    au_r0="$(git for-each-ref refs/remotes)"   # earlier drills leave remote refs: "never pushed" = this listing unchanged
    POLARIS_UPDATE_NO_FANOUT=1 "$SELF" update --repo-only > "$T/au7.out" 2>&1 || { cat "$T/au7.out"; echo "AUTOUPDATE (7) RC FAIL"; exit 1; }
    [ "$(git rev-parse HEAD^ 2>/dev/null)" = "$au_base" ] && [ "$(git log -1 --format=%s)" = "$au_sub" ] \
      || { cat "$T/au7.out"; git log --oneline -3; echo "AUTOUPDATE (7) COMMIT FAIL (exactly one new commit on top of where the update started, the pinned subject)"; exit 1; }
    [ -z "$(git log -1 --format=%b | tr -d '\r\n')" ] || { git log -1 --format=%B; echo "AUTOUPDATE (7) BODY FAIL (the subject and nothing else)"; exit 1; }
    [ "$(git status --porcelain)" = "$au_s0" ] || { git status --porcelain; echo "AUTOUPDATE (7) CLEAN FAIL (everything the update changed is in its commit)"; exit 1; }
    au_v="$(git diff-tree --no-commit-id --name-only -r HEAD | wc -l | tr -d ' ')"
    grep -qxF "   committed for you: chore(polaris): POLARIS 0.0.1 → 0.0.2 — $au_v files, not pushed" "$T/au7.out" || { cat "$T/au7.out"; echo "AUTOUPDATE (7) NOTE FAIL (the committed-for-you note, with the file count)"; exit 1; }
    grep -q -e 'nothing was committed for you' -e 'not committed:' "$T/au7.out" && { cat "$T/au7.out"; echo "AUTOUPDATE (7) OLD NOTE FAIL (a commit replaces today's note)"; exit 1; }
    [ "$(git for-each-ref refs/remotes)" = "$au_r0" ] || { echo "before:"; printf '%s
' "$au_r0"; echo "after:"; git for-each-ref refs/remotes; echo "AUTOUPDATE (7) PUSH FAIL (a remote ref moved or appeared — the update must never push)"; exit 1; }
    # (7b) a feature branch · (7c) staged work · (7d) publish: pr · (7e) a merge in progress → today's
    # note, then ONE `not committed:` note naming the reason, and no new commit.
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache
    git checkout -q -b au-feat
    POLARIS_UPDATE_NO_FANOUT=1 "$SELF" update --repo-only > "$T/au7b.out" 2>&1 || { cat "$T/au7b.out"; echo "AUTOUPDATE (7b) RC FAIL"; exit 1; }
    [ "$(git rev-parse HEAD)" = "$au_base" ] || { echo "AUTOUPDATE (7b) COMMIT FAIL (never a commit off base)"; exit 1; }
    grep -qxF "   not committed: not on $au_br" "$T/au7b.out" && grep -q 'nothing was committed for you' "$T/au7b.out" || { cat "$T/au7b.out"; echo "AUTOUPDATE (7b) NOTE FAIL"; exit 1; }
    git reset -q --hard "$au_base"; git checkout -q "$au_br"; git branch -q -D au-feat
    rm -f .polaris/update-cache
    echo staged >> src/a.txt; git add -- src/a.txt 2>/dev/null
    POLARIS_UPDATE_NO_FANOUT=1 "$SELF" update --repo-only > "$T/au7c.out" 2>&1 || { cat "$T/au7c.out"; echo "AUTOUPDATE (7c) RC FAIL"; exit 1; }
    [ "$(git rev-parse HEAD)" = "$au_base" ] || { echo "AUTOUPDATE (7c) COMMIT FAIL (never a commit over staged work)"; exit 1; }
    [ "$(git diff --cached --name-only)" = "src/a.txt" ] || { git diff --cached --name-only; echo "AUTOUPDATE (7c) INDEX FAIL (the staged work stays staged, alone)"; exit 1; }
    grep -qxF "   not committed: something was already staged" "$T/au7c.out" || { cat "$T/au7c.out"; echo "AUTOUPDATE (7c) NOTE FAIL"; exit 1; }
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache
    printf 'publish: pr\n' >> ops/CONVENTIONS.md
    POLARIS_UPDATE_NO_FANOUT=1 "$SELF" update --repo-only > "$T/au7d.out" 2>&1 || { cat "$T/au7d.out"; echo "AUTOUPDATE (7d) RC FAIL"; exit 1; }
    [ "$(git rev-parse HEAD)" = "$au_base" ] || { echo "AUTOUPDATE (7d) COMMIT FAIL (publish: pr never commits on base)"; exit 1; }
    grep -qxF "   not committed: publish: pr — the change goes through a pull request" "$T/au7d.out" || { cat "$T/au7d.out"; echo "AUTOUPDATE (7d) NOTE FAIL"; exit 1; }
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache
    git rev-parse HEAD > "$(git rev-parse --git-dir)/MERGE_HEAD"
    POLARIS_UPDATE_NO_FANOUT=1 "$SELF" update --repo-only > "$T/au7e.out" 2>&1 || { rm -f "$(git rev-parse --git-dir)/MERGE_HEAD"; cat "$T/au7e.out"; echo "AUTOUPDATE (7e) RC FAIL"; exit 1; }
    rm -f "$(git rev-parse --git-dir)/MERGE_HEAD"
    [ "$(git rev-parse HEAD)" = "$au_base" ] || { echo "AUTOUPDATE (7e) COMMIT FAIL (never a commit mid-merge)"; exit 1; }
    grep -qxF "   not committed: a merge or rebase is in progress" "$T/au7e.out" || { cat "$T/au7e.out"; echo "AUTOUPDATE (7e) NOTE FAIL"; exit 1; }
    # (8) the fan-out (§ 5.2): a typed update with no flag, over a registry of THROWAWAY entries only —
    # this fixture (counted out) and two self-hosting dirs the walk skips, so the launched walk is a stub
    # by construction. A fake HOME and USERPROFILE (no .claude/ in it) keep the machine refresh away from
    # the owner's own. The one line names the count and the log; the walk really runs, detached, and is
    # waited for (its last entry's line) before anything else touches this fixture.
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache
    au_fh="$T/au-fhome"; au_fo="$T/au-fo"; rm -rf "$au_fh" "$au_fo" "$T/au-fo-s1" "$T/au-fo-s2"
    # (a self-hosting repo carries its own ops/VERSION: since 6.19.0 the walk drops an entry without one)
    mkdir -p "$au_fh" "$au_fo/repos" "$T/au-fo-s1/kit/ops" "$T/au-fo-s2/kit/ops" "$T/au-fo-s1/ops" "$T/au-fo-s2/ops"
    : > "$T/au-fo-s1/kit/ops/pack.py"; : > "$T/au-fo-s2/kit/ops/pack.py"
    cp ops/VERSION "$T/au-fo-s1/ops/VERSION"; cp ops/VERSION "$T/au-fo-s2/ops/VERSION"
    printf '%s\n' "$au_mp"       > "$au_fo/repos/0-me"
    printf '%s\n' "$T/au-fo-s1"  > "$au_fo/repos/a-self1"
    printf '%s\n' "$T/au-fo-s2"  > "$au_fo/repos/b-self2"
    HOME="$au_fh" USERPROFILE="$au_fh" POLARIS_AWAKE_HOME="$au_fo" "$SELF" update > "$T/au8.out" 2>&1 || { cat "$T/au8.out"; echo "AUTOUPDATE (8) RC FAIL"; exit 1; }
    grep -qxF "   updating 2 other projects on this PC in the background — see $au_fo/update-all.log" "$T/au8.out" \
      || { cat "$T/au8.out"; echo "AUTOUPDATE (8) FAN-OUT LINE FAIL (two other projects, this one counted out, the log named)"; exit 1; }
    au_w=0
    while [ "$au_w" -lt 180 ] && ! grep -qxF "$T/au-fo-s2: self-hosting — skipped" "$au_fo/update-all.log" 2>/dev/null; do sleep 0.5; au_w=$((au_w + 1)); done
    grep -qxF "$T/au-fo-s1: self-hosting — skipped" "$au_fo/update-all.log" && grep -qxF "$T/au-fo-s2: self-hosting — skipped" "$au_fo/update-all.log" \
      || { cat "$au_fo/update-all.log" 2>/dev/null; echo "AUTOUPDATE (8) WALK FAIL (the detached update --all must walk the registry into the log)"; exit 1; }
    sleep 1
    [ -z "$(find "$au_fh" -type f)" ] || { find "$au_fh" -type f; echo "AUTOUPDATE (8) HOME FAIL (nothing may be written under the home)"; exit 1; }
    # (8b) ONE other project → the line counts one right (auto-update.md v5): "1 other project"
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache
    rm -rf "$T/au-fo1"; mkdir -p "$T/au-fo1/repos"
    printf '%s
' "$au_mp"       > "$T/au-fo1/repos/0-me"
    printf '%s
' "$T/au-fo-s1"  > "$T/au-fo1/repos/a-self1"
    HOME="$au_fh" USERPROFILE="$au_fh" POLARIS_AWAKE_HOME="$T/au-fo1" "$SELF" update > "$T/au8b.out" 2>&1 || { cat "$T/au8b.out"; echo "AUTOUPDATE (8b) RC FAIL"; exit 1; }
    grep -qxF "   updating 1 other project on this PC in the background — see $T/au-fo1/update-all.log" "$T/au8b.out"       || { cat "$T/au8b.out"; echo "AUTOUPDATE (8b) FAN-OUT LINE FAIL (one other project: '1 other project', singular)"; exit 1; }
    au_w=0
    while [ "$au_w" -lt 180 ] && ! grep -qxF "$T/au-fo-s1: self-hosting — skipped" "$T/au-fo1/update-all.log" 2>/dev/null; do sleep 0.5; au_w=$((au_w + 1)); done
    grep -qxF "$T/au-fo-s1: self-hosting — skipped" "$T/au-fo1/update-all.log" || { cat "$T/au-fo1/update-all.log" 2>/dev/null; echo "AUTOUPDATE (8b) WALK FAIL"; exit 1; }
    sleep 1
    [ -z "$(find "$au_fh" -type f)" ] || { find "$au_fh" -type f; echo "AUTOUPDATE (8b) HOME FAIL (nothing may be written under the home)"; exit 1; }
    # (9) --auto never fans out — same registry, same fake home, no seam, no --repo-only — and its own
    # self-commit adds no line: still exactly the ✅ line, one commit on top of au_base.
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache .polaris/update.log "$au_fo/update-all.log"
    HOME="$au_fh" USERPROFILE="$au_fh" POLARIS_AWAKE_HOME="$au_fo" "$SELF" update --auto --say > "$T/au9.out" 2> "$T/au9.err" || { cat "$T/au9.out" "$T/au9.err"; echo "AUTOUPDATE (9) RC FAIL"; exit 1; }
    [ "$(wc -l < "$T/au9.out" | tr -d ' ')" = "1" ] && grep -q '^✅ POLARIS updated 0.0.1 → 0.0.2 at session start' "$T/au9.out" || { cat "$T/au9.out"; echo "AUTOUPDATE (9) ONE-LINE FAIL (--auto stays one line, its commit included)"; exit 1; }
    [ ! -e "$au_fo/update-all.log" ] || { cat "$au_fo/update-all.log"; echo "AUTOUPDATE (9) FAN-OUT FAIL (--auto must never start the walk)"; exit 1; }
    [ "$(git rev-parse HEAD^ 2>/dev/null)" = "$au_base" ] && [ "$(git log -1 --format=%s)" = "$au_sub" ] || { git log --oneline -3; echo "AUTOUPDATE (9) COMMIT FAIL (--auto commits itself too)"; exit 1; }
    # (10) · (10b) another program holds the index lock (minutes.md § 13): a `git` stand-in first on PATH
    # passes everything to the real git except an `add` reading --pathspec-from-file=-, which it refuses
    # with git's own lock message and exit 128, without reading its input, and counts in a file beside
    # it. (10) refuses only the FIRST such add → the retry commits. (10b) refuses EVERY one → three
    # tries, no commit, nothing staged, the update's files still changed, and the reason said. The real
    # git is resolved BEFORE PATH changes, and PATH changes for the one update call only.
    au_rg="$(command -v git)"; au_gd="$T/au-git"; rm -rf "$au_gd"; mkdir -p "$au_gd"
    printf '%s\n' "$au_rg" > "$au_gd/real"
    cat > "$au_gd/git" <<'AUGIT'
#!/bin/sh
d="$(dirname "$0")"; a=0; p=0
for x in "$@"; do [ "$x" = add ] && a=1; [ "$x" = --pathspec-from-file=- ] && p=1; done
if [ "$a$p" = 11 ]; then
  n="$(cat "$d/count" 2>/dev/null || echo 0)"
  if [ "$(cat "$d/mode")" = every ] || [ "$n" = 0 ]; then
    echo $((n + 1)) > "$d/count"
    echo "fatal: Unable to create '/stand-in/.git/index.lock': File exists." >&2
    exit 128
  fi
fi
exec "$(cat "$d/real")" "$@"
AUGIT
    chmod +x "$au_gd/git"
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache; echo first > "$au_gd/mode"; rm -f "$au_gd/count"
    PATH="$au_gd:$PATH" POLARIS_UPDATE_NO_FANOUT=1 "$SELF" update --repo-only > "$T/au10.out" 2>&1 || { cat "$T/au10.out"; echo "AUTOUPDATE (10) RC FAIL"; exit 1; }
    [ "$(cat "$au_gd/count" 2>/dev/null)" = 1 ] || { cat "$T/au10.out"; echo "AUTOUPDATE (10) STAND-IN FAIL (the stand-in must refuse exactly one add)"; exit 1; }
    [ "$(git rev-parse HEAD^ 2>/dev/null)" = "$au_base" ] && [ "$(git log -1 --format=%s)" = "$au_sub" ] \
      || { cat "$T/au10.out"; git log --oneline -3; echo "AUTOUPDATE (10) COMMIT FAIL (a lock held once is retried into one new commit, the pinned subject)"; exit 1; }
    grep -q '   committed for you: ' "$T/au10.out" || { cat "$T/au10.out"; echo "AUTOUPDATE (10) NOTE FAIL (the committed-for-you note)"; exit 1; }
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache; echo every > "$au_gd/mode"; rm -f "$au_gd/count"
    PATH="$au_gd:$PATH" POLARIS_UPDATE_NO_FANOUT=1 "$SELF" update --repo-only > "$T/au10b.out" 2>&1 || { cat "$T/au10b.out"; echo "AUTOUPDATE (10b) RC FAIL (a lock that never frees still exits 0)"; exit 1; }
    [ "$(cat "$au_gd/count" 2>/dev/null)" = 3 ] || { cat "$T/au10b.out"; echo "AUTOUPDATE (10b) RETRY FAIL (3 tries in all)"; exit 1; }
    [ "$(git rev-parse HEAD)" = "$au_base" ] || { cat "$T/au10b.out"; git log --oneline -3; echo "AUTOUPDATE (10b) COMMIT FAIL (no commit when staging never succeeds)"; exit 1; }
    git diff --cached --quiet || { git diff --cached --name-only; echo "AUTOUPDATE (10b) INDEX FAIL (nothing may be left staged)"; exit 1; }
    [ "$(sed -n 's/^version: *//p' ops/VERSION | head -1 | tr -d ' \r')" = "0.0.2" ] || { cat "$T/au10b.out"; echo "AUTOUPDATE (10b) APPLY FAIL (the update's files stay changed in the tree)"; exit 1; }
    grep -q 'nothing was committed for you' "$T/au10b.out" \
      && grep -qxF "   not committed: git could not stage the update's files — fatal: Unable to create '/stand-in/.git/index.lock': File exists." "$T/au10b.out" \
      || { cat "$T/au10b.out"; echo "AUTOUPDATE (10b) NOTE FAIL (today's note, then the reason from git's first line)"; exit 1; }
    rm -rf "$au_gd"
    # (6) --all over a temp registry holding this fixture, a gone path and a self-hosting repo
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache
    au_home="$T/au-awake"; rm -rf "$au_home" "$T/au-self" "$T/au-gone"
    mkdir -p "$au_home/repos" "$T/au-self/kit/ops" "$T/au-self/ops"; : > "$T/au-self/kit/ops/pack.py"
    cp ops/VERSION "$T/au-self/ops/VERSION"
    printf '%s\n' "$au_mp"      > "$au_home/repos/1-fixture"
    printf '%s\n' "$T/au-gone"  > "$au_home/repos/2-gone"
    printf '%s\n' "$T/au-self"  > "$au_home/repos/3-self"
    POLARIS_AWAKE_HOME="$au_home" "$SELF" update --all --repo-only > "$T/au6.out" 2> "$T/au6.err" || { cat "$T/au6.out" "$T/au6.err"; echo "AUTOUPDATE (6) RC FAIL (--all exits 0 always)"; exit 1; }
    [ "$(sed -n 's/^version: *//p' ops/VERSION | head -1 | tr -d ' \r')" = "0.0.2" ] || { cat "$T/au6.out" "$T/au6.err"; echo "AUTOUPDATE (6) APPLY FAIL (the walk must update this fixture to 0.0.2)"; exit 1; }
    grep -qxF "$au_mp: ✅ POLARIS updated 0.0.1 → 0.0.2 at session start — ops/ and CLAUDE.md are new; re-read your role file before acting" "$T/au6.out" \
      || { cat "$T/au6.out"; echo "AUTOUPDATE (6) PREFIX FAIL (the fixture's line must carry its path prefix)"; exit 1; }
    grep -qxF "$T/au-gone: gone — registry entry removed" "$T/au6.out" || { cat "$T/au6.out"; echo "AUTOUPDATE (6) GONE FAIL (a gone path says so and is pruned)"; exit 1; }
    grep -qxF "$T/au-self: self-hosting — skipped" "$T/au6.out" || { cat "$T/au6.out"; echo "AUTOUPDATE (6) SELF-HOSTING FAIL"; exit 1; }
    [ "$(wc -l < "$T/au6.out" | tr -d ' ')" = "3" ] || { cat "$T/au6.out"; echo "AUTOUPDATE (6) LINE COUNT FAIL (one line per registry entry)"; exit 1; }
    [ ! -f "$au_home/repos/2-gone" ] || { echo "AUTOUPDATE (6) PRUNE FAIL (a gone path's registry entry must be removed — it would fail every future walk)"; exit 1; }
    [ -f "$au_home/repos/1-fixture" ] && [ -f "$au_home/repos/3-self" ] || { ls "$au_home/repos"; echo "AUTOUPDATE (6) PRUNE SCOPE FAIL (only the gone entry leaves the registry)"; exit 1; }
    # (6b) a target too old to know --auto (auto-update.md v2): its COMMITTED ops/polaris is a stub that
    # fails on ANY invocation — the way a 5.24.0 install answered v1's walk. The walk runs THIS kit's
    # copy inside the target and never the target's own entry, so it updates all the same: VERSION
    # reads 0.0.2 and ops/polaris is the real entry again. Committed on top of au_base on purpose —
    # an uncommitted stub is kit dirt, which --auto skips on, a different assertion (2b).
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache .polaris/update.log
    printf '#!/bin/sh\necho "⛔ update: unknown flag --auto" >&2; exit 1\n' > ops/polaris
    git add -- ops/polaris 2>/dev/null; git commit -qm 'autoupdate fixture: an entry that cannot answer --auto'
    [ "$(git status --porcelain)" = "" ] || { git status --porcelain; echo "AUTOUPDATE (6b) FIXTURE FAIL (the stub must be committed, not dirt)"; exit 1; }
    POLARIS_AWAKE_HOME="$au_home" "$SELF" update --all --repo-only > "$T/au6b.out" 2> "$T/au6b.err" || { cat "$T/au6b.out" "$T/au6b.err"; echo "AUTOUPDATE (6b) RC FAIL (--all exits 0 always)"; exit 1; }
    [ "$(sed -n 's/^version: *//p' ops/VERSION | head -1 | tr -d ' \r')" = "0.0.2" ] || { cat "$T/au6b.out" "$T/au6b.err"; echo "AUTOUPDATE (6b) APPLY FAIL (a target whose own CLI cannot answer --auto must still reach 0.0.2 — the walk runs THIS kit's copy, never the target's)"; exit 1; }
    [ "$(head -1 ops/polaris | tr -d '\r')" = "#!/usr/bin/env bash" ] || { head -2 ops/polaris; echo "AUTOUPDATE (6b) ENTRY FAIL (ops/polaris must be the real entry again, not the stub)"; exit 1; }
    grep -q 'unknown flag --auto' "$T/au6b.out" "$T/au6b.err" && { cat "$T/au6b.out" "$T/au6b.err"; echo "AUTOUPDATE (6b) STUB RAN FAIL (the target's own ops/polaris must never be invoked)"; exit 1; }
    grep -qxF "$au_mp: ✅ POLARIS updated 0.0.1 → 0.0.2 at session start — ops/ and CLAUDE.md are new; re-read your role file before acting" "$T/au6b.out" \
      || { cat "$T/au6b.out"; echo "AUTOUPDATE (6b) PREFIX FAIL (the fixture's ✅ line under its path prefix)"; exit 1; }
    # (6)'s apply ran install.sh, which registered this fixture a second time under its own entry name.
    # Until 6.19.0 the walk visited it twice (a stray `⚠ … failed` line for the second visit); now the
    # second entry is the same project, said once and removed (smooth.md § 6), and the fixture is updated once.
    grep -q ': same project as .* — registry entry removed$' "$T/au6b.out" \
      || { cat "$T/au6b.out"; ls "$au_home/repos"; echo "AUTOUPDATE (6b) SAME-PROJECT FAIL (the entry install.sh wrote is the fixture again: one line, removed)"; exit 1; }
    grep -q '⚠ auto-update' "$T/au6b.out" && { cat "$T/au6b.out"; echo "AUTOUPDATE (6b) TWICE FAIL (the fixture must be visited once)"; exit 1; }
    # (6c) a MAJOR on the channel: --all asks (the v1 line under the prefix) and leaves 0.0.1;
    # --all --major is the human's recorded yes and applies (the tarball's version, the ✅ line).
    git reset -q --hard "$au_base"; rm -f .polaris/update-cache .polaris/update.log
    printf 'version: 1.0.0\n' > "$T/chan/VERSION"
    POLARIS_AWAKE_HOME="$au_home" "$SELF" update --all --repo-only > "$T/au6c.out" 2> "$T/au6c.err" || { cat "$T/au6c.out" "$T/au6c.err"; echo "AUTOUPDATE (6c) RC FAIL (a MAJOR under --all must still exit 0)"; exit 1; }
    [ "$(sed -n 's/^version: *//p' ops/VERSION | head -1 | tr -d ' \r')" = "0.0.1" ] || { cat "$T/au6c.out" "$T/au6c.err"; echo "AUTOUPDATE (6c) APPLY FAIL (--all without --major must never apply a MAJOR)"; exit 1; }
    grep -qxF "$au_mp: ⬆ POLARIS 1.0.0 is a MAJOR update (you have 0.0.1) — it will not apply itself; when you want it: bash ops/polaris update" "$T/au6c.out" \
      || { cat "$T/au6c.out"; echo "AUTOUPDATE (6c) ASK FAIL (the pinned MAJOR line under the path prefix)"; exit 1; }
    rm -f .polaris/update-cache
    POLARIS_AWAKE_HOME="$au_home" "$SELF" update --all --repo-only --major > "$T/au6c2.out" 2> "$T/au6c2.err" || { cat "$T/au6c2.out" "$T/au6c2.err"; echo "AUTOUPDATE (6c) MAJOR RC FAIL (--all --major exits 0 always)"; exit 1; }
    printf 'version: 0.0.2\n' > "$T/chan/VERSION"
    [ "$(sed -n 's/^version: *//p' ops/VERSION | head -1 | tr -d ' \r')" = "0.0.2" ] || { cat "$T/au6c2.out" "$T/au6c2.err"; echo "AUTOUPDATE (6c) MAJOR APPLY FAIL (--all --major must apply the MAJOR: ops/VERSION reads the tarball's 0.0.2)"; exit 1; }
    # The suffix is true here and only here: the channel still offers 1.0.0 while the tarball installed
    # 0.0.2, so the tune-up's `behind` finding (tune.md § 5) counts 1 — and since 6.18.1 the update
    # refreshes that verdict after its own commit, so the session-start line says so (tune.md § 2).
    grep -qxF "$au_mp: ✅ POLARIS updated 0.0.1 → 0.0.2 at session start — ops/ and CLAUDE.md are new; re-read your role file before acting · tune-up due (1)" "$T/au6c2.out" \
      || { cat "$T/au6c2.out"; cat .polaris/tune-due 2>/dev/null; echo "AUTOUPDATE (6c) MAJOR SAY FAIL (the usual ✅ line under the prefix — the human typed --major, so it is not a surprise)"; exit 1; }
    [ "$(git stash list)" = "$au_k0" ] || { echo "AUTOUPDATE (6c) STASH FAIL (--all --major never parks)"; exit 1; }
    # hermetic teardown: the installed tree and the pin commit reset away, the three files as found,
    # the fixture's temp state gone, and the tree byte-identical to the way we found it.
    git reset -q --hard "$au_pre"
    # ops/VERSION and CONVENTIONS.md: put back what HEAD holds when the file was tracked and clean at
    # entry (the one form that leaves `git status` with nothing to say — a byte copy can read as
    # modified even when it is not: the handover drill's lesson), the entry bytes when it was dirty
    # or untracked, nothing at all when it was absent.
    for au_v in ops/VERSION ops/CONVENTIONS.md; do
      au_d="$T/au-ver.bak"; [ "$au_v" = ops/CONVENTIONS.md ] && au_d="$T/au-conv.bak"
      if [ ! -f "$au_d" ]; then rm -f "$au_v"
      elif [ "${au_st#*$au_v}" != "$au_st" ]; then cp "$au_d" "$au_v"
      else git checkout -q HEAD -- "$au_v" 2>/dev/null || cp "$au_d" "$au_v"
      fi
    done
    rm -f .polaris/update-cache .polaris/update.log .polaris/install.log .polaris/CLAUDE.md.pre-heal
    rm -rf "$T/polaris-v5" "$T/chan" "$T/kit.tgz" "$au_home" "$T/au-self" "$T/au-ver.bak" "$T/au-conv.bak" "$au_fh" "$au_fo" "$T/au-fo-s1" "$T/au-fo-s2" "$T/au-fo1" "$T/au-git"
    [ "$(git rev-parse HEAD)" = "$au_pre" ] || { echo "AUTOUPDATE HERMETIC FAIL (HEAD must return to where the drill found it)"; exit 1; }
    [ "$(git status --porcelain)" = "$au_st" ] || { echo "entry:"; printf '%s
' "$au_st"; echo "now:"; git status --porcelain; echo "AUTOUPDATE HERMETIC FAIL (the drill must leave the tree exactly as it found it)"; exit 1; }
}
drill_sharedkit() {
    # ---- T-352 sharedkit drill (ops/contracts/shared-kit.md §§ 1-8, hook-dispatch.md § 6) — the whole
    # life of a joined project, in a FAKE machine under $T (HOME, USERPROFILE, CLAUDE_CONFIG_DIR and
    # POLARIS_AWAKE_HOME all inside it; POLARIS_PREFS= ; CLAUDECODE=1, as an agent runs it). The kit
    # under test is zipped twice in the release shape (0.0.1, 0.0.2) and the store holds 0.0.1. Then:
    # join two projects · a command through each launcher · the store's dispatcher answers SessionStart
    # with one JSON object · ONE `update` (a file:// channel naming the 0.0.2 zip and its zip_sha256)
    # moves both projects with no commit and no dirty path · a vendored project migrates as ONE commit
    # and `git revert` of it restores the tree byte for byte. Every user settings file is byte-identical
    # at the end (§ 11). It never reads or writes the spine's repo. No python → a note and a skip.
    sk_py=python3
    "$sk_py" -c pass >/dev/null 2>&1 || sk_py=python
    if ! "$sk_py" -c pass >/dev/null 2>&1; then
      note "sharedkit drill skipped — no python here, and the fixture zips need it"
      return 0
    fi
    sk_d="$T/sharedkit"; rm -rf "$sk_d"; mkdir -p "$sk_d/home/.claude"
    # The kit under test: this tree when it carries the launcher template (the source repo, a store
    # copy); a VENDORED install carries no ops/launcher, so there the release zip beside it — the one
    # CI installed it from — is unpacked and used. Neither → a note and a skip.
    sk_kr="${OPS_DIR%/ops}"
    if [ ! -f "$sk_kr/ops/launcher" ]; then
      if [ -f "$sk_kr/polaris-v5.zip" ] && "$sk_py" -c 'import sys, zipfile; z = zipfile.ZipFile(sys.argv[1]); z.getinfo("polaris-v5/ops/launcher"); z.extractall(sys.argv[2])' \
           "$sk_kr/polaris-v5.zip" "$sk_d/src" >/dev/null 2>&1; then
        sk_kr="$sk_d/src/polaris-v5"
      else
        note "sharedkit drill skipped — this kit carries no ops/launcher and no polaris-v5.zip sits beside it"
        rm -rf "$sk_d"; return 0
      fi
    fi
    ( set -e
      export HOME="$sk_d/home" USERPROFILE="$sk_d/home" CLAUDE_CONFIG_DIR="$sk_d/home/.claude"
      export POLARIS_AWAKE_HOME="$sk_d/home/.claude/polaris/awake" POLARIS_PREFS= CLAUDECODE=1
      export PYTHONIOENCODING=utf-8 PYTHONDONTWRITEBYTECODE=1 POLARIS_UPDATE_NO_FANOUT=1
      unset POLARIS_LAUNCHER POLARIS_LAZY POLARIS_ROOT CI POLARIS_BOOTSTRAP POLARIS_KIT_SRC POLARIS_UPDATE_REEXEC POLARIS_UPDATE_FORCE CLAUDE_PROJECT_DIR
      sk_ph="$CLAUDE_CONFIG_DIR/polaris"
      sk_u="$sk_d"; command -v cygpath >/dev/null 2>&1 && sk_u="/$(cygpath -m "$sk_d")"
      printf '{\n  "theme": "dark"\n}\n' > "$CLAUDE_CONFIG_DIR/settings.json"
      printf '{\n  "permissions": {\n    "allow": []\n  }\n}\n' > "$CLAUDE_CONFIG_DIR/settings.local.json"
      cp "$CLAUDE_CONFIG_DIR/settings.json" "$sk_d/sj0"; cp "$CLAUDE_CONFIG_DIR/settings.local.json" "$sk_d/slj0"
      [ -f "$sk_kr/ops/launcher" ] || { echo "SHAREDKIT KIT FAIL (the kit under test has no ops/launcher)"; exit 1; }
      # the kit under test, LF, in the release shape — kit code only (a dogfooded root's state stays out)
      for sk_v in 0.0.1 0.0.2; do
        "$sk_py" - "$sk_kr" "$sk_d/k-$sk_v.zip" "$sk_v" "file://$sk_u/chan" <<'PY'
import os, sys, zipfile
kr, out, ver, chan = sys.argv[1:5]
skip = ("ops/board", "ops/tests", "ops/contracts", ".claude/worktrees")
def blob(p, rel):
    b = open(p, "rb").read()
    if b"\0" not in b:
        b = b.replace(b"\r\n", b"\n")
    if rel == "ops/VERSION":
        b = ("version: %s\nchannel: %s\nchangelog: none\n" % (ver, chan)).encode()
    return b
names = []
if os.path.isfile(os.path.join(kr, "CLAUDE.md")):
    names.append("CLAUDE.md")
for top in ("ops", ".claude"):
    for root, dirs, fs in os.walk(os.path.join(kr, top)):
        rr = os.path.relpath(root, kr).replace(os.sep, "/")
        dirs[:] = [d for d in dirs if d != "__pycache__" and (rr + "/" + d) not in skip]
        names += [rr + "/" + f for f in fs]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for rel in sorted(names):
        i = zipfile.ZipInfo("polaris-v5/" + rel, date_time=(2026, 1, 1, 0, 0, 0))
        i.create_system = 3
        i.external_attr = (0o100000 | (0o755 if rel in ("ops/polaris", "ops/install.sh") else 0o644)) << 16
        z.writestr(i, blob(os.path.join(kr, rel), rel))
PY
      done
      sk_sha() { POLARIS_HOME="$sk_ph" bash -c ". \"$OPS_DIR/lib/store.sh\"; _sha256 \"\$1\"" _ "$1"; }
      POLARIS_HOME="$sk_ph" bash -c ". \"$OPS_DIR/lib/store.sh\"; _store_put \"\$1\" 0.0.1 \"\$2\" && _store_flip 0.0.1" _ \
        "$sk_d/k-0.0.1.zip" "$(sk_sha "$sk_d/k-0.0.1.zip")" > "$sk_d/put.out" 2>&1 \
        || { cat "$sk_d/put.out"; echo "SHAREDKIT STORE FAIL (_store_put + _store_flip 0.0.1)"; exit 1; }
      [ "$(cat "$sk_ph/kit/current")" = 0.0.1 ] || { echo "SHAREDKIT STORE FAIL (current must name 0.0.1)"; exit 1; }
      sk_kit="$sk_ph/kit/0.0.1/ops/polaris"
      sk_repo() {
        git init -q -b main "$1" 2>/dev/null || { git init -q "$1"; git -C "$1" symbolic-ref HEAD refs/heads/main; }
        ( cd "$1" && git config user.email t@t && git config user.name t && git config core.autocrlf false && echo x > a && git add a && git commit -qm init )
      }
      # (1) join two projects: the launcher, the pointer, `installed · fresh`, no .claude/, no commit
      for sk_p in p1 p2; do
        sk_repo "$sk_d/$sk_p" >/dev/null 2>&1
        sk_h0="$(git -C "$sk_d/$sk_p" rev-parse HEAD)"
        ( cd "$sk_d/$sk_p" && bash "$sk_kit" join ) > "$sk_d/join.out" 2>&1 || { cat "$sk_d/join.out"; echo "SHAREDKIT JOIN FAIL ($sk_p)"; exit 1; }
        [ "$(tail -n 1 "$sk_d/join.out")" = 'installed · fresh' ] || { cat "$sk_d/join.out"; echo "SHAREDKIT JOIN LINE FAIL (last line must be: installed · fresh)"; exit 1; }
        cmp -s "$sk_d/$sk_p/ops/polaris" "$sk_ph/kit/0.0.1/ops/launcher" || { echo "SHAREDKIT JOIN LAUNCHER FAIL (ops/polaris must be the store's launcher, byte for byte)"; exit 1; }
        grep -qx '<!-- POLARIS:BEGIN pointer -->' "$sk_d/$sk_p/CLAUDE.md" || { echo "SHAREDKIT JOIN POINTER FAIL"; exit 1; }
        [ ! -e "$sk_d/$sk_p/.claude" ] || { echo "SHAREDKIT JOIN CLAUDE FAIL (join writes no .claude/)"; exit 1; }
        [ "$(git -C "$sk_d/$sk_p" rev-parse HEAD)" = "$sk_h0" ] || { echo "SHAREDKIT JOIN COMMIT FAIL (join commits nothing)"; exit 1; }
        # (2) a command through the launcher: the store's kit answers
        ( cd "$sk_d/$sk_p" && bash ops/polaris version ) > "$sk_d/ver.out" 2>&1 || { cat "$sk_d/ver.out"; echo "SHAREDKIT LAUNCHER FAIL ($sk_p version)"; exit 1; }
        grep -q 'POLARIS v0\.0\.1 ' "$sk_d/ver.out" || { cat "$sk_d/ver.out"; echo "SHAREDKIT LAUNCHER FAIL (version must read the store's 0.0.1)"; exit 1; }
        ( cd "$sk_d/$sk_p" && git add -A && git commit -qm joined ) >/dev/null 2>&1   # the owner commits the join
      done
      # (3) SessionStart through the store's dispatcher: ONE JSON object carrying the context
      printf '{"session_id":"s1","source":"clear","cwd":"%s","hook_event_name":"SessionStart"}' "$sk_d/p1" \
        | ( cd "$sk_d/p1" && CLAUDE_PROJECT_DIR="$sk_d/p1" bash "$sk_ph/kit/0.0.1/ops/hooks/dispatch.sh" SessionStart ) > "$sk_d/ss.out" 2> "$sk_d/ss.err" \
        || { cat "$sk_d/ss.out" "$sk_d/ss.err"; echo "SHAREDKIT SESSIONSTART RC FAIL"; exit 1; }
      "$sk_py" -c 'import json, sys; o = json.load(open(sys.argv[1], encoding="utf-8")); h = o["hookSpecificOutput"]; sys.exit(0 if list(o) == ["hookSpecificOutput"] and h["hookEventName"] == "SessionStart" and h.get("additionalContext") else 1)' "$sk_d/ss.out" \
        || { cat "$sk_d/ss.out"; echo "SHAREDKIT SESSIONSTART FAIL (one JSON object with additionalContext)"; exit 1; }
      sk_a1="$(git -C "$sk_d/p1" rev-parse HEAD)"; sk_a2="$(git -C "$sk_d/p2" rev-parse HEAD)"
      # (4) ONE update moves both projects: current → 0.0.2, no commit, no dirty path, each reads 0.0.2
      printf 'version: 0.0.2\nzip: file://%s/k-0.0.2.zip\nzip_sha256: %s\n' "$sk_u" "$(sk_sha "$sk_d/k-0.0.2.zip")" > "$sk_d/chan"
      ( cd "$sk_d/p1" && bash ops/polaris update ) > "$sk_d/up.out" 2>&1 || { cat "$sk_d/up.out"; echo "SHAREDKIT UPDATE RC FAIL"; exit 1; }
      [ "$(cat "$sk_ph/kit/current")" = 0.0.2 ] || { cat "$sk_d/up.out"; echo "SHAREDKIT UPDATE FAIL (current must move to 0.0.2)"; exit 1; }
      grep -q 'kit 0\.0\.1 → 0\.0\.2 — 2 project(s) move with it' "$sk_d/up.out" || { cat "$sk_d/up.out"; echo "SHAREDKIT UPDATE LINE FAIL (both joined projects move)"; exit 1; }
      for sk_p in "p1:$sk_a1" "p2:$sk_a2"; do
        sk_q="$sk_d/${sk_p%%:*}"
        [ "$(git -C "$sk_q" rev-parse HEAD)" = "${sk_p#*:}" ] || { echo "SHAREDKIT UPDATE COMMIT FAIL (${sk_p%%:*}: the machine update commits nothing)"; exit 1; }
        [ -z "$(git -C "$sk_q" status --porcelain)" ] || { git -C "$sk_q" status --porcelain; echo "SHAREDKIT UPDATE DIRT FAIL (${sk_p%%:*}: no dirty path)"; exit 1; }
        ( cd "$sk_q" && bash ops/polaris version ) > "$sk_d/ver.out" 2>&1
        grep -q 'POLARIS v0\.0\.2 ' "$sk_d/ver.out" || { cat "$sk_d/ver.out"; echo "SHAREDKIT MOVE FAIL (${sk_p%%:*} must now run 0.0.2)"; exit 1; }
      done
      # (5) migrate a vendored project: ONE commit, the launcher in; (6) git revert restores it byte for byte
      sk_v="$sk_d/vend"; sk_repo "$sk_v" >/dev/null 2>&1
      bash "$sk_ph/kit/0.0.2/ops/install.sh" --quiet "$sk_v" > "$sk_d/inst.out" 2>&1 || { cat "$sk_d/inst.out"; echo "SHAREDKIT VENDORED INSTALL FAIL"; exit 1; }
      printf 'base: main\n' > "$sk_v/ops/CONVENTIONS.md"
      ( cd "$sk_v" && git add -A && git commit -qm vendored ) >/dev/null 2>&1
      sk_b="$(git -C "$sk_v" rev-parse HEAD)"
      ( cd "$sk_v" && bash ops/polaris migrate ) > "$sk_d/mig.out" 2>&1 || { cat "$sk_d/mig.out"; echo "SHAREDKIT MIGRATE FAIL"; exit 1; }
      [ "$(git -C "$sk_v" rev-list --count "$sk_b..HEAD")" = 1 ] || { echo "SHAREDKIT MIGRATE COMMIT FAIL (exactly ONE commit)"; exit 1; }
      cmp -s "$sk_v/ops/polaris" "$sk_ph/kit/0.0.2/ops/launcher" || { echo "SHAREDKIT MIGRATE LAUNCHER FAIL"; exit 1; }
      [ ! -d "$sk_v/ops/lib" ] || { echo "SHAREDKIT MIGRATE KIT FAIL (kit code must leave the project)"; exit 1; }
      [ -z "$(git -C "$sk_v" status --porcelain)" ] || { git -C "$sk_v" status --porcelain; echo "SHAREDKIT MIGRATE DIRT FAIL"; exit 1; }
      git -C "$sk_v" revert --no-edit HEAD > "$sk_d/rev.out" 2>&1 || { cat "$sk_d/rev.out"; echo "SHAREDKIT REVERT FAIL"; exit 1; }
      [ -z "$(git -C "$sk_v" diff "$sk_b" HEAD)" ] || { echo "SHAREDKIT REVERT DIFF FAIL (git diff <before> HEAD must be empty)"; exit 1; }
      git -C "$sk_v" diff --quiet "$sk_b" -- || { echo "SHAREDKIT REVERT TREE FAIL (every tracked file back to its <before> bytes)"; exit 1; }
      # § 11: an agent ran every step above, and no user settings file moved
      cmp -s "$CLAUDE_CONFIG_DIR/settings.json" "$sk_d/sj0" && cmp -s "$CLAUDE_CONFIG_DIR/settings.local.json" "$sk_d/slj0" \
        || { echo "SHAREDKIT NO-SELF-GRANT FAIL (a user settings file changed under CLAUDECODE=1)"; exit 1; }
    ) || exit 1
    rm -rf "$sk_d"
}
