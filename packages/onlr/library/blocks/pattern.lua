-- The pattern family of blocks (DESIGN 6.8): an ira-shader's noises, cells, checkers and colour ramps, each made at a place,
-- its UV, which is the drawn place when no wire gives one, so a block alone already fills the sprite. Each declares the GLSL
-- functions that it calls, named onlr_, which the shader holds once however many blocks call them.

local gradient = require("onlr.library.gradient")

-- a number from 0 to 1 for each place, the same each time, from which the others are made. The place is wrapped to 289 first, so a
-- far place, such as a UV that time moves on, keeps the fraction that the hash needs: a float of 32 bits has none left above about
-- 8 million, where the hash gave 0 for every place (DESIGN 6.8). So the patterns repeat every 289 whole places.
local HASH = [[float onlr_hash(vec2 p) {
  p = fract(mod(p, 289.0) * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}]]

-- smooth noise, Perlin's: a slope of its own at each whole place, blended between them, from 0 to 1
local NOISE = [[float onlr_noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  float a = onlr_hash(i) * 6.2831853;
  float b = onlr_hash(i + vec2(1.0, 0.0)) * 6.2831853;
  float c = onlr_hash(i + vec2(0.0, 1.0)) * 6.2831853;
  float d = onlr_hash(i + vec2(1.0, 1.0)) * 6.2831853;
  float ab = mix(dot(vec2(cos(a), sin(a)), f), dot(vec2(cos(b), sin(b)), f - vec2(1.0, 0.0)), u.x);
  float cd = mix(dot(vec2(cos(c), sin(c)), f - vec2(0.0, 1.0)), dot(vec2(cos(d), sin(d)), f - vec2(1.0, 1.0)), u.x);
  return clamp(mix(ab, cd, u.y) * 0.7071 + 0.5, 0.0, 1.0);
}]]

-- value noise: a number of its own at each whole place, blended between them, blockier than Perlin's
local VALUE_NOISE = [[float onlr_valueNoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(onlr_hash(i), onlr_hash(i + vec2(1.0, 0.0)), u.x), mix(onlr_hash(i + vec2(0.0, 1.0)), onlr_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}]]

-- cells, Worley's: a point in each whole square; the distance to the nearest, and a number of that point's own. GLSL ES
-- loops only to constant bounds, as these.
local CELLS = [[vec2 onlr_cells(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  float best = 8.0;
  float cell = 0.0;
  for (int y = -1; y <= 1; y++) {
    for (int x = -1; x <= 1; x++) {
      vec2 o = vec2(float(x), float(y));
      float h = onlr_hash(i + o);
      vec2 r = o + vec2(h, onlr_hash(i + o + h)) - f;
      float d = dot(r, r);
      if (d < best) {
        best = d;
        cell = onlr_hash(i + o + 17.0);
      }
    }
  }
  return vec2(sqrt(best), cell);
}]]

local RAMP = gradient.rampFunction()

-- A number as GLSL writes a float, with its point.
local function float(n)
  local text = ("%g"):format(n)
  return text:find("[%.e]") and text or text .. ".0"
end

-- the place that a pattern is made at: the drawn place when no wire gives one (DESIGN 6.8)
local function uvPin()
  return { name = "uv", kind = "vector", given = "uv", givenLabel = "the drawn place" }
end

-- The octaves of a noise, from 1 to 8: a dropdown, as GLSL ES loops only to constant bounds, so each octave is built.
local OCTAVES = {}
for i = 1, 8 do
  OCTAVES[i] = tostring(i)
end

-- The places that a gradient's shapes give, from 0 to 1, by their names.
local SHAPES = {
  Linear = function(uv)
    return ("(%s).x"):format(uv)
  end,
  Radial = function(uv)
    return ("(length(%s - vec2(0.5)) * 2.0)"):format(uv)
  end,
  Angle = function(uv)
    return ("(atan((%s).y - 0.5, (%s).x - 0.5) / 6.2831853 + 0.5)"):format(uv, uv)
  end,
}

---@type onlr.BlockType[]
local types = {
  {
    name = "noise",
    label = "Noise",
    graphs = { "shader" },
    declares = { HASH, NOISE },
    inputs = { uvPin(), { name = "scale", kind = "number", default = 8 } },
    options = { { name = "octaves", choices = OCTAVES, default = "4" } },
    outputs = { { name = "value", kind = "number" } },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      -- each octave twice as fine and half as strong, summed and brought back to 0 to 1
      local count = math.max(1, math.min(8, math.floor(tonumber(ctx.values.octaves) or 4)))
      local p = ("(%s) * %s"):format(ctx.inputs.uv, ctx.inputs.scale)
      if count == 1 then
        return ("onlr_noise(%s)"):format(p)
      end
      local terms, total = {}, 0
      for i = 1, count do
        local strength = 0.5 ^ (i - 1)
        total = total + strength
        terms[i] = ("onlr_noise(%s * %s) * %s"):format(p, float(2 ^ (i - 1)), float(strength))
      end
      return ("(%s) / %s"):format(table.concat(terms, " + "), float(total))
    end,
  },
  {
    name = "valueNoise",
    label = "Value Noise",
    graphs = { "shader" },
    declares = { HASH, VALUE_NOISE },
    inputs = { uvPin(), { name = "scale", kind = "number", default = 8 } },
    outputs = { { name = "value", kind = "number" } },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return ("onlr_valueNoise((%s) * %s)"):format(ctx.inputs.uv, ctx.inputs.scale)
    end,
  },
  {
    name = "cells",
    label = "Cells",
    graphs = { "shader" },
    declares = { HASH, CELLS },
    inputs = { uvPin(), { name = "scale", kind = "number", default = 5 } },
    outputs = { { name = "distance", kind = "number" }, { name = "cell", kind = "number" } },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local call = ("onlr_cells((%s) * %s)"):format(ctx.inputs.uv, ctx.inputs.scale)
      return { distance = call .. ".x", cell = call .. ".y" }
    end,
  },
  {
    name = "checkers",
    label = "Checkers",
    graphs = { "shader" },
    inputs = {
      uvPin(),
      { name = "count", kind = "number", default = 8 },
      { name = "a", kind = "color", default = { 0, 0, 0, 1 } },
      { name = "b", kind = "color", default = { 1, 1, 1, 1 } },
    },
    outputs = { { name = "color", kind = "color" } },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local uv, count = ctx.inputs.uv, ctx.inputs.count
      return ("mix(%s, %s, mod(floor((%s).x * %s) + floor((%s).y * %s), 2.0))"):format(ctx.inputs.a, ctx.inputs.b, uv, count, uv, count)
    end,
  },
  {
    name = "gradient",
    label = "Gradient",
    graphs = { "shader" },
    -- a ramp of a property needs the function that reads its array; the block's own is built into the code
    declares = function(block)
      return block.inputs and block.inputs.ramp and { RAMP } or {}
    end,
    inputs = {
      { name = "ramp", kind = "gradient", default = gradient.plain(nil) },
      uvPin(),
      { name = "value", kind = "number", givenLabel = "the shape's" },
    },
    options = { { name = "shape", choices = { "Linear", "Radial", "Angle" }, default = "Linear" } },
    outputs = { { name = "color", kind = "color" } },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local t = ctx.fed.value and ctx.inputs.value or (SHAPES[ctx.values.shape] or SHAPES.Linear)(ctx.inputs.uv)
      if ctx.fed.ramp then
        return ("onlr_ramp(%s, %s)"):format(ctx.inputs.ramp, t)
      end
      local own = ctx.values.ramp
      return gradient.code(type(own) == "table" and own or nil, t)
    end,
  },
}

-- what each type does, which the editor shows as its block's tooltip and its entry's in the list of blocks (DESIGN 13.9)
local DOCS = {
  noise = "Smooth noise from 0 to 1, as clouds or smoke: Scale is how many bumps across the sprite, and each octave adds finer ones",
  valueNoise = "Blockier noise from 0 to 1, a value of its own at each whole place blended between them",
  cells = "Cells, as stones or scales: Distance to the nearest cell's middle, and a number of each cell's own from 0 to 1",
  checkers = "A checkerboard of two colours, Count squares across",
  gradient = "A colour ramp: the colour at a place along its Shape, or at Value, from 0 to 1, when a wire gives one",
}
for _, t in ipairs(types) do
  t.doc = t.doc or DOCS[t.name]
end

return types
