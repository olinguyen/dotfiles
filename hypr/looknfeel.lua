-- Change the default Omarchy look'n'feel.

-- Opt another application in to Omarchy's standard transparency.
-- Find its class with: hyprctl clients
-- o.transparent_window("my-app")
-- o.transparent_window("my-app", "0.9 0.85") -- Custom active/inactive opacity.

-- https://wiki.hypr.land/Configuring/Basics/Variables/#general
-- hl.config({
--   general = {
--     -- No gaps between windows or borders.
--     gaps_in = 0,
--     gaps_out = 0,
--     border_size = 0,
--
--     -- Change to niri-like side-scrolling layout.
--     layout = "scrolling",
--   },
-- })

-- https://wiki.hypr.land/Configuring/Basics/Variables/#decoration
-- hl.config({
--   decoration = {
--     -- Use round window corners.
--     rounding = 8,
--
--     -- Dim unfocused windows (0.0 = no dim, 1.0 = fully dimmed).
--     dim_inactive = true,
--     dim_strength = 0.15,
--   },
-- })

-- https://wiki.hypr.land/Configuring/Basics/Variables/#animations
-- hl.config({
--   animations = {
--     -- Disable all animations.
--     enabled = false,
--   },
-- })

-- https://wiki.hypr.land/Configuring/Basics/Variables/#layout
-- hl.config({
--   layout = {
--     -- Avoid overly wide single-window layouts on wide screens.
--     single_window_aspect_ratio = { 1, 1 },
--   },
-- })

-- https://wiki.hypr.land/Configuring/Layouts/Scrolling-Layout/
-- hl.config({
--   scrolling = {
--     -- See only one column per screen instead of two.
--     column_width = 0.97,
--   },
-- })

-- Read named hex colors from the active Omarchy theme so overrides stay theme-aware.
local function read_theme_colors()
  local colors = {}
  local home = os.getenv("HOME") or ""
  local f = io.open(home .. "/.local/state/omarchy/current/theme/colors.toml", "r")
  if not f then
    return colors
  end
  for line in f:lines() do
    local key, hex = line:match('^%s*([%w_]+)%s*=%s*"#(.-)"')
    if key and hex and #hex == 6 then
      colors[key] = hex
    end
  end
  f:close()
  return colors
end

local theme = read_theme_colors()
local maximized_hex = (theme.yellow and theme.yellow ~= theme.accent and theme.yellow)
  or (theme.magenta and theme.magenta ~= theme.accent and theme.magenta)
  or theme.orange
  or "f9e2af"

-- Visually distinguish maximized (Super + Alt + F) windows from single tiled windows.
hl.window_rule({
  name = "maximized-indicator",
  match = {
    fullscreen_state_internal = 1,
  },
  border_color = "rgb(" .. maximized_hex .. ")",
  border_size = 3,
})

-- Mouse-friendly snapping, accurate tiled drag/resize, and half-width lone scrolling column.
hl.config({
  general = {
    snap = {
      enabled = true,
      window_gap = 20,
      monitor_gap = 20,
      respect_gaps = true,
    },
  },
  dwindle = {
    precise_mouse_move = true,
    smart_resizing = true,
  },
  scrolling = {
    fullscreen_on_one_column = false,
  },
})
