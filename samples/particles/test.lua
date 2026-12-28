-- Checks the particles package (DESIGN 11.6): an emitter emits at its rate, follows its node in the world, emits at
-- once, tells its node when its particles end, takes changed properties, starts its particles in its node's onlr.shape, stays at its
-- node in local space, and stands still while its node is turned off.
local check = require("check")
local onlr = require("onlr")

check.fixedTime(1 / 60)

local function near(actual, expected, what, within)
  check.ok(math.abs(actual - expected) <= (within or 0.01), ("%s: %s, not about %s"):format(what, tostring(actual), tostring(expected)))
end

check.run(function()
  local tree = onlr.tree
  local fountain = assert(tree.find("Fountain"))
  local emitter = fountain.components.particles.emitter
  local system = assert(emitter:get())

  -- It emits 60 a second, each living a second: 30 after half a second, and about 60 after that.
  check.equal(system:getBufferSize(), 256, "the buffer's size is the property's")
  check.frames(30)
  near(emitter:getCount(), 30, "30 particles after half a second", 2)
  check.frames(90)
  near(emitter:getCount(), 60, "as many die as are born after a second", 2)
  check.equal(fountain.components.probe.ends, 0, "an emitter that emits until stop never ends")

  -- In the world, the system is at its node, and turns its direction with the node.
  local x, y = system:getPosition()
  near(x, 40, "the system is at its node")
  near(y, 100, "the system is at its node")
  fountain.posX, fountain.rot = 60, 0.5
  check.frames(1)
  near((system:getPosition()), 60, "and follows it")
  near(system:getDirection(), -1.5708 + 0.5, "its direction turns with the node")

  -- A property that a script changes reaches the system in the next frame, a group's field and a list too.
  emitter.emission.rate = 0
  check.frames(70)
  check.equal(emitter:getCount(), 0, "a rate of 0 emits nothing")
  emitter.motion.speed.max = 150
  emitter.look.colors.stops[2].color = { 1, 0, 0, 1 }
  check.frames(1)
  check.equal(select(2, system:getSpeed()), 150, "a group's field that a script changes")
  local colors = { system:getColors() }
  check.equal(#colors, 8, "the gradient is read at LÖVE's 8 places of a particle's life")
  check.equal(colors[1], { 0.4, 0.7, 1, 1 }, "its first colour at the birth")
  check.equal(colors[8], { 1, 0, 0, 1 }, "and the stop's colour that a script changes at the end")
  near(colors[4][1], 0.4 + 0.6 * 3 / 7, "blended straight between the stops")
  -- the curve, times size, read at the same 8 places: a step holds its point's y until the next
  emitter.look.size = 2
  emitter.look.sizes[1].y, emitter.look.sizes[1].blend = 1, "steps"
  emitter.look.sizes[2].x, emitter.look.sizes[2].y = 0.5, 0.25
  emitter.look.sizes[3] = { x = 1, y = 0.25 }
  check.frames(1)
  local sizes = { system:getSizes() }
  check.equal(#sizes, 8, "the curve is read at 8 places")
  check.equal({ sizes[1], sizes[4], sizes[5], sizes[8] }, { 2, 2, 0.5, 0.5 }, "times size, held by a step")
  local image = love.graphics.newImage(love.image.newImageData(4, 4))
  emitter.image = image
  check.frames(1)
  check.equal(system:getTexture(), image, "and an image")

  -- A burst: no emission at its start, then 20 at once; its node is told when the last dies.
  local burst = assert(tree.find("Burst"))
  local bang = burst.components.particles.emitter
  check.equal(bang:getCount(), 0, "without autoPlay nothing is emitted")
  check.equal(burst.components.probe.ends, 0, "and an emitter that never emitted does not end")
  bang:emit(20)
  check.frames(1)
  check.equal(bang:getCount(), 20, "emit gives its particles at once")
  check.frames(40)
  check.equal(bang:getCount(), 0, "they live half a second")
  check.equal(burst.components.probe.ends, 1, "its node is told that they ended")
  check.frames(10)
  check.equal(burst.components.probe.ends, 1, "once")
  bang:emit(5)
  check.frames(40)
  check.equal(burst.components.probe.ends, 2, "and again after the next emit")

  -- A puff emits for half a second; by now its last particle has died, and its node was told.
  local puff = assert(tree.find("Puff"))
  check.equal(puff.components.probe.ends, 1, "an emitter's lifetime ends, and its node is told")
  check.equal(puff.components.particles.emitter:get():isActive(), false, "it emits no more")
  puff.components.particles.emitter:play()
  check.frames(6)
  check.ok(puff.components.particles.emitter:getCount() > 0, "play emits again")

  -- Its particles start everywhere in its node's shape, a rectangle around the node: LÖVE takes half its width and height. In the world
  -- the area lies where the shape does, so it turns and grows with the node.
  local area = assert(puff.components.particles.emitter:get())
  local function areaIs(distribution, x, y, dx, dy, angle, what)
    local kind, ax, ay, turned = area:getEmissionArea()
    local px, py = area:getPosition()
    check.equal(kind, distribution, what)
    near(px, x, what .. ": its middle's x")
    near(py, y, what .. ": its middle's y")
    near(ax, dx, what .. ": half its width")
    near(ay, dy, what .. ": half its height")
    near(turned, angle, what .. ": its angle")
  end
  areaIs("uniform", 120, 60, 10, 6, 0, "a rectangle")
  local shape = assert(puff.components.onlr.shape)
  shape.origin.x = 0
  check.frames(1)
  areaIs("uniform", 130, 60, 10, 6, 0, "a rectangle to the right of its node, as a script puts it")
  puff.rot, puff.sclX = math.pi / 2, 2
  check.frames(1)
  areaIs("uniform", 120, 80, 20, 6, math.pi / 2, "one of a node that is turned a quarter and twice as wide")
  puff.rot, puff.sclX = 0, 1
  shape.origin.x, shape.width = 20, 40
  puff.components.particles.emitter.area = "normal"
  check.frames(1)
  areaIs("normal", 120, 60, 10, 3, 0, "mostly in the middle, half of the half away")
  puff.components.particles.emitter.area = "border"
  check.frames(1)
  areaIs("borderrectangle", 120, 60, 20, 6, 0, "on the edge")
  puff.components.particles.emitter.area = "none"
  check.frames(1)
  areaIs("none", 120, 60, 0, 0, 0, "at the node")
  shape.kind = "line"
  check.frames(1)
  puff.components.particles.emitter.area = "uniform"
  check.fails(function()
    puff.components.particles.emitter:update(0)
  end, "particles.emitter on Puff starts its particles in a rectangle or a circle, and its node has an onlr.shape that is a line", "a line")
  puff.components.particles.emitter.area = "none"
  burst.components.particles.emitter.area = "uniform"
  check.fails(function()
    burst.components.particles.emitter:update(0)
  end, "and its node has no onlr.shape", "a script's area on a node without a shape")
  burst.components.particles.emitter.area = "none"

  -- In local space the system stays at the node's own place, on its circle's edge, and the node's transform moves it.
  local ring = assert(tree.find("Ring"))
  local system2 = assert(ring.components.particles.emitter:get())
  check.equal({ system2:getPosition() }, { 0, 0 }, "a local system stays at its node's own place")
  check.equal({ system2:getEmissionArea() }, { "borderellipse", 12, 12, 0, true }, "its particles start on the circle, and fly away from its middle")
  ring.components.onlr.shape.origin.x = 5
  check.frames(1)
  check.equal({ system2:getPosition() }, { -5, 0 }, "around the circle's middle")
  ring.components.onlr.shape.origin.x = 0

  -- A node turned off: its emitter stands still.
  local count = ring.components.particles.emitter:getCount()
  ring:setActive(false)
  check.frames(30)
  check.equal(ring.components.particles.emitter:getCount(), count, "a node turned off holds its particles")
  ring:setActive(true)

  -- The view of the running game shows the game's own particles: none before a burst, and those of the burst after it.
  local function seen()
    local canvas = love.graphics.newCanvas(64, 64, { dpiscale = 1 })
    love.graphics.push("all")
    love.graphics.setCanvas(canvas)
    love.graphics.clear(0, 0, 0, 0)
    love.graphics.origin()
    love.graphics.translate(32, 32)
    bang:drawEditor(false)
    love.graphics.pop()
    local data, count = canvas:newImageData(), 0
    data:mapPixel(function(_, _, r, g, b, a)
      count = count + (a > 0 and 1 or 0)
      return r, g, b, a
    end)
    return count
  end
  bang.space = "local"
  check.frames(1)
  check.equal({ bang:getCount(), seen() }, { 0, 0 }, "the running game's view shows no particles while there are none")
  bang:emit(20)
  check.frames(1)
  check.ok(seen() > 0, "and shows those of a burst")
  -- In a node file's view, where no component loads, it is a picture: the system after a particle's lifetime, made once.
  bang.system = nil
  check.ok(seen() > 0 and bang.shown:getCount() > 0, "the node view shows particles of an emitter that a script starts")

  -- Frames of a sprite sheet, cut by a grid as anim8.animation's is: a particle goes through them over its life, and
  -- LÖVE turns it around the middle of its frame.
  local sheet = assert(tree.find("Fountain")).components.particles.emitter
  sheet.image = love.graphics.newImage(love.image.newImageData(48, 16))
  sheet.frames.width, sheet.frames.height = 16, 16
  check.frames(1)
  local system = assert(sheet:get())
  local quads = system:getQuads()
  check.equal(#quads, 3, "a sheet of three frames in a row gives three")
  check.equal({ system:getOffset() }, { 8, 8 }, "and turns each particle around its frame's middle")
  sheet.frames.columns = "3-2"
  check.frames(1)
  quads = system:getQuads()
  check.equal({ #quads, (quads[1]:getViewport()) }, { 2, 32 }, "a range read backwards starts at its last column")
  sheet.frames.width, sheet.frames.columns = 0, ""
  check.frames(1)
  check.equal(#system:getQuads(), 0, "a frame's width of 0 is the whole image")
  sheet.frames.width, sheet.frames.rows = 16, "2"
  check.fails(function()
    sheet:update(0)
  end, "its rows 2 are not between 1 and 1", "a row that the image lacks")
  sheet.frames.width, sheet.frames.rows = 0, ""
  check.frames(1)

  -- Particle rotation pivot: centered by default (image or frame center), overridden when look.customOffset is true (DESIGN 11.6).
  check.equal({ system:getOffset() }, { 24, 8 }, "default offset centers on the 48x16 image")
  sheet.look.customOffset = true
  sheet.look.offset = { x = 2, y = 14 }
  check.frames(1)
  check.equal({ system:getOffset() }, { 2, 14 }, "customOffset applies look.offset in image pixels")
  sheet.frames.width, sheet.frames.height = 16, 16
  check.frames(1)
  check.equal({ system:getOffset() }, { 2, 14 }, "customOffset stays explicit across frame changes")
  sheet.look.customOffset = false
  check.frames(1)
  check.equal({ system:getOffset() }, { 8, 8 }, "disabling customOffset restores automatic frame center")
  sheet.frames.width, sheet.frames.height = 0, 0
  check.frames(1)
  check.equal({ system:getOffset() }, { 24, 8 }, "and image center when frames are cleared")
end)
