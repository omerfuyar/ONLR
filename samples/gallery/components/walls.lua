-- The paths room's level: a right click puts or takes a wall, a tile of its map's walls layer, with STI's setLayerTile, and the
-- next path goes round it (DESIGN 11.18).
local onlr = require("onlr")

---@class walls : onlr.Component
local Walls = {}

Walls.needs = { "sti.map" }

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
  local tiles = self.node.components.sti.map --[[@as sti.map]]
  local map = assert(tiles:get())
  local column, row = tiles:toTile(gx or -1, gy or -1)
  if column >= 1 and row >= 1 and column <= map.width and row <= map.height then
    local wall = map.layers.walls.data[row] and map.layers.walls.data[row][column]
    map:setLayerTile("walls", column, row, wall and 0 or WALL)
  end
end

return Walls
