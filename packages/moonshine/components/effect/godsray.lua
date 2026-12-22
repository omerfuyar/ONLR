-- The component type moonshine.effect.godsray: moonshine's effect godsray. Rays of light that spread from a point of the screen.
-- It goes beside moonshine.chain on its node, and its properties are the effect's parameters, named as moonshine
-- names them (DESIGN 11.11).
local onlr = require("onlr")
local effect = require("moonshine.effect")

---Radial volumetric light rays effect.
---@class moonshine.effect.godsray : onlr.Component
local Effect = {}

Effect.description = "Radial volumetric light rays effect."

Effect.exposure = onlr.property.number(0.25, { min = 0, max = 1 })
Effect.decay = onlr.property.number(0.95, { min = 0, max = 1 })
Effect.density = onlr.property.number(0.15, { min = 0, max = 1 })
Effect.weight = onlr.property.number(0.5, { min = 0, max = 1 })
Effect.light_position = onlr.property.vector(0.5, 0.5, { description = "Normalized light source position (0..1)" })
Effect.samples = onlr.property.integer(70, { min = 1, description = "Sample count (higher is smoother and slower)" })

effect.declare(Effect, "godsray", function(self)
  return { exposure = self.exposure, decay = self.decay, density = self.density, weight = self.weight, light_position = effect.pair(self.light_position), samples = self.samples }
end)

return Effect
