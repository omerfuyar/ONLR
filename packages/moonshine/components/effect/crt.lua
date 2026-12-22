-- The component type moonshine.effect.crt: moonshine's effect crt. Bends the screen as an old tube's glass.
-- It goes beside moonshine.chain on its node, and its properties are the effect's parameters, named as moonshine
-- names them (DESIGN 11.11).
local onlr = require("onlr")
local effect = require("moonshine.effect")

---CRT monitor barrel distortion effect.
---@class moonshine.effect.crt : onlr.Component
local Effect = {}

Effect.description = "CRT monitor barrel distortion effect."

Effect.distortionFactor = onlr.property.vector(1.06, 1.065, { description = "Screen curvature across X and Y (1 = flat)" })
Effect.scaleFactor = onlr.property.vector(1, 1, { description = "Zoom factor inside the curved frame" })
Effect.feather = onlr.property.number(0.02, { min = 0, description = "Edge softness around curved borders" })

effect.declare(Effect, "crt", function(self)
  return { distortionFactor = effect.pair(self.distortionFactor), scaleFactor = effect.pair(self.scaleFactor), feather = self.feather }
end)

return Effect
