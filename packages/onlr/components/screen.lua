-- The component type onlr.screen: the game drawn at a fixed size, such as 320 by 180, and scaled to the window (DESIGN 11.10),
-- with bars where the window's shape differs. It is a group (DESIGN 5): its node and all under it draw scaled to the
-- window, or with canvas into push's canvas, at the game's size, which push then draws into the window. On the top node, it holds the whole game.
local onlr = require("onlr")
local push = require("onlr.library.push.push")
local marks = require("onlr.library.marks")
local window = require("onlr.library.window")

---Scales the game canvas or virtual resolution to fit the window.
---@class onlr.screen : onlr.Component
---@field private applied table the settings that push was set up with, by their names
local Screen = {}

Screen.description = "Scales the game canvas or virtual resolution to fit the window."

Screen.mode = onlr.property.choice("fixed", {
  choices = { "fixed", "window", "expand", "keepWidth", "keepHeight" },
  description = "How the game's screen fits the window:\n"
    .. "fixed: fixed width and height, with letterbox bars\n"
    .. "window: window size divided by Divide\n"
    .. "expand: at least width and height, showing more on wider or taller windows\n"
    .. "keepWidth: fixed width, height grows or shrinks with the window\n"
    .. "keepHeight: fixed height, width grows or shrinks with the window",
})
Screen.width = onlr.property.number(320, { min = 1, when = { mode = { ["not"] = "window" } }, description = "Virtual game width in pixels" })
Screen.height = onlr.property.number(180, { min = 1, when = { mode = { ["not"] = "window" } }, description = "Virtual game height in pixels" })
Screen.divide = onlr.property.integer(1, { min = 1, when = { mode = "window" }, description = "Integer divisor for window mode (such as 2 to double pixel size)" })
Screen.pixelPerfect = onlr.property.bool(false, { description = "Scale only by integer multiples for crisp pixels" })
Screen.stretched = onlr.property.bool(false, { description = "Stretch to fill the entire window without letterboxing" })
Screen.borderColor = onlr.property.color({ 0, 0, 0, 1 }, { when = { stretched = false }, description = "Letterbox bar color" })
Screen.scaling = onlr.property.choice("draw", {
  choices = { "draw", "canvas" },
  description = "Scaling method: transform draws at full resolution (draw), or render into a fixed-size canvas (canvas)",
})

-- push is one table for the whole game, so one screen runs at a time.
---@type onlr.screen?
local running

function Screen:enable()
  if running and running ~= self and not running.node:isDestroyed() and running:isEnabled() then
    error("onlr.screen: a game has one screen, and " .. running.node.name .. " has it", 0)
  end
  running = self
  self:_setup()
end

---Calculate the virtual screen size for a given window size.
---@param mode string
---@param width number
---@param height number
---@param divide integer
---@param windowWidth number
---@param windowHeight number
---@return integer width, integer height
function Screen.sizeFor(mode, width, height, divide, windowWidth, windowHeight)
  local w, h = width, height
  if mode == "window" then
    w, h = windowWidth / math.max(1, divide), windowHeight / math.max(1, divide)
  elseif mode == "keepWidth" or (mode == "expand" and windowWidth * height < windowHeight * width) then
    h = width * windowHeight / windowWidth
  elseif mode == "keepHeight" or mode == "expand" then
    w = height * windowWidth / windowHeight
  end
  return math.max(1, math.floor(w + 0.5)), math.max(1, math.floor(h + 0.5))
end

---Where the window shows a game of a size, as push places it: the game's top left corner in the window, and how large it shows each of the
---game's pixels.
---@param width number the game's
---@param height number
---@param pixelPerfect boolean
---@param stretched boolean
---@param windowWidth number
---@param windowHeight number
---@return number x, number y, number scaleX, number scaleY
function Screen.placeFor(width, height, pixelPerfect, stretched, windowWidth, windowHeight)
  local sx, sy = windowWidth / width, windowHeight / height
  if not stretched then
    local scale = math.min(sx, sy)
    if pixelPerfect then
      scale = math.floor(scale)
    end
    sx, sy = scale, scale
  end
  return (windowWidth - width * sx) / 2, (windowHeight - height * sy) / 2, sx, sy
end

-- The settings that push is set up with, so a property that a script changes, or a window that changes its size, sets it up again
-- before the next draw. Each is compared by itself, so a frame makes no garbage.
local SETTINGS = { "mode", "width", "height", "divide", "pixelPerfect", "stretched", "scaling" }

-- Sets push up again when a script changed the settings since.
function Screen:_fresh()
  if running ~= self then
    return
  end
  local applied = self.applied
  for _, name in ipairs(SETTINGS) do
    if applied[name] ~= self[name] then
      return self:_setup()
    end
  end
  if self.mode ~= "fixed" then
    local w, h = love.graphics.getDimensions()
    if applied.windowWidth ~= w or applied.windowHeight ~= h then
      self:_setup()
    end
  end
end

function Screen:_setup()
  local applied = self.applied or {}
  self.applied = applied
  for _, name in ipairs(SETTINGS) do
    applied[name] = self[name]
  end
  applied.windowWidth, applied.windowHeight = love.graphics.getDimensions()
  -- keepwindow, ONLR's setting of push (library/push/ONLR.md), leaves the window's mode as the manifest made it.
  local w, h, flags = love.window.getMode()
  local gameWidth, gameHeight = Screen.sizeFor(self.mode, self.width, self.height, self.divide, w, h)
  onlr.setScreenSize(gameWidth, gameHeight, self)
  push:setupScreen(gameWidth, gameHeight, w, h, {
    fullscreen = flags.fullscreen,
    resizable = flags.resizable,
    highdpi = flags.highdpi,
    pixelperfect = self.pixelPerfect,
    stretched = self.stretched,
    canvas = self.scaling == "canvas",
    keepwindow = true,
  })
end

function Screen:disable()
  if running == self then
    running = nil
    onlr.setScreenSize(nil, nil)
  end
end

-- LÖVE's event: the window's new size. A size that follows the window sets push up again, for the game's new size.
function Screen:resize(w, h)
  if self.mode == "fixed" then
    push:resize(w, h)
  else
    self:_fresh()
  end
end

---Get the current virtual screen width and height.
---@return integer width, integer height
function Screen:getGameSize()
  if running ~= self then
    -- one that does not run, as in the node view, by its own values
    return Screen.sizeFor(self.mode, self.width, self.height, self.divide, window.size())
  end
  self:_fresh()
  return push:getDimensions()
end

-- Not called by scripts: where the window shows the game now, as placeFor gives it, which the editor's runner tells the node view (DESIGN 12.3).
---@return number x, number y, number scaleX, number scaleY
function Screen:_place()
  local width, height = self:getGameSize()
  local windowWidth, windowHeight = window.size()
  return Screen.placeFor(width, height, self.pixelPerfect, self.stretched, windowWidth, windowHeight)
end

---The part of the game's screen that a phone leaves free, in the game's pixels, as onlr.getSafeArea gives it: a bar beside the game may take
---all that the phone hides.
---@return number x, number y, number width, number height
function Screen:getSafeArea()
  local width, height = self:getGameSize()
  local x, y, sx, sy = self:_place()
  if sx <= 0 or sy <= 0 then
    return 0, 0, width, height
  end
  local left, top, w, h = window.safe()
  local x1, y1 = math.max(0, math.min(width, (left - x) / sx)), math.max(0, math.min(height, (top - y) / sy))
  local x2, y2 = math.max(x1, math.min(width, (left + w - x) / sx)), math.max(y1, math.min(height, (top + h - y) / sy))
  return x1, y1, x2 - x1, y2 - y1
end

-- The engine calls it in place of drawing the group, and gives it draw, which draws the group into push's canvas.
---@param draw fun()
function Screen:drawTree(draw)
  self:_fresh()
  push:setBorderColor(self.borderColor)
  -- Without a canvas, push's start moves the drawing outside its own push, so the screen keeps the drawing around both.
  love.graphics.push()
  push:start()
  draw()
  push:finish()
  love.graphics.pop()
end

-- In the node view, the frame of the game's screen, green, and named while its node is chosen, as a camera's (DESIGN 10), but for the
-- game's own, the top node's, whose frame the node view draws and names itself (DESIGN 13.3).
function Screen:drawMarks(chosen)
  local w, h = self:getGameSize()
  local gameWidth, gameHeight = onlr.getScreenSize()
  local named = chosen and not (w == gameWidth and h == gameHeight)
  love.graphics.setColor(0.4, 0.9, 0.5, chosen and 1 or 0.7)
  marks.frame(0, 0, w, h, 2, named and ("Screen %d × %d"):format(w, h) or nil, self.node:toWorld(0, 0))
end

function Screen:bounds()
  return 0, 0, self:getGameSize()
end

-- Not called by the engine: scripts call these.

-- Without one, the drawing's transform holds push's scale, so a component that reads its place from the drawing needs no
-- toGame.
---Whether the game is drawn into a canvas first, as Canvas says.
---@return boolean
function Screen:hasCanvas()
  self:_fresh()
  -- push draws into a canvas when scaling is canvas
  return self.scaling == "canvas"
end

---The place in the game of a place in the window, such as the mouse's, or nil on the bars:
---camera:toWorld(screen:toGame(love.mouse.getPosition())).
---@param x number
---@param y number
---@return number? x, number? y
function Screen:toGame(x, y)
  self:_fresh()
  return push:toGame(x, y)
end

---The place in the window of a place in the game.
---@param x number
---@param y number
---@return number x, number y
function Screen:toReal(x, y)
  self:_fresh()
  return push:toReal(x, y)
end

---push itself, for what the component does not do, such as setShader.
---@return push
function Screen:get()
  return push
end

return Screen
