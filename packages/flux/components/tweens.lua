-- The component type flux.tweens: the tweens of a node. Its tweens are a group of flux's own, which moves on in the
-- component's update. So they stop with their node: they wait while it is turned off or paused, and end when it is
-- destroyed, and none calls a function of a node that is gone.
local flux = require("flux")

---Smoothly animates numeric properties over time.
---@class flux.tweens : onlr.Component
---@field private group flux.Group
local Tweens = {}

Tweens.description = "Smoothly animates numeric properties over time."

function Tweens:load()
  self.group = flux.group()
end

function Tweens:update(dt)
  self.group:update(dt)
end

-- Not called by the engine: scripts call these.

-- Moves the numbers of a table to the values in vars, in time seconds, as flux.to does: the node itself, such as
-- { posX = 100 }, another component, or any table. Its functions chain: :ease("linear"):oncomplete(fn). ease takes a curve
-- property too, :ease(self.swing), whose y at the time's part is the part of the way (DESIGN 11.8).
---@param obj table
---@param time number
---@param vars table<any, number> Target field values to animate
---@return flux.Tween
function Tweens:to(obj, time, vars)
  return self.group:to(obj, time, vars)
end

-- Stops the tweens of a table, or every tween of the node without one. They stay where they are, and call no
-- oncomplete. It is safe in a tween's own function, as ONLR's flux takes out what stops while it updates after its walk.
---@param obj? table
function Tweens:stop(obj)
  self.group:stop(obj)
end

-- The tweens that move, or wait for their delay.
---@return integer
function Tweens:count()
  return self.group:count()
end

return Tweens
