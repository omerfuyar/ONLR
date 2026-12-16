-- Scales its node by a curve, over and over: the curve's x is the time through each beat, and its y the scale, which the inspector
-- shapes with the pointer (DESIGN 6.2).
local onlr = require("onlr")

---Scales its node by a curve, over and over.
---@class pulse : onlr.Component
---@field private clock number? the seconds into the beat
local Pulse = {}

---The scale through each beat, from its start, at the curve's left, to its end.
Pulse.size = onlr.property.curve({ { x = 0, y = 1 }, { x = 0.3, y = 1.6 }, { x = 1, y = 1 } }, { min = 0.5, max = 2 })
---The seconds of a beat.
Pulse.beat = onlr.property.number(1, { min = 0.1 })

function Pulse:update(dt)
  self.clock = ((self.clock or 0) + dt) % self.beat
  local scale = self.size:at(self.clock / self.beat)
  self.node.sclX, self.node.sclY = scale, scale
end

return Pulse
