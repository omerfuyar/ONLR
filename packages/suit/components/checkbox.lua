-- The component type suit.checkbox: a box that a click checks and unchecks, with a text beside it. A click tells
-- its node changed(checked).
local onlr = require("onlr")
local widget = require("suit.widget")

---@class suit.checkbox : suit.widget
---@field private box {checked: boolean, text: string}?
local Checkbox = {}

Checkbox.description = "Toggleable checkbox with a text label, as large as its text or its node's onlr.shape."

Checkbox.text = onlr.property.string("Checkbox", { translate = true, description = "Label shown beside the checkbox" })
Checkbox.checked = onlr.property.bool(false, { description = "Checked state" })
Checkbox.font = onlr.property.font({ size = 12, description = "Font file and size (uses default font if no file is set)" })
Checkbox.align = onlr.property.choice("left", { choices = { "left", "center", "right" }, description = "Horizontal text alignment" })
Checkbox.valign = onlr.property.choice("middle", { choices = { "top", "middle", "bottom" }, description = "Vertical text alignment" })
widget.declare(Checkbox)

function Checkbox:_ask(core, opt, x, y, w, h)
  self.box = self.box or {}
  self.box.checked, self.box.text = self.checked, self.text
  return core:Checkbox(self.box, opt, x, y, w, h)
end

function Checkbox:_answer(result)
  if result.hit then
    self.checked = self.box.checked
    self.node:send("changed", self.checked)
  end
end

function Checkbox:_draw(...)
  widget.core.theme.Checkbox(...)
end

return Checkbox
