-- Slides its node to a place and back, forever, with an ease, and changes its colour by a timer.
local onlr = require("onlr")

---@class bouncer : onlr.Component
local Bouncer = {}

Bouncer.needs = { "flux.tweens", "tick.timers" }
Bouncer.to = onlr.property.vector(400, 0, { description = "Where it slides to, from where it starts" })
Bouncer.time = onlr.property.number(1.5, { min = 0.1 })
Bouncer.ease = onlr.property.choice("quadinout", {
  choices = { "linear", "quadinout", "backinout", "elasticout", "expoout", "sineinout", "curve" },
  description = "One of flux's eases by its name, or curve, the one below",
})
---The part of the way at each part of the time, which a tween's ease takes as it takes an ease's name (DESIGN 11.8): a step that
---holds, a smooth rise, and a point whose handle bends it past the end and back.
Bouncer.curve = onlr.property.curve({
  { x = 0, y = 0, blend = "steps" }, { x = 0.3, y = 0.3 }, { x = 0.75, y = 1.2, slope = 0 }, { x = 1, y = 1 },
}, { min = -0.5, max = 1.5, when = { ease = "curve" } })

function Bouncer:start()
  local from = { posX = self.node.posX, posY = self.node.posY }
  local to = { posX = from.posX + self.to.x, posY = from.posY + self.to.y }
  local tweens = self.node.components.flux.tweens
  local function go(target, back)
    tweens:to(self.node, self.time, target):ease(self.ease == "curve" and self.curve or self.ease):oncomplete(function()
      go(back, target)
    end)
  end
  go(to, from)
  local paint = self.node.components.onlr.paint
  if paint then
    self.node.components.tick.timers:recur(function()
      paint.color = { love.math.random(), love.math.random(), love.math.random(), 1 }
    end, 0.75)
  end
end

return Bouncer
