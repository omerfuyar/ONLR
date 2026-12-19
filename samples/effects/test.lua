-- Checks the moonshine package (DESIGN 11.11): a group drawn through its effects, at its node's place and not twice
-- moved, an effect turned off, a property changed, the order of the effects, an effect removed, and a chain with no
-- effect.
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

local function rgb(x, y)
  local r, g, b = capture():getPixel(x, y)
  return math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5)
end

local function color(x, y)
  return ("%d %d %d"):format(rgb(x, y))
end

-- LÖVE's own, before any chain draws.
local getWidth = love.graphics.getWidth

check.run(function()
  local effects = assert(onlr.tree.find("Effects"))
  local moon = effects.components.moonshine
  check.ok(moon.chain:get() == nil, "the chain is made when it first draws")

  -- Desaturated fully: the red square is grey, where its node is.
  local r, g, b = rgb(45, 35)
  check.ok(r == g and g == b and r > 40 and r < 120, ("the square is grey: %d %d %d"):format(r, g, b))
  check.equal(color(85, 65), "0 0 0", "and is not moved twice")
  check.ok(moon.chain:get() ~= nil, "the chain is made")

  -- An effect turned off is skipped.
  moon.effect.desaturate:setEnabled(false)
  check.equal(color(45, 35), "255 0 0", "with desaturate off, the square is red")
  moon.effect.desaturate:setEnabled(true)

  -- A property that a script changes reaches the effect.
  moon.effect.desaturate.strength = 0
  check.equal(color(45, 35), "255 0 0", "with a strength of 0, the square is red")
  moon.effect.colorgradesimple.factors.r = 0.5
  r = rgb(45, 35)
  check.ok(math.abs(r - 128) <= 1, "colorgradesimple halves the red: " .. r)

  -- order: the effects apply in the order that it names. Desaturated after the red is halved, the square is a dark
  -- grey; halved after it is desaturated, its green and blue stay whole and its red is halved.
  moon.effect.desaturate.strength = 1
  moon.chain.order = { "colorgradesimple", "desaturate" }
  local r1, g1, b1 = rgb(45, 35)
  check.ok(r1 == g1 and g1 == b1, ("graded, then desaturated: grey, %d %d %d"):format(r1, g1, b1))
  moon.chain.order = { "desaturate" }
  local r2, g2 = rgb(45, 35)
  check.ok(r2 < g2, ("desaturated, then graded by name after it: the red is less, %d %d"):format(r2, g2))
  moon.effect.desaturate.strength = 0
  moon.chain.order = {}

  -- The effects measure with the size of what the chain draws into, such as push's canvas, and not with the window's,
  -- through moonshine's own functions in ONLR's copy; LÖVE's are never replaced, and the group's nodes see the window's.
  -- A new size makes the chain anew.
  local moonshine = require("moonshine")
  local real = moonshine.effects.desaturate
  local made
  moonshine.effects.desaturate = function(m)
    made = { moonshine.getWidth(), moonshine.getHeight(), moonshine.newCanvas():getWidth(), love.graphics.getWidth == getWidth }
    return real(m)
  end
  local seen
  local target = love.graphics.newCanvas(64, 32)
  love.graphics.push("all")
  love.graphics.setCanvas(target)
  moon.chain:drawTree(function()
    seen = love.graphics.getWidth()
  end)
  love.graphics.pop()
  moonshine.effects.desaturate = real
  local windowWidth = love.graphics.getWidth()
  check.equal(made, { 64, 32, 64, true }, "an effect is made at the size of the canvas that the chain draws into")
  check.equal(seen, windowWidth, "the group's nodes measure the window")
  check.ok(windowWidth ~= 64 and love.graphics.getWidth == getWidth, "and LÖVE's functions are its own")
  check.equal(moonshine.getWidth(), windowWidth, "outside a chain, moonshine measures the window")

  -- The chain changes its own nodes only (DESIGN 11.3): a green mark drawn before it, outside its square, stays green, and
  -- is neither covered by the chain's picture nor greyed by its effects.
  local mark = onlr.tree.newNode("Mark")
  mark:setParent(onlr.tree.root, 1)
  mark.posX, mark.posY = 100, 60
  mark:addComponent("onlr.shape", { width = 20, height = 20 })
  mark:addComponent("onlr.paint", { color = { 0, 1, 0, 1 } })
  check.frames(1)
  check.equal(color(110, 70), "0 255 0", "what drew before the chain is not covered")
  mark:destroy()
  check.frames(1)

  -- An effect removed: the chain is made again without it.
  local built = moon.chain:get()
  effects:removeComponent("moonshine.effect.colorgradesimple")
  check.frames(1) -- a component is taken off when the frame ends
  check.equal(color(45, 35), "255 0 0", "without colorgradesimple, the red is whole")
  check.ok(moon.chain:get() ~= built, "the chain was made again")

  -- A chain with no effect draws its nodes as they are.
  effects:removeComponent("moonshine.effect.desaturate")
  check.frames(1)
  check.equal(color(45, 35), "255 0 0", "a chain with no effect draws as it is")
end)
