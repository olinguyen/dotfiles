#!/bin/bash
# Arrange the tiled windows of the focused workspace into a two-row grid:
#   2 windows -> side by side       3 -> [1/2] | 3
#   4 -> 2x2 (quarters)             5 -> [1/2] | [3/4] | 5    6 -> 3x2
# Floating windows are left alone. One-shot: new windows are not re-gridded.
# Undo with Option+Shift+G (flatten back to columns).

set -u
A=/opt/homebrew/bin/aerospace

tiled() {
  "$A" list-windows --workspace focused --format '%{window-id}|%{window-layout}' |
    awk -F'|' '$2 ~ /tiles|accordion/ { print $1 }'
}

orig=$("$A" list-windows --focused --format '%{window-id}' 2>/dev/null)

# Start from a flat row of columns.
"$A" flatten-workspace-tree
"$A" layout --workspace "$("$A" list-workspaces --focused)" --root h_tiles 2>/dev/null

ids=($(tiled))
n=${#ids[@]}

# Stack each pair (1+2, 3+4, ...) into one column. Nested containers take the
# opposite orientation (normalization), so each pair becomes top/bottom.
if [ "$n" -ge 3 ]; then
  for ((i = 1; i < n; i += 2)); do
    "$A" focus --window-id "${ids[$i]}"
    "$A" join-with left
  done
fi

[ -n "$orig" ] && "$A" focus --window-id "$orig" 2>/dev/null
exit 0
