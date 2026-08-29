#!/usr/bin/env zsh
# tetoo :: cg findout — like `cg find`, but check the branch out when the
# keywords narrow to exactly one.

if (( $# == 0 )); then
  print -- "Usage: cg findout <keyword(s)>"
  return 1
fi
if ! _cg_in_repo; then
  print -- "Not inside a git repository."
  return 1
fi

_cg_match "$@" || return 1

if (( ${#CG_LAST_MATCHES} == 1 )); then
  print -- "Found one match: ${CG_LAST_MATCHES[1]} — checking out..."
  git checkout "${CG_LAST_MATCHES[1]}"
else
  print -- "Found ${#CG_LAST_MATCHES} matching branches:"
  _cg_print_matches
  print --
  print -- "Multiple matches — checkout manually, e.g.: cg checkout -e <number>"
fi
