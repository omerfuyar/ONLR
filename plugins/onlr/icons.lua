-- ONLR's own icons, which OpenECS-std's ui draws as its own (OpenECS-std DESIGN 5): SVG on a square of 16, in currentColor, with strokes
-- of 2 on whole units and fills where a shape is solid, as ui's are, which ui draws smooth at any size in the element's colour
-- (DESIGN 13.3). Each is named after the plugin.

local ui = require("ui")

local ICONS = {
  -- a magnet, for Snap in Transform
  snap = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><path d="M3 1v7a5 5 0 0 0 10 0V1"/><path d="M2 4h3M11 4h3" stroke-width="2"/></svg>]],
  -- a phone and an arrow round it, for Turn in Game
  turnPhone = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><rect x="2" y="1" width="7" height="14" rx="1"/><path d="M11 3a4 4 0 0 1 3 5"/><path d="M12 7l2 1.5 1.5-2" stroke-width="1.5"/></svg>]],
  -- a fingertip and its ring, for Touch in Game
  touch = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><rect x="6.5" y="6" width="3" height="10" rx="1.5" fill="currentColor" stroke="none"/><path d="M4 7.5a4 4 0 1 1 8 0" stroke-width="1.5"/></svg>]],
}

for name, rows in pairs(ICONS) do
  ui.registerIcon("onlr." .. name, rows)
end
