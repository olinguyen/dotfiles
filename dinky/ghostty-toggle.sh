#!/bin/sh
# Bound to backtick in dinky.toml. Hide Ghostty if it is frontmost; otherwise
# show it on the workspace you are looking at, even an empty one.
id=com.mitchellh.ghostty
case $(lsappinfo info -only bundleID "$(lsappinfo front)") in
*"\"$id\""*)
	osascript -e "tell application \"System Events\" to set visible of (first process whose bundle identifier is \"$id\") to false"
	exit
	;;
esac
here=$(dinky list-workspaces --monitor focused --visible --format '%{workspace}' | head -n 1)
open -b "$id"
# The window can only be moved once unhidden; wait up to a second for it.
i=0
while [ "$i" -lt 20 ]; do
	set -- $(dinky list-windows --all --app-bundle-id "$id" --format '%{window-id} %{workspace}' | head -n 1)
	if [ -n "$1" ]; then
		[ -z "$here" ] || [ "$2" = "$here" ] || dinky move-window-to-workspace "$here" --window-id "$1" --follow >/dev/null
		exit 0
	fi
	i=$((i + 1))
	sleep 0.05
done
