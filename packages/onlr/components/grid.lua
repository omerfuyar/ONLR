-- The component type onlr.grid: a node's grid of cells, each a number (DESIGN 10). It draws nothing in the game: astar.finder
-- finds paths through it, and a script reads and sets its cells, as onlr.shape is the one outline that paints, collides and casts a
-- shadow. Its top left corner is at the node's place, and the node's turn and scale turn and scale it, as a map's are (11.7).
local onlr = require("onlr")

---A node's grid of cells, each a number: what a cell is, such as 0 for open ground, 1 for a wall and 2 for a swamp, is the game's.
---@class onlr.grid : onlr.Component
---@field private _values number[][]? the cells read from cells, by row, then column
---@field private _read string[]? the rows of text that _values was read from, to tell when a script changed them
---@field private _readOf table? the list that they were read from
---@field private _size integer[]? the columns and rows that _values was read at
local Grid = {}

Grid.cellSize = onlr.property.vector(16, 16, { description = "A cell's width and height, in the node's space" })
Grid.columns = onlr.property.integer(8, { min = 1 })
Grid.rows = onlr.property.integer(8, { min = 1 })
Grid.cells = onlr.property.list(onlr.property.string(""), {
  description = "Each row, from the top: its cells' numbers, from the left, parted by spaces, such as 0 0 1 0. A cell that its row does not name is 0",
})

-- A row of text read into its numbers, columns of them.
local function readRow(self, text, row, columns)
  local values, column = {}, 0
  for word in (text or ""):gmatch("%S+") do
    column = column + 1
    if column > columns then
      break
    end
    local value = tonumber(word)
    if not value then
      error(("onlr.grid of the node %s: the cell %d of the row %d is %q, which is no number"):format(self.node.name, column, row, word), 0)
    end
    values[column] = value
  end
  for c = column + 1, columns do
    values[c] = 0
  end
  return values
end

-- Reads the cells again where a script changed them: a row whose text is another, or all of them for another size or list. A row's
-- text is compared as Lua compares texts, at once, so it costs one comparison a row.
function Grid:_fresh()
  local cells, columns, rows = self.cells, self.columns, self.rows
  local size, read = self._size, self._read
  if not size or not read or self._readOf ~= cells or size[1] ~= columns or size[2] ~= rows then
    self._values, self._read, self._readOf, self._size = {}, {}, cells, { columns, rows }
    for r = 1, rows do
      self._values[r] = readRow(self, cells[r], r, columns)
      self._read[r] = cells[r]
    end
    return
  end
  for r = 1, rows do
    if cells[r] ~= read[r] then
      self._values[r] = readRow(self, cells[r], r, columns)
      read[r] = cells[r]
    end
  end
end

-- Not called by the engine: scripts and other packages call these.

---Whether a column and a row, from 1, are a cell of the grid.
---@param column integer
---@param row integer
---@return boolean
function Grid:contains(column, row)
  return column >= 1 and row >= 1 and column <= self.columns and row <= self.rows and column % 1 == 0 and row % 1 == 0
end

---The number of the cell at a column and a row, from 1, or nil outside the grid.
---@param column integer
---@param row integer
---@return number?
function Grid:get(column, row)
  if not self:contains(column, row) then
    return nil
  end
  self:_fresh()
  return self._values[row][column]
end

---Sets the number of the cell at a column and a row, from 1: its row of cells changes, so the node file's form of it and every
---reader, such as a finder's next path, see it. A cell outside the grid is an error.
---@param column integer
---@param row integer
---@param value number
function Grid:set(column, row, value)
  if not self:contains(column, row) then
    error(("onlr.grid of the node %s: there is no cell at column %s, row %s"):format(self.node.name, tostring(column), tostring(row)), 2)
  end
  if type(value) ~= "number" then
    error(("onlr.grid of the node %s: a cell is a number, not %s"):format(self.node.name, type(value)), 2)
  end
  self:_fresh()
  local values = self._values[row]
  values[column] = value
  local words = {}
  for c = 1, self.columns do
    words[c] = ("%.14g"):format(values[c])
  end
  local cells = self.cells
  for r = #cells + 1, row - 1 do
    cells[r] = ""
    self._read[r] = ""
  end
  cells[row] = table.concat(words, " ")
  self._read[row] = cells[row]
end

---Every cell's number, by row and then column, as they are now: getCells()[row][column]. The list is the engine's own, as
---getChildren's is: read it, and change a cell with set. A finder reads it once for a path, rather than calling get for each cell.
---@return number[][]
function Grid:getCells()
  self:_fresh()
  return self._values
end

---The column and the row, from 1, of the cell at a place in the world; they may be outside the grid, which contains tells.
---@param x number
---@param y number
---@return integer column, integer row
function Grid:toCell(x, y)
  local lx, ly = self.node:toLocal(x, y)
  return math.floor(lx / self.cellSize.x) + 1, math.floor(ly / self.cellSize.y) + 1
end

---The place in the world of the middle of a cell, by its column and row from 1.
---@param column integer
---@param row integer
---@return number x, number y
function Grid:toWorld(column, row)
  return self.node:toWorld((column - 0.5) * self.cellSize.x, (row - 0.5) * self.cellSize.y)
end

function Grid:bounds()
  return 0, 0, self.columns * self.cellSize.x, self.rows * self.cellSize.y
end

-- The grid's edge, and while its node is chosen its lines and the cells that are not 0, tinted by their number, which only the
-- editor shows (DESIGN 6.5).
local TINTS = { { 0.95, 0.4, 0.35 }, { 0.4, 0.75, 0.4 }, { 0.4, 0.6, 1 }, { 0.95, 0.8, 0.3 }, { 0.8, 0.5, 0.95 } }

function Grid:drawMarks(chosen)
  local w, h = self.cellSize.x, self.cellSize.y
  local columns, rows = self.columns, self.rows
  if chosen then
    local ok = pcall(self._fresh, self)
    for r = 1, ok and rows or 0 do
      for c = 1, columns do
        local value = self._values[r][c]
        if value ~= 0 then
          local tint = TINTS[(math.floor(math.abs(value)) - 1) % #TINTS + 1]
          love.graphics.setColor(tint[1], tint[2], tint[3], 0.45)
          love.graphics.rectangle("fill", (c - 1) * w, (r - 1) * h, w, h)
        end
      end
    end
    love.graphics.setColor(0.6, 0.9, 1, 0.35)
    for c = 1, columns - 1 do
      love.graphics.line(c * w, 0, c * w, rows * h)
    end
    for r = 1, rows - 1 do
      love.graphics.line(0, r * h, columns * w, r * h)
    end
  end
  love.graphics.setColor(0.6, 0.9, 1, chosen and 1 or 0.5)
  love.graphics.rectangle("line", 0, 0, columns * w, rows * h)
end

return Grid
