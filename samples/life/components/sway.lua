-- For the link's test (samples/link): in the preview, each updateEditor moves the node, and resetEditor puts it back (DESIGN 6.5). One that
-- fails to put it back marks its node.
local onlr = require("onlr")

---@class sway : onlr.Component
local Sway = {}

Sway.fails = onlr.property.bool(false, { description = "Whether resetEditor fails" })

function Sway:updateEditor()
  self._posX = self._posX or self.node.posX
  self.node.posX = self.node.posX + 1
end

function Sway:resetEditor()
  if self.fails then
    error("sway cannot put it back", 0)
  end
  self.node.posX = self._posX
  self._posX = nil
end

return Sway
