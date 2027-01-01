-- The component type suit.checkbox: a box that a click checks and unchecks, with a text beside it. A click tells
-- its node changed(checked).
local onlr = require("onlr")
local widget = require("suit.widget")

---@class suit.checkbox : suit.widget
---@field private box {checked: boolean, text: string}?
local Checkbox = {}

Checkbox.description = "Toggleable checkbox with a text label, as large as its text or its node's onlr.shape."

Checkbox.text = onlr.property.string("Checkbox", { translate = true, description = "Label shown beside the checkbox, with optional rich-text marks" })
Checkbox.checked = onlr.property.bool(false, { description = "Checked state" })
Checkbox.font = onlr.property.font({ size = 12, description = "Font file and size (uses default font if no file is set)" })
Checkbox.align = onlr.property.choice("left", { choices = { "left", "center", "right" }, description = "Horizontal text alignment" })
Checkbox.valign = onlr.property.choice("middle", { choices = { "top", "middle", "bottom" }, description = "Vertical text alignment" })
widget.declare(Checkbox)

Checkbox.updateEditor = widget.step

---The text with its marks read, whose field plain is the text without them.
---@return onlr.RichText
function Checkbox:rich()
  return widget.rich(self)
end

function Checkbox:_size(w, h)
  local font = self.font or love.graphics.getFont()
  local plain = widget.rich(self).plain
  return w or font:getWidth(plain) + font:getHeight() + 4, h or font:getHeight() + 4
end

function Checkbox:_ask(core, opt, x, y, w, h)
  self.box = self.box or {}
  self.box.checked, self.box.text = self.checked, widget.rich(self).plain
  return core:Checkbox(self.box, opt, x, y, w, h)
end

function Checkbox:_answer(result)
  if result.hit then
    self.checked = self.box.checked
    self.node:send("changed", self.checked)
  end
end

widget.look("Checkbox", function(self, chk, opt, x, y, w, h)
  local theme = widget.core.theme
  local c = theme.getColorForState(opt)
  theme.drawBox(x + h / 10, y + h / 10, h * 0.8, h * 0.8, c, opt.cornerRadius)
  love.graphics.setColor(c.fg)
  if chk.checked then
    love.graphics.setLineStyle("smooth")
    love.graphics.setLineWidth(5 / (opt._scale or 1))
    love.graphics.setLineJoin("bevel")
    love.graphics.line(x + h * 0.2, y + h * 0.55, x + h * 0.45, y + h * 0.75, x + h * 0.8, y + h * 0.2)
  end
  if chk.text then
    widget.drawText(self, opt, x + h, y, w - h, h, "left")
  end
end)

function Checkbox:_draw(...)
  widget.core.theme.Checkbox(...)
end

return Checkbox
