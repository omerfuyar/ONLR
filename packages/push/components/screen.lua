-- The component type push.screen: the game drawn at a fixed size, such as 320 by 180, and scaled to the window,
-- with bars where the window's shape differs. It is a group (DESIGN 5): its node and all under it draw scaled to the
-- window, or with canvas into push's canvas, at the game's size, which push then draws into the window. On the top node, it holds the whole game.
local onlr = require("onlr")
local push = require("push")

---The game drawn at a fixed size, such as 320 by 180, and scaled to the window, with bars where the window's shape differs.
---@class push.screen : onlr.Component
---@field private applied string the settings that push was set up with
local Screen = {}

Screen.size = onlr.property.choice("fixed", {
  choices = { "fixed", "window", "expand", "keepWidth", "keepHeight" },
  description = "How the game's size is found. fixed: width by height. window: the window's size divided by divide, so the game shows more in a larger window. expand: at least width by height, and more on the side where the window's shape is longer, with no bars. keepWidth and keepHeight: that side, and the other as the window's shape gives",
})
Screen.width = onlr.property.number(320, { min = 1, when = { size = { ["not"] = "window" } }, description = "The game's width, in its own pixels; window does not read it, and keepHeight reads it only in the node view" })
Screen.height = onlr.property.number(180, { min = 1, when = { size = { ["not"] = "window" } }, description = "The game's height, in its own pixels; window does not read it, and keepWidth reads it only in the node view" })
Screen.divide = onlr.property.integer(1, { min = 1, when = { size = "window" }, description = "With size window, the game's size is the window's divided by this: 2 makes each pixel of the game a square of 2 by 2" })
Screen.pixelPerfect = onlr.property.bool(false, { description = "Scales by whole numbers only, so each pixel of the game is a square of the window's; the bars are wider" })
Screen.stretched = onlr.property.bool(false, { description = "Fills the window, with no bars, and stretches the game where the window's shape differs" })
Screen.borderColor = onlr.property.color({ 0, 0, 0, 1 }, { when = { stretched = false }, description = "The colour of the bars" })
Screen.scaling = onlr.property.choice("draw", {
  choices = { "draw", "canvas" },
  description = "How push scales the game: draw transforms what the game draws so text and large images stay sharp; canvas draws into a fixed canvas first so each pixel scales as a crisp block",
})

-- push is one table for the whole game, so one screen runs at a time.
---@type push.screen?
local running

function Screen:enable()
  if running and running ~= self and not running.node:isDestroyed() and running:isEnabled() then
    error("push.screen: a game has one screen, and " .. running.node.name .. " has it", 0)
  end
  running = self
  self:_setup()
end

---The game's size for a window of a size, by size, width, height and divide (DESIGN 11.10). The editor's node view finds the same
---size for the manifest's window, so its frame shows the game's screen.
---@param size string
---@param width number
---@param height number
---@param divide integer
---@param windowWidth number
---@param windowHeight number
---@return integer width, integer height
function Screen.sizeFor(size, width, height, divide, windowWidth, windowHeight)
  local w, h = width, height
  if size == "window" then
    w, h = windowWidth / math.max(1, divide), windowHeight / math.max(1, divide)
  elseif size == "keepWidth" or (size == "expand" and windowWidth * height < windowHeight * width) then
    h = width * windowHeight / windowWidth
  elseif size == "keepHeight" or size == "expand" then
    w = height * windowWidth / windowHeight
  end
  return math.max(1, math.floor(w + 0.5)), math.max(1, math.floor(h + 0.5))
end

-- What push was set up with, so a property that a script changes, or a window that changes its size, sets it up again before the next
-- draw.
function Screen:_settings()
  local w, h = love.graphics.getDimensions()
  return ("%s %s %s %s %s %s %s %s %s"):format(self.size, self.width, self.height, self.divide, self.pixelPerfect, self.stretched, self.scaling,
    self.size ~= "fixed" and w or "", self.size ~= "fixed" and h or "")
end

-- Sets push up again when a script changed the settings since.
function Screen:_fresh()
  if running == self and self.applied ~= self:_settings() then
    self:_setup()
  end
end

function Screen:_setup()
  self.applied = self:_settings()
  -- keepwindow, ONLR's setting of push (library/ONLR.md), leaves the window's mode as the manifest made it.
  local w, h, flags = love.window.getMode()
  local gameWidth, gameHeight = Screen.sizeFor(self.size, self.width, self.height, self.divide, w, h)
  onlr.setScreenSize(gameWidth, gameHeight)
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
  if self.size == "fixed" then
    push:resize(w, h)
  else
    self:_fresh()
  end
end

---The game's size now, in its own pixels, which size gives for the window.
---@return integer width, integer height
function Screen:getGameSize()
  self:_fresh()
  return push:getDimensions()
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

-- In the node view, the frame of the game's screen, as a camera's (DESIGN 10): the window's frame shows the
-- manifest's window, which push scales the game into.
function Screen:drawMarks(chosen)
  local w, h = self:getGameSize()
  love.graphics.setColor(0.4, 0.9, 0.5, chosen and 1 or 0.7)
  love.graphics.setLineWidth(2)
  love.graphics.rectangle("line", 0, 0, w, h)
  love.graphics.print(("Screen %d × %d"):format(w, h), 4, 4)
end

function Screen:bounds()
  return 0, 0, self:getGameSize()
end

-- Not called by the engine: scripts call these.

-- Whether the game draws into push's canvas, as canvas says. Without one, the drawing's
-- transform holds push's scale, so a component that reads its place from the drawing needs no toGame.
---@return boolean
function Screen:hasCanvas()
  self:_fresh()
  -- push draws into a canvas when scaling is canvas
  return self.scaling == "canvas"
end

-- The place in the game of a place in the window, such as the mouse's, or nil on the bars:
-- camera:toWorld(screen:toGame(love.mouse.getPosition())).
---@param x number
---@param y number
---@return number? x, number? y
function Screen:toGame(x, y)
  self:_fresh()
  return push:toGame(x, y)
end

-- The place in the window of a place in the game.
---@param x number
---@param y number
---@return number x, number y
function Screen:toReal(x, y)
  self:_fresh()
  return push:toReal(x, y)
end

-- push itself, for what the component does not do, such as setShader.
---@return push
function Screen:get()
  return push
end

return Screen
