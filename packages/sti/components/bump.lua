-- The component type sti.bump: the tiles of its node's map that collide are boxes of bump's world (DESIGN 11.7), so a
-- bump.body stops at them, as at another solid body. Which tiles collide, Tiled says, by the property collidable.
-- A box's contact names the map's node: a script finds the tile with the map's toTile.
local onlr = require("onlr")
local solid = require("sti.solid")

---The tiles of its node's map that collide are boxes of bump's world, so a bump.body stops at them, as at another solid body.
---@class sti.bump : onlr.Component
---@field private world table bump's world
---@field private boxes table[] the map's boxes in it
---@field private reads table the boxes' metatable, which gives them the component's solid
local Bump = {}

Bump.needs = { "sti.map" }

Bump.solid = onlr.property.bool(true, { description = "Bodies stop at the tiles. They pass through when it is off, and are still told of the contact" })

-- Once: finds the tree's one bump.world, and adds one to the root when the tree has none, as bump.body does.
function Bump:load()
  local world = onlr.tree.findComponent("bump.world")
  if not world then
    -- while the top node loads, there is no root yet (DESIGN 5)
    if not onlr.tree.root then
      error(("sti.bump on %s finds no bump.world, and there is no root to add one to while the top node loads: put a bump.world on the top node")
        :format(self.node.name), 0)
    end
    world = onlr.tree.root:addComponent("bump.world")
  end
  self.world = world:get()
  self.boxes = {}
  self.reads = { __index = function(_, key)
    if key == "solid" then
      return self.solid
    end
  end }
end

-- A box for a rectangle, where the node puts it in the world now. bump's boxes do not turn.
local function add(self, r)
  local x1, y1 = self.node:toWorld(r.x, r.y)
  local x2, y2 = self.node:toWorld(r.x + r.width, r.y + r.height)
  -- a box's solid is the component's, which a script may change at any time
  local box = setmetatable({ node = self.node, tile = r }, self.reads)
  self.world:add(box, math.min(x1, x2), math.min(y1, y2), math.abs(x2 - x1), math.abs(y2 - y1))
  self.boxes[#self.boxes + 1] = box
end

-- Each time it starts to run: a box for each rectangle.
function Bump:enable()
  for _, r in ipairs(solid.rectangles(solid.mapOf(self.node, "sti.bump"))) do
    add(self, r)
  end
end

-- Each time it stops running: the boxes leave the world, so a map that is turned off collides with nothing.
function Bump:disable()
  for _, box in ipairs(self.boxes) do
    if self.world:hasItem(box) then
      self.world:remove(box)
    end
  end
  self.boxes = {}
end

-- Not called by the engine: scripts call it. The boxes, each with tile: its rectangle in the map, its layer and properties.
---@return table[]
function Bump:getBoxes()
  return self.boxes
end

-- The map's node was told that a script changed a tile with setLayerTile: that tile's boxes are made again, so a wall that a
-- script puts stops a body in the same frame (DESIGN 11.7).
function Bump:tileChanged(layer, column, row)
  local kept = {}
  for _, box in ipairs(self.boxes) do
    local t = box.tile
    if t.layer == layer and t.column == column and t.row == row then
      if self.world:hasItem(box) then
        self.world:remove(box)
      end
    else
      kept[#kept + 1] = box
    end
  end
  self.boxes = kept
  local map = solid.mapOf(self.node, "sti.bump")
  for _, r in ipairs(solid.tile(map, map.layers[layer], column, row)) do
    add(self, r)
  end
end

-- The map's node was told that a script loaded another map: the tiles are made again from it.
function Bump:mapLoaded()
  self:disable()
  self:enable()
end

return Bump
