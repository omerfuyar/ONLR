-- The component type onlr.grid: a layer of tiles at its node, its cells in the node file, drawn from its tileset with a LÖVE sprite
-- batch, as onlr.sprite draws an image (DESIGN 10, 11.7). Its top left corner is at the node's place, and the node's turn and scale
-- turn and scale it. It is the one owner of its tiles (0.1): bump.body and physics.collider make its collidable cells collide, and
-- astar.finder finds paths through them, reading them here, as they read onlr.shape (11.3, 11.4, 11.18).
-- A cell is its tile's number in the tileset, from 1, 0 for none, with h, v and d after it for a tile flipped across, flipped down,
-- or flipped along its diagonal, as Tiled keeps them: "12h", "7vd".
local onlr = require("onlr")

---Tilemap layer drawn from a tileset.
---@class onlr.grid : onlr.Component
---@field private _values integer[][]? each cell's tile, by row, then column
---@field private _flips integer[][]? each cell's flips: 1 across, 2 down, 4 along the diagonal
---@field private _read string[]? the rows' texts that _values was read from, to tell when a script changed one
---@field private _readOf table? the list that they were read from
---@field private _size integer[]? the columns and the rows that _values was read at
---@field private _batch love.SpriteBatch? the cells, drawn
---@field private _batchOf onlr.Tileset? the tileset that the batch draws
---@field private _slots table<integer, table<integer, integer>>? SpriteBatch slot index per [row][column]
---@field private _free integer[]? freed SpriteBatch slot indices available for reuse
---@field private _fullDirty boolean the whole batch must be rebuilt before the next draw
---@field private _dirtyCells integer[]? flat column, row pairs pending partial SpriteBatch updates
---@field private _version integer incremented whenever the grid's cells or size change
---@field private _changed integer[]? the cells that update gathers, column and row after each other, kept between frames
---@field private _moving {index: integer, column: integer, row: integer, tile: integer, shown: integer}[] the animated cells in the batch
---@field private _movingAt table<integer, integer>? index in _moving by cell key (row * 65536 + column)
---@field private _buildCount integer? number of full SpriteBatch rebuilds (for tests)
---@field private _time number the seconds that its animations have played
local Grid = {}

Grid.description = "Tilemap layer drawn from a tileset."

Grid.tileset = onlr.property.tileset({ description = "Tileset resource used for tile graphics and properties" })
Grid.columns = onlr.property.integer(20, { min = 1, description = "Number of tile columns" })
Grid.rows = onlr.property.integer(15, { min = 1, description = "Number of tile rows" })
Grid.cells = onlr.property.list(onlr.property.string(""), {
  description = "Tile rows with space-separated tile IDs (0 = empty; append h, v, d flags to flip)",
})
Grid.color = onlr.property.color({ 1, 1, 1, 1 }, { description = "Tint color for all tiles in the grid" })
Grid.properties = onlr.property.list(onlr.property.group({
  name = onlr.property.string("", { required = true, description = "Property name" }),
  kind = onlr.property.choice("string", {
    choices = { "string", "number", "bool" },
    description = "Value type",
  }),
  text = onlr.property.string("", {
    when = { kind = "string" },
    description = "Text value",
  }),
  number = onlr.property.number(0, {
    when = { kind = "number" },
    description = "Numeric value",
  }),
  flag = onlr.property.bool(false, {
    when = { kind = "bool" },
    description = "Boolean value",
  }),
}), {
  description = "Custom properties of the whole grid",
})

local FLIP_H, FLIP_V, FLIP_D = 1, 2, 4
local LETTERS = { [0] = "", "h", "v", "hv", "d", "hd", "vd", "hvd" }

-- A cell's text read into its tile and its flips.
local function readCell(self, word, column, row)
  local tile, letters = word:match("^(%d+)([hvd]*)$")
  if not tile then
    error(("onlr.grid of the node %s: the cell %d of the row %d is %q, which is a tile's number, with h, v or d after it"):format(
      self.node.name, column, row, word), 0)
  end
  local flips = 0
  if letters ~= "" then
    flips = (letters:find("h", 1, true) and FLIP_H or 0) + (letters:find("v", 1, true) and FLIP_V or 0) + (letters:find("d", 1, true) and FLIP_D or 0)
  end
  return tonumber(tile) --[[@as integer]], flips
end

-- A row's text read into its tiles and flips, columns of them.
local function readRow(self, text, row, columns)
  local values, flips, column = {}, {}, 0
  for word in (text or ""):gmatch("%S+") do
    column = column + 1
    if column > columns then
      break
    end
    values[column], flips[column] = readCell(self, word, column, row)
  end
  for c = column + 1, columns do
    values[c], flips[c] = 0, 0
  end
  return values, flips
end

-- Marks a single cell for partial SpriteBatch update (skipped when a full rebuild is already pending).
function Grid:_markCell(column, row)
  if self._fullDirty or not self._batch then
    return
  end
  local dirty = self._dirtyCells
  if not dirty then
    dirty = {}
    self._dirtyCells = dirty
  end
  dirty[#dirty + 1], dirty[#dirty + 2] = column, row
end

-- Reads the cells again where a script changed them: a row whose text is another, or all of them for another size or list. A row's
-- text is compared as Lua compares texts, at once, so it costs one comparison a row. changed, when given, gets each cell whose tile
-- or flips differ, column, row, column, row.
function Grid:_fresh(changed)
  local cells, columns, rows = self.cells, self.columns, self.rows
  local size, read = self._size, self._read
  if not size or not read or self._readOf ~= cells or size[1] ~= columns or size[2] ~= rows then
    local old, oldFlips = self._values, self._flips
    self._values, self._flips, self._read, self._readOf, self._size = {}, {}, {}, cells, { columns, rows }
    for r = 1, rows do
      self._values[r], self._flips[r] = readRow(self, cells[r], r, columns)
      self._read[r] = cells[r]
    end
    self._fullDirty = true
    self._version = (self._version or 0) + 1
    if changed and old then
      local oldRows = size and size[2] or 0
      local oldColumns = size and size[1] or 0
      for r = 1, math.max(rows, oldRows) do
        for c = 1, math.max(columns, oldColumns) do
          local before = old[r] and old[r][c] or 0
          local beforeFlips = oldFlips and oldFlips[r] and oldFlips[r][c] or 0
          local now = self._values[r] and self._values[r][c] or 0
          local nowFlips = self._flips[r] and self._flips[r][c] or 0
          if before ~= now or beforeFlips ~= nowFlips then
            changed[#changed + 1], changed[#changed + 2] = c, r
          end
        end
      end
    end
    return
  end
  for r = 1, rows do
    if cells[r] ~= read[r] then
      local values, flips = readRow(self, cells[r], r, columns)
      local before, beforeFlips = self._values[r], self._flips[r]
      for c = 1, columns do
        if before[c] ~= values[c] or beforeFlips[c] ~= flips[c] then
          if changed then
            changed[#changed + 1], changed[#changed + 2] = c, r
          end
          self:_markCell(c, r)
        end
      end
      self._values[r], self._flips[r] = values, flips
      read[r] = cells[r]
      self._version = (self._version or 0) + 1
    end
  end
end

-- How a tile of its flips is drawn around its middle: its angle and its scale, as Tiled flips along the diagonal first, then
-- across, then down.
local function placing(flips)
  local sx, sy = (flips % 2 == 1) and -1 or 1, (math.floor(flips / 2) % 2 == 1) and -1 or 1
  if flips >= FLIP_D then
    return math.pi / 2, sy, -sx
  end
  return 0, sx, sy
end

-- Puts a cell's tile into the batch, at its index or at a new one.
local function put(self, tileset, index, column, row, tile)
  local w, h = tileset.tileWidth, tileset.tileHeight
  local r, sx, sy = placing(self._flips[row][column])
  local x, y = (column - 0.5) * w, (row - 0.5) * h
  local quad = tileset.quads[tile]
  if index then
    self._batch:set(index, quad, x, y, r, sx, sy, w / 2, h / 2)
    return index
  end
  return self._batch:add(quad, x, y, r, sx, sy, w / 2, h / 2)
end

-- Makes the whole batch from the cells; a tile above the tileset's count is skipped cleanly (DESIGN 11.7).
function Grid:_build()
  self._buildCount = (self._buildCount or 0) + 1
  local tileset = self.tileset
  self._fullDirty = false
  local dirty = self._dirtyCells
  if dirty then
    for i = #dirty, 1, -1 do
      dirty[i] = nil
    end
  end
  self._moving = {}
  self._movingAt = {}
  self._slots = {}
  self._free = {}
  if not tileset then
    self._batch, self._batchOf = nil, nil
    return
  end
  if not self._batch or self._batchOf ~= tileset or self._batch:getBufferSize() < self.columns * self.rows then
    self._batch = love.graphics.newSpriteBatch(tileset.image, math.max(1, self.columns * self.rows), "dynamic")
    self._batchOf = tileset
  else
    self._batch:clear()
  end
  local moving, movingAt = self._moving, self._movingAt
  for row = 1, self.rows do
    local line = self._values[row]
    local slotRow = {}
    self._slots[row] = slotRow
    for column = 1, self.columns do
      local tile = line[column]
      if tile > 0 and tile <= tileset.count then
        local shown = tileset:frameAt(tile, self._time or 0)
        if shown >= 1 and shown <= tileset.count and tileset.quads[shown] then
          local index = put(self, tileset, nil, column, row, shown)
          slotRow[column] = index
          if tileset:isAnimated(tile) then
            local mi = #moving + 1
            moving[mi] = { index = index, column = column, row = row, tile = tile, shown = shown }
            movingAt[row * 65536 + column] = mi
          end
        end
      end
    end
  end
end

-- Updates a single cell in place in the SpriteBatch in O(1), reusing freed slots for cleared cells (DESIGN 11.7).
function Grid:_updateCell(column, row)
  local tileset = self._batchOf
  local batch = self._batch
  local moving, movingAt = self._moving, self._movingAt
  local slots, free = self._slots, self._free
  if not tileset or not batch or not moving or not movingAt or not slots or not free then
    return
  end
  local key = row * 65536 + column
  local mi = movingAt[key]
  if mi then
    local lastIdx = #moving
    local last = moving[lastIdx]
    moving[mi] = last
    moving[lastIdx] = nil
    if mi < lastIdx then
      movingAt[last.row * 65536 + last.column] = mi
    end
    movingAt[key] = nil
  end
  local tile = self._values[row][column]
  local slotRow = slots[row]
  local slot = slotRow[column]
  local shown
  if tile > 0 and tile <= tileset.count then
    local candidate = tileset:frameAt(tile, self._time or 0)
    if candidate >= 1 and candidate <= tileset.count and tileset.quads[candidate] then
      shown = candidate
    end
  end
  if not shown then
    if slot then
      batch:set(slot, 0, 0, 0, 0, 0)
      slotRow[column] = nil
      free[#free + 1] = slot
    end
    return
  end
  if not slot and #free > 0 then
    slot = table.remove(free)
  end
  slot = put(self, tileset, slot, column, row, shown)
  slotRow[column] = slot
  if tileset:isAnimated(tile) then
    local newMi = #moving + 1
    moving[newMi] = { index = slot, column = column, row = row, tile = tile, shown = shown }
    movingAt[key] = newMi
  end
end

-- Flushes either a full rebuild or only the cells modified since the last draw.
function Grid:_flush()
  if self._fullDirty or self._batchOf ~= self.tileset then
    self:_build()
    return
  end
  local dirty = self._dirtyCells
  if dirty and #dirty > 0 then
    for i = 1, #dirty, 2 do
      self:_updateCell(dirty[i], dirty[i + 1])
    end
    for i = #dirty, 1, -1 do
      dirty[i] = nil
    end
  end
end

-- Moves the animated cells on to the frames of the time.
function Grid:_animate(dt)
  self._time = (self._time or 0) + dt
  local tileset = self._batchOf
  if not tileset or self._fullDirty then
    return
  end
  if self._dirtyCells and #self._dirtyCells > 0 then
    self:_flush()
  end
  local moving = self._moving
  for i = 1, moving and #moving or 0 do
    local m = moving[i]
    local shown = tileset:frameAt(m.tile, self._time)
    if shown ~= m.shown then
      m.shown = shown
      put(self, tileset, m.index, m.column, m.row, shown)
    end
  end
end

-- Each frame: animated tiles move on, and the node is told tileChanged(column, row) of each cell that a script changed in cells
-- since the last frame, as set tells it at once, so bump.body and physics.collider make that cell's collision again (DESIGN 11.7).
-- The cells are gathered in a list that the grid keeps and empties, so a frame makes no garbage.
function Grid:update(dt)
  local changed = self._changed or {}
  self._changed = nil -- a script that tileChanged runs may update the grid again: that one takes a list of its own
  self:_fresh(changed)
  for i = 1, #changed, 2 do
    self.node:send("tileChanged", changed[i], changed[i + 1])
  end
  for i = #changed, 1, -1 do
    changed[i] = nil
  end
  self._changed = changed
  self:_animate(dt)
end

-- The tiles, where the node draws.
function Grid:draw()
  self:_fresh()
  self:_flush()
  if self._batch then
    local r, g, b, a = love.graphics.getColor()
    love.graphics.setColor(self.color)
    love.graphics.draw(self._batch)
    love.graphics.setColor(r, g, b, a)
  end
end

-- It looks the same in the node view as in the game, and its animations play there while its node is chosen (DESIGN 6.5).
Grid.drawEditor = Grid.draw

function Grid:updateEditor(dt)
  self:_animate(dt)
end

-- Its edge, while its node is chosen, which only the editor shows (DESIGN 6.5).
function Grid:drawMarks(chosen)
  local w, h = self:getCellSize()
  if chosen and w then
    love.graphics.setColor(0.6, 0.9, 1, 1)
    love.graphics.rectangle("line", 0, 0, self.columns * w, self.rows * h)
  end
end

function Grid:bounds()
  local w, h = self:getCellSize()
  if not w then
    return
  end
  return 0, 0, self.columns * w, self.rows * h
end

-- Not called by the engine: scripts and the packages call these.

---Get the tile size of a grid cell (nil without a tileset).
---@return number? width, number? height
function Grid:getCellSize()
  local tileset = self.tileset
  if not tileset then
    return nil, nil
  end
  return tileset.tileWidth, tileset.tileHeight
end

---Whether 1-based cell coordinates are inside the grid bounds.
---@param column integer
---@param row integer
---@return boolean
function Grid:contains(column, row)
  return column >= 1 and row >= 1 and column <= self.columns and row <= self.rows and column % 1 == 0 and row % 1 == 0
end

---Get the tile ID and flip flags at a 1-based grid cell (nil if out of bounds).
---@param column integer
---@param row integer
---@return integer? tile, string? flips
function Grid:get(column, row)
  if not self:contains(column, row) then
    return nil, nil
  end
  self:_fresh()
  return self._values[row][column], LETTERS[self._flips[row][column]]
end

---Get the 2D table of all tile IDs (read-only).
---@return integer[][]
function Grid:getTiles()
  self:_fresh()
  return self._values
end

-- How a point in tile-local pixels [0..w] x [0..h] transforms under cell flips, matching placing(flips) above.
local function flipPoint(px, py, w, h, flips)
  if flips == 0 then
    return px, py
  end
  local sx = (flips % 2 == 1) and -1 or 1
  local sy = (math.floor(flips / 2) % 2 == 1) and -1 or 1
  local dx, dy = px - w / 2, py - h / 2
  if flips >= FLIP_D then
    return w / 2 + dy * sx, h / 2 + dx * sy
  end
  return w / 2 + dx * sx, h / 2 + dy * sy
end

-- Transforms one tile-local shape by cell flips and shifts it into grid-local pixel coordinates.
local function transformShape(shape, w, h, flips, ox, oy)
  local kind = shape.kind
  if kind == "rectangle" then
    local ax, ay = flipPoint(shape.x, shape.y, w, h, flips)
    local bx, by = flipPoint(shape.x + shape.width, shape.y + shape.height, w, h, flips)
    local x1, y1 = math.min(ax, bx), math.min(ay, by)
    local x2, y2 = math.max(ax, bx), math.max(ay, by)
    return { kind = "rectangle", x = ox + x1, y = oy + y1, width = x2 - x1, height = y2 - y1 }
  elseif kind == "circle" then
    local cx, cy = flipPoint(shape.x, shape.y, w, h, flips)
    return { kind = "circle", x = ox + cx, y = oy + cy, radius = shape.radius }
  end
  local pts = {}
  for i, p in ipairs(shape.points) do
    local tx, ty = flipPoint(p.x, p.y, w, h, flips)
    pts[i] = { x = ox + tx, y = oy + ty }
  end
  return { kind = kind, points = pts, loop = shape.loop }
end

local EPS = 1e-6

local function quant(v)
  return math.floor(v * 1e4 + 0.5)
end

-- Joins neighbouring aligned axis-aligned rectangles first horizontally, then vertically, so sliding bodies do not catch at
-- seams between adjacent tiles (DESIGN 11.7). Each merged entry keeps the list of cells (column, row pairs) that formed it.
local function mergeRects(rects)
  if #rects <= 1 then
    if rects[1] then
      rects[1].colMax, rects[1].rowMax = nil, nil
    end
    return rects
  end
  table.sort(rects, function(a, b)
    local ay, by = quant(a.y), quant(b.y)
    if ay ~= by then
      return ay < by
    end
    local ah, bh = quant(a.height), quant(b.height)
    if ah ~= bh then
      return ah < bh
    end
    return a.x < b.x
  end)
  local horiz = { rects[1] }
  for i = 2, #rects do
    local cur = rects[i]
    local prev = horiz[#horiz]
    if math.abs(prev.y - cur.y) <= EPS and math.abs(prev.height - cur.height) <= EPS
      and math.abs((prev.x + prev.width) - cur.x) <= EPS then
      prev.width = (cur.x + cur.width) - prev.x
      prev.column = math.min(prev.column, cur.column)
      prev.row = math.min(prev.row, cur.row)
      prev.colMax = math.max(prev.colMax, cur.colMax)
      prev.rowMax = math.max(prev.rowMax, cur.rowMax)
      local pc, cc = prev.cells, cur.cells
      for k = 1, #cc do
        pc[#pc + 1] = cc[k]
      end
    else
      horiz[#horiz + 1] = cur
    end
  end
  table.sort(horiz, function(a, b)
    local ax, bx = quant(a.x), quant(b.x)
    if ax ~= bx then
      return ax < bx
    end
    local aw, bw = quant(a.width), quant(b.width)
    if aw ~= bw then
      return aw < bw
    end
    return a.y < b.y
  end)
  local out = { horiz[1] }
  for i = 2, #horiz do
    local cur = horiz[i]
    local prev = out[#out]
    if math.abs(prev.x - cur.x) <= EPS and math.abs(prev.width - cur.width) <= EPS
      and math.abs((prev.y + prev.height) - cur.y) <= EPS then
      prev.height = (cur.y + cur.height) - prev.y
      prev.column = math.min(prev.column, cur.column)
      prev.row = math.min(prev.row, cur.row)
      prev.colMax = math.max(prev.colMax, cur.colMax)
      prev.rowMax = math.max(prev.rowMax, cur.rowMax)
      local pc, cc = prev.cells, cur.cells
      for k = 1, #cc do
        pc[#pc + 1] = cc[k]
      end
    else
      out[#out + 1] = cur
    end
  end
  for _, r in ipairs(out) do
    r.columns = r.colMax - r.column + 1
    r.rows = r.rowMax - r.row + 1
    r.colMax, r.rowMax = nil, nil
  end
  return out
end

local function entryValue(entry)
  local kind = entry.kind or "string"
  if kind == "number" then
    return entry.number or 0
  elseif kind == "bool" then
    return entry.flag == true
  end
  return entry.text or ""
end

---Get custom properties of the whole grid as a table of name to value (DESIGN 11.7).
---@return table<string, string|number|boolean>
function Grid:getProperties()
  local out = {}
  for _, entry in ipairs(self.properties or {}) do
    if type(entry) == "table" and type(entry.name) == "string" and entry.name ~= "" then
      out[entry.name] = entryValue(entry)
    end
  end
  return out
end

---Get one custom property of the whole grid by name, or nil when absent (DESIGN 11.7).
---@param name string
---@return string|number|boolean|nil
function Grid:getProperty(name)
  local props = self.properties
  if not props then
    return nil
  end
  local found
  for _, entry in ipairs(props) do
    if type(entry) == "table" and entry.name == name then
      found = entryValue(entry)
    end
  end
  return found
end

---Set or remove a custom property on the whole grid (string, number, boolean, or nil to remove) (DESIGN 11.7).
---@param name string
---@param value string|number|boolean|nil
function Grid:setProperty(name, value)
  if type(name) ~= "string" or name == "" then
    error(("onlr.grid of the node %s: property name must be a non-empty string"):format(self.node.name), 2)
  end
  local props = self.properties
  if not props then
    props = {}
    self.properties = props
  end
  if value == nil then
    for i = #props, 1, -1 do
      if type(props[i]) == "table" and props[i].name == name then
        table.remove(props, i)
      end
    end
    return
  end
  local vt = type(value)
  local entry
  if vt == "string" then
    entry = { name = name, kind = "string", text = value, number = 0, flag = false }
  elseif vt == "number" then
    entry = { name = name, kind = "number", text = "", number = value, flag = false }
  elseif vt == "boolean" then
    entry = { name = name, kind = "bool", text = "", number = 0, flag = value }
  else
    error(("onlr.grid of the node %s: property %q must be a string, number, boolean, or nil, not %s"):format(
      self.node.name, name, vt), 2)
  end
  local updated = false
  for i = #props, 1, -1 do
    if type(props[i]) == "table" and props[i].name == name then
      if not updated then
        props[i] = entry
        updated = true
      else
        table.remove(props, i)
      end
    end
  end
  if not updated then
    props[#props + 1] = entry
  end
end

---Get the tileset custom properties for a 1-based cell (DESIGN 11.7).
---@param column integer
---@param row integer
---@return table<string, any>
function Grid:getTileProperties(column, row)
  local tile = self:get(column, row)
  local tileset = self.tileset
  if not tile or tile == 0 or not tileset then
    return tileset and tileset:getProperties(0) or {}
  end
  return tileset:getProperties(tile)
end

---Get the collision shapes for a 1-based cell in grid-local pixels, transformed by the cell's flips (empty if non-collidable).
---@param column integer
---@param row integer
---@return onlr.TileShape[]
function Grid:getShapes(column, row)
  if not self:contains(column, row) then
    return {}
  end
  local tileset = self.tileset
  if not tileset then
    return {}
  end
  self:_fresh()
  local tile = self._values[row][column]
  if not tile or tile <= 0 or tile > tileset.count then
    return {}
  end
  local w, h = tileset.tileWidth, tileset.tileHeight
  local ox, oy = (column - 1) * w, (row - 1) * h
  local custom = tileset:getShapes(tile)
  if custom then
    local flips = self._flips[row][column]
    local out = {}
    for i, shape in ipairs(custom) do
      out[i] = transformShape(shape, w, h, flips, ox, oy)
    end
    return out
  end
  if tileset:getProperties(tile).collidable == true then
    return { { kind = "rectangle", x = ox, y = oy, width = w, height = h } }
  end
  return {}
end

---Get all collision shapes across the grid in grid-local pixels, with adjacent aligned rectangles merged (DESIGN 11.7).
---Each entry has the fields of onlr.TileShape plus column, row, columns, rows, tile (for non-merged shapes), and cells (flat col, row pairs).
---@return table[]
function Grid:getCollisionShapes()
  local tileset = self.tileset
  if not tileset then
    return {}
  end
  self:_fresh()
  local w, h = tileset.tileWidth, tileset.tileHeight
  local rects, others = {}, {}
  for row = 1, self.rows do
    local line, flipLine = self._values[row], self._flips[row]
    local oy = (row - 1) * h
    for column = 1, self.columns do
      local tile = line[column]
      if tile and tile > 0 and tile <= tileset.count then
        local ox = (column - 1) * w
        local custom = tileset:getShapes(tile)
        if custom then
          local flips = flipLine[column]
          for _, shape in ipairs(custom) do
            local s = transformShape(shape, w, h, flips, ox, oy)
            s.column, s.row, s.columns, s.rows, s.tile = column, row, 1, 1, tile
            s.cells = { column, row }
            if s.kind == "rectangle" then
              s.colMax, s.rowMax = column, row
              rects[#rects + 1] = s
            else
              others[#others + 1] = s
            end
          end
        elseif tileset:getProperties(tile).collidable == true then
          rects[#rects + 1] = {
            kind = "rectangle", x = ox, y = oy, width = w, height = h,
            column = column, row = row, columns = 1, rows = 1, colMax = column, rowMax = row,
            cells = { column, row },
          }
        end
      end
    end
  end
  local out = mergeRects(rects)
  for _, s in ipairs(others) do
    out[#out + 1] = s
  end
  return out
end

---Set the tile ID and optional flip flags at a 1-based grid cell.
---@param column integer
---@param row integer
---@param tile integer
---@param flips string?
function Grid:set(column, row, tile, flips)
  if not self:contains(column, row) then
    error(("onlr.grid of the node %s: the cell %s, %s is outside its %d columns and %d rows"):format(self.node.name, tostring(column),
      tostring(row), self.columns, self.rows), 2)
  end
  if type(tile) ~= "number" or tile < 0 or tile % 1 ~= 0 then
    error(("onlr.grid of the node %s: a tile is a whole number, 0 or more, not %s"):format(self.node.name, tostring(tile)), 2)
  end
  local f = 0
  for letter in (flips or ""):gmatch(".") do
    f = f + ((letter == "h" and FLIP_H) or (letter == "v" and FLIP_V) or (letter == "d" and FLIP_D) or
      error(("onlr.grid: flips are h, v and d, not %s"):format(letter), 2))
  end
  self:_fresh()
  if self._values[row][column] == tile and self._flips[row][column] == f then
    return
  end
  self._values[row][column], self._flips[row][column] = tile, f
  -- the row's text is written again, which is the property, so a save, the inspector and an instance see the change
  local words = {}
  local line, flipLine = self._values[row], self._flips[row]
  for c = 1, self.columns do
    words[c] = line[c] .. LETTERS[flipLine[c]]
  end
  for r = #self.cells + 1, row - 1 do
    self.cells[r] = self._read[r] or ""
  end
  local text = table.concat(words, " ")
  self.cells[row], self._read[row] = text, text
  self:_markCell(column, row)
  self._version = (self._version or 0) + 1
  self.node:send("tileChanged", column, row)
end

---Monotonic revision counter incremented whenever cells or grid dimensions change.
---@return integer
---@pure
function Grid:getVersion()
  return self._version or 0
end

---Convert a world position to 1-based grid cell coordinates.
---@param x number
---@param y number
---@return integer column, integer row
function Grid:toTile(x, y)
  local w, h = self:getCellSize()
  if not w then
    error(("onlr.grid of the node %s has no tileset, so no cells' size"):format(self.node.name), 2)
  end
  local lx, ly = self.node:toLocal(x, y)
  return math.floor(lx / w) + 1, math.floor(ly / h) + 1
end

---Get the world position of a cell's top-left corner.
---@param column integer
---@param row integer
---@return number x, number y
function Grid:toWorld(column, row)
  local w, h = self:getCellSize()
  if not w then
    error(("onlr.grid of the node %s has no tileset, so no cells' size"):format(self.node.name), 2)
  end
  return self.node:toWorld((column - 1) * w, (row - 1) * h)
end

return Grid
