-- The component type moonshine.effect.scanlines: moonshine's effect scanlines. Draws lines across the screen, as an old tube does.
-- It goes beside moonshine.chain on its node, and its properties are the effect's parameters, named as moonshine
-- names them (DESIGN 11.11).
local onlr = require("onlr")
local effect = require("moonshine.effect")

---Horizontal CRT scanline effect.
---@class moonshine.effect.scanlines : onlr.Component
local Effect = {}

Effect.description = "Horizontal CRT scanline effect."

Effect.width = onlr.property.number(2, { min = 0, description = "Spacing between scanlines in pixels" })
Effect.phase = onlr.property.number(0, { description = "Vertical scanline scroll offset" })
Effect.thickness = onlr.property.number(1, { min = 0 })
Effect.opacity = onlr.property.number(1, { min = 0, max = 1 })
Effect.color = onlr.property.color({ 0, 0, 0, 1 })

effect.declare(Effect, "scanlines", function(self)
  return { width = self.width, phase = self.phase, thickness = self.thickness, opacity = self.opacity, color = effect.color255(self.color) }
end)

return Effect
