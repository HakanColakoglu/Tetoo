# tetoo :: registry — the management commands (add/edit/remove/list/...)

t_stub() {
  local tool="$1" sub="$2" key
  key="$(t_key "$tool" "$sub")"
  cat <<STUB
#!/usr/bin/env zsh
# tetoo :: ${key}
#
# This file is SOURCED into your current shell when you run \`${key}\`.
#   - arguments arrive as "\$@"
#   - use \`return\`, never \`exit\` (exit would kill the shell)
#   - it may cd, set variables, and leave state behind on purpose
#   - shared helpers for this tool belong in _lib.zsh (sourced first)

print -u2 -- "${key}: not implemented yet — run: tetoo edit ${key}"
return 1
STUB
}

cmd_add() {
  local desc=""
  local -a rest
  while (( $# )); do
    case "$1" in
      -d|--desc) desc="$2"; shift 2 ;;
      -h|--help) print -- "Usage: tetoo add <tool> [subcommand] [-d <description>]"; return 0 ;;
      -*) die "add: unknown flag '$1'" ;;
      *) rest+=("$1"); shift ;;
    esac
  done
  (( ${#rest} )) || die "add: need a name — tetoo add <tool> [subcommand]"
  t_parse_key "${rest[@]}" || return 1

  local dir impl meta new_tool=0
  dir="$(t_tool_dir "$T_TOOL")"; impl="$(t_impl "$T_TOOL" "$T_SUB")"; meta="$(t_meta "$T_TOOL" "$T_SUB")"

  [[ -e "$impl" ]] && die "already registered: '$(t_key "$T_TOOL" "$T_SUB")' — use 'tetoo edit' or 'tetoo remove'"

  if ! t_tool_exists "$T_TOOL"; then
    new_tool=1
    # A tool name becomes a shell function, so it would shadow anything already
    # on PATH. Warn loudly rather than silently hijacking `git` or `ls`.
    local existing
    if existing=$(command -v "$T_TOOL" 2>/dev/null); then
      warn "'${T_TOOL}' already exists as: ${existing}"
      warn "registering it will shadow that command in new shells"
    fi
    mkdir -p "$dir" || die "cannot create ${dir}"
  fi

  t_stub "$T_TOOL" "$T_SUB" > "$impl" || die "cannot write ${impl}"
  t_meta_set "$meta" desc "$desc"
  t_meta_set "$meta" created "$(t_today)"
  t_meta_set "$meta" updated "$(t_today)"

  if (( new_tool )) && [[ -n "$T_SUB" ]]; then
    local tmeta="$(t_meta "$T_TOOL" "")"
    [[ -f "$tmeta" ]] || { t_meta_set "$tmeta" desc ""; t_meta_set "$tmeta" created "$(t_today)"; }
  fi

  print -- "${T_GR}registered${T_R} $(t_key "$T_TOOL" "$T_SUB")"
  note "  implementation  ${impl}"
  note "  next            tetoo edit $(t_key "$T_TOOL" "$T_SUB")"
  [[ -z "$desc" ]] && note "                  tetoo describe -k '$(t_key "$T_TOOL" "$T_SUB")' -v '<what it does>'"
  return 0
}

cmd_edit() {
  [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && { print -- "Usage: tetoo edit <tool> [subcommand]"; return 0 }
  (( $# )) || die "edit: need a key — tetoo edit <tool> [subcommand]"
  t_parse_key "$@" || return 1
  local impl="$(t_impl "$T_TOOL" "$T_SUB")"
  [[ -f "$impl" ]] || die "not registered: '$(t_key "$T_TOOL" "$T_SUB")' — add it first with 'tetoo add'"
  if [[ -L "$impl" ]]; then
    local tgt; tgt="$(t_alias_target "$T_TOOL" "$T_SUB")"
    die "'$(t_key "$T_TOOL" "$T_SUB")' is an alias for '${T_TOOL} ${tgt}' — edit that instead"
  fi

  local before after
  before=$(cksum < "$impl")
  ${EDITOR:-vi} "$impl" || die "editor exited non-zero; leaving ${impl} as-is"
  after=$(cksum < "$impl")

  if [[ "$before" == "$after" ]]; then
    note "unchanged: $(t_key "$T_TOOL" "$T_SUB")"
    return 0
  fi
  t_touch_updated "$(t_meta "$T_TOOL" "$T_SUB")"
  if t_syntax_ok "$impl"; then
    print -- "${T_GR}updated${T_R} $(t_key "$T_TOOL" "$T_SUB")"
  else
    warn "saved, but ${impl} has a zsh syntax error:"
    zsh -n "$impl"
    return 1
  fi
  return 0
}

cmd_remove() {
  local force=0
  local -a rest
  while (( $# )); do
    case "$1" in
      -f|--force) force=1; shift ;;
      -h|--help) print -- "Usage: tetoo remove <tool> [subcommand] [-f]"; return 0 ;;
      -*) die "remove: unknown flag '$1'" ;;
      *) rest+=("$1"); shift ;;
    esac
  done
  (( ${#rest} )) || die "remove: need a key — tetoo remove <tool> [subcommand]"
  t_parse_key "${rest[@]}" || return 1

  local dir="$(t_tool_dir "$T_TOOL")"
  t_tool_exists "$T_TOOL" || die "no such tool: '${T_TOOL}'"

  # Removing a bare tool that has subcommands means removing the whole tool.
  if [[ -z "$T_SUB" ]]; then
    local -a subs=($(t_subs "$T_TOOL"))
    if (( ${#subs} )) && [[ ! -f "${dir}/_main.zsh" ]]; then
      if (( ! force )); then
        print -- "This removes tool '${T_TOOL}' and all ${#subs} subcommand(s): ${subs[*]}"
        print -n -- "Continue? [y/N] "
        local reply; read -r reply
        [[ "$reply" == [yY]* ]] || { print -- "aborted"; return 1 }
      fi
      rm -rf "$dir" || die "cannot remove ${dir}"
      print -- "${T_GR}removed${T_R} tool '${T_TOOL}' (${#subs} subcommand(s))"
      return 0
    fi
  fi

  local impl="$(t_impl "$T_TOOL" "$T_SUB")" meta="$(t_meta "$T_TOOL" "$T_SUB")"
  [[ -e "$impl" ]] || die "not registered: '$(t_key "$T_TOOL" "$T_SUB")'"

  # Refuse to orphan aliases pointing at this file.
  local -a orphans=()
  local s
  for s in $(t_subs "$T_TOOL"); do
    [[ "$s" == "$T_SUB" ]] && continue
    [[ "$(t_alias_target "$T_TOOL" "$s" 2>/dev/null)" == "${T_SUB:-_main}" ]] && orphans+=("$s")
  done
  if (( ${#orphans} )); then
    (( force )) || die "'$(t_key "$T_TOOL" "$T_SUB")' has alias(es): ${orphans[*]} — remove them first, or pass -f"
    for s in $orphans; do rm -f "$(t_impl "$T_TOOL" "$s")" "$(t_meta "$T_TOOL" "$s")"; done
    warn "also removed alias(es): ${orphans[*]}"
  fi

  if (( ! force )); then
    print -n -- "Remove '$(t_key "$T_TOOL" "$T_SUB")'? [y/N] "
    local reply; read -r reply
    [[ "$reply" == [yY]* ]] || { print -- "aborted"; return 1 }
  fi

  rm -f "$impl" "$meta" || die "cannot remove ${impl}"
  print -- "${T_GR}removed${T_R} $(t_key "$T_TOOL" "$T_SUB")"

  # Clean up a tool directory left with no implementations at all.
  local -a left=("${dir}"/*.zsh(N))
  if (( ! ${#left} )); then
    rm -rf "$dir"
    note "  tool '${T_TOOL}' had no implementations left and was removed"
  fi
  return 0
}

cmd_alias() {
  [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && { print -- "Usage: tetoo alias <tool> <existing-subcommand> <new-alias>"; return 0 }
  (( $# )) || die "alias: Usage: tetoo alias <tool> <existing-subcommand> <new-alias>"
  local -a parts=(${=${(j: :)@}})
  (( ${#parts} == 3 )) || die "alias: need exactly <tool> <existing-subcommand> <new-alias>"
  local tool="${parts[1]}" target="${parts[2]}" name="${parts[3]}"
  t_valid_name "$tool" && t_valid_name "$target" && t_valid_name "$name" || die "alias: invalid name"
  t_exists "$tool" "$target" || die "no such subcommand: '${tool} ${target}'"
  local link="$(t_impl "$tool" "$name")"
  [[ -e "$link" ]] && die "already registered: '${tool} ${name}'"
  ln -s "${target}.zsh" "$link" || die "cannot create alias link"
  t_meta_set "$(t_meta "$tool" "$name")" desc "alias for '${tool} ${target}'"
  t_meta_set "$(t_meta "$tool" "$name")" created "$(t_today)"
  print -- "${T_GR}aliased${T_R} ${tool} ${name} → ${tool} ${target}"
}

cmd_list() {
  local -a tools
  if (( $# )); then
    t_parse_key "$@" || return 1
    [[ -n "$T_SUB" ]] && { cmd_explain "$T_TOOL" "$T_SUB"; return $? }
    t_tool_exists "$T_TOOL" || die "no such tool: '${T_TOOL}'"
    tools=("$T_TOOL")
  else
    tools=($(t_tools))
  fi

  if (( ! ${#tools} )); then
    print -- "No tools registered yet."
    note "  tetoo add <tool> [subcommand]"
    return 0
  fi

  local tool sub d w=0
  for tool in $tools; do
    for sub in $(t_subs "$tool"); do (( ${#sub} > w )) && w=${#sub}; done
  done
  (( w < 8 )) && w=8

  for tool in $tools; do
    d="$(t_desc "$tool" "")"
    local -a subs=($(t_subs "$tool"))
    print -- "${T_B}${T_CY}${tool}${T_R}${d:+  ${T_D}${d}${T_R}}"
    # A tool can also have its own implementation, used when no subcommand matches.
    [[ -f "$(t_impl "$tool" "")" ]] && printf "  %-*s  ${T_D}%s${T_R}\n" $w "(direct)" "runs without a subcommand"
    if (( ! ${#subs} )) && [[ ! -f "$(t_impl "$tool" "")" ]]; then
      print -- "  ${T_D}(no subcommands)${T_R}"
    fi
    local tgt
    for sub in $subs; do
      if tgt="$(t_alias_target "$tool" "$sub" 2>/dev/null)"; then
        printf "  %-*s  ${T_D}→ %s %s${T_R}\n" $w "$sub" "$tool" "$tgt"
      else
        printf "  %-*s  %s\n" $w "$sub" "$(t_desc "$tool" "$sub")"
      fi
    done
    (( ${#tools} > 1 )) && print
  done
  return 0
}

cmd_describe() {
  local key="" desc="" usage="" tags="" have_desc=0
  local -a rest
  while (( $# )); do
    case "$1" in
      -k|--key)   key="$2"; shift 2 ;;
      -v|--value|-d|--desc) desc="$2"; have_desc=1; shift 2 ;;
      -u|--usage) usage="$2"; shift 2 ;;
      -t|--tags)  tags="$2"; shift 2 ;;
      -h|--help)  print -- "Usage: tetoo describe -k '<tool> [sub]' -v '<description>' [-u '<usage>'] [-t '<tags>']"; return 0 ;;
      -*) die "describe: unknown flag '$1'" ;;
      *) rest+=("$1"); shift ;;
    esac
  done
  # Positional fallback, in addition to -k/-v:
  #   tetoo describe 'cg find' 'text'   → key + desc
  #   tetoo describe cg find 'text'     → key + desc
  #   tetoo describe cg -v 'text'       → key only, desc from the flag
  if (( ${#rest} >= 3 )); then
    key="${rest[1]} ${rest[2]}"; desc="${rest[3]}"; have_desc=1
  elif (( ${#rest} == 2 )); then
    key="${rest[1]}"; desc="${rest[2]}"; have_desc=1
  elif (( ${#rest} == 1 )); then
    [[ -n "$key" ]] && die "describe: got both -k '${key}' and '${rest[1]}' — pass the key once"
    key="${rest[1]}"
  fi
  [[ -n "$key" ]] || die "describe: need a key — tetoo describe -k '<tool> [subcommand]' -v '<description>'"

  t_parse_key ${=key} || return 1
  t_exists "$T_TOOL" "$T_SUB" || t_tool_exists "$T_TOOL" || die "not registered: '${key}'"
  local meta="$(t_meta "$T_TOOL" "$T_SUB")"

  (( have_desc )) || [[ -n "$usage$tags" ]] || die "describe: nothing to set (pass -v, -u or -t)"
  (( have_desc ))   && t_meta_set "$meta" desc  "$desc"
  [[ -n "$usage" ]] && t_meta_set "$meta" usage "$usage"
  [[ -n "$tags" ]]  && t_meta_set "$meta" tags  "$tags"
  t_touch_updated "$meta"
  print -- "${T_GR}described${T_R} $(t_key "$T_TOOL" "$T_SUB")"
  note "  $(t_meta_get "$meta" desc)"
  return 0
}

cmd_explain() {
  [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && { print -- "Usage: tetoo explain <tool> [subcommand]"; return 0 }
  (( $# )) || die "explain: need a key — tetoo explain '<tool> [subcommand]'"
  t_parse_key "$@" || return 1
  t_tool_exists "$T_TOOL" || die "no such tool: '${T_TOOL}'"

  local meta impl
  # `tetoo explain cg` on a tool with subcommands = the tool's own help page.
  if [[ -z "$T_SUB" ]]; then
    local -a subs=($(t_subs "$T_TOOL"))
    meta="$(t_meta "$T_TOOL" "")"
    print -- "${T_B}${T_CY}${T_TOOL}${T_R} ${T_D}— tetoo tool${T_R}"
    local d u t
    d="$(t_meta_get "$meta" desc)"; [[ -n "$d" ]] && { print; print -- "  $d" }
    u="$(t_meta_get "$meta" usage)"; [[ -n "$u" ]] && { print; print -- "  ${T_B}Usage${T_R}  $u" }
    if (( ${#subs} )); then
      print; print -- "  ${T_B}Subcommands${T_R}"
      local w=0 sub tgt=""
      for sub in $subs; do (( ${#sub} > w )) && w=${#sub}; done
      for sub in $subs; do
        if tgt="$(t_alias_target "$T_TOOL" "$sub" 2>/dev/null)"; then
          printf "    ${T_CY}%-*s${T_R}  ${T_D}→ %s %s${T_R}\n" $w "$sub" "$T_TOOL" "$tgt"
        else
          printf "    ${T_CY}%-*s${T_R}  %s\n" $w "$sub" "$(t_desc "$T_TOOL" "$sub")"
        fi
      done
    fi
    [[ -f "$(t_impl "$T_TOOL" "")" ]] && { print; note "  direct implementation: $(t_impl "$T_TOOL" "")" }
    print; note "  tetoo show '${T_TOOL} <subcommand>'   see the code"
    return 0
  fi

  t_exists "$T_TOOL" "$T_SUB" || die "not registered: '$(t_key "$T_TOOL" "$T_SUB")'"
  meta="$(t_meta "$T_TOOL" "$T_SUB")"
  impl="$(t_impl "$T_TOOL" "$T_SUB")"
  print -- "${T_B}${T_CY}${T_TOOL} ${T_SUB}${T_R}"
  local tgt
  if tgt="$(t_alias_target "$T_TOOL" "$T_SUB" 2>/dev/null)"; then
    print; print -- "  ${T_YE}alias${T_R} for ${T_CY}${T_TOOL} ${tgt}${T_R}"
  fi
  local k v
  print
  for k in desc usage tags created updated; do
    v="$(t_meta_get "$meta" "$k" 2>/dev/null)"
    [[ -n "$v" ]] && printf "  ${T_B}%-8s${T_R} %s\n" "$k" "$v"
  done
  printf "  ${T_B}%-8s${T_R} %s\n" "file" "$impl"
  printf "  ${T_B}%-8s${T_R} %s\n" "lines" "$(( $(wc -l < "${impl:A}") ))"
  t_syntax_ok "${impl:A}" || printf "  ${T_B}%-8s${T_R} %s\n" "syntax" "${T_RD}error — run 'zsh -n ${impl}'${T_R}"
  print; note "  tetoo show '$(t_key "$T_TOOL" "$T_SUB")'   see the code"
  return 0
}

cmd_show() {
  local plain=0
  local -a rest
  while (( $# )); do
    case "$1" in
      -p|--plain) plain=1; shift ;;
      -h|--help) print -- "Usage: tetoo show <tool> [subcommand] [-p]"; return 0 ;;
      -*) die "show: unknown flag '$1'" ;;
      *) rest+=("$1"); shift ;;
    esac
  done
  (( ${#rest} )) || die "show: need a key — tetoo show '<tool> [subcommand]'"
  t_parse_key "${rest[@]}" || return 1
  local impl="$(t_impl "$T_TOOL" "$T_SUB")"
  [[ -f "$impl" ]] || die "not registered: '$(t_key "$T_TOOL" "$T_SUB")'"
  local real="${impl:A}"
  if [[ "$real" != "$impl" ]]; then
    print -u2 -- "${T_D}# alias → ${real}${T_R}"
  fi
  if (( ! plain )) && [[ -t 1 ]] && (( $+commands[bat] )); then
    bat --language=zsh --style=numbers,header --file-name="$(t_key "$T_TOOL" "$T_SUB")" "$real"
  else
    cat "$real"
  fi
}

cmd_path() {
  (( $# )) || die "path: need a key"
  t_parse_key "$@" || return 1
  local impl="$(t_impl "$T_TOOL" "$T_SUB")"
  [[ -e "$impl" ]] || die "not registered: '$(t_key "$T_TOOL" "$T_SUB")'"
  print -r -- "${impl:A}"
}

cmd_search() {
  local names_only=0 code_only=0
  local -a rest
  while (( $# )); do
    case "$1" in
      -n|--names) names_only=1; shift ;;
      -c|--code)  code_only=1; shift ;;
      -h|--help)  print -- "Usage: tetoo search <pattern> [-n names+docs only] [-c code only]"; return 0 ;;
      -*) die "search: unknown flag '$1'" ;;
      *) rest+=("$1"); shift ;;
    esac
  done
  (( ${#rest} )) || die "search: need a pattern"
  local pat="${rest[*]}" hits=0 tool sub key d
  local -A seen

  # Match a name against the pattern, or any documented field of its metadata.
  local doc
  _t_doc_blob() {
    local m="$(t_meta "$1" "$2")" out="" f v
    for f in desc usage tags; do
      v="$(t_meta_get "$m" "$f" 2>/dev/null)" && out+=" ${v}"
    done
    print -r -- "${out:l}"
  }

  if (( ! code_only )); then
    for tool in $(t_tools); do
      d="$(t_desc "$tool" "")"
      doc="$(_t_doc_blob "$tool" "")"
      if [[ "${tool:l}" == *"${pat:l}"* || "$doc" == *"${pat:l}"* ]]; then
        print -- "${T_B}${T_CY}${tool}${T_R}${d:+  ${T_D}${d}${T_R}}  ${T_YE}[tool]${T_R}"
        seen[$tool]=1
        (( hits++ ))
      fi
      for sub in $(t_subs "$tool"); do
        d="$(t_desc "$tool" "$sub")"
        doc="$(_t_doc_blob "$tool" "$sub")"
        if [[ "${sub:l}" == *"${pat:l}"* || "$doc" == *"${pat:l}"* ]]; then
          print -- "${T_CY}${tool} ${sub}${T_R}${d:+  ${T_D}${d}${T_R}}"
          seen[${tool}/${sub}]=1
          (( hits++ ))
        fi
      done
    done
  fi

  if (( ! names_only )); then
    local -a matches
    # ${TETOO_TOOLS:A} because grep -r will not descend a symlinked directory
    # given as its argument, and the registry is normally a symlink.
    matches=("${(@f)$(grep -ril --include='*.zsh' -e "$pat" "${TETOO_TOOLS:A}" 2>/dev/null)}")
    local f
    for f in $matches; do
      [[ -n "$f" ]] || continue
      tool="${${f:h}:t}"; sub="${f:t:r}"; [[ "$sub" == _main ]] && sub=""
      if [[ "$sub" == _* ]]; then
        # Shared helpers, not a callable subcommand.
        key="${tool} ${T_D}(${sub}.zsh)${T_R}"
      else
        (( ${+seen[${tool}/${sub}]} )) && continue
        key="$(t_key "$tool" "$sub")"
      fi
      print -- "${T_CY}${key}${T_R}  ${T_YE}[code]${T_R}"
      grep -in --color=never -e "$pat" "$f" | head -3 | while IFS= read -r line; do
        print -- "    ${T_D}${line}${T_R}"
      done
      (( hits++ ))
    done
  fi

  (( hits )) || { print -- "No matches for '${pat}'."; return 1 }
  return 0
}

# Run a command without shell integration, in a subshell. Session state that
# the implementation sets (like cg's match list) will not survive.
cmd_run() {
  (( $# )) || die "run: need a key"
  local tool="$1"; shift
  t_valid_name "$tool" || die "run: invalid tool name '${tool}'"
  t_tool_exists "$tool" || die "no such tool: '${tool}'"
  local dir="$(t_tool_dir "$tool")" impl=""
  if (( $# )) && [[ -f "${dir}/$1.zsh" ]]; then
    impl="${dir}/$1.zsh"; shift
  elif [[ -f "${dir}/_main.zsh" ]]; then
    impl="${dir}/_main.zsh"
  else
    die "no such subcommand: '${tool} ${1:-}'"
  fi
  zsh -c '
    lib="$1"; impl="$2"; shift 2
    [[ -f "$lib" ]] && source "$lib"
    source "$impl" "$@"
  ' "tetoo-run" "${dir}/_lib.zsh" "$impl" "$@"
}

cmd_doctor() {
  local problems=0
  print -- "${T_B}tetoo doctor${T_R}"
  print -- "  version      ${TETOO_VERSION}"

  # An installed prefix carries a pristine copy of the tools it shipped; a
  # checkout does not. That is what distinguishes the two.
  if [[ -d "${TETOO_ROOT:-}/bundled" ]]; then
    print -- "  mode         installed"
    print -- "  code         ${TETOO_ROOT}"
  else
    print -- "  mode         ${T_YE}running from a checkout${T_R} (not installed)"
    print -- "  code         ${TETOO_ROOT:-(unset)}"
    print -- "               run ./install.zsh to copy it somewhere permanent"
  fi
  print -- "  registry     ${TETOO_TOOLS}"

  if [[ ! -d "$TETOO_TOOLS" ]]; then
    print -- "  ${T_RD}missing${T_R}      no registry at ${TETOO_TOOLS} — run install.zsh"; (( problems++ ))
  elif [[ -L "$TETOO_TOOLS" ]]; then
    # Left over from an older install that symlinked the checkout; deleting the
    # clone would take the registry with it.
    print -- "  ${T_YE}symlink${T_R}      registry points at ${TETOO_TOOLS:A}"
    print -- "               re-run install.zsh to copy it in and cut the tie"
    (( problems++ ))
  fi

  local bin_link="${HOME}/.local/bin/tetoo"
  if [[ -e "$bin_link" ]]; then
    if [[ "${bin_link:A}" == "${TETOO_ROOT:-}/bin/tetoo" ]]; then
      print -- "  tetoo on PATH ${T_GR}ok${T_R}"
    else
      print -- "  ${T_YE}tetoo on PATH${T_R} ${bin_link} → ${bin_link:A}"
      print -- "               does not match the code at ${TETOO_ROOT:-?}"
      (( problems++ ))
    fi
  fi

  if [[ -f "${TETOO_HOME}/init.zsh" ]]; then
    print -- "  init.zsh     ${T_GR}ok${T_R}"
  else
    print -- "  init.zsh     ${T_RD}missing${T_R} — run install.zsh"; (( problems++ ))
  fi

  if grep -qs 'tetoo/init.zsh' "${HOME}/.zshrc"; then
    print -- "  .zshrc       ${T_GR}sourced${T_R}"
  else
    print -- "  .zshrc       ${T_YE}not sourced${T_R} — add: source ${TETOO_HOME}/init.zsh"; (( problems++ ))
  fi

  local tool sub impl tgt
  for tool in $(t_tools); do
    # Tool names become shell functions; report anything they shadow.
    local ext
    if ext=$(command -v "$tool" 2>/dev/null) && [[ "$ext" != "$tool" && "$ext" != *"() {"* ]]; then
      [[ "$ext" == /* ]] && { print -- "  ${T_YE}shadow${T_R}       '${tool}' also exists at ${ext}"; (( problems++ )) }
    fi
    for sub in $(t_subs "$tool") ""; do
      impl="$(t_impl "$tool" "$sub")"
      [[ -e "$impl" ]] || continue
      if [[ -L "$impl" && ! -e "${impl:A}" ]]; then
        print -- "  ${T_RD}broken${T_R}       alias '$(t_key "$tool" "$sub")' points nowhere"; (( problems++ )); continue
      fi
      t_syntax_ok "${impl:A}" || { print -- "  ${T_RD}syntax${T_R}       $(t_key "$tool" "$sub") — zsh -n ${impl}"; (( problems++ )) }
      [[ -f "$(t_meta "$tool" "$sub")" ]] || { print -- "  ${T_YE}no meta${T_R}      $(t_key "$tool" "$sub") — tetoo describe it"; }
    done
    # Meta files with no implementation behind them.
    local m
    for m in "$(t_tool_dir "$tool")"/*.meta(N); do
      local base="${m:t:r}"
      [[ "$base" == _tool ]] && continue
      [[ -e "$(t_tool_dir "$tool")/${base}.zsh" ]] || { print -- "  ${T_YE}orphan${T_R}       ${m} has no .zsh"; }
    done
  done

  local -a pending=("${TETOO_TOOLS}"/**/*.tetoo-new(N))
  if (( ${#pending} )); then
    print -- "  ${T_YE}pending${T_R}      ${#pending} bundled update(s) waiting because you had edited the file:"
    local f
    for f in $pending; do print -- "               ${f#${TETOO_TOOLS}/}"; done
    print -- "               diff against yours, then delete the .tetoo-new file"
  fi

  print
  if (( problems )); then
    print -- "${T_YE}${problems} problem(s) found.${T_R}"
    return 1
  fi
  print -- "${T_GR}No problems found.${T_R}"
  return 0
}

# Rename a tool or a subcommand in place. Deliberately cannot move a
# subcommand to a different tool: subcommands depend on their tool's _lib.zsh,
# so a cross-tool move would leave behind code that no longer resolves.
cmd_rename() {
  local force_tool=0
  local -a rest
  while (( $# )); do
    case "$1" in
      --tool) force_tool=1; shift ;;
      -h|--help)
        print -- "Usage: tetoo rename <tool> <new-name>"
        print -- "   or: tetoo rename '<tool> <subcommand>' <new-name>"
        print -- "   or: tetoo rename <tool> <subcommand> <new-name>"
        print -- "       --tool   rename the tool when the new name is also one of its subcommands"
        return 0 ;;
      -*) die "rename: unknown flag '$1'" ;;
      *) rest+=("$1"); shift ;;
    esac
  done

  local joined="${rest[*]}"
  local -a w=(${=joined})

  case ${#w} in
    2) : ;;
    3) : ;;
    *) die "rename: need <old> <new-name> — see 'tetoo rename --help'" ;;
  esac

  # Two words is a tool rename, unless the second word is also an existing
  # subcommand of the first — then it is genuinely ambiguous, so ask.
  if (( ${#w} == 2 )) && (( ! force_tool )); then
    if t_tool_exists "${w[1]}" && t_exists "${w[1]}" "${w[2]}"; then
      print -u2 -- "${T_RD}tetoo:${T_R} ambiguous: '${w[2]}' is both a name you could rename '${w[1]}' to, and a subcommand of it."
      print -u2 -- "  rename the subcommand:  tetoo rename ${w[1]} ${w[2]} <new-name>"
      print -u2 -- "  rename the tool:        tetoo rename --tool ${w[1]} ${w[2]}"
      exit 1
    fi
  fi

  if (( ${#w} == 2 )); then
    _t_rename_tool "${w[1]}" "${w[2]}"
  else
    _t_rename_sub "${w[1]}" "${w[2]}" "${w[3]}"
  fi
}

_t_rename_tool() {
  local old="$1" new="$2"
  t_valid_name "$new" || die "rename: invalid tool name '${new}' (letters, digits, - and _; must start with a letter)"
  [[ "$old" == "$new" ]] && { note "nothing to do: '${old}' is already its name"; return 0 }
  t_tool_exists "$old" || die "no such tool: '${old}'"
  local from="$(t_tool_dir "$old")" to="$(t_tool_dir "$new")"
  [[ -e "$to" ]] && die "already registered: tool '${new}'"

  local existing
  if existing=$(command -v "$new" 2>/dev/null) && [[ "$existing" == /* ]]; then
    warn "'${new}' already exists as: ${existing}"
    warn "the renamed tool will shadow it in new shells"
  fi

  mv "$from" "$to" || die "cannot rename ${from} → ${to}"

  # Alias descriptions embed the tool name; keep them truthful.
  local m d sub
  for sub in $(t_subs "$new"); do
    m="$(t_meta "$new" "$sub")"
    d="$(t_meta_get "$m" desc 2>/dev/null)" || continue
    [[ "$d" == "alias for '${old} "* ]] && t_meta_set "$m" desc "${d/alias for '${old} /alias for '${new} }"
  done
  t_meta_set "$(t_meta "$new" "")" updated "$(t_today)"

  print -- "${T_GR}renamed${T_R} tool ${old} → ${new}"

  # Implementations, help text and helper names still say the old name. That is
  # a judgement call per line, so point at it rather than rewriting blindly.
  local -a refs=("${(@f)$(grep -rl -e "$old" "${to:A}" 2>/dev/null)}")
  refs=(${refs:#})
  if (( ${#refs} )); then
    warn "${#refs} file(s) still mention '${old}' (help text, comments, helper names):"
    local f
    for f in $refs; do print -u2 -- "    ${f/${to:A}/tools\/${new}}"; done
    print -u2 -- "    review with: tetoo search '${old}'"
  fi
  return 0
}

_t_rename_sub() {
  local tool="$1" old="$2" new="$3"
  t_valid_name "$new" || die "rename: invalid subcommand name '${new}'"
  [[ "$old" == "$new" ]] && { note "nothing to do: '${tool} ${old}' is already its name"; return 0 }
  t_tool_exists "$tool" || die "no such tool: '${tool}'"
  t_exists "$tool" "$old" || die "not registered: '${tool} ${old}'"

  local from="$(t_impl "$tool" "$old")" to="$(t_impl "$tool" "$new")"
  [[ -e "$to" ]] && die "already registered: '${tool} ${new}'"

  # Aliases are symlinks to the file we are about to move; collect them first.
  local -a aliases=()
  local s
  for s in $(t_subs "$tool"); do
    [[ "$s" == "$old" ]] && continue
    [[ "$(t_alias_target "$tool" "$s" 2>/dev/null)" == "$old" ]] && aliases+=("$s")
  done

  mv "$from" "$to" || die "cannot rename ${from} → ${to}"
  local from_meta="$(t_meta "$tool" "$old")" to_meta="$(t_meta "$tool" "$new")"
  [[ -f "$from_meta" ]] && mv "$from_meta" "$to_meta"
  t_meta_set "$to_meta" updated "$(t_today)"

  # Repoint the aliases and refresh the descriptions that named the old target.
  local am d
  for s in $aliases; do
    ln -sfn "${new}.zsh" "$(t_impl "$tool" "$s")"
    am="$(t_meta "$tool" "$s")"
    d="$(t_meta_get "$am" desc 2>/dev/null)" || continue
    [[ "$d" == "alias for '${tool} ${old}'" ]] && t_meta_set "$am" desc "alias for '${tool} ${new}'"
  done

  print -- "${T_GR}renamed${T_R} ${tool} ${old} → ${tool} ${new}"
  (( ${#aliases} )) && note "  repointed alias(es): ${aliases[*]}"

  local -a refs=("${(@f)$(grep -l -e "${tool} ${old}" "${to:A}" 2>/dev/null)}")
  refs=(${refs:#})
  (( ${#refs} )) && warn "'${to:t}' still mentions '${tool} ${old}' in its own text — check its usage lines"
  return 0
}
