-- The component type bump.body: a box of bump, as a component.
-- It is written as a script is. It does what a game with bump does by hand:
-- it adds its box to bump's world, moves it, and removes it.
-- Its box is its node's onlr.shape, a rectangle, which it reads each time it uses it: the node's outline is the one that paints
-- and collides, so the user sizes it once. The node's scale sizes the box. bump's boxes do not turn, so a turned node's box
-- is the straight rectangle around its turned shape, and the game is told so once (DESIGN 11.3).
-- On a node with onlr.grid in place of a shape, it is the grid's collidable cells: a box for each cell whose tile's property
-- collidable is true in its tileset, which other bodies stop at; such a body does not move by move (DESIGN 11.3, 11.7).
local onlr = require("onlr")

---A box of bump, as a component.
---@class bump.body : onlr.Component
---@field private warned boolean? the game was told that its node is turned
---@field private boxes table<integer, table>? a grid's boxes in bump's world, by row * 65536 + column
---@field private cells number[]? where the grid's cells were when the boxes were put: a corner and the two sides of a cell
---@field private reads table? the boxes' metatable, which gives them the body's solid
local Body = {}

-- its node's outline, or its grid of tiles
Body.needs = { { "onlr.shape", "onlr.grid" } }
Body.conflicts = { "physics.body", "physics.collider" }

Body.static = onlr.property.bool(false, {
  description = "Stays where it is placed without tracking node moves each frame; move() refuses a static body",
})
Body.solid = onlr.property.bool(true, { description = "Other bodies stop at it. They pass through one that is not solid, and are still told of the contact" })

-- Once: finds the tree's one world. It is a component of the root, found by its type.
-- When the tree has none, the body adds one to the root. While the top node loads there is none, and that is an error.
function Body:load()
  local world = onlr.tree.findComponent("bump.world")
  if not world then
    -- while the top node loads, there is no root yet (DESIGN 5)
    if not onlr.tree.root then
      error(("bump.body on %s finds no bump.world, and there is no root to add one to while the top node loads: put a bump.world on the top node")
        :format(self.node.name), 0)
    end
    world = onlr.tree.root:addComponent("bump.world")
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
  if not self.warned and (math.abs(ay - by) > 1e-6 or math.abs(ax - cx) > 1e-6) then
    self.warned = true
    print(("bump.body on %s: the node is turned, and bump's boxes do not turn, so it collides as the straight rectangle around its shape"):format(node.name))
  end
  local nx, ny = node:toWorld(0, 0)
  return x1, y1, x2 - x1, y2 - y1, x1 - nx, y1 - ny
end

-- The grid of its node, when it has one in place of a shape.
function Body:_grid()
  local components = self.node.components.onlr
  return not components.shape and components.grid or nil
end

-- Where a grid's cell 1, 1 is in the world, and the steps to the next column and row, to tell when the grid moved.
local function cellFrame(node, w, h, out)
  local x0, y0 = node:toWorld(0, 0)
  local x1, y1 = node:toWorld(w, 0)
  local x2, y2 = node:toWorld(0, h)
  out[1], out[2], out[3], out[4], out[5], out[6] = x0, y0, x1 - x0, y1 - y0, x2 - x0, y2 - y0
  return out
end

-- The box of a grid's cell, when its tile collides: the straight rectangle around the cell in the world.
function Body:_putCell(grid, column, row)
  local key = row * 65536 + column
  local old = self.boxes[key]
  if old then
    if self.world:hasItem(old) then
      self.world:remove(old)
    end
    self.boxes[key] = nil
  end
  if grid:getProperties(column, row).collidable ~= true then
    return
  end
  local f = assert(self.cells)
  local ox, oy = f[1] + (column - 1) * f[3] + (row - 1) * f[5], f[2] + (column - 1) * f[4] + (row - 1) * f[6]
  local x1, y1 = math.min(ox, ox + f[3], ox + f[5], ox + f[3] + f[5]), math.min(oy, oy + f[4], oy + f[6], oy + f[4] + f[6])
  local x2, y2 = math.max(ox, ox + f[3], ox + f[5], ox + f[3] + f[5]), math.max(oy, oy + f[4], oy + f[6], oy + f[4] + f[6])
  local box = setmetatable({ node = self.node, column = column, row = row }, self.reads)
  self.world:add(box, x1, y1, x2 - x1, y2 - y1)
  self.boxes[key] = box
end

-- Puts a box for each collidable cell of the grid, where the grid is now.
function Body:_putGrid(grid)
  self.boxes = self.boxes or {}
  self.reads = self.reads or { __index = function(_, key)
    if key == "solid" then
      return self.solid
    end
  end }
  local w, h = grid:getCellSize()
  if not w then
    return
  end
  self.cells = cellFrame(self.node, w, h, self.cells or {})
  for row = 1, grid.rows do
    for column = 1, grid.columns do
      self:_putCell(grid, column, row)
    end
  end
end

-- Takes a grid's boxes out of the world.
function Body:_takeGrid()
  for key, box in pairs(self.boxes or {}) do
    if self.world and self.world:hasItem(box) then
      self.world:remove(box)
    end
    self.boxes[key] = nil
  end
end

-- Each time the body starts to run: after load, and when it or its node is turned on again.
function Body:enable()
  local grid = self:_grid()
  if grid then
    self:_putGrid(grid)
    self.columns, self.rows, self.tileset = grid.columns, grid.rows, grid.tileset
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

-- Its grid's node was told that a cell changed, by the grid's set or a script's change of its cells: that cell's box is made
-- again, so a wall that a script puts stops a body in the same frame (DESIGN 11.7).
function Body:tileChanged(column, row)
  local grid = self:_grid()
  if grid and self.boxes and self.cells and self:isEnabled() and self.node:isActive() then
    self:_putCell(grid, column, row)
  end
end

---The boxes of a grid's collidable cells in bump's world, by row * 65536 + column, each with node, column and row; nil for a shape's
---body, which is its own box.
---@return table<integer, table>?
function Body:getBoxes()
  return self:_grid() and self.boxes or nil
end

-- Not called by the engine: scripts call it. The box goes as far as bump lets it,
-- and the node takes bump's answer.
-- What bump does when a moving box meets another: it slides along a solid one, and crosses any other.
local function meet(_, other)
  return other.solid and "slide" or "cross"
end

--- Not called by the engine: scripts call it. Moves the body's node to a point of the world, as far as bump lets
--- it, and tells both nodes contact(other, nx, ny) for each box that it meets.
---@param x number where the node goes in the world
---@param y number
function Body:move(x, y)
  if self:_grid() then
    error(("bump.body on %s is a grid's, whose cells stand where the grid is: a script moves its node, and its boxes follow"):format(self.node.name), 2)
  end
  if self.static then
    error(("bump.body on %s is static and cannot move"):format(self.node.name), 2)
  end
  local _, _, _, _, ox, oy = self:_box()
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
  if self.static then
    return
  end
  local grid = self:_grid()
  if grid then
    -- a grid's boxes are put again when its node moved, turned or scaled, or its size or tileset changed
    local w, h = grid:getCellSize()
    local f = self.cells or {}
    local a, b, c, d, e, g = f[1], f[2], f[3], f[4], f[5], f[6]
    local now = w and cellFrame(self.node, w, h, f)
    if grid.columns ~= self.columns or grid.rows ~= self.rows or grid.tileset ~= self.tileset
      or (now and (now[1] ~= a or now[2] ~= b or now[3] ~= c or now[4] ~= d or now[5] ~= e or now[6] ~= g)) then
      self:_takeGrid()
      self:_putGrid(grid)
      self.columns, self.rows, self.tileset = grid.columns, grid.rows, grid.tileset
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
