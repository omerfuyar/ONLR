-- The component type onlr.shader: draws its node and all under it through shaders, in passes (DESIGN 6.7, 10). It is a
-- group (5). The first pass follows covers: with draws, each draw of its nodes goes through its shader; with picture, its
-- nodes draw into one picture, which its shader shades. Each later pass shades the picture that the pass before it gave.
-- A pass's blend combines its result with what is under it: the picture before it, or, for a first pass that shades each draw,
-- what the draw lands on. A pass's shader that declares extern Image nodes gets the picture of the nodes as they drew.
local onlr = require("onlr")
local shaders = require("onlr.library.shader")

---Shader pass entry.
---@class onlr.ShaderPass
---@field shader love.Shader?
---@field blend string normal, or one of LÖVE's blend modes
---@field values table<string, any>

---Applies custom GLSL shaders or ira-shaders to this node and its children.
---@class onlr.shader : onlr.Component
---@field passes onlr.ShaderPass[]
local Shader = {}

Shader.description = "Draws this node and all under it through shaders, one pass after another."

Shader.covers = onlr.property.choice("draws", {
  choices = { "draws", "picture" },
  description = "What the first pass shades: each draw on its own, or one picture of all the nodes",
})
Shader.passes = onlr.property.list(onlr.property.group({
  shader = onlr.property.shader({ description = "GLSL file or ira-shader asset" }),
  blend = onlr.property.choice("normal", {
    choices = { "normal", "add", "subtract", "multiply", "screen", "lighten", "darken" },
    description = "How the pass's result mixes with what is under it; normal shows the result as it is",
  }),
  values = onlr.property.values({ description = "Shader uniform overrides" }),
}), {
  description = "Shader passes applied in order",
  -- the packages' effects, such as moonshine's glow, each the passes that it needs (DESIGN 11.11)
  presets = { field = "effects", label = "Add effect" },
})

-- The pictures that the passes draw into, by their names, kept while the size of what they draw into stays: one and two, which the
-- passes take in turn; read, what a pass's shader reads; nodes, the nodes as they drew; and mixed, a result that a blend then mixes.
---@type table<string, love.Canvas>
Shader._canvases = nil

-- LÖVE's blend for the blend of a first pass that shades each draw: LÖVE takes multiply, lighten and darken only with
-- premultiplied colours.
local ALPHA = { multiply = "premultiplied", lighten = "premultiplied", darken = "premultiplied" }

-- Draws with a shader and a blend, and sets back the shader and the blend that were set before.
local function through(s, blend, draw)
  local before = love.graphics.getShader()
  local mode, alpha = love.graphics.getBlendMode()
  love.graphics.setShader(s)
  if blend ~= "normal" then
    love.graphics.setBlendMode(blend, ALPHA[blend] or "alphamultiply")
  end
  draw()
  love.graphics.setShader(before)
  love.graphics.setBlendMode(mode, alpha)
end

-- The picture of that name, of the size of what the drawing goes into, the window or push's canvas, at its pixel density.
---@param name string
---@return love.Canvas
function Shader:_canvas(name)
  local target = love.graphics.getCanvas()
  local w, h, dpi
  if target then
    w, h, dpi = target:getWidth(), target:getHeight(), target:getDPIScale()
  else
    w, h, dpi = love.graphics.getWidth(), love.graphics.getHeight(), love.graphics.getDPIScale()
  end
  self._canvases = self._canvases or {}
  local canvas = self._canvases[name]
  if not canvas or canvas:getWidth() ~= w or canvas:getHeight() ~= h or canvas:getDPIScale() ~= dpi then
    if canvas then
      canvas:release()
    end
    canvas = love.graphics.newCanvas(w, h, { dpiscale = dpi })
    if name == "one" or name == "two" then
      -- unmultiply reads between their pixels, whatever the game's default filter is
      canvas:setFilter("linear", "linear")
    end
    self._canvases[name] = canvas
  end
  return canvas
end

-- Draws into a picture, cleared to transparent, with the drawing's place and none of its canvas.
local function into(canvas, draw)
  love.graphics.push("all")
  love.graphics.setCanvas({ canvas, stencil = true })
  love.graphics.clear(0, 0, 0, 0)
  draw()
  love.graphics.pop()
end

-- A picture holds colours multiplied by their alpha, as every canvas does, and LÖVE's blending multiplies what a shader gives. So a
-- shader reads the picture's colours divided by their alpha, as the nodes drew them and as an image's are (DESIGN 10). A transparent
-- pixel takes the colour of those around it, so a shader that reads between two pixels, as a ripple does, darkens no edge.
local UNMULTIPLY = [[
vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  vec4 c = Texel(tex, uv);
  if (c.a > 0.0) {
    return vec4(c.rgb / c.a, c.a);
  }
  vec2 d = 0.5 / love_ScreenSize.xy;
  vec4 near = Texel(tex, uv + d) + Texel(tex, uv - d) + Texel(tex, uv + vec2(d.x, -d.y)) + Texel(tex, uv + vec2(-d.x, d.y));
  return vec4(near.rgb / max(near.a, 0.001), 0.0);
}
]]
local unmultiply

-- The picture that a shader reads, made from a canvas.
local function readable(canvas, out)
  unmultiply = unmultiply or love.graphics.newShader(UNMULTIPLY)
  love.graphics.push("all")
  love.graphics.reset()
  love.graphics.setCanvas(out)
  love.graphics.setShader(unmultiply)
  love.graphics.setBlendMode("replace", "premultiplied")
  love.graphics.draw(canvas, 0, 0)
  love.graphics.pop()
  return out
end

-- Draws a picture through a shader, with no place, so it is not moved twice.
local function shade(canvas, s)
  love.graphics.push("all")
  love.graphics.origin()
  love.graphics.setShader(s)
  love.graphics.setColor(1, 1, 1, 1)
  -- LÖVE's own blending: a shader that gives a colour to a transparent pixel, as a tint does, leaves it transparent
  love.graphics.setBlendMode("alpha", "alphamultiply")
  love.graphics.draw(canvas, 0, 0)
  love.graphics.pop()
end

-- Draws a picture as it is, which holds colours multiplied by their alpha: replacing what is under it, or over it.
local function copy(canvas, mode)
  love.graphics.push("all")
  love.graphics.origin()
  love.graphics.setShader()
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.setBlendMode(mode, "premultiplied")
  love.graphics.draw(canvas, 0, 0)
  love.graphics.pop()
end

-- Mixes a pass's result with the picture under it. LÖVE's add keeps the alpha under it, so what it adds where nothing is would
-- only brighten the ground later, and vanish on a light one: the result's alpha then goes over it on its own (DESIGN 10).
local function blendInto(canvas, mode)
  copy(canvas, mode)
  if mode == "add" then
    love.graphics.push("all")
    love.graphics.setColorMask(false, false, false, true)
    copy(canvas, "alpha")
    love.graphics.pop()
  end
end

-- The engine calls it in place of drawing the group, and gives it draw, which draws the group. The passes without a shader
-- are passed over; without any, the group draws as it would without the component.
---@param draw fun()
function Shader:drawTree(draw)
  -- the list of passes that draw is kept, so a frame makes no table
  local passes = self._passes or {}
  self._passes = passes
  local count, reads = 0, false
  for _, pass in ipairs(self.passes or {}) do
    if pass.shader then
      count = count + 1
      passes[count] = pass
      reads = reads or shaders.has(pass.shader, "nodes")
    end
  end
  for i = #passes, count + 1, -1 do
    passes[i] = nil
  end
  if #passes == 0 then
    draw()
    return
  end
  local first = passes[1]
  local blend = first.blend or "normal"
  -- components that name one file share its shader, so each pass sends its values before it draws
  shaders.send(first.shader, first.values)
  if self.covers ~= "picture" and shaders.has(first.shader, "nodes") then
    onlr.warn("The first pass shades each draw, so it gets no picture of the nodes: set Covers to picture")
  end
  if #passes == 1 and self.covers ~= "picture" then
    through(first.shader, blend, draw)
    return
  end
  -- the nodes go into the first picture: with draws through the first shader, which then is done
  local one = self:_canvas("one")
  local canvas, rest = one, 1
  if self.covers == "picture" then
    into(one, draw)
  else
    into(one, function()
      through(first.shader, blend, draw)
    end)
    rest = 2
  end
  -- a pass that reads nodes gets a picture of them that stays while the passes go on
  local nodes = reads and readable(one, self:_canvas("nodes")) or nil
  -- each pass but the last shades the picture into another one; the last shades it into what the drawing goes into, unless it
  -- mixes with the picture before it, which it then does in another picture, drawn after
  for i = rest, #passes do
    local pass = passes[i]
    local mix = pass.blend or "normal"
    if i > 1 then
      shaders.send(pass.shader, pass.values)
    end
    if shaders.has(pass.shader, "nodes") then
      pass.shader:send("nodes", nodes)
    end
    local read = i == rest and nodes or readable(canvas, self:_canvas("read"))
    if i == #passes and mix == "normal" then
      shade(read, pass.shader)
    else
      -- LÖVE's blends want a result with its colours multiplied by their alpha, so one that mixes is drawn into a picture first
      local mixed
      if mix ~= "normal" then
        mixed = self:_canvas("mixed")
        into(mixed, function()
          shade(read, pass.shader)
        end)
      end
      local other = self:_canvas(canvas == one and "two" or "one")
      into(other, function()
        if mixed then
          copy(canvas, "replace")
          blendInto(mixed, mix)
        else
          shade(read, pass.shader)
        end
      end)
      canvas = other
      if i == #passes then
        copy(canvas, "alpha")
      end
    end
  end
end

-- The pictures go with the component, not when the garbage collector finds them, as each holds the window's size in the graphics
-- card's memory.
function Shader:destroy()
  for _, canvas in pairs(self._canvases or {}) do
    canvas:release()
  end
  self._canvases = nil
end

-- The node view's time of this component: 0, and moving while its node is chosen, so a shader that moves with time plays
-- there as an animation does (DESIGN 6.5, 10).
Shader._editorTime = 0

---@param dt number
function Shader:updateEditor(dt)
  self._editorTime = self._editorTime + dt
end

-- In the node view, the passes draw as in the game, with the component's own time in place of the game's.
---@param draw fun()
function Shader:drawTreeEditor(draw)
  for _, pass in ipairs(self.passes or {}) do
    if pass.shader and shaders.has(pass.shader, "time") then
      pass.shader:send("time", self._editorTime)
    end
  end
  self:drawTree(draw)
end

return Shader
