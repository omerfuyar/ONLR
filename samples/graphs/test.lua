-- Checks graphs (DESIGN 6.8): the types of blocks, the kinds of a graph's pins and the wires that can join them (wires.lua),
-- and the code that graph.build gives, line by line, with the block of each line. An ira-script's code runs with the
-- component as self, and an ira-shader's compiles in LÖVE, also as GLSL ES, which a phone runs. A graph that cannot be built
-- names its block.
local check = require("check")
local graph = require("onlr.library.graph")
local wires = require("onlr.library.wires")

-- A copy of a graph, to change without changing the one read.
local function copy(value)
  if type(value) ~= "table" then
    return value
  end
  local out = {}
  for k, v in pairs(value) do
    out[k] = copy(v)
  end
  return out
end

local function blockOf(g, id)
  for _, block in ipairs(g.blocks) do
    if block.id == id then
      return block
    end
  end
end

check.run(function()
  -- the types, as data that the link sends: no build, a full name, a family and an order
  local types = graph.types()
  local add = types["math.add"]
  check.equal(add and add.family, "math", "math.add is a type of the math family")
  check.equal(add.build, nil, "the types are data, without their builds")
  check.equal(add.inputs[1], { name = "a", kind = "any", default = 0 }, "an input has its name, kind and default")
  check.equal(types["math.random"].graphs, { "script" }, "random is an ira-script's only")
  check.ok(types["property.get"].property, "property.get names a property")
  check.ok(types["property.get"].order < add.order, "the property family comes before math in the list")

  local sum, kind = graph.read("ira-scripts/sum.lua")
  check.equal(kind, "script", "a graph in ira-scripts/ is an ira-script")

  -- the kinds: an any block takes the kind of the wire into it, a number from one property and a vector from another
  local kinds = wires.kinds(sum, types, "script")
  check.equal(kinds.add001.any, "number", "an add fed a number adds numbers")
  check.equal(kinds.add001.outputs.result, "number", "and gives a number")
  check.equal(kinds.addv06.any, "vector", "an add fed a vector adds vectors")
  check.equal(kinds.addv06.inputs.b, "vector", "so its other input is a vector")
  check.equal(kinds.mul002.any, "number", "an any block fed by an any block takes its kind")
  check.equal(kinds.eq0004.outputs.result, "bool", "equal gives a toggle")
  check.equal(kinds.offs05.outputs.value, "vector", "property.get has its property's kind")
  check.equal(kinds.free07.any, "any", "a block that no wire joins is any")
  check.equal(wires.allowed(sum, types, "script", "free07", kinds), { "integer", "number", "vector", "color" },
    "and may take what add accepts in an ira-script")
  check.equal(wires.allowed(sum, types, "shader", "free07"), { "number", "vector", "vector3", "color" },
    "and in an ira-shader")
  check.equal(wires.allowed(sum, types, "script", "add001", kinds), { "number" }, "a decided block takes its kind only")

  -- the joins
  check.ok(wires.canJoin(sum, types, "script", "offs05", "value", "free07", "a"), "a vector joins an any add")
  check.ok(wires.canJoin(sum, types, "script", "sp33d0", "value", "addv06", "b") == false,
    "a number does not join an add of vectors in an ira-script")
  local ok, why = wires.canJoin(sum, types, "script", "eq0004", "result", "free07", "a")
  check.ok(not ok and tostring(why):find("bool", 1, true), "a toggle does not join an add, which takes no bool: " .. tostring(why))
  -- a toggle that no block of the sum feeds, so its wire makes no loop
  local toggled = copy(sum)
  toggled.blocks[#toggled.blocks + 1] = { id = "n0t009", type = "math.not", x = 0, y = 0 }
  ok, why = wires.canJoin(toggled, types, "script", "n0t009", "result", "add001", "b")
  check.ok(not ok and tostring(why):find("bool", 1, true), "nor an add of numbers: " .. tostring(why))
  ok, why = wires.canJoin(sum, types, "script", "mul002", "result", "add001", "b")
  check.ok(not ok and tostring(why):find("loop", 1, true), "a wire that makes a loop is refused: " .. tostring(why))
  ok, why = wires.canJoin(sum, types, "script", "add001", "result", "add001", "b")
  check.ok(not ok, "a block does not feed itself: " .. tostring(why))
  ok, why = wires.canJoin(sum, types, "script", "offs05", "value", "add001", "b")
  check.ok(not ok, "a vector does not join an add that a number decided: " .. tostring(why))
  -- free07 decided by a vector would no longer take what it feeds: a number's input of less
  local feeding = copy(sum)
  feeding.blocks[#feeding.blocks + 1] = { id = "less08", type = "math.less", x = 0, y = 0, inputs = { a = "free07.result" } }
  check.equal(wires.kinds(feeding, types, "script").free07.any, "number", "an any block that no input decides takes what it feeds")
  ok, why = wires.canJoin(feeding, types, "script", "offs05", "value", "free07", "a")
  check.ok(not ok and tostring(why):find("Less", 1, true), "a wire that would leave another unjoinable is refused: " .. tostring(why))
  check.ok(wires.canJoin(sum, types, "script", "mul002", "result", "clp003", "value"), "a wire that replaces one joins")
  check.ok(wires.meet("integer", "number", "script"), "an integer joins a number")
  check.ok(not wires.meet("number", "integer", "script"), "not a number an integer")
  check.ok(wires.meet("number", "color", "shader"), "in an ira-shader a number meets a colour")
  check.ok(wires.meet("vector3", "vector", "shader"), "and a vector of three a vector of two")
  check.ok(not wires.meet("number", "vector", "script"), "but not in an ira-script")
  check.ok(not wires.canJoin(sum, types, "script", "add001", "result", "mul002", nil), "a value pin is no flow")
  check.equal(wires.check(sum, types, "script"), {}, "the sample's graph has no problem")

  -- the built code: a line for each block, after the blocks that feed it
  local code, lines = graph.build(sum, kind)
  check.ok(code, "the graph builds: " .. tostring(type(lines) == "table" and lines.message))
  local expected = {
    "local get_sp33d0 = self.speed",
    "local add_add001 = get_sp33d0 + 2",
    "local get_offs05 = self.offset",
    "local add_addv06 = { x = get_offs05.x + 3, y = get_offs05.y + 4 }",
    "local multiply_mul002 = add_add001 * 4",
    "local clamp_clp003 = math.min(math.max(multiply_mul002, 0), 10)",
    "local equal_eq0004 = clamp_clp003 == 10",
    "local add_free07 = 0 + 0",
  }
  local i = 0
  for line in (code .. "\n"):gmatch("(.-)\n") do
    i = i + 1
    check.equal(line, expected[i], "line " .. i .. " of the built Lua")
  end
  check.equal(i, #expected, "a line for each block")
  check.equal(lines, { "sp33d0", "add001", "offs05", "addv06", "mul002", "clp003", "eq0004", "free07" }, "each line's block")
  check.equal(graph.blockOf(lines, 6), "clp003", "blockOf names a line's block")
  check.equal(graph.blockOf(lines, 99), nil, "and nothing past the end")

  -- the code runs with the component as self, and gives its values
  local function run(self)
    local chunk = assert(loadstring(code .. "\nreturn clamp_clp003, equal_eq0004, add_addv06", "=graph"))
    setfenv(chunk, setmetatable({ self = self }, { __index = _G }))
    return chunk()
  end
  local clamped, equal, moved = run({ speed = 3, offset = { x = 1, y = 2 } })
  check.equal(clamped, 10, "(3 + 2) * 4, clamped to 10")
  check.equal(equal, true, "equals 10")
  check.equal(moved, { x = 4, y = 6 }, "an add of vectors makes a new vector")
  clamped, equal = run({ speed = -1, offset = { x = 0, y = 0 } })
  check.equal(clamped, 4, "(-1 + 2) * 4")
  check.equal(equal, false, "is not 10")
  -- an error in the running code names its line, whose block blockOf gives
  local failed, err = pcall(run, { offset = { x = 0, y = 0 } })
  local line = not failed and tonumber(tostring(err):match("^graph:(%d+):"))
  check.equal(line and graph.blockOf(lines, line), "add001", "an error's line names its block: " .. tostring(err))

  -- an unwired input takes its block's value, else its type's default, as a literal of its kind
  local changed = copy(sum)
  blockOf(changed, "free07").values = { a = 1.5 }
  blockOf(changed, "free07").inputs = { b = "offs05.value" }
  local built = graph.build(changed, "script")
  check.ok(built and built:find("local add_free07 = { x = 1.5 + get_offs05.x, y = 1.5 + get_offs05.y }", 1, true),
    "a number in a vector's field is each of its numbers: " .. tostring(built))

  -- a graph that cannot be built names its block
  local broken = copy(toggled)
  blockOf(broken, "add001").inputs.b = "n0t009.result"
  local nothing, problem = graph.build(broken, "script")
  check.equal(nothing, nil, "a graph whose wire cannot join does not build")
  check.equal(problem and problem.block, "add001", "its error names the block of the wire: " .. tostring(problem and problem.message))
  broken = copy(sum)
  blockOf(broken, "free07").type = "math.nothing"
  nothing, problem = graph.build(broken, "script")
  check.equal(problem and problem.block, "free07", "a type that is not known names its block")
  broken = copy(sum)
  blockOf(broken, "add001").inputs.b = "mul002.result"
  nothing, problem = graph.build(broken, "script")
  check.ok(problem and problem.message:find("loop", 1, true), "a loop of wires does not build")
  broken = copy(sum)
  blockOf(broken, "sp33d0").values.name = "gone"
  nothing, problem = graph.build(broken, "script")
  check.equal(problem and problem.block, "sp33d0", "a property that the graph lacks names its block")
  nothing, problem = graph.build(sum, "shader")
  check.equal(problem and problem.block, "eq0004", "a block that an ira-shader does not offer names its block")

  -- an ira-shader: a colour times a number, which a shader's sizes meet, clamped; its code compiles, also as GLSL ES
  local glow, shaderKind = graph.read("ira-shaders/glow.lua")
  check.equal(shaderKind, "shader", "a graph in ira-shaders/ is an ira-shader")
  local shaderKinds = wires.kinds(glow, types, "shader")
  check.equal(shaderKinds.mu1t00.any, "color", "a colour and a number make a colour")
  local glsl, glslLines = graph.build(glow, shaderKind)
  check.equal(glsl, table.concat({
    "vec4 get_t1nt00 = tint;",
    "float get_str3n0 = strength;",
    "vec4 multiply_mu1t00 = get_t1nt00 * vec4(get_str3n0);",
    "vec4 clamp_cl4mp0 = clamp(multiply_mu1t00, vec4(0.0), vec4(1.0));",
  }, "\n"), "the built GLSL")
  check.equal(glslLines, { "t1nt00", "str3n0", "mu1t00", "cl4mp0" }, "each line's block")
  local text = "extern number strength;\nextern vec4 tint;\nvec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {\n"
    .. glsl .. "\nreturn clamp_cl4mp0;\n}\n"
  local compiled, message = pcall(love.graphics.newShader, text)
  check.ok(compiled, "the built GLSL compiles: " .. tostring(message))
  local phone, why2 = love.graphics.validateShader(true, text)
  check.ok(phone, "and as GLSL ES: " .. tostring(why2))
end)
