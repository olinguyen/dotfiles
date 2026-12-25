#!/bin/bash
set -e

AGENTS_ONLY=false
for arg in "$@"; do
  case "$arg" in
    --agents-only) AGENTS_ONLY=true ;;
    -h|--help)
      echo "Usage: $0 [--agents-only]"
      echo "  --agents-only  Only link Skillshare, global agent instructions, and T3 Code Antigravity config"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

# Resolve the dotfiles dir from this script's own location (works anywhere).
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.dotfiles-backup-$(date +%Y%m%d-%H%M%S)"

mkdir -p "$HOME/.config"

# link_path SRC (absolute) -> DEST, backing up any existing non-empty real file/dir.
link_path() {
  local src="$1" dest="$2"
  mkdir -p "$(dirname "$dest")"
  if [ -e "$dest" ] && [ ! -L "$dest" ]; then
    if [ -d "$dest" ] && [ -z "$(ls -A "$dest" 2>/dev/null)" ]; then
      rmdir "$dest"
    else
      mkdir -p "$BACKUP_DIR"
      local backup_name
      backup_name="$(basename "$dest")"
      if [ -e "$BACKUP_DIR/$backup_name" ]; then
        backup_name="${backup_name}-$(date +%s)-$$"
      fi
      mv "$dest" "$BACKUP_DIR/$backup_name"
      echo "backed up $dest -> $BACKUP_DIR/$backup_name"
    fi
  fi
  ln -sfn "$src" "$dest"
  echo "linked $dest -> $src"
}

# link SRC (relative to DOTFILES_DIR) -> DEST.
link() {
  link_path "$DOTFILES_DIR/$1" "$2"
}

if [ "$AGENTS_ONLY" = false ]; then
  link fish          "$HOME/.config/fish"
  link nvim          "$HOME/.config/nvim"
  link starship.toml "$HOME/.config/starship.toml"
  link ghostty       "$HOME/.config/ghostty"
  link atuin         "$HOME/.config/atuin"
  link opencode      "$HOME/.config/opencode"
  link .tmux.conf    "$HOME/.tmux.conf"
  link .bash_aliases "$HOME/.bash_aliases"

  mkdir -p "$HOME/.config/bat"
  link bat/config    "$HOME/.config/bat/config"

  # glow config path differs by OS: macOS uses ~/Library/Preferences, Linux uses XDG.
  if [ "$(uname)" = "Darwin" ]; then
    GLOW_CFG="$HOME/Library/Preferences/glow/glow.yml"
  else
    GLOW_CFG="${XDG_CONFIG_HOME:-$HOME/.config}/glow/glow.yml"
  fi
  mkdir -p "$(dirname "$GLOW_CFG")"
  link glow/glow.yml "$GLOW_CFG"

  # Omarchy Hyprland overrides (uses Omarchy's Lua API, so only link on Omarchy).
  if [ -d "$HOME/.config/omarchy" ] || command -v omarchy >/dev/null 2>&1; then
    mkdir -p "$HOME/.config/hypr"
    link hypr/bindings.lua "$HOME/.config/hypr/bindings.lua"
    link hypr/looknfeel.lua "$HOME/.config/hypr/looknfeel.lua"
  fi
fi

# Skillshare config & sources
mkdir -p "$HOME/.config/skillshare"
link skillshare/global-config.yaml "$HOME/.config/skillshare/config.yaml"
link skillshare/skills "$HOME/.config/skillshare/skills"
link skillshare/agents "$HOME/.config/skillshare/agents"

# Global agent instructions & Claude Code helper scripts
mkdir -p "$HOME/.agents" "$HOME/.claude" "$HOME/.codex" "$HOME/.gemini/config"
link .claude/CLAUDE.md "$HOME/.agents/AGENTS.md"
link .claude/CLAUDE.md "$HOME/.claude/CLAUDE.md"
link .claude/CLAUDE.md "$HOME/.codex/AGENTS.md"
link .claude/CLAUDE.md "$HOME/.gemini/config/GEMINI.md"
link .claude/scripts/file-suggestion.sh "$HOME/.claude/file-suggestion.sh"

# Kiro (and AIM's Kiro agents) load every file under ~/.kiro/steering.
if [ -d "$HOME/.kiro" ]; then
  mkdir -p "$HOME/.kiro/steering"
  link .claude/CLAUDE.md "$HOME/.kiro/steering/dotfiles.md"
fi

# NOTE: .gitconfig is intentionally NOT symlinked. Git identity is machine-specific
# (work vs personal). Set up ~/.gitconfig per machine and pull shared settings with:
#   [include]
#       path = <path-to-this-repo>/.gitconfig

if command -v skillshare >/dev/null 2>&1; then
  skillshare sync --all -g
fi

# T3 Code runs each Antigravity provider with an isolated --gemini-dir under
# ~/.t3/userdata/providers/antigravity/<hash>/, so link global rules and
# synced skills into every initialized profile's config/ directory.
# The Amazon build of T3 Code keeps its home under ~/.local/state/t3code-amazon.
for T3_HOME in "${T3CODE_HOME:-$HOME/.t3}" "$HOME/.local/state/t3code-amazon/t3-home"; do
  T3_AGY_DIR="$T3_HOME/userdata/providers/antigravity"
  [ -d "$T3_AGY_DIR" ] || continue
  for profile in "$T3_AGY_DIR"/*/; do
    [ -d "$profile" ] || continue
    profile="${profile%/}"
    link .claude/CLAUDE.md "$profile/config/GEMINI.md"
    if [ -d "$HOME/.gemini/config/skills" ]; then
      link_path "$HOME/.gemini/config/skills" "$profile/config/skills"
    fi
  done
done

echo "Dotfiles linked successfully!"
