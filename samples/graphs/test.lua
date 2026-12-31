-- Checks graphs (DESIGN 6.8): the types of blocks, the kinds of a graph's pins and the wires that can join them (wires.lua),
-- and the code that graph.build gives, line by line, with the block of each line. An ira-script's code runs with the
-- component as self, and an ira-shader's compiles in LÖVE, also as GLSL ES, which a phone runs: its lines, its whole shader
-- (graph.glsl) and each block's picture (graph.blockGlsl). A graph that cannot be built names its block.
local check = require("check")
local onlr = require("onlr")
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
  check.ok(types["input.uv"].order < types["property.get"].order, "the input family comes before the property family")
  check.ok(types["output.color"].order > types["math.combine"].order, "and the output family last")
  check.ok(types["output.color"].result, "an ira-shader's output is its result")
  check.equal(types["input.time"].declares, "extern number time;", "time declares the engine's extern")
  check.equal(types["math.mix"].graphs, { "script", "shader" }, "GLSL's functions are in both kinds of graph, as is all of math but random")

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
  check.ok(wires.canJoin(sum, types, "script", "sp33d0", "value", "addv06", "b"),
    "a number joins an add of vectors in an ira-script, as in an ira-shader")
  local ok, why = wires.canJoin(sum, types, "script", "eq0004", "result", "free07", "a")
  check.ok(ok, "a toggle joins an add, as 1 or 0: " .. tostring(why))
  -- a toggle that no block of the sum feeds, so its wire makes no loop
  local toggled = copy(sum)
  toggled.blocks[#toggled.blocks + 1] = { id = "n0t009", type = "math.not", x = 0, y = 0 }
  ok, why = wires.canJoin(toggled, types, "script", "n0t009", "result", "add001", "b")
  check.ok(ok, "and an add of numbers: " .. tostring(why))
  -- a text that no block of the sum feeds
  local texted = copy(sum)
  texted.blocks[#texted.blocks + 1] = { id = "txt009", type = "text.replace", x = 0, y = 0 }
  ok, why = wires.canJoin(texted, types, "script", "txt009", "text", "add001", "b")
  check.ok(not ok and tostring(why):find("string", 1, true), "a text does not join an add, which takes no string: " .. tostring(why))
  ok, why = wires.canJoin(sum, types, "script", "mul002", "result", "add001", "b")
  check.ok(not ok and tostring(why):find("loop", 1, true), "a wire that makes a loop is refused: " .. tostring(why))
  ok, why = wires.canJoin(sum, types, "script", "add001", "result", "add001", "b")
  check.ok(not ok, "a block does not feed itself: " .. tostring(why))
  ok, why = wires.canJoin(sum, types, "script", "offs05", "value", "add001", "b")
  check.ok(ok, "a vector joins an add that a number decided, which adds vectors then, as in an ira-shader: " .. tostring(why))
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
  check.ok(wires.meet("number", "vector", "script"), "and in an ira-script a number goes into a vector")
  check.ok(not wires.meet("vector", "number", "script"), "but a vector does not go into a number there, as it would lose one")
  check.ok(wires.meet("bool", "number", "script"), "and a toggle goes into a number, as 1 or 0")
  check.ok(not wires.canJoin(sum, types, "script", "add001", "result", "mul002", nil), "a value pin is no flow")
  -- a Message's arguments may name their kinds, as a package's manifest lists its messages (DESIGN 6.8, 11.3)
  local contact = wires.typeOf(types, { id = "c0ntac", type = "event.message",
    values = { name = "contact", arguments = "other: node, nx: number, ny" } })
  check.equal({ contact.outputs[1].kind, contact.outputs[2].kind, contact.outputs[3].kind }, { "node", "number", "value" },
    "a Message's arguments have the kinds that they name, else none")
  local _, badKind = wires.arguments("other: thing")
  check.ok(tostring(badKind):find("thing is no kind", 1, true), "a kind that is none is the block's problem: " .. tostring(badKind))
  -- Get Node Field and Set Node Field: pos and scl are vectors, the others numbers
  check.equal(wires.typeOf(types, { id = "f1eld0", type = "node.get", values = { name = "pos" } }).outputs[1].kind, "vector",
    "Get Node Field's pos is a vector")
  check.equal(wires.typeOf(types, { id = "f1eld1", type = "node.set", values = { name = "sclY" } }).inputs[2],
    { name = "value", kind = "number", default = 1 }, "Set Node Field's sclY is a number, 1 at first")
  check.equal(wires.check(sum, types, "script"), {}, "the sample's graph has no problem")

  -- the built code: a line for each block, after the blocks that feed it, each local named after what it holds: a Get's
  -- property, else the block's label, with a number after a name already taken
  local code, lines = graph.build(sum, kind)
  check.ok(code, "the graph builds: " .. tostring(type(lines) == "table" and lines.message))
  local expected = {
    "local speed = self.speed",
    "local add = speed + 2",
    "local offset = self.offset",
    "local add2 = { x = offset.x + 3, y = offset.y + 4 }",
    "local multiply = add * 4",
    "local clamp = math.min(math.max(multiply, 0), 10)",
    "local equal = clamp == 10",
    "local add3 = 0 + 0",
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
    local chunk = assert(loadstring(code .. "\nreturn clamp, equal, add2", "=graph"))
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
  check.ok(built and built:find("local add3 = { x = 1.5 + offset.x, y = 1.5 + offset.y }", 1, true),
    "a number in a vector's field is each of its numbers: " .. tostring(built))

  -- a Value block's value is typed once and feeds as many wires as take it; its field takes no wire (DESIGN 6.8)
  local valued = { format = 1, blocks = {
    { id = "upd000", type = "event.update", x = 0, y = 0, flow = { out = "prt000" } },
    { id = "num000", type = "value.number", x = 0, y = 100, values = { value = 900 } },
    { id = "add000", type = "math.add", x = 200, y = 100, inputs = { a = "num000.number", b = "num000.number" } },
    { id = "prt000", type = "debug.print", x = 400, y = 0, inputs = { value = "add000.result" } },
  } }
  local valueCode, valueWhy = graph.build(valued, "script")
  check.ok(valueCode and select(2, valueCode:gsub("900", "")) == 1,
    "a Value's number is in the code once: " .. tostring(valueCode or (valueWhy and valueWhy.message)))
  check.ok(not wires.canJoin(valued, types, "script", "add000", "result", "num000", "value"), "a Value's field takes no wire")
  for _, name in ipairs({ "value.number", "value.toggle", "value.vector", "value.color" }) do
    check.ok(types[name] and table.concat(types[name].graphs, ","):find("shader", 1, true), name .. " is an ira-shader's too")
  end
  check.equal(types["value.text"].graphs, { "script" }, "a Value of text is an ira-script's only")
  local shaded = { format = 1, blocks = {
    { id = "col000", type = "value.color", x = 0, y = 0, values = { value = { 1, 0.5, 0, 1 } } },
    { id = "out000", type = "output.color", x = 200, y = 0, inputs = { color = "col000.color" } },
  } }
  local glsl, glslWhy = graph.build(shaded, "shader")
  check.ok(glsl and glsl:find("vec4(1.0, 0.5, 0.0, 1.0)", 1, true),
    "a Value's color is a vec4 in an ira-shader: " .. tostring(glsl or (glslWhy and glslWhy.message)))

  -- a method's call with no object wired is an error with its block, not Lua's nil:get (DESIGN 6.8)
  local unwired = { format = 1, blocks = {
    { id = "upd001", type = "event.update", x = 0, y = 0, flow = { out = "cal000" } },
    { id = "cal000", type = "call.function", x = 200, y = 0, values = { name = "move" }, call = { code = "get",
      label = "input:get", method = true, inputs = { { name = "input", kind = "baton.input" }, { name = "name", kind = "string" } },
      outputs = { { name = "x", kind = "number" } } } },
  } }
  local _, unwiredWhy = graph.lua(unwired, "unwired")
  check.equal(unwiredWhy and unwiredWhy.block, "cal000", "a method with no object names its block")
  check.ok(unwiredWhy and unwiredWhy.message:find("input:get needs its input: wire a Get Component of baton.input", 1, true),
    "and says what to wire: " .. tostring(unwiredWhy and unwiredWhy.message))

  -- what is likely wrong, though the graph builds, is a warning with its block (DESIGN 6.8)
  local idle = { format = 1, blocks = {
    { id = "upd002", type = "event.update", x = 0, y = 0 },
    { id = "prt002", type = "debug.print", x = 200, y = 0 },
  } }
  local said = {}
  for _, w in ipairs(wires.warnings(idle, types, "script")) do
    said[#said + 1] = w.block .. ": " .. w.message
  end
  check.equal(said, { "upd002: Nothing runs after it: wire its out to a block",
    "prt002: No event runs it: wire a flow into it from an event" }, "an idle event and a flow block that no event runs warn")
  check.ok(graph.lua(idle, "idle"), "and the graph still builds")
  check.equal(wires.warnings(valued, types, "script"), {}, "a graph whose flow is whole has no warnings")
  local pure = { format = 1, blocks = {
    { id = "rnd002", type = "call.function", x = 0, y = 0, call = { code = "love.math.random", label = "random", pure = true,
      inputs = {}, outputs = { { name = "number", kind = "number" } } } },
  } }
  check.equal(wires.warnings(pure, types, "script"), {}, "a pure call has no flow, so no event need run it")

  -- a function of the graph (DESIGN 6.8): each block that uses it gets its blocks, fed as the use is, its typed value or else
  -- the input's default; one with flow runs in the flow, in and out
  local functions = { format = 1, functions = {
    { id = "fn0000", name = "Double", inputs = { { name = "n", kind = "number", default = 4 } },
      outputs = { { name = "result", kind = "number" } }, blocks = {
        { id = "fin000", type = "function.in", x = 0, y = 0 },
        { id = "fmu000", type = "math.multiply", x = 200, y = 0, inputs = { a = "fin000.n" }, values = { b = 2 } },
        { id = "fou000", type = "function.out", x = 400, y = 0, inputs = { result = "fmu000.result" } },
      } },
    { id = "fn0001", name = "Say", flow = true, inputs = { { name = "v", kind = "number" } }, blocks = {
        { id = "fin001", type = "function.in", x = 0, y = 0, flow = { out = "fpr001" } },
        { id = "fpr001", type = "debug.print", x = 200, y = 0, inputs = { value = "fin001.v" }, flow = { out = "fou001" } },
        { id = "fou001", type = "function.out", x = 400, y = 0 },
      } },
  }, blocks = {
    { id = "upd003", type = "event.update", x = 0, y = 0, flow = { out = "say000" } },
    { id = "dbl000", type = "function.fn0000", x = 0, y = 100, values = { n = 21 } },
    { id = "dbl001", type = "function.fn0000", x = 0, y = 200 },
    { id = "add003", type = "math.add", x = 200, y = 100, inputs = { a = "dbl000.result", b = "dbl001.result" } },
    { id = "say000", type = "function.fn0001", x = 400, y = 0, inputs = { v = "add003.result" }, flow = { out = "say001" } },
    { id = "say001", type = "function.fn0001", x = 600, y = 0, values = { v = 1 } },
  } }
  local functionTypes = wires.withFunctions(types, functions, nil, "script")
  check.equal({ functionTypes["function.fn0000"].label, functionTypes["function.fn0000"].inputs[1].default,
    functionTypes["function.fn0001"].flowIn }, { "Double", 4, true }, "a function is a type of block, of its pins")
  check.equal(wires.check(functions, functionTypes, "script"), {}, "a graph that uses its functions is whole")
  local functionsLua, functionsWhy = graph.lua(functions, "functions")
  check.ok(functionsLua, "and builds: " .. tostring(type(functionsWhy) == "table" and functionsWhy.message))
  local printed = {}
  local oldPrint = print
  print = function(...)
    printed[#printed + 1] = table.concat({ tostring(...) }, " ")
  end
  local ran, runWhy = pcall(function()
    local T = assert(loadstring(assert(functionsLua), "=functions"))()
    T.update({ node = {} }, 0)
  end)
  print = oldPrint
  check.ok(ran, "its code runs: " .. tostring(runWhy))
  check.equal(printed, { "50", "1" }, "each use runs its own blocks: 21 doubled, and 4, the default, doubled; then the typed 1")
  local inside = functions.functions[2]
  local insideTypes = wires.withFunctions(types, functions, inside, "script")
  check.equal(wires.warnings({ format = 1, blocks = inside.blocks }, insideTypes, "script"), {},
    "inside a function, its Inputs runs its flow, as an event does")
  local looped = copy(functions)
  looped.functions[1].blocks[#looped.functions[1].blocks + 1] = { id = "fdb000", type = "function.fn0000", x = 0, y = 300 }
  local _, loopWhy = graph.lua(looped, "looped")
  check.ok(loopWhy and loopWhy.message:find("Double uses itself", 1, true), "a function that uses itself does not build: "
    .. tostring(loopWhy and loopWhy.message))
  local wrong = copy(functions)
  blockOf(wrong, "dbl000").inputs = { nothing = "add003.result" }
  local _, wrongWhy = graph.lua(wrong, "wrong")
  check.equal(wrongWhy and wrongWhy.block, "dbl000", "a wire into a pin that the function lacks names the use")
  local deep = copy(functions)
  deep.functions[1].blocks[2].inputs.b = "gone00.result"
  local _, deepWhy = graph.lua(deep, "deep")
  check.ok(deepWhy and deepWhy.block and deepWhy.block:match("^dbl00[01]_fmu000$"), "a problem inside names the use, then the block: "
    .. tostring(deepWhy and deepWhy.block))

  -- an ira-shader's function gives values only, and a block that uses it shows in its picture what its Outputs block takes
  local halved = { format = 1, functions = {
    { id = "fn0002", name = "Half", inputs = { { name = "c", kind = "color" } }, outputs = { { name = "half", kind = "color" } },
      blocks = {
        { id = "fin002", type = "function.in", x = 0, y = 0 },
        { id = "fmu002", type = "math.multiply", x = 200, y = 0, inputs = { a = "fin002.c" }, values = { b = 0.5 } },
        { id = "fou002", type = "function.out", x = 400, y = 0, inputs = { half = "fmu002.result" } },
      } },
  }, blocks = {
    { id = "tim002", type = "input.time", x = 0, y = 0 },
    { id = "hlf002", type = "function.fn0002", x = 200, y = 0, values = { c = { 1, 0.5, 0, 1 } } },
    { id = "out002", type = "output.color", x = 400, y = 0, inputs = { color = "hlf002.half" } },
  } }
  local halvedGlsl, halvedWhy = graph.glsl(halved)
  check.ok(halvedGlsl and halvedGlsl:find("0.5", 1, true), "an ira-shader's function builds: "
    .. tostring(halvedGlsl or type(halvedWhy) == "table" and halvedWhy.message))
  check.ok(graph.blockGlsl(halved, "hlf002"), "and a block that uses it has its picture")

  -- a graph that cannot be built names its block
  local broken = copy(texted)
  blockOf(broken, "add001").inputs.b = "txt009.text"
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
  broken = copy(sum)
  broken.blocks[#broken.blocks + 1] = { id = "rnd000", type = "math.random", x = 0, y = 0 }
  nothing, problem = graph.build(broken, "shader")
  check.equal(problem and problem.block, "rnd000", "a block that an ira-shader does not offer names its block")

  -- an ira-shader: a colour times a number, which a shader's sizes meet, clamped; its code compiles, also as GLSL ES
  local glow, shaderKind = graph.read("ira-shaders/glow.lua")
  check.equal(shaderKind, "shader", "a graph in ira-shaders/ is an ira-shader")
  local shaderKinds = wires.kinds(glow, types, "shader")
  check.equal(shaderKinds.mu1t00.any, "color", "a colour and a number make a colour")
  local glsl, glslLines = graph.build(glow, shaderKind)
  check.equal(glsl, table.concat({
    "vec4 tintValue = tint;",
    "float strengthValue = strength;",
    "vec4 multiply = tintValue * vec4(strengthValue);",
    "vec4 clampValue = clamp(multiply, vec4(0.0), vec4(1.0));",
  }, "\n"), "the built GLSL: a property's local, and one of GLSL's words, take Value")
  check.equal(glslLines, { "t1nt00", "str3n0", "mu1t00", "cl4mp0" }, "each line's block")
  local text = "extern number strength;\nextern vec4 tint;\nvec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {\n"
    .. glsl .. "\nreturn clampValue;\n}\n"
  local compiled, message = pcall(love.graphics.newShader, text)
  check.ok(compiled, "the built GLSL compiles: " .. tostring(message))
  local phone, why2 = love.graphics.validateShader(true, text)
  check.ok(phone, "and as GLSL ES: " .. tostring(why2))
  -- shaders compile, also as GLSL ES, which a phone runs
  local function compiles(source, what)
    local done, err = pcall(love.graphics.newShader, source)
    check.ok(done, what .. " compiles: " .. tostring(err) .. "\n" .. tostring(source))
    local es, esWhy = love.graphics.validateShader(true, source)
    check.ok(es, what .. " compiles as GLSL ES: " .. tostring(esWhy))
  end

  -- the whole shader: an extern for each property with its note, and effect, which returns the Output block's colour
  local glowing = copy(glow)
  glowing.blocks[#glowing.blocks + 1] = { id = "0utput", type = "output.color", x = 720, y = 0, inputs = { color = "cl4mp0.result" } }
  local source, sourceLines = graph.glsl(glowing)
  check.equal(source, table.concat({
    "extern number strength; // default 0.5",
    "extern vec4 tint; // color, default 1 0.5 0 1",
    "",
    "vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {",
    "  vec4 tintValue = tint;",
    "  float strengthValue = strength;",
    "  vec4 multiply = tintValue * vec4(strengthValue);",
    "  vec4 clampValue = clamp(multiply, vec4(0.0), vec4(1.0));",
    "  return clampValue;",
    "}",
    "",
  }, "\n"), "graph.glsl gives the whole shader")
  check.equal(sourceLines, { [5] = "t1nt00", [6] = "str3n0", [7] = "mu1t00", [8] = "cl4mp0", [9] = "0utput" },
    "each line's block, none for the wrapper's")
  compiles(source, "the whole shader")
  check.equal(graph.blockGlsl(glowing, "0utput"), source, "the Output block's picture is the whole shader")
  local nothing, problem = graph.glsl(glow)
  check.ok(nothing == nil and problem.message:find("Output", 1, true), "an ira-shader without an Output block does not build")
  local twice = copy(glowing)
  twice.blocks[#twice.blocks + 1] = { id = "0utpu2", type = "output.color", x = 720, y = 120 }
  nothing, problem = graph.glsl(twice)
  check.equal(problem and problem.block, "0utpu2", "a second Output block is an error that names it: " .. tostring(problem and problem.message))

  -- a block's picture: only what it needs, its value as a colour, as Shader Graph shows it
  local picture = graph.blockGlsl(glowing, "str3n0")
  check.ok(picture and picture:find("return vec4(vec3(strengthValue), 1.0);", 1, true), "a number shows grey: " .. tostring(picture))
  check.ok(picture and not picture:find("tintValue", 1, true), "a block's picture holds only the blocks that it needs")
  compiles(picture, "a block's picture")
  check.equal(graph.blockGlsl(glowing, "cl4mp0"):match("return ([^;]*);"), "clampValue", "a colour shows itself")

  -- a property that cannot be an extern: a name of effect's, and an integer's extern and note
  local named = copy(glowing)
  named.properties[#named.properties + 1] = { name = "color", kind = "number" }
  nothing, problem = graph.glsl(named)
  check.ok(nothing == nil and problem.message:find("color", 1, true), "a property named as effect's argument does not build")
  -- why a property cannot have a name, which the graph panel says when one is typed
  check.ok(wires.propertyProblem("color", "shader") and wires.propertyProblem("2nd", "script") and wires.propertyProblem("end", "script")
    and wires.propertyProblem("node", "script")
    and wires.propertyProblem("nodes", "shader", "number"), "names that a property cannot have")
  check.ok(not wires.propertyProblem("color", "script") and not wires.propertyProblem("speed", "shader")
    and not wires.propertyProblem("nodes", "shader", "image"), "and names that it can")
  named.properties[#named.properties] = { name = "steps", kind = "integer", default = 4, options = { min = 1, max = 8 } }
  source = graph.glsl(named)
  check.ok(source and source:find("extern int steps; // 1 to 8, default 4\n", 1, true), "an integer is an int, with its range")
  compiles(source, "a shader with an int")
  for note, options in pairs({ ["1 or more"] = { min = 1 }, ["8 or less"] = { max = 8 } }) do
    named.properties[#named.properties].options = options
    source = graph.glsl(named)
    check.ok(source and source:find(("extern int steps; // %s, default 4\n"):format(note), 1, true), "a range with one side: " .. note)
  end
  named.properties[#named.properties] = { name = "light", kind = "vector3", default = { x = 0, y = 0.5, z = 1 } }
  source = graph.glsl(named)
  check.ok(source and source:find("extern vec3 light; // default 0 0.5 1\n", 1, true), "a vector of three is a vec3")
  compiles(source, "a shader with a vec3")

  -- the new blocks: what LÖVE gives, GLSL's functions, split and combine
  local wave = {
    format = 1,
    blocks = {
      { id = "0utput", type = "output.color", x = 0, y = 0, inputs = { color = "m1x000.result" } },
      { id = "c0mb1n", type = "math.combine", x = 0, y = 0, inputs = { x = "st3p00.result", y = "sm00th.result", z = "c0s000.result" } },
      { id = "c0s000", type = "math.cos", x = 0, y = 0, inputs = { value = "fr4ct0.result" } },
      { id = "fr4ct0", type = "math.fract", x = 0, y = 0, inputs = { value = "s1n000.result" } },
      { id = "im4g30", type = "input.image", x = 0, y = 0 },
      { id = "l3ngth", type = "math.length", x = 0, y = 0, inputs = { value = "uv0000.uv" } },
      { id = "m1x000", type = "math.mix", x = 0, y = 0, inputs = { a = "im4g30.color", b = "c0mb1n.xyzw", t = "sp1it0.y" } },
      { id = "s1n000", type = "math.sin", x = 0, y = 0, inputs = { value = "t1me00.seconds" } },
      { id = "sc4een", type = "input.screen", x = 0, y = 0 },
      { id = "sm00th", type = "math.smoothstep", x = 0, y = 0, inputs = { value = "l3ngth.result" } },
      { id = "sp1it0", type = "math.split", x = 0, y = 0, inputs = { value = "uv0000.uv" } },
      { id = "sp1it1", type = "math.split", x = 0, y = 0, inputs = { value = "sc4een.position" } },
      { id = "st3p00", type = "math.step", x = 0, y = 0, inputs = { value = "sp1it0.x" } },
      { id = "t1me00", type = "input.time", x = 0, y = 0 },
      { id = "uv0000", type = "input.uv", x = 0, y = 0 },
    },
  }
  check.equal(wires.check(wave, types, "shader"), {}, "the new blocks wire together")
  check.equal(wires.kinds(wave, types, "shader").m1x000.any, "color", "mix of colours by a number mixes colours")
  source = graph.glsl(wave)
  for _, line in ipairs({
    "extern number time;\n",
    "  vec4 drawnPixel = Texel(tex, uv);\n",
    "  vec2 uvValue = uv;\n",
    "  float x = uvValue.x;\n",
    "  float stepValue = step(0.5, x);\n",
    "  float lengthValue = length(uvValue);\n",
    "  float smoothstepValue = smoothstep(0.0, 1.0, lengthValue);\n",
    "  float seconds = time;\n",
    "  float sinValue = sin(seconds);\n",
    "  float cosValue = cos(fractValue);\n",
    "  vec4 xyzw = vec4(stepValue, smoothstepValue, cosValue, 1.0);\n",
    "  vec4 mixValue = mix(drawnPixel, xyzw, vec4(y));\n",
    "  return mixValue;\n",
  }) do
    check.ok(source and source:find(line, 1, true), "the built GLSL holds " .. line .. tostring(source))
  end
  check.ok(source and not source:find("sc4een", 1, true), "a block that the output does not need is not built")
  check.ok(source and not source:find(" z = ", 1, true) and not source:find(" xyz = ", 1, true),
    "nor an output that no wire reads: Split's z, Combine's xyz")
  compiles(source, "the new blocks' shader")
  picture = graph.blockGlsl(wave, "sp1it1", "y")
  check.ok(picture and picture:find("return vec4(vec3(y), 1.0);", 1, true), "a named output's picture")
  check.ok(picture and not picture:find("time", 1, true), "declares no time when it needs none")
  check.ok(picture and picture:find("float y = position.y;", 1, true), "screen is LÖVE's screen")
  check.ok(picture and picture:find("vec2 position = (screen / dpiscale);", 1, true) and picture:find("extern number dpiscale;", 1, true),
    "in the game's pixels (DESIGN 6.7): " .. tostring(picture))
  compiles(picture, "a split's picture")
  check.equal(graph.blockGlsl(wave, "uv0000"):match("return ([^;]*);"), "vec4(uvValue, 0.0, 1.0)", "a vector shows red and green")
  check.equal(graph.blockGlsl(wave, "c0mb1n", "xyz"):match("return ([^;]*);"), "vec4(xyz, 1.0)",
    "a vector of three shows as red, green and blue")
  compiles(graph.blockGlsl(wave, "c0mb1n", "xyz"), "a combine's picture")

  -- Equal and Less give a number, 1 or 0, in an ira-shader, as step does, so a mix or a multiply takes it (DESIGN 6.8)
  local compare = {
    format = 1,
    blocks = {
      { id = "0utput", type = "output.color", x = 0, y = 0, inputs = { color = "m1x001.result" } },
      { id = "eq0000", type = "math.equal", x = 0, y = 0, inputs = { a = "uv0000.uv" }, values = { b = 0.5 } },
      { id = "ls0000", type = "math.less", x = 0, y = 0, inputs = { a = "sp1it0.x" }, values = { b = 0.5 } },
      { id = "m1x001", type = "math.multiply", x = 0, y = 0, inputs = { a = "ls0000.result", b = "eq0000.result" } },
      { id = "sp1it0", type = "math.split", x = 0, y = 0, inputs = { value = "uv0000.uv" } },
      { id = "uv0000", type = "input.uv", x = 0, y = 0 },
    },
  }
  check.equal(wires.check(compare, types, "shader"), {}, "Equal and Less are an ira-shader's blocks too")
  local compareKinds = wires.kinds(compare, types, "shader")
  check.equal({ compareKinds.ls0000.outputs.result, compareKinds.eq0000.outputs.result }, { "number", "number" },
    "whose results are numbers")
  source = graph.glsl(compare)
  for _, line in ipairs({
    "  float equalValue = float(uvValue == vec2(0.5));\n",
    "  float less = float(x < 0.5);\n",
  }) do
    check.ok(source and source:find(line, 1, true), "the built GLSL holds " .. line .. tostring(source))
  end
  compiles(source, "Equal's and Less's shader")
  check.equal(wires.kinds(compare, types, "script").ls0000.outputs.result, "bool", "in an ira-script they give a toggle")

  -- the pattern family and Sample Image (DESIGN 6.8): a UV that no wire gives is the drawn place, and an image the drawn one; a
  -- Gradient's own ramp is built into the code, and a gradient property's is an array that onlr_ramp reads; each function once
  local patterns = {
    format = 1,
    properties = {
      { name = "fire", kind = "gradient", default = { stops = { { position = 0, color = { 1, 0, 0, 1 } }, { position = 1, color = { 1, 1, 0, 1 } } }, blend = "steps" } },
      { name = "other", kind = "image" },
    },
    blocks = {
      { id = "0utput", type = "output.color", x = 0, y = 0, inputs = { color = "m1x003.result" } },
      { id = "n01se0", type = "pattern.noise", x = 0, y = 0, values = { octaves = "3" } },
      { id = "va1ue0", type = "pattern.valueNoise", x = 0, y = 0 },
      { id = "c3lls0", type = "pattern.cells", x = 0, y = 0 },
      { id = "ch3ck0", type = "pattern.checkers", x = 0, y = 0 },
      { id = "gr4d00", type = "pattern.gradient", x = 0, y = 0, inputs = { value = "n01se0.value" },
        values = { shape = "Radial", ramp = { stops = { { position = 0, color = { 0, 0, 1, 1 } }, { position = 0.5, color = { 0, 1, 0, 1 } }, { position = 1, color = { 1, 0, 0, 1 } } } } } },
      { id = "f1re00", type = "property.get", x = 0, y = 0, values = { name = "fire" } },
      { id = "gr4d01", type = "pattern.gradient", x = 0, y = 0, inputs = { ramp = "f1re00.value", value = "c3lls0.distance" } },
      { id = "0ther0", type = "property.get", x = 0, y = 0, values = { name = "other" } },
      { id = "s4mp10", type = "input.sample", x = 0, y = 0, inputs = { image = "0ther0.value" } },
      { id = "s4mp11", type = "input.sample", x = 0, y = 0, inputs = { uv = "uv0000.uv" } },
      { id = "uv0000", type = "input.uv", x = 0, y = 0 },
      { id = "m1x001", type = "math.mix", x = 0, y = 0, inputs = { a = "gr4d00.color", b = "gr4d01.color", t = "c3lls0.cell" } },
      { id = "m1x002", type = "math.mix", x = 0, y = 0, inputs = { a = "ch3ck0.color", b = "s4mp10.color", t = "va1ue0.value" } },
      { id = "m1x003", type = "math.mix", x = 0, y = 0, inputs = { a = "m1x001.result", b = "m1x002.result", t = "s4mp11.color" } },
    },
  }
  check.equal(wires.check(patterns, types, "shader"), {}, "the pattern blocks wire together")
  source = graph.glsl(patterns)
  for _, line in ipairs({
    "extern vec4 fire[11]; // gradient, steps, default 0 1 0 0 1 1 1 1 0 1\n",
    "extern Image other;\n",
    "  float noise = (onlr_noise((uv) * 8.0 * 1.0) * 1.0 + onlr_noise((uv) * 8.0 * 2.0) * 0.5 + onlr_noise((uv) * 8.0 * 4.0) * 0.25) / 1.75;\n",
    "  vec4 gradient2 = onlr_ramp(fire, cells);\n",
    "  vec4 sampleImage = Texel(other, uv);\n",
    "  vec4 sampleImage2 = Texel(tex, uvValue);\n",
    "vec4 onlr_ramp(vec4 g[11], float t) {\n",
  }) do
    check.ok(source and source:find(line, 1, true), "the pattern shader holds " .. line .. tostring(source))
  end
  local _, hashes = (source or ""):gsub("float onlr_hash%(", "")
  check.equal(hashes, 1, "a function that several blocks call is declared once")
  compiles(source, "the pattern blocks' shader")
  for _, id in ipairs({ "n01se0", "va1ue0", "c3lls0", "ch3ck0", "gr4d00", "gr4d01", "s4mp10", "f1re00", "0ther0" }) do
    compiles(graph.blockGlsl(patterns, id), id .. "'s picture")
  end
  check.equal(graph.blockGlsl(patterns, "f1re00"):match(".*return ([^;]*);"), "onlr_ramp(fire, uv.x)", "a gradient shows from left to right")
  check.ok(not graph.blockGlsl(patterns, "gr4d00"):find("onlr_ramp", 1, true), "a Gradient's own ramp needs no onlr_ramp")

  -- a Curve block's own curve is a function of its own, built into the code, and a curve property's an array that onlr_curve reads;
  -- each function once, and both compile as GLSL ES (DESIGN 6.8)
  local curves = {
    format = 1,
    properties = { { name = "fade", kind = "curve", default = { { x = 0, y = 1 }, { x = 1, y = 0, blend = "steps", slope = -1 } } } },
    blocks = {
      { id = "0utput", type = "output.color", x = 0, y = 0, inputs = { color = "cv0wn0.value" } },
      { id = "f4de00", type = "property.get", x = 0, y = 0, values = { name = "fade" } },
      { id = "cvp000", type = "math.curve", x = 0, y = 0, inputs = { curve = "f4de00.value" } },
      { id = "cv0wn0", type = "math.curve", x = 0, y = 0, inputs = { value = "cvp000.value" },
        values = { curve = { { x = 0, y = 0, blend = "linear" }, { x = 0.5, y = 1, slope = 2 }, { x = 1, y = 0.5 } } } },
    },
  }
  check.equal(wires.check(curves, types, "shader"), {}, "the curve blocks wire together")
  source = graph.glsl(curves)
  for _, line in ipairs({
    "extern vec4 fade[9]; // curve, default 0 1 1 0 steps -1\n",
    "  vec4 curve = onlr_curve(fade, vec4(uv.x));\n",
    "  vec4 curve2 = onlr_curve_cv0wn0(curve);\n",
    "float onlr_curve(vec4 c[9], float x) {\n",
    "  if (x <= 0.5) return onlr_segment(vec4(0.0, 0.0, 2.0, 1.0), vec4(0.5, 1.0, 2.0, 0.0), x);\n",
  }) do
    check.ok(source and source:find(line, 1, true), "the curve shader holds " .. line .. tostring(source))
  end
  local _, segments = (source or ""):gsub("float onlr_segment%(", "")
  check.equal(segments, 1, "the function of a way between points is declared once")
  compiles(source, "the curve blocks' shader")
  for _, id in ipairs({ "cvp000", "cv0wn0", "f4de00" }) do
    compiles(graph.blockGlsl(curves, id), id .. "'s picture")
  end
  check.equal(graph.blockGlsl(curves, "f4de00"):match(".*return ([^;]*);"), "vec4(vec3(onlr_curve(fade, uv.x)), 1.0)",
    "a curve shows from left to right")

  -- a curve's range is in its note after its word, which the shader reads as a number's (DESIGN 6.7)
  local ranged = copy(curves)
  ranged.properties[1].options = { min = -1, max = 2 }
  check.ok(graph.glsl(ranged):find("extern vec4 fade[9]; // curve, -1 to 2, default 0 1 1 0 steps -1\n", 1, true),
    "a curve's range is in its note")

  -- an ira-script's Curve block: its own curve, made once at the script's top, or a curve property's, which a Get gives; a vector
  -- goes through it part by part, as the other blocks of maths take any (DESIGN 6.8)
  local curving = {
    format = 1,
    properties = {
      { name = "fade", kind = "curve", default = { { x = 0, y = 2 }, { x = 1, y = -1, blend = "linear" } }, options = { min = -1, max = 2 } },
      { name = "place", kind = "vector", default = { x = 0.25, y = 1 } },
      { name = "out", kind = "vector", default = { x = 0, y = 0 } },
      { name = "faded", kind = "number", default = 0 },
    },
    blocks = {
      { id = "upd4te", type = "event.update", x = 0, y = 0, flow = { out = "s3tcv1" } },
      { id = "g3tpl4", type = "property.get", x = 0, y = 0, values = { name = "place" } },
      { id = "cvown0", type = "math.curve", x = 0, y = 0, inputs = { value = "g3tpl4.value" },
        values = { curve = { { x = 0, y = 0, blend = "steps" }, { x = 0.5, y = 1 }, { x = 1, y = 1 } } } },
      { id = "s3tcv1", type = "property.set", x = 0, y = 0, values = { name = "out" }, inputs = { value = "cvown0.value" },
        flow = { out = "s3tcv2" } },
      { id = "g3tf4d", type = "property.get", x = 0, y = 0, values = { name = "fade" } },
      { id = "cvf4d0", type = "math.curve", x = 0, y = 0, inputs = { curve = "g3tf4d.value" }, values = { value = 0.5 } },
      { id = "s3tcv2", type = "property.set", x = 0, y = 0, values = { name = "faded" }, inputs = { value = "cvf4d0.value" } },
    },
  }
  check.equal(wires.check(curving, types, "script"), {}, "a Curve block is an ira-script's too")
  local curvingLua = assert(graph.lua(curving, "curving"))
  for _, line in ipairs({
    'local curve_cvown0 = onlr.curve.new({ { x = 0, y = 0, blend = "steps" }, { x = 0.5, y = 1 }, { x = 1, y = 1 } })\n',
    'Curving.fade = onlr.property.curve({ { x = 0, y = 2 }, { x = 1, y = -1, blend = "linear" } }, { max = 2, min = -1 })\n',
  }) do
    check.ok(curvingLua:find(line, 1, true), "the curving script holds " .. line .. curvingLua)
  end
  local Curving = assert(load(curvingLua, "curving"))()
  self = { place = { x = 0.25, y = 1 }, out = { x = 0, y = 0 }, faded = 0, fade = onlr.curve.new(curving.properties[1].default) }
  Curving.update(self, 0)
  check.equal({ self.out.x, self.out.y, self.faded }, { 0, 1, 0.5 }, "a vector goes through the curve part by part, and a property's curve")

  -- an expression's names are its inputs, and a call is maths: Lua's math in an ira-script, GLSL's in an ira-shader (DESIGN 6.8)
  local tokens, names = wires.expression("a * 2 + sin(t) - pi")
  check.equal(names, { "a", "t" }, "an expression's names are its inputs, in order; a call and pi are none")
  check.ok(tokens, "an expression reads")
  check.equal(select(2, wires.expression("a + (b")), "a ( is not closed", "a bracket left open")
  check.equal(select(2, wires.expression("a and b")), "and is a word of Lua, and an expression holds only maths",
    "an expression holds no words of Lua")
  check.equal(wires.expressionProblem("mix(a, b, 0.5)", "script"), "mix is not a function of Lua's math",
    "an ira-script calls Lua's math only")
  check.equal(wires.expressionProblem("a % 2", "shader"), "GLSL has no %: an ira-shader's expression writes mod(a, b)",
    "GLSL has no %")
  check.equal(wires.expressionProblem("mix(a, b, 0.5)", "shader"), nil, "an ira-shader calls GLSL's functions")
  local expression = {
    format = 1,
    blocks = {
      { id = "0utput", type = "output.color", x = 0, y = 0, inputs = { color = "c0mb1n.xyzw" } },
      { id = "c0mb1n", type = "math.combine", x = 0, y = 0, inputs = { x = "ex0000.result", y = "ex0000.result" } },
      { id = "ex0000", type = "math.expression", x = 0, y = 0, inputs = { t = "t1me00.seconds" },
        values = { expression = "abs(sin(t * 2 + pi)) * a", a = 1 } },
      { id = "t1me00", type = "input.time", x = 0, y = 0 },
    },
  }
  check.equal(wires.check(expression, types, "shader"), {}, "an expression is an ira-shader's block")
  check.equal(wires.typeOf(types, blockOf(expression, "ex0000")).inputs[2].name, "a", "whose names are its pins")
  source = graph.glsl(expression)
  check.ok(source and source:find("float expression = abs(sin((seconds) * 2.0 + 3.14159265358979)) * (1.0);", 1,
    true), "an expression's GLSL: whole numbers as floats, pi as a number " .. tostring(source))
  compiles(source, "an expression's shader")
  local bad = copy(expression)
  blockOf(bad, "ex0000").values.expression = "t % 2"
  check.equal(wires.check(bad, types, "shader")[1], { block = "ex0000", message = "Expression: GLSL has no %: an ira-shader's expression writes mod(a, b)" },
    "a wrong expression names its block")

  -- in an ira-script it runs on each number of a vector, with Lua's math
  local script = {
    format = 1,
    properties = { { name = "at", kind = "vector", default = { x = 0, y = 0 } } },
    blocks = {
      { id = "upd4te", type = "event.update", x = 0, y = 0, flow = { out = "s3t000" } },
      { id = "g3t000", type = "property.get", x = 0, y = 0, values = { name = "at" } },
      { id = "ex0001", type = "math.expression", x = 0, y = 0, inputs = { v = "g3t000.value" },
        values = { expression = "max(v, 1) * 2 ^ 2" } },
      { id = "s3t000", type = "property.set", x = 0, y = 0, values = { name = "at" }, inputs = { value = "ex0001.result" } },
    },
  }
  check.equal(wires.check(script, types, "script"), {}, "an expression is an ira-script's block")
  local lua = graph.lua(script, "mover")
  check.ok(lua and lua:find("local expression = { x = math.max((at.x), 1) * 2 ^ 2, y = math.max((at.y), 1) * 2 ^ 2 }", 1, true),
    "on each number, with math. " .. tostring(lua))
  local Mover = assert(load(assert(lua), "mover"))()
  local self = { at = { x = 3, y = -1 } }
  Mover.update(self, 0)
  check.equal(self.at, { x = 12, y = 4 }, "the expression runs")

  -- the text family: Match's captures are its outputs, and Replace gives the new text and the count (DESIGN 6.8)
  check.equal(wires.captures("(%a+)%s+(%d+)()[(]"), { "string", "string", "number" }, "a pattern's captures; () is a place")
  check.equal(select(2, wires.captures("(%a+")), "a ( in the pattern is not closed", "a pattern that is wrong")
  local text = {
    format = 1,
    properties = { { name = "said", kind = "string", default = "" }, { name = "count", kind = "integer", default = 0 } },
    blocks = {
      { id = "upd4te", type = "event.update", x = 0, y = 0, flow = { out = "s3t001" } },
      { id = "m4tch0", type = "text.match", x = 0, y = 0, values = { pattern = "(%a+)%s+(%d+)", text = "coins 42" } },
      { id = "r3pl4c", type = "text.replace", x = 0, y = 0, values = { pattern = "o", text = "coins" },
        inputs = { replacement = "m4tch0.capture2" } },
      { id = "s3t001", type = "property.set", x = 0, y = 0, values = { name = "said" }, inputs = { value = "r3pl4c.text" },
        flow = { out = "s3t002" } },
      { id = "s3t002", type = "property.set", x = 0, y = 0, values = { name = "count" }, inputs = { value = "r3pl4c.count" } },
    },
  }
  check.equal(wires.check(text, types, "script"), {}, "Match and Replace are an ira-script's blocks")
  check.equal(wires.kinds(text, types, "script").m4tch0.outputs,
    { capture1 = "string", capture2 = "string", found = "bool" }, "a capture is an output of a text")
  local shaderProblems = {}
  for _, problem in ipairs(wires.check(text, types, "shader")) do
    shaderProblems[problem.block] = problem.message
  end
  check.equal(shaderProblems.m4tch0, "text.match is not a block of an ira-shader", "an ira-shader has no texts")
  local Texts = assert(load(assert(graph.lua(text, "texts")), "texts"))()
  self = { said = "", count = 0 }
  Texts.update(self, 0)
  check.equal({ self.said, self.count }, { "c42ins", 1 }, "Replace puts a capture in place of each match")
  local wrong = copy(text)
  blockOf(wrong, "r3pl4c").values.pattern = "[a"
  check.equal(wires.check(wrong, types, "script")[1].block, "r3pl4c", "a wrong pattern names its block")

  -- Find, where a pattern is, and For Each Match, which runs its do for each match with its captures (DESIGN 6.8)
  local finds = {
    format = 1,
    properties = { { name = "said", kind = "string", default = "" }, { name = "at", kind = "integer", default = 0 },
      { name = "sum", kind = "number", default = 0 }, { name = "words", kind = "string", default = "" } },
    blocks = {
      { id = "upd4te", type = "event.update", x = 0, y = 0, flow = { out = "s3q000" } },
      { id = "s3q000", type = "flow.sequence", x = 0, y = 0, flow = { then1 = "s3ts00", then2 = "f0r3ch", then3 = "f0rw0r" } },
      { id = "f1nd00", type = "text.find", x = 0, y = 0, values = { pattern = "(%a+)=(%d+)", text = "go x=42 now" } },
      { id = "s3ts00", type = "property.set", x = 0, y = 0, values = { name = "said" }, inputs = { value = "f1nd00.capture1" },
        flow = { out = "s3ta00" } },
      { id = "s3ta00", type = "property.set", x = 0, y = 0, values = { name = "at" }, inputs = { value = "f1nd00.first" } },
      { id = "f0r3ch", type = "text.forEachMatch", x = 0, y = 0, values = { pattern = "(%d+)", text = "1 2 3 4" },
        flow = { ["do"] = "s3tsum" } },
      { id = "t0num0", type = "math.expression", x = 0, y = 0, values = { expression = "sum + floor(n * i)" },
        inputs = { sum = "g3tsum.value", n = "t0n000.result", i = "f0r3ch.index" } },
      { id = "g3tsum", type = "property.get", x = 0, y = 0, values = { name = "sum" } },
      { id = "t0n000", type = "call.function", x = 0, y = 0, call = { code = "tonumber", label = "tonumber", pure = true,
        inputs = { { name = "text", kind = "string" } }, outputs = { { name = "result", kind = "number" } } },
        inputs = { text = "f0r3ch.capture1" } },
      { id = "s3tsum", type = "property.set", x = 0, y = 0, values = { name = "sum" }, inputs = { value = "t0num0.result" } },
      { id = "f0rw0r", type = "text.forEachMatch", x = 0, y = 0, values = { pattern = "%a+", text = "ab cd" },
        flow = { ["do"] = "s3tw00" } },
      { id = "j01n00", type = "text.replace", x = 0, y = 0, values = { pattern = "$", replacement = "-" },
        inputs = { text = "f0rw0r.match" } },
      { id = "s3tw00", type = "property.set", x = 0, y = 0, values = { name = "words" }, inputs = { value = "j01n00.text" } },
    },
  }
  check.equal(wires.check(finds, types, "script"), {}, "Find and For Each Match")
  local findsLua = assert(graph.lua(finds, "finds"))
  local Finds = assert(load(findsLua, "finds"))()
  self = { said = "", at = 0, sum = 0, words = "" }
  Finds.update(self, 0)
  check.equal({ self.said, self.at, self.sum, self.words }, { "x", 4, 1 + 4 + 9 + 16, "cd-" },
    "Find gives the captures and the place; For Each Match runs for each match, its whole match without captures\n" .. findsLua)
  local leaks = copy(finds)
  blockOf(leaks, "s3ta00").inputs = { value = "f0r3ch.index" }
  check.equal(wires.check(leaks, types, "script")[1].message,
    "index is given by For Each Match, and Update runs apart from it", "its values reach only its do")

  -- Message and Send with several arguments, the events of every callback, and the node's name and the tree's root
  local talk = {
    format = 1,
    properties = { { name = "got", kind = "string", default = "" }, { name = "drawn", kind = "bool", default = false } },
    blocks = {
      { id = "m3ss00", type = "event.message", x = 0, y = 0, values = { name = "contact", arguments = "other, nx, ny" },
        flow = { out = "s3nd00" } },
      { id = "s3nd00", type = "node.send", x = 0, y = 0, values = { name = "hit", arguments = "who, amount, why" },
        inputs = { node = "m3ss00.other", amount = "m3ss00.ny" }, flow = { out = "s3tn00" } },
      { id = "n4me00", type = "node.getName", x = 0, y = 0, inputs = { node = "m3ss00.other" } },
      { id = "s3tn00", type = "property.set", x = 0, y = 0, values = { name = "got" }, inputs = { value = "n4me00.name" } },
      { id = "dr4w00", type = "event.draw", x = 0, y = 0, flow = { out = "s3td00" } },
      { id = "s3td00", type = "property.set", x = 0, y = 0, values = { name = "drawn", value = true } },
      { id = "wh33l0", type = "event.wheelmoved", x = 0, y = 0 },
    },
  }
  check.equal(wires.check(talk, types, "script"), {}, "Message's and Send's arguments, Draw")
  local talkLua = assert(graph.lua(talk, "talk"))
  check.ok(talkLua:find("function Talk:contact(other, nx, ny)", 1, true) and talkLua:find('other:send("hit", nil, ny)', 1, true)
    and talkLua:find("function Talk:draw()", 1, true), "as a script writes them\n" .. talkLua)
  local Talk = assert(load(talkLua, "talk"))()
  local sent
  self = { got = "" }
  Talk.contact(self, { name = "Box", send = function(_, ...)
    sent = { ... }
  end }, 0, -1)
  check.equal({ self.got, sent }, { "Box", { "hit", nil, -1 } }, "the arguments reach the blocks")
  local twice = copy(talk)
  blockOf(twice, "m3ss00").values.arguments = "a, a"
  check.equal(wires.check(twice, types, "script")[1].block, "m3ss00", "an argument named twice is the block's problem")
  check.equal(types["event.keypressed"].group, "Keyboard", "an event is in its submenu")
  check.ok(types["node.root"] and types["node.rootFile"] and types["node.top"] and types["node.setName"], "the tree's root, its file and top, and a node's name")
  check.equal(#wires.typesFor(types, "shader")["property.get"].inputs, 0, "an ira-shader's Get has no component")
  check.equal(wires.typesFor(types, "script")["property.get"].inputs[1].name, "component", "an ira-script's has")

  -- calls (DESIGN 6.8): annotations.lua, the editor's, which shuild puts beside check.lua, reads a module's annotations into
  -- calls, and a call's block keeps its call
  local annotations = require("annotations")
  local classes, aliases = {}, {}
  local mathsText = assert(love.filesystem.read("shared/maths.lua"))
  annotations.scan(mathsText, classes, aliases)
  local read = annotations.read(mathsText, { module = 'require("shared.maths")', place = { "My code", "shared/maths" },
    classes = classes, aliases = aliases })
  check.equal(#read, 2, "a module's functions, without its own, which start with _")
  local lerp, remember = read[1].call, read[2].call
  check.equal({ lerp.code, lerp.pure, #lerp.inputs, lerp.outputs[1].name }, { 'require("shared.maths").lerp', true, 3, "value" },
    "---@pure makes a value block, with the params as inputs and the return as output")
  check.equal({ remember.pure, remember.outputs[1].kind }, { nil, "integer" }, "a call is a flow block by default")
  check.equal(read[1].place, { "My code", "shared/maths" }, "in its place")
  local loveText = "---@class love.Source: love.Object\nlocal Source = {}\n---@alias love.Mode\n---|'a'\n---|'b'\n\n"
    .. "---@param mode? love.Mode\n---@return boolean success\nfunction Source:play(mode) end\n"
    .. "---@return number x, number y\nfunction love.mouse.getPosition() end\n"
  annotations.scan(loveText, classes, aliases)
  read = annotations.read(loveText, { place = { "LÖVE", "audio" }, classes = classes, aliases = aliases, love = true })
  local play, position = read[1], read[2]
  check.equal({ play.call.label, play.call.method, play.call.inputs[1].kind, play.call.inputs[2].choices, play.call.inputs[2].optional,
    play.place[3] }, { "Source:play", true, "love.Source", { "a", "b" }, true, "Source" },
    "a method: its object first, of its class's kind; an alias of texts gives choices")
  check.equal({ position.call.pure, #position.call.outputs, position.call.outputs[2].name }, { true, 2, "y" },
    "LÖVE's get functions are value blocks, with each value of their return")
  -- the engine's functions of tags, as an ira-script's calls (DESIGN 7.2)
  local function engineCalls(path, module)
    local text = assert(love.filesystem.read(path))
    annotations.scan(text, classes, aliases)
    local byLabel = {}
    for _, entry in ipairs(annotations.read(text, { module = module, place = { "Engine" }, classes = classes, aliases = aliases })) do
      byLabel[entry.call.label] = entry.call
    end
    return byLabel
  end
  local ofNode, ofTree = engineCalls("packages/onlr/library/node.lua"), engineCalls("packages/onlr/library/tree.lua", "onlr.tree")
  local hasTag, all = ofNode["Node:hasTag"], ofTree.findAllByTag
  check.equal({ hasTag.pure, hasTag.inputs[2].kind, hasTag.outputs[1].kind }, { true, "string", "bool" }, "Has Tag gives a toggle")
  check.equal({ ofNode["Node:addTag"].pure, #ofNode["Node:addTag"].outputs }, { nil, 0 }, "Add Tag runs in a flow")
  check.equal({ all.pure, all.inputs[1].kind, all.outputs[1].kind }, { true, "string", "table" }, "Find All By Tag gives a table of nodes")
  -- and those of loading ahead: the call gives the load, whose functions take it (DESIGN 7.5)
  local ahead, ready = ofTree.loadAhead, ofTree["LoadAhead:isReady"]
  check.equal({ ahead.pure, ahead.outputs[1].kind, ready.pure, ready.inputs[1].kind, ready.outputs[1].kind },
    { nil, "onlr.LoadAhead", true, "onlr.LoadAhead", "bool" }, "Load Ahead gives a load, which Is Ready takes")
  check.ok(wires.meet("image", "love.Drawable", "script") and not wires.meet("love.Source", "love.Drawable", "script"),
    "an image joins a love.Drawable, and a Source does not")
  check.ok(wires.meet("value", "number", "script") and wires.meet("node", "value", "script"), "a value of no kind joins any pin")

  local calls = {
    format = 1,
    properties = { { name = "at", kind = "number", default = 0 }, { name = "count", kind = "integer", default = 0 } },
    blocks = {
      { id = "upd4te", type = "event.update", x = 0, y = 0, flow = { out = "r3memb" } },
      { id = "l3rp00", type = "call.function", x = 0, y = 0, call = lerp, values = { a = 10, b = 20, t = 0.5 } },
      { id = "r3memb", type = "call.function", x = 0, y = 0, call = remember, inputs = { value = "l3rp00.value" },
        flow = { out = "s3tat0" } },
      { id = "s3tat0", type = "property.set", x = 0, y = 0, values = { name = "at" }, inputs = { value = "l3rp00.value" },
        flow = { out = "s3tc00" } },
      { id = "s3tc00", type = "property.set", x = 0, y = 0, values = { name = "count" }, inputs = { value = "r3memb.count" } },
    },
  }
  check.equal(wires.check(calls, types, "script"), {}, "a graph of calls")
  local callsLua = assert(graph.lua(calls, "caller"))
  check.ok(callsLua:find('count = require("shared.maths").remember(lerp)', 1, true),
    "a flow call's output is a local named after it " .. callsLua)
  local Caller = assert(load(callsLua, "caller"))()
  self = { at = 0, count = 0 }
  Caller.update(self, 0)
  Caller.update(self, 0)
  check.equal({ self.at, self.count }, { 15, 2 }, "the calls run, the flow call once each time its flow does")
  local wrongCall = copy(calls)
  blockOf(wrongCall, "l3rp00").call.code = "os.exit(1) or print"
  check.equal(wires.check(wrongCall, types, "script")[1],
    { block = "l3rp00", message = "Call: the block names no function that a graph can call" }, "a call's code is only a function's path")

  -- an ira-script's calls are Lua's, and an ira-shader's the GLSL functions of shared/, whose file the shader holds once
  local glslRead = annotations.glsl(assert(love.filesystem.read("shared/waves.glsl")),
    { file = "shared/waves.glsl", place = { "My code", "shared/waves" } })
  check.equal(#glslRead, 2, "a GLSL file's documented functions, without its own")
  local waveCall, shadeCall = glslRead[1].call, glslRead[2].call
  check.equal({ waveCall.code, waveCall.file, waveCall.pure, waveCall.inputs[2].name, shadeCall.inputs[1].kind,
    shadeCall.outputs[1].kind }, { "wave", "shared/waves.glsl", true, "count", "color", "color" },
    "GLSL's types give the pins, each a value block")
  local shaded = {
    format = 1,
    properties = {},
    blocks = {
      { id = "uv0000", type = "input.uv", x = 0, y = 0 },
      { id = "w4ve00", type = "call.function", x = 0, y = 0, call = waveCall, inputs = { x = "uv0000.uv" }, values = { count = 3 } },
      { id = "w4ve01", type = "call.function", x = 0, y = 0, call = waveCall, inputs = { x = "w4ve00.result" } },
      { id = "sh4de0", type = "call.function", x = 0, y = 0, call = shadeCall, values = { c = { 1, 0.5, 0, 1 } },
        inputs = { amount = "w4ve01.result" } },
      { id = "0utput", type = "output.color", x = 0, y = 0, inputs = { color = "sh4de0.result" } },
    },
  }
  check.equal(wires.check(shaded, types, "shader"), {}, "an ira-shader of GLSL calls")
  local shadedGlsl = assert(graph.glsl(shaded))
  local _, holds = shadedGlsl:gsub("float wave%(", "")
  check.equal(holds, 1, "the shader holds the file once\n" .. shadedGlsl)
  check.ok(shadedGlsl:find("wave(uvValue.x, 3.0)", 1, true), "a call of a GLSL function, a vector's first number as a float\n"
    .. shadedGlsl)
  check.ok(pcall(love.graphics.newShader, shadedGlsl), "and it compiles")
  check.equal(wires.check(shaded, types, "script")[1].block, "uv0000", "an ira-shader's blocks are no ira-script's")
  local luaInShader = copy(shaded)
  blockOf(luaInShader, "w4ve00").call = lerp
  check.equal(wires.check(luaInShader, types, "shader")[1].message, "lerp: an ira-shader calls the GLSL functions of shared/",
    "an ira-shader does not call Lua")
  local wrongFile = copy(shaded)
  blockOf(wrongFile, "w4ve00").call.file = "../secret.glsl"
  check.equal(wires.check(wrongFile, types, "shader")[1].block, "w4ve00", "a call's file is only a GLSL file of shared/")

  -- ---@overload: one block whose dropdown chooses a form, and whose pins follow it
  local randomText = "---Generates a number.\n---@overload fun(max: number):number\n---@overload fun(min: number, max: number):number\n"
    .. "---@return number number\nfunction love.math.random() end\n"
  local random = annotations.read(randomText, { place = { "LÖVE", "math" }, classes = classes, aliases = aliases, love = true })[1].call
  check.equal({ #random.forms, random.forms[1].label, random.forms[3].label, random.forms[3].inputs[2].name, random.pure },
    { 3, "random()", "random(min, max)", "max", true }, "each form its own pins, the function's own first")
  local randomBlock = { id = "r4nd00", type = "call.function", x = 0, y = 0, call = random }
  local randomType = wires.typeOf(types, randomBlock)
  check.equal({ #randomType.inputs, randomType.options[1].choices }, { 0, { "random()", "random(max)", "random(min, max)" } },
    "without a form chosen, the first; its option form is a dropdown of them")
  randomBlock.values = { form = "random(min, max)", min = 5, max = 6 }
  check.equal(#wires.typeOf(types, randomBlock).inputs, 2, "the chosen form's pins")
  local rolls = {
    format = 1,
    properties = { { name = "rolled", kind = "number", default = 0 } },
    blocks = {
      { id = "upd4te", type = "event.update", x = 0, y = 0, flow = { out = "s3t000" } },
      randomBlock,
      { id = "s3t000", type = "property.set", x = 0, y = 0, values = { name = "rolled" }, inputs = { value = "r4nd00.number" } },
    },
  }
  check.equal(wires.check(rolls, types, "script"), {}, "a call of a chosen form")
  local rollsLua = assert(graph.lua(rolls, "rolls"))
  check.ok(rollsLua:find("love.math.random(5, 6)", 1, true), "builds with the form's arguments\n" .. rollsLua)
  randomBlock.values.form = "random(a, b, c)"
  check.equal(wires.check(rolls, types, "script")[1].block, "r4nd00", "a form that the function lacks is the block's problem")

  -- a class of the project's own takes its subclasses, as LÖVE's do; a class's field of a fun is a method
  local actorsText = "---@class Actor\n---@class Enemy : Actor\n---@field hit fun(self: Enemy, damage: number): boolean what it\n\n"
    .. "local actors = {}\n---Makes an enemy.\n---@return Enemy enemy\nfunction actors.enemy() end\n"
    .. "---Moves an actor.\n---@param actor Actor\nfunction actors.move(actor) end\n"
    .. "function actors.hidden() end\nreturn actors\n"
  annotations.scan(actorsText, classes, aliases)
  read = annotations.read(actorsText, { module = 'require("shared.actors")', place = { "My code", "shared/actors" },
    classes = classes, aliases = aliases, documented = true })
  check.equal(#read, 3, "a field's method, and the documented functions alone")
  check.equal({ read[1].call.label, read[1].call.inputs[2].kind, read[1].call.outputs[1].kind }, { "Enemy:hit", "number", "bool" },
    "---@field hit fun(self: Enemy, ...) is a method of Enemy")
  check.equal(read[2].call.outputs[1].parents, { "Actor" }, "an Enemy output knows that it comes from Actor")
  check.ok(wires.meet("Enemy", "Actor", "script", read[2].call.outputs[1].parents) and not wires.meet("Actor", "Enemy", "script"),
    "so it joins an Actor, and an Actor no Enemy")

  -- tables (DESIGN 6.8): an item takes the kind of what it feeds, and a table's own kind joins what Lua keeps in a table
  local tables = {
    format = 1,
    properties = {
      { name = "points", kind = "list", item = "vector" }, { name = "names", kind = "list", item = "string" },
      { name = "at", kind = "vector" }, { name = "name", kind = "string", default = "" },
      { name = "count", kind = "integer", default = 0 }, { name = "sum", kind = "number", default = 0 },
      { name = "place", kind = "integer", default = 0 }, { name = "has", kind = "bool", default = false },
    },
    blocks = {
      { id = "l0ad00", type = "event.load", x = 0, y = 0, flow = { out = "s3tat0" } },
      { id = "p0ints", type = "property.get", x = 0, y = 0, values = { name = "points" } },
      { id = "n4mes0", type = "property.get", x = 0, y = 0, values = { name = "names" } },
      { id = "it3m00", type = "table.item", x = 0, y = 0, values = { index = 2 }, inputs = { table = "p0ints.value" } },
      { id = "s3tat0", type = "property.set", x = 0, y = 0, values = { name = "at" }, inputs = { value = "it3m00.item" },
        flow = { out = "4ddn00" } },
      { id = "t3xt00", type = "value.text", x = 0, y = 0, values = { value = "Cem" } },
      { id = "4ddn00", type = "table.add", x = 0, y = 0, inputs = { table = "n4mes0.value", item = "t3xt00.text" },
        flow = { out = "1nsert" } },
      { id = "1nsert", type = "table.insert", x = 0, y = 0, values = { index = 1 },
        inputs = { table = "n4mes0.value", item = "t3xt00.text" }, flow = { out = "r3move" } },
      { id = "r3move", type = "table.remove", x = 0, y = 0, values = { index = 2 }, inputs = { table = "n4mes0.value" },
        flow = { out = "s3tnam" } },
      { id = "s3tnam", type = "property.set", x = 0, y = 0, values = { name = "name" }, inputs = { value = "r3move.item" },
        flow = { out = "s3tpt0" } },
      { id = "v3ct00", type = "value.vector", x = 0, y = 0, values = { value = { 7, 8 } } },
      { id = "s3tpt0", type = "table.set", x = 0, y = 0, values = { index = 1 },
        inputs = { table = "p0ints.value", item = "v3ct00.vector" }, flow = { out = "s3tcnt" } },
      { id = "l3ngth", type = "table.length", x = 0, y = 0, inputs = { table = "n4mes0.value" } },
      { id = "s3tcnt", type = "property.set", x = 0, y = 0, values = { name = "count" }, inputs = { value = "l3ngth.length" },
        flow = { out = "s3tplc" } },
      { id = "f1nd00", type = "table.find", x = 0, y = 0, inputs = { table = "p0ints.value", item = "v3ct00.vector" } },
      { id = "s3tplc", type = "property.set", x = 0, y = 0, values = { name = "place" }, inputs = { value = "f1nd00.index" },
        flow = { out = "e4ch00" } },
      { id = "m4ke00", type = "table.make", x = 0, y = 0, values = { count = "3", item1 = 1, item2 = 2, item3 = 4 } },
      { id = "e4ch00", type = "table.forEach", x = 0, y = 0, inputs = { table = "m4ke00.table" },
        flow = { ["do"] = "s3tsum", done = "s3tfld" } },
      { id = "sum000", type = "property.get", x = 0, y = 0, values = { name = "sum" } },
      { id = "4dd000", type = "math.add", x = 0, y = 0, inputs = { a = "sum000.value", b = "e4ch00.item" } },
      { id = "s3tsum", type = "property.set", x = 0, y = 0, values = { name = "sum" }, inputs = { value = "4dd000.result" } },
      { id = "s3tfld", type = "table.setField", x = 0, y = 0, values = { key = "speed", value = 3 },
        inputs = { table = "n4mes0.value" }, flow = { out = "s3thas" } },
      { id = "h4s000", type = "table.hasField", x = 0, y = 0, values = { key = "speed" }, inputs = { table = "n4mes0.value" } },
      { id = "s3thas", type = "property.set", x = 0, y = 0, values = { name = "has" }, inputs = { value = "h4s000.has" },
        flow = { out = "s3tsm2" } },
      { id = "f1eld0", type = "table.field", x = 0, y = 0, values = { key = "speed" }, inputs = { table = "n4mes0.value" } },
      { id = "4dd001", type = "math.add", x = 0, y = 0, inputs = { a = "sum000.value", b = "f1eld0.value" } },
      { id = "s3tsm2", type = "property.set", x = 0, y = 0, values = { name = "sum" }, inputs = { value = "4dd001.result" } },
    },
  }
  check.equal(wires.check(tables, types, "script"), {}, "a graph of tables")
  local tableKinds = wires.kinds(tables, types, "script")
  check.equal({ tableKinds.p0ints.outputs.value, tableKinds.it3m00.outputs.item, tableKinds.r3move.outputs.item,
    tableKinds.e4ch00.outputs.item }, { "table", "vector", "string", "number" },
    "a list property is a table, and an item takes the kind of what it feeds")
  local tablesLua = assert(graph.lua(tables, "tables"))
  check.ok(tablesLua:find("Tables.points = onlr.property.list(onlr.property.vector(0, 0))", 1, true)
    and tablesLua:find('local item = onlr_tables.item(points, 2, "vector")', 1, true)
    and tablesLua:find('in onlr_tables.each(makeList, "number") do', 1, true), "as a script writes them\n" .. tablesLua)
  local Tables = assert(load(tablesLua, "tables"))()
  self = { points = { { x = 1, y = 2 }, { x = 3, y = 4 } }, names = { "Ada", "Bob" }, sum = 0 }
  Tables.load(self)
  check.equal({ self.at, self.name, self.count, self.place, self.sum, self.has },
    { { x = 3, y = 4 }, "Ada", 3, 1, 10, true }, "the blocks read and change the lists")
  check.equal({ self.names[1], self.names[2], self.names[3], self.points[1].x }, { "Cem", "Bob", "Cem", 7 },
    "an item is inserted, taken out, added and set in the property's own list")

  -- a mistake as the game runs names what the block needs, on the line of its block
  local lists = require("onlr.library.tables")
  local function fails(text, ...)
    local fine, message = pcall(...)
    check.ok(not fine and tostring(message):find(text, 1, true), text .. ": " .. tostring(message))
  end
  fails("Get Item needs an index from 1 to 3, not 5", lists.item, { 1, 2, 3 }, 5)
  fails("Get Item got an empty table, which has no item 1", lists.item, {}, 1)
  fails("Get Item needs a table, not nothing", lists.item, nil, 1)
  fails('Get Item gives a number, but item 2 is the text "b"', lists.item, { 1, "b" }, 2, "number")
  fails("Get Item gives a node, but item 1 is a vector", lists.item, { { x = 1, y = 2 } }, 1, "node")
  fails('Get Field finds no field "speed" in the table', lists.field, {}, "speed")
  fails("Get Field gives a toggle, but the field on is the number 1", lists.field, { on = 1 }, "on", "bool")
  fails("Insert Item needs an index from 1 to 2, not 3", lists.insert, { 1 }, 3, 1)
  fails("Remove Item got an empty table", lists.remove, {}, 1)
  check.equal({ lists.find({ "a", "b" }, "c"), lists.find({ { 1, 0, 0 } }, { 1, 0, 0, 1 }, "color") }, { 0, 1 },
    "Find Item gives 0 for none, and finds a colour by its numbers")
  -- a sound, an image, a node, a node file and a choice as a graph's properties (DESIGN 6.2, 6.8): each gives what a script gets of it,
  -- which the calls that take it join, and only a choice has a default, its first word
  local kinded = {
    format = 1,
    properties = {
      { name = "jump", kind = "sound" }, { name = "face", kind = "image" }, { name = "goal", kind = "node" },
      { name = "level", kind = "nodeFile" }, { name = "mode", kind = "choice", options = { choices = { "easy", "hard" } } },
      { name = "faces", kind = "list", item = "image" },
    },
    blocks = {
      { id = "l0ad00", type = "event.load", x = 0, y = 0, flow = { out = "pl4y00" } },
      { id = "g3tjmp", type = "property.get", x = 0, y = 0, values = { name = "jump" } },
      { id = "pl4y00", type = "call.function", x = 0, y = 0, inputs = { Source = "g3tjmp.value" }, flow = { out = "sp4wn0" },
        call = { code = "play", label = "Source:play", method = true, inputs = { { name = "Source", kind = "love.Source" } }, outputs = {} } },
      { id = "g3tlvl", type = "property.get", x = 0, y = 0, values = { name = "level" } },
      { id = "sp4wn0", type = "call.function", x = 0, y = 0, inputs = { path = "g3tlvl.value" }, flow = { out = "s3tmod" },
        call = { code = "onlr.tree.preload", label = "preload", inputs = { { name = "path", kind = "string" } }, outputs = {} } },
      { id = "s3tmod", type = "property.set", x = 0, y = 0, values = { name = "mode" } },
    },
  }
  check.equal(wires.check(kinded, types, "script"), {}, "a graph with a sound, an image, a node, a node file and a choice")
  local kindedKinds = wires.kinds(kinded, types, "script")
  check.equal({ kindedKinds.g3tjmp.outputs.value, kindedKinds.g3tlvl.outputs.value, kindedKinds.s3tmod.inputs.value },
    { "love.Source", "string", "string" }, "a sound is LÖVE's source, and a node file and a choice are texts")
  check.equal({ wires.propertyKind("image", "script"), wires.propertyKind("shader", "script"), wires.propertyKind("image", "shader") },
    { "image", "love.Shader", "image" }, "an image is a kind of its own, and a shader LÖVE's")
  local kindedLua = assert(graph.lua(kinded, "kinded"))
  check.ok(kindedLua:find("Kinded.jump = onlr.property.sound()", 1, true) and kindedLua:find("Kinded.goal = onlr.property.node()", 1, true)
    and kindedLua:find("Kinded.level = onlr.property.nodeFile()", 1, true)
    and kindedLua:find('Kinded.mode = onlr.property.choice("easy", { choices = { "easy", "hard" } })', 1, true)
    and kindedLua:find("Kinded.faces = onlr.property.list(onlr.property.image())", 1, true)
    and kindedLua:find('self.mode = "easy"', 1, true), "as a script writes them, and a choice is set to a word of its own\n" .. kindedLua)
  assert(load(kindedLua, "kinded"))()
  kinded.properties[5].default = "hard"
  check.ok(assert(graph.lua(kinded, "kinded")):find('self.mode = "hard"', 1, true), "its default when it has one")
  blockOf(kinded, "s3tmod").values.value = "medium"
  check.equal(wires.check(kinded, types, "script"), { { block = "s3tmod", message = 'Set Property: mode has no choice "medium"' } },
    "a word that the choice does not have is a problem of its block")

  local Bag = graph.loadScript("ira-scripts/bag.lua", "bag")
  local bagFine, bagWhy = pcall(Bag.load, { numbers = { 1, 2 }, at = 9 })
  check.ok(not bagFine and graph.explain(tostring(bagWhy)) == "ira-scripts/bag.lua: block it3m00: Get Item needs an index from 1 to 2, not 9",
    "the error names the block: " .. graph.explain(tostring(bagWhy)))
  local eachFine, eachWhy = pcall(assert(loadstring('local t = ...\nlocal n\nfor i, item in t.each({ "a" }, "number") do n = item end', "=loop")), lists)
  check.ok(not eachFine and tostring(eachWhy):find('^loop:3: For Each Item gives a number, but item 1 is the text "a"'),
    "and a loop's is its line's: " .. tostring(eachWhy))

  -- the wires: a list holds an object of any class, and a block without its table is that block's problem
  check.ok(wires.meet("color", "table", "script") and wires.meet("table", "vector", "script") and wires.meet("Enemy", "table", "script"),
    "a table joins what is a table in Lua")
  check.ok(not wires.meet("number", "table", "script") and not wires.meet("table", "string", "script")
    and not wires.meet("image", "table", "script") and not wires.meet("love.Source", "table", "script"), "and nothing else")
  check.ok(wires.canJoin(tables, types, "script", "it3m00", "item", "s3tnam", "value") == false, "a decided item keeps its kind")
  local loose = { format = 1, properties = {}, blocks = {
    { id = "s0urce", type = "call.function", x = 0, y = 0, call = { code = "love.audio.newSource", label = "newSource",
      inputs = {}, outputs = { { name = "source", kind = "love.Source" } } } },
    { id = "m4ke00", type = "table.make", x = 0, y = 0 },
    { id = "4dd000", type = "table.add", x = 0, y = 0 },
    { id = "it3m00", type = "table.item", x = 0, y = 0 },
    { id = "pl4y00", type = "call.function", x = 0, y = 0, call = { code = "play", label = "Source:play", method = true,
      inputs = { { name = "source", kind = "love.Source" } }, outputs = {} } },
  } }
  check.ok(wires.canJoin(loose, types, "script", "s0urce", "source", "4dd000", "item"), "an object goes into a list")
  check.ok(wires.canJoin(loose, types, "script", "it3m00", "item", "pl4y00", "source"), "and out of it")
  check.ok(wires.canJoin(loose, types, "script", "m4ke00", "table", "it3m00", "table"), "a made list is a table")
  local _, noTable = graph.build({ format = 1, properties = {}, blocks = { { id = "it3m00", type = "table.item", x = 0, y = 0 } } }, "script")
  check.ok(noTable.block == "it3m00" and noTable.message:find("needs its table", 1, true), "Get Item without a table: " .. tostring(noTable.message))
  check.equal({ annotations.kindOf("string[]", {}, {}), annotations.kindOf("table<string, number>?", {}, {}),
    annotations.kindOf("{x: number}", {}, {}), (annotations.kindOf("number|string", {}, {})) }, { "table", "table", "table", "value" },
    "a list's and a table's annotation is a table")

  -- a component type's methods, called on its component, which Get Component gives, as door:open() in a script
  local bodyText = "---@class bump.body : onlr.Component\nlocal Body = {}\n---Moves it.\n---@param x number\n---@param y number\n"
    .. "function Body:move(x, y) end\nfunction Body:update(dt) end\n---Its own.\nfunction Body:load() end\nreturn Body\n"
  read = annotations.read(bodyText, { place = { "Packages", "bump", "body" }, classes = classes, aliases = aliases,
    documented = true, class = "bump.body", skip = { load = true, update = true } })
  check.equal(#read, 1, "a type's documented methods, but the engine's functions")
  local move = read[1].call
  check.equal({ move.label, move.code, move.inputs[1].kind, read[1].place }, { "body:move", "move", "bump.body",
    { "Packages", "bump", "body" } }, "its object is of the type's class, in the type's own place")
  local mover = {
    format = 1,
    properties = {},
    blocks = {
      { id = "upd4te", type = "event.update", x = 0, y = 0, flow = { out = "m0ve00" } },
      { id = "g3tc00", type = "node.getComponent", x = 0, y = 0, values = { type = "bump.body" } },
      { id = "m0ve00", type = "call.function", x = 0, y = 0, call = move, inputs = { body = "g3tc00.component" },
        values = { x = 1, y = 2 } },
    },
  }
  check.equal(wires.check(mover, types, "script"), {}, "Get Component gives a method's object")
  local moverLua = assert(graph.lua(mover, "mover"))
  check.ok(moverLua:find("local body = self.node.components.bump.body", 1, true)
    and moverLua:find("body:move(1, 2)", 1, true), "as a script calls it\n" .. moverLua)
  blockOf(mover, "g3tc00").values.type = "door"
  check.ok(wires.check(mover, types, "script")[1], "a component of another type does not join it")
  check.equal(wires.check({ format = 1, properties = {}, blocks = { { id = "g3tc00", type = "node.getComponent", x = 0, y = 0,
    values = { type = "a..b" } } } }, types, "script")[1].block, "g3tc00", "a type's name that is no name is the block's problem")

  -- a problem elsewhere keeps the whole shader from building, but not a block's picture that does not need its block
  local half = copy(wave)
  half.blocks[#half.blocks + 1] = { id = "z0ne00", type = "property.get", x = 0, y = 0, values = { name = "gone" } }
  nothing, problem = graph.glsl(half)
  check.equal(problem and problem.block, "z0ne00", "a graph that cannot be built names its block")
  check.ok(graph.blockGlsl(half, "uv0000"), "a block's picture builds when what it needs does")
  check.equal(graph.message("ira-shaders/wave.lua", problem), "ira-shaders/wave.lua: block z0ne00: the graph has no property gone",
    "an error's text names the file and the block")

  -- a package's ira-script, beside its scripts (DESIGN 11.2): the sample's own package, packages/demo/, whose
  -- ira-scripts/sum.lua is the type demo.sum, as a script of its components/ would be
  local component = require("onlr.library.component")
  check.equal({ graph.kind("packages/demo/ira-scripts/sum.lua"), graph.kind("packages/demo/ira-shaders/glow.lua") },
    { "script", "shader" }, "a package's graphs are graphs")
  check.equal({ graph.typeName("packages/demo/ira-scripts/sum.lua"), graph.typeName("ira-scripts/enemies/bat.lua") },
    { "demo.sum", "enemies.bat" }, "a package's ira-script is a type of its name")
  local ok, demo = pcall(component.type, "demo.sum")
  check.ok(ok and demo.properties[1].name == "speed", "the engine loads a package's ira-script as its type: " .. tostring(ok or demo))
  check.ok(ok and type(demo.table.boost) == "function", "and its Message as a method of the type, which the graph panel's Calls list under the package")
  check.equal(graph.explain("packages/demo/ira-scripts/sum.lua:1: oops"), "packages/demo/ira-scripts/sum.lua:1: oops",
    "an error of a package's ira-script is read as one, though no line of it is a block")

  -- an ira-script's type description and property description compile into the component type (DESIGN 6.8)
  local described = {
    format = 1,
    description = "Opens a door after a delay.",
    properties = {
      { name = "speed", kind = "number", default = 4, options = { description = "How fast it opens." } },
    },
    blocks = {},
  }
  local descLua = assert(graph.lua(described, "described"))
  check.ok(descLua:find('Described.description = "Opens a door after a delay."', 1, true),
    "ira-script emits type description:\n" .. descLua)
  check.ok(descLua:find('Described.speed = onlr.property.number(4, { description = "How fast it opens." })', 1, true),
    "ira-script emits property description:\n" .. descLua)
  local loadedDesc = assert(loadstring(descLua, "@ira-scripts/described.lua"))()
  check.equal(loadedDesc.description, "Opens a door after a delay.", "loaded ira-script keeps its type description")

  -- an ira-shader property description is emitted in its extern note (DESIGN 6.7, 6.8)
  local describedShader = {
    format = 1,
    properties = {
      { name = "strength", kind = "number", default = 0.5, options = { min = 0, max = 1, description = "Glow amount." } },
    },
    blocks = {
      { id = "o00001", type = "output.color", x = 0, y = 0, values = { color = { 1, 1, 1, 1 } } },
    },
  }
  local descGlsl = assert(graph.glsl(describedShader))
  check.ok(descGlsl:find(": Glow amount.", 1, true), "ira-shader emits property description in extern note:\n" .. descGlsl)
end)
