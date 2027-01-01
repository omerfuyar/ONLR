-- What a suit.layout does with what does not fit into it, when it has Fit or Scroll (DESIGN 11.13): it cuts it at its edge, shows a bar at its
-- side, and moves it by the wheel, by a drag of the mouse or of a finger, and to the button that the keys chose.
local suit = require("suit")
local widget = require("suit.widget")

local scroll = {}

-- How far a step of the wheel goes, in pixels; how far a press moves until it is a drag, in the window's pixels, as a finger trembles; and how
-- wide the bar is, how far it stands from the edge, how wide the strip is that takes a press for it, and how short it gets.
local STEP, MOVES = 48, 8
local BAR, EDGE, GRAB, SHORTEST = 4, 2, 10, 16
-- How fast it comes to where the wheel or the keys send it, in parts of the way a second, and how fast a list that is let go in a drag slows.
local GOES, SLOWS = 18, 4

-- The layout drawn last of those that scroll under the pointer: in the frame before, and in this one so far.
---@type suit.layout?
local under
---@type suit.layout?
local drawnUnder
-- The frame is over, so the next update begins one.
local ended = true
-- Whether the mouse's button was down in the frame before, at first as if it was, so a menu that opens under it takes no press.
local wasDown = true

-- The press that may become a drag, or is one.
---@class suit.Press
---@field from suit.layout the one under it
---@field x number where it began, in the window's pixels
---@field y number
---@field widget suit.widget? the widget under it, and its value then, which a slider gives up for a drag of the list
---@field value any
---@field moves suit.layout? the one that it drags
---@field bar number? the pixels that the contents go for each of the bar's, while it drags the bar
---@field at number where the pointer was along it, in its space, a frame ago
---@field speed number how fast it goes, in pixels a second

---@type suit.Press?
local press

-- A layout's rectangle in its node's space: its left, top, width and height, as it was last arranged.
local NOWHERE = { 0, 0, 0, 0 }
---@param self suit.layout
---@return number[]
local function boxOf(self)
  return self._bounds or NOWHERE
end

---@param value number
---@param least number
---@param most number
local function clamp(value, least, most)
  return math.max(least, math.min(most, value))
end

-- The pointer in a layout's own space, by the last drawing.
---@param self suit.layout
---@return number? x, number? y
local function pointerOf(self)
  local x, y = widget.pointerIn(self)
  if x and y then
    return self.node:toLocal(x, y)
  end
end

-- Whether a node is another or under it.
local function isIn(node, above)
  while node do
    if node == above then
      return true
    end
    node = node:getParent()
  end
  return false
end

-- Whether something else shows over a layout under the pointer, such as a button of a window in front of it.
---@param self suit.layout
---@return boolean
local function isCovered(self)
  local w = widget.under()
  return w ~= nil and w ~= self._beneath and not w.node:isDestroyed() and not isIn(w.node, self.node)
end

-- The layout that a move along an axis scrolls: the innermost of one and those around it that has more that way.
---@param from suit.layout
---@param axis "x"|"y"
---@param by number? less than 0 for back, more for on; nil for either
---@return suit.layout?
local function moverOf(from, axis, by)
  local node = from.node ---@type onlr.Node?
  while node do
    local l = widget.layoutOn(node)
    if l and (l._most or 0) > 0 and (l.direction == "row") == (axis == "x") then
      local goal = l._goal or 0
      if not by or by < 0 and goal > 0 or by > 0 and goal < l._most then
        return l
      end
    end
    node = node:getParent()
  end
end

-- The bar's place in the layout's space: its left, top, width and height, and how many pixels of the contents go for one of its own.
---@param self suit.layout
---@return number x, number y, number width, number height, number each
local function barOf(self)
  local b, isRow = boxOf(self), self.direction == "row"
  local long = (isRow and b[3] or b[4]) - 2 * EDGE
  local most = self._most
  local size = clamp(long * long / (long + most), math.min(SHORTEST, long), long)
  local room = long - size
  local along = EDGE + (most > 0 and room * self._at / most or 0)
  local each = room > 0 and most / room or 0
  if isRow then
    return b[1] + along, b[2] + b[4] - EDGE - BAR, size, BAR, each
  end
  return b[1] + b[3] - EDGE - BAR, b[2] + along, BAR, size, each
end

-- Where the pointer is along a layout, in its space, and whether it is on the strip at the side with the bar.
---@param self suit.layout
---@return number? along, boolean onBar
local function alongOf(self)
  local x, y = pointerOf(self)
  if not x or not y then
    return nil, false
  end
  local b, isRow = boxOf(self), self.direction == "row"
  local across = isRow and b[2] + b[4] - y or b[1] + b[3] - x
  return isRow and x or y, across >= 0 and across <= GRAB
end

-- A press takes a layout: nothing in it has the pointer from then on, and a slider that the press moved goes back.
---@param p suit.Press
---@param self suit.layout
---@param along number
local function take(p, self, along)
  p.moves, p.at, p.speed = self, along, 0
  widget.scrolling = true
  widget.core:setActive(self)
  local w = p.widget
  if w and w.value ~= p.value and type(p.value) == "number" and not w.node:isDestroyed() then
    w.value = p.value
    w.node:send("changed", p.value)
  end
end

-- A press begins on the layout under the pointer: on a bar it drags that at once, or jumps there when it is beside the bar's mark.
---@param self suit.layout
local function begin(self)
  local x, y = love.mouse.getPosition()
  local w = widget.under()
  press = { from = self, x = x, y = y, widget = w, value = w and w.value, at = 0, speed = 0 }
  for _, axis in ipairs({ "y", "x" }) do
    local l = moverOf(self, axis)
    local along, onBar = nil, false
    if l then
      along, onBar = alongOf(l)
    end
    if l and along and onBar then
      local bx, by, bw, bh, each = barOf(l)
      local from, size = axis == "x" and bx or by, axis == "x" and bw or bh
      if along < from or along > from + size then
        l._goal = clamp(l._at + (along - from - size / 2) * each, 0, l._most)
        l._at = l._goal
      end
      press.bar = each
      take(press, l, along)
      return
    end
  end
end

-- The press goes on: it becomes a drag once it moved far enough along a layout that scrolls that way, and moves what that holds.
---@param p suit.Press
---@param dt number
local function go(p, dt)
  local l = p.moves
  if not l then
    local x, y = love.mouse.getPosition()
    local dx, dy = math.abs(x - p.x), math.abs(y - p.y)
    if math.max(dx, dy) < MOVES then
      return
    end
    local axis = dx > dy and "x" or "y"
    l = moverOf(p.from, axis)
    local w = p.widget
    local along = l and alongOf(l)
    if not l or not along or w and w._drags and w:_drags(axis) then
      press = nil -- it is not one of the list, whatever it does from now on
      return
    end
    take(p, l, along)
  end
  local along = alongOf(l)
  if along then
    local by = (p.at - along) * (p.bar and -p.bar or 1)
    p.at = along
    l._at = clamp(l._at + by, 0, l._most)
    l._goal = l._at
    if dt > 0 then
      p.speed = p.speed * 0.6 + by / dt * 0.4
    end
  end
end

-- The press is over: what it dragged goes on a little, slower and slower, as a list does under a finger.
local function letGo()
  local l = press and press.moves
  if l and press and not press.bar then
    l._goal, l._rate = clamp(l._at + press.speed / SLOWS, 0, l._most or 0), SLOWS
  end
  press, widget.scrolling = nil, false
end

-- Once a frame, before the first layout moves: what the pointer does.
---@param dt number
local function beginFrame(dt)
  under, drawnUnder, ended = drawnUnder, nil, false
  local down = love.mouse.isDown(1)
  if press then
    local l = press.moves or press.from
    if l.node:isDestroyed() or not widget.runs(l) or (l._most or 0) <= 0 and press.moves then
      press, widget.scrolling = nil, false
    elseif down then
      go(press, dt)
    else
      letGo()
    end
  elseif down and not wasDown and under and widget.runs(under) and not isCovered(under) then
    begin(under)
  end
  wasDown = down
end

---A frame of a layout, before it arranges what it holds: what the pointer does, and a step of the way to where it goes.
---@param self suit.layout
---@param dt number
function scroll.update(self, dt)
  if ended then
    beginFrame(dt)
  end
  local at, goal = self._at or 0, self._goal or 0
  if at ~= goal then
    at = at + (goal - at) * (1 - math.exp(-(self._rate or GOES) * dt))
    self._at = math.abs(goal - at) < 0.5 and goal or at
  end
end

---The frame ends, after every layout moved.
function scroll.endFrame()
  ended = true
end

---A step of the mouse's wheel, which every layout gets: the one under the pointer takes it, or one around it once that is at its end. A row goes
---by the wheel too, where no column takes it.
---@param self suit.layout
---@param x number
---@param y number
function scroll.wheel(self, x, y)
  local on = under
  if ended then
    on = drawnUnder
  end
  if self ~= on or isCovered(self) then
    return
  end
  local by = y ~= 0 and -y or x
  local l = y ~= 0 and (moverOf(self, "y", by) or moverOf(self, "x", by)) or y == 0 and moverOf(self, "x", by)
  if l then
    l._goal, l._rate = clamp(l._goal + by * STEP, 0, l._most), GOES
  end
end

---Sends every layout around a node that scrolls to it, once it arranged what it holds.
---@param node onlr.Node
function scroll.reveal(node)
  local above = node:getParent()
  while above do
    local l = widget.layoutOn(above)
    if l then
      l._wanted = node
    end
    above = above:getParent()
  end
end

-- Where a wanted node is along its layout's child that holds it, and how long it is: the child itself, or a button of a column in it.
---@param item suit.LayoutItem
---@param wanted onlr.Node
---@param isRow boolean
---@return number from, number size
local function spanIn(item, wanted, isRow)
  local child = item.node
  if child == wanted then
    return 0, isRow and item.w or item.h
  end
  local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
  for _, w in pairs(rawget(wanted.components, "suit") or {}) do
    if type(w) == "table" and w._isSuitWidget and w:isEnabled() then
      local x, y, width, height = widget.measure(w)
      if x and y and width and height then
        for i = 0, 3 do
          local px, py = child:toLocal(wanted:toWorld(x + (i % 2) * width, y + math.floor(i / 2) * height))
          x1, y1, x2, y2 = math.min(x1, px), math.min(y1, py), math.max(x2, px), math.max(y2, py)
        end
      end
    end
  end
  if x1 > x2 then
    x1, y1 = child:toLocal(wanted:toWorld(0, 0))
    x2, y2 = x1, y1
  end
  if isRow then
    return math.min(x1 * child.sclX, x2 * child.sclX) - item.minX, (x2 - x1) * math.abs(child.sclX)
  end
  return math.min(y1 * child.sclY, y2 * child.sclY) - item.minY, (y2 - y1) * math.abs(child.sclY)
end

---Takes how much does not fit into a layout, as it arranges what it holds, and tells how far that is moved now. It goes to the node that is wanted
---there, in the node view at once, as no frame after this one moves it.
---@param self suit.layout
---@param items suit.LayoutItem[]
---@param gap number
---@param room number how much fits
---@param most number how much does not
---@param shown boolean? for the node view
---@return number at
function scroll.place(self, items, gap, room, most, shown)
  local first = self._most == nil
  self._most = most
  local goal = clamp(self._goal or 0, 0, most)
  local wanted, isRow = self._wanted, self.direction == "row"
  self._wanted = nil
  if wanted and most > 0 and not wanted:isDestroyed() then
    local at = 0
    for _, item in ipairs(items) do
      if isIn(wanted, item.node) then
        local from, size = spanIn(item, wanted, isRow)
        from = from + at
        -- its end shows, and its start when it is longer than what shows
        goal = clamp(math.min(math.max(goal, from + size - room), from), 0, most)
        self._rate = GOES
        break
      end
      at = at + (isRow and item.w or item.h) + gap
    end
  end
  self._goal = goal
  self._at = (first or shown) and goal or clamp(self._at or 0, 0, most)
  return math.floor(self._at + 0.5)
end

-- Cuts what is drawn next at the layout's edge, in the pixels of what it draws into, which a scissor takes, within the cut that holds already.
---@param self suit.layout
local function cut(self)
  local b, node = boxOf(self), self.node
  local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
  for i = 0, 3 do
    local x, y = love.graphics.transformPoint(node:toWorld(b[1] + (i % 2) * b[3], b[2] + math.floor(i / 2) * b[4]))
    x1, y1, x2, y2 = math.min(x1, x), math.min(y1, y), math.max(x2, x), math.max(y2, y)
  end
  x1, y1 = math.floor(x1 + 0.5), math.floor(y1 + 0.5)
  love.graphics.intersectScissor(x1, y1, math.max(0, math.floor(x2 + 0.5) - x1), math.max(0, math.floor(y2 + 0.5) - y1))
end

-- Draws the bar at the layout's side, in its theme's colours.
---@param self suit.layout
local function drawBar(self)
  local node = self.node
  local theme = widget.themeOf(node)
  local colors = theme and theme:_colors() or suit.theme.color
  local held = press ~= nil and press.moves == self
  local r, g, b = unpack((held and colors.active.bg or colors.normal.fg) --[[@as number[] ]])
  local ox, oy = node:toWorld(0, 0)
  local xx, xy = node:toWorld(1, 0)
  local yx, yy = node:toWorld(0, 1)
  local t = self._transform or love.math.newTransform()
  self._transform = t
  t:setMatrix(xx - ox, yx - ox, 0, ox, xy - oy, yy - oy, 0, oy, 0, 0, 1, 0, 0, 0, 0, 1)
  local x, y, w, h = barOf(self)
  love.graphics.push("all")
  love.graphics.applyTransform(t)
  love.graphics.setColor(r, g, b, held and 1 or 0.5)
  love.graphics.rectangle("fill", x, y, w, h, BAR / 2, BAR / 2)
  love.graphics.pop()
end

---Draws a layout whose contents do not all fit: cut at its edge, with the bar over them.
---@param self suit.layout
---@param draw fun() draws its node and all under it
function scroll.drawCut(self, draw)
  local sx, sy, sw, sh = love.graphics.getScissor()
  cut(self)
  draw()
  drawBar(self)
  if sx then
    love.graphics.setScissor(sx, sy, sw, sh)
  else
    love.graphics.setScissor()
  end
end

---The same in a game, where the pointer finds what is under it in what shows.
---@param self suit.layout
---@param draw fun()
function scroll.draw(self, draw)
  widget.keepSpace(self)
  local x, y = pointerOf(self)
  local b = boxOf(self)
  local over = x ~= nil and y ~= nil and x >= b[1] and y >= b[2] and x <= b[1] + b[3] and y <= b[2] + b[4]
  local outside = widget.outside
  widget.outside = outside or not over
  if not widget.outside then
    drawnUnder, self._beneath = self, widget.drawnUnder()
  end
  scroll.drawCut(self, draw)
  widget.outside = outside
end

return scroll
