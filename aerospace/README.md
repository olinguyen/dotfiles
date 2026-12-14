# AeroSpace (macOS)

An opt-in, Omarchy-inspired tiling setup. Keep the native menu bar, Dock,
Spotlight/Raycast and Rectangle; no additional desktop utilities are required.
AeroSpace uses an i3-style layout, not Hyprland's dwindle algorithm.

## Try it

Install the current AeroSpace release with Homebrew:

```sh
brew install --cask nikitabobko/tap/aerospace
```

From the dotfiles repository root, run the following in Bash. First check for
existing configs in both supported locations; if either exists, back it up
and move it out of the way before linking. AeroSpace rejects ambiguous configs.

```bash
cfg_dir="${XDG_CONFIG_HOME:-$HOME/.config}/aerospace"
if [ -e "$HOME/.aerospace.toml" ] || [ -L "$HOME/.aerospace.toml" ] ||
   [ -e "$cfg_dir/aerospace.toml" ] || [ -L "$cfg_dir/aerospace.toml" ]; then
  echo "Existing AeroSpace config found; inspect and back it up first."
else
  mkdir -p "$cfg_dir" &&
    ln -s "$(pwd)/aerospace/aerospace.toml" "$cfg_dir/aerospace.toml"
fi
```

Launch AeroSpace manually and grant Accessibility permission in System Settings
when prompted. With the app running, validate and reload:

```sh
aerospace reload-config --dry-run --no-gui
aerospace reload-config
```

The general symlink script deliberately does not activate this experimental
configuration. Login startup and automatic reload are off while testing.

## Shortcuts

| Action | macOS |
| --- | --- |
| Focus a window | Option + Arrow |
| Move a window | Option + Shift + Arrow |
| Switch workspace | Option + 1–9 / 0 (10) |
| Move window to workspace (without following) | Option + Shift + 1–9 / 0 |
| Fullscreen within the workspace | Option + F |
| Toggle floating / tiling | Option + Shift + Space |
| Change split orientation | Option + / |
| Resize focused tile | Option + - / = |
| Reload config | Option + Shift + R |
| Close window | Command + W (native, app-dependent) |
| Open launcher | Command + Space (native / existing launcher) |
| Switch apps | Command + Tab (native) |

Option substitutes for Omarchy's Super key. Global Option+Arrow and
Option+Shift+Arrow will replace macOS word navigation/selection; other Option
bindings can intercept special-character input. If that is disruptive, consider
using a different modifier combination after checking Rectangle and app shortcuts.
Ghostty's Command+S leader is left unchanged.

## Rectangle

Keep Rectangle installed. Its common Control+Option shortcuts are not mapped
here, but your actual Rectangle shortcuts may differ.

- For automatic tiling, use AeroSpace and avoid snapping tiled windows with
  Rectangle.
- For manual snapping, focus a window, toggle it to floating with
  Option+Shift+Space, then use Rectangle. Toggle again to rejoin the tiling layout.
- If Rectangle's drag-to-snap fights with tiling, turn off its snapping setting
  and retain its keyboard shortcuts for floating windows.
- If needed, disable AeroSpace from its menu bar icon (or quit it) to return to
  regular Rectangle window management.

## Smoke test on macOS

- Open two normal windows and confirm tiling, focus, move and fullscreen.
- Move a window to another workspace and switch back and forth.
- Float a window, snap it with Rectangle, then re-tile it.
- Check native text editing, Ghostty shortcuts, Cmd+Tab and Cmd+Space.
- Test with an external display if applicable.
- Quit AeroSpace and confirm Rectangle still works.

To remove the trial config, quit AeroSpace and remove only the symlink created
above, then restore any prior config you backed up. No Rectangle preferences
or macOS system defaults are changed by these dotfiles.

References: [AeroSpace guide](https://nikitabobko.github.io/AeroSpace/guide),
[commands](https://nikitabobko.github.io/AeroSpace/commands),
[Omarchy hotkeys](https://omarchy.org/manual/hotkeys/).
