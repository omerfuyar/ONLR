-- The palette (DESIGN 13.10): the image of the palette's tileset, whose tiles a click or a drag chooses as the stamp that the tile tools
-- put, and the inspector shows, as one choice; Shift and a click choose the rectangle from the last click, and Ctrl adds tiles or takes
-- them, as a list's items are chosen. The tileset is the one that the Tileset bar chose, else the chosen grid's. tile.lua holds the state.

local ecs = require("ecs")
local gpu = require("gpu")
local tile = require("tile")
local shared = require("shared")
local project = require("project")
local fields = require("fields")
local ui = require("ui")

local Palette = {}
Palette.__index = Palette

-- the greatest zoom at which a tileset shows its whole width at first
local FIT = 4

function Palette.create(panel)
  return setmetatable({ panel = panel, scale = 1 }, Palette)
end

-- The tile at a point of the panel, by its number from 1, its column and its row, or nil.
function Palette:tileAt(ts, sx, sy)
  local room = self.room
  local px, py = (sx - room.x) / room.zoom + room.left, (sy - room.y) / room.zoom + room.top
  local c = math.floor((px - ts.margin) / (ts.tileWidth + ts.spacing))
  local r = math.floor((py - ts.margin) / (ts.tileHeight + ts.spacing))
  if c < 0 or r < 0 or c >= ts.columns or r * ts.columns + c >= ts.count then
    return nil
  end
  return r * ts.columns + c + 1, c, r
end

function Palette:view(surface)
  self.scale, self.room, self.canvas = surface.scale, nil, nil
  local path = tile.paletteTileset()
  local ts, why = tile.tileset(path)
  if not ts or not path then
    return ui.column({ id = "root", grow = 1, padding = 8 }, { fields.empty(project.folder() == "" and "No project is open." or path and tostring(why)
      or "The palette shows the selected grid's tileset, or the one that the Tileset bar selects.") })
  end
  -- each tileset keeps how the user moved and zoomed it
  self.canvas = "tiles:" .. path
  local picking = tile.pickingAnimation()
  return ui.column({ id = "root", grow = 1 }, {
    ui.canvas(nil, { id = self.canvas, contentWidth = ts.texture.width, contentHeight = ts.texture.height, fit = "width", fitZoom = FIT, onDraw = function(drawn, room)
      self.room = room
      self:drawTiles(drawn, ts, path)
    end }),
    picking and picking.path == path and ui.row({ padding = 4, background = "tabRow" }, {
      ui.text(("Pick frames for Tile %d (Esc to finish)"):format(picking.tile), { style = ui.styles().note, color = "accent" }),
    }) or false,
  })
end

-- Draws the tileset's image in the canvas's room, with the chosen tiles, those of the drag, and those of the animation that is picked.
---@param surface ecs.Surface
function Palette:drawTiles(surface, ts, path)
  local room, t = self.room, ts.texture
  local z = room.zoom
  local left, top = room.x - room.left * z, room.y - room.top * z
  gpu.image(surface, t.texture, left, top, t.width * z, t.height * z)
  local function mark(n, thickness)
    local x, y, w, h = tile.tileRect(ts, n)
    gpu.outline(surface, left + x * z, top + y * z, w * z, h * z, thickness, "accent")
  end
  -- the stamp's tiles, when it is of this tileset, which are the tiles that the inspector shows
  local stamp = tile.stamp()
  for _, word in ipairs(stamp and stamp.tileset == path and stamp.cells or {}) do
    local n = tile.split(word)
    if n > 0 then
      mark(n, 2)
    end
  end
  local d = self.drag
  if d then
    for r = math.min(d.from[2], d.to[2]), math.max(d.from[2], d.to[2]) do
      for c = math.min(d.from[1], d.to[1]), math.max(d.from[1], d.to[1]) do
        mark(r * ts.columns + c + 1, 2)
      end
    end
  end
  -- while an animation's frames are picked (DESIGN 13.10), the tiles that are in it already
  local picking = tile.pickingAnimation()
  local entry = picking and picking.path == path and tile.entry(ts.data, picking.tile)
  for _, frame in ipairs(entry and type(entry.animation) == "table" and entry.animation or {}) do
    if type(frame.tile) == "number" and frame.tile >= 1 and frame.tile <= ts.count then
      mark(frame.tile, 1)
    end
  end
end

-- Chooses the tiles of a rectangle as the stamp, which the inspector shows; with Ctrl, adds them to the stamp's tiles, or takes them when
-- they all are among them, and the stamp is the rectangle around the tiles chosen, its other cells empty.
function Palette:choose(ts, from, to, ctrl)
  local c0, r0 = math.min(from[1], to[1]), math.min(from[2], to[2])
  local c1, r1 = math.max(from[1], to[1]), math.max(from[2], to[2])
  local chosen, all = {}, true
  local stamp = tile.stamp()
  if ctrl and stamp and stamp.tileset == ts.path then
    for _, word in ipairs(stamp.cells) do
      local n = tile.split(word)
      chosen[n] = n > 0 or nil
    end
  end
  for r = r0, r1 do
    for c = c0, c1 do
      local n = r * ts.columns + c + 1
      all = all and (n > ts.count or chosen[n] == true)
    end
  end
  for r = r0, r1 do
    for c = c0, c1 do
      local n = r * ts.columns + c + 1
      if n <= ts.count then
        chosen[n] = not (ctrl and all) or nil
      end
    end
  end
  -- the rectangle around the chosen tiles, in the image's columns and rows
  local left, top, right, bottom
  for n in pairs(chosen) do
    local c, r = (n - 1) % ts.columns, math.floor((n - 1) / ts.columns)
    left, top = math.min(left or c, c), math.min(top or r, r)
    right, bottom = math.max(right or c, c), math.max(bottom or r, r)
  end
  if not left then
    tile.chooseTiles({})
    tile.setStamp(nil)
    shared.chooseFile(ts.path)
    return
  end
  local cells = {}
  for r = top, bottom do
    for c = left, right do
      local n = r * ts.columns + c + 1
      cells[#cells + 1] = chosen[n] and tostring(n) or "0"
    end
  end
  tile.setStamp({ width = right - left + 1, height = bottom - top + 1, cells = cells, tileset = ts.path })
  shared.chooseFile(ts.path)
end

-- The presses that do not move the image, which are ui's, choose tiles; F shows the whole width again.
function Palette:event(event)
  local kind, room = event.type, self.room
  local x, y = (event.x or 0) / self.scale, (event.y or 0) / self.scale
  local ts = tile.tileset(tile.paletteTileset())
  if not ts or not room then
    return
  end
  if kind == "keyDown" and event.key == "F" and not (event.ctrl or event.alt or event.shift) then
    ui.fit(self.panel, self.canvas)
    return true
  elseif kind == "pointerDown" and event.button == 1 and x >= room.x and x < room.x + room.width and y >= room.y and y < room.y + room.height then
    local n, c, r = self:tileAt(ts, x, y)
    if not n then
      return
    end
    local picking = tile.pickingAnimation()
    if picking and picking.path == ts.path then
      tile.addAnimationFrame(ts.path, picking.tile, n)
    else
      -- Shift reaches from the last click's tile, which stays where it was for the next Shift
      local from = event.shift and self.anchorOf == ts.path and self.anchor or { c, r }
      self.drag = { from = from, to = { c, r }, ctrl = event.ctrl }
      self.anchor, self.anchorOf = from, ts.path
    end
  elseif kind == "pointerMove" and self.drag then
    local n, c, r = self:tileAt(ts, x, y)
    if n then
      self.drag.to = { c, r }
    end
  elseif kind == "pointerUp" and self.drag then
    local d = assert(self.drag)
    self.drag = nil
    self:choose(ts, d.from, d.to, d.ctrl)
  else
    return
  end
  self.panel:redraw()
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Palette:testState()
  -- the tiles' middles in the panel, by their numbers, and the chosen tiles; not read back, a test finds them here
  local tiles = {}
  local ts, room = tile.tileset(tile.paletteTileset()), self.room
  for n = 1, ts and room and math.min(ts.count, 64) or 0 do
    local x, y, w, h = tile.tileRect(ts, n)
    tiles[n] = { x = room.x + (x + w / 2 - room.left) * room.zoom, y = room.y + (y + h / 2 - room.top) * room.zoom }
  end
  return { zoom = room and room.zoom, tileset = tile.paletteTileset(), tiles = tiles, chosen = tile.chosenTiles(),
    pickingAnimation = tile.pickingAnimation() }
end

ecs.panel.registerType(ui.panelType({
  name = "palette",
  title = "Palette",
  category = "Tiles",
  open = "onlr.showPalette",
  surface = "gpu",
  redrawOn = { "onlr.tile", "onlr.chosen", "onlr.changed", "onlr.opened", "onlr.closed", "onlr.disk", "onlr.renamed" },
  create = Palette.create, view = Palette.view, event = Palette.event, testState = Palette.testState,
}))

return {}
