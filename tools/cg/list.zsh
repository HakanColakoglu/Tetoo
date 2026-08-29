#!/usr/bin/env zsh
# tetoo :: cg list — show every saved branch alias.

if [[ ! -s "$CG_ALIAS_FILE" ]]; then
  print -- "No aliases set yet. Use 'cg set <branch> <alias>' to add one."
  return 0
fi

print -- "Saved aliases:"
local a b
while IFS='=' read -r a b; do
  print -- "  ${a} -> ${b}"
done < "$CG_ALIAS_FILE"
