-- The component type moonshine.effect.desaturate: moonshine's effect desaturate. Takes the colour out, toward a tint.
-- It goes beside moonshine.chain on its node, and its properties are the effect's parameters, named as moonshine
-- names them (DESIGN 11.11).
local onlr = require("onlr")
local effect = require("moonshine.effect")

---Desaturates colours toward a tint.
---@class moonshine.effect.desaturate : onlr.Component
local Effect = {}

Effect.description = "Desaturates colours toward a tint."

Effect.tint = onlr.property.color({ 1, 1, 1, 1 }, { description = "Target tint colour" })
Effect.strength = onlr.property.number(0.5, { min = 0, max = 1, description = "Desaturation strength (0 = original, 1 = full tint)" })

effect.declare(Effect, "desaturate", function(self)
  return { tint = effect.color255(self.tint), strength = self.strength }
end)

return Effect
