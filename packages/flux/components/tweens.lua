-- The component type flux.tweens: the tweens of a node (DESIGN 11.8). Its tweens are a group of flux's own, which moves on in the
-- component's update, so they wait while the node is turned off or paused and end when it is destroyed. Declarative tweens listed in
-- tweens are editable in the inspector, previewed live with motion-path marks in the node view while chosen, and started by name with
-- tweens:play(name) (or automatically when autoplay is on).
local onlr = require("onlr")
local flux = require("flux")

local EASES = {
  "linear",
  "quadin", "quadout", "quadinout",
  "cubicin", "cubicout", "cubicinout",
  "quartin", "quartout", "quartinout",
  "quintin", "quintout", "quintinout",
  "expoin", "expoout", "expoinout",
  "sinein", "sineout", "sineinout",
  "circin", "circout", "circinout",
  "backin", "backout", "backinout",
  "elasticin", "elasticout", "elasticinout",
  "curve",
}

local VISUALS = { "sprite", "paint", "text", "grid" }
local PREVIEW_HOLD = 0.4

---@class flux.TweenDef
---@field name string
---@field property "position"|"rotation"|"scale"|"alpha"
---@field relative boolean
---@field to { x: number, y: number }
---@field angle number
---@field alpha number
---@field duration number
---@field delay number
---@field ease string
---@field curve onlr.Curve
---@field loop "none"|"repeat"|"pingpong"
---@field autoplay boolean

---Smoothly animates numeric properties over time.
---@class flux.tweens : onlr.Component
---@field tweens flux.TweenDef[]
---@field private group flux.Group
---@field private _named table<string, flux.Tween>
---@field private _namedTarget table<string, table>
---@field private _alphaDelayed table<string, boolean>
---@field private _alphaProxy { a: number }?
---@field private _base table?
---@field private _previewTime number?
---@field private _previewActive boolean?
---@field private _markTransform love.Transform?
---@field private _markZoom number?
local Tweens = {}

Tweens.description = "Smoothly animates numeric properties over time."
Tweens.editorIcon = "motion"

Tweens.tweens = onlr.property.list(onlr.property.group({
  name = onlr.property.string("", { required = true, description = "Tween name passed to tweens:play(name)" }),
  property = onlr.property.choice("position", {
    choices = { "position", "rotation", "scale", "alpha" },
    description = "Node or visual property to animate",
  }),
  relative = onlr.property.bool(true, {
    when = { property = { "position", "rotation", "scale" } },
    description = "Offset from the starting value instead of moving to an absolute value",
  }),
  to = onlr.property.vector(0, 0, {
    when = { property = { "position", "scale" } },
    description = "Target position or scale (or offset when relative)",
  }),
  angle = onlr.property.number(0, {
    angle = true,
    when = { property = "rotation" },
    description = "Target rotation (or offset when relative)",
  }),
  alpha = onlr.property.number(1, {
    min = 0,
    max = 1,
    when = { property = "alpha" },
    description = "Target opacity (0 to 1) for sprite, paint, text, or grid color",
  }),
  duration = onlr.property.number(0.5, { min = 0, description = "Duration in seconds" }),
  delay = onlr.property.number(0, { min = 0, description = "Delay before starting in seconds" }),
  ease = onlr.property.choice("quadout", {
    choices = EASES,
    description = "Easing function or custom curve",
  }),
  curve = onlr.property.curve(nil, {
    when = { ease = "curve" },
    description = "Custom easing curve over time",
  }),
  loop = onlr.property.choice("none", {
    choices = { "none", "repeat", "pingpong" },
    description = "Whether the tween stops, repeats from the start, or reverses back and forth",
  }),
  autoplay = onlr.property.bool(false, { description = "Start automatically when the node starts" }),
}), {
  description = "Named tweens editable in the inspector, previewed in the node view, and played with tweens:play(name)",
})

-- Finds visual engine components on a node that carry a color table { r, g, b, a }.
local function visualComponents(node)
  local group = node.components and node.components.onlr
  local out = {}
  if not group then
    return out
  end
  for _, key in ipairs(VISUALS) do
    local comp = group[key]
    if comp and type(comp.color) == "table" then
      out[#out + 1] = comp
    end
  end
  return out
end

-- Clones each visual's color table once so mutating alpha in place never touches shared component type defaults.
local function cloneVisualColors(visuals)
  for _, comp in ipairs(visuals) do
    local c = comp.color
    comp.color = { c[1] or 1, c[2] or 1, c[3] or 1, c[4] == nil and 1 or c[4] }
  end
end

local function setVisualAlpha(visuals, a)
  for _, comp in ipairs(visuals) do
    comp.color[4] = a
  end
end

local function easeOf(entry)
  if entry.ease == "curve" and type(entry.curve) == "table" and type(entry.curve.at) == "function" then
    return entry.curve
  end
  return entry.ease or "quadout"
end

local function evalEase(entry, p)
  if p <= 0 then
    return 0
  elseif p >= 1 then
    return 1
  end
  if entry.ease == "curve" and type(entry.curve) == "table" and type(entry.curve.at) == "function" then
    return entry.curve:at(p)
  end
  local fn = flux.easing[entry.ease or "quadout"] or flux.easing.quadout
  return fn(p)
end

local function copyVars(vars)
  local out = {}
  for k, v in pairs(vars) do
    out[k] = v
  end
  return out
end

-- Builds the target table, start values, end values, and optional update applicator for one declarative tween entry.
local function specOf(self, entry)
  local node = self.node
  local prop = entry.property or "position"
  local rel = entry.relative ~= false
  if prop == "position" then
    local to = entry.to or { x = 0, y = 0 }
    local sx, sy = node.posX, node.posY
    local tx = rel and (sx + (to.x or 0)) or (to.x or 0)
    local ty = rel and (sy + (to.y or 0)) or (to.y or 0)
    return node, { posX = sx, posY = sy }, { posX = tx, posY = ty }, nil
  elseif prop == "rotation" then
    local angle = entry.angle or 0
    local sr = node.rot
    local tr = rel and (sr + angle) or angle
    return node, { rot = sr }, { rot = tr }, nil
  elseif prop == "scale" then
    local to = entry.to or { x = 0, y = 0 }
    local sx, sy = node.sclX, node.sclY
    local tx = rel and (sx + (to.x or 0)) or (to.x or 0)
    local ty = rel and (sy + (to.y or 0)) or (to.y or 0)
    return node, { sclX = sx, sclY = sy }, { sclX = tx, sclY = ty }, nil
  elseif prop == "alpha" then
    local visuals = visualComponents(node)
    cloneVisualColors(visuals)
    local sa = visuals[1] and visuals[1].color[4] or 1
    -- Reuse one proxy table per component so flux's property takeover cancels any running alpha tween (DESIGN 11.8).
    local proxy = self._alphaProxy
    if not proxy then
      proxy = { a = sa }
      self._alphaProxy = proxy
    else
      proxy.a = sa
    end
    local function apply()
      setVisualAlpha(visuals, proxy.a)
    end
    return proxy, { a = sa }, { a = entry.alpha == nil and 1 or entry.alpha }, apply
  end
  error(("flux.tweens on %s: unknown tween property %q"):format(node.name, tostring(prop)), 0)
end

local function validateTweens(self)
  local seen = {}
  for i, entry in ipairs(self.tweens or {}) do
    local name = entry.name
    if type(name) ~= "string" or name == "" then
      error(("flux.tweens on %s: tween %d must have a name"):format(self.node.name, i), 0)
    end
    if seen[name] then
      error(("flux.tweens on %s: two tweens are named %q"):format(self.node.name, name), 0)
    end
    seen[name] = true
  end
end

-- Keeps only entries with a non-empty, unique name so Node view never previews entries that runtime rejects (DESIGN 11.8).
local function validEditorTweens(list)
  if not list or #list == 0 then
    return nil
  end
  local counts = {}
  for _, entry in ipairs(list) do
    local name = entry.name
    if type(name) == "string" and name ~= "" then
      counts[name] = (counts[name] or 0) + 1
    end
  end
  local out = {}
  for _, entry in ipairs(list) do
    local name = entry.name
    if type(name) == "string" and name ~= "" and counts[name] == 1 then
      out[#out + 1] = entry
    end
  end
  return #out > 0 and out or nil
end

local function findEntry(self, name)
  for _, entry in ipairs(self.tweens or {}) do
    if entry.name == name then
      return entry
    end
  end
  return nil
end

function Tweens:load()
  self.group = flux.group()
  self._named = {}
  self._namedTarget = {}
  self._alphaDelayed = {}
  validateTweens(self)
end

function Tweens:start()
  validateTweens(self)
  for _, entry in ipairs(self.tweens or {}) do
    if entry.autoplay then
      self:play(entry.name)
    end
  end
end

function Tweens:update(dt)
  self.group:update(dt)
end

-- Editor preview helpers (DESIGN 6.5, 11.8).

local function previewPeriod(entry)
  local dur = math.max(0, entry.duration or 0.5)
  local del = math.max(0, entry.delay or 0)
  local loop = entry.loop or "none"
  if loop == "pingpong" then
    return math.max(0.05, del + dur * 2)
  elseif loop == "repeat" then
    return math.max(0.05, del + dur)
  end
  return math.max(0.05, del + dur + PREVIEW_HOLD)
end

local function previewProgress(entry, u)
  local dur = math.max(0, entry.duration or 0.5)
  local del = math.max(0, entry.delay or 0)
  local loop = entry.loop or "none"
  if u < del then
    return 0
  end
  if dur <= 0 then
    return 1
  end
  local t = u - del
  if loop == "pingpong" then
    if t <= dur then
      return evalEase(entry, t / dur)
    end
    return 1 - evalEase(entry, (t - dur) / dur)
  end
  if t >= dur then
    return 1
  end
  return evalEase(entry, t / dur)
end

function Tweens:_captureBase()
  local node = self.node
  local visuals = visualComponents(node)
  local colors = {}
  for i, comp in ipairs(visuals) do
    local c = comp.color
    colors[i] = { comp = comp, hadOwn = rawget(comp, "color") ~= nil, color = { c[1] or 1, c[2] or 1, c[3] or 1, c[4] or 1 } }
  end
  self._base = {
    posX = node.posX,
    posY = node.posY,
    rot = node.rot,
    sclX = node.sclX,
    sclY = node.sclY,
    colors = colors,
  }
end

function Tweens:resetEditor()
  local base = self._base
  if not base then
    self._previewTime = 0
    self._previewActive = false
    return false
  end
  local node = self.node
  node.posX, node.posY = base.posX, base.posY
  node.rot = base.rot
  node.sclX, node.sclY = base.sclX, base.sclY
  for _, item in ipairs(base.colors) do
    if item.hadOwn then
      item.comp.color = item.color
    else
      rawset(item.comp, "color", nil)
    end
  end
  self._base = nil
  self._previewTime = 0
  self._previewActive = false
  return true
end
Tweens._resetEditor = Tweens.resetEditor

function Tweens:loadEditor()
  self:resetEditor()
end

-- Whether it moves its node in the node view now, so what places the node, such as a suit.layout above it, leaves it there (DESIGN 6.5).
---@return boolean
function Tweens:movesNode()
  return self._previewActive == true
end

function Tweens:updateEditor(dt)
  local list = validEditorTweens(self.tweens)
  if not list then
    if self._previewActive then
      self:resetEditor()
    end
    return false
  end
  if not self._base then
    self:_captureBase()
    self._previewTime = 0
  else
    self._previewTime = (self._previewTime or 0) + dt
  end
  self._previewActive = true
  local base = assert(self._base)
  local node = self.node

  -- Group entries by target property so distinct properties animate simultaneously and same-property entries play in sequence.
  local groups = {}
  for _, entry in ipairs(list) do
    local prop = entry.property or "position"
    local g = groups[prop]
    if not g then
      g = {}
      groups[prop] = g
    end
    g[#g + 1] = entry
  end

  local function activeIn(entries)
    -- At runtime, a single pingpong tween waits its delay once before alternating forward and back forever.
    if #entries == 1 and (entries[1].loop or "none") == "pingpong" then
      local entry = entries[1]
      local del = math.max(0, entry.delay or 0)
      local dur = math.max(0, entry.duration or 0.5)
      local now = self._previewTime or 0
      if now < del then
        return entry, 0
      end
      if dur <= 0 then
        return entry, 1
      end
      local t = (now - del) % math.max(0.05, dur * 2)
      if t <= dur then
        return entry, evalEase(entry, t / dur)
      end
      return entry, 1 - evalEase(entry, (t - dur) / dur)
    end
    local total = 0
    for _, entry in ipairs(entries) do
      total = total + previewPeriod(entry)
    end
    local u = (self._previewTime or 0) % math.max(0.05, total)
    for _, entry in ipairs(entries) do
      local p = previewPeriod(entry)
      if u < p then
        return entry, previewProgress(entry, u)
      end
      u = u - p
    end
    local last = entries[#entries]
    return last, previewProgress(last, previewPeriod(last))
  end

  node.posX, node.posY = base.posX, base.posY
  node.rot = base.rot
  node.sclX, node.sclY = base.sclX, base.sclY
  for _, item in ipairs(base.colors) do
    item.comp.color = { item.color[1], item.color[2], item.color[3], item.color[4] }
  end

  if groups.position then
    local entry, k = activeIn(groups.position)
    local to = entry.to or { x = 0, y = 0 }
    local rel = entry.relative ~= false
    local tx = rel and (base.posX + (to.x or 0)) or (to.x or 0)
    local ty = rel and (base.posY + (to.y or 0)) or (to.y or 0)
    node.posX = base.posX + (tx - base.posX) * k
    node.posY = base.posY + (ty - base.posY) * k
  end
  if groups.rotation then
    local entry, k = activeIn(groups.rotation)
    local angle = entry.angle or 0
    local rel = entry.relative ~= false
    local tr = rel and (base.rot + angle) or angle
    node.rot = base.rot + (tr - base.rot) * k
  end
  if groups.scale then
    local entry, k = activeIn(groups.scale)
    local to = entry.to or { x = 0, y = 0 }
    local rel = entry.relative ~= false
    local tx = rel and (base.sclX + (to.x or 0)) or (to.x or 0)
    local ty = rel and (base.sclY + (to.y or 0)) or (to.y or 0)
    node.sclX = base.sclX + (tx - base.sclX) * k
    node.sclY = base.sclY + (ty - base.sclY) * k
  end
  if groups.alpha and #base.colors > 0 then
    local entry, k = activeIn(groups.alpha)
    local sa = base.colors[1].color[4]
    local ta = entry.alpha == nil and 1 or entry.alpha
    local a = math.max(0, math.min(1, sa + (ta - sa) * k))
    for _, item in ipairs(base.colors) do
      item.comp.color = { item.color[1], item.color[2], item.color[3], a }
    end
  end
end

-- Draws a dashed line between (x1, y1) and (x2, y2).
local function dashedLine(x1, y1, x2, y2, dash, gap)
  local dx, dy = x2 - x1, y2 - y1
  local len = math.sqrt(dx * dx + dy * dy)
  if len < 1e-3 then
    return
  end
  local ux, uy = dx / len, dy / len
  local step = dash + gap
  local at = 0
  while at < len do
    local stop = math.min(len, at + dash)
    love.graphics.line(x1 + ux * at, y1 + uy * at, x1 + ux * stop, y1 + uy * stop)
    at = at + step
  end
end

-- Motion path marks drawn in parent space anchored at the node's saved pose while chosen (DESIGN 6.5, 11.8).
function Tweens:drawMarks(chosen)
  if not chosen then
    return
  end
  local list = validEditorTweens(self.tweens)
  if not list then
    return
  end
  local node = self.node
  local base = self._base or { posX = node.posX, posY = node.posY, rot = node.rot, sclX = node.sclX, sclY = node.sclY }
  local parent = node:getParent()
  -- Move from node space to parent space anchored at the node's saved pose without per-frame Transform allocation.
  -- When an onlr.anchor places the node away from posX/posY, translate(-posX, -posY) still cancels node.posX/posY
  -- while keeping the anchor offset (placeX - node.posX, placeY - node.posY) intact (DESIGN 10).
  if math.abs(node.sclX) >= 1e-6 and math.abs(node.sclY) >= 1e-6 then
    love.graphics.scale(1 / node.sclX, 1 / node.sclY)
    love.graphics.rotate(-node.rot)
    love.graphics.translate(-node.posX, -node.posY)
  else
    -- Recover the view's uniform pan/zoom transform when a node axis is scaled to 0.
    local sx0, sy0 = love.graphics.transformPoint(0, 0)
    local wx0, wy0 = node:toWorld(0, 0)
    local zoom = nil
    if math.abs(node.sclX) >= 1e-6 then
      local sx1, sy1 = love.graphics.transformPoint(1, 0)
      local wx1, wy1 = node:toWorld(1, 0)
      local wl = math.sqrt((wx1 - wx0) ^ 2 + (wy1 - wy0) ^ 2)
      if wl > 1e-9 then
        zoom = math.sqrt((sx1 - sx0) ^ 2 + (sy1 - sy0) ^ 2) / wl
      end
    elseif math.abs(node.sclY) >= 1e-6 then
      local sx1, sy1 = love.graphics.transformPoint(0, 1)
      local wx1, wy1 = node:toWorld(0, 1)
      local wl = math.sqrt((wx1 - wx0) ^ 2 + (wy1 - wy0) ^ 2)
      if wl > 1e-9 then
        zoom = math.sqrt((sx1 - sx0) ^ 2 + (sy1 - sy0) ^ 2) / wl
      end
    else
      zoom = self._markZoom
    end
    if not zoom or zoom <= 0 then
      return
    end
    local placeX, placeY = wx0, wy0
    love.graphics.origin()
    love.graphics.scale(zoom)
    love.graphics.translate(sx0 / zoom - wx0, sy0 / zoom - wy0)
    if parent then
      placeX, placeY = parent:toLocal(wx0, wy0)
      local p0x, p0y = parent:toWorld(0, 0)
      local p1x, p1y = parent:toWorld(1, 0)
      local p2x, p2y = parent:toWorld(0, 1)
      local xf = self._markTransform
      if not xf then
        xf = love.math.newTransform()
        self._markTransform = xf
      end
      xf:setMatrix(
        p1x - p0x, p2x - p0x, 0, p0x,
        p1y - p0y, p2y - p0y, 0, p0y,
        0, 0, 1, 0,
        0, 0, 0, 1
      )
      love.graphics.applyTransform(xf)
    end
    love.graphics.translate(placeX - node.posX, placeY - node.posY)
  end
  local x0, y0 = love.graphics.transformPoint(0, 0)
  local x1, y1 = love.graphics.transformPoint(1, 0)
  local scale = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
  if scale <= 0 then
    return
  end
  if parent then
    local p0x, p0y = parent:toWorld(0, 0)
    local p1x, p1y = parent:toWorld(1, 0)
    local ps = math.sqrt((p1x - p0x) ^ 2 + (p1y - p0y) ^ 2)
    if ps > 1e-9 then
      self._markZoom = scale / ps
    end
  else
    self._markZoom = scale
  end
  local inv = 1 / scale
  love.graphics.setLineWidth(1.5 * inv)

  for _, entry in ipairs(list) do
    local prop = entry.property or "position"
    local rel = entry.relative ~= false
    if prop == "position" then
      local to = entry.to or { x = 0, y = 0 }
      local bx, by = base.posX, base.posY
      local tx = rel and (bx + (to.x or 0)) or (to.x or 0)
      local ty = rel and (by + (to.y or 0)) or (to.y or 0)
      love.graphics.setColor(0.35, 0.85, 1, 0.9)
      dashedLine(bx, by, tx, ty, 6 * inv, 4 * inv)
      -- Start anchor ring
      love.graphics.circle("line", bx, by, 4 * inv)
      -- Target diamond and arrowhead
      local dx, dy = tx - bx, ty - by
      local len = math.sqrt(dx * dx + dy * dy)
      local arrow = 8 * inv
      if len > arrow then
        local ux, uy = dx / len, dy / len
        local px, py = -uy, ux
        local ax, ay = tx - ux * arrow, ty - uy * arrow
        love.graphics.line(tx, ty, ax + px * (4 * inv), ay + py * (4 * inv))
        love.graphics.line(tx, ty, ax - px * (4 * inv), ay - py * (4 * inv))
      end
      local d = 5 * inv
      love.graphics.polygon("line", tx, ty - d, tx + d, ty, tx, ty + d, tx - d, ty)
      if entry.name and entry.name ~= "" then
        love.graphics.print(entry.name, tx + 8 * inv, ty - 7 * inv, 0, inv)
      end
    elseif prop == "rotation" then
      local angle = entry.angle or 0
      local sr = base.rot
      local tr = rel and (sr + angle) or angle
      if math.abs(tr - sr) > 1e-4 then
        local radius = 26 * inv
        local steps = math.max(8, math.min(48, math.ceil(math.abs(tr - sr) * 12)))
        local pts = {}
        for i = 0, steps do
          local a = sr + (tr - sr) * (i / steps)
          pts[#pts + 1] = base.posX + math.cos(a) * radius
          pts[#pts + 1] = base.posY + math.sin(a) * radius
        end
        love.graphics.setColor(1, 0.78, 0.3, 0.9)
        love.graphics.line(pts)
        local ex, ey = base.posX + math.cos(tr) * radius, base.posY + math.sin(tr) * radius
        love.graphics.circle("fill", ex, ey, 3 * inv)
      end
    elseif prop == "scale" then
      local to = entry.to or { x = 0, y = 0 }
      local tsx = rel and (base.sclX + (to.x or 0)) or (to.x or 0)
      local tsy = rel and (base.sclY + (to.y or 0)) or (to.y or 0)
      love.graphics.push()
      love.graphics.translate(base.posX, base.posY)
      love.graphics.rotate(base.rot)
      love.graphics.scale(tsx, tsy)
      local sx0, sy0 = love.graphics.transformPoint(0, 0)
      local sx1, sy1 = love.graphics.transformPoint(1, 0)
      local sscale = math.sqrt((sx1 - sx0) ^ 2 + (sy1 - sy0) ^ 2)
      if sscale > 0 then
        local sinv = 1 / sscale
        love.graphics.setLineWidth(1.5 * sinv)
        love.graphics.setColor(0.55, 0.95, 0.55, 0.8)
        local half = 14
        dashedLine(-half, -half, half, -half, 4 * sinv, 3 * sinv)
        dashedLine(half, -half, half, half, 4 * sinv, 3 * sinv)
        dashedLine(half, half, -half, half, 4 * sinv, 3 * sinv)
        dashedLine(-half, half, -half, -half, 4 * sinv, 3 * sinv)
      end
      love.graphics.pop()
    end
  end
end

-- Not called by the engine: scripts call these.

-- ease takes a curve property too, :ease(self.swing), whose y at the time's part is the part of the way (DESIGN 11.8).
---Moves the numbers of a table to the values in vars, in time seconds: the node itself, such as { posX = 100 }, another
---component, or any table. Chain :ease("linear") and :oncomplete(fn) on what it gives; ease takes a curve property too.
---@param obj table
---@param time number
---@param vars table<any, number> Target field values to animate
---@return flux.Tween
function Tweens:to(obj, time, vars)
  return self.group:to(obj, time, vars)
end

local function stopActiveAlphaTweens(self, exceptName)
  if not self._alphaProxy or not self._namedTarget then
    return
  end
  for k, t in pairs(self._namedTarget) do
    if t == self._alphaProxy and k ~= exceptName and not self._alphaDelayed[k] then
      local old = self._named[k]
      self._named[k] = nil
      self._namedTarget[k] = nil
      if old then
        old:stop()
      end
    end
  end
end

---Starts a named tween from this component's tweens list and returns its flux.Tween.
---@param name string
---@return flux.Tween
function Tweens:play(name)
  validateTweens(self)
  local entry = findEntry(self, name)
  if not entry then
    error(("flux.tweens on %s has no tween named %q"):format(self.node.name, tostring(name)), 2)
  end
  self:stop(name)
  local target, startVars, endVars, apply = specOf(self, entry)
  local duration = math.max(0, entry.duration or 0.5)
  local delay = math.max(0, entry.delay or 0)
  local ease = easeOf(entry)
  local loop = entry.loop or "none"
  local isAlpha = target == self._alphaProxy

  local function launch(fromVars, toVars, useDelay)
    local hasDelay = useDelay and delay > 0
    if isAlpha and not hasDelay then
      stopActiveAlphaTweens(self, name)
    end
    local tw = self.group:to(target, duration, copyVars(toVars)):ease(ease)
    if hasDelay then
      tw:delay(delay)
    end
    if isAlpha then
      self._alphaDelayed[name] = hasDelay or nil
      if hasDelay then
        tw:onstart(function()
          if self._named[name] ~= tw then
            return
          end
          self._alphaDelayed[name] = nil
          stopActiveAlphaTweens(self, name)
        end)
      end
    end
    if apply then
      tw:onupdate(apply):oncomplete(apply)
    end
    self._named[name] = tw
    self._namedTarget[name] = target
    if loop == "repeat" then
      tw:oncomplete(function()
        if self._named[name] ~= tw then
          return
        end
        for k, v in pairs(fromVars) do
          target[k] = v
        end
        if apply then
          apply()
        end
        launch(fromVars, toVars, true)
      end)
    elseif loop == "pingpong" then
      tw:oncomplete(function()
        if self._named[name] ~= tw then
          return
        end
        launch(toVars, fromVars, false)
      end)
    else
      tw:oncomplete(function()
        if self._named[name] == tw then
          self._named[name] = nil
          self._namedTarget[name] = nil
          self._alphaDelayed[name] = nil
        end
      end)
    end
    return tw
  end

  return launch(startVars, endVars, true)
end

-- It is safe in a tween's own function, as ONLR's flux takes out what stops while it updates after its walk.
---Stops a named tween, the tweens of a table, or every tween of the node without one. They stay where they are,
---and call no oncomplete.
---@param obj? table|string
function Tweens:stop(obj)
  if type(obj) == "string" then
    local tw = self._named and self._named[obj]
    if tw then
      self._named[obj] = nil
      self._namedTarget[obj] = nil
      self._alphaDelayed[obj] = nil
      tw:stop()
    end
    return
  end
  if self._named then
    if obj == nil then
      for k in pairs(self._named) do
        self._named[k] = nil
        self._namedTarget[k] = nil
        self._alphaDelayed[k] = nil
      end
    else
      for k, target in pairs(self._namedTarget) do
        if target == obj or (obj == self.node and target == self._alphaProxy) then
          self._named[k] = nil
          self._namedTarget[k] = nil
          self._alphaDelayed[k] = nil
        end
      end
    end
  end
  self.group:stop(obj)
  if obj == self.node and self._alphaProxy then
    self.group:stop(self._alphaProxy)
  end
end

---How many tweens move or wait for their delay.
---@return integer
function Tweens:count()
  return self.group:count()
end

return Tweens
