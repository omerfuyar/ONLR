-- The component type shadows.light: a light at its node, which casters in its way cast shadows from. It belongs to the
-- nearest shadows.world on its node or above it, and follows its node's place and angle.
local onlr = require("onlr")
require("shadows")
local Light = require("shadows.Light")
local Mask = require("shadows.Mask")
local World = require("packages.shadows.components.world")

---A light at its node, which casters in its way cast shadows from.
---@class shadows.light : onlr.Component
---@field private world shadows.world?
---@field private light table? Shädows' Light
---@field private given table? the cookie, its place and the ignored groups that Shädows was given last
local Lamp = {}

Lamp.radius = onlr.property.number(200, { min = 1, description = "How far it reaches, in the world's pixels" })
Lamp.color = onlr.property.color({ 1, 1, 1, 1 }, { description = "Its colour. Its alpha is how bright it is" })
Lamp.arc = onlr.property.number(2 * math.pi, {
  min = 0,
  max = 2 * math.pi,
  angle = true,
  description = "The angle that it lights around its node's way: a whole turn lights all around, a sixth of one is a torch's beam",
})
Lamp.blur = onlr.property.bool(true, { description = "Soft edges of its shadows, which harden near what casts them" })
Lamp.sizeRadius = onlr.property.number(10, { min = 0, when = { blur = true }, description = "How large the light's source is: larger softens far shadows more" })
Lamp.cookie = onlr.property.image({
  heading = "Cookie",
  description = "A picture that the light shines through, as a window's frame or leaves: white lets it through, black and transparent block it, and a colour tints it. Its longest side spans the light's reach",
})
Lamp.cookiePlace = onlr.property.group({
  offset = onlr.property.vector(0, 0),
  angle = onlr.property.number(0, { angle = true }),
  scale = onlr.property.vector(1, 1),
}, { when = { cookie = { set = true } }, description = "Where the cookie is, from the light's node: in pixels along the node's axes, turned from the node's way, and stretched. Its scale is above 0" })
Lamp.ignores = onlr.property.list(onlr.property.integer(1, { min = 1, max = 32 }), {
  heading = "Groups",
  description = "The groups of shadows.caster that cast no shadow from this light, as a torch that its carrier's body does not darken",
})

function Lamp:enable()
  self.world = World.find(self, "shadows.light")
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
  light:SetPosition(x, y)
  -- Shädows' beam points up at its angle 0, and the node's way is along its x axis, so a quarter turn more
  light:SetAngle(math.deg(math.atan2(ay - y, ax - x)) + 90)
  if light:GetRadius() ~= self.radius then
    light:SetRadius(self.radius)
  end
  light:SetColor(self.color[1], self.color[2], self.color[3], self.color[4] or 1)
  -- Shädows takes the arc in degrees, and lights all around from 360
  light.Arc, light.Blur, light.SizeRadius = math.min(360, math.deg(self.arc)), self.blur, self.sizeRadius
  local given = self.given or {}
  self.given = given
  self:_cookie(light, given)
  self:_ignore(light, given)
end

-- Gives Shädows the cookie and its place when they changed. Shädows turns a cookie with the light's angle, a quarter turn
-- more than the node's way, and moves it along the light's axes: so the node's x is the light's y, and its y the light's -x.
---@param light table Shädows' Light
---@param given table what it gave Shädows last
function Lamp:_cookie(light, given)
  local place = self.cookiePlace
  if given.cookie ~= self.cookie then
    light:SetCookie(self.cookie)
    given.cookie = self.cookie
  end
  local x, y, angle = place.offset.x, place.offset.y, place.angle
  local sx, sy = place.scale.x, place.scale.y
  if given.x ~= x or given.y ~= y or given.angle ~= angle or given.sx ~= sx or given.sy ~= sy then
    if sx <= 0 or sy <= 0 then
      error(("shadows.light on %s: its cookiePlace's scale must be above 0, not %g, %g"):format(self.node.name, sx, sy), 0)
    end
    light:SetCookieTransform(y, -x, math.deg(angle) - 90, sx, sy)
    given.x, given.y, given.angle, given.sx, given.sy = x, y, angle, sx, sy
  end
end

-- Gives Shädows the groups whose casters block the light: all but those it ignores, when the list changed. Group n is
-- Shädows' bit n - 1.
---@param light table Shädows' Light
---@param given table what it gave Shädows last
function Lamp:_ignore(light, given)
  local ignores = self.ignores
  local same = given.ignores and #given.ignores == #ignores
  if same then
    for i = 1, #ignores do
      if given.ignores[i] ~= ignores[i] then
        same = false
        break
      end
    end
  end
  if same then
    return
  end
  local mask, seen = Mask.ALL, {}
  for _, group in ipairs(ignores) do
    if group ~= math.floor(group) or group < 1 or group > 32 then
      error(("shadows.light on %s: a group in ignores is a whole number from 1 to 32, not %s"):format(self.node.name, tostring(group)), 0)
    end
    if not seen[group] then
      seen[group] = true
      mask = mask - 2 ^ (group - 1)
    end
  end
  light:SetShadowMask(mask)
  given.ignores = { unpack(ignores) }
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

-- Shädows' Light, for what the component does not do, such as SetImage.
---@return table?
function Lamp:get()
  return self.light
end

return Lamp
