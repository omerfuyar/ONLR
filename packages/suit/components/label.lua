-- The component type suit.label: a text of SUIT's at its node, in the theme's colour. A click tells its node clicked().
local onlr = require("onlr")
local widget = require("suit.widget")

---@class suit.label : suit.widget
local Label = {}

Label.description = "Text label drawn inside the game UI, as large as its text or its node's onlr.shape."

Label.text = onlr.property.string("Label", { translate = true, description = "Text shown on the label" })
Label.font = onlr.property.font({ size = 12, description = "Font file and size (uses default font if no file is set)" })
Label.align = onlr.property.choice("left", { choices = { "left", "center", "right" }, description = "Horizontal text alignment" })
Label.valign = onlr.property.choice("middle", { choices = { "top", "middle", "bottom" }, description = "Vertical text alignment" })
widget.declare(Label)

function Label:_ask(core, opt, x, y, w, h)
  return core:Label(self.text, opt, x, y, w, h)
end

function Label:_answer(result)
  if result.hit then
    self.node:send("clicked")
  end
end

function Label:_draw(...)
  widget.core.theme.Label(...)
end

return Label
