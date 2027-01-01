-- What suit's widgets share. SUIT is immediate: a game asks for each widget every frame, and SUIT answers whether it
-- was clicked. Each widget component asks SUIT for itself in its update, with the pointer in its node's own space, and
-- draws what SUIT would have drawn in its draw, at its node, so a node's place, a camera and an onlr.screen hold for it.
-- A widget is as large as its node's onlr.shape, or fits what it holds without one (DESIGN 11.13).
local onlr = require("onlr")
local suit = require("suit")

local widget = {}

-- SUIT keeps what a widget draws until its own draw, from love.draw. The widgets draw themselves at their nodes, so
-- ONLR's SUITs draw what a widget registers at once, through SUIT's registerDraw, into the widget's own draw (below).
local function now(_, f, ...)
  f(...)
end

-- How large one pixel of a widget is in what it draws now, which show scales.
local unit = 1

-- SUIT draws every widget's box by its theme's drawBox: the one here draws the picture of a suit.theme where it gives one (DESIGN 11.13).
local plainBox = suit.theme.drawBox
function suit.theme.drawBox(x, y, w, h, colors, cornerRadius)
  if colors and colors.image then
    love.graphics.setColor(1, 1, 1, 1)
    onlr.slice.draw(colors.image, x, y, w, h, colors.edge, unit)
  else
    plainBox(x, y, w, h, colors, cornerRadius)
  end
end

-- What draws the widgets of each of SUIT's kinds whose texts have marks.
local looks = {}

---Makes one of SUIT's theme's functions draw the widgets here, whose texts have marks (DESIGN 10.1); SUIT's own goes on drawing what a
---script asks of SUIT itself. A script that gives suit.theme a function of its own, as SUIT's users do, draws every widget by that one.
---@param name "Button"|"Label"|"Checkbox"
---@param draws fun(self: suit.widget, what: any, opt: table, x: number, y: number, w: number, h: number)
function widget.look(name, draws)
  local known = looks[name] ~= nil
  looks[name] = draws
  if known then
    return -- the type's file was read again, as its code changed while the game runs (DESIGN 12.7)
  end
  local plain = suit.theme[name]
  suit.theme[name] = function(what, opt, ...)
    local self = opt.id
    if type(self) == "table" and self._isSuitWidget then
      looks[name](self, what, opt, ...)
    else
      plain(what, opt, ...)
    end
  end
end

-- The game's one SUIT. Its theme is the library's, so suit.theme changes it.
local core = suit.new(suit.theme)
core.registerDraw = now
widget.core = core

-- SUIT's frame ends once a frame, after every widget asked: it reads the mouse's button and forgets the keys.
local ended = true
-- The game's onlr.screen, which turns the window's pointer into the game's, found when the frame ends.
local screen
-- The widget drawn last under the pointer, in the frame before, which alone takes the pointer, as it shows on top; and the
-- one that this frame's drawing found so far (DESIGN 11.13).
local top, drawnTop

-- The widget that the keys or a gamepad chose, by a suit.focus, or nil while the player uses the pointer. SUIT takes it as hovered, and
-- no widget takes the pointer, which rests somewhere. And the one that they press, whose next update is a click of it.
---@type suit.widget?
widget.chosen = nil
---@type suit.widget?
widget.pressed = nil
-- The text field that has the keyboard, or nil.
---@type suit.input?
widget.typing = nil

-- While a suit.layout that scrolls draws what it holds: whether the pointer is out of the part that shows, where nothing takes it. And whether
-- the pointer drags such a layout now, so nothing else takes it (suit.scroll).
widget.outside = false
widget.scrolling = false

---@class suit.widget : onlr.Component
---@field font love.Font?
---@field text string?
---@field value number? a slider's
---@field align string?
---@field valign string?
---@field drawn table? what SUIT would draw: the theme's arguments
---@field space number[]? the node's space, from the drawing's, as it was last drawn: ox, oy, xx, xy, yx, yy
---@field result table? what SUIT answered this frame
---@field _isSuitWidget boolean?
---@field _layoutW number? width override set by an enclosing suit.layout when stretching
---@field _layoutH number? height override set by an enclosing suit.layout when stretching
---@field _time number? elapsed seconds for moving rich-text marks
---@field _parsed onlr.RichText?
---@field _parsedVersion integer?
---@field _size (fun(self: suit.widget, w: number?, h: number?): number?, number?)? pure size measurement with no SUIT side effects
---@field _skipped boolean? the keys go past it, as past a label
---@field _move (fun(self: suit.widget, direction: "left"|"right"|"up"|"down"): boolean)? takes an arrow key itself, as a slider does, or says no
---@field _drags (fun(self: suit.widget, axis: "x"|"y"): boolean)? whether a drag along an axis is its own, as along a slider
---@field _outside boolean? the pointer was out of what shows of it when it drew, as a suit.layout scrolled it out of sight
---@field _ask fun(self: suit.widget, core: suit.Core, opt: table, x: number, y: number, width: number?, height: number?): table asks SUIT for
---the widget in a rectangle of its node's space, whose size SUIT fits to what the widget holds where it is nil
---@field _answer fun(self: suit.widget, result: table) acts on what SUIT answered
---@field _draw fun(self: suit.widget, ...) draws what SUIT would have drawn
local Widget = {}

---The suit.theme of a widget's node: the nearest above it that runs, its own node's first, or nil for the game's theme.
---@param node onlr.Node
---@return suit.theme?
function widget.themeOf(node)
  local n = node ---@type onlr.Node?
  while n do
    local own = rawget(n.components, "suit")
    local theme = own and rawget(own, "theme")
    if theme and theme:isEnabled() then
      return theme
    end
    n = n:getParent()
  end
end

---The suit.layout of a node that runs, or nil.
---@param node onlr.Node
---@return suit.layout?
function widget.layoutOn(node)
  local own = rawget(node.components, "suit")
  local layout = own and rawget(own, "layout")
  return layout and layout:isEnabled() and layout or nil
end

---A widget's rectangle in its node's space: the one around the node's onlr.shape, overridden on any axis stretched by a parent
---suit.layout. Without a shape it starts at the node, and has no size; nor has it a size that is 0 in the shape. What has no size
---fits what the widget holds.
---@param self suit.widget
---@return number x, number y, number? width, number? height
function widget.fromShape(self)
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

---The widget's text parsed with onlr.richtext, cached until text or custom marks change (DESIGN 10.1, 11.13).
---@param self suit.widget
---@return onlr.RichText
function widget.rich(self)
  local text = self.text or ""
  if self._parsed == nil or self._parsed.source ~= text or self._parsedVersion ~= onlr.richtext.version then
    self._parsed = onlr.richtext.parse(text)
    self._parsedVersion = onlr.richtext.version
  end
  return self._parsed
end

---Auto-sized height for a label or button, growing for wrapped or newline-separated lines when height is unset.
---@param font love.Font
---@param plain string
---@param w number? explicit box width, or nil when auto-sized horizontally
---@return number
function widget.autoHeight(font, plain, w)
  if w then
    local _, lines = font:getWrap(plain, math.max(1, w - 4))
    if #lines > 1 then
      return (#lines - 1) * font:getHeight() * font:getLineHeight() + font:getHeight() + 4
    end
  elseif plain:find("\n", 1, true) then
    local _, breaks = plain:gsub("\n", "\n")
    return breaks * font:getHeight() * font:getLineHeight() + font:getHeight() + 4
  end
  return font:getHeight() + 4
end

-- Vertical offset inside height h for single-line or wrapped rich text, matching SUIT's theme.getVerticalOffsetForAlign for one line.
local function verticalOffset(valign, font, plain, limit, h)
  local _, lines = font:getWrap(plain, math.max(1, limit))
  local count = math.max(1, #lines)
  local th = count == 1 and font:getHeight() or (count - 1) * font:getHeight() * font:getLineHeight() + font:getHeight()
  if valign == "top" then
    return 0
  elseif valign == "bottom" then
    return h - th
  end
  return (h - th) / 2
end

---Draws a widget's rich text inside x, y, w, h using the current graphics color (DESIGN 10.1, 11.13).
---@param self suit.widget
---@param opt table
---@param x number
---@param y number
---@param w number
---@param h number
---@param defaultAlign? "left"|"center"|"right"|"justify"
function widget.drawText(self, opt, x, y, w, h, defaultAlign)
  local rich = widget.rich(self)
  local limit = math.max(0, w)
  local ty = y + verticalOffset(opt.valign, opt.font, rich.plain, limit, h)
  love.graphics.push()
  love.graphics.translate(x, ty)
  rich:draw(opt.font, limit, opt.align or defaultAlign, opt._scale or 1, self._time or 0)
  love.graphics.pop()
end

---Advances the widget's animation clock for moving rich-text marks.
---@param self suit.widget
---@param dt number?
function widget.step(self, dt)
  self._time = (self._time or 0) + (dt or 0)
end

-- Asks SUIT for the widget on a SUIT, with the pointer at x, y in the node's space, and keeps what it would draw.
---@param self suit.widget
local function ask(self, on, x, y, down)
  on:updateMouse(x, y, down)
  local drawn
  local opt = { id = self, font = self.font, align = self.align ~= "" and self.align or nil, valign = self.valign }
  local theme = widget.themeOf(self.node)
  if theme then
    opt.color, opt.cornerRadius = theme:_colors(), theme.cornerRadius
  end
  opt.draw = function(...)
    drawn = { n = select("#", ...), ... }
  end
  local result = self:_ask(on, opt, widget.fromShape(self))
  self.drawn = drawn
  return result
end

---Whether a widget or a layout can be used now: it runs, with all above it.
---@param w suit.widget|suit.layout
---@return boolean
function widget.runs(w)
  local node = w.node
  return not node:isDestroyed() and w:isEnabled() and node:isActive() and not node:isPaused()
end

-- Whether the keys clicked a widget in this frame.
local clicked = false

-- Gives SUIT what the keys chose and pressed, before the frame's first widget asks it.
local function takeKeys()
  local pressed, chosen = widget.pressed, widget.chosen
  widget.pressed, clicked = nil, pressed ~= nil
  if pressed and widget.runs(pressed) then
    -- the key that pressed it is not one typed into it
    core:keypressed(nil)
    core:setHit(pressed)
  elseif chosen and widget.runs(chosen) and not core:anyHovered() then
    core:setHovered(chosen)
  end
end

-- The pointer in the drawing's space that the node draws into: the window's, or the game's under an onlr.screen.
local function pointer(self)
  local x, y = love.mouse.getPosition()
  if screen and screen.node and not screen.node:isDestroyed() and screen:isEnabled() then
    local n = self.node
    while n do
      if n == screen.node then
        -- without push's canvas, the drawing's scale is in the node's space already
        if screen:hasCanvas() then
          return screen:toGame(x, y)
        end
        return x, y
      end
      n = n:getParent()
    end
  end
  return x, y
end

---Keeps how the space that is drawn into lies in the drawing, from which the next update reads the pointer.
---@param self table a widget, or a layout
function widget.keepSpace(self)
  local ox, oy = love.graphics.inverseTransformPoint(0, 0)
  local xx, xy = love.graphics.inverseTransformPoint(1, 0)
  local yx, yy = love.graphics.inverseTransformPoint(0, 1)
  local s = self.space or {}
  self.space = s
  s[1], s[2], s[3], s[4], s[5], s[6] = ox, oy, xx - ox, xy - oy, yx - ox, yy - oy
end

---The pointer in the space that was kept, or nothing before the first drawing.
---@param self table
---@return number? x, number? y
function widget.pointerIn(self)
  local s = self.space
  local px, py = pointer(self)
  if s and px and py then
    return s[1] + s[3] * px + s[5] * py, s[2] + s[4] * px + s[6] * py
  end
end

---The widget that shows on top under the pointer, by the last drawing, or nil.
---@return suit.widget?
function widget.under()
  if ended then
    return drawnTop
  end
  return top
end

---The widget drawn last under the pointer in this drawing so far, or nil.
---@return suit.widget?
function widget.drawnUnder()
  return drawnTop
end

function Widget:update(dt)
  widget.step(self, dt)
  if ended then
    -- the first widget of the frame: the one on top is what the last frame's drawing found
    top, drawnTop = drawnTop, nil
    widget.outside = false
    takeKeys()
  end
  ended = false
  local x, y = math.huge, math.huge
  -- a widget under another that shows on top takes no pointer, nor one that is scrolled out of sight, but for a slider that is dragged past its
  -- side; and none does while the keys choose, but for one that the pointer holds
  local covered = top ~= nil and top ~= self and not top.node:isDestroyed() or self._outside
  local dragged = self._drags ~= nil and core:isActive(self)
  local resting = widget.chosen ~= nil and (clicked or not core:anyActive())
  if (dragged or not covered) and not resting and not widget.scrolling then
    local px, py = widget.pointerIn(self)
    x, y = px or x, py or y
  end
  self.result = ask(self, core, x, y)
  self:_answer(self.result)
end

function Widget:lateUpdate()
  if not ended then
    ended = true
    core:enterFrame()
    screen = onlr.tree.findComponent("onlr.screen")
  end
end

-- LÖVE's events: the keys that a text field and a slider take. Every widget gets each event, and they share one SUIT: a
-- key is the frame's one key, which each sets alike, but SUIT adds each text to the frame's (library/ONLR.md), so only the
-- widget that has the keyboard, the text field that reads it, gives it.
function Widget:keypressed(key)
  core:keypressed(key)
end

function Widget:textinput(text)
  if core:hasKeyboardFocus(self) then
    core:textinput(text)
  end
end

function Widget:textedited(text, start, length)
  core:textedited(text, start, length)
end

-- Draws what SUIT drew for the widget. A widget with a font draws at the size that the drawing shows it (onlr.font): the
-- drawing is scaled back by the font's scale, and the theme gets the sharp font and its place and size in that scale.
local function show(self, d)
  local opt = d[2]
  if type(opt) ~= "table" or not opt.font or d.n < 6 then
    unit = 1
    return self:_draw(unpack(d, 1, d.n))
  end
  love.graphics.push()
  local sharp, scale = onlr.font.apply(opt.font)
  unit = 1 / scale
  local args = { unpack(d, 1, d.n) }
  local o = {}
  for k, v in pairs(opt) do
    o[k] = v
  end
  o.font, o.cornerRadius, o._scale = sharp, (opt.cornerRadius or suit.theme.cornerRadius) / scale, scale
  args[2] = o
  for i = 3, 6 do
    args[i] = args[i] / scale
  end
  local ok, err = pcall(self._draw, self, unpack(args, 1, d.n))
  love.graphics.pop()
  if not ok then
    error(err, 0)
  end
end

-- Draws what SUIT would have drawn, and keeps the node's space, from which the pointer is read in the next update.
function Widget:draw()
  widget.keepSpace(self)
  self._outside = widget.outside
  local d = self.drawn
  local x, y = widget.pointerIn(self)
  if d and x and y and not widget.outside then
    -- drawn after those before it, a widget under the pointer is on top of them
    local rx, ry, rw, rh = self:_rectangle(unpack(d, 1, d.n))
    if x >= rx and y >= ry and x <= rx + rw and y <= ry + rh then
      drawnTop = self
    end
  end
  if d then
    love.graphics.push("all")
    show(self, d)
    love.graphics.pop()
  end
end

-- The node view draws the widget as it is with no pointer over it, by a SUIT of its own.
local still = suit.new(suit.theme)
still.registerDraw = now

function Widget:drawEditor()
  ask(self, still, math.huge, math.huge, false)
  local d = self.drawn
  if d then
    show(self, d)
  end
end

---Measures a widget's rectangle in its node's space without mutating SUIT state (used by suit.layout).
---@param self suit.widget
---@return number? x, number? y, number? w, number? h
function widget.measure(self)
  local x, y, w, h = widget.fromShape(self)
  if self._size then
    local sw, sh = self:_size(w, h)
    if sw and sh then
      return x, y, sw, sh
    end
    return
  end
  local prev = self.drawn
  ask(self, still, math.huge, math.huge, false)
  local d = self.drawn
  self.drawn = prev
  if d then
    return self:_rectangle(unpack(d, 1, d.n))
  end
end

-- The widget's rectangle, from what SUIT would draw. One as large as its node's shape (and not stretched by a suit.layout)
-- has none of its own, as the shape's is the same, so the node view sizes the node by its shape (DESIGN 13.3).
function Widget:bounds()
  local x, y, width, height = widget.fromShape(self)
  if width and height and not self._layoutW and not self._layoutH then
    return
  end
  if self._size then
    local sw, sh = self:_size(width, height)
    if sw and sh then
      return x, y, sw, sh
    end
    return
  end
  if not self.drawn then
    ask(self, still, math.huge, math.huge, false)
  end
  local d = self.drawn
  if d then
    return self:_rectangle(unpack(d, 1, d.n))
  end
end

-- The rectangle in what SUIT would draw: its x, y, width and height follow the theme's first argument.
function Widget:_rectangle(_, _, x, y, w, h)
  return x, y, w, h
end

-- Not called by the engine: scripts call these.

-- "normal", "hovered", "active" while the pointer holds it, or "hit" in the frame it was clicked.
---@return "normal"|"hovered"|"active"|"hit"
function Widget:getState()
  local r = self.result
  if not r then
    return "normal"
  elseif r.hit then
    return "hit"
  elseif core:isActive(self) then
    return "active"
  end
  return r.hovered and "hovered" or "normal"
end

-- Whether the pointer is over it, or the keys chose it (suit.focus).
---@return boolean
function Widget:isHovered()
  return self.result ~= nil and self.result.hovered
end

-- The game's SUIT, for what the widgets do not do, such as a widget of a script's own.
---@return suit.Core
function Widget:get()
  return core
end

-- Gives a type the functions that every widget has; the type's own come after them.
---@param Type table
function widget.declare(Type)
  Type._isSuitWidget = true
  Type.editorHolds = false -- a part that is added while a widget is chosen goes beside it, not under it (DESIGN 6.5)
  for key, value in pairs(Widget) do
    if Type[key] == nil then
      Type[key] = value
    end
  end
end

return widget
