# Dinky (macOS, optional)

An alternative to AeroSpace, inspired by [Mikkel Malmberg's demo](https://www.youtube.com/watch?v=5sZ7oDjXGYY). Keep native macOS Spaces, Mission Control, trackpad gestures and menu bar; use Dinky for tiling, quick workspace switching and focus borders. No SketchyBar or Tuna dependency.

## Workspace conventions

| Space | Intended use | Layout | Display |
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

Each workspace lives on the first connected display in its list, keeping its number and windows when it moves; it returns when the display does. Each display shows one of its own workspaces; Option N jumps between displays and Ctrl Left/Right steps within one. On a laptop alone all six live on the main display. Check actual names with `dinky list-displays`. If the preferred primary is missing, spaces 1–3 use the macOS main display. The fixed grid on 3 reserves both cells even with one window; use space 1 for normal work. Spaces 1, 3, 5 and 6 are deliberately manual so a browser or notes window can be moved there when needed.

New normal browser/chat windows are routed to 2/4; a new browser window opened elsewhere still moves to 2. Existing windows are not migrated by the rules. Editors, agents, Obsidian and Spotify are moved once with Option Shift + number, avoiding guesses about their bundle IDs and allowing project-specific windows. Use `dinky list-windows --all --format '%{app-name} | %{app-bundle-id}'` to discover additional rules. On macOS 27.3+ upstream documents restrictions on moving windows across Spaces, including rules; check the installed version before relying on routing.

### Ghostty on every workspace

Ghostty floats and is never routed. Right-click Ghostty in the Dock > Options > Assign To: **All Desktops**. The existing backtick toggle in `ghostty/config` (`toggle_visibility`) then hides/shows it over whichever workspace is current, with no Space switch. AeroSpace cannot do this (no sticky windows); native Spaces can. Upstream does not document how Dinky treats all-desktops windows, so verify this first.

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

On macOS 26, create enough desktops in Mission Control: three on each Dell with the lid closed; three left, two right and one on the laptop with it open; six on the laptop alone. They persist across restarts; you only add more when a new display or a laptop-only session is short (`dinky doctor` says how many). Earlier macOS versions also require manual setup according to upstream's desktop-management limits; macOS 27+ can manage them automatically. Run `dinky doctor` for missing desktops and settings. Avoid changing Space order while testing.

## Shortcuts

| Keys | Action |
| --- | --- |
| Option H/J/K/L | Focus left/down/up/right; horizontal focus can cross displays; vertical wraps |
| Option Shift H/J/K/L | Move within the layout |
| Ctrl Left/Right | Previous/next workspace on focused display (no wrap) |
| Option 1–6 / Option Shift 1–6 | Switch / send window without following |
| Option Tab | Previous workspace |
| Option N | Focus next display |
| Option Shift Tab | Send to next display and follow (no workspace number to memorize) |
| Option / | Toggle tiles/accordion in focused container |
| Option Shift / | Cycle workspace layout: dwindle → master → scrolling |
| Option T / F | Float or tile / fill workspace |
| Option - / = | Resize |
| Option Shift G / R | Reset workspace tree / reload |
| Option Shift ; | Service mode: R reset, F float, B balance, S resize mode, Option Shift H/J/K/L join, Esc exit |
| Resize mode | - / = shrink/grow, 0 balance, Enter/Esc exit |

To swap two windows, drag one onto the other; Dinky has no `swap` command, but Option Shift H/J/K/L swaps neighbours in the fixed, master and scrolling layouts. Drag edges to resize, or use Mission Control to navigate. For Rectangle, first float the window with Option T. The configuration does not intercept Command shortcuts or change Ghostty's backtick toggle.

Option chords take over the characters they type (e.g. Option N types ˜). To keep right Option for typing, add `[modifiers]` with `alt = 'left'`.

## Verify before making it a daily driver

- [ ] `dinky doctor --config ~/.config/dinky/dinky.toml` reports no config errors.
- [ ] Create required Spaces; verify 1–6, native Mission Control and Ctrl arrows.
- [ ] With Ghostty assigned to All Desktops, press backtick on workspaces 1, 3 and 5: it appears over each without a Space switch, floats, and Dinky does not move it.
- [ ] Open new browser and chat windows; check placement and move a window to the reference display.
- [ ] Try 3+ windows on space 3 to see overflow; open the laptop lid and confirm 6 moves to it; test laptop accordion and desktop dwindle.
- [ ] Check focus borders, drag/resize, Rectangle floating and Ghostty backtick / Cmd-S.
- [ ] Dock, undock, sleep and wake; confirm workspace mappings and app focus recover.
- [ ] Disable and quit Dinky; verify windows restore and native app switching still works.

This draft was checked against upstream [configuration](https://dinky.rodeo/configuration/) and [commands](https://dinky.rodeo/commands/), not run on a Mac. Dinky uses private APIs; macOS updates may break Space moves or switching. Physical multi-monitor docking has limited upstream testing.

## Rollback

Run `dinky enable off` and quit from its menu; this restores managed windows where possible. Remove only the symlink installed above (`test -L ~/.config/dinky/dinky.toml && rm ~/.config/dinky/dinky.toml`) and restore your backup if you had one. Re-enable your previous window manager if desired. If you accepted Dinky's first-run offer to change application Space switching, restore it in Desktop & Dock > Mission Control. No Linux installer or shared symlink script is changed.

For coding agents: `dinky skill` prints the installed version's command guide. Start with the native menu bar; SketchyBar integration can be a separate experiment.
