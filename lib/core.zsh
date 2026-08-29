# tetoo :: core — paths, output, validation, metadata I/O
# Sourced by bin/tetoo only (never by an interactive shell).

# bin/tetoo sets TETOO_ROOT to the install prefix, or to the checkout when run
# straight out of a clone. Either way VERSION sits at its root.
if [[ -r "${TETOO_ROOT:-}/VERSION" ]]; then
  TETOO_VERSION="$(<"${TETOO_ROOT}/VERSION")"
else
  TETOO_VERSION="unknown"
fi

: ${TETOO_HOME:="${HOME}/.tetoo"}
TETOO_TOOLS="${TETOO_HOME}/tools"

# ${NO_COLOR:-} because bin/tetoo runs under `setopt no_unset`, and this line
# only evaluates it when stdout is a terminal — which is exactly the case tests
# that capture output never reach.
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  T_B=$'\e[1m'; T_D=$'\e[2m'; T_R=$'\e[0m'
  T_CY=$'\e[36m'; T_YE=$'\e[33m'; T_RD=$'\e[31m'; T_GR=$'\e[32m'
else
  T_B=""; T_D=""; T_R=""; T_CY=""; T_YE=""; T_RD=""; T_GR=""
fi

die()  { print -u2 -r -- "${T_RD}tetoo:${T_R} $*"; exit 1 }
warn() { print -u2 -r -- "${T_YE}tetoo:${T_R} $*" }
note() { print -r -- "${T_D}$*${T_R}" }

# --- names -------------------------------------------------------------------
# Names become both filenames and (for tools) shell function names, so keep the
# character set tight and forbid a leading underscore: `_*` is reserved for
# tetoo's own files (_main.zsh, _lib.zsh, _tool.meta).
t_valid_name() { [[ "$1" =~ '^[a-zA-Z][a-zA-Z0-9_-]*$' ]] }

# t_parse_key <args...> — accepts "cg find", "cg" "find", or "cg"
# Sets T_TOOL and T_SUB (T_SUB empty when the key names a bare tool).
t_parse_key() {
  local joined="$*"
  local -a parts=(${=joined})
  (( ${#parts} > 0 )) || return 1
  (( ${#parts} < 3 )) || { warn "too many words in key: '${joined}' (expected '<tool>' or '<tool> <subcommand>')"; return 1 }
  T_TOOL="${parts[1]}"
  T_SUB="${parts[2]:-}"
  t_valid_name "$T_TOOL" || { warn "invalid tool name: '${T_TOOL}' (letters, digits, - and _; must start with a letter)"; return 1 }
  if [[ -n "$T_SUB" ]]; then
    t_valid_name "$T_SUB" || { warn "invalid subcommand name: '${T_SUB}'"; return 1 }
  fi
  return 0
}

t_key()      { [[ -n "$2" ]] && print -r -- "$1 $2" || print -r -- "$1" }
t_tool_dir() { print -r -- "${TETOO_TOOLS}/$1" }
t_impl()     { [[ -n "$2" ]] && print -r -- "${TETOO_TOOLS}/$1/$2.zsh" || print -r -- "${TETOO_TOOLS}/$1/_main.zsh" }
t_meta()     { [[ -n "$2" ]] && print -r -- "${TETOO_TOOLS}/$1/$2.meta" || print -r -- "${TETOO_TOOLS}/$1/_tool.meta" }

t_tool_exists() { [[ -d "${TETOO_TOOLS}/$1" ]] }
t_exists()      { [[ -f "$(t_impl "$1" "$2")" ]] }

# Every *.zsh in a tool dir except the _-prefixed reserved ones.
t_subs() {
  local -a f=("${TETOO_TOOLS}/$1"/*.zsh(N:t:r))
  print -rl -- ${f:#_*}
}

t_tools() {
  local -a d=("${TETOO_TOOLS}"/*(N/:t))
  print -rl -- $d
}

# A subcommand implemented as a symlink to a sibling is an alias for it.
t_alias_target() {
  local f="$(t_impl "$1" "$2")"
  [[ -L "$f" ]] || return 1
  print -r -- "${${f:A}:t:r}"
}

# --- metadata ----------------------------------------------------------------
# Flat `key: value` lines, one per line. Greppable, diffable, no parser needed.
t_meta_get() {
  local file="$1" key="$2" line
  [[ -f "$file" ]] || return 1
  setopt local_options extended_glob
  while IFS= read -r line; do
    if [[ "$line" == "${key}:"* ]]; then
      local v="${line#${key}:}"
      print -r -- "${v##[[:space:]]##}"
      return 0
    fi
  done < "$file"
  return 1
}

t_meta_set() {
  local file="$1" key="$2" value="${3//$'\n'/ }" tmp="$1.tmp.$$" line found=0
  : > "$tmp" || return 1
  if [[ -f "$file" ]]; then
    while IFS= read -r line; do
      if [[ "$line" == "${key}:"* ]]; then
        print -r -- "${key}: ${value}" >> "$tmp"; found=1
      else
        print -r -- "$line" >> "$tmp"
      fi
    done < "$file"
  fi
  (( found )) || print -r -- "${key}: ${value}" >> "$tmp"
  mv "$tmp" "$file"
}

t_today() { date +%Y-%m-%d }
t_touch_updated() { t_meta_set "$1" updated "$(t_today)" }

t_desc() { t_meta_get "$(t_meta "$1" "$2")" desc 2>/dev/null }

# zsh -n catches syntax errors without running anything.
t_syntax_ok() { zsh -n "$1" 2>/dev/null }
