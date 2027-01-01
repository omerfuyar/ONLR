-- The component type onlr.paint: draws its node's onlr.shape, filled or as an outline, in a colour, or filled with a picture (DESIGN 10).
-- Its properties' names are LÖVE's: mode is "fill" or "line".
local onlr = require("onlr")

---Draws the node's onlr.shape filled or outlined.
---@class onlr.paint : onlr.Component
local Paint = {}

Paint.description = "Draws the node's onlr.shape filled or outlined."

Paint.needs = { "onlr.shape" }

Paint.mode = onlr.property.choice("fill", { choices = { "fill", "line" }, description = "Fill or outline mode (line shapes always draw as lines)" })
Paint.lineWidth = onlr.property.number(1, { min = 0, when = { mode = "line" }, description = "Stroke width in pixels" })
Paint.color = onlr.property.color({ 1, 1, 1, 1 }, { description = "Shape fill or outline color, or the tint of its picture" })
Paint.image = onlr.property.image({ when = { mode = "fill" }, description = "Picture that fills the shape" })
Paint.edge = onlr.property.number(0, {
  min = 0,
  when = { mode = "fill", image = { set = true } },
  description = "How many pixels at the picture's sides keep their size on a rectangle, while its middle grows. 0 stretches the whole picture",
})

-- Draws the shape, and sets the colour and the line width back.
function Paint:draw()
  local r, g, b, a = love.graphics.getColor()
  local lineWidth = love.graphics.getLineWidth()
  love.graphics.setColor(self.color)
  love.graphics.setLineWidth(self.lineWidth)
  local shape = self.node.components.onlr.shape --[[@as onlr.shape]]
  if self.image and self.mode == "fill" and shape.kind ~= "line" then
    shape:drawPicture(self.image, self.edge)
  else
    shape:drawShape(self.mode)
  end
  love.graphics.setLineWidth(lineWidth)
  love.graphics.setColor(r, g, b, a)
end

Paint.drawEditor = Paint.draw

return Paint
