#!/bin/bash
set -e

# Resolve the dotfiles dir from this script's own location (works anywhere).
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.dotfiles-backup-$(date +%Y%m%d-%H%M%S)"

mkdir -p "$HOME/.config"

# link SRC (relative to DOTFILES_DIR) -> DEST, backing up any existing real file/dir.
link() {
  local src="$DOTFILES_DIR/$1" dest="$2"
  if [ -e "$dest" ] && [ ! -L "$dest" ]; then
    local rel="${dest#"$HOME"/}"
    local backup_dest="$BACKUP_DIR/$rel"
    mkdir -p "$(dirname "$backup_dest")"
    mv "$dest" "$backup_dest"
    echo "backed up $dest -> $backup_dest"
  fi
  ln -sfn "$src" "$dest"
  echo "linked $dest -> $src"
}

link fish          "$HOME/.config/fish"
link nvim          "$HOME/.config/nvim"
link starship.toml "$HOME/.config/starship.toml"
link ghostty       "$HOME/.config/ghostty"
link atuin         "$HOME/.config/atuin"
link opencode      "$HOME/.config/opencode"
link .tmux.conf    "$HOME/.tmux.conf"
link .bash_aliases "$HOME/.bash_aliases"

mkdir -p "$HOME/.config/bat" "$HOME/.claude" "$HOME/.config/skillshare"
link bat/config    "$HOME/.config/bat/config"
link .claude/scripts/file-suggestion.sh "$HOME/.claude/file-suggestion.sh"
link skillshare/global-config.yaml "$HOME/.config/skillshare/config.yaml"
link skillshare/skills "$HOME/.config/skillshare/skills"
link skillshare/agents "$HOME/.config/skillshare/agents"

# glow config path differs by OS: macOS uses ~/Library/Preferences, Linux uses XDG.
if [ "$(uname)" = "Darwin" ]; then
  GLOW_CFG="$HOME/Library/Preferences/glow/glow.yml"
else
  GLOW_CFG="${XDG_CONFIG_HOME:-$HOME/.config}/glow/glow.yml"
fi
mkdir -p "$(dirname "$GLOW_CFG")"
link glow/glow.yml "$GLOW_CFG"

# KDE Plasma Panel Colorizer presets (Linux only).
# Keep the preset folder a real directory and symlink settings.json inside it,
# because Panel Colorizer discovers user presets with `find ... -type d` (no -L).
if [ "$(uname)" = "Linux" ]; then
  for preset in "Frosted Bar" "Tokyo Night Dock"; do
    mkdir -p "$HOME/.config/panel-colorizer/presets/$preset"
    link "kde/panel-colorizer/presets/$preset/settings.json" \
      "$HOME/.config/panel-colorizer/presets/$preset/settings.json"
  done
  mkdir -p "$HOME/.local/share/color-schemes"
  link "kde/color-schemes/TokyoNight.colors" \
    "$HOME/.local/share/color-schemes/TokyoNight.colors"
fi

# NOTE: .gitconfig is intentionally NOT symlinked. Git identity is machine-specific
# (work vs personal). Set up ~/.gitconfig per machine and pull shared settings with:
#   [include]
#       path = <path-to-this-repo>/.gitconfig

if command -v skillshare >/dev/null 2>&1; then
  skillshare sync --all -g
fi

echo "Dotfiles linked successfully!"
