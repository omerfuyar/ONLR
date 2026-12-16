-- The math family of blocks (DESIGN 6.8): numbers, vectors, colours, texts and toggles, and what joins them. Each type gives
-- its pins and its build, which makes the code of its output from its inputs' code. graph.lua gives each input's code in the
-- kind that the block's pins have, so a build never converts: in an ira-script a vector is a table of x and y and a colour a
-- list of four, and in an ira-shader both are GLSL's vectors, whose operators and functions work on each number.

local wires = require("onlr.library.wires")
local curve = require("onlr.library.curve")

-- How many numbers each kind of an ira-script's that has several holds: a vector's x and y, and a colour's four.
local COUNTS = { vector = 2, color = 4 }

-- The Lua that does the same to each number of an ira-script's values: make gets the code of one number of each input, in
-- the order of names, and gives the code of that number of the result. GLSL's operators and functions work on each number
-- themselves, so in an ira-shader make gets the inputs' code.
local function each(ctx, names, make)
  local count = ctx.graph == "script" and COUNTS[ctx.any]
  local function args(i)
    local list = {}
    for n, name in ipairs(names) do
      list[n] = i and ctx.part(name, i) or ctx.inputs[name]
    end
    return list
  end
  if not count then
    return make(unpack(args(nil)))
  end
  local out = {}
  for i = 1, count do
    out[i] = (ctx.any == "vector" and (i == 1 and "x = " or "y = ") or "") .. make(unpack(args(i)))
  end
  return "{ " .. table.concat(out, ", ") .. " }"
end

-- A type that joins two values with an operator, the same in Lua and GLSL.
local function operator(name, label, op, default, accepts)
  return {
    name = name,
    label = label,
    graphs = { "script", "shader" },
    inputs = { { name = "a", kind = "any", default = default }, { name = "b", kind = "any", default = default } },
    outputs = { { name = "result", kind = "any" } },
    accepts = accepts,
    build = function(ctx)
      return each(ctx, { "a", "b" }, function(a, b)
        return a .. " " .. op .. " " .. b
      end)
    end,
  }
end

-- A type that calls a function of Lua's math and of GLSL by the same name, on each number. graphs, when given, limits it to
-- those kinds of graph, as GLSL's mix, which Lua's math lacks, is an ira-shader's only.
local function call(name, label, inputs, graphs)
  local names, pins = {}, {}
  for i, input in ipairs(inputs) do
    names[i] = input[1]
    pins[i] = { name = input[1], kind = "any", default = input[2] }
  end
  return {
    name = name,
    label = label,
    graphs = graphs or { "script", "shader" },
    inputs = pins,
    outputs = { { name = "result", kind = "any" } },
    accepts = { "integer", "number", "vector", "vector3", "color" },
    build = function(ctx)
      if ctx.graph == "shader" then
        local args = {}
        for i, n in ipairs(names) do
          args[i] = ctx.inputs[n]
        end
        return name .. "(" .. table.concat(args, ", ") .. ")"
      end
      return each(ctx, names, function(...)
        if name == "clamp" then
          local value, low, high = ...
          return ("math.min(math.max(%s, %s), %s)"):format(value, low, high)
        end
        return ("math.%s(%s)"):format(name, table.concat({ ... }, ", "))
      end)
    end,
  }
end

-- A type of an ira-script's that joins toggles.
local function logic(name, label, op)
  return {
    name = name,
    label = label,
    graphs = { "script" },
    inputs = { { name = "a", kind = "bool", default = false }, { name = "b", kind = "bool", default = false } },
    outputs = { { name = "result", kind = "bool" } },
    build = function(ctx)
      return ctx.inputs.a .. " " .. op .. " " .. ctx.inputs.b
    end,
  }
end

-- An expression's code (DESIGN 6.8): its tokens again, each input's name replaced by code(name), in brackets, a call of Lua's
-- math under math., pi as a number, and in an ira-shader each whole number as a float, as GLSL's numbers are.
local EXPRESSION = "a * 2 + b"

local function expressionCode(tokens, graphKind, code)
  local out = {}
  for _, token in ipairs(tokens) do
    local text = token.text
    if token.kind == "name" then
      text = wires.CONSTANTS[text] and (graphKind == "script" and "math.pi" or wires.CONSTANTS[text]) or "(" .. code(text) .. ")"
    elseif token.kind == "call" and graphKind == "script" then
      text = "math." .. text
    elseif token.kind == "number" and graphKind == "shader" and not text:find("[%.eE]") then
      text = text .. ".0"
    elseif text == "," then
      text = ", "
    elseif token.kind == "symbol" and text ~= "(" and text ~= ")" then
      text = " " .. text .. " "
    end
    out[#out + 1] = text
  end
  return (table.concat(out):gsub("  +", " "):gsub("^ ", ""):gsub("%( ", "("))
end

local NUMBERS = { "integer", "number", "vector", "vector3", "color" }

local SHADER = { "shader" }

-- The numbers of an ira-shader's vector, by their names, as GLSL's swizzles name them: a colour's r is its x.
local PARTS = { "x", "y", "z", "w" }
local SIZES = { number = 1, vector = 2, vector3 = 3, color = 4 }

---@type onlr.BlockType[]
local types = {
  operator("add", "Add", "+", 0, NUMBERS),
  operator("subtract", "Subtract", "-", 0, NUMBERS),
  operator("multiply", "Multiply", "*", 1, NUMBERS),
  -- an integer divided is no integer, so an integer's wire makes it a number
  operator("divide", "Divide", "/", 1, { "number", "vector", "vector3", "color" }),
  call("min", "Min", { { "a", 0 }, { "b", 0 } }),
  call("max", "Max", { { "a", 0 }, { "b", 0 } }),
  call("clamp", "Clamp", { { "value", 0 }, { "min", 0 }, { "max", 1 } }),
  {
    name = "equal",
    label = "Equal",
    graphs = { "script", "shader" },
    inputs = { { name = "a", kind = "any", default = 0 }, { name = "b", kind = "any", default = 0 } },
    outputs = { { name = "result", kind = "bool" } },
    build = function(ctx)
      if ctx.graph == "shader" then
        -- a number, 1 or 0, as an ira-shader's toggles are; vectors are equal when each of their numbers is
        return ("float(%s == %s)"):format(ctx.inputs.a, ctx.inputs.b)
      end
      local count = COUNTS[ctx.any]
      if not count then
        return ctx.inputs.a .. " == " .. ctx.inputs.b
      end
      local out = {}
      for i = 1, count do
        out[i] = ctx.part("a", i) .. " == " .. ctx.part("b", i)
      end
      return table.concat(out, " and ")
    end,
  },
  {
    name = "less",
    label = "Less",
    graphs = { "script", "shader" },
    inputs = { { name = "a", kind = "number", default = 0 }, { name = "b", kind = "number", default = 0 } },
    outputs = { { name = "result", kind = "bool" } },
    build = function(ctx)
      if ctx.graph == "shader" then
        return ("float(%s < %s)"):format(ctx.inputs.a, ctx.inputs.b)
      end
      return ctx.inputs.a .. " < " .. ctx.inputs.b
    end,
  },
  -- one line of maths, whose names are its inputs (DESIGN 6.8): in an ira-script it runs on each number of a vector or a colour
  {
    name = "expression",
    label = "Expression",
    graphs = { "script", "shader" },
    options = { { name = "expression", kind = "string", default = EXPRESSION } },
    pinsOf = { option = "expression", rule = "expression" },
    inputs = {},
    outputs = { { name = "result", kind = "any" } },
    accepts = NUMBERS,
    build = function(ctx)
      local tokens, names = wires.expression(ctx.values.expression or EXPRESSION)
      tokens = assert(tokens, names)
      ---@cast names string[]
      if ctx.graph == "shader" then
        return expressionCode(tokens, "shader", function(name)
          return ctx.inputs[name]
        end)
      end
      return each(ctx, names, function(...)
        local args, codes = { ... }, {}
        for i, name in ipairs(names) do
          codes[name] = args[i]
        end
        return expressionCode(tokens, "script", function(name)
          return codes[name]
        end)
      end)
    end,
  },
  logic("and", "And", "and"),
  logic("or", "Or", "or"),
  {
    name = "not",
    label = "Not",
    graphs = { "script" },
    inputs = { { name = "value", kind = "bool", default = false } },
    outputs = { { name = "result", kind = "bool" } },
    build = function(ctx)
      return "not " .. ctx.inputs.value
    end,
  },
  {
    name = "random",
    label = "Random",
    graphs = { "script" },
    inputs = { { name = "min", kind = "number", default = 0 }, { name = "max", kind = "number", default = 1 } },
    outputs = { { name = "result", kind = "number" } },
    -- LÖVE's generator, which love.math.setRandomSeed seeds, as a script's love.math.random
    build = function(ctx)
      return ("%s + love.math.random() * (%s - %s)"):format(ctx.inputs.min, ctx.inputs.max, ctx.inputs.min)
    end,
  },
  -- GLSL's functions, which work on each number: an ira-shader's only
  call("mix", "Mix", { { "a", 0 }, { "b", 1 }, { "t", 0.5 } }, SHADER),
  call("step", "Step", { { "edge", 0.5 }, { "value", 0 } }, SHADER),
  call("smoothstep", "Smoothstep", { { "low", 0 }, { "high", 1 }, { "value", 0 } }, SHADER),
  call("sin", "Sin", { { "value", 0 } }, SHADER),
  call("cos", "Cos", { { "value", 0 } }, SHADER),
  call("fract", "Fract", { { "value", 0 } }, SHADER),
  {
    name = "length",
    label = "Length",
    graphs = SHADER,
    inputs = { { name = "value", kind = "any", default = 0 } },
    outputs = { { name = "result", kind = "number" } },
    accepts = { "number", "vector", "vector3", "color" },
    build = function(ctx)
      return "length(" .. ctx.inputs.value .. ")"
    end,
  },
  -- a vector or a colour into its numbers, named as GLSL's swizzles are: a colour's r is x; a number that it lacks is 0
  {
    name = "split",
    label = "Split",
    graphs = SHADER,
    inputs = { { name = "value", kind = "any", default = 0 } },
    outputs = {
      { name = "x", kind = "number" },
      { name = "y", kind = "number" },
      { name = "z", kind = "number" },
      { name = "w", kind = "number" },
    },
    accepts = { "number", "vector", "vector3", "color" },
    build = function(ctx)
      local size = SIZES[ctx.any] or 1
      local out = {}
      for i, part in ipairs(PARTS) do
        if size == 1 then
          out[part] = i == 1 and ctx.inputs.value or "0.0"
        else
          out[part] = i <= size and ctx.inputs.value .. "." .. part or "0.0"
        end
      end
      return out
    end,
  },
  -- numbers into a colour, a vector of three and a vector, as Shader Graph's Combine gives RGBA, RGB and RG
  {
    name = "combine",
    label = "Combine",
    graphs = SHADER,
    inputs = {
      { name = "x", kind = "number", default = 0 },
      { name = "y", kind = "number", default = 0 },
      { name = "z", kind = "number", default = 0 },
      { name = "w", kind = "number", default = 1 },
    },
    outputs = {
      { name = "xyzw", kind = "color" },
      { name = "xyz", kind = "vector3" },
      { name = "xy", kind = "vector" },
    },
    build = function(ctx)
      local i = ctx.inputs
      return {
        xyzw = ("vec4(%s, %s, %s, %s)"):format(i.x, i.y, i.z, i.w),
        xyz = ("vec3(%s, %s, %s)"):format(i.x, i.y, i.z),
        xy = ("vec2(%s, %s)"):format(i.x, i.y),
      }
    end,
  },
  -- a value through a curve that the author draws, as Godot's and Unity's curve blocks remap one: a number, or each number of a vector
  -- or a colour, as the other blocks of maths take any; the block's own curve, built into the code once, or a curve property's, which
  -- a Get gives (DESIGN 6.8). An ira-shader builds its own curve as a function of its own, and an ira-script as a curve at its top.
  {
    name = "curve",
    label = "Curve",
    graphs = { "script", "shader" },
    declares = function(block)
      if block.inputs and block.inputs.curve then
        return { curve.SEGMENT, curve.curveFunction() }
      end
      local own = block.values and block.values.curve
      return { curve.SEGMENT, curve.code(type(own) == "table" and own or nil, "onlr_curve_" .. block.id) }
    end,
    heads = function(block)
      if block.inputs and block.inputs.curve then
        return {}
      end
      local own = block.values and block.values.curve
      return { ("local curve_%s = onlr.curve.new(%s)"):format(block.id, curve.lua(type(own) == "table" and own or nil)) }
    end,
    inputs = {
      { name = "curve", kind = "curve", default = { { x = 0, y = 0 }, { x = 1, y = 1 } } },
      { name = "value", kind = "any", default = 0, given = "uv.x", givenKind = "number", givenLabel = "the drawn place's x" },
    },
    outputs = { { name = "value", kind = "any" } },
    accepts = NUMBERS,
    build = function(ctx)
      if ctx.graph == "shader" then
        if ctx.fed.curve then
          return ("onlr_curve(%s, %s)"):format(ctx.inputs.curve, ctx.inputs.value)
        end
        return ("onlr_curve_%s(%s)"):format(ctx.id, ctx.inputs.value)
      end
      local own = ctx.fed.curve and ctx.inputs.curve or "curve_" .. ctx.id
      return each(ctx, { "value" }, function(value)
        return ("%s:at(%s)"):format(own, value)
      end)
    end,
  },
}

-- what each type does, which the editor shows as its block's tooltip and its entry's in the list of blocks (DESIGN 13.9)
local DOCS = {
  add = "Adds a and b: numbers, or vectors and colours part by part",
  subtract = "Takes b from a",
  multiply = "Multiplies a by b; a colour times a colour tints it",
  divide = "Divides a by b",
  min = "The smaller of a and b",
  max = "The larger of a and b",
  clamp = "Keeps value between min and max",
  equal = "Whether a and b are equal; in an ira-shader 1 when they are, else 0",
  less = "Whether a is less than b; in an ira-shader 1 when it is, else 0",
  expression = "A formula typed in its field, such as a * 2 + b: each name in it becomes an input",
  ["not"] = "True when its value is false, false when it is true",
  random = "A random number between min and max, a new one each time it runs",
  ["and"] = "True when a and b are both true",
  ["or"] = "True when a or b is true",
  mix = "Blends a into b by t: 0 gives a, 1 gives b, 0.5 half of each",
  step = "0 while value is below edge, 1 from edge on: a hard edge",
  smoothstep = "0 below low, 1 above high, and a smooth curve between: a soft edge",
  sin = "The sine of an angle in radians, from -1 to 1: with Time, a wave",
  cos = "The cosine of an angle in radians, from -1 to 1",
  fract = "The part after the point, so 2.75 gives 0.75: makes a pattern repeat",
  length = "How long a vector is, such as the distance from the middle",
  split = "Takes a vector or a colour apart into its numbers: x, y, z and w, which are a colour's red, green, blue and alpha",
  combine = "Makes a vector or a colour from numbers",
  curve = "Gives the curve's y at Value's x, from 0 to 1: the drawn place's x when no wire gives one. Shape the curve in the block, "
    .. "or give it a curve property with a wire",
}
for _, t in ipairs(types) do
  t.doc = t.doc or DOCS[t.name]
end

return types
