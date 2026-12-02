-- On a room: the right button grabs the body under the pointer with its hand, a node with a mouse joint that is off until
-- then, and the joint drags the body to the pointer until the button is let go (DESIGN 11.4).
local onlr = require("onlr")

---@class drag : onlr.Component
local Drag = {}

Drag.hand = onlr.property.node({ description = "The node with the mouse joint, which follows the pointer while it drags" })

-- The pointer in the game: the top node's screen turns the window's place into the game's.
local function pointer(x, y)
  local screen = onlr.tree.findComponent("push.screen")
  if screen then
    return screen:toGame(x, y)
  end
  return x, y
end

-- The body of a fixture under a place of the world, or nil.
local function bodyAt(x, y)
  local found
  local world = (onlr.tree.findComponent("physics.world") --[[@as physics.world]]):get()
  world:queryBoundingBox(x, y, x, y, function(fixture)
    local owner = fixture:getUserData()
    if fixture:testPoint(x, y) and owner and owner.owner and fixture:getBody():getType() == "dynamic" then
      found = owner.owner
      return false
    end
    return true
  end)
  return found
end

function Drag:mousepressed(x, y, button)
  local gx, gy = pointer(x, y)
  if button ~= 2 or not gx then
    return
  end
  local body = bodyAt(gx, gy)
  local hand = self.hand
  if body and hand then
    hand:setWorldPosition(gx, gy)
    hand.components.physics.joint.other = body
    hand:setActive(true)
  end
end

function Drag:mousemoved(x, y)
  local gx, gy = pointer(x, y)
  if gx and self.hand and self.hand:isActive() then
    self.hand:setWorldPosition(gx, gy)
  end
end

function Drag:mousereleased(_, _, button)
  if button == 2 and self.hand then
    self.hand:setActive(false)
  end
end

return Drag
