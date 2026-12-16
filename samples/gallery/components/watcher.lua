-- The state machine room's guard: it fires see when the player comes near and lose when it goes away, chases while it chases,
-- and shows its state in its colour and its label, from the stateChanged that its machine tells it.
local onlr = require("onlr")

---@class watcher : onlr.Component
local Watcher = {}

Watcher.needs = { "statemachine.machine" }
Watcher.target = onlr.property.node({ description = "The node that it watches" })
Watcher.range = onlr.property.number(140, { min = 0 })
Watcher.speed = onlr.property.number(60, { min = 0 })
Watcher.label = onlr.property.component("onlr.text")

local COLORS = { idle = { 0.5, 0.55, 0.65, 1 }, chase = { 0.95, 0.35, 0.3, 1 }, hurt = { 1, 0.85, 0.2, 1 } }

function Watcher:start()
  self:stateChanged("", "", self.node.components.statemachine.machine:getState())
end

function Watcher:update(dt)
  local machine = self.node.components.statemachine.machine
  local dx, dy = self.target.posX - self.node.posX, self.target.posY - self.node.posY
  local near = dx * dx + dy * dy < self.range * self.range
  if near and machine:can("see") then
    machine:fire("see")
  elseif not near and machine:can("lose") then
    machine:fire("lose")
  end
  if machine:is("chase") then
    local d = math.max(1, math.sqrt(dx * dx + dy * dy))
    self.node.posX, self.node.posY = self.node.posX + dx / d * self.speed * dt, self.node.posY + dy / d * self.speed * dt
  end
end

-- A click hits it, from any state; Space heals it.
function Watcher:mousepressed()
  self.node.components.statemachine.machine:fire("hit")
end

function Watcher:keypressed(key)
  if key == "space" then
    self.node.components.statemachine.machine:fire("heal")
  end
end

function Watcher:stateChanged(_, _, to)
  self.node.components.onlr.paint.color = COLORS[to] or COLORS.idle
  if self.label then
    self.label.text = to
  end
end

return Watcher
