-- A script that uses its node's tweens and timers: it slides its node right and fades its sprite, ticks every
-- quarter of a second, and notes what happened, for the test.
local onlr = require("onlr")

---@class mover : onlr.Component
local Mover = {}

---An ease that the inspector shapes, which the first node's tween of hopped follows.
Mover.hop = onlr.property.curve({ { x = 0, y = 0 }, { x = 1, y = 1 } })
---What the tween of hop moves.
Mover.hopped = onlr.property.number(0)

Mover.needs = { "flux.tweens", "tick.timers" }

function Mover:load()
  self.slid, self.ticks, self.later = false, 0, false
  local tweens = self.node.components.flux.tweens
  local timers = self.node.components.tick.timers
  tweens:to(self.node, 1, { posX = 100 }):ease("linear"):oncomplete(function()
    self.slid = true
  end)
  -- an ease of a curve property, which the node file shapes
  tweens:to(self, 1, { hopped = 100 }):ease(self.hop)
  self.ticker = timers:recur(function()
    self.ticks = self.ticks + 1
  end, 0.25)
  timers:delay(function()
    self.later = true
  end, 0.5)
end

return Mover
