-- The component type physics.world: a world of love.physics, as a component of the root.
-- Each root has its own, so a level's bodies end with it, and its node file keeps the world's settings.
-- It steps the world at the fixed rate, keeps each body and its node in step, and tells the nodes of their contacts.
local onlr = require("onlr")

---2D rigid-body physics world for physics.body components.
---@class physics.world : onlr.Component
---@field private world love.World?
---@field private gx number the gravity that the world has
---@field private gy number
---@field private bodies physics.body[] the running bodies, in the order they started
---@field private gears physics.joint[]? active gear joints synced each step independently of target body pauses
---@field private _gearStep physics.joint[]? reusable snapshot list for syncing gear joints
---@field private contacts table[] what Box2D told during the last step, which the nodes are told after it
local World = {}

World.description = "2D rigid-body physics world for physics.body components."

World.conflicts = { "bump.world" }

World.gravity = onlr.property.vector(0, 640, { description = "Gravity acceleration in pixels/s²" })
World.meter = onlr.property.number(64, { min = 1, description = "Pixels per meter scale factor (read at startup)" })

-- Bodies call it too. It makes the world at the first call, so it does not matter whose load runs first.
---LÖVE's World, for what the components do not do, such as rays and queries.
---@return love.World
function World:get()
  if not self.world then
    love.physics.setMeter(self.meter)
    self.world = love.physics.newWorld(self.gravity.x, self.gravity.y, true)
    self.gx, self.gy = self.gravity.x, self.gravity.y
    self.bodies, self.gears, self.contacts = {}, {}, {}
    -- Box2D tells of contacts during its step, when nothing may change the world: they wait until it ends.
    local contacts = self.contacts
    local function nodes(a, b)
      local sa, sb = a:getUserData(), b:getUserData()
      return sa and sa.owner and sa.owner.node, sb and sb.owner and sb.owner.node
    end
    self.world:setCallbacks(function(a, b, contact)
      local na, nb = nodes(a, b)
      local nx, ny = contact:getNormal()
      contacts[#contacts + 1] = { "contact", na, nb, nx, ny }
    end, function(a, b)
      local na, nb = nodes(a, b)
      contacts[#contacts + 1] = { "contactEnd", na, nb }
    end)
  end
  return self.world
end

---@param body physics.body
function World:_add(body)
  self:get()
  self.bodies[#self.bodies + 1] = body
end

---@param body physics.body
function World:_remove(body)
  for i, other in ipairs(self.bodies or {}) do
    if other == body then
      table.remove(self.bodies, i)
      return
    end
  end
end

---@param joint physics.joint
function World:_addGear(joint)
  self:get()
  self.gears[#self.gears + 1] = joint
end

---@param joint physics.joint
function World:_removeGear(joint)
  for i, other in ipairs(self.gears or {}) do
    if other == joint then
      table.remove(self.gears, i)
      return
    end
  end
end

-- Box2D's normal points from the first body to the second. Each node is told the one that points away from the other,
-- as bump's contacts are: a body that lands on the ground gets 0, -1.
local function tell(contacts)
  local list = {}
  for i = 1, #contacts do
    list[i], contacts[i] = contacts[i], nil
  end
  for _, c in ipairs(list) do
    local name, na, nb = c[1], c[2], c[3]
    if na and nb then
      if not na:isDestroyed() then
        if c[4] then
          na:send(name, nb, -c[4], -c[5])
        else
          na:send(name, nb)
        end
      end
      if not nb:isDestroyed() then
        if c[4] then
          nb:send(name, na, c[4], c[5])
        else
          nb:send(name, na)
        end
      end
    end
  end
end

-- At the fixed rate: what scripts moved goes to Box2D, Box2D steps, and what it moved goes to the nodes.
function World:fixedUpdate(dt)
  if not self.world then
    return
  end
  -- a gravity that a script changed
  local g = self.gravity
  if g.x ~= self.gx or g.y ~= self.gy then
    self.world:setGravity(g.x, g.y)
    self.gx, self.gy = g.x, g.y
  end
  -- contacts that came between two steps, such as when a body was taken out
  tell(self.contacts)
  -- a paused body stays as it is, and its node with it
  for _, body in ipairs(self.bodies) do
    if not body.paused then
      body:_push(dt)
    end
  end
  if self.gears and #self.gears > 0 then
    local step = self._gearStep or {}
    self._gearStep = step
    local n = #self.gears
    for i = 1, n do
      step[i] = self.gears[i]
    end
    for i = #step, n + 1, -1 do
      step[i] = nil
    end
    for i = 1, n do
      step[i]:_sync()
    end
  end
  self.world:update(dt)
  for _, body in ipairs(self.bodies) do
    if not body.paused then
      body:_pull()
    end
  end
  tell(self.contacts)
end

return World
