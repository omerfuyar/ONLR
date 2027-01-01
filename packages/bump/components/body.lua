-- The component type bump.body: a box of bump, as a component.
-- It is written as a script is. It does what a game with bump does by hand:
-- it adds its box to bump's world, moves it, and removes it.
-- Its box is its node's onlr.shape, a rectangle, which it reads each time it uses it: the node's outline is the one that paints
-- and collides, so the user sizes it once. The node's scale sizes the box. bump's boxes do not turn, so a turned node's box
-- is the straight rectangle around its turned shape, and onlr.warn says so once (DESIGN 11.3).
-- On a node with onlr.grid in place of a shape, it is the grid's collidable cells: a box for each cell whose tile's property
-- collidable is true in its tileset, which other bodies stop at; such a body does not move by move (DESIGN 11.3, 11.7).
local onlr = require("onlr")

---Axis-aligned collision box using the node's onlr.shape rectangle or onlr.grid.
---@class bump.body : onlr.Component
---@field private boxes table<onlr.GridShape, table>? a grid's boxes in bump's world, by the grid's collision shape
---@field private follow onlr.GridFollow? tells which of the grid's collision shapes went and came
---@field private cells number[]? where the grid's cells were when the boxes were put: a corner and the two sides of a cell
---@field private reads table? the boxes' metatable, which gives them the body's sensor and layer
local Body = {}

Body.description = "Axis-aligned collision box using the node's onlr.shape rectangle or onlr.grid."

-- its node's outline, or its grid of tiles
Body.needs = { { "onlr.shape", "onlr.grid" }, { "bump.world", where = "tree" } }
Body.conflicts = { "physics.body", "physics.collider" }

Body.static = onlr.property.bool(false, {
  description = "Skip per-frame position sync for immovable bodies (cannot call move())",
})
Body.sensor = onlr.property.bool(false, {
  description = "Trigger-only sensor that detects overlaps without blocking movement",
})
Body.layer = onlr.property.string("default", {
  pick = "layer",
  description = "Collision layer from manifest.lua",
})

-- Once: finds the tree's one world, found by its type. A tree without one is an error, as a missing need is (DESIGN 6.6, 11.3).
function Body:load()
  local world = onlr.tree.findComponent("bump.world")
  if not world then
    error(("bump.body on %s finds no bump.world: add one to a node, such as the root node"):format(self.node.name), 0)
  end
  self.world = world:get()
end

-- The box in the world: the straight rectangle around the node's shape, scaled and turned as the node is, and where its corner
-- is from the node's place. A shape of another kind is an error that names the node, as bump has boxes only. It reads the
-- shape's values as its outline() does, without the outline's tables, as update calls it at each frame.
function Body:_box()
  local node = self.node
  local shape = node.components.onlr.shape --[[@as onlr.shape]]
  if shape.kind ~= "rectangle" then
    error(("bump.body on %s takes a rectangle, and its onlr.shape is a %s"):format(node.name, shape.kind), 0)
  end
  local left, top = -shape.origin.x, -shape.origin.y
  local right, bottom = left + shape.width, top + shape.height
  local ax, ay = node:toWorld(left, top)
  local bx, by = node:toWorld(right, top)
  local cx, cy = node:toWorld(left, bottom)
  local dx, dy = node:toWorld(right, bottom)
  local x1, y1 = math.min(ax, bx, cx, dx), math.min(ay, by, cy, dy)
  local x2, y2 = math.max(ax, bx, cx, dx), math.max(ay, by, cy, dy)
  -- turned when a side of the shape is not straight in the world
  if math.abs(ay - by) > 1e-6 or math.abs(ax - cx) > 1e-6 then
    onlr.warn("The node is rotated, but bump's boxes do not rotate, so it collides as the straight box around its shape")
  end
  local nx, ny = node:toWorld(0, 0)
  return x1, y1, x2 - x1, y2 - y1, x1 - nx, y1 - ny
end

-- The grid of its node, when it has one in place of a shape.
function Body:_grid()
  local components = self.node.components.onlr
  return not components.shape and components.grid or nil
end

-- Where a grid's local pixel axes lie in the world, to transform tile shapes and tell when the grid moved.
local function pixelFrame(node, out)
  local x0, y0 = node:toWorld(0, 0)
  local x1, y1 = node:toWorld(1, 0)
  local x2, y2 = node:toWorld(0, 1)
  out[1], out[2], out[3], out[4], out[5], out[6] = x0, y0, x1 - x0, y1 - y0, x2 - x0, y2 - y0
  return out
end

-- Local axis-aligned bounding box of a tile collision shape.
local function shapeBounds(s)
  if s.kind == "rectangle" then
    return s.x, s.y, s.width, s.height
  elseif s.kind == "circle" then
    return s.x - s.radius, s.y - s.radius, s.radius * 2, s.radius * 2
  end
  local pts = s.points
  local x1, y1, x2, y2 = pts[1].x, pts[1].y, pts[1].x, pts[1].y
  for i = 2, #pts do
    x1, y1 = math.min(x1, pts[i].x), math.min(y1, pts[i].y)
    x2, y2 = math.max(x2, pts[i].x), math.max(y2, pts[i].y)
  end
  return x1, y1, x2 - x1, y2 - y1
end

-- Puts a grid's boxes: one for each of its collision shapes, where the grid is now (DESIGN 11.7).
function Body:_putGrid(grid)
  self.boxes = {}
  self.reads = self.reads or { __index = function(_, key)
    if key == "sensor" then
      return self.sensor
    elseif key == "layer" then
      return self.layer
    end
  end }
  self.cells = pixelFrame(self.node, self.cells or {})
  if math.abs(self.cells[4]) > 1e-6 or math.abs(self.cells[5]) > 1e-6 then
    onlr.warn("The node is rotated, but bump's boxes do not rotate, so its grid collides as straight boxes around its tile shapes")
  end
  self.follow = grid:followCollision()
  self:_followGrid()
end

-- Takes the boxes of the grid's collision shapes that went, and puts those of the ones that came.
function Body:_followGrid()
  local gone, came = assert(self.follow):changes()
  local f, boxes, world = assert(self.cells), assert(self.boxes), self.world
  for _, s in ipairs(gone) do
    if boxes[s] then
      world:remove(boxes[s])
      boxes[s] = nil
    end
  end
  for _, s in ipairs(came) do
    if s.kind ~= "rectangle" then
      onlr.warn(("tile %d has a %s shape, and bump collides with boxes only, so it uses its bounding box (use physics.collider for slopes and other shapes)"):format(
        s.tile or 0, s.kind))
    end
    local lx, ly, lw, lh = shapeBounds(s)
    local ax, ay = f[1] + lx * f[3] + ly * f[5], f[2] + lx * f[4] + ly * f[6]
    local bx, by = ax + lw * f[3], ay + lw * f[4]
    local cx, cy = ax + lh * f[5], ay + lh * f[6]
    local dx, dy = bx + lh * f[5], by + lh * f[6]
    local x1, y1 = math.min(ax, bx, cx, dx), math.min(ay, by, cy, dy)
    local x2, y2 = math.max(ax, bx, cx, dx), math.max(ay, by, cy, dy)
    local bw, bh = x2 - x1, y2 - y1
    if bw > 0 and bh > 0 then
      local box = setmetatable({ node = self.node, column = s.column, row = s.row, columns = s.columns, rows = s.rows }, self.reads)
      world:add(box, x1, y1, bw, bh)
      boxes[s] = box
    end
  end
end

-- Takes a grid's boxes out of the world.
function Body:_takeGrid()
  for _, box in pairs(self.boxes or {}) do
    if self.world and self.world:hasItem(box) then
      self.world:remove(box)
    end
  end
  self.boxes, self.follow = nil, nil
end

local function checkLayer(body)
  local layer = body.layer
  if not onlr.layers.has(layer) then
    error(("bump.body on %s: unknown layer %q (declared layers: %s)"):format(
      body.node.name, tostring(layer), table.concat(onlr.layers.list(), ", ")), 0)
  end
  return layer
end

-- Each time the body starts to run: after load, and when it or its node is turned on again.
function Body:enable()
  checkLayer(self)
  local grid = self:_grid()
  if grid then
    self:_putGrid(grid)
    self.tileset = grid.tileset
    return
  end
  local x, y, w, h = self:_box()
  self.x, self.y, self.w, self.h = x, y, w, h
  self.world:add(self, x, y, w, h)
end

-- Each time the body stops running, and before it is destroyed.
-- So a node that is turned off collides with nothing.
function Body:disable()
  self:_takeGrid()
  if self.world:hasItem(self) then
    self.world:remove(self)
  end
end

-- Its grid's node was told that a cell changed, by the grid's set or a script's change of its cells: the boxes that the cell touches
-- are made again, so a wall that a script puts stops a body in the same frame (DESIGN 11.7).
function Body:tileChanged()
  if self.follow then
    self:_followGrid()
  end
end

---Collision boxes of an onlr.grid body, each with its node, column, row, columns and rows.
---@return table[]?
function Body:getBoxes()
  local grid = self:_grid()
  if not grid or not self.boxes then
    return nil
  end
  local out = {}
  for _, s in ipairs(grid:getCollisionShapes()) do
    out[#out + 1] = self.boxes[s]
  end
  return out
end

-- Not called by the engine: scripts call it. The box goes as far as bump lets it,
-- and the node takes bump's answer.
-- What bump does when a moving box meets another: skips non-colliding layers, crosses when either body is a sensor, else slides.
local function meet(item, other)
  local a = checkLayer(item)
  local b = checkLayer(other)
  if not onlr.layers.get("collisions", a, b) then
    return nil
  end
  return (item.sensor or other.sensor) and "cross" or "slide"
end

--- Move the body toward a world position with collision resolution.
---@param x number Target X position in world space
---@param y number Target Y position in world space
function Body:move(x, y)
  if self:_grid() then
    error(("bump.body on %s is a grid's, whose cells stand where the grid is: a script moves its node, and its boxes follow"):format(self.node.name), 2)
  end
  if self.static then
    error(("bump.body on %s is static and cannot move"):format(self.node.name), 2)
  end
  checkLayer(self)
  local x0, y0, w, h, ox, oy = self:_box()
  if x0 ~= self.x or y0 ~= self.y or w ~= self.w or h ~= self.h then
    self.x, self.y, self.w, self.h = x0, y0, w, h
    self.world:update(self, x0, y0, w, h)
  end
  local hits
  self.x, self.y, hits = self.world:move(self, x + ox, y + oy, meet)
  self.node:setWorldPosition(self.x - ox, self.y - oy)
  for _, hit in ipairs(hits) do
    -- Calls contact(...) in each component of the node that defines it.
    self.node:send("contact", hit.other.node, hit.normal.x, hit.normal.y)
    hit.other.node:send("contact", self.node, -hit.normal.x, -hit.normal.y)
  end
end

-- A body that was turned off while it was told of a contact is no longer in bump's world.
function Body:destroy()
  self.world = nil
end

-- The node's place and its shape are the truth, and bump's box is a copy.
-- When a script sets the node's place or the shape's size itself, tell bump.
function Body:update()
  local grid = self:_grid()
  if grid and self.follow and grid.tileset ~= self.tileset then
    self.tileset = grid.tileset
    self:_followGrid()
  end
  if self.static then
    return
  end
  if grid then
    -- a grid's boxes are put again when its node moved, turned or scaled
    local f = self.cells or {}
    local a, b, c, d, e, g = f[1], f[2], f[3], f[4], f[5], f[6]
    local now = pixelFrame(self.node, f)
    if now[1] ~= a or now[2] ~= b or now[3] ~= c or now[4] ~= d or now[5] ~= e or now[6] ~= g then
      self:_takeGrid()
      self:_putGrid(grid)
    end
    return
  end
  local x, y, w, h = self:_box()
  if x ~= self.x or y ~= self.y or w ~= self.w or h ~= self.h then
    self.x, self.y, self.w, self.h = x, y, w, h
    self.world:update(self, x, y, w, h)
  end
end

return Body
