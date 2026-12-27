-- The component type suit.slider: a bar that the pointer drags, from min to max, as a volume's. A change tells its
-- node changed(value). While the pointer holds it, the arrow keys move it by step.
local onlr = require("onlr")
local widget = require("suit.widget")

---@class suit.slider : suit.widget
---@field private info {value: number, min: number, max: number, step: number}?
local Slider = {}

Slider.description = "Draggable horizontal or vertical value slider."

Slider.value = onlr.property.number(0.5, { description = "Current slider value" })
Slider.min = onlr.property.number(0, { description = "Minimum slider value" })
Slider.max = onlr.property.number(1, { description = "Maximum slider value" })
Slider.step = onlr.property.number(0.1, { min = 0, description = "Step size when adjusted with arrow keys" })
Slider.direction = onlr.property.choice("horizontal", { choices = { "horizontal", "vertical" }, description = "Slider orientation" })
Slider.width = onlr.property.number(100, { min = 1, handles = "width", description = "Slider width in pixels" })
Slider.height = onlr.property.number(16, { min = 1, handles = "height", description = "Slider height in pixels" })
widget.declare(Slider, false)

function Slider:_ask(core, opt)
  if self.max <= self.min then
    error(("suit.slider on %s: max is not more than min"):format(self.node.name), 0)
  end
  self.info = self.info or {}
  local info = self.info
  info.value = math.max(self.min, math.min(self.max, self.value))
  info.min, info.max, info.step = self.min, self.max, self.step
  opt.vertical = self.direction == "vertical"
  return core:Slider(info, opt, 0, 0, self.width, self.height)
end

function Slider:_answer(result)
  if result.changed then
    self.value = self.info.value
    self.node:send("changed", self.value)
  end
end

function Slider:_draw(...)
  widget.core.theme.Slider(...)
end

return Slider
