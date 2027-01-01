-- Checks onlr.screen (DESIGN 11.10): the game draws at its own size and is scaled to the window, places turn
-- between the window and the game, the bars of a window of another shape, drawn in their colour and not as the game's
-- background, and one screen for a game. And onlr.anchor (DESIGN 10), which keeps a node at a side of the screen or of the box that it is in,
-- and the part of the screen that a phone leaves free.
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

-- Where a node stands in the world, and how large its shape is.
local function place(node)
  local x, y = node:toWorld(0, 0)
  local shape = node.components.onlr.shape
  return shape and { x, y, shape.width, shape.height } or { x, y }
end

-- The anchors, on the screen of 320 by 180 that the top node's onlr.screen gives.
local function anchors(screen)
  local tree = onlr.tree
  local hud = tree.spawn("nodes/hud.lua")
  local function find(name)
    return assert(tree.find(name), name)
  end
  check.frames(2)
  local score, bar, back, dialog, close = find("Score"), find("Bar"), find("Back"), find("Dialog"), find("Close")
  check.equal(place(score), { 270, 10, 40, 10 }, "right and top: its right edge is 10 from the right")
  check.equal(place(bar), { 20, 155, 280, 20 }, "stretch and bottom: a margin of 20 at both sides, 5 from the bottom")
  check.equal(place(back), { 0, 0, 320, 180 }, "stretched both ways, it covers the screen")
  check.equal(place(dialog), { 160, 90, 100, 60 }, "center and middle: a shape whose origin is its middle stands in the screen's")
  check.equal(place(close), { 196, 64, 10, 10 }, "in a box, it counts from the box: 4 from the dialog's right and top")
  check.equal(find("Dialog").posX, 0, "the position stays what the file says")

  -- A node with an anchor and no size is a point, which those under it count from.
  check.equal(place(find("Title")), { 130, 120, 60, 10 }, "under a group without a size, centered on its place")
  -- A group with no anchor moves what is under it, and its scale leaves the screen's sides where they are.
  check.equal(place(find("Twice")), { 280, 20, 10, 10 }, "twice as large, 10 pixels are 20 of the screen, and so is its width")
  hud.posY = 7
  check.equal({ place(score)[2], place(close)[2] }, { 17, 71 }, "a group that moves, moves them")
  hud.posY = 0

  -- What changes its size keeps its side; a turn moves nothing.
  score.components.onlr.shape.width = 60
  check.equal(place(score), { 250, 10, 60, 10 }, "a wider score grows away from its side")
  score.components.onlr.shape.width = 40
  score.rot = 1
  check.equal(place(score), { 270, 10, 40, 10 }, "a turned one stays")
  score.rot = 0
  score.sclX = 2
  check.equal(place(score)[1], 230, "a scaled one keeps its edge there")
  score.sclX = -1
  check.equal(place(score)[1], 310, "and a mirrored one")
  score.sclX = 1

  -- A script moves it in the world, and the position counts from the side.
  score:setWorldPosition(100, 50)
  check.equal({ score.posX, score.posY, place(score)[1], place(score)[2] }, { -180, 50, 100, 50 }, "setWorldPosition")
  score.posX, score.posY = -10, 10

  -- Another side that a script sets, and the anchor turned off, which gives the shape its own size back.
  local anchor = bar.components.onlr.anchor --[[@as onlr.anchor]]
  anchor.align, anchor.valign = "left", "top"
  check.equal(place(bar), { 20, -5, 50, 20 }, "left: the shape has its own width again")
  anchor.align = "stretch"
  check.equal(place(bar), { 20, -5, 280, 20 }, "and stretched again")
  bar.components.onlr.shape.width = 70
  check.equal(place(bar)[3], 280, "a width that a script sets waits")
  anchor:setEnabled(false)
  check.equal(place(bar), { 20, -5, 70, 20 }, "turned off, the node is where its position says, as large as its shape")
  anchor:setEnabled(true)
  anchor.valign = "bottom"
  check.equal(place(bar), { 20, 155, 280, 20 }, "and on")
  bar:removeComponent("onlr.anchor")
  check.frames(1)
  check.equal(place(bar), { 20, -5, 70, 20 }, "without an anchor")

  -- The screen's size changes, and the next look finds it: 160 by 90 here.
  screen.width, screen.height = 160, 90
  screen:getGameSize()
  check.equal({ place(score), place(back), place(close) }, { { 110, 10, 40, 10 }, { 0, 0, 160, 90 }, { 116, 19, 10, 10 } }, "another screen")
  screen.width, screen.height = 320, 180
  screen:getGameSize()

  -- A phone's notch hides 40 of the window's pixels at the left and 20 at the bottom, half as many of the game's.
  check.equal({ onlr.getSafeArea() }, { 0, 0, 320, 180 }, "on a computer the whole screen is free")
  local computer = love.window.getSafeArea
  love.window.getSafeArea = function() return 40, 0, 600, 340 end
  check.equal({ onlr.getSafeArea() }, { 20, 0, 300, 170 }, "the part that a phone leaves free, in the game's pixels")
  check.equal(place(find("Hearts")), { 25, 155, 30, 10 }, "an anchor stays clear of it")
  check.equal(place(back), { 0, 0, 320, 180 }, "and one without Safe area covers it")
  check.equal(place(close), { 206, 59, 10, 10 }, "a dialog is in the middle of what is free")
  -- bars of 80 at the sides take all that the notch hides
  screen.width = 160
  screen:getGameSize()
  check.equal({ onlr.getSafeArea() }, { 0, 0, 160, 170 }, "a bar beside the game takes what the phone hides")
  screen.width = 320
  screen:getGameSize()
  love.window.getSafeArea = computer

  -- Under a camera, a side of what the camera shows.
  local world = tree.newNode("World")
  local view = world:addComponent("onlr.camera.view", { posX = 1000, zoom = 2 })
  local near = tree.newNode("Near", world)
  near:addComponent("onlr.anchor", { align = "right", valign = "bottom" })
  check.equal(place(near), { 1080, 45 }, "under a camera, it counts from what the camera shows")
  view.posX = 0
  check.equal(place(near), { 80, 45 }, "and goes with it")
  world:destroy()

  -- A node that is not under the screen's draws at the window's size, and counts from the window.
  top = onlr.tree.top
  onlr.setScreenSize(320, 180, { node = tree.newNode("Elsewhere") })
  check.equal({ { onlr.getScreenSize(score) }, { onlr.getScreenSize() } }, { { 640, 360 }, { 320, 180 } }, "the screen of a node outside of the game's")
  onlr.setScreenSize(320, 180, screen)

  -- What an anchor needs, and a wrong place.
  local lone = tree.newNode("Lone")
  lone:addComponent("onlr.anchor", { align = "stretch" })
  check.equal(place(lone), { 0, 0, 320, 32 }, "a stretch brings the shape that it needs")
  lone:destroy()
  score.posX = nil
  check.fails(function() score:toWorld() end, "node Score: posX must be a number", "a place that is no number names its node")
  score.posX = -10

  -- Saved, it keeps its position from its side.
  hud:destroy()
  check.frames(1)
end

check.run(function()
  local top = assert(onlr.tree.top)
  local screen = top.components.onlr.screen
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
  screen.mode, screen.divide = "window", 4
  check.frames(1)
  check.equal({ screen:getGameSize() }, { 160, 90 }, "the game's size follows the window")
  check.equal({ onlr.getScreenSize() }, { 160, 90 }, "and the engine's screen")
  shot = capture()
  check.equal({ color(shot, 38, 38), color(shot, 42, 42) }, { "1 0 0", "0 0 0" }, "the game scaled 4 times")
  screen.mode, screen.divide = "fixed", 1
  check.frames(1)

  anchors(screen)

  -- A second screen is an error that names the first one's node.
  local other = onlr.tree.root
  check.fails(function()
    other:addComponent("onlr.screen")
  end, "Top has it", "a game has one screen")
end)
