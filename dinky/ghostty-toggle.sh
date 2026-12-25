#!/bin/sh
# Bound to backtick in dinky.toml. Hide Ghostty if it is frontmost; otherwise
# show it on the workspace you are looking at, even an empty one.
# ghostty-vis is built from ghostty-vis.swift (see README); falls back to
# open/osascript, which are about 100 ms slower.
id=com.mitchellh.ghostty
vis="$HOME/.config/dinky/ghostty-vis"
last="${TMPDIR:-/tmp}/dinky-ghostty-workspace"
here=$(dinky list-workspaces --monitor focused --visible --format '%{workspace}' | head -n 1)
if [ -x "$vis" ]; then
	case $("$vis") in
	hidden) echo "$here" > "$last"; exit 0 ;;
	shown) ;;
	*) open -b "$id" ;;
	esac
else
	case $(lsappinfo info -only bundleID "$(lsappinfo front)") in
	*"\"$id\""*)
		osascript -e "tell application \"System Events\" to set visible of (first process whose bundle identifier is \"$id\") to false"
		echo "$here" > "$last"
		exit 0
		;;
	esac
	open -b "$id"
fi
# The window can only be moved once unhidden; wait up to a second for it.
# If it was hidden on this workspace, it is already here: check in the
# background instead of making the keypress wait.
follow() {
	i=0
	while [ "$i" -lt 50 ]; do
		set -- $(dinky list-windows --all --app-bundle-id "$id" --format '%{window-id} %{workspace}' | head -n 1)
		if [ -n "$1" ]; then
			[ -z "$here" ] || [ "$2" = "$here" ] || dinky move-window-to-workspace "$here" --window-id "$1" --follow >/dev/null
			exit 0
		fi
		i=$((i + 1))
		sleep 0.02
	done
}
if [ -n "$here" ] && [ "$(cat "$last" 2>/dev/null)" = "$here" ]; then
	follow >/dev/null 2>&1 &
else
	follow
fi
