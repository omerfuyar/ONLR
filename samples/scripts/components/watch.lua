-- A plain script beside an ira-script on one node (DESIGN 6.8): it reads the graph's property as any component's, and the
-- graph reads its calls and sends it pressed.
local onlr = require("onlr")

---@class watch : onlr.Component
local Watch = {}

Watch.calls = onlr.property.integer(7)

function Watch:update()
  self.sawOpen = self.node.components.door.open
end

function Watch:pressed(key)
  self.lastKey = key
end

return Watch
