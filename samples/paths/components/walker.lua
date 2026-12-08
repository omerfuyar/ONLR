-- The paths sample's walker: it counts the times it is told arrived.
---@class walker : onlr.Component
---@field arrivals integer? how many times it arrived
local Walker = {}

function Walker:arrived()
  self.arrivals = (self.arrivals or 0) + 1
end

return Walker
