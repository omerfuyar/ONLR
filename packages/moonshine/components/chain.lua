-- The component type moonshine.chain: a group (DESIGN 5) that draws its node and all under it through moonshine's
-- effects. The effects are the components of moonshine's effect types on the same node, such as
-- moonshine.effect.vignette, applied in the order that order names them, and the rest after, by their names. An effect
-- whose component is off is skipped, and a property that a script or a tween changes reaches the effect in the next frame.
local onlr = require("onlr")
local moonshine = require("moonshine")

---A group that draws its node and all under it through moonshine's effects.
---@class moonshine.chain : onlr.Component
---@field private effects table[] the effects' components, in the order they loaded
---@field private built table? moonshine's chain
---@field private dirty boolean? the effects changed since the chain was made
---@field private width number?
---@field private height number?
---@field private ordered string? the order that the chain was made in
local Chain = {}

Chain.order = onlr.property.list(onlr.property.string("vignette"), {
  description = "The effects' names, such as vignette, in the order they apply. Those it does not name apply after, by their names",
})

function Chain:load()
  self.effects = self.effects or {}
end

-- An effect's component joins the chain when it loads, and leaves it when it is destroyed.
function Chain:_add(component)
  self.effects = self.effects or {}
  self.effects[#self.effects + 1] = component
  self.dirty = true
end

function Chain:_remove(component)
  for i, c in ipairs(self.effects) do
    if c == component then
      table.remove(self.effects, i)
      self.dirty = true
      return
    end
  end
end

-- A value as a key, to tell whether it changed: numbers, strings, and tables of them.
local function key(v)
  if type(v) ~= "table" then
    return tostring(v)
  end
  local parts = {}
  for i = 1, #v do
    parts[i] = tostring(v[i])
  end
  return table.concat(parts, ",")
end

-- The effects' components in the order they apply: those that order names, in its order, then the rest by name.
function Chain:_sort()
  local rank = {}
  for i, name in ipairs(self.order) do
    rank[name] = rank[name] or i
  end
  table.sort(self.effects, function(a, b)
    local ra, rb = rank[a._effect] or math.huge, rank[b._effect] or math.huge
    if ra ~= rb then
      return ra < rb
    end
    return a._effect < b._effect
  end)
  return table.concat(self.order, ",")
end

-- Makes moonshine's chain anew, at a size, with the effects of the components.
function Chain:_build(w, h)
  self.ordered = self:_sort()
  local first = self.effects[1]
  local built = moonshine(w, h, moonshine.effects[first._effect])
  for i = 2, #self.effects do
    built.chain(moonshine.effects[self.effects[i]._effect])
  end
  for _, c in ipairs(self.effects) do
    c._sent = {}
  end
  self.built, self.width, self.height, self.dirty = built, w, h, false
end

-- Turns effects on and off by their components, and sends the parameters that changed.
function Chain:_settle()
  local built = assert(self.built)
  for _, c in ipairs(self.effects) do
    local name = c._effect
    if c:isEnabled() then
      built.enable(name)
    else
      built.disable(name)
    end
    local sent = c._sent
    for k, v in pairs(c:_params()) do
      local now = key(v)
      if sent[k] ~= now then
        built[name][k] = v
        sent[k] = now
      end
    end
  end
end

local placed

-- Makes the chain when it is new, its effects changed or the size changed, as effects such as filmgrain measure when they
-- are made, and sends what changed.
function Chain:_ready(w, h)
  if self.dirty or not self.built or self.ordered ~= table.concat(self.order, ",") or w ~= self.width or h ~= self.height then
    self:_build(w, h)
  end
  self:_settle()
end

-- While moonshine makes and runs its effects, the window's size is the size of what the chain draws into: some effects
-- measure with love.graphics.getWidth, and glow makes a canvas of the window's size (DESIGN 11.11). The functions are
-- swapped only around moonshine's own work, not around the group's nodes, and are made once, so a frame makes no garbage.
local graphics = love.graphics
local realWidth, realHeight, realDimensions, realCanvas = graphics.getWidth, graphics.getHeight, graphics.getDimensions, graphics.newCanvas
local measuredWidth, measuredHeight = 0, 0
local function width()
  return measuredWidth
end
local function height()
  return measuredHeight
end
local function dimensions()
  return measuredWidth, measuredHeight
end
local function newCanvas(w, ...)
  if w == nil then
    return realCanvas(measuredWidth, measuredHeight)
  end
  return realCanvas(w, ...)
end

local function measure(w, h)
  measuredWidth, measuredHeight = w, h
  graphics.getWidth, graphics.getHeight, graphics.getDimensions, graphics.newCanvas = width, height, dimensions, newCanvas
end

local function unmeasure()
  graphics.getWidth, graphics.getHeight, graphics.getDimensions, graphics.newCanvas = realWidth, realHeight, realDimensions, realCanvas
end

-- The engine calls it in place of drawing the group, and gives it draw, which draws the group.
-- moonshine draws the scene into canvases of the size of what it draws into: the window, or push's canvas when a
-- push.screen holds it, and its effects measure with that size. It draws its result where the drawing is, so the group's nodes are drawn with the drawing's
-- place, and the result with none, or they would be moved twice.
---@param draw fun()
function Chain:drawTree(draw)
  if #self.effects == 0 then
    draw()
    return
  end
  local canvas = love.graphics.getCanvas()
  local w, h
  if canvas then
    w, h = canvas:getDimensions()
  else
    w, h = love.graphics.getDimensions()
  end
  measure(w, h)
  local ok, err = pcall(self._ready, self, w, h)
  if not ok then
    unmeasure()
    error(err, 0)
  end

  local ox, oy = love.graphics.transformPoint(0, 0)
  local ax, ay = love.graphics.transformPoint(1, 0)
  local bx, by = love.graphics.transformPoint(0, 1)
  placed = placed or love.math.newTransform()
  placed:setMatrix(ax - ox, bx - ox, 0, ox, ay - oy, by - oy, 0, oy, 0, 0, 1, 0, 0, 0, 0, 1)
  love.graphics.push()
  love.graphics.origin()
  ok, err = pcall(self.built.draw, function()
    unmeasure()
    love.graphics.push()
    love.graphics.applyTransform(placed)
    draw()
    love.graphics.pop()
    measure(w, h)
  end)
  -- the window's own functions come back, also when an effect or a node failed
  unmeasure()
  love.graphics.pop()
  if not ok then
    error(err, 0)
  end
end

-- moonshine's chain, for what the components do not do. It is made at the first frame that draws, and made again
-- when an effect joins or leaves.
---@return table?
function Chain:get()
  return self.built
end

return Chain
