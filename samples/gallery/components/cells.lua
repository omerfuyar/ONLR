-- The paths room's level: draws its onlr.grid's cells, walls, swamp and road, as a game draws its own grid; a right click puts or
-- takes a wall with the grid's set, and the next path goes round it.
local onlr = require("onlr")

---@class cells : onlr.Component
local Cells = {}

Cells.needs = { "onlr.grid" }

local COLORS = {
  [0] = { 0.2, 0.24, 0.2, 1 },
  [1] = { 0.45, 0.45, 0.5, 1 },
  [2] = { 0.25, 0.4, 0.3, 1 },
  [3] = { 0.55, 0.45, 0.3, 1 },
}

function Cells:draw()
  local grid = self.node.components.onlr.grid --[[@as onlr.grid]]
  local w, h = grid.cellSize.x, grid.cellSize.y
  for r, row in ipairs(grid:getCells()) do
    for c, value in ipairs(row) do
      love.graphics.setColor(COLORS[value] or COLORS[1])
      love.graphics.rectangle("fill", (c - 1) * w + 1, (r - 1) * h + 1, w - 2, h - 2)
    end
  end
  love.graphics.setColor(1, 1, 1, 1)
end

Cells.drawEditor = Cells.draw

-- The pointer in the game: the top node's screen turns the window's place into the game's.
local function pointer(x, y)
  local screen = onlr.tree.findComponent("push.screen")
  if screen then
    return screen:toGame(x, y)
  end
  return x, y
end

function Cells:mousepressed(x, y, button)
  if button ~= 2 then
    return
  end
  local gx, gy = pointer(x, y)
  local grid = self.node.components.onlr.grid --[[@as onlr.grid]]
  local column, row = grid:toCell(gx or -1, gy or -1)
  local value = grid:get(column, row)
  if value then
    grid:set(column, row, value == 1 and 0 or 1)
  end
end

return Cells
