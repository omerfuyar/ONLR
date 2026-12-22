-- The component type moonshine.effect.gaussianblur: moonshine's effect gaussianblur. Blurs the screen.
-- It goes beside moonshine.chain on its node, and its properties are the effect's parameters, named as moonshine
-- names them (DESIGN 11.11).
local onlr = require("onlr")
local effect = require("moonshine.effect")

---Smooth Gaussian blur effect.
---@class moonshine.effect.gaussianblur : onlr.Component
local Effect = {}

Effect.description = "Smooth Gaussian blur effect."

Effect.sigma = onlr.property.number(1, { min = 0, description = "Blur strength" })

effect.declare(Effect, "gaussianblur", function(self)
  return { sigma = self.sigma }
end)

return Effect
