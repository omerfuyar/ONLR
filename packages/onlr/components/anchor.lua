-- The component type onlr.anchor: keeps its node at a side of what it is in, whatever the size of that is, such as a score at the
-- screen's right on every screen (DESIGN 10). The node's position counts from that side: the node's place in the world asks the anchor
-- where that is (library/node.lua), so the drawing, a click and a script's toWorld agree, and a tween of the position starts there too.
---@diagnostic disable: invisible -- it reads the fields of the nodes that a script does not see, as the engine does
local onlr = require("onlr")
local life = require("onlr.library.life")

---Keeps its node at a side of the screen, or of the box that it is in.
---@class onlr.anchor : onlr.Component
---@field private _dx number? what the last look gave: how far the side is from where the node's position counts without an anchor
---@field private _dy number?
---@field private _area number[]? and what the position counts from, and the node's own box, both in its parent's space: x, y, width and height
---@field private _box number[]?
---@field private _looking boolean? it looks now, so a node that asks for a place that depends on its own gets the last one
---@field private _own table<string, number> the shape's own width and height, while it is stretched
---@field private _set table<string, number> the width and the height that the stretch set
local Anchor = {}

Anchor.description = "Keeps its node at a side of the screen, or of the box that it is in, on every screen. Position counts from there."

Anchor.needs = {
  { "onlr.shape", when = { align = "stretch" } },
  { "onlr.shape", when = { valign = "stretch" } },
}

Anchor.align = onlr.property.choice("left", {
  choices = { "left", "center", "right", "stretch" },
  description = "The side that Position X counts from. stretch makes the node's shape as wide as the screen or the box, with Position X as the margin",
})
Anchor.valign = onlr.property.choice("top", {
  choices = { "top", "middle", "bottom", "stretch" },
  description = "The side that Position Y counts from. stretch makes the node's shape as high as the screen or the box, with Position Y as the margin",
})
Anchor.safeArea = onlr.property.bool(true, {
  description = "Stay clear of a phone's notch and rounded corners. Turn it off for a background that covers the whole screen",
})

-- How far along what it is in each side is, and along the node's own box, whose side is put there.
local ALONG = { left = 0, top = 0, stretch = 0, center = 0.5, middle = 0.5, right = 1, bottom = 1 }

-- A component's bounds. In the node view one that fails marks its node by itself (DESIGN 6.5), and is passed over here.
---@param c table
---@return number? x, number? y, number? width, number? height
local function boundsOf(c)
  if life.mode == "preview" then
    local ok, x, y, w, h = pcall(c.bounds, c)
    if not ok then
      return nil
    end
    return x, y, w, h
  end
  return c:bounds()
end

-- The rectangle that a node takes in its own space, or nothing for one without a size: its onlr.shape, as a node's outline is that one's
-- (DESIGN 10), else the rectangle around all that its components take. A camera's node takes what the camera shows. A node with the screen
-- has none of its own: what is under it counts from the screen.
---@param node onlr.Node
---@return number? x, number? y, number? width, number? height
local function boxOf(node)
  local x1, y1, x2, y2
  local records = node._records
  for i = 1, #records do
    local r = records[i]
    local c, name = r.component --[[@as table]], r.type.name
    if r.enabled and c.bounds and name ~= "onlr.screen" then
      local x, y, w, h = boundsOf(c)
      if x and y and w and h then
        if name == "onlr.camera.view" or name == "onlr.shape" and w > 0 and h > 0 then
          return x, y, w, h
        end
        x1, y1 = math.min(x1 or x, x), math.min(y1 or y, y)
        x2, y2 = math.max(x2 or x + w, x + w), math.max(y2 or y + h, y + h)
      end
    end
  end
  if x1 then
    return x1, y1, x2 - x1, y2 - y1
  end
end

-- The node's onlr.screen, which draws it and all under it at the game's size, or nil.
local function screenOn(node)
  local records = node._records
  for i = 1, #records do
    if records[i].enabled and records[i].type.name == "onlr.screen" then
      return records[i].component --[[@as onlr.screen]]
    end
  end
end

-- What the position counts from, in the node's parent's space: the box of the nearest node above that has a size, the place of one that has
-- an anchor and no size, else the game's screen. The places and the turns of the nodes between are left out, so they move and turn the node
-- as they do any other; their scale counts, so a side of the screen is that side under a node that is twice as large too.
---@param self onlr.anchor
---@return number x, number y, number width, number height
local function areaOf(self)
  local sx, sy = 1, 1
  local screen ---@type onlr.screen?
  local x, y, w, h
  local up = self.node._parent
  while up and not x do
    x, y, w, h = boxOf(up)
    if not x then
      if up._anchor and up._anchor:isEnabled() then
        x, y, w, h = 0, 0, 0, 0
      else
        screen = screen or screenOn(up)
        sx, sy = sx * math.abs(up.sclX), sy * math.abs(up.sclY)
        up = up._parent
      end
    end
  end
  if not x then
    if screen then
      -- the one that it is under, which the node view's preview does not run
      x, y, w, h = 0, 0, screen:getGameSize()
      if self.safeArea then
        x, y, w, h = screen:getSafeArea()
      end
    elseif self.safeArea then
      x, y, w, h = onlr.getSafeArea(self.node)
    else
      x, y, w, h = 0, 0, onlr.getScreenSize(self.node)
    end
  end
  if sx < 1e-9 or sy < 1e-9 then
    -- nothing of it shows
    return 0, 0, 0, 0
  end
  return x / sx, y / sy, w / sx, h / sy
end

-- Gives the shape a width or a height, or its own back for nil. A size that another set since, such as the node view after an edit of the
-- shape, is the shape's own from then on.
---@param self onlr.anchor
---@param shape onlr.shape
---@param side "width"|"height"
---@param size number?
local function stretch(self, shape, side, size)
  self._own, self._set = self._own or {}, self._set or {}
  local own, set = self._own, self._set
  if size then
    if shape[side] ~= set[side] then
      own[side] = shape[side]
    end
    shape[side], set[side] = size, size
  elseif set[side] then
    if shape[side] == set[side] then
      shape[side] = own[side]
    end
    own[side], set[side] = nil, nil
  end
end

-- Not called by scripts: the node's place asks it, each time that it is worked out (library/node.lua). How far the side that the position
-- counts from is, in the node's parent's space, and sets the size of a shape that it stretches. It makes no table after the first, as it runs
-- at each draw.
---@return number dx, number dy
function Anchor:_offset()
  if not self:isEnabled() then
    return 0, 0
  elseif self._looking then
    return self._dx or 0, self._dy or 0
  end
  self._looking = true
  local node = self.node
  local sx, sy = node.sclX, node.sclY
  local x, y, w, h = areaOf(self)
  local shape = node.components.onlr.shape
  if shape then
    local sized = shape.kind == "rectangle" and shape:isEnabled()
    local wide, high = sized and self.align == "stretch" and sx ~= 0, sized and self.valign == "stretch" and sy ~= 0
    stretch(self, shape, "width", wide and math.max(0, w - 2 * node.posX) / math.abs(sx) or nil)
    stretch(self, shape, "height", high and math.max(0, h - 2 * node.posY) / math.abs(sy) or nil)
  end
  local bx, by, bw, bh = boxOf(node)
  bx, by, bw, bh = bx or 0, by or 0, bw or 0, bh or 0
  -- the node's own box in its parent's space, by its scale and not by its angle, so a node that turns stays where it is
  local left, right = math.min(bx * sx, (bx + bw) * sx), math.max(bx * sx, (bx + bw) * sx)
  local top, bottom = math.min(by * sy, (by + bh) * sy), math.max(by * sy, (by + bh) * sy)
  local kx, ky = ALONG[self.align] or 0, ALONG[self.valign] or 0
  self._dx = x + w * kx - (left + (right - left) * kx)
  self._dy = y + h * ky - (top + (bottom - top) * ky)
  self._area, self._box = self._area or {}, self._box or {}
  local area, box = self._area, self._box
  area[1], area[2], area[3], area[4] = x, y, w, h
  box[1], box[2], box[3], box[4] = node.posX + self._dx + left, node.posY + self._dy + top, right - left, bottom - top
  self._looking = false
  return self._dx, self._dy
end

-- Gives the shape back the size that a stretch took.
local function release(self)
  local shape = self.node.components.onlr.shape
  if shape and self._set then
    stretch(self, shape, "width", nil)
    stretch(self, shape, "height", nil)
  end
end

function Anchor:load()
  self.node._anchor = self
end

-- A component that reads the shape before the first draw, such as suit.layout on the same node, finds it stretched.
function Anchor:enable()
  self:_offset()
end

-- So does one that reads it at each frame, in the frame in which the window changes its size.
function Anchor:update()
  -- a look that an error ended, which a script caught, is over
  self._looking = false
  if self.align == "stretch" or self.valign == "stretch" then
    self:_offset()
  end
end

-- Turned off by a script, it leaves the node where its position says. A node that is turned off keeps its place.
function Anchor:disable()
  if not self:isEnabled() then
    release(self)
  end
end

function Anchor:destroy()
  release(self)
  if self.node._anchor == self then
    self.node._anchor = false
  end
end

-- The node view calls no load (DESIGN 6.5).
function Anchor:loadEditor()
  self.node._anchor = self
  if not self:isEnabled() then
    release(self)
  end
end

-- How long a mark's ends are on each side of its line, and how far its number stands from it, in the view's pixels.
local END, GAP = 4, 3

-- A line from a side to the node, with a short line across its start, which is on that side, and how long it is where there is room.
local function distance(x1, y1, x2, y2, pixel)
  local across, down = (y2 ~= y1) and END * pixel or 0, (x2 ~= x1) and END * pixel or 0
  if x1 == x2 and y1 == y2 then
    return
  end
  love.graphics.line(x1, y1, x2, y2)
  love.graphics.line(x1 - across, y1 - down, x1 + across, y1 + down)
  local length = math.abs(x2 - x1) + math.abs(y2 - y1)
  local font = love.graphics.getFont()
  local text = ("%g"):format(math.floor(length * 10 + 0.5) / 10)
  local wide, high = font:getWidth(text) * pixel, font:getHeight() * pixel
  if length > (down > 0 and wide or high) + 2 * GAP * pixel then
    local x = down > 0 and (x1 + x2 - wide) / 2 or x1 + GAP * pixel
    local y = down > 0 and y1 - high - GAP * pixel or (y1 + y2 - high) / 2
    love.graphics.print(text, x, y, 0, pixel)
  end
end

-- While the node is chosen in the node view: from which sides its position counts, and how far it is from them, in the node's parent's space.
function Anchor:drawMarks(chosen)
  local node = self.node
  if not chosen or node.sclX == 0 or node.sclY == 0 then
    return
  end
  local dx, dy = self:_offset()
  local area, box = self._area, self._box
  if not area or not box then
    return
  end
  love.graphics.applyTransform(love.math.newTransform(node.posX + dx, node.posY + dy, node.rot, node.sclX, node.sclY):inverse())
  local x0, y0 = love.graphics.transformPoint(0, 0)
  local x1, y1 = love.graphics.transformPoint(1, 0)
  local scale = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
  if scale <= 0 then
    return
  end
  local pixel = 1 / scale
  love.graphics.setLineWidth(pixel)
  love.graphics.setColor(1, 0.45, 0.7)
  local midX, midY = box[1] + box[3] / 2, box[2] + box[4] / 2
  if self.align == "left" or self.align == "stretch" then
    distance(area[1], midY, box[1], midY, pixel)
  end
  if self.align == "right" or self.align == "stretch" then
    distance(area[1] + area[3], midY, box[1] + box[3], midY, pixel)
  end
  if self.align == "center" then
    distance(area[1] + area[3] / 2, midY, midX, midY, pixel)
  end
  if self.valign == "top" or self.valign == "stretch" then
    distance(midX, area[2], midX, box[2], pixel)
  end
  if self.valign == "bottom" or self.valign == "stretch" then
    distance(midX, area[2] + area[4], midX, box[2] + box[4], pixel)
  end
  if self.valign == "middle" then
    distance(midX, area[2] + area[4] / 2, midX, midY, pixel)
  end
end

return Anchor
