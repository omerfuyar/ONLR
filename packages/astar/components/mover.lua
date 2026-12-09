-- The component type astar.mover: walks its node along the path that an astar.finder finds, at its speed (DESIGN 11.18). A script
-- calls moveTo with a place in the world; the node walks from tile to tile, and is told arrived() when it reaches the last.
local onlr = require("onlr")

---Walks its node along a finder's path.
---@class astar.mover : onlr.Component
---@field private points number[]? the path's points left, x, y, x, y, in the world
---@field private at integer the index of the x of the point that it walks to
local Mover = {}

Mover.finder = onlr.property.component("astar.finder", { description = "The finder whose grids it walks on. Empty: the game's first astar.finder" })
Mover.speed = onlr.property.number(80, { min = 0, description = "How far it walks in a second, in the world" })

-- The finder: the property's, else the game's first.
function Mover:_finder()
  local finder = self.finder or onlr.tree.findComponent("astar.finder")
  if not finder then
    error(("astar.mover of the node %s finds no astar.finder"):format(self.node.name), 0)
  end
  return finder
end

-- Not called by the engine: scripts call these.

---Finds the cheapest path from where the node is to a place in the world, and walks it. Returns false, and stops, when there is
---none: the place is outside the grids or blocked, or no way leads there.
---@param x number
---@param y number
---@return boolean found
function Mover:moveTo(x, y)
  local fx, fy = self.node:toWorld(0, 0)
  local points = self:_finder():find(fx, fy, x, y)
  self.points, self.at = points, 1
  return points ~= nil
end

---Stops walking.
function Mover:stop()
  self.points = nil
end

---Whether it walks a path.
---@return boolean
function Mover:isMoving()
  return self.points ~= nil
end

---The points of the path that are left to walk, x, y, x, y, in the world, or nil. The list is the component's own: read it.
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
