#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "=== Installing packages & KDE desktop setup for Bazzite DX ==="

has() {
  command -v "$1" &>/dev/null
}

# Ensure Linuxbrew (preinstalled on Bazzite DX) is on PATH.
if ! has brew && [ -x /home/linuxbrew/.linuxbrew/bin/brew ]; then
  eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
fi

if ! has brew; then
  echo "Error: Homebrew (brew) not found. Run 'ujust install-brew' or install Homebrew first." >&2
  exit 1
fi

echo ""
echo "--- 1. Installing CLI tools via Homebrew ---"
BREW_PACKAGES=(
  fish
  neovim
  tmux
  starship
  zoxide
  fzf
  eza
  bat
  ripgrep
  fd
  sd
  mise
  git-delta
  atuin
  glow
  jq
)

brew install "${BREW_PACKAGES[@]}"

# Tmux Plugin Manager
if [[ -d "$HOME/.tmux/plugins/tpm" ]]; then
  echo "TPM already installed, skipping..."
else
  echo "Installing TPM..."
  git clone --depth 1 https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"
fi

echo ""
echo "--- 2. Installing JetBrainsMono Nerd Font ---"
FONT_DIR="$HOME/.local/share/fonts/JetBrainsMonoNerdFont"
if [[ -d "$FONT_DIR" ]] && ls "$FONT_DIR"/*.ttf &>/dev/null; then
  echo "JetBrainsMono Nerd Font already installed, skipping..."
else
  mkdir -p "$FONT_DIR"
  FONT_ZIP="$TMP_DIR/JetBrainsMono.zip"
  curl -fsSL "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip" -o "$FONT_ZIP"
  unzip -qo "$FONT_ZIP" -d "$FONT_DIR"
  has fc-cache && fc-cache -f "$HOME/.local/share/fonts"
  echo "Installed JetBrainsMono Nerd Font into $FONT_DIR"
fi

echo ""
echo "--- 3. Installing KDE Plasma 6 widgets & Dockyard (user-space, no sudo) ---"

install_plasmoid_from_github() {
  local repo="$1"
  local plugin_id="$2"
  local url filename

  url="$(curl -fsSL "https://api.github.com/repos/${repo}/releases/latest" \
    | jq -r '.assets[] | select(.name | endswith(".plasmoid")) | .browser_download_url' \
    | head -n 1)"

  if [[ -z "$url" || "$url" == "null" ]]; then
    echo "Warning: No .plasmoid asset found for ${repo}, skipping..." >&2
    return 1
  fi

  filename="$TMP_DIR/$(basename "$url")"
  echo "Downloading $(basename "$url") from ${repo}..."
  curl -fsSL "$url" -o "$filename"

  if kpackagetool6 -t Plasma/Applet --show "$plugin_id" &>/dev/null; then
    echo "Upgrading ${plugin_id}..."
    kpackagetool6 -t Plasma/Applet --upgrade "$filename"
  else
    echo "Installing ${plugin_id}..."
    kpackagetool6 -t Plasma/Applet --install "$filename"
  fi
}

if has kpackagetool6; then
  # Pure-QML Panel Colorizer widget (native KWin blur works out of the box for Frosted Bar).
  install_plasmoid_from_github "luisbocanegra/plasma-panel-colorizer" "luisbocanegra.panel.colorizer"

  # Pure-QML Plasma 6 workspace indicator with Desktop Number mode (1 2 3 4...).
  # Used instead of Kara v1.x, which requires compiling a C++ plugin against KDE dev headers.
  install_plasmoid_from_github "sakibreza229/kspatium" "org.sakibreza229.kspatium"

  # Dockyard frosted-glass dock + glass Plasma theme + Tela icons.
  # --no-settings skips compiling the optional C++ settings app; --login (sudo) is omitted.
  echo "Installing Dockyard (pure QML dock, glass Plasma theme, Tela icons)..."
  git clone --depth 1 https://github.com/aryansoni57/dockyard.git "$TMP_DIR/dockyard"
  "$TMP_DIR/dockyard/setup.sh" --yes --no-settings --tela --no-wallpaper --no-restart
else
  echo "kpackagetool6 not found (not running KDE Plasma 6?), skipping KDE widgets."
fi

echo ""
echo "--- 4. Symlinking dotfiles & Panel Colorizer preset ---"
"$DOTFILES_DIR/symlink-dotfiles.sh"

echo ""
echo "=== Bazzite DX setup complete! ==="
echo ""
echo "Next steps:"
echo "1. Restart Plasma (or log out and back in) to pick up the new widgets and Dockyard theme:"
echo "   systemctl --user restart plasma-plasmashell"
echo ""
echo "2. Configure the 28px Frosted Top Bar (Right-click desktop -> Enter Edit Mode -> Add Panel -> Empty Panel at Top):"
echo "   - Height: 28px, Floating: OFF (Panel Colorizer controls the floating margin)"
echo "   - Left:   Kspatium (Configure -> Shape: Desktop Number)"
echo "   - Center: Panel Spacer -> Digital Clock (JetBrainsMono Nerd Font) -> Panel Spacer"
echo "   - Right:  System Monitor Sensor (Text Only, optional) + System Tray + Panel Colorizer"
echo "   - In Panel Colorizer -> Presets -> select 'Frosted Bar'"
echo ""
echo "3. Configure the Bottom Shelf:"
echo "   - Add Dockyard to a centered bottom panel (Fit content, Dodge Windows) and toggle the tiles you want."
echo ""
echo "4. Optional:"
echo "   - Set fish as your shell (add Homebrew fish to /etc/shells or set it in your terminal profile)."
echo "   - Start tmux and press 'Ctrl-f + I' to install tmux plugins."
echo "   - Install Ghostty if desired (Bazzite DX ships Ptyxis by default)."
