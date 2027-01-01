-- The component type suit.label: a text of SUIT's at its node, in the theme's colour. A click tells its node clicked().
local onlr = require("onlr")
local widget = require("suit.widget")

---@class suit.label : suit.widget
local Label = {}

Label.description = "Text label drawn inside the game UI, as large as its text or its node's onlr.shape."

Label.text = onlr.property.string("Label", { translate = true, description = "Text shown on the label, with optional rich-text marks" })
Label.font = onlr.property.font({ size = 12, description = "Font file and size (uses default font if no file is set)" })
Label.align = onlr.property.choice("left", { choices = { "left", "center", "right" }, description = "Horizontal text alignment" })
Label.valign = onlr.property.choice("middle", { choices = { "top", "middle", "bottom" }, description = "Vertical text alignment" })
widget.declare(Label)
Label._skipped = true

Label.updateEditor = widget.step

---The text with its marks read, whose field plain is the text without them.
---@return onlr.RichText
function Label:rich()
  return widget.rich(self)
end

function Label:_size(w, h)
  local font = self.font or love.graphics.getFont()
  local plain = widget.rich(self).plain
  return w or font:getWidth(plain) + 4, h or widget.autoHeight(font, plain, w)
end

function Label:_ask(core, opt, x, y, w, h)
  local font = opt.font or love.graphics.getFont()
  local plain = widget.rich(self).plain
  return core:Label(plain, opt, x, y, w, h or widget.autoHeight(font, plain, w))
end

function Label:_answer(result)
  if result.hit then
    self.node:send("clicked")
  end
end

widget.look("Label", function(self, _, opt, x, y, w, h)
  local own = opt.color and opt.color.normal
  love.graphics.setColor(own and own.fg or widget.core.theme.color.normal.fg)
  widget.drawText(self, opt, x + 2, y, w - 4, h, "center")
end)

function Label:_draw(...)
  widget.core.theme.Label(...)
end

return Label
