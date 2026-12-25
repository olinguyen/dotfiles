#!/bin/sh
# Run from dinky's focus-changed hook. Ghostty's backtick toggle unhides its
# window on whichever workspace it was last on; bring it to the workspace
# showing on the focused display instead.
win=$(dinky list-windows --focused --format '%{app-bundle-id} %{window-id} %{workspace}')
set -- $win
[ "$1" = com.mitchellh.ghostty ] || exit 0
here=$(dinky list-workspaces --monitor focused --visible --format '%{workspace}' | head -n 1)
[ -n "$here" ] && [ "$3" != "$here" ] || exit 0
dinky move-window-to-workspace "$here" --window-id "$2" --follow
