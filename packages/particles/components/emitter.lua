-- The component type particles.emitter: one of LÖVE's particle systems, at its node (DESIGN 11.6).
-- Its properties are the system's settings, named as LÖVE's setters name them. Its particles start at its node, or in its node's
-- onlr.shape, as the node has one outline, which the user sizes once.
-- It makes the system, updates it each frame and draws it, which a game does by hand with love.graphics.newParticleSystem.
local onlr = require("onlr")

---2D particle emitter.
---@class particles.emitter : onlr.Component
---@field private system love.ParticleSystem?
---@field private ended boolean? its node was told particlesEnd, and is not told again until it emits again
---@field private shown love.ParticleSystem? the node view's picture
---@field private undo love.Transform? the inverse of its node's place, kept to draw a world system
---@field private made table? the properties that the system was set from, to tell whether a script changed one
local Emitter = {}

Emitter.description = "2D particle emitter."

-- the outline that its particles start in
Emitter.needs = { { "onlr.shape", when = { area = { ["not"] = "none" } } } }

-- A range, as LÖVE's setters take two numbers: each particle gets a value between min and max.
local function range(min, max, options, angle)
  return onlr.property.group({
    min = onlr.property.number(min, { angle = angle, description = "The least that a particle gets" }),
    max = onlr.property.number(max, { angle = angle, description = "The most that a particle gets" }),
  }, options)
end

Emitter.image = onlr.property.image({ description = "Particle texture image (uses a small white circle if empty)" })
Emitter.space = onlr.property.choice("world", {
  choices = { "world", "local" },
  description = "Simulation space: world leaves particles behind, local moves them with the node",
})
Emitter.autoPlay = onlr.property.bool(true, { description = "Start emitting automatically when loaded" })
Emitter.bufferSize = onlr.property.integer(256, { min = 1, description = "Maximum active particles" })
Emitter.insertMode = onlr.property.choice("top", { choices = { "top", "bottom", "random" }, description = "Draw order when spawning new particles" })
Emitter.area = onlr.property.choice("none", {
  choices = { "none", "uniform", "normal", "border" },
  description = "Where particles start: at the node (none), or in its onlr.shape: everywhere (uniform), mostly in the middle (normal) or on its edge (border)",
})
Emitter.directionRelativeToCenter = onlr.property.bool(false, {
  when = { area = { ["not"] = "none" } },
  description = "Particles fly away from the middle of the shape, turned by Direction",
})

---Emission timing and rate.
Emitter.emission = onlr.property.group({
  rate = onlr.property.number(20, { min = 0, description = "Emission rate in particles per second" }),
  lifetime = onlr.property.number(-1, { description = "Emission duration in seconds (-1 for continuous)" }),
  particleLifetime = range(1, 1, { description = "Particle lifetime range in seconds" }),
}, { description = "Emission timing and rate." })

---Direction, speed, acceleration, and damping.
Emitter.motion = onlr.property.group({
  direction = onlr.property.number(0, { angle = true, description = "Emission direction in degrees (0 = right, clockwise)" }),
  spread = onlr.property.number(0, { min = 0, angle = true, description = "Emission spread cone angle in degrees" }),
  speed = range(0, 0, { description = "Initial speed range in pixels per second" }),
  linearAcceleration = onlr.property.group({
    min = onlr.property.vector(0, 0, { description = "Minimum X and Y acceleration" }),
    max = onlr.property.vector(0, 0, { description = "Maximum X and Y acceleration" }),
  }, { description = "Constant linear acceleration (such as gravity)" }),
  radialAcceleration = range(0, 0, { description = "Radial acceleration outward from the emitter" }),
  tangentialAcceleration = range(0, 0, { description = "Tangential acceleration around the emitter" }),
  linearDamping = range(0, 0, { description = "Slowdown applied to particle velocity over time" }),
}, { description = "Direction, speed, acceleration, and damping." })

---Size, colour, rotation, and spin over particle lifetime.
Emitter.look = onlr.property.group({
  size = onlr.property.number(1, { min = 0, description = "Base scale multiplier applied to the sizes curve" }),
  -- the curve's grid has a line at each of the 8 places where LÖVE reads it
  sizes = onlr.property.curve({ { x = 0, y = 1 }, { x = 1, y = 1 } }, {
    columns = 7,
    description = "Particle size multiplier over lifetime (sampled at 8 points)",
  }),
  sizeVariation = onlr.property.number(0, { min = 0, max = 1, description = "Random size variation across particles (0..1)" }),
  colors = onlr.property.gradient({ { position = 0, color = { 1, 1, 1, 1 } }, { position = 1, color = { 1, 1, 1, 1 } } }, {
    description = "Particle color and alpha over lifetime (sampled at 8 stops)",
  }),
  rotation = range(0, 0, { description = "Initial rotation range in degrees" }, true),
  spin = range(0, 0, { description = "Spin speed range in degrees per second" }, true),
  spinVariation = onlr.property.number(0, { min = 0, max = 1, description = "Random spin variation across particles (0..1)" }),
  relativeRotation = onlr.property.bool(false, { description = "Align particle rotation to movement direction" }),
  customOffset = onlr.property.bool(false, { description = "Use a custom rotation pivot instead of the image or frame center" }),
  offset = onlr.property.vector(0, 0, {
    when = { customOffset = true },
    description = "Rotation pivot in pixels from the top-left of the image or frame",
  }),
}, { description = "Size, color, rotation, and spin over particle lifetime." })

---Sprite-sheet frame settings (optional).
Emitter.frames = onlr.property.group({
  width = onlr.property.integer(0, { min = 0, description = "Frame width in pixels (0 uses the full image)" }),
  height = onlr.property.integer(0, { min = 0, when = { width = { min = 1 } }, description = "Frame height in pixels (0 uses the full image)" }),
  columns = onlr.property.string("", { when = { width = { min = 1 } }, description = "Grid column or range (such as 3, 1-4, or 4-1); leave empty for all columns" }),
  rows = onlr.property.string("", { when = { width = { min = 1 } }, description = "Grid row or range (such as 1, 1-3, or 3-1); leave empty for all rows" }),
}, { description = "Sprite-sheet frame settings (optional)." })

-- The picture of a particle without an image: a white circle, made once and shared.
local dot
local function dotImage()
  if not dot then
    local data = love.image.newImageData(8, 8)
    data:mapPixel(function(x, y)
      local inside = (x + 0.5 - 4) ^ 2 + (y + 0.5 - 4) ^ 2 <= 16
      return 1, 1, 1, inside and 1 or 0
    end)
    dot = love.graphics.newImage(data)
  end
  return dot
end

-- A range of the grid as a first, a last and a step: "3", "1-4", "4-1", or empty, which is 1 to count.
local function span(text, count, what)
  local trimmed = text:gsub("%s", "")
  if trimmed == "" then
    return 1, count, 1
  end
  local first, last = trimmed:match("^(%d+)%-(%d+)$")
  first, last = tonumber(first or trimmed), tonumber(last or trimmed)
  if not first or not last or first < 1 or last < 1 or first > count or last > count then
    error(("particles.emitter: its %s %s are not between 1 and %d"):format(what, text, count), 0)
  end
  return first, last, first <= last and 1 or -1
end

-- The frames of the image, cut by the grid, row by row, as LÖVE's quads: none without a frame's size.
---@param self particles.emitter
local function framesOf(self)
  local frames = {}
  local f = self.frames
  if f.width == 0 or f.height == 0 then
    return frames
  end
  local image = self.image or dotImage()
  local iw, ih = image:getDimensions()
  local c1, c2, cs = span(f.columns, math.floor(iw / f.width), "columns")
  local r1, r2, rs = span(f.rows, math.floor(ih / f.height), "rows")
  for row = r1, r2, rs do
    for column = c1, c2, cs do
      frames[#frames + 1] = love.graphics.newQuad((column - 1) * f.width, (row - 1) * f.height,
        f.width, f.height, iw, ih)
    end
  end
  return frames
end

-- How many sizes and colours LÖVE's system takes, which it spreads evenly over a particle's life, and the lists that hold them, kept
-- so setting a system makes no garbage
local SAMPLES = 8
local sizes, colors = {}, {}

-- Sets a system's settings from the properties.
---@param self particles.emitter
---@param system love.ParticleSystem
local function settle(self, system)
  local em, mo, lk = self.emission, self.motion, self.look
  system:setBufferSize(self.bufferSize)
  system:setInsertMode(self.insertMode)
  system:setEmissionRate(em.rate)
  system:setEmitterLifetime(em.lifetime)
  system:setParticleLifetime(em.particleLifetime.min, em.particleLifetime.max)
  system:setDirection(mo.direction)
  system:setSpread(mo.spread)
  system:setSpeed(mo.speed.min, mo.speed.max)
  local a = mo.linearAcceleration
  system:setLinearAcceleration(a.min.x, a.min.y, a.max.x, a.max.y)
  system:setRadialAcceleration(mo.radialAcceleration.min, mo.radialAcceleration.max)
  system:setTangentialAcceleration(mo.tangentialAcceleration.min, mo.tangentialAcceleration.max)
  system:setLinearDamping(mo.linearDamping.min, mo.linearDamping.max)
  -- the curve and the ramp read at LÖVE's 8 even places of a particle's life, between which LÖVE blends straight (DESIGN 11.6)
  for i = 0, SAMPLES - 1 do
    local t = i / (SAMPLES - 1)
    sizes[i + 1] = lk.size * lk.sizes:at(t)
    local r, g, b, alpha = lk.colors:at(t)
    colors[i * 4 + 1], colors[i * 4 + 2], colors[i * 4 + 3], colors[i * 4 + 4] = r, g, b, alpha
  end
  system:setSizes(unpack(sizes))
  system:setSizeVariation(lk.sizeVariation)
  system:setColors(unpack(colors))
  system:setRotation(lk.rotation.min, lk.rotation.max)
  system:setSpin(lk.spin.min, lk.spin.max)
  system:setSpinVariation(lk.spinVariation)
  system:setRelativeRotation(lk.relativeRotation)
  system:setQuads(framesOf(self))
  if lk.customOffset then
    system:setOffset(lk.offset.x, lk.offset.y)
  else
    local f = self.frames
    local w, h
    if f.width > 0 and f.height > 0 then
      w, h = f.width, f.height
    else
      w, h = (self.image or dotImage()):getDimensions()
    end
    system:setOffset(w * 0.5, h * 0.5)
  end
end

-- The properties that the system is set from: a script that changes one changes the system (DESIGN 11.6).
local SET_FROM = { "image", "space", "bufferSize", "insertMode", "emission", "motion", "look", "frames" }

-- A copy of a property's value, to tell later whether a script changed it.
local function copy(value)
  if type(value) ~= "table" then
    return value
  end
  local result = {}
  for k, v in pairs(value) do
    result[k] = copy(v)
  end
  return result
end

-- Whether a value is as its copy: it makes no garbage, as it runs each frame.
local function same(value, kept)
  if type(value) ~= "table" or type(kept) ~= "table" then
    return value == kept
  end
  for k, v in pairs(value) do
    if not same(v, kept[k]) then
      return false
    end
  end
  for k in pairs(kept) do
    if value[k] == nil then
      return false
    end
  end
  return true
end

-- Keeps what the system was set from.
function Emitter:_keep()
  self.made = self.made or {}
  for _, name in ipairs(SET_FROM) do
    self.made[name] = copy(self[name])
  end
end

local function newSystem(self)
  local system = love.graphics.newParticleSystem(self.image or dotImage(), self.bufferSize)
  settle(self, system)
  return system
end

-- The node's place, its angle, and its place in the world as a LÖVE transform, from the engine's public functions.
local function placeOf(node)
  local ox, oy = node:toWorld(0, 0)
  local xx, xy = node:toWorld(1, 0)
  local yx, yy = node:toWorld(0, 1)
  return ox, oy, math.atan2(xy - oy, xx - ox), xx - ox, xy - oy, yx - ox, yy - oy
end

-- LÖVE's name for how the particles start in a shape of each kind.
local DISTRIBUTIONS = {
  rectangle = { uniform = "uniform", normal = "normal", border = "borderrectangle" },
  circle = { uniform = "ellipse", normal = "normal", border = "borderellipse" },
}

-- Where the particles start, in the node's space: LÖVE's distribution, the middle, and half the width and the height, as LÖVE takes
-- them. It reads the shape's values without its outline's tables, as it runs each frame.
---@param self particles.emitter
---@return love.AreaSpreadDistribution distribution, number x, number y, number dx, number dy
local function areaOf(self)
  if self.area == "none" then
    return "none", 0, 0, 0, 0
  end
  local shape = self.node.components.onlr.shape
  local names = shape and DISTRIBUTIONS[shape.kind]
  if not shape or not names then
    error(("particles.emitter on %s starts its particles in a rectangle or a circle, and its node has %s"):format(self.node.name,
      shape and "an onlr.shape that is a " .. shape.kind or "no onlr.shape"), 0)
  end
  local x, y, dx, dy = -shape.origin.x, -shape.origin.y, shape.radius, shape.radius
  if shape.kind == "rectangle" then
    dx, dy = shape.width / 2, shape.height / 2
    x, y = x + dx, y + dy
  end
  if self.area == "normal" then
    -- LÖVE's normal takes the deviation: with half of the half, 19 of 20 start inside the shape along each axis
    dx, dy = dx / 2, dy / 2
  end
  return names[self.area], x, y, dx, dy
end

-- Puts a system at its node, with its area in the node's shape. One in the world takes the node's place there, and its direction and its
-- area turn with the node, and the area grows with it. LÖVE spreads the particles that a frame emits along the way from the last place
-- to this one, so a fast node leaves a line, not dots; a jump leaves none.
---@param self particles.emitter
---@param system love.ParticleSystem
---@param world boolean
---@param jump boolean
local function place(self, system, world, jump)
  local distribution, x, y, dx, dy = areaOf(self)
  local angle = 0
  if world then
    local ox, oy, turned, ax, ay, bx, by = placeOf(self.node)
    x, y, angle = ox + x * ax + y * bx, oy + x * ay + y * by, turned
    dx, dy = dx * math.sqrt(ax * ax + ay * ay), dy * math.sqrt(bx * bx + by * by)
    system:setDirection(self.motion.direction + angle)
  end
  system:setEmissionArea(distribution, dx, dy, angle, self.directionRelativeToCenter)
  if jump then
    system:setPosition(x, y)
  else
    system:moveTo(x, y)
  end
end

-- The game's own system, where the property space says.
function Emitter:_place(jump)
  place(self, assert(self.system), self.space == "world", jump)
end

function Emitter:load()
  self.system = newSystem(self)
  self:_keep()
  self:_place(true)
  if self.autoPlay then
    self.system:start()
  else
    self.system:stop()
    self.ended = true
  end
end

-- Sets the system's settings again when a script changed a property since: emitter.emission.rate = 50. The particles that
-- live keep what they had.
function Emitter:_fresh()
  local made = self.made
  if not made then
    return
  end
  for _, name in ipairs(SET_FROM) do
    if not same(self[name], made[name]) then
      local system = assert(self.system)
      system:setTexture(self.image or dotImage())
      settle(self, system)
      self:_keep()
      self:_place(true)
      return
    end
  end
end

-- Not called by the engine: scripts call these. They are LÖVE's own, on the system.

--- Start emitting particles.
function Emitter:play()
  self:_fresh()
  self.ended = false
  assert(self.system):start()
end

--- Stop emitting new particles while existing ones finish.
function Emitter:stop()
  assert(self.system):stop()
end

---Emits a number of particles at once, as an explosion does, also while it is stopped.
---@param count integer Number of particles to emit immediately
function Emitter:emit(count)
  self.ended = false
  local system = assert(self.system)
  self:_fresh()
  self:_place(true)
  -- LÖVE's emit does nothing while the system is stopped, so a stopped one runs for the moment of the emit.
  if system:isActive() then
    system:emit(count)
  else
    system:start()
    system:emit(count)
    system:stop()
  end
end

--- Clear all active particles and reset the emitter timer.
function Emitter:reset()
  assert(self.system):reset()
end

---How many particles are alive.
---@return integer
function Emitter:getCount()
  return self.system and self.system:getCount() or 0
end

---LÖVE's ParticleSystem, for LÖVE's own functions on it, such as setQuads.
---@return love.ParticleSystem?
function Emitter:get()
  return self.system
end

function Emitter:update(dt)
  local system = self.system
  if not system then
    return
  end
  self:_fresh()
  -- also where the node stands still, as a script may size its shape
  self:_place(false)
  system:update(dt)
  if not self.ended and not system:isActive() and system:getCount() == 0 then
    self.ended = true
    self.node:send("particlesEnd")
  end
end

-- After it or its node was turned off, the emitter goes on from its node's place, with no line from where it was.
function Emitter:enable()
  if self.system then
    self:_place(true)
  end
end

function Emitter:draw()
  local system = self.system
  if not system then
    return
  end
  if self.space == "world" then
    -- The engine draws at the node's place; a world system's particles are at their places in the world, so the
    -- node's own transform is undone, and what is above it, such as a camera, stays.
    local ox, oy, _, ax, ay, bx, by = placeOf(self.node)
    local det = ax * by - bx * ay
    if det == 0 then
      return
    end
    local ia, ib, ic, id = by / det, -bx / det, -ay / det, ax / det
    self.undo = self.undo or love.math.newTransform()
    self.undo:setMatrix(ia, ib, 0, -(ia * ox + ib * oy), ic, id, 0, -(ic * ox + id * oy), 0, 0, 1, 0, 0, 0, 0, 1)
    love.graphics.push()
    love.graphics.applyTransform(self.undo)
    love.graphics.draw(system)
    love.graphics.pop()
  else
    love.graphics.draw(system)
  end
end

-- The node view of a file shows a still picture: the system as it is after it has run for its particles' lifetime, made once
-- and kept, so it is made again only when a value changes (DESIGN 6.5). It is drawn at the node, also for a world system. The view of the
-- running game shows the game's own particles (DESIGN 12.6).
-- Returns the pre-warmed particle system used in the node view preview (shared with shadows.particles).
---@return love.ParticleSystem
function Emitter:_previewSystem()
  if not self.shown then
    local system = newSystem(self)
    place(self, system, false, true)
    system:start()
    local em = self.emission
    local seconds = math.min(math.max(em.particleLifetime.min, em.particleLifetime.max), 5)
    if em.lifetime >= 0 then
      seconds = math.min(seconds, em.lifetime)
    end
    local step = 1 / 30
    for _ = 1, math.ceil(seconds / step) do
      system:update(step)
    end
    self.shown = system
  end
  return self.shown
end

function Emitter:drawEditor()
  if self.system then
    return self:draw()
  end
  love.graphics.draw(self:_previewSystem())
end

-- The emitter's place, which only the editor shows (DESIGN 6.5). Its area is its node's onlr.shape, which draws its own outline.
function Emitter:drawMarks(chosen)
  love.graphics.setColor(0.6, 0.9, 1, chosen and 1 or 0.5)
  love.graphics.line(-6, 0, 6, 0)
  love.graphics.line(0, -6, 0, 6)
end

-- In the node view: a changed value of the node's components makes the picture again, the shape's too (DESIGN 6.5).
function Emitter:loadEditor()
  self.shown = nil
end

-- In the node view, while its node is chosen (DESIGN 6.5): the picture goes on emitting, as the game does.
function Emitter:updateEditor(dt)
  if self.shown then
    self.shown:update(dt)
  end
end

-- A small square at the node, for choosing it in the node view. With an area there is its node's onlr.shape to choose, whose bounds are
-- the area's.
function Emitter:bounds()
  if self.area == "none" then
    return -8, -8, 16, 16
  end
end

-- Conservative draw bounds in local space so particles that fly past the node's shape stay visible when the shape leaves the view
-- (DESIGN 6.5, 11.6, 12.4). A running world-space emitter returns nil (uncullable) because its trails stay behind in the world.
function Emitter:drawBounds()
  if self.system and self.space == "world" then
    return nil
  end
  local ax, ay, hx, hy = 0, 0, 0, 0
  if self.area ~= "none" then
    local ok, _, x, y, dx, dy = pcall(areaOf, self)
    if not ok then
      return nil
    end
    local factor = self.area == "normal" and 4 or 1
    ax, ay, hx, hy = x, y, dx * factor, dy * factor
  end
  local em, mo, lk = self.emission, self.motion, self.look
  local T = math.max(0, em.particleLifetime.min, em.particleLifetime.max)
  local v = math.max(math.abs(mo.speed.min), math.abs(mo.speed.max))
  local la = mo.linearAcceleration
  local minAx = math.min(0, la.min.x, la.max.x)
  local maxAx = math.max(0, la.min.x, la.max.x)
  local minAy = math.min(0, la.min.y, la.max.y)
  local maxAy = math.max(0, la.min.y, la.max.y)
  local accRT = math.max(math.abs(mo.radialAcceleration.min), math.abs(mo.radialAcceleration.max))
    + math.max(math.abs(mo.tangentialAcceleration.min), math.abs(mo.tangentialAcceleration.max))
  local fw, fh
  if self.frames.width > 0 and self.frames.height > 0 then
    fw, fh = self.frames.width, self.frames.height
  else
    fw, fh = (self.image or dotImage()):getDimensions()
  end
  local maxScale = 0
  for i = 0, SAMPLES - 1 do
    maxScale = math.max(maxScale, math.abs(lk.size * lk.sizes:at(i / (SAMPLES - 1))))
  end
  local radius
  if lk.customOffset then
    local rx = math.max(math.abs(lk.offset.x), math.abs(fw - lk.offset.x))
    local ry = math.max(math.abs(lk.offset.y), math.abs(fh - lk.offset.y))
    radius = maxScale * math.sqrt(rx * rx + ry * ry)
  else
    radius = maxScale * 0.5 * math.sqrt(fw * fw + fh * fh)
  end
  local spread = v * T + 0.5 * accRT * T * T + radius
  local x1 = ax - hx - spread + 0.5 * minAx * T * T
  local x2 = ax + hx + spread + 0.5 * maxAx * T * T
  local y1 = ay - hy - spread + 0.5 * minAy * T * T
  local y2 = ay + hy + spread + 0.5 * maxAy * T * T
  return x1, y1, x2 - x1, y2 - y1
end

return Emitter
