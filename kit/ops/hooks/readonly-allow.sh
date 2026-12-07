#!/usr/bin/env bash
# POLARIS v5 — Claude Code PreToolUse auto-approver for provably read-only Bash.
#
# WHY THIS EXISTS
#   Plan mode is where an agent reads the repo to build a plan, and every read it makes through
#   Bash used to stop and ask a human. Allowlists cannot fix that: `Bash(grep:*)` matches only a
#   SINGLE command, and Claude Code decomposes `find … | xargs wc -l | sort | head` into its parts,
#   asking about each one it does not recognise. Measured 2026-07-25: a machine with 123 allow
#   entries still prompted, because ~110 of them were one-off literal command strings captured
#   from past "yes" clicks and could never match again. An allowlist also starts EMPTY in every
#   new repo and on every new machine — so it can never satisfy "never ask me again, anywhere".
#   This hook can: it ships inside the kit, installs with it, and needs no per-user setup.
#
# THE CONTRACT — the only thing that keeps this safe
#   Deny by default. We emit an "allow" decision ONLY for a command we have fully parsed and
#   proven read-only, token by token. ANY doubt — an unknown verb, an unparsed construct, a
#   redirection we do not recognise, a quote that never closes — produces NO OUTPUT AT ALL, and
#   Claude Code's normal permission flow runs untouched. So the worst bug in here costs a
#   prompt that would have happened anyway. It can never grant something it did not understand.
#
#   Corollary, and the reason two obvious verbs are missing below: `python -c` and `node -e` run
#   ARBITRARY CODE. They are not read-only and are deliberately NOT whitelisted, however common
#   they are in an agent's reading. Same for `bash -c`. `tee`, `sort -o`, `sed -i` and
#   `find -exec` are refused for the same reason — they are the write doors on otherwise-read
#   verbs, and each one is closed by name below.
#
# SPEED
#   This runs before EVERY Bash call, so it forks nothing and calls no interpreter — pure bash,
#   one pass over the command string. It must never call `ops/polaris`: that path costs ~2.2s of
#   startup (see ops/polaris:42-66) and would tax every command to save a prompt on some.
#   Measured 2026-07-25 (Windows/Git Bash): 251ms per call end to end, of which ~148ms is bash
#   process start itself — so the parser is ~100ms and the floor is whatever the OS charges to
#   spawn a shell (~5ms on Linux/macOS). Cheap against the seconds-to-minutes a human prompt costs.
#
# TESTING
#   `readonly-allow.sh --test '<command>'` prints `allow` or `ask` and skips the JSON layer.
#   ops/tests/readonly-allow.cmd feeds it a fixed battery of allow AND refuse cases and diffs the
#   verdicts, so `polaris check` re-proves this parser on every run, for zero tokens.

RA_SEP=$'\001'          # token separator: a control char no real command contains
RA_VERDICT=ask          # deny by default; only an exhaustive proof flips this

# ---------------------------------------------------------------- JSON string read
# Extract a complete JSON string value for "$1" from "$2" into REPLY.
# Returns 1 on ANY irregularity — a missing key, an escape we do not decode, or a closing quote
# that is not followed by , or } . That last check is what makes a truncated read impossible:
# without it a mis-parse could hand back `grep foo` from `grep foo > /etc/passwd` and allow it.
ra_jstr() {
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

# ---------------------------------------------------------------- per-verb gates
# Each returns 0 only when this specific invocation cannot write or execute.

# find(1): every door out of "walk the tree and print" is an action predicate.
# `-exec` is the ONE that is only conditionally a door: `find . -name '*.md' -exec wc -l {} +` is
# among the most common ways an agent reads a repo, and refusing it outright cost a prompt on pure
# reads (measured: it is what stopped a plan-mode session on 2026-07-26). So -exec RECURSES into
# ra_verb_ok, exactly as ra_xargs_ok does below and for exactly the same reason — a launcher is precisely
# as safe as the thing it launches. Deny-by-default survives untouched: an unrecognised verb after
# -exec falls through ra_verb_ok's final `*) return 1` and still prompts.
#   -execdir/-ok/-okdir stay refused: -ok/-okdir prompt on a tty we do not have, and -execdir
#   changes the working directory per match, so the command a human reads is not the one that runs.
# The outer loop deliberately keeps scanning AFTER the recursion, so a tail like
# `-exec wc -l {} + -o -delete` is still caught by the -delete arm.
ra_find_ok() {
  while [ $# -gt 0 ]; do
    case "$1" in
      -execdir|-ok|-okdir|-delete|-fls|-fprint|-fprintf) return 1;;
      -exec)
        shift
        [ $# -gt 0 ] || return 1          # `-exec` with nothing after it is not something we parsed
        ra_verb_ok "$@" || return 1;;
    esac
    shift
  done
  return 0
}

# sed(1): -i rewrites in place; the `w`/`W` commands and the s///w flag open a file for writing;
# the `e` command and the s///e flag execute the pattern space as a shell command.
# Patterns live in variables: bash 3.2 mis-parses escapes written inline inside [[ =~ ]].
RA_SED_WRITE_CMD='(^|[;{}!]|[[:space:]])[wW][[:space:]]'
RA_SED_EXEC_CMD='(^|[;{}!]|[[:space:]])e([[:space:]]|$)'
RA_SED_BAD_FLAG='/[a-zA-Z0-9]*[we]([;}]|[[:space:]]|$)'
ra_sed_ok() {
  local a
  for a in "$@"; do
    case "$a" in
      -i|--in-place|-i*) return 1;;
    esac
    [[ "$a" =~ $RA_SED_WRITE_CMD ]] && return 1
    [[ "$a" =~ $RA_SED_EXEC_CMD ]]  && return 1
    [[ "$a" =~ $RA_SED_BAD_FLAG ]]  && return 1
  done
  return 0
}

# awk(1): comparisons like `$1 > 5` are legitimate, so `>` cannot be banned outright — we ban the
# constructs that actually leave the process: redirect-to-file, pipe-to-command, and system().
RA_AWK_REDIR='(print|printf)[^;}]*>'
RA_AWK_REDIR2='>[[:space:]]*"'
RA_AWK_SYSTEM='system[[:space:]]*\('
RA_AWK_PIPECMD='\|[[:space:]]*"'
RA_AWK_CLOSE='close[[:space:]]*\('
ra_awk_ok() {
  local a skip=0 seen_prog=0
  for a in "$@"; do
    if [ "$skip" = 1 ]; then skip=0; continue; fi
    case "$a" in
      -F|-v|-f) skip=1; continue;;                  # flag takes a value; the value is not a program
      -*) continue;;
    esac
    [ "$seen_prog" = 1 ] && continue
    seen_prog=1
    [[ "$a" =~ $RA_AWK_REDIR ]]   && return 1
    [[ "$a" =~ $RA_AWK_REDIR2 ]]  && return 1
    [[ "$a" =~ $RA_AWK_SYSTEM ]]  && return 1
    [[ "$a" =~ $RA_AWK_PIPECMD ]] && return 1
    [[ "$a" =~ $RA_AWK_CLOSE ]]   && return 1
  done
  return 0
}

# git(1): read plumbing and porcelain only. Subcommands that mutate refs, the index, the worktree
# or a remote are absent by omission; the four that are read-only ONLY in some forms are gated.
ra_git_ok() {
  while [ $# -gt 0 ]; do                             # skip pre-subcommand options
    case "$1" in
      -C|-c|--git-dir|--work-tree|--namespace) shift 2>/dev/null || return 1; shift 2>/dev/null || return 1; continue;;
      --git-dir=*|--work-tree=*|--no-pager|--no-replace-objects|--literal-pathspecs|-p|--paginate) shift; continue;;
      -*) return 1;;
      *) break;;
    esac
  done
  [ $# -gt 0 ] || return 1
  local sub="$1"; shift
  case "$sub" in
    log|diff|show|status|blame|grep|shortlog|describe|whatchanged|reflog)         return 0;;
    rev-parse|rev-list|ls-files|ls-tree|ls-remote|cat-file|show-ref|for-each-ref) return 0;;
    merge-base|name-rev|count-objects|check-ignore|check-attr|verify-pack|var)    return 0;;
    diff-tree|diff-index|diff-files|symbolic-ref|help|version)                    return 0;;
    branch)   # bare or --list is a listing; -d/-D/-m/-M/--set-upstream mutate refs
      while [ $# -gt 0 ]; do
        case "$1" in
          -a|-r|-v|-vv|--list|--all|--remotes|--show-current|--contains|--merged|--no-merged|--sort=*|--format=*|--color|--no-color) shift;;
          -*) return 1;;
          *) shift;;
        esac
      done
      return 0;;
    tag)      case "${1:-}" in ''|-l|--list|-n*) return 0;; *) return 1;; esac;;
    worktree) case "${1:-}" in list) return 0;; *) return 1;; esac;;
    stash)    case "${1:-}" in list|show) return 0;; *) return 1;; esac;;
    remote)   case "${1:-}" in ''|-v|--verbose|show|get-url) return 0;; *) return 1;; esac;;
    config)   # --get/--list read; a bare `git config k v` writes
      while [ $# -gt 0 ]; do
        case "$1" in
          --get|--get-all|--get-regexp|-l|--list) return 0;;
          --global|--local|--system|--worktree|-f|--file) shift;;
          *) return 1;;
        esac
      done
      return 1;;
    *) return 1;;
  esac
}

# ops/polaris: the read commands only. `claim`, `handoff`, `land`, `seal`, `done`, `update`,
# `uninstall` and friends mutate the board, a branch or the installed kit — they keep their prompt.
# `route` joins the plain readers: it derives a tier from task frontmatter and CONVENTIONS and
# writes nothing at all. `depth` (T-195/T-197) joins them too: `depth` and `depth <ID>` only read
# the board and print a number — bare or with an ID, both pass.
ra_polaris_ok() {
  case "${1:-}" in
    find|show|board-fm|status|brain|metrics|why|drift|rules|version|help|history|report|triage|pack|route|--help|-h|'') return 0;;
    # `role`, `doc` and `router` only print kit documents (doc-server § 4): every form is a read.
    role|doc|router) return 0;;
    # `beat` writes only local files (.polaris/run/beat/<ID>, a worktree or job beat — never-stall § 4.1):
    # no commit, no board, no spawn — every form is safe. `watch` is NOT here: its command must be judged.
    beat) return 0;;
    # `prefs` bare shows the layers; `--set`/`--unset`/`--seed`/`--yield` write this computer's
    # preferences or this repo's CONVENTIONS (machine-prefs § 7), so any argument keeps its prompt.
    prefs) [ $# -le 1 ] && return 0 || return 1;;
    # `speed` is the read-only history report (one-yes.md § 6), and `speed --plan <slug> [<draft.md>…]`
    # only reads the board, EVENTS and the drafts (hour.md § 5): a plain slug, then plain paths. Any
    # other argument (`--apply`, a flag after the slug, a shell-shaped word) keeps its prompt.
    speed) case "${2:-}" in
             '') [ $# -le 1 ] && return 0 || return 1;;
             --plan) case "${3:-}" in ''|-*|*[!A-Za-z0-9._-]*) return 1;; esac
                     shift 3
                     for RA_SP in "$@"; do case "$RA_SP" in -*|*[!A-Za-z0-9._/:~-]*) return 1;; esac; done
                     return 0;;
             # `speed --session [<title words | path>]` only reads transcripts, EVENTS and the board
             # (arc-speed.md § 2): zero or more plain words or paths, nothing shell-shaped.
             --session) shift 2
                     for RA_SP in "$@"; do case "$RA_SP" in *[!A-Za-z0-9._/:~\ -]*) return 1;; esac; done
                     return 0;;
             *) return 1;;
           esac;;
    # `fleet --cap` prints the lane cap and launches nothing (arc-speed.md § 3); every other fleet
    # form spawns panes, and `--cap` with anything after it is not the proven shape — both keep their prompt.
    fleet) [ "${2:-}" = --cap ] && [ $# -eq 2 ] && return 0 || return 1;;
    # `depth` reads the board/git and prints; `--commit <sha>` takes ONE hex sha or ref name, nothing
    # else (change-sized.md § 6) — any other shape of argument keeps its prompt.
    depth) case "${2:-}" in
             --commit) case "${3:-}" in ''|-*|*[!A-Za-z0-9._/~^-]*) return 1;; esac
                       [ $# -le 3 ] && return 0 || return 1;;
             *) return 0;;
           esac;;
    # `slim` bare is a report and writes nothing; `--apply`/`--restore` MOVE files under ~/.claude,
    # so they keep their prompt. Same split as check vs check --update.
    slim) case "${2:-}" in '') return 0;; *) return 1;; esac;;
    # `tune` bare reads the board, EVENTS and config and writes only its own verdict cache
    # (.polaris/tune-due, tune.md § 2) — never config. Any argument is a usage error, so it keeps its
    # prompt. `fold` and `note` commit to the board and are deliberately absent from this gate.
    tune) [ $# -le 1 ] && return 0 || return 1;;
    # `bg` splits the same way, and it is why this gate matters: agents run these reads INSIDE
    # compound lines (`bg status x && …`), where a settings.json allow rule cannot match at all.
    # `status`/`tail`/`wait` only read the job registry. `bg run` spawns a detached process and
    # writes that registry, so it keeps its prompt — as does a bare `bg` and any word we do not
    # know, by the same deny-by-default that governs every other arm here.
    bg)   case "${2:-}" in status|tail|wait) return 0;; *) return 1;; esac;;
    # `check` bare and `check --only <glob>` are reads; `--update` rewrites the goldens from
    # actual output and `--scaffold` writes new pairs — observe.sh's own help calls these
    # "ALWAYS a human/Builder decision, never automatic" (T-072). Both keep their prompt in
    # every position and combination; anything outside that read shape fails closed, the same
    # deny-by-default that governs every other arm here.
    check)
      shift
      while [ $# -gt 0 ]; do
        case "$1" in
          --update|--scaffold) return 1;;
          --only) shift; case "${1:-}" in ''|--*) return 1;; esac;;
          *) return 1;;
        esac
        shift
      done
      return 0;;
    # `next` is `triage` for a session: it reads the board and prints the one verb this context does
    # next, writing nothing — and every role now runs it at EVERY boundary, so a prompt here would
    # be the loudest in the kit. `--brief` is the same read, re-anchoring a compacted chat. `--do`
    # promotes backlog→ready under the board lock, so it keeps its prompt, and so does any word we
    # have not proven — the same deny-by-default that governs every other arm here.
    next) case "${2:-}" in ''|--brief) return 0;; *) return 1;; esac;;
    *) return 1;;
  esac
}

# xargs(1) is a launcher: it is exactly as safe as the command it launches, so recurse.
# With no command it defaults to echo.
ra_xargs_ok() {
  while [ $# -gt 0 ]; do
    case "$1" in
      -I|-i|-n|-P|-d|-s|-L|-a|-E|--max-args|--max-procs|--delimiter|--replace|--arg-file)
        shift 2>/dev/null || return 0; shift 2>/dev/null || return 0; continue;;
      -*) shift; continue;;
      *) break;;
    esac
  done
  [ $# -gt 0 ] || return 0
  ra_verb_ok "$@"
}

# ---------------------------------------------------------------- the verb gate
ra_verb_ok() {
  local v="$1"; shift
  case "$v" in
    # Pure readers. No flag of theirs writes a file or runs a program.
    cat|head|tail|wc|cut|tr|uniq|comm|paste|join|nl|rev|tac|fold|expand|unexpand|column|\
    basename|dirname|realpath|readlink|pwd|echo|printf|seq|date|true|false|test|'['|:|\
    file|stat|du|df|cksum|md5sum|sha1sum|sha256sum|strings|od|hexdump|xxd|\
    ls|tree|grep|egrep|fgrep|rg|ag|ack|diff|cmp|jq|yq|whoami|id|groups|hostname|uname|\
    printenv|locale|tty|uptime|ps|pgrep|which|type|command|cd|pushd|popd|dirs|sleep|wait)
      return 0;;
    sort)   while [ $# -gt 0 ]; do case "$1" in -o|--output|-o*|--output=*) return 1;; esac; shift; done; return 0;;
    find)   ra_find_ok "$@";;
    sed)    ra_sed_ok "$@";;
    awk|gawk|mawk|nawk) ra_awk_ok "$@";;
    git)    ra_git_ok "$@";;
    xargs)  ra_xargs_ok "$@";;
    ops/polaris|./ops/polaris) ra_polaris_ok "$@";;
    bash|sh) # only as the documented launcher for our own read commands
      case "${1:-}" in
        ops/polaris|./ops/polaris) shift; ra_polaris_ok "$@";;
        *) return 1;;
      esac;;
    # Everything else — including python, node, tee, cp, mv, rm — falls through to a prompt.
    *) return 1;;
  esac
}

# ---------------------------------------------------------------- segment check
ra_check_segment() {
  local toks="$1" OLDIFS="$IFS"
  [ -n "$toks" ] || return 0
  IFS="$RA_SEP"
  # shellcheck disable=SC2086
  set -- $toks
  IFS="$OLDIFS"
  while [ $# -gt 0 ]; do                      # strip leading VAR=val and harmless prefixes
    case "$1" in
      time|nice|nohup|'!') shift; continue;;
      *=*) case "${1%%=*}" in
             *[!A-Za-z0-9_]*) break;;
             '') break;;
             *) shift; continue;;
           esac;;
      *) break;;
    esac
  done
  [ $# -gt 0 ] || return 0
  ra_verb_ok "$@"
}

# ---------------------------------------------------------------- the scanner
# ONE pass over the command. Tracks quoting, refuses every construct that can reach a shell
# (substitution, subshell, background, process substitution), validates each redirection, and
# hands finished segments to ra_check_segment. Returns 1 the moment anything is not understood.
ra_scan() {
  local cmd="$1"                 # separate statement: `local a=$1 b=${#a}` is not portable
  local len=${#cmd}
  local i=0 c n st=none tok='' toks='' target
  while [ "$i" -lt "$len" ]; do
    c="${cmd:i:1}"
    case "$st" in
      single) if [ "$c" = "'" ]; then st=none; else tok="$tok$c"; fi; i=$((i + 1)); continue;;
      double)
        case "$c" in
          '"') st=none;;
          '\') i=$((i + 1)); tok="$tok${cmd:i:1}";;
          '`') return 1;;
          '$') [ "${cmd:i+1:1}" = "(" ] && return 1; tok="$tok$c";;
          *)   tok="$tok$c";;
        esac
        i=$((i + 1)); continue;;
    esac

    n="${cmd:i+1:1}"
    case "$c" in
      "'")  st=single; i=$((i + 1));;
      '"')  st=double; i=$((i + 1));;
      '\')  i=$((i + 1)); tok="$tok${cmd:i:1}"; i=$((i + 1));;
      '`')  return 1;;
      '$')  [ "$n" = "(" ] && return 1; tok="$tok$c"; i=$((i + 1));;
      '{')
        # `{}` is find(1)'s placeholder, and it is NOT a brace group: bash requires whitespace
        # after `{` to open one, so an immediately-closed `{}` can never be command syntax. Accept
        # exactly that two-character token and nothing else — `{ rm -rf x; }` still returns 1 below.
        if [ "$n" = "}" ]; then tok="$tok{}"; i=$((i + 2)); continue; fi
        return 1;;
      '(' | ')' | '}') return 1;;                            # subshells and groups: not parsed
      '&')
        if [ "$n" = "&" ]; then                              # && — segment boundary
          [ -n "$tok" ] && toks="$toks$RA_SEP$tok"; tok=''
          ra_check_segment "${toks#$RA_SEP}" || return 1
          toks=''; i=$((i + 2))
        elif [ "$n" = ">" ]; then                            # &> — redirect, handled below
          i=$((i + 1))
          case "${cmd:i+1:1}" in '>') i=$((i + 1));; esac
          i=$((i + 1))
          while [ "${cmd:i:1}" = " " ]; do i=$((i + 1)); done
          target=''; while [ "$i" -lt "$len" ]; do
            case "${cmd:i:1}" in ' '|'	'|'|'|';') break;; esac
            target="$target${cmd:i:1}"; i=$((i + 1))
          done
          case "$target" in /dev/null|/dev/stdout|/dev/stderr) ;; *) return 1;; esac
        else
          return 1                                           # backgrounding
        fi;;
      '|')
        [ -n "$tok" ] && toks="$toks$RA_SEP$tok"; tok=''
        ra_check_segment "${toks#$RA_SEP}" || return 1
        toks=''
        if [ "$n" = "|" ]; then i=$((i + 2)); else i=$((i + 1)); fi;;
      ';' | $'\n')
        [ -n "$tok" ] && toks="$toks$RA_SEP$tok"; tok=''
        ra_check_segment "${toks#$RA_SEP}" || return 1
        toks=''; i=$((i + 1));;
      '<')
        [ "$n" = "<" ] && return 1                           # heredoc / herestring
        [ "$n" = "(" ] && return 1                           # process substitution
        [ -n "$tok" ] && { toks="$toks$RA_SEP$tok"; tok=''; }
        i=$((i + 1))
        while [ "${cmd:i:1}" = " " ]; do i=$((i + 1)); done
        while [ "$i" -lt "$len" ]; do                        # consume the source file
          case "${cmd:i:1}" in ' '|'	'|'|'|';') break;; esac
          i=$((i + 1))
        done;;
      '>')
        # A file descriptor prefix (the 2 of `2>`) is part of the redirect, not a token.
        case "$tok" in ''|*[!0-9]*) [ -n "$tok" ] && { toks="$toks$RA_SEP$tok"; tok=''; };; *) tok='';; esac
        i=$((i + 1))
        [ "${cmd:i:1}" = ">" ] && i=$((i + 1))               # >>
        if [ "${cmd:i:1}" = "&" ]; then                      # >&1 / >&2 — no file is written
          i=$((i + 1))
          case "${cmd:i:1}" in 1|2) i=$((i + 1)); continue;; *) return 1;; esac
        fi
        while [ "${cmd:i:1}" = " " ]; do i=$((i + 1)); done
        target=''; while [ "$i" -lt "$len" ]; do
          case "${cmd:i:1}" in ' '|'	'|'|'|';') break;; esac
          target="$target${cmd:i:1}"; i=$((i + 1))
        done
        case "$target" in /dev/null|/dev/stdout|/dev/stderr) ;; *) return 1;; esac;;
      ' ' | '	')
        [ -n "$tok" ] && { toks="$toks$RA_SEP$tok"; tok=''; }
        i=$((i + 1));;
      *) tok="$tok$c"; i=$((i + 1));;
    esac
  done
  [ "$st" = none ] || return 1                               # unterminated quote
  [ -n "$tok" ] && toks="$toks$RA_SEP$tok"
  ra_check_segment "${toks#$RA_SEP}" || return 1
  return 0
}

# ---------------------------------------------------------------- PowerShell: deny by default
# PowerShell is the primary shell on Windows, so plan mode's reads arrive as `tool_name
# "PowerShell"` just as often as `"Bash"`. This is a SEPARATE, PURE-BASH parser — it never shells
# out to powershell.exe — proving the same "read-only, token by token" property ra_scan() proves for
# Bash, over PowerShell's own grammar. Same corollary as above: any doubt is NO OUTPUT AT ALL.
#
# Allowed cmdlets (case-insensitive) and their common aliases, per ops/contracts/readonly-powershell.md.
ra_ps_lc() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

ra_ps_verb_ok() {
  case "$(ra_ps_lc "$1")" in
    get-childitem|gci|ls|dir)       return 0;;
    get-content|gc|cat|type)        return 0;;
    get-item|gi)                    return 0;;
    get-itemproperty|gp)            return 0;;
    get-location|gl|pwd)            return 0;;
    get-command|gcm)                return 0;;
    get-date)                       return 0;;
    select-string|sls)              return 0;;
    select-object|select)           return 0;;
    where-object|where|'?')         return 0;;
    measure-object|measure)         return 0;;
    sort-object|sort)               return 0;;
    group-object|group)             return 0;;
    format-table|ft)                return 0;;
    format-list|fl)                 return 0;;
    out-string)                     return 0;;
    test-path)                      return 0;;
    resolve-path|rvpa)              return 0;;
    split-path)                     return 0;;
    join-path)                      return 0;;
    convertfrom-json)                return 0;;
    convertto-json)                  return 0;;
    write-output|echo|write)        return 0;;
    *)                              return 1;;
  esac
}

# Only these four take a trailing `{ … }` script block (the contract's own list — Measure-Object
# is an allowed verb but not a script-block one).
ra_ps_sb_verb() {
  case "$(ra_ps_lc "$1")" in
    where-object|where|'?'|select-object|select|sort-object|sort|group-object|group) return 0;;
    *) return 1;;
  esac
}

# Finds the `}` matching the `{` whose contents start at index $2 in $1, tracking quotes so a
# brace inside a string does not end the block early. Index comes back in RA_REPLY_IDX.
ra_ps_find_close_brace() {
  local cmd="$1" i="$2"
  local len=${#cmd} depth=1 c st=none
  while [ "$i" -lt "$len" ]; do
    c="${cmd:i:1}"
    case "$st" in
      single) [ "$c" = "'" ] && st=none; i=$((i + 1)); continue;;
      double)
        case "$c" in '"') st=none;; '`') i=$((i + 1));; esac
        i=$((i + 1)); continue;;
    esac
    case "$c" in
      "'") st=single;;
      '"') st=double;;
      '{') depth=$((depth + 1));;
      '}') depth=$((depth - 1)); [ "$depth" -eq 0 ] && { RA_REPLY_IDX="$i"; return 0; };;
    esac
    i=$((i + 1))
  done
  return 1
}

# One pipeline segment (or one script-block segment — `$_`/`$PSItem` reads pass the same gate
# as a verb, since a script block is just a tiny expression, not a command).
ra_ps_check_segment() {
  local toks="$1" OLDIFS="$IFS" v
  [ -n "$toks" ] || return 0
  IFS="$RA_SEP"
  # shellcheck disable=SC2086
  set -- $toks
  IFS="$OLDIFS"
  [ $# -gt 0 ] || return 0
  v="$1"; shift
  case "$v" in
    '$'*) return 0;;                    # $_, $PSItem, $_.Prop — a read, never a command
    git)  ra_git_ok "$@";;
    bash)
      case "${1:-}" in
        ops/polaris|./ops/polaris) shift; ra_polaris_ok "$@";;
        *) return 1;;
      esac;;
    ops/polaris|./ops/polaris) ra_polaris_ok "$@";;
    *)    ra_ps_verb_ok "$v";;
  esac
}

# ONE pass over a PowerShell command string. Mirrors ra_scan()'s shape and the same fail-closed
# rule: the moment anything is not fully understood, return 1 and the normal prompt runs.
ra_ps_scan() {
  local cmd="$1"                 # separate statement: `local a=$1 b=${#a}` is not portable
  local len=${#cmd}
  local i=0 c n st=none tok='' toks='' prevtok='' closeidx inner
  while [ "$i" -lt "$len" ]; do
    c="${cmd:i:1}"
    case "$st" in
      single)
        if [ "$c" = "'" ]; then
          if [ "${cmd:i+1:1}" = "'" ]; then tok="$tok'"; i=$((i + 2)); continue; fi
          st=none; i=$((i + 1)); continue
        fi
        tok="$tok$c"; i=$((i + 1)); continue;;
      double)
        case "$c" in
          '"') st=none; i=$((i + 1)); continue;;
          '`')
            n="${cmd:i+1:1}"
            case "$n" in
              n|r|t|0|a|b|f|v|"'"|'"'|'`'|'$'|'#') tok="$tok$c$n"; i=$((i + 2)); continue;;
              *) return 1;;                              # an escape we do not decode
            esac;;
          '$')
            [ "${cmd:i+1:1}" = "(" ] && return 1          # $(...) inside a string: still a subexpression
            tok="$tok$c"; i=$((i + 1)); continue;;
          *) tok="$tok$c"; i=$((i + 1)); continue;;
        esac;;
    esac

    n="${cmd:i+1:1}"
    case "$c" in
      "'")  st=single; i=$((i + 1));;
      '"')  st=double; i=$((i + 1));;
      '`')  return 1;;                                    # backtick line-continuation / escape
      '$')  [ "$n" = "(" ] && return 1; tok="$tok$c"; i=$((i + 1));;
      '@')  case "$n" in "'"|'"'|'(') return 1;; esac; tok="$tok$c"; i=$((i + 1));;
      '&')  return 1;;                                    # call operator
      '(' | ')') return 1;;                               # not parsed outside a script block
      '{')
        if [ -z "$tok" ] && ra_ps_sb_verb "$prevtok"; then
          ra_ps_find_close_brace "$cmd" "$((i + 1))" || return 1
          closeidx="$RA_REPLY_IDX"
          inner="${cmd:i+1:closeidx-i-1}"
          ra_ps_scan "$inner" || return 1                    # recurse: same rules apply inside
          tok='{}'; i=$((closeidx + 1))
        else
          return 1
        fi;;
      '}')  return 1;;                                    # unmatched / unexpected close
      '=')
        case "${tok:-$prevtok}" in
          -*) tok="$tok$c"; i=$((i + 1));;                # a flag's `=value`
          *)  return 1;;                                  # an assignment
        esac;;
      ';' | $'\n')
        [ -n "$tok" ] && { toks="$toks$RA_SEP$tok"; prevtok="$tok"; tok=''; }
        ra_ps_check_segment "${toks#$RA_SEP}" || return 1
        toks=''; prevtok=''; i=$((i + 1));;
      '|')
        [ -n "$tok" ] && { toks="$toks$RA_SEP$tok"; prevtok="$tok"; tok=''; }
        ra_ps_check_segment "${toks#$RA_SEP}" || return 1
        toks=''; prevtok=''; i=$((i + 1));;
      '<')  return 1;;                                    # not a construct this parser proves
      '>')
        case "$tok" in
          '')        return 1;;                           # bare `>` always writes
          '*')       tok='';;                              # `*>` prefix
          *[!0-9]*)  return 1;;
          *)         tok='';;                              # `N>` prefix
        esac
        i=$((i + 1))
        if [ "${cmd:i:1}" = "&" ]; then                     # N>&1 / N>&2 — merge, no file written
          i=$((i + 1))
          case "${cmd:i:1}" in 1|2) i=$((i + 1));; *) return 1;; esac
        elif [ "${cmd:i:5}" = '$null' ]; then i=$((i + 5))  # N>$null / *>$null
        else return 1
        fi;;
      ' ' | '	')
        [ -n "$tok" ] && { toks="$toks$RA_SEP$tok"; prevtok="$tok"; tok=''; }
        i=$((i + 1));;
      *) tok="$tok$c"; i=$((i + 1));;
    esac
  done
  [ "$st" = none ] || return 1                              # unterminated quote
  [ -n "$tok" ] && toks="$toks$RA_SEP$tok"
  ra_ps_check_segment "${toks#$RA_SEP}" || return 1
  return 0
}

# ---------------------------------------------------------------- entry
# The body of _ra_hook (below): IN holds the payload, HOUT gets the verdict, and every `return` was
# an `exit` of the standalone script. Every name here carries ra_/RA_ so the four guards share a shell.
_ra_run() {
RA_VERDICT=ask
if [ "${1:-}" = "--test" ]; then
  if ra_scan "${2:-}"; then printf -v HOUT '%s\n' allow; else printf -v HOUT '%s\n' ask; fi
  return 0
fi
if [ "${1:-}" = "--test-ps" ]; then
  if ra_ps_scan "${2:-}"; then printf -v HOUT '%s\n' allow; else printf -v HOUT '%s\n' ask; fi
  return 0
fi

ra_jstr tool_name "$IN" || return 0
case "$REPLY" in
  Bash)       RA_SCANNER=ra_scan;    RA_REASON="every segment proven read-only";;
  PowerShell) RA_SCANNER=ra_ps_scan; RA_REASON="every PowerShell segment proven read-only";;
  *)          return 0;;
esac
ra_jstr command "${IN#*\"tool_input\"}" || return 0
RA_CMD="$REPLY"
[ -n "$RA_CMD" ] || return 0

"$RA_SCANNER" "$RA_CMD" || return 0
RA_VERDICT=allow

# Claude Code reads this and skips the prompt. Any other output shape is ignored, which is
# another reason a bug here degrades to "ask" rather than to "allow".
printf -v HOUT '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"%s","permissionDecisionReason":"POLARIS: %s"}}\n' "$RA_VERDICT" "$RA_REASON"
return 0
}

# ---------------------------------------------------------------- the entry function
# hook-dispatch.md § 1: IN in, HOUT/HERR/HRC out; never prints, exits or reads stdin. The standalone
# script always ran under `set -u`, so the body does too, and the caller's nounset is put back as found.
_ra_hook() {
  HOUT=''; HERR=''; HRC=0
  RA_OPT="$-"; set -u
  _ra_run ${1+"$@"} || :
  case "$RA_OPT" in *u*) ;; *) set +u;; esac
  return 0
}

# --- standalone face: executed, not sourced → exactly what the script always printed, and exit 0.
#     --test and --test-ps never read stdin, and still do not.
case "${BASH_SOURCE[0]}" in "$0") IN=''; case "${1:-}" in --test|--test-ps) ;; *) IFS= read -r -d '' IN 2>/dev/null;; esac; _ra_hook "$@"; printf '%s' "$HOUT"; [ -z "$HERR" ] || printf '%s' "$HERR" >&2; exit "$HRC";; esac
