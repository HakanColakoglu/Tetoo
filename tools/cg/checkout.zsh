#!/usr/bin/env zsh
# tetoo :: cg checkout — check out a branch by alias, by result number, or
# fall back to git's previous-branch shorthand.
#   cg checkout <alias>
#   cg checkout -e <index>    (index from the last find/findout)
#   cg checkout -             (previous branch)

if (( $# == 0 )); then
  print -- "Usage: cg checkout <alias>"
  print -- "   or: cg checkout -e <index-from-last-find>"
  print -- "   or: cg checkout -"
  return 1
fi
if ! _cg_in_repo; then
  print -- "Not inside a git repository."
  return 1
fi

if [[ "$1" == "-e" ]]; then
  if (( $# != 2 )); then
    print -- "Usage: cg checkout -e <index>"
    return 1
  fi
  local branch_name
  branch_name=$(_cg_resolve_index "$2") || return 1
  print -- "Checking out '${branch_name}' (result #${2} from last find)"
  git checkout "$branch_name"
  return $?
fi

if (( $# != 1 )); then
  print -- "Usage: cg checkout <alias>"
  return 1
fi

local alias_name="$1"

if [[ "$alias_name" == "-" ]]; then
  git checkout -
  return $?
fi

local branch_name
branch_name=$(_cg_alias_get "$alias_name")

if [[ -z "$branch_name" ]]; then
  print -- "No alias found for '${alias_name}'. Use 'cg set <branch> <alias>' first."
  return 1
fi

print -- "Checking out '${branch_name}' (alias: ${alias_name})"
git checkout "$branch_name"
