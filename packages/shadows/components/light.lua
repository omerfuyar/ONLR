-- The component type shadows.light: a light at its node, which casters in its way cast shadows from. It belongs to the
-- nearest shadows.world on its node or above it, and follows its node's place, angle and scale: a node scaled by 2 lights twice as
-- far, as its mark in the node view shows, and a stretched node as far as its longer side (DESIGN 11.14).
local onlr = require("onlr")
require("shadows")
local Light = require("shadows.Light")
local find = require("shadows.find")

---Point or cone light at its node.
---@class shadows.light : onlr.Component
---@field private world shadows.world?
---@field private light table? Shädows' Light
---@field private given table? the cookie, its place, and the layer and version that Shädows was given last
local Lamp = {}

Lamp.description = "Point or cone light at its node."
Lamp.needs = { { "shadows.world", where = "above" } }

Lamp.radius = onlr.property.number(200, { min = 1, description = "Range of the light in pixels, scaled with the node" })
Lamp.color = onlr.property.color({ 1, 1, 1, 1 }, { description = "Light color and brightness (alpha)" })
Lamp.height = onlr.property.number(40, { min = 1, description = "Light elevation in pixels above the 2D plane for normal-map shading" })
Lamp.arc = onlr.property.number(2 * math.pi, {
  min = 0,
  max = 2 * math.pi,
  angle = true,
  description = "Beam angle; 360 lights all around",
})
Lamp.blur = onlr.property.bool(true, { description = "Soften shadow edges" })
Lamp.sizeRadius = onlr.property.number(10, { min = 0, when = { blur = true }, description = "Size of the light source for edge softening" })
---Optional image projected by the light (white passes through, dark blocks, color tints).
Lamp.cookie = onlr.property.group({
  image = onlr.property.image({ description = "Image projected by the light" }),
  offset = onlr.property.vector(0, 0, { when = { image = { set = true } }, description = "Cookie image offset in pixels" }),
  angle = onlr.property.number(0, { angle = true, when = { image = { set = true } }, description = "Cookie image rotation angle" }),
  scale = onlr.property.vector(1, 1, { when = { image = { set = true } }, description = "Cookie image scale multiplier" }),
}, { description = "Optional image projected by the light (white passes through, dark blocks, color tints)." })
Lamp.layer = onlr.property.string("default", {
  pick = "layer",
  description = "Light layer from manifest.lua",
})

function Lamp:_layerMask()
  local layer = self.layer
  if not onlr.layers.has(layer) then
    error(("shadows.light on %s: unknown layer %q (declared layers: %s)"):format(
      self.node.name, tostring(layer), table.concat(onlr.layers.list(), ", ")), 0)
  end
  return onlr.layers.mask("shadows", layer)
end

function Lamp:enable()
  self:_layerMask()
  self.world = find.world(self, "shadows.light")
  self.light = Light:new(self.world:_world(), self.radius)
  self.world:_add(self)
  self:_sync()
end

function Lamp:disable()
  if self.world then
    self.world:_remove(self)
  end
  if self.light then
    self.light:Remove()
  end
  self.world, self.light, self.given = nil, nil, nil
end

-- Gives Shädows the node's place and angle, and what a script changed. The world calls it before it draws.
function Lamp:_sync()
  local light = self.light
  if not light then
    return
  end
  local x, y = self.node:toWorld(0, 0)
  local ax, ay = self.node:toWorld(1, 0)
  local bx, by = self.node:toWorld(0, 1)
  light:SetPosition(x, y)
  -- Shädows' beam points up at its angle 0, and the node's way is along its x axis, so a quarter turn more
  light:SetAngle(math.deg(math.atan2(ay - y, ax - x)) + 90)
  -- Shädows' light is round, so a stretched node's reaches as far as its longer side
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
  -- Shädows takes the arc in degrees, and lights all around from 360
  light.Arc, light.Blur, light.SizeRadius = math.min(360, math.deg(self.arc)), self.blur, self.sizeRadius * scale
  local given = self.given or {}
  self.given = given
  self:_cookie(light, given, scale)
  self:_layer(light, given)
end

-- Gives Shädows the cookie and its place when they changed. Shädows turns a cookie with the light's angle, a quarter turn
-- more than the node's way, and moves it along the light's axes: so the node's x is the light's y, and its y the light's -x. Its
-- place and its size grow with the node's scale, as the radius does.
---@param light table Light instance
---@param given table Cached projection shape
---@param scale number the node's scale in the world
function Lamp:_cookie(light, given, scale)
  local cookie = self.cookie
  if given.cookie ~= cookie.image then
    light:SetCookie(cookie.image)
    given.cookie = cookie.image
  end
  local x, y, angle = cookie.offset.x, cookie.offset.y, cookie.angle
  local sx, sy = cookie.scale.x, cookie.scale.y
  if given.x ~= x or given.y ~= y or given.angle ~= angle or given.sx ~= sx or given.sy ~= sy or given.scale ~= scale then
    if sx <= 0 or sy <= 0 then
      error(("shadows.light on %s: its cookie scale must be above 0, not %g, %g"):format(self.node.name, sx, sy), 0)
    end
    light:SetCookieTransform(y * scale, -x * scale, math.deg(angle) - 90, sx * scale, sy * scale)
    given.x, given.y, given.angle, given.sx, given.sy, given.scale = x, y, angle, sx, sy, scale
  end
end

-- Gives Shädows the caster layers that block this light, from manifest.lua's shadows matrix (DESIGN 3.2, 11.14).
---@param light table Light instance
---@param given table Cached projection shape
function Lamp:_layer(light, given)
  local layer, version = self.layer, onlr.layers.version("shadows")
  if given.layer == layer and given.layerVersion == version then
    return
  end
  light:SetShadowMask(self:_layerMask())
  given.layer, given.layerVersion = layer, version
end

-- In the node view, its reach as a circle, or its beam as an arc.
function Lamp:drawMarks(chosen)
  local c = self.color
  love.graphics.setColor(c[1], c[2], c[3], chosen and 0.9 or 0.5)
  love.graphics.circle("fill", 0, 0, 4)
  love.graphics.setLineWidth(1)
  if self.arc >= 2 * math.pi then
    love.graphics.circle("line", 0, 0, self.radius)
  else
    local half = self.arc / 2
    love.graphics.arc("line", "pie", 0, 0, self.radius, -half, half)
  end
end

function Lamp:bounds()
  return -8, -8, 16, 16
end

-- Not called by the engine: scripts call these.

---Shädows' Light, for what the component does not do, such as SetImage.
---@return table?
function Lamp:get()
  return self.light
end

return Lamp
