-- The component type suit.theme: colours of SUIT's widgets on its node and every node under it, in place of the game's
-- theme. The nearest theme above a widget, its own node's first, is the widget's (DESIGN 11.13). So a red Quit button has a
-- theme on its node, and a whole menu shares one on its parent.
local onlr = require("onlr")

---Widget colors applied to SUIT widgets under this node.
---@class suit.theme : onlr.Component
---@field normal suit.Colors
---@field hovered suit.Colors
---@field active suit.Colors
---@field cornerRadius number
---@field private colors table? the colours as SUIT takes them, kept so a frame makes no table
local Theme = {}

Theme.description = "Widget colors applied to SUIT widgets under this node."

-- A state's colours, with SUIT's own theme's as defaults.
local function state(bg, fg, options)
  return onlr.property.group({
    bg = onlr.property.color(bg, { description = "Background color" }),
    fg = onlr.property.color(fg, { description = "Text or mark color" }),
  }, options)
end

Theme.normal = state({ 0.25, 0.25, 0.25, 1 }, { 0.73, 0.73, 0.73, 1 }, { description = "Default state (bg = background, fg = text or mark)" })
Theme.hovered = state({ 0.19, 0.6, 0.73, 1 }, { 1, 1, 1, 1 }, { description = "Colors while hovered" })
Theme.active = state({ 1, 0.6, 0, 1 }, { 1, 1, 1, 1 }, { description = "Colors while pressed" })
Theme.cornerRadius = onlr.property.number(4, { min = 0, description = "Corner radius in pixels" })

-- Not called by scripts: the widgets under it call it. The colours as SUIT's option color takes them.
---@return {normal: table, hovered: table, active: table}
function Theme:_colors()
  local c = self.colors or {}
  c.normal, c.hovered, c.active = self.normal, self.hovered, self.active
  self.colors = c
  return c
end

-- In the node view it draws nothing: the widgets under it show its colours.

return Theme
