-- Checks the push package (DESIGN 11.10): the game draws at its own size and is scaled to the window, places turn
-- between the window and the game, the bars of a window of another shape, drawn in their colour and not as the game's
-- background, and one screen for a game.
local check = require("check")
local onlr = require("onlr")

-- The window's pixels, as LÖVE shows them at the end of the frame.
local function capture()
  local shot
  love.graphics.captureScreenshot(function(data)
    shot = data
  end)
  check.frames(2)
  return assert(shot, "no screenshot")
end

local function color(data, x, y)
  local r, g, b = data:getPixel(x, y)
  return ("%d %d %d"):format(r + 0.5, g + 0.5, b + 0.5)
end

check.run(function()
  local top = assert(onlr.tree.top)
  local screen = top.components.push.screen
  check.equal(love.graphics.getWidth(), 640, "the manifest's window stays as it is")

  -- The game's 10 pixels are the window's 20: the red square fills the window's top left 20 by 20.
  local shot = capture()
  check.equal(color(shot, 2, 2), "1 0 0", "the red square at the window's corner")
  check.equal(color(shot, 18, 18), "1 0 0", "twice its size")
  check.equal(color(shot, 22, 22), "0 0 0", "and no larger")
  check.equal(color(shot, 637, 357), "0 0 1", "the blue square at the window's far corner")
  check.equal(color(shot, 622, 342), "0 0 1", "twice its size")

  -- Without a canvas, the default, the drawing is scaled: a text under the screen draws with a font twice as large.
  local text = onlr.tree.root:addComponent("onlr.text")
  local got
  screen:drawTree(function()
    got = onlr.font.sharp(text.font)
  end)
  check.equal(got:getHeight(), text.font:getHeight() * 2, "a text under the screen is sharp")
  onlr.tree.root:removeComponent("onlr.text")
  -- With canvas scaling, the game draws into push's canvas and the canvas is scaled: the squares are the same. A script sets
  -- scaling as a field, and the screen sets push up again before it draws.
  screen.scaling = "canvas"
  check.equal(screen:hasCanvas(), true, "canvas that a script sets")
  check.frames(1)
  shot = capture()
  check.equal({ color(shot, 2, 2), color(shot, 18, 18), color(shot, 22, 22), color(shot, 622, 342) }, { "1 0 0", "1 0 0", "0 0 0", "0 0 1" }, "with a canvas")
  screen.scaling = "draw"
  check.frames(1)
  -- So are the game's size and the bars' colour: half as wide, the game is scaled 2 times still, with bars of 160.
  screen.width = 160
  screen.borderColor = { 0, 1, 0, 1 }
  check.frames(1)
  shot = capture()
  check.equal({ screen:get():getWidth(), color(shot, 80, 180) }, { 160, "0 1 0" }, "a size and a colour that a script sets")
  -- The bars are drawn in their colour, not LÖVE's background: inside the game, where nothing draws, it stays black.
  check.equal(color(shot, 320, 180), "0 0 0", "the bars' colour is not the game's background")
  screen.width = 320
  screen.borderColor = { 0, 0, 0, 1 }
  check.frames(1)

  -- Places between the window and the game.
  local gx, gy = screen:toGame(320, 180)
  check.equal(gx * 1000 + gy, 160090, "the window's middle is the game's")
  local rx, ry = screen:toReal(160, 90)
  check.equal(rx * 1000 + ry, 320180, "and back")

  -- A wider window: the game is 2 times its size still, with bars of 80 at the left and the right.
  screen:resize(800, 360)
  gx, gy = screen:toGame(80, 0)
  check.equal(gx + gy, 0, "the game's corner is past the bar")
  check.equal(screen:toGame(40, 0), nil, "a place on a bar is in no place of the game")
  screen:resize(640, 360)

  -- The engine's screen is the game's size, which a camera without a size of its own takes.
  check.equal({ onlr.getScreenSize() }, { 320, 180 }, "the game's size is the engine's screen")

  -- The ways of sizing, for a window of 640 by 360 and a game of 320 by 180 or of another shape (DESIGN 11.10).
  local sizeFor = screen.sizeFor
  check.equal({ sizeFor("fixed", 320, 180, 1, 1000, 300) }, { 320, 180 }, "fixed keeps its size")
  check.equal({ sizeFor("window", 320, 180, 2, 640, 360) }, { 320, 180 }, "window, divided by 2")
  check.equal({ sizeFor("window", 320, 180, 3, 1000, 600) }, { 333, 200 }, "window, divided by 3")
  check.equal({ sizeFor("expand", 320, 180, 1, 800, 360) }, { 400, 180 }, "expand, wider: more across")
  check.equal({ sizeFor("expand", 320, 180, 1, 640, 480) }, { 320, 240 }, "expand, taller: more down")
  check.equal({ sizeFor("keepWidth", 320, 180, 1, 640, 480) }, { 320, 240 }, "keepWidth")
  check.equal({ sizeFor("keepHeight", 320, 180, 1, 800, 360) }, { 400, 180 }, "keepHeight")

  -- A size that follows the window: window divided by 4 makes the game 160 by 90, which the engine's screen and push take, and the red
  -- square of 10 is the window's 40.
  screen.size, screen.divide = "window", 4
  check.frames(1)
  check.equal({ screen:getGameSize() }, { 160, 90 }, "the game's size follows the window")
  check.equal({ onlr.getScreenSize() }, { 160, 90 }, "and the engine's screen")
  shot = capture()
  check.equal({ color(shot, 38, 38), color(shot, 42, 42) }, { "1 0 0", "0 0 0" }, "the game scaled 4 times")
  screen.size, screen.divide = "fixed", 1
  check.frames(1)

  -- A second screen is an error that names the first one's node.
  local other = onlr.tree.root
  check.fails(function()
    other:addComponent("push.screen")
  end, "Top has it", "a game has one screen")
end)
