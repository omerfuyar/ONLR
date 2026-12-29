-- What the marks of several components share (DESIGN 6.5): a mark is what only the node view shows, such as the frame of a camera.
local marks = {}

-- The room that the node view's name of the window's frame takes above the world's 0, 0, in the view's pixels (DESIGN 13.3).
local NAME_WIDTH, NAME_HEIGHT = 160, 16

---Draws a frame in the drawing's space, whose line and name keep their sizes on the screen at any zoom of the view. The name stands above
---the frame's left end, so it covers nothing of the game, and a line higher where the node view names the window's frame.
---@param x number
---@param y number
---@param width number
---@param height number
---@param line number how wide its line is, in the view's pixels
---@param name string? what it is; nil shows none, as while its node is not chosen
---@param worldX number where its top left is in the world
---@param worldY number
function marks.frame(x, y, width, height, line, name, worldX, worldY)
  local x0, y0 = love.graphics.transformPoint(0, 0)
  local x1, y1 = love.graphics.transformPoint(1, 0)
  local scale = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
  if scale <= 0 then
    return
  end
  love.graphics.setLineWidth(line / scale)
  love.graphics.rectangle("line", x, y, width, height)
  if name then
    local over = math.abs(worldX * scale) < NAME_WIDTH and math.abs(worldY * scale) < NAME_HEIGHT
    local above = love.graphics.getFont():getHeight() + 6 + (over and NAME_HEIGHT or 0)
    love.graphics.print(name, x, y - above / scale, 0, 1 / scale)
  end
end

return marks
