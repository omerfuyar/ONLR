-- The component type suit.button: a button of SUIT's at its node, its top left corner at the node's place. A click
-- tells its node clicked().
local onlr = require("onlr")
local widget = require("suit.widget")

---@class suit.button : suit.widget
local Button = {}

Button.description = "Clickable text button, as large as its text or its node's onlr.shape."

Button.text = onlr.property.string("Button", { translate = true, description = "Label shown on the button" })
Button.font = onlr.property.font({ size = 12, description = "Font file and size (uses default font if no file is set)" })
Button.align = onlr.property.choice("center", { choices = { "left", "center", "right" }, description = "Horizontal text alignment" })
Button.valign = onlr.property.choice("middle", { choices = { "top", "middle", "bottom" }, description = "Vertical text alignment" })
widget.declare(Button)

function Button:_ask(core, opt, x, y, w, h)
  return core:Button(self.text, opt, x, y, w, h)
end

function Button:_answer(result)
  if result.hit then
    self.node:send("clicked")
  end
end

function Button:_draw(...)
  widget.core.theme.Button(...)
end

return Button
