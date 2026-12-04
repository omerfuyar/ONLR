-- The component type suit.theme: colours of SUIT's widgets on its node and every node under it, in place of the game's
-- theme. The nearest theme above a widget, its own node's first, is the widget's (DESIGN 11.13). So a red Quit button has a
-- theme on its node, and a whole menu shares one on its parent.
local onlr = require("onlr")

---Colours of SUIT's widgets on its node and every node under it, in place of the game's theme.
---@class suit.theme : onlr.Component
---@field normal suit.Colors
---@field hovered suit.Colors
---@field active suit.Colors
---@field cornerRadius number
---@field private colors table? the colours as SUIT takes them, kept so a frame makes no table
local Theme = {}

-- A state's colours, with SUIT's own theme's as defaults.
local function state(bg, fg, options)
  return onlr.property.group({ bg = onlr.property.color(bg), fg = onlr.property.color(fg) }, options)
end

Theme.normal = state({ 0.25, 0.25, 0.25, 1 }, { 0.73, 0.73, 0.73, 1 }, { description = "bg is the box's colour, and fg the text's or the mark's" })
Theme.hovered = state({ 0.19, 0.6, 0.73, 1 }, { 1, 1, 1, 1 }, { description = "Under the pointer" })
Theme.active = state({ 1, 0.6, 0, 1 }, { 1, 1, 1, 1 }, { description = "While the pointer holds it" })
Theme.cornerRadius = onlr.property.number(4, { min = 0, description = "How round the boxes' corners are, in pixels" })

-- Not called by scripts: the widgets under it call it. The colours as SUIT's option color takes them.
---@return {normal: suit.Colors, hovered: suit.Colors, active: suit.Colors}
function Theme:_colors()
  local c = self.colors or {}
  c.normal, c.hovered, c.active = self.normal, self.hovered, self.active
  self.colors = c
  return c
end

-- In the node view it draws nothing: the widgets under it show its colours.

return Theme
