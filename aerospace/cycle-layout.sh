#!/bin/bash
# Cycle the focused workspace through whole-workspace layouts (Option+/):
#   columns -> rows -> grid -> accordion (side by side) -> accordion (stacked) -> columns
# Grid is skipped with fewer than 3 tiled windows (it would equal columns).
# Floating windows are left alone.

set -u
A=/opt/homebrew/bin/aerospace
DIR=$(cd "$(dirname "$(readlink "$0" || echo "$0")")" && pwd)

ws=$("$A" list-workspaces --focused)
root=$("$A" list-workspaces --focused --format '%{workspace-root-container-layout}')
parents=$("$A" list-windows --workspace focused --format '%{window-parent-container-layout}' |
  grep -E 'tiles|accordion')
n=$(printf '%s\n' "$parents" | grep -c .)

# Work out the current mode.
case "$root" in
  v_tiles) cur=rows ;;
  h_accordion) cur=acc_h ;;
  v_accordion) cur=acc_v ;;
  *) if printf '%s\n' "$parents" | grep -q '^v_tiles$'; then cur=grid; else cur=columns; fi ;;
esac

case "$cur" in
  columns) next=rows ;;
  rows) if [ "$n" -ge 3 ]; then next=grid; else next=acc_h; fi ;;
  grid) next=acc_h ;;
  acc_h) next=acc_v ;;
  *) next=columns ;;
esac

orig=$("$A" list-windows --focused --format '%{window-id}' 2>/dev/null)

if [ "$next" = grid ]; then
  exec "$DIR/grid.sh"
fi

"$A" flatten-workspace-tree
case "$next" in
  columns) "$A" layout --workspace "$ws" --root h_tiles ;;
  rows) "$A" layout --workspace "$ws" --root v_tiles ;;
  acc_h) "$A" layout --workspace "$ws" --root h_accordion ;;
  acc_v) "$A" layout --workspace "$ws" --root v_accordion ;;
esac
[ -n "$orig" ] && "$A" focus --window-id "$orig" 2>/dev/null
exit 0
