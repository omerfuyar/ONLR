-- The paths room's walls: a right click puts or takes a wall, a tile of its node's grid, and the next path goes round it (DESIGN 11.18).
local onlr = require("onlr")

---@class walls : onlr.Component
local Walls = {}

Walls.needs = { "onlr.grid" }

-- The wall's tile: the tileset's second, whose property collidable blocks paths and bodies.
local WALL = 2

-- The pointer in the game: the top node's screen turns the window's place into the game's.
local function pointer(x, y)
  local screen = onlr.tree.findComponent("push.screen")
  if screen then
    return screen:toGame(x, y)
  end
  return x, y
end

function Walls:mousepressed(x, y, button)
  if button ~= 2 then
    return
  end
  local gx, gy = pointer(x, y)
  local grid = self.node.components.onlr.grid --[[@as onlr.grid]]
  local column, row = grid:toTile(gx or -1, gy or -1)
  if grid:contains(column, row) then
    grid:set(column, row, grid:get(column, row) == WALL and 0 or WALL)
  end
end

return Walls
