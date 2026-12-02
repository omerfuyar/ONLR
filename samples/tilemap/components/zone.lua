-- A zone that a rectangle of Tiled places: sti.objects gives it the rectangle's size and the object's properties (DESIGN 11.7).
local onlr = require("onlr")

---@class zone : onlr.Component
local Zone = {}

Zone.worth = onlr.property.integer(1)
Zone.label = onlr.property.string("")
Zone.open = onlr.property.bool(false)
Zone.tint = onlr.property.color({ 1, 1, 1, 1 })
Zone.offset = onlr.property.vector(0, 0)

-- start comes after the object's values are set, so it finds them.
function Zone:start()
  self.worthAtStart = self.worth
end

return Zone
