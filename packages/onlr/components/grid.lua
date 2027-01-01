-- The component type onlr.grid: a layer of tiles at its node, its cells in the node file, drawn from its tileset with a LÖVE sprite
-- batch, as onlr.sprite draws an image (DESIGN 10, 11.7). Its top left corner is at the node's place, and the node's turn and scale
-- turn and scale it. It is the one owner of its tiles (0.1): bump.body and physics.collider make its collidable cells collide, and
-- astar.finder finds paths through them, reading them here, as they read onlr.shape (11.3, 11.4, 11.18).
-- A cell is its tile's number in the tileset, from 1, 0 for none, with h, v and d after it for a tile flipped across, flipped down,
-- or flipped along its diagonal, as Tiled keeps them: "12h", "7vd".
local onlr = require("onlr")
local bit = require("bit")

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
---@field private _shapes table? the collision shapes, and what they were read from (_collide)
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

-- Marks a single cell for partial SpriteBatch update (skipped when a full rebuild is already pending), and its row for the collision
-- shapes, which are read again when they are next asked for.
function Grid:_markCell(column, row)
  local shapes = self._shapes
  if shapes and not shapes.changed[row] then
    shapes.changed[row] = true
    shapes.dirty[#shapes.dirty + 1] = row
  end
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

-- Records a cell whose tile or flips changed since the last _fresh() so Grid:update() always sends tileChanged,
-- even when draw(), get(), set(), or getVersion() called _fresh() earlier in the frame.
local function queueChanged(self, column, row)
  local pending = self._pendingChanged
  if not pending then
    pending = {}
    self._pendingChanged = pending
  end
  pending[#pending + 1], pending[#pending + 2] = column, row
end

-- Reads the cells again where a script changed them: a row whose text is another, or all of them for another size or list. A row's
-- text is compared as Lua compares texts, at once, so it costs one comparison a row. Every diff after the initial parse is queued
-- in self._pendingChanged so Grid:update() delivers tileChanged even if draw/get/getVersion refreshed first.
function Grid:_fresh()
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
    if self._shapes then
      self._shapes.all = true
    end
    self._version = (self._version or 0) + 1
    if old then
      local oldRows = size and size[2] or 0
      local oldColumns = size and size[1] or 0
      for r = 1, math.max(rows, oldRows) do
        for c = 1, math.max(columns, oldColumns) do
          local before = old[r] and old[r][c] or 0
          local beforeFlips = oldFlips and oldFlips[r] and oldFlips[r][c] or 0
          local now = self._values[r] and self._values[r][c] or 0
          local nowFlips = self._flips[r] and self._flips[r][c] or 0
          if before ~= now or beforeFlips ~= nowFlips then
            queueChanged(self, c, r)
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
          queueChanged(self, c, r)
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
  if self._fullDirty or self._batchOf ~= self.tileset then
    return
  end
  if self._dirtyCells and #self._dirtyCells > 0 then
    self:_flush()
  end
  local tileset = self._batchOf
  if not tileset or not self._batch then
    return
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
  self:_fresh()
  local changed = self._pendingChanged
  if changed and #changed > 0 then
    -- A script that tileChanged runs may update the grid again; detach the list so nested edits queue cleanly.
    self._pendingChanged = nil
    for i = 1, #changed, 2 do
      self.node:send("tileChanged", changed[i], changed[i + 1])
    end
    for i = #changed, 1, -1 do
      changed[i] = nil
    end
    if not self._pendingChanged then
      self._pendingChanged = changed
    end
  end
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

-- The grid's collision shapes (DESIGN 11.7). Neighbouring aligned rectangles are joined first across, then down, so a sliding body
-- does not catch at the seams between tiles. They are kept between changes: a run is what a row's rectangles join to, a chain the
-- runs that join down, and each chain is a shape. A changed cell reads its row's runs again, and only the chains of the runs that
-- went or came are made anew, so a change costs a row, however large the grid is.

---@class onlr.GridShape: onlr.TileShape
---@field column integer the first of the columns that it covers
---@field row integer the first of the rows that it covers
---@field columns integer
---@field rows integer
---@field tile integer? the tile of a shape that is no rectangle

---@class onlr.grid.Run a row's neighbouring rectangles of the same height, joined across
---@field x number
---@field y number
---@field width number
---@field height number
---@field row integer
---@field first integer its first column
---@field last integer its last column
---@field below onlr.grid.Run? the next of the row's runs that begins at the same x
---@field chain onlr.grid.Chain?
---@field kept boolean?

---@class onlr.grid.Chain
---@field [integer] onlr.grid.Run from the top
---@field shape onlr.GridShape?
---@field gone boolean?

---@class onlr.grid.Row
---@field runs onlr.grid.Run[]
---@field lefts table<integer, onlr.grid.Run> its runs by where they begin
---@field others table<integer, {tile: integer, flips: integer, shapes: onlr.GridShape[]}> its cells with other shapes than rectangles

local function takeShape(state, shape)
  local at, list = state.at[shape], state.shapes
  local last = list[#list]
  list[at], state.at[last] = last, at
  list[#list], state.at[shape] = nil, nil
  for follow in pairs(state.followers) do
    follow:_went(shape)
  end
end

local function giveShape(state, shape)
  local at = #state.shapes + 1
  state.shapes[at], state.at[shape] = shape, at
  for follow in pairs(state.followers) do
    follow:_came(shape)
  end
end

-- Takes the shape of a chain that changes, which gets another when all of the changed rows are read.
local function loosen(state, chain)
  if chain.shape then
    takeShape(state, chain.shape)
    chain.shape = nil
    state.loose[#state.loose + 1] = chain
  end
end

local function newChain(state)
  local chain = {}
  state.loose[#state.loose + 1] = chain
  return chain
end

-- A run that went: what was above it and what was below it are chains of their own.
local function takeRun(state, run)
  local chain = run.chain
  loosen(state, chain)
  local rest ---@type onlr.grid.Chain?
  local place = 1
  while chain[place] ~= run do
    place = place + 1
  end
  for i = place, #chain do
    if i > place then
      rest = rest or newChain(state)
      rest[#rest + 1], chain[i].chain = chain[i], rest
    end
    chain[i] = nil
  end
  run.chain = nil
  chain.gone = #chain == 0
end

-- The run of a chain in this row or the one beside it that touches a run's top or bottom side, as wide as it.
local function touching(state, run, step)
  local edge = step < 0 and run.y or run.y + run.height
  for row = run.row, run.row + step, step do
    local other = state.rows[row] and state.rows[row].lefts[quant(run.x)]
    while other do
      if other ~= run and other.chain and math.abs(other.width - run.width) <= EPS
        and math.abs((step < 0 and other.y + other.height or other.y) - edge) <= EPS then
        return other
      end
      other = other.below
    end
  end
end

-- A run that came joins the chain that ends above it and the one that begins below it.
local function giveRun(state, run)
  local above, below = touching(state, run, -1), touching(state, run, 1)
  local chain = above and above.chain[#above.chain] == above and above.chain or nil
  if chain then
    loosen(state, chain)
  else
    chain = newChain(state)
  end
  chain[#chain + 1], run.chain = run, chain
  local under = below and below.chain[1] == below and below.chain or nil
  if under then
    loosen(state, under)
    for i = 1, #under do
      chain[#chain + 1], under[i].chain = under[i], chain
      under[i] = nil
    end
    under.gone = true
  end
end

-- Reads a row's runs, and the cells of it that have other shapes. A cell whose tile and flips are as before keeps its shapes.
local function readShapes(grid, row, before)
  local tileset = grid.tileset
  local w, h, count = tileset.tileWidth, tileset.tileHeight, tileset.count
  local line, flipLine = grid._values[row], grid._flips[row]
  local top = (row - 1) * h
  local runs, others, plain, joined = {}, {}, true, nil
  for column = 1, grid.columns do
    local tile = line[column]
    local filled = tile > 0 and tile <= count
    local custom = filled and tileset:getShapes(tile) or nil
    if custom then
      plain, joined = false, nil
      local flips = flipLine[column]
      local kept = before and before.others[column]
      kept = kept and kept.tile == tile and kept.flips == flips and kept or nil
      local shapes = {}
      for _, shape in ipairs(custom) do
        if shape.kind == "rectangle" then
          local s = transformShape(shape, w, h, flips, (column - 1) * w, top)
          runs[#runs + 1] = { x = s.x, y = s.y, width = s.width, height = s.height, row = row, first = column, last = column }
        elseif not kept then
          local s = transformShape(shape, w, h, flips, (column - 1) * w, top)
          s.column, s.row, s.columns, s.rows, s.tile = column, row, 1, 1, tile
          shapes[#shapes + 1] = s
        end
      end
      if kept or #shapes > 0 then
        others[column] = kept or { tile = tile, flips = flips, shapes = shapes }
      end
    elseif not filled or tileset:getProperties(tile).collidable ~= true then
      joined = nil
    elseif joined then
      joined.width, joined.last = joined.width + w, column
    else
      joined = { x = (column - 1) * w, y = top, width = w, height = h, row = row, first = column, last = column }
      runs[#runs + 1] = joined
    end
  end
  if not plain and #runs > 1 then
    table.sort(runs, function(a, b)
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
    local out = { runs[1] }
    for i = 2, #runs do
      local run, prev = runs[i], out[#out]
      if math.abs(prev.y - run.y) <= EPS and math.abs(prev.height - run.height) <= EPS
        and math.abs(prev.x + prev.width - run.x) <= EPS then
        prev.width = run.x + run.width - prev.x
        prev.first, prev.last = math.min(prev.first, run.first), math.max(prev.last, run.last)
      else
        out[#out + 1] = run
      end
    end
    runs = out
  end
  return runs, others
end

-- Reads a row again, and changes only what differs from what it had.
local function readRowShapes(grid, state, row)
  local before = state.rows[row]
  local runs, others = readShapes(grid, row, before)
  if before then
    for i, run in ipairs(runs) do
      local old = before.lefts[quant(run.x)]
      while old and (old.kept or math.abs(old.width - run.width) > EPS or math.abs(old.y - run.y) > EPS
        or math.abs(old.height - run.height) > EPS) do
        old = old.below
      end
      if old then
        old.kept, old.first, old.last = true, run.first, run.last
        runs[i] = old
      end
    end
    for _, run in ipairs(before.runs) do
      if not run.kept then
        takeRun(state, run)
      end
      run.kept, run.below = nil, nil
    end
  end
  local lefts = {}
  for _, run in ipairs(runs) do
    local x = quant(run.x)
    run.below, lefts[x] = lefts[x], run
  end
  state.rows[row] = { runs = runs, lefts = lefts, others = others }
  for _, run in ipairs(runs) do
    if not run.chain then
      giveRun(state, run)
    end
  end
  for column = 1, grid.columns do
    local old, now = before and before.others[column], others[column]
    if old ~= now then
      for _, shape in ipairs(old and old.shapes or {}) do
        takeShape(state, shape)
      end
      for _, shape in ipairs(now and now.shapes or {}) do
        giveShape(state, shape)
      end
    end
  end
end

-- The shape of a chain: the rectangle around its runs, with the cells that it covers.
local function shapeOf(chain)
  local top, bottom = chain[1], chain[#chain]
  local first, last = top.first, top.last
  for i = 2, #chain do
    first, last = math.min(first, chain[i].first), math.max(last, chain[i].last)
  end
  return {
    kind = "rectangle", x = top.x, y = top.y, width = top.width, height = bottom.y + bottom.height - top.y,
    column = first, row = top.row, columns = last - first + 1, rows = bottom.row - top.row + 1,
  }
end

-- Brings the collision shapes up to date with the cells: the rows that changed, or all for another tileset or size.
function Grid:_collide()
  local state = self._shapes
  if not state then
    state = { followers = setmetatable({}, { __mode = "k" }), shapes = {}, at = {}, rows = {}, dirty = {}, changed = {}, loose = {} }
    self._shapes = state
  end
  self:_fresh()
  local tileset = self.tileset
  if state.all or state.tileset ~= tileset then
    for i = #state.shapes, 1, -1 do
      takeShape(state, state.shapes[i])
    end
    state.rows, state.dirty, state.changed, state.all, state.tileset = {}, {}, {}, nil, tileset
    for row = 1, tileset and self.rows or 0 do
      readRowShapes(self, state, row)
    end
  elseif #state.dirty > 0 then
    for i, row in ipairs(state.dirty) do
      state.dirty[i], state.changed[row] = nil, nil
      if tileset then
        readRowShapes(self, state, row)
      end
    end
  end
  for i, chain in ipairs(state.loose) do
    if not chain.gone and not chain.shape then
      chain.shape = shapeOf(chain)
      giveShape(state, chain.shape)
    end
    state.loose[i] = nil
  end
  return state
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

---Get custom properties of the whole grid as a table of name to value.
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

---Get one custom property of the whole grid by name, or nil when absent.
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

---Set or remove a custom property on the whole grid (string, number, boolean, or nil to remove).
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
    if value ~= value or value == math.huge or value == -math.huge then
      error(("onlr.grid of the node %s: property %q must be a finite number"):format(self.node.name, name), 2)
    end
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

---Get the tileset custom properties for a 1-based cell.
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

---Get all collision shapes across the grid in grid-local pixels, with adjacent aligned rectangles merged. Read-only.
---@return onlr.GridShape[]
function Grid:getCollisionShapes()
  return self:_collide().shapes
end

---What changed in a grid's collision shapes since the last time that it was asked.
---@class onlr.GridFollow
---@field private grid onlr.grid
---@field private gone onlr.GridShape[]
---@field private came onlr.GridShape[]
---@field private at table<onlr.GridShape, integer> where a shape that came is in came
local Follow = {}
Follow.__index = Follow

function Follow:_came(shape)
  self.came[#self.came + 1] = shape
  self.at[shape] = #self.came
end

-- One that came and went between two calls is told in neither list.
function Follow:_went(shape)
  local at = self.at[shape]
  if not at then
    self.gone[#self.gone + 1] = shape
    return
  end
  local last = self.came[#self.came]
  self.came[at], self.at[last] = last, at
  self.came[#self.came], self.at[shape] = nil, nil
end

---Get the shapes that went and those that came since the last call; the first call gives them all.
---@return onlr.GridShape[] gone, onlr.GridShape[] came
function Follow:changes()
  self.grid:_collide()
  local gone, came = self.gone, self.came
  self.gone, self.came, self.at = {}, {}, {}
  return gone, came
end

---Follow the grid's collision shapes, to change only what a changed tile changes.
---@return onlr.GridFollow
function Grid:followCollision()
  local state = self:_collide()
  local follow = setmetatable({ grid = self, gone = {}, came = {}, at = {} }, Follow)
  for _, shape in ipairs(state.shapes) do
    follow:_came(shape)
  end
  state.followers[follow] = true
  return follow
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
  if flips ~= nil and type(flips) ~= "string" then
    error(("onlr.grid of the node %s: flips must be a string of h, v, and d, not %s"):format(self.node.name, type(flips)), 2)
  end
  for letter in (flips or ""):gmatch(".") do
    f = bit.bor(f, ((letter == "h" and FLIP_H) or (letter == "v" and FLIP_V) or (letter == "d" and FLIP_D) or
      error(("onlr.grid: flips are h, v and d, not %s"):format(letter), 2)))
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

---Revision number that grows whenever cells or grid dimensions change.
---@return integer
---@pure
function Grid:getVersion()
  self:_fresh()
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
