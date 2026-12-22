-- The component type bump.world: bump's world, as a component.
-- bump's world is bump's own list of boxes. It is not the tree and knows nothing of nodes.
-- It is a component of the root, so each root has its own world,
-- and its node file keeps the world's settings.
local onlr = require("onlr")
local bump = require("bump")

---Spatial hash collision world for bump.body components.
---@class bump.world : onlr.Component
local World = {}

World.description = "Spatial hash collision world for bump.body components."

World.conflicts = { "physics.world" }

World.cellSize = onlr.property.number(64, { min = 1, description = "Spatial hash cell size in pixels" })

--- Get the bump collision world instance.
---@return bump.World The bump world
function World:get()
  self.world = self.world or bump.newWorld(self.cellSize)
  return self.world
end

return World
