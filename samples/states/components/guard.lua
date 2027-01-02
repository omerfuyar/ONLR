-- The state machine sample's guard: it notes each change of the state that its node is told of, and may answer one.
---@class guard : onlr.Component
---@field heard string[]
---@field answer fun(event: string?)? what it does when it is told of a change
local Guard = {}

function Guard:load()
  self.heard = {}
end

function Guard:stateChanged(event, from, to)
  self.heard[#self.heard + 1] = (event or "") .. ":" .. (from or "") .. ">" .. to
  if self.answer then
    self.answer(event)
  end
end

return Guard
