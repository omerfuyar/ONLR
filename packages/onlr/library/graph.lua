-- Graphs (DESIGN 6.8): reading a graph, building its code, and naming the block of a line of it. The types of blocks are the
-- families' files in blocks/, and wires.lua says which kinds the pins have and which wires can join. The built code is a line
-- for each block that gives values, a local named after the block, after the lines of the blocks that feed it.
-- No function here uses LÖVE while this file loads: conf.lua loads the engine before LÖVE's other modules.

local data = require("onlr.library.data")
local wires = require("onlr.library.wires")

local graph = {}

-- The families of blocks, each a file of blocks/, in the order that the list of blocks shows them (DESIGN 13.9).
local FAMILIES = { "property", "math" }

-- The types by their full names, such as math.add, with their builds.
---@type table<string, onlr.BlockType>?
local loaded

local function load()
  if not loaded then
    loaded = {}
    local order = 0
    for _, family in ipairs(FAMILIES) do
      for _, t in ipairs(require("onlr.library.blocks." .. family)) do
        order = order + 1
        local full = family .. "." .. t.name
        local copy = {}
        for k, v in pairs(t) do
          copy[k] = v
        end
        copy.name, copy.family, copy.order = full, family, order
        loaded[full] = copy
      end
    end
  end
  return loaded
end

local function plain(value)
  if type(value) ~= "table" then
    return value
  end
  local out = {}
  for k, v in pairs(value) do
    if type(v) ~= "function" then
      out[k] = plain(v)
    end
  end
  return out
end

---Every type of block, as data that the link sends and wires.lua reads (DESIGN 6.8, 12.5): by its full name, such as
---math.add, its name, family, label, graphs, inputs, outputs, accepts, property, flowIn, flowOuts and order, without its build.
---@return table<string, onlr.BlockType>
function graph.types()
  local out = {}
  for name, t in pairs(load()) do
    out[name] = plain(t)
  end
  return out
end

---A graph's kind by its folder (DESIGN 6.8): "script" in ira-scripts/, "shader" in ira-shaders/, or nil for another file.
---@param path string
---@return "script"|"shader"|nil
function graph.kind(path)
  if path:match("^ira%-scripts/") then
    return "script"
  elseif path:match("^ira%-shaders/") then
    return "shader"
  end
end

---Reads a graph's file, in the sandbox of data files (DESIGN 4), and gives it with its kind.
---@param path string such as "ira-scripts/door.lua"
---@return onlr.Graph
---@return "script"|"shader"
function graph.read(path)
  local kind = graph.kind(path)
  if not kind then
    error(path .. ": a graph is a file in ira-scripts/ or ira-shaders/", 0)
  end
  return data.read(path), kind
end

-- GLSL's type of each kind of an ira-shader's pins.
local GLSL = { number = "float", vector = "vec2", vector3 = "vec3", color = "vec4", bool = "bool", image = "Image" }
local SIZES = { number = 1, vector = 2, vector3 = 3, color = 4 }

-- A number as Lua writes it, in the fewest digits that give it back.
local function luaNumber(n)
  if n ~= n then
    return "0/0"
  elseif n == math.huge or n == -math.huge then
    return (n < 0 and "-" or "") .. "math.huge"
  elseif n == math.floor(n) and math.abs(n) < 2 ^ 53 then
    return ("%d"):format(n)
  end
  for digits = 14, 17 do
    local text = ("%." .. digits .. "g"):format(n)
    if tonumber(text) == n then
      return text
    end
  end
  return ("%.17g"):format(n)
end

-- A number as GLSL writes a float, with its point.
local function glslNumber(n)
  local text = luaNumber(n)
  if not text:find("[%.e]") then
    text = text .. ".0"
  end
  return text
end

-- The numbers of a value, as many as its kind has: a number repeated into each, a vector's x, y and z, a colour's list, with
-- 0 for a missing number and 1 for a missing alpha (DESIGN 6.8).
local function numbersOf(value, size)
  if type(value) == "number" then
    local out = {}
    for i = 1, size do
      out[i] = value
    end
    return out
  end
  value = type(value) == "table" and value or {}
  local out = {}
  for i, key in ipairs({ "x", "y", "z", "w" }) do
    if i <= size then
      out[i] = tonumber(value[key] or value[i]) or (i == 4 and 1 or 0)
    end
  end
  return out
end

-- The code of a value of a kind, as a literal of Lua or GLSL: what an input that no wire feeds builds from its field.
local function literal(value, kind, graphKind)
  if graphKind == "shader" then
    local size = SIZES[kind]
    if kind == "bool" then
      return tostring(value == true)
    elseif not size then
      error(("a %s has no value in GLSL"):format(kind), 0)
    end
    local numbers = numbersOf(value, size)
    local first, same = numbers[1], true
    for i, n in ipairs(numbers) do
      same = same and n == first
      numbers[i] = glslNumber(n)
    end
    if size == 1 then
      return numbers[1]
    end
    -- a vector of one number repeated is written as GLSL repeats it: vec4(1.0)
    return ("%s(%s)"):format(GLSL[kind], same and numbers[1] or table.concat(numbers, ", "))
  end
  if kind == "bool" then
    return tostring(value == true)
  elseif kind == "number" or kind == "integer" then
    return luaNumber(tonumber(value) or numbersOf(value, 1)[1])
  elseif kind == "string" then
    return ("%q"):format(tostring(value or ""))
  elseif kind == "vector" then
    local n = numbersOf(value, 2)
    return ("{ x = %s, y = %s }"):format(luaNumber(n[1]), luaNumber(n[2]))
  elseif kind == "color" then
    local n = numbersOf(value == nil and 1 or value, 4)
    for i = 1, 4 do
      n[i] = luaNumber(n[i])
    end
    return "{ " .. table.concat(n, ", ") .. " }"
  end
  return "nil" -- an image or a node, which only a wire gives
end

-- The GLSL that gives a value of one kind as another: a number repeated into each, the first numbers of a longer vector, or
-- a shorter one with 0 and an alpha of 1 (DESIGN 6.8). In Lua an integer is a number already, and no other kinds meet.
local function convert(code, from, to, graphKind)
  if graphKind ~= "shader" or from == to then
    return code
  end
  local a, b = SIZES[from], SIZES[to]
  if a == 1 then
    return ("%s(%s)"):format(GLSL[to], code)
  elseif b == 1 then
    return code .. ".x"
  elseif a > b then
    return code .. "." .. ("xyzw"):sub(1, b)
  elseif b == 4 then
    return ("vec4(%s%s, 1.0)"):format(code, a == 2 and ", 0.0" or "")
  end
  return ("vec3(%s, 0.0)"):format(code)
end

-- The blocks that give values, each after those that feed it, else in the graph's order.
local function ordered(g, byId, types)
  local out, seen = {}, {}
  local function visit(block)
    if seen[block.id] then
      return
    end
    seen[block.id] = true
    for _, pin in ipairs(types[block.type].inputs or {}) do
      local id = wires.parse(block.inputs and block.inputs[pin.name])
      if id and byId[id] then
        visit(byId[id])
      end
    end
    if types[block.type].outputs and types[block.type].outputs[1] then
      out[#out + 1] = block
    end
  end
  for _, block in ipairs(g.blocks or {}) do
    visit(block)
  end
  return out
end

local function pinOf(pins, name)
  for _, pin in ipairs(pins or {}) do
    if pin.name == name then
      return pin
    end
  end
end

-- The local of a block's output: its type's own name and its id, and the output's name when it has more than one.
local function localName(block, t, output)
  local name = t.name:match("[^%.]+$") .. "_" .. block.id
  if #t.outputs > 1 then
    name = name .. "_" .. output
  end
  return name
end

-- Adds the lines of the given blocks' values to a list, in their order. A flow's function, as an event's, will take the lines
-- of the values that it needs this way.
local function valueLines(g, byId, types, kinds, graphKind, blocks, out)
  -- a pin's kind, a block's any pins being numbers while no wire decides them, as their fields are (DESIGN 6.8)
  local function pinKind(id, kind)
    if kind == "any" then
      kind = kinds[id].any
    end
    return kind == "any" and "number" or kind
  end
  for _, block in ipairs(blocks) do
    out.block = block.id
    local t = types[block.type]
    local k = kinds[block.id]
    local values = block.values or {}
    local inputs, fed = {}, {}
    for _, pin in ipairs(t.inputs or {}) do
      local want = pinKind(block.id, k.inputs[pin.name])
      local id, output = wires.parse(block.inputs and block.inputs[pin.name])
      if id then
        local from = byId[id]
        local ft = types[from.type]
        fed[pin.name] = localName(from, ft, output)
        inputs[pin.name] = convert(fed[pin.name], pinKind(id, kinds[id].outputs[output]), want, graphKind)
      else
        local value = values[pin.name]
        if value == nil then
          value = pin.default
        end
        inputs[pin.name] = literal(value, want, graphKind)
      end
    end
    local property
    if t.property then
      for _, p in ipairs(g.properties or {}) do
        if p.name == values.name then
          property = p
        end
      end
    end
    local any = pinKind(block.id, "any")
    -- the code of one number of an ira-script's vector or colour: a field of the local that feeds it, or the number itself
    local function part(name, i)
      if fed[name] then
        return fed[name] .. (any == "vector" and (i == 1 and ".x" or ".y") or ("[%d]"):format(i))
      end
      local value = values[name]
      if value == nil then
        value = pinOf(t.inputs, name).default
      end
      return luaNumber(numbersOf(value, any == "vector" and 2 or 4)[i])
    end
    ---@type onlr.BlockBuild
    local ctx = { inputs = inputs, any = any, graph = graphKind, values = values, property = property, part = part }
    local built = assert(t.build, "a type of block has no build")(ctx)
    for _, pin in ipairs(t.outputs) do
      local code = type(built) == "table" and built[pin.name] or built
      local name = localName(block, t, pin.name)
      local line
      if graphKind == "shader" then
        line = ("%s %s = %s;"):format(GLSL[pinKind(block.id, k.outputs[pin.name])] or "float", name, code)
      else
        line = ("local %s = %s"):format(name, code)
      end
      out.code[#out.code + 1] = line
      out.lines[#out.lines + 1] = block.id
    end
  end
end

---Builds a graph's code (DESIGN 6.8): for an ira-script, Lua whose lines read the component as self; for an ira-shader, the
---lines of GLSL's effect function. A block that gives values is a line of its own, `local add_c4k8wd = get_k7p1fe + 2`, after
---the lines of the blocks that feed it; an input that no wire feeds takes its block's value, else its type's default. A graph
---that cannot be built gives nil and its first problem (wires.check), which names its block.
---@param g onlr.Graph
---@param graphKind "script"|"shader"
---@return string? code the code's text, its lines parted by "\n"
---@return string[]|onlr.GraphError lines for each line, the id of the block that it came from; or the problem
function graph.build(g, graphKind)
  local types = load()
  if type(g) ~= "table" or type(g.blocks) ~= "table" then
    return nil, { message = "a graph has a list of blocks" }
  end
  local problems = wires.check(g, types, graphKind)
  if problems[1] then
    return nil, problems[1]
  end
  local byId = {}
  for _, block in ipairs(g.blocks) do
    byId[block.id] = block
  end
  local kinds = wires.kinds(g, types, graphKind)
  local out = { code = {}, lines = {} }
  local ok, err = pcall(valueLines, g, byId, types, kinds, graphKind, ordered(g, byId, types), out)
  if not ok then
    return nil, { block = out.block, message = tostring(err) }
  end
  return table.concat(out.code, "\n"), out.lines
end

---The block that a line of a graph's built code came from (DESIGN 6.8), so an error names it.
---@param lines string[] what graph.build gave with the code
---@param line integer the line's number, from 1
---@return string? id
function graph.blockOf(lines, line)
  return lines[line]
end

return graph
