-- Graphs (DESIGN 6.8): reading a graph, building its code, and naming the block of a line of it. The types of blocks are the
-- families' files in blocks/, and wires.lua says which kinds the pins have and which wires can join. The built code is a line
-- for each block that gives values, a local named after the block, after the lines of the blocks that feed it.
-- No function here uses LÖVE while this file loads: conf.lua loads the engine before LÖVE's other modules.

local data = require("onlr.library.data")
local wires = require("onlr.library.wires")

local graph = {}

-- The families of blocks, each a file of blocks/, in the order that the list of blocks shows them (DESIGN 13.9).
local FAMILIES = { "input", "property", "math", "output" }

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

-- The blocks that give values, each after those that feed it, else in the graph's order: every block of the graph, or only
-- those that the given blocks need, themselves among them.
local function ordered(g, byId, types, roots)
  local out, seen = {}, {}
  local function visit(block)
    if seen[block.id] then
      return
    end
    seen[block.id] = true
    local t = types[block.type]
    for _, pin in ipairs(t and t.inputs or {}) do
      local id = wires.parse(block.inputs and block.inputs[pin.name])
      if id and byId[id] then
        visit(byId[id])
      end
    end
    if t and t.outputs and t.outputs[1] then
      out[#out + 1] = block
    end
  end
  for _, block in ipairs(roots or g.blocks or {}) do
    visit(block)
  end
  return out, seen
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

-- A pin's kind, a block's any pins being numbers while no wire decides them, as their fields are (DESIGN 6.8).
local function pinKind(kinds, id, kind)
  if kind == "any" then
    kind = kinds[id].any
  end
  return kind == "any" and "number" or kind
end

-- What a block's build gets (onlr.BlockBuild): each input's code, from the local of the block that feeds it, converted to the
-- input's kind, else from its value or its type's default as a literal.
local function context(g, byId, types, kinds, graphKind, block)
  local t = types[block.type]
  local k = kinds[block.id]
  local values = block.values or {}
  local inputs, fed = {}, {}
  for _, pin in ipairs(t.inputs or {}) do
    local want = pinKind(kinds, block.id, k.inputs[pin.name])
    local id, output = wires.parse(block.inputs and block.inputs[pin.name])
    if id then
      local from = byId[id]
      local ft = types[from.type]
      fed[pin.name] = localName(from, ft, output)
      inputs[pin.name] = convert(fed[pin.name], pinKind(kinds, id, kinds[id].outputs[output]), want, graphKind)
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
  local any = pinKind(kinds, block.id, "any")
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
  return { inputs = inputs, any = any, graph = graphKind, values = values, property = property, part = part }
end

-- Adds the lines of the given blocks' values to a list, in their order. A flow's function, as an event's, will take the lines
-- of the values that it needs this way.
local function valueLines(g, byId, types, kinds, graphKind, blocks, out)
  for _, block in ipairs(blocks) do
    out.block = block.id
    local t = types[block.type]
    local k = kinds[block.id]
    local built = assert(t.build, "a type of block has no build")(context(g, byId, types, kinds, graphKind, block))
    for _, pin in ipairs(t.outputs) do
      local code = type(built) == "table" and built[pin.name] or built
      local name = localName(block, t, pin.name)
      local line
      if graphKind == "shader" then
        line = ("%s %s = %s;"):format(GLSL[pinKind(kinds, block.id, k.outputs[pin.name])] or "float", name, code)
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

-- GLSL's type of each kind of an ira-shader's properties (DESIGN 6.7, 6.8): a whole number is an int, which property.get makes
-- a float, as the pins' numbers are.
local EXTERNS = { bool = "bool", integer = "int", number = "number", vector = "vec2", color = "vec4", image = "Image" }

-- The names that a property of an ira-shader cannot have: effect's arguments, the engine's time, LÖVE's words and GLSL's.
local RESERVED = {}
for word in ([[color tex uv screen time effect extern number Image Texel attribute const uniform varying break continue do
  for while if else in out inout float int void bool true false lowp mediump highp precision invariant discard return mat2
  mat3 mat4 vec2 vec3 vec4 ivec2 ivec3 ivec4 bvec2 bvec3 bvec4 sampler2D samplerCube struct]]):gmatch("%S+") do
  RESERVED[word] = true
end

-- A number of a note, without an exponent, as shader.lua reads notes.
local function noteNumber(n)
  local text = ("%.6f"):format(tonumber(n) or 0):gsub("0+$", ""):gsub("%.$", "")
  return text == "-0" and "0" or text
end

-- The note at the end of a property's extern (DESIGN 6.7): its colour, its range, its default and its description, so a
-- shader's values read from the built GLSL are the graph's properties, as from a GLSL file's text.
local function noteOf(p)
  local options = type(p.options) == "table" and p.options or {}
  local words = {}
  if p.kind == "color" then
    words[#words + 1] = "color"
  end
  if (p.kind == "number" or p.kind == "integer") and tonumber(options.min) and tonumber(options.max) then
    words[#words + 1] = noteNumber(options.min) .. " to " .. noteNumber(options.max)
  end
  if p.kind == "bool" then
    words[#words + 1] = "default " .. tostring(p.default == true)
  elseif p.kind ~= "image" then
    local size = SIZES[p.kind == "integer" and "number" or p.kind]
    local numbers = numbersOf(p.default == nil and p.kind == "color" and 1 or p.default or 0, size)
    for i, n in ipairs(numbers) do
      numbers[i] = noteNumber(n)
    end
    words[#words + 1] = "default " .. table.concat(numbers, " ")
  end
  local description = type(options.description) == "string" and options.description:gsub("%s+", " ") or nil
  local note = table.concat(words, ", ")
  if description and description ~= "" then
    note = note == "" and description or note .. ": " .. description
  end
  return note
end

-- The externs of an ira-shader's properties, each with its note, and the first property that cannot be one.
local function externs(g)
  local out, problem = {}, nil
  for _, p in ipairs(type(g.properties) == "table" and g.properties or {}) do
    local name, glslType = p.name, EXTERNS[p.kind]
    if type(name) ~= "string" or not name:match("^[%a_][%w_]*$") or RESERVED[name] or name:match("^gl_")
      or name:match("^love_") or name:find("__", 1, true) then
      problem = problem or { message = ("the property %s cannot be a name of GLSL: rename it"):format(tostring(name)) }
    elseif not glslType then
      problem = problem or { message = ("the property %s is a %s, which an ira-shader cannot have"):format(name, tostring(p.kind)) }
    else
      local note = noteOf(p)
      out[#out + 1] = ("extern %s %s;%s"):format(glslType, name, note ~= "" and " // " .. note or "")
    end
  end
  return out, problem
end

-- A value of a kind as a colour, as Unity's Shader Graph previews it (DESIGN 13.9): a number grey, a vector's x red and y
-- green, a vector of three as red, green and blue, and a colour itself.
local function asColor(code, kind)
  if kind == "number" then
    return ("vec4(vec3(%s), 1.0)"):format(code)
  elseif kind == "vector" then
    return ("vec4(%s, 0.0, 1.0)"):format(code)
  elseif kind == "vector3" then
    return ("vec4(%s, 1.0)"):format(code)
  elseif kind == "color" then
    return code
  elseif kind == "bool" then
    return ("vec4(vec3(%s ? 1.0 : 0.0), 1.0)"):format(code)
  end
  error(("a value of the kind %s has no picture"):format(tostring(kind)), 0)
end

local function indexOf(g)
  local byId = {}
  for _, block in ipairs(g.blocks) do
    if type(block.id) == "string" then
      byId[block.id] = block
    end
  end
  return byId
end

-- A whole pixel shader of LÖVE's that returns a block's value (DESIGN 6.8): the result block's input, or a block's output as a
-- colour. Only the blocks that it needs are built; every property is an extern, and a type's declaration, as time's, is
-- declared once when a block that it needs has it.
local function shaderOf(g, types, root, output)
  local head, problem = externs(g)
  if problem then
    return nil, problem
  end
  local byId = indexOf(g)
  local kinds = wires.kinds(g, types, "shader")
  local blocks, needed = ordered(g, byId, types, { root })
  local out = { code = {}, lines = {} }
  local ok, err = pcall(function()
    valueLines(g, byId, types, kinds, "shader", blocks, out)
    out.block = root.id
    local t = types[root.type]
    local result
    if output then
      result = asColor(localName(root, t, output), pinKind(kinds, root.id, kinds[root.id].outputs[output]))
    else
      result = t.build(context(g, byId, types, kinds, "shader", root))
    end
    out.code[#out.code + 1] = "return " .. result .. ";"
    out.lines[#out.lines + 1] = root.id
  end)
  if not ok then
    return nil, { block = out.block, message = tostring(err) }
  end
  local text, lines = {}, {}
  local function add(line, block)
    text[#text + 1] = line
    lines[#text] = block
  end
  for _, line in ipairs(head) do
    add(line)
  end
  local declared = {}
  for _, block in ipairs(g.blocks) do
    local declares = needed[block.id] and types[block.type].declares
    if declares and not declared[declares] then
      declared[declares] = true
      add(declares)
    end
  end
  if text[1] then
    add("")
  end
  add("vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {")
  for i, line in ipairs(out.code) do
    add("  " .. line, out.lines[i])
  end
  add("}")
  return table.concat(text, "\n") .. "\n", lines
end

---Builds an ira-shader's whole GLSL (DESIGN 6.7, 6.8): a pixel shader of LÖVE's, GLSL ES 1.00 on a phone, with an extern for
---each property, its note giving the inspector its range, colour, default and description, extern number time when a time
---block is used, and effect, whose lines are those of the blocks that the Output block needs, then the return of its colour.
---A graph that cannot be built, has no Output block, or a property that cannot be an extern, gives nil and the problem.
---@param g onlr.Graph
---@return string? source
---@return table<integer, string>|onlr.GraphError lines for each line of the source, its block's id, nil for the wrapper's lines; or the problem
function graph.glsl(g)
  local types = load()
  if type(g) ~= "table" or type(g.blocks) ~= "table" then
    return nil, { message = "a graph has a list of blocks" }
  end
  local problems = wires.check(g, types, "shader")
  if problems[1] then
    return nil, problems[1]
  end
  for _, block in ipairs(g.blocks) do
    if types[block.type].result then
      return shaderOf(g, types, block, nil)
    end
  end
  return nil, { message = "an ira-shader needs an Output block, whose colour it gives" }
end

---Builds a shader that gives one block's value as its colour (DESIGN 6.8, 13.9): a number grey, a vector's x red and y green, a
---vector of three as red, green and blue, and a colour itself, as Unity's Shader Graph previews it. It holds only the blocks
---that this one needs, and fails only on their problems. A block without outputs, the Output block, gives the whole shader.
---@param g onlr.Graph
---@param id string the block's id
---@param output string? the output's name: its first when nil
---@return string? source
---@return table<integer, string>|onlr.GraphError lines each line's block, as graph.glsl's; or the problem
function graph.blockGlsl(g, id, output)
  local types = load()
  if type(g) ~= "table" or type(g.blocks) ~= "table" then
    return nil, { message = "a graph has a list of blocks" }
  end
  local byId = indexOf(g)
  local block = byId[id]
  if not block then
    return nil, { message = "no block " .. tostring(id) }
  end
  local t = types[block.type]
  if not t then
    return nil, { block = id, message = "no type of block " .. tostring(block.type) }
  end
  local _, needed = ordered(g, byId, types, { block })
  for _, problem in ipairs(wires.check(g, types, "shader")) do
    if not problem.block or needed[problem.block] then
      return nil, problem
    end
  end
  if not t.outputs[1] then
    return shaderOf(g, types, block, nil)
  end
  output = output or t.outputs[1].name
  if not pinOf(t.outputs, output) then
    return nil, { block = id, message = ("%s has no output %s"):format(t.label, tostring(output)) }
  end
  return shaderOf(g, types, block, output)
end

---The externs of an ira-shader's properties, each a line with its note (DESIGN 6.7), as graph.glsl declares them: the text that
---shader.values reads an ira-shader's values from. A property that cannot be an extern is left out, and graph.glsl names it.
---@param g onlr.Graph
---@return string
function graph.externs(g)
  return table.concat((externs(type(g) == "table" and g or {})), "\n")
end

---A graph's problem as an error's text, naming the file and the block (DESIGN 6.8): "ira-shaders/wave.lua: block c4k8wd: ...",
---as a GLSL file's error names its file and line.
---@param path string
---@param problem onlr.GraphError
---@return string
function graph.message(path, problem)
  if problem.block then
    return ("%s: block %s: %s"):format(path, problem.block, problem.message)
  end
  return ("%s: %s"):format(path, problem.message)
end

---The block that a line of a graph's built code came from (DESIGN 6.8), so an error names it.
---@param lines table<integer, string> what graph.build, graph.glsl or graph.blockGlsl gave with the code
---@param line integer the line's number, from 1
---@return string? id
function graph.blockOf(lines, line)
  return lines[line]
end

return graph
