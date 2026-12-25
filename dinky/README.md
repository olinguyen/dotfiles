# Dinky (macOS, optional)

An alternative to AeroSpace, inspired by [Mikkel Malmberg's demo](https://www.youtube.com/watch?v=5sZ7oDjXGYY). Use Dinky for tiling, quick virtual workspaces and focus borders without changing macOS Mission Control settings or adding SketchyBar or Tuna.

## Workspace conventions

| Workspace | Intended use | Layout | Display |
| --- | --- | --- | --- |
| 1 | Code: editors, T3 Code, project windows | Dwindle at desk; accordion on laptop | Left (U2717D) |
| 2 | Browser, research, PR reviews | Accordion | Left |
| 3 | Agents: Kiro Crew, parallel editor windows | Two fixed columns; overflow accordion in last cell; accordion on laptop | Left |
| 4 | Comms: Slack, Discord, Messages, Telegram | Accordion | Right (U2719D) |
| 5 | Notes, reference docs (Obsidian) | Accordion | Right |
| 6 | Personal/media: Spotify, YouTube, personal browser | Accordion | Laptop when open, else right |
| backtick | Ghostty | Floating overlay | Every workspace |

Left is for what you are doing, right for what you glance at (Slack stays visible while coding), the laptop for ambient things.

| Setup | Left | Right | Laptop |
| --- | --- | --- | --- |
| Desk, lid closed | 1–3 | 4–6 | — |
| Desk + laptop open | 1–3 | 4–5 | 6 |
| Laptop only | — | — | 1–6 |

Each workspace lives on the first connected display in its list, keeping its number and windows when it moves; it returns when the display does. Each display shows one of its own workspaces; Ctrl Option Tab jumps between displays and Left Option Tab / Shift Tab steps within one. On a laptop alone all six live on the main display. Check actual names with `dinky list-displays`. If the preferred primary is missing, workspaces 1–3 use the macOS main display. The fixed grid on 3 reserves both cells even with one window; use workspace 1 for normal work. Workspaces 1, 3, 5 and 6 are deliberately manual so a browser or notes window can be moved there when needed.

New normal browser/chat windows are routed to 2/4; a new browser window opened elsewhere still moves to 2. Existing windows are not migrated by the rules. Editors, agents, Obsidian and Spotify are moved once with Left Option Shift + number (or Ctrl Option Shift + number to send silently), avoiding guesses about their bundle IDs and allowing project-specific windows. Use `dinky list-windows --all --format '%{app-name} | %{app-bundle-id}'` to discover additional rules.

### Ghostty on every workspace

Ghostty floats, is never routed, and is excluded from `[follow-app-activation]` so the backtick toggle in `ghostty/config` (`toggle_visibility`) does not pull focus to another workspace. Current Dinky uses virtual workspaces rather than native macOS Spaces (parking inactive windows at the bottom corner of their display), so verify how Ghostty's backtick hide/show interacts with workspace switches on your installed version.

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

Quit AeroSpace and any other tiler first (also stop JankyBorders if running). Open Dinky with `open -a dinky` and grant Accessibility. Keep login startup off until the trial is successful. Workspaces are Dinky's own rather than macOS Spaces, so nothing needs to be pre-created in Mission Control; `Ctrl+Left/Right` stay free for native macOS Spaces/fullscreen apps, and `Cmd+Tab` / Dock clicks follow apps to their workspace via `[follow-app-activation]` (excluding Ghostty). Keep the native menu bar visible.

## Shortcuts

Bindings mirror Omarchy's tiling shortcuts with `Super` mapped to **Left Option** (`[modifiers] alt = 'left'`), keeping **Right Option** free for typing macOS symbols/accents (`—`, `–`, `˜`, etc.), `Command` free for macOS and Ghostty (`Cmd+S` leader), `Option+Arrows` free for word navigation, `Ctrl+Arrows` free for Mission Control, and `Ctrl+Option+Arrows` free for Rectangle.

| Keys | Action |
| --- | --- |
| Option H/J/K/L | Focus left/down/up/right; horizontal focus can cross displays; vertical wraps |
| Option Shift H/J/K/L | Move within the layout |
| Option 1–6 | Switch to workspace 1–6 |
| Option Shift 1–6 | Send window to workspace 1–6 and follow (matches Omarchy `Super+Shift+1–6`) |
| Ctrl Option Shift 1–6 | Send window to workspace 1–6 silently (matches Omarchy `Super+Shift+Alt+1–6`) |
| Option Tab / Option Shift Tab | Next / previous workspace on focused display (matches Omarchy `Super+Tab` / `Super+Shift+Tab`) |
| Option B | Former workspace (`workspace-back-and-forth`) |
| Ctrl Option Tab / Shift Tab | Focus next / previous display (matches Omarchy `Ctrl+Alt+Tab`) |
| Ctrl Option Shift L / H | Send window to next / previous display and follow |
| Option G / Option Shift G | Toggle tiles/accordion in focused container / reset workspace tree (matches Omarchy `Super+G`) |
| Option / | Toggle horizontal/vertical split orientation |
| Option Shift / | Cycle workspace layout: dwindle → master → scrolling |
| Option T / F | Float or tile / fill workspace (matches Omarchy `Super+T` / `Super+F`) |
| Option - / = | Resize smart (-/+50) |
| Option Shift - / = | Resize height (-/+50) |
| Option Shift R | Reload config |
| Option Shift ; | Service mode: R reset, F float, B balance, S resize mode, H/J/K/L join-with, Esc exit |
| Resize mode | - / = shrink/grow, 0 balance, Enter/Esc exit |

To swap two windows, drag one onto the other; Dinky has no `swap` command, but Option Shift H/J/K/L swaps neighbours in the fixed, master and scrolling layouts. Drag edges to resize. For Rectangle, first float the window with Option T, then use Rectangle's `Ctrl+Option+Arrow` snaps. The configuration does not intercept Command shortcuts, Mission Control `Ctrl+Arrows`, or Ghostty's backtick toggle.

## Verify before making it a daily driver

- [ ] `dinky doctor --config ~/.config/dinky/dinky.toml` reports no config errors.
- [ ] Verify workspaces 1–6, `Option+Tab` / `Option+Shift+Tab`, `Option+B`, `Ctrl+Option+Tab`, and native `Ctrl+Arrows` Mission Control.
- [ ] Press backtick on workspaces 1, 3 and 5: verify Ghostty appears/hides cleanly, stays floating, and does not trigger a workspace switch.
- [ ] Open new browser and chat windows; check placement and move a window across displays with `Ctrl+Option+Shift+L/H`.
- [ ] Try 3+ windows on workspace 3 to see overflow; open the laptop lid and confirm 6 moves to it; test laptop accordion and desktop dwindle.
- [ ] Check focus borders, drag/resize, Right Option special characters (`—`, `–`), Rectangle floating (`Option+T` then `Ctrl+Option+Arrows`), and Ghostty backtick / `Cmd+S`.
- [ ] Dock, undock, sleep and wake; confirm workspace mappings and app focus recover.
- [ ] Disable and quit Dinky; verify windows restore and native app switching still works.

This draft was checked against upstream [configuration](https://dinky.rodeo/configuration/), [commands](https://dinky.rodeo/commands/) and JSON schema, not run on a Mac. Physical multi-monitor docking has limited upstream testing.

## Rollback

Run `dinky enable off` and quit from its menu; this restores managed windows where possible. Remove only the symlink installed above (`test -L ~/.config/dinky/dinky.toml && rm ~/.config/dinky/dinky.toml`) and restore your backup if you had one. Re-enable your previous window manager if desired. No Linux installer or shared symlink script is changed.

For coding agents: `dinky skill` prints the installed version's command guide. Start with the native menu bar; SketchyBar integration can be a separate experiment.
