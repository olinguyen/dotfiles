# Dinky (macOS, optional)

An alternative to AeroSpace, inspired by [Mikkel Malmberg's demo](https://www.youtube.com/watch?v=5sZ7oDjXGYY). Keep native macOS Spaces, Mission Control, trackpad gestures and menu bar; use Dinky for tiling, quick workspace switching and focus borders. No SketchyBar or Tuna dependency.

## Workspace conventions

| Space | Intended use | Layout | Display |
| --- | --- | --- | --- |
| 1 | Ghostty, coding agents, editors, project terminals | Dwindle at desk; accordion on laptop | Primary |
| 2 | Browser, research, PR reviews | Accordion | Primary |
| 3 | Slack, Discord, Messages, Telegram | Accordion | Primary |
| 4 | Miscellaneous or parallel agent experiments | Two fixed columns; overflow accordion in last cell; accordion on laptop | Primary |
| 5 | Notes, reference docs, music/YouTube | Accordion | Secondary |

Spaces 1–4 prefer U2717D; 5 prefers U2719D (then secondary/main). On a laptop alone all five live on the main display. On a three-display desk the extra display has no numbered Dinky workspace; use it as an ordinary macOS desktop, or customize the mapping. Check actual names with `dinky list-displays`. If the preferred primary is missing, spaces 1–4 use the macOS main display. The fixed grid reserves both cells even with one window; use space 1 for normal work. Space 5 is deliberately manual so a browser or notes window can be moved there when needed.

New normal Ghostty/browser/chat windows are routed to 1/2/3 respectively unless that app already has a visible window on the focused workspace. Existing windows are not migrated by the rules. Editors, Codex and other agent apps can be moved to 1 or 4 manually, avoiding guesses about their bundle IDs and allowing project-specific windows. Use `dinky list-windows --all --format '%{app-name} | %{app-bundle-id}'` to discover additional rules. On macOS 27.3+ upstream documents restrictions on moving windows across Spaces, including rules; check the installed version before relying on routing.

## Install / try

From the repository root on macOS:

```sh
brew install --cask mikker/tap/dinky
mkdir -p "$HOME/.config/dinky"
# Back up any existing file or symlink before installing; do not overwrite it.
cfg="$HOME/.config/dinky/dinky.toml"
if [ -e "$cfg" ] || [ -L "$cfg" ]; then
  mv -i "$cfg" "$cfg.backup.$(date +%Y%m%d-%H%M%S)" || exit 1
fi
ln -s "$PWD/dinky/dinky.toml" "$cfg"
dinky doctor --config "$cfg"
```

Quit AeroSpace and any other tiler first (also stop JankyBorders if running). Open Dinky with `open -a dinky` and grant Accessibility. Keep login startup off until the trial is successful. In Desktop & Dock > Mission Control, use Displays have separate Spaces, turn off automatic rearrangement based on most recent use, and leave the native application Space switching preference on (decline Dinky's offer to turn it off). The config disables Dinky's optional accelerated app activation, but its own workspace shortcuts remain available. Keep the native menu bar visible.

On macOS 26, create enough desktops in Mission Control: four on the primary and one on the secondary, or five on a single display. Earlier macOS versions also require manual setup according to upstream's desktop-management limits; macOS 27+ can manage them automatically. Run `dinky doctor` for missing desktops and settings. Avoid changing Space order while testing.

## Shortcuts

| Keys | Action |
| --- | --- |
| Option H/J/K/L | Focus left/down/up/right; horizontal focus can cross displays; vertical wraps |
| Option Shift H/J/K/L | Move within the layout |
| Ctrl Left/Right | Previous/next workspace on focused display (no wrap) |
| Option 1–5 / Option Shift 1–5 | Switch / send window without following |
| Option Tab | Previous workspace |
| Option N | Focus next display |
| Option Shift Tab or N | Send to next display and follow (no workspace number to memorize) |
| Option / | Toggle tiles/accordion in focused container |
| Option T / F | Float or tile / fill workspace |
| Option - / = | Resize |
| Option Shift G / R | Reset workspace tree / reload |
| Option Shift ; | Service mode: R reset, F float, B balance, S resize mode, Option Shift H/J/K/L join, Esc exit |
| Resize mode | - / = shrink/grow, 0 balance, Enter/Esc exit |

Drag tiled windows to swap them, drag edges to resize, or use Mission Control to navigate. For Rectangle, first float the window with Option T. The configuration does not intercept Command shortcuts or change Ghostty's global backtick visibility toggle; verify the latter with native Spaces and adjust if needed. Unlike the AeroSpace draft, Ghostty is tiled in space 1, not floated in space 2.

## Verify before making it a daily driver

- [ ] `dinky doctor --config ~/.config/dinky/dinky.toml` reports no config errors.
- [ ] Create required Spaces; verify 1–5, native Mission Control and Ctrl arrows.
- [ ] Open new Ghostty, browser and chat windows; check placement and move a window to the reference display.
- [ ] Try 3+ windows on space 4 to see overflow; test laptop accordion and desktop dwindle.
- [ ] Check focus borders, drag/resize, Rectangle floating and Ghostty backtick / Cmd-S.
- [ ] Dock, undock, sleep and wake; confirm workspace mappings and app focus recover.
- [ ] Disable and quit Dinky; verify windows restore and native app switching still works.

This draft was checked against upstream [configuration](https://dinky.rodeo/configuration/) and [commands](https://dinky.rodeo/commands/), not run on a Mac. Dinky uses private APIs; macOS updates may break Space moves or switching. Physical multi-monitor docking has limited upstream testing.

## Rollback

Run `dinky enable off` and quit from its menu; this restores managed windows where possible. Remove only the symlink installed above (`test -L ~/.config/dinky/dinky.toml && rm ~/.config/dinky/dinky.toml`) and restore your backup if you had one. Re-enable your previous window manager if desired. If you accepted Dinky's first-run offer to change application Space switching, restore it in Desktop & Dock > Mission Control. No Linux installer or shared symlink script is changed.

For coding agents: `dinky skill` prints the installed version's command guide. Start with the native menu bar; SketchyBar integration can be a separate experiment.
