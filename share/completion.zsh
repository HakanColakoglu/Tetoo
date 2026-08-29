# tetoo :: zsh completion for `tetoo` itself and for every registered tool.

_tetoo_subs_of() {
  local -a s=("${TETOO_HOME}"/tools/$1/*.zsh(N:t:r))
  print -rl -- ${s:#_*}
}

_tetoo_tool_names() {
  local -a t=("${TETOO_HOME}"/tools/*(N/:t))
  print -rl -- $t
}

# Completion for a registered tool: its subcommands.
_tetoo_tool_completion() {
  local tool="${words[1]}"
  local -a subs=($(_tetoo_subs_of "$tool"))
  if (( CURRENT == 2 )) && (( ${#subs} )); then
    local -a described=()
    local sub d
    for sub in $subs; do
      d="$(_tetoo_desc "${TETOO_HOME}/tools/${tool}/${sub}.meta")"
      described+=("${sub}:${d:-no description}")
    done
    _describe -t subcommands "${tool} subcommand" described
    return
  fi
  _default
}

# Completion for tetoo: verbs, then tool, then subcommand.
_tetoo() {
  local -a verbs=(
    'add:register a command'          'edit:open the implementation'
    'remove:unregister'               'rename:rename a tool or subcommand'
    'alias:add a second name'
    'list:list tools'                 'search:search names, docs and code'
    'describe:set the description'    'explain:what it does'
    'show:print the implementation'   'path:print the file path'
    'run:run without shell integration' 'reload:reload into this shell'
    'doctor:check the installation'   'version:print the version'
    'help:show usage'
  )
  if (( CURRENT == 2 )); then
    _describe -t commands 'tetoo command' verbs
    return
  fi
  case "${words[2]}" in
    add|edit|remove|rm|unset|alias|rename|mv|list|ls|explain|show|cat|path|which|run|exec|describe|desc)
      if (( CURRENT == 3 )); then
        local -a tools=($(_tetoo_tool_names))
        _describe -t tools 'tool' tools
      elif (( CURRENT == 4 )); then
        local -a subs=($(_tetoo_subs_of "${words[3]}"))
        (( ${#subs} )) && _describe -t subcommands 'subcommand' subs
      fi
      ;;
    *) _default ;;
  esac
}

compdef _tetoo tetoo

# Attach the shared tool completer to each registered tool.
{
  local _t
  for _t in $(_tetoo_tool_names); do
    compdef _tetoo_tool_completion "$_t"
  done
}
