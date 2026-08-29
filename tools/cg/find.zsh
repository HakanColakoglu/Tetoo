#!/usr/bin/env zsh
# tetoo :: cg find — list branches matching every keyword given.

if (( $# == 0 )); then
  print -- "Usage: cg find <keyword(s)>"
  return 1
fi
if ! _cg_in_repo; then
  print -- "Not inside a git repository."
  return 1
fi

_cg_match "$@" || return 1

if (( ${#CG_LAST_MATCHES} == 1 )); then
  print -- "Found: ${CG_LAST_MATCHES[1]}"
else
  print -- "Found ${#CG_LAST_MATCHES} matching branches:"
  _cg_print_matches
fi
