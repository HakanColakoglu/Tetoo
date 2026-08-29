#!/usr/bin/env zsh
# tetoo install/upgrade/uninstall tests.
#
# Every case runs with HOME pointed at a sandbox, so the defaults that install.zsh
# derives from HOME (~/.local/share, ~/.local/bin, ~/.zshrc) land there too and
# nothing real can be touched.

emulate -L zsh
setopt pipe_fail

ROOT="${${0:A}:h:h}"
SANDBOX="${TMPDIR:-/tmp}/tetoo-install-test-$$"
export NO_COLOR=1

# These tests rely on install.zsh deriving its paths from HOME. An inherited
# TETOO_HOME/TETOO_PREFIX would legitimately override that (env beats default),
# so clear them — the CLI suite exports TETOO_HOME before invoking this one.
unset TETOO_HOME TETOO_PREFIX XDG_DATA_HOME

pass=0 fail=0
# `(( pass++ ))` yields the OLD value, so it returns non-zero on the very first
# call — which made `check ... && ok || bad` fire both branches. Return 0.
ok()  { print -- "       ok    $1"; (( pass++ )); return 0 }
bad() { print -- "       FAIL  $1"; (( fail++ )); return 0 }
check()     { [[ "$3" == *"$2"* ]] && ok "$1" || { bad "$1"; print -- "        expected: $2"; print -- "        got: ${3//$'\n'/ | }" } }
check_not() { [[ "$3" != *"$2"* ]] && ok "$1" || { bad "$1"; print -- "        should not contain: $2"; print -- "        got: ${3//$'\n'/ | }" } }
is_file()   { [[ -f "$2" ]] && ok "$1" || bad "$1 (no file at $2)" }
slurp()     { cat "$1" 2>/dev/null }
no_file()   { [[ ! -e "$2" ]] && ok "$1" || bad "$1 (still exists: $2)" }

cleanup() { rm -rf "$SANDBOX" }
trap cleanup EXIT INT TERM

# A fresh "git clone" plus a fresh fake HOME. Returns via globals.
new_case() {
  CASE="${SANDBOX}/$1"
  CLONE="${CASE}/clone"
  FAKE_HOME="${CASE}/home"
  mkdir -p "$CLONE" "$FAKE_HOME"
  cp -R "${ROOT}"/bin "${ROOT}"/lib "${ROOT}"/share "${ROOT}"/tools \
        "${ROOT}"/install.zsh "${ROOT}"/VERSION "$CLONE/"
  PREFIX="${FAKE_HOME}/.local/share/tetoo"
  REG="${FAKE_HOME}/.tetoo/tools"
  BIN="${FAKE_HOME}/.local/bin"
}
run_install() { HOME="$FAKE_HOME" "${CLONE}/install.zsh" "$@" 2>&1 }
run_tetoo()   { HOME="$FAKE_HOME" TETOO_HOME="${FAKE_HOME}/.tetoo" "${BIN}/tetoo" "$@" 2>&1 }

print -- "tetoo install tests  (sandbox: ${SANDBOX})"

print -- ""
print -- "fresh install:"
new_case fresh
print -- '# dotfiles' > "${FAKE_HOME}/.zshrc"
out=$(run_install --zshrc)
check "reports the version" "version   $(slurp "${ROOT}/VERSION")" "$out"
check "seeds the bundled tools" "seeded 18 bundled file(s)" "$out"
check "says the checkout is disposable" "no longer needed" "$out"
is_file "code lands in the prefix"        "${PREFIX}/bin/tetoo"
is_file "libs land in the prefix"         "${PREFIX}/lib/registry.zsh"
is_file "VERSION lands in the prefix"     "${PREFIX}/VERSION"
is_file "a pristine copy is kept"         "${PREFIX}/bundled/cg/find.zsh"
is_file "the registry is seeded"          "${REG}/cg/find.zsh"
[[ -d "$REG" && ! -L "$REG" ]] && ok "registry is a real directory" || bad "registry is a real directory"
[[ -L "${REG}/cg/rm.zsh" ]] && ok "alias symlinks survive the copy" || bad "alias symlinks survive the copy"
[[ -L "${BIN}/tetoo" ]] && ok "tetoo is linked onto PATH" || bad "tetoo is linked onto PATH"
[[ -L "${FAKE_HOME}/.tetoo/init.zsh" ]] && ok "init.zsh entry point created" || bad "init.zsh entry point created"

print -- ""
print -- "the checkout is disposable:"
rm -rf "$CLONE"
out=$(run_tetoo list);   check "list still works with no checkout" "findout" "$out"
out=$(run_tetoo doctor); check "doctor reports installed mode" "mode         installed" "$out"
check "doctor finds no problems" "No problems found" "$out"
out=$(HOME="$FAKE_HOME" TETOO_HOME="${FAKE_HOME}/.tetoo" zsh -f -c 'source "$TETOO_HOME/init.zsh" && print -- "loaded=$_TETOO_COUNT" && cg --help' 2>&1)
check "shell integration works from the prefix" "loaded=1" "$out"
check "the tool dispatches from the prefix" "Search long branch names" "$out"

print -- ""
print -- "upgrade keeps your registry:"
new_case upgrade
run_install -q
# A tool you wrote, and an edit to a bundled one.
HOME="$FAKE_HOME" TETOO_HOME="${FAKE_HOME}/.tetoo" "${BIN}/tetoo" add mine thing -d 'Mine' >/dev/null 2>&1
print -- '# EDITED BY ME' >> "${REG}/cg/find.zsh"
# And a bundled file left untouched, whose shipped content changes upstream.
print -- '# upstream change' >> "${CLONE}/tools/cg/list.zsh"
print -- '# upstream change' >> "${CLONE}/tools/cg/find.zsh"

out=$(run_install)
check "an unedited bundled file is updated" "updated 1 unedited bundled file(s)" "$out"
check "an edited bundled file is kept" "kept 1 bundled file(s) you have edited" "$out"
check "the kept file is named" "tools/cg/find.zsh" "$out"
is_file "your own tool survives the upgrade" "${REG}/mine/thing.zsh"
check "your edit survives the upgrade" "EDITED BY ME" "$(slurp "${REG}/cg/find.zsh")"
check_not "your edit is not overwritten upstream" "upstream change" "$(slurp "${REG}/cg/find.zsh")"
check "the unedited file took the upstream change" "upstream change" "$(slurp "${REG}/cg/list.zsh")"
is_file "the new version is parked alongside" "${REG}/cg/find.zsh.tetoo-new"
out=$(run_tetoo doctor)
check "doctor reports the parked update" "1 bundled update(s) waiting" "$out"
out=$(run_tetoo list)
check_not "a .tetoo-new file is not a subcommand" "tetoo-new" "$out"

print -- ""
print -- "migrating an old symlinked registry:"
new_case migrate
mkdir -p "${FAKE_HOME}/.tetoo"
ln -s "${CLONE}/tools" "${FAKE_HOME}/.tetoo/tools"
out=$(run_install)
check "the symlink is reported" "registry was a symlink" "$out"
[[ -d "$REG" && ! -L "$REG" ]] && ok "converted to a real directory" || bad "converted to a real directory"
is_file "contents were copied in" "${REG}/cg/find.zsh"
rm -rf "$CLONE"
out=$(run_tetoo list); check "survives deleting the old checkout" "findout" "$out"

print -- ""
print -- ".zshrc wiring:"
new_case zshrc
print -- '# my dotfiles' > "${FAKE_HOME}/.zshrc"
out=$(run_install --zshrc)
check "the source line is added" "added the source line" "$out"
check "it points at the entry point" 'source ~/.tetoo/init.zsh' "$(slurp "${FAKE_HOME}/.zshrc")"
check "existing content is preserved" "# my dotfiles" "$(slurp "${FAKE_HOME}/.zshrc")"
out=$(run_install --zshrc); check "a second install does not duplicate it" "already sources tetoo" "$out"
n=$(grep -c 'tetoo/init.zsh' "${FAKE_HOME}/.zshrc")
[[ "$n" == 1 ]] && ok "exactly one source line" || bad "exactly one source line (found $n)"

print -- ""
print -- "uninstall:"
out=$(run_install --uninstall --zshrc)
check "the code is removed" "removed ${PREFIX}" "$out"
check "the registry is kept" "Your registry was kept" "$out"
check "the .zshrc line is removed" "removed the source line" "$out"
no_file "prefix is gone"        "$PREFIX"
no_file "PATH symlink is gone"  "${BIN}/tetoo"
no_file "entry point is gone"   "${FAKE_HOME}/.tetoo/init.zsh"
is_file "the registry survives" "${REG}/cg/find.zsh"
check_not "no tetoo line left in .zshrc" "tetoo/init.zsh" "$(slurp "${FAKE_HOME}/.zshrc")"
check "the comment line went too" "# my dotfiles" "$(slurp "${FAKE_HOME}/.zshrc")"
n=$(grep -c 'tetoo' "${FAKE_HOME}/.zshrc" || true)
[[ "$n" == 0 ]] && ok ".zshrc is clean" || bad ".zshrc is clean (${n} tetoo mentions left)"

print -- ""
print -- "reinstall picks the registry back up:"
new_case reinstall
run_install -q
HOME="$FAKE_HOME" TETOO_HOME="${FAKE_HOME}/.tetoo" "${BIN}/tetoo" add keeper thing -d 'Keep me' >/dev/null 2>&1
run_install --uninstall -q >/dev/null 2>&1
is_file "the tool survives uninstall" "${REG}/keeper/thing.zsh"
out=$(run_install)
check_not "an existing registry is not re-seeded over" "seeded 18" "$out"
out=$(run_tetoo list); check "your tool is still registered" "keeper" "$out"

print -- ""
print -- "uninstall --purge:"
out=$(print -- "purge" | run_install --uninstall --purge)
check "purge names what it will delete" "will DELETE your registry" "$out"
check "purge lists the tools" "tool(s):" "$out"
no_file "the registry is gone" "$REG"
no_file "the home directory is gone" "${FAKE_HOME}/.tetoo"

new_case refuse
run_install -q
out=$(print -- "no" | run_install --uninstall --purge)
check "purge aborts without the magic word" "aborted" "$out"
is_file "the registry survives a refused purge" "${REG}/cg/find.zsh"

print -- ""
print -- "guards:"
new_case guards
out=$(run_install --bogus); check "unknown flag rejected" "unknown flag" "$out"
mkdir -p "${CASE}/notaclone"
out=$(HOME="$FAKE_HOME" zsh "${CLONE}/install.zsh" --prefix "${CASE}/p2" 2>&1)
check "installing twice in a row is fine" "installed the code" "$out"
rm -f "${CLONE}/VERSION"
out=$(run_install 2>&1); check "a broken checkout is detected" "is not a tetoo checkout" "$out"

print -- ""
print -- "${pass} passed, ${fail} failed"
(( fail == 0 ))
