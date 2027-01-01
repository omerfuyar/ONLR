-- The component type shadows.normal: shades an onlr.sprite with a tangent-space normal map inside the nearest
-- shadows.world above it (DESIGN 11.14). Follows the sprite's quad, origin, rotation, scale, and flips, respects
-- transparent pixels via the normal map's alpha, and composes cleanly onto each light's final canvas after penumbra blur.
local onlr = require("onlr")
require("shadows")
local Mask = require("shadows.Mask")
local find = require("shadows.find")

---Tangent-space normal map that shades its node's onlr.sprite from lights in the shadows.world above.
---@class shadows.normal : onlr.Component
---@field image love.Image?
---@field strength number
---@field flipY boolean
---@field layer string
---@field private world shadows.world?
---@field private _mask integer?
---@field private _xf love.Transform?
---@field private _quad love.Quad?
---@field private _bounds {cx: number, cy: number, radius: number, mask: integer}?
---@field private _boundsBuf {cx: number, cy: number, radius: number, mask: integer}?
---@field private _oldBoundsBuf {cx: number, cy: number, radius: number, mask: integer}?
---@field private _state any[]?
---@field private _effStrength number?
---@field private _txX number?
---@field private _txY number?
---@field private _tyX number?
---@field private _tyY number?
---@field private _sw number?
---@field private _sh number?
---@field private _useQuad boolean?
---@field private _ox number?
---@field private _oy number?
local Normal = {}

Normal.description = "Shades its node's onlr.sprite with a tangent-space normal map from lights in the shadows.world above."
Normal.needs = { "onlr.sprite", { "shadows.world", where = "above" } }

Normal.image = onlr.property.image({ description = "Tangent-space normal map image matching the sprite (OpenGL +Y up by default)" })
Normal.strength = onlr.property.number(1, { min = 0, max = 1, description = "Normal-map shading intensity (0 is flat, 1 is full relief)" })
Normal.flipY = onlr.property.bool(false, { description = "Invert the green (Y) channel for DirectX-style normal maps" })
Normal.layer = onlr.property.string("default", {
  pick = "layer",
  description = "Layer from manifest.lua (matched against each light's shadows matrix)",
})

-- GLSL ES-compatible tangent-space normal shading shader. Drawn in multiply/premultiplied mode onto each light's canvas:
-- transparent texels multiply by 1 (leaving background untouched), lit surfaces by ~1, unlit surfaces by 1 - strength.
local SHADER_CODE = [[
extern float DpiScale;
extern vec3 LightPos;
extern vec2 TangentX;
extern vec2 TangentY;
extern float Strength;
extern float FlipY;

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 pixelCoord) {
  vec4 texel = Texel(tex, uv);
  if (texel.a <= 0.0) {
    return vec4(1.0);
  }
  vec3 n = texel.rgb * 2.0 - 1.0;
  if (FlipY > 0.5) {
    n.y = -n.y;
  }
  vec3 wn = vec3(n.x * TangentX - n.y * TangentY, n.z);
  float len = length(wn);
  vec3 N = len > 0.0001 ? wn / len : vec3(0.0, 0.0, 1.0);
  vec2 logicalPos = pixelCoord / DpiScale;
  vec3 L = normalize(vec3(LightPos.xy - logicalPos, LightPos.z));
  float ndotl = clamp(dot(N, L), 0.0, 1.0);
  float shade = mix(1.0, ndotl, Strength);
  return vec4(mix(vec3(1.0), vec3(shade), texel.a), 1.0);
}
]]

local shader ---@type love.Shader?
local LIGHT_POS = { 0, 0, 0 }
local TANGENT_X = { 0, 0 }
local TANGENT_Y = { 0, 0 }
local function getShader()
  if not shader then
    shader = love.graphics.newShader(SHADER_CODE)
  end
  return shader
end

function Normal:_layerMask()
  local layer = self.layer
  if not onlr.layers.has(layer) then
    error(("shadows.normal on %s: unknown layer %q (declared layers: %s)"):format(
      self.node.name, tostring(layer), table.concat(onlr.layers.list(), ", ")), 0)
  end
  return Mask.group(onlr.layers.index(layer) - 1)
end

-- Marks lights intersecting bounds as needing recomposition (without rebuilding shadow geometry or penumbras).
---@param bounds {cx: number, cy: number, radius: number, mask: integer}?
---@param anyLayer boolean?
function Normal:_invalidate(bounds, anyLayer)
  if not bounds or not self.world then
    return
  end
  local lit = self.world:_world()
  for _, light in pairs(lit:GetLights()) do
    local lx, ly = light:GetPosition()
    local reach = light:GetRadius() + bounds.radius
    local dx, dy = bounds.cx - lx, bounds.cy - ly
    if dx * dx + dy * dy <= reach * reach and (anyLayer or Mask.matches(light:GetShadowMask(), bounds.mask)) then
      light:InvalidateAppearance()
    end
  end
end

function Normal:enable()
  self._mask = self:_layerMask()
  self.world = find.world(self, "shadows.normal")
  self.world:_add(self)
  self.world:_addNormal(self)
  self:_sync()
end

function Normal:disable()
  if self.world then
    self:_invalidate(self._bounds, true)
    self.world:_remove(self)
    self.world:_removeNormal(self)
  end
  self.world, self._bounds, self._state, self._mask = nil, nil, nil, nil
end

-- Computes sprite world transform, tangent basis, and bounding circle; invalidates overlapping lights when anything changes.
function Normal:_sync()
  local sprite = self.node.components.onlr.sprite --[[@as onlr.sprite?]]
  local img = self.image
  local mask = self:_layerMask()
  local layerVersion = onlr.layers.version("shadows")
  self._mask = mask

  local alpha = (sprite and type(sprite.color) == "table" and sprite.color[4] ~= nil) and sprite.color[4] or 1
  local effStrength = self.strength * math.max(0, math.min(1, alpha))

  if not sprite or not sprite:isEnabled() or not sprite.image or not img or effStrength <= 0 then
    if self._bounds then
      self:_invalidate(self._bounds, true)
      self._bounds, self._state, self._effStrength = nil, nil, 0
    end
    return
  end

  local node = self.node
  local ox, oy = node:toWorld(0, 0)
  local xx, xy = node:toWorld(1, 0)
  local yx, yy = node:toWorld(0, 1)
  local ax, ay = xx - ox, xy - oy
  local bx, by = yx - ox, yy - oy
  local lenX = math.sqrt(ax * ax + ay * ay)
  local lenY = math.sqrt(bx * bx + by * by)
  if lenX == 0 or lenY == 0 then
    if self._bounds then
      self:_invalidate(self._bounds, true)
      self._bounds, self._state, self._effStrength = nil, nil, 0
    end
    return
  end

  local sw, sh = sprite.image:getDimensions()
  local q = sprite.quad
  local useQuad = q.width > 0 and q.height > 0
  local rw, rh = useQuad and q.width or sw, useQuad and q.height or sh
  local origX, origY = sprite.origin.x, sprite.origin.y

  local prev = self._state
  local changed = not prev
    or prev[1] ~= ox or prev[2] ~= oy or prev[3] ~= ax or prev[4] ~= ay or prev[5] ~= bx or prev[6] ~= by
    or prev[7] ~= img or prev[8] ~= effStrength or prev[9] ~= self.flipY or prev[10] ~= mask
    or prev[11] ~= layerVersion or prev[12] ~= useQuad or prev[13] ~= q.x or prev[14] ~= q.y
    or prev[15] ~= rw or prev[16] ~= rh or prev[17] ~= origX or prev[18] ~= origY

  if not changed then
    return
  end

  local hadOld = self._bounds ~= nil
  local oldBounds
  if hadOld then
    oldBounds = self._oldBoundsBuf or {}
    self._oldBoundsBuf = oldBounds
    oldBounds.cx, oldBounds.cy, oldBounds.radius, oldBounds.mask = self._bounds.cx, self._bounds.cy, self._bounds.radius, self._bounds.mask
  end
  local layersChanged = prev and prev[11] ~= layerVersion

  self._state = prev or {}
  local st = self._state
  st[1], st[2], st[3], st[4], st[5], st[6] = ox, oy, ax, ay, bx, by
  st[7], st[8], st[9], st[10], st[11], st[12] = img, effStrength, self.flipY, mask, layerVersion, useQuad
  st[13], st[14], st[15], st[16], st[17], st[18] = q.x, q.y, rw, rh, origX, origY

  self._effStrength = effStrength
  self._txX, self._txY = ax / lenX, ay / lenX
  self._tyX, self._tyY = bx / lenY, by / lenY
  self._sw, self._sh, self._useQuad = rw, rh, useQuad
  self._ox, self._oy = origX, origY

  self._xf = self._xf or love.math.newTransform()
  self._xf:setMatrix(
    ax, bx, 0, ox,
    ay, by, 0, oy,
    0, 0, 1, 0,
    0, 0, 0, 1
  )

  if useQuad then
    local nw, nh = img:getDimensions()
    if self._quad then
      self._quad:setViewport(q.x, q.y, q.width, q.height, nw, nh)
    else
      self._quad = love.graphics.newQuad(q.x, q.y, q.width, q.height, nw, nh)
    end
  end

  -- World-space bounding circle around the sprite rectangle [-origX..rw-origX] x [-origY..rh-origY].
  local lx, ly = -origX + rw * 0.5, -origY + rh * 0.5
  local cx = ox + ax * lx + bx * ly
  local cy = oy + ay * lx + by * ly
  local hw, hh = rw * 0.5, rh * 0.5
  local rx = math.abs(ax * hw) + math.abs(bx * hh)
  local ry = math.abs(ay * hw) + math.abs(by * hh)
  local radius = math.sqrt(rx * rx + ry * ry)

  local newBounds = self._boundsBuf or {}
  self._boundsBuf = newBounds
  newBounds.cx, newBounds.cy, newBounds.radius, newBounds.mask = cx, cy, radius, mask
  self._bounds = newBounds
  self:_invalidate(oldBounds, layersChanged)
  self:_invalidate(newBounds, layersChanged)
end

-- Called from shadows.world:_drawNormals(light) while light.Canvas is active with translate(Radius - lx, Radius - ly).
---@param light table Shädows Light or ParticleLight
---@param lx number
---@param ly number
---@param lRadius number
---@param lHeight number
---@param dpi number
function Normal:_drawForLight(light, lx, ly, lRadius, lHeight, dpi)
  local b = self._bounds
  local img = self.image
  local strength = self._effStrength or 0
  if not b or not img or strength <= 0 then
    return
  end
  if not Mask.matches(light:GetShadowMask(), b.mask) then
    return
  end
  local dx, dy = b.cx - lx, b.cy - ly
  local reach = lRadius + b.radius
  if dx * dx + dy * dy > reach * reach then
    return
  end

  local sh = getShader()
  LIGHT_POS[1], LIGHT_POS[2], LIGHT_POS[3] = lRadius, lRadius, lHeight
  TANGENT_X[1], TANGENT_X[2] = self._txX, self._txY
  TANGENT_Y[1], TANGENT_Y[2] = self._tyX, self._tyY
  sh:send("DpiScale", dpi)
  sh:send("LightPos", LIGHT_POS)
  sh:send("TangentX", TANGENT_X)
  sh:send("TangentY", TANGENT_Y)
  sh:send("Strength", strength)
  sh:send("FlipY", self.flipY and 1 or 0)

  love.graphics.push()
  love.graphics.applyTransform(self._xf)
  love.graphics.setShader(sh)
  love.graphics.setBlendMode("multiply", "premultiplied")
  love.graphics.setColor(1, 1, 1, 1)
  if self._useQuad and self._quad then
    love.graphics.draw(img, self._quad, -self._ox, -self._oy)
  else
    local nw, nh = img:getDimensions()
    love.graphics.draw(img, -self._ox, -self._oy, 0, self._sw / nw, self._sh / nh)
  end
  love.graphics.pop()
end

return Normal
