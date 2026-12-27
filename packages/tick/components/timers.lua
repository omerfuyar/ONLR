-- The component type tick.timers: the timers of a node. Its timers are a group of tick's own, which moves on in the
-- component's update. So they stop with their node: they wait while it is turned off or paused, and end when it is
-- destroyed, and none calls a function of a node that is gone.
local tick = require("tick")

---Node timers paused and stopped automatically with the node.
---@class tick.timers : onlr.Component
---@field private group tick.Group
local Timers = {}

Timers.description = "Node timers paused and stopped automatically with the node."
Timers.editorIcon = "onlr.timer"

function Timers:load()
  self.group = tick.group()
end

function Timers:update(dt)
  self.group:update(dt)
end

-- Not called by the engine: scripts call these.

---Calls fn once, after this many seconds. Chain :after(fn, seconds) on what it gives for another.
---@param fn function
---@param seconds number
---@return tick.Event
function Timers:delay(fn, seconds)
  return self.group:delay(fn, seconds)
end

---Calls fn every this many seconds, until :stop() on what it gives.
---@param fn function
---@param seconds number
---@return tick.Event
function Timers:recur(fn, seconds)
  return self.group:recur(fn, seconds)
end

--- Stops all active timers on this node.
function Timers:stop()
  self.group:stop()
end

--- Number of active timers on this node.
function Timers:count()
  return self.group:count()
end

return Timers
