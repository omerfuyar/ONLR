-- The component type suit.theme: colours and pictures of SUIT's widgets on its node and every node under it, in place of the
-- game's theme. The nearest theme above a widget, its own node's first, is the widget's (DESIGN 11.13). So a red Quit button
-- has a theme on its node, and a whole menu shares one on its parent.
local onlr = require("onlr")

---Widget colors and pictures applied to SUIT widgets under this node.
---@class suit.theme : onlr.Component
---@field normal suit.Look
---@field hovered suit.Look
---@field active suit.Look
---@field edge number
---@field cornerRadius number
---@field private colors {normal: suit.Colors, hovered: suit.Colors, active: suit.Colors}? the looks as SUIT takes them, kept so a frame makes no table
local Theme = {}

-- The states, each of which has the picture of the one before when it has none.
local STATES = { "normal", "hovered", "active" }

---How the widgets look in one state.
---@class suit.Look
---@field bg number[]
---@field fg number[]
---@field image love.Image?

Theme.description = "Colors and pictures of the SUIT widgets under this node."

-- A state's look, with SUIT's own theme's colours as defaults.
local function state(bg, fg, options)
  return onlr.property.group({
    bg = onlr.property.color(bg, { description = "Background color" }),
    fg = onlr.property.color(fg, { description = "Text or mark color" }),
    image = onlr.property.image({ description = "Picture behind the widget, in place of the background color" }),
  }, options)
end

Theme.normal = state({ 0.25, 0.25, 0.25, 1 }, { 0.73, 0.73, 0.73, 1 }, { description = "Default state (bg = background, fg = text or mark)" })
Theme.hovered = state({ 0.19, 0.6, 0.73, 1 }, { 1, 1, 1, 1 }, { description = "Look while hovered. Without a picture it keeps the normal one" })
Theme.active = state({ 1, 0.6, 0, 1 }, { 1, 1, 1, 1 }, { description = "Look while pressed. Without a picture it keeps the hovered one" })
Theme.edge = onlr.property.number(0, { min = 0, description = "How many pixels at a picture's sides keep their size, while its middle grows with the widget. 0 stretches the whole picture" })
Theme.cornerRadius = onlr.property.number(4, { min = 0, description = "Corner radius in pixels, where there is no picture" })

-- Not called by scripts: the widgets under it call it. The looks as SUIT's option color takes them.
---@return {normal: suit.Colors, hovered: suit.Colors, active: suit.Colors}
function Theme:_colors()
  local c = self.colors or { normal = {}, hovered = {}, active = {} }
  self.colors = c
  local image
  for _, state in ipairs(STATES) do
    local own, look = self[state], c[state]
    image = own.image or image
    look.bg, look.fg, look.image, look.edge = own.bg, own.fg, image, self.edge
  end
  return c
end

-- In the node view it draws nothing: the widgets under it show its colours.

return Theme
