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

-- Window placement helpers: stateful float/tile toggle and single-window half-screen snapping.
local floating_geometry = {}

local function get_work_area(window)
  local mon = (window and window.monitor) or hl.get_active_monitor()
  if not mon then
    return nil
  end

  local scale = mon.scale or 1
  local logical_w = math.floor((mon.width or 1920) / scale)
  local logical_h = math.floor((mon.height or 1080) / scale)
  local res = mon.reserved or {}
  local gaps_out = hl.get_config("general:gaps_out") or {}
  local gaps_in = hl.get_config("general:gaps_in") or {}
  local border = hl.get_config("general:border_size") or 2

  local res_l, res_t, res_r, res_b = res.left or 0, res.top or 0, res.right or 0, res.bottom or 0
  local go_l, go_t, go_r, go_b = gaps_out.left or 10, gaps_out.top or 10, gaps_out.right or 10, gaps_out.bottom or 10
  local gi = gaps_in.left or 5

  local titlebar = 0
  if
    hl.get_config("plugin:hyprbars:enabled")
    and window
    and o.has_tag
    and o.has_tag(window, "omarchy-titlebar")
    and not o.has_tag(window, "chromium-based-browser")
  then
    titlebar = hl.get_config("plugin:hyprbars:bar_height") or 0
  end

  local x = (mon.x or 0) + res_l + go_l + border
  local y = (mon.y or 0) + res_t + go_t + border + titlebar
  local w = logical_w - res_l - res_r - go_l - go_r - (2 * border)
  local h = logical_h - res_t - res_b - go_t - go_b - (2 * border) - titlebar

  return {
    x = math.floor(x),
    y = math.floor(y),
    w = math.floor(w),
    h = math.floor(h),
    center_gap = (2 * gi) + (2 * border),
  }
end

local function snap_window_half(side)
  return function()
    local win = hl.get_active_window()
    if not win then
      return
    end

    local area = get_work_area(win)
    if not area then
      return
    end

    if (win.fullscreen or 0) ~= 0 then
      hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0 }))
    end

    if not win.floating then
      hl.dispatch(hl.dsp.window.float({ action = "set" }))
    end

    local left_w = math.floor((area.w - area.center_gap) / 2)
    local right_w = area.w - left_w - area.center_gap
    local target_x = side == "left" and area.x or (area.x + left_w + area.center_gap)
    local target_w = side == "left" and left_w or right_w

    hl.dispatch(hl.dsp.window.resize({ x = target_w, y = area.h, relative = false }))
    hl.dispatch(hl.dsp.window.move({ x = target_x, y = area.y, relative = false }))
  end
end

local function toggle_float_smart()
  local win = hl.get_active_window()
  if not win then
    return
  end

  local key = win.address
  if win.floating then
    if (win.fullscreen or 0) == 0 and win.at and win.size then
      floating_geometry[key] = {
        x = math.floor(win.at.x),
        y = math.floor(win.at.y),
        w = math.floor(win.size.x),
        h = math.floor(win.size.y),
      }
    end
    hl.dispatch(hl.dsp.window.float({ action = "unset" }))
    return
  end

  local was_fullscreen = (win.fullscreen or 0) ~= 0
  if was_fullscreen then
    hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0 }))
  end

  hl.dispatch(hl.dsp.window.float({ action = "set" }))

  local saved = floating_geometry[key]
  if saved then
    hl.dispatch(hl.dsp.window.resize({ x = saved.w, y = saved.h, relative = false }))
    hl.dispatch(hl.dsp.window.move({ x = saved.x, y = saved.y, relative = false }))
    return
  end

  local area = get_work_area(win)
  if area and win.size and (was_fullscreen or win.size.x > area.w * 0.85 or win.size.y > area.h * 0.85) then
    local default_w = math.floor(area.w * 0.7)
    local default_h = math.floor(area.h * 0.75)
    hl.dispatch(hl.dsp.window.resize({ x = default_w, y = default_h, relative = false }))
    hl.dispatch(hl.dsp.window.center())
  end
end

o.rebind("SUPER + T", "Toggle window floating/tiling", toggle_float_smart)
o.bind("CTRL + ALT + LEFT", "Snap window to left half", snap_window_half("left"))
o.bind("CTRL + ALT + RIGHT", "Snap window to right half", snap_window_half("right"))

-- Edge-snap floating windows on Super + Left-Drag release (left/right half, top to maximize).
local function snap_floating_at_edge()
  local win = hl.get_active_window()
  if not win or not win.floating or (win.fullscreen or 0) ~= 0 then
    return
  end

  local mon = win.monitor or hl.get_active_monitor()
  local cur = hl.get_cursor_pos()
  if not mon or not cur then
    return
  end

  local scale = mon.scale or 1
  local logical_w = math.floor((mon.width or 1920) / scale)
  local mon_x = mon.x or 0
  local mon_y = mon.y or 0
  local res_t = (mon.reserved and mon.reserved.top) or 0
  local edge = 28

  if cur.x <= mon_x + edge then
    snap_window_half("left")()
  elseif cur.x >= mon_x + logical_w - edge then
    snap_window_half("right")()
  elseif cur.y <= mon_y + res_t + edge then
    hl.dispatch(hl.dsp.window.fullscreen({ mode = 1, action = "set" }))
  end
end

hl.bind("SUPER + mouse:272", function()
  hl.timer(snap_floating_at_edge, { timeout = 30, type = "oneshot" })
end, { release = true, non_consuming = true })

