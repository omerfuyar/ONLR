-- The component type astar.finder: finds the cheapest path through the tiles of its node's sti.map with xiejiangzhi's astar
-- (DESIGN 11.18). A tile's properties in Tiled say what it is: cost, what a step into it costs, 1 when it has none, and
-- collidable, which blocks it, as it blocks a body (11.7). It reads the map each time it finds a path, so a tile that a script
-- sets with setLayerTile, or a cost that it changes, is in the next path.
local onlr = require("onlr")
local AStar = require("astar")
local solid = require("sti.solid")

---Finds the cheapest path through the tiles of its node's sti.map.
---@class astar.finder : onlr.Component
---@field private nodes table[][] the library's node of each cell, by row and column, made once, as the library takes a node by its table
---@field private map sti.Map STI's map, read when a path is found
---@field private tileLayers table[] the tile layers that it reads, from the top
---@field private blocked table<integer, boolean> the cells that a collidable rectangle of an object layer covers, by row * 65536 + column
---@field private cheapest number the least cost of a step, which the estimate of the way left multiplies
local Finder = {}

Finder.needs = { "sti.map" }

Finder.diagonal = onlr.property.bool(true, {
  description = "Steps go to the 8 cells around, not only the 4 beside. A diagonal step never cuts a blocked cell's corner",
})
Finder.layers = onlr.property.list(onlr.property.string(""), {
  description = "The layers that it reads, by their names in Tiled, the top one last, as sti.map draws them. Empty reads every layer",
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

-- The cost of stepping into a cell, or nil when it is blocked or outside the map: blocked when a tile of a layer that it reads
-- collides, else the cost of the topmost tile, or of its layer, that names one, else 1.
local function costAt(self, column, row)
  local map = self.map
  if column < 1 or row < 1 or column > map.width or row > map.height or self.blocked[row * 65536 + column] then
    return nil
  end
  local cost
  for _, layer in ipairs(self.tileLayers) do
    local line = layer.data[row]
    local tile = line and line[column]
    if tile then
      if solid.isCollidable(layer, tile) or #solid.inside(tile) > 0 then
        return nil
      end
      cost = cost or (tile.properties and tile.properties.cost) or layer.properties.cost
    end
  end
  return cost or 1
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

-- A cost that Tiled gives, checked: a number more than 0.
local function checkCost(self, cost, what)
  if cost ~= nil and (type(cost) ~= "number" or cost <= 0) then
    error(("astar.finder of the node %s: the cost of %s is %s, and a cost is a number more than 0"):format(self.node.name, what, tostring(cost)), 0)
  end
  return cost
end

-- Reads the map as it is now: the layers named, from the top, the cells that collidable objects cover, and the least cost.
function Finder:_read()
  local map = solid.mapOf(self.node, "astar.finder")
  self.map, self.tileLayers, self.blocked = map, {}, {}
  local chosen = {}
  if #self.layers == 0 then
    for _, layer in ipairs(map.layers) do
      chosen[#chosen + 1] = layer
    end
  else
    for _, name in ipairs(self.layers) do
      chosen[#chosen + 1] = map.layers[name] or error(("astar.finder of the node %s: the map has no layer %s"):format(self.node.name, name), 0)
    end
  end
  self.cheapest = 1
  for i = #chosen, 1, -1 do
    local layer = chosen[i]
    if layer.type == "tilelayer" then
      self.tileLayers[#self.tileLayers + 1] = layer
      self.cheapest = math.min(self.cheapest, checkCost(self, layer.properties.cost, "the layer " .. layer.name) or 1)
    elseif layer.type == "objectgroup" then
      -- each cell that a collidable rectangle covers, as sti.bump and sti.physics collide with it
      for _, r in ipairs(solid.objects(map, layer)) do
        local ox, oy = map.offsetx or 0, map.offsety or 0
        local c1, r1 = math.floor((r.x - ox) / map.tilewidth) + 1, math.floor((r.y - oy) / map.tileheight) + 1
        local c2, r2 = math.ceil((r.x - ox + r.width) / map.tilewidth), math.ceil((r.y - oy + r.height) / map.tileheight)
        for row = r1, r2 do
          for column = c1, c2 do
            self.blocked[row * 65536 + column] = true
          end
        end
      end
    end
  end
  for _, tile in pairs(map.tiles) do
    local cost = tile.properties and tile.properties.cost
    if cost ~= nil then
      local tileset = map.tilesets[tile.tileset]
      checkCost(self, cost, ("the tile %d of the tileset %s"):format(tile.id, tileset and tileset.name or "?"))
      self.cheapest = math.min(self.cheapest, cost)
    end
  end
end

-- Not called by the engine: scripts and astar.mover call these.

---The cheapest path between two tiles, by their columns and rows from 1: the tiles that it steps into, without the first, as
---columns and rows, column, row, column, row, and what it costs. nil when there is none: an end outside the map or blocked, or
---no way between them. The first cell may be blocked, as a walker that stands on a wall still finds its way off it.
---@param fromColumn integer
---@param fromRow integer
---@param toColumn integer
---@param toRow integer
---@return integer[]? cells, number? cost
function Finder:findCells(fromColumn, fromRow, toColumn, toRow)
  self:_read()
  local map = self.map
  if fromColumn < 1 or fromRow < 1 or fromColumn > map.width or fromRow > map.height or not costAt(self, toColumn, toRow) then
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

---The column and the row, from 1, of the tile at a place in the world, as the map's toTile.
---@param x number
---@param y number
---@return integer column, integer row
function Finder:toTile(x, y)
  return self.node.components.sti.map:toTile(x, y)
end

---The place in the world of the middle of a tile, by its column and row from 1.
---@param column integer
---@param row integer
---@return number x, number y
function Finder:toWorld(column, row)
  local map = solid.mapOf(self.node, "astar.finder")
  return self.node:toWorld((map.offsetx or 0) + (column - 0.5) * map.tilewidth, (map.offsety or 0) + (row - 0.5) * map.tileheight)
end

---The cheapest path between two places in the world: the middles of the tiles that it steps into, in the world, x, y, x, y, as
---love.graphics.line takes them, ending at the middle of the tile of the end, and what it costs. nil when there is none.
---@param fromX number
---@param fromY number
---@param toX number
---@param toY number
---@return number[]? points, number? cost
function Finder:find(fromX, fromY, toX, toY)
  local fc, fr = self:toTile(fromX, fromY)
  local tc, tr = self:toTile(toX, toY)
  local cells, cost = self:findCells(fc, fr, tc, tr)
  if not cells then
    return nil
  end
  local points = {}
  for i = 1, #cells, 2 do
    points[i], points[i + 1] = self:toWorld(cells[i], cells[i + 1])
  end
  return points, cost
end

-- While its node is chosen, the editor marks what the finder reads (DESIGN 6.5): a blocked tile red, and a tile whose cost is not 1
-- its cost.
function Finder:drawMarks(chosen)
  if not chosen or not pcall(self._read, self) then
    return
  end
  local map, font = self.map, love.graphics.getFont()
  local w, h = map.tilewidth, map.tileheight
  local ox, oy = map.offsetx or 0, map.offsety or 0
  for row = 1, map.height do
    for column = 1, map.width do
      local cost = costAt(self, column, row)
      local x, y = ox + (column - 1) * w, oy + (row - 1) * h
      if not cost then
        love.graphics.setColor(0.95, 0.3, 0.3, 0.45)
        love.graphics.rectangle("fill", x, y, w, h)
      elseif cost ~= 1 then
        local text = ("%.3g"):format(cost)
        local scale = math.min(1, (w - 2) / font:getWidth(text), (h - 2) / font:getHeight())
        love.graphics.setColor(1, 1, 1, 0.9)
        love.graphics.print(text, x + (w - font:getWidth(text) * scale) / 2, y + (h - font:getHeight() * scale) / 2, 0, scale, scale)
      end
    end
  end
  love.graphics.setColor(1, 1, 1, 1)
end

---Whether a tile can be stepped into: inside the map, and nothing of the layers that it reads collides there.
---@param column integer
---@param row integer
---@return boolean
function Finder:isOpen(column, row)
  self:_read()
  return costAt(self, column, row) ~= nil
end

return Finder
