-- The graph panel (DESIGN 13.9): one graph of the project (DESIGN 6.8), an ira-script or an ira-shader by its folder, drawn with ui's
-- board (OpenECS-std DESIGN 5, Boards). The panel keeps the chosen blocks; the graph's file keeps the blocks, their places, their wires
-- and their values, and every change of it is a record of the project's history (DESIGN 13.6). ui gives the moves, the choices and the
-- dropped wires.

local ecs = require("ecs")
local ui = require("ui")
local project = require("project")
local format = require("format")
local nodeview = require("nodeview")
local calls = require("calls")
local runners = require("runners")
local draw = require("draw")
local ffi = require("ffi")
local buffer = require("string.buffer")
local console = require("console")
local fs = require("fs")
local shared = require("shared")
local fields = require("fields")
local STYLES = ui.styles()

-- Which kinds a graph's pins have and which wires can join: the engine's own file, which the editor runs as the game does, so the
-- two never disagree (DESIGN 6.8).
local wires = assert(loadfile(ecs.plugin.folder .. "../../packages/onlr/library/wires.lua"))()


-- The type of a pin's drag: its id.
local PIN = "onlr.pin"
-- The type of a property's drag from the properties' list: its name.
local PROPERTY = "onlr.property"

-- the functions of a graph and the view of its file inside one, below, which Graph:graph uses before them
local functionOf, scoped, pinKinds
-- the blocks of a function that it has one of each, whatever is chosen (DESIGN 13.9)
local FIXED = { ["function.in"] = true, ["function.out"] = true }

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

local function kindColor(k)
  return KINDS[k] or (k and k ~= "" and k ~= "property" and k ~= "value" and OBJECT) or KINDS.any
end
local FLOW = "text"

-- The kinds of a graph's properties that the list offers, by the graph's kind (DESIGN 6.8).
local PROPERTY_KINDS = {
  script = { "bool", "integer", "number", "string", "vector", "color", "curve", "list" },
  shader = { "bool", "integer", "number", "vector", "vector3", "color", "image", "gradient", "curve" },
}

-- The kinds that the rows of an ira-script's list may be of, which the properties' list offers under Of (DESIGN 13.9).
local ITEM_KINDS = { "bool", "integer", "number", "string", "vector", "color" }

-- The width of the properties' list, in layout units.
local LIST_WIDTH = 220
-- the width of a label in the properties' list, Kind and Default, so their fields start at one place
local LABEL_WIDTH = 52
-- the kinds of property whose default does not fit beside its kind in the list, so it goes under it
local UNDER = { color = true, gradient = true, curve = true, image = true }

-- The size of a block's picture of an ira-shader that the preview draws, in layout units, which the block shows as wide as itself
-- (DESIGN 13.9).
local PICTURE = 96

-- A clear square, which keeps a block's picture's place until the preview sends it.
local blank
local function blankPicture()
  blank = blank or draw.newImage(1, 1, "")
  return blank
end

local function isLight()
  local panel = tostring(ecs.setting.get("ecs.colorPanel") or "#000000")
  local r, g, b = panel:match("^#(%x%x)(%x%x)(%x%x)")
  if not r then
    return false
  end
  return 0.2126 * tonumber(r, 16) + 0.7152 * tonumber(g, 16) + 0.0722 * tonumber(b, 16) > 128
end

local function familyColor(family)
  local pair = FAMILIES[family] or UNKNOWN
  return isLight() and pair[2] or pair[1]
end

-- Pins

-- A pin's id names its block, its side and its name: "b3x9mz:in:a", "b3x9mz:out:result", "b3x9mz:flow:ifTrue" for a flow output, and
-- "b3x9mz:flowIn" for the flow that leads into a block. A block's input and output may share a name.
local function pinId(block, side, name)
  return block .. ":" .. side .. (name and (":" .. name) or "")
end

---@return string block, string side, string? name
local function parsePin(id)
  local block, side, name = tostring(id):match("^([^:]+):([^:]+):?(.*)$")
  return block, side, name ~= "" and name or nil
end

-- The graph panel

---@class onlr.editor.Graph
---@field panel ecs.Panel
---@field file string? the graph's path
---@field kind "script"|"shader" the kind of graph it shows, or of its workspace while it shows none
---@field pictureView integer? the number of its blocks' pictures at the preview, while it shows an ira-shader
---@field pictures table<string, draw.image> the blocks' pictures, by the blocks' ids
---@field width number the panel's size, in layout units
---@field height number
---@field asked string? what it asked of the preview last, so it asks again only when that changes
---@field openDescriptions table<string, true> property names whose Description field is expanded
---@field descOpen boolean? whether the Description section is open; nil defaults to open only when non-empty
---@field liveCalls table<string, onlr.Call>? each call block's function as the calls give it now, with its doc and line (DESIGN 13.9)
---@field folded table<string, boolean> each block's picture as its arrow left it, folded or not; a block of none is folded by default when its value is one for every pixel
---@field problem { block: string?, message: string }? why its ira-shader does not build
---@field chosen table<string, true> the chosen blocks, by their ids
---@field scale number the surface's pixels for each layout unit
---@field shown ui.Element? what the view gave last
---@field dropAlt boolean? whether Alt was held at the drop that is handled now
local Graph = {}
Graph.__index = Graph

local graphs = {} ---@type table<ecs.Panel, onlr.editor.Graph>
local focused ---@type onlr.editor.Graph?
-- the graph panel of each kind that had the focus last, beside which a graph of the kind opens (DESIGN 13.9)
local lastOf = {} ---@type table<string, onlr.editor.Graph>
-- The copied blocks, which Paste gives any graph of the same kind.
local clipboard ---@type { kind: string, blocks: table[] }?

---@param path string
---@return onlr.editor.Graph?
local function graphOf(path)
  for _, g in pairs(graphs) do
    if g.file == path then
      return g
    end
  end
end

function Graph.create(panel, saved)
  local self = setmetatable({ panel = panel, chosen = {}, scale = 1, kind = "script", pictures = {}, folded = {}, openDescriptions = {} }, Graph)
  if type(saved) == "table" then
    -- a panel without a graph keeps the kind of its workspace, as the preset gives it (DESIGN 13.1)
    if saved.kind == "script" or saved.kind == "shader" then
      self.kind = saved.kind
    end
    -- a block's picture folded or unfolded by its arrow, or by default as its value varies (DESIGN 13.9)
    for _, id in ipairs(type(saved.folded) == "table" and saved.folded or {}) do
      self.folded[id] = true
    end
    for _, id in ipairs(type(saved.unfolded) == "table" and saved.unfolded or {}) do
      self.folded[id] = false
    end
    if type(saved.file) == "string" and project.graphKind(saved.file) then
      self.file = saved.file
      self.kind = project.graphKind(saved.file)
    end
  end
  graphs[panel] = self
  panel:acceptDrops({ PIN, PROPERTY })
  self:title()
  return self
end

function Graph:title()
  local file = self.file and project.file(self.file)
  self.panel.title = self.file and ("Graph: " .. self.file:match("[^/]*$")) or (self.kind == "shader" and "Shader Graph" or "Script Graph")
  self.panel.unsaved = file ~= nil and file.dirty
end

---The graph's table as the editor holds it, its kind, and the types of blocks, or nil and why it shows none.
---@return table? data, string? kind, table? types, string? why
function Graph:graph()
  if not self.file then
    return nil, nil, nil, self.kind == "shader" and "Open an ira-shader from the files panel, or make one with its New menu."
      or "Open an ira-script from the files panel, or make one with its New menu."
  end
  local file = project.file(self.file)
  if not file or file.missing then
    return nil, nil, nil, self.file .. " is gone."
  elseif not file.data then
    return nil, nil, nil, file.error or (self.file .. " does not load.")
  end
  local types = project.blockTypes()
  if not types then
    return nil, nil, nil, "Waiting for the node preview, which tells the types of blocks."
  end
  local kind = project.graphKind(self.file)
  -- inside a function, its blocks, with its Inputs and Outputs (DESIGN 13.9); a function that is gone shows the graph itself
  local inside = self:insideOf(file.data)
  -- the pins of its kind only, so an ira-shader's Get shows no component, with the graph's functions (DESIGN 6.8)
  return inside and scoped(file.data, inside) or file.data, kind, wires.withFunctions(types, file.data, inside, kind), nil
end

---The function that the panel shows the blocks of, the last that it went into, else nil for the graph itself (DESIGN 13.9).
---@param data onlr.Graph the file's
---@return onlr.GraphFunction?
function Graph:insideOf(data)
  local id = self.inside and self.inside[#self.inside]
  return id and (functionOf(data, id)) or nil
end

---The function of an id, and its place in the graph's list.
---@return onlr.GraphFunction?, integer?
function functionOf(data, id)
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
function scoped(data, f)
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
local function blockOf(data, id)
  for i, block in ipairs(data.blocks or {}) do
    if block.id == id then
      return block, i
    end
  end
end

-- The ids that a graph has, which a new block's must not be.
local function idsOf(data)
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

-- Frames (DESIGN 13.9): titled boxes behind the blocks, which ui's board moves with the blocks inside them and sizes by their corner.

-- The colours that a frame's menu offers, by their names, each the title bar's, which the box shows a fifth of; Grey, a frame's
-- without one, is the flow family's, which shows on the board as the theme's own bar colour would not.
local FRAME_GREY = "#55595F"
local FRAME_COLORS = {
  { "Grey", nil }, { "Red", "#8E3B3B" }, { "Orange", "#8A5A2B" }, { "Yellow", "#8A7A2B" }, { "Green", "#4E6B3A" }, { "Blue", "#355C8A" },
  { "Purple", "#6B4A8A" },
}

---The frame of an id, and its place in the list.
---@return onlr.GraphFrame?, integer?
local function frameOf(data, id)
  for i, frame in ipairs(data.frames or {}) do
    if frame.id == id then
      return frame, i
    end
  end
end

-- Blocks are kept in the order of their ids (DESIGN 6.8), so a new one goes in its place and a change writes few lines.
local function sortBlocks(data)
  table.sort(data.blocks, function(a, b)
    return tostring(a.id) < tostring(b.id)
  end)
end

-- Whether a block of a type may be added to the graph, and why not, as wires.lua says (DESIGN 6.8): an ira-script holds one block of
-- each event. A wires.lua without the rule refuses nothing.
---@return boolean ok, string? why
local function canAdd(data, kind, types, typeName, values)
  if type(wires.canAdd) ~= "function" then
    return true
  end
  local ok, can, why = pcall(wires.canAdd, data, types, kind, typeName, values)
  if not ok then
    return true
  end
  return can ~= false, why
end

-- Changes

---Makes one change of the graph, a record of the project's history.
---@param label string
---@param fn fun(data: table)
---@param merge string? a key that joins changes of the same value, as typing does
function Graph:change(label, fn, merge)
  local path = self.file
  if not path then
    return false
  end
  local inside = self.inside and self.inside[#self.inside]
  return project.edit(label, function(touch)
    local data = touch(path)
    if data then
      data.blocks = data.blocks or {}
      -- inside a function, the change is the function's (DESIGN 13.9)
      local f = inside and functionOf(data, inside)
      if f then
        f.blocks = f.blocks or {}
        fn(scoped(data, f))
      else
        fn(data)
      end
    end
  end, merge and (path .. "\0" .. merge) or nil)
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
local function kept(call)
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
local function pinDoc(call, side, name)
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
local function newBlock(data, typeName, t, x, y, call)
  local block = { id = format.newId(idsOf(data)), type = typeName, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
  -- a call's block keeps its call, its function and its pins, so the engine builds it without annotations (DESIGN 6.8)
  block.call = call and kept(call) or nil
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
  sortBlocks(data)
  return block
end

-- Joins two pins, whichever was dragged to which: an output to an input, or a flow output to a block that a flow leads into. A wire
-- to an input that has one replaces it, as a flow output's does (DESIGN 13.9).
local function join(data, a, b)
  local blockA, sideA, nameA = parsePin(a)
  local blockB, sideB, nameB = parsePin(b)
  if sideA == "in" or sideA == "flowIn" then
    blockA, sideA, nameA, blockB, sideB, nameB = blockB, sideB, nameB, blockA, sideA, nameA
  end
  local from, to = blockOf(data, blockA), blockOf(data, blockB)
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
local function unwire(data, pin)
  local id, side, name = parsePin(pin)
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
local function disconnect(data, ids)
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
local function openWiki(page)
  -- OpenECS opens it with SDL, so no shell reads the address
  if not ecs.app.openURL("https://love2d.org/wiki/" .. page) then
    console.add("LÖVE's wiki cannot open here.", "warn", nil, "onlr")
  end
end

-- Takes blocks out, with the wires that join them (DESIGN 13.9).
local function removeBlocks(data, ids)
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
local function pasteBlocks(data, blocks, dx, dy, kind, types)
  local kept = {}
  for _, block in ipairs(blocks) do
    local can, why = true, nil
    if types and kind then
      can, why = canAdd(data, kind, types, block.type, block.values)
    end
    if can then
      kept[#kept + 1] = block
    else
      local t = types and types[block.type]
      console.add(("%s is left out: %s"):format(t and t.label or block.type, tostring(why)), "warn", nil, "onlr")
    end
  end
  blocks = kept
  local taken, ids, made = idsOf(data), {}, {}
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
  sortBlocks(data)
  return made
end

-- The chosen blocks, in the graph's order.
function Graph:chosenBlocks(data)
  local out = {}
  for _, block in ipairs(data.blocks or {}) do
    -- a function's Inputs and Outputs stay, one of each, so they are never copied, duplicated or deleted (DESIGN 13.9)
    if self.chosen[block.id] and not FIXED[block.type] then
      out[#out + 1] = block
    end
  end
  return out
end

---The menu of a right click on a block (DESIGN 13.9): about the chosen blocks, which the click chose when it was on a block that
---was not chosen, as the node hierarchy's; and about the block itself, its picture and the function that it calls.
---@param id string
function Graph:blockMenu(id)
  local data, kind, types = self:graph()
  local block = data and blockOf(data, id)
  if not block then
    return
  end
  if not self.chosen[id] then
    self:choose({ id })
  end
  local call = self.liveCalls and self.liveCalls[id]
  local entries = {
    { label = "Duplicate", keys = "Ctrl+D", onClick = function() self:duplicateChosen() end },
    { label = "Copy", keys = "Ctrl+C", onClick = function() self:copyChosen() end },
    { label = "Delete", keys = "Delete", onClick = function() self:deleteChosen() end },
    { label = "Disconnect", tooltip = "Disconnect all wires from selected blocks", onClick = function()
      local ids = self.chosen
      self:change("Disconnect", function(d)
        disconnect(d, ids)
      end)
    end },
    { label = "Add Frame", tooltip = "Put a frame around the selected blocks", onClick = function()
      self:addFrame()
    end },
    -- typing names it, as a named entry takes the menu's search (OpenECS DESIGN 4.7)
    { label = "Make Function", named = true, tooltip = "Turn the selected blocks into a function, used by one block in their place",
      onClick = function()
        self:makeFunction(ecs.menu.search())
      end },
  }
  -- a block that uses a function goes into it (DESIGN 13.9)
  local used = types and types[block.type]
  if used and used.func then
    entries[#entries + 1] = { line = true }
    entries[#entries + 1] = { label = "Open Function", tooltip = "Edit the function's blocks", onClick = function()
      self:enter(used.func)
    end }
  end
  -- a block that names a component type, as Get Component, opens the type's file, as the inspector's Open does (DESIGN 13.4)
  local t = types and types[block.type]
  for _, option in ipairs(t and t.options or {}) do
    local name = option.types and block.values and block.values[option.name]
    local path = type(name) == "string" and name ~= "" and project.typeFile(name) or ""
    if path ~= "" then
      entries[#entries + 1] = { line = true }
      entries[#entries + 1] = { label = "Go to Type", tooltip = "Open " .. path, onClick = function()
        shared.openFile(path)
      end }
    end
  end
  if call and (call.source or call.wiki) then
    entries[#entries + 1] = { line = true }
    entries[#entries + 1] = { label = "Go to Function", tooltip = call.source and ("Open " .. call.source .. " at the function")
      or ("Open LÖVE's wiki at " .. call.wiki), onClick = function()
      if call.source then
        console.open(project.folder() .. call.source, call.line or 1)
      else
        openWiki(call.wiki)
      end
    end }
  end
  self.panel:openMenu(entries)
end

---The docs of the messages that the project's packages send, by their names (DESIGN 6.8), read again each time the list of
---blocks opens, as the project's packages change; the first package's, when two send one name.
---@param fresh boolean?
---@return table<string, string>
function Graph:messageDocs(fresh)
  if fresh or not self.messages then
    self.messages = {}
    local ok, messages = pcall(calls.messages)
    for _, m in ipairs(ok and messages or {}) do
      self.messages[m.name] = self.messages[m.name] or m.doc
    end
  end
  return self.messages
end

---Ctrl+F (DESIGN 13.9): a core menu of the graph's blocks, which typing searches, by shared.blockLabel; the chosen one is chosen and the
---view centres on it, as a console's link to a block does.
function Graph:findBlock()
  local data, _, types = self:graph()
  if not data then
    return
  end
  local entries = {}
  for _, block in ipairs(data.blocks or {}) do
    local id = block.id
    entries[#entries + 1] = { label = shared.blockLabel(block, types), onClick = function()
      self:choose({ id })
      ui.fit(self.panel, "board", { id })
      self.panel:redraw()
    end }
  end
  table.sort(entries, function(a, b)
    return a.label:lower() < b.label:lower()
  end)
  if not entries[1] then
    entries[1] = { label = "The graph has no blocks", enabled = false }
  end
  self.panel:openMenu(entries)
end

-- Functions (DESIGN 6.8, 13.9): blocks that one block of the graph stands for, kept in the graph's file, which the panel shows the
-- blocks of in place of the graph's, with a path above them, as Blender shows a node group's.

---Goes into a function: the panel shows its blocks, until Escape or the path above them goes back out.
---@param id string the function's
function Graph:enter(id)
  local data = self.file and project.file(self.file)
  if not (data and data.data and functionOf(data.data, id)) then
    return
  end
  self.inside = self.inside or {}
  self.inside[#self.inside + 1] = id
  self.chosen = {}
  self:dropPictures()
  self.panel:redraw()
  ui.fit(self.panel, "board", nil)
end

---Goes back out of functions: to the graph itself with 0, else to the function of that depth.
---@param depth integer
function Graph:leave(depth)
  if depth < 0 or not (self.inside and #self.inside > depth) then
    return false
  end
  local left = self.inside[depth + 1]
  for i = #self.inside, depth + 1, -1 do
    self.inside[i] = nil
  end
  self.chosen = {}
  self.panel:redraw()
  -- the block that uses the function that was left is chosen, so the view shows where it was
  local data = self:graph()
  local around = {}
  for _, block in ipairs(data and data.blocks or {}) do
    if block.type == "function." .. left then
      around[#around + 1] = block.id
    end
  end
  self:choose(around)
  ui.fit(self.panel, "board", around[1] and around or nil)
  return true
end

-- A name of a function's pin that its others do not have: the name given, else it with a number after it.
local function freeName(list, name, except)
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

-- Each block that uses a function of a graph, in the graph and in its functions, with the list that holds it.
local function usesOf(root, id)
  local found = {}
  local lists = { root.blocks or {} }
  for _, f in ipairs(root.functions or {}) do
    lists[#lists + 1] = f.blocks or {}
  end
  for _, list in ipairs(lists) do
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
local function renamePin(root, f, side, from, to)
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
  for _, use in ipairs(usesOf(root, f.id)) do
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
    for _, use in ipairs(usesOf(root, f.id)) do
      readers[use.block.id] = use.list
    end
  end
  local lists = { root.blocks or {} }
  for _, g in ipairs(root.functions or {}) do
    lists[#lists + 1] = g.blocks or {}
  end
  for _, list in ipairs(lists) do
    for _, block in ipairs(list) do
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
local function setFlow(root, f, on)
  f.flow = on or nil
  if on then
    return
  end
  local lists = { root.blocks or {} }
  for _, g in ipairs(root.functions or {}) do
    lists[#lists + 1] = g.blocks or {}
  end
  local gone = {}
  for _, use in ipairs(usesOf(root, f.id)) do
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
  for _, list in ipairs(lists) do
    for _, block in ipairs(list) do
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

---Adds a function to the graph, of no pins, with its Inputs and Outputs, and goes into it (DESIGN 13.9).
---@param name string?
function Graph:addFunction(name)
  local data, kind = self:graph()
  if not data then
    return
  end
  local made
  self:change("Add Function", function(d)
    local root = d.root or d
    local taken = idsOf(d)
    local id = format.newId(taken)
    taken[id] = true
    local entry = format.newId(taken)
    taken[entry] = true
    local exit = format.newId(taken)
    root.functions = root.functions or {}
    made = { id = id, name = name and name ~= "" and name or "Function", flow = kind == "script" or nil, blocks = {
      { id = entry, type = "function.in", x = 0, y = 0 },
      { id = exit, type = "function.out", x = 480, y = 0 },
    } }
    if made.flow then
      made.blocks[1].flow = { out = exit }
    end
    table.sort(made.blocks, function(a, b)
      return a.id < b.id
    end)
    root.functions[#root.functions + 1] = made
  end)
  if made then
    self:enter(made.id)
  end
end

---Takes a function away, with the blocks that use it, as one change that Undo brings back (DESIGN 13.9).
---@param id string
function Graph:removeFunction(id)
  self:change("Delete Function", function(d)
    local root = d.root or d
    local _, i = functionOf(root, id)
    if not i then
      return
    end
    local ids = {}
    for _, use in ipairs(usesOf(root, id)) do
      ids[use.block.id] = true
    end
    table.remove(root.functions, i)
    if not root.functions[1] then
      root.functions = nil
    end
    removeBlocks(root, ids)
    for _, f in ipairs(root.functions or {}) do
      removeBlocks(f, ids)
    end
  end)
end

---Makes the chosen blocks a function, as one change (DESIGN 13.9): they go into it, with an Inputs block that gives what fed
---them from the rest of the graph and an Outputs block that takes what the rest read of them, and one block that uses it takes
---their place, wired as they were. A flow may enter them at one block and leave them to one, as a function has one flow in and
---one out. The menu's search names it, as a named entry's does.
---@param name string?
function Graph:makeFunction(name)
  local data, kind, types = self:graph()
  if not data then
    return
  end
  ---@cast kind string
  ---@cast types table
  local chosen = self:chosenBlocks(data)
  if not chosen[1] then
    return
  end
  local inSet = {}
  for _, block in ipairs(chosen) do
    local t = types[block.type]
    if t and t.event then
      console.add(("%s cannot go in a function: a function holds no events"):format(t.label), "warn", nil, "onlr")
      return
    end
    inSet[block.id] = true
  end
  local kinds = pinKinds(data, kind, types)
  local function kindOf(ref)
    local source, output = ref:match("^([^.]*)%.(.*)$")
    local b = source and blockOf(data, source)
    local t = b and wires.typeOf(types, b)
    for _, pin in ipairs(t and t.outputs or {}) do
      if pin.name == output then
        local k = pin.kind
        if k == "any" or k == "property" then
          k = kinds[source] and kinds[source].any or (k == "property" and kinds[source] and kinds[source].property) or "value"
        end
        return type(k) == "string" and k or "value"
      end
    end
    return "value"
  end
  -- the flow into the chosen blocks and out of them: each at one block at most
  local starts, ends, flowIn, flowOut = {}, {}, nil, nil
  for _, block in ipairs(data.blocks) do
    for _, to in pairs(block.flow or {}) do
      if inSet[to] and not inSet[block.id] then
        starts[to] = true
        flowIn = to
      elseif inSet[block.id] and not inSet[to] then
        ends[to] = true
        flowOut = to
      end
    end
  end
  if next(starts, next(starts)) then
    console.add("Make Function: the flow enters the selected blocks at more than one block, and a function has one flow in", "warn",
      nil, "onlr")
    return
  elseif next(ends, next(ends)) then
    console.add("Make Function: the flow leaves the selected blocks to more than one block, and a function has one flow out", "warn",
      nil, "onlr")
    return
  end
  local flow = false
  for _, block in ipairs(chosen) do
    local t = types[block.type]
    flow = flow or (t ~= nil and (t.flowIn == true or t.flowOuts ~= nil))
  end
  flow = flow and kind == "script"
  if not flowIn and flow then
    -- no flow enters them: their first flow block that no other of them leads into runs first
    local led = {}
    for _, block in ipairs(chosen) do
      for _, to in pairs(block.flow or {}) do
        led[to] = true
      end
    end
    for _, block in ipairs(chosen) do
      local t = types[block.type]
      if t and t.flowIn and not led[block.id] and not flowIn then
        flowIn = block.id
      end
    end
  end
  local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
  for _, block in ipairs(chosen) do
    left, top = math.min(left, block.x or 0), math.min(top, block.y or 0)
    right, bottom = math.max(right, block.x or 0), math.max(bottom, block.y or 0)
  end
  local made, use
  self:change("Make Function", function(d)
    local root = d.root or d
    local taken = idsOf(d)
    local function newId()
      local id = format.newId(taken)
      taken[id] = true
      return id
    end
    local f = { id = newId(), name = name and name ~= "" and name or "Function", inputs = {}, outputs = {}, flow = flow or nil,
      blocks = {} }
    local entry = { id = newId(), type = "function.in", x = left - 280, y = math.floor((top + bottom) / 2) }
    local exit = { id = newId(), type = "function.out", x = right + 280, y = math.floor((top + bottom) / 2) }
    use = { id = newId(), type = "function." .. f.id, x = left, y = top }
    -- what fed the chosen blocks from the rest is an input of the function, one for each output that fed them
    local inputOf = {}
    for _, block in ipairs(d.blocks) do
      if inSet[block.id] then
        for input, ref in pairs(block.inputs or {}) do
          local source = ref:match("^([^.]*)%.")
          if source and not inSet[source] then
            if not inputOf[ref] then
              local pinName = freeName(f.inputs, ref:match("%.(.*)$") or "value")
              f.inputs[#f.inputs + 1] = { name = pinName, kind = kindOf(ref) }
              inputOf[ref] = pinName
              use.inputs = use.inputs or {}
              use.inputs[pinName] = ref
            end
            block.inputs[input] = entry.id .. "." .. inputOf[ref]
          end
        end
      end
    end
    -- what the rest read of them is an output, one for each of their outputs that is read
    local outputOf = {}
    for _, block in ipairs(d.blocks) do
      if not inSet[block.id] then
        for input, ref in pairs(block.inputs or {}) do
          local source = ref:match("^([^.]*)%.")
          if source and inSet[source] then
            if not outputOf[ref] then
              local pinName = freeName(f.outputs, ref:match("%.(.*)$") or "value")
              f.outputs[#f.outputs + 1] = { name = pinName, kind = kindOf(ref) }
              outputOf[ref] = pinName
              exit.inputs = exit.inputs or {}
              exit.inputs[pinName] = ref
            end
            block.inputs[input] = use.id .. "." .. outputOf[ref]
          end
        end
      end
    end
    -- the flow: into the use, and on from it, as it entered and left them
    if flow then
      entry.flow = { out = flowIn or exit.id }
      for _, block in ipairs(d.blocks) do
        for out, to in pairs(block.flow or {}) do
          if inSet[to] and not inSet[block.id] then
            block.flow[out] = use.id
          elseif inSet[block.id] and not inSet[to] then
            block.flow[out] = exit.id
          end
        end
      end
      use.flow = flowOut and { out = flowOut } or nil
    end
    for i = #d.blocks, 1, -1 do
      if inSet[d.blocks[i].id] then
        table.insert(f.blocks, 1, table.remove(d.blocks, i))
      end
    end
    f.blocks[#f.blocks + 1] = entry
    f.blocks[#f.blocks + 1] = exit
    table.sort(f.blocks, function(a, b)
      return a.id < b.id
    end)
    if not f.inputs[1] then
      f.inputs = nil
    end
    if not f.outputs[1] then
      f.outputs = nil
    end
    root.functions = root.functions or {}
    root.functions[#root.functions + 1] = f
    d.blocks[#d.blocks + 1] = use
    sortBlocks(d)
    made = f
  end)
  if use then
    self:choose({ use.id })
  end
  return made
end

-- The panel's left list inside a function (DESIGN 13.9): its name, whether it runs in a flow, and its inputs and outputs, each a
-- name and a kind, which its Inputs and Outputs blocks and the blocks that use it follow.
function Graph:functionList(data, kind)
  local f = data.inside
  local kinds = wires.KINDS[kind] or wires.KINDS.script
  local rows = {}
  local head = {
    ui.field(f.name or "", { id = "function:name", stretch = true, tooltip = "The function's name, which its blocks' titles show",
      onSubmit = function(name)
        if name ~= "" then
          self:change("Rename Function", function(d)
            local g = functionOf(d.root or d, f.id)
            if g then
              g.name = name
            end
          end)
        end
      end }),
  }
  if kind == "script" then
    head[#head + 1] = ui.toggle(f.flow == true, { id = "function:flow", label = "Runs in a flow",
      tooltip = "Has a flow in and out, so it runs between other blocks; else it only gives values", onChange = function(on)
        self:change("Change Function", function(d)
          local r = d.root or d
          local g = functionOf(r, f.id)
          if g then
            setFlow(r, g, on)
            if on then
              for _, block in ipairs(g.blocks or {}) do
                if block.type == "function.in" then
                  local exit
                  for _, b in ipairs(g.blocks) do
                    exit = b.type == "function.out" and b or exit
                  end
                  block.flow = exit and { out = exit.id } or nil
                end
              end
            end
          end
        end)
      end })
  end
  rows[1] = ui.section("Function", { id = "function" }, head)
  for _, side in ipairs({ "inputs", "outputs" }) do
    local list = {}
    for i, pin in ipairs(f[side] or {}) do
      local pid = side .. ":" .. i
      local selected = 0
      for k, name in ipairs(kinds) do
        if name == pin.kind then
          selected = k
        end
      end
      list[#list + 1] = ui.column({ id = pid, gap = 4, padding = 4, background = "hover" }, {
        ui.row({ gap = 4, align = "center" }, {
          ui.field(pin.name, { id = pid .. ":name", grow = 1, tooltip = side == "inputs" and "Input name" or "Output name",
            onSubmit = function(name)
              if not wires.isName(name) or name == pin.name then
                return
              end
              self:change("Rename Pin", function(d)
                local r = d.root or d
                local g = functionOf(r, f.id)
                local list = g and g[side]
                local p = list and list[i]
                if g and list and p then
                  local new = freeName(list, name, p)
                  renamePin(r, g, side, p.name, new)
                  p.name = new
                end
              end)
            end }),
          ui.button("×", { id = pid .. ":remove", tooltip = side == "inputs" and "Remove input" or "Remove output",
            onClick = function()
              self:change("Remove Pin", function(d)
                local r = d.root or d
                local g = functionOf(r, f.id)
                local list = g and g[side]
                local p = list and list[i]
                if g and list and p then
                  renamePin(r, g, side, p.name, nil)
                  table.remove(list, i)
                  if not list[1] then
                    g[side] = nil
                  end
                end
              end)
            end }),
        }),
        ui.row({ gap = 4, align = "center" }, {
          ui.text("Kind", { style = STYLES.note, width = LABEL_WIDTH }),
          ui.dropdown(selected, kinds, { id = pid .. ":kind", grow = 1, onChange = function(k)
            self:change("Change Pin", function(d)
              local g = functionOf(d.root or d, f.id)
              local p = g and g[side] and g[side][i]
              if p then
                p.kind = kinds[k]
                p.default = nil
              end
            end)
          end }),
        }),
      })
    end
    list[#list + 1] = ui.button(side == "inputs" and "Add input" or "Add output", { id = side .. ":add", stretch = true,
      tooltip = side == "inputs" and "Add a value that the function is given" or "Add a value that the function gives",
      onClick = function()
        self:change(side == "inputs" and "Add Input" or "Add Output", function(d)
          local g = functionOf(d.root or d, f.id)
          if g then
            g[side] = g[side] or {}
            g[side][#g[side] + 1] = { name = freeName(g[side], side == "inputs" and "input" or "output"), kind = "number" }
          end
        end)
      end })
    rows[#rows + 1] = ui.section(side == "inputs" and "Inputs" or "Outputs", { id = side }, list)
  end
  return rows
end

-- The path above a function's blocks (DESIGN 13.9): the graph's file, then each function that the panel went into, each a button
-- that goes back to it, as the files panel's path does.
function Graph:pathBar(data)
  local parts = {}
  local root = data.root or data
  parts[1] = ui.button(tostring(self.file):match("([^/]+)$") or "", { id = "path:0", tooltip = "Back to the graph (Escape)",
    onClick = function()
      self:leave(0)
    end })
  for i, id in ipairs(self.inside or {}) do
    local f = functionOf(root, id)
    parts[#parts + 1] = ui.text("›", { style = STYLES.note })
    parts[#parts + 1] = ui.button(f and f.name or id, { id = "path:" .. i, disabled = i >= #self.inside,
      tooltip = i < #self.inside and "Back to this function" or nil, onClick = function()
        self:leave(i)
      end })
  end
  return ui.row({ id = "path", gap = 4, padding = 4, align = "center" }, parts)
end

---Adds a frame (DESIGN 13.9): around the chosen blocks, with a grid's step of room, else of a size of its own at a place of the
---board; it is chosen, as a new block is.
---@param bx number?
---@param by number?
function Graph:addFrame(bx, by)
  local data = self:graph()
  if not data then
    return
  end
  local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
  local rects = self:rects()
  local board = rects.board
  -- the board's zoom, from two points of the panel that ui.boardPoint gives as the board's
  local x1 = ui.boardPoint(self.panel, "board", 0, 0)
  local x2 = ui.boardPoint(self.panel, "board", 100, 0)
  local zoom = x1 and x2 and x2 ~= x1 and 100 / (x2 - x1) or 1
  for _, block in ipairs(self:chosenBlocks(data)) do
    local r = rects[block.id]
    if r and board then
      -- a block's size in the board's units, from its rectangle in the panel's
      left, top = math.min(left, block.x), math.min(top, block.y)
      right, bottom = math.max(right, block.x + r.width / zoom), math.max(bottom, block.y + r.height / zoom)
    end
  end
  local x, y, width, height
  if left <= right then
    x, y = math.floor((left - 32) / 16) * 16, math.floor((top - 48) / 16) * 16
    width, height = math.ceil((right + 32) / 16) * 16 - x, math.ceil((bottom + 32) / 16) * 16 - y
  else
    x, y, width, height = math.floor((bx or 0) / 16 + 0.5) * 16, math.floor((by or 0) / 16 + 0.5) * 16, 320, 192
  end
  local made
  self:change("Add Frame", function(d)
    d.frames = d.frames or {}
    made = { id = format.newId(idsOf(d)), x = x, y = y, width = width, height = height, title = "Frame" }
    d.frames[#d.frames + 1] = made
  end)
  if made then
    self:choose({ made.id })
  end
end

---A frame's menu (DESIGN 13.9): Rename, by what is typed into the menu's search, its colour, and Delete, which leaves its blocks.
---@param id string
function Graph:frameMenu(id)
  local data = self:graph()
  local frame = data and frameOf(data, id)
  if not frame then
    return
  end
  if not self.chosen[id] then
    self:choose({ id })
  end
  local colors = {}
  for _, pair in ipairs(FRAME_COLORS) do
    colors[#colors + 1] = { label = pair[1], checked = frame.color == pair[2], onClick = function()
      self:change("Color Frame", function(d)
        local f = frameOf(d, id)
        if f then
          f.color = pair[2]
        end
      end)
    end }
  end
  self.panel:openMenu({
    -- typing names it, as a named entry takes the menu's search (OpenECS DESIGN 6.8)
    { label = "Rename to", named = true, tooltip = "Type the frame's new title, then choose this", onClick = function()
      local title = ecs.menu.search()
      if title ~= "" then
        self:change("Rename Frame", function(d)
          local f = frameOf(d, id)
          if f then
            f.title = title
          end
        end)
      end
    end },
    { label = "Color", entries = colors },
    { line = true },
    { label = "Delete", keys = "Delete", tooltip = "Delete the frame; its blocks stay", onClick = function()
      self:change("Delete Frame", function(d)
        local _, i = frameOf(d, id)
        if i then
          table.remove(d.frames, i)
          if not d.frames[1] then
            d.frames = nil
          end
        end
      end)
      self.chosen = {}
    end },
  })
end

---Deletes the chosen blocks, as one change.
function Graph:deleteChosen()
  local data = self:graph()
  if not data or next(self.chosen) == nil then
    return
  end
  local ids = {}
  for id in pairs(self.chosen) do
    local b = blockOf(data, id)
    if not (b and FIXED[b.type]) then
      ids[id] = true
    end
  end
  local blocks = #self:chosenBlocks(data)
  self:change(blocks == 0 and "Delete Frame" or blocks == 1 and "Delete Block" or "Delete Blocks", function(d)
    removeBlocks(d, ids)
    -- the chosen frames go too, and the blocks inside them stay
    for i = #(d.frames or {}), 1, -1 do
      if ids[d.frames[i].id] then
        table.remove(d.frames, i)
      end
    end
    if d.frames and not d.frames[1] then
      d.frames = nil
    end
  end)
  self.chosen = {}
  self.panel:redraw()
end

---Keeps copies of the chosen blocks, which Paste gives a graph of the same kind.
function Graph:copyChosen()
  local data, kind = self:graph()
  if not data then
    return
  end
  local blocks = self:chosenBlocks(data)
  if #blocks > 0 then
    clipboard = { kind = assert(kind), blocks = format.copy(blocks) }
  end
end

---Pastes the copied blocks, a little below and right of where they were, and chooses them.
function Graph:paste()
  local data, kind = self:graph()
  if not data or not clipboard or clipboard.kind ~= kind then
    return
  end
  local made
  local blocks = clipboard.blocks
  local types = project.blockTypes()
  self:change(#blocks == 1 and "Paste Block" or "Paste Blocks", function(d)
    made = pasteBlocks(d, blocks, 32, 32, kind, types)
  end)
  self:choose(made or {})
end

---Duplicates the chosen blocks, and chooses the copies.
function Graph:duplicateChosen()
  local data, kind, types = self:graph()
  if not data then
    return
  end
  local blocks = format.copy(self:chosenBlocks(data))
  if #blocks == 0 then
    return
  end
  local made
  self:change(#blocks == 1 and "Duplicate Block" or "Duplicate Blocks", function(d)
    made = pasteBlocks(d, blocks, 32, 32, kind, types)
  end)
  self:choose(made or {})
end

---Chooses every block of the graph, as Select all does in the node view (DESIGN 13.9).
function Graph:selectAll()
  local data = self:graph()
  local ids = {}
  for _, block in ipairs(data and data.blocks or {}) do
    ids[#ids + 1] = block.id
  end
  self:choose(ids)
end

---Select children has nothing to add in a graph, whose blocks have no children: the chosen blocks stay.
function Graph:selectWithChildren() end

function Graph:choose(ids)
  self.chosen = {}
  for _, id in ipairs(ids) do
    self.chosen[id] = true
  end
  self.panel:redraw()
end

-- Properties (DESIGN 6.8, 13.9)

-- A property's default by its kind, as 6.2's functions give one that is left out.
local function defaultOf(kind)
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

function Graph:addProperty()
  local data = self:graph()
  if not data then
    return
  end
  local taken = {}
  for _, p in ipairs(data.properties or {}) do
    taken[p.name] = true
  end
  local n = 1
  while taken["value" .. n] do
    n = n + 1
  end
  self:change("Add Property", function(d)
    d.properties = d.properties or {}
    d.properties[#d.properties + 1] = { name = "value" .. n, kind = "number", default = 0 }
  end)
end

-- Renames a property, and every block that names it (DESIGN 6.8). A name that the graph's kind or another property takes is refused,
-- and the console says why (DESIGN 13.9).
function Graph:renameProperty(index, name)
  local data, kind, types = self:graph()
  local properties = data and data.properties or {}
  local p = properties[index]
  if not p or not kind or name == p.name then
    return
  end
  local why = wires.propertyProblem(name, kind, p.kind)
  for _, other in ipairs(properties) do
    if other.name == name then
      why = why or ("another property has the name %s"):format(name)
    end
  end
  -- the engine calls an event's function by its name, where a property's default would stand (DESIGN 6.2)
  for _, t in pairs(kind == "script" and types or {}) do
    if t.event == name then
      why = why or ("%s is the function of the event %s"):format(name, t.label)
    end
  end
  if why then
    console.add(("The property %s is not renamed: %s"):format(p.name, why), "warn", nil, "onlr")
    self.panel:redraw()
    return
  end
  local old = p.name
  self:change("Rename Property", function(d)
    d.properties[index].name = name
    for _, block in ipairs(d.blocks) do
      if block.type:match("^property%.") and block.values and block.values.name == old then
        block.values.name = name
      end
    end
  end)
  if self.openDescriptions[old] then
    self.openDescriptions[name] = true
    self.openDescriptions[old] = nil
  end
end

function Graph:setDescription(text)
  local trimmed = (text or ""):match("^%s*(.-)%s*$")
  self:change("Change Description", function(d)
    d.description = trimmed ~= "" and trimmed or nil
  end, "description")
end

function Graph:setPropertyDescription(index, text)
  local trimmed = (text or ""):match("^%s*(.-)%s*$")
  self:change("Change Property Description", function(d)
    local p = d.properties and d.properties[index]
    if p then
      if trimmed ~= "" then
        p.options = type(p.options) == "table" and p.options or {}
        p.options.description = trimmed
      elseif type(p.options) == "table" then
        p.options.description = nil
        if next(p.options) == nil then
          p.options = nil
        end
      end
    end
  end, "property" .. index .. ".description")
end

function Graph:setProperty(index, field, value)
  self:change("Change Property", function(d)
    local p = d.properties and d.properties[index]
    if p then
      p[field] = value
      if field == "kind" then
        p.default = defaultOf(value)
        -- a list's rows start as numbers, and the options of its kind before, as a curve's range, are not a list's
        p.item = value == "list" and "number" or nil
        if value == "list" then
          local opts = type(p.options) == "table" and p.options or nil
          local desc = opts and type(opts["description"]) == "string" and opts["description"] or nil
          p.options = desc and { description = desc } or nil
        end
      end
    end
  end, "property" .. index .. "." .. field)
end

function Graph:removeProperty(index)
  local data = self:graph()
  local removed = data and data.properties and data.properties[index]
  self:change("Remove Property", function(d)
    if d.properties then
      table.remove(d.properties, index)
    end
  end)
  if removed and removed.name then
    self.openDescriptions[removed.name] = nil
  end
end

-- Colours as ui takes them

local hex, unhex = fields.hex, fields.rgba

-- A curve's field, as the inspector shapes it, from the y at its bottom to the y at its top, range's min and max, 0 and 1 when left out;
-- with setRange, two numbers under it set them, and setRange gets the points too, each kept between the new two (DESIGN 13.9).
local function curveField(id, value, set, width, range, setRange)
  local points = type(value) == "table" and value or { { x = 0, y = 0 }, { x = 1, y = 1 } }
  range = type(range) == "table" and range or {}
  local min, max = tonumber(range.min) or 0, tonumber(range.max) or 1
  local function setBoth(low, high)
    if low >= high then
      return
    end
    local kept = {}
    for i, point in ipairs(points) do
      kept[i] = format.copy(point)
      kept[i].y = math.max(low, math.min(high, tonumber(point.y) or 0))
    end
    setRange(low, high, kept)
  end
  return ui.column({ gap = 4 }, {
    ui.curve(points, { id = id, smooth = true, width = math.max(width or 160, 160), height = 64, grow = 0, min = min, max = max,
      onSubmit = set }),
    setRange and ui.row({ gap = 4, align = "center" }, {
      ui.text("y from", { style = STYLES.note }),
      ui.number(min, { id = id .. ":min", width = 52, tooltip = "Minimum Y value", onSubmit = function(n)
        setBoth(n, max)
      end }),
      ui.text("to", { style = STYLES.note }),
      ui.number(max, { id = id .. ":max", width = 52, tooltip = "Maximum Y value", onSubmit = function(n)
        setBoth(min, n)
      end }),
    }) or false,
  })
end

-- A field for a value of a kind, which gives a new value to set (DESIGN 13.9): a toggle, numbers, a text or a colour; a curve's from
-- range to range, which setRange sets (curveField).
local function valueField(id, kind, value, set, width, choices, range, setRange)
  if type(choices) == "table" then
    -- a call's text of an alias, as love.FilterMode's: a dropdown of its texts, and an empty one for a value that may be left out
    local selected = 0
    for i, choice in ipairs(choices) do
      if choice == value then
        selected = i
      end
    end
    return ui.dropdown(selected, choices, { id = id, width = width or 96, placeholder = "(none)", onChange = function(i)
      set(choices[i])
    end })
  elseif kind == "bool" then
    return ui.toggle(value == true, { id = id, onChange = set })
  elseif kind == "string" then
    return ui.field(tostring(value or ""), { id = id, width = width or 96, onSubmit = set })
  elseif kind == "vector" or kind == "vector3" then
    local v = type(value) == "table" and value or {}
    local fill = type(value) == "number" and value or 0
    local parts = {}
    local axes = kind == "vector" and { "x", "y" } or { "x", "y", "z" }
    for i, axis in ipairs(axes) do
      parts[i] = ui.number(tonumber(v[axis]) or fill, { id = id .. ":" .. axis, width = 48, onSubmit = function(n)
        local new = format.copy(v)
        new[axis] = n
        for _, other in ipairs(axes) do
          new[other] = new[other] or fill
        end
        set(new)
      end })
    end
    return ui.row({ gap = 4 }, parts)
  elseif kind == "color" then
    -- as wide as the other fields where a width is given, the swatch taking what the code leaves; else at its own width
    local rgba = type(value) == "table" and value
      or type(value) == "number" and { value, value, value, value }
      or { 1, 1, 1, 1 }
    return ui.color(hex(rgba), { id = id, alpha = true, width = width, onChange = function(text)
      set(unhex(text))
    end })
  elseif kind == "gradient" then
    -- a ramp, as the inspector edits it (DESIGN 13.9): a Gradient block's own, or a property's default
    return fields.gradient(id, type(value) == "table" and value or nil, function(new, live)
      if not live then
        set(new)
      end
    end, { width = math.max(width or 200, 160), grow = 0 })
  elseif kind == "curve" then
    -- a curve, as the inspector shapes it (DESIGN 13.9): a Curve block's own, or a property's default; the release gives it
    return curveField(id, value, set, width, range, setRange)
  elseif kind ~= "number" and kind ~= "integer" then
    -- an image, a node, an object of a class or a call's value of no kind: only a wire gives it
    return nil
  end
  return ui.number(tonumber(value) or 0, { id = id, width = width or 64, step = kind == "integer" and 1 or nil, onSubmit = set })
end

-- The field of a property's default, which a component starts with, as the properties' list and a Get Property block show it, the two
-- alike (DESIGN 13.9): a gradient's ramp, a curve with its range, which the property's options keep, as a script's min and max, an
-- image's file of the project, as the inspector picks one, and else the field of its kind.
function Graph:defaultField(index, p, id, width)
  if p.kind == "gradient" then
    return fields.gradient(id, p.default, function(value, live)
      if not live then
        self:setProperty(index, "default", value)
      end
    end, width and { width = width, grow = 0 } or nil)
  elseif p.kind == "image" then
    return fields.reference(self.panel, id, p.default, { kind = "image", tooltip = "Default image used if no value is passed",
      set = function(path)
        self:setProperty(index, "default", path ~= "" and path or nil)
      end })
  end
  return valueField(id, p.kind, p.default, function(value)
    self:setProperty(index, "default", value)
  end, width, nil, p.options, function(min, max, points)
    self:change("Change Property", function(d)
      local q = d.properties and d.properties[index]
      if q then
        q.options = type(q.options) == "table" and q.options or {}
        q.options.min, q.options.max, q.default = min, max, points
      end
    end)
  end)
end

-- The view

-- The kinds that the engine's wires.lua gives each pin of the graph, or none when it cannot tell.
function pinKinds(data, kind, types)
  local ok, kinds = pcall(wires.kinds, data, types, kind)
  return ok and type(kinds) == "table" and kinds or {}
end

-- Whether a wire may join two pins, whichever was dragged to which, as wires.lua says, and why not (DESIGN 6.8, 13.9).
---@return boolean ok, string? why
local function canJoin(data, kind, types, a, b)
  local blockA, sideA, nameA = parsePin(a)
  local blockB, sideB, nameB = parsePin(b)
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


function Graph:pinRow(data, kind, types, kinds, block, t, side, pin)
  local id = pinId(block.id, side, pin and pin.name or nil)
  local isFlow = side == "flow" or side == "flowIn"
  local known = kinds[block.id] and kinds[block.id][side == "in" and "inputs" or "outputs"]
  local pinKind = not isFlow and known and known[pin.name] or (pin and pin.kind) or "any"
  local wired = side == "in" and block.inputs and block.inputs[pin.name] ~= nil
  -- a call's pin says what it is, as its function's annotations do
  local doc = not isFlow and pinDoc(self.liveCalls and self.liveCalls[block.id], side, pin.name) or nil
  local element = ui.pin(id, {
    side = (side == "in" or side == "flowIn") and "in" or "out",
    shape = isFlow and "triangle" or "dot",
    color = isFlow and FLOW or kindColor(pinKind),
    tooltip = isFlow and "Execution flow; drag to connect to another block" or (pin.name .. ": " .. pinKind .. (doc and "\n" .. doc or "")),
    onDrag = function()
      return PIN, id
    end,
    -- a pin that cannot take the wire says why by the pointer (OpenECS-std's onDragOver), as the console says after a drop
    onDragOver = function(dataType, value)
      if dataType ~= PIN then
        return false
      end
      local can, why = canJoin(data, kind, types, value, id)
      if not can then
        return false, why and (why:sub(1, 1):upper() .. why:sub(2)) or nil
      end
      return true
    end,
    onDrop = function(_, value)
      self:change("Wire", function(d)
        join(d, value, id)
      end)
    end,
    -- a right click takes its wires off (DESIGN 13.9)
    onMenu = function()
      self:change("Unwire", function(d)
        unwire(d, id)
      end)
    end,
  })
  if side == "flowIn" then
    return ui.row({ gap = 6, align = "center" }, { element, ui.space({ grow = 1 }) })
  elseif side == "in" then
    -- a curve's range is in the block's values beside it, curveRange (DESIGN 13.9)
    local rangeKey = pin.name .. "Range"
    local rawValue = block.values and block.values[pin.name]
    if rawValue == nil then
      rawValue = pin.default
    end
    local field = not wired and valueField(block.id .. ":value:" .. pin.name, pinKind == "any" and "number" or pinKind,
      rawValue, function(value)
        self:change("Change " .. pin.name, function(d)
          local b = blockOf(d, block.id)
          if b then
            b.values = b.values or {}
            b.values[pin.name] = value
          end
        end, block.id .. "." .. pin.name)
      end, nil, pin.choices, block.values and block.values[rangeKey], function(min, max, points)
        self:change("Change " .. pin.name .. "'s range", function(d)
          local b = blockOf(d, block.id)
          if b then
            b.values = b.values or {}
            b.values[rangeKey], b.values[pin.name] = { min = min, max = max }, points
          end
        end)
      end) or nil
    -- a node, or a component, that no wire gives is the component's own (DESIGN 6.8); an input that its type gives when no wire
    -- feeds it, as a pattern's UV, names what it is
    -- a fixed input, as a Value block's, is only its field: no wire feeds it (blocks/value.lua)
    if pin.fixed then
      return ui.row({ gap = 6, align = "center" }, { field or false })
    elseif not wired and pin.givenLabel then
      field = ui.text(pin.givenLabel, { style = STYLES.note })
    elseif not wired and not field and (pinKind == "node" or pinKind == "onlr.Component") then
      field = ui.text("its own", { style = STYLES.note })
    end
    return ui.row({ gap = 6, align = "center" }, { element, ui.text(pin.name), field or false })
  end
  return ui.row({ gap = 6, align = "center" }, { ui.space({ grow = 1 }), ui.text(pin and pin.name or ""), element })
end

-- Takes off the wires and the values of a block's pins that its type no longer gives, on the block and on the blocks that its
-- outputs fed, after an option or its call changed its pins (DESIGN 13.9); gives the names of the wires taken off.
local function dropStale(d, b, types)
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
local function callKey(call)
  if type(call) ~= "table" then
    return nil
  end
  local object = call.method and type(call.inputs) == "table" and call.inputs[1] and call.inputs[1].kind or ""
  return tostring(call.code) .. "\0" .. tostring(object) .. "\0" .. tostring(call.file)
end

-- Gives each call's block of the shown ira-script its function's pins as the annotations give them now, as one change that
-- can be undone, whose wires to pins that are gone drop, and says in the console which blocks changed; a block whose function
-- is gone is red, with why (DESIGN 6.8, 13.9).
function Graph:refreshCalls()
  local data, kind, types = self:graph()
  if not data then
    return
  end
  ---@cast types table
  local has = false
  for _, block in ipairs(data.blocks or {}) do
    has = has or block.type == "call.function"
  end
  self.gone, self.liveCalls = {}, {}
  if not has then
    return
  end
  local ok, entries = pcall(calls.entries, kind)
  if not ok then
    return
  end
  local byKey = {}
  for _, entry in ipairs(entries) do
    byKey[callKey(entry.call)] = byKey[callKey(entry.call)] or entry.call
  end
  local changed = {}
  for _, block in ipairs(data.blocks or {}) do
    if block.type == "call.function" then
      local now = byKey[callKey(block.call)]
      -- what only the editor shows of the call, its doc and its file's line, for the block's tooltip and Go to Function
      self.liveCalls[block.id] = now
      if not now then
        self.gone[block.id] = ("%s is no longer a function that a graph can call: its annotations, or its file, are gone")
          :format(tostring(type(block.call) == "table" and block.call.label))
      elseif not format.same(kept(now), block.call) then
        changed[#changed + 1] = { id = block.id, call = now }
      end
    end
  end
  if not changed[1] then
    return
  end
  local said = {}
  self:change("Refresh Calls", function(d)
    for _, c in ipairs(changed) do
      local b = blockOf(d, c.id)
      if b then
        b.call = kept(c.call)
        -- a form that the function no longer has is its first again
        local formOk = false
        for _, f in ipairs(type(b.call.forms) == "table" and b.call.forms or {}) do
          formOk = formOk or (b.values and b.values.form == f.label)
        end
        if b.values and not formOk then
          b.values.form = nil
        end
        local dropped = dropStale(d, b, types)
        said[#said + 1] = { id = b.id, label = b.call.label, dropped = dropped }
      end
    end
  end)
  for _, s in ipairs(said) do
    console.add(("%s: %s changed, and its block %s takes its new pins%s"):format(self.file, s.label, s.id,
      s.dropped[1] and ("; the wires of " .. table.concat(s.dropped, ", ") .. " were taken off") or ""), "info", nil, "onlr")
  end
end

-- The input blocks whose value changes from one pixel to the next; the tint and the time are one value for every pixel drawn.
local VARYING = { ["input.image"] = true, ["input.uv"] = true, ["input.screen"] = true }

-- A graph's or a function's blocks, by their ids.
local function blocksById(data)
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
local function varies(data, types, byId, block, seen)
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
    if source and not seen[source] and varies(data, types, byId, source, seen) then
      return true
    end
  end
  for _, f in ipairs(data.functions or {}) do
    if block.type == "function." .. tostring(f.id) then
      local inside = blocksById(f)
      for _, b in ipairs(f.blocks or {}) do
        if not seen[b] and varies(data, types, inside, b, seen) then
          return true
        end
      end
    end
  end
  return false
end

---Whether a block's picture is folded: as its eye left it, else when its value is the same for every pixel, as Time's, whose
---picture would be one colour (DESIGN 13.9).
function Graph:isFolded(data, types, block)
  if self.folded[block.id] ~= nil then
    return self.folded[block.id]
  end
  return not varies(data, types, blocksById(data), block, {})
end

-- A block of the board: its title in its family's colour, the flow into it, its inputs with their fields, and its outputs.
function Graph:blockElement(data, kind, types, kinds, block)
  local t = wires.typeOf(types, block)
  local rows = {}
  if not t then
    rows[1] = ui.notice("error", "The engine has no type " .. tostring(block.type) .. ".", { width = 180 })
    return ui.block({ id = block.id, x = block.x or 0, y = block.y or 0, title = tostring(block.type), color = UNKNOWN[isLight() and 2 or 1] }, rows)
  end
  if t.flowIn then
    rows[#rows + 1] = self:pinRow(data, kind, types, kinds, block, t, "flowIn", nil)
  end
  for _, name in ipairs(t.flowOuts or {}) do
    rows[#rows + 1] = self:pinRow(data, kind, types, kinds, block, t, "flow", { name = name })
  end
  -- its options: values that no pin carries, a choice as a dropdown and else a field of its kind, such as Message's name (DESIGN 13.9)
  for _, option in ipairs(t.options or {}) do
    local value = block.values and block.values[option.name]
    if value == nil then
      value = option.default -- what the engine builds with while the block holds none
    end
    local function set(new)
      self:change("Change " .. option.name, function(d)
        local b = blockOf(d, block.id)
        if b then
          b.values = b.values or {}
          b.values[option.name] = new
          -- an option that gives the block's pins, as an expression's text: the wires and values of pins that it no longer
          -- gives go, on the block and on the blocks that its outputs fed (DESIGN 13.9)
          if t.pinsOf then
            dropStale(d, b, types)
          end
        end
      end, block.id .. "." .. option.name)
    end
    local id = block.id .. ":option:" .. option.name
    local control
    -- an option of a component type, as Get Component's, opens a menu of the project's types by where each comes from, as Add
    -- component's (DESIGN 13.9)
    local choices = option.choices
    if option.types then
      control = ui.button(value and value ~= "" and (value .. "  ▾") or "Type  ▾", { id = id, tooltip = "Component type",
        onClick = function()
          self.panel:openMenu(shared.componentMenu(project.typeNames(), set))
        end })
    elseif type(choices) == "table" then
      local selected = 0
      for i, choice in ipairs(choices) do
        if choice == value then
          selected = i
        end
      end
      control = ui.dropdown(selected, choices, { id = id, width = 120, placeholder = option.types and "Type" or nil,
        onChange = function(i)
          set(choices[i])
        end })
    else
      control = valueField(id, option.kind or "string", value, set, t.pinsOf and 180 or 120)
    end
    rows[#rows + 1] = ui.row({ gap = 6, align = "center" }, { ui.text(option.name), control or false })
  end
  for _, input in ipairs(t.inputs or {}) do
    rows[#rows + 1] = self:pinRow(data, kind, types, kinds, block, t, "in", input)
  end
  -- a block that gets a property names it in a dropdown of the graph's properties, or, when a wire gives it another component, of
  -- that component's type's, whose kind it keeps, as the engine knows no other type's properties (DESIGN 6.8)
  if t.property then
    local names, decls, selected = {}, {}, 0
    local other = block.inputs and block.inputs.component
    local list = data.properties or {}
    if other then
      local from, output = wires.parse(other)
      local typeName = from and kinds[from] and kinds[from].outputs[output]
      local info = typeName and project.typeInfo(typeName)
      list = info and info.properties or {}
    end
    for _, p in ipairs(list) do
      names[#names + 1] = p.name
      decls[#names] = p
      if block.values and p.name == block.values.name then
        selected = #names
      end
    end
    rows[#rows + 1] = ui.dropdown(selected, names, { id = block.id .. ":property", width = 120, placeholder = "Property",
      onChange = function(i)
        self:change("Change Property", function(d)
          local b = blockOf(d, block.id)
          if b then
            b.values = b.values or {}
            b.values.name = names[i]
            b.values.kind = other and decls[i].kind or nil
          end
        end)
      end })
    -- a property of the graph's own shows its default under its name on Get Property, as the properties' list does, and either edits it (DESIGN 13.9)
    local index = block.type == "property.get" and not other and block.values and block.values.name
    for i, p in ipairs(index and data.properties or {}) do
      if p.name == index then
        rows[#rows + 1] = self:defaultField(i, p, block.id .. ":default", 160) or false
      end
    end
  end
  for _, output in ipairs(t.outputs or {}) do
    rows[#rows + 1] = self:pinRow(data, kind, types, kinds, block, t, "out", output)
  end
  -- an ira-shader's block shows a picture of its value as wide as the block, which the eye at its title's end hides (DESIGN 13.9); until
  -- the preview sends it, a blank square of the same size keeps its place
  if kind == "shader" then
    local folded = self:isFolded(data, types, block)
    if not folded then
      rows[#rows + 1] = ui.image(self.pictures[block.id] or blankPicture(), { id = block.id .. ":picture", fill = true })
    end
    rows[#rows + 1] = ui.button({ ui.icon(folded and "eyeClosed" or "eye") }, { id = block.id .. ":fold", slot = "title",
      tooltip = folded and "Show preview" or "Hide preview",
      onClick = function()
        self.folded[block.id] = not folded
        self.panel:redraw()
      end })
  end
  -- a block that the graph's error names is red, with the error as its tooltip (DESIGN 13.9)
  -- a problem inside a function's use names the use, then the block, c4k8wd_b3x9mz: shown on each of them (DESIGN 6.8)
  local problem = self.problem and self.problem.block
    and ("_" .. self.problem.block .. "_"):find("_" .. block.id .. "_", 1, true) and self.problem.message
    or self.gone and self.gone[block.id]
  local warning = not problem and self.warnings and self.warnings[block.id]
  -- a Message of a package's message says when it is sent, as its entry in the list does (DESIGN 6.8, 13.9)
  local doc = (self.liveCalls and self.liveCalls[block.id] or {}).doc
  if block.type == "event.message" and block.values and block.values.name then
    doc = self:messageDocs()[block.values.name]
  end
  return ui.block({ id = block.id, x = block.x or 0, y = block.y or 0, title = t.label or block.type,
    color = problem and "error" or warning and "warning" or familyColor(t.family),
    tooltip = problem or warning and ("%s\n%s"):format(warning, doc or t.doc or "") or doc or t.doc or nil }, rows)
end

-- The wires of the board, each at its end that takes one, in its output's colour.
local function boardWires(data, kinds)
  local out = {}
  for _, block in ipairs(data.blocks or {}) do
    for input, from in pairs(block.inputs or {}) do
      local source, output = from:match("^([^.]*)%.(.*)$")
      if source then
        local k = kinds[source] and kinds[source].outputs[output] or "any"
        out[#out + 1] = { from = pinId(source, "out", output), to = pinId(block.id, "in", input), color = kindColor(k) }
      end
    end
    for name, to in pairs(block.flow or {}) do
      out[#out + 1] = { from = pinId(block.id, "flow", name), to = pinId(to, "flowIn"), color = FLOW }
    end
  end
  table.sort(out, function(a, b)
    return a.to < b.to
  end)
  return out
end

-- The panel's point of a point of the board, from ui.boardPoint, which the view's place and zoom make a line of.
function Graph:panelPoint(x, y)
  local x0, y0 = ui.boardPoint(self.panel, "board", 0, 0)
  local x1, y1 = ui.boardPoint(self.panel, "board", 1, 1)
  local zx, zy = x1 - x0, y1 - y0
  if not x0 or zx == 0 or zy == 0 then
    return 0, 0
  end
  return (x - x0) / zx, (y - y0) / zy
end

-- What the list of blocks offers (DESIGN 13.9): each type that the graph's kind offers, and in an ira-script each call of the
-- annotations (calls.lua), as a call's block, with its place in the submenus. Each is { name, t, call, place }.
function Graph:offers(kind, types)
  local list = {}
  for name, t in pairs(types) do
    local fits = false
    for _, g in ipairs(t.graphs or {}) do
      fits = fits or g == kind
    end
    if fits and t.listed ~= false then
      list[#list + 1] = { name = name, t = t, label = t.label or name }
    end
  end
  -- the messages that the project's packages send, each a Message of its name and arguments, under its package (DESIGN 6.8)
  local messageType = types["event.message"]
  if messageType and kind == "script" then
    local ok, messages = pcall(calls.messages)
    self.messages = nil
    for _, m in ipairs(ok and messages or {}) do
      list[#list + 1] = { name = "event.message", t = messageType, label = m.label, group = m.place, tooltip = m.doc,
        values = { name = m.name, arguments = m.arguments } }
    end
  end
  local callType = types["call.function"]
  if callType then
    local ok, entries = pcall(calls.entries, kind)
    for _, entry in ipairs(ok and entries or {}) do
      list[#list + 1] = { name = "call.function", t = callType, call = entry.call, place = entry.place, label = entry.call.label }
    end
  end
  return list
end

-- Adds a block of an offer at a place of the board, joined to the pin that a dropped wire came from, through the new block's pin
-- given, as ":in:value"; refuses, with why, a second block of an event (DESIGN 6.8).
function Graph:addOffer(data, kind, types, offer, bx, by, fromPin, pin)
  local can, why = canAdd(data, kind, types, offer.name, offer.values)
  if not can then
    console.add(("%s cannot be added: %s"):format(offer.label, tostring(why)), "warn", nil, "onlr")
    return
  end
  local made
  self:change(offer.newProperty and "Add Property" or "Add Block", function(d)
    if offer.newProperty then
      d.properties = d.properties or {}
      d.properties[#d.properties + 1] = format.copy(offer.newProperty)
    end
    made = newBlock(d, offer.name, offer.t, bx, by, offer.call)
    for k, v in pairs(offer.values or {}) do
      made.values = made.values or {}
      made.values[k] = v
    end
    if offer.property then
      made.values = made.values or {}
      made.values.name = offer.property
    end
    if fromPin and pin and pin ~= "" then
      join(d, fromPin, made.id .. pin)
    end
  end)
  if made then
    self:choose({ made.id })
  end
end

-- The pin of a new block of an offer that a dropped wire's pin can join, as ":in:value", "" for no wire, or nil when none can. A
-- type is tried on a copy of the graph that holds the block; a call, of which there are many, by its pins' kinds alone, as
-- wires.meet weighs them, and the join itself checks the rest.
local function pinFor(data, kind, types, kinds, offer, fromPin, bx, by)
  if not fromPin then
    return ""
  end
  if offer.call then
    local id, side, name = parsePin(fromPin)
    local k = kinds[id] or { inputs = {}, outputs = {} }
    local call = offer.call
    if side == "out" then
      for _, input in ipairs(call.inputs) do
        if wires.meet(k.outputs[name] or "any", input.kind, kind) then
          return ":in:" .. input.name
        end
      end
    elseif side == "in" then
      for _, output in ipairs(call.outputs) do
        if wires.meet(output.kind, k.inputs[name] or "any", kind) then
          return ":out:" .. output.name
        end
      end
    elseif side == "flow" then
      return not call.pure and ":flowIn" or nil
    elseif side == "flowIn" then
      return not call.pure and ":flow:out" or nil
    end
    return nil
  end
  local copy = format.copy(data)
  if offer.newProperty then
    copy.properties = copy.properties or {}
    copy.properties[#copy.properties + 1] = offer.newProperty
  end
  local made = newBlock(copy, offer.name, offer.t, bx, by)
  for k, v in pairs(offer.values or {}) do
    made.values = made.values or {}
    made.values[k] = v
  end
  if offer.property then
    made.values = made.values or {}
    made.values.name = offer.property
  end
  local t = wires.typeOf({ [offer.name] = offer.t }, made) --[[@as onlr.BlockType]]
  local sides = {}
  for _, input in ipairs(t.inputs or {}) do
    sides[#sides + 1] = pinId(made.id, "in", input.name)
  end
  for _, output in ipairs(t.outputs or {}) do
    sides[#sides + 1] = pinId(made.id, "out", output.name)
  end
  if t.flowIn then
    sides[#sides + 1] = pinId(made.id, "flowIn")
  end
  for _, out in ipairs(t.flowOuts or {}) do
    sides[#sides + 1] = pinId(made.id, "flow", out)
  end
  for _, candidate in ipairs(sides) do
    if canJoin(copy, kind, types, fromPin, candidate) then
      return (candidate:gsub("^[^:]+", ""))
    end
  end
end

-- A new property of a kind, named after its kind and a number that no property of the graph has, as curve1, with the kind's default.
local function newProperty(data, kind)
  local taken = {}
  for _, p in ipairs(data.properties or {}) do
    taken[p.name] = true
  end
  local n, base = 1, kind == "vector3" and "vector" or kind
  while taken[base .. n] do
    n = n + 1
  end
  return { name = base .. n, kind = kind, default = defaultOf(kind), item = kind == "list" and "number" or nil }
end

-- Whether an offer joins a dropped wire through a pin that takes any value, as Print's value or a call's of a table, not one of
-- the wire's own kind (DESIGN 13.9).
local function takesAny(offer)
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
local function knownKind(kinds, pin)
  local id, side, name = parsePin(pin)
  local k = kinds[id]
  local kind = k and (side == "out" and k.outputs[name] or side == "in" and k.inputs[name])
  if kind == "any" then
    kind = k.any
  end
  return kind ~= nil and kind ~= "any" and kind ~= "value"
end

-- The list of blocks, as a right click opens it on empty space (DESIGN 13.9): one of the core's menus, as a panel's tab has, with
-- Search first, a submenu for each family of blocks, and in an ira-script Calls, whose submenus are where each comes from,
-- Calls › LÖVE › audio › Source.
function Graph:openList(px, py, bx, by, fromPin)
  local data, kind, types = self:graph()
  if not data then
    return
  end
  ---@cast types table
  -- with a wire dropped on empty space, only the blocks that can join it, each with the pin that it joins (pinFor)
  local offers = {}
  local kinds = fromPin and pinKinds(data, kind, types) or {}
  for _, offer in ipairs(self:offers(kind, types)) do
    offer.pin = pinFor(data, kind, types, kinds, offer, fromPin, bx, by)
    if offer.pin then
      offers[#offers + 1] = offer
    end
  end
  -- a wire dropped on empty space is offered each property that it can carry, as Get and its name, else a new property of its kind,
  -- since only a property gives some kinds, such as an image or a gradient (DESIGN 13.9)
  local properties = {}
  local getType = fromPin and types["property.get"]
  if getType then
    for _, p in ipairs(data.properties or {}) do
      local offer = { name = "property.get", t = getType, label = "Get " .. p.name, property = p.name }
      offer.pin = pinFor(data, kind, types, kinds, offer, fromPin, bx, by)
      if offer.pin then
        properties[#properties + 1] = offer
      end
    end
    local id, _, name = parsePin(fromPin)
    local pinKind = kinds[id] and kinds[id].inputs[name]
    if not properties[1] and pinKind then
      for _, propertyKind in ipairs(PROPERTY_KINDS[kind] or {}) do
        -- a list is what a graph's property gives a table's pin
        if propertyKind == (pinKind == "table" and "list" or pinKind) then
          local new = newProperty(data, propertyKind)
          local offer = { name = "property.get", t = getType, label = ("New %s property"):format(propertyKind), property = new.name, newProperty = new }
          offer.pin = pinFor(data, kind, types, kinds, offer, fromPin, bx, by)
          if offer.pin then
            properties[1] = offer
          end
        end
      end
    end
  end
  table.sort(offers, function(a, b)
    if (a.t.order or 0) ~= (b.t.order or 0) then
      return (a.t.order or 0) < (b.t.order or 0)
    end
    return a.label:lower() < b.label:lower()
  end)
  local basic = {}
  for _, k in ipairs(wires.KINDS.script) do
    basic[k] = true
  end
  -- a call that gives an object of a class, as body:get gives a love.Body, says so last in its tooltip, so the list's search,
  -- which reads tooltips, finds it by the class, Body (DESIGN 13.9)
  local function givesOf(call)
    local classes = {}
    for _, out in ipairs(call and call.outputs or {}) do
      if not basic[out.kind] and out.kind ~= "value" and out.kind ~= "any" then
        classes[#classes + 1] = out.kind
      end
    end
    return classes[1] and ("Gives " .. table.concat(classes, ", ")) or nil
  end
  local function entryOf(offer)
    -- its tooltip says what the block does, as the block's own does (DESIGN 13.9)
    local tooltip = offer.tooltip or offer.t.doc or (offer.call and offer.call.doc) or nil
    local gives = offer.call and givesOf(offer.call)
    if gives then
      tooltip = tooltip and (tooltip .. "\n" .. gives) or gives
    end
    return { label = offer.label, tooltip = tooltip, onClick = function()
      self:addOffer(assert(data), kind, types, offer, bx, by, fromPin, offer.pin)
    end }
  end
  local entries = {}
  -- on empty space, New property first: a submenu of the graph's kinds of property, each of which adds one of its kind and a Get
  -- Property block of it where the click was, as a wire dropped there offers one of the wire's kind (DESIGN 13.9)
  if not fromPin and types["property.get"] then
    local newEntries = {}
    for _, propertyKind in ipairs(PROPERTY_KINDS[kind] or {}) do
      local new = newProperty(data, propertyKind)
      newEntries[#newEntries + 1] = entryOf({ name = "property.get", t = types["property.get"], label = propertyKind, property = new.name,
        newProperty = new, pin = "", tooltip = ("Create %s property %s and add a Get block"):format(propertyKind, new.name) })
    end
    entries[#entries + 1] = { label = "New property", entries = newEntries }
    entries[#entries + 1] = { label = "New frame", tooltip = "Add a frame here, a titled box that groups blocks", onClick = function()
      self:addFrame(bx, by)
    end }
    entries[#entries + 1] = { line = true }
  end
  -- the properties first, each a block of its own
  for _, offer in ipairs(properties) do
    entries[#entries + 1] = entryOf(offer)
  end
  if properties[1] and offers[1] then
    entries[#entries + 1] = { line = true }
  end
  -- the families' submenus and Calls, of a list of offers, added to entries
  local function addMenus(list)
    local start = #entries
    local families, callsMenu = {}, nil
    for _, offer in ipairs(list) do
      if offer.call then
        -- the calls' submenus, by their places, in the order that they first come; each submenu's calls after its own submenus
        callsMenu = callsMenu or { label = "Calls", entries = {}, menus = {} }
        local at = callsMenu
        for _, part in ipairs(offer.place) do
          if not at.menus[part] then
            at.menus[part] = { label = part, entries = {}, menus = {}, calls = {} }
            at.entries[#at.entries + 1] = at.menus[part]
          end
          at = at.menus[part]
        end
        at.calls[#at.calls + 1] = entryOf(offer)
      else
        local family = offer.t.family or "other"
        if not families[family] then
          families[family] = { label = family:sub(1, 1):upper() .. family:sub(2), entries = {}, groups = {}, loose = {} }
          entries[#entries + 1] = families[family]
        end
        -- a type of a group, as an event's Keyboard, is in its family's submenu of that group, in the engine's order
        local menu = families[family]
        local group = offer.group or offer.t.group
        if group then
          if not menu.groups[group] then
            menu.groups[group] = { label = group, entries = {} }
            menu.entries[#menu.entries + 1] = menu.groups[group]
          end
          local list = menu.groups[group].entries
          list[#list + 1] = entryOf(offer)
        else
          menu.loose[#menu.loose + 1] = entryOf(offer)
        end
      end
    end
    -- a submenu holds its submenus, then its calls; the core's menu reads only label and entries
    local function finish(menu)
      for _, sub in ipairs(menu.entries) do
        finish(sub)
      end
      table.sort(menu.entries, function(a, b)
        return a.label:lower() < b.label:lower()
      end)
      table.sort(menu.calls or {}, function(a, b)
        return a.label:lower() < b.label:lower()
      end)
      if menu.calls and menu.calls[1] and menu.entries[1] then
        menu.entries[#menu.entries + 1] = { line = true }
      end
      for _, call in ipairs(menu.calls or {}) do
        menu.entries[#menu.entries + 1] = call
      end
      menu.menus, menu.calls = nil, nil
    end
    -- a family's groups, then its types of none, after a line
    for _, menu in pairs(families) do
      if menu.entries[1] and menu.loose[1] then
        menu.entries[#menu.entries + 1] = { line = true }
      end
      for _, entry in ipairs(menu.loose) do
        menu.entries[#menu.entries + 1] = entry
      end
      menu.groups, menu.loose = nil, nil
    end
    if callsMenu then
      finish(callsMenu)
      if #entries > start then
        entries[#entries + 1] = { line = true }
      end
      entries[#entries + 1] = callsMenu
    end
  end
  -- a dropped wire's offers that join it only through a pin that takes any value, as Print's, after the others under a heading of
  -- their own, so a value's own blocks come first (DESIGN 13.9)
  local exact, loose = {}, {}
  for _, offer in ipairs(offers) do
    if fromPin and takesAny(offer) and knownKind(kinds, fromPin) then
      loose[#loose + 1] = offer
    else
      exact[#exact + 1] = offer
    end
  end
  addMenus(exact)
  if loose[1] then
    if entries[1] then
      entries[#entries + 1] = { line = true }
    end
    entries[#entries + 1] = { label = "Takes any value", heading = true }
    addMenus(loose)
  end
  if not entries[1] then
    entries[1] = { label = "No block can join this wire", enabled = false }
  end
  self.panel:openMenu(entries)
end

-- The row of a list property's item kind, Of, in the properties' list (DESIGN 13.9).
function Graph:itemKindRow(index, p, pid)
  local selected = 0
  for k, name in ipairs(ITEM_KINDS) do
    if name == (p.item or "number") then
      selected = k
    end
  end
  return ui.row({ gap = 4, align = "center", tooltip = "What each row of the list holds; add the rows in the Inspector" }, {
    ui.text("Of", { style = STYLES.note, width = LABEL_WIDTH }),
    ui.dropdown(selected, ITEM_KINDS, { id = pid .. ":item", grow = 1, onChange = function(k)
      self:setProperty(index, "item", ITEM_KINDS[k])
    end }),
  })
end

-- The properties' list at the panel's left (DESIGN 13.9): each one's name, kind and default, and a button that adds one. A property
-- dragged onto the board makes a block that gets it.
function Graph:propertiesList(data, kind)
  local rows, properties = {}, {}
  local kinds = PROPERTY_KINDS[kind] or PROPERTY_KINDS.script
  for i, p in ipairs(data.properties or {}) do
    local pid = "property:" .. i
    local selected = 0
    for k, name in ipairs(kinds) do
      if name == p.kind then
        selected = k
      end
    end
    local desc = type(p.options) == "table" and type(p.options.description) == "string" and p.options.description or ""
    local hasDesc = desc ~= ""
    local descOpen = self.openDescriptions[p.name] == true
    properties[#properties + 1] = ui.column({ id = pid, gap = 4, padding = 4, background = "hover",
      tooltip = kind == "script" and "Drag onto the graph to get (hold Alt to set)"
        or "Drag onto the graph to get",
      onDrag = function()
        return PROPERTY, p.name
      end }, {
      ui.row({ gap = 4, align = "center" }, {
        ui.field(p.name, { id = pid .. ":name", grow = 1, tooltip = "Property name",
          onSubmit = function(name)
            self:renameProperty(i, name)
          end }),
        ui.button({ { icon = "info", color = hasDesc and "accent" or "textDim" } }, {
          id = pid .. ":descToggle",
          tooltip = hasDesc and (desc .. " (click to edit)") or "Add description shown in Inspector tooltip",
          onClick = function()
            self.openDescriptions[p.name] = not self.openDescriptions[p.name] or nil
            self.panel:redraw()
          end,
        }),
        ui.button("×", { id = pid .. ":remove", tooltip = "Remove property", onClick = function()
          self:removeProperty(i)
        end }),
      }),
      ui.row({ gap = 4, align = "center" }, {
        ui.text("Kind", { style = STYLES.note, width = LABEL_WIDTH }),
        ui.dropdown(selected, kinds, { id = pid .. ":kind", grow = 1, onChange = function(k)
          self:setProperty(i, "kind", kinds[k])
        end }),
      }),
      -- its default, what a new component of the type starts with, which the inspector changes for each node, as a Lua script's
      -- type gives its defaults, as the owner chose on 2026-12-22 (DESIGN 13.9)
      -- a list has no default: the kind of its rows, which the inspector fills for each node (DESIGN 6.2)
      p.kind == "list" and self:itemKindRow(i, p, pid) or ui.row({ gap = 4, align = "center", tooltip = "What a new component starts with; the Inspector sets each node's own" }, {
        ui.text("Default", { style = STYLES.note, width = LABEL_WIDTH }),
        not UNDER[p.kind] and valueField(pid .. ":default", p.kind, p.default, function(value)
          self:setProperty(i, "default", value)
        end, LIST_WIDTH - 48 - LABEL_WIDTH) or false,
      }),
      -- a colour's, a gradient's, a curve's and an image's default is under its label, as wide as the list, as it does not fit beside it
      UNDER[p.kind] and self:defaultField(i, p, pid .. ":default", LIST_WIDTH - 40) or false,
      descOpen and ui.column({ gap = 4 }, {
        ui.text("Description", { style = STYLES.note }),
        ui.field(desc, { id = pid .. ":desc", stretch = true, wrap = true, placeholder = "Inspector tooltip",
          tooltip = "Shown in the Inspector tooltip for this property",
          onSubmit = function(value)
            self:setPropertyDescription(i, value)
          end }),
      }) or false,
    })
  end
  properties[#properties + 1] = ui.button("Add property", { id = "property:add", stretch = true, tooltip = "Add a property shown in the Inspector",
    onClick = function()
      self:addProperty()
    end })
  -- inside a function, its own list first, then the graph's properties, which its blocks get and set too (DESIGN 13.9)
  if data.inside then
    rows = self:functionList(data, kind)
    rows[#rows + 1] = ui.section("Properties", { id = "properties" }, properties)
    return ui.scroll({ id = "list", width = LIST_WIDTH, grow = 0, padding = 8, gap = 8 }, rows)
  end
  -- type/shader description, folded while empty so the sidebar stays compact (DESIGN 6.8, 13.9)
  do
    local typeDesc = type(data.description) == "string" and data.description or ""
    local descOpen = self.descOpen
    if descOpen == nil then
      descOpen = typeDesc ~= ""
    end
    local placeholder = kind == "script" and "Short summary shown in Inspector" or "Short summary for this shader"
    local tip = kind == "script" and "Shown in the Inspector heading tooltip" or "Saved as a comment in Copy as GLSL"
    rows[#rows + 1] = ui.section("Description", { id = "description", open = descOpen,
      onChange = function(open)
        self.descOpen = open
        self.panel:redraw()
      end }, {
      ui.field(typeDesc, { id = "description:text", stretch = true, wrap = true, placeholder = placeholder,
        tooltip = tip,
        onSubmit = function(value)
          self:setDescription(value)
        end }),
    })
  end
  rows[#rows + 1] = ui.section("Properties", { id = "properties" }, properties)
  -- the graph's functions, each a button that goes into it, and one that adds one (DESIGN 13.9)
  local functions = {}
  for i, f in ipairs(data.functions or {}) do
    functions[#functions + 1] = ui.row({ id = "function:" .. i, gap = 4, align = "center" }, {
      ui.button(f.name or "Function", { id = "function:" .. i .. ":open", grow = 1, tooltip = "Edit its blocks",
        onClick = function()
          self:enter(f.id)
        end }),
      ui.button("×", { id = "function:" .. i .. ":remove", tooltip = "Delete the function and the blocks that use it",
        onClick = function()
          self:removeFunction(f.id)
        end }),
    })
  end
  functions[#functions + 1] = ui.button("Add function", { id = "function:add", stretch = true,
    tooltip = "Add a function: blocks that one block stands for, used as often as you like", onClick = function()
      self:addFunction()
    end })
  rows[#rows + 1] = ui.section("Functions", { id = "functions" }, functions)
  -- an ira-script's needs, the types that its component needs on its node, as a script's (DESIGN 6.6, 13.9): the inspector adds
  -- them with it, and keeps them while it is there
  if kind == "script" then
    local needs = {}
    for i, need in ipairs(data.needs or {}) do
      needs[#needs + 1] = ui.row({ id = "need:" .. i, gap = 4, align = "center" }, {
        ui.text(tostring(need), { grow = 1 }),
        ui.button("×", { id = "need:" .. i .. ":remove", tooltip = "Remove required component " .. tostring(need), onClick = function()
          self:change("Remove Need", function(d)
            table.remove(d.needs or {}, i)
            if d.needs and not d.needs[1] then
              d.needs = nil
            end
          end)
        end }),
      })
    end
    needs[#needs + 1] = ui.button("Add need", { id = "need:add", stretch = true,
      tooltip = "Add a required component",
      onClick = function()
        local own = self.file and project.graphType(self.file)
        local offered = {}
        for _, name in ipairs(project.typeNames()) do
          local taken = name == own
          for _, need in ipairs(data.needs or {}) do
            taken = taken or need == name
          end
          if not taken then
            offered[#offered + 1] = name
          end
        end
        self.panel:openMenu(shared.componentMenu(offered, function(name)
          self:change("Add Need", function(d)
            d.needs = d.needs or {}
            d.needs[#d.needs + 1] = name
          end)
        end))
      end })
    rows[#rows + 1] = ui.section("Needs", { id = "needs" }, needs)
  end
  if kind == "shader" then
    rows[#rows + 1] = ui.button("Copy as GLSL", { id = "copyGlsl", stretch = true,
      tooltip = "Export generated GLSL code to a separate file (keeps this graph)",
      onClick = function()
        self:copyAsGlsl()
      end })
  else
    rows[#rows + 1] = ui.button("Copy as Lua script", { id = "copyLua", stretch = true,
      tooltip = "Export generated Lua code to components/ (keeps this graph)",
      onClick = function()
        self:copyAsLua()
      end })
    rows[#rows + 1] = ui.button("Convert to script", { id = "convertLua", stretch = true,
      tooltip = "Replace this graph with a Lua script in components/",
      onClick = function()
        self:convertToScript()
      end })
  end
  return ui.scroll({ id = "list", width = LIST_WIDTH, grow = 0, padding = 8, gap = 8 }, rows)
end

-- Draws the panel again after an answer that comes later, such as the preview's, unless the panel closed meanwhile.
function Graph:redrawOpen()
  if graphs[self.panel] == self then
    self.panel:redraw()
  end
end

---Copy as GLSL (DESIGN 13.9): asks the preview for the ira-shader's whole built code, then for a file's name, a .glsl beside the
---graph unless the user chooses another, and writes the code there, which the user then owns. The graph stays as it is.
function Graph:copyAsGlsl()
  local path = self.file
  if not path or self.kind ~= "shader" then
    return
  end
  runners.askBuild(path, function(answer)
    if not answer.code then
      local problem = answer.error or {}
      self.problem = { block = problem.block, message = tostring(problem.message) }
      console.add(path .. " cannot be built: " .. tostring(problem.message), "error", nil, "onlr")
      self:redrawOpen()
      return
    end
    local code = answer.code
    ecs.dialog.show({ type = "saveFile", filters = { { name = "GLSL", pattern = "glsl" } },
      location = project.folder() .. path:gsub("%.lua$", ".glsl") }, function(files)
      local target = files and files[1]
      if not target then
        return
      end
      if not target:match("%.glsl$") then
        target = target .. ".glsl"
      end
      local out = io.open(target, "wb")
      if not out then
        console.add("Copy as GLSL cannot write " .. target, "error", nil, "onlr")
        return
      end
      out:write("// Copied from " .. path .. " by Copy as GLSL: this file is yours now, and the graph does not change it\n", code, "\n")
      out:close()
      console.add("Wrote " .. target, "info", nil, "onlr")
    end)
  end)
end

-- Asks the preview for an ira-script's built Lua, and gives it to done; a graph that cannot be built is marked, and said in the console.
function Graph:builtLua(done)
  local path = self.file
  if not path or self.kind ~= "script" then
    return
  end
  runners.askBuild(path, function(answer)
    if not answer.code then
      local problem = answer.error or {}
      self.problem = { block = problem.block, message = tostring(problem.message) }
      console.add(path .. " cannot be built: " .. tostring(problem.message), "error", nil, "onlr")
      self:redrawOpen()
      return
    end
    done(answer.code)
  end)
end

---Copy as Lua script (DESIGN 13.9): asks for a file's name, components/<name>_generated.lua unless the user chooses another, and writes
---the ira-script's built Lua there, which the user then owns. The graph stays as it is. A name that the graph's type has is refused, as
---a script and an ira-script of one name stop the project loading (DESIGN 6.1): Convert to script replaces the graph instead.
function Graph:copyAsLua()
  local path = self.file
  if not path then
    return
  end
  self:builtLua(function(code)
    local name = path:match("([^/]*)%.lua$")
    local folder = project.folder()
    ecs.dialog.show({ type = "saveFile", filters = { { name = "Lua", pattern = "lua" } },
      location = folder .. "components/" .. name .. "_generated.lua" }, function(files)
      local target = files and files[1]
      if not target then
        return
      end
      if not target:match("%.lua$") then
        target = target .. ".lua"
      end
      local relative = target:sub(1, #folder) == folder and target:sub(#folder + 1) or nil
      if relative and relative:match("^components/") and relative:match("([^/]*)%.lua$") == name then
        console.add(("Copy as Lua script does not write %s: a script and the ira-script %s would both be the type %s, and the project would not load. Choose another name, or use Convert to script, which replaces the graph"):format(relative, path, name), "warn", nil, "onlr")
        return
      end
      local out = io.open(target, "wb")
      if not out then
        console.add("Copy as Lua script cannot write " .. target, "error", nil, "onlr")
        return
      end
      out:write("-- Copied from ", path, " by Copy as Lua script: this file is yours now, and the graph does not change it.\n",
        "-- Do not rename it to ", name, ".lua while the graph is there: a script and an ira-script of one name stop the project loading.\n",
        code, "\n")
      out:close()
      console.add("Wrote " .. target, "info", nil, "onlr")
    end)
  end)
end

---Convert to script (DESIGN 13.9): after asking, writes the ira-script's built Lua into components/<name>.lua, a script of the graph's
---type's name, so the nodes that use the graph use the script, and moves the graph to the system's trash, so a mistake can be undone
---there. It refuses when that script is there already.
function Graph:convertToScript()
  local path = self.file
  if not path or self.kind ~= "script" then
    return
  end
  local name = path:match("([^/]*)%.lua$")
  local relative = "components/" .. name .. ".lua"
  local folder = project.folder()
  if fs.info(folder .. relative) then
    console.add(("Convert to script does not replace %s: %s is there already"):format(path, relative), "warn", nil, "onlr")
    return
  end
  local answer = ecs.dialog.showMessage("Convert to script",
    ("Replace the ira-script %s with the script %s? Its nodes then use the script, and the graph goes to the trash."):format(path, relative),
    { "Convert", "Cancel" })
  if answer ~= 1 then
    return
  end
  self:builtLua(function(code)
    local out = io.open(folder .. relative, "wb")
    if not out then
      console.add("Convert to script cannot write " .. relative, "error", nil, "onlr")
      return
    end
    out:write("-- Converted from the ira-script ", path, " by Convert to script.\n", code, "\n")
    out:close()
    -- the graph is saved first, so the editor holds no change of a file that is gone
    project.saveFile(path)
    local ok, why = fs.trash(folder .. path)
    if not ok then
      console.add(("Wrote %s, but %s could not go to the trash: %s. Delete it, as a script and an ira-script of one name stop the project loading"):format(relative, path, tostring(why)), "error", nil, "onlr")
      return
    end
    for _, other in pairs(graphs) do
      if other.file == path then
        other:show(nil)
      end
    end
    console.add(("Converted %s into %s"):format(path, relative), "info", nil, "onlr")
  end)
end

-- Lets go of the blocks' pictures, and of the preview's view of them.
function Graph:dropPictures()
  for id, picture in pairs(self.pictures) do
    draw.freeImage(picture)
    self.pictures[id] = nil
  end
  if self.pictureView then
    runners.setShaderView(self.pictureView, nil)
    self.pictureView, self.asked = nil, nil
  end
end

-- What the preview says of the blocks' pictures: a frame of them, one under another in the order asked, or the graph's error.
function Graph:onPictures(kind, message, block, size)
  if kind == "error" then
    self.problem = message.message and { block = message.block, message = message.message } or nil
    self.panel:redraw()
    return
  end
  local ids, w, h = message.blocks or {}, message.width, message.height
  if not block or #ids == 0 or type(w) ~= "number" or type(h) ~= "number" or size ~= w * h * 4 then
    return
  end
  local each = h / #ids
  local bytes = w * each * 4
  local from = ffi.cast("uint8_t*", block)
  local keep = {}
  for i, id in ipairs(ids) do
    local sb = buffer.new()
    sb:set(from + (i - 1) * bytes, bytes)
    local picture = self.pictures[id]
    local pw, ph = 0, 0
    if picture then
      pw, ph = draw.imageSize(picture)
    end
    if picture and pw == w and ph == each then
      draw.setImagePixels(picture, sb)
    else
      if picture then
        draw.freeImage(picture)
      end
      self.pictures[id] = draw.newImage(w, each, sb)
    end
    keep[id] = true
  end
  for id, picture in pairs(self.pictures) do
    if not keep[id] then
      draw.freeImage(picture)
      self.pictures[id] = nil
    end
  end
  self.panel:redraw()
end

-- Asks the preview for the pictures of an ira-shader's blocks that the view shows and that are not folded, at the surface's
-- pixels, when they differ from what it asked last (DESIGN 13.9). A block that the board does not show yet is asked too.
function Graph:askPictures(data, kind, types)
  -- a function's blocks have no pictures: what they are given is each use's (DESIGN 13.9)
  if kind ~= "shader" or data.inside then
    self:dropPictures()
    return
  end
  local width, height = self.width or 0, self.height or 0
  local list = {}
  for _, block in ipairs(data.blocks or {}) do
    local r = ui.rect(self.panel, block.id)
    local shown = not r or (r.x < width and r.y < height and r.x + r.width > 0 and r.y + r.height > 0)
    if types[block.type] and not self:isFolded(data, types, block) and shown then
      list[#list + 1] = block.id
    end
  end
  local size = math.floor(PICTURE * self.scale + 0.5)
  local key = self.file .. "|" .. size .. "|" .. table.concat(list, ",")
  if key == self.asked then
    return
  end
  self.asked = key
  self.pictureView = self.pictureView or runners.newShaderView()
  runners.setShaderView(self.pictureView, { kind = "blocks", path = self.file, width = size, height = size, blocks = list },
    function(what, message, block, bytes)
      self:onPictures(what, message, block, bytes)
    end)
end

function Graph:view(surface)
  self.scale = surface.scale
  self.width, self.height = surface.width / surface.scale, surface.height / surface.scale
  local data, kind, types, why = self:graph()
  if not data then
    self:dropPictures()
    return ui.column({ id = "root", grow = 1, padding = 8 }, { fields.empty(why or "") })
  end
  ---@cast kind string
  ---@cast types table
  local kinds = pinKinds(data, kind, types)
  -- what is likely wrong, though the graph builds: amber blocks, each with why as its tooltip (DESIGN 13.9)
  local ok, warnings = pcall(wires.warnings, data, types, kind)
  self.warnings = {}
  self.warned = self.warned or {}
  for _, w in ipairs(ok and warnings or {}) do
    self.warnings[w.block] = self.warnings[w.block] or w.message
    -- the console says each once, by its graph, block and message, as the owner chose on 2026-12-22
    local key = tostring(self.file) .. "\0" .. tostring(w.block) .. "\0" .. w.message
    if not self.warned[key] then
      self.warned[key] = true
      local b = blockOf(data, w.block)
      local t = b and types[b.type]
      console.add(("%s: %s: %s"):format(tostring(self.file), t and t.label or tostring(w.block), w.message), "warn", nil, "onlr")
    end
  end
  local blocks, selected = {}, {}
  -- the frames, which the board draws behind the blocks (DESIGN 13.9)
  for _, frame in ipairs(data.frames or {}) do
    blocks[#blocks + 1] = ui.frame({ id = frame.id, x = frame.x, y = frame.y, width = frame.width, height = frame.height,
      title = frame.title, color = frame.color or FRAME_GREY })
    if self.chosen[frame.id] then
      selected[#selected + 1] = frame.id
    end
  end
  ---@type ui.Element
  for _, block in ipairs(data.blocks or {}) do
    blocks[#blocks + 1] = self:blockElement(data, kind, types, kinds, block)
    if self.chosen[block.id] then
      selected[#selected + 1] = block.id
    end
  end
  local board = ui.board({
      id = "board",
      grow = 1,
      selected = selected,
      wires = boardWires(data, kinds),
      -- choosing is the node view's: a press chooses a block, Shift or Ctrl adds one, a rectangle chooses those it touches
      onSelect = function(id, how, between)
        if how == "toggle" then
          self.chosen[id] = not self.chosen[id] or nil
        elseif how == "range" then
          self.chosen = {}
          for _, each in ipairs(between or {}) do
            self.chosen[each] = true
          end
        elseif id then
          self.chosen = { [id] = true }
        end
        self.panel:redraw()
      end,
      -- a drag of blocks moves them as one change, at its end; a frame's moves the blocks inside it too, and its corner sizes it
      onMove = function(places)
        local count, frames, sized = 0, 0, false
        for id, place in pairs(places) do
          count = count + 1
          frames = frames + (frameOf(data, id) and 1 or 0)
          sized = sized or place.width ~= nil
        end
        local label = sized and "Resize Frame" or frames > 0 and "Move Frame" or count == 1 and "Move Block" or "Move Blocks"
        self:change(label, function(d)
          for id, place in pairs(places) do
            local b = blockOf(d, id) or frameOf(d, id)
            if b then
              b.x, b.y = math.floor(place.x + 0.5), math.floor(place.y + 0.5)
              if place.width then
                b.width, b.height = math.floor(place.width + 0.5), math.floor(place.height + 0.5)
              end
            end
          end
        end)
      end,
      -- a double click on a frame's title renames it; on a block that uses a function, goes into the function (DESIGN 13.9)
      onOpen = function(id)
        local b = blockOf(data, id)
        local t = b and types[b.type]
        if frameOf(data, id) then
          self:frameMenu(id)
        elseif t and t.func then
          self:enter(t.func)
        end
      end,
      -- a right click on a block opens its menu; on empty space, the list of blocks, which adds one there
      onMenu = function(x, y, block)
        if block and frameOf(data, block) then
          self:frameMenu(block)
          return
        elseif block then
          self:blockMenu(block)
          return
        end
        local bx, by = ui.boardPoint(self.panel, "board", x, y)
        self:openList(x, y, bx, by, nil)
      end,
      -- a wire dropped on empty space opens the list with the blocks that it can join; a property dropped makes a block that gets it
      onDragOver = function(dataType, _, _, _, block)
        return (dataType == PIN or dataType == PROPERTY) and block == nil
      end,
      onDrop = function(dataType, value, x, y, block)
        if block then
          return
        end
        if dataType == PIN then
          local px, py = self:panelPoint(x, y)
          self:openList(px, py, x, y, value)
        elseif dataType == PROPERTY then
          -- with Alt, a block that sets it (similar to Unreal's variables); an ira-shader's property is only got (DESIGN 13.9)
          local typeName = self.dropAlt and kind == "script" and "property.set" or "property.get"
          if not types[typeName] then
            return
          end
          local made
          self:change("Add Block", function(d)
            made = newBlock(d, typeName, types[typeName], x, y)
            made.values = made.values or {}
            made.values.name = value
          end)
          if made then
            self:choose({ made.id })
          end
        end
      end,
    }, blocks)
  self.shown = ui.row({ id = "root", grow = 1 }, {
    self:propertiesList(data, kind),
    ui.separator({ vertical = true }),
    -- inside a function, the path back above its blocks (DESIGN 13.9)
    data.inside and ui.column({ grow = 1 }, { self:pathBar(data), ui.separator(), board }) or board,
  })
  ---@cast kind string
  self:askPictures(data, kind, types)
  return self.shown
end

-- A wire dropped on a pin that refuses it: the console says why, as wires.lua gives it (DESIGN 13.9), as it says why another drop is
-- refused (DESIGN 13.4).
function Graph:refusedDrop(event)
  local data, kind, types = self:graph()
  if not data or event.dataType ~= PIN then
    return
  end
  ---@cast kind string
  local x, y = (event.x or 0) / self.scale, (event.y or 0) / self.scale
  for id, r in pairs(self:rects()) do
    local _, side = parsePin(id)
    if r and (side == "in" or side == "out" or side == "flow" or side == "flowIn") and parsePin(id) ~= nil
      and x >= r.x and x <= r.x + r.width and y >= r.y and y <= r.y + r.height and id ~= event.value then
      local ok, why = canJoin(data, kind, types, event.value, id)
      if not ok and why then
        console.add("The wire is refused: " .. why, "warn", nil, "onlr")
      end
      return
    end
  end
end

-- The node view's functions on keys with Ctrl, which an edited field takes first (below).
local CTRL_KEYS = { A = "selectAll", C = "copyChosen", V = "pasteChosen", D = "duplicateChosen" }

function Graph:event(event)
  if event.type == "drop" then
    self:refusedDrop(event)
  elseif event.type == "focused" then
    focused = self
    if lastOf[self.kind] ~= self then
      lastOf[self.kind] = self
      -- the Preview panel shows the ira-shader of the graph panel that had the focus last (DESIGN 13.9)
      ecs.event.emit("onlr.shaderGraph")
      self:goToHolder()
    end
  elseif event.type == "unfocused" then
    if focused == self then
      focused = nil
    end
  elseif event.type == "keyDown" and event.key == "A" and event.shift and not event.ctrl and not event.alt then
    -- Shift+A opens the list of blocks, whose block goes to the middle of the view (similar to Blender's Add) (DESIGN 13.9)
    local px, py = (self.width or 0) / 2, (self.height or 0) / 2
    local bx, by = ui.boardPoint(self.panel, "board", px, py)
    if bx then
      self:openList(px, py, bx, by)
    end
    return true
  elseif event.type == "keyDown" and event.ctrl and not event.shift and not event.alt and CTRL_KEYS[event.key] then
    nodeview[CTRL_KEYS[event.key]]()
    return true
  elseif event.type == "keyDown" and event.key == "F" and not event.ctrl and not event.alt then
    -- F fits the view to the chosen blocks, or to every block when none is chosen (DESIGN 13.9)
    local ids = {}
    for id in pairs(self.chosen) do
      ids[#ids + 1] = id
    end
    ui.fit(self.panel, "board", #ids > 0 and ids or nil)
    return true
  end
end

-- The inspector and the Script workspace's node view go to a node that holds the graph, so its values and what it does show beside it
-- (DESIGN 13.9); a graph that no node holds leaves them where they are.
function Graph:goToHolder()
  local holder = self.file and project.holderOf(self.file)
  if holder then
    nodeview.showHolder(holder.file, holder.node)
  end
end

---Shows a graph, or none.
---@param path string?
function Graph:show(path)
  local other = path ~= self.file
  if path ~= self.file then
    self:dropPictures()
    self.problem = nil
    self.inside = nil
    self.descOpen = nil
    self.openDescriptions = {}
  end
  self.file = path
  self.kind = path and project.graphKind(path) or self.kind
  self.chosen = {}
  self:title()
  self.panel:redraw()
  if path then
    ui.fit(self.panel, "board", nil)
    self:refreshCalls()
    if other then
      self:goToHolder()
    end
  end
end

-- The rectangles of the shown elements, in layout units, by their ids, which a test reads (DESIGN 16).
function Graph:rects()
  local found = {}
  local function walk(element)
    if type(element) == "table" then
      if element.id then
        local r = ui.rect(self.panel, element.id)
        found[element.id] = r and { x = r.x, y = r.y, width = r.width, height = r.height }
      end
      for _, child in ipairs(element.children or {}) do
        walk(child)
      end
    end
  end
  walk(self.shown)
  return found
end

-- what the panel reads back when it opens again: its file, its kind and the blocks whose pictures are folded (DESIGN 13.9)
function Graph:saveState()
  local folded, unfolded = {}, {}
  for id, is in pairs(self.folded) do
    local list = is and folded or unfolded
    list[#list + 1] = id
  end
  table.sort(folded)
  table.sort(unfolded)
  return { file = self.file, kind = self.kind, folded = folded, unfolded = unfolded }
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Graph:testState()
  local chosen = {}
  for id in pairs(self.chosen) do
    chosen[#chosen + 1] = id
  end
  table.sort(chosen)
  local folded, unfolded = {}, {}
  for id, is in pairs(self.folded) do
    local list = is and folded or unfolded
    list[#list + 1] = id
  end
  table.sort(folded)
  table.sort(unfolded)
  local pictures = 0
  for _ in pairs(self.pictures) do
    pictures = pictures + 1
  end
  return { file = self.file, kind = self.kind, chosen = chosen, folded = folded, unfolded = unfolded, pictures = pictures,
    problem = self.problem and (self.problem.block or "") or nil, warnings = self.warnings, rects = self:rects(),
    inside = self.inside and { unpack(self.inside) } or {}, note = ui.dropNote(self.panel) }
end

function Graph:save()
  if self.file and not project.saveFile(self.file) then
    return nil, self.file .. " is not saved"
  end
  return true
end

function Graph:destroy()
  self:dropPictures()
  if focused == self then
    focused = nil
  end
  if lastOf[self.kind] == self then
    lastOf[self.kind] = nil
  end
  graphs[self.panel] = nil
  -- OpenECS closes a panel with unsaved work only after the user chose Save or Discard: a graph still unsaved was discarded, so the
  -- editor reads it back from disk, unless another graph panel shows it (DESIGN 13.6)
  if self.file then
    for _, other in pairs(graphs) do
      if other.file == self.file then
        return
      end
    end
    project.discard(self.file)
  end
end

-- ui's panel type builds the elements, so a field that keeps a state of its own, as a gradient's chosen stop, works in a block and in the
-- properties' list (OpenECS-std DESIGN 5), and gives each event here first, so the board's drop knows whether Alt was held
-- (DESIGN 13.1, 13.9).
ecs.panel.registerType(ui.panelType({
  name = "graph",
  title = "Graph",
  category = "Graphs",
  surface = "gpu",
  redrawOn = { "onlr.changed", "onlr.types", "onlr.saved", "onlr.settings" },
  stateVersion = 1,
  create = Graph.create,
  view = Graph.view,
  beforeEvent = function(self, event)
    self.dropAlt = event.type == "drop" and event.alt == true or nil
  end,
  event = Graph.event,
  saveState = Graph.saveState,
  testState = Graph.testState,
  save = Graph.save,
  destroy = Graph.destroy,
}))

-- Delete, Copy, Paste, Duplicate and Select all are the node view's functions, which act on the graph whose panel has the focus, from
-- the menu Edit too; Shift+A is the graph's list of blocks, and Select children, from the menu, keeps the choice (DESIGN 13.9). Delete
-- and Backspace are bindings, which typing skips; the keys with Ctrl are read in Graph:event, after ui, so a block's edited field keeps them for its
-- text, as the node hierarchy's Ctrl+A.
ecs.key.bind("onlr.graph", "Delete", "onlr.deleteChosen")
ecs.key.bind("onlr.graph", "Backspace", "onlr.deleteChosen")
-- Ctrl+F finds a block of the graph: the panel type's binding wins over ui's Ctrl+F, which types in a panel's search field
ecs.key.bind("onlr.graph", "Ctrl+F", "onlr.findBlock")
-- Escape goes back out of a function, one at a time, else ends a pick, as the plugin's own Escape does (DESIGN 13.9)
ecs.key.bind("onlr.graph", "Escape", "onlr.leaveFunction")

local part = {}

ecs.event.declare("shaderGraph", "The graph panel of an ira-shader that had the focus last changed, which the Preview panel follows")

---The graph of a kind that the graph panel of the kind that had the focus last shows, else that of any graph panel of the kind
---that shows one: the ira-shader that the Preview panel shows, and the ira-script whose node files the Script workspace's node view
---offers (DESIGN 13.9).
---@param kind "script"|"shader"
---@return string? path
function part.lastGraph(kind)
  local last = lastOf[kind]
  if last and last.file and last.kind == kind then
    return last.file
  end
  for _, g in pairs(graphs) do
    if g.file and g.kind == kind then
      return g.file
    end
  end
end
-- The plugin's functions of the graph panel, which init.lua registers as the other parts' (DESIGN 13.1).
part.functions = {
  openGraph = { sig = "void(string path)", doc = "Open a graph in a graph panel", fn = function(path)
    part.openFile(path)
  end },
  findBlock = { sig = "void()", doc = "Find a block of the graph", fn = function()
    if focused then
      focused:findBlock()
    end
  end },
  leaveFunction = { sig = "void()", doc = "Go back out of the function that the graph shows", fn = function()
    if not (focused and focused:leave(#(focused.inside or {}) - 1)) then
      ecs.service.get("onlr.cancelPick")()
    end
  end },
  -- Search everything's block (DESIGN 13.8): opens its graph, chooses it and centres the view on it
  showBlock = { sig = "void(string path, string block)", doc = "Open a graph and show one of its blocks", fn = function(path, block)
    part.openFile(path)
    for _, g in pairs(graphs) do
      if g.file == path then
        g:choose({ block })
        ui.fit(g.panel, "board", { block })
        g.panel:redraw()
      end
    end
  end },
}

-- The project's events

ecs.event.subscribe("onlr.changed", function(_, value)
  -- an ira-script's red block is red until its graph changes (DESIGN 13.9); an ira-shader's follows what the preview builds
  local changed = {}
  for _, path in ipairs(value and value.files or {}) do
    changed[path] = true
  end
  for _, g in pairs(graphs) do
    if g.problem and g.kind == "script" and changed[g.file] then
      g.problem = nil
      g.panel:redraw()
    end
  end
  for _, g in pairs(graphs) do
    local file = g.file and project.file(g.file)
    if g.file and (not file or file.missing) then
      g:show(nil)
    end
    g:title()
  end
  -- Undoing or redoing a change of a graph that no panel shows opens it, as a node file's opens a node view (DESIGN 13.6).
  local file = value and value.history and value.shows and project.file(value.shows)
  if file and file.kind == "graph" and file.data and file.dirty and not graphOf(value.shows) then
    part.openFile(value.shows)
  end
end)

-- An ira-script's red block is red until the game plays again (DESIGN 13.9).
local wasPlaying = false
ecs.event.subscribe("onlr.state", function()
  local playing = runners.running.playing == true
  if playing and not wasPlaying then
    for _, g in pairs(graphs) do
      if g.problem and g.kind == "script" then
        g.problem = nil
        g.panel:redraw()
      end
    end
  end
  wasPlaying = playing
end)

ecs.event.subscribe("onlr.saved", function(_, value)
  for _, g in pairs(graphs) do
    g:title()
    -- a saved file may change a function's annotations, which each call's block follows (DESIGN 13.9)
    g:refreshCalls()
  end
  -- A saved ira-script is a component type that changed, as a saved script is: the preview, which keeps the types that it loaded,
  -- starts again, and the editor asks again what the type declares (DESIGN 12.5).
  local changed = false
  for _, path in ipairs(value and value.files or {}) do
    if project.graphKind(path) == "script" then
      project.setTypeInfo(project.graphType(path), nil)
      changed = true
    end
  end
  if changed then
    runners.restartPreview()
  end
end)

-- code changed on disk, as a shared/ module saved in a code editor: each call's block follows its annotations (DESIGN 13.9)
ecs.event.subscribe("onlr.disk", function(_, value)
  if value and value.kind == "code" then
    for _, g in pairs(graphs) do
      g:refreshCalls()
    end
  end
end)

ecs.event.subscribe("onlr.closed", function()
  for _, g in pairs(graphs) do
    g:show(nil)
  end
end)

-- A graph panel of a file that was renamed or moved shows it under its new path.
ecs.event.subscribe("onlr.renamed", function(_, value)
  for _, g in pairs(graphs) do
    if g.file and (g.file == value.from or g.file:sub(1, #value.from + 1) == value.from .. "/") then
      g.file = value.to .. g.file:sub(#value.from + 1)
      g:title()
    end
  end
end)

-- The workspace of each kind of graph, by its name in the preset (DESIGN 13.1).
local WORKSPACES = { script = "Script", shader = "Shader" }

---Opens a graph in a graph panel of its kind, or shows the panel that has it, which shows its workspace: an empty panel of the kind
---shows it, else a new one opens as a tab beside the panel of the kind focused last, else in the kind's workspace (DESIGN 13.9).
---@param path string
function part.openFile(path)
  -- a headless run has no panels (OpenECS DESIGN 13.6)
  if ecs.app.isHeadless() then
    return
  end
  local kind = project.graphKind(path)
  local g, beside = graphOf(path), nil
  for _, other in pairs(graphs) do
    if not g and not other.file and other.kind == kind then
      other:show(path)
      g = other
    end
    if other.kind == kind and (not beside or other == lastOf[kind]) then
      beside = other
    end
  end
  if g then
    ecs.layout.focus(g.panel)
    return
  end
  local target = beside and beside.panel
  if not target then
    shared.switchWorkspace(WORKSPACES[kind])
    target = ecs.layout.getFocus()
  end
  ecs.layout.open("onlr.graph", { file = path, kind = kind }, target, target and "center" or nil)
end

---Makes a graph in its kind's folder, ira-scripts or ira-shaders, the project's or a package's, from the name that the files panel's New
---menu was given, and opens it.
---@param folder string
---@param path string
---@return boolean ok, string? message
function part.newFile(folder, path)
  path = path:gsub("%.lua$", "") .. ".lua"
  local pattern = folder:gsub("%-", "%%-") .. "/"
  if not (path:match("^" .. pattern) or path:match("^packages/[%w_]+/" .. pattern)) then
    path = folder .. "/" .. path:match("[^/]*$")
  end
  local ok, message = project.newGraph(path)
  if ok then
    part.openFile(path)
    -- the files panels show it where it was put (DESIGN 13.7)
    require("files").reveal(path)
  end
  return ok, message
end

-- Marks the block that an error names red, in the graph panels that show its graph, with the error as its tooltip, until the graph
-- changes or the game plays again (DESIGN 6.8, 13.9). With open, as the console's link does, opens the graph and chooses the block.
-- The runners tell of the error with onlr.graphError, as they know no panel.
local function showError(path, block, message, open)
  if not project.graphKind(path) then
    return
  end
  if open then
    part.openFile(path)
  end
  for _, g in pairs(graphs) do
    if g.file == path then
      g.problem = { block = block, message = message }
      if open and block then
        g:choose({ block })
        ui.fit(g.panel, "board", { block })
      end
      g.panel:redraw()
    end
  end
end

ecs.event.subscribe("onlr.graphError", function(_, named)
  showError(named.file, named.block, named.text, named.open)
end)

---The graph panel that has the focus, for the node view's functions that act on it (DESIGN 13.9).
---@return onlr.editor.Graph?
function part.focused()
  return focused and graphs[focused.panel] and focused or nil
end

-- the node view asks which graph had the focus and which was shown last, and this file requires the node view, so it gives them
nodeview.useGraphs(part.lastGraph, part.focused)

return part
