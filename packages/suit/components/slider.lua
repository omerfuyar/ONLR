-- The component type suit.slider: a bar that the pointer drags, from min to max, as a volume's. A change tells its
-- node changed(value). The arrow keys move it by step while the pointer holds it, or while a suit.focus has it chosen.
local onlr = require("onlr")
local widget = require("suit.widget")

---@class suit.slider : suit.widget
---@field private info {value: number, min: number, max: number, step: number}?
local Slider = {}

Slider.description = "Draggable horizontal or vertical value slider, 100 by 16 pixels or as large as its node's onlr.shape."

Slider.value = onlr.property.number(0.5, { description = "Current slider value" })
Slider.min = onlr.property.number(0, { description = "Minimum slider value" })
Slider.max = onlr.property.number(1, { description = "Maximum slider value" })
Slider.step = onlr.property.number(0.1, { min = 0, description = "Step size when adjusted with arrow keys" })
Slider.direction = onlr.property.choice("horizontal", { choices = { "horizontal", "vertical" }, description = "Slider orientation" })
widget.declare(Slider)

-- How long and how thick a slider is without a shape to say so, as it holds nothing that it could fit.
local LENGTH, THICKNESS = 100, 16

function Slider:_size(w, h)
  local vertical = self.direction == "vertical"
  return w or (vertical and THICKNESS or LENGTH), h or (vertical and LENGTH or THICKNESS)
end

function Slider:_ask(core, opt, x, y, w, h)
  if self.max <= self.min then
    error(("suit.slider on %s: max is not more than min"):format(self.node.name), 0)
  end
  self.info = self.info or {}
  local info = self.info
  info.value = math.max(self.min, math.min(self.max, self.value))
  info.min, info.max, info.step = self.min, self.max, self.step
  opt.vertical = self.direction == "vertical"
  return core:Slider(info, opt, x, y, w or opt.vertical and THICKNESS or LENGTH, h or opt.vertical and LENGTH or THICKNESS)
end

function Slider:_answer(result)
  if result.changed then
    self.value = self.info.value
    self.node:send("changed", self.value)
  end
end

-- An arrow key along it moves it by a step, for suit.focus. While the pointer holds it, SUIT takes the keys.
function Slider:_move(direction)
  local vertical = self.direction == "vertical"
  local more, less = vertical and "up" or "right", vertical and "down" or "left"
  if direction ~= more and direction ~= less then
    return false
  end
  local value = math.max(self.min, math.min(self.max, self.value + (direction == more and self.step or -self.step)))
  if value ~= self.value then
    self.value = value
    self.node:send("changed", value)
  end
  return true
end

-- A drag along it is its own, in a suit.layout that scrolls too.
function Slider:_drags(axis)
  return (self.direction == "vertical") == (axis == "y")
end

function Slider:_draw(...)
  widget.core.theme.Slider(...)
end

return Slider
