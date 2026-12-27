-- A type that is refused: its point lies on the node of a property that it does not declare.
local onlr = require("onlr")

---@class badhandles : onlr.Component
local BadHandles = {}

BadHandles.tie = onlr.property.vector(0, 0, { handles = { on = "other" } })

return BadHandles
