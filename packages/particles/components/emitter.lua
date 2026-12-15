-- The component type particles.emitter: one of LÖVE's particle systems, at its node.
-- Its properties are the system's settings, named as LÖVE's setters name them: emissionRate is setEmissionRate.
-- It makes the system, updates it each frame and draws it, which a game does by hand with love.graphics.newParticleSystem.
local onlr = require("onlr")

---One of LÖVE's particle systems, at its node.
---@class particles.emitter : onlr.Component
---@field private system love.ParticleSystem?
---@field private ended boolean? its node was told particlesEnd, and is not told again until it emits again
---@field private shown love.ParticleSystem? the node view's picture
---@field private undo love.Transform? the inverse of its node's place, kept to draw a world system
---@field private made table? the properties that the system was set from, to tell whether a script changed one
local Emitter = {}

-- A range, as LÖVE's setters take two numbers: each particle gets a value between min and max.
local function range(min, max, options, angle)
  return onlr.property.group({ min = onlr.property.number(min, { angle = angle }), max = onlr.property.number(max, { angle = angle }) }, options)
end

Emitter.image = onlr.property.image({ description = "The picture of each particle. Without one, a small white circle" })
Emitter.space = onlr.property.choice("world", {
  choices = { "world", "local" },
  description = "world: a particle stays where it was emitted, as smoke does. local: the particles move, turn and scale with the node",
})
Emitter.autoPlay = onlr.property.bool(true, { description = "It emits from its start. Without, a script calls play or emit" })
Emitter.bufferSize = onlr.property.integer(256, { min = 1, description = "The most particles that live at once" })
Emitter.insertMode = onlr.property.choice("top", { choices = { "top", "bottom", "random" }, description = "Where a new particle is drawn: over the others, under them, or among them" })

Emitter.emissionRate = onlr.property.number(20, { min = 0, description = "Particles a second", heading = "Emission" })
Emitter.emitterLifetime = onlr.property.number(-1, { description = "The seconds that it emits, after start. -1 emits until stop" })
Emitter.particleLifetime = range(1, 1, { description = "The seconds that each particle lives" })
Emitter.emissionArea = onlr.property.group({
  distribution = onlr.property.choice("none", { choices = { "none", "uniform", "normal", "ellipse", "borderellipse", "borderrectangle" } }),
  dx = onlr.property.number(0, { min = 0, when = { distribution = { ["not"] = "none" } } }),
  dy = onlr.property.number(0, { min = 0, when = { distribution = { ["not"] = "none" } } }),
  angle = onlr.property.number(0, { angle = true, when = { distribution = { ["not"] = "none" } } }),
  directionRelativeToCenter = onlr.property.bool(false, { when = { distribution = { ["not"] = "none" } } }),
}, { description = "Where particles start around the node: none is at its place; dx and dy are the area's half width and half height" })

Emitter.direction = onlr.property.number(0, { angle = true, description = "Clockwise from the right", heading = "Motion" })
Emitter.spread = onlr.property.number(0, { min = 0, angle = true, description = "The angle around direction that particles leave in" })
Emitter.speed = range(0, 0, { description = "Pixels a second" })
Emitter.linearAcceleration = onlr.property.group({ min = onlr.property.vector(0, 0), max = onlr.property.vector(0, 0) }, { description = "Pixels a second, each second, such as gravity" })
Emitter.radialAcceleration = range(0, 0, { description = "Away from the emitter" })
Emitter.tangentialAcceleration = range(0, 0, { description = "Around the emitter" })
Emitter.linearDamping = range(0, 0)

Emitter.size = onlr.property.number(1, {
  min = 0, heading = "Look", label = "Size multiplier", description = "Size over time is multiplied by it: a particle's image's scale where that curve is at 1. A script's size",
})
-- the curve's grid has a line at each of the 8 places where LÖVE reads it
Emitter.sizes = onlr.property.curve({ { x = 0, y = 1 }, { x = 1, y = 1 } }, {
  label = "Size over time", columns = 7,
  description = "A particle's size over its life, from its birth at the left to its end at the right, times Size multiplier. LÖVE reads it at the grid's 8 lines and blends straight between them. A script's sizes",
})
Emitter.sizeVariation = onlr.property.number(0, { min = 0, max = 1, description = "How much of Size over time each particle may skip: 0 goes through all of it, 1 a random part" })
Emitter.colors = onlr.property.gradient({ { position = 0, color = { 1, 1, 1, 1 } }, { position = 1, color = { 1, 1, 1, 1 } } }, {
  label = "Color over time",
  description = "A particle's colour and alpha over its life, from its birth at the left to its end at the right. LÖVE reads it at 8 even places and blends straight between them. A script's colors",
})
Emitter.rotation = range(0, 0, { description = "Each particle's angle at its start" }, true)
Emitter.spin = range(0, 0, { description = "Degrees a second" }, true)
Emitter.spinVariation = onlr.property.number(0, { min = 0, max = 1 })
Emitter.relativeRotation = onlr.property.bool(false, { description = "A particle turns to the way it moves" })

---The frames of a sprite sheet, cut by a grid as anim8.animation's is (DESIGN 11.5): a particle goes through them over its life.
Emitter.frameWidth = onlr.property.integer(0, {
  min = 0, heading = "Frames", description = "A frame's width, in the image's pixels: 0 is the whole image, one frame",
})
Emitter.frameHeight = onlr.property.integer(0, { min = 0, when = { frameWidth = { min = 1 } }, description = "A frame's height, in the image's pixels: 0 is the whole image" })
Emitter.columns = onlr.property.string("", { when = { frameWidth = { min = 1 } }, description = "The columns of the grid that it takes: 3, 1-4, or 4-1 backwards. Empty is every column" })
Emitter.rows = onlr.property.string("", { when = { frameWidth = { min = 1 } }, description = "The rows of the grid that it takes. Empty is every row. The frames go row by row" })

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
  if self.frameWidth == 0 or self.frameHeight == 0 then
    return frames
  end
  local image = self.image or dotImage()
  local iw, ih = image:getDimensions()
  local c1, c2, cs = span(self.columns, math.floor(iw / self.frameWidth), "columns")
  local r1, r2, rs = span(self.rows, math.floor(ih / self.frameHeight), "rows")
  for row = r1, r2, rs do
    for column = c1, c2, cs do
      frames[#frames + 1] = love.graphics.newQuad((column - 1) * self.frameWidth, (row - 1) * self.frameHeight,
        self.frameWidth, self.frameHeight, iw, ih)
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
  system:setBufferSize(self.bufferSize)
  system:setInsertMode(self.insertMode)
  system:setEmissionRate(self.emissionRate)
  system:setEmitterLifetime(self.emitterLifetime)
  system:setParticleLifetime(self.particleLifetime.min, self.particleLifetime.max)
  local area = self.emissionArea
  system:setEmissionArea(area.distribution, area.dx, area.dy, area.angle, area.directionRelativeToCenter)
  system:setDirection(self.direction)
  system:setSpread(self.spread)
  system:setSpeed(self.speed.min, self.speed.max)
  local a = self.linearAcceleration
  system:setLinearAcceleration(a.min.x, a.min.y, a.max.x, a.max.y)
  system:setRadialAcceleration(self.radialAcceleration.min, self.radialAcceleration.max)
  system:setTangentialAcceleration(self.tangentialAcceleration.min, self.tangentialAcceleration.max)
  system:setLinearDamping(self.linearDamping.min, self.linearDamping.max)
  -- the curve and the ramp read at LÖVE's 8 even places of a particle's life, between which LÖVE blends straight (DESIGN 11.6)
  for i = 0, SAMPLES - 1 do
    local t = i / (SAMPLES - 1)
    sizes[i + 1] = self.size * self.sizes:at(t)
    local r, g, b, a = self.colors:at(t)
    colors[i * 4 + 1], colors[i * 4 + 2], colors[i * 4 + 3], colors[i * 4 + 4] = r, g, b, a
  end
  system:setSizes(unpack(sizes))
  system:setSizeVariation(self.sizeVariation)
  system:setColors(unpack(colors))
  system:setRotation(self.rotation.min, self.rotation.max)
  system:setSpin(self.spin.min, self.spin.max)
  system:setSpinVariation(self.spinVariation)
  system:setRelativeRotation(self.relativeRotation)
  system:setQuads(framesOf(self))
end

-- The properties that the system is set from: a script that changes one changes the system (DESIGN 11.6).
local SET_FROM = {
  "image", "space", "bufferSize", "insertMode", "emissionRate", "emitterLifetime", "particleLifetime", "emissionArea", "direction",
  "spread", "speed", "linearAcceleration", "radialAcceleration", "tangentialAcceleration", "linearDamping", "size", "sizes", "sizeVariation",
  "colors", "rotation", "spin", "spinVariation", "relativeRotation", "frameWidth", "frameHeight", "columns", "rows",
}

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

-- Puts a world system at its node, and turns its direction with the node. LÖVE spreads the particles that a frame
-- emits along the way from the last place to this one, so a fast node leaves a line, not dots.
function Emitter:_follow(jump)
  local x, y, angle = placeOf(self.node)
  if jump then
    self.system:setPosition(x, y)
  else
    self.system:moveTo(x, y)
  end
  self.system:setDirection(self.direction + angle)
end

function Emitter:load()
  self.system = newSystem(self)
  self:_keep()
  if self.space == "world" then
    self:_follow(true)
  end
  if self.autoPlay then
    self.system:start()
  else
    self.system:stop()
    self.ended = true
  end
end

-- Sets the system's settings again when a script changed a property since: emitter.emissionRate = 50. The particles that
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
      if self.space == "world" then
        self:_follow(true)
      else
        system:setPosition(0, 0)
      end
      return
    end
  end
end

-- Not called by the engine: scripts call these. They are LÖVE's own, on the system.

--- Emits for emitterLifetime from now. It is not named start, which the engine calls at a component's start (6.4). Its node is told particlesEnd() when that ends and the last particle dies.
function Emitter:play()
  self:_fresh()
  self.ended = false
  assert(self.system):start()
end

--- Emits no more. The particles that live go on.
function Emitter:stop()
  assert(self.system):stop()
end

-- Emits a number of particles at once, as an explosion does, also when it is stopped.
---@param count integer
function Emitter:emit(count)
  self.ended = false
  local system = assert(self.system)
  self:_fresh()
  if self.space == "world" then
    self:_follow(true)
  end
  -- LÖVE's emit does nothing while the system is stopped, so a stopped one runs for the moment of the emit.
  if system:isActive() then
    system:emit(count)
  else
    system:start()
    system:emit(count)
    system:stop()
  end
end

--- Removes every particle, and starts the emitter's time again.
function Emitter:reset()
  assert(self.system):reset()
end

-- The particles that live.
---@return integer
function Emitter:getCount()
  return self.system and self.system:getCount() or 0
end

-- LÖVE's particle system, for all of LÖVE's own functions on it, such as setQuads.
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
  if self.space == "world" then
    self:_follow(false)
  end
  system:update(dt)
  if not self.ended and not system:isActive() and system:getCount() == 0 then
    self.ended = true
    self.node:send("particlesEnd")
  end
end

-- After it or its node was turned off, the emitter goes on from its node's place, with no line from where it was.
function Emitter:enable()
  if self.system and self.space == "world" then
    self:_follow(true)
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

-- The node view shows a still picture: the system as it is after it has run for its particles' lifetime, made once
-- and kept, so it is made again only when a value changes (DESIGN 6.5). It is drawn at the node, also for a world system.
function Emitter:drawEditor()
  if not self.shown then
    local system = newSystem(self)
    system:start()
    local seconds = math.min(math.max(self.particleLifetime.min, self.particleLifetime.max), 5)
    if self.emitterLifetime >= 0 then
      seconds = math.min(seconds, self.emitterLifetime)
    end
    local step = 1 / 30
    for _ = 1, math.ceil(seconds / step) do
      system:update(step)
    end
    self.shown = system
  end
  love.graphics.draw(self.shown)
end

-- The emitter's place and its emission area, which only the editor shows (DESIGN 6.5).
function Emitter:drawMarks(chosen)
  love.graphics.setColor(0.6, 0.9, 1, chosen and 1 or 0.5)
  love.graphics.line(-6, 0, 6, 0)
  love.graphics.line(0, -6, 0, 6)
  local area = self.emissionArea
  if area.distribution ~= "none" then
    love.graphics.rotate(area.angle)
    if area.distribution == "ellipse" or area.distribution == "borderellipse" or area.distribution == "normal" then
      love.graphics.ellipse("line", 0, 0, area.dx, area.dy)
    else
      love.graphics.rectangle("line", -area.dx, -area.dy, area.dx * 2, area.dy * 2)
    end
  end
end

-- The emission area, or a small square at the node, for choosing it in the node view.
-- In the node view: a changed value makes the picture again (DESIGN 6.5).
function Emitter:loadEditor()
  self.shown = nil
end

-- In the node view, while its node is chosen (DESIGN 6.5): the picture goes on emitting, as the game does.
function Emitter:updateEditor(dt)
  if self.shown then
    self.shown:update(dt)
  end
end

function Emitter:bounds()
  local area = self.emissionArea
  local w, h = math.max(area.dx, 8), math.max(area.dy, 8)
  return -w, -h, w * 2, h * 2
end

return Emitter
