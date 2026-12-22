-- The component type moonshine.effect.glow: moonshine's effect glow. Makes what is bright shine around it.
-- It goes beside moonshine.chain on its node, and its properties are the effect's parameters, named as moonshine
-- names them (DESIGN 11.11).
local onlr = require("onlr")
local effect = require("moonshine.effect")

---Bloom/glow effect around bright pixels.
---@class moonshine.effect.glow : onlr.Component
local Effect = {}

Effect.description = "Bloom/glow effect around bright pixels."

Effect.strength = onlr.property.number(5, { min = 0, description = "Glow spread radius" })
Effect.min_luma = onlr.property.number(0.7, { min = 0, max = 1, description = "Minimum brightness threshold to glow" })

effect.declare(Effect, "glow", function(self)
  return { strength = self.strength, min_luma = self.min_luma }
end)

return Effect
