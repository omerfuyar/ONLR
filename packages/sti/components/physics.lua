-- The component type sti.physics: the tiles of its node's map that collide are fixtures of one static body of Box2D's world
-- (DESIGN 11.7), so a physics.body falls onto them and rests. Which tiles collide, Tiled says, by the property collidable.
-- A contact names the map's node.
local onlr = require("onlr")
local solid = require("sti.solid")

---The tiles of its node's map that collide are fixtures of one static body of Box2D's world, so a physics.body falls onto them and rests.
---@class sti.physics : onlr.Component
---@field private world physics.world
---@field private b love.Body? the static body, while it runs
---@field private applied string? the friction, restitution and sensor that its fixtures have
---@field private sx number the node's scale across, which the fixtures were made at
---@field private sy number the node's scale down
local Physics = {}

Physics.needs = { "sti.map" }

Physics.friction = onlr.property.number(0.2, { min = 0, description = "How much the tiles hold what slides on them, as a fixture's" })
Physics.restitution = onlr.property.number(0, { min = 0, description = "How much what hits them bounces, as a fixture's" })
Physics.sensor = onlr.property.bool(false, { description = "Bodies pass through the tiles, and are still told of the contact" })

-- Once: finds the root's one physics.world, and adds one to the root when the tree has none, as physics.body does.
function Physics:load()
  local world = onlr.tree.findComponent("physics.world")
  if not world then
    -- while the top node loads, there is no root yet (DESIGN 5)
    if not onlr.tree.root then
      error(("sti.physics on %s finds no physics.world, and there is no root to add one to while the top node loads: put a physics.world on the top node")
        :format(self.node.name), 0)
    end
    world = onlr.tree.root:addComponent("physics.world")
  end
  self.world = world
end

-- A fixture of the body for a rectangle, scaled as the node.
local function add(self, r)
  local sx, sy = self.sx, self.sy
  local shape = love.physics.newRectangleShape((r.x + r.width / 2) * sx, (r.y + r.height / 2) * sy, r.width * sx, r.height * sy)
  local fixture = love.physics.newFixture(self.b, shape)
  fixture:setFriction(self.friction)
  fixture:setRestitution(self.restitution)
  fixture:setSensor(self.sensor)
  -- the world's contacts name a fixture's owner's node (packages/physics/components/world.lua)
  fixture:setUserData({ owner = self, tile = r })
end

-- Each time it starts to run: a static body at the node's place and angle, and a rectangle for each tile, scaled as the node.
function Physics:enable()
  local node = self.node
  local x, y = node:toWorld(0, 0)
  local ax, ay = node:toWorld(1, 0)
  local bx, by = node:toWorld(0, 1)
  local sx, sy = math.sqrt((ax - x) ^ 2 + (ay - y) ^ 2), math.sqrt((bx - x) ^ 2 + (by - y) ^ 2)
  local b = love.physics.newBody(self.world:get(), x, y, "static")
  b:setAngle(math.atan2(ay - y, ax - x))
  self.b, self.sx, self.sy = b, sx, sy
  for _, r in ipairs(solid.rectangles(solid.mapOf(node, "sti.physics"))) do
    add(self, r)
  end
  self.applied = ("%s %s %s"):format(self.friction, self.restitution, self.sensor)
end

-- After the scripts, before the next step: what a script changed of friction, restitution and sensor goes to the fixtures.
function Physics:lateUpdate()
  local now = ("%s %s %s"):format(self.friction, self.restitution, self.sensor)
  if self.b and now ~= self.applied then
    self.applied = now
    for _, fixture in ipairs(self.b:getFixtures()) do
      fixture:setFriction(self.friction)
      fixture:setRestitution(self.restitution)
      fixture:setSensor(self.sensor)
    end
  end
end

-- Each time it stops running: the body leaves the world.
function Physics:disable()
  if self.b and not self.b:isDestroyed() then
    self.b:destroy()
  end
  self.b = nil
end

-- Not called by the engine: scripts call it. Box2D's static body, whose fixtures' user data hold tile: the rectangle, its
-- layer and its properties.
---@return love.Body?
function Physics:getBody()
  return self.b
end

-- The map's node was told that a script changed a tile with setLayerTile: that tile's fixtures are made again, so a wall that a
-- script puts stops a body at the next step (DESIGN 11.7).
function Physics:tileChanged(layer, column, row)
  if not self.b then
    return
  end
  for _, fixture in ipairs(self.b:getFixtures()) do
    local t = fixture:getUserData().tile
    if t.layer == layer and t.column == column and t.row == row then
      fixture:destroy()
    end
  end
  local map = solid.mapOf(self.node, "sti.physics")
  for _, r in ipairs(solid.tile(map, map.layers[layer], column, row)) do
    add(self, r)
  end
end

-- The map's node was told that a script loaded another map: the tiles are made again from it.
function Physics:mapLoaded()
  self:disable()
  self:enable()
end

return Physics
