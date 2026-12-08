-- The component type astar.finder: finds the cheapest path through its node's onlr.grid with xiejiangzhi's astar (DESIGN 11.18).
-- A cell's number says what it costs to step into it, as costs lists: a swamp that costs 3 is crossed only when going round costs
-- more. A cell whose number costs lists not is blocked. It reads the grid each time it finds a path, so a cell that a script sets is
-- in the next path.
local onlr = require("onlr")
local AStar = require("astar")

---Finds the cheapest path through its node's onlr.grid.
---@class astar.finder : onlr.Component
---@field private nodes table[][] the library's node of each cell, by row and column, made once, as the library takes a node by its table
---@field private costOf table<number, number> the cost of each cell's number, from costs
---@field private cells number[][] the grid's cells, read when a path is found
---@field private cheapest number the least of those costs, which the estimate of the way left multiplies
local Finder = {}

Finder.needs = { "onlr.grid" }

Finder.diagonal = onlr.property.bool(true, {
  description = "Steps go to the 8 cells around, not only the 4 beside. A diagonal step never cuts a blocked cell's corner",
})
Finder.costs = onlr.property.list(onlr.property.group({
  cell = onlr.property.number(0, { description = "A cell's number in the grid" }),
  cost = onlr.property.number(1, { min = 0.001, description = "What a step into such a cell costs: 1 for open ground, 3 for a swamp" }),
}), {
  description = "What a step into each kind of cell costs. A cell whose number is not listed is blocked. Empty: 0 costs 1, and every other number is blocked",
})

local SQRT2 = math.sqrt(2)
local SIDES = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
local CORNERS = { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

-- The library's node of a cell, made once: the library tells nodes apart by their tables.
local function nodeAt(self, column, row)
  local line = self.nodes[row]
  if not line then
    line = {}
    self.nodes[row] = line
  end
  local node = line[column]
  if not node then
    node = { x = column, y = row }
    line[column] = node
  end
  return node
end

-- The cost of stepping into a cell, or nil when it is blocked or outside the grid.
local function costAt(self, column, row)
  local line = self.cells[row]
  local value = line and line[column]
  return value and self.costOf[value]
end

-- The map that the library asks: the neighbours of a cell, the cost of a step and the estimate of the way left.
local map = {}

function map:get_neighbors(node, _, add, finder)
  local x, y = node.x, node.y
  for _, d in ipairs(SIDES) do
    local cost = costAt(finder, x + d[1], y + d[2])
    if cost then
      add(nodeAt(finder, x + d[1], y + d[2]), cost)
    end
  end
  if finder.diagonal then
    for _, d in ipairs(CORNERS) do
      local cost = costAt(finder, x + d[1], y + d[2])
      if cost and costAt(finder, x + d[1], y) and costAt(finder, x, y + d[2]) then
        add(nodeAt(finder, x + d[1], y + d[2]), cost * SQRT2)
      end
    end
  end
end

function map:get_cost(from, to, finder)
  local cost = costAt(finder, to.x, to.y) or math.huge
  return (from.x ~= to.x and from.y ~= to.y) and cost * SQRT2 or cost
end

-- The least cost of the way left, the octile distance at the cheapest cost, so the path found is the cheapest.
function map:estimate_cost(from, to, finder)
  local dx, dy = math.abs(from.x - to.x), math.abs(from.y - to.y)
  if not finder.diagonal then
    return (dx + dy) * finder.cheapest
  end
  return (math.max(dx, dy) + (SQRT2 - 1) * math.min(dx, dy)) * finder.cheapest
end

local astar = AStar.new(map)

function Finder:load()
  self.nodes = {}
end

-- Reads costs into the cost of each number, and the grid's cells as they are now.
function Finder:_read()
  self.cells = self.node.components.onlr.grid:getCells()
  self.costOf, self.cheapest = {}, math.huge
  if #self.costs == 0 then
    self.costOf[0], self.cheapest = 1, 1
  end
  for _, entry in ipairs(self.costs) do
    self.costOf[entry.cell] = entry.cost
    self.cheapest = math.min(self.cheapest, entry.cost)
  end
end

-- Not called by the engine: scripts and astar.mover call these.

---The cheapest path between two cells, by their columns and rows from 1: the cells that it steps into, without the first, as
---columns and rows, column, row, column, row, and what it costs. nil when there is none: an end outside the grid or blocked, or
---no way between them. The first cell may be blocked, as a walker that stands on a wall still finds its way off it.
---@param fromColumn integer
---@param fromRow integer
---@param toColumn integer
---@param toRow integer
---@return integer[]? cells, number? cost
function Finder:findCells(fromColumn, fromRow, toColumn, toRow)
  local grid = self.node.components.onlr.grid --[[@as onlr.grid]]
  self:_read()
  if not grid:contains(fromColumn, fromRow) or not costAt(self, toColumn, toRow) then
    return nil
  end
  local start, goal = nodeAt(self, fromColumn, fromRow), nodeAt(self, toColumn, toRow)
  if start == goal then
    return {}, 0
  end
  local path, g = astar:find(start, goal, self)
  if not path then
    return nil
  end
  local cells = {}
  for i = 2, #path do
    cells[#cells + 1] = path[i].x
    cells[#cells + 1] = path[i].y
  end
  return cells, g[goal]
end

---The cheapest path between two places in the world: the middles of the cells that it steps into, in the world, x, y, x, y, as
---love.graphics.line takes them, ending at the middle of the cell of the end, and what it costs. nil when there is none.
---@param fromX number
---@param fromY number
---@param toX number
---@param toY number
---@return number[]? points, number? cost
function Finder:find(fromX, fromY, toX, toY)
  local grid = self.node.components.onlr.grid --[[@as onlr.grid]]
  local fc, fr = grid:toCell(fromX, fromY)
  local tc, tr = grid:toCell(toX, toY)
  local cells, cost = self:findCells(fc, fr, tc, tr)
  if not cells then
    return nil
  end
  local points = {}
  for i = 1, #cells, 2 do
    points[i], points[i + 1] = grid:toWorld(cells[i], cells[i + 1])
  end
  return points, cost
end

---Whether a cell can be stepped into: inside the grid, and its number is in costs.
---@param column integer
---@param row integer
---@return boolean
function Finder:isOpen(column, row)
  self:_read()
  return costAt(self, column, row) ~= nil
end

return Finder
