-- The math family of blocks (DESIGN 6.8): numbers, vectors, colours, texts and toggles, and what joins them. Each type gives
-- its pins and its build, which makes the code of its output from its inputs' code. graph.lua gives each input's code in the
-- kind that the block's pins have, so a build never converts: in an ira-script a vector is a table of x and y and a colour a
-- list of four, and in an ira-shader both are GLSL's vectors, whose operators and functions work on each number.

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

-- A type that calls a function of Lua's math and of GLSL by the same name, on each number.
local function call(name, label, inputs)
  local names, pins = {}, {}
  for i, input in ipairs(inputs) do
    names[i] = input[1]
    pins[i] = { name = input[1], kind = "any", default = input[2] }
  end
  return {
    name = name,
    label = label,
    graphs = { "script", "shader" },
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

local NUMBERS = { "integer", "number", "vector", "vector3", "color" }

---@type onlr.BlockType[]
return {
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
    graphs = { "script" },
    inputs = { { name = "a", kind = "any", default = 0 }, { name = "b", kind = "any", default = 0 } },
    outputs = { { name = "result", kind = "bool" } },
    build = function(ctx)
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
    graphs = { "script" },
    inputs = { { name = "a", kind = "number", default = 0 }, { name = "b", kind = "number", default = 0 } },
    outputs = { { name = "result", kind = "bool" } },
    build = function(ctx)
      return ctx.inputs.a .. " < " .. ctx.inputs.b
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
}
