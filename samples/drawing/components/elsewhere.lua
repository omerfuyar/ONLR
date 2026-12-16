-- A type that draws at its node, and gives bounds far from it, to show that the node view draws only the nodes whose bounds are in it
-- (DESIGN 12.4). With far false, it gives no bounds, and its node always draws.
local onlr = require("onlr")

---@class elsewhere : onlr.Component
local Elsewhere = {}

Elsewhere.far = onlr.property.bool(true)

function Elsewhere:drawEditor()
  love.graphics.setColor(0, 0, 1, 1)
  love.graphics.rectangle("fill", 0, 0, 4, 4)
end

function Elsewhere:bounds()
  if self.far then
    return 1000, 1000, 4, 4
  end
end

return Elsewhere
