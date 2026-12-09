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
  -- the Tile workspace's tools (DESIGN 13.10): a brush, an eraser, a bucket and a pipette
  brush = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><path d="M14 2L7 9"/><path d="M6 9.5c-2 0-3 1.5-3 3S2 15 1 15h4c2 0 3-1.5 3-3z" fill="currentColor" stroke="none"/></svg>]],
  erase = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><path d="M9 2l5 5-7 7H4l-3-3z"/><path d="M5 6l5 5" /><path d="M7 15h8"/></svg>]],
  fill = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><path d="M7 1l6 6-5 5-6-6z"/><path d="M2 6h11" /><path d="M14 10c1 1.5 1.5 2.5 1.5 3.2a1.5 1.5 0 0 1-3 0c0-.7.5-1.7 1.5-3.2z" fill="currentColor" stroke="none"/></svg>]],
  pick = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><path d="M10 6l-7 7v2h2l7-7"/><path d="M9 3l4 4" /><path d="M11 1.5a2 2 0 0 1 3.5 3.5L13 6.5 9.5 3z" fill="currentColor" stroke="none"/></svg>]],
  -- the object layers' tools: an arrow, for Select, and a node with a plus, for Place
  select = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16"><path d="M3 1v13l3.5-3.5L9 15l2-1-2.5-4.5H13z" fill="currentColor"/></svg>]],
  place = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><rect x="1" y="5" width="10" height="10" rx="1"/><path d="M13 1v6M10 4h6"/></svg>]],
}

for name, rows in pairs(ICONS) do
  ui.registerIcon("onlr." .. name, rows)
end
