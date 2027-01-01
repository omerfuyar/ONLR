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
  -- a window with its title bar, for Window in Game
  window = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><rect x="1" y="2" width="14" height="12" rx="1"/><path d="M1 5h14" stroke-width="3"/></svg>]],
  -- the tile tools (DESIGN 13.10): a brush, an eraser, a bucket and a pipette
  brush = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><path d="M14 2L7 9"/><path d="M6 9.5c-2 0-3 1.5-3 3S2 15 1 15h4c2 0 3-1.5 3-3z" fill="currentColor" stroke="none"/></svg>]],
  erase = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><path d="M9 2l5 5-7 7H4l-3-3z"/><path d="M5 6l5 5" /><path d="M7 15h8"/></svg>]],
  fill = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><path d="M7 1l6 6-5 5-6-6z"/><path d="M2 6h11" /><path d="M14 10c1 1.5 1.5 2.5 1.5 3.2a1.5 1.5 0 0 1-3 0c0-.7.5-1.7 1.5-3.2z" fill="currentColor" stroke="none"/></svg>]],
  pick = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><path d="M10 6l-7 7v2h2l7-7"/><path d="M9 3l4 4" /><path d="M11 1.5a2 2 0 0 1 3.5 3.5L13 6.5 9.5 3z" fill="currentColor" stroke="none"/></svg>]],
  -- two boxes and the arrow between them, for a state machine (DESIGN 13.13)
  states = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><rect x="1" y="1" width="6" height="5" rx="1" fill="currentColor" stroke="none"/><rect x="9" y="10" width="6" height="5" rx="1" fill="currentColor" stroke="none"/><path d="M4 7v5.5h3"/><path d="M5.5 10l2.5 2.5-2.5 2.5" stroke-width="1.5"/></svg>]],
  -- three frames in a strip, the first the widest, for animations (DESIGN 13.14)
  animations = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><rect x="1" y="4" width="6" height="8" rx="1" fill="currentColor" stroke="none"/><rect x="8" y="4" width="3" height="8" rx="1" fill="currentColor" stroke="none"/><rect x="12" y="4" width="3" height="8" rx="1" fill="currentColor" stroke="none"/><path d="M1 1.5h14M1 14.5h14" stroke-width="1"/></svg>]],
  -- a picture in a dashed frame, for picking a sprite's part on its sheet (DESIGN 13.14)
  cut = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><path d="M1 5V1h4M11 1h4v4M15 11v4h-4M5 15H1v-4"/><path d="M8 4l4 4-4 4-4-4z" fill="currentColor" stroke="none"/></svg>]],
  -- a closed and an open chain link, for keeping two values in proportion
  link = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M6.5 10.5L4.5 12.5a2.8 2.8 0 0 1-4-4l3-3a2.8 2.8 0 0 1 4 0"/><path d="M9.5 5.5l2-2a2.8 2.8 0 0 1 4 4l-3 3a2.8 2.8 0 0 1-4 0"/><path d="M5.5 10.5l5-5"/></svg>]],
  unlink = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M6.5 10.5L4.5 12.5a2.8 2.8 0 0 1-4-4l3-3"/><path d="M12.5 9.5l3-3a2.8 2.8 0 0 0-4-4l-2 2"/><path d="M2 2l12 12"/></svg>]],
  -- compact dependency indicators on component headers: needs (arrow into plug) and neededBy (outgoing arrow from plug)
  needs = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M2 8h7"/><path d="M6 5l3 3-3 3"/><circle cx="12" cy="8" r="2.2"/></svg>]],
  neededBy = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="4" cy="8" r="2.2"/><path d="M7 8h7"/><path d="M11 5l3 3-3 3"/></svg>]],
  -- the nodes that have nothing to see, in the node view (DESIGN 13.3), which component types name as their editorIcon (6.5): a speaker, a
  -- pair of headphones for what hears, a clock, and a cross for a node without components; and for the Overlays bar, a place's pin
  sound = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><path d="M1 6h3l4-4v12l-4-4H1z" fill="currentColor" stroke="none"/><path d="M10.5 5.5a3.5 3.5 0 0 1 0 5"/><path d="M12.5 3a7 7 0 0 1 0 10" stroke-width="1.5"/></svg>]],
  listener = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><path d="M3 10V8a5 5 0 0 1 10 0v2"/><rect x="1" y="9" width="4" height="5" rx="1" fill="currentColor" stroke="none"/><rect x="11" y="9" width="4" height="5" rx="1" fill="currentColor" stroke="none"/></svg>]],
  timer = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><circle cx="8" cy="8" r="6"/><path d="M8 4.5V8l2.5 2"/></svg>]],
  empty = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><path d="M8 2v12M2 8h12"/></svg>]],
  place = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2"><path d="M8 14.5C5 11 3.5 8.8 3.5 6.5a4.5 4.5 0 0 1 9 0c0 2.3-1.5 4.5-4.5 8z"/><circle cx="8" cy="6.5" r="1.5" fill="currentColor" stroke="none"/></svg>]],
  -- upward arrow into a bar, for applying an instance's changes to its base (DESIGN 13.5)
  apply = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 3h10"/><path d="M8 14V6"/><path d="M4.5 9.5L8 6l3.5 3.5"/></svg>]],
  -- six dots, for dragging a list item to another place (DESIGN 13.4, 13.10)
  grip = [[<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="currentColor" stroke="none"><circle cx="5.5" cy="3.5" r="1.4"/><circle cx="10.5" cy="3.5" r="1.4"/><circle cx="5.5" cy="8" r="1.4"/><circle cx="10.5" cy="8" r="1.4"/><circle cx="5.5" cy="12.5" r="1.4"/><circle cx="10.5" cy="12.5" r="1.4"/></svg>]],
}

for name, rows in pairs(ICONS) do
  ui.registerIcon("onlr." .. name, rows)
end
