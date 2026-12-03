-- Shows how many times a click turned the ira-script spinner, and how many clicks the lamp echoed a second later: a plain
-- script reads a graph's property as any component's (DESIGN 6.8).
local onlr = require("onlr")

---@class flips : onlr.Component
local Flips = {}

Flips.spinner = onlr.property.component("spinner")
Flips.lamp = onlr.property.component("lamp")

function Flips:update()
  -- a code editor reads no graph, so it knows no ira-script's properties
  local spinner = self.spinner --[[@as {flips: integer}]]
  local lamp = self.lamp --[[@as {echoes: integer}?]]
  self.node.components.onlr.text.text = ("A click turns it the other way: %d so far. The lamp echoed %d."):format(spinner.flips,
    lamp and lamp.echoes or 0)
end

return Flips
