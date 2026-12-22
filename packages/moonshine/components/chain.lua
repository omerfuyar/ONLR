-- The component type moonshine.chain: a group (DESIGN 5) that draws its node and all under it through moonshine's
-- effects. The effects are the components of moonshine's effect types on the same node, such as
-- moonshine.effect.vignette, applied in the order that order names them, and the rest after, by their names. An effect
-- whose component is off is skipped, and a property that a script or a tween changes reaches the effect in the next frame.
local onlr = require("onlr")
local moonshine = require("moonshine")

---Applies post-processing shader effects to this node and its children.
---@class moonshine.chain : onlr.Component
---@field private effects table[] the effects' components, in the order they loaded
---@field private built table? moonshine's chain
---@field private dirty boolean? the effects changed since the chain was made
---@field private width number?
---@field private height number?
---@field private ordered string[]? a copy of the order that the chain was made in, which each frame compares with order
local Chain = {}

Chain.description = "Applies post-processing shader effects to this node and its children."

Chain.order = onlr.property.list(onlr.property.string(""), {
  description = "Order of effect names (eg. vignette); unlisted effects apply afterwards",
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

-- Whether a parameter differs from what was sent: numbers, strings, and lists of them, compared item by item, so a frame
-- makes no garbage.
local function differs(sent, v)
  if type(v) ~= "table" then
    return sent ~= v
  elseif type(sent) ~= "table" or #sent ~= #v then
    return true
  end
  for i = 1, #v do
    if sent[i] ~= v[i] then
      return true
    end
  end
  return false
end

-- What is kept as sent: the value itself, or a list's items copied into the table kept before, so a change of the list's
-- items is seen next frame. moonshine gets the list itself.
local function kept(sent, v)
  if type(v) ~= "table" then
    return v
  end
  local copy = type(sent) == "table" and sent or {}
  for i = 1, #v do
    copy[i] = v[i]
  end
  for i = #copy, #v + 1, -1 do
    copy[i] = nil
  end
  return copy
end

-- Whether order is the order that the chain was made in.
local function sameOrder(self)
  local order, ordered = self.order, self.ordered
  if not ordered or #order ~= #ordered then
    return false
  end
  for i = 1, #order do
    if order[i] ~= ordered[i] then
      return false
    end
  end
  return true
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
end

-- Makes moonshine's chain anew, at a size, with the effects of the components.
function Chain:_build(w, h)
  self:_sort()
  self.ordered = kept(self.ordered, self.order)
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
      if differs(sent[k], v) then
        built[name][k] = v
        sent[k] = kept(sent[k], v)
      end
    end
  end
end

local placed

-- Makes the chain when it is new, its effects changed or the size changed, as effects such as filmgrain measure when they
-- are made, and sends what changed.
function Chain:_ready(w, h)
  if self.dirty or not self.built or not sameOrder(self) or w ~= self.width or h ~= self.height then
    self:_build(w, h)
  end
  self:_settle()
end

-- The engine calls it in place of drawing the group, and gives it draw, which draws the group.
-- moonshine draws its nodes into canvases of the size of what it draws into: the window, or push's canvas when a
-- onlr.screen holds it, and its effects measure with that size, the chain's, through ONLR's copy (library/ONLR.md). It draws its result where the drawing is, so the group's nodes are drawn with the drawing's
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
  self:_ready(w, h)

  local ox, oy = love.graphics.transformPoint(0, 0)
  local ax, ay = love.graphics.transformPoint(1, 0)
  local bx, by = love.graphics.transformPoint(0, 1)
  placed = placed or love.math.newTransform()
  placed:setMatrix(ax - ox, bx - ox, 0, ox, ay - oy, by - oy, 0, oy, 0, 0, 1, 0, 0, 0, 0, 1)
  love.graphics.push()
  love.graphics.origin()
  local ok, err = pcall(self.built.draw, function()
    love.graphics.push()
    love.graphics.applyTransform(placed)
    draw()
    love.graphics.pop()
  end)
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
