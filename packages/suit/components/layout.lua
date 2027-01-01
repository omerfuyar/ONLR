-- The component type suit.layout: places direct child nodes in a column or row so menus and panels need no
-- coordinates typed by hand, and stretches SUIT widgets and nested layouts across the cross axis. With Fit it makes its node's shape as large as
-- what it holds, and it scrolls what does not fit (DESIGN 11.13).
local onlr = require("onlr")
local scroll = require("suit.scroll")
local widget = require("suit.widget")

---@class suit.layout : onlr.Component
---@field direction "column"|"row"
---@field gap number
---@field padding {x: number, y: number}
---@field align "stretch"|"start"|"center"|"end"
---@field justify "start"|"center"|"end"
---@field fit boolean
---@field largest {x: number, y: number}
---@field scroll boolean
---@field space number[]? the drawing's space as it was last drawn while it scrolled (suit.widget)
---@field _most number? how many pixels of what it holds do not fit, 0 for none; nil until it arranged them
---@field _at number? how far it is scrolled, and how far it goes
---@field _goal number?
---@field _rate number? how fast it goes there
---@field _wanted onlr.Node? the node to show, once it arranged what it holds
---@field _beneath suit.widget? the widget under the pointer that was drawn before it
---@field _transform love.Transform?
---@field _layoutW number? width override from an enclosing suit.layout when stretching
---@field _layoutH number? height override from an enclosing suit.layout when stretching
---@field _bounds number[]? computed { x, y, w, h } in local space
---@field _size number[]? the same, of the last time that it was measured, which may be for another size than it gets
---@field _own number[]? the same, as large as it is by itself, and the pass that measured it so
---@field _ownPass number?
---@field _items suit.LayoutItem[]? the children that it arranges, kept so a frame makes no table for each
---@field _managed table<onlr.Node, number>? the children that have stretch overrides from this layout, each with its size across
local Layout = {}

---A child as its layout arranges it: the rectangle that it takes, from its place, in the layout's space.
---@class suit.LayoutItem
---@field node onlr.Node
---@field minX number
---@field minY number
---@field w number
---@field h number

Layout.description = "Arranges direct child nodes in a column or row, sizing them to this node's onlr.shape when stretched."
Layout.needs = { { "onlr.shape", when = { fit = true } } }
Layout.editorSets = {
  { "onlr.shape", "width", when = { fit = true } },
  { "onlr.shape", "height", when = { fit = true } },
}
Layout.editorHolds = "direction" -- what is dropped on its node in the editor goes under it, at its place in the row or column (DESIGN 6.5)

Layout.direction = onlr.property.choice("column", { choices = { "column", "row" }, description = "Direction to arrange child nodes" })
Layout.gap = onlr.property.number(8, { min = 0, description = "Space between child nodes in pixels" })
Layout.padding = onlr.property.vector(0, 0, { description = "Horizontal and vertical inner padding in pixels" })
Layout.align = onlr.property.choice("stretch", { choices = { "stretch", "start", "center", "end" }, description = "Where child nodes stand across the row or column; stretch fills it" })
Layout.justify = onlr.property.choice("start", { choices = { "start", "center", "end" }, description = "Where child nodes stand along the row or column, when this node's shape has room left" })
Layout.fit = onlr.property.bool(false, { description = "Make the node's shape as large as what it holds. An empty one keeps its own size" })
Layout.largest = onlr.property.vector(0, 0, {
  when = { fit = true },
  description = "The largest width and height in pixels. What does not fit scrolls. 0 has no limit",
})
Layout.scroll = onlr.property.bool(false, { when = { fit = false }, description = "Scroll what does not fit into the node's shape" })

-- Which sides of its node's shape Fit sets: none of a shape that is no rectangle, and none that the node's onlr.anchor stretches.
---@return boolean wide, boolean high
local function fitted(self, shape)
  if not self.fit or not shape or shape.kind ~= "rectangle" or not shape:isEnabled() then
    return false, false
  end
  local anchor = self.node.components.onlr.anchor
  local on = anchor ~= nil and anchor:isEnabled()
  return not (on and anchor.align == "stretch"), not (on and anchor.valign == "stretch")
end

-- This layout's container rectangle in local space: from onlr.shape, but for the sides that Fit sets by what it holds, and overridden on any axis
-- stretched by a parent layout.
local function containerRect(self, wide, high)
  local x, y, w, h = 0, 0, nil, nil
  local shape = self.node.components.onlr.shape
  if shape then
    local sx, sy, sw, sh = shape:bounds()
    x, y = sx or 0, sy or 0
    w = not wide and sw and sw > 0 and sw or nil
    h = not high and sh and sh > 0 and sh or nil
  end
  if self._layoutW and self._layoutW > 0 then
    w = self._layoutW
  end
  if self._layoutH and self._layoutH > 0 then
    h = self._layoutH
  end
  return x, y, w, h
end

-- Whether a layout arranges a child: one that is there, and has no onlr.anchor of its own, by which a button to close the menu stands in
-- its corner, out of the row.
---@param child onlr.Node
---@return boolean
local function isArranged(child)
  local anchor = child.components.onlr.anchor
  return child:isActive() and not child:isDestroyed() and not (anchor and anchor:isEnabled())
end

-- Gives a width and a height, in a child's own space, to its suit.layout and its widgets, each nil for their own.
---@param child onlr.Node
---@param w number?
---@param h number?
local function stretch(child, w, h)
  if child:isDestroyed() then
    return
  end
  for name, comp in pairs(rawget(child.components, "suit") or {}) do
    if type(comp) == "table" and (comp._isSuitWidget or name == "layout") then
      if comp:isEnabled() then
        comp._layoutW, comp._layoutH = w, h
      else
        comp._layoutW, comp._layoutH = nil, nil
      end
    end
  end
end

-- The rectangle around what boxes adds to it, as its left, top, right and bottom.
local x1, y1, x2, y2

local function add(x, y, w, h)
  if x and y and w and h then
    x1, y1 = math.min(x1 or x, x), math.min(y1 or y, y)
    x2, y2 = math.max(x2 or x + w, x + w), math.max(y2 or y + h, y + h)
  end
end

-- Calls fn with each component of a node that runs, in the tables of its types' names. A table of names has no node, and raises an error when
-- it is asked for one, as it knows no type of that name.
---@param node onlr.Node
---@param tbl table the node's components, or a table in them
---@param fn fun(component: table)
local function eachOn(node, tbl, fn)
  for _, v in pairs(tbl) do
    if type(v) == "table" and rawget(v, "node") == node then
      if v:isEnabled() then
        fn(v)
      end
    elseif type(v) == "table" then
      eachOn(node, v, fn)
    end
  end
end

local function addBounds(component)
  if component.bounds then
    local ok, x, y, w, h = pcall(component.bounds, component)
    if ok then
      add(x, y, w, h)
    end
  end
end

-- Measures a child: the rectangle that it takes from its place, in the layout's space, by its scale. A child with a suit.layout is arranged
-- too, which says whether something of it changed.
---@param item suit.LayoutItem
---@param shown boolean?
---@param sizing boolean?
---@return boolean changed
local function measure(item, shown, sizing)
  local child = item.node
  local changed = false
  local sub = widget.layoutOn(child)
  if sub then
    changed = sub:_arrange(shown, sizing)
    local size = sub._size or {}
    x1, y1, x2, y2 = nil, nil, nil, nil
    add(size[1], size[2], size[3], size[4])
  else
    x1, y1, x2, y2 = nil, nil, nil, nil
    local isWidget = false
    for _, comp in pairs(rawget(child.components, "suit") or {}) do
      if type(comp) == "table" and comp._isSuitWidget and comp:isEnabled() then
        isWidget = true
        add(widget.measure(comp))
      end
    end
    if not isWidget then
      eachOn(child, child.components, addBounds)
    end
  end
  local left, top, right, bottom = x1 or 0, y1 or 0, x2 or 0, y2 or 0
  local sx, sy = child.sclX, child.sclY
  item.minX, item.minY = math.min(left * sx, right * sx), math.min(top * sy, bottom * sy)
  item.w, item.h = math.abs((right - left) * sx), math.abs((bottom - top) * sy)
  return changed
end

-- Whether a component moves a node now in the node view, as a chosen flux.tweens does, which the node's slot would hide (DESIGN 6.5).
local moves = false
local function addMove(component)
  moves = moves or type(component.movesNode) == "function" and component:movesNode() == true
end

---@param node onlr.Node
---@return boolean
local function isMoved(node)
  moves = false
  eachOn(node, node.components, addMove)
  return moves
end

---Arranges all active direct children of this node right now and updates the layout's computed rectangle.
function Layout:arrange()
  self:_place()
end

-- How often a layout that no other arranges was arranged. In one pass, a layout is as large by itself each time that it is asked, and one in
-- many others is asked often.
local pass = 0

-- Arranges the children, and all that they arrange. Returns whether one of them has another place or another size than before.
---@param shown boolean? for the node view, where a child that a component moves now is left where it is
---@return boolean
function Layout:_place(shown)
  pass = pass + 1
  return self:_arrange(shown)
end

-- The part of a pass that is this layout's.
---@param shown boolean? for the node view, where a child that a component moves now is left where it is
---@param sizing boolean? only work out how large the layout is, as it is before the layout above it gives it a size
---@return boolean
function Layout:_arrange(shown, sizing)
  local byItself = sizing and not self._layoutW and not self._layoutH
  if byItself and self._ownPass == pass then
    for i = 1, 4 do
      self._size[i] = self._own[i]
    end
    return false
  end
  local isRow = self.direction == "row"
  local gap = math.max(0, self.gap or 0)
  local padX, padY = self.padding.x, self.padding.y
  local changed = false

  local items, managed = self._items or {}, self._managed or {}
  self._items, self._managed = items, managed
  local count = 0
  for _, child in ipairs(self.node:getChildren()) do
    if isArranged(child) then
      count = count + 1
      local item = items[count] or {}
      items[count], item.node = item, child
    end
  end
  for i = #items, count + 1, -1 do
    items[i] = nil
  end
  -- a child that was turned off, moved away or anchored gets its own size back
  for child in pairs(managed) do
    if not sizing and (child:getParent() ~= self.node or not isArranged(child)) then
      stretch(child, nil, nil)
      managed[child] = nil
      changed = true
    end
  end

  local shape = self.node.components.onlr.shape
  local wide, high = fitted(self, shape)
  if count == 0 and shape then
    shape:holdSize(self, "width", wide and self._layoutW or nil)
    shape:holdSize(self, "height", high and self._layoutH or nil)
    wide, high = false, false
  end
  local cx, cy, cw, ch = containerRect(self, wide, high)
  local containerCross, containerMain
  if isRow then
    containerCross, containerMain = ch, cw
  else
    containerCross, containerMain = cw, ch
  end
  local crossPad = isRow and padY or padX
  local crossInner = containerCross and math.max(0, containerCross - 2 * crossPad)
  -- the largest that Fit lets it become, across and along
  local largestCross, largestMain = 0, 0
  if self.fit then
    largestCross, largestMain = isRow and self.largest.y or self.largest.x, isRow and self.largest.x or self.largest.y
  end

  local stretched = self.align == "stretch"
  if not stretched or not crossInner then
    -- as large as the children are by themselves, so the widest says how wide the others are stretched
    local widest = 0
    for _, item in ipairs(items) do
      stretch(item.node, nil, nil)
      changed = measure(item, shown, sizing or stretched) or changed
      widest = math.max(widest, isRow and item.h or item.w)
    end
    if largestCross > 0 then
      widest = math.min(widest, math.max(0, largestCross - 2 * crossPad))
    end
    crossInner = crossInner or widest
  end
  for _, item in ipairs(items) do
    local child = item.node
    local across
    if stretched then
      local scale = math.abs(isRow and child.sclY or child.sclX)
      across = scale > 0 and crossInner / scale or crossInner
      stretch(child, not isRow and across or nil, isRow and across or nil)
      changed = measure(item, shown, sizing) or changed
    end
    if not sizing and managed[child] ~= across then
      managed[child] = across
      changed = true
    end
  end

  local totalMain = gap * math.max(0, #items - 1)
  for _, item in ipairs(items) do
    totalMain = totalMain + (isRow and item.w or item.h)
  end

  local mainPad = isRow and padX or padY
  if not containerMain and largestMain > 0 and totalMain + 2 * mainPad > largestMain then
    containerMain = largestMain
  end
  local mainInner = containerMain and math.max(0, containerMain - 2 * mainPad) or totalMain

  local mainOffset = 0
  local most = (self.fit or self.scroll) and totalMain - mainInner or 0
  -- less than half a pixel is a sum of fractions
  most = most >= 0.5 and most or 0
  if not sizing then
    local scrolls = most > 0
    if scrolls ~= ((self._most or 0) > 0) then
      self.node:setGroup(self, scrolls)
      changed = true
    end
    mainOffset = -scroll.place(self, items, gap, mainInner, most, shown)
  end
  if most > 0 then
    -- it starts at its start, whatever it does with room that is left
  elseif self.justify == "center" then
    mainOffset = (mainInner - totalMain) / 2
  elseif self.justify == "end" then
    mainOffset = mainInner - totalMain
  end

  local cursor = 0
  for _, item in ipairs(items) do
    local itemMain = isRow and item.w or item.h
    local itemCross = isRow and item.h or item.w
    local crossOffset = 0
    if self.align == "center" then
      crossOffset = (crossInner - itemCross) / 2
    elseif self.align == "end" then
      crossOffset = crossInner - itemCross
    end
    local slotX, slotY
    if isRow then
      slotX = cx + padX + mainOffset + cursor
      slotY = cy + padY + crossOffset
    else
      slotX = cx + padX + crossOffset
      slotY = cy + padY + mainOffset + cursor
    end
    local node = item.node
    local posX, posY = slotX - item.minX, slotY - item.minY
    if not sizing and (node.posX ~= posX or node.posY ~= posY) and not (shown and isMoved(node)) then
      node.posX, node.posY = posX, posY
      changed = true
    end
    cursor = cursor + itemMain + gap
  end

  local finalW = isRow and (containerMain or totalMain + 2 * padX) or cw or crossInner + 2 * padX
  local finalH = isRow and (ch or crossInner + 2 * padY) or containerMain or totalMain + 2 * padY
  local size = self._size or {}
  self._size = size
  size[1], size[2], size[3], size[4] = cx, cy, finalW, finalH
  if byItself then
    local own = self._own or {}
    self._own, self._ownPass = own, pass
    for i = 1, 4 do
      own[i] = size[i]
    end
  end
  if sizing then
    return false
  end
  if shape and count > 0 then
    shape:holdSize(self, "width", wide and finalW or nil)
    shape:holdSize(self, "height", high and finalH or nil)
  end
  local b = self._bounds or {}
  self._bounds = b
  for i = 1, 4 do
    changed = changed or b[i] ~= size[i]
    b[i] = size[i]
  end
  return changed
end

-- Whether the layout above this one arranges it, with its own children, in the same frame.
local function isNested(self)
  local parent = self.node:getParent()
  return parent ~= nil and widget.layoutOn(parent) ~= nil and isArranged(self.node)
end

-- It draws as a group only while it scrolls, which it finds out as it arranges what it holds (DESIGN 5).
function Layout:load()
  self.node:setGroup(self, false)
end

function Layout:start()
  self:_place()
end

function Layout:update(dt)
  scroll.update(self, dt)
  if not isNested(self) then
    self:_place()
  end
end

Layout.lateUpdate = scroll.endFrame
Layout.wheelmoved = scroll.wheel
Layout.drawTree = scroll.draw

-- The node view shows a list as the game does, and scrolls it to the node that is chosen, such as in the node hierarchy (DESIGN 6.5, 11.13).
Layout.drawTreeEditor = scroll.drawCut

function Layout:cutsTree()
  return (self._most or 0) > 0
end

function Layout:revealEditor(node)
  self._wanted = node
end

-- Gives the shape back the size that Fit took.
local function release(self)
  local shape = self.node.components.onlr.shape
  if shape then
    shape:holdSize(self, "width", nil)
    shape:holdSize(self, "height", nil)
  end
end

-- Turned off by a script, it gives the shape its own size. A node that is turned off keeps what it has until it shows again.
function Layout:disable()
  for child in pairs(self._managed or {}) do
    stretch(child, nil, nil)
  end
  self._managed, self._bounds = nil, nil
  if not self:isEnabled() then
    release(self)
  end
end

Layout.destroy = release

---How far it is scrolled, in pixels, and how far it can be: 0 when all fits.
---@return number at, number most
function Layout:getScroll()
  return self._at or 0, self._most or 0
end

---Scrolls to a place at once, such as the top, 0.
---@param pixels number how far from the start
function Layout:setScroll(pixels)
  if type(pixels) ~= "number" then
    error("suit.layout:setScroll takes a number of pixels, not " .. type(pixels), 2)
  end
  self._goal = math.max(0, math.min(self._most or pixels, pixels))
  self._at = self._goal
end

---Scrolls to a node under it, as to the last line of a chat. A layout around it goes to the node too.
---@param node onlr.Node
function Layout:scrollTo(node)
  local above = type(node) == "table" and node.getParent and node:getParent()
  while above and above ~= self.node do
    above = above:getParent()
  end
  if not above then
    error(("suit.layout on %s: scrollTo takes a node that is under it"):format(tostring(self.node.name)), 2)
  end
  scroll.reveal(node)
end

function Layout:loadEditor()
  if not self:isEnabled() then
    release(self)
  end
  self.node:setGroup(self, (self._most or 0) > 0)
  self:_place()
end

-- Arranges its children before they draw in the node view, as anything of them may have changed. It tells the node view when one moved,
-- so those beside the one that was edited show where they are (DESIGN 6.5).
function Layout:drawEditor()
  return not isNested(self) and self:_place(true)
end

function Layout:bounds()
  local shape = self.node.components.onlr.shape
  if shape and not self._layoutW and not self._layoutH then
    local _, _, sw, sh = shape:bounds()
    if sw and sw > 0 and sh and sh > 0 then
      return
    end
  end
  if not self._bounds then
    self:_place()
  end
  local b = self._bounds
  if b and (b[3] > 0 or b[4] > 0) then
    return b[1], b[2], b[3], b[4]
  end
end

-- In the node view, show a subtle outline of the layout box when selected and not already outlined by a full onlr.shape.
function Layout:drawMarks(chosen)
  if not chosen then
    return
  end
  local shape = self.node.components.onlr.shape
  if shape and not self._layoutW and not self._layoutH then
    local _, _, sw, sh = shape:bounds()
    if sw and sw > 0 and sh and sh > 0 then
      return
    end
  end
  local b = self._bounds
  if not b or (b[3] <= 0 and b[4] <= 0) then
    return
  end
  local x0, y0 = love.graphics.transformPoint(0, 0)
  local x1, y1 = love.graphics.transformPoint(1, 0)
  local scale = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
  if scale <= 0 then
    return
  end
  local r, g, bCol, a = love.graphics.getColor()
  local lineWidth = love.graphics.getLineWidth()
  love.graphics.setColor(0.45, 0.75, 1, 0.9)
  love.graphics.setLineWidth(1 / scale)
  love.graphics.rectangle("line", b[1], b[2], b[3], b[4])
  love.graphics.setLineWidth(lineWidth)
  love.graphics.setColor(r, g, bCol, a)
end

return Layout
