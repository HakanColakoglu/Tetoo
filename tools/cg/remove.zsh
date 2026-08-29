#!/usr/bin/env zsh
# tetoo :: cg remove — delete a saved branch alias.

if (( $# != 1 )); then
  print -- "Usage: cg remove <alias>"
  return 1
fi

local alias_name="$1"

if ! _cg_alias_has "$alias_name"; then
  print -- "No alias found for '${alias_name}'."
  return 1
fi

local branch_name
branch_name=$(_cg_alias_get "$alias_name")
_cg_alias_del "$alias_name"
print -- "Removed alias '${alias_name}' (was -> '${branch_name}')"
