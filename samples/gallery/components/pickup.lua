-- A coin: a body whose node has the tag player takes it when it touches it, and the coin goes.
---@class pickup : onlr.Component
local Pickup = {}

function Pickup:contact(other)
  if other:hasTag("player") then
    self.node:destroy()
  end
end

return Pickup
