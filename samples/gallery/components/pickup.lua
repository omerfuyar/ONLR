-- A coin: a body whose node has its tag, the player's, takes it when it touches it, and the coin goes.
local onlr = require("onlr")

---@class pickup : onlr.Component
local Pickup = {}

Pickup.takenBy = onlr.property.string("player", { pick = "tag", description = "The tag of the nodes that take it" })

function Pickup:contact(other)
  if other:hasTag(self.takenBy) then
    self.node:destroy()
  end
end

return Pickup
