-- The component type moonshine.effect.pixelate: moonshine's effect pixelate. Draws the screen in large pixels.
-- It goes beside moonshine.chain on its node, and its properties are the effect's parameters, named as moonshine
-- names them (DESIGN 11.11).
local onlr = require("onlr")
local effect = require("moonshine.effect")

---Pixelation mosaic effect.
---@class moonshine.effect.pixelate : onlr.Component
local Effect = {}

Effect.description = "Pixelation mosaic effect."

Effect.size = onlr.property.vector(5, 5, { description = "Pixel block width and height" })
Effect.feedback = onlr.property.number(0, { min = 0, max = 1, description = "Blend factor with original sharp image" })

effect.declare(Effect, "pixelate", function(self)
  return { size = effect.pair(self.size), feedback = self.feedback }
end)

return Effect
