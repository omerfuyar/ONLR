-- The component type shadows.particles: illuminates a shadows.world using its node's particles.emitter,
-- wrapping Shädows' ParticleLight for both local and world simulation spaces (DESIGN 11.14).
local onlr = require("onlr")
require("shadows")
local ParticleLight = require("shadows.ParticleLight")
local find = require("shadows.find")

---Dynamic light emitted by this node's particles.emitter inside the shadows.world above.
---@class shadows.particles : onlr.Component
---@field radius number
---@field color number[]
---@field height number
---@field blur boolean
---@field sizeRadius number
---@field layer string
---@field private world shadows.world?
---@field private light table? Shädows' ParticleLight
---@field private given table? cached layer and version
local ParticlesLight = {}

ParticlesLight.description = "Illuminates a shadows.world using this node's particles.emitter."
ParticlesLight.needs = { "particles.emitter", { "shadows.world", where = "above" } }

ParticlesLight.radius = onlr.property.number(200, { min = 1, description = "Range of the light canvas around the node in pixels, scaled with the node" })
ParticlesLight.color = onlr.property.color({ 1, 1, 1, 1 }, { description = "Light color and brightness (alpha) multiplied over particles" })
ParticlesLight.height = onlr.property.number(40, { min = 1, description = "Light elevation in pixels above the 2D plane for normal-map shading" })
ParticlesLight.blur = onlr.property.bool(true, { description = "Soften shadow edges" })
ParticlesLight.sizeRadius = onlr.property.number(10, { min = 0, when = { blur = true }, description = "Size of the light source for edge softening" })
ParticlesLight.layer = onlr.property.string("default", {
  pick = "layer",
  description = "Light layer from manifest.lua",
})

function ParticlesLight:_layerMask()
  local layer = self.layer
  if not onlr.layers.has(layer) then
    error(("shadows.particles on %s: unknown layer %q (declared layers: %s)"):format(
      self.node.name, tostring(layer), table.concat(onlr.layers.list(), ", ")), 0)
  end
  return onlr.layers.mask("shadows", layer)
end

-- Returns the active ParticleSystem for runtime or node-view preview.
---@return love.ParticleSystem?
function ParticlesLight:_system()
  local parts = rawget(self.node.components, "particles")
  local emitter = parts and rawget(parts, "emitter")
  if not emitter or not emitter:isEnabled() then
    return nil
  end
  return emitter:get() or (emitter._previewSystem and emitter:_previewSystem())
end

-- Draws the particle system into the light canvas at exact world coordinates for both world-space and local-space emitters.
---@param self shadows.particles
---@param light table
local function bindDrawLight(self, light)
  local xf
  light.DrawLight = function(pl)
    love.graphics.clear(0, 0, 0, 1)
    local ps = pl.ParticleSystem
    if not ps then
      return
    end
    love.graphics.setBlendMode("add", "alphamultiply")
    love.graphics.setColor(pl.R, pl.G, pl.B, pl.A)
    local parts = rawget(self.node.components, "particles")
    local emitter = parts and rawget(parts, "emitter")
    -- In preview (emitter:get() == nil), particles.emitter simulates its preview system in local space even when space == "world".
    local isWorld = emitter and emitter.space == "world" and emitter:get() ~= nil
    if isWorld then
      local lx, ly = pl:GetPosition()
      love.graphics.draw(ps, pl.Radius - lx, pl.Radius - ly)
    else
      local ox, oy = self.node:toWorld(0, 0)
      local xx, xy = self.node:toWorld(1, 0)
      local yx, yy = self.node:toWorld(0, 1)
      xf = xf or love.math.newTransform()
      xf:setMatrix(
        xx - ox, yx - ox, 0, pl.Radius,
        xy - oy, yy - oy, 0, pl.Radius,
        0, 0, 1, 0,
        0, 0, 0, 1
      )
      love.graphics.push()
      love.graphics.applyTransform(xf)
      love.graphics.draw(ps)
      love.graphics.pop()
    end
  end
end

function ParticlesLight:enable()
  self:_layerMask()
  self.world = find.world(self, "shadows.particles")
  local ps = self:_system()
  if ps then
    self.light = ParticleLight:new(self.world:_world(), self.radius, ps)
    bindDrawLight(self, self.light)
  end
  self.world:_add(self)
  self:_sync()
end

function ParticlesLight:disable()
  if self.world then
    self.world:_remove(self)
  end
  if self.light then
    self.light:Remove()
  end
  self.world, self.light, self.given = nil, nil, nil
end

function ParticlesLight:_sync()
  local ps = self:_system()
  if not ps then
    if self.light then
      self.light:Remove()
      self.light = nil
      self.given = nil
    end
    return
  end
  local light = self.light
  if not light then
    light = ParticleLight:new(self.world:_world(), self.radius, ps)
    bindDrawLight(self, light)
    self.light = light
  elseif light:GetParticleSystem() ~= ps then
    light:SetParticleSystem(ps)
  end
  local x, y = self.node:toWorld(0, 0)
  local ax, ay = self.node:toWorld(1, 0)
  local bx, by = self.node:toWorld(0, 1)
  light:SetPosition(x, y)
  light:SetAngle(math.deg(math.atan2(ay - y, ax - x)) + 90)
  local scale = math.max(math.sqrt((ax - x) ^ 2 + (ay - y) ^ 2), math.sqrt((bx - x) ^ 2 + (by - y) ^ 2))
  local radius = math.max(1, self.radius * scale)
  if light:GetRadius() ~= radius then
    light:SetRadius(radius)
  end
  light:SetColor(self.color[1], self.color[2], self.color[3], self.color[4] or 1)
  local height = math.max(1, self.height * scale)
  if light._onlrHeight ~= height then
    light._onlrHeight = height
    light.AppearanceChanged = true
  end
  light.Blur, light.SizeRadius = self.blur, self.sizeRadius * scale
  local given = self.given or {}
  self.given = given
  local layer, version = self.layer, onlr.layers.version("shadows")
  if given.layer ~= layer or given.layerVersion ~= version then
    light:SetShadowMask(self:_layerMask())
    given.layer, given.layerVersion = layer, version
  end
end

-- In the node view, show the light canvas reach around the emitter.
function ParticlesLight:drawMarks(chosen)
  local c = self.color
  love.graphics.setColor(c[1], c[2], c[3], chosen and 0.9 or 0.45)
  love.graphics.setLineWidth(1)
  love.graphics.circle("line", 0, 0, self.radius)
end

---Shädows' ParticleLight, for what the component does not expose.
---@return table?
function ParticlesLight:get()
  return self.light
end

return ParticlesLight
