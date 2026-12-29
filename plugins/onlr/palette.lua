-- The palette (DESIGN 13.10): the image of the palette's tileset, whose tiles a click or a drag chooses as the stamp that the tile tools
-- put, and the inspector shows, as one choice; Shift and a click choose the rectangle from the last click, and Ctrl adds tiles or takes
-- them, as a list's items are chosen. The tileset is the one that the Tileset bar chose, else the chosen grid's. tile.lua holds the state.

local ecs = require("ecs")
local draw = require("draw")
local gpu = require("gpu")
local tile = require("tile")
local shared = require("shared")
local project = require("project")
local fields = require("fields")

local Palette = {}
Palette.__index = Palette

function Palette.create(panel)
  return setmetatable({ panel = panel, zoom = 2, scrollX = 0, scrollY = 0, scale = 1, width = 0, height = 0 }, Palette)
end

-- The tile at a point of the panel, by its number from 1, its column and its row, or nil.
function Palette:tileAt(ts, sx, sy)
  local px, py = (sx + self.scrollX) / self.zoom, (sy + self.scrollY) / self.zoom
  local c = math.floor((px - ts.margin) / (ts.tileWidth + ts.spacing))
  local r = math.floor((py - ts.margin) / (ts.tileHeight + ts.spacing))
  if c < 0 or r < 0 or c >= ts.columns or r * ts.columns + c >= ts.count then
    return nil
  end
  return r * ts.columns + c + 1, c, r
end

function Palette:draw(surface)
  self.width, self.height, self.scale = surface.width / surface.scale, surface.height / surface.scale, surface.scale
  gpu.clear(surface, "panel")
  local path = tile.paletteTileset()
  local ts, why = tile.tileset(path)
  if not ts then
    local text = project.folder() == "" and "No project is open." or path and why
      or "The palette shows the selected grid's tileset, or the one that the Tileset bar selects."
    local _, note = fields.textSizes()
    gpu.text(surface, draw.font("ui"), (fields.breakText(tostring(text), note, self.width - 24, surface.scale)), 12, 12, note, "textDim")
    return
  end
  local t = ts.texture
  if not self.zoomed then
    -- until the user zooms, the tileset is as large as whole steps let it fit the panel's width, at most 4 times its size
    self.zoom = math.max(1, math.min(4, math.floor(self.width / math.max(1, t.width))))
  end
  local z = self.zoom
  gpu.image(surface, t.texture, -self.scrollX, -self.scrollY, t.width * z, t.height * z)
  local function mark(n, color, thickness)
    local x, y, w, h = tile.tileRect(ts, n)
    gpu.outline(surface, x * z - self.scrollX, y * z - self.scrollY, w * z, h * z, thickness, color)
  end
  -- the stamp's tiles, when it is of this tileset, which are the tiles that the inspector shows
  local stamp = tile.stamp()
  if stamp and stamp.tileset == path then
    for _, word in ipairs(stamp.cells) do
      local n = tile.split(word)
      if n > 0 then
        mark(n, "accent", 2)
      end
    end
  end
  local d = self.drag
  if d and d.to then
    for r = math.min(d.from[2], d.to[2]), math.max(d.from[2], d.to[2]) do
      for c = math.min(d.from[1], d.to[1]), math.max(d.from[1], d.to[1]) do
        mark(r * ts.columns + c + 1, "accent", 2)
      end
    end
  end
  -- Animation frame pick mode: outline tiles already in the animation and show a bottom status hint (DESIGN 13.10).
  local pick = tile.pickingAnimation()
  if pick and pick.path == path then
    local entry = tile.entry(ts.data, pick.tile)
    for _, frame in ipairs(entry and type(entry.animation) == "table" and entry.animation or {}) do
      if type(frame.tile) == "number" and frame.tile >= 1 and frame.tile <= ts.count then
        mark(frame.tile, "accent", 1)
      end
    end
    local _, note = fields.textSizes()
    local barH = math.ceil(note + 10)
    gpu.fill(surface, 0, self.height - barH, self.width, barH, "tabRow")
    gpu.text(surface, draw.font("ui"), ("Pick frames for Tile %d (Esc to finish)"):format(pick.tile), 8, self.height - barH + 4, note, "accent")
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

function Palette:event(event)
  local kind = event.type
  local x, y = (event.x or 0) / self.scale, (event.y or 0) / self.scale
  local ts = tile.tileset(tile.paletteTileset())
  if not ts then
    return
  end
  if kind == "pointerDown" and (event.button == 2 or event.button == 1 and event.alt) then
    self.drag = { kind = "pan", startX = x, startY = y, scrollX = self.scrollX, scrollY = self.scrollY }
  elseif kind == "pointerDown" and event.button == 1 then
    local n, c, r = self:tileAt(ts, x, y)
    if n then
      local pick = tile.pickingAnimation()
      if pick and pick.path == ts.path then
        tile.addAnimationFrame(ts.path, pick.tile, n)
        self.panel:redraw()
        return
      end
      -- Shift reaches from the last click's tile, which stays where it was for the next Shift
      local from = event.shift and self.anchorOf == ts.path and self.anchor or { c, r }
      self.drag = { from = from, to = { c, r }, ctrl = event.ctrl }
      self.anchor, self.anchorOf = from, ts.path
    end
  elseif kind == "pointerMove" and self.drag then
    local d = assert(self.drag)
    if d.kind == "pan" then
      self.scrollX, self.scrollY = d.scrollX - (x - d.startX), d.scrollY - (y - d.startY)
    else
      local n, c, r = self:tileAt(ts, x, y)
      if n then
        d.to = { c, r }
      end
    end
  elseif kind == "pointerUp" and self.drag then
    local d = assert(self.drag)
    self.drag = nil
    if d.from then
      self:choose(ts, d.from, d.to, d.ctrl)
    end
  elseif kind == "wheel" then
    local across, down = event.scrollX or 0, event.scrollY or 0
    if event.ctrl and down ~= 0 then
      -- Ctrl and the wheel zoom around the pointer, by whole steps, so the pixels stay sharp
      local px, py = (x + self.scrollX) / self.zoom, (y + self.scrollY) / self.zoom
      self.zoom = math.max(1, math.min(8, self.zoom + (down > 0 and 1 or -1)))
      self.zoomed = true
      self.scrollX, self.scrollY = px * self.zoom - x, py * self.zoom - y
    elseif not event.ctrl then
      -- the wheel scrolls up and down, and across with Shift, as every panel's does
      local step = fields.wheelStep()
      self.scrollY = math.max(0, self.scrollY - down * step)
      self.scrollX = math.max(0, self.scrollX + across * step)
    end
  else
    return
  end
  self.panel:redraw()
end

-- what the panel reads back when it opens again (DESIGN 13.1)
function Palette:saveState()
  return { zoom = self.zoomed and self.zoom or nil }
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Palette:testState()
  -- the tiles' middles in the panel, by their numbers, and the chosen tiles; not read back, a test finds them here
  local tiles = {}
  local ts = tile.tileset(tile.paletteTileset())
  for n = 1, ts and math.min(ts.count, 64) or 0 do
    local x, y, w, h = tile.tileRect(ts, n)
    tiles[n] = { x = (x + w / 2) * self.zoom - self.scrollX, y = (y + h / 2) * self.zoom - self.scrollY }
  end
  return { zoom = self.zoomed and self.zoom or nil, tiles = tiles, chosen = tile.chosenTiles(), pickingAnimation = tile.pickingAnimation() }
end

ecs.panel.registerType({
  name = "palette",
  title = "Palette",
  category = "Tiles",
  open = "onlr.showPalette",
  surface = "gpu",
  redrawOn = { "onlr.tile", "onlr.chosen", "onlr.changed", "onlr.opened", "onlr.closed", "onlr.disk", "onlr.renamed" },
  create = function(panel, saved)
    local self = Palette.create(panel)
    if type(saved) == "table" and type(saved.zoom) == "number" then
      self.zoom, self.zoomed = saved.zoom, true
    end
    return self
  end,
  draw = Palette.draw,
  event = Palette.event,
  saveState = Palette.saveState, testState = Palette.testState,
})

-- Escape in Palette stops animation frame picking first, else delegates to onlr.cancelPick (DESIGN 13.10).
ecs.service.register({
  cancelTilePick = {
    sig = "void()",
    doc = "Stop picking animation frames in Palette, else cancel the active pick",
    fn = function()
      if tile.pickingAnimation() then
        tile.setPickingAnimation(nil)
        return
      end
      local cancel = ecs.service.get("onlr.cancelPick")
      if cancel then
        cancel()
      end
    end,
  },
})
ecs.key.bind("onlr.palette", "Escape", "onlr.cancelTilePick")

return {}
