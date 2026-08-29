# tetoo :: runtime — loaded into every interactive shell by share/init.zsh.
# Keep this cheap: it runs at shell startup. No subprocesses, no forks.

# Dispatch `<tool> [subcommand] [args...]`.
#
# Implementations are SOURCED, not executed, so a command can leave state in
# the session (cg's last-match list), change directory, or set variables —
# exactly what a hand-written .zshrc function could do.
_tetoo_dispatch() {
  emulate -L zsh
  local tool="$1"; shift
  local dir="${TETOO_HOME}/tools/${tool}"
  local impl=""

  if (( $# )) && [[ "$1" != -* && -f "${dir}/$1.zsh" ]]; then
    impl="${dir}/$1.zsh"
    shift
  elif [[ -f "${dir}/_main.zsh" ]]; then
    impl="${dir}/_main.zsh"
  else
    _tetoo_tool_help "$tool" "$@"
    return $?
  fi

  [[ -f "${dir}/_lib.zsh" ]] && source "${dir}/_lib.zsh"
  source "$impl" "$@"
}

# One-line `desc:` lookup — the runtime's only metadata need.
_tetoo_desc() {
  emulate -L zsh
  setopt local_options extended_glob
  local file="$1" line
  [[ -f "$file" ]] || return 1
  while IFS= read -r line; do
    if [[ "$line" == desc:* ]]; then
      local v="${line#desc:}"
      print -r -- "${v##[[:space:]]##}"
      return 0
    fi
  done < "$file"
  return 1
}

# Auto-generated help, straight from the descriptions in the registry.
_tetoo_tool_help() {
  emulate -L zsh
  local tool="$1"; shift
  local dir="${TETOO_HOME}/tools/${tool}"
  local rc=0

  if (( $# )) && [[ "$1" != -* && "$1" != help ]]; then
    print -u2 -- "${tool}: unknown subcommand '$1'"
    rc=1
  fi

  local -a subs=("${dir}"/*.zsh(N:t:r))
  subs=(${subs:#_*})

  local d
  d="$(_tetoo_desc "${dir}/_tool.meta")"
  print -- "${tool}${d:+ — ${d}}"
  if (( ${#subs} )); then
    print --
    print -- "Usage: ${tool} <subcommand> [args...]"
    print --
    local w=0 sub
    for sub in $subs; do (( ${#sub} > w )) && w=${#sub}; done
    for sub in $subs; do
      printf "  %-*s  %s\n" $w "$sub" "$(_tetoo_desc "${dir}/${sub}.meta")"
    done
  fi
  print --
  print -- "  tetoo explain '${tool} <subcommand>'   details"
  print -- "  tetoo show    '${tool} <subcommand>'   source"
  return $rc
}

# Define (and undefine) one shell function per registered tool.
_tetoo_load() {
  emulate -L zsh
  local -a want=("${TETOO_HOME}"/tools/*(N/:t))
  local t

  # Drop functions for tools that no longer exist.
  for t in ${_TETOO_LOADED[@]:-}; do
    [[ -n "$t" ]] || continue
    (( ${want[(Ie)$t]} )) || unfunction "$t" 2>/dev/null
  done

  # Assigning into $functions defines the body without eval.
  for t in $want; do
    functions[$t]="_tetoo_dispatch ${(q)t} \"\$@\""
  done

  typeset -ga _TETOO_LOADED=($want)
  typeset -g  _TETOO_COUNT=${#want}
  return 0
}

# `tetoo reload` has to happen in this shell, and add/remove/alias should take
# effect immediately rather than in the next one.
tetoo() {
  if [[ "${1:-}" == reload ]]; then
    _tetoo_load
    print -- "tetoo: loaded ${_TETOO_COUNT} tool(s)"
    return 0
  fi

  command "${TETOO_ROOT}/bin/tetoo" "$@"
  local rc=$?
  case "${1:-}" in
    add|remove|rm|unset|alias|rename|mv) (( rc == 0 )) && _tetoo_load ;;
  esac
  return $rc
}
