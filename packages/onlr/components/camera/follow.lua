-- The component type onlr.camera.follow: moves its node's camera to follow a node, as most games' cameras do.
-- It moves the camera's own point, posX and posY, in lateUpdate, after the scripts and the physics moved the target.
local onlr = require("onlr")

---Moves the camera to follow a target node.
---@class onlr.camera.follow : onlr.Component
local Follow = {}

Follow.description = "Moves the camera to follow a target node."

Follow.needs = { "onlr.camera.view" }

Follow.target = onlr.property.node({ description = "Target node for the camera to follow" })
Follow.offset = onlr.property.vector(0, 0, { description = "Offset added to the target position" })
Follow.smoothing = onlr.property.number(0.1, {
  min = 0,
  description = "Smoothing time in seconds to catch up to the target (0 = instant)",
})
Follow.deadzone = onlr.property.vector(0, 0, {
  description = "Deadzone size around the camera centre where target movement does not move the camera",
})

-- The point that the camera goes to: the target's place, kept inside the deadzone. Nil without a target.
---@return number? x, number? y
function Follow:_aim()
  local camera = self.node.components.onlr.camera.view --[[@as onlr.camera.view]]
  local target = self.target
  if not target or target:isDestroyed() then
    return nil
  end
  local tx, ty = self.node:toLocal(target:toWorld(0, 0))
  tx, ty = tx + self.offset.x, ty + self.offset.y
  local x, y = camera.posX, camera.posY
  local hw, hh = self.deadzone.x / 2, self.deadzone.y / 2
  if tx > x + hw then
    x = tx - hw
  elseif tx < x - hw then
    x = tx + hw
  end
  if ty > y + hh then
    y = ty - hh
  elseif ty < y - hh then
    y = ty + hh
  end
  return x, y
end

-- After it moves the camera, the node's camera limits keep it in, whichever of the two updated first.
local function limit(self)
  local limits = self.node.components.onlr.camera.limits
  if limits and limits:isEnabled() then
    limits:clamp()
  end
end

--- Snap the camera immediately to its target.
function Follow:snap()
  local camera = self.node.components.onlr.camera.view --[[@as onlr.camera.view]]
  local x, y = self:_aim()
  if x and y then
    camera.posX, camera.posY = x, y
    limit(self)
  end
end

function Follow:enable()
  self:snap()
end

function Follow:lateUpdate(dt)
  local camera = self.node.components.onlr.camera.view --[[@as onlr.camera.view]]
  local x, y = self:_aim()
  if not x or not y then
    return
  end
  if self.smoothing > 0 then
    local k = 1 - math.exp(-dt / self.smoothing)
    camera.posX = camera.posX + (x - camera.posX) * k
    camera.posY = camera.posY + (y - camera.posY) * k
  else
    camera.posX, camera.posY = x, y
  end
  limit(self)
end

-- In the node view, the deadzone, around the point that the camera starts at.
function Follow:drawMarks(chosen)
  local camera = self.node.components.onlr.camera.view --[[@as onlr.camera.view]]
  local w, h = self.deadzone.x, self.deadzone.y
  if w <= 0 and h <= 0 then
    return
  end
  local x, y = camera:_point()
  love.graphics.setColor(0.38, 0.69, 0.94, chosen and 0.8 or 0.4)
  love.graphics.rectangle("line", x - w / 2, y - h / 2, w, h)
end

return Follow
