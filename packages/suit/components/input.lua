-- The component type suit.input: a field that the keyboard types into, after a click on it. Each change tells its
-- node changed(text), and Enter submitted(text).
local onlr = require("onlr")
local widget = require("suit.widget")

---@class suit.input : suit.widget
---@field private field table? SUIT's own: the text, the cursor and how far the text is moved
local Input = {}

Input.description = "Single-line text input field."

Input.text = onlr.property.string("", { description = "Input text" })
Input.font = onlr.property.font({ size = 12, description = "Font file and size (uses default font if no file is set)" })
Input.width = onlr.property.number(100, { min = 1, handles = "width", description = "Field width in pixels" })
Input.height = onlr.property.number(0, { min = 0, handles = "height", description = "Field height in pixels (0 fits the font)" })
widget.declare(Input, false)

function Input:_ask(core, opt)
  local field = self.field or {}
  self.field = field
  if field.text ~= self.text then
    field.text, field.cursor = self.text, nil
  end
  return core:Input(field, opt, 0, 0, self.width, widget.size(self.height))
end

function Input:_answer(result)
  if self.field.text ~= self.text then
    self.text = self.field.text
    self.node:send("changed", self.text)
  end
  if result.submitted then
    self.node:send("submitted", self.text)
  end
end

function Input:_draw(...)
  widget.core.theme.Input(...)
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
