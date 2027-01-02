-- Painting tiles (DESIGN 13.10): the tile tools, which act in the node view on the chosen node's onlr.grid, the stamp that they put,
-- the palette's tileset and the tiles that its inspector shows, and the edits: of a grid's cells, which go through the project as any
-- value of a component does, and of a tileset, a file of the editor's as a node file is, so Undo, Save and the node views follow both
-- (DESIGN 11.7, 13.6). The panels are in tilepanels.lua and palette.lua, and the tools' pointer in nodeview.lua.

local ecs = require("ecs")
local draw = require("draw")
local gpu = require("gpu")
local ffi = require("ffi")
local project = require("project")
local shared = require("shared")
local resolve = require("resolve")
local drawings = require("drawings")

local tile = {}

-- The tools, in the order of the Tiles bar, and their keys (DESIGN 13.10): Brush puts the stamp, Erase takes tiles, Fill fills the
-- cells alike that touch, Rectangle fills a dragged rectangle with the stamp, and Pick takes the tiles under the pointer as the stamp.
-- B and I start painting; E, F and R are these tools only while one of them is chosen, and the node view's Turn, Frame and Scale else.
tile.TOOLS = {
  { id = "brush", icon = "onlr.brush", label = "Brush", key = "B", tooltip = "Paint tiles onto the selected grid" },
  { id = "erase", icon = "onlr.erase", label = "Erase", key = "E", tooltip = "Erase tiles from the grid" },
  { id = "fill", icon = "onlr.fill", label = "Fill", key = "F", tooltip = "Flood-fill contiguous matching cells" },
  { id = "rectangle", icon = "rect", label = "Rectangle", key = "R", tooltip = "Fill a dragged rectangle with the stamp" },
  { id = "pick", icon = "onlr.pick", label = "Pick", key = "I", tooltip = "Sample tiles from the grid (right-click also picks)" },
}
local IS_TOOL = {}
for _, t in ipairs(tile.TOOLS) do
  IS_TOOL[t.id] = true
end

---@class onlr.editor.Stamp the tiles that the tools put: a rectangle of cells' texts, row after row, "0" for none (DESIGN 11.7)
---@field width integer
---@field height integer
---@field cells string[]
---@field tileset string? the tileset whose tiles they are

local state = {
  stamp = nil, ---@type onlr.editor.Stamp?
  tileset = nil, ---@type string? the palette's tileset, which it shows and its inspector edits
  chosen = {}, ---@type integer[] the tiles of the palette's tileset that its inspector shows, by their numbers from 1
  stroke = 0, ---@type integer which stroke of a tool an edit is of, so a stroke is one change
  pickingAnim = nil, ---@type { path: string, tile: integer }? active animation frame pick target in Palette
}

ecs.event.declare("tile", "The tile tools' state changed: the stamp, the palette's tileset or its chosen tiles (DESIGN 13.10)")

local function changed()
  ecs.event.emit("onlr.tile")
end

---Whether a tool is a tile tool.
---@param id string?
function tile.isTool(id)
  return IS_TOOL[id or ""] == true
end

---The tile tool that is chosen, or nil while another of the node view's tools is.
---@return string?
function tile.tool()
  local t = project.tool()
  return IS_TOOL[t] and t or nil
end

---Chooses a tile tool, or leaves painting with nil, which gives the move tool.
---@param id string?
function tile.setTool(id)
  if id == nil then
    state.pickingAnim = nil
  end
  project.setTool(id or "move")
  changed()
end

-- Images

-- Images as the panels draw them, by their path in the project: made once, and again when the file changes on disk.
local textures = {} ---@type table<string, { texture: gpu.texture?, raw: any, thumbs: table<string, draw.image>?, width: integer, height: integer, drawing: onlr.Drawing?, error: string? }>

local function freeTexture(kept)
  if kept.texture then
    kept.texture:free()
  end
  for _, img in pairs(kept.thumbs or {}) do
    img:free()
  end
end

-- An image file's own pixels, ARGB, with what an Aseprite file holds beside them (DESIGN 6.9); nil and why when it cannot be read.
---@return any raw
---@return integer|string width or why
---@return integer height
---@return onlr.Drawing? drawing
local function pixelsOf(path)
  local file = project.folder() .. path
  if drawings.is(file) then
    local drawing, pixels, w, h = drawings.read(file)
    if not drawing then
      return nil, pixels, 0
    end
    local raw = ffi.new("uint32_t[?]", w * h)
    for i = 0, w * h - 1 do
      raw[i] = pixels[i * 4 + 3] * 0x1000000 + pixels[i * 4] * 0x10000 + pixels[i * 4 + 1] * 0x100 + pixels[i * 4 + 2]
    end
    return raw, w, h, drawing
  end
  local loaded, why = require("image").load(file, 1)
  if not loaded then
    return nil, why or "it cannot be read", 0
  end
  local w, h = draw.imageSize(loaded)
  local raw = ffi.new("uint32_t[?]", w * h)
  ffi.copy(raw, draw.imagePixels(loaded), w * h * 4)
  draw.freeImage(loaded)
  return raw, w, h
end

---A texture of an image of the project, its colours multiplied by its alpha, as gpu takes them, plus raw ARGB pixels for tile thumbnails.
---@param path string
function tile.texture(path)
  local kept = textures[path]
  if kept then
    return kept
  end
  local raw, w, h, drawing = pixelsOf(path)
  if not raw then
    kept = { width = 0, height = 0, error = w --[[@as string]] }
  else ---@cast w integer
    local n = w * h
    local out = ffi.new("uint32_t[?]", n)
    ffi.copy(out, raw, n * 4)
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
    local texture, failure = gpu.texture(w, h, out)
    -- the palette draws the tiles at whole steps of their pixels, each a sharp square, as LÖVE's "nearest" filter (DESIGN 13.10)
    if texture then
      gpu.setTextureFilter(texture, "nearest")
    end
    kept = { texture = texture, raw = raw, thumbs = {}, width = w, height = h, drawing = drawing, error = (not texture) and failure or nil }
  end
  textures[path] = kept
  return kept
end

---A nearest-neighbor scaled draw.image thumbnail for a single tile in a tileset (cached per tileset geometry).
---@param ts onlr.editor.Tileset?
---@param tileId integer
---@param size integer?
---@return draw.image?
function tile.thumb(ts, tileId, size)
  if not ts or not ts.texture or not ts.texture.raw or tileId < 1 or tileId > ts.count then
    return nil
  end
  size = size or 20
  local tex = ts.texture
  local thumbs = tex.thumbs
  if not thumbs then
    thumbs = {}
    tex.thumbs = thumbs
  end
  local key = ("%d:%d:%d:%d:%d:%d"):format(tileId, size, ts.tileWidth, ts.tileHeight, ts.margin, ts.spacing)
  if thumbs[key] then
    return thumbs[key]
  end
  local sx, sy, tw, th = tile.tileRect(ts, tileId)
  if tw < 1 or th < 1 or tex.width < 1 or tex.height < 1 then
    return nil
  end
  local scale = math.min(size / tw, size / th)
  local dw = math.max(1, math.floor(tw * scale + 0.5))
  local dh = math.max(1, math.floor(th * scale + 0.5))
  local ox = math.floor((size - dw) / 2)
  local oy = math.floor((size - dh) / 2)
  local buf = ffi.new("uint32_t[?]", size * size)
  local raw = tex.raw
  local iw, ih = tex.width, tex.height
  for py = 0, dh - 1 do
    local srcY = sy + math.min(th - 1, math.floor(py * th / dh))
    if srcY >= 0 and srcY < ih then
      local dstRow = (oy + py) * size + ox
      local srcRow = srcY * iw
      for px = 0, dw - 1 do
        local srcX = sx + math.min(tw - 1, math.floor(px * tw / dw))
        if srcX >= 0 and srcX < iw then
          buf[dstRow + px] = raw[srcRow + srcX]
        end
      end
    end
  end
  local img = draw.newImage(size, size, buf)
  if img then
    thumbs[key] = img
  end
  return img
end

ecs.event.subscribe("onlr.disk", function(_, value)
  local kept = value and textures[value.path]
  if kept then
    freeTexture(kept)
    textures[value.path] = nil
  end
end)

local function clearSession()
  state.pickingAnim = nil
  for k, kept in pairs(textures) do
    freeTexture(kept)
    textures[k] = nil
  end
end
ecs.event.subscribe("onlr.closed", clearSession)
ecs.event.subscribe("onlr.opened", clearSession)

-- Tilesets

---@class onlr.editor.Tileset a tileset as the editor holds it, saved or not, with its image
---@field path string
---@field data table the file's table
---@field image string
---@field tileWidth integer
---@field tileHeight integer
---@field margin integer
---@field spacing integer
---@field columns integer
---@field count integer
---@field texture table the image's texture, from tile.texture

---A tileset of the project, as the editor holds it, with its image's texture and how many tiles it cuts, or nil and why not.
---@param path string?
---@return onlr.editor.Tileset?
---@return string? why
function tile.tileset(path)
  if not path or path == "" then
    return nil, "No tileset."
  end
  local file = project.file(path)
  local data = file and file.data
  if not data then
    return nil, file and file.error or (path .. " is not a tileset of the project.")
  end
  local tw, th = tonumber(data.tileWidth) or 0, tonumber(data.tileHeight) or 0
  if type(data.image) ~= "string" or data.image == "" then
    return nil, ("%s names no image: the inspector's Image names one."):format(path)
  elseif tw < 1 or th < 1 then
    return nil, ("%s: its tiles' size is not 1 or more."):format(path)
  end
  local t = tile.texture(data.image)
  if not t.texture then
    return nil, ("%s: %s"):format(data.image, tostring(t.error))
  end
  local margin, spacing = tonumber(data.margin) or 0, tonumber(data.spacing) or 0
  local columns = math.max(0, math.floor((t.width - 2 * margin + spacing) / (tw + spacing)))
  local rows = math.max(0, math.floor((t.height - 2 * margin + spacing) / (th + spacing)))
  return {
    path = path, data = data, image = data.image, tileWidth = tw, tileHeight = th, margin = margin, spacing = spacing,
    columns = columns, count = columns * rows, texture = t,
  }
end

---A tile's rectangle in its tileset's image, in pixels, by its number from 1.
function tile.tileRect(ts, n)
  local columns = math.max(1, ts.columns)
  local c, r = (n - 1) % columns, math.floor((n - 1) / columns)
  return ts.margin + c * (ts.tileWidth + ts.spacing), ts.margin + r * (ts.tileHeight + ts.spacing), ts.tileWidth, ts.tileHeight
end

---A tile's entry in a tileset's table, or nil.
function tile.entry(data, n)
  for _, entry in ipairs(type(data.tiles) == "table" and data.tiles or {}) do
    if entry.tile == n then
      return entry
    end
  end
end

---Changes a tileset as one change of the history (DESIGN 13.6); the changes of one merge are one, as a number field's drag.
---@param path string
---@param label string
---@param fn fun(data: table)
---@param merge string?
function tile.editTileset(path, label, fn, merge)
  return project.edit(label, function(touch)
    local data = touch(path)
    if data then
      fn(data)
    end
  end, merge and (path .. "\0" .. merge) or nil)
end

---Changes a tileset's tile size, margin or spacing, remapping its tiles' properties/animations and every painted cell of onlr.grid
---that uses it across node files by each old tile's centre in the image, as one change of the history (DESIGN 13.10).
---@param path string
---@param key "tileWidth"|"tileHeight"|"margin"|"spacing"|table<string, number>
---@param value number?
---@param label string?
function tile.resizeTileset(path, key, value, label)
  local oldTs = tile.tileset(path)
  local file = project.file(path)
  local current = file and file.data
  if not current then
    return false
  end
  local updates = type(key) == "table" and key or { [key] = value }
  label = type(key) == "table" and (label or "Change tile size") or assert(label)
  local newW = updates.tileWidth or (tonumber(current.tileWidth) or 16)
  local newH = updates.tileHeight or (tonumber(current.tileHeight) or 16)
  local newMargin = updates.margin or (tonumber(current.margin) or 0)
  local newSpacing = updates.spacing or (tonumber(current.spacing) or 0)
  local geomChanged = oldTs ~= nil and oldTs.count > 0
    and (newW ~= oldTs.tileWidth or newH ~= oldTs.tileHeight or newMargin ~= oldTs.margin or newSpacing ~= oldTs.spacing)
  local scaleX = oldTs and oldTs.tileWidth > 0 and (newW / oldTs.tileWidth) or 1
  local scaleY = oldTs and oldTs.tileHeight > 0 and (newH / oldTs.tileHeight) or 1
  local sizeChanged = scaleX ~= 1 or scaleY ~= 1

  local function scaleTileShapes(shapes)
    if type(shapes) ~= "table" or not sizeChanged then
      return
    end
    local rScale = math.min(scaleX, scaleY)
    for _, shape in ipairs(shapes) do
      if type(shape) == "table" then
        if shape.kind == "rectangle" then
          shape.x = (shape.x or 0) * scaleX
          shape.y = (shape.y or 0) * scaleY
          shape.width = (shape.width or 0) * scaleX
          shape.height = (shape.height or 0) * scaleY
        elseif shape.kind == "circle" then
          shape.x = (shape.x or 0) * scaleX
          shape.y = (shape.y or 0) * scaleY
          shape.radius = (shape.radius or 0) * rScale
        elseif type(shape.points) == "table" then
          for _, pt in ipairs(shape.points) do
            if type(pt) == "table" then
              pt.x = (pt.x or 0) * scaleX
              pt.y = (pt.y or 0) * scaleY
            end
          end
        end
      end
    end
  end

  local newCols, newRows, newCount = 0, 0, 0
  if geomChanged and oldTs and newW >= 1 and newH >= 1 and newMargin >= 0 and newSpacing >= 0 then
    newCols = math.max(0, math.floor((oldTs.texture.width - 2 * newMargin + newSpacing) / (newW + newSpacing)))
    newRows = math.max(0, math.floor((oldTs.texture.height - 2 * newMargin + newSpacing) / (newH + newSpacing)))
    newCount = newCols * newRows
  end

  local function remapTile(n)
    if not oldTs or n < 1 or n > oldTs.count or newCount == 0 then
      return 0
    end
    local oc = (n - 1) % oldTs.columns
    local orow = math.floor((n - 1) / oldTs.columns)
    local cx = oldTs.margin + oc * (oldTs.tileWidth + oldTs.spacing) + oldTs.tileWidth / 2
    local cy = oldTs.margin + orow * (oldTs.tileHeight + oldTs.spacing) + oldTs.tileHeight / 2
    local nc = math.floor((cx - newMargin) / (newW + newSpacing))
    local nr = math.floor((cy - newMargin) / (newH + newSpacing))
    if nc < 0 or nr < 0 or nc >= newCols or nr >= newRows then
      return 0
    end
    return nr * newCols + nc + 1
  end

  local grids, seenCells = {}, {}
  if geomChanged then

    for _, nf in ipairs(project.nodeFiles()) do
      local t = project.tree(nf)
      for _, node in ipairs(t and t.order or {}) do
        local comp = node.components["onlr.grid"]
        if comp and comp.values.tileset == path then
          local gridEntry
          if node.own and node.raw then
            gridEntry = resolve.component(node.raw, "onlr.grid")
          elseif comp.changed and comp.changed.cells and node.holder and node.key then
            local change = node.holder.instance and node.holder.instance.changes and node.holder.instance.changes[node.key]
            gridEntry = change and resolve.component(change, "onlr.grid")
          end
          local cells = gridEntry and gridEntry.cells
          if type(cells) == "table" and #cells > 0 and not seenCells[cells] then
            seenCells[cells] = true
            grids[#grids + 1] = { file = nf, cells = cells }
          end
        end
      end
    end
  end

  -- touch the tileset first so Undo/Redo focuses the tileset file
  local ok = project.edit(label, function(touch)
    local data = touch(path)
    if not data then
      return
    end
    for field, v in pairs(updates) do
      data[field] = (field == "margin" or field == "spacing") and v == 0 and nil or v
    end
    if not geomChanged then
      return
    end
    if type(data.tiles) == "table" then
      local remapped, seen = {}, {}
      for _, entry in ipairs(data.tiles) do
        local m = type(entry.tile) == "number" and remapTile(entry.tile) or 0
        if m > 0 and not seen[m] then
          seen[m] = true
          entry.tile = m
          if type(entry.animation) == "table" then
            local frames = {}
            for _, frame in ipairs(entry.animation) do
              local fm = type(frame.tile) == "number" and remapTile(frame.tile) or 0
              if fm > 0 then
                frame.tile = fm
                frames[#frames + 1] = frame
              end
            end
            entry.animation = #frames > 0 and frames or nil
          end
          if type(entry.shapes) == "table" then
            scaleTileShapes(entry.shapes)
          end
          if entry.properties or entry.animation or entry.shapes then
            remapped[#remapped + 1] = entry
          end
        end
      end
      table.sort(remapped, function(a, b)
        return (a.tile or 0) < (b.tile or 0)
      end)
      data.tiles = remapped
    end
    for _, target in ipairs(grids) do
      touch(target.file)
      for r, line in ipairs(target.cells) do
        if type(line) == "string" and line ~= "" then
          local words = {}
          for word in line:gmatch("%S+") do
            local n, flips = tile.split(word)
            if n > 0 then
              local m = remapTile(n)
              words[#words + 1] = m > 0 and (m .. flips) or "0"
            else
              words[#words + 1] = word
            end
          end
          target.cells[r] = table.concat(words, " ")
        end
      end
    end
  end)

  if ok and geomChanged then
    if state.tileset == path then
      local newChosen, seenChosen = {}, {}
      for _, n in ipairs(state.chosen) do
        local m = remapTile(n)
        if m > 0 and not seenChosen[m] then
          seenChosen[m] = true
          newChosen[#newChosen + 1] = m
        end
      end
      state.chosen = newChosen
    end
    if state.stamp and state.stamp.tileset == path then
      local outCells, hasTile = {}, false
      for i, word in ipairs(state.stamp.cells) do
        local n, flips = tile.split(word)
        if n > 0 then
          local m = remapTile(n)
          if m > 0 then
            outCells[i] = m .. flips
            hasTile = true
          else
            outCells[i] = "0"
          end
        else
          outCells[i] = word
        end
      end
      state.stamp = hasTile and { width = state.stamp.width, height = state.stamp.height, cells = outCells, tileset = path } or nil
    end
    if state.pickingAnim and state.pickingAnim.path == path then
      local m = remapTile(state.pickingAnim.tile)
      state.pickingAnim = m > 0 and { path = path, tile = m } or nil
    end
    changed()
  end
  return ok
end

local function pruneTiles(data)
  if type(data.tiles) ~= "table" then
    return
  end
  for i = #data.tiles, 1, -1 do
    local e = data.tiles[i]
    if not e.properties and not e.animation and not e.shapes then
      table.remove(data.tiles, i)
    end
  end
  table.sort(data.tiles, function(a, b)
    return (a.tile or 0) < (b.tile or 0)
  end)
end

---Gives the chosen tiles' entries a property, or takes it with nil, as one change: an entry with nothing left goes.
---@param path string
---@param ids integer[]
---@param name string
---@param value any
function tile.setTileProperty(path, ids, name, value)
  return tile.editTileset(path, value == nil and ("Remove " .. name) or ("Change " .. name), function(data)
    data.tiles = type(data.tiles) == "table" and data.tiles or {}
    for _, n in ipairs(ids) do
      local entry = tile.entry(data, n)
      if not entry and value ~= nil then
        entry = { tile = n }
        data.tiles[#data.tiles + 1] = entry
      end
      if entry then
        entry.properties = type(entry.properties) == "table" and entry.properties or {}
        entry.properties[name] = value
        if next(entry.properties) == nil then
          entry.properties = nil
        end
      end
    end
    pruneTiles(data)
  end)
end

-- Collision presets offered in the tileset inspector (DESIGN 11.7, 13.10).
tile.COLLISION_PRESETS = {
  { id = "none", label = "None" },
  { id = "full", label = "Full box" },
  { id = "top", label = "Top half" },
  { id = "bottom", label = "Bottom half" },
  { id = "left", label = "Left half" },
  { id = "right", label = "Right half" },
  { id = "slopeRight", label = "Slope right (/)" },
  { id = "slopeLeft", label = "Slope left (\\)" },
  { id = "ceilingRight", label = "Ceiling right (\\)" },
  { id = "ceilingLeft", label = "Ceiling left (/)" },
}

local function presetShapes(id, tw, th)
  if id == "top" then
    return { { kind = "rectangle", x = 0, y = 0, width = tw, height = th / 2 } }
  elseif id == "bottom" then
    return { { kind = "rectangle", x = 0, y = th / 2, width = tw, height = th / 2 } }
  elseif id == "left" then
    return { { kind = "rectangle", x = 0, y = 0, width = tw / 2, height = th } }
  elseif id == "right" then
    return { { kind = "rectangle", x = tw / 2, y = 0, width = tw / 2, height = th } }
  elseif id == "slopeRight" then
    return { { kind = "polygon", points = { { x = 0, y = th }, { x = tw, y = th }, { x = tw, y = 0 } } } }
  elseif id == "slopeLeft" then
    return { { kind = "polygon", points = { { x = 0, y = 0 }, { x = tw, y = th }, { x = 0, y = th } } } }
  elseif id == "ceilingRight" then
    return { { kind = "polygon", points = { { x = 0, y = 0 }, { x = tw, y = 0 }, { x = tw, y = th } } } }
  elseif id == "ceilingLeft" then
    return { { kind = "polygon", points = { { x = 0, y = 0 }, { x = tw, y = 0 }, { x = 0, y = th } } } }
  end
end

local function near(a, b)
  return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= 1e-6
end

local function sameShape(a, b)
  if a.kind ~= b.kind then
    return false
  elseif a.kind == "rectangle" then
    return near(a.x, b.x) and near(a.y, b.y) and near(a.width, b.width) and near(a.height, b.height)
  elseif a.kind == "circle" then
    return near(a.x, b.x) and near(a.y, b.y) and near(a.radius, b.radius)
  end
  local pa, pb = a.points, b.points
  if type(pa) ~= "table" or type(pb) ~= "table" or #pa ~= #pb or (a.loop == true) ~= (b.loop == true) then
    return false
  end
  for i = 1, #pa do
    if not near(pa[i].x, pb[i].x) or not near(pa[i].y, pb[i].y) then
      return false
    end
  end
  return true
end

---Matches a tile's collision to one of tile.COLLISION_PRESETS (1..#presets), or 0 for custom shapes.
---@param entry table?
---@param tw number
---@param th number
---@return integer index
function tile.collisionPreset(entry, tw, th)
  local shapes = entry and type(entry.shapes) == "table" and #entry.shapes > 0 and entry.shapes or nil
  if not shapes then
    return (entry and entry.properties and entry.properties.collidable == true) and 2 or 1
  end
  if #shapes == 1 then
    local s = shapes[1]
    if s.kind == "rectangle" and near(s.x, 0) and near(s.y, 0) and near(s.width, tw) and near(s.height, th) then
      return 2
    end
    for i = 3, #tile.COLLISION_PRESETS do
      local want = presetShapes(tile.COLLISION_PRESETS[i].id, tw, th)
      if want and sameShape(s, want[1]) then
        return i
      end
    end
  end
  return 0
end

---Sets the collision preset on the chosen tiles in one undoable change (DESIGN 13.10).
---@param path string
---@param ids integer[]
---@param presetId string
function tile.setTileCollision(path, ids, presetId)
  return tile.editTileset(path, "Change tile collision", function(data)
    local tw, th = tonumber(data.tileWidth) or 16, tonumber(data.tileHeight) or 16
    data.tiles = type(data.tiles) == "table" and data.tiles or {}
    for _, n in ipairs(ids) do
      local entry = tile.entry(data, n)
      if not entry and presetId ~= "none" then
        entry = { tile = n }
        data.tiles[#data.tiles + 1] = entry
      end
      if entry then
        if presetId == "none" then
          entry.shapes = nil
          if type(entry.properties) == "table" then
            entry.properties.collidable = nil
            if next(entry.properties) == nil then
              entry.properties = nil
            end
          end
        elseif presetId == "full" then
          entry.shapes = nil
          entry.properties = type(entry.properties) == "table" and entry.properties or {}
          entry.properties.collidable = true
        else
          entry.shapes = presetShapes(presetId, tw, th)
          if type(entry.properties) == "table" then
            entry.properties.collidable = nil
            if next(entry.properties) == nil then
              entry.properties = nil
            end
          end
        end
      end
    end
    pruneTiles(data)
  end)
end

-- Tile animations (DESIGN 11.7, 13.10)
tile.DEFAULT_FRAME_DURATION = 0.15

---Active animation frame pick mode target in the Palette, or nil.
---@return { path: string, tile: integer }?
function tile.pickingAnimation()
  return state.pickingAnim
end

---Enables or disables clicking tiles in Palette to append animation frames for tileId.
---@param path string?
---@param tileId integer?
function tile.setPickingAnimation(path, tileId)
  local nextPick = (path and tileId) and { path = path, tile = tileId } or nil
  local cur = state.pickingAnim
  if (cur == nil and nextPick == nil) or (cur and nextPick and cur.path == nextPick.path and cur.tile == nextPick.tile) then
    return
  end
  state.pickingAnim = nextPick
  changed()
end

---Sets or clears a tile's animation frames in one undoable change (DESIGN 11.7, 13.10).
---@param path string
---@param tileId integer
---@param frames { tile: integer, duration: number }[]?
---@param label string?
function tile.setTileAnimation(path, tileId, frames, label)
  return tile.editTileset(path, label or "Change tile animation", function(data)
    data.tiles = type(data.tiles) == "table" and data.tiles or {}
    local entry = tile.entry(data, tileId)
    local clean = {}
    for _, frame in ipairs(frames or {}) do
      local f = math.max(1, math.floor(tonumber(frame.tile) or 1))
      local d = math.max(0.01, tonumber(frame.duration) or tile.DEFAULT_FRAME_DURATION)
      clean[#clean + 1] = { tile = f, duration = d }
    end
    if #clean == 0 then
      if entry then
        entry.animation = nil
      end
    else
      if not entry then
        entry = { tile = tileId }
        data.tiles[#data.tiles + 1] = entry
      end
      entry.animation = clean
    end
    pruneTiles(data)
  end)
end

---Appends a frame to a tile's animation (auto-incrementing from the last frame's tile ID when frameTile is nil).
---@param path string
---@param tileId integer
---@param frameTile integer?
---@param duration number?
function tile.addAnimationFrame(path, tileId, frameTile, duration)
  local file = project.file(path)
  local data = file and file.data
  if not data then
    return false
  end
  local ts = tile.tileset(path)
  local maxTile = ts and ts.count or 9999
  local entry = tile.entry(data, tileId)
  local cur = entry and type(entry.animation) == "table" and entry.animation or {}
  local frames = {}
  for i, f in ipairs(cur) do
    frames[i] = { tile = f.tile, duration = f.duration }
  end
  local nextTile = frameTile
  if not nextTile then
    if #frames == 0 then
      nextTile = tileId
    else
      nextTile = math.min(maxTile, (tonumber(frames[#frames].tile) or tileId) + 1)
    end
  end
  local nextDur = duration or (#frames > 0 and tonumber(frames[#frames].duration)) or tile.DEFAULT_FRAME_DURATION
  frames[#frames + 1] = { tile = nextTile, duration = nextDur }
  return tile.setTileAnimation(path, tileId, frames, "Add animation frame")
end

---Creates an animation on ids[1] using all selected tile IDs in order, then selects ids[1] (DESIGN 13.10).
---@param path string
---@param ids integer[]
---@param duration number?
function tile.animateTiles(path, ids, duration)
  if #ids < 2 then
    return false
  end
  local d = duration or tile.DEFAULT_FRAME_DURATION
  local frames = {}
  for i, id in ipairs(ids) do
    frames[i] = { tile = id, duration = d }
  end
  local ok = tile.setTileAnimation(path, ids[1], frames, "Create tile animation")
  if ok then
    state.pickingAnim = nil
    state.chosen = { ids[1] }
    state.stamp = { width = 1, height = 1, cells = { tostring(ids[1]) }, tileset = path }
    changed()
  end
  return ok
end

-- Grids

---@class onlr.editor.Grid a node's onlr.grid, as its node file holds it, and where
---@field file string
---@field path string the node's path in the file
---@field node table the node of the file's tree
---@field tileset string
---@field columns integer
---@field rows integer
---@field cells string[]

---The grid of a node of a node file, its values with their defaults (DESIGN 10), or nil when the node has none.
---@param file string
---@param path string
---@return onlr.editor.Grid?
function tile.gridOf(file, path)
  local t = project.tree(file)
  local node = t and t.index and t.index[path]
  local c = node and node.components["onlr.grid"]
  if not c then
    return nil
  end
  local v = c.values
  return {
    file = file, path = path, node = node, tileset = type(v.tileset) == "string" and v.tileset or "",
    columns = math.max(1, math.floor(tonumber(v.columns) or 20)), rows = math.max(1, math.floor(tonumber(v.rows) or 15)),
    cells = type(v.cells) == "table" and v.cells or {},
  }
end

---The grids that the tools paint: every chosen node of the chosen file that has onlr.grid, in selection order (DESIGN 13.10).
---@return onlr.editor.Grid[]
function tile.chosenGrids()
  local chosen = project.chosen()
  local grids = {}
  if not chosen.file then
    return grids
  end
  for _, path in ipairs(chosen.paths) do
    local grid = tile.gridOf(chosen.file, path)
    if grid then
      grids[#grids + 1] = grid
    end
  end
  return grids
end

---The first chosen grid, or nil when no chosen node has onlr.grid.
---@return onlr.editor.Grid?
function tile.chosenGrid()
  return tile.chosenGrids()[1]
end

---The palette's tileset: the one that it chose, else the chosen grid's.
---@return string?
function tile.paletteTileset()
  if state.tileset then
    return state.tileset
  end
  local grid = tile.chosenGrid()
  return grid and grid.tileset ~= "" and grid.tileset or nil
end

---@param path string?
function tile.setPaletteTileset(path)
  state.tileset = path
  state.chosen = {}
  if state.pickingAnim and state.pickingAnim.path ~= path then
    state.pickingAnim = nil
  end
  if path then
    shared.chooseFile(path)
  end
  changed()
end

---The tiles that the tileset's inspector shows, by their numbers from 1.
---@return integer[]
function tile.chosenTiles()
  return state.chosen
end

---@param ids integer[]
function tile.chooseTiles(ids)
  state.chosen = ids
  if state.pickingAnim and (#ids ~= 1 or ids[1] ~= state.pickingAnim.tile) then
    state.pickingAnim = nil
  end
  changed()
end

---A cell's text, "0" when it is empty, by its column and row from 1; nil outside the grid.
function tile.cellAt(grid, column, row)
  if column < 1 or row < 1 or column > grid.columns or row > grid.rows then
    return nil
  end
  local line = grid.cells[row]
  if type(line) ~= "string" then
    return "0"
  end
  local i = 0
  for word in line:gmatch("%S+") do
    i = i + 1
    if i == column then
      return word
    end
  end
  return "0"
end

---A cell's tile number and flips, from its text.
function tile.split(word)
  local n, flips = tostring(word):match("^(%d+)([hvd]*)$")
  return tonumber(n) or 0, flips or ""
end

-- Builds the new cells rows table for a grid with cells applied, or nil when nothing in bounds changed.
local function buildRows(grid, cells)
  local rows, touched = {}, false
  for _, cell in ipairs(cells) do
    local c, r, word = cell[1], cell[2], cell[3]
    local old = tile.cellAt(grid, c, r)
    if old and old ~= word then
      if not rows[r] then
        rows[r] = {}
        for i = 1, grid.columns do
          rows[r][i] = tile.cellAt(grid, i, r)
        end
      end
      rows[r][c] = word
      touched = true
    end
  end
  if not touched then
    return nil
  end
  local out, last = {}, 0
  for r = 1, grid.rows do
    out[r] = rows[r] and table.concat(rows[r], " ") or (type(grid.cells[r]) == "string" and grid.cells[r] or "")
    if out[r] ~= "" then
      last = r
    end
  end
  -- the empty rows at the end are left out, as the grid reads a missing row as empty
  for r = #out, last + 1, -1 do
    out[r] = nil
  end
  return out
end

---Puts cells' texts into one or more grids of the same file as one change: each entry is { grid, cells }, cells outside a grid left out.
---With merge true (default), merges into the current stroke's history record (DESIGN 11.7, 13.10).
---@param edits { [1]: onlr.editor.Grid, [2]: table[] }[]
---@param label string?
---@param merge boolean?
---@return boolean changed
function tile.paintMany(edits, label, merge)
  local updated = {}
  for _, entry in ipairs(edits) do
    local out = buildRows(entry[1], entry[2])
    if out then
      updated[#updated + 1] = { grid = entry[1], cells = out }
    end
  end
  if #updated == 0 then
    return false
  end
  local changes = {}
  for _, u in ipairs(updated) do
    changes[u.grid.path] = { values = { ["onlr.grid"] = { cells = u.cells } } }
  end
  local key = merge ~= false and ("tile:" .. state.stroke) or nil
  project.setNodes(updated[1].grid.file, changes, label or "Paint tiles", key)
  return true
end

---Puts cells' texts into a grid's rows, as one change of the stroke: each { column, row, text }, the cells outside the grid left out.
---A row is written whole, its cells from the left, as the grid's set writes it (DESIGN 11.7).
---@param grid onlr.editor.Grid
---@param cells table[]
---@param label string?
---@return boolean changed
function tile.paint(grid, cells, label)
  return tile.paintMany({ { grid, cells } }, label, true)
end

---Starts a stroke of a tool: its edits merge into one change, until the next stroke.
function tile.newStroke()
  state.stroke = state.stroke + 1
end

-- The stamp

function tile.stamp()
  return state.stamp
end

---@param stamp onlr.editor.Stamp?
function tile.setStamp(stamp)
  state.stamp = stamp
  -- the tiles that the inspector shows are the stamp's, when it is of the palette's tileset, so the palette, the inspector and the tools
  -- show one choice (DESIGN 13.10)
  if stamp and stamp.tileset == tile.paletteTileset() then
    local ids, seen = {}, {}
    for _, word in ipairs(stamp.cells) do
      local n = tile.split(word)
      if n > 0 and not seen[n] then
        ids[#ids + 1], seen[n] = n, true
      end
    end
    state.chosen = ids
  end
  if state.pickingAnim and (#state.chosen ~= 1 or state.chosen[1] ~= state.pickingAnim.tile or (stamp and stamp.tileset ~= state.pickingAnim.path)) then
    state.pickingAnim = nil
  end
  -- choosing tiles gives the Brush, after Pick and Erase too, as Tiled does; Fill and Rectangle stay, and put them
  local t = tile.tool()
  if not t or t == "pick" or t == "erase" then
    project.setTool("brush")
  end
  changed()
end

-- A cell's flips as Tiled's three bits, h 4, v 2 and d 1, and back.
local function bits(flips)
  return (flips:find("h") and 4 or 0) + (flips:find("v") and 2 or 0) + (flips:find("d") and 1 or 0)
end
local function letters(b)
  return (b >= 4 and "h" or "") .. (b % 4 >= 2 and "v" or "") .. (b % 2 == 1 and "d" or "")
end
-- A quarter turn clockwise of a tile's flips, as Tiled's rotateRight: the diagonal first, then across and down
local TURN = { [0] = 5, 4, 1, 0, 7, 6, 3, 2 }

---Flips the stamp across ("x") or down ("y"), or turns it a quarter clockwise ("turn"), its tiles with it, as Tiled's X, Y and Z.
---@param how "x"|"y"|"turn"
function tile.transformStamp(how)
  local s = state.stamp
  if not s then
    return
  end
  local out = {}
  local w, h = s.width, s.height
  local nw, nh = how == "turn" and h or w, how == "turn" and w or h
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local n, flips = tile.split(s.cells[y * w + x + 1] or "0")
      local b = bits(flips)
      local tx, ty
      if how == "x" then
        tx, ty, b = w - 1 - x, y, bit.bxor(b, 4)
      elseif how == "y" then
        tx, ty, b = x, h - 1 - y, bit.bxor(b, 2)
      else
        tx, ty, b = h - 1 - y, x, TURN[b]
      end
      out[ty * nw + tx + 1] = n > 0 and (n .. letters(b)) or "0"
    end
  end
  state.stamp = { width = nw, height = nh, cells = out, tileset = s.tileset }
  changed()
end

---The cells that the stamp covers with its top left at a cell, repeated to fill a rectangle of columns and rows when given.
function tile.stampCells(stamp, column, row, columns, rows)
  local cells = {}
  columns, rows = columns or stamp.width, rows or stamp.height
  for dy = 0, rows - 1 do
    for dx = 0, columns - 1 do
      cells[#cells + 1] = { column + dx, row + dy, stamp.cells[(dy % stamp.height) * stamp.width + dx % stamp.width + 1] or "0" }
    end
  end
  return cells
end

---The cells of a fill from a cell: every cell that touches it, across edges, through cells of the same text, each given the stamp's
---tile at its place, so a stamp of many tiles fills with its pattern; without a stamp, "0".
function tile.fillCells(grid, column, row, stamp)
  local start = tile.cellAt(grid, column, row)
  if not start then
    return {}
  end
  local seen, cells, todo = {}, {}, { { column, row } }
  while #todo > 0 do
    local at = table.remove(todo)
    local c, r = at[1], at[2]
    local key = (r - 1) * grid.columns + c
    if not seen[key] and tile.cellAt(grid, c, r) == start then
      seen[key] = true
      local word = "0"
      if stamp then
        word = stamp.cells[((r - row) % stamp.height) * stamp.width + (c - column) % stamp.width + 1] or "0"
      end
      cells[#cells + 1] = { c, r, word }
      todo[#todo + 1] = { c + 1, r }
      todo[#todo + 1] = { c - 1, r }
      todo[#todo + 1] = { c, r + 1 }
      todo[#todo + 1] = { c, r - 1 }
    end
  end
  return cells
end

---The stamp of a rectangle of a grid's cells, as Pick takes it.
function tile.pickStamp(grid, column, row, columns, rows)
  local cells = {}
  for dy = 0, rows - 1 do
    for dx = 0, columns - 1 do
      cells[#cells + 1] = tile.cellAt(grid, column + dx, row + dy) or "0"
    end
  end
  return { width = columns, height = rows, cells = cells, tileset = grid.tileset }
end

return tile
