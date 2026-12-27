-- The paths room's walker: a click walks it there with its astar.mover, and it draws the path that is left.
local onlr = require("onlr")

---@class walkto : onlr.Component
local WalkTo = {}

WalkTo.needs = { "astar.mover" }
WalkTo.color = onlr.property.color({ 1, 0.8, 0.3, 0.7 }, { description = "Line color for the remaining path" })

-- The pointer in the game: the top node's screen turns the window's place into the game's.
local function pointer(x, y)
  local screen = onlr.tree.findComponent("onlr.screen")
  if screen then
    return screen:toGame(x, y)
  end
  return x, y
end

function WalkTo:mousepressed(x, y, button)
  local gx, gy = pointer(x, y)
  if button == 1 and gx and gy and gy > 54 then
    self.node.components.astar.mover:moveTo(gx, gy)
  end
end

-- The path left, from the walker, in its own space.
function WalkTo:draw()
  local path = self.node.components.astar.mover:getPath()
  if not path or #path < 2 then
    return
  end
  local points = { 0, 0 }
  for i = 1, #path, 2 do
    points[#points + 1], points[#points + 2] = self.node:toLocal(path[i], path[i + 1])
  end
  love.graphics.setColor(self.color)
  love.graphics.setLineWidth(2)
  love.graphics.line(points)
  love.graphics.setColor(1, 1, 1, 1)
end

return WalkTo
