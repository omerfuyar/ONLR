-- The component type onlr.audio.listener: where the game hears from. A sound with a place (onlr.audio.source's positional) is
-- louder near it, and from its left or its right. On a camera's node it hears from the camera's point, and elsewhere
-- from its node's place, such as the player's.
local onlr = require("onlr")

---Audio listener position for positional sounds.
---@class onlr.audio.listener : onlr.Component
local Listener = {}

Listener.description = "Audio listener position for positional sounds."
Listener.editorIcon = "onlr.listener"

Listener.distanceModel = onlr.property.choice("inverseclamped", {
  choices = { "none", "inverse", "inverseclamped", "linear", "linearclamped", "exponent", "exponentclamped" },
  description = "Distance attenuation model for positional sounds",
})

-- LÖVE has one listener, so one component is it at a time.
---@type onlr.audio.listener?
local running

-- The place that it hears from: the camera's point on a camera's node, or the node's place.
local function placeOf(self)
  local view = self.node.components.onlr.camera.view
  if view then
    return self.node:toWorld(view.posX, view.posY)
  end
  return self.node:toWorld(0, 0)
end

local function apply(self)
  love.audio.setDistanceModel(self.distanceModel --[[@as love.DistanceModel]])
  local x, y = placeOf(self)
  love.audio.setPosition(x, y, 0)
end

function Listener:enable()
  if running and running ~= self and not running.node:isDestroyed() and running:isEnabled() then
    error("onlr.audio.listener: a game has one listener, and " .. running.node.name .. " has it", 0)
  end
  running = self
  apply(self)
end

function Listener:disable()
  if running == self then
    running = nil
  end
end

-- After the scripts, the physics and the camera's follow moved what it hears from. Only the listener that runs: a second one,
-- which its enable refused, moves nothing.
function Listener:lateUpdate()
  if running == self then
    apply(self)
  end
end

return Listener
