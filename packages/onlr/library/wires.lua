-- The kinds of a graph's pins, and which wires can join them (DESIGN 6.8). The engine's graph.lua builds with it, and the
-- editor's graph panel colours its pins and accepts or refuses a dropped wire with it, so the two never disagree. It requires
-- nothing, so the editor loads it from ONLR's own engine, as it does instances.lua. It reads the types of blocks as data: it
-- needs none of their build functions.

local wires = {}

---A pin of a type of block: an input with the default that a new block's field holds, or an output (DESIGN 6.8).
---@class onlr.BlockPin
---@field name string
---@field kind string a kind of pin (wires.KINDS), "any", which the block's wires decide, or "property", the kind of the property that the block names
---@field default any? an input's: what its field holds in a new block

---A type of block, as data (DESIGN 6.8): what graph.types gives, and what a family's file gives besides its build.
---@class onlr.BlockType
---@field name string its full name, such as "math.add", which graph.types gives; a family's file gives its own, "add"
---@field family string? such as "math": graph.types gives it, and a family's file leaves it out
---@field label string what the list of blocks and the block's title show, such as "Add"
---@field graphs string[] the kinds of graph that offer it: "script", "shader", or both
---@field inputs onlr.BlockPin[] its value inputs, in order
---@field outputs onlr.BlockPin[] its value outputs, in order
---@field accepts string[]? the kinds that its any pins take; every kind of the graph when left out
---@field property boolean? the block names one of the graph's properties, in its values' name, whose kind its "property" pins have
---@field result boolean? the block is the graph's result, as an ira-shader's output: a graph has one, and wires.check names a second
---@field declares string? an ira-shader's: a declaration outside effect that its code needs, once, as time's extern
---@field flowIn boolean? a flow leads into it; an ira-script's only
---@field flowOuts string[]? its flow outputs' names, in order; an ira-script's only
---@field order integer? its place in the list of blocks, after every type of the families before its own: graph.types gives it
---@field build? fun(ctx: onlr.BlockBuild): string|table<string, string> a family's file's only: the code of its output, or of each output by its name

---What a type's build gets (DESIGN 6.8).
---@class onlr.BlockBuild
---@field inputs table<string, string> each input's code, by its name: a local's name, a property, or a literal, which an operator takes as it is
---@field any string the kind of the block's any pins, "number" while no wire decides it
---@field graph "script"|"shader" the kind of graph, so the code is Lua or GLSL
---@field values table the block's values, such as the name of the property that it names
---@field property table? the property that the block names, from the graph's properties
---@field part fun(name: string, i: integer): string in an ira-script, the code of an input's i-th number: a vector's x or y, or a colour's place

---The kinds of one block's pins, as its wires decide them.
---@class onlr.BlockKinds
---@field any string the kind of its any pins: one of the graph's kinds, or "any" while no wire decides it
---@field inputs table<string, string> each value input's kind, by its name
---@field outputs table<string, string> each value output's kind, by its name

---A problem of a graph: the block that it is about, and what it is.
---@class onlr.GraphError
---@field block string? the block's id; nil when the graph as a whole is wrong
---@field message string

---The kinds that the value pins of each kind of graph may have, in the order that the editor offers them (DESIGN 6.8). A
---property of another kind, such as a sound, gives a block's pin its own kind, which joins only a pin of the same.
wires.KINDS = {
  script = { "bool", "integer", "number", "string", "vector", "color", "image", "node" },
  shader = { "number", "vector", "vector3", "color" },
}

-- The kinds that meet in an ira-shader, by their numbers: a number and the vectors of any size (DESIGN 6.8).
local SIZES = { number = 1, vector = 2, vector3 = 3, color = 4 }

-- The kind of a pin that gets a property's value, by the property's kind (DESIGN 6.2): a choice is its chosen text, and a
-- file and a node file their paths. In an ira-shader an integer is a float, as GLSL's numbers are.
local function propertyKind(kind, graphKind)
  if kind == "choice" or kind == "file" or kind == "nodeFile" then
    return "string"
  elseif kind == "integer" and graphKind == "shader" then
    return "number"
  end
  return kind
end

local function contains(list, value)
  for _, item in ipairs(list or {}) do
    if item == value then
      return true
    end
  end
  return false
end

---Reads where a wire comes from, as a block's inputs write it: "c4k8wd.result" is the block c4k8wd and its output result.
---@param ref any
---@return string? block
---@return string? output
function wires.parse(ref)
  if type(ref) ~= "string" then
    return nil
  end
  return ref:match("^([^%.]+)%.(.+)$")
end

-- The blocks of a graph by their ids.
local function index(graph)
  local byId = {}
  for _, block in ipairs(graph.blocks or {}) do
    if type(block.id) == "string" then
      byId[block.id] = block
    end
  end
  return byId
end

local function pinOf(pins, name)
  for _, pin in ipairs(pins or {}) do
    if pin.name == name then
      return pin
    end
  end
end

-- The property that a block names, from the graph's properties.
local function propertyOf(graph, block)
  local name = block.values and block.values.name
  for _, p in ipairs(graph.properties or {}) do
    if p.name == name then
      return p
    end
  end
end

---Whether an output of one kind joins an input of another: the same kind, an integer into a number, and in an ira-shader a
---number and the vectors of any size (DESIGN 6.8). Neither kind is "any": wires.canJoin weighs those.
---@param from string the output's kind
---@param to string the input's kind
---@param graphKind "script"|"shader"
---@return boolean
function wires.meet(from, to, graphKind)
  if from == "none" or to == "none" then
    return false
  end
  if from == to or (from == "integer" and to == "number") then
    return true
  end
  return graphKind == "shader" and SIZES[from] ~= nil and SIZES[to] ~= nil
end

-- The kinds that a type's any pins may take in a kind of graph: its accepts, in the order of the graph's kinds.
local function accepted(t, graphKind)
  local out = {}
  for _, kind in ipairs(wires.KINDS[graphKind] or {}) do
    if not t.accepts or contains(t.accepts, kind) then
      out[#out + 1] = kind
    end
  end
  return out
end

local function hasAny(t)
  for _, list in ipairs({ t.inputs or {}, t.outputs or {} }) do
    for _, pin in ipairs(list) do
      if pin.kind == "any" then
        return true
      end
    end
  end
  return false
end

-- The kind that two kinds which an any block's inputs give make together: an integer and a number make a number, and in an
-- ira-shader the larger of two sizes of vector. Nil when they do not go together, so the first stays and its wire is refused.
local function together(a, b, graphKind)
  if a == b then
    return a
  elseif (a == "integer" and b == "number") or (a == "number" and b == "integer") then
    return "number"
  elseif graphKind == "shader" and SIZES[a] and SIZES[b] then
    return SIZES[a] >= SIZES[b] and a or b
  end
end

-- The kind among those that a block takes that a wire's kind gives it: the kind itself, or a number for an integer. Nil when
-- the block does not take it, so the wire is weighed as one that meets the block's kind, as an ira-shader's sizes meet.
local function fit(kind, allowed)
  if contains(allowed, kind) then
    return kind
  elseif kind == "integer" and contains(allowed, "number") then
    return "number"
  end
end

-- Resolves the kinds of every block's pins (wires.kinds), on a graph and its index.
local function resolve(graph, byId, types, graphKind)
  ---@type table<string, onlr.BlockKinds>
  local kinds = {}
  local open = {} -- the blocks whose any pins no wire has decided yet, in the graph's order
  for _, block in ipairs(graph.blocks or {}) do
    local t = types[block.type]
    if t and type(block.id) == "string" then
      local k = { any = "any", inputs = {}, outputs = {} }
      local property = t.property and propertyOf(graph, block)
      local propKind = property and propertyKind(property.kind, graphKind) or "none"
      for _, list in ipairs({ { t.inputs, k.inputs }, { t.outputs, k.outputs } }) do
        for _, pin in ipairs(list[1] or {}) do
          list[2][pin.name] = pin.kind == "property" and propKind or pin.kind
        end
      end
      kinds[block.id] = k
      if hasAny(t) then
        open[#open + 1] = block
      end
    end
  end

  local function outputKind(ref)
    local id, name = wires.parse(ref)
    local k = id and kinds[id]
    if not k then
      return nil
    end
    local kind = k.outputs[name]
    if kind == "any" then
      kind = k.any
    end
    return kind ~= "any" and kind ~= "none" and kind or nil
  end

  -- what the wires into a block's any inputs give it
  local function forward(block, t)
    local allowed = accepted(t, graphKind)
    local found
    for _, pin in ipairs(t.inputs or {}) do
      if pin.kind == "any" then
        local kind = outputKind(block.inputs and block.inputs[pin.name])
        kind = kind and fit(kind, allowed)
        if kind then
          found = found and (together(found, kind, graphKind) or found) or kind
        end
      end
    end
    return found
  end

  -- what the inputs that a block's any outputs feed give it: the first, by the graph's order and the inputs' order
  local function backward(block, t)
    local allowed = accepted(t, graphKind)
    for _, other in ipairs(graph.blocks or {}) do
      local ot = types[other.type]
      for _, pin in ipairs(ot and ot.inputs or {}) do
        local id, name = wires.parse(other.inputs and other.inputs[pin.name])
        local out = id == block.id and pinOf(t.outputs, name)
        if out and out.kind == "any" then
          local kind = kinds[other.id].inputs[pin.name]
          if kind == "any" then
            kind = kinds[other.id].any
          end
          local fitted = kind ~= "any" and fit(kind, allowed)
          if fitted then
            return fitted
          end
        end
      end
    end
  end

  local function settle(block, kind)
    local k = kinds[block.id]
    k.any = kind
    for _, list in ipairs({ k.inputs, k.outputs }) do
      for name, pinKind in pairs(list) do
        if pinKind == "any" then
          list[name] = kind
        end
      end
    end
  end

  -- each block is decided once: from its inputs while any is, else from what it feeds, one block at a time, so a block
  -- that feeds another decides it before what that one feeds can
  while true do
    local changed = false
    for _, block in ipairs(open) do
      if kinds[block.id].any == "any" then
        local kind = forward(block, types[block.type])
        if kind then
          settle(block, kind)
          changed = true
        end
      end
    end
    if not changed then
      for _, block in ipairs(open) do
        if kinds[block.id].any == "any" then
          local kind = backward(block, types[block.type])
          if kind then
            settle(block, kind)
            changed = true
            break
          end
        end
      end
    end
    if not changed then
      break
    end
  end
  return kinds
end

---Gives the kind of every value pin of a graph's blocks, with their any pins decided together by their wires (DESIGN 6.8): a
---block takes the kinds that the wires into its any inputs give, an integer and a number together making a number, and in an
---ira-shader the largest vector; a block that no input decides takes the kind of the first input that it feeds. A pin whose
---block names no property of the graph is "none", which joins nothing. A block of a type that is not known has no entry.
---@param graph onlr.Graph
---@param types table<string, onlr.BlockType> by their full names
---@param graphKind "script"|"shader"
---@return table<string, onlr.BlockKinds> by the blocks' ids
function wires.kinds(graph, types, graphKind)
  return resolve(graph, index(graph), types, graphKind)
end

---The kinds that a block's any pins may take: the one that its wires decided, or, while they are any, every kind that its
---type accepts in the graph's kind. Empty for a block of a type that is not known.
---@param graph onlr.Graph
---@param types table<string, onlr.BlockType>
---@param graphKind "script"|"shader"
---@param id string the block's id
---@param kinds table<string, onlr.BlockKinds>? what wires.kinds gave, when the caller has it
---@return string[]
function wires.allowed(graph, types, graphKind, id, kinds)
  kinds = kinds or wires.kinds(graph, types, graphKind)
  local block = index(graph)[id]
  local t = block and types[block.type]
  if not t then
    return {}
  end
  local k = kinds[id]
  if k and k.any ~= "any" then
    return { k.any }
  end
  return accepted(t, graphKind)
end

-- Whether an output and an input can meet, each "any" weighed by what its block may still take.
local function pinsMeet(fromKind, fromAllowed, toKind, toAllowed, graphKind)
  local froms = fromKind == "any" and fromAllowed or { fromKind }
  local tos = toKind == "any" and toAllowed or { toKind }
  for _, a in ipairs(froms) do
    for _, b in ipairs(tos) do
      if wires.meet(a, b, graphKind) then
        return true
      end
    end
  end
  return false
end

local function article(kind)
  return (kind:match("^[aeiou]") and "an " or "a ") .. kind
end

-- Why the wire into a block's input cannot join, or nil when it can: its kinds are from resolve.
local function wireProblem(graph, byId, types, graphKind, kinds, block, pinName)
  local t = types[block.type]
  local ref = block.inputs[pinName]
  local id, out = wires.parse(ref)
  local from = id and byId[id]
  if not from then
    return ("input %s: no block %s feeds it"):format(pinName, tostring(id or ref))
  end
  local ft = types[from.type]
  if not ft then
    return nil -- the feeding block's own problem
  end
  if not pinOf(ft.outputs, out) then
    return ("input %s: %s has no output %s"):format(pinName, ft.label or from.type, tostring(out))
  end
  ---@cast id string
  ---@cast out string
  local fk = kinds[id].outputs[out]
  local tk = kinds[block.id].inputs[pinName]
  if fk == "none" or tk == "none" then
    return ("input %s: a block that names no property of the graph joins nothing"):format(pinName)
  end
  if not pinsMeet(fk, wires.allowed(graph, types, graphKind, id, kinds), tk, wires.allowed(graph, types, graphKind, block.id, kinds), graphKind) then
    local fromShown = fk == "any" and "a value" or article(fk)
    local toShown = tk == "any" and table.concat(wires.allowed(graph, types, graphKind, block.id, kinds), ", ") or tk
    return ("input %s: %s cannot join %s, which takes %s"):format(pinName, fromShown, t.label or block.type, toShown)
  end
end

-- Whether a block depends on another through the wires into its inputs, there or further up.
local function feeds(byId, from, to, seen)
  if from == to then
    return true
  end
  seen = seen or {}
  local block = byId[to]
  if not block or seen[to] then
    return false
  end
  seen[to] = true
  for _, ref in pairs(block.inputs or {}) do
    local id = wires.parse(ref)
    if id and feeds(byId, from, id, seen) then
      return true
    end
  end
  return false
end

---Says whether a wire can join an output to an input, and why not (DESIGN 6.8, 13.9), as the graph would be with it: a wire to
---an input that has one replaces it. A value wire joins pins whose kinds meet (wires.meet), an any pin to a kind that its
---block may take, and leaves every other wire joinable, makes no loop, and does not join a block to itself. A flow wire, whose
---input is nil, joins a flow output of an ira-script's block to a block that a flow leads into.
---@param graph onlr.Graph
---@param types table<string, onlr.BlockType>
---@param graphKind "script"|"shader"
---@param fromId string the block of the output
---@param output string the output's name: a value output's, or a flow output's
---@param toId string the block of the input
---@param input string? the value input's name, or nil for the flow that leads into the block
---@return boolean ok
---@return string? why what the editor shows when it refuses the wire
function wires.canJoin(graph, types, graphKind, fromId, output, toId, input)
  local byId = index(graph)
  local from, to = byId[fromId], byId[toId]
  if not from or not to then
    return false, "no block " .. tostring(not from and fromId or toId)
  end
  local ft, tt = types[from.type], types[to.type]
  if not ft or not tt then
    return false, "no type of block " .. tostring(not ft and from.type or to.type)
  end

  if input == nil then
    if graphKind ~= "script" then
      return false, "only an ira-script has flow"
    elseif not contains(ft.flowOuts, output) then
      return false, ("%s has no flow output %s"):format(ft.label, tostring(output))
    elseif not tt.flowIn then
      return false, ("no flow leads into %s"):format(tt.label)
    end
    return true
  end

  if not pinOf(ft.outputs, output) then
    return false, ("%s has no output %s"):format(ft.label, tostring(output))
  elseif not pinOf(tt.inputs, input) then
    return false, ("%s has no input %s"):format(tt.label, tostring(input))
  elseif fromId == toId then
    return false, "a block cannot feed itself"
  elseif feeds(byId, toId, fromId) then
    return false, "the wire would make a loop"
  end

  -- the graph as it would be: the same blocks, but the input's new wire
  local before = resolve(graph, byId, types, graphKind)
  local trial = { properties = graph.properties, blocks = {} }
  local joined
  for i, block in ipairs(graph.blocks or {}) do
    if block == to then
      joined = {}
      for k, v in pairs(block) do
        joined[k] = v
      end
      joined.inputs = {}
      for k, v in pairs(block.inputs or {}) do
        joined.inputs[k] = v
      end
      joined.inputs[input] = fromId .. "." .. output
      trial.blocks[i] = joined
    else
      trial.blocks[i] = block
    end
  end
  local trialById = index(trial)
  local after = resolve(trial, trialById, types, graphKind)
  local why = wireProblem(trial, trialById, types, graphKind, after, joined, input)
  if why then
    return false, why
  end
  -- every other wire that could join still can: a block that the new wire decides may no longer take what it fed
  for _, block in ipairs(trial.blocks) do
    for name in pairs(block.inputs or {}) do
      if not (block == joined and name == input) and types[block.type]
        and not wireProblem(graph, byId, types, graphKind, before, byId[block.id], name) then
        if wireProblem(trial, trialById, types, graphKind, after, block, name) then
          local id, out = wires.parse(block.inputs[name])
          return false, ("%s would then give %s, which %s's input %s cannot take"):format(
            types[trialById[id].type].label, article(after[id].outputs[out]), types[block.type].label, name)
        end
      end
    end
  end
  return true
end

---Every problem of a graph that keeps it from being built (DESIGN 6.8), each naming its block: a type that is not known, or
---that the graph's kind does not offer, a second block of a type that is the graph's result, as an ira-shader's output, a
---property that a block names and the graph lacks, a wire from a block or an output
---that is not there, one whose kinds cannot meet, a loop of wires, and a flow wire that cannot join.
---@param graph onlr.Graph
---@param types table<string, onlr.BlockType>
---@param graphKind "script"|"shader"
---@return onlr.GraphError[] in the graph's order of blocks
function wires.check(graph, types, graphKind)
  local problems = {}
  local function say(id, message)
    problems[#problems + 1] = { block = id, message = message }
  end
  local byId = index(graph)
  local result
  for _, block in ipairs(graph.blocks or {}) do
    local t = types[block.type]
    if type(block.id) ~= "string" then
      say(nil, "a block has no id")
    elseif not t then
      say(block.id, "no type of block " .. tostring(block.type))
    elseif not contains(t.graphs, graphKind) then
      say(block.id, ("%s is not a block of an ira-%s"):format(block.type, graphKind))
    elseif t.result and result then
      say(block.id, ("an ira-%s has one %s block, and %s is another"):format(graphKind, t.label, block.id))
    elseif t.property and not propertyOf(graph, block) then
      local name = block.values and block.values.name
      say(block.id, name and ("the graph has no property " .. tostring(name)) or (t.label or block.type) .. " names no property")
    end
    result = result or (t and t.result and block.id)
  end
  if problems[1] then
    return problems
  end

  local kinds = resolve(graph, byId, types, graphKind)
  for _, block in ipairs(graph.blocks) do
    local t = types[block.type]
    for _, pin in ipairs(t.inputs or {}) do
      if block.inputs and block.inputs[pin.name] ~= nil then
        local why = wireProblem(graph, byId, types, graphKind, kinds, block, pin.name)
        if why then
          say(block.id, why)
        end
      end
    end
    for name in pairs(block.inputs or {}) do
      if not pinOf(t.inputs, name) then
        say(block.id, ("%s has no input %s"):format(t.label, tostring(name)))
      end
    end
    for name, to in pairs(block.flow or {}) do
      local ok, why = wires.canJoin(graph, types, graphKind, block.id, name, to)
      if not ok then
        say(block.id, why)
      end
    end
  end

  -- a loop of wires: a block that, through its inputs, feeds itself
  local state = {}
  local function visit(id)
    state[id] = "walking"
    for _, ref in pairs(byId[id].inputs or {}) do
      local from = wires.parse(ref)
      if from and byId[from] then
        if state[from] == "walking" then
          return from
        elseif not state[from] then
          local found = visit(from)
          if found then
            return found
          end
        end
      end
    end
    state[id] = "done"
  end
  for _, block in ipairs(graph.blocks) do
    if not state[block.id] then
      local found = visit(block.id)
      if found then
        say(found, "a loop of wires: the block feeds itself through others")
        break
      end
    end
  end
  return problems
end

return wires
