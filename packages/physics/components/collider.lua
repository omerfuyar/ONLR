-- The component type physics.collider: its node's onlr.shape, fixed to the nearest physics.body on its node or above it, as
-- LÖVE fixes a shape to a body (DESIGN 11.4). The node's outline is the one that paints and collides, so the user sizes it once.
-- A rectangle is a box, a circle a circle, a polygon a convex polygon of 3 to 8 corners, and a line an edge, or a chain of more
-- than two points, open or a loop. It turns and scales with its node, so a collider on a node under the body may sit anywhere on it.
-- Before each step, a collider whose node moved under its body, or whose shape changed, is made again, and a property that a
-- script changed is set (DESIGN 11.4).
-- On a node with onlr.grid in place of a shape, it is a box for each of the grid's collidable cells, a cell whose tile's property
-- collidable is true in its tileset, made again when a cell changes (DESIGN 11.4, 11.7).
local onlr = require("onlr")
local find = require("physics.find")

---Collision fixture using the node's onlr.shape or onlr.grid.
---@class physics.collider : onlr.Component
---@field owner physics.body? the body that it is fixed to
---@field fixture love.Fixture?
---@field private seen any[]? its shape and its place in the body, at the last check
---@field private applied table<string, any> the properties as they were last set on the fixture
---@field private appliedLayer string? the collision layer as it was last set on the fixture
---@field private appliedLayerVersion integer? the collisions matrix version as it was last set on the fixture
---@field private gridFixtures table<onlr.GridShape, love.Fixture>? a grid's fixtures, by the grid's collision shape
---@field private follow onlr.GridFollow? tells which of the grid's collision shapes went and came
local Collider = {}

Collider.description = "Collision shape attached to a physics.body, using the node's onlr.shape or onlr.grid."

-- its node's outline, or its grid of tiles
Collider.needs = { { "onlr.shape", "onlr.grid" }, { "physics.body", where = "above" } }
Collider.conflicts = { "bump.body" }

Collider.friction = onlr.property.number(0.2, { min = 0, description = "Surface friction (0 = frictionless)" })
Collider.restitution = onlr.property.number(0, { min = 0, description = "Bounciness (0 = no bounce, 1 = elastic)" })
Collider.density = onlr.property.number(1, { min = 0, description = "Density used to compute mass" })
Collider.sensor = onlr.property.bool(false, { description = "Trigger-only sensor that detects overlaps without physical response" })
Collider.layer = onlr.property.string("default", { pick = "layer", description = "Collision layer from manifest.lua" })
Collider.loop = onlr.property.bool(false, { description = "Close multi-point line shapes into a continuous loop" })

-- Each time the collider starts to run: it fixes itself to the nearest body above it.
function Collider:enable()
  self.owner = find.bodyOf(self.node)
  if not self.owner then
    error(("physics.collider on %s has no physics.body on its node or above it"):format(self.node.name), 0)
  end
  self.owner:_attach(self)
end

function Collider:disable()
  if self.owner then
    self.owner:_detach(self)
    self.owner = nil
  end
end

---Get the physics fixture (optionally for a 1-based grid cell).
---@param column integer? 1-based grid column
---@param row integer? 1-based grid row
---@return love.Fixture?
function Collider:get(column, row)
  if not column or not row then
    return self.fixture
  end
  local grid = self:_grid()
  if grid and self.gridFixtures then
    for _, s in ipairs(grid:getCollisionShapes()) do
      if column >= s.column and column < s.column + s.columns and row >= s.row and row < s.row + s.rows and self.gridFixtures[s] then
        return self.gridFixtures[s]
      end
    end
  end
end

-- The grid of its node, when it has one in place of a shape.
function Collider:_grid()
  local components = self.node.components.onlr
  return not components.shape and components.grid or nil
end

-- Points of the node's space, x, y, x, y, in the space of its body's node: where the body is once it followed its node, which a moving
-- kinematic body does during the step.
local function inBody(node, top, points)
  local bx, by, angle = find.placeOf(top)
  local cos, sin = math.cos(-angle), math.sin(-angle)
  local out = {}
  for i = 1, #points, 2 do
    local wx, wy = node:toWorld(points[i], points[i + 1])
    local dx, dy = wx - bx, wy - by
    out[i], out[i + 1] = dx * cos - dy * sin, dx * sin + dy * cos
  end
  return out
end

-- Box2D's shape of the node's outline, in the body's space; nil while the outline has too few points to be one.
function Collider:_shape()
  local o = self.node.components.onlr.shape:outline()
  local name = self.node.name
  if o.kind == "rectangle" then
    local x, y, w, h = o.x, o.y, o.width, o.height
    return love.physics.newPolygonShape(inBody(self.node, self.owner.node, { x, y, x + w, y, x + w, y + h, x, y + h }))
  elseif o.kind == "circle" then
    local p = inBody(self.node, self.owner.node, { o.x, o.y })
    return love.physics.newCircleShape(p[1], p[2], o.radius * find.scale(self.node))
  elseif o.kind == "polygon" then
    local corners = #o.points / 2
    if corners < 3 then
      return nil
    elseif corners > 8 then
      error(("physics.collider on %s has a polygon of %d corners, and Box2D takes at most 8"):format(name, corners), 0)
    end
    local ok, made = pcall(love.physics.newPolygonShape, inBody(self.node, self.owner.node, o.points))
    if not ok then
      error(("physics.collider on %s has a polygon that is not convex, as Box2D needs: %s"):format(name, tostring(made)), 0)
    end
    return made
  end
  local count = #o.points / 2
  if count < 2 then
    return nil
  elseif count == 2 then
    local p = inBody(self.node, self.owner.node, o.points)
    return love.physics.newEdgeShape(p[1], p[2], p[3], p[4])
  end
  return love.physics.newChainShape(self.loop, inBody(self.node, self.owner.node, o.points))
end

-- Whether the node's outline or its place in the body changed since the last check, which then keeps them (find.start).
function Collider:_changed()
  local grid = self:_grid()
  self.seen = self.seen or {}
  find.start(self.seen)
  if grid then
    -- a cell that changes tells its node, and the shapes that it touches are made again alone (tileChanged)
    find.note(grid.tileset)
    find.note(grid.columns)
    find.note(grid.rows)
    find.place(self.node, self.owner.node)
    return find.finish()
  end
  local shape = assert(self.node.components.onlr.shape)
  find.note(shape.kind)
  find.note(shape.origin.x)
  find.note(shape.origin.y)
  find.note(shape.width)
  find.note(shape.height)
  find.note(shape.radius)
  find.note(self.loop)
  find.note(#shape.points)
  for _, point in ipairs(shape.points) do
    find.note(point.x)
    find.note(point.y)
  end
  find.place(self.node, self.owner.node)
  return find.finish()
end

-- What sets each property on the fixture of love.physics.
local SETTERS = {
  friction = function(f, v) f:setFriction(v) end,
  restitution = function(f, v) f:setRestitution(v) end,
  sensor = function(f, v) f:setSensor(v) end,
  density = function(f, v, c)
    f:setDensity(v)
    c.owner.b:resetMassData()
  end,
}

local NAMES = { "density", "friction", "restitution", "sensor" }

-- Computes Box2D's 16-bit category and collision mask for this collider's layer (DESIGN 3.2, 11.4).
function Collider:_filterData()
  local layer = self.layer
  if not onlr.layers.has(layer) then
    error(("physics.collider on %s: unknown layer %q (declared layers: %s)"):format(
      self.node.name, tostring(layer), table.concat(onlr.layers.list(), ", ")), 0)
  end
  return onlr.layers.bit(layer), onlr.layers.mask("collisions", layer)
end

-- Applies the collision layer filter whenever the layer or manifest's collisions matrix changed.
function Collider:_applyLayer()
  local layer, version = self.layer, onlr.layers.version("collisions")
  if self.appliedLayer == layer and self.appliedLayerVersion == version then
    return
  end
  local cat, mask = self:_filterData()
  if self.gridFixtures then
    for _, f in pairs(self.gridFixtures) do
      f:setFilterData(cat, mask, 0)
    end
  elseif self.fixture then
    self.fixture:setFilterData(cat, mask, 0)
  end
  self.appliedLayer, self.appliedLayerVersion = layer, version
end

-- Sets on the fixture the properties that differ from those set last, on each of a grid's.
function Collider:_apply()
  if not self.gridFixtures then
    find.apply(self.applied, self, SETTERS, assert(self.fixture))
    self:_applyLayer()
    return
  end
  for _, name in ipairs(NAMES) do
    local value = self[name]
    if self.applied[name] ~= value then
      self.applied[name] = value
      if name == "density" then
        for _, f in pairs(self.gridFixtures) do
          f:setDensity(value)
        end
        self.owner.b:resetMassData()
      else
        for _, f in pairs(self.gridFixtures) do
          SETTERS[name](f, value, self)
        end
      end
    end
  end
  self:_applyLayer()
end

-- Turns one grid-local collision shape into a Box2D shape in the body's space (DESIGN 11.4, 11.7).
function Collider:_gridShape(s)
  local name = self.node.name
  local kind = s.kind
  if kind == "rectangle" then
    local x, y, w, h = s.x, s.y, s.width, s.height
    return love.physics.newPolygonShape(inBody(self.node, self.owner.node, { x, y, x + w, y, x + w, y + h, x, y + h }))
  elseif kind == "circle" then
    local p = inBody(self.node, self.owner.node, { s.x, s.y })
    return love.physics.newCircleShape(p[1], p[2], s.radius * find.scale(self.node))
  end
  local flat = {}
  for i, p in ipairs(s.points) do
    flat[i * 2 - 1], flat[i * 2] = p.x, p.y
  end
  if kind == "polygon" then
    local corners = #s.points
    if corners < 3 then
      return nil
    elseif corners > 8 then
      error(("physics.collider on %s: tile %d has a polygon of %d corners, and Box2D takes at most 8"):format(
        name, s.tile or 0, corners), 0)
    end
    local ok, made = pcall(love.physics.newPolygonShape, inBody(self.node, self.owner.node, flat))
    if not ok then
      error(("physics.collider on %s: tile %d has a polygon that is not convex, as Box2D needs: %s"):format(
        name, s.tile or 0, tostring(made)), 0)
    end
    return made
  end
  local count = #s.points
  if count < 2 then
    return nil
  elseif count == 2 then
    local p = inBody(self.node, self.owner.node, flat)
    return love.physics.newEdgeShape(p[1], p[2], p[3], p[4])
  end
  return love.physics.newChainShape(s.loop == true, inBody(self.node, self.owner.node, flat))
end

-- Makes a grid's fixtures on the body, one for each of its collision shapes (DESIGN 11.7).
function Collider:_fixGrid(grid, b)
  self.gridFixtures = {}
  self.follow = grid:followCollision()
  self.appliedLayer, self.appliedLayerVersion = self.layer, onlr.layers.version("collisions")
  self:_followGrid(b)
end

-- Destroys the fixtures of the grid's collision shapes that went, and makes those of the ones that came.
function Collider:_followGrid(b)
  local gone, came = assert(self.follow):changes()
  if #gone == 0 and #came == 0 then
    return
  end
  local cat, mask = self:_filterData()
  local fixtures = assert(self.gridFixtures)
  for _, s in ipairs(gone) do
    local f = fixtures[s]
    if f and not f:isDestroyed() then
      f:destroy()
    end
    fixtures[s] = nil
  end
  for _, s in ipairs(came) do
    local made = self:_gridShape(s)
    if made then
      local f = love.physics.newFixture(b, made, self.applied.density)
      f:setUserData(self)
      f:setFilterData(cat, mask, 0)
      for _, name in ipairs(NAMES) do
        if name ~= "density" then
          SETTERS[name](f, self.applied[name], self)
        end
      end
      fixtures[s] = f
    end
  end
  b:resetMassData()
end

-- Destroys all fixtures made for a grid, in the body's order, so that a run of the game does the same as the last.
function Collider:_unfixGrid()
  local b = self.owner and self.owner.b
  if self.gridFixtures and b and not b:isDestroyed() then
    for _, f in ipairs(b:getFixtures()) do
      if f:getUserData() == self then
        f:destroy()
      end
    end
  end
  self.gridFixtures, self.follow = nil, nil
end

-- Its grid's node was told that a cell changed, by the grid's set or a script's change of its cells: the fixtures that the cell touches
-- are made again, so a wall that a script puts stops a body in the next step (DESIGN 11.7).
function Collider:tileChanged()
  local b = self.owner and self.owner.b
  if b and self.follow then
    self:_followGrid(b)
  end
end

-- Not called by scripts: the body calls it before each step. A collider whose shape or place changed is made again, which
-- Box2D needs, as its shapes do not change; else what a script changed in its properties is set.
function Collider:_sync()
  if self:_changed() then
    self:_unfix()
    self:_fix()
  elseif self.fixture or self.gridFixtures then
    self:_apply()
  end
end

-- Not called by scripts: the body calls them when it starts and stops.
function Collider:_fix()
  local b = self.owner and self.owner.b
  if not b then
    return
  end
  self:_changed()
  self:_filterData()
  local grid = self:_grid()
  if grid then
    self.applied = { density = self.density, friction = self.friction, restitution = self.restitution, sensor = self.sensor }
    self:_fixGrid(grid, b)
    return
  end
  local made = self:_shape()
  if not made then
    return
  end
  local fixture = love.physics.newFixture(b, made, self.density)
  fixture:setUserData(self)
  self.fixture = fixture
  self.applied = { density = self.density }
  self.appliedLayer, self.appliedLayerVersion = nil, nil
  self:_apply()
end

function Collider:_unfix()
  if self.fixture and not self.fixture:isDestroyed() then
    self.fixture:destroy()
  end
  self.fixture = nil
  self.appliedLayer, self.appliedLayerVersion = nil, nil
  self:_unfixGrid()
end

return Collider
