-- A phone around the game on a computer (DESIGN 14.3): what it hides of its screen (phones.lua), drawn over the game's window while the editor
-- plays it at a phone's size, and over each such picture of the Screens panel (DESIGN 12.3).

local part = ...
local phones = part("phones")

local phone = {}

-- Takes what is drawn through it out of the picture under it, with its smooth edges.
local CUT = [[
vec4 effect(vec4 color, Image image, vec2 at, vec2 pixel) {
  return vec4(1.0 - color.a);
}
]]
local cut ---@type love.Shader?

-- what the last draws drew, by the phone, so a frame of the game makes no table
local kept = setmetatable({}, { __mode = "k" }) ---@type table<onlr.Phone, { width: number, height: number, parts: onlr.PhonePart[] }>

local function partsOf(of, width, height)
  local last = kept[of]
  if not last or last.width ~= width or last.height ~= height then
    last = { width = width, height = height, parts = phones.parts(of, width, height) }
    kept[of] = last
  end
  return last.parts
end

---Draws what a phone hides, from the drawing's origin, where the top left of its screen is. What is past the screen's edges is drawn too,
---which the caller's scissor or its window leaves out.
---@param of onlr.Phone
---@param width number the screen's
---@param height number
---@param apart boolean? take the round corners out of the picture in place of drawing them black, so a dark game's picture has the phone's shape too
function phone.draw(of, width, height, apart)
  local g = love.graphics
  g.setLineStyle("smooth")
  g.setLineJoin("miter")
  -- a frame around the screen whose inner edge is the screen's, with its round corners: so wide that it covers the corners' tips
  local wide = of.radius / 2
  g.setColor(0, 0, 0)
  g.setLineWidth(wide)
  if apart then
    cut = cut or g.newShader(CUT)
    g.setShader(cut)
    g.setBlendMode("multiply", "premultiplied")
  end
  g.rectangle("line", -wide / 2, -wide / 2, width + wide, height + wide, of.radius + wide / 2, of.radius + wide / 2, 64)
  if apart then
    g.setShader()
    g.setBlendMode("alpha")
  end
  for _, p in ipairs(partsOf(of, width, height)) do
    if p.bar then
      -- seen on a light game and on a dark one
      g.setColor(0.55, 0.55, 0.55, 0.85)
    else
      g.setColor(0, 0, 0)
    end
    g.rectangle("fill", p.x, p.y, p.width, p.height, p.radius, p.radius, 32)
  end
end

---Gives the game what LÖVE tells it on a phone, in place of the computer's whole window, while its window is a phone's screen: the part of it
---that nothing hides. Only the game that the editor plays gets it, as with Touch (touch.lua); an exported game asks LÖVE itself.
function phone.stand()
  local own = love.window.getSafeArea
  love.window.getSafeArea = function()
    local width, height = love.graphics.getDimensions()
    local of = phones.of(width, height)
    if not of then
      return own()
    end
    local left, top, right, bottom = phones.insets(of, width, height)
    return left, top, width - left - right, height - top - bottom
  end
end

return phone
