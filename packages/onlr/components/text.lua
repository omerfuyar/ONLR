-- The component type onlr.text: a text in a font, with marks (DESIGN 10, 10.1).
local onlr = require("onlr")

---A text in a font. Marks in square brackets colour and move parts of it, such as [wave]sing[/wave], and onlr.typing
---types it letter by letter.
---@class onlr.text : onlr.Component
---@field shown integer? how many letters show, from the first: all when nil. onlr.typing sets it; it is not a property.
local Text = {}

---Marks: [color=#ff4040]...[/color], [shake]...[/shake], [wave]...[/wave], [rainbow]...[/rainbow], [fade]...[/fade], and for
---onlr.typing [pause=0.5], [wait], [speed=2]...[/speed] and [voice=sounds/x.wav]...[/voice]. [[ is a plain [.
Text.text = onlr.property.string("", { translate = true })
---Without a file, LÖVE's default font at this size.
Text.font = onlr.property.font()
Text.color = onlr.property.color({ 1, 1, 1, 1 })
---As the limit and align of love.graphics.printf. A width of 0 wraps nothing.
Text.width = onlr.property.number(0, { min = 0, description = "Where lines wrap" })
Text.align = onlr.property.choice("left", { choices = { "left", "center", "right", "justify" }, when = { width = { min = 0.001 } } })

---The text parsed, with its marks (onlr.richtext): made again when the text changes.
---@return onlr.RichText
function Text:rich()
  if self.parsed == nil or self.parsed.source ~= self.text then
    self.parsed = onlr.richtext.parse(self.text)
    self.appeared, self.counted = nil, 0
  end
  return self.parsed
end

function Text:update(dt)
  self.time = (self.time or 0) + dt
end

-- In the node view, a chosen text's effects move (6.5).
Text.updateEditor = Text.update

-- Draws the text from the node's place, at the size that the drawing shows it (onlr.font), and sets the colour and the
-- font back. Notes the time at which each letter is first shown, for [fade].
function Text:draw()
  local rich = self:rich()
  local time = self.time or 0
  local shown = self.shown or rich.count
  if rich.fade > 0 and shown > self.counted then
    self.appeared = self.appeared or {}
    for k = self.counted + 1, shown do
      self.appeared[k] = time
    end
    self.counted = shown
  end
  local r, g, b, a = love.graphics.getColor()
  local font = love.graphics.getFont()
  love.graphics.push()
  local sharp, scale = onlr.font.apply(self.font)
  love.graphics.setColor(self.color)
  rich:draw(sharp, self.width > 0 and self.width / scale or nil, self.align, scale, time, self.shown, self.appeared)
  love.graphics.pop()
  love.graphics.setFont(font)
  love.graphics.setColor(r, g, b, a)
end

Text.drawEditor = Text.draw

-- The rectangle of the text's lines, without its marks.
function Text:bounds()
  local font = self.font
  local plain = self:rich().plain
  if self.width > 0 then
    local _, lines = font:getWrap(plain, self.width)
    return 0, 0, self.width, math.max(1, #lines) * font:getHeight() * font:getLineHeight()
  end
  local _, breaks = plain:gsub("\n", "\n")
  return 0, 0, font:getWidth(plain), (breaks + 1) * font:getHeight() * font:getLineHeight()
end

return Text
