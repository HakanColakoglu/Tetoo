#!/usr/bin/env zsh
# tetoo installer.
#
# Copies tetoo out of this checkout so the clone becomes disposable. Code and
# your registry live in separate places on purpose:
#
#   ~/.local/share/tetoo/     code — replaced wholesale on every upgrade
#   ~/.tetoo/tools/           your registry — never overwritten
#
# Bundled tools (cg) are seeded into the registry on first install. On upgrade
# they are only updated where you haven't edited them.
#
#   ./install.zsh                 install or upgrade
#   ./install.zsh --zshrc         ...and wire up ~/.zshrc
#   ./install.zsh --uninstall     remove the code, keep the registry
#   ./install.zsh --uninstall --purge   remove the registry too

emulate -L zsh
setopt err_exit no_unset pipe_fail

SRC="${${0:A}:h}"
: ${TETOO_PREFIX:="${XDG_DATA_HOME:-${HOME}/.local/share}/tetoo"}
: ${TETOO_HOME:="${HOME}/.tetoo"}
BINDIR="${HOME}/.local/bin"
ZSHRC="${HOME}/.zshrc"

do_zshrc=0 do_uninstall=0 do_purge=0 quiet=0
while (( $# )); do
  case "$1" in
    --prefix)    TETOO_PREFIX="${2:?--prefix needs a path}"; shift 2 ;;
    --home)      TETOO_HOME="${2:?--home needs a path}"; shift 2 ;;
    --bindir)    BINDIR="${2:?--bindir needs a path}"; shift 2 ;;
    --zshrc)     do_zshrc=1; shift ;;
    --uninstall) do_uninstall=1; shift ;;
    --purge)     do_purge=1; shift ;;
    -q|--quiet)  quiet=1; shift ;;
    -h|--help)
      sed -n '2,20p' "${0:A}" | sed 's/^# \{0,1\}//'
      print --
      print -- "Options:"
      print -- "  --prefix <path>   where the code goes  (default: ${TETOO_PREFIX})"
      print -- "  --home <path>     where the registry goes (default: ${TETOO_HOME})"
      print -- "  --bindir <path>   where the tetoo symlink goes (default: ${BINDIR})"
      print -- "  --zshrc           add/remove the source line in ~/.zshrc"
      print -- "  --uninstall       remove tetoo"
      print -- "  --purge           with --uninstall, also delete the registry"
      exit 0 ;;
    *) print -u2 -- "install: unknown flag '$1' (try --help)"; exit 1 ;;
  esac
done

SOURCE_LINE="source ${TETOO_HOME/#${HOME}/\~}/init.zsh"
say()  { (( quiet )) || print -- "$@" }
ok()   { (( quiet )) || print -- "  ✓ $@" }
skip() { (( quiet )) || print -- "  · $@" }
bad()  { print -u2 -- "  ! $@" }

# --- .zshrc ------------------------------------------------------------------

zshrc_add() {
  if grep -qs 'tetoo/init.zsh\|\.tetoo/init\.zsh' "$ZSHRC"; then
    skip ".zshrc already sources tetoo"
    return 0
  fi
  [[ -f "$ZSHRC" ]] && cp "$ZSHRC" "${ZSHRC}.tetoo-backup.$(date +%Y%m%d%H%M%S)"
  {
    print --
    print -- "# tetoo — terminal command registry (see: tetoo list)"
    print -- "$SOURCE_LINE"
  } >> "$ZSHRC"
  ok "added the source line to .zshrc (backup written alongside it)"
}

zshrc_remove() {
  [[ -f "$ZSHRC" ]] || return 0
  grep -qs 'tetoo/init\.zsh' "$ZSHRC" || { skip ".zshrc has no tetoo line"; return 0 }
  cp "$ZSHRC" "${ZSHRC}.tetoo-backup.$(date +%Y%m%d%H%M%S)"
  # Drop the source line and the comment we wrote directly above it.
  awk '
    /^# tetoo — terminal command registry/ { held = $0; next }
    /tetoo\/init\.zsh/                     { held = ""; next }
    { if (held != "") { print held; held = "" } print }
    END { if (held != "") print held }
  ' "$ZSHRC" > "${ZSHRC}.tetoo-tmp"
  mv "${ZSHRC}.tetoo-tmp" "$ZSHRC"
  ok "removed the source line from .zshrc (backup written alongside it)"
}

# --- uninstall ---------------------------------------------------------------

if (( do_uninstall )); then
  say "tetoo uninstall"
  say "  code      ${TETOO_PREFIX}"
  say "  registry  ${TETOO_HOME}/tools"
  say ""

  if (( do_purge )); then
    print -- "--purge will DELETE your registry: ${TETOO_HOME}"
    if [[ -d "${TETOO_HOME}/tools" ]]; then
      local -a doomed=("${TETOO_HOME}"/tools/*(N/:t))
      print -- "  ${#doomed} tool(s): ${doomed[*]}"
    fi
    print -n -- "Type the word 'purge' to confirm: "
    read -r reply
    [[ "$reply" == "purge" ]] || { print -- "aborted"; exit 1 }
  fi

  [[ -d "$TETOO_PREFIX" ]] && { rm -rf "$TETOO_PREFIX"; ok "removed ${TETOO_PREFIX}" } || skip "no code at ${TETOO_PREFIX}"
  [[ -L "${BINDIR}/tetoo" || -f "${BINDIR}/tetoo" ]] && { rm -f "${BINDIR}/tetoo"; ok "removed ${BINDIR}/tetoo" }
  [[ -L "${TETOO_HOME}/init.zsh" || -f "${TETOO_HOME}/init.zsh" ]] && { rm -f "${TETOO_HOME}/init.zsh"; ok "removed ${TETOO_HOME}/init.zsh" }

  (( do_zshrc )) && zshrc_remove || true

  if (( do_purge )); then
    rm -rf "$TETOO_HOME"
    ok "removed ${TETOO_HOME} (registry included)"
  else
    if [[ -d "${TETOO_HOME}/tools" ]]; then
      say ""
      say "Your registry was kept: ${TETOO_HOME}/tools"
      say "Re-running install.zsh will pick it up again. Delete it with --purge."
    fi
  fi
  (( do_zshrc )) || { say ""; say "Remove this line from ~/.zshrc yourself, or re-run with --zshrc:"; say "    ${SOURCE_LINE}" }
  exit 0
fi

# --- install -----------------------------------------------------------------

for required in bin/tetoo lib/core.zsh lib/registry.zsh lib/runtime.zsh share/init.zsh VERSION; do
  [[ -e "${SRC}/${required}" ]] || { print -u2 -- "install: ${SRC} is not a tetoo checkout (missing ${required})"; exit 1 }
done

NEW_VERSION="$(<"${SRC}/VERSION")"
OLD_VERSION=""
[[ -r "${TETOO_PREFIX}/VERSION" ]] && OLD_VERSION="$(<"${TETOO_PREFIX}/VERSION")"

say "tetoo install"
say "  from      ${SRC}"
say "  code      ${TETOO_PREFIX}"
say "  registry  ${TETOO_HOME}/tools"
if [[ -n "$OLD_VERSION" ]]; then
  say "  version   ${OLD_VERSION} → ${NEW_VERSION}"
else
  say "  version   ${NEW_VERSION}"
fi
say ""

# The registry may still be a symlink into a checkout from an older install.
# Turn it into a real directory so the checkout can be deleted.
mkdir -p "$TETOO_HOME"
if [[ -L "${TETOO_HOME}/tools" ]]; then
  linked="${TETOO_HOME}/tools"
  target="${linked:A}"
  rm "$linked"
  mkdir -p "${TETOO_HOME}/tools"
  if [[ -d "$target" ]]; then
    cp -R "${target}/." "${TETOO_HOME}/tools/"
    ok "registry was a symlink to ${target} — copied it into place"
  else
    ok "registry symlink was dangling — started a fresh registry"
  fi
fi
mkdir -p "${TETOO_HOME}/tools"

# Seed or merge the bundled tools BEFORE the pristine snapshot is replaced,
# so we can still tell an untouched file from one you edited.
BUNDLED_OLD="${TETOO_PREFIX}/bundled"
seeded=() updated=() kept=()
if [[ -d "${SRC}/tools" ]]; then
  for src_file in "${SRC}"/tools/**/*(.N) "${SRC}"/tools/**/*(@N); do
    rel="${src_file#${SRC}/tools/}"
    cur="${TETOO_HOME}/tools/${rel}"
    old="${BUNDLED_OLD}/${rel}"

    mkdir -p "${cur:h}"

    if [[ ! -e "$cur" && ! -L "$cur" ]]; then
      cp -R "$src_file" "$cur"
      seeded+=("$rel")
    elif [[ -L "$src_file" || -L "$cur" ]]; then
      # Alias symlinks: replace only if unchanged, else leave it alone.
      if [[ "${src_file:A:t}" == "${cur:A:t}" ]]; then
        :
      else
        kept+=("$rel")
      fi
    elif cmp -s "$src_file" "$cur"; then
      :
    elif [[ -f "$old" ]] && cmp -s "$old" "$cur"; then
      # Identical to what the last install shipped ⇒ never edited ⇒ safe.
      cp "$src_file" "$cur"
      updated+=("$rel")
    else
      cp "$src_file" "${cur}.tetoo-new"
      kept+=("$rel")
    fi
  done
fi

(( ${#seeded} ))  && ok "seeded ${#seeded} bundled file(s)"
(( ${#updated} )) && ok "updated ${#updated} unedited bundled file(s)"
if (( ${#kept} )); then
  bad "kept ${#kept} bundled file(s) you have edited; the new version sits alongside as *.tetoo-new:"
  for f in $kept; do print -u2 -- "      tools/${f}"; done
fi

# Code: replaced wholesale, so a removed file never lingers.
rm -rf "${TETOO_PREFIX}/bin" "${TETOO_PREFIX}/lib" "${TETOO_PREFIX}/share" "${TETOO_PREFIX}/bundled"
mkdir -p "${TETOO_PREFIX}"/{bin,lib,share,bundled}
cp "${SRC}/bin/tetoo"        "${TETOO_PREFIX}/bin/tetoo"
cp "${SRC}"/lib/*.zsh        "${TETOO_PREFIX}/lib/"
cp "${SRC}"/share/*.zsh      "${TETOO_PREFIX}/share/"
cp "${SRC}/VERSION"          "${TETOO_PREFIX}/VERSION"
[[ -f "${SRC}/README.md" ]] && cp "${SRC}/README.md" "${TETOO_PREFIX}/README.md"
chmod +x "${TETOO_PREFIX}/bin/tetoo"
# Pristine copy of what this version shipped, for the next upgrade to diff against.
[[ -d "${SRC}/tools" ]] && cp -R "${SRC}/tools/." "${TETOO_PREFIX}/bundled/"
ok "installed the code into ${TETOO_PREFIX}"

# Stable entry point: .zshrc points here, so the prefix can move without edits.
ln -sfn "${TETOO_PREFIX}/share/init.zsh" "${TETOO_HOME}/init.zsh"
ok "${TETOO_HOME}/init.zsh → ${TETOO_PREFIX}/share/init.zsh"

mkdir -p "$BINDIR"
ln -sfn "${TETOO_PREFIX}/bin/tetoo" "${BINDIR}/tetoo"
ok "${BINDIR}/tetoo → ${TETOO_PREFIX}/bin/tetoo"

if (( do_zshrc )); then
  zshrc_add
elif grep -qs 'tetoo/init\.zsh' "$ZSHRC"; then
  skip ".zshrc already sources tetoo"
else
  say ""
  say "One step left — add this to your ~/.zshrc:"
  say ""
  say "    ${SOURCE_LINE}"
  say ""
  say "or re-run: ./install.zsh --zshrc"
fi

say ""
say "Done. This checkout is no longer needed — tetoo runs from ${TETOO_PREFIX}."
say "Next: exec zsh && tetoo list"
