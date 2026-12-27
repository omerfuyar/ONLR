-- The paths sample's walker: it counts the times it is told arrived and pathBlocked.
---@class walker : onlr.Component
---@field arrivals integer? how many times it arrived
---@field blocked integer? how many times its path was blocked
local Walker = {}

function Walker:arrived()
  self.arrivals = (self.arrivals or 0) + 1
end

function Walker:pathBlocked()
  self.blocked = (self.blocked or 0) + 1
end

return Walker
