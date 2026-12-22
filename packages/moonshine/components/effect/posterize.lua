-- The component type moonshine.effect.posterize: moonshine's effect posterize. Draws with fewer colours.
-- It goes beside moonshine.chain on its node, and its properties are the effect's parameters, named as moonshine
-- names them (DESIGN 11.11).
local onlr = require("onlr")
local effect = require("moonshine.effect")

---Reduces image colours into discrete bands.
---@class moonshine.effect.posterize : onlr.Component
local Effect = {}

Effect.description = "Reduces image colours into discrete bands."

Effect.num_bands = onlr.property.integer(3, { min = 1, description = "Number of colour levels per channel" })

effect.declare(Effect, "posterize", function(self)
  return { num_bands = self.num_bands }
end)

return Effect
