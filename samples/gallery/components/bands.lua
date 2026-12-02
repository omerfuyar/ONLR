-- On a node of onlr.shader whose first pass is an ira-shader with amount, such as ira-shaders/bands.lua: a click turns the
-- bands off and on, by setting the shader's value as a script sets any (DESIGN 6.8, 10).
local onlr = require("onlr")

---@class bands : onlr.Component
local Bands = {}

Bands.amount = onlr.property.number(0.8, { min = 0, max = 1, description = "The bands' amount while they are on" })

function Bands:mousepressed()
  local pass = self.node.components.onlr.shader.passes[1]
  pass.values = pass.values or {}
  pass.values.amount = (pass.values.amount or self.amount) > 0 and 0 or self.amount
end

return Bands
