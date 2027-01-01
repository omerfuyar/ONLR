-- The component type suit.input: a field that the keyboard types into, after a click on it. Each change tells its
-- node changed(text), and Enter submitted(text).
local onlr = require("onlr")
local widget = require("suit.widget")

---@class suit.input : suit.widget
---@field private field table? SUIT's own: the text, the cursor and how far the text is moved
local Input = {}

Input.description = "Single-line text input field, 100 pixels wide or as large as its node's onlr.shape."

Input.text = onlr.property.string("", { description = "Input text" })
Input.font = onlr.property.font({ size = 12, description = "Font file and size (uses default font if no file is set)" })
widget.declare(Input)

-- How wide a field is without a shape to say so: a text of any length goes in it, so it does not fit its text.
local WIDTH = 100

function Input:_size(w, h)
  local font = self.font or love.graphics.getFont()
  return w or WIDTH, h or font:getHeight() + 4
end

function Input:_ask(core, opt, x, y, w, h)
  local field = self.field or {}
  self.field = field
  if field.text ~= self.text then
    field.text, field.cursor = self.text, nil
  end
  return core:Input(field, opt, x, y, w or WIDTH, h)
end

function Input:_answer(result)
  if self.field.text ~= self.text then
    self.text = self.field.text
    self.node:send("changed", self.text)
  end
  if result.submitted then
    self.node:send("submitted", self.text)
  end
  if self:hasFocus() then
    widget.typing = self
  elseif widget.typing == self then
    widget.typing = nil
  end
end

-- SUIT draws a field alike in each state. One that the keys chose shows so until it has the keyboard, and then its cursor does.
function Input:_draw(input, opt, ...)
  if widget.chosen == self and not self:hasFocus() then
    opt.color = { normal = widget.core.theme.getColorForState(opt) }
  end
  widget.core.theme.Input(input, opt, ...)
end

--- Gives this input field keyboard focus.
function Input:grabFocus()
  self.field = self.field or { text = self.text }
  self.field.forcefocus = true
end

---Whether the keyboard types into it.
---@return boolean
function Input:hasFocus()
  return widget.core:hasKeyboardFocus(self)
end

return Input
