#!/usr/bin/env zsh
# tetoo :: cg — shared helpers, sourced before every cg subcommand.

# Where branch aliases are stored. Set CG_ALIAS_FILE to point it elsewhere.
typeset -g CG_ALIAS_FILE="${CG_ALIAS_FILE:-${HOME}/.cg_aliases}"
[[ -f "$CG_ALIAS_FILE" ]] || touch "$CG_ALIAS_FILE"

_cg_in_repo() {
  git rev-parse --is-inside-work-tree &>/dev/null
}

# --- branch search -----------------------------------------------------------

# Local branches plus origin's, with the origin/ prefix stripped and deduped,
# so a remote-only branch is searchable by its plain name.
_cg_branches() {
  git for-each-ref --format='%(refname:short)' refs/heads/ refs/remotes/origin/ 2>/dev/null \
    | sed -e 's#^origin/##' -e '/^HEAD$/d' \
    | sort -u
}

# Keep branches containing EVERY keyword, case-insensitive. Results land in the
# global CG_LAST_MATCHES so a later 'cg checkout -e N' can refer to them by
# number — that is why cg subcommands are sourced rather than run in a subshell.
_cg_match() {
  local -a keywords=("$@")
  local -a branches=("${(@f)$(_cg_branches)}")

  if [[ -z "${branches[1]}" ]]; then
    print -- "No branches found in this repository."
    return 1
  fi

  local -a matches=()
  local b lb kw ok
  for b in "${branches[@]}"; do
    [[ -z "$b" ]] && continue
    lb="${b:l}"
    ok=1
    for kw in "${keywords[@]}"; do
      if [[ "$lb" != *"${kw:l}"* ]]; then
        ok=0
        break
      fi
    done
    (( ok )) && matches+=("$b")
  done

  typeset -ga CG_LAST_MATCHES=("${matches[@]}")

  if (( ${#matches} == 0 )); then
    print -- "No branches found matching: ${keywords[*]}"
    return 1
  fi
  return 0
}

_cg_print_matches() {
  local i=1 b
  for b in "${CG_LAST_MATCHES[@]}"; do
    print -- "  $i) $b"
    (( i++ ))
  done
}

# Resolve a 1-based index against the last find/findout results.
_cg_resolve_index() {
  local idx="$1"

  if [[ -z "${CG_LAST_MATCHES[1]}" ]]; then
    print -u2 -- "No previous 'cg find'/'cg findout' results in this session. Run one first."
    return 1
  fi
  if [[ ! "$idx" =~ ^[0-9]+$ ]]; then
    print -u2 -- "Invalid index: '${idx}'. Must be a positive number."
    return 1
  fi
  if (( idx < 1 || idx > ${#CG_LAST_MATCHES[@]} )); then
    print -u2 -- "Index ${idx} out of range (1-${#CG_LAST_MATCHES[@]})."
    return 1
  fi

  print -r -- "${CG_LAST_MATCHES[idx]}"
}

# --- alias file --------------------------------------------------------------
# Format: one `alias=branch` line each. Last line wins for duplicates.

_cg_alias_get() {
  grep "^${1}=" "$CG_ALIAS_FILE" 2>/dev/null | tail -1 | cut -d'=' -f2-
}

_cg_alias_has() {
  grep -q "^${1}=" "$CG_ALIAS_FILE" 2>/dev/null
}

_cg_alias_del() {
  local tmp="${CG_ALIAS_FILE}.tmp.$$"
  grep -v "^${1}=" "$CG_ALIAS_FILE" > "$tmp" 2>/dev/null
  mv "$tmp" "$CG_ALIAS_FILE"
}

_cg_alias_put() {
  _cg_alias_del "$1"
  print -r -- "${1}=${2}" >> "$CG_ALIAS_FILE"
}
