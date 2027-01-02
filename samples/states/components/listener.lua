-- The state machine sample's second component, which hears the changes after the guard.
---@class listener : onlr.Component
---@field heard string[]
local Listener = {}

function Listener:load()
  self.heard = {}
end

function Listener:stateChanged(event, from, to)
  self.heard[#self.heard + 1] = (event or "") .. ":" .. (from or "") .. ">" .. to
end

return Listener
