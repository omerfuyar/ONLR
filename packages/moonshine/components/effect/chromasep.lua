-- The component type moonshine.effect.chromasep: moonshine's effect chromasep. Pulls red and blue apart, as a cheap lens does.
-- It goes beside moonshine.chain on its node, and its properties are the effect's parameters, named as moonshine
-- names them (DESIGN 11.11).
local onlr = require("onlr")
local effect = require("moonshine.effect")

---Chromatic aberration colour split effect.
---@class moonshine.effect.chromasep : onlr.Component
local Effect = {}

Effect.description = "Chromatic aberration colour split effect."

Effect.angle = onlr.property.number(0, { angle = true, description = "Split direction in radians" })
Effect.radius = onlr.property.number(0, { min = 0, description = "Colour separation distance in pixels" })

effect.declare(Effect, "chromasep", function(self)
  return { angle = self.angle, radius = self.radius }
end)

return Effect
