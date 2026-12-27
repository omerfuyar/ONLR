-- The component type flux.tweens: the tweens of a node. Its tweens are a group of flux's own, which moves on in the
-- component's update. So they stop with their node: they wait while it is turned off or paused, and end when it is
-- destroyed, and none calls a function of a node that is gone.
local flux = require("flux")

---Smoothly animates numeric properties over time.
---@class flux.tweens : onlr.Component
---@field private group flux.Group
local Tweens = {}

Tweens.description = "Smoothly animates numeric properties over time."
Tweens.editorIcon = "motion"

function Tweens:load()
  self.group = flux.group()
end

function Tweens:update(dt)
  self.group:update(dt)
end

-- Not called by the engine: scripts call these.

-- ease takes a curve property too, :ease(self.swing), whose y at the time's part is the part of the way (DESIGN 11.8).
---Moves the numbers of a table to the values in vars, in time seconds: the node itself, such as { posX = 100 }, another
---component, or any table. Chain :ease("linear") and :oncomplete(fn) on what it gives; ease takes a curve property too.
---@param obj table
---@param time number
---@param vars table<any, number> Target field values to animate
---@return flux.Tween
function Tweens:to(obj, time, vars)
  return self.group:to(obj, time, vars)
end

-- It is safe in a tween's own function, as ONLR's flux takes out what stops while it updates after its walk.
---Stops the tweens of a table, or every tween of the node without one. They stay where they are, and call no oncomplete.
---@param obj? table
function Tweens:stop(obj)
  self.group:stop(obj)
end

---How many tweens move or wait for their delay.
---@return integer
function Tweens:count()
  return self.group:count()
end

return Tweens
