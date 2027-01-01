-- On a button of the interface room: a click gives its color to another node's paint.
local onlr = require("onlr")

---@class swatch : onlr.Component
local Swatch = {}

Swatch.description = "Gives the color of its button to a node's paint when it is clicked."

Swatch.needs = { "suit.theme" }

Swatch.to = onlr.property.component("onlr.paint", { description = "The paint that gets the color" })

function Swatch:clicked()
  if self.to then
    self.to.color = self.node.components.suit.theme.normal.bg
  end
end

return Swatch
