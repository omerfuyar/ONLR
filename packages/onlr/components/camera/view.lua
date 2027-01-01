-- The component type onlr.camera.view: a view (DESIGN 10).
-- It draws its node and all under it as a group, moved, turned and zoomed so that the middle of its screen,
-- the window by default, shows its point. What is outside its node, such as a score, it does not move.
local onlr = require("onlr")
local life = require("onlr.library.life")
local marks = require("onlr.library.marks")

---2D camera that transforms its node and children into view.
---@class onlr.camera.view : onlr.Component
---@field shakeX number? added to its point when it draws, and to nothing else: onlr.camera.shake sets it
---@field shakeY number?
---@field shakeRot number? added to its angle when it draws
local Camera = {}

Camera.description = "2D camera that transforms its node and children into view."

---Camera focus position
Camera.posX = onlr.property.number(0, { description = "Horizontal world point shown at the middle of the screen" })
Camera.posY = onlr.property.number(0, { description = "Vertical world point shown at the middle of the screen" })
Camera.rot = onlr.property.number(0, { angle = true, description = "Camera rotation angle" })
Camera.zoom = onlr.property.number(1, { min = 0.01, description = "Zoom level (2 = twice as large)" })
---Viewport width and height (0 uses the game screen size)
Camera.width = onlr.property.number(0, { min = 0, description = "Viewport width in pixels (0 uses the game screen size)" })
Camera.height = onlr.property.number(0, { min = 0, description = "Viewport height in pixels (0 uses the game screen size)" })

-- Its zoom, no smaller than the property's least, which a script may set past: a zoom of 0 or less shows nothing that a screen can draw.
local function zoomOf(self)
  return math.max(self.zoom, 0.01)
end

-- The size of the camera's screen.
local function screen(self)
  local w, h = self.width, self.height
  if w <= 0 or h <= 0 then
    local sw, sh = onlr.getScreenSize()
    w, h = w <= 0 and sw or w, h <= 0 and sh or h
  end
  return w, h
end

-- The point at the middle of its screen: its own, and in the node view, where nothing moves it, the one that a game starts it at, as
-- its node's follow goes to its target and the limits keep it in when they are turned on (DESIGN 10). What draws by the camera, such as
-- onlr.parallax, asks it too.
---@return number x, number y
function Camera:_point()
  local x, y = self.posX, self.posY
  if life.mode ~= "preview" then
    return x, y
  end
  local own = self.node.components.onlr.camera
  if own.follow and own.follow:isEnabled() then
    local toX, toY = own.follow:_aim()
    x, y = toX or x, toY or y
  end
  if own.limits and own.limits:isEnabled() then
    x, y = own.limits:_keep(x, y)
  end
  return x, y
end

-- The size of what the camera shows, in its node's space: its screen's, by its zoom.
---@return number width, number height
function Camera:_shown()
  local w, h = screen(self)
  local zoom = zoomOf(self)
  return w / zoom, h / zoom
end

---The size of the camera's screen in pixels. Divided by zoom, it is the size of what it shows.
---@return number width, number height
function Camera:getSize()
  return screen(self)
end

---Turns a point of the camera's screen into the point of the world that it shows there, so a click finds its place:
---camera:toWorld(love.mouse.getPosition()).
---@param x number
---@param y number
---@return number x, number y
function Camera:toWorld(x, y)
  local w, h = screen(self)
  local zoom = zoomOf(self)
  local dx, dy = (x - w / 2) / zoom, (y - h / 2) / zoom
  local cos, sin = math.cos(self.rot), math.sin(self.rot)
  return self.node:toWorld(self.posX + cos * dx - sin * dy, self.posY + sin * dx + cos * dy)
end

---Turns a point of the world into the point of the camera's screen where it shows.
---@param x number
---@param y number
---@return number x, number y
function Camera:toScreen(x, y)
  local w, h = screen(self)
  local lx, ly = self.node:toLocal(x, y)
  local dx, dy = lx - self.posX, ly - self.posY
  local cos, sin = math.cos(self.rot), math.sin(self.rot)
  local zoom = zoomOf(self)
  return w / 2 + (cos * dx + sin * dy) * zoom, h / 2 + (-sin * dx + cos * dy) * zoom
end

local view

-- The engine calls it in place of drawing the group, and gives it draw, which draws the group.
-- The nodes draw at their places in the world, so the view first takes the camera's node's place off.
-- A shake moves only the drawing: toWorld and toScreen, and the camera's own point, stay still.
-- In the node view it is not called, so the camera does not move the view, but for the picture of the game's screen (DESIGN 13.3).
-- A camera whose node has a scale of 0, or one above it, shows nothing, as its group is drawn at no size.
---@param draw fun()
function Camera:drawTree(draw)
  local w, h = screen(self)
  local a, b, c, d, tx, ty = self.node:_world()
  local det = a * d - b * c
  if math.abs(det) <= 1e-12 * (a * a + b * b + c * c + d * d) then
    return
  end
  view = view or love.math.newTransform()
  view:setMatrix(d / det, -c / det, 0, (c * ty - d * tx) / det, -b / det, a / det, 0, (b * tx - a * ty) / det, 0, 0, 1, 0, 0, 0, 0, 1)
  love.graphics.push()
  love.graphics.translate(w / 2, h / 2)
  love.graphics.rotate(-(self.rot + (self.shakeRot or 0)))
  love.graphics.scale(zoomOf(self))
  local x, y = self:_point()
  love.graphics.translate(-(x + (self.shakeX or 0)), -(y + (self.shakeY or 0)))
  love.graphics.applyTransform(view)
  draw()
  love.graphics.pop()
end

-- The rectangle around what the camera shows, in its node's space.
function Camera:bounds()
  local w, h = self:_shown()
  local cos, sin = math.abs(math.cos(self.rot)), math.abs(math.sin(self.rot))
  local bw, bh = w * cos + h * sin, w * sin + h * cos
  local x, y = self:_point()
  return x - bw / 2, y - bh / 2, bw, bh
end

-- In the node view, the frame of what it shows, named while its node is chosen.
-- It is blue and 3 pixels wide, so it is told from the window's frame, which the node view draws grey and thin; the two are often the
-- same rectangle.
function Camera:drawMarks(chosen)
  local w, h = self:_shown()
  local cos, sin = math.cos(self.rot), math.sin(self.rot)
  local x, y = self:_point()
  local worldX, worldY = self.node:toWorld(x - cos * w / 2 + sin * h / 2, y - sin * w / 2 - cos * h / 2)
  love.graphics.translate(x, y)
  love.graphics.rotate(self.rot)
  love.graphics.setColor(0.38, 0.69, 0.94, chosen and 1 or 0.7)
  marks.frame(-w / 2, -h / 2, w, h, 3, chosen and "Camera" or nil, worldX, worldY)
end

return Camera
