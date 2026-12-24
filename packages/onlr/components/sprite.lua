-- The component type onlr.sprite: an image, or a part of one. Written as a script is.
local onlr = require("onlr")

---Draws an image or sprite sheet region.
---@class onlr.sprite : onlr.Component
local Sprite = {}

Sprite.description = "Draws an image or sprite sheet region."

Sprite.image = onlr.property.image({ description = "Image file to draw" })
---Sub-rectangle of the image to draw (width/height 0 draws the full image)
Sprite.quad = onlr.property.group({
  x = onlr.property.number(0, { description = "Left edge of the region in pixels" }),
  y = onlr.property.number(0, { description = "Top edge of the region in pixels" }),
  width = onlr.property.number(0, { min = 0, description = "Region width in pixels (0 uses the full image)" }),
  height = onlr.property.number(0, { min = 0, description = "Region height in pixels (0 uses the full image)" }),
}, { description = "Sub-rectangle of the image to draw (width/height 0 draws the full image)" })
Sprite.origin = onlr.property.vector(0, 0, { description = "Pivot point of the sprite in image pixels" })
Sprite.color = onlr.property.color({ 1, 1, 1, 1 }, { description = "Tint color applied to the image" })

-- The LÖVE quad of each sprite that draws a part, kept outside the component, whose fields are its properties.
local quads = setmetatable({}, { __mode = "k" })

-- Draws the image at the node, as love.graphics.draw, and sets the colour back.
function Sprite:draw()
  local image = self.image
  if not image then
    return
  end
  local r, g, b, a = love.graphics.getColor()
  love.graphics.setColor(self.color)
  local q = self.quad
  if q.width > 0 and q.height > 0 then
    local quad = quads[self]
    local w, h = image:getDimensions()
    if quad then
      quad:setViewport(q.x, q.y, q.width, q.height, w, h)
    else
      quad = love.graphics.newQuad(q.x, q.y, q.width, q.height, w, h)
      quads[self] = quad
    end
    love.graphics.draw(image, quad, -self.origin.x, -self.origin.y)
  else
    love.graphics.draw(image, -self.origin.x, -self.origin.y)
  end
  love.graphics.setColor(r, g, b, a)
end

-- It looks the same in the node view as in the game.
Sprite.drawEditor = Sprite.draw

-- The image's rectangle, or the quad's, from the origin.
function Sprite:bounds()
  local image = self.image
  if not image then
    return
  end
  local w, h = image:getDimensions()
  local q = self.quad
  if q.width > 0 and q.height > 0 then
    w, h = q.width, q.height
  end
  return -self.origin.x, -self.origin.y, w, h
end

return Sprite
