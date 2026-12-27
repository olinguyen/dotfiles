#!/bin/sh
# Usage: move-or-cross.sh left|right. Bound to Option+Shift+H/L in dinky.toml.
# Move the focused window within its layout; at the edge, or if it floats, send
# it to the workspace showing on the next display that way. Does not wrap.
dir=$1
case $(dinky move "$dir" 2>&1) in
*"nothing to do"* | *"not tiled"*) ;;
*) exit 0 ;;
esac
# shellcheck disable=SC2046
set -- $(dinky list-windows --focused --format '%{window-id} %{monitor-id}' 2>/dev/null)
[ $# -eq 2 ] || exit 0
# Nearest display on that side that overlaps this one vertically. Displays are
# in monitor-id order; visible-area is [x, y, width, height].
to=$(dinky debug-state | jq -r --argjson from "$2" --arg dir "$dir" '
	[.displays | to_entries[] | {id: (.key + 1), a: .value["visible-area"]}]
	| (.[] | select(.id == $from).a) as $f
	| map(select(.id != $from and .a[1] < $f[1] + $f[3] and .a[1] + .a[3] > $f[1]))
	| if $dir == "right" then map(select(.a[0] > $f[0])) | sort_by(.a[0])
	  else map(select(.a[0] < $f[0])) | sort_by(-.a[0]) end
	| .[0].id // empty')
[ -n "$to" ] || exit 0
ws=$(dinky list-workspaces --monitor "$to" --visible --format '%{workspace}' | head -n 1)
[ -n "$ws" ] && dinky move-window-to-workspace "$ws" --window-id "$1" --follow
