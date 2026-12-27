# Dinky (macOS, optional)

An alternative to AeroSpace, inspired by [Mikkel Malmberg's demo](https://www.youtube.com/watch?v=5sZ7oDjXGYY). Use Dinky for Hyprland-style tiling, fast workspace switching and focus borders without SketchyBar, Tuna or JankyBorders.

## Which Dinky you get

| Version | Workspaces | macOS | Mission Control setup |
| --- | --- | --- | --- |
| 0.34 (current Homebrew release) | Native macOS Spaces | 15+ | Create one desktop per workspace on each display |
| Next release (on `main`, unreleased) | Dinky's own; hidden windows are parked in a corner of the display | 15+; required on 27.3+ | None |

The [online docs](https://dinky.rodeo/) already describe the unreleased model. For 0.34 behaviour, read the [v0.34 docs](https://github.com/mikker/Dinky/tree/v0.34/docs). Dinky updates itself, so it switches to the new model when that release ships. `dinky.toml` validates against both schemas.

## Workspace conventions

| Workspace | Intended use | Layout | Display at the desk |
| --- | --- | --- | --- |
| 1 | Code: editors, T3 Code, project windows | Dwindle | Left (U2717D) |
| 2 | Agents: Kiro Crew, parallel editor windows | Two fixed columns; overflow stacks in the last cell | Left |
| 3 | Browser, research, PR reviews | 2×2 grid; a fifth window stacks in the last cell | Right (U2719D) |
| 4 | Comms: Slack, Discord, Messages, Telegram | Dwindle | Right |
| 5 | Notes and media: Obsidian, Spotify | Dwindle | Laptop when open, else right |
| backtick | Ghostty | Floating | See below |

Dwindle is Hyprland's default: each new window splits the focused tile along its longer side. Fixed grids reserve their cells even when empty. Overflow stacks rather than adding columns because browsers cannot shrink below about 500 pt wide, and squeezed windows overlap.

Numbers run left to right across the displays. Code and browser are on different displays so both stay visible at the desk. A workspace keeps its number and purpose in every setup; `Option+number` goes to it on whichever display it is.

| Setup | Left / main | Right | Laptop |
| --- | --- | --- | --- |
| Two monitors, lid closed | 1, 2 | 3, 4, 5 | — |
| Two monitors + laptop | 1, 2 | 3, 4 | 5 |
| One monitor + laptop | 1, 2, 3 | — | 4, 5 |
| Laptop only | — | — | 1–5 |

Set the external monitor as the main display in macOS. Each workspace lives on the first connected display in its list and returns when that display does. Mission Control's desktop numbers are not workspace numbers; go by the menu bar. If they drift out of order, quit and reopen Dinky, which numbers desktops from the left on each display (it gathers hidden windows, so move those back). Extra macOS desktops are ignored; keep at least 5 for when the laptop is on its own.

A new browser window stays put if that browser is already on the focused workspace; otherwise it opens on 3 and takes you there. New chat windows are routed to 4. Existing windows are not migrated. Move editors, agents, Obsidian and Spotify once with Left Option Shift + number (or Ctrl Option Shift + number to send silently). Use `dinky list-windows --all --format '%{app-name} | %{app-bundle-id}'` to find bundle IDs for new rules.

### Ghostty

Backtick is bound in Dinky to `ghostty-toggle.sh`: it hides Ghostty when it is frontmost, and otherwise shows it and moves its window to the workspace you are looking at, empty ones included. Ghostty's own `global:grave_accent=toggle_visibility` keybind is commented out in `ghostty/config`, since both would react to the same key; re-enable it if you stop using Dinky. macOS's "Assign To: All Desktops" does not work under Dinky. A `focus-changed` hook (`ghostty-follow.sh`) also brings Ghostty along when you reach it with Cmd-Tab. Ghostty floats, is never routed, and is excluded from `[follow-app-activation]`. With the `ghostty-vis` helper built (see install), hiding takes about 50 ms and showing about 100–150 ms; without it the script falls back to `osascript`, and the first hide asks to let dinky control System Events.

## Install / try (0.34, native Spaces)

Quit AeroSpace and any other tiler first, and stop JankyBorders if running. From the repository root:

```sh
./dinky/install.sh
```

It is safe to re-run. It:

- installs Dinky with Homebrew if missing (`brew tap mikker/tap`, `brew trust --cask mikker/tap/dinky`, `brew install --cask mikker/tap/dinky`);
- links `dinky.toml` and the scripts into `~/.config/dinky`, moving anything else already there to a timestamped backup;
- builds the `ghostty-vis` helper with `swiftc` (Xcode Command Line Tools), about 100 ms faster than the `osascript` fallback;
- turns off "When switching to an application, switch to a Space with open windows" and "Automatically rearrange Spaces based on most recent use", then restarts the Dock.

Then, by hand:

1. Open Mission Control (`Ctrl+↑`) and click **+** at the top right until each display has one desktop per workspace it shows: 5 on the laptop alone; at the desk with the lid closed, 2 on the U2717D and 3 on the U2719D. Run `dinky doctor` once in each new setup; it names any display that is short. Keep "Displays have separate Spaces" on.
2. Run `open -a dinky` and grant Accessibility. `start-at-login = true` registers Dinky as a login item.
3. In Ghostty, reload the config (`Cmd+S`, `R`) so its own backtick keybind is released.
4. Run `dinky doctor`. It should report 0 errors; the warning about automatic desktop creation on macOS before 27 is expected. When docked, check display names with `dinky list-displays`.

The links point into this checkout, so keep it on a branch that has `dinky/`. `Cmd+Tab` and Dock clicks follow apps to their workspace via `[follow-app-activation]` (except Ghostty).

## Shortcuts

Bindings mirror Omarchy's tiling shortcuts with `Super` mapped to **Left Option** (`[modifiers] alt = 'left'`). **Right Option** still types macOS symbols and accents (`—`, `–`, `˜`). Command shortcuts, `Option+Arrows` word navigation, `Ctrl+Arrows` Mission Control, `Ctrl+Option+Arrows` Rectangle snaps and Ghostty's `Cmd+S` leader are not intercepted.

| Keys | Action |
| --- | --- |
| Option H/J/K/L | Focus left/down/up/right; horizontal focus can cross displays; vertical wraps |
| Option Shift H/J/K/L | Move within the layout; H/L carry on to the next display at the edge (`move-or-cross.sh`) |
| Option 1–5 | Switch to workspace 1–5 |
| Option Shift 1–5 | Send window to workspace 1–5 and follow (Omarchy `Super+Shift+1–5`) |
| Ctrl Option Shift 1–5 | Send window to workspace 1–5 silently (Omarchy `Super+Shift+Alt+1–5`) |
| Option Tab / Option Shift Tab | Next / previous workspace on the focused display; does not wrap |
| Option B | Previous workspace (`workspace-back-and-forth`) |
| Ctrl Option Tab / Shift Tab | Focus next / previous display (Omarchy `Ctrl+Alt+Tab`) |
| Ctrl Option Shift L / H | Send window to next / previous display and follow |
| Option G / Option Shift G | Toggle tiles/accordion in focused container / reset the workspace to its configured layout |
| Option / | Toggle horizontal/vertical split orientation |
| Option Shift / | Cycle workspace layout: configured → master → scrolling; the choice holds until pressed again |
| Option T / F | Float or tile / fill workspace (Omarchy `Super+T` / `Super+F`) |
| Option - / = | Resize smart (-/+50) |
| Option Shift - / = | Resize height (-/+50) |
| Backtick | Show Ghostty on the current workspace / hide it |
| Option Shift R | Reload config |
| Option Shift ; | Service mode: R reset, F float, B balance, S resize mode, H/J/K/L join-with, Esc exit |
| Resize mode | - / = shrink/grow, 0 balance, Enter/Esc exit |

To swap two windows, drag one onto the other, or use Option Shift H/J/K/L in the fixed, master and scrolling layouts; in master, `swap-with-master` is also available. Drag edges to resize. For Rectangle, float the window with Option T first, then snap with `Ctrl+Option+Arrows`.

## Troubleshooting

- **Shortcuts type characters (Option+2 types `™`).** Another app holds Secure Input, which blocks Dinky's key listener. Browsers turn it on while a password field is focused and sometimes leave it on. Find the app with `ioreg -l -w 0 | grep -o '"kCGSSessionSecureInputPID"=[0-9]*'` and `ps -p <pid>`, then leave the password field or quit that app.
- **Windows overlap.** A layout is packing windows below their minimum width (browsers stop at about 500 pt). Use fewer columns, `Option+G` for an accordion, or `Option+Shift+G` to reset.
- **A workspace stays in master or scrolling.** `Option+Shift+/` choices persist; keep cycling to get back to the configured layout.

## Verify before making it a daily driver

- [ ] `dinky doctor --config ~/.config/dinky/dinky.toml` reports 0 errors.
- [ ] Verify workspaces 1–5, `Option+Tab` / `Option+Shift+Tab`, `Option+B`, `Ctrl+Option+Tab`, and native `Ctrl+Arrows` Mission Control.
- [ ] Press backtick on workspaces 1, 3 and 5: verify Ghostty appears on the current workspace, hides cleanly, stays floating, and does not trigger a workspace switch.
- [ ] Open new browser and chat windows; check placement and move a window across displays with `Ctrl+Option+Shift+L/H`.
- [ ] Open 5 browser windows on workspace 3 and 3+ windows on workspace 2 to see overflow; open the laptop lid and confirm 5 moves to it.
- [ ] Check focus borders, drag/resize, Right Option special characters (`—`, `–`), Rectangle floating (`Option+T` then `Ctrl+Option+Arrows`), and Ghostty `Cmd+S`.
- [ ] Dock, undock, sleep and wake; confirm workspace mappings and app focus recover.
- [ ] Disable and quit Dinky; verify windows restore and native app switching still works.

Tried with Dinky 0.34 on macOS 26.7.5, on the laptop alone and on two monitors with the lid closed. The setups with the laptop open next to monitors are untested.

## Rollback

Run `dinky enable off` and quit from its menu; this brings managed windows back. Remove only the symlinks installed above (`for f in dinky.toml ghostty-follow.sh ghostty-toggle.sh move-or-cross.sh; do test -L ~/.config/dinky/$f && rm ~/.config/dinky/$f; done; rm -f ~/.config/dinky/ghostty-vis`) and restore your backup if you had one. Set `start-at-login = false` or remove dinky from Login Items, and uncomment the backtick keybind in `ghostty/config`. Restore the Mission Control settings:

```sh
defaults write com.apple.dock workspaces-auto-swoosh -bool true
defaults write com.apple.dock mru-spaces -bool true
killall Dock
```

Re-enable your previous window manager if desired. No Linux installer or shared symlink script is changed.

For coding agents: `dinky skill` prints the installed version's command guide.
