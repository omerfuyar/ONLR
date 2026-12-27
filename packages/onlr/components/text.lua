-- The component type onlr.text: a text in a font, with marks (DESIGN 10, 10.1).
local onlr = require("onlr")

---Renders text with optional rich-text tags, such as [color=#ff4040], [wave] and [shake].
---@class onlr.text : onlr.Component
---@field shown integer? how many letters show, from the first: all when nil. onlr.typing sets it; it is not a property.
local Text = {}

Text.description = "Renders text with optional rich-text tags (such as [color=#ff4040], [wave], [shake])."

---Text content with optional rich-text markup
Text.text = onlr.property.string("Text", { translate = true, multiline = true, description = "Text content with optional rich-text markup" })
---Font file and size (uses default font if no file is set)
Text.font = onlr.property.font({ description = "Font file and size (uses default font if no file is set)" })
Text.color = onlr.property.color({ 1, 1, 1, 1 }, { description = "Default text color" })
---Text alignment within the wrap width
Text.width = onlr.property.number(0, { min = 0, handles = "width", description = "Maximum line width in pixels before wrapping (0 disables wrapping)" })
Text.align = onlr.property.choice("left", { choices = { "left", "center", "right", "justify" }, when = { width = { min = 0.001 } }, description = "Text alignment within the wrap width" })

---The text parsed, with its marks (onlr.richtext): made again when the text changes.
---@return onlr.RichText
function Text:rich()
  if self.parsed == nil or self.parsed.source ~= self.text or self.parsedVersion ~= onlr.richtext.version then
    self.parsed = onlr.richtext.parse(self.text)
    self.parsedVersion = onlr.richtext.version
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
-- font back. Notes the time at which each letter is first shown, for [fade] and the game's own effects.
local function draw(self, ages)
  local rich = self:rich()
  local time = self.time or 0
  local shown = self.shown or rich.count
  if ages and rich.ages and shown > self.counted then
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

function Text:draw()
  draw(self, true)
end

-- In the node view, a text that was not chosen yet stands still with every letter whole, as one shown long ago (DESIGN 10.1).
function Text:drawEditor()
  draw(self, self.time ~= nil)
end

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
