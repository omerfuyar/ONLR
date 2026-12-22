-- The component type astar.mover: walks its node along the path that an astar.finder finds, at its speed (DESIGN 11.18). A script
-- calls moveTo with a place in the world; the node walks from tile to tile, and is told arrived() when it reaches the last.
local onlr = require("onlr")

---Moves a node along an astar.finder path.
---@class astar.mover : onlr.Component
---@field private points number[]? the path's points left, x, y, x, y, in the world
---@field private at integer the index of the x of the point that it walks to
local Mover = {}

Mover.description = "Moves a node along an astar.finder path."
Mover.needs = { { "astar.finder", where = "tree" } }

Mover.finder = onlr.property.component("astar.finder", { description = "Pathfinder to use; leave empty to use the first astar.finder in the node tree" })
Mover.speed = onlr.property.number(80, { min = 0, description = "Movement speed in pixels per second" })

-- The finder: the property's, else the game's first.
function Mover:_finder()
  local finder = self.finder or onlr.tree.findComponent("astar.finder")
  if not finder then
    error(("astar.mover of the node %s finds no astar.finder"):format(self.node.name), 0)
  end
  return finder
end

-- Not called by the engine: scripts call these.

---Find a path to a target world position and start walking along it.
---@param x number
---@param y number
---@return boolean True if a path was found
function Mover:moveTo(x, y)
  local fx, fy = self.node:toWorld(0, 0)
  local points = self:_finder():find(fx, fy, x, y)
  self.points, self.at = points, 1
  return points ~= nil
end

---Stop walking along the current path.
function Mover:stop()
  self.points = nil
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
    self.points = nil
    self.node:send("arrived")
  end
end

return Mover
