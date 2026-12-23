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
  btop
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
echo "--- 4. Installing KDE Plasma 6 widgets, Krohnkite & theme (user-space, no sudo) ---"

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
  # Unified Omarchy-style matte Tokyo Night top bar plasmoid (pure QML, from this repo).
  if kpackagetool6 -t Plasma/Applet --show "dev.olinguyen.omarchybar" &>/dev/null; then
    echo "Upgrading dev.olinguyen.omarchybar..."
    kpackagetool6 -t Plasma/Applet --upgrade "$DOTFILES_DIR/kde/plasmoids/dev.olinguyen.omarchybar" || true
  else
    echo "Installing dev.olinguyen.omarchybar..."
    kpackagetool6 -t Plasma/Applet --install "$DOTFILES_DIR/kde/plasmoids/dev.olinguyen.omarchybar"
  fi

  # Krohnkite KWin tiling script from Codeberg (pure user-space, 8px gaps + borderless tiled windows).
  KROHNKITE_URL="$(curl -fsSL "https://codeberg.org/api/v1/repos/anametologin/Krohnkite/releases?limit=1" \
    | jq -r '.[0].assets[] | select(.name == "krohnkite.kwinscript" or (.name | endswith(".kwinscript"))) | .browser_download_url' \
    | head -n 1)"
  if [[ -n "$KROHNKITE_URL" && "$KROHNKITE_URL" != "null" ]]; then
    KROHNKITE_FILE="$TMP_DIR/krohnkite.kwinscript"
    echo "Downloading $(basename "$KROHNKITE_URL") from codeberg.org/anametologin/Krohnkite..."
    curl -fsSL "$KROHNKITE_URL" -o "$KROHNKITE_FILE"
    if kpackagetool6 -t KWin/Script --show "krohnkite" &>/dev/null; then
      kpackagetool6 -t KWin/Script --upgrade "$KROHNKITE_FILE" || true
    else
      kpackagetool6 -t KWin/Script --install "$KROHNKITE_FILE"
    fi
  fi

  # Pure-QML Panel Colorizer widget (native KWin blur & hairline border for top bar and dock).
  install_plasmoid_from_github "luisbocanegra/plasma-panel-colorizer" "luisbocanegra.panel.colorizer"

  # Tela & Tela-dark icons
  if [[ ! -d "$HOME/.local/share/icons/Tela-dark" ]]; then
    echo "Installing Tela icon theme..."
    git clone --depth 1 https://github.com/vinceliuice/Tela-icon-theme "$TMP_DIR/tela"
    bash "$TMP_DIR/tela/install.sh" -d "$HOME/.local/share/icons" standard
  fi

  # Tokyo Night color scheme, matte breeze-dark Plasma style, Tela-dark icons, crisp fonts, Krohnkite & dark wallpaper
  mkdir -p "$HOME/.local/share/color-schemes"
  ln -sfn "$DOTFILES_DIR/kde/color-schemes/TokyoNight.colors" "$HOME/.local/share/color-schemes/TokyoNight.colors"
  has plasma-apply-desktoptheme && plasma-apply-desktoptheme breeze-dark || true
  has plasma-apply-colorscheme && plasma-apply-colorscheme TokyoNight || true
  if [[ -f /usr/share/wallpapers/Nexus/contents/images_dark/5120x2880.png ]] && has plasma-apply-wallpaperimage; then
    plasma-apply-wallpaperimage /usr/share/wallpapers/Nexus/contents/images_dark/5120x2880.png || true
  fi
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
    kwriteconfig6 --file kwinrc --group Plugins --key blurEnabled true
    kwriteconfig6 --file kwinrc --group Plugins --key krohnkiteEnabled true
    # Default to Binary Tree layout (closest match to Hyprland's dwindle layout)
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key binaryTreeLayoutEnabled true
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key binaryTreeLayoutOrder 1
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key tileLayoutOrder 2
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key monocleLayoutOrder 3
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key threeColumnLayoutOrder 4
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key spiralLayoutOrder 5
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key noTileBorder true
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key soleWindowNoBorders true
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key soleWindowNoGaps false
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key screenGapLeft 8
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key screenGapRight 8
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key screenGapTop 8
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key screenGapBottom 8
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key screenGapBetween 8
    kwriteconfig6 --file kwinrc --group Desktops --key Number 4
    kwriteconfig6 --file kwinrc --group Desktops --key Rows 1
    kwriteconfig6 --file kwinrc --group ModifierOnlyShortcuts --key Meta "org.kde.krunner,/App,,display"
    kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key library org.kde.breeze
    kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme Breeze
    kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key BorderSize None
    kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key BorderSizeAuto false
    kwriteconfig6 --file breezerc --group Common --key OutlineIntensity OutlineLow

    # Omarchy-matching global shortcuts (stop kglobalacceld briefly so it doesn't clobber edits)
    echo "Configuring Omarchy-matching KDE & Krohnkite shortcuts..."
    KGLOBALACCEL_WAS_ACTIVE=0
    if has systemctl && systemctl --user is-active --quiet plasma-kglobalaccel.service 2>/dev/null; then
      KGLOBALACCEL_WAS_ACTIVE=1
      systemctl --user stop plasma-kglobalaccel.service || true
    fi

    set_shortcut() {
      kwriteconfig6 --file kglobalshortcutsrc --group "$1" --key "$2" "$3"
    }
    set_service_shortcut() {
      kwriteconfig6 --file kglobalshortcutsrc --group services --group "$1" --key "$2" "$3"
    }

    # Unbind conflicting Plasma/KWin/Krohnkite defaults
    for i in 1 2 3 4 5 6 7 8 9 10; do
      default_key="Meta+$(( i % 10 ))"
      set_shortcut plasmashell "activate task manager entry $i" "none,${default_key},Activate Task Manager Entry $i"
    done
    set_shortcut plasmashell "next activity"     "none,Meta+A,Walk through activities"
    set_shortcut plasmashell "previous activity" "none,Meta+Shift+A,Walk through activities (Reverse)"
    set_shortcut kwin "Window Quick Tile Left"   "none,Meta+Left,Quick Tile Window to the Left"
    set_shortcut kwin "Window Quick Tile Right"  "none,Meta+Right,Quick Tile Window to the Right"
    set_shortcut kwin "Window Quick Tile Top"    "none,Meta+Up,Quick Tile Window to the Top"
    set_shortcut kwin "Window Quick Tile Bottom" "none,Meta+Down,Quick Tile Window to the Bottom"
    set_shortcut kwin "Overview"                 "none,Meta+W,Toggle Overview"
    set_shortcut kwin "Edit Tiles"               "none,Meta+T,Toggle Tiles Editor"
    set_shortcut kwin "KrohnkiteSetMaster"       "none,Meta+Return,Krohnkite: Set master"
    set_shortcut kwin "KrohnkiteFloatAll"        "none,Meta+Shift+F,Krohnkite: Toggle Float All"
    set_shortcut kwin "KrohnkiteTileLayout"      "none,Meta+T,Krohnkite: Select Layout - Tile"
    set_shortcut kwin "KrohnkiteMonocleLayout"   "none,Meta+M,Krohnkite: Select Layout - Monocle"
    set_shortcut kwin "KrohnkiteRotate"          "none,Meta+R,Krohnkite: Rotate"

    # Launcher, apps & session (matching Omarchy)
    set_service_shortcut "org.kde.krunner.desktop"      "_launch" $'Meta+Space\tAlt+F2,Alt+Space\tAlt+F2,KRunner'
    set_service_shortcut "com.mitchellh.ghostty.desktop" "_launch" "Meta+Return,none,Ghostty"
    set_service_shortcut "org.kde.dolphin.desktop"      "_launch" "Meta+Shift+F,Meta+E,Dolphin"
    set_shortcut ksmserver "Lock Session" $'Meta+Ctrl+L\tScreensaver,Meta+L\tScreensaver,Lock Session'
    set_shortcut ksmserver "Log Out"      "Meta+Escape,Ctrl+Alt+Del,Log Out"

    # Window lifecycle & tiling (matching Omarchy)
    set_shortcut kwin "Window Close"               $'Meta+W\tMeta+Q\tAlt+F4,Alt+F4,Close Window'
    set_shortcut kwin "Window Fullscreen"          "Meta+F,none,Make Window Fullscreen"
    set_shortcut kwin "Window Maximize"            "Meta+Alt+F,Meta+PgUp,Maximize Window"
    set_shortcut kwin "KrohnkiteToggleFloat"       "Meta+T,Meta+F,Krohnkite: Toggle Float"
    set_shortcut kwin "KrohnkiteRotatePart"        "Meta+J,Meta+Shift+R,Krohnkite: Rotate Part"
    set_shortcut kwin "Window Above Other Windows" "Meta+O,none,Keep Window Above Others"

    # Focus & swap windows with Meta(+Shift)+Arrows (matching Omarchy)
    set_shortcut kwin "KrohnkiteFocusLeft"  "Meta+Left,Meta+H,Krohnkite: Focus Left"
    set_shortcut kwin "KrohnkiteFocusRight" "Meta+Right,Meta+L,Krohnkite: Focus Right"
    set_shortcut kwin "KrohnkiteFocusUp"    "Meta+Up,Meta+K,Krohnkite: Focus Up"
    set_shortcut kwin "KrohnkiteFocusDown"  "Meta+Down,Meta+J,Krohnkite: Focus Down"
    set_shortcut kwin "KrohnkiteShiftLeft"  "Meta+Shift+Left,Meta+Shift+H,Krohnkite: Move Left"
    set_shortcut kwin "KrohnkiteShiftRight" "Meta+Shift+Right,Meta+Shift+L,Krohnkite: Move Right"
    set_shortcut kwin "KrohnkiteShiftUp"    "Meta+Shift+Up,Meta+Shift+K,Krohnkite: Move Up/Prev"
    set_shortcut kwin "KrohnkiteShiftDown"  "Meta+Shift+Down,Meta+Shift+J,Krohnkite: Move Down/Next"

    # Resize windows with Meta+- / Meta+= (and Meta+Shift+- / Meta+Shift+=)
    set_shortcut kwin "KrohnkiteShrinkWidth"  $'Meta+-\tMeta+Ctrl+Left,Meta+Ctrl+H,Krohnkite: Shrink Width'
    set_shortcut kwin "KrohnkitegrowWidth"    $'Meta+=\tMeta+Ctrl+Right,Meta+Ctrl+L,Krohnkite: Grow Width'
    set_shortcut kwin "KrohnkiteShrinkHeight" $'Meta+_\tMeta+Ctrl+Up,Meta+Ctrl+K,Krohnkite: Shrink Height'
    set_shortcut kwin "KrohnkiteGrowHeight"   $'Meta++\tMeta+Ctrl+Down,Meta+Ctrl+J,Krohnkite: Grow Height'

    # Workspaces: Meta+1..9 switch, Meta+Shift+1..9 move window, Meta(+Shift)+Tab cycle
    SHIFTED_NUMS=("" "!" "@" "#" "$" "%" "^" "&" "*" "(")
    for i in 1 2 3 4 5 6 7 8 9; do
      set_shortcut kwin "Switch to Desktop $i" "Meta+${i},Ctrl+F${i},Switch to Desktop $i"
      set_shortcut kwin "Window to Desktop $i" "Meta+${SHIFTED_NUMS[$i]}"$'\t'"Meta+Shift+${i},none,Window to Desktop $i"
    done
    set_shortcut kwin "Switch One Desktop to the Right" "Meta+Tab,Meta+Ctrl+Right,Switch One Desktop to the Right"
    set_shortcut kwin "Switch One Desktop to the Left"  $'Meta+Shift+Backtab\tMeta+Shift+Tab,Meta+Ctrl+Left,Switch One Desktop to the Left'

    if (( KGLOBALACCEL_WAS_ACTIVE )); then
      systemctl --user start plasma-kglobalaccel.service || true
    fi

    [[ -n "$QDBUS_BIN" ]] && "$QDBUS_BIN" org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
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
echo "1. Log out and back in (recommended) so KWin, Krohnkite, and all global shortcuts reload cleanly."
echo "   (For widget-only updates: systemctl --user restart plasma-plasmashell)"
echo ""
echo "2. Configure the Omarchy-Style Top Bar (Right-click desktop -> Enter Edit Mode -> Add Panel -> Empty Panel at Top):"
echo "   - Height: 30px, Floating: OFF (flush edge-to-edge)"
echo "   - Add 'Omarchy Bar' (dev.olinguyen.omarchybar) + 'Panel Colorizer' (hidden, preset: 'Frosted Bar')"
echo ""
echo "3. Configure the Bottom Dock (Add Panel -> Empty Panel at Bottom):"
echo "   - Height: 48px, Floating: ON, Length: Fit content, Visibility: Dodge Windows"
echo "   - Add 'Icons-Only Task Manager' + 'Panel Colorizer' (hidden, preset: 'Tokyo Night Dock')"
echo ""
echo "4. Optional:"
echo "   - Set fish as your shell: ensure \$(command -v fish) is in /etc/shells, then run:"
echo "     sudo usermod -s \"\$(command -v fish)\" \"\$USER\""
echo "   - Start tmux and press 'Ctrl-f + I' to install tmux plugins."
echo "   - Ghostty is installed at ~/.local/bin/ghostty and set as default KDE terminal."
