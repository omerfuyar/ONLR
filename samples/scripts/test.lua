-- Checks ira-scripts (DESIGN 6.8): a graph in ira-scripts/ is a component type, as a script is (DESIGN 6.1). Door, an
-- ira-script, and watch, a plain script that it needs, are on one node and reach each other; its events run, its branch,
-- sequence and For Each Child go as they say, a Get after a Set reads the new value, a message that node:send sends runs, and
-- debug.print prints. graph.lua gives its whole Lua, a line for each block. An error at run time and a graph that cannot be
-- built name their block; a second event and a value carried across flows are refused, with why. Delay and Every count the
-- seconds of their component's update: a Delay started again while it waits does not start over, and both wait while their
-- node is paused.
local check = require("check")
local onlr = require("onlr")
local component = require("onlr.library.component")
local graph = require("onlr.library.graph")
local wires = require("onlr.library.wires")

check.fixedTime(1 / 60)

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

check.run(function()
  local tree = onlr.tree
  check.frames(2)
  local node = assert(tree.find("Door"))
  local door, watch = node.components.door, node.components.watch
  check.ok(door ~= nil, "an ira-script is a component type, which a node file names")
  check.ok(watch ~= nil, "and the script that it needs is added to its node (DESIGN 6.6)")
  check.equal(door.speed, 4, "the node file's value of the graph's property")
  check.equal(door.open, false, "a property without a default has the kind's (DESIGN 6.2)")
  check.equal(component.type("door").properties[3].decl.options.max, 10, "a property keeps its options, as a script's")

  -- the maths of vectors and toggles, as an ira-shader's (DESIGN 6.8): a vector of 3 and 4, and a toggle that is on
  local v = assert(tree.find("Vectors")).components.vectors
  local function near(a, b, what)
    check.ok(math.abs(a - b) < 1e-6, ("%s: %s, not %s"):format(what, tostring(a), tostring(b)))
  end
  check.equal(v.length, 5, "Length of a vector")
  near(v.unit.x, 0.6, "Normalize keeps the direction at length 1")
  near(v.unit.y, 0.8, "and its y")
  near(v.angle, math.atan2(4, 3), "Angle of a vector, as atan2")
  near(v.turned.x, -4, "Rotate by a quarter turn")
  near(v.turned.y, 3, "and its y")
  near(v.dotted, 5, "Dot of a vector and its own direction is its length")
  near(v.far, math.sqrt(50), "Distance between two vectors")
  near(v.smooth, 0.5, "Smoothstep, which Lua's math lacks")
  near(v.mixed, 2.5, "Mix")
  check.equal(v.stepped, 1, "a toggle that is on into a number is 1")
  near(v.fracted, 0.75, "Fract")
  check.equal({ v.combined.x, v.combined.y }, { 4, 3 }, "Split and Combine")
  check.equal(v.counted, 3, "a toggle into Add is 1")
  check.equal({ v.idle.x, v.idle.y }, { 0, 0 }, "Normalize of a vector of length 0 stays 0")
  check.equal({ v.dotNumbers, v.lengthNumber, v.apart }, { 6, 3, 3 }, "Dot, Length and Distance of numbers")

  -- events: load, then update, each frame
  check.ok(door.loaded, "Load ran")
  check.ok(door.total > 0, "Update adds each frame's dt: " .. door.total)
  -- For Each Child: each child's posX is its index times 10
  check.equal({ tree.find("A").posX, tree.find("B").posX, tree.find("C").posX }, { 10, 20, 30 }, "For Each Child sets each child")
  -- a Get after a Set reads the new value: b is a + 1, after a was set to 1
  check.equal(door.b, 2, "a Get after a Set reads the new value")
  -- the graph reads the script's property, and the script the graph's
  check.equal(door.fromScript, 7, "Get Component reads the script's property")
  watch.calls = 9
  check.frames(1)
  check.equal(door.fromScript, 9, "each time")
  check.equal(watch.sawOpen, false, "the script reads the graph's property")

  -- Key Pressed: a branch by the key; another key is sent to the node, whose script gets it
  love.event.push("keypressed", "q", "q", false)
  check.frames(2)
  check.equal(door.open, false, "q does not open the door")
  check.equal(watch.lastKey, "q", "Send calls the script's function with the key")
  love.event.push("keypressed", "e", "e", false)
  check.frames(2)
  check.equal(door.open, true, "e opens it")
  check.equal(watch.sawOpen, true, "which the script sees")

  -- Message: node:send runs it, with its argument; debug.print prints it
  local printed = {}
  local print = _G.print
  _G.print = function(...)
    printed[#printed + 1] = table.concat({ tostring(...) }, " ")
  end
  node:send("ping", 3)
  _G.print = print
  check.equal(door.pinged, 3, "a Message block is the function that node:send names")
  check.equal(printed, { "3" }, "Print prints its value")

  -- Delay and Every (DESIGN 6.8): timers' Message wait waits a second, then adds 1 to fired; its Every adds 1 to ticks each
  -- half second. The frames are of a fixed 1/60 s.
  local timer, paused = assert(tree.find("Timer")), assert(tree.find("Paused"))
  local t, p = timer.components.timers, paused.components.timers
  local ticks = t.ticks
  for _ = 1, 40 do
    if t.ticks ~= ticks then
      break
    end
    check.frames(1)
  end
  ticks = t.ticks
  check.ok(ticks > 0, "Every runs")
  check.frames(29)
  check.equal(t.ticks, ticks, "Every waits its half second")
  check.frames(1)
  check.equal(t.ticks, ticks + 1, "then runs again")

  timer:send("wait")
  paused:send("wait")
  check.frames(30)
  timer:send("wait")
  paused:setPaused(true)
  local pausedTicks = p.ticks
  check.frames(28)
  check.equal(t.fired, 0, "a Delay waits")
  check.frames(4)
  check.equal(t.fired, 1, "a Delay goes on after its seconds")
  check.frames(40)
  check.equal(t.fired, 1, "started again while it waits, it does not start over: it went on once, at the first one's second")
  check.equal(p.fired, 0, "a paused node's Delay waits")
  check.equal(p.ticks, pausedTicks, "and so does its Every")
  paused:setPaused(false)
  check.frames(26)
  check.equal(p.fired, 0, "resumed, the Delay waits what was left of its second")
  check.frames(8)
  check.equal(p.fired, 1, "then goes on")
  check.ok(p.ticks > pausedTicks, "and Every runs again")
  timer:send("wait")
  check.frames(62)
  check.equal(t.fired, 2, "a Delay started after it went on waits again")
  timer:send("wait")
  t:setEnabled(false)
  check.frames(62)
  check.equal(t.fired, 2, "a Delay of a component that is off waits")
  t:setEnabled(true)
  check.frames(62)
  check.equal(t.fired, 3, "and goes on when it is on again")

  -- the whole Lua, as Copy as Lua script writes it: the type, a line for each block, each with its block
  local g = graph.read("ira-scripts/door.lua")
  -- a text of several lines stays on one, so each line after it still names its block
  g.description = "Opens a door.\nSlowly."
  local source, lines = graph.lua(g, "door")
  check.ok(source, "the ira-script builds: " .. tostring(type(lines) == "table" and lines.message))
  local text = {}
  for line in tostring(source):gmatch("([^\n]*)\n") do
    text[#text + 1] = line
  end
  local function lineOf(wanted)
    for i, line in ipairs(text) do
      if line == wanted then
        return i
      end
    end
  end
  for _, expected in ipairs({
    { 'local onlr = require("onlr")' },
    { "---@class door : onlr.Component" },
    { "local Door = {}" },
    { 'Door.speed = onlr.property.number(2, { description = "A property with its options, as a script declares it", max = 10, min = 0 })' },
    { "Door.fromScript = onlr.property.integer(0)" },
    { 'Door.needs = { "watch" }' },
    { "function Door:load()", "ld0000" },
    { "  self.loaded = true", "sl0000" },
    { "function Door:update(dt)", "up0000" },
    { "  for index, child in ipairs(self.node:getChildren()) do", "fe0000" },
    { "    local multiply = index * 10", "mu0000" },
    { "    child.posX = multiply", "ns0000" },
    { "  do", "st0001" },
    { "    local total = self.total", "gt0001" },
    { "    local add = total + dt", "ad0000" },
    { "    self.total = add", "st0001" },
    { "  self.a = 1", "sa0000" },
    { "    local a = self.a", "ga0000" },
    { "    local add2 = a + 1", "ad0001" },
    { "  local watch = self.node.components.watch", "gc0000" },
    { "  local calls = watch.calls", "gw0000" },
    { "  self.fromScript = calls", "sf0000" },
    { "function Door:keypressed(key, scancode, isrepeat)", "kp0000" },
    { '  local equal = key == "e"', "eq0000" },
    { "  if equal then", "br0000" },
    { '    self.node:send("pressed", key)', "sn0000" },
    { "function Door:ping(value)", "ms0000" },
    { "  print(value)", "pr0000" },
    { "return Door" },
  }) do
    local at = lineOf(expected[1])
    check.ok(at, "the Lua holds " .. expected[1] .. "\n" .. tostring(source))
    check.equal(at and lines[at], expected[2], "the block of " .. expected[1])
  end
  check.ok(lineOf("    local a = self.a") > lineOf("  self.a = 1"), "a Get is built after the Set before it")

  -- Delay and Every build into the type's update, which counts each frame's dt, Every's before Delay's, as the list orders
  -- them; a Delay keeps its done as a function of the component
  local timersSource, timersLines = graph.lua(graph.read("ira-scripts/timers.lua"), "timers")
  local timersText = {}
  for line in tostring(timersSource):gmatch("([^\n]*)\n") do
    timersText[#timersText + 1] = line
  end
  local function timersLine(wanted)
    for i, line in ipairs(timersText) do
      if line == wanted then
        return i
      end
    end
  end
  for _, expected in ipairs({
    { "function Timers:update(dt)" },
    { "  self._every_ev0000 = (self._every_ev0000 or 0) + dt", "ev0000" },
    { "  if self._delay_dl0000 then", "dl0000" },
    { "function Timers:wait()", "ms0000" },
    { "  if not self._delay_dl0000 then", "dl0000" },
    { "    self._delay_dl0000.done = function()", "dl0000" },
    { "      self.fired = add", "st0000" },
  }) do
    local at = timersLine(expected[1])
    check.ok(at, "the Lua holds " .. expected[1] .. "\n" .. tostring(timersSource))
    check.equal(at and timersLines[at], expected[2], "the block of " .. expected[1])
  end
  local clash = copy(graph.read("ira-scripts/timers.lua"))
  for _, b in ipairs(clash.blocks) do
    if b.id == "ms0000" then
      b.values.name = "update"
    end
  end
  local none, why3 = graph.lua(clash)
  check.equal({ none, why3 and why3.block }, { nil, "ms0000" }, "a Message named update beside a Delay is refused: "
    .. tostring(why3 and why3.message))
  check.ok(timersLine("  self._every_ev0000 = (self._every_ev0000 or 0) + dt") < timersLine("  if self._delay_dl0000 then"),
    "Every's tick before Delay's")

  -- an error at run time names the graph's file and its block
  local lonely = assert(tree.find("Lonely"))
  local ok, err = pcall(lonely.send, lonely, "explode")
  check.ok(not ok, "a Set of the component of a node without it fails")
  local path, block = graph.errorBlock(tostring(err))
  check.equal({ path, block }, { "ira-scripts/broken.lua", "s3tc00" }, "its error names the graph and the block: " .. tostring(err))
  check.ok(graph.explain(tostring(err)):find("^ira%-scripts/broken%.lua: block s3tc00: "), "explain gives it so: "
    .. graph.explain(tostring(err)))
  check.equal(graph.blockAt("ira-scripts/broken.lua", 1), nil, "the type's own lines name no block")
  -- the error screen names the block as the graph panel's Find lists it, and the node (DESIGN 8.1)
  local _, shown = xpcall(function() lonely:send("explode") end, onlr.errors.explain)
  check.ok(tostring(shown):find("^ira%-scripts/broken%.lua: Set Property open %(block s3tc00%), on the node Lonely: attempt to index"),
    "the error screen's text: " .. tostring(shown))
  -- an error in a function that a block calls keeps its place, and the block follows
  local spawner = tree.newNode("Spawner")
  spawner:addComponent("spawner")
  _, shown = xpcall(function() spawner:send("explode") end, onlr.errors.explain)
  check.ok(tostring(shown):find("^shared/bats%.lua:%d+: nodes/none%.lua holds no bat\n%(ira%-scripts/spawner%.lua: bats%.spawn %(block spwn00%), on the node Spawner%)$"),
    "and of a function that a block calls: " .. tostring(shown))
  _, shown = xpcall(function() component.type("badwire") end, onlr.errors.explain)
  check.ok(tostring(shown):find("^ira%-scripts/badwire%.lua: [%w ]+ %(block st0000%): the graph has no property gone$"),
    "and of a graph that cannot be built: " .. tostring(shown))

  -- a graph that cannot be built is an error that names its block
  check.fails(function()
    component.type("badwire")
  end, "ira-scripts/badwire.lua: block st0000: the graph has no property gone", "a graph that cannot be built names its block")
  check.equal({ graph.errorBlock("ira-scripts/badwire.lua: block st0000: the graph has no property gone") },
    { "ira-scripts/badwire.lua", "st0000" }, "errorBlock reads such an error too")

  -- the refusals (DESIGN 6.8)
  local types = graph.types()
  check.equal(types["event.update"].flowOuts, { "out" }, "an event leads on by out")
  check.equal(types["event.keypressed"].outputs[1], { name = "key", kind = "string" }, "Key Pressed gives the key")
  check.equal(types["flow.forEach"].scope, "do", "For Each Child's values reach its do")
  check.ok(types["event.update"].order < types["flow.branch"].order and types["flow.branch"].order < types["property.get"].order,
    "the events come first in the list, then the flows")
  local ok2, why = wires.canAdd(g, types, "script", "event.update")
  check.equal({ ok2, why }, { false, "an ira-script has one Update block: a Sequence after it runs two jobs" },
    "a second Update is refused, with why")
  check.ok(wires.canAdd(g, types, "script", "event.message", { name = "other" }), "a Message of another name is added")
  check.ok(not wires.canAdd(g, types, "script", "event.message", { name = "ping" }), "of the same name it is not")
  check.ok(wires.canAdd(g, types, "script", "event.message"), "nor one that names none yet")
  local timersGraph = graph.read("ira-scripts/timers.lua")
  check.ok(wires.canAdd(timersGraph, types, "script", "event.every"), "a graph holds many Every blocks, each its own count")
  local twice = copy(g)
  twice.blocks[#twice.blocks + 1] = { id = "up0001", type = "event.update", x = 0, y = 0 }
  local problem = wires.check(twice, types, "script")[1]
  check.equal(problem and problem.block, "up0001", "a graph with two Update blocks names the second: "
    .. tostring(problem and problem.message))

  -- a value that an event gives reaches only its own flow
  ok2, why = wires.canJoin(g, types, "script", "kp0000", "key", "pr0000", "value")
  check.equal({ ok2, why }, { false, "key is given by Key Pressed, and Message ping runs apart from it" },
    "a wire from Key Pressed's key into Message's flow is refused, with why")
  local through = copy(g)
  through.blocks[#through.blocks + 1] = { id = "eq0001", type = "math.equal", x = 0, y = 0, inputs = { a = "kp0000.key" } }
  through.blocks[#through.blocks + 1] = { id = "pr0001", type = "debug.print", x = 0, y = 0 }
  for _, b in ipairs(through.blocks) do
    if b.id == "sf0000" then
      b.flow = { out = "pr0001" }
    end
  end
  ok2, why = wires.canJoin(through, types, "script", "eq0001", "result", "pr0001", "value")
  check.equal(why, "key is given by Key Pressed, and Update runs apart from it", "also through a block without flow")
  check.ok(wires.canJoin(g, types, "script", "kp0000", "key", "sn0000", "key"), "a wire in its own flow joins")
  ok2, why = wires.canJoin(g, types, "script", "fe0000", "index", "sb0000", "value")
  check.equal(why, "index is given by For Each Child, and Update runs apart from it",
    "For Each Child's values reach only its do")
  -- a flow wire that would run a block apart from the value it needs is refused too
  ok2, why = wires.canJoin(g, types, "script", "ld0000", "out", "sn0000")
  check.equal(why, "key is given by Key Pressed, and Load runs apart from it", "a flow wire that carries a value away")
  ok2, why = wires.canJoin(g, types, "script", "sa0000", "out", "sq0000")
  check.equal(why, "the flow would make a loop", "a flow wire that makes a loop")
  local across = copy(g)
  for _, b in ipairs(across.blocks) do
    if b.id == "pr0000" then
      b.inputs.value = "kp0000.key"
    end
  end
  local nothing, problem2 = graph.lua(across)
  check.equal(nothing, nil, "a graph with a value across flows does not build")
  check.equal(problem2 and problem2.block, "pr0000", "and names the block: " .. tostring(problem2 and problem2.message))
end)
