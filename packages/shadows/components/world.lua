-- The component type shadows.world: a group (DESIGN 5) that draws its node and all under it, then darkens them where
-- no light reaches. The lights are shadows.light components on its node or under it, and what blocks them are
-- shadows.caster components. It is Shädows' LightWorld, drawn where the drawing is, so a camera above it moves the light
-- with the world.
local onlr = require("onlr")
require("shadows") -- the library, which makes its modules ready to require
local LightWorld = require("shadows.LightWorld")

---Lighting world that darkens unlit areas under this node.
---@class shadows.world : onlr.Component
---@field private picture love.Canvas? the world's nodes, drawn and lit, before they go where the drawing goes
---@field private lit table? Shädows' LightWorld
---@field private members table[] its lights, casters, normals and particle lights, synced before draw
---@field private normals shadows.normal[] normal-mapped sprites shaded onto each light's canvas
---@field private lightHeights table<table, number>? per-light elevation for normal-map shading (weak keys)
---@field private side number? the side of the square whose light Shädows draws, in what the world draws into
---@field private shown table[]? in the node view, the lights and casters that it enabled at its last draw
local World = {}

World.description = "Lighting world that darkens unlit areas under this node."

World.color = onlr.property.color({ 0, 0, 0, 1 }, {
  description = "Ambient color multiplied over unlit areas",
})

World.quality = onlr.property.choice("high", {
  choices = { "low", "medium", "high" },
  description = "Shadow map resolution and edge smoothing",
})

-- Shädows' world, made when it is first needed: its lights and casters may load before it on the same node.
---@return table
function World:_world()
  if not self.lit then
    self.lit = LightWorld:new()
    self.lit.DrawNormals = function(_, light)
      self:_drawNormals(light)
    end
  end
  return self.lit
end

function World:_add(member)
  self.members = self.members or {}
  self.members[#self.members + 1] = member
end

function World:_remove(member)
  for i, m in ipairs(self.members or {}) do
    if m == member then
      table.remove(self.members, i)
      return
    end
  end
end

function World:_addNormal(normal)
  self.normals = self.normals or {}
  self.normals[#self.normals + 1] = normal
end

function World:_removeNormal(normal)
  for i, n in ipairs(self.normals or {}) do
    if n == normal then
      table.remove(self.normals, i)
      return
    end
  end
end

function World:_setHeight(light, height)
  local heights = self.lightHeights
  if not heights then
    heights = setmetatable({}, { __mode = "k" })
    self.lightHeights = heights
  end
  if heights[light] ~= height then
    heights[light] = height
    light:InvalidateAppearance()
  end
end

function World:_drawNormals(light)
  local normals = self.normals
  if not normals or #normals == 0 then
    return
  end
  local lx, ly = light:GetPosition()
  local radius = light:GetRadius()
  local height = (self.lightHeights and self.lightHeights[light]) or 40
  local dpi = light.Canvas and light.Canvas:getDPIScale() or 1
  for _, normal in ipairs(normals) do
    normal:_drawForLight(light, lx, ly, radius, height, dpi)
  end
end

function World:load()
  self.members = self.members or {}
  self.normals = self.normals or {}
  self:_world()
end

-- The engine calls it in place of drawing the group, and gives it draw, which draws the group.
---@param draw fun()
function World:drawTree(draw)
  local lit = self:_world()
  local target = love.graphics.getCanvas()
  local w, h, dpi
  if target then
    w, h, dpi = target:getWidth(), target:getHeight(), target:getDPIScale()
  else
    w, h, dpi = love.graphics.getWidth(), love.graphics.getHeight(), love.graphics.getDPIScale()
  end

  -- Shädows draws the light of a square of the world, unturned, at a place and a scale. The square is around the middle
  -- of what the world draws into, and its side is that rectangle's diagonal, so it covers the rectangle at any angle of a
  -- camera above, and changes size only when the rectangle does. The light is then drawn turned as the drawing is.
  local ox, oy = love.graphics.transformPoint(0, 0)
  local ax, ay = love.graphics.transformPoint(1, 0)
  local scale = math.sqrt((ax - ox) ^ 2 + (ay - oy) ^ 2)
  local side = math.ceil(math.sqrt(w * w + h * h))
  local cx, cy = love.graphics.inverseTransformPoint(w / 2, h / 2)
  local half = side / 2 / scale

  love.graphics.push("all")
  -- Shädows draws into canvases of its own, where a scissor of what the world draws into, such as onlr.screen's, means
  -- nothing and would cut them
  love.graphics.setScissor()
  if side ~= self.side then
    lit:Resize(side, side)
    self.side = side
  end
  if lit:GetSettings():GetQuality() ~= self.quality then
    lit:SetQuality(self.quality)
  end
  lit:SetColor(self.color[1], self.color[2], self.color[3], self.color[4] or 1)
  lit:SetPosition(cx - half, cy - half, scale)
  for _, member in ipairs(self.members) do
    member:_sync()
  end
  lit:Update()
  love.graphics.pop()

  -- The light darkens the world's own nodes only, not what drew before its node (DESIGN 11.3): the nodes draw into a
  -- picture of their own, cleared to transparent, with the drawing's place; the light is multiplied into the picture, which
  -- leaves its transparent pixels transparent; and the picture draws where the nodes would have.
  local picture = self.picture
  if not picture or picture:getWidth() ~= w or picture:getHeight() ~= h or picture:getDPIScale() ~= dpi then
    picture = love.graphics.newCanvas(w, h, { dpiscale = dpi })
    self.picture = picture
  end
  love.graphics.push("all")
  love.graphics.setCanvas({ picture, stencil = true })
  love.graphics.clear(0, 0, 0, 0)
  draw()
  -- the light, at its square's corner in the world, turned and scaled as the drawing is
  love.graphics.translate(cx - half, cy - half)
  love.graphics.scale(1 / scale)
  love.graphics.setBlendMode("multiply", "premultiplied")
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(lit:GetCamera().Canvas, 0, 0)
  love.graphics.pop()

  love.graphics.push("all")
  love.graphics.origin()
  love.graphics.setColor(1, 1, 1, 1)
  -- the picture holds colours multiplied by their alpha, as a canvas does
  love.graphics.setBlendMode("alpha", "premultiplied")
  love.graphics.draw(picture, 0, 0)
  love.graphics.pop()
end

-- Its lights and casters in its nodes, which are on and whose nodes are active, up to the nodes of another world. In the node view
-- they enable in no frame, so the world finds them at each draw.
---@param node onlr.Node
---@param found table[]
local function gather(node, found, top)
  local own = node.components.shadows
  if not top and own.world then
    return
  end
  if not node:isActive() then
    return
  end
  if own.light and own.light:isEnabled() then
    found[#found + 1] = own.light
  end
  local parts = rawget(node.components, "particles")
  if own.particles and own.particles:isEnabled() and parts and rawget(parts, "emitter") then
    found[#found + 1] = own.particles
  end
  if own.caster and own.caster:isEnabled() and node.components.onlr.shape then
    found[#found + 1] = own.caster
  end
  if own.normal and own.normal:isEnabled() and node.components.onlr.sprite then
    found[#found + 1] = own.normal
  end
  for _, child in ipairs(node:getChildren()) do
    gather(child, found)
  end
end

-- In the node view the world darkens its nodes as the game does at its start (DESIGN 6.5, 11.14): it enables in Shädows the lights
-- and casters that it finds there, and takes out those that went, such as one that the preview made anew after a change.
---@param draw fun()
function World:drawTreeEditor(draw)
  local found, kept = {}, {}
  gather(self.node, found, true)
  for _, member in ipairs(found) do
    kept[member] = true
    if member.world ~= self then
      member:enable()
    end
  end
  for _, member in ipairs(self.shown or {}) do
    if not kept[member] then
      member:disable()
    end
  end
  self.shown, self.members = found, { unpack(found) }
  self:drawTree(draw)
end

function World:destroy()
  self.lit, self.side = nil, nil
end

-- Not called by the engine: scripts call these.

---Shädows' LightWorld, for what the components do not do, such as its rooms and stars.
---@return table
function World:get()
  return self:_world()
end

return World
