-- The state machine sample's guard: it notes each transition that its node is told of.
---@class guard : onlr.Component
local Guard = {}

function Guard:load()
  self.heard = {}
end

function Guard:stateChanged(event, from, to)
  self.heard[#self.heard + 1] = (event or "") .. ":" .. (from or "") .. ">" .. to
end

return Guard
