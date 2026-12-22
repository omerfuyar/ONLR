-- The component type moonshine.effect.fastgaussianblur: moonshine's effect fastgaussianblur. Blurs the screen, faster than gaussianblur for a large blur.
-- It goes beside moonshine.chain on its node, and its properties are the effect's parameters, named as moonshine
-- names them (DESIGN 11.11).
local onlr = require("onlr")
local effect = require("moonshine.effect")

---Fast separable Gaussian blur effect.
---@class moonshine.effect.fastgaussianblur : onlr.Component
local Effect = {}

Effect.description = "Fast separable Gaussian blur effect."

Effect.taps = onlr.property.integer(7, { min = 3, description = "Odd number of blur samples per pass (higher is softer and slower)" })
Effect.offset = onlr.property.number(1, { min = 0, description = "Spacing between blur samples" })
Effect.offset_type = onlr.property.choice("weighted", { choices = { "weighted", "center" } })
Effect.sigma = onlr.property.number(-1, { description = "Gaussian standard deviation (-1 calculates from taps)" })

effect.declare(Effect, "fastgaussianblur", function(self)
  return { taps = self.taps, offset = self.offset, offset_type = self.offset_type, sigma = self.sigma }
end)

return Effect
