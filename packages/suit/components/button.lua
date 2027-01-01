-- The component type suit.button: a button of SUIT's at its node, its top left corner at the node's place. A click
-- tells its node clicked().
local onlr = require("onlr")
local widget = require("suit.widget")

---@class suit.button : suit.widget
local Button = {}

Button.description = "Clickable text button, as large as its text or its node's onlr.shape."

Button.text = onlr.property.string("Button", { translate = true, description = "Label shown on the button, with optional rich-text marks" })
Button.font = onlr.property.font({ size = 12, description = "Font file and size (uses default font if no file is set)" })
Button.align = onlr.property.choice("center", { choices = { "left", "center", "right" }, description = "Horizontal text alignment" })
Button.valign = onlr.property.choice("middle", { choices = { "top", "middle", "bottom" }, description = "Vertical text alignment" })
widget.declare(Button)

Button.updateEditor = widget.step

---The text with its marks read, whose field plain is the text without them.
---@return onlr.RichText
function Button:rich()
  return widget.rich(self)
end

function Button:_size(w, h)
  local font = self.font or love.graphics.getFont()
  local plain = widget.rich(self).plain
  return w or font:getWidth(plain) + 4, h or widget.autoHeight(font, plain, w)
end

function Button:_ask(core, opt, x, y, w, h)
  local font = opt.font or love.graphics.getFont()
  local plain = widget.rich(self).plain
  return core:Button(plain, opt, x, y, w, h or widget.autoHeight(font, plain, w))
end

function Button:_answer(result)
  if result.hit then
    self.node:send("clicked")
  end
end

widget.look("Button", function(self, _, opt, x, y, w, h)
  local theme = widget.core.theme
  local c = theme.getColorForState(opt)
  theme.drawBox(x, y, w, h, c, opt.cornerRadius)
  love.graphics.setColor(c.fg)
  widget.drawText(self, opt, x + 2, y, w - 4, h, "center")
end)

function Button:_draw(...)
  widget.core.theme.Button(...)
end

return Button
