#!/usr/bin/env zsh
# tetoo :: cg set — save a short alias for a branch name.
#   cg set <branch> <alias>
#   cg set -e <index> <alias>    (index from the last find/findout)

local branch_name alias_name

if [[ "${1:-}" == "-e" ]]; then
  if (( $# != 3 )); then
    print -- "Usage: cg set -e <index> <alias>"
    return 1
  fi
  branch_name=$(_cg_resolve_index "$2") || return 1
  alias_name="$3"
else
  if (( $# != 2 )); then
    print -- "Usage: cg set <actual-branch-name> <alias>"
    print -- "   or: cg set -e <index-from-last-find> <alias>"
    return 1
  fi
  branch_name="$1"
  alias_name="$2"
fi

# Aliasing a branch that does not exist is allowed — you may be naming one you
# are about to create — but say so.
if _cg_in_repo; then
  if ! git show-ref --verify --quiet "refs/heads/${branch_name}" && \
     ! git show-ref --verify --quiet "refs/remotes/origin/${branch_name}"; then
    print -- "Warning: branch '${branch_name}' not found locally or on origin. Saving alias anyway."
  fi
fi

_cg_alias_put "$alias_name" "$branch_name"
print -- "Alias set: '${alias_name}' -> '${branch_name}'"
