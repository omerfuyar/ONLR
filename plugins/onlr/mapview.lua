-- The Tile workspace's drawn panels (DESIGN 13.10): the map view, where the tools act on a map and its objects, which the preview draws as the game does,
-- and the palette, a tileset's image whose tiles a click or a drag chooses as the stamp, or the node files that Place puts. tile.lua holds their state and makes the edits;
-- tilepanels.lua holds the panels of ui: the Tools bar, the layers, the tileset bar and the inspector's part.

local ecs = require("ecs")
local draw = require("draw")
local gpu = require("gpu")
local ffi = require("ffi")
local project = require("project")
local runners = require("runners")
local tile = require("tile")

local STATE_VERSION = 1

-- Tilesets' images, as the panels draw them, by their path in the project: made once, and again when the file changes on disk.
local textures = {} ---@type table<string, { texture: gpu.texture?, width: integer, height: integer, error: string? }>

-- A texture of an image of the project, its colours multiplied by its alpha, as gpu takes them.
local function textureOf(path)
  local kept = textures[path]
  if kept then
    return kept
  end
  local loaded, why = require("image").load(project.folder() .. path, 1)
  if not loaded then
    kept = { width = 0, height = 0, error = why or "it cannot be read" }
  else
    local w, h = draw.imageSize(loaded)
    local pixels = draw.imagePixels(loaded)
    local n = w * h
    local out = ffi.new("uint32_t[?]", n)
    ffi.copy(out, pixels, n * 4)
    for i = 0, n - 1 do
      local p = out[i]
      local a = bit.rshift(p, 24)
      if a < 255 then
        local r = bit.band(bit.rshift(p, 16), 255) * a / 255
        local g = bit.band(bit.rshift(p, 8), 255) * a / 255
        local b = bit.band(p, 255) * a / 255
        out[i] = bit.bor(bit.lshift(a, 24), bit.lshift(math.floor(r + 0.5), 16), bit.lshift(math.floor(g + 0.5), 8), math.floor(b + 0.5))
      end
    end
    draw.freeImage(loaded)
    local texture, failure = gpu.texture(w, h, out)
    kept = { texture = texture, width = w, height = h, error = (not texture) and failure or nil }
  end
  textures[path] = kept
  return kept
end

ecs.event.subscribe("onlr.disk", function(_, value)
  local kept = value and textures[value.path]
  if kept then
    if kept.texture then
      kept.texture:free()
    end
    textures[value.path] = nil
  end
end)

-- The rectangle of a tile in its tileset's image, in pixels.
local function tileRect(ts, id)
  local columns = math.max(1, ts.columns or 1)
  local c, r = id % columns, math.floor(id / columns)
  return (ts.margin or 0) + c * (ts.tilewidth + (ts.spacing or 0)), (ts.margin or 0) + r * (ts.tileheight + (ts.spacing or 0)),
    ts.tilewidth, ts.tileheight
end

-- Draws a tile of a map, by its gid, into a rectangle: its tileset's image moved and clipped so that only the tile shows.
local function drawTile(surface, path, data, gid, x, y, w, h, color)
  local ts, id = tile.tilesetOf(data, gid)
  if not ts then
    return
  end
  local t = textureOf(tile.imagePath(path, ts))
  if not t.texture then
    return
  end
  local sx, sy, tw, th = tileRect(ts, id)
  local kx, ky = w / tw, h / th
  gpu.clip(surface, x, y, w, h, function()
    gpu.imageTransformed(surface, t.texture, x - sx * kx, y - sy * ky, t.width * kx, t.height * ky, 0, color or "#ffffff")
  end)
end

-- The map view

---A map view: a map of the project, which the preview draws, and the tools' marks over it (DESIGN 13.10).
---@class onlr.editor.MapView
---@field panel ecs.Panel
---@field id integer its number on the link
---@field file string? the map that it shows
---@field x number the point of the world at its top left
---@field y number
---@field zoom number layout units for each pixel of the map
---@field width number
---@field height number
---@field scale number
---@field image gpu.texture? the last frame
---@field frame table? where the last frame was drawn from
---@field error string?
---@field hover integer[]? the cell under the pointer: its column and row from 1
---@field drag table? what the pointer drags
---@field nodes table[] the bounds of the nodes that the preview drew, the objects' instances among them (DESIGN 12.3)
---@field byPath table<string, table> those bounds by their nodes' paths
local MapView = {}
MapView.__index = MapView

local views = {} ---@type table<ecs.Panel, onlr.editor.MapView>
local palettes = {} ---@type table<ecs.Panel, onlr.editor.Palette>
local strokes = 0

-- Whether the view draws a layer: every layer but those that the eye hid (DESIGN 13.10).
local function shown(path)
  return function(layer)
    return not tile.isMarked("hidden", path, layer.id)
  end
end

function MapView:sync()
  if not self.file or self.width < 1 or not tile.data(self.file) then
    return
  end
  local chosen = {}
  for i, id in ipairs(tile.chosen(self.file)) do
    chosen[i] = "o" .. id
  end
  runners.setView(self.id, {
    text = tile.viewNode(self.file, shown(self.file)), x = self.x, y = self.y, zoom = self.zoom * self.scale,
    width = math.floor(self.width * self.scale), height = math.floor(self.height * self.scale), chosen = chosen, hidden = {}, overlays = {},
  })
end

-- Objects

-- The rectangle in the world that an object covers: its instance's, from the bounds that the preview sent, else its own shape's, as
-- Tiled draws it; a point is a small square around it. Rotation is not followed.
function MapView:objectRect(data, o, layer)
  local ox, oy = (data.offsetx or 0) + (layer.offsetx or 0), (data.offsety or 0) + (layer.offsety or 0)
  local key = "o" .. o.id
  local x1, y1, x2, y2
  for _, n in ipairs(self.nodes or {}) do
    if n.rect and (n.path == key or n.path:sub(1, #key + 1) == key .. "/") then
      local p, r = n.place, n.rect
      for _, corner in ipairs({ { r[1], r[2] }, { r[1] + r[3], r[2] }, { r[1], r[2] + r[4] }, { r[1] + r[3], r[2] + r[4] } }) do
        local wx, wy = p[1] * corner[1] + p[3] * corner[2] + p[5], p[2] * corner[1] + p[4] * corner[2] + p[6]
        x1, y1 = math.min(x1 or wx, wx), math.min(y1 or wy, wy)
        x2, y2 = math.max(x2 or wx, wx), math.max(y2 or wy, wy)
      end
    end
  end
  if x1 then
    return x1, y1, x2, y2
  end
  local x, y = o.x + ox, o.y + oy
  if o.gid then
    return x, y - o.height, x + o.width, y
  elseif (o.shape == "polygon" or o.shape == "polyline") and o[o.shape] then
    x1, y1, x2, y2 = x, y, x, y
    for _, pt in ipairs(o[o.shape]) do
      x1, y1 = math.min(x1, x + pt.x), math.min(y1, y + pt.y)
      x2, y2 = math.max(x2, x + pt.x), math.max(y2, y + pt.y)
    end
    return x1, y1, x2, y2
  elseif (o.width or 0) > 0 or (o.height or 0) > 0 then
    return x, y, x + (o.width or 0), y + (o.height or 0)
  end
  local r = 5 / self.zoom
  return x - r, y - r, x + r, y + r
end

-- Whether an object's instance, or a node under it, has bounds.
function MapView:hasRect(id)
  local key = "o" .. id
  for _, n in ipairs(self.nodes) do
    if n.rect and (n.path == key or n.path:sub(1, #key + 1) == key .. "/") then
      return true
    end
  end
  return false
end

-- The objects that Select acts on: those of the object layers that the view shows and that are not locked, the top one first.
function MapView:objects()
  local data = tile.data(self.file)
  local out = {}
  local layers = data and data.layers or {}
  for i = #layers, 1, -1 do
    local layer = layers[i]
    if layer.type == "objectgroup" and not tile.isMarked("hidden", self.file, layer.id) and not tile.isMarked("locked", self.file, layer.id) then
      for j = #(layer.objects or {}), 1, -1 do
        out[#out + 1] = { object = layer.objects[j], layer = layer }
      end
    end
  end
  return out
end

-- The object under a point of the panel, and its layer: the one drawn last.
function MapView:objectAt(sx, sy)
  local data = tile.data(self.file)
  local wx, wy = self:toWorld(sx, sy)
  for _, e in ipairs(self:objects()) do
    local x1, y1, x2, y2 = self:objectRect(data, e.object, e.layer)
    if wx >= x1 and wx <= x2 and wy >= y1 and wy <= y2 then
      return e.object, e.layer
    end
  end
end

-- A place of the world at the nearest corner or middle of a cell, as Ctrl puts an object (DESIGN 13.10).
local function snap(data, wx, wy)
  local hx, hy = data.tilewidth / 2, data.tileheight / 2
  return math.floor(wx / hx + 0.5) * hx, math.floor(wy / hy + 0.5) * hy
end

function MapView:title()
  local file = self.file and project.file(self.file)
  self.panel.title = self.file and self.file:match("[^/]*$") or "Map view"
  self.panel.unsaved = file ~= nil and file.dirty
end

function MapView:dropImage()
  if self.image then
    self.image:free()
    self.image = nil
  end
end

function MapView:show(path)
  self.file = path
  self:dropImage()
  self.error = nil
  self:title()
  self:sync()
  self:fit()
  self.panel:redraw()
end

function MapView:toScreen(wx, wy)
  return (wx - self.x) * self.zoom, (wy - self.y) * self.zoom
end

function MapView:toWorld(sx, sy)
  return sx / self.zoom + self.x, sy / self.zoom + self.y
end

-- The cell at a point of the panel: its column and row from 1, which may be outside the map.
function MapView:cellAt(sx, sy)
  local data = tile.data(self.file)
  if not data then
    return nil
  end
  local wx, wy = self:toWorld(sx, sy)
  return math.floor(wx / data.tilewidth) + 1, math.floor(wy / data.tileheight) + 1
end

-- Shows the whole map, with a margin.
function MapView:fit()
  local data = tile.data(self.file)
  if not data or self.width < 1 then
    self.fitLater = data ~= nil
    return
  end
  local w, h = data.width * data.tilewidth, data.height * data.tileheight
  self.zoom = math.max(0.05, math.min(32, math.min(self.width / w, self.height / h) * 0.85))
  self.x = w / 2 - self.width / 2 / self.zoom
  self.y = h / 2 - self.height / 2 / self.zoom
  self:sync()
  self.panel:redraw()
end

-- The rectangle of cells between two, as columns and rows from the top left.
local function span(a, b)
  local c, r = math.min(a[1], b[1]), math.min(a[2], b[2])
  return c, r, math.abs(a[1] - b[1]) + 1, math.abs(a[2] - b[2]) + 1
end

function MapView:draw(surface)
  local w, h = surface.width / surface.scale, surface.height / surface.scale
  if w ~= self.width or h ~= self.height or surface.scale ~= self.scale then
    self.width, self.height, self.scale = w, h, surface.scale
    if self.fitLater then
      self.fitLater = nil
      self:fit()
    end
    self:sync()
  end
  gpu.clear(surface, "background")
  local data = tile.data(self.file)

  -- as the node view does, the marks are drawn from where the frame was drawn from, so they stay on its tiles (DESIGN 12.4)
  local wantX, wantY, wantZoom = self.x, self.y, self.zoom
  if self.image and self.frame and not self.error and not runners.down then
    self.x, self.y, self.zoom = self.frame.x, self.frame.y, self.frame.zoom
  end

  if data then
    local mx, my = self:toScreen(0, 0)
    local mw, mh = data.width * data.tilewidth * self.zoom, data.height * data.tileheight * self.zoom
    gpu.fill(surface, mx, my, mw, mh, "panel")
    local f = self.frame
    if self.image and f then
      local ratio = self.zoom / f.zoom
      local x, y = self:toScreen(f.x, f.y)
      gpu.image(surface, self.image, x, y, f.width * ratio, f.height * ratio)
    end
    -- the grid of the map's cells, when they are far enough apart to be told from each other
    local stepX, stepY = data.tilewidth * self.zoom, data.tileheight * self.zoom
    if stepX >= 6 and stepY >= 6 then
      for c = 1, data.width - 1 do
        gpu.fill(surface, mx + c * stepX, my, 1, mh, "#80808040")
      end
      for r = 1, data.height - 1 do
        gpu.fill(surface, mx, my + r * stepY, mw, 1, "#80808040")
      end
    end
    gpu.outline(surface, mx, my, mw, mh, 1, "textDim")

    -- the tools' marks: the stamp where it would go, the rectangle of a drag, or the cell under the pointer
    local tool = tile.tool()
    local stamp = tile.stamp()
    local d = self.drag
    local function cells(c, r, columns, rows, color)
      local x, y = mx + (c - 1) * stepX, my + (r - 1) * stepY
      gpu.outline(surface, x, y, columns * stepX, rows * stepY, 2, color)
    end
    if d and (d.kind == "rectangle" or d.kind == "pick") then
      local c, r, columns, rows = span(d.from, d.to)
      if d.kind == "rectangle" and stamp then
        for _, cell in ipairs(tile.stampCells(stamp, c, r, columns, rows)) do
          if cell[3] ~= 0 then
            drawTile(surface, self.file, data, cell[3], mx + (cell[1] - 1) * stepX, my + (cell[2] - 1) * stepY, stepX, stepY, "#ffffffa0")
          end
        end
      end
      cells(c, r, columns, rows, "accent")
    elseif self.hover and not tile.onObjects() then
      local c, r = self.hover[1], self.hover[2]
      if (tool == "brush" or tool == "rectangle" or tool == "fill") and stamp then
        local columns, rows = tool == "brush" and stamp.width or 1, tool == "brush" and stamp.height or 1
        for _, cell in ipairs(tile.stampCells(stamp, c, r, columns, rows)) do
          if cell[3] ~= 0 then
            drawTile(surface, self.file, data, cell[3], mx + (cell[1] - 1) * stepX, my + (cell[2] - 1) * stepY, stepX, stepY, "#ffffffa0")
          end
        end
        cells(c, r, columns, rows, "accent")
      else
        cells(c, r, 1, 1, tool == "erase" and "error" or "accent")
      end
    end
  end

  -- the objects: those that name no node, as Tiled outlines them, the chosen ones' rectangles, and Select's and Place's drags
  if data then
    local chosen = {}
    for _, id in ipairs(tile.chosen(self.file)) do
      chosen[id] = true
    end
    for _, layer in ipairs(data.layers or {}) do
      if layer.type == "objectgroup" and not tile.isMarked("hidden", self.file, layer.id) then
        local ox, oy = (data.offsetx or 0) + (layer.offsetx or 0), (data.offsety or 0) + (layer.offsety or 0)
        for _, o in ipairs(layer.objects or {}) do
          local drawn = self.byPath["o" .. o.id]
          if drawn and not self:hasRect(o.id) then
            -- an instance that draws nothing is a marker at its place, as the node view shows such a node (DESIGN 13.3)
            local x, y = self:toScreen(o.x + ox, o.y + oy)
            gpu.circle(surface, x, y, 6, 2, "#7fb2ffd0")
            gpu.fill(surface, x - 1, y - 1, 3, 3, "#7fb2ffd0")
          elseif not drawn then
            local x, y = self:toScreen(o.x + ox, o.y + oy)
            local w, h = (o.width or 0) * self.zoom, (o.height or 0) * self.zoom
            local color = "#7fb2ffd0"
            if (o.shape == "polygon" or o.shape == "polyline") and o[o.shape] then
              local pts = o[o.shape]
              for i = 1, #pts - (o.shape == "polyline" and 1 or 0) do
                local a, b = pts[i], pts[i % #pts + 1]
                gpu.line(surface, x + a.x * self.zoom, y + a.y * self.zoom, x + b.x * self.zoom, y + b.y * self.zoom, 2, color)
              end
            elseif o.shape == "ellipse" and w > 0 and h > 0 then
              local steps = 24
              for i = 0, steps - 1 do
                local a1, a2 = i / steps * math.pi * 2, (i + 1) / steps * math.pi * 2
                gpu.line(surface, x + w / 2 + math.cos(a1) * w / 2, y + h / 2 + math.sin(a1) * h / 2,
                  x + w / 2 + math.cos(a2) * w / 2, y + h / 2 + math.sin(a2) * h / 2, 2, color)
              end
            elseif o.gid then
              drawTile(surface, self.file, data, o.gid, x, y - h, w, h)
            elseif w > 0 or h > 0 then
              gpu.fill(surface, x, y, w, h, "#7fb2ff30")
              gpu.outline(surface, x, y, w, h, 2, color)
            else
              gpu.circle(surface, x, y, 5, 2, color)
            end
          end
          if chosen[o.id] then
            local x1, y1, x2, y2 = self:objectRect(data, o, layer)
            local sx1, sy1 = self:toScreen(x1, y1)
            local sx2, sy2 = self:toScreen(x2, y2)
            gpu.outline(surface, sx1 - 2, sy1 - 2, sx2 - sx1 + 4, sy2 - sy1 + 4, 2, "accent")
          end
        end
      end
    end
    local d = self.drag
    if d and (d.kind == "box" or d.kind == "place") then
      local x1, y1 = self:toScreen(math.min(d.from[1], d.to[1]), math.min(d.from[2], d.to[2]))
      local x2, y2 = self:toScreen(math.max(d.from[1], d.to[1]), math.max(d.from[2], d.to[2]))
      gpu.outline(surface, x1, y1, x2 - x1, y2 - y1, d.kind == "box" and 1 or 2, "accent")
    elseif tile.onObjects() and tile.tool() == "place" and self.place then
      local x, y = self:toScreen(self.place[1], self.place[2])
      gpu.circle(surface, x, y, 5, 2, "accent")
    end
  end

  self.x, self.y, self.zoom = wantX, wantY, wantZoom

  -- a line at the foot: the cell under the pointer, its tile in the chosen layer, and the layer
  local font = draw.font("ui")
  local layer = data and tile.layer(self.file)
  if data and self.hover then
    local c, r = self.hover[1], self.hover[2]
    local text = ("%d, %d"):format(c, r)
    if layer and layer.type == "tilelayer" and tile.editable(layer) then
      local gid = tile.gidAt(layer, c, r)
      local ts, id
      if gid and gid ~= 0 then
        ts, id = tile.tilesetOf(data, gid)
      end
      text = text .. (ts and ("   %s %d"):format(ts.name, id) or gid and "   empty" or "")
    end
    gpu.text(surface, font, text .. (layer and ("   in %s"):format(layer.name) or ""), 12, h - 22, 13, "textDim")
  end

  local message = self.error or runners.down or nil
  if not self.file then
    message = project.folder() == "" and "No project is open." or "No map is open. The files panel's New makes one, in maps/."
  elseif not data then
    message = (project.file(self.file) or {}).error or (self.file .. " does not load.")
  elseif runners.loveMissing() then
    message = "The map shows once LÖVE is downloaded: the Game bar's button downloads it."
  elseif layer and layer.type == "objectgroup" and tile.tool() == "place" and not tile.node() then
    message = "Place puts a node file: choose one in the palette's Nodes tab."
  elseif layer and not tile.editable(layer) then
    message = ("The layer %s is not one that the Tile workspace edits: its data is not a Lua list."):format(layer.name)
  elseif layer and tile.isMarked("locked", self.file, layer.id) then
    message = ("The layer %s is locked: its lock in the layers panel unlocks it."):format(layer.name)
  end
  if message then
    local y = 12
    for line in (tostring(message) .. "\n"):gmatch("(.-)\n") do
      gpu.text(surface, font, line, 12, y, 13, self.error and "error" or "textDim")
      y = y + 18
    end
  end
end

-- What a press of the first button does with the tool, at a cell.
function MapView:act(c, r, shift)
  local path = assert(self.file)
  local tool = tile.tool()
  local stamp = tile.stamp()
  if tool == "brush" and stamp then
    tile.put(path, tile.stampCells(stamp, c, r), "Paint", "stroke" .. strokes)
  elseif tool == "erase" then
    tile.put(path, { { c, r, 0 } }, "Erase", "stroke" .. strokes)
  elseif tool == "fill" then
    local layer = tile.layer(path)
    if layer and layer.type == "tilelayer" and tile.editable(layer) then
      tile.put(path, tile.fillCells(layer, c, r, stamp), stamp and "Fill" or "Erase")
    end
  end
end

function MapView:pointer(event)
  local x, y = event.x / self.scale, event.y / self.scale
  local c, r = self:cellAt(x, y)
  local kind = event.type
  local data = tile.data(self.file)
  if data and tile.onObjects() and kind ~= "wheel" and not (kind == "pointerDown" and (event.button == 2 or event.button == 1 and event.alt))
    and not (self.drag and self.drag.kind == "pan") then
    self:objectPointer(event, x, y, data)
    self.hover = c and { c, r } or nil
    self.panel:redraw()
    return
  end
  if kind == "pointerDown" then
    if event.button == 2 or (event.button == 1 and event.alt) then
      self.drag = { kind = "pan", startX = x, startY = y, viewX = self.x, viewY = self.y }
    elseif not c then
      return
    elseif event.button == 3 or (event.button == 1 and tile.tool() == "pick") then
      -- a right click picks with every tool, and a drag picks a rectangle (DESIGN 13.10)
      self.drag = { kind = "pick", from = { c, r }, to = { c, r } }
    elseif event.button == 1 and tile.tool() == "rectangle" then
      self.drag = { kind = "rectangle", from = { c, r }, to = { c, r } }
    elseif event.button == 1 then
      strokes = strokes + 1
      self.drag = { kind = "paint", last = { c, r } }
      self:act(c, r, event.shift)
    end
  elseif kind == "pointerMove" then
    local d = self.drag
    if d and d.kind == "pan" then
      self.x = d.viewX - (x - d.startX) / self.zoom
      self.y = d.viewY - (y - d.startY) / self.zoom
      self:sync()
    elseif d and c and (d.kind == "pick" or d.kind == "rectangle") then
      d.to = { c, r }
    elseif d and c and d.kind == "paint" and (d.last[1] ~= c or d.last[2] ~= r) and tile.tool() ~= "fill" then
      d.last = { c, r }
      self:act(c, r, event.shift)
    end
    self.hover = c and { c, r } or nil
  elseif kind == "pointerUp" then
    local d = self.drag
    self.drag = nil
    if d and d.kind == "pick" then
      local layer = tile.layer(assert(self.file))
      local pc, pr, columns, rows = span(d.from, d.to)
      if layer and layer.type == "tilelayer" and tile.editable(layer) then
        tile.setStamp(tile.pickStamp(layer, pc, pr, columns, rows))
      end
    elseif d and d.kind == "rectangle" and tile.stamp() then
      local rc, rr, columns, rows = span(d.from, d.to)
      tile.put(assert(self.file), tile.stampCells(assert(tile.stamp()), rc, rr, columns, rows), "Fill rectangle")
    end
  elseif kind == "wheel" then
    local wx, wy = self:toWorld(x, y)
    local factor = (event.scrollY or 0) > 0 and 1.25 or 0.8
    self.zoom = math.max(0.05, math.min(32, self.zoom * factor))
    self.x, self.y = wx - x / self.zoom, wy - y / self.zoom
    self:sync()
  end
  self.panel:redraw()
end

-- Select and Place on an object layer (DESIGN 13.10). Objects go where the pointer puts them, and with Ctrl at the nearest corner or
-- middle of a cell, as the owner chose.
function MapView:objectPointer(event, x, y, data)
  local path = assert(self.file)
  local kind = event.type
  local wx, wy = self:toWorld(x, y)
  local tool = tile.tool()
  if kind == "pointerDown" and event.button == 1 then
    if tool == "place" then
      if tile.node() then
        self.drag = { kind = "place", from = { wx, wy }, to = { wx, wy }, startX = x, startY = y }
      end
      return
    end
    local o, layer = self:objectAt(x, y)
    local chosen = tile.chosen(path)
    if o then
      local has = false
      for _, id in ipairs(chosen) do
        has = has or id == o.id
      end
      if event.shift then
        local out = {}
        for _, id in ipairs(chosen) do
          if id ~= o.id then
            out[#out + 1] = id
          end
        end
        if not has then
          out[#out + 1] = o.id
        end
        tile.choose(path, out)
        return
      end
      if not has then
        tile.chooseObjectLayer(path, assert(layer).id)
        chosen = { o.id }
        tile.choose(path, chosen)
      end
      strokes = strokes + 1
      local starts = {}
      for _, id in ipairs(chosen) do
        local each = tile.objectById(data, id)
        if each then
          starts[#starts + 1] = { id, each.x, each.y }
        end
      end
      self.drag = { kind = "move", fromX = wx, fromY = wy, starts = starts, lead = o, n = strokes }
    else
      self.drag = { kind = "box", from = { wx, wy }, to = { wx, wy }, shift = event.shift }
    end
  elseif kind == "pointerMove" then
    local d = self.drag
    self.place = { wx, wy }
    if event.ctrl then
      self.place = { snap(data, wx, wy) }
    end
    if d and (d.kind == "box" or d.kind == "place") then
      d.to = { wx, wy }
    elseif d and d.kind == "move" then
      local dx, dy = wx - d.fromX, wy - d.fromY
      if event.ctrl then
        -- the object under the pointer goes to the nearest corner or middle, and the others keep their places beside it
        local lx, ly
        for _, st in ipairs(d.starts) do
          if st[1] == d.lead.id then
            lx, ly = st[2], st[3]
          end
        end
        if lx then
          local sx, sy = snap(data, lx + dx, ly + dy)
          dx, dy = sx - lx, sy - ly
        end
      end
      local places = {}
      for i, st in ipairs(d.starts) do
        places[i] = { st[1], st[2] + dx, st[3] + dy }
      end
      tile.placeObjects(path, places, "move" .. d.n)
    end
  elseif kind == "pointerUp" then
    local d = self.drag
    self.drag = nil
    if d and d.kind == "box" then
      local x1, y1 = math.min(d.from[1], d.to[1]), math.min(d.from[2], d.to[2])
      local x2, y2 = math.max(d.from[1], d.to[1]), math.max(d.from[2], d.to[2])
      local ids = d.shift and tile.chosen(path) or {}
      for _, e in ipairs(self:objects()) do
        local a1, b1, a2, b2 = self:objectRect(data, e.object, e.layer)
        if a1 <= x2 and a2 >= x1 and b1 <= y2 and b2 >= y1 then
          ids[#ids + 1] = e.object.id
        end
      end
      tile.choose(path, ids)
    elseif d and d.kind == "place" then
      local fx, fy, tx, ty = d.from[1], d.from[2], d.to[1], d.to[2]
      if event.ctrl then
        fx, fy = snap(data, fx, fy)
        tx, ty = snap(data, tx, ty)
      end
      local layer = tile.layer(path)
      local ox, oy = (data.offsetx or 0) + (layer and layer.offsetx or 0), (data.offsety or 0) + (layer and layer.offsety or 0)
      -- a drag of a few pixels on the screen is a click, which puts a point
      if math.abs(x - d.startX) + math.abs(y - d.startY) < 4 then
        tile.addObject(path, assert(tile.node()), fx - ox, fy - oy)
      else
        tile.addObject(path, assert(tile.node()), math.min(fx, tx) - ox, math.min(fy, ty) - oy, math.abs(tx - fx), math.abs(ty - fy))
      end
    end
  end
end

function MapView.create(panel, saved, version)
  local self = setmetatable({
    panel = panel, id = runners.newViewId(), x = -40, y = -40, zoom = 1, width = 0, height = 0, scale = 1, nodes = {}, byPath = {},
  }, MapView)
  if version == STATE_VERSION and type(saved) == "table" then
    self.file = type(saved.file) == "string" and saved.file or nil
    self.x, self.y, self.zoom = saved.x or self.x, saved.y or self.y, saved.zoom or 1
    self.fitLater = saved.x == nil
  end
  if self.file and not tile.data(self.file) then
    self.file = nil
  end
  views[panel] = self
  self:title()
  return self
end

function MapView:event(event)
  local kind = event.type
  if kind == "focused" then
    tile.setMap(self.file)
  elseif kind == "pointerDown" or kind == "pointerMove" or kind == "pointerUp" or kind == "wheel" then
    self:pointer(event)
  elseif kind == "pointerLeave" then
    self.hover = nil
    self.panel:redraw()
  end
end

function MapView:saveState()
  -- objects is not read back: a test reads how many objects' instances the preview drew
  local objects = 0
  for _, n in ipairs(self.nodes) do
    objects = objects + (n.path:match("^o%d+$") and 1 or 0)
  end
  return { file = self.file, x = self.x, y = self.y, zoom = self.zoom, objects = objects }
end

function MapView:save()
  if self.file and not project.saveFile(self.file) then
    return nil, self.file .. " is not saved"
  end
  return true
end

function MapView:destroy()
  runners.setView(self.id, nil)
  self:dropImage()
  views[self.panel] = nil
  -- a map still unsaved when its view closes was discarded, as OpenECS asks first (DESIGN 13.6), unless another view shows it
  if self.file then
    for _, other in pairs(views) do
      if other.file == self.file then
        return
      end
    end
    project.discard(self.file)
    if tile.map() == self.file then
      tile.setMap(nil)
    end
  end
end

ecs.panel.registerType({
  name = "map",
  title = "Map view",
  open = "onlr.showMapView",
  surface = "gpu",
  stateVersion = STATE_VERSION,
  create = MapView.create,
  draw = MapView.draw,
  event = MapView.event,
  saveState = MapView.saveState,
  save = MapView.save,
  destroy = MapView.destroy,
})

-- The preview's frames of the map views, as the node views take theirs (DESIGN 12.4).
runners.viewListeners[#runners.viewListeners + 1] = function(kind, message, block, size)
  for _, view in pairs(views) do
    if kind == "down" then
      view.panel:redraw()
    elseif view.id == message.view and not message.live then
      if kind == "frame" then
        if not block or type(message.width) ~= "number" or type(message.height) ~= "number" or size ~= message.width * message.height * 4 then
          return
        end
        if view.image then
          local iw, ih = view.image:size()
          if iw ~= message.width or ih ~= message.height then
            view:dropImage()
          end
        end
        local failure
        if view.image then
          local _, why = view.image:update(block)
          failure = why
        else
          view.image, failure = gpu.texture(message.width, message.height, block)
        end
        if failure and failure ~= "" then
          view.error = "The map view cannot show the frame: " .. failure
          view.panel:redraw()
          return
        end
        view.frame = {
          x = message.x, y = message.y, zoom = message.zoom / view.scale,
          width = message.width / view.scale, height = message.height / view.scale,
        }
        view.error = nil
        view.panel:redraw()
      elseif kind == "bounds" and message.nodes then
        -- the bounds of every node that it drew, which name the objects' instances, o and the object's id (DESIGN 12.3)
        view.nodes, view.byPath = message.nodes, {}
        for _, n in ipairs(view.nodes) do
          view.byPath[n.path] = n
        end
        view.panel:redraw()
      elseif kind == "bounds" and message.changed then
        for _, n in ipairs(message.changed) do
          local old = view.byPath[n.path]
          for i, each in ipairs(view.nodes) do
            if each == old then
              view.nodes[i] = n
            end
          end
          view.byPath[n.path] = n
        end
        view.panel:redraw()
      elseif kind == "error" then
        view.error = tostring(message.message)
        view:dropImage()
        view.nodes, view.byPath = {}, {}
        view.panel:redraw()
      end
    end
  end
end

-- What changes the views: the project, its changes, the layers' marks, and a map that is renamed or goes.
ecs.event.subscribe("onlr.opened", function()
  for _, view in pairs(views) do
    if not view.file or not tile.data(view.file) then
      view:show(nil)
    else
      view:sync()
    end
  end
end)
ecs.event.subscribe("onlr.closed", function()
  for _, view in pairs(views) do
    view:show(nil)
  end
end)
ecs.event.subscribe("onlr.changed", function()
  for _, view in pairs(views) do
    local file = view.file and project.file(view.file)
    if view.file and (not file or file.missing) then
      view:show(nil)
    end
    view:title()
    view:sync()
    view.panel:redraw()
  end
end)
ecs.event.subscribe("onlr.saved", function()
  for _, view in pairs(views) do
    view:title()
  end
end)
for _, name in ipairs({ "onlr.tile", "onlr.settings" }) do
  ecs.event.subscribe(name, function()
    for _, view in pairs(views) do
      view:sync()
      view.panel:redraw()
    end
  end)
end
ecs.event.subscribe("onlr.renamed", function(_, value)
  for _, view in pairs(views) do
    if view.file and (view.file == value.from or view.file:sub(1, #value.from + 1) == value.from .. "/") then
      view.file = value.to .. view.file:sub(#value.from + 1)
      view:title()
      view:sync()
    end
  end
end)

-- The pictures of node files that the palette's Nodes tab shows: each a small view of the preview, framed on its nodes' bounds once
-- they come (DESIGN 12.3, 13.10), drawn as the node view draws them, without its marks.
local THUMB = 88
local thumbs = {} ---@type table<string, { id: integer, image: gpu.texture?, size: integer, x: number, y: number, zoom: number, framed: string? }>

local function thumbView(path, t)
  runners.setView(t.id, {
    path = path, x = t.x, y = t.y, zoom = t.zoom, width = t.size, height = t.size, chosen = {}, hidden = {},
    overlays = { marks = false, motion = false, gizmos = false, grid = false, frame = false },
  })
end

-- The picture of a node file, asked of the preview the first time, at a size in pixels.
local function thumbOf(path, size)
  local t = thumbs[path]
  if not t then
    t = { id = runners.newViewId(), size = size, x = -size / 2, y = -size / 2, zoom = 1 }
    thumbs[path] = t
    thumbView(path, t)
  elseif t.size ~= size then
    t.size, t.framed = size, nil
    thumbView(path, t)
  end
  return t
end

local function forgetThumbs()
  for _, t in pairs(thumbs) do
    runners.setView(t.id, nil)
    if t.image then
      t.image:free()
    end
  end
  thumbs = {}
end

runners.viewListeners[#runners.viewListeners + 1] = function(kind, message, block, size)
  for path, t in pairs(thumbs) do
    if t.id == message.view and not message.live then
      if kind == "frame" and block and size == (message.width or 0) * (message.height or 0) * 4 then
        if t.image then
          local iw, ih = t.image:size()
          if iw ~= message.width or ih ~= message.height then
            t.image:free()
            t.image = nil
          end
        end
        if t.image then
          t.image:update(block)
        else
          t.image = gpu.texture(message.width, message.height, block)
        end
        for _, p in pairs(palettes) do
          p.panel:redraw()
        end
      elseif kind == "bounds" and message.nodes then
        -- the rectangle around every node's bounds in the world frames the picture, with a margin
        local x1, y1, x2, y2
        for _, n in ipairs(message.nodes) do
          local pl, r = n.place, n.rect
          if r then
            for _, c in ipairs({ { r[1], r[2] }, { r[1] + r[3], r[2] }, { r[1], r[2] + r[4] }, { r[1] + r[3], r[2] + r[4] } }) do
              local wx, wy = pl[1] * c[1] + pl[3] * c[2] + pl[5], pl[2] * c[1] + pl[4] * c[2] + pl[6]
              x1, y1 = math.min(x1 or wx, wx), math.min(y1 or wy, wy)
              x2, y2 = math.max(x2 or wx, wx), math.max(y2 or wy, wy)
            end
          end
        end
        x1, y1, x2, y2 = x1 or -16, y1 or -16, x2 or 16, y2 or 16
        local key = ("%g %g %g %g"):format(x1, y1, x2, y2)
        if t.framed ~= key then
          t.framed = key
          local w, h = math.max(1, x2 - x1), math.max(1, y2 - y1)
          t.zoom = math.min(t.size / w, t.size / h) * 0.85
          t.x, t.y = (x1 + x2) / 2 - t.size / 2 / t.zoom, (y1 + y2) / 2 - t.size / 2 / t.zoom
          thumbView(path, t)
        end
      end
    end
  end
end

for _, name in ipairs({ "onlr.opened", "onlr.closed" }) do
  ecs.event.subscribe(name, forgetThumbs)
end
ecs.event.subscribe("onlr.renamed", forgetThumbs)

-- The palette

---The palette: the chosen tileset of the Tile workspace's map, whose tiles a click chooses as the stamp, and a drag a rectangle of
---them; Shift adds to the tiles that the inspector shows (DESIGN 13.10).
---@class onlr.editor.Palette
---@field panel ecs.Panel
---@field zoom number
---@field scrollX number
---@field scrollY number
---@field drag table?
---@field scale number
local Palette = {}
Palette.__index = Palette


function Palette.create(panel)
  local self = setmetatable({ panel = panel, zoom = 2, scrollX = 0, scrollY = 0, nodeScroll = 0, scale = 1, width = 0, height = 0 }, Palette)
  palettes[panel] = self
  return self
end

-- The map, its tileset and that tileset's texture, or nil and why there is none.
function Palette:tileset()
  local path = tile.map()
  local data = tile.data(path)
  if not data then
    return nil, "The palette shows the tiles of the map whose view had the focus last."
  end
  local i = tile.tilesetIndex(path)
  local ts = i and data.tilesets[i]
  if not ts then
    return nil, "The map has no tileset. The bar's New tileset makes one from an image of the project."
  end
  if not ts.image then
    return nil, ("The tileset %s is a collection of images, which the palette does not show."):format(ts.name)
  end
  local t = textureOf(tile.imagePath(assert(path), ts))
  if not t.texture then
    return nil, ("%s: %s"):format(tile.imagePath(assert(path), ts), tostring(t.error))
  end
  return path, ts, t, i
end

-- The tile at a point of the panel, by its id, or nil.
function Palette:tileAt(sx, sy)
  local _, ts = self:tileset()
  if type(ts) ~= "table" then
    return nil
  end
  local px, py = (sx + self.scrollX) / self.zoom, (sy + self.scrollY) / self.zoom
  local columns = math.max(1, ts.columns or 1)
  local c = math.floor((px - (ts.margin or 0)) / (ts.tilewidth + (ts.spacing or 0)))
  local r = math.floor((py - (ts.margin or 0)) / (ts.tileheight + (ts.spacing or 0)))
  local rows = math.ceil((ts.tilecount or 0) / columns)
  if c < 0 or r < 0 or c >= columns or r >= rows then
    return nil
  end
  return r * columns + c, c, r
end

-- The Nodes tab's grid: each node file of the project, its picture over its name, by its place in the grid.
function Palette:nodeCells()
  local cell = THUMB + 16
  local columns = math.max(1, math.floor((self.width - 8) / cell))
  local out = {}
  for i, path in ipairs(project.nodeFiles()) do
    local c, r = (i - 1) % columns, math.floor((i - 1) / columns)
    out[i] = { path = path, x = 8 + c * cell, y = 8 + r * (cell + 18) - self.nodeScroll, w = cell - 8, h = cell + 10 }
  end
  return out
end

function Palette:drawNodes(surface)
  local font = draw.font("ui")
  for _, n in ipairs(self:nodeCells()) do
    if n.y + n.h > 0 and n.y < self.height then
      local t = thumbOf(n.path, math.floor(THUMB * self.scale))
      gpu.fill(surface, n.x, n.y, n.w, n.w, "background")
      if t.image then
        gpu.image(surface, t.image, n.x + (n.w - THUMB) / 2, n.y + (n.w - THUMB) / 2, THUMB, THUMB)
      end
      if tile.node() == n.path then
        gpu.outline(surface, n.x, n.y, n.w, n.h + 8, 2, "accent")
      end
      local name = n.path:match("([^/]*)%.lua$") or n.path
      gpu.text(surface, font, name, n.x + 2, n.y + n.w + 2, 12, tile.node() == n.path and "accent" or "text")
    end
  end
  if #project.nodeFiles() == 0 then
    gpu.text(surface, font, "The project has no node file.", 12, 12, 13, "textDim")
  end
end

function Palette:draw(surface)
  self.width, self.height, self.scale = surface.width / surface.scale, surface.height / surface.scale, surface.scale
  gpu.clear(surface, "panel")
  if tile.paletteTab() == "nodes" then
    self:drawNodes(surface)
    return
  end
  local path, ts, t = self:tileset()
  if not path then
    gpu.text(surface, draw.font("ui"), tostring(ts), 12, 12, 13, "textDim")
    return
  end
  local data = assert(tile.data(path))
  if not self.zoomed then
    -- until the user zooms, the tileset is as large as whole steps let it fit the panel's width, at most 4 times its size
    self.zoom = math.max(1, math.min(4, math.floor(self.width / math.max(1, assert(t).width))))
  end
  local z = self.zoom
  t = assert(t)
  gpu.image(surface, t.texture, -self.scrollX, -self.scrollY, t.width * z, t.height * z)
  -- the stamp's tiles, when they are of this tileset, and the tiles that the inspector shows
  local stamp = tile.stamp()
  local function mark(id, color, thickness)
    local x, y, w, h = tileRect(ts, id)
    gpu.outline(surface, x * z - self.scrollX, y * z - self.scrollY, w * z, h * z, thickness, color)
  end
  local inspected = tile.inspected()
  if inspected.kind == "tiles" and data.tilesets[inspected.tileset] == ts then
    for _, id in ipairs(inspected.ids or {}) do
      mark(id, "accent", 1)
    end
  end
  for _, gid in ipairs(stamp and stamp.gids or {}) do
    local other, id = tile.tilesetOf(data, gid)
    if other == ts then
      mark(id, "accent", 2)
    end
  end
  local d = self.drag
  if d and d.to then
    local columns = math.max(1, ts.columns or 1)
    local c0, r0 = math.min(d.from[1], d.to[1]), math.min(d.from[2], d.to[2])
    local c1, r1 = math.max(d.from[1], d.to[1]), math.max(d.from[2], d.to[2])
    for r = r0, r1 do
      for c = c0, c1 do
        mark(r * columns + c, "accent", 2)
      end
    end
  end
end

-- Chooses the tiles of a rectangle as the stamp, and shows them in the inspector; with Shift, adds them to the tiles that it shows.
function Palette:choose(from, to, shift)
  local path, ts, _, index = self:tileset()
  if not path then
    return
  end
  local columns = math.max(1, ts.columns or 1)
  local c0, r0 = math.min(from[1], to[1]), math.min(from[2], to[2])
  local c1, r1 = math.max(from[1], to[1]), math.max(from[2], to[2])
  local gids, ids = {}, {}
  for r = r0, r1 do
    for c = c0, c1 do
      local id = r * columns + c
      gids[#gids + 1] = id < (ts.tilecount or 0) and ts.firstgid + id or 0
      ids[#ids + 1] = id
    end
  end
  local inspected = tile.inspected()
  if shift and inspected.kind == "tiles" and inspected.tileset == index then
    local seen = {}
    for _, id in ipairs(inspected.ids) do
      seen[id] = true
    end
    local all = {}
    for i, id in ipairs(inspected.ids) do
      all[i] = id
    end
    for _, id in ipairs(ids) do
      if not seen[id] then
        all[#all + 1] = id
      end
    end
    ids = all
  end
  tile.inspect({ kind = "tiles", tileset = index, ids = ids })
  tile.setStamp({ width = c1 - c0 + 1, height = r1 - r0 + 1, gids = gids })
end

function Palette:event(event)
  local kind = event.type
  local x, y = (event.x or 0) / self.scale, (event.y or 0) / self.scale
  if tile.paletteTab() == "nodes" then
    -- a click chooses the node file that Place puts, and the wheel scrolls
    if kind == "pointerDown" and event.button == 1 then
      for _, n in ipairs(self:nodeCells()) do
        if x >= n.x and x <= n.x + n.w and y >= n.y and y <= n.y + n.h + 8 then
          tile.setNode(n.path)
        end
      end
    elseif kind == "wheel" then
      self.nodeScroll = math.max(0, self.nodeScroll - (event.scrollY or 0) * 40)
    else
      return
    end
    self.panel:redraw()
    return
  end
  if kind == "pointerDown" and (event.button == 2 or event.button == 1 and event.alt) then
    self.drag = { kind = "pan", startX = x, startY = y, scrollX = self.scrollX, scrollY = self.scrollY }
  elseif kind == "pointerDown" and event.button == 1 then
    local id, c, r = self:tileAt(x, y)
    if id then
      self.drag = { from = { c, r }, to = { c, r }, shift = event.shift }
    end
  elseif kind == "pointerMove" and self.drag then
    local d = assert(self.drag)
    if d.kind == "pan" then
      self.scrollX, self.scrollY = d.scrollX - (x - d.startX), d.scrollY - (y - d.startY)
    else
      local id, c, r = self:tileAt(x, y)
      if id then
        d.to = { c, r }
      end
    end
  elseif kind == "pointerUp" and self.drag then
    local d = assert(self.drag)
    self.drag = nil
    if d.from then
      self:choose(d.from, d.to, d.shift)
    end
  elseif kind == "wheel" then
    if event.ctrl then
      -- Ctrl and the wheel zoom around the pointer, by whole steps, so the pixels stay sharp
      local px, py = (x + self.scrollX) / self.zoom, (y + self.scrollY) / self.zoom
      self.zoom = math.max(1, math.min(8, self.zoom + ((event.scrollY or 0) > 0 and 1 or -1)))
      self.zoomed = true
      self.scrollX, self.scrollY = px * self.zoom - x, py * self.zoom - y
    else
      self.scrollY = math.max(0, self.scrollY - (event.scrollY or 0) * 40)
      self.scrollX = math.max(0, self.scrollX - (event.scrollX or 0) * 40)
    end
  else
    return
  end
  self.panel:redraw()
end

function Palette:saveState()
  -- the node files' cells are not read back; a test finds them here
  local cells = {}
  if tile.paletteTab() == "nodes" then
    for _, n in ipairs(self:nodeCells()) do
      cells[n.path] = { x = n.x + n.w / 2, y = n.y + n.w / 2 }
    end
  end
  return { zoom = self.zoomed and self.zoom or nil, nodes = cells }
end

function Palette:destroy()
  palettes[self.panel] = nil
end

ecs.panel.registerType({
  name = "palette",
  title = "Palette",
  open = "onlr.showPalette",
  surface = "gpu",
  redrawOn = { "onlr.tile", "onlr.changed", "onlr.opened", "onlr.closed", "onlr.disk", "onlr.renamed" },
  create = function(panel, saved)
    local self = Palette.create(panel)
    if type(saved) == "table" and type(saved.zoom) == "number" then
      self.zoom, self.zoomed = saved.zoom, true
    end
    return self
  end,
  draw = Palette.draw,
  event = Palette.event,
  saveState = Palette.saveState,
  destroy = Palette.destroy,
})

-- Opening maps

-- The Tile workspace, by its name in the preset (DESIGN 13.1).
local WORKSPACE = "Tile"

local part = {}

---Opens a map in a map view, or shows the view that has it, which shows its workspace: an empty view shows it, else a new one opens as
---a tab beside another map view, else in the Tile workspace (DESIGN 13.10).
---@param path string
function part.openFile(path)
  local target
  for _, view in pairs(views) do
    if view.file == path then
      ecs.layout.focus(view.panel)
      tile.setMap(path)
      return
    end
    target = target or view
  end
  for _, view in pairs(views) do
    if not view.file then
      view:show(path)
      ecs.layout.focus(view.panel)
      tile.setMap(path)
      return
    end
  end
  local panel = target and target.panel
  if not panel then
    for i = 1, 10 do
      if ecs.workspace.getName(i) == WORKSPACE then
        ecs.workspace.switch(i)
      end
    end
    panel = ecs.layout.getFocus()
  end
  ecs.layout.open("onlr.map", { file = path }, panel, panel and "center" or nil)
  tile.setMap(path)
end

---The map views, for a test.
function part.views()
  return views
end

return part
