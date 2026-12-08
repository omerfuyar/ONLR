-- The language room's count: a text that a script makes from an id and a value, each frame, so it follows the language too.
local onlr = require("onlr")

---@class counted : onlr.Component
local Counted = {}

Counted.id = onlr.property.string("language.score")
Counted.count = onlr.property.integer(3)

function Counted:update()
  self.node.components.onlr.text.text = onlr.translate(self.id, { count = self.count })
end

return Counted
