-- The graph panel's data model, constants, pin helpers and pure graph edits (DESIGN 6.8, 13.9).
-- Shared by the graph sidebar, menus, block builder and graph panel.

local ecs = require("ecs")
local format = require("format")
local console = require("console")

local model = {}

-- Which kinds a graph's pins have and which wires can join: the engine's own file, which the editor runs as the game does, so the
-- two never disagree (DESIGN 6.8).
local wires = assert(loadfile(ecs.plugin.folder .. "../../packages/onlr/library/wires.lua"))()
model.wires = wires

-- The type of a pin's drag: its id.
model.PIN = "onlr.pin"
-- The type of a property's drag from the properties' list: its name.
model.PROPERTY = "onlr.property"
-- the blocks of a function that it has one of each, whatever is chosen (DESIGN 13.9)
model.FIXED = { ["function.in"] = true, ["function.out"] = true }

-- A block's title has its family's colour (DESIGN 13.9): a dark shade under a dark theme's light text, and a light one under a light
-- theme's dark text, so the title reads in every theme.
local FAMILIES = {
  event = { "#8E3B3B", "#F0B4B4" },
  flow = { "#55595F", "#CDD0D4" },
  property = { "#355C8A", "#B4CCEC" },
  node = { "#2F6E6A", "#A9DCD7" },
  math = { "#4E6B3A", "#C2DDAD" },
  value = { "#3E6B5A", "#B0DCC9" },
  pattern = { "#6B5A2B", "#E6D3A3" },
  input = { "#8A5A2B", "#F0CDA8" },
  output = { "#6B4A8A", "#D6C2EC" },
  debug = { "#8A7A2B", "#EDE2A6" },
  text = { "#8A3B6E", "#EDB4D9" },
  table = { "#5E5348", "#DDD0C0" },
  call = { "#3B4A8A", "#B9C3EE" },
  ["function"] = { "#2B6B7A", "#A6DCE8" },
}
local UNKNOWN = { "#7A2E2E", "#F2B8B8" }

-- A value pin's colour by its kind, and a wire's by its output's (DESIGN 13.9); a flow pin and its wire are the theme's text.
local KINDS = {
  bool = "#E06C75", integer = "#56B6C2", number = "#98C379", string = "#E78FC4", vector = "#E5C07B", vector3 = "#D19A66",
  color = "#C678DD", image = "#E8935A", node = "#61AFEF", gradient = "#D4A5E8", curve = "#A5D4E8",
  table = "#D8CFC0", any = "#8C8C8C",
}
-- a component's pin, or another object's, as a LÖVE Source: one indigo for them all, so grey means any alone (DESIGN 13.9)
local OBJECT = "#8F8CF2"

function model.kindColor(k)
  return KINDS[k] or (k and k ~= "" and k ~= "property" and k ~= "value" and OBJECT) or KINDS.any
end

model.FLOW = "text"

-- The kinds of a graph's properties that the list offers, by the graph's kind (DESIGN 6.8).
model.PROPERTY_KINDS = {
  script = { "bool", "integer", "number", "string", "choice", "vector", "color", "curve", "image", "sound", "node", "nodeFile", "list" },
  shader = { "bool", "integer", "number", "vector", "vector3", "color", "image", "gradient", "curve" },
}

-- The kinds that the rows of an ira-script's list may be of, which the properties' list offers under Of (DESIGN 13.9).
model.ITEM_KINDS = { "bool", "integer", "number", "string", "vector", "color", "image", "sound", "node", "nodeFile" }

-- A kind of property as the lists and the menus call it, and a list of them.
function model.kindLabel(kind)
  return kind == "nodeFile" and "node file" or kind
end

function model.kindLabels(kinds)
  local labels = {}
  for i, kind in ipairs(kinds) do
    labels[i] = model.kindLabel(kind)
  end
  return labels
end

-- The kinds that name a file or a node, which in an ira-script have no default, as a script's have none (DESIGN 6.2): the inspector sets
-- them on each node. An ira-shader's image has one.
local REFERENCES = { image = true, sound = true, node = true, nodeFile = true }

function model.hasDefault(graphKind, kind)
  return kind ~= "list" and not (graphKind == "script" and REFERENCES[kind])
end

-- The width of the properties' list, in layout units, which has room for a range's two numbers beside their label.
model.LIST_WIDTH = 244
-- The room for a property's rows in it: the list's less the paddings of the list, its section and the property's own box.
model.CARD_WIDTH = model.LIST_WIDTH - 52
-- the width of a label in the properties' list, Kind and Default, so their fields start at one place
model.LABEL_WIDTH = 52
-- the kinds of property whose default does not fit beside its kind in the list, so it goes under it
model.UNDER = { color = true, gradient = true, curve = true, image = true }
-- The size of a block's picture of an ira-shader that the preview draws, in layout units, which the block shows as wide as itself
-- (DESIGN 13.9).
model.PICTURE = 96

-- The colours that a frame's menu offers, by their names, each the title bar's, which the box shows a fifth of; Grey, a frame's
-- without one, is the flow family's, which shows on the board as the theme's own bar colour would not.
model.FRAME_GREY = "#55595F"
model.FRAME_COLORS = {
  { "Grey", nil }, { "Red", "#8E3B3B" }, { "Orange", "#8A5A2B" }, { "Yellow", "#8A7A2B" }, { "Green", "#4E6B3A" }, { "Blue", "#355C8A" },
  { "Purple", "#6B4A8A" },
}

local function isLight()
  local panel = tostring(ecs.setting.get("ecs.colorPanel") or "#000000")
  local r, g, b = panel:match("^#(%x%x)(%x%x)(%x%x)")
  if not r then
    return false
  end
  return 0.2126 * tonumber(r, 16) + 0.7152 * tonumber(g, 16) + 0.0722 * tonumber(b, 16) > 128
end

function model.familyColor(family)
  local pair = FAMILIES[family] or UNKNOWN
  return isLight() and pair[2] or pair[1]
end

-- Pins

-- A pin's id names its block, its side and its name: "b3x9mz:in:a", "b3x9mz:out:result", "b3x9mz:flow:ifTrue" for a flow output, and
-- "b3x9mz:flowIn" for the flow that leads into a block. A block's input and output may share a name.
function model.pinId(block, side, name)
  return block .. ":" .. side .. (name and (":" .. name) or "")
end

---@return string block, string side, string? name
function model.parsePin(id)
  local block, side, name = tostring(id):match("^([^:]+):([^:]+):?(.*)$")
  return block, side, name ~= "" and name or nil
end

---The function of an id, and its place in the graph's list.
---@return onlr.GraphFunction?, integer?
function model.functionOf(data, id)
  for i, f in ipairs(data.functions or {}) do
    if f.id == id then
      return f, i
    end
  end
end

-- A graph's file seen from inside one of its functions (DESIGN 13.9): its blocks and frames are the function's, the rest, as its
-- properties and its functions, the file's, both to read and to write, so a change made inside goes into the function. root is
-- the file's own data, and inside the function.
local SCOPED = { blocks = true, frames = true }
function model.scoped(data, f)
  return setmetatable({}, {
    __index = function(_, k)
      if k == "root" then
        return data
      elseif k == "inside" then
        return f
      end
      if SCOPED[k] then
        return f[k]
      end
      return data[k]
    end,
    __newindex = function(_, k, v)
      if SCOPED[k] then
        f[k] = v
      else
        data[k] = v
      end
    end,
  })
end

---The block of an id, and its place in the list.
function model.blockOf(data, id)
  for i, block in ipairs(data.blocks or {}) do
    if block.id == id then
      return block, i
    end
  end
end

-- The ids that a graph has, which a new block's must not be.
function model.idsOf(data)
  -- every id of the file, its functions' and their blocks' too, so a block copied into a function or out of it keeps apart
  local root = data.root or data
  local taken = {}
  local function add(list)
    for _, item in ipairs(list or {}) do
      taken[item.id] = true
    end
  end
  add(root.blocks)
  add(root.frames)
  add(root.functions)
  for _, f in ipairs(root.functions or {}) do
    add(f.blocks)
    add(f.frames)
  end
  return taken
end

---The frame of an id, and its place in the list.
---@return onlr.GraphFrame?, integer?
function model.frameOf(data, id)
  for i, frame in ipairs(data.frames or {}) do
    if frame.id == id then
      return frame, i
    end
  end
end

-- Blocks are kept in the order of their ids (DESIGN 6.8), so a new one goes in its place and a change writes few lines.
function model.sortBlocks(data)
  table.sort(data.blocks, function(a, b)
    return tostring(a.id) < tostring(b.id)
  end)
end

-- Whether a block of a type may be added to the graph, and why not, as wires.lua says (DESIGN 6.8): an ira-script holds one block of
-- each event. A wires.lua without the rule refuses nothing.
---@return boolean ok, string? why
function model.canAdd(data, kind, types, typeName, values)
  if type(wires.canAdd) ~= "function" then
    return true
  end
  local ok, can, why = pcall(wires.canAdd, data, types, kind, typeName, values)
  if not ok then
    return true
  end
  return can ~= false, why
end

-- A call as a block keeps it: its function and its pins, without what only the editor shows of it, its doc and its pins', file,
-- line and wiki page, which change with the file and would change the graph (DESIGN 13.9); the editor looks those up in the
-- calls it knows.
local LIVE = { doc = true, line = true, source = true, wiki = true }
local function withoutDocs(value)
  if type(value) ~= "table" then
    return value
  end
  local copy = {}
  for k, v in pairs(value) do
    if k ~= "doc" then
      copy[k] = withoutDocs(v)
    end
  end
  return copy
end

function model.kept(call)
  local copy = {}
  for k, v in pairs(call) do
    if not LIVE[k] then
      copy[k] = withoutDocs(v)
    end
  end
  return copy
end

-- What a call's pin is, as its function's annotations say (DESIGN 13.9): from the calls that the editor knows now, in the
-- block's form or any other.
function model.pinDoc(call, side, name)
  if type(call) ~= "table" then
    return nil
  end
  local list = side == "in" and "inputs" or "outputs"
  local lists = { call[list] }
  for _, form in ipairs(call.forms or {}) do
    lists[#lists + 1] = form[list]
  end
  for _, pins in ipairs(lists) do
    for _, pin in ipairs(pins or {}) do
      if pin.name == name and pin.doc then
        return pin.doc
      end
    end
  end
end

-- A new block of a type at a place of the board, with its inputs' defaults as its values; gives its id.
function model.newBlock(data, typeName, t, x, y, call)
  local block = { id = format.newId(model.idsOf(data)), type = typeName, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
  -- a call's block keeps its call, its function and its pins, so the engine builds it without annotations (DESIGN 6.8)
  block.call = call and model.kept(call) or nil
  -- its inputs' defaults, and its options', the values that no pin carries, as Get Node Field's name (DESIGN 6.8)
  for _, list in ipairs({ t and t.inputs or {}, t and t.options or {} }) do
    for _, input in ipairs(list) do
      if input.default ~= nil then
        block.values = block.values or {}
        block.values[input.name] = format.copy(input.default)
      end
    end
  end
  -- a type whose option gives its pins, as an expression's names its inputs: their defaults too
  if t and t.pinsOf then
    for _, input in ipairs(wires.typeOf({ [typeName] = t }, block).inputs or {}) do
      if input.default ~= nil and (block.values or {})[input.name] == nil then
        block.values = block.values or {}
        block.values[input.name] = format.copy(input.default)
      end
    end
  end
  data.blocks[#data.blocks + 1] = block
  model.sortBlocks(data)
  return block
end

-- Joins two pins, whichever was dragged to which: an output to an input, or a flow output to a block that a flow leads into. A wire
-- to an input that has one replaces it, as a flow output's does (DESIGN 13.9).
function model.join(data, a, b)
  local blockA, sideA, nameA = model.parsePin(a)
  local blockB, sideB, nameB = model.parsePin(b)
  if sideA == "in" or sideA == "flowIn" then
    blockA, sideA, nameA, blockB, sideB, nameB = blockB, sideB, nameB, blockA, sideA, nameA
  end
  local from, to = model.blockOf(data, blockA), model.blockOf(data, blockB)
  if not from or not to then
    return
  end
  if sideA == "out" and sideB == "in" and nameA and nameB then
    to.inputs = to.inputs or {}
    to.inputs[nameB] = blockA .. "." .. nameA
    local values = to.values
    if values then
      values[nameB] = nil
      if next(values) == nil then
        to.values = nil
      end
    end
  elseif sideA == "flow" and sideB == "flowIn" and nameA then
    from.flow = from.flow or {}
    from.flow[nameA] = blockB
  end
end

-- Takes a pin's wires off (DESIGN 13.9).
function model.unwire(data, pin)
  local id, side, name = model.parsePin(pin)
  for _, block in ipairs(data.blocks) do
    local inputs, flow = block.inputs, block.flow
    if side == "in" and block.id == id and inputs and name then
      inputs[name] = nil
    elseif side == "out" and inputs and name then
      for input, from in pairs(inputs) do
        if from == id .. "." .. name then
          inputs[input] = nil
        end
      end
    elseif side == "flow" and block.id == id and flow and name then
      flow[name] = nil
    elseif side == "flowIn" and block.flow then
      for out, to in pairs(block.flow) do
        if to == id then
          block.flow[out] = nil
        end
      end
    end
    if block.inputs and next(block.inputs) == nil then
      block.inputs = nil
    end
    if block.flow and next(block.flow) == nil then
      block.flow = nil
    end
  end
end

-- Takes the wires off blocks, those that reach them and those that leave them, value wires and flows (DESIGN 13.9).
function model.disconnect(data, ids)
  for _, block in ipairs(data.blocks) do
    if ids[block.id] then
      block.inputs, block.flow = nil, nil
    end
    for input, from in pairs(block.inputs or {}) do
      if ids[tostring(from):match("^([^%.]+)")] then
        block.inputs[input] = nil
      end
    end
    for out, to in pairs(block.flow or {}) do
      if ids[to] then
        block.flow[out] = nil
      end
    end
    if block.inputs and next(block.inputs) == nil then
      block.inputs = nil
    end
    if block.flow and next(block.flow) == nil then
      block.flow = nil
    end
  end
end

-- Opens a page of LÖVE's wiki in the system's browser.
function model.openWiki(page)
  -- OpenECS opens it with SDL, so no shell reads the address
  if not ecs.app.openURL("https://love2d.org/wiki/" .. page) then
    console.add("LÖVE's wiki cannot open here.", "warn", nil, "onlr")
  end
end

-- Takes blocks out, with the wires that join them (DESIGN 13.9).
function model.removeBlocks(data, ids)
  for i = #data.blocks, 1, -1 do
    if ids[data.blocks[i].id] then
      table.remove(data.blocks, i)
    end
  end
  for _, block in ipairs(data.blocks) do
    for input, from in pairs(block.inputs or {}) do
      if ids[from:match("^([^.]*)")] then
        block.inputs[input] = nil
      end
    end
    for out, to in pairs(block.flow or {}) do
      if ids[to] then
        block.flow[out] = nil
      end
    end
    if block.inputs and next(block.inputs) == nil then
      block.inputs = nil
    end
    if block.flow and next(block.flow) == nil then
      block.flow = nil
    end
  end
end

-- Copies of blocks with new ids, moved by dx and dy: wires between copies join the copies, and wires from other blocks are left
-- behind (DESIGN 13.9). A block that the graph cannot take, as a second block of an event, is left out, and the console says why.
-- Gives the copies' ids.
function model.pasteBlocks(data, blocks, dx, dy, kind, types)
  local kept = {}
  for _, block in ipairs(blocks) do
    local can, why = true, nil
    if types and kind then
      can, why = model.canAdd(data, kind, types, block.type, block.values)
    end
    if can then
      kept[#kept + 1] = block
    else
      local t = types and types[block.type]
      console.add(("%s is left out: %s"):format(t and t.label or block.type, tostring(why)), "warn", nil, "onlr")
    end
  end
  blocks = kept
  local taken, ids, made = model.idsOf(data), {}, {}
  for _, block in ipairs(blocks) do
    ids[block.id] = format.newId(taken)
    taken[ids[block.id]] = true
  end
  for _, block in ipairs(blocks) do
    local copy = format.copy(block)
    copy.id, copy.x, copy.y = ids[block.id], (block.x or 0) + dx, (block.y or 0) + dy
    for input, from in pairs(copy.inputs or {}) do
      local source, output = from:match("^([^.]*)%.(.*)$")
      copy.inputs[input] = ids[source] and (ids[source] .. "." .. output) or nil
    end
    for out, to in pairs(copy.flow or {}) do
      copy.flow[out] = ids[to]
    end
    if copy.inputs and next(copy.inputs) == nil then
      copy.inputs = nil
    end
    if copy.flow and next(copy.flow) == nil then
      copy.flow = nil
    end
    data.blocks[#data.blocks + 1] = copy
    made[#made + 1] = copy.id
  end
  model.sortBlocks(data)
  return made
end

-- A name of a function's pin that its others do not have: the name given, else it with a number after it.
function model.freeName(list, name, except)
  local taken = {}
  for _, pin in ipairs(list or {}) do
    if pin ~= except then
      taken[pin.name] = true
    end
  end
  if not taken[name] then
    return name
  end
  local n = 2
  while taken[name .. n] do
    n = n + 1
  end
  return name .. n
end

---What holds blocks in a graph's file: the graph itself, then each of its functions. What a change does to every block of the file, as
---a property's new name does, it does in each of them, whichever the panel shows.
---@param data table the graph, or one of its functions seen by model.scoped
---@return table[] each with its blocks
function model.holders(data)
  local root = data.root or data
  local holders = { root }
  for _, f in ipairs(type(root.functions) == "table" and root.functions or {}) do
    holders[#holders + 1] = f
  end
  return holders
end

-- Each block that uses a function of a graph, in the graph and in its functions, with the list that holds it.
function model.usesOf(root, id)
  local found = {}
  for _, holder in ipairs(model.holders(root)) do
    local list = holder.blocks or {}
    for _, block in ipairs(list) do
      if block.type == "function." .. id then
        found[#found + 1] = { block = block, list = list }
      end
    end
  end
  return found
end

-- A pin of a function renamed, or taken away when to is nil: the wires and values of its Inputs or Outputs inside it and of
-- the blocks that use it follow, so nothing names a pin that is gone.
function model.renamePin(root, f, side, from, to)
  -- a table's field moved to another name, or taken away
  local function move(t)
    if t and t[from] ~= nil then
      local v = t[from]
      t[from] = nil
      if to then
        t[to] = v
      end
    end
  end
  for _, block in ipairs(f.blocks or {}) do
    if block.type == "function.out" and side == "outputs" then
      move(block.inputs)
      move(block.values)
    end
  end
  local entry
  for _, block in ipairs(f.blocks or {}) do
    entry = block.type == "function.in" and block or entry
  end
  for _, use in ipairs(model.usesOf(root, f.id)) do
    if side == "inputs" then
      move(use.block.inputs)
      move(use.block.values)
    end
  end
  -- what reads the pin: inside, the blocks fed by its Inputs; outside, the blocks fed by its uses
  local readers = {}
  if side == "inputs" and entry then
    readers[entry.id] = f.blocks
  elseif side == "outputs" then
    for _, use in ipairs(model.usesOf(root, f.id)) do
      readers[use.block.id] = use.list
    end
  end
  for _, holder in ipairs(model.holders(root)) do
    for _, block in ipairs(holder.blocks or {}) do
      for name, ref in pairs(block.inputs or {}) do
        local source, output = ref:match("^([^.]*)%.(.*)$")
        if source and readers[source] and output == from then
          block.inputs[name] = to and (source .. "." .. to) or nil
        end
      end
      if block.inputs and next(block.inputs) == nil then
        block.inputs = nil
      end
    end
  end
end

-- A function's flow turned on or off: off, the flow wires into its uses and out of them, and those of its Inputs and into its
-- Outputs, go.
function model.setFlow(root, f, on)
  f.flow = on or nil
  if on then
    return
  end
  local gone = {}
  for _, use in ipairs(model.usesOf(root, f.id)) do
    use.block.flow = nil
    gone[use.block.id] = true
  end
  for _, block in ipairs(f.blocks or {}) do
    if block.type == "function.in" then
      block.flow = nil
    elseif block.type == "function.out" then
      gone[block.id] = true
    end
  end
  for _, holder in ipairs(model.holders(root)) do
    for _, block in ipairs(holder.blocks or {}) do
      for out, to in pairs(block.flow or {}) do
        if gone[to] then
          block.flow[out] = nil
        end
      end
      if block.flow and next(block.flow) == nil then
        block.flow = nil
      end
    end
  end
end

-- A property's default by its kind, as 6.2's functions give one that is left out.
function model.defaultOf(kind)
  if kind == "bool" then
    return false
  elseif kind == "integer" or kind == "number" then
    return 0
  elseif kind == "string" then
    return ""
  elseif kind == "vector" then
    return { x = 0, y = 0 }
  elseif kind == "vector3" then
    return { x = 0, y = 0, z = 0 }
  elseif kind == "color" then
    return { 1, 1, 1, 1 }
  elseif kind == "gradient" then
    return { blend = "smooth", stops = { { position = 0, color = { 0, 0, 0, 1 } }, { position = 1, color = { 1, 1, 1, 1 } } } }
  elseif kind == "curve" then
    return { { x = 0, y = 0 }, { x = 1, y = 1 } }
  end
end

-- A property's default as its field shows it: a choice without one starts at its first word (DESIGN 6.2).
function model.shownDefault(p)
  local words = wires.choices(p)
  return p.default == nil and words and words[1] or p.default
end

-- The words that a new choice starts with, so its graph builds at once.
function model.newWords()
  return { "first", "second" }
end

-- The words that a block's input offers in place of a typed text, those of a choice (DESIGN 13.9): Set Property's value, of the choice that
-- it sets, and an Equal's other side, of the choice that a Get Property gives it. declOf gives the declaration of the property that a block
-- names, or nil.
---@param pin onlr.BlockPin
---@param declOf fun(block: table): table?
---@return string[]?
function model.wordsFor(data, types, block, pin, declOf)
  if pin.kind == "property" then
    return wires.choices(declOf(block))
  elseif pin.kind ~= "any" then
    return nil
  end
  local t = wires.typeOf(types, block)
  for _, other in ipairs(t and t.inputs or {}) do
    local id = other.kind == "any" and wires.parse(block.inputs and block.inputs[other.name])
    local from = id and model.blockOf(data, id)
    local words = from and from.type == "property.get" and wires.choices(declOf(from))
    if words then
      return words
    end
  end
end

-- A new property of a kind, named after its kind and a number that no property of the graph has, as curve1, with the kind's default.
function model.newProperty(data, kind)
  local taken = {}
  for _, p in ipairs(data.properties or {}) do
    taken[p.name] = true
  end
  local n, base = 1, kind == "vector3" and "vector" or kind
  while taken[base .. n] do
    n = n + 1
  end
  return { name = base .. n, kind = kind, default = model.defaultOf(kind), item = kind == "list" and "number" or nil,
    options = kind == "choice" and { choices = model.newWords() } or nil }
end

-- The kinds that the engine's wires.lua gives each pin of the graph, or none when it cannot tell.
function model.pinKinds(data, kind, types)
  local ok, kinds = pcall(wires.kinds, data, types, kind)
  return ok and type(kinds) == "table" and kinds or {}
end

-- Whether a wire may join two pins, whichever was dragged to which, as wires.lua says, and why not (DESIGN 6.8, 13.9).
---@return boolean ok, string? why
function model.canJoin(data, kind, types, a, b)
  local blockA, sideA, nameA = model.parsePin(a)
  local blockB, sideB, nameB = model.parsePin(b)
  if blockA == blockB then
    return false, "a block cannot be wired to itself"
  end
  if sideA == "in" or sideA == "flowIn" then
    blockA, sideA, nameA, blockB, sideB, nameB = blockB, sideB, nameB, blockA, sideA, nameA
  end
  local ok, can, why
  if sideA == "out" and sideB == "in" then
    ok, can, why = pcall(wires.canJoin, data, types, kind, blockA, nameA, blockB, nameB)
  elseif sideA == "flow" and sideB == "flowIn" then
    ok, can, why = pcall(wires.canJoin, data, types, kind, blockA, nameA, blockB, nil)
  elseif (sideA == "flow" or sideA == "flowIn") ~= (sideB == "flow" or sideB == "flowIn") then
    return false, "a flow pin joins only a flow pin, and a value pin only a value pin"
  else
    return false, "a wire joins an output to an input"
  end
  if not ok then
    return false, tostring(can)
  end
  return can == true, can ~= true and why or nil
end

-- Takes off the wires and the values of a block's pins that its type no longer gives, on the block and on the blocks that its
-- outputs fed, after an option or its call changed its pins (DESIGN 13.9); gives the names of the wires taken off.
function model.dropStale(d, b, types)
  local now = wires.typeOf(types, b)
  local has = { inputs = {}, outputs = {}, options = {} }
  for _, side in ipairs({ "inputs", "outputs", "options" }) do
    for _, pin in ipairs(now and now[side] or {}) do
      has[side][pin.name] = true
    end
  end
  local dropped = {}
  for name in pairs(b.inputs or {}) do
    if not has.inputs[name] then
      b.inputs[name] = nil
      dropped[#dropped + 1] = name
    end
  end
  for name in pairs(b.values or {}) do
    b.values[name] = (has.inputs[name] or has.options[name]) and b.values[name] or nil
  end
  for _, other in ipairs(d.blocks or {}) do
    for name, ref in pairs(other.inputs or {}) do
      local from, output = wires.parse(ref)
      if from == b.id and not has.outputs[output] then
        other.inputs[name] = nil
        dropped[#dropped + 1] = output
      end
    end
  end
  table.sort(dropped)
  return dropped
end

-- What names a call's function, whatever its pins: its code, and a method's class, the kind of its object.
function model.callKey(call)
  if type(call) ~= "table" then
    return nil
  end
  local object = call.method and type(call.inputs) == "table" and call.inputs[1] and call.inputs[1].kind or ""
  return tostring(call.code) .. "\0" .. tostring(object) .. "\0" .. tostring(call.file)
end

-- The input blocks whose value changes from one pixel to the next; the tint and the time are one value for every pixel drawn.
local VARYING = { ["input.image"] = true, ["input.uv"] = true, ["input.screen"] = true }

-- A graph's or a function's blocks, by their ids.
function model.blocksById(data)
  local byId = {}
  for _, b in ipairs(data.blocks or {}) do
    byId[b.id] = b
  end
  return byId
end

-- Whether an ira-shader's block gives a value that changes across the image: it is one of VARYING, an input of its type with no wire is
-- the drawn place, as a pattern's uv, a wire brings it such a value, or it is a function that holds such a block.
---@param data table the graph, whose functions the block may use
---@param types table<string, onlr.BlockType>
---@param byId table<string, table> the blocks beside it, by their ids
---@param block table
---@param seen table<table, true> the blocks already looked at
---@return boolean
function model.varies(data, types, byId, block, seen)
  if VARYING[block.type] then
    return true
  end
  seen[block] = true
  local wired = block.inputs or {}
  local t = wires.typeOf(types, block)
  for _, pin in ipairs(t and t.inputs or {}) do
    if not wired[pin.name] and pin.given and pin.given:match("^uv") then
      return true
    end
  end
  for _, from in pairs(wired) do
    local source = byId[tostring(from):match("^([^%.]+)")]
    if source and not seen[source] and model.varies(data, types, byId, source, seen) then
      return true
    end
  end
  for _, f in ipairs(data.functions or {}) do
    if block.type == "function." .. tostring(f.id) then
      local inside = model.blocksById(f)
      for _, b in ipairs(f.blocks or {}) do
        if not seen[b] and model.varies(data, types, inside, b, seen) then
          return true
        end
      end
    end
  end
  return false
end

-- The wires of the board, each at its end that takes one, in its output's colour.
function model.boardWires(data, kinds)
  local out = {}
  for _, block in ipairs(data.blocks or {}) do
    for input, from in pairs(block.inputs or {}) do
      local source, output = from:match("^([^.]*)%.(.*)$")
      if source then
        local k = kinds[source] and kinds[source].outputs[output] or "any"
        out[#out + 1] = { from = model.pinId(source, "out", output), to = model.pinId(block.id, "in", input), color = model.kindColor(k) }
      end
    end
    for name, to in pairs(block.flow or {}) do
      out[#out + 1] = { from = model.pinId(block.id, "flow", name), to = model.pinId(to, "flowIn"), color = model.FLOW }
    end
  end
  table.sort(out, function(a, b)
    return a.to < b.to
  end)
  return out
end

-- Whether an offer joins a dropped wire through a pin that takes any value, as Print's value or a call's of a table, not one of
-- the wire's own kind (DESIGN 13.9).
function model.takesAny(offer)
  local side, name = (offer.pin or ""):match("^:(%a+):(.+)$")
  if side ~= "in" and side ~= "out" then
    return false
  end
  local source = offer.call or offer.t
  for _, pin in ipairs(source[side == "in" and "inputs" or "outputs"] or {}) do
    if pin.name == name then
      return pin.kind == "value" or (pin.kind == "any" and not offer.t.accepts)
    end
  end
  return false
end

-- Whether a pin's kind is known, so that the offers that take any value are apart from those of its kind: not a flow pin, nor
-- one that takes any value itself.
function model.knownKind(kinds, pin)
  local id, side, name = model.parsePin(pin)
  local k = kinds[id]
  local kind = k and (side == "out" and k.outputs[name] or side == "in" and k.inputs[name])
  if kind == "any" then
    kind = k.any
  end
  return kind ~= nil and kind ~= "any" and kind ~= "value"
end

return model
