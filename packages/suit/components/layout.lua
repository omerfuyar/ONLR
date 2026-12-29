-- The component type suit.layout: places direct child nodes in a column or row so menus and panels need no
-- coordinates typed by hand, and stretches SUIT widgets and nested layouts across the cross axis (DESIGN 11.13).
local onlr = require("onlr")
local widget = require("suit.widget")

---@class suit.layout : onlr.Component
---@field direction "column"|"row"
---@field gap number
---@field padding {x: number, y: number}
---@field align "stretch"|"start"|"center"|"end"
---@field justify "start"|"center"|"end"
---@field _layoutW number? width override from an enclosing suit.layout when stretching
---@field _layoutH number? height override from an enclosing suit.layout when stretching
---@field private _bounds number[]? computed { x, y, w, h } in local space
---@field private _managed table<onlr.Node, boolean>? children that currently have stretch overrides from this layout
local Layout = {}

Layout.description = "Arranges direct child nodes in a column or row, sizing them to this node's onlr.shape when stretched."

Layout.direction = onlr.property.choice("column", { choices = { "column", "row" }, description = "Direction to arrange child nodes" })
Layout.gap = onlr.property.number(8, { min = 0, description = "Space between child nodes in pixels" })
Layout.padding = onlr.property.vector(0, 0, { description = "Horizontal and vertical inner padding in pixels" })
Layout.align = onlr.property.choice("stretch", { choices = { "stretch", "start", "center", "end" }, description = "Cross-axis alignment of child nodes" })
Layout.justify = onlr.property.choice("start", { choices = { "start", "center", "end" }, description = "Main-axis alignment within this node's shape" })

-- This layout's container rectangle in local space: from onlr.shape, overridden on any axis stretched by a parent layout.
local function containerRect(self)
  local x, y, w, h = 0, 0, nil, nil
  local shape = self.node.components.onlr.shape
  if shape then
    local sx, sy, sw, sh = shape:bounds()
    x, y = sx or 0, sy or 0
    w = sw and sw > 0 and sw or nil
    h = sh and sh > 0 and sh or nil
  end
  if self._layoutW and self._layoutW > 0 then
    w = self._layoutW
  end
  if self._layoutH and self._layoutH > 0 then
    h = self._layoutH
  end
  return x, y, w, h
end

-- Returns an enabled suit.layout on child (if any) and all enabled suit widgets on child.
local function suitOn(child)
  local own = rawget(child.components, "suit")
  if not own then
    return nil, nil
  end
  local sub = rawget(own, "layout")
  if sub and not sub:isEnabled() then
    sub = nil
  end
  local widgets
  for _, comp in pairs(own) do
    if type(comp) == "table" and comp._isSuitWidget and comp:isEnabled() then
      widgets = widgets or {}
      widgets[#widgets + 1] = comp
    end
  end
  return sub, widgets
end

-- Clears stretch overrides on every suit widget and suit.layout of child.
local function clearStretch(child)
  if child:isDestroyed() then
    return
  end
  local own = rawget(child.components, "suit")
  if not own then
    return
  end
  for _, comp in pairs(own) do
    if type(comp) == "table" and (comp._isSuitWidget or comp == rawget(own, "layout")) then
      comp._layoutW, comp._layoutH = nil, nil
    end
  end
end

-- Applies stretch overrides (in child's local space) to child's enabled suit.layout and suit widgets.
local function applyStretch(child, w, h)
  local sub, widgets = suitOn(child)
  local changed = false
  if sub and (sub._layoutW ~= w or sub._layoutH ~= h) then
    sub._layoutW, sub._layoutH = w, h
    changed = true
  end
  if widgets then
    for _, comp in ipairs(widgets) do
      if comp._layoutW ~= w or comp._layoutH ~= h then
        comp._layoutW, comp._layoutH = w, h
        changed = true
      end
    end
  end
  return changed
end

-- Walks a node's components table to union every enabled component's bounds() for non-SUIT children.
local function genericBounds(node)
  local x1, y1, x2, y2
  local function walk(tbl)
    for _, v in pairs(tbl) do
      if type(v) == "table" then
        if v.node == node then
          if v:isEnabled() and v.bounds then
            local ok, x, y, w, h = pcall(v.bounds, v)
            if ok and type(x) == "number" and type(h) == "number" then
              x1, y1 = math.min(x1 or x, x), math.min(y1 or y, y)
              x2, y2 = math.max(x2 or (x + w), x + w), math.max(y2 or (y + h), y + h)
            end
          end
        else
          walk(v)
        end
      end
    end
  end
  walk(node.components)
  if x1 then
    return x1, y1, x2 - x1, y2 - y1
  end
  return 0, 0, 0, 0
end

-- Measures a direct child in its parent's local space (accounting for child's local bounds origin and scale).
local function measureChild(child)
  local bx, by, bw, bh
  local sub, widgets = suitOn(child)
  if sub then
    sub:arrange()
    local b = sub._bounds
    if b then
      bx, by, bw, bh = b[1], b[2], b[3], b[4]
    end
  elseif widgets then
    local x1, y1, x2, y2
    for _, comp in ipairs(widgets) do
      local x, y, w, h = widget.measure(comp)
      if x and y and w and h then
        x1, y1 = math.min(x1 or x, x), math.min(y1 or y, y)
        x2, y2 = math.max(x2 or (x + w), x + w), math.max(y2 or (y + h), y + h)
      end
    end
    if x1 then
      bx, by, bw, bh = x1, y1, x2 - x1, y2 - y1
    end
  else
    bx, by, bw, bh = genericBounds(child)
  end
  bx, by, bw, bh = bx or 0, by or 0, bw or 0, bh or 0
  local sx, sy = child.sclX, child.sclY
  local minX = math.min(bx * sx, (bx + bw) * sx)
  local minY = math.min(by * sy, (by + bh) * sy)
  return {
    node = child,
    minX = minX,
    minY = minY,
    w = math.abs(bw * sx),
    h = math.abs(bh * sy),
  }
end

---Arranges all active direct children of this node right now and updates the layout's computed rectangle.
function Layout:arrange()
  local isRow = self.direction == "row"
  local gap = math.max(0, self.gap or 0)
  local padX, padY = self.padding.x, self.padding.y
  local cx, cy, cw, ch = containerRect(self)

  local children = self.node:getChildren()
  local active, activeSet = {}, {}
  for _, child in ipairs(children) do
    if not child:isDestroyed() and child:isActive() then
      active[#active + 1] = child
      activeSet[child] = true
    end
  end
  -- Clear stretch overrides on any child that was deactivated or reparented away.
  if self._managed then
    for child in pairs(self._managed) do
      if not activeSet[child] then
        clearStretch(child)
      end
    end
  end

  local managed = {}
  local items = {}
  local containerCross, containerMain
  if isRow then
    containerCross, containerMain = ch, cw
  else
    containerCross, containerMain = cw, ch
  end
  local crossPad = isRow and padY or padX
  local crossInner

  if self.align == "stretch" and containerCross then
    crossInner = math.max(0, containerCross - 2 * crossPad)
    for _, child in ipairs(active) do
      local scale = math.abs(isRow and child.sclY or child.sclX)
      local localCross = scale > 0 and crossInner / scale or crossInner
      if isRow then
        applyStretch(child, nil, localCross)
      else
        applyStretch(child, localCross, nil)
      end
      managed[child] = true
      items[#items + 1] = measureChild(child)
    end
  else
    local maxCross = 0
    for _, child in ipairs(active) do
      clearStretch(child)
      local item = measureChild(child)
      items[#items + 1] = item
      local cross = isRow and item.h or item.w
      if cross > maxCross then
        maxCross = cross
      end
    end
    if self.align == "stretch" then
      crossInner = maxCross
      for i, item in ipairs(items) do
        local child = item.node
        local scale = math.abs(isRow and child.sclY or child.sclX)
        local localCross = scale > 0 and crossInner / scale or crossInner
        local changed
        if isRow then
          changed = applyStretch(child, nil, localCross)
        else
          changed = applyStretch(child, localCross, nil)
        end
        managed[child] = true
        if changed then
          items[i] = measureChild(child)
        end
      end
    else
      crossInner = containerCross and math.max(0, containerCross - 2 * crossPad) or maxCross
    end
  end

  self._managed = next(managed) and managed or nil

  local totalMain = gap * math.max(0, #items - 1)
  for _, item in ipairs(items) do
    totalMain = totalMain + (isRow and item.w or item.h)
  end

  local mainPad = isRow and padX or padY
  local mainInner = containerMain and math.max(0, containerMain - 2 * mainPad) or totalMain

  local mainOffset = 0
  if self.justify == "center" then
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
    item.node.posX = slotX - item.minX
    item.node.posY = slotY - item.minY
    cursor = cursor + itemMain + gap
  end

  local finalW = cw or (isRow and (totalMain + 2 * padX) or (crossInner + 2 * padX))
  local finalH = ch or (isRow and (crossInner + 2 * padY) or (totalMain + 2 * padY))
  self._bounds = { cx, cy, finalW, finalH }
end

function Layout:start()
  self:arrange()
end

function Layout:update()
  self:arrange()
end

function Layout:disable()
  if self._managed then
    for child in pairs(self._managed) do
      clearStretch(child)
    end
    self._managed = nil
  end
  self._bounds = nil
end

function Layout:loadEditor()
  self:arrange()
end

-- Runs before children draw in the node view so toggling a child's active flag re-arranges before children draw.
function Layout:drawEditor()
  self:arrange()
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
    self:arrange()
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
