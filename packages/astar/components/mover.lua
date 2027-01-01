-- The component type astar.mover: walks its node along the path that an astar.finder finds, at its speed (DESIGN 11.18). A script
-- calls moveTo with a place in the world; the node walks from tile to tile, and is told arrived() when it reaches the last.
local onlr = require("onlr")

---Moves a node along an astar.finder path.
---@class astar.mover : onlr.Component
---@field private points number[]? the path's points left, x, y, x, y, in the world
---@field private at integer the index of the x of the point that it walks to
---@field private goalX number? the world x of the current destination
---@field private goalY number? the world y of the current destination
---@field private activeFinder astar.finder? the finder used for the active path
---@field private seenGrids onlr.grid[]? the grids read when the active path was found
---@field private seenVersions integer[]? each grid's version when the active path was found
---@field private seenTilesets onlr.Tileset[]? each grid's tileset when the active path was found
local Mover = {}

Mover.description = "Moves a node along an astar.finder path."
Mover.needs = { { "astar.finder", where = "tree" } }

Mover.finder = onlr.property.component("astar.finder", { description = "Pathfinder to use; leave empty to use the first astar.finder in the node tree" })
Mover.speed = onlr.property.number(80, { min = 0, description = "Movement speed in pixels per second" })
Mover.width = onlr.property.integer(1, { min = 1, description = "Unit width in tiles for path clearance" })
Mover.height = onlr.property.integer(1, { min = 1, description = "Unit height in tiles for path clearance" })
Mover.repath = onlr.property.bool(true, { description = "Recalculate the path automatically when any tile changes on the finder's grids" })

-- The finder: the property's, else the active path's live finder, else the game's first.
function Mover:_finder()
  if self.finder then
    return self.finder
  end
  local active = self.activeFinder
  if active and active.node and not active.node:isDestroyed() and active.node:isActive() and active:isEnabled() then
    return active
  end
  local finder = onlr.tree.findComponent("astar.finder")
  if not finder then
    error(("astar.mover of the node %s finds no astar.finder"):format(self.node.name), 0)
  end
  return finder
end

function Mover:_recordGrids(finder)
  self.activeFinder = finder
  self.seenGrids = self.seenGrids or {}
  self.seenVersions = self.seenVersions or {}
  self.seenTilesets = self.seenTilesets or {}
  finder:_snapshotGrids(self.seenGrids, self.seenVersions, self.seenTilesets)
end

-- Not called by the engine: scripts call these.

---Find a path to a target world position and start walking along it.
---@param x number
---@param y number
---@return boolean True if a path was found
function Mover:moveTo(x, y)
  local finder = self:_finder()
  local fx, fy = self.node:toWorld(0, 0)
  local points = finder:find(fx, fy, x, y, self.width, self.height)
  self.points, self.at = points, 1
  if points then
    self.goalX, self.goalY = x, y
    self:_recordGrids(finder)
    return true
  end
  self.goalX, self.goalY, self.activeFinder = nil, nil, nil
  return false
end

---Stop walking along the current path.
function Mover:stop()
  self.points, self.goalX, self.goalY, self.activeFinder = nil, nil, nil, nil
end

---Whether the node is currently walking a path.
---@return boolean
function Mover:isMoving()
  return self.points ~= nil
end

---Remaining waypoints along the current path (read-only).
---@return number[]?
function Mover:getPath()
  if not self.points then
    return nil
  end
  return { unpack(self.points, self.at) }
end

function Mover:update(dt)
  local points = self.points
  if not points then
    return
  end
  local x, y = self.node:toWorld(0, 0)
  if self.repath and self.goalX ~= nil then
    local finder = self:_finder()
    if finder ~= self.activeFinder or finder:_gridsChanged(self.seenGrids, self.seenVersions, self.seenTilesets) then
      points = finder:find(x, y, self.goalX, self.goalY, self.width, self.height)
      self:_recordGrids(finder)
      if not points then
        self.points, self.goalX, self.goalY, self.activeFinder = nil, nil, nil, nil
        self.node:send("pathBlocked")
        return
      end
      if #points == 0 then
        local tc, tr = finder:_toTile(self.goalX, self.goalY, self.width, self.height)
        local gx, gy = finder:_toWorld(tc, tr, self.width, self.height)
        points = { gx, gy }
      end
      self.points, self.at = points, 1
    end
  end
  local step = self.speed * dt
  while step > 0 and points[self.at] do
    local tx, ty = points[self.at], points[self.at + 1]
    local dx, dy = tx - x, ty - y
    local d = math.sqrt(dx * dx + dy * dy)
    if d <= step then
      x, y, step = tx, ty, step - d
      self.at = self.at + 2
    else
      x, y, step = x + dx / d * step, y + dy / d * step, 0
    end
  end
  self.node:setWorldPosition(x, y)
  if not points[self.at] then
    self.points, self.goalX, self.goalY, self.activeFinder = nil, nil, nil, nil
    self.node:send("arrived")
  end
end

return Mover
