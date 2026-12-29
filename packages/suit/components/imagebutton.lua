-- The component type suit.imagebutton: a button that is an image, with other images while the pointer is over it and
-- while it holds it. A click tells its node clicked().
local onlr = require("onlr")
local widget = require("suit.widget")

---@class suit.imagebutton : suit.widget
local ImageButton = {}

ImageButton.description = "Clickable button using images for normal, hovered, and pressed states, as large as its image or its node's onlr.shape."

ImageButton.image = onlr.property.image({ description = "Button image" })
ImageButton.hovered = onlr.property.image({ description = "Image shown while hovered; falls back to image" })
ImageButton.active = onlr.property.image({ description = "Image shown while pressed; falls back to hovered" })
ImageButton.color = onlr.property.color({ 1, 1, 1, 1 }, { description = "Image tint color" })
widget.declare(ImageButton)

function ImageButton:_size(w, h)
  if not self.image then
    return nil
  end
  local iw, ih = self.image:getDimensions()
  return w or iw, h or ih
end

-- SUIT's image button is as large as its image. So where the shape says another size, SUIT is asked in the image's own space, where the
-- pointer goes with it, and the image is drawn as large as the shape.
function ImageButton:_ask(core, opt, x, y, w, h)
  if not self.image then
    return {}
  end
  opt.hovered, opt.active = self.hovered, self.active
  local width, height = self.image:getDimensions()
  local px, py = core:getMousePosition()
  core:updateMouse((px - x) * width / (w or width), (py - y) * height / (h or height))
  return core:ImageButton(self.image, opt, 0, 0)
end

function ImageButton:_answer(result)
  if result.hit then
    self.node:send("clicked")
  end
end

-- SUIT gives the image of its state, which each fill the shape.
function ImageButton:_draw(image)
  local x, y, w, h = self:_rectangle(image)
  love.graphics.setColor(self.color)
  love.graphics.draw(image, x, y, 0, w / image:getWidth(), h / image:getHeight())
end

function ImageButton:_rectangle(image)
  local x, y, w, h = widget.fromShape(self)
  return x, y, w or image:getWidth(), h or image:getHeight()
end

return ImageButton
