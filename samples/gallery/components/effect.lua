-- On a checkbox: it turns a pass of the room's onlr.shader on or off. A pass without a shader is passed over, so the checkbox
-- keeps the pass's shader while it is off, and gives it back (DESIGN 10).
local onlr = require("onlr")

---@class effect : onlr.Component
---@field private kept love.Shader? the pass's shader, while the checkbox has it off
local Effect = {}

Effect.description = "Turns a pass of the room's shader on or off."

Effect.pass = onlr.property.integer(1, { min = 1, description = "The number of the room's pass that the checkbox turns on or off" })

function Effect:changed(checked)
  local root = onlr.tree.root
  local shader = root and root.components.onlr.shader
  local pass = shader and shader.passes[self.pass]
  if not pass then
    return
  end
  if checked then
    pass.shader = pass.shader or self.kept
  else
    self.kept = pass.shader or self.kept
    pass.shader = nil
  end
end

return Effect
