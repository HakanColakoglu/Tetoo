#!/usr/bin/env zsh
# tetoo test suite. Runs entirely in a sandbox TETOO_HOME + a throwaway git
# repo; never touches ~/.tetoo, ~/.zshrc or ~/.cg_aliases.

emulate -L zsh
setopt pipe_fail

ROOT="${${0:A}:h:h}"
SANDBOX="${TMPDIR:-/tmp}/tetoo-test-$$"
export TETOO_HOME="${SANDBOX}/home"
export CG_ALIAS_FILE="${SANDBOX}/cg_aliases"
export NO_COLOR=1
export EDITOR=true
TETOO="${ROOT}/bin/tetoo"

pass=0 fail=0
ok()   { print -- "  ${(r:4:)1} ok    $2"; (( pass++ )) }
bad()  { print -- "  ${(r:4:)1} FAIL  $2"; (( fail++ )) }
check() { # check <desc> <expected-substring> <actual>
  if [[ "$3" == *"$2"* ]]; then ok "" "$1"; else
    bad "" "$1"
    print -- "        expected to contain: $2"
    print -- "        got: ${3//$'\n'/ | }"
  fi
}
check_not() { # check_not <desc> <forbidden-substring> <actual>
  if [[ "$3" != *"$2"* ]]; then ok "" "$1"; else
    bad "" "$1"
    print -- "        should NOT contain: $2"
    print -- "        got: ${3//$'\n'/ | }"
  fi
}
check_rc() { # check_rc <desc> <expected-rc> <actual-rc>
  if (( $2 == $3 )); then ok "" "$1"; else bad "" "$1 (rc $3, expected $2)"; fi
}

cleanup() { rm -rf "$SANDBOX" }
trap cleanup EXIT INT TERM

mkdir -p "$TETOO_HOME/tools"
ln -sfn "${ROOT}/share/init.zsh" "${TETOO_HOME}/init.zsh"
cp -R "${ROOT}/tools/." "${TETOO_HOME}/tools/"

print -- "tetoo tests  (sandbox: ${SANDBOX})"
print -- ""
print -- "registry:"

out=$("$TETOO" list 2>&1); check "list shows cg" "cg" "$out"
check "list shows a subcommand desc" "Find branch(es) matching" "$out"
check "list renders aliases as arrows" "→ cg remove" "$out"

out=$("$TETOO" explain cg 2>&1); check "explain tool lists subcommands" "checkout" "$out"
out=$("$TETOO" explain 'cg find' 2>&1)
check "explain sub shows usage" "cg find <keyword(s)>" "$out"
check "explain sub shows file" "find.zsh" "$out"

out=$("$TETOO" show 'cg list' -p 2>&1); check "show prints the code" "Saved aliases" "$out"
out=$("$TETOO" path 'cg find' 2>&1);    check "path prints a real path" "tools/cg/find.zsh" "$out"

# zsh prints "name=value" when `local` re-declares a name already local to the
# same scope; that leaked into list/explain output once.
out=$("$TETOO" list 2>&1);            check_not "list has no local-redeclare noise" "tgt=" "$out"
out=$("$TETOO" explain 'cg checkout' 2>&1); check_not "explain has no redeclare noise" "v='" "$out"
out=$("$TETOO" explain cg 2>&1);      check_not "explain tool has no redeclare noise" "tgt=" "$out"

out=$("$TETOO" search branch 2>&1);   check "search finds by description" "cg find" "$out"
out=$("$TETOO" search index 2>&1);    check "search reaches into code" "_cg_resolve_index" "$out"
check "search matches the usage field too" "cg checkout" "$out"
check "search labels shared helpers" "(_lib.zsh)" "$out"
n=$(print -r -- "$out" | grep -c '^cg set')
check_rc "search does not repeat a doc hit as a code hit" 1 $n
out=$("$TETOO" search -c 'for-each-ref' 2>&1); check "search finds in code" "[code]" "$out"
"$TETOO" search zzzznope >/dev/null 2>&1; check_rc "search misses return 1" 1 $?

# install.zsh symlinks the registry, and grep -r does not descend a symlinked
# directory argument — cover that layout explicitly, read-only.
LINKED="${SANDBOX}/linked"
mkdir -p "$LINKED"
ln -sfn "${ROOT}/tools" "${LINKED}/tools"
out=$(TETOO_HOME="$LINKED" "$TETOO" search for-each-ref 2>&1)
check "code search works on a symlinked registry" "[code]" "$out"
out=$(TETOO_HOME="$LINKED" "$TETOO" list 2>&1)
check "list works on a symlinked registry" "findout" "$out"

print -- ""
print -- "add / describe / edit / remove:"

out=$("$TETOO" add demo hello 2>&1); check "add registers" "registered demo hello" "$out"
out=$("$TETOO" add demo hello 2>&1); check_rc "add twice fails" 1 $?
check "add twice explains why" "already registered" "$out"

out=$("$TETOO" describe -k 'demo hello' -v 'Say hello' -u 'demo hello <name>' -t 'demo' 2>&1)
check "describe sets desc" "described demo hello" "$out"
out=$("$TETOO" explain 'demo hello' 2>&1)
check "described desc reads back" "Say hello" "$out"
check "described usage reads back" "demo hello <name>" "$out"
check "described tags read back" "demo" "$out"

out=$("$TETOO" describe 'demo hello' 'Positional form' 2>&1)
out=$("$TETOO" explain 'demo hello' 2>&1); check "positional describe works" "Positional form" "$out"
out=$("$TETOO" describe demo hello 'Three-word form' 2>&1)
out=$("$TETOO" explain 'demo hello' 2>&1); check "3-arg describe works" "Three-word form" "$out"

out=$("$TETOO" alias demo hello hi 2>&1); check "alias creates a link" "aliased demo hi" "$out"
out=$("$TETOO" edit 'demo hi' 2>&1); check_rc "edit refuses an alias" 1 $?
check "edit explains the alias" "is an alias for" "$out"

out=$("$TETOO" remove demo hello 2>&1); check_rc "remove blocked by alias" 1 $?
check "remove names the alias" "has alias(es): hi" "$out"
out=$("$TETOO" remove demo hello -f 2>&1); check "forced remove drops alias too" "also removed alias(es): hi" "$out"
[[ -d "${TETOO_HOME}/tools/demo" ]] && bad "" "empty tool dir cleaned up" || ok "" "empty tool dir cleaned up"

out=$("$TETOO" add demo -d 'A whole tool' 2>&1); check "add bare tool" "registered demo" "$out"
out=$("$TETOO" list demo 2>&1);  check "bare tool listed" "(direct)" "$out"
"$TETOO" remove demo -f >/dev/null 2>&1; check_rc "bare tool removed" 0 $?

out=$("$TETOO" add git 2>&1); check "shadow warning fires" "will shadow that command" "$out"
"$TETOO" remove git -f >/dev/null 2>&1

out=$("$TETOO" add 'bad name!' 2>&1);  check_rc "invalid name rejected" 1 $?
out=$("$TETOO" add _private 2>&1);     check_rc "underscore name rejected" 1 $?
out=$("$TETOO" explain nosuchtool 2>&1); check_rc "unknown tool rejected" 1 $?
out=$("$TETOO" bogus 2>&1);            check_rc "unknown verb rejected" 1 $?

print -- ""
print -- "rename:"

"$TETOO" add rn one -d 'First' >/dev/null 2>&1
"$TETOO" add rn two -d 'Second' >/dev/null 2>&1
"$TETOO" alias rn one uno >/dev/null 2>&1

out=$("$TETOO" rename rn one first 2>&1)
check "rename subcommand" "renamed rn one → rn first" "$out"
check "rename repoints aliases" "repointed alias(es): uno" "$out"
check "rename warns its text is now stale" "still mentions 'rn one'" "$out"
[[ -f "${TETOO_HOME}/tools/rn/first.zsh" ]]  && ok "" "new impl exists"  || bad "" "new impl exists"
[[ -f "${TETOO_HOME}/tools/rn/first.meta" ]] && ok "" "meta moved too"   || bad "" "meta moved too"
[[ -e "${TETOO_HOME}/tools/rn/one.zsh" ]]    && bad "" "old impl gone"   || ok "" "old impl gone"
out=$("$TETOO" explain 'rn first' 2>&1); check "desc survives rename" "First" "$out"
out=$("$TETOO" show 'rn uno' -p 2>&1);   check "alias still resolves" "rn/first.zsh" "$out"
out=$("$TETOO" explain 'rn uno' 2>&1);   check "alias desc updated" "alias for 'rn first'" "$out"

# Renaming an alias moves the symlink; its target must still resolve.
out=$("$TETOO" rename rn uno u1 2>&1);   check "rename an alias itself" "renamed rn uno → rn u1" "$out"
out=$("$TETOO" list rn 2>&1);            check "renamed alias still points home" "u1" "$out"
check "renamed alias arrow intact" "→ rn first" "$out"

out=$("$TETOO" rename rn first two 2>&1); check_rc "rename onto an existing name fails" 1 $?
check "collision explained" "already registered: 'rn two'" "$out"
out=$("$TETOO" rename rn nosuch x 2>&1);  check_rc "rename unknown subcommand fails" 1 $?
out=$("$TETOO" rename rn first 'bad!' 2>&1); check_rc "rename to invalid name fails" 1 $?
out=$("$TETOO" rename rn first first 2>&1);  check "rename to same name is a no-op" "nothing to do" "$out"

# 2 words = tool rename; ambiguous when the 2nd word is also a subcommand.
out=$("$TETOO" rename rn first 2>&1);     check_rc "ambiguous 2-word form refused" 1 $?
check "ambiguity offers both fixes" "tetoo rename --tool rn first" "$out"
out=$("$TETOO" rename --tool rn renamedtool 2>&1)
check "tool rename works" "renamed tool rn → renamedtool" "$out"
[[ -d "${TETOO_HOME}/tools/renamedtool" ]] && ok "" "tool dir moved" || bad "" "tool dir moved"
out=$("$TETOO" explain renamedtool 2>&1); check "renamed tool keeps subcommands" "first" "$out"
check "alias desc follows tool rename" "→ renamedtool first" "$out"

out=$("$TETOO" rename renamedtool 2>&1);  check_rc "rename needs two names" 1 $?
out=$("$TETOO" rename nosuchtool x 2>&1); check_rc "rename unknown tool fails" 1 $?
out=$("$TETOO" rename cg renamedtool 2>&1); check_rc "rename onto existing tool fails" 1 $?
out=$("$TETOO" rename cg git 2>&1);       check "tool rename warns about shadowing" "will shadow it" "$out"
"$TETOO" rename git cg >/dev/null 2>&1

"$TETOO" remove renamedtool -f >/dev/null 2>&1

# A renamed tool's implementations still say the old name in help text, comments
# and helper names. tetoo cannot judge those line by line, so it reports them.
out=$("$TETOO" rename cg gitx 2>&1)
check "tool rename works on cg" "renamed tool cg → gitx" "$out"
check "rename reports stale self-references" "still mention 'cg'" "$out"
check "rename points at the review command" "tetoo search 'cg'" "$out"
out=$("$TETOO" list gitx 2>&1); check "renamed cg keeps its subcommands" "findout" "$out"
out=$("$TETOO" rename gitx cg 2>&1); check "renamed back" "renamed tool gitx → cg" "$out"

print -- ""
print -- "shell integration + cg behaviour:"

# A throwaway repo with branches whose names mirror the real use case.
REPO="${SANDBOX}/repo"
mkdir -p "$REPO"
(
  cd "$REPO"
  git init -q -b main .
  git -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
  for b in HBO-1193-tournaments HBO-1194-tournament-seeding deprecate-flows feature/other; do
    git branch "$b"
  done
) >/dev/null 2>&1

# Everything below runs in one zsh -i-like session so session state is real.
session() {
  zsh -f -c '
    export TETOO_HOME="'"$TETOO_HOME"'" CG_ALIAS_FILE="'"$CG_ALIAS_FILE"'" NO_COLOR=1
    source "$TETOO_HOME/init.zsh" || exit 90
    cd "'"$REPO"'"
    '"$1"'
  ' 2>&1
}

out=$(session 'print -- "count=$_TETOO_COUNT"; functions cg >/dev/null && print -- "cg-defined"')
check "init defines tool functions" "cg-defined" "$out"

out=$(session 'cg')
check "bare tool prints generated help" "Search long branch names" "$out"
check "generated help lists subcommands" "findout" "$out"
out=$(session 'cg nosuchsub'); check "unknown subcommand reported" "unknown subcommand 'nosuchsub'" "$out"

out=$(session 'cg find tournament')
check "find matches multiple" "Found 2 matching branches" "$out"
check "find numbers results" "1) HBO-1193-tournaments" "$out"

out=$(session 'cg find seeding'); check "find matches one" "Found: HBO-1194-tournament-seeding" "$out"
out=$(session 'cg find HBO 1193'); check "multi-keyword AND" "Found: HBO-1193-tournaments" "$out"
out=$(session 'cg find TOURNAMENTS'); check "case-insensitive" "Found: HBO-1193-tournaments" "$out"
out=$(session 'cg find nothinghere'); check "no match message" "No branches found matching: nothinghere" "$out"
out=$(session 'cg find'); check "find needs keywords" "Usage: cg find" "$out"

# The reason implementations are sourced: state must survive between calls.
out=$(session 'cg find tournament >/dev/null; cg checkout -e 2; git rev-parse --abbrev-ref HEAD')
check "session state survives calls" "HBO-1194-tournament-seeding" "$out"
out=$(session 'cg checkout -e 1')
check "index without a prior find errors" "No previous 'cg find'" "$out"
out=$(session 'cg find tournament >/dev/null; cg checkout -e 9')
check "out-of-range index errors" "out of range (1-2)" "$out"
out=$(session 'cg find tournament >/dev/null; cg checkout -e abc')
check "non-numeric index errors" "Invalid index" "$out"

out=$(session 'cg findout seeding; git rev-parse --abbrev-ref HEAD')
check "findout checks out a unique match" "HBO-1194-tournament-seeding" "$out"
out=$(session 'cg findout tournament')
check "findout with many matches only lists" "Multiple matches" "$out"

out=$(session 'cg set HBO-1193-tournaments tour; cg list')
check "set then list" "tour -> HBO-1193-tournaments" "$out"
out=$(session 'cg set nope-not-real x')
check "set warns on unknown branch" "not found locally or on origin" "$out"
out=$(session 'cg find tournament >/dev/null; cg set -e 1 t1; cg list')
check "set -e uses the index" "t1 -> HBO-1193-tournaments" "$out"
out=$(session 'cg set a b c d')
check "set arity checked" "Usage: cg set" "$out"

out=$(session 'cg set deprecate-flows noflow >/dev/null; cg checkout noflow; git rev-parse --abbrev-ref HEAD')
check "checkout by alias" "deprecate-flows" "$out"
out=$(session 'cg checkout nosuchalias'); check "unknown alias errors" "No alias found for 'nosuchalias'" "$out"
out=$(session 'cg set deprecate-flows noflow >/dev/null; cg remove noflow')
check "remove reports old value" "was -> 'deprecate-flows'" "$out"
out=$(session 'cg rm noflow'); check "alias subcommand rm works" "No alias found" "$out"
out=$(session 'cg unset noflow'); check "alias subcommand unset works" "No alias found" "$out"

: > "$CG_ALIAS_FILE"
out=$(session 'cg list'); check "empty alias list" "No aliases set yet" "$out"

# Overwriting an alias must not duplicate the line.
out=$(session 'cg set main a >/dev/null; cg set deprecate-flows a >/dev/null; cg list')
check "re-setting an alias replaces it" "a -> deprecate-flows" "$out"
n=$(grep -c '^a=' "$CG_ALIAS_FILE")
check_rc "no duplicate alias lines" 1 $n

out=$(session 'cd '"$SANDBOX"'; cg find x')
check "outside a repo is handled" "Not inside a git repository" "$out"

print -- ""
print -- "reload + doctor:"
out=$(session 'tetoo reload'); check "reload works in-shell" "loaded" "$out"
out=$(session 'mkdir -p "$TETOO_HOME/tools/fresh"; print "return 0" > "$TETOO_HOME/tools/fresh/_main.zsh"; tetoo reload >/dev/null; functions fresh >/dev/null && print DEFINED')
check "reload picks up a new tool" "DEFINED" "$out"

# The tetoo shell wrapper reloads after a rename, so the old function must go
# and the new one must appear without starting a new shell.
out=$(session 'tetoo rename fresh newfresh >/dev/null 2>&1
  functions fresh >/dev/null && print STALE
  functions newfresh >/dev/null && print LIVE')
check "rename makes the new tool live" "LIVE" "$out"
check_not "rename drops the old function" "STALE" "$out"
rm -rf "$TETOO_HOME/tools/fresh" "$TETOO_HOME/tools/newfresh"

out=$(TETOO_HOME="$TETOO_HOME" "$TETOO" doctor 2>&1)
check "doctor reports the registry path" "${TETOO_HOME}/tools" "$out"
check "doctor reports checkout mode here" "running from a checkout" "$out"
check "doctor checks .zshrc" ".zshrc" "$out"
check "doctor finds no problems" "No problems found" "$out"
# A registry symlinked into a checkout is the old install layout; doctor must
# flag it, because deleting the clone would take the registry with it.
LINKED2="${SANDBOX}/linked2"
mkdir -p "$LINKED2"
ln -sfn "${ROOT}/tools" "${LINKED2}/tools"
out=$(TETOO_HOME="$LINKED2" "$TETOO" doctor 2>&1)
check "doctor flags a symlinked registry" "registry points at" "$out"

print -- ""
print -- "terminal (pty) mode:"

# Capturing output makes `[[ -t 1 ]]` false, which skips every terminal-only
# branch -- that is how an unguarded $NO_COLOR under `setopt no_unset` reached a
# real terminal undetected. Run the same commands with stdout on a real pty.
PTY="${ROOT}/tests/on-pty.py"
pty_run() { TETOO_HOME="$TETOO_HOME" NO_COLOR= "$PTY" "$TETOO" "$@" 2>&1 }

if [[ ! -x "$PTY" ]]; then
  bad "" "pty helper missing at ${PTY}"
else
  # NO_COLOR deliberately unset here: that is the crashing configuration.
  out=$(unset NO_COLOR; TETOO_HOME="$TETOO_HOME" "$PTY" "$TETOO" list 2>&1)
  check_not "list on a pty does not crash on unset NO_COLOR" "not set" "$out"
  check "list on a pty still works" "findout" "$out"
  check "list on a pty emits colour" $'\e[' "$out"

  # Every verb with no arguments: each must report its own usage, never a zsh
  # "parameter not set" from touching $1 before checking $#.
  local v
  for v in add edit remove rename alias list search describe explain show path run doctor version help; do
    out=$(unset NO_COLOR; TETOO_HOME="$TETOO_HOME" "$PTY" "$TETOO" "$v" 2>&1)
    check_not "'${v}' with no args does not crash" "not set" "$out"
  done

  for v in 'explain cg' 'explain cg find' 'show cg find' 'list cg' 'search index' 'doctor' 'path cg find'; do
    out=$(unset NO_COLOR; TETOO_HOME="$TETOO_HOME" "$PTY" "$TETOO" ${=v} 2>&1)
    check_not "'${v}' on a pty does not crash" "not set" "$out"
  done
fi

print -- ""
print -- "run (subshell mode):"
out=$(cd "$REPO" && TETOO_HOME="$TETOO_HOME" CG_ALIAS_FILE="$CG_ALIAS_FILE" "$TETOO" run cg find tournament 2>&1)
check "tetoo run executes" "Found 2 matching branches" "$out"

print -- ""
print -- "${pass} passed, ${fail} failed  (cli)"

# The install lifecycle runs in its own sandboxed HOME; keep it separate so a
# failure there is not mistaken for a CLI regression.
print -- ""
"${ROOT}/tests/install.zsh"
install_rc=$?
(( fail == 0 && install_rc == 0 ))
