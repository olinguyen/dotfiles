# AeroSpace (macOS)

An opt-in, Omarchy-inspired tiling setup. Keep the native menu bar, Dock,
Spotlight/Raycast and Rectangle; JankyBorders (focus border) is the only
optional extra. AeroSpace uses an i3-style layout, not Hyprland's dwindle
algorithm; `Option + /` cycles whole-workspace layouts including a grid.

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
    ln -s "$(pwd)/aerospace/aerospace.toml" "$cfg_dir/aerospace.toml" &&
    ln -s "$(pwd)/aerospace/grid.sh" "$cfg_dir/grid.sh" &&
    ln -s "$(pwd)/aerospace/cycle-layout.sh" "$cfg_dir/cycle-layout.sh"
fi
```

For a focus border, also install JankyBorders (AeroSpace starts it via
`after-startup-command`):

```sh
brew install FelixKratz/formulae/borders
```

Optional: a Ghostty scratchpad (disabled in aerospace.toml) needs aerospace-scratchpad:

```sh
brew install cristianoliveira/tap/aerospace-scratchpad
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
| Focus a window (crosses screens at the edge) | Option + H / J / K / L |
| Move a window (crosses screens at the edge) | Option + Shift + H / J / K / L |
| Switch workspace | Option + 1–8 |
| Move window to workspace (without following) | Option + Shift + 1–8 |
| Previous workspace | Option + Tab |
| Send window to the other screen | Option + Shift + Tab |
| Cycle workspace layout: columns → rows → grid → accordion (side by side, stacked) | Option + / |
| Grid: two rows (4 windows = quarters) / flatten back to columns | Option + G / Option + Shift + G |
| Toggle floating / tiling | Option + T |
| Fullscreen within the workspace | Option + F |
| Resize focused tile | Option + - / = |
| Ghostty show / hide (jumps to workspace 2, where Ghostty lives) | ` (set in ghostty/config) |
| Reload config | Option + Shift + R |
| Service mode (rare actions, see below) | Option + Shift + ; |
| Close window | Command + W (native, app-dependent) |
| Hide app | Command + H is disabled (hidden apps make workspaces look empty) |
| Open launcher | Command + Space (native / existing launcher) |
| Switch apps | Command + Tab (native) |

Workspaces are pinned to screens by name, so the number also picks the
screen: 1–3 on the main monitor, 4–6 on the second monitor, 7–8 on the laptop
screen when it is open (else the second monitor). Missing screens fall back to
the main one. Edit `workspace-to-monitor-force-assignment` for your monitors.

All bindings use Option, so Command shortcuts stay native: screenshots
(Command+Shift+3/4/5), line/document navigation and selection, tab switching,
Find, and Ghostty's Command+S leader. Option+Arrow word navigation is
unaffected. The cost is that Option+1–8, Option+Shift+1–8 and the other bound
Option keys no longer type special characters (e.g. Option+Shift+2 = €).
Review any custom Rectangle or application bindings during the trial.

### Service mode

Press Option + Shift + ; then a plain key. The menu bar shows `[S]` and the
focus border turns orange until you leave; most actions leave automatically.

| Key | Action |
| --- | --- |
| R | Reset the workspace to plain columns |
| F | Toggle floating / tiling |
| Backspace | Close all other windows on the workspace |
| Option + Shift + H / J / K / L | Join the focused window with its neighbor (custom layouts) |
| Esc | Leave (and reload the config) |

## Rectangle

Keep Rectangle installed. Its common Control+Option shortcuts are not mapped
here, but your actual Rectangle shortcuts may differ.

- For automatic tiling, use AeroSpace and avoid snapping tiled windows with
  Rectangle.
- For manual snapping, focus a window, toggle it to floating with
  Option+T, then use Rectangle. Toggle again to rejoin the tiling layout.
- If Rectangle's drag-to-snap fights with tiling, turn off its snapping setting
  and retain its keyboard shortcuts for floating windows.
- If needed, disable AeroSpace from its menu bar icon (or quit it) to return to
  regular Rectangle window management.

## Smoke test on macOS

- Open two normal windows and confirm tiling, focus, move and fullscreen.
- Move a window to another workspace and switch back and forth.
- Float a window, snap it with Rectangle, then re-tile it.
- Check Option+Arrow text navigation, Ghostty shortcuts, Cmd+F, Cmd+Tab and Cmd+Space.
- Test with an external display if applicable.
- Quit AeroSpace and confirm Rectangle still works.

To remove the trial config, quit AeroSpace and remove only the symlink created
above, then restore any prior config you backed up. No Rectangle preferences
or macOS system defaults are changed by these dotfiles.

References: [AeroSpace guide](https://nikitabobko.github.io/AeroSpace/guide),
[commands](https://nikitabobko.github.io/AeroSpace/commands),
[Omarchy hotkeys](https://omarchy.org/manual/hotkeys/).
