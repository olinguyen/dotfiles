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
  lazygit
  sesh
)

# Disable interactive confirmation prompts from Homebrew (e.g. HOMEBREW_ASK on Bazzite).
unset HOMEBREW_ASK

brew install "${BREW_PACKAGES[@]}"

# Catppuccin Mocha theme for bat (referenced by bat/config)
if has bat; then
  BAT_THEME_DIR="$(bat --config-dir)/themes"
  if [[ ! -f "$BAT_THEME_DIR/Catppuccin Mocha.tmTheme" ]]; then
    echo "Installing Catppuccin Mocha theme for bat..."
    mkdir -p "$BAT_THEME_DIR"
    curl -fsSL "https://raw.githubusercontent.com/catppuccin/bat/main/themes/Catppuccin%20Mocha.tmTheme" \
      -o "$BAT_THEME_DIR/Catppuccin Mocha.tmTheme"
    bat cache --build
  fi
fi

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
echo "--- 3. Installing Ghostty terminal (user-space AppImage) ---"
ARCH="$(uname -m)"
GHOSTTY_BIN="$HOME/.local/bin/ghostty"
if [[ -x "$GHOSTTY_BIN" ]]; then
  echo "Ghostty already installed at $GHOSTTY_BIN, skipping download..."
else
  GHOSTTY_URL="$(curl -fsSL "https://api.github.com/repos/pkgforge-dev/ghostty-appimage/releases/latest" \
    | jq -r --arg arch "$ARCH" '.assets[] | select(.name | endswith("-" + $arch + ".AppImage")) | .browser_download_url' \
    | head -n 1)"
  if [[ -n "$GHOSTTY_URL" && "$GHOSTTY_URL" != "null" ]]; then
    echo "Downloading $(basename "$GHOSTTY_URL")..."
    mkdir -p "$HOME/.local/bin"
    curl -fsSL "$GHOSTTY_URL" -o "$GHOSTTY_BIN"
    chmod +x "$GHOSTTY_BIN"

    # Extract desktop icon from AppImage if available
    (
      cd "$TMP_DIR"
      "$GHOSTTY_BIN" --appimage-extract "usr/share/icons/*" &>/dev/null || \
      "$GHOSTTY_BIN" --appimage-extract "*.png" &>/dev/null || true
      if [[ -d "$TMP_DIR/squashfs-root/usr/share/icons" ]]; then
        mkdir -p "$HOME/.local/share/icons"
        cp -rn "$TMP_DIR/squashfs-root/usr/share/icons/"* "$HOME/.local/share/icons/" 2>/dev/null || true
      fi
    )
    echo "Installed Ghostty to $GHOSTTY_BIN"
  else
    echo "Warning: Could not find Ghostty AppImage for ${ARCH}, skipping..." >&2
  fi
fi

if [[ -x "$GHOSTTY_BIN" ]]; then
  mkdir -p "$HOME/.local/share/applications"
  cat > "$HOME/.local/share/applications/com.mitchellh.ghostty.desktop" <<EOF
[Desktop Entry]
Version=1.0
Name=Ghostty
Type=Application
Comment=A terminal emulator
TryExec=$GHOSTTY_BIN
Exec=$GHOSTTY_BIN
Icon=com.mitchellh.ghostty
Categories=System;TerminalEmulator;
Keywords=terminal;tty;pty;
StartupNotify=true
StartupWMClass=com.mitchellh.ghostty
Terminal=false
EOF
  has update-desktop-database && update-desktop-database "$HOME/.local/share/applications" &>/dev/null || true
  if has kwriteconfig6; then
    kwriteconfig6 --file kdeglobals --group General --key TerminalApplication "$GHOSTTY_BIN"
    kwriteconfig6 --file kdeglobals --group General --key TerminalService "com.mitchellh.ghostty.desktop"
    echo "Set Ghostty as default KDE terminal."
  fi
fi

echo ""
echo "--- 4. Installing KDE Plasma 6 widgets & Dockyard (user-space, no sudo) ---"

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
    kpackagetool6 -t Plasma/Applet --upgrade "$filename" || echo "${plugin_id} already up to date."
  else
    echo "Installing ${plugin_id}..."
    kpackagetool6 -t Plasma/Applet --install "$filename"
  fi
}

if has kpackagetool6; then
  # Pure-QML Panel Colorizer widget (native KWin blur works out of the box for Frosted Bar).
  install_plasmoid_from_github "luisbocanegra/plasma-panel-colorizer" "luisbocanegra.panel.colorizer"

  # Pure-QML Plasma 6 workspace indicator (pill/dot or numbered mode).
  # Used instead of Kara v1.x, which requires compiling a C++ plugin against KDE dev headers.
  install_plasmoid_from_github "sakibreza229/kspatium" "org.sakibreza229.kspatium"

  # Pure-QML active app title & icon widget (left island).
  install_plasmoid_from_github "antroids/application-title-bar" "com.github.antroids.application-title-bar"

  # Pure-QML compact media toolbar widget (center bar, auto-hides when idle).
  install_plasmoid_from_github "ccatterina/plasmusic-toolbar" "plasmusic-toolbar"

  # Pure-QML HTML-styled clock widget (crisp two-tone date/time + native calendar popup).
  install_plasmoid_from_github "MarcinOrlowski/html-clock-plasmoid" "com.marcinorlowski.htmlclock"

  # Dockyard frosted-glass dock + glass Plasma theme + Dockyard color scheme/decorations + Tela icons.
  echo "Installing Dockyard (pure QML dock, glass Plasma theme, Tela icons)..."
  git clone --depth 1 https://github.com/aryansoni57/dockyard.git "$TMP_DIR/dockyard"
  chmod +x "$TMP_DIR/dockyard/"*.sh "$TMP_DIR/dockyard/theme/"*.sh 2>/dev/null || true

  if has kvantummanager; then
    bash "$TMP_DIR/dockyard/setup.sh" --yes --no-settings --tela --no-wallpaper --no-restart
  else
    echo "kvantummanager not found (default on Bazzite KDE); installing Dockyard without Kvantum..."

    # 1) Tela & Tela-dark icons
    if [[ ! -d "$HOME/.local/share/icons/Tela-dark" ]]; then
      echo "Installing Tela icon theme..."
      git clone --depth 1 https://github.com/vinceliuice/Tela-icon-theme "$TMP_DIR/tela"
      bash "$TMP_DIR/tela/install.sh" -d "$HOME/.local/share/icons" standard
    fi

    # 2) Dockyard plasmoid + glass Plasma desktop themes (and apply 'glass')
    bash "$TMP_DIR/dockyard/install-all.sh" --no-restart --apply-theme

    # 3) Tokyo Night color scheme, Tela-dark icons, crisp fonts & flat Breeze window decorations
    mkdir -p "$HOME/.local/share/color-schemes"
    ln -sfn "$DOTFILES_DIR/kde/color-schemes/TokyoNight.colors" "$HOME/.local/share/color-schemes/TokyoNight.colors"
    has plasma-apply-colorscheme && plasma-apply-colorscheme TokyoNight || true
    if [[ -x /usr/libexec/plasma-changeicons ]]; then
      /usr/libexec/plasma-changeicons Tela-dark || true
    elif has kwriteconfig6; then
      kwriteconfig6 --file kdeglobals --group Icons --key Theme Tela-dark
    fi
    if has kwriteconfig6; then
      QDBUS_BIN="$(command -v qdbus6 || command -v qdbus-qt6 || true)"
      kwriteconfig6 --file kdeglobals --group General --key font "Adwaita Sans,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
      kwriteconfig6 --file kdeglobals --group General --key fixed "JetBrainsMono Nerd Font,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
      kwriteconfig6 --file kdeglobals --group General --key smallestReadableFont "Adwaita Sans,8,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
      kwriteconfig6 --file kdeglobals --group General --key toolBarFont "Adwaita Sans,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
      kwriteconfig6 --file kdeglobals --group General --key menuFont "Adwaita Sans,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
      kwriteconfig6 --file kdeglobals --group WM --key activeFont "Adwaita Sans,10,-1,5,500,0,0,0,0,0,0,0,0,0,0,1"
      kwriteconfig6 --file kdeglobals --group General --key XftAntialias true
      kwriteconfig6 --file kdeglobals --group General --key XftHintStyle hintslight
      kwriteconfig6 --file kdeglobals --group General --key XftSubPixel rgb
      kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key library org.kde.breeze
      kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme Breeze
      kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key BorderSize None
      kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key BorderSizeAuto false
      kwriteconfig6 --file breezerc --group Common --key OutlineIntensity OutlineLow
      [[ -n "$QDBUS_BIN" ]] && "$QDBUS_BIN" org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
    fi
  fi
else
  echo "kpackagetool6 not found (not running KDE Plasma 6?), skipping KDE widgets."
fi

echo ""
echo "--- 5. Symlinking dotfiles & Panel Colorizer preset ---"
"$DOTFILES_DIR/symlink-dotfiles.sh"

echo ""
echo "=== Bazzite DX setup complete! ==="
echo ""
echo "Next steps:"
echo "1. Restart Plasma (or log out and back in) to pick up the new widgets and Dockyard theme:"
echo "   systemctl --user restart plasma-plasmashell"
echo ""
echo "2. Configure the Matte Tokyo Night Top Bar (Right-click desktop -> Enter Edit Mode -> Add Panel -> Empty Panel at Top):"
echo "   - Height: 30px, Floating: OFF (flush edge-to-edge)"
echo "   - Left:   Kspatium (dot/pill mode, #7aa2f7 active / #414868 inactive)"
echo "   - Center: Panel Spacer -> HTML Clock (JetBrainsMono Nerd Font, two-tone date · time) + Plasmusic Toolbar -> Panel Spacer"
echo "   - Right:  System Tray + Panel Colorizer (preset: 'Frosted Bar', enable monochrome tray icon replacer)"
echo ""
echo "3. Configure the Bottom Dock:"
echo "   - Add Dockyard to a centered 46px bottom panel (Fit content, Auto Hide) with Start + pinned apps only."
echo ""
echo "4. Optional:"
echo "   - Set fish as your shell: chsh -s /usr/bin/fish"
echo "   - Start tmux and press 'Ctrl-f + I' to install tmux plugins."
echo "   - Ghostty is installed at ~/.local/bin/ghostty and set as default KDE terminal."
