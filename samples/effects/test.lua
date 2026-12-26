-- Checks the moonshine package (DESIGN 11.11): its effects are shader files that onlr.shader's passes name, which each make
-- a shader on the computer and in GLSL ES, as a phone runs them (check.lua); desaturate greys the square where its node is;
-- a blur spreads it; a glow adds the bright nodes back over their blur (automatically using a picture canvas even when covers
-- is draws); a vignette darkens the corners; and moonshine's multi-pass node files in packages/moonshine/nodes/ spawn cleanly.
local check = require("check")
local onlr = require("onlr")
local shaders = require("onlr.library.shader")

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

-- A pass of a file of the package, with its values.
local function pass(name, values, blend)
  return { shader = shaders.load("packages/moonshine/effects/" .. name .. ".glsl"), values = values or {}, blend = blend }
end

check.run(function()
  local effects = assert(onlr.tree.find("Effects"))
  local shader = effects.components.onlr.shader

  -- every file of the package makes a shader, in GLSL ES too
  for _, item in ipairs(love.filesystem.getDirectoryItems("packages/moonshine/effects")) do
    local name = item:match("^(.+)%.glsl$")
    if name then
      check.ok(pcall(shaders.load, "packages/moonshine/effects/" .. item), "loads: " .. item)
    end
  end

  -- Desaturated fully: the red square is grey, where its node is.
  local r, g, b = rgb(45, 35)
  check.ok(r == g and g == b and r > 40 and r < 120, ("the square is grey: %d %d %d"):format(r, g, b))
  check.equal(color(85, 65), "0 0 0", "and is not moved twice")
  shader.passes[1].values.strength = 0
  check.equal(color(44, 35), "255 0 0", "with a strength of 0, the square is red")

  -- colorgrade's factors multiply each colour
  shader.passes = { pass("colorgrade", { factors = { 0.5, 1, 1 } }) }
  r = rgb(45, 35)
  check.ok(math.abs(r - 128) <= 1, "colorgrade halves the red: " .. r)

  -- a blur, two passes across and down, spreads the square beyond its edge
  shader.passes = { pass("blur", { direction = { 1, 0 }, sigma = 2 }), pass("blur", { direction = { 0, 1 }, sigma = 2 }) }
  -- what a sharp square never has: shades between its red and the black beside it, along a row across its edge
  local function soft(y)
    local shot, shades = capture(), 0
    for x = 30, 70 do
      local v = math.floor(shot:getPixel(x, y) * 255 + 0.5)
      if v > 10 and v < 245 then
        shades = shades + 1
      end
    end
    return shades
  end
  check.ok(soft(35) >= 4, "a blur spreads the red beyond the edge: " .. soft(35))
  r = rgb(45, 35)
  check.ok(r > 128, "and keeps the middle red: " .. r)

  -- a length in pixels is the game's: drawn at twice the density, as on a phone, the blur covers the same part of the picture, so
  -- twice the screen's pixels (DESIGN 6.7)
  shader.passes = { pass("boxblur", { direction = { 1, 0 }, radius = 4 }) }
  local function spread(density)
    local canvas = love.graphics.newCanvas(love.graphics.getWidth(), love.graphics.getHeight(), { dpiscale = density })
    love.graphics.push("all")
    love.graphics.setCanvas({ canvas, stencil = true })
    love.graphics.clear(0, 0, 0, 1)
    require("onlr.library.loop").draw()
    love.graphics.pop()
    local shot, shades = canvas:newImageData(), 0
    for x = 0, shot:getWidth() - 1 do
      local v = math.floor(shot:getPixel(x, 35 * density) * 255 + 0.5)
      if v > 5 and v < 250 then
        shades = shades + 1
      end
    end
    canvas:release()
    return shades
  end
  local once, twice = spread(1), spread(2)
  check.ok(once >= 6 and math.abs(twice - 2 * once) <= 4, ("a blur reaches as far at twice the density: %d and %d pixels"):format(once, twice))

  -- glow: the bright square stays whole, and its blur shines beyond it, added back over it by nodes.glsl's add
  local square = assert(onlr.tree.find("Square"))
  square.components.onlr.paint.color = { 1, 1, 1, 1 }
  shader.passes = {
    pass("glow-bright", { threshold = 0.7 }),
    pass("blur", { direction = { 1, 0 }, sigma = 3 }),
    pass("blur", { direction = { 0, 1 }, sigma = 3 }),
    pass("nodes", {}, "add"),
  }
  check.equal(color(44, 35), "255 255 255", "a glow keeps its nodes whole")
  check.ok(soft(35) >= 4, "and shines beyond them: " .. soft(35))

  -- glow also works automatically when covers is "draws" (onlr.shader renders into a picture whenever a pass reads nodes)
  local warned = {}
  local realWarn = onlr.warn
  onlr.warn = function(msg)
    warned[#warned + 1] = msg
  end
  shader.covers = "draws"
  check.equal(color(44, 35), "255 255 255", "a glow with covers = draws still keeps its nodes whole")
  check.ok(soft(35) >= 4, "and shines beyond them automatically: " .. soft(35))
  check.equal(#warned, 0, "and logs no Covers warning")
  onlr.warn = realWarn
  shader.covers = "picture"

  -- over a light ground, a glow keeps its nodes too, those that are not bright enough to glow as well (DESIGN 10)
  love.graphics.setBackgroundColor(1, 1, 1)
  square.components.onlr.paint.color = { 0, 0, 1, 1 }
  check.equal(color(44, 35), "0 0 255", "a blue square under a glow stays blue on white")
  check.equal(color(120, 100), "255 255 255", "and the ground beside it white")
  love.graphics.setBackgroundColor(0, 0, 0)
  square.components.onlr.paint.color = { 1, 1, 1, 1 }

  -- a vignette darkens the corners of the picture, not its middle
  shader.passes = { pass("vignette", { opacity = 1, radius = 0.2, softness = 0.1 }) }
  local big = onlr.tree.newNode("Big", effects)
  big.posX, big.posY = -40, -30
  big:addComponent("onlr.shape", { width = 160, height = 120 })
  big:addComponent("onlr.paint", { color = { 1, 1, 1, 1 } })
  check.frames(2)
  check.equal(color(1, 1), "0 0 0", "a vignette darkens the corner")
  check.equal(color(80, 60), "255 255 255", "and leaves the middle")
  big:destroy()

  -- multi-pass node files in packages/moonshine/nodes/ spawn with valid shaders and covers = "picture"
  for _, name in ipairs({ "blur", "boxblur", "glow" }) do
    local spawned = onlr.tree.spawn("packages/moonshine/nodes/" .. name .. ".lua")
    local comp = spawned.components.onlr.shader
    check.equal(comp.covers, "picture", name .. " node sets covers to picture")
    check.ok(#comp.passes >= 2, name .. " node has its passes: " .. #comp.passes)
    for i, item in ipairs(comp.passes) do
      check.ok(item.shader ~= nil, ("%s pass %d loaded"):format(name, i))
    end
    spawned:destroy()
  end
  check.frames(1)
end)
