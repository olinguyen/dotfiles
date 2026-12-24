-- Keep only your personal keybinding overrides here. Add new bindings with
-- o.bind or replace defaults with o.rebind.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable only the preinstalled app/webapp bindings, set this in the same
-- place in ~/.config/hypr/hyprland.lua:
--   omarchy_preinstalled_bindings = false

-- Add a new binding. xdg-terminal-exec opens the default terminal.
-- o.bind("SUPER + SHIFT + R", "SSH", "xdg-terminal-exec -e ssh your-server")

-- Change an existing binding. o.rebind takes the same arguments as o.bind.
-- This example replaces the default file manager with Flea.
-- o.rebind("SUPER + SHIFT + F", "File manager", { launch = "flea" })

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Logitech MX Keys examples:
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, { panel = "omarchy.emojis" })

-- Quake terminal (` or Super + `) using default terminal (Ghostty), fullscreen, no animation.
hl.workspace_rule({
  workspace = "special:qterm",
  gaps_in = 0,
  gaps_out = 0,
  no_border = true,
  no_rounding = true,
})

hl.animation({ leaf = "specialWorkspace", enabled = false })
hl.animation({ leaf = "specialWorkspaceIn", enabled = false })
hl.animation({ leaf = "specialWorkspaceOut", enabled = false })

local function toggle_qterm()
  local mon = hl.get_active_monitor()
  local showing = not (mon and mon.active_special_workspace and mon.active_special_workspace.name == "special:qterm")
  local wins = hl.get_workspace_windows("special:qterm")
  local empty = not wins or #wins == 0
  hl.dispatch(hl.dsp.workspace.toggle_special("qterm"))
  if showing and empty then
    hl.exec_cmd("xdg-terminal-exec", { workspace = "special:qterm" })
  end
end

o.bind("code:49", "Toggle Quake terminal", toggle_qterm)
o.rebind("SUPER + code:49", "Toggle Quake terminal", toggle_qterm)
o.rebind("SUPER + SHIFT + code:49", "Move window to Quake terminal", hl.dsp.window.move({ workspace = "special:qterm" }))

-- Switch Chrome tabs with Alt + Shift + [ / ] (pass through to all other apps).
local function send_shortcut_once(mods, key)
  hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "down" }))
  hl.timer(function()
    hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "up" }))
  end, { timeout = 20, type = "oneshot" })
end

local function chrome_tab_shortcut(chrome_mods, chrome_key, fallback_key)
  return function()
    local window = hl.get_active_window()
    if window and (window.class or ""):lower() == "google-chrome" then
      send_shortcut_once(chrome_mods, chrome_key)
    else
      send_shortcut_once("ALT SHIFT", fallback_key)
    end
  end
end

o.bind("ALT + SHIFT + bracketleft", "Chrome previous tab", chrome_tab_shortcut("CTRL SHIFT", "Tab", "bracketleft"), { repeating = true })
o.bind("ALT + SHIFT + bracketright", "Chrome next tab", chrome_tab_shortcut("CTRL", "Tab", "bracketright"), { repeating = true })

