# tetoo shell integration — the single line you add to .zshrc:
#
#   source ~/.tetoo/init.zsh
#
# Everything else lives in the registry, not in your dotfiles.

# ${0:A} is this file's real path even when reached through a symlink.
typeset -g TETOO_ROOT="${${0:A}:h:h}"
: ${TETOO_HOME:="${HOME}/.tetoo"}
typeset -g TETOO_HOME
export TETOO_ROOT TETOO_HOME

if [[ ! -r "${TETOO_ROOT}/lib/runtime.zsh" ]]; then
  print -u2 -- "tetoo: cannot find ${TETOO_ROOT}/lib/runtime.zsh — re-run install.zsh"
  return 1
fi

source "${TETOO_ROOT}/lib/runtime.zsh"
_tetoo_load

# Make the CLI available as a binary too (for scripts and non-interactive use).
[[ -x "${TETOO_ROOT}/bin/tetoo" && ":$PATH:" != *":${TETOO_ROOT}/bin:"* ]] && \
  path=("${TETOO_ROOT}/bin" $path)

# Completion is optional — only wire it up if compdef is available.
(( $+functions[compdef] )) && [[ -r "${TETOO_ROOT}/share/completion.zsh" ]] && \
  source "${TETOO_ROOT}/share/completion.zsh"

return 0
