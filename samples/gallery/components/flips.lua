-- Shows how many times a click turned the ira-script spinner: a plain script reads a graph's property as any component's
-- (DESIGN 6.8).
local onlr = require("onlr")

---@class flips : onlr.Component
local Flips = {}

Flips.spinner = onlr.property.component("spinner")

function Flips:update()
  -- a code editor reads no graph, so it knows no ira-script's properties
  local spinner = self.spinner --[[@as {flips: integer}]]
  self.node.components.onlr.text.text = ("A click turns it the other way: %d so far"):format(spinner.flips)
end

return Flips
