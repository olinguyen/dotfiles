#!/bin/sh
# Set up Dinky from this repository on macOS. Safe to re-run.
#
# Installs Dinky with Homebrew if missing, links the config and
# scripts into ~/.config/dinky (backing up anything else already there),
# builds the native Ghostty helper, and sets the two Mission Control options
# Dinky 0.34 needs. Creating desktops and granting Accessibility stay manual.
set -eu

[ "$(uname -s)" = Darwin ] || { echo "Dinky is macOS only." >&2; exit 1; }

here=$(cd "$(dirname "$0")" && pwd)
dest="$HOME/.config/dinky"
mkdir -p "$dest"

# 1. Dinky
if [ ! -d /Applications/dinky.app ]; then
	command -v brew >/dev/null || { echo "Install Homebrew first: https://brew.sh" >&2; exit 1; }
	echo "Installing Dinky..."
	brew tap mikker/tap
	brew trust --cask mikker/tap/dinky # Homebrew refuses casks from untrusted taps
	brew install --cask mikker/tap/dinky
fi

# 2. Links. An existing link to this repo is left alone; anything else is
# moved aside with a timestamp so nothing is overwritten.
stamp=$(date +%Y%m%d-%H%M%S)
for f in dinky.toml ghostty-follow.sh ghostty-toggle.sh move-or-cross.sh; do
	src="$here/$f"
	dst="$dest/$f"
	if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
		echo "ok: $dst"
		continue
	fi
	if [ -e "$dst" ] || [ -L "$dst" ]; then
		mv "$dst" "$dst.backup.$stamp"
		echo "backed up: $dst -> $dst.backup.$stamp"
	fi
	ln -s "$src" "$dst"
	echo "linked: $dst -> $src"
done

# 3. Native Ghostty hide/show helper (needs Xcode Command Line Tools). Without
# it, ghostty-toggle.sh falls back to osascript/open, about 100 ms slower.
if command -v swiftc >/dev/null; then
	swiftc -O "$here/ghostty-vis.swift" -o "$dest/ghostty-vis"
	echo "built: $dest/ghostty-vis"
else
	echo "skipped: ghostty-vis (run xcode-select --install, then re-run)"
fi

# 4. Mission Control: no Space switch on Cmd-Tab, keep Space order fixed.
# Only needed while Dinky uses native Spaces (0.34); harmless afterwards.
changed=
if [ "$(defaults read com.apple.dock workspaces-auto-swoosh 2>/dev/null || echo 1)" != 0 ]; then
	defaults write com.apple.dock workspaces-auto-swoosh -bool false
	changed=1
fi
if [ "$(defaults read com.apple.dock mru-spaces 2>/dev/null || echo 1)" != 0 ]; then
	defaults write com.apple.dock mru-spaces -bool false
	changed=1
fi
if [ -n "$changed" ]; then
	killall Dock
	echo "set: Mission Control options (Dock restarted)"
else
	echo "ok: Mission Control options"
fi

cat <<'EOF'

Manual steps:
  1. Quit AeroSpace or any other tiler.
  2. Mission Control (Ctrl+Up): add desktops until each display has one per
     workspace it shows (5 on a laptop alone). Not needed after Dinky drops
     native Spaces.
  3. open -a dinky, and grant Accessibility when asked.
  4. In Ghostty, reload the config (Cmd+S, R) so its own backtick keybind
     is released.
  5. dinky doctor should report 0 errors.
EOF
