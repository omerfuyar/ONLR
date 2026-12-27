-- The component type astar.finder: finds the cheapest path through the tiles of grids, the onlr.grid of the nodes that it names or of
-- every node under its own, with xiejiangzhi's astar (DESIGN 11.18). A tile's properties in its tileset say what it is: cost, what a
-- step into it costs, 1 when it has none, and collidable, which blocks it, as it blocks a body (11.3, 11.4). It reads the grids each
-- time it finds a path, so a cell that a script sets, or a cost that it changes, is in the next path.
local onlr = require("onlr")
local AStar = require("astar")

---Finds the shortest path through tile grids.
---@class astar.finder : onlr.Component
---@field private nodes table[][] the library's node of each cell, by row and column, made once, as the library takes a node by its table
---@field private read onlr.grid[] the grids that it reads, the top one first
---@field private tiles integer[][][] each grid's tiles, as getTiles gives them
---@field private width integer the columns of the largest grid
---@field private height integer the rows of the largest grid
---@field private cheapest number the least cost of a step, which the estimate of the way left multiplies
---@field private first onlr.grid the first grid that it reads, whose cells place the paths
---@field private unitW integer unit width in tiles for the current search
---@field private unitH integer unit height in tiles for the current search
local Finder = {}

Finder.description = "Finds the shortest path through tile grids."

Finder.diagonal = onlr.property.bool(true, {
  description = "Allow diagonal movement between adjacent cells without cutting blocked corners",
})
Finder.grids = onlr.property.list(onlr.property.node(), {
  description = "Grid nodes to pathfind across; leave empty to use all grids on or under this node",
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

-- The cost of stepping into a cell, or nil when it is blocked or outside the grids: blocked when a tile of a grid that it reads
-- collides, else the cost of the topmost tile that names one, else 1.
local function costAt(self, column, row)
  if column < 1 or row < 1 or column > self.width or row > self.height then
    return nil
  end
  local cost
  for i, grid in ipairs(self.read) do
    local line = self.tiles[i][row]
    local tile = line and line[column]
    if tile and tile > 0 then
      if grid.tileset:isCollidable(tile) then
        return nil
      end
      cost = cost or grid.tileset:getProperties(tile).cost
    end
  end
  return cost or 1
end

-- Validates optional unit footprint size in tiles (1x1 when omitted).
local function checkSize(self, width, height)
  local w = width == nil and 1 or width
  local h = height == nil and 1 or height
  if type(w) ~= "number" or w < 1 or w % 1 ~= 0 or type(h) ~= "number" or h < 1 or h % 1 ~= 0 then
    error(("astar.finder of the node %s: unit size must be whole numbers of 1 or more, not %s by %s"):format(
      self.node.name, tostring(width), tostring(height)), 0)
  end
  return w, h
end

-- The cost of stepping a unit of size uw by uh into its top-left anchor cell (column, row), or nil when any cell of its
-- footprint is blocked or outside the grids: the highest cell cost across the footprint.
local function footprintCost(self, column, row, uw, uh)
  if uw == 1 and uh == 1 then
    return costAt(self, column, row)
  end
  if column < 1 or row < 1 or column + uw - 1 > self.width or row + uh - 1 > self.height then
    return nil
  end
  local highest
  for r = row, row + uh - 1 do
    for c = column, column + uw - 1 do
      local step = costAt(self, c, r)
      if not step then
        return nil
      end
      if not highest or step > highest then
        highest = step
      end
    end
  end
  return highest
end

-- The map that the library asks: the neighbours of a cell, the cost of a step and the estimate of the way left.
local map = {}

function map:get_neighbors(node, _, add, finder)
  local x, y = node.x, node.y
  local uw, uh = finder.unitW, finder.unitH
  for _, d in ipairs(SIDES) do
    local cost = footprintCost(finder, x + d[1], y + d[2], uw, uh)
    if cost then
      add(nodeAt(finder, x + d[1], y + d[2]), cost)
    end
  end
  if finder.diagonal then
    for _, d in ipairs(CORNERS) do
      local cost = footprintCost(finder, x + d[1], y + d[2], uw, uh)
      if cost and footprintCost(finder, x + d[1], y, uw, uh) and footprintCost(finder, x, y + d[2], uw, uh) then
        add(nodeAt(finder, x + d[1], y + d[2]), cost * SQRT2)
      end
    end
  end
end

function map:get_cost(from, to, finder)
  local cost = footprintCost(finder, to.x, to.y, finder.unitW, finder.unitH) or math.huge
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
  self.unitW, self.unitH = 1, 1
end

-- A cost that a tileset gives, checked: a number more than 0.
local function checkCost(self, cost, tile, tileset)
  if cost ~= nil and (type(cost) ~= "number" or cost <= 0) then
    error(("astar.finder of the node %s: the cost of the tile %d of the tileset %s is %s, and a cost is a number more than 0"):format(
      self.node.name, tile, tileset.path, tostring(cost)), 0)
  end
  return cost
end

-- The z that a node draws at: its own added to its parents' (DESIGN 5).
local function zOf(node)
  local z = 0
  while node do
    z = z + node:getZ()
    node = node:getParent()
  end
  return z
end

-- The grids of a node and of every node under it, in the order of the tree.
local function gather(node, out)
  local grid = node.components.onlr and node.components.onlr.grid
  if grid then
    out[#out + 1] = grid
  end
  for _, child in ipairs(node:getChildren()) do
    gather(child, out)
  end
  return out
end

-- Reads the grids as they are now: those that it names, or those under its node, the top one first, their tiles and the least cost.
-- They lie on one another: a cell's size and a cell's place are the same in each.
function Finder:_read()
  local found = {}
  if #self.grids == 0 then
    gather(self.node, found)
  else
    for i, node in ipairs(self.grids) do
      local grid = node and node.components.onlr and node.components.onlr.grid
      if not grid then
        error(("astar.finder of the node %s: the grid %d that it names, %s, has no onlr.grid"):format(self.node.name, i, node and node.name or "nil"), 0)
      end
      found[#found + 1] = grid
    end
  end
  -- the top one first: by the z that they draw at, and of the same z the later in the tree, as they draw (DESIGN 5)
  local order = {}
  for i, grid in ipairs(found) do
    order[grid] = i
  end
  table.sort(found, function(a, b)
    local za, zb = zOf(a.node), zOf(b.node)
    if za ~= zb then
      return za > zb
    end
    return order[a] > order[b]
  end)
  self.read, self.tiles, self.width, self.height, self.cheapest = {}, {}, 0, 0, 1
  local first, fx, fy, fw, fh
  for _, grid in ipairs(found) do
    local w, h = grid:getCellSize()
    if w then
      local x, y = grid:toWorld(1, 1)
      local x2, y2 = grid:toWorld(2, 2)
      if not first then
        first, fx, fy, fw, fh = grid, x, y, x2 - x, y2 - y
      elseif math.abs(x - fx) > 1e-6 or math.abs(y - fy) > 1e-6 or math.abs(x2 - x - fw) > 1e-6 or math.abs(y2 - y - fh) > 1e-6 then
        error(("astar.finder of the node %s: the cells of the grid %s are not where those of %s are, and the grids that it reads lie on one another, of one cell's size"):format(
          self.node.name, grid.node.name, first.node.name), 0)
      end
      self.read[#self.read + 1] = grid
      self.tiles[#self.tiles + 1] = grid:getTiles()
      self.width, self.height = math.max(self.width, grid.columns), math.max(self.height, grid.rows)
      for tile, entry in pairs(grid.tileset.tiles) do
        local cost = checkCost(self, entry.properties and entry.properties.cost, tile, grid.tileset)
        if cost then
          self.cheapest = math.min(self.cheapest, cost)
        end
      end
    end
  end
  self.first = first
  if not first then
    error(("astar.finder of the node %s finds no grid with a tileset to read"):format(self.node.name), 0)
  end
end

-- Internal helpers assuming self:_read() has already populated self.first and self.read.
function Finder:_toTile(x, y, uw, uh)
  local w, h = self.first:getCellSize()
  local lx, ly = self.first.node:toLocal(x, y)
  return math.floor(lx / (w or 1) - (uw - 1) * 0.5) + 1, math.floor(ly / (h or 1) - (uh - 1) * 0.5) + 1
end

function Finder:_toWorld(column, row, uw, uh)
  local w, h = self.first:getCellSize()
  return self.first.node:toWorld((column - 1 + uw * 0.5) * (w or 0), (row - 1 + uh * 0.5) * (h or 0))
end

function Finder:_findCells(fromColumn, fromRow, toColumn, toRow, uw, uh)
  if fromColumn < 1 or fromRow < 1 or fromColumn + uw - 1 > self.width or fromRow + uh - 1 > self.height
    or not footprintCost(self, toColumn, toRow, uw, uh) then
    return nil
  end
  local start, goal = nodeAt(self, fromColumn, fromRow), nodeAt(self, toColumn, toRow)
  if start == goal then
    return {}, 0
  end
  self.unitW, self.unitH = uw, uh
  local path, g = astar:find(start, goal, self)
  self.unitW, self.unitH = 1, 1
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

-- Records the grids currently read by this finder and their versions/tilesets for astar.mover repath checks.
function Finder:_snapshotGrids(gridsOut, versionsOut, tilesetsOut)
  local read = self.read or {}
  local n = #read
  for i = 1, n do
    local g = read[i]
    gridsOut[i] = g
    versionsOut[i] = g:getVersion()
    tilesetsOut[i] = g.tileset
  end
  for i = #gridsOut, n + 1, -1 do
    gridsOut[i], versionsOut[i], tilesetsOut[i] = nil, nil, nil
  end
end

-- Whether any grid snapshotted by _snapshotGrids has changed tiles, tileset, or been destroyed.
function Finder:_gridsChanged(grids, versions, tilesets)
  for i = 1, #grids do
    local g = grids[i]
    if g.node:isDestroyed() or g:getVersion() ~= versions[i] or g.tileset ~= tilesets[i] then
      return true
    end
  end
  return false
end

-- Not called by the engine: scripts and astar.mover call these.

---Find the shortest path between two grid cells.
---@param fromColumn integer
---@param fromRow integer
---@param toColumn integer
---@param toRow integer
---@param width? integer Unit width in tiles (default 1)
---@param height? integer Unit height in tiles (default 1)
---@return integer[]? cells, number? cost Flat 1-based column/row path (nil if blocked or unreachable) and total cost
function Finder:findCells(fromColumn, fromRow, toColumn, toRow, width, height)
  local uw, uh = checkSize(self, width, height)
  self:_read()
  return self:_findCells(fromColumn, fromRow, toColumn, toRow, uw, uh)
end

---Get the 1-based top-left grid cell for a unit centered at a world position.
---@param x number
---@param y number
---@param width? integer Unit width in tiles (default 1)
---@param height? integer Unit height in tiles (default 1)
---@return integer column, integer row
function Finder:toTile(x, y, width, height)
  local uw, uh = checkSize(self, width, height)
  self:_read()
  return self:_toTile(x, y, uw, uh)
end

---Get the world position of the centre of a cell (or unit footprint anchored at that cell).
---@param column integer
---@param row integer
---@param width? integer Unit width in tiles (default 1)
---@param height? integer Unit height in tiles (default 1)
---@return number x, number y
function Finder:toWorld(column, row, width, height)
  local uw, uh = checkSize(self, width, height)
  self:_read()
  return self:_toWorld(column, row, uw, uh)
end

---Find the shortest path between two world positions.
---@param fromX number
---@param fromY number
---@param toX number
---@param toY number
---@param width? integer Unit width in tiles (default 1)
---@param height? integer Unit height in tiles (default 1)
---@return number[]? points, number? cost Flat list of world waypoints (nil if blocked or unreachable) and total cost
function Finder:find(fromX, fromY, toX, toY, width, height)
  local uw, uh = checkSize(self, width, height)
  self:_read()
  local fc, fr = self:_toTile(fromX, fromY, uw, uh)
  local tc, tr = self:_toTile(toX, toY, uw, uh)
  local cells, cost = self:_findCells(fc, fr, tc, tr, uw, uh)
  if not cells then
    return nil
  end
  local points = {}
  for i = 1, #cells, 2 do
    points[i], points[i + 1] = self:_toWorld(cells[i], cells[i + 1], uw, uh)
  end
  return points, cost
end

-- While its node is chosen, the editor marks what the finder reads (DESIGN 6.5): a blocked cell red, and a cell whose cost is not 1
-- its cost. The marks draw in its node's space, so each cell's corners are found in the world and brought into it.
function Finder:drawMarks(chosen)
  if not chosen or not pcall(self._read, self) then
    return
  end
  local font = love.graphics.getFont()
  local w, h = self.first:getCellSize()
  w, h = w or 1, h or 1
  local gridNode, node = self.first.node, self.node
  local function at(x, y)
    return node:toLocal(gridNode:toWorld(x, y))
  end
  for row = 1, self.height do
    for column = 1, self.width do
      local cost = costAt(self, column, row)
      local x, y = (column - 1) * w, (row - 1) * h
      if not cost then
        local ax, ay = at(x, y)
        local bx, by = at(x + w, y)
        local cx, cy = at(x + w, y + h)
        local dx, dy = at(x, y + h)
        love.graphics.setColor(0.95, 0.3, 0.3, 0.45)
        love.graphics.polygon("fill", ax, ay, bx, by, cx, cy, dx, dy)
      elseif cost ~= 1 then
        local text = ("%.3g"):format(cost)
        local mx, my = at(x + w / 2, y + h / 2)
        local size = math.min(w, h)
        local scale = math.min(1, (size - 2) / font:getWidth(text), (size - 2) / font:getHeight())
        love.graphics.setColor(1, 1, 1, 0.9)
        love.graphics.print(text, mx - font:getWidth(text) * scale / 2, my - font:getHeight() * scale / 2, 0, scale, scale)
      end
    end
  end
  love.graphics.setColor(1, 1, 1, 1)
end

---Whether a grid cell (or unit footprint anchored at it) is inside bounds and walkable.
---@param column integer
---@param row integer
---@param width? integer Unit width in tiles (default 1)
---@param height? integer Unit height in tiles (default 1)
---@return boolean
function Finder:isOpen(column, row, width, height)
  local uw, uh = checkSize(self, width, height)
  self:_read()
  return footprintCost(self, column, row, uw, uh) ~= nil
end

return Finder
