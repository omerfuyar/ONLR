-- Graphs (DESIGN 6.8): reading a graph, building its code, and naming the block of a line of it. The types of blocks are the
-- families' files in blocks/, and wires.lua says which kinds the pins have and which wires can join. The built code is a line
-- for each block that gives values, a local named after what it holds, after the lines of the blocks that feed it. An
-- ira-script is built into a component type's Lua (graph.lua), which the engine loads as a script's (graph.loadScript, DESIGN 6.1).
-- No function here uses LÖVE while this file loads: conf.lua loads the engine before LÖVE's other modules.

local data = require("onlr.library.data")
local gradient = require("onlr.library.gradient")
local curve = require("onlr.library.curve")
local wires = require("onlr.library.wires")

local graph = {}

-- The GLSL function that gives a gradient property's colour at a place (gradient.rampFunction), which a shader declares once.
graph.RAMP = gradient.rampFunction()
-- The GLSL functions that give a curve property's y at an x (curve.curveFunction), each of which a shader declares once.
graph.CURVE = { curve.SEGMENT, curve.curveFunction() }

-- The families of blocks, each a file of blocks/, in the order that the list of blocks shows them (DESIGN 13.9).
local FAMILIES = { "event", "flow", "value", "input", "property", "node", "math", "pattern", "text", "table", "call", "debug", "output" }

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

---A graph's kind by its folder (DESIGN 6.8, 11.2): "script" in ira-scripts/, "shader" in ira-shaders/, the project's or a
---package's, packages/bump/ira-scripts/, or nil for another file.
---@param path string
---@return "script"|"shader"|nil
function graph.kind(path)
  local inner = path:match("^packages/[%w_]+/(.*)$") or path
  if inner:match("^ira%-scripts/") then
    return "script"
  elseif inner:match("^ira%-shaders/") then
    return "shader"
  end
end

---The component type of an ira-script's file (DESIGN 6.8, 11.2): door for ira-scripts/door.lua, enemies.bat for
---ira-scripts/enemies/bat.lua, and bump.door for a package's, packages/bump/ira-scripts/door.lua; nil for another file.
---@param path string
---@return string?
function graph.typeName(path)
  local package, inner = path:match("^packages/([%w_]+)/ira%-scripts/(.+)%.lua$")
  if package then
    return package .. "." .. inner:gsub("/", ".")
  end
  local own = path:match("^ira%-scripts/(.+)%.lua$")
  return own and (own:gsub("/", "."))
end

---Reads a graph's file, in the sandbox of data files (DESIGN 4), and gives it with its kind.
---@param path string such as "ira-scripts/door.lua"
---@return onlr.Graph
---@return "script"|"shader"
function graph.read(path)
  local kind = graph.kind(path)
  if not kind then
    error(path .. ": a graph is a file in ira-scripts/ or ira-shaders/, the project's or a package's", 0)
  end
  return data.read(path), kind
end

-- GLSL's type of each kind of an ira-shader's pins.
local GLSL = { number = "float", vector = "vec2", vector3 = "vec3", color = "vec4", bool = "bool", image = "Image" }
-- The kinds of an ira-shader's values that GLSL ES cannot keep in a local, an image and a gradient's or a curve's array: a block
-- that gives one gives its code to each block that reads it, as a property's name (DESIGN 6.8).
local INLINE = { image = true, gradient = true, curve = true }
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
    return wires.quoted(tostring(value or ""))
  elseif kind == "vector" then
    local n = numbersOf(value, 2)
    return ("{ x = %s, y = %s }"):format(luaNumber(n[1]), luaNumber(n[2]))
  elseif kind == "vector3" then
    local n = numbersOf(value, 3)
    return ("{ x = %s, y = %s, z = %s }"):format(luaNumber(n[1]), luaNumber(n[2]), luaNumber(n[3]))
  elseif kind == "color" then
    local n = numbersOf(value == nil and 1 or value, 4)
    for i = 1, 4 do
      n[i] = luaNumber(n[i])
    end
    return "{ " .. table.concat(n, ", ") .. " }"
  end
  if kind == "node" then
    return "self.node" -- a node that no wire gives is the component's own (DESIGN 6.8)
  elseif kind == "onlr.Component" then
    return "self" -- and so is a component, as the property family's Get and Set read (DESIGN 6.8)
  end
  return "nil" -- an image, which only a wire gives
end

-- The code that gives a value of one kind as another (DESIGN 6.8): in Lua a toggle as 1 or 0, as an ira-shader's toggles are,
-- a number in each number of a vector or a colour, as GLSL repeats it, and an integer is a number already; in GLSL a number repeated into each, the first numbers of a longer vector, or a shorter
-- one with 0 and an alpha of 1.
local function convert(code, from, to, graphKind)
  if graphKind ~= "shader" then
    if from == "bool" and to ~= "bool" and to ~= "value" then
      code, from = ("(%s and 1 or 0)"):format(code), "number"
    end
    if (from == "number" or from == "integer") and to == "vector" then
      return ("{ x = %s, y = %s }"):format(code, code)
    elseif (from == "number" or from == "integer") and to == "color" then
      return ("{ %s, %s, %s, %s }"):format(code, code, code, code)
    end
    return code
  elseif from == to then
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

-- Whether a type runs in a flow, as an event, a branch or a set do: its values are made where the flow runs it, not as lines of
-- their own.
local function flows(t)
  return t ~= nil and (t.flowIn == true or t.flowOuts ~= nil)
end

-- The blocks that give values, each after those that feed it, else in the graph's order: every block of the graph, or only
-- those that the given blocks need, themselves among them. A block that runs in a flow is none of them, and what feeds it is
-- reached only from it as a given block: an ira-script builds those before each flow block that needs them (DESIGN 6.8).
local function ordered(g, byId, types, roots)
  local out, seen = {}, {}
  local function visit(block, root)
    local t = wires.typeOf(types, block)
    if seen[block.id] or (flows(t) and not root) then
      return
    end
    seen[block.id] = true
    for _, pin in ipairs(t and t.inputs or {}) do
      local id = wires.parse(block.inputs and block.inputs[pin.name])
      if id and byId[id] then
        visit(byId[id], false)
      end
    end
    if t and not flows(t) and t.outputs and t.outputs[1] then
      out[#out + 1] = block
    end
  end
  for _, block in ipairs(roots or g.blocks or {}) do
    visit(block, roots ~= nil)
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

-- The names that the built code's locals cannot take (DESIGN 6.8): Lua's words and the globals that blocks' code reads, and
-- GLSL's words, its functions, and effect's arguments.
local function wordsOf(text)
  local set = {}
  for word in text:gmatch("%S+") do
    set[word] = true
  end
  return set
end
local LUA_WORDS = wordsOf([[and break do else elseif end false for function goto if in local nil not or repeat return then true
  until while self onlr love done _G _VERSION assert collectgarbage dofile error getmetatable ipairs load loadfile loadstring
  next pairs pcall print rawequal rawget rawset require select setmetatable tonumber tostring type unpack xpcall coroutine
  debug io math os package string table bit jit getfenv setfenv module]])
local GLSL_WORDS = wordsOf([[color tex uv screen time effect extern number Image Texel attribute const uniform varying break
  continue do for while if else in out inout float int void bool true false lowp mediump highp precision invariant discard
  return mat2 mat3 mat4 vec2 vec3 vec4 ivec2 ivec3 ivec4 bvec2 bvec3 bvec4 sampler2D samplerCube struct radians degrees sin
  cos tan asin acos atan pow exp log exp2 log2 sqrt inversesqrt abs sign floor ceil fract mod min max clamp mix step
  smoothstep length distance dot cross normalize faceforward reflect refract matrixCompMult lessThan lessThanEqual
  greaterThan greaterThanEqual equal notEqual any all not texture2D texture2DProj texture2DLod textureCube texture round
  trunc fwidth dFdx dFdy gammaToLinear linearToGamma]])

-- The outputs whose names say nothing of what they hold, whose locals take the block's name instead.
local GENERIC = { result = true, value = true, number = true, integer = true, string = true, boolean = true, table = true }

-- A block's label in lower camel case, as a local is named: "Get Name" is getName, "UV" is uv.
local function camel(label)
  local out = {}
  for word in tostring(label or ""):gmatch("[%w_]+") do
    if not out[1] then
      out[1] = word:upper() == word and word:lower() or word:sub(1, 1):lower() .. word:sub(2)
    else
      out[#out + 1] = word:sub(1, 1):upper() .. word:sub(2)
    end
  end
  local name = table.concat(out)
  return name:match("^[%a_][%w_]*$") and name or "value"
end

-- What a block's output holds, which its local is named after (DESIGN 6.8): a Get Property's property, a Get Node Field's field, a
-- Get Component's type, which own tells; else the output's own name, or, when that is generic, a call's function or the
-- block's label.
local function baseName(block, t, output)
  local values = block.values or {}
  local name
  if t.property then
    name = values.name
  elseif t.name == "node.get" then
    name = values.name
  elseif t.name == "node.getComponent" then
    name = tostring(values.type or ""):match("([%a_][%w_]*)$")
  end
  if type(name) == "string" and wires.isName(name) then
    return name, true
  elseif wires.isName(output) and not GENERIC[output] and not output:match("^result%d+$") then
    return output
  elseif t.call then
    local fn = tostring(t.call.code or t.call.label or ""):match("([%a_][%w_]*)$")
    if fn then
      return fn
    end
  end
  return camel(t.label)
end

-- The namer of a function's locals (DESIGN 6.8), which gives each block's output one name, the same each time it is asked:
-- what the output holds; when that is a word of the language or a reserved name, as an ira-shader's property, the block's
-- label, else the name with Value, tintValue; and a number after a name that another block's output took, title2. An event's output is its function's argument of that name.
local function namer(graphKind, reserved)
  local words = graphKind == "shader" and GLSL_WORDS or LUA_WORDS
  local taken, given = {}, {}
  local function isReserved(name)
    return words[name] or (reserved and reserved[name])
      or (graphKind == "shader" and (name:match("^gl_") or name:match("^love_") or name:find("__", 1, true))) or false
  end
  return function(block, t, output)
    if t.event then
      return output
    end
    local key = block.id .. "." .. output
    if given[key] then
      return given[key]
    end
    local base, own = baseName(block, t, output)
    if isReserved(base) then
      local label = camel(t.label)
      base = (not own and label ~= base and not isReserved(label)) and label or base .. "Value"
    end
    local name, n = base, 1
    while taken[name] or isReserved(name) do
      n = n + 1
      name = base .. n
    end
    taken[name], given[key] = true, name
    return name
  end
end

-- The outputs that a wire reads, by "id.output": the others are not built (DESIGN 6.8).
local function readOf(g)
  local read = {}
  for _, block in ipairs(g.blocks or {}) do
    for _, from in pairs(block.inputs or {}) do
      local id, output = wires.parse(from)
      if id then
        read[id .. "." .. tostring(output)] = true
      end
    end
  end
  return read
end

-- A pin's kind, a block's any pins being numbers while no wire decides them, as their fields are (DESIGN 6.8).
local function pinKind(kinds, id, kind)
  if kind == "any" then
    kind = kinds[id].any
  end
  return kind == "any" and "number" or kind
end

-- What a block's build gets (onlr.BlockBuild): each input's code, from the local of the block that feeds it, which names
-- gives, converted to the input's kind, else from its value or its type's default as a literal, or its type's given code. An
-- image, a gradient or a curve of an ira-shader is the feeding block's code itself (INLINE).
local context
function context(g, byId, types, kinds, graphKind, block, names)
  local t = wires.typeOf(types, block)
  local k = kinds[block.id]
  local values = block.values or {}
  local inputs, fed, fedKinds = {}, {}, {}
  local property
  if t.property then
    for _, p in ipairs(g.properties or {}) do
      if p.name == values.name then
        property = p
      end
    end
  end
  for _, pin in ipairs(t.inputs or {}) do
    local want = pinKind(kinds, block.id, k.inputs[pin.name])
    local id, output = wires.parse(block.inputs and block.inputs[pin.name])
    if id then
      local from = byId[id]
      local ft = wires.typeOf(types, from)
      local fromKind = pinKind(kinds, id, kinds[id].outputs[output])
      if graphKind == "shader" and INLINE[fromKind] then
        local built = ft.build(context(g, byId, types, kinds, graphKind, from, names))
        fed[pin.name] = type(built) == "table" and built[output] or built
      else
        fed[pin.name] = names(from, ft, output)
      end
      inputs[pin.name] = convert(fed[pin.name], fromKind, want, graphKind)
      fedKinds[pin.name] = fromKind
    elseif pin.given and graphKind == "shader" then
      -- an input that its type gives when no wire feeds it, as a pattern's UV the drawn place (DESIGN 6.8)
      inputs[pin.name] = convert(pin.given, pin.givenKind or want, want, graphKind)
    elseif want == "gradient" or want == "curve" then
      inputs[pin.name] = nil -- the block's own ramp or curve, in its values, which its build reads
    else
      local value = values[pin.name]
      if value == nil then
        value = pin.default
      end
      -- a choice is one of its words, its default or its first, never an empty text
      local words = value == nil and pin.kind == "property" and wires.choices(property)
      if property and words then
        value = property.default == nil and words[1] or property.default
      end
      inputs[pin.name] = literal(value, want, graphKind)
    end
  end
  local any = pinKind(kinds, block.id, "any")
  local leads, isFed = {}, {}
  for name, to in pairs(block.flow or {}) do
    leads[name] = byId[to] ~= nil
  end
  for name in pairs(fed) do
    isFed[name] = true
  end
  -- the code of one number of an ira-script's vector or colour: a field of the local that feeds it, or the number itself
  local function part(name, i)
    local from = fedKinds[name]
    if fed[name] and (from == "number" or from == "integer" or from == "bool") then
      return convert(fed[name], from, "number", graphKind) -- a number, which goes into each
    elseif fed[name] then
      return fed[name] .. (any == "vector" and (i == 1 and ".x" or ".y") or ("[%d]"):format(i))
    end
    local value = values[name]
    if value == nil then
      value = pinOf(t.inputs, name).default
    end
    return luaNumber(numbersOf(value, any == "vector" and 2 or 4)[i])
  end
  ---@type onlr.BlockBuild
  return {
    inputs = inputs, any = any, decided = k.any ~= "any" and k.any or nil, graph = graphKind, id = block.id, values = values, property = property, part = part, fed = isFed,
    call = t.call, form = t.form, arguments = t.arguments,
    leads = leads, isName = wires.isName,
    output = function(name)
      return names(block, t, name)
    end,
    field = function(code, name)
      if wires.isName(name) then
        return code .. "." .. name
      end
      return ("%s[%q]"):format(code, tostring(name))
    end,
  }
end

-- The lines of a block's values: one for each of its outputs that a wire reads, a local of Lua or of GLSL; every output of
-- a block whose outputs no wire reads.
local function valueCode(g, byId, types, kinds, graphKind, block, names, read)
  local t = wires.typeOf(types, block)
  local k = kinds[block.id]
  local built = assert(t.build, "a type of block has no build")(context(g, byId, types, kinds, graphKind, block, names))
  local any = false
  for _, pin in ipairs(t.outputs) do
    any = any or read[block.id .. "." .. pin.name] == true
  end
  local out = {}
  for _, pin in ipairs(t.outputs) do
    local kind = pinKind(kinds, block.id, k.outputs[pin.name])
    if graphKind == "shader" and INLINE[kind] then
      -- given to each block that reads it, as its code (context)
    elseif not any or read[block.id .. "." .. pin.name] then
      local code = type(built) == "table" and built[pin.name] or built
      local name = names(block, t, pin.name)
      if graphKind == "shader" then
        out[#out + 1] = ("%s %s = %s;"):format(GLSL[kind] or "float", name, code)
      else
        out[#out + 1] = ("local %s = %s"):format(name, code)
      end
    end
  end
  return out
end

-- Adds the lines of the given blocks' values to a list, in their order.
local function valueLines(g, byId, types, kinds, graphKind, blocks, out, names, read)
  for _, block in ipairs(blocks) do
    out.block = block.id
    for _, line in ipairs(valueCode(g, byId, types, kinds, graphKind, block, names, read)) do
      out.code[#out.code + 1] = line
      out.lines[#out.lines + 1] = block.id
    end
  end
end

-- A deep copy of a graph's value, as a block's values are, so an expanded graph shares nothing with its file.
local function deepCopy(value)
  if type(value) ~= "table" then
    return value
  end
  local copy = {}
  for k, v in pairs(value) do
    copy[k] = deepCopy(v)
  end
  return copy
end

-- How deep functions may use each other, past which a function uses itself, through others or not (DESIGN 6.8).
local DEPTH = 16

---A graph with each block that uses a function in place of the function's blocks, and the types that its blocks have (DESIGN
---6.8): each use gets its own copy, whose ids are the use's id, "_" and the block's own, c4k8wd_b3x9mz, so a problem in it
---names the use first. What fed the use's inputs feeds the blocks that read its Inputs, else the value typed in the use, else
---the input's default; the flow into the use runs the blocks after its Inputs, and the blocks that lead into its Outputs run
---what the use led on to; what read the use's outputs reads what feeds its Outputs. A graph without functions is itself; one
---that cannot be expanded gives its problem, and no types.
---@param g onlr.Graph
---@param graphKind "script"|"shader"
---@return onlr.Graph|onlr.GraphError expanded the graph, or the problem
---@return table<string, onlr.BlockType>? types the types of its blocks, nil with a problem
---@return table<string, {wires: table<string, string>, first: string?}>? uses by each use's id, the wire that each of its
---outputs became, and its first output's name
function graph.expand(g, graphKind)
  local base = wires.typesFor(load(), graphKind)
  if type(g) ~= "table" or type(g.blocks) ~= "table" then
    return { message = "a graph has a list of blocks" }, nil
  end
  if type(g.functions) ~= "table" or not g.functions[1] then
    return g, base, {}
  end
  local outer = wires.withFunctions(base, g, nil, graphKind)
  -- the graph's own blocks first, so a wire into a use that is not one of its function's pins is named on the use
  local problems = wires.check(g, outer, graphKind)
  if problems[1] then
    return problems[1], nil
  end
  local functions = {}
  for _, f in ipairs(g.functions) do
    functions[f.id] = f
  end
  local blocks = deepCopy(g.blocks)
  local uses = {}
  local function ofUse(block)
    local t = outer[block.type]
    return t and t.func and functions[t.func]
  end
  while true do
    local at
    for i, block in ipairs(blocks) do
      if ofUse(block) then
        at = i
        break
      end
    end
    if not at then
      break
    end
    local use = table.remove(blocks, at)
    local f = ofUse(use)
    local _, depth = use.id:gsub("_", "")
    if depth >= DEPTH then
      return { block = use.id:match("^[^_]+"), message = ("%s uses itself, through its blocks"):format(tostring(f.name)) }, nil
    end
    local prefix = use.id .. "_"
    local inner = deepCopy(type(f.blocks) == "table" and f.blocks or {})
    local own = {}
    for _, block in ipairs(inner) do
      own[block.id] = true
    end
    local entry, exit
    for _, block in ipairs(inner) do
      local t = base[block.type]
      if block.type == "function.in" then
        if entry then
          return { block = use.id:match("^[^_]+"), message = ("%s has two Inputs blocks"):format(tostring(f.name)) }, nil
        end
        entry = block
      elseif block.type == "function.out" then
        if exit then
          return { block = use.id:match("^[^_]+"), message = ("%s has two Outputs blocks"):format(tostring(f.name)) }, nil
        end
        exit = block
      elseif t and t.event then
        return { block = use.id:match("^[^_]+"), message = ("%s holds a %s block, and a function holds no events"):format(
          tostring(f.name), t.label) }, nil
      end
      block.id = prefix .. block.id
      for name, ref in pairs(block.inputs or {}) do
        local from, output = wires.parse(ref)
        if from and own[from] then
          block.inputs[name] = prefix .. from .. "." .. output
        end
      end
      for name, to in pairs(block.flow or {}) do
        block.flow[name] = own[to] and prefix .. to or nil
      end
    end
    local pins = outer[use.type]
    -- what a pin of the function is given: the wire into the use, else the use's value, else the input's default
    local function given(name)
      if use.inputs and use.inputs[name] ~= nil then
        return use.inputs[name], nil
      end
      if use.values and use.values[name] ~= nil then
        return nil, deepCopy(use.values[name])
      end
      for _, pin in ipairs(pins.inputs) do
        if pin.name == name then
          return nil, deepCopy(pin.default)
        end
      end
    end
    local entryId, exitId = entry and entry.id, exit and exit.id
    for _, block in ipairs(inner) do
      for name, ref in pairs(block.inputs or {}) do
        local from, output = wires.parse(ref)
        if from and from == entryId then
          local wire, value = given(output)
          block.inputs[name] = wire
          if wire == nil then
            block.values = block.values or {}
            block.values[name] = value
          end
        end
      end
    end
    local after = use.flow and use.flow.out
    local start = entry and entry.flow and entry.flow.out
    if start == nil or start == exitId then
      start = after
    end
    for _, block in ipairs(inner) do
      for name, to in pairs(block.flow or {}) do
        if to == exitId then
          block.flow[name] = after
        end
      end
    end
    -- the blocks around the use: the flow into it runs its first block, and what read its outputs reads what feeds its Outputs
    local function fed(name)
      if exit and exit.inputs and exit.inputs[name] ~= nil then
        return exit.inputs[name], nil
      end
      if exit and exit.values and exit.values[name] ~= nil then
        return nil, deepCopy(exit.values[name])
      end
      for _, pin in ipairs(pins.outputs) do
        if pin.name == name then
          return nil, wires.zero(pin.kind)
        end
      end
    end
    uses[use.id] = { wires = {}, first = pins.outputs[1] and pins.outputs[1].name }
    for _, pin in ipairs(pins.outputs) do
      uses[use.id].wires[pin.name] = (fed(pin.name))
    end
    for _, list in ipairs({ blocks, inner }) do
      for _, block in ipairs(list) do
        for name, to in pairs(block.flow or {}) do
          if to == use.id then
            block.flow[name] = start
          end
        end
        for name, ref in pairs(block.inputs or {}) do
          local from, output = wires.parse(ref)
          if from == use.id then
            local wire, value = fed(output)
            block.inputs[name] = wire
            if wire == nil then
              block.values = block.values or {}
              block.values[name] = value
            end
          end
        end
      end
    end
    for _, block in ipairs(inner) do
      if block ~= entry and block ~= exit then
        if block.inputs and next(block.inputs) == nil then
          block.inputs = nil
        end
        blocks[#blocks + 1] = block
      end
    end
  end
  table.sort(blocks, function(a, b)
    return a.id < b.id
  end)
  local flat = {}
  for k, v in pairs(g) do
    flat[k] = v
  end
  flat.blocks, flat.functions = blocks, nil
  return flat, base, uses
end

---Builds a graph's code (DESIGN 6.8): for an ira-script, Lua whose lines read the component as self; for an ira-shader, the
---lines of GLSL's effect function. Only the blocks that give values are built, every one of them: an ira-script's whole
---component type is graph.lua's. A block that gives values is a line of its own, `local add = speed + 2`, after
---the lines of the blocks that feed it; an input that no wire feeds takes its block's value, else its type's default. A graph
---that cannot be built gives nil and its first problem (wires.check), which names its block.
---@param g onlr.Graph
---@param graphKind "script"|"shader"
---@return string? code the code's text, its lines parted by "\n"
---@return string[]|onlr.GraphError lines for each line, the id of the block that it came from; or the problem
function graph.build(g, graphKind)
  local flat, types = graph.expand(g, graphKind)
  if not types then
    return nil, flat
  end
  ---@cast flat onlr.Graph
  g = flat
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
  local reserved = {}
  for _, block in ipairs(g.blocks) do
    for _, argument in ipairs(wires.typeOf(types, block).arguments or {}) do
      reserved[argument] = true
    end
  end
  for _, p in ipairs(graphKind == "shader" and type(g.properties) == "table" and g.properties or {}) do
    reserved[tostring(p.name)] = true
  end
  local ok, err = pcall(valueLines, g, byId, types, kinds, graphKind, ordered(g, byId, types), out, namer(graphKind, reserved),
    readOf(g))
  if not ok then
    return nil, { block = out.block, message = tostring(err) }
  end
  return table.concat(out.code, "\n"), out.lines
end

-- The blocks of a graph by their ids.
local function indexOf(g)
  local byId = {}
  for _, block in ipairs(g.blocks) do
    if type(block.id) == "string" then
      byId[block.id] = block
    end
  end
  return byId
end

-- An ira-script (DESIGN 6.8): a component type's Lua, as a script's file is (DESIGN 6.1).

-- A plain value as Lua writes it: a number, a text, a toggle, or a table with its keys in order, a list's first.
local function luaValue(value)
  local kind = type(value)
  if kind == "number" then
    return luaNumber(value)
  elseif kind == "string" then
    return wires.quoted(value)
  elseif kind == "boolean" or kind == "nil" then
    return tostring(value)
  elseif kind ~= "table" then
    error(("a property's value cannot be a %s"):format(kind), 0)
  end
  local parts, count = {}, #value
  for i = 1, count do
    parts[#parts + 1] = luaValue(value[i])
  end
  local keys = {}
  for k in pairs(value) do
    if not (type(k) == "number" and k >= 1 and k <= count and k == math.floor(k)) then
      keys[#keys + 1] = k
    end
  end
  table.sort(keys, function(a, b)
    return tostring(a) < tostring(b)
  end)
  for _, k in ipairs(keys) do
    local key = wires.isName(k) and k or "[" .. luaValue(k) .. "]"
    parts[#parts + 1] = key .. " = " .. luaValue(value[k])
  end
  if not parts[1] then
    return "{}"
  end
  return "{ " .. table.concat(parts, ", ") .. " }"
end

-- The kinds of property that take a default first, with the one that a property left without one has (DESIGN 6.2).
local DEFAULTS = { bool = false, integer = 0, number = 0, string = "" }
-- The kinds that take their options only.
local OPTIONS_ONLY = { image = true, sound = true, font = true, shader = true, file = true, nodeFile = true, node = true }

-- The declaration of a graph's property, as a script declares it: onlr.property.number(3, { min = 0 }) (DESIGN 6.2).
local declaration
function declaration(p)
  local kind, default = p.kind, p.default
  local options = type(p.options) == "table" and next(p.options) ~= nil and luaValue(p.options) or nil
  local args = {}
  if DEFAULTS[kind] ~= nil then
    if default == nil then
      default = DEFAULTS[kind]
    end
    args[1] = luaValue(default)
  elseif kind == "choice" then
    local choices = type(p.options) == "table" and p.options.choices or {}
    args[1] = luaValue(default == nil and choices[1] or default)
  elseif kind == "color" then
    args[1] = luaValue(default == nil and { 1, 1, 1, 1 } or default)
  elseif kind == "vector" then
    local v = type(default) == "table" and default or {}
    args[1], args[2] = luaNumber(tonumber(v.x or v[1]) or 0), luaNumber(tonumber(v.y or v[2]) or 0)
  elseif kind == "curve" then
    args[1] = curve.lua(default)
  elseif kind == "list" then
    -- a list's rows are of one kind, its item, and the inspector fills them, so it has no default (DESIGN 6.2)
    args[1] = declaration({ name = p.name, kind = p.item or "number" })
  elseif not OPTIONS_ONLY[kind] then
    error(("the property %s is a %s, which an ira-script cannot have"):format(tostring(p.name), tostring(kind)), 0)
  end
  if options then
    args[#args + 1] = options
  end
  return ("onlr.property.%s(%s)"):format(kind, table.concat(args, ", "))
end

local function indent(depth)
  return ("  "):rep(depth)
end

-- The Lua of an ira-script's component type, its lines added by add(line, block) with the block of each.
local function scriptOf(g, types, name, add)
  local byId = indexOf(g)
  local kinds = wires.kinds(g, types, "script")
  local read = readOf(g)
  local names -- the namer of the function being built: its locals are named apart from each other (DESIGN 6.8)
  local short = name and tostring(name):match("([^%.]+)$") or "script"
  local T = wires.isName(short) and short:sub(1, 1):upper() .. short:sub(2) or "Script"
  if T == "onlr" or T == "Onlr" then
    T = "Script"
  end
  local current -- the block being built, which an error names
  local ok, err = pcall(function()
    add('local onlr = require("onlr")')
    add("")
    if name then
      add(("---@class %s : onlr.Component"):format(name))
    end
    add(("local %s = {}"):format(T))
    local head = false
    if type(g.description) == "string" and g.description ~= "" then
      add("")
      add(("%s.description = %s"):format(T, luaValue(g.description)))
      head = true
    end
    for _, p in ipairs(type(g.properties) == "table" and g.properties or {}) do
      if not head then
        add("")
        head = true
      end
      if type(p.name) ~= "string" or p.name == "" then
        error("a property has no name", 0)
      end
      local field = wires.isName(p.name) and T .. "." .. p.name or ("%s[%q]"):format(T, p.name)
      add(("%s = %s"):format(field, declaration(p)))
    end
    if type(g.needs) == "table" and g.needs[1] then
      local needs = {}
      for i, need in ipairs(g.needs) do
        needs[i] = ("%q"):format(tostring(need))
      end
      if not head then
        add("")
      end
      add(("%s.needs = { %s }"):format(T, table.concat(needs, ", ")))
    end
    -- the lines that a block's type holds once at the script's top, before its functions, as a Curve block's own curve (DESIGN 6.8)
    -- and the functions that a type's builds call, as Smoothstep's onlr_smoothstep, each once
    local heads, held = {}, {}
    for _, block in ipairs(type(g.blocks) == "table" and g.blocks or {}) do
      local t = wires.typeOf(types, block)
      for _, line in ipairs(t and t.heads and t.heads(block) or {}) do
        if not held[line] then
          held[line] = true
          for part in (line .. "\n"):gmatch("([^\n]*)\n") do
            heads[#heads + 1] = { part, block.id }
          end
        end
      end
    end
    if heads[1] then
      add("")
      for _, head in ipairs(heads) do
        add(head[1], head[2])
      end
    end

    -- the blocks that a flow leads on to: its values first, then its own lines, with the flows of its outputs in their
    -- places; tail says whether code follows in the same scope, so a block whose values would stay there to its end keeps
    -- them in a do block of their own, and a long flow holds no more locals than Lua allows
    -- how names the function of the block's type that gives its lines: its build, or its tick in the type's update
    local function emit(id, depth, tail, how)
      local block = byId[id]
      local t = wires.typeOf(types, block)
      local values = ordered(g, byId, types, { block })
      current = id
      local built = t[how or "build"](context(g, byId, types, kinds, "script", block, names))
      local last = 0
      for i, item in ipairs(built) do
        if type(item) == "string" then
          last = i
        end
      end
      local function leads(item)
        local to = block.flow and block.flow[item.flow]
        return to and byId[to] and to or nil
      end
      local function follows(i)
        for j = i + 1, #built do
          local item = built[j]
          if type(item) == "string" or ((item.depth or 0) == 0 and leads(item)) then
            return true
          end
        end
        return tail
      end
      local wrap = values[1] ~= nil and follows(last)
      local inner = wrap and depth + 1 or depth
      -- the locals that a flow block gives the blocks after it, as a call's outputs, declared before the values that it takes
      if built.declares and built.declares[1] then
        add(indent(depth) .. "local " .. table.concat(built.declares, ", "), id)
      end
      if wrap then
        add(indent(depth) .. "do", id)
      end
      for _, v in ipairs(values) do
        current = v.id
        for _, line in ipairs(valueCode(g, byId, types, kinds, "script", v, names, read)) do
          add(indent(inner) .. line, v.id)
        end
      end
      for i, item in ipairs(built) do
        if i == last + 1 and wrap then
          add(indent(depth) .. "end", id)
        end
        local base = i <= last and inner or depth
        if type(item) == "string" then
          add(indent(base) .. item, id)
        else
          local to = leads(item)
          if to then
            emit(to, base + (item.depth or 0), (item.depth or 0) == 0 and follows(i))
          end
        end
        current = id
      end
      if wrap and last == #built then
        add(indent(depth) .. "end", id)
      end
    end

    -- each event that leads on to a block is a function of the type, in the order of the list of blocks, a message's by
    -- its name; an Every is none, but a tick of the type's update, as a Delay that a flow leads into and that leads on
    local events, ticks, led, update = {}, {}, {}, nil
    for _, block in ipairs(g.blocks) do
      for _, to in pairs(block.flow or {}) do
        led[to] = true
      end
    end
    for _, block in ipairs(g.blocks) do
      local t = wires.typeOf(types, block)
      local leads = false
      for _, to in pairs(block.flow or {}) do
        leads = leads or byId[to] ~= nil
      end
      if t.tick and leads and (not t.flowIn or led[block.id]) then
        ticks[#ticks + 1] = block
      elseif t.event and block.flow and byId[block.flow.out] then
        events[#events + 1] = block
        update = update or (t.event == "update" and block or nil)
      end
    end
    for _, event in ipairs(events) do
      if ticks[1] and wires.typeOf(types, event).event == "message" and event.values.name == "update" then
        current = event.id
        error("a Message named update is the type's update, which its Delay and Every count their seconds in", 0)
      end
    end
    if ticks[1] and not update then
      update = { id = nil, type = "event.update" }
      events[#events + 1] = update
    end
    table.sort(ticks, function(a, b)
      local ta, tb = wires.typeOf(types, a), wires.typeOf(types, b)
      if ta.order ~= tb.order then
        return ta.order < tb.order
      end
      return a.id < b.id
    end)
    table.sort(events, function(a, b)
      local ta, tb = wires.typeOf(types, a), wires.typeOf(types, b)
      if ta.order ~= tb.order then
        return ta.order < tb.order
      end
      return tostring(a.values and a.values.name) < tostring(b.values and b.values.name)
    end)
    local named = {}
    for _, p in ipairs(type(g.properties) == "table" and g.properties or {}) do
      named[p.name] = true
    end
    for _, event in ipairs(events) do
      current = event.id
      local t = wires.typeOf(types, event)
      local fn = t.event == "message" and event.values.name or t.event
      if named[fn] then
        error(("the property %s has the name of the function that the block is"):format(fn), 0)
      end
      local reserved = { [T] = true }
      for _, argument in ipairs(t.arguments or {}) do
        reserved[argument] = true
      end
      names = namer("script", reserved)
      add("")
      add(("function %s:%s(%s)"):format(T, fn, table.concat(t.arguments or {}, ", ")), event.id)
      if event == update then
        -- the ticks first, each in the order of the list of blocks, so a Delay or an Every counts each frame's dt
        local leads = event.flow and byId[event.flow.out]
        for i, tick in ipairs(ticks) do
          emit(tick.id, 1, leads or i < #ticks, "tick")
          current = event.id
        end
        if leads then
          emit(event.flow.out, 1, false)
        end
      else
        emit(event.flow.out, 1, false)
      end
      add("end", event.id)
    end
    add("")
    add("return " .. T)
  end)
  if not ok then
    return { block = current, message = tostring(err) }
  end
end

---Builds an ira-script's whole Lua (DESIGN 6.8): a component type, as a script's file is (DESIGN 6.1), which the engine loads
---(graph.loadScript) and Copy as Lua script writes. Its properties are the type's, declared with onlr.property, and its needs;
---each event that leads on to a block is the type's function of its name, whose arguments are the event's outputs, and whose
---lines are the blocks of its flow, in the order that they run: before each flow block, the lines of the values that it needs,
---each time, so a Get after a Set reads the new value. The code reads the component as self. A graph that cannot be built
---gives nil and the problem, which names its block.
---@param g onlr.Graph
---@param name string? the type's name, such as "door" or "enemies.bat", which names its table and its annotation
---@return string? source
---@return table<integer, string>|onlr.GraphError lines for each line of the source, its block's id, nil for the type's own lines; or the problem
function graph.lua(g, name)
  local flat, types = graph.expand(g, "script")
  if not types then
    return nil, flat
  end
  ---@cast flat onlr.Graph
  g = flat
  local problems = wires.check(g, types, "script")
  if problems[1] then
    return nil, problems[1]
  end
  local text, lines = {}, {}
  local problem = scriptOf(g, types, name, function(line, block)
    text[#text + 1] = line
    lines[#text] = block
  end)
  if problem then
    return nil, problem
  end
  return table.concat(text, "\n") .. "\n", lines
end

-- The lines' blocks of each ira-script that the engine loaded, by its path.
---@type table<string, table<integer, string>>
local scripts = {}

---Loads an ira-script as a component type (DESIGN 6.1, 6.8): builds its Lua once, with Lua's load, named after the graph's
---file, so an error in it names the file and the line, whose block graph.blockAt gives. A graph that cannot be built is an
---error that names its file and its block.
---@param path string such as "ira-scripts/door.lua"
---@param name string the type's name, such as "door"
---@return table type what the type's Lua returns, as a script's file does
function graph.loadScript(path, name)
  local g = graph.read(path)
  local source, lines = graph.lua(g, name)
  if not source then
    ---@cast lines onlr.GraphError
    error(graph.message(path, lines), 0)
  end
  ---@cast lines table<integer, string>
  local before = scripts[path]
  scripts[path] = lines
  local ok, t = false, nil
  local chunk, err = loadstring(source, "@" .. path)
  if chunk then
    ok, t = pcall(chunk)
  end
  if not ok then
    local text = graph.explain(tostring(chunk and t or err))
    -- one that ran already runs on as it was, so its lines name its blocks (DESIGN 12.6)
    scripts[path] = before or lines
    error(text, 0)
  end
  return t
end

---The block of a line of a loaded ira-script's Lua, or nil.
---@param path string the graph's file, as an error names it
---@param line integer
---@return string? id
function graph.blockAt(path, line)
  return scripts[path] and scripts[path][line]
end

---The graph's file and block that an error names (DESIGN 6.8, 12.2): the first place in its text, a message or a stack, that is
---a line of a loaded ira-script, "ira-scripts/door.lua:12:", which names its block; or a graph that cannot be built,
---"ira-scripts/door.lua: block c4k8wd: ...". Nil when it names none.
---@param text string
---@return string? path
---@return string? block
function graph.errorBlock(text)
  text = tostring(text)
  for path, line in text:gmatch("([%w_/]*ira%-[%w]+s/[^:\n]-%.lua):(%d+):") do
    local block = graph.blockAt(path, tonumber(line) --[[@as integer]])
    if block then
      return path, block
    end
  end
  local path, block = text:match("([%w_/]*ira%-[%w]+s/[^:\n]-%.lua): block ([%w_]+):")
  return path, block
end

---An error's message whose first place, a line of a loaded ira-script, names the graph's file and the block instead:
---"ira-scripts/door.lua:12: attempt to ..." is "ira-scripts/door.lua: block c4k8wd: attempt to ...". Another is as it is.
---@param message string
---@return string
function graph.explain(message)
  message = tostring(message)
  local path, line, rest = message:match("^([%w_/]*ira%-scripts/[^:\n]-%.lua):(%d+): (.*)$")
  local block = path and graph.blockAt(path, tonumber(line) --[[@as integer]])
  if block then
    return graph.message(path, { block = block, message = rest })
  end
  return message
end

-- GLSL's type of each kind of an ira-shader's properties (DESIGN 6.7, 6.8): a whole number is an int, which property.get makes
-- a float, as the pins' numbers are, and a gradient and a curve arrays of vec4s, which gradient.uniform and curve.uniform fill.
local EXTERNS = { bool = "bool", integer = "int", number = "number", vector = "vec2", vector3 = "vec3", color = "vec4", image = "Image",
  gradient = "vec4", curve = "vec4" }
local ARRAYS = { gradient = gradient.SIZE, curve = curve.SIZE }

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
  -- a curve's range comes after its word, which names the array (DESIGN 6.7): curve, -1 to 2, default 0 0 1 1
  if p.kind == "curve" then
    words[#words + 1] = "curve"
  end
  local min, max = tonumber(options.min), tonumber(options.max)
  if (p.kind == "number" or p.kind == "integer" or p.kind == "curve") and min and max then
    words[#words + 1] = noteNumber(min) .. " to " .. noteNumber(max)
  elseif (p.kind == "number" or p.kind == "integer") and (min or max) then
    words[#words + 1] = noteNumber(min or max) .. (min and " or more" or " or less")
  end
  if p.kind == "bool" then
    words[#words + 1] = "default " .. tostring(p.default == true)
  elseif p.kind == "gradient" then
    words[#words + 1] = gradient.note(p.default)
  elseif p.kind == "curve" then
    words[#words + 1] = (curve.note(p.default):gsub("^curve, ", ""))
  elseif p.kind == "image" then
    -- an image's default is a path of the project, which the engine loads (DESIGN 6.7)
    if type(p.default) == "string" and p.default ~= "" and not p.default:find("[,:\n]") then
      words[#words + 1] = "default " .. p.default
    end
  else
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
    local why = wires.propertyProblem(name, "shader", p.kind)
    if why then
      problem = problem or { message = ("%s: rename the property"):format(why) }
    elseif not glslType then
      problem = problem or { message = ("the property %s is a %s, which an ira-shader cannot have"):format(name, tostring(p.kind)) }
    else
      local note = noteOf(p)
      local array = ARRAYS[p.kind] and ("[%d]"):format(ARRAYS[p.kind]) or ""
      out[#out + 1] = ("extern %s %s%s;%s"):format(glslType, name, array, note ~= "" and " // " .. note or "")
    end
  end
  return out, problem
end

-- A value of a kind as a colour (similar to Unity's Shader Graph) (DESIGN 13.9): a number grey, a vector's x red and y
-- green, a vector of three as red, green and blue, a colour itself, an image drawn across, and a gradient from left to right, and a
-- curve's y from left to right, as grey.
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
  elseif kind == "image" then
    return ("Texel(%s, uv)"):format(code)
  elseif kind == "gradient" then
    return ("onlr_ramp(%s, uv.x)"):format(code)
  elseif kind == "curve" then
    return ("vec4(vec3(onlr_curve(%s, uv.x)), 1.0)"):format(code)
  end
  error(("a value of the kind %s has no picture"):format(tostring(kind)), 0)
end

-- A whole pixel shader of LÖVE's that returns a block's value (DESIGN 6.8): the result block's input, or a block's output as a
-- colour. Only the blocks that it needs are built; every property is an extern, and a type's declaration, as time's, is
-- declared once when a block that it needs has it.
local function shaderOf(g, types, root, output)
  local head, problem = externs(g)
  if problem then
    return nil, problem
  end
  if not output and type(g.description) == "string" and g.description ~= "" then
    local oneLine = g.description:gsub("%s+", " "):match("^%s*(.-)%s*$")
    if oneLine ~= "" then
      table.insert(head, 1, "// " .. oneLine)
    end
  end
  local byId = indexOf(g)
  local kinds = wires.kinds(g, types, "shader")
  local blocks, needed = ordered(g, byId, types, { root })
  local out = { code = {}, lines = {} }
  local read = readOf(g)
  if output then
    read[root.id .. "." .. output] = true
  end
  local reserved = {}
  for _, p in ipairs(type(g.properties) == "table" and g.properties or {}) do
    reserved[tostring(p.name)] = true
  end
  -- the functions of shared/ that the blocks call (DESIGN 6.8)
  for _, block in ipairs(g.blocks) do
    local t = wires.typeOf(types, block)
    local fn = t and t.call and tostring(t.call.code or ""):match("([%a_][%w_]*)$")
    if fn then
      reserved[fn] = true
    end
  end
  local names = namer("shader", reserved)
  local ok, err = pcall(function()
    valueLines(g, byId, types, kinds, "shader", blocks, out, names, read)
    out.block = root.id
    local t = wires.typeOf(types, root)
    local result
    if output then
      local kind = pinKind(kinds, root.id, kinds[root.id].outputs[output])
      local code = names(root, t, output)
      if INLINE[kind] then
        local built = t.build(context(g, byId, types, kinds, "shader", root, names))
        code = type(built) == "table" and built[output] or built
      end
      result = asColor(code, kind)
    else
      result = t.build(context(g, byId, types, kinds, "shader", root, names))
    end
    out.code[#out.code + 1] = "return " .. result .. ";"
    local shown = output and pinKind(kinds, root.id, kinds[root.id].outputs[output])
    if shown == "gradient" then
      out.ramp = true
    elseif shown == "curve" then
      out.curve = true
    end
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
  -- each declaration that a needed block's type gives, once: time's extern, or the functions that a pattern calls
  local declared = {}
  local function declare(declares, block)
    if type(declares) == "function" then
      declares = declares(block)
    end
    for _, line in ipairs(type(declares) == "table" and declares or { declares }) do
      if not declared[line] then
        declared[line] = true
        for part in (line .. "\n"):gmatch("([^\n]*)\n") do
          add(part, block and block.id)
        end
      end
    end
  end
  for _, block in ipairs(g.blocks) do
    if needed[block.id] then
      declare(wires.typeOf(types, block).declares, block)
    end
  end
  if out.ramp then
    declare(graph.RAMP)
  end
  if out.curve then
    declare(graph.CURVE)
  end
  -- the GLSL files of shared/ whose functions the blocks call, each once, before effect (DESIGN 6.8)
  for _, block in ipairs(g.blocks) do
    local file = needed[block.id] and wires.typeOf(types, block).include
    if file and not declared[file] then
      declared[file] = true
      local code = love and love.filesystem and love.filesystem.read(file)
      if not code then
        return nil, { block = block.id, message = ("%s is not there, whose function the block calls"):format(file) }
      end
      for line in (code:gsub("\r", "") .. "\n"):gmatch("([^\n]*)\n") do
        add(line, block.id)
      end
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
  local flat, types = graph.expand(g, "shader")
  if not types then
    return nil, flat
  end
  ---@cast flat onlr.Graph
  g = flat
  local problems = wires.check(g, types, "shader")
  if problems[1] then
    return nil, problems[1]
  end
  for _, block in ipairs(g.blocks) do
    if wires.typeOf(types, block).result then
      return shaderOf(g, types, block, nil)
    end
  end
  return nil, { message = "an ira-shader needs an Output block, whose color it gives" }
end

---Builds a shader that gives one block's value as its colour (DESIGN 6.8, 13.9): a number grey, a vector's x red and y green, a
---vector of three as red, green and blue, and a colour itself (similar to Unity's Shader Graph). It holds only the blocks
---that this one needs, and fails only on their problems. A block without outputs, the Output block, gives the whole shader.
---@param g onlr.Graph
---@param id string the block's id
---@param output string? the output's name: its first when nil
---@return string? source
---@return table<integer, string>|onlr.GraphError lines each line's block, as graph.glsl's; or the problem
function graph.blockGlsl(g, id, output)
  local flat, types, uses = graph.expand(g, "shader")
  if not types then
    return nil, flat
  end
  ---@cast flat onlr.Graph
  g = flat
  ---@cast uses table<string, {wires: table<string, string>, first: string?}>
  local byId = indexOf(g)
  -- a block that uses a function shows what feeds the output of its Outputs block, through the functions that it uses
  local asked = id
  while uses[id] and not byId[id] do
    local wire = uses[id].wires[output or uses[id].first or ""]
    local from, out = wires.parse(wire)
    if not from then
      return nil, { block = asked, message = "the function gives a value typed in its Outputs block" }
    end
    id, output = from, out
  end
  local block = byId[id]
  if not block then
    return nil, { message = "no block " .. tostring(id) }
  end
  local t = wires.typeOf(types, block)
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
