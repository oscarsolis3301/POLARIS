#!/usr/bin/env bash
# POLARIS v6 — Claude Code PreToolUse guard: the primary checkout is not yours to switch.
#
# WHY THIS EXISTS
#   N sessions share ONE primary checkout. Every one of them can today run `git switch`, `git
#   reset` or `git stash` in it and move the ground under the other four — that is exactly how one
#   PR silently carried another session's commits (2026-08-23, plan enforced-isolation). The task
#   worktrees at .polaris/wt/<ID> exist so nobody has to: a Builder's whole life happens there.
#   This hook makes that the enforced default instead of a convention nobody can see.
#
#   Four more commands destroy another session's work just as completely, so the hook learned them
#   too (v2.5): `git worktree remove|prune|move` (one session deleting another's whole workspace),
#   `git clean` in the shared checkout (which takes the gitignored .polaris/ with it — every
#   worktree, the index, the bg logs), `rm -rf .polaris` in any of its spellings, and process kills
#   that select by NAME (`taskkill /IM`, `pkill`, `killall`, `npx kill-port`) — five sessions share
#   this machine, so a launcher reclaiming a port takes down whoever held it. Deleting an origin
#   `feat/<ID>` by hand joins them: it may still be a live worktree's base.
#
# THE CONTRACT — deny is narrow, silence is the default
#   We DENY a short, named list: a checkout-mutating git invocation issued from the PRIMARY
#   worktree, and the destroyers above. Read-only git, every unrelated command, and the
#   checkout-mutating ones inside .polaris/wt/<ID> produce NO OUTPUT AT ALL and the normal
#   permission flow runs untouched. You may always kill a pid you started, dry-run a clean, push a
#   branch, or delete something that is not .polaris.
#   Because a deny costs real work, the parsers err the other way from readonly-allow.sh's: any
#   token they cannot read confidently at command position is left alone. `echo "git switch
#   main"` is allowed on purpose. This is a tripwire, not the authority — `polaris verify` and
#   `polaris handoff` remain that, and they see the diff rather than the command line.
#   Every class carries its own pinned one-line message and its own --test label, and none of them
#   ships without its lines in ops/tests/checkout-guard-denies.expected.
#
#   It is NOT wired into ops/hooks/readonly-allow.sh, and must never be: that hook's safety
#   contract is that it only ever ALLOWS, so its worst bug costs a prompt that would have happened
#   anyway. Deny lives in its own file. The two never disagree — readonly-allow's ra_git_ok
#   whitelists read verbs only, and every verb denied here falls through its final `*) return 1`
#   and produces nothing. (`git stash list`/`show` ARE read-only, so they are excluded below.)
#
# SPEED
#   This runs before EVERY Bash and PowerShell call (matcher `Bash|PowerShell` — on Windows the
#   PowerShell tool is the primary shell, and an unwired shell is a hole the size of the guard), so
#   it forks NOTHING on the common path — no interpreter, no
#   `ops/polaris` (~2.2s of startup), no git. The gates are ordered by cost: one substring test for
#   any of the words our classes need at all, a substring test for a `/.polaris/wt/` segment in cwd
#   (which is by itself proof we are in a task worktree — see wt_path() in ops/lib/core.sh), then
#   the pure-bash parses. Widening gate 1 costs nothing: it is still one `case`, and the extra
#   commands it lets through die in a parse that never forks either. The beat touch in gate 2 is
#   string ops and a `: >` redirect — no new process. ONE `git rev-parse` runs only when a deny is
#   otherwise about to fire, and only for the classes whose verdict depends on WHERE you are. The
#   lesson is ownership-guard's: at 2x its budget that hook was killed and FAILED OPEN, silently
#   dropping its gate. A guard that is slow is a guard that is not there.
#
# TESTING
#   `checkout-guard.sh --test '<cwd>|<command>'` prints `deny:<class>` or `allow` and skips
#   the JSON layer, mirroring readonly-allow.sh --test. Goldens ride on that (drill checkoutguard).

CG_HIT=''                    # set by the parsers: the class that fired (--test only)
# Pinned by ops/contracts/shared-checkout.md § v2.1 / § v2.5 — ONE LINE each, byte-exact, greppable.
CG_MSG="the primary checkout is shared by every session — never switch it: work in your task's worktree (bash ops/polaris claim, then cd .polaris/wt/<ID>); a dirty tree is parked (bash ops/polaris park), never switched around"
CG_MSG_WT="a task worktree may be another session's whole working state — never remove, prune, move or clean one by hand: bash ops/polaris sweep --fix reaps idle worktrees safely, and done/release archive dirty ones"
CG_MSG_PUSH="a remote feat/<ID> may still be a live worktree's base — never delete origin refs by hand: done and sweep --fix delete landed branches with proof"
CG_MSG_KILL="never kill by name or kill the whole tree — five sessions share this machine and their suites: kill one pid you own (kill <pid> · taskkill /PID <pid> · Stop-Process -Id <pid>)"
# kit-gaps.md § 4.2 — deleting or renaming a branch switches nothing, so it gets its own words.
CG_MSG_BRANCH="a branch can hold work no card has landed — deleting or renaming one switches nothing, but it can lose commits: a done card's feat/<ID> goes with bash ops/polaris sweep --fix (git branch -D feat/<ID> is allowed once the card is in done/ and has no worktree); any other branch stays until the owner says"
CG_TESTMODE=0

# ---------------------------------------------------------------- the refusal
# Leaves the PreToolUse decision in HOUT; its caller returns at once. $1 = the class that fired, used
# only by --test so a golden can say WHICH rule caught a line. $2 = the refusal text: ONE emitter, the
# message a variable, so a new class costs a pinned string and nothing else.
cg_deny() {
  if [ "$CG_TESTMODE" = 1 ]; then printf -v HOUT 'deny:%s\n' "$1"; return 0; fi
  printf -v HOUT '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$2"
  return 0
}

# ---------------------------------------------------------------- JSON string read
# Extract a complete JSON string value for "$1" from "$2" into REPLY.
# Returns 1 on ANY irregularity — a missing key, an escape we do not decode, or a closing quote
# that is not followed by , or } . That last check is what makes a truncated read impossible:
# without it a mis-parse could hand back `grep foo` from `grep foo > /etc/passwd` and allow it.
cg_jstr() {
  local key="$1" s="$2" rest ch out='' i=0 len after
  rest="${s#*\"$key\"}"
  [ "$rest" = "$s" ] && return 1
  rest="${rest#"${rest%%[![:space:]]*}"}"
  [ "${rest:0:1}" = ":" ] || return 1
  rest="${rest:1}"
  rest="${rest#"${rest%%[![:space:]]*}"}"
  [ "${rest:0:1}" = '"' ] || return 1
  rest="${rest:1}"
  len=${#rest}
  while [ "$i" -lt "$len" ]; do
    ch="${rest:i:1}"
    if [ "$ch" = '\' ]; then
      i=$((i + 1)); ch="${rest:i:1}"
      case "$ch" in
        n)        out="$out
";;
        t)        out="$out	";;
        r)        ;;                      # a bare CR changes nothing we parse
        '"'|'\'|/) out="$out$ch";;
        *)        return 1;;              # \u, \b, \f — refuse to guess
      esac
      i=$((i + 1)); continue
    fi
    if [ "$ch" = '"' ]; then
      after="${rest:i+1}"
      after="${after#"${after%%[![:space:]]*}"}"
      case "${after:0:1}" in
        ','|'}') REPLY="$out"; return 0;;
        *)       return 1;;
      esac
    fi
    out="$out$ch"; i=$((i + 1))
  done
  return 1
}

# ---------------------------------------------------------------- the parse
# rc 0 = "$1" contains a checkout-mutating git invocation; CG_HIT names its subcommand.
# rc 1 = it does not, or we could not read it confidently — and those two are deliberately the
# same answer. A false negative here costs nothing (verify/handoff still see the diff); a false
# positive blocks work that was never wrong. So every doubt resolves to 1.
#
# Whitespace tokenizing only, and a git token counts ONLY at command position: the start of the
# line, or after a separator, carried through `VAR=val`, env/time/nice/nohup/command and the
# keywords that can precede a command. A token carrying a quote character is opaque — that is what
# keeps `echo "git switch main"` allowed. `set -f` stops the shell globbing `*.c` against the disk
# while we split. PowerShell reads the same way: `{` opens a block exactly as `;` ends a command
# (`if ($?) { git switch main }`, `… | % {git stash}`), `if`/`elseif`/`foreach` are keywords like
# `then`/`do` whose `(…)` condition reads as data, and a `}` glued to the subcommand ends the
# invocation. The entry
# block has already turned every separator INSIDE quotes into `_`, so none of these ever split a
# quoted argument.
cg_mutating_git() {
  local cmd="$1" tok sub nxt cmdpos=1 wasglob=0 dry st wt
  CG_HIT=''
  case "$-" in *f*) wasglob=1;; esac
  set -f
  local IFS=$' \t\n'
  set -- $cmd
  [ "$wasglob" = 1 ] || set +f
  while [ $# -gt 0 ]; do
    tok="$1"; shift
    # a quoted stretch is data, not a command line — never read a git out of it
    case "$tok" in *\"*|*\'*) cmdpos=0; continue;; esac
    # `a;git …`, `&&`, `|`, `{`: what follows the LAST separator inside the token is a fresh command
    case "$tok" in
      *[\;\|\&\{]*) cmdpos=1; tok="${tok##*[;|&\{]}"; [ -n "$tok" ] || continue;;
    esac
    if [ "$cmdpos" = 1 ]; then
      case "$tok" in
        git|git.exe|*/git|*/git.exe)
          while [ $# -gt 0 ]; do                       # pre-subcommand options
            case "$1" in
              *[\;\|\&]*) break;;                        # a separator ends this invocation
              -C|-c|--git-dir|--work-tree|--namespace) shift; shift;;
              -*) shift;;
              *) break;;
            esac
          done
          # `git fetch;git rebase x`: the separator rides on the subcommand token. Read the
          # subcommand out of it but DO NOT consume the token — hand it back to the outer loop at
          # command position, which is what makes the second invocation visible at all.
          sub="${1:-}"; nxt=''
          case "$sub" in
            *[\;\|\&\}]*) cmdpos=1; sub="${sub%%[;|&\}]*}";;
            *) [ $# -gt 0 ] && shift
               nxt="${1:-}"; nxt="${nxt%%[;|&\}]*}"    # the subcommand's own first argument
               cmdpos=0;;
          esac
          case "$sub" in
            switch|checkout|reset|merge|rebase|cherry-pick) CG_HIT="$sub"; return 0;;
            # restore rewrites the working tree unless it is told to touch the index alone:
            # --staged/-S WITHOUT --worktree/-W is the one form that leaves every file in place
            restore)  st=0; wt=0
                      while [ $# -gt 0 ]; do
                        case "$1" in
                          *[\;\|\&]*|--) break;;
                          --staged)      st=1;;
                          --worktree)    wt=1;;
                          --*)           ;;
                          -*)            case "$1" in *S*) st=1;; esac
                                         case "$1" in *W*) wt=1;; esac;;
                        esac
                        shift
                      done
                      [ "$st" = 1 ] && [ "$wt" = 0 ] || { CG_HIT=restore; return 0; };;
            # list/show are the two read-only stash forms — the same two readonly-allow.sh allows
            stash)    case "$nxt" in list|show) ;; *) CG_HIT=stash; return 0;; esac;;
            # `list` is the read-only worktree form and stays silent; the other three END another
            # session's working state, so they are denied from EVERY checkout (see the entry block).
            worktree) case "$nxt" in
                        add)    CG_HIT=worktree; return 0;;
                        remove) CG_HIT=worktree-remove; return 0;;
                        prune)  CG_HIT=worktree-prune; return 0;;
                        move)   CG_HIT=worktree-move; return 0;;
                      esac;;
            clean)    dry=0                            # -n/--dry-run anywhere in THIS invocation
                      while [ $# -gt 0 ]; do
                        case "$1" in
                          *[\;\|\&]*) break;;
                          --dry-run)  dry=1;;
                          --*)        ;;
                          -*n*)       dry=1;;          # -n, and -n folded into a flag cluster
                        esac
                        shift
                      done
                      [ "$dry" = 1 ] || { CG_HIT=clean; return 0; };;
            push)     while [ $# -gt 0 ]; do           # --delete/-d/:ref anywhere in THIS invocation
                        case "$1" in
                          *[\;\|\&]*)   break;;
                          --delete|-d)  CG_HIT=push-delete; return 0;;
                          :*)           CG_HIT=push-delete; return 0;;
                        esac
                        shift
                      done;;
            # -D/-m/-M anywhere in THIS invocation. Plain -d is NOT here: git refuses it for an
            # unmerged branch or one checked out in any worktree, so it never moves a checkout.
            branch)   while [ $# -gt 0 ]; do
                        case "$1" in
                          *[\;\|\&]*) break;;
                          -D|-m|-M)   CG_HIT=branch; return 0;;
                        esac
                        shift
                      done;;
          esac
          continue;;
      esac
      case "$tok" in
        env|time|nice|nohup|command|'('|'{'|'!'|then|else|do) continue;;   # still command position
        if|elseif|foreach) continue;;                                     # PowerShell's, too
        [A-Za-z_]*=*) continue;;                                          # VAR=val prefix
      esac
    fi
    cmdpos=0
  done
  return 1
}

# ---------------------------------------------------------------- the parse, part two
# The destroyers that are not git: recursive deletes aimed at .polaris (which holds EVERY session's
# worktree, index and bg logs) and process kills that select by NAME rather than by pid (the "port
# 8001 instance vanished" incident — a launcher reclaiming a port killed whoever held it).
# Same rc contract, same tokenizer, same bias as cg_mutating_git: every doubt resolves to 1. You may
# always kill what you started — `kill <pid>`, `taskkill /PID <pid>`, `Stop-Process -Id <pid>` — and
# you may always delete something that is not .polaris.
cg_mutating_other() {
  local cmd="$1" tok cmdpos=1 wasglob=0 rec pol
  CG_HIT=''
  case "$-" in *f*) wasglob=1;; esac
  set -f
  local IFS=$' \t\n'
  set -- $cmd
  [ "$wasglob" = 1 ] || set +f
  while [ $# -gt 0 ]; do
    tok="$1"; shift
    case "$tok" in *\"*|*\'*) cmdpos=0; continue;; esac
    case "$tok" in
      *[\;\|\&\{]*) cmdpos=1; tok="${tok##*[;|&\{]}"; [ -n "$tok" ] || continue;;
    esac
    if [ "$cmdpos" = 1 ]; then
      case "$tok" in
        rm|rm.exe|*/rm)                                # recursive AND aimed at .polaris
          rec=0; pol=0
          while [ $# -gt 0 ]; do
            case "$1" in
              *[\;\|\&]*)   break;;
              --recursive)  rec=1;;
              --*)          ;;
              -*[rR]*)      rec=1;;
            esac
            case "$1" in *.polaris*) pol=1;; esac
            shift
          done
          [ "$rec" = 1 ] && [ "$pol" = 1 ] && { CG_HIT=rm-polaris; return 0; }
          continue;;
        Remove-Item|remove-item)
          rec=0; pol=0
          while [ $# -gt 0 ]; do
            case "$1" in
              *[\;\|\&]*) break;;
              -[Rr]ec*)   rec=1;;
            esac
            case "$1" in *.polaris*) pol=1;; esac
            shift
          done
          [ "$rec" = 1 ] && [ "$pol" = 1 ] && { CG_HIT=rm-polaris; return 0; }
          continue;;
        taskkill|taskkill.exe|*/taskkill)              # /IM selects by image name; /PID is yours
          while [ $# -gt 0 ]; do
            case "$1" in
              *[\;\|\&]*)             break;;
              /[Ii][Mm]|/[Ii][Mm]:*)  CG_HIT=kill-broad; return 0;;
            esac
            shift
          done
          continue;;
        Stop-Process|stop-process)                     # -Id is pid-targeted; -Name and a bare
          rec=0                                        # `Get-Process x | Stop-Process` are not
          while [ $# -gt 0 ]; do
            case "$1" in
              *[\;\|\&]*)       break;;
              -[Ii]d|-[Ii]d:*)  rec=1;;
            esac
            shift
          done
          [ "$rec" = 1 ] || { CG_HIT=kill-broad; return 0; }
          continue;;
        pkill|killall|*/pkill|*/killall) CG_HIT=kill-broad; return 0;;
        kill|*/kill)                                   # `kill -9 -1` is the whole session tree
          while [ $# -gt 0 ]; do
            case "$1" in
              *[\;\|\&]*) break;;
              -1)         CG_HIT=kill-broad; return 0;;
            esac
            shift
          done
          continue;;
        fuser|*/fuser)                                 # -k kills whoever holds the port
          while [ $# -gt 0 ]; do
            case "$1" in
              *[\;\|\&]*) break;;
              --kill)     CG_HIT=kill-broad; return 0;;
              --*)        ;;
              -*k*)       CG_HIT=kill-broad; return 0;;
            esac
            shift
          done
          continue;;
        npx|npx.cmd|*/npx)                             # npx kill-port <port> — a name kill by proxy
          while [ $# -gt 0 ]; do
            case "$1" in
              *[\;\|\&]*) break;;
              kill-port)  CG_HIT=kill-broad; return 0;;
            esac
            shift
          done
          continue;;
      esac
      case "$tok" in
        env|time|nice|nohup|command|'('|'{'|'!'|then|else|do) continue;;   # still command position
        if|elseif|foreach) continue;;                                     # PowerShell's, too
        [A-Za-z_]*=*) continue;;                                          # VAR=val prefix
      esac
    fi
    cmdpos=0
  done
  CG_HIT=''
  return 1
}

# ---------------------------------------------------------------- the watchdog rule (never-stall § 6.1)
# Claude Code never kills a command at its timeout — it moves it to the background, where nothing
# watches it. So a call that runs in the background, asks for a long timeout, detaches itself, or
# starts with a command POLARIS has seen take over 100 s is refused, with the remedy in one line:
# run it under the watchdog. `bg …` and `watch …` ARE the watchdog, so they are exempt. Deny-only —
# never a rewrite: Claude Code judges permissions against the rewritten line, which would ride the
# `bash ops/polaris` allow. Builtins only. rc 0 + CG_WHY = deny; rc 1 = not this rule's business.
# The numbers and the boolean are read with [[ =~ ]] on the raw payload: inside any JSON string a
# quote is escaped, so `"timeout":` can only match a real key, never text inside the command.
_cg_watch() {
  local s t w re n lim p sec w3 pri
  CG_WHY=''
  s="${CG_CMD#"${CG_CMD%%[![:space:]]*}"}"
  case "$s" in
    'cd '*) t="${s#cd}"; t="${t#"${t%%[![:blank:]]*}"}"; w="${t%%[[:space:]]*}"; t="${t#"$w"}"
            t="${t#"${t%%[![:blank:]]*}"}"
            case "$t" in '&& '*) s="${t#&&}"; s="${s#"${s%%[![:blank:]]*}"}";; esac;;
  esac
  case "$s" in
    'bash ops/polaris bg '*|'bash ops/polaris watch '*|'ops/polaris bg '*|'ops/polaris watch '*) return 1;;
    'bash ops/polaris bg'|'bash ops/polaris watch'|'ops/polaris bg'|'ops/polaris watch') return 1;;
  esac
  re='"run_in_background"[[:space:]]*:[[:space:]]*true'
  if [[ $IN =~ $re ]]; then CG_WHY='background call'; return 0; fi
  re='"timeout"[[:space:]]*:[[:space:]]*([0-9]+)'
  if [[ $IN =~ $re ]]; then
    n="${BASH_REMATCH[1]}"; n="${n#"${n%%[!0]*}"}"; [ -n "$n" ] || n=0
    lim=300; case "$IN" in *'"agent_id"'*) lim=170;; esac
    if [ "${#n}" -gt 12 ]; then CG_WHY="timeout ${n:0:${#n}-3}s over ${lim}s"; return 0; fi
    if [ "$n" -gt $(( lim * 1000 )) ]; then CG_WHY="timeout $(( n / 1000 ))s over ${lim}s"; return 0; fi
  fi
  case "$CG_CMD" in
    *'&'*|*nohup*|*setsid*|*disown*|*Start-Process*|*start-process*|*Start-Job*|*start-job*) _cg_mask
      t="$CG_O"
      while : ; do
        case "$t" in *'&'*) ;; *) break;; esac
        p="${t%%&*}"; t="${t#*&}"
        case "${t:0:1}" in '&') t="${t:1}"; continue;; '>') continue;; esac
        case "${p: -1}" in '>'|'|') continue;; esac
        w="${t#"${t%%[![:blank:]]*}"}"
        case "${w:0:1}" in ''|';'|')'|$'\n') CG_WHY='detaches (&)'; return 0;; esac
      done
      re=$'(^|[;&|({\n])[[:blank:]]*(nohup|setsid|disown|Start-Process|start-process|Start-Job|start-job)([[:space:];]|$)'
      if [[ $CG_O =~ $re ]]; then CG_WHY="detaches (${BASH_REMATCH[2]})"; return 0; fi;;
  esac
  pri="${CG_CWD//\\//}"; pri="${pri%%/.polaris/wt/*}"
  if [ -n "$pri" ] && [ -f "$pri/.polaris/bg/long.tsv" ]; then
    w3=''; n=0
    case "$-" in *f*) t=1;; *) t=0; set -f;; esac
    for w in $s; do w3="$w3${w3:+ }$w"; n=$(( n + 1 )); [ "$n" -lt 3 ] || break; done
    [ "$t" = 1 ] || set +f
    while IFS=$'\t' read -r p sec; do
      p="${p%$'\r'}"; sec="${sec%$'\r'}"
      [ -n "$p" ] || continue
      case "$w3" in "$p"|"$p "*) CG_WHY="learned long: $p took ${sec}s"; return 0;; esac
    done < "$pri/.polaris/bg/long.tsv"
  fi
  return 1
}

# ---------------------------------------------------------------- the worktree merge/rebase rule (§ 16.6)
# A subagent's Bash keeps the session's START folder as its cwd, so `cd .polaris/wt/T-1 && git merge
# main` arrived with the PRIMARY in "cwd" and was refused — a builder could not update its own stale
# branch. _cg_wtok (rc 0 = allow) reads the command's OWN working directory instead and allows ONLY when:
# every git invocation that mutates a checkout is a merge, rebase, cherry-pick, reset, restore or stash
# (kit-gaps.md § 4.1 — switch, checkout, worktree, clean and branch never pass), none of them switches a branch
# (`rebase --onto`, `rebase <upstream> <branch>`, a valued option are refused), no destroyer rides
# along, the one `cd`/`Set-Location` comes first and is chained by `&&` alone, and the directory each
# one runs in (that cd, or `git -C`) lies inside <primary>/.polaris/wt/<ID> whose own .git file points
# at a HEAD on refs/heads/feat/<ID>.
# Any doubt — `$(`, a backtick, `..`, `~`, `$`, --git-dir/--work-tree/-c, a quoted path with a space,
# an unreadable file — is rc 1, and the deny that was about to fire fires unchanged. Builtins only.
_cg_wtok() {
  local hit="$CG_HIT" s seg d="" t w n cdok=1 rc=1 wasglob=0
  case "$-" in *f*) wasglob=1;; esac
  case "$CG_O" in *'$('*|*'`'*|*'<('*) return 1;; esac
  s="${CG_O//[;&|\{\}]/$'\n'}"
  while : ; do
    seg="${s%%$'\n'*}"
    seg="${seg#"${seg%%[![:blank:]]*}"}"; seg="${seg%"${seg##*[![:blank:]]}"}"
    if [ -n "$seg" ]; then
      case "$seg" in
        cd|cd[[:blank:]]*|Set-Location[[:blank:]]*|set-location[[:blank:]]*|sl[[:blank:]]*|pushd[[:blank:]]*)
          [ "$cdok" = 1 ] || { rc=1; break; }
          # a failed cd must stop the line, or the merge runs in the primary after all: `&&` only —
          # the cd chained by `&&`, and no `;`, `||`, lone `&`, newline or block anywhere after it.
          t="${CG_O#*"$seg"}"; t="${t#"${t%%[![:blank:]]*}"}"
          case "$t" in '&&'*) ;; *) rc=1; break;; esac
          t="${t//&&/}"; t="${t//>&/}"; t="${t//&>/}"
          case "$t" in *[\;\&\{\}]*|*'||'*|*$'\n'*) rc=1; break;; esac
          t="${seg#*[[:blank:]]}"; [ "$t" != "$seg" ] || { rc=1; break; }
          t="${t#"${t%%[![:blank:]]*}"}"
          case "$t" in -Path[[:blank:]]*|-LiteralPath[[:blank:]]*) t="${t#*[[:blank:]]}"; t="${t#"${t%%[![:blank:]]*}"}";; esac
          _cg_wtpath "$t" "${CG_CWD//\\//}" || { rc=1; break; }
          d="$REPLY";;
        *)
          cg_mutating_other "$seg" && { rc=1; break; }
          if cg_mutating_git "$seg"; then
            case "$CG_HIT" in merge|rebase|cherry-pick|reset|restore|stash) ;; *) rc=1; break;; esac
            case "$seg" in *--git-dir*|*--work-tree*|*GIT_DIR*|*GIT_WORK_TREE*|*' -c '*) rc=1; break;; esac
            w="${d:-${CG_CWD//\\//}}"
            case "$seg" in
              *' -C '*) t="${seg#* -C }"; t="${t#"${t%%[![:blank:]]*}"}"
                        _cg_wtpath "$t" "$w" || { rc=1; break; }
                        w="$REPLY";;
            esac
            if [ "$CG_HIT" = rebase ]; then
              t="${seg#*rebase}"; n=0
              set -f; set -- $t; [ "$wasglob" = 1 ] || set +f
              for t in ${1+"$@"}; do
                case "$t" in
                  --onto*|-s|-X|-x|--exec|--strategy|--strategy-option) n=9;;
                  -*) ;;
                  *) n=$(( n + 1 ));;
                esac
              done
              [ "$n" -le 1 ] || { rc=1; break; }
            fi
            _cg_wtis "$w" || { rc=1; break; }
            rc=0
          fi;;
      esac
      cdok=0
    fi
    case "$s" in *$'\n'*) s="${s#*$'\n'}";; *) break;; esac
  done
  CG_HIT="$hit"
  return "$rc"
}

# _cg_wtpath <word> <base> — REPLY = the directory a cd/-C word names, slashes folded; rc 1 when it
# cannot be read with certainty (no word, a quoted stretch with a blank, `~`, `$`, a glob, a `..`).
_cg_wtpath() {
  local t="$1" b="$2"
  case "$t" in
    \"*) t="${t#\"}"; case "$t" in *\"*) t="${t%%\"*}";; *) return 1;; esac;;
    \'*) t="${t#\'}"; case "$t" in *\'*) t="${t%%\'*}";; *) return 1;; esac;;
    *)   t="${t%%[[:blank:]]*}";;
  esac
  case "$t" in ''|*[[:blank:]]*|*'~'*|*'$'*|*'*'*|*'?'*|*'['*) return 1;; esac
  t="${t//\\//}"
  case "/$t/" in */../*) return 1;; esac
  case "$t" in
    /*|[A-Za-z]:/*) REPLY="$t";;
    *) [ -n "$b" ] || return 1; REPLY="${b%/}/$t";;
  esac
  return 0
}

# _cg_wtis <dir> — rc 0 when <dir> lies inside <primary>/.polaris/wt/<ID> and that worktree's own
# .git FILE (a linked worktree; the primary has a .git DIRECTORY) points at a HEAD on feat/<ID>.
_cg_wtis() {
  local d="$1" id r g="" h=""
  case "$d" in */.polaris/wt/*) ;; *) return 1;; esac
  id="${d#*/.polaris/wt/}"; id="${id%%/*}"
  case "$id" in ''|*[!A-Za-z0-9._-]*|.*) return 1;; esac
  r="${d%%/.polaris/wt/*}/.polaris/wt/$id"
  [ -f "$r/.git" ] || return 1
  read -r g 2>/dev/null < "$r/.git" || [ -n "$g" ] || return 1
  g="${g%$'\r'}"; case "$g" in 'gitdir: '*) g="${g#gitdir: }";; *) return 1;; esac
  g="${g//\\//}"
  case "$g" in /*|[A-Za-z]:/*) ;; *) g="$r/$g";; esac
  read -r h 2>/dev/null < "$g/HEAD" || [ -n "$h" ] || return 1
  [ "${h%$'\r'}" = "ref: refs/heads/feat/$id" ]
}


# _cg_mask — CG_CMD with every ; | & { between a pair of quotes turned into _ (the quotes themselves
# stay, so the stretch still reads as opaque), left in CG_O. A \" never closes a stretch; an unclosed
# quote runs to the end of the line. One expansion per quote, no per-character loop: this path sees
# long commit messages.
_cg_mask() {
  CG_S="${CG_CMD//\\\"/__}"; CG_O=''
  while : ; do
    CG_H="${CG_S%%[\"\']*}"                                 # everything up to the next quote
    [ "$CG_H" = "$CG_S" ] && { CG_O="$CG_O$CG_S"; break; }
    CG_Q="${CG_S:${#CG_H}:1}"; CG_S="${CG_S:${#CG_H}+1}"; CG_O="$CG_O$CG_H$CG_Q"
    CG_H="${CG_S%%"$CG_Q"*}"                                  # the quoted stretch itself
    CG_O="$CG_O${CG_H//[;|&\{]/_}"
    [ "$CG_H" = "$CG_S" ] && break
    CG_O="$CG_O$CG_Q"; CG_S="${CG_S:${#CG_H}+1}"
  done
}

# ---------------------------------------------------------------- entry
# The body of _cg_hook (below): IN holds the payload, HOUT gets the verdict, and every `return` was
# an `exit` of the standalone script. Top-level names carry CG_ so the four guards can share a shell.
_cg_run() {
CG_TESTMODE=0; CG_HIT=''
if [ "${1:-}" = "--test" ]; then
  CG_TESTMODE=1
  CG_ARG="${2:-}"
  CG_CWD="${CG_ARG%%|*}"
  CG_CMD="${CG_ARG#*|}"
  [ "$CG_CMD" = "$CG_ARG" ] && CG_CMD=''            # no `|` in the argument: nothing to judge
else
  # No tool_name test: the settings.json matcher is `Bash|PowerShell`, both tools carry their line
  # in tool_input.command, and a payload with no tool_input.command is not a command line
  # whatever tool sent it.
  cg_jstr command "${IN#*\"tool_input\"}" || return 0
  CG_CMD="$REPLY"
  CG_CWD=''
  cg_jstr cwd "$IN" && CG_CWD="$REPLY"
fi

# One-shot block: every `break` is an allow, and the only way out the bottom is a deny.
while : ; do
  [ -n "$CG_CMD" ] || break
  # The beat, ahead of every gate (never-stall § 6.2): every Bash/PowerShell call in a task worktree
  # proves it is alive — touch the liveness beat (worktree-liveness.md § beat writers) with string
  # ops and a `: >`, best effort, before any verdict — a missing dir is silently skipped and the
  # answer never changes. `2>/dev/null` sits BEFORE the `>`: redirections are applied left to right,
  # so the contract's literal order suppresses nothing and a missing worktrees dir would print.
  case "${CG_CWD//\\//}" in
    */.polaris/wt/*)
      CG_P="${CG_CWD//\\//}"; CG_W="${CG_P##*/.polaris/wt/}"; CG_W="${CG_W%%/*}"; : 2>/dev/null > "${CG_P%%/.polaris/wt/*}/.git/worktrees/$CG_W/polaris-beat" || true;;
  esac
  # gate 0(never-stall § 6.1): the payload form only — --test carries no timeout, background or agent.
  if [ "$CG_TESTMODE" = 0 ] && _cg_watch; then
    # a learned prefix must not break the JSON. The quotes ride in variables: a quoted operand in
    # ${//} keeps its backslash on bash ≤ 4.2 (macOS /bin/bash 3.2), and `\'` is no JSON escape.
    CG_Q='"'; CG_A="'"; CG_WHY="${CG_WHY//$CG_Q/$CG_A}"; CG_WHY="${CG_WHY//\\//}"
    cg_deny watch "POLARIS: $CG_WHY — long or detached commands run under the watchdog: bash ops/polaris watch -- <cmd> (or bg run <name> -- <cmd>)"
    return 0
  fi
  # gate 1: no forks. Nothing here can be one of our classes, so nothing else runs.
  case "$CG_CMD" in *git*|*rm*|*Remove-Item*|*kill*|*Stop-Process*|*fuser*) ;; *) break;; esac
  [ -n "$CG_CWD" ] || CG_CWD="$(pwd)"
  # gate 2: still no forks. A /.polaris/wt/ segment in cwd IS proof of a task worktree — every
  # one of them lives at <primary>/.polaris/wt/<ID> (wt_path(), ops/lib/core.sh), so no probe can
  # tell us anything the path has not already said. Backslashes fold to slashes first, because
  # Claude Code hands us a Windows cwd. Being inside a worktree excuses switching THAT checkout,
  # never removing/pruning/moving one or killing another session's processes — those fall through.
  case "${CG_CWD//\\//}" in
    */.polaris/wt/*)
      case "$CG_CMD" in *worktree*|*rm*|*Remove-Item*|*kill*|*Stop-Process*|*fuser*) ;; *) break;; esac;;
  esac
  # gate 3: no forks — the two pure-bash parses. Either one sets CG_HIT. A separator INSIDE quotes is
  # data, never a split: `-m "tidy ; git switch x"` is one argument. So every ; | & { between a
  # pair of quotes turns into _ first — the quotes themselves stay, so the stretch still reads as
  # opaque (_cg_mask, shared with the watchdog rule).
  _cg_mask
  cg_mutating_git "$CG_O" || cg_mutating_other "$CG_O" || break
  # gate 3b (never-stall § 16.6): a merge or rebase whose OWN working directory — a leading `cd`, or
  # `git -C` — is a task worktree on its feat/<ID> updates that branch and nothing else. Still no forks.
  # kit-gaps § 4.1 widens it to cherry-pick, reset, restore and stash under exactly the same rules.
  case "$CG_HIT" in merge|rebase|cherry-pick|reset|restore|stash) _cg_wtok && break;; esac
  # gate 3c (kit-gaps § 4.3): the WHOLE line is `git branch -D feat/<ID>` — one invocation, -D only, one
  # branch, no separator or redirect — and <primary>/ops/board/done/<ID>.md exists while
  # <primary>/.polaris/wt/<ID> does not; <primary> is the cwd. File tests only, inline (no new function:
  # hook-dispatch pins the guards' function count). Any doubt falls through and the deny fires.
  if [ "$CG_HIT" = branch ]; then
    CG_T="${CG_O#"${CG_O%%[![:space:]]*}"}"; CG_T="${CG_T%"${CG_T##*[![:space:]]}"}"
    case "$CG_T" in 'git branch -D feat/'*|'git.exe branch -D feat/'*) CG_T="${CG_T#* -D feat/}";; *) CG_T='';; esac
    case "$CG_T" in ''|*[!A-Za-z0-9._-]*|.*) ;; *)
      CG_P="${CG_CWD//\\//}"; CG_P="${CG_P%/}"
      [ -n "$CG_P" ] && [ -f "$CG_P/ops/board/done/$CG_T.md" ] && [ ! -e "$CG_P/.polaris/wt/$CG_T" ] && break;;
    esac
  fi
  # gate 4: placement. Some classes end another session's work from ANY checkout — there is no
  # cwd where removing a worktree, deleting .polaris or killing by name is the right move — so
  # they skip the probe entirely and cost nothing.
  case "$CG_HIT" in
    worktree-remove|worktree-prune|worktree-move|rm-polaris|kill-broad) ;;
    *)
      # Only now is a fork worth paying for. In the primary, --git-dir and --git-common-dir are the
      # same directory; in a linked worktree --git-dir is <common>/worktrees/<name>. Unreadable (not
      # a repo, no git, an ancient git) fails CLOSED: a checkout-mutating command we cannot place is
      # refused, because the cost of being wrong runs the other way here.
      CG_GD="$(git -C "$CG_CWD" rev-parse --git-common-dir --git-dir 2>/dev/null)" || CG_GD=''
      if [ -n "$CG_GD" ]; then
        case "$CG_GD" in
          *$'\n'*) [ "${CG_GD%%$'\n'*}" = "${CG_GD#*$'\n'}" ] || break;; # differ → linked worktree → allow
          *) ;;                                                    # one line only → cannot tell → deny
        esac
      fi;;
  esac
  case "$CG_HIT" in
    worktree-remove|worktree-prune|worktree-move|clean|rm-polaris) cg_deny "$CG_HIT" "$CG_MSG_WT";;
    push-delete)                                                   cg_deny "$CG_HIT" "$CG_MSG_PUSH";;
    kill-broad)                                                    cg_deny "$CG_HIT" "$CG_MSG_KILL";;
    branch)                                                        cg_deny "$CG_HIT" "$CG_MSG_BRANCH";;
    *)                                                             cg_deny "$CG_HIT" "$CG_MSG";;
  esac
  return 0                                  # cg_deny left the verdict in HOUT
done

[ "$CG_TESTMODE" = 1 ] && printf -v HOUT '%s\n' allow
return 0
}

# ---------------------------------------------------------------- the entry function
# hook-dispatch.md § 1: IN in, HOUT/HERR/HRC out; never prints, exits or reads stdin. The standalone
# script always ran under `set -u`, so the body does too, and the caller's nounset is put back as found.
_cg_hook() {
  HOUT=''; HERR=''; HRC=0
  # review-gate § 12.1: the review guard runs first on every Bash/PowerShell payload (never --test). Its
  # file sits beside this one and the source costs no fork; the guard's own first test (linear, builtins)
  # returns at once for a command that names neither polaris nor either folder. Missing or broken →
  # skipped (fail open), and this guard runs unchanged.
  if [ "${1:-}" != --test ]; then
    IN="${IN:-}"; case "$IN" in
      *'"tool_input"'*)
        CG_RV="${BASH_SOURCE[0]//\\//}"; case "$CG_RV" in */*) CG_RV="${CG_RV%/*}";; *) CG_RV=.;; esac
        declare -F _rv_guard >/dev/null || . "$CG_RV/review-guard.sh" 2>/dev/null || :
        if declare -F _rv_guard >/dev/null; then _rv_guard || :; [ -z "$HOUT" ] || return 0; fi;;
    esac
  fi
  CG_OPT="$-"; set -u
  _cg_run ${1+"$@"} || :
  case "$CG_OPT" in *u*) ;; *) set +u;; esac
  return 0
}

# --- standalone face: executed, not sourced → exactly what the script always printed, and exit 0.
#     --test never read stdin, and still does not.
case "${BASH_SOURCE[0]}" in "$0") IN=''; [ "${1:-}" = --test ] || IFS= read -r -d '' IN 2>/dev/null; _cg_hook "$@"; printf '%s' "$HOUT"; [ -z "$HERR" ] || printf '%s' "$HERR" >&2; exit "$HRC";; esac
