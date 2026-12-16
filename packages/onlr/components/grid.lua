-- The component type onlr.grid: a layer of tiles at its node, its cells in the node file, drawn from its tileset with a LÖVE sprite
-- batch, as onlr.sprite draws an image (DESIGN 10, 11.7). Its top left corner is at the node's place, and the node's turn and scale
-- turn and scale it. It is the one owner of its tiles (0.1): bump.body and physics.collider make its collidable cells collide, and
-- astar.finder finds paths through them, reading them here, as they read onlr.shape (11.3, 11.4, 11.18).
-- A cell is its tile's number in the tileset, from 1, 0 for none, with h, v and d after it for a tile flipped across, flipped down,
-- or flipped along its diagonal, as Tiled keeps them: "12h", "7vd".
local onlr = require("onlr")

---A layer of tiles at its node, drawn from its tileset.
---@class onlr.grid : onlr.Component
---@field private _values integer[][]? each cell's tile, by row, then column
---@field private _flips integer[][]? each cell's flips: 1 across, 2 down, 4 along the diagonal
---@field private _read string[]? the rows' texts that _values was read from, to tell when a script changed one
---@field private _readOf table? the list that they were read from
---@field private _size integer[]? the columns and the rows that _values was read at
---@field private _batch love.SpriteBatch? the cells, drawn
---@field private _batchOf onlr.Tileset? the tileset that the batch draws
---@field private _dirty boolean the batch is made again before the next draw
---@field private _changed integer[]? the cells that update gathers, column and row after each other, kept between frames
---@field private _moving {index: integer, column: integer, row: integer, tile: integer, shown: integer}[] the animated cells in the batch
---@field private _time number the seconds that its animations have played
local Grid = {}

Grid.tileset = onlr.property.tileset({ description = "The tileset whose tiles the cells name, a file of tilesets/. Its tiles' size is the cells'" })
Grid.columns = onlr.property.integer(20, { min = 1 })
Grid.rows = onlr.property.integer(15, { min = 1 })
Grid.cells = onlr.property.list(onlr.property.string(""), {
  description = "Each row, from the top: its cells' tiles, from the left, parted by spaces, such as 0 3 3 12h. 0 is none, and a cell that its row does not name is 0. h, v and d flip a tile across, down and along its diagonal",
})
Grid.color = onlr.property.color({ 1, 1, 1, 1 }, { description = "What the tiles are multiplied by, as love.graphics.setColor does" })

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
    self._dirty = true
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
      if changed then
        local before, beforeFlips = self._values[r], self._flips[r]
        for c = 1, columns do
          if before[c] ~= values[c] or beforeFlips[c] ~= flips[c] then
            changed[#changed + 1], changed[#changed + 2] = c, r
          end
        end
      end
      self._values[r], self._flips[r] = values, flips
      read[r] = cells[r]
      self._dirty = true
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

-- Makes the batch again from the cells; a tile above the tileset's count is skipped cleanly (DESIGN 11.7).
function Grid:_build()
  local tileset = self.tileset
  self._dirty = false
  self._moving = {}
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
  for row = 1, self.rows do
    local line = self._values[row]
    for column = 1, self.columns do
      local tile = line[column]
      if tile > 0 and tile <= tileset.count then
        local shown = tileset:frameAt(tile, self._time or 0)
        if shown >= 1 and shown <= tileset.count and tileset.quads[shown] then
          local index = put(self, tileset, nil, column, row, shown)
          if tileset:isAnimated(tile) then
            self._moving[#self._moving + 1] = { index = index, column = column, row = row, tile = tile, shown = shown }
          end
        end
      end
    end
  end
end

-- Moves the animated cells on to the frames of the time.
function Grid:_animate(dt)
  self._time = (self._time or 0) + dt
  local tileset = self._batchOf
  if not tileset or self._dirty then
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
  if self._dirty or self._batchOf ~= self.tileset then
    self:_build()
  end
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

---A cell's width and height, its tileset's tiles', in the node's space; nil without a tileset.
---@return number? width, number? height
function Grid:getCellSize()
  local tileset = self.tileset
  if not tileset then
    return nil, nil
  end
  return tileset.tileWidth, tileset.tileHeight
end

---Whether a column and a row, from 1, are a cell of the grid.
---@param column integer
---@param row integer
---@return boolean
function Grid:contains(column, row)
  return column >= 1 and row >= 1 and column <= self.columns and row <= self.rows and column % 1 == 0 and row % 1 == 0
end

---The tile of a cell, by its column and row from 1, 0 for none, and its flips, such as "hv", "" for none; nil outside the grid.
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

---Every cell's tile, as rows of numbers, tiles[row][column], 0 for none, read from cells as they are now: for what reads many cells at
---once, as astar.finder does, which a call of get for each would read again. The grid keeps the table: do not change it, but set a cell
---with set, or its row in cells.
---@return integer[][]
function Grid:getTiles()
  self:_fresh()
  return self._values
end

---The properties of a cell's tile in its tileset, such as collidable and cost: an empty table for no tile, outside the grid, or a
---tile that has none.
---@param column integer
---@param row integer
---@return table<string, any>
function Grid:getProperties(column, row)
  local tile = self:get(column, row)
  local tileset = self.tileset
  if not tile or tile == 0 or not tileset then
    return tileset and tileset:getProperties(0) or {}
  end
  return tileset:getProperties(tile)
end

---Sets a cell's tile, by its column and row from 1, 0 for none, flipped as flips says, such as "h", or not when it is left out. The
---node is told tileChanged(column, row) at once, so a wall that a script puts stops a body in the same frame (DESIGN 11.7).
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
  self._dirty = true
  self.node:send("tileChanged", column, row)
end

---The column and the row, from 1, of the cell at a place in the world; outside the grid when the place is.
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

---The place in the world of a cell's top left corner, by its column and row from 1.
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
