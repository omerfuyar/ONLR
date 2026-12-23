-- Draws nothing, and calls what it is given: a component that a warning must not name.
---@class quiet : onlr.Component
local Quiet = {}

function Quiet:draw() end

---@param fn fun()
function Quiet:help(fn)
  fn()
end

return Quiet
