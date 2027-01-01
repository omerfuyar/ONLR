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
---@field parents string[]? an output's of a class: the classes that its class comes from, which wires.meet reads
---@field graphs string[]? the kinds of graph that show the pin, when not every kind that offers its type: Get's component
---@field given string? an ira-shader's input's: the GLSL that it is when no wire feeds it, as a pattern's UV is uv, the drawn place, and Sample Image's image tex (DESIGN 6.8)
---@field givenKind string? the kind of given's code, when not the pin's own
---@field givenLabel string? what the editor shows in place of a field while no wire feeds the input, such as "the drawn place"
---@field fixed boolean? an input that no wire feeds, only its field, as a Value block's value (blocks/value.lua)

---A type of block, as data (DESIGN 6.8): what graph.types gives, and what a family's file gives besides its build.
---@class onlr.BlockType
---@field name string its full name, such as "math.add", which graph.types gives; a family's file gives its own, "add"
---@field family string? such as "math": graph.types gives it, and a family's file leaves it out
---@field label string what the list of blocks and the block's title show, such as "Add"
---@field doc string? what the block does, which its tooltip and its entry's in the list of blocks show (DESIGN 13.9)
---@field graphs string[] the kinds of graph that offer it: "script", "shader", or both
---@field inputs onlr.BlockPin[] its value inputs, in order
---@field outputs onlr.BlockPin[] its value outputs, in order
---@field accepts (string[]|table<string, string[]>)? the kinds that its any pins take, or such a list for each kind of graph, as Normalize's; every kind of the graph when left out
---@field objects boolean? its any pins join an object of any class and a call's value too, while no wire decides their kind, as a list holds any (blocks/table.lua)
---@field property boolean? the block names one of the graph's properties, in its values' name, whose kind its "property" pins have
---@field result boolean? the block is the graph's result, as an ira-shader's output: a graph has one, and wires.check names a second
---@field declares (string|string[]|fun(block: table): string[])? an ira-shader's: the declarations outside effect that its code needs, each once in the shader, as time's extern and a pattern's functions; a function gives them for a block, as a Gradient's that a wire gives a ramp
---@field include string? an ira-shader's call's: the GLSL file of shared/ that its function is in, which the shader holds once
---@field flowIn boolean? a flow leads into it; an ira-script's only
---@field flowOuts string[]? its flow outputs' names, in order; an ira-script's only
---@field event string? an event's: the function of the component type that it is, such as "update", or "message" for one whose values' name names it
---@field arguments string[]? an event's: the function's arguments, in order; those that are outputs have their names
---@field entry boolean? a function's Inputs: where its flow starts, as an event's does (wires.withFunctions)
---@field func string? a block that uses a function: the function's id, which graph.expand puts its blocks in place of
---@field group string? the submenu of its family in the list of blocks that holds it, as an event's Keyboard
---@field scope string? the flow output whose blocks its value outputs reach: an event's out, a For Each Child's do (DESIGN 6.8)
---@field options onlr.BlockOption[]? the values that the block names and that are no pins, which it shows as fields
---@field order integer? its place in the list of blocks, after every type of the families before its own: graph.types gives it
---@field heads? fun(block: table): string[] a type of an ira-script's: the lines that a block of it holds once at the script's top, before
---its functions, as a Curve block's own curve and Smoothstep's function; a line that several blocks give is held once
---@field build? fun(ctx: onlr.BlockBuild): string|table<string, string> a family's file's only: the code of its output, or of each output by its name; a flow block's lines, whose declares, when given, are locals that it declares before the values that it takes, as a call's outputs
---@field pinsOf {option: string?, rule: "expression"|"captures"|"pattern"|"call"|"arguments"|"component"|"field"|"items", side: "inputs"|"outputs"?, whole: boolean?}? a type whose pins one of its options gives (wires.typeOf): an expression's inputs, or a pattern's captures as outputs; "pattern" only checks the option
---@field listed boolean? false for a type that the list does not offer as itself, as the call, whose calls it offers
---@field call onlr.Call? a call's block's type's call, which wires.typeOf gives (blocks/call.lua)
---@field form {inputs: onlr.BlockPin[], outputs: onlr.BlockPin[]}? a call of several forms: the pins of the chosen one
---@field problem string? what wires.typeOf gives a type whose option gives no pins, such as a pattern that is wrong
---@field tick? fun(ctx: onlr.BlockBuild): onlr.FlowLine[] a type that waits across frames, as a Delay or an Every: the lines that the type's update runs for it each frame, before the Update block's flow (DESIGN 6.8)

---A value that a block names and that is no pin, such as Get Node Field's field: the block shows a text field, or a
---dropdown of its choices (DESIGN 6.8).
---@class onlr.BlockOption
---@field name string its name in the block's values
---@field kind "string"? a text that the user types
---@field choices string[]? the texts to choose from, in a dropdown
---@field types boolean? its choices are the project's component types, which the editor knows, as Get Component's type
---@field default any what a new block's value holds

---A line of a flow block's build: a Lua statement, or the place of the blocks that one of its flow outputs leads on to, depth
---levels deeper than the block (DESIGN 6.8).
---@alias onlr.FlowLine string|{flow: string, depth: integer?}

---What a type's build gets (DESIGN 6.8).
---@class onlr.BlockBuild
---@field inputs table<string, string> each input's code, by its name: a local's name, a property, or a literal, which an operator takes as it is
---@field any string the kind of the block's any pins, "number" while no wire decides it
---@field decided string? the kind of the block's any pins that a wire decided, nil while none does
---@field graph "script"|"shader" the kind of graph, so the code is Lua or GLSL
---@field id string the block's id, which names what a block keeps on its component, as a Delay's self._delay_<id>
---@field values table the block's values, such as the name of the property that it names
---@field property table? the property that the block names, from the graph's properties
---@field part fun(name: string, i: integer): string in an ira-script, the code of an input's i-th number: a vector's x or y, or a colour's place
---@field fed table<string, boolean> the inputs that a wire feeds, by their names
---@field call onlr.Call? a call's: its function and its pins, which the block keeps (blocks/call.lua)
---@field arguments string[]? a Message's and a Send's: the names of its arguments, which its option arguments gives
---@field form {inputs: onlr.BlockPin[], outputs: onlr.BlockPin[]}? a call's of several forms: the pins of the chosen one
---@field leads table<string, boolean> a flow block's: its flow outputs that lead on to a block
---@field output fun(name: string): string the local of one of the block's outputs, as a For Each Child names its child
---@field field fun(code: string, name: string): string the Lua of a field of a table's code: self.speed, or self["a name"]
---@field isName fun(text: string): boolean whether a text is a name in Lua

---The kinds of one block's pins, as its wires decide them.
---@class onlr.BlockKinds
---@field any string the kind of its any pins: one of the graph's kinds, or "any" while no wire decides it
---@field inputs table<string, string> each value input's kind, by its name
---@field outputs table<string, string> each value output's kind, by its name
---@field parents table<string, string[]> the classes that each output's own class comes from, by its name, as its pin gives them

---A problem of a graph: the block that it is about, and what it is.
---@class onlr.GraphError
---@field block string? the block's id; nil when the graph as a whole is wrong
---@field message string

---The kinds that the value pins of each kind of graph may have, in the order that the editor offers them (DESIGN 6.8). A
---property of another kind gives a block's pin that of what a script gets (wires.propertyKind), as a sound a love.Source, which
---joins a pin of that class.
wires.KINDS = {
  script = { "bool", "integer", "number", "string", "vector", "color", "image", "node", "table" },
  shader = { "number", "vector", "vector3", "color" },
}

-- LÖVE 11.5's classes that come from others, with each class that they come from, from LÖVE's definitions (DESIGN 4.3, 6.8),
-- which wires.meet reads: a call's pin of love.Drawable takes an image. An image is the kind image, as a property's is.
wires.CLASSES = {
  ["love.BezierCurve"] = { "love.Object" },
  ["love.Body"] = { "love.Object" },
  ["love.ByteData"] = { "love.Object", "love.Data" },
  ["love.Canvas"] = { "love.Texture", "love.Drawable", "love.Object" },
  ["love.ChainShape"] = { "love.Shape", "love.Object" },
  ["love.Channel"] = { "love.Object" },
  ["love.CircleShape"] = { "love.Shape", "love.Object" },
  ["love.CompressedData"] = { "love.Data", "love.Object" },
  ["love.CompressedImageData"] = { "love.Data", "love.Object" },
  ["love.Contact"] = { "love.Object" },
  ["love.Cursor"] = { "love.Object" },
  ["love.Data"] = { "love.Object" },
  ["love.Decoder"] = { "love.Object" },
  ["love.DistanceJoint"] = { "love.Joint", "love.Object" },
  ["love.Drawable"] = { "love.Object" },
  ["love.DroppedFile"] = { "love.File", "love.Object" },
  ["love.EdgeShape"] = { "love.Shape", "love.Object" },
  ["love.FileData"] = { "love.Data", "love.Object" },
  ["love.File"] = { "love.Object" },
  ["love.Fixture"] = { "love.Object" },
  ["love.Font"] = { "love.Object" },
  ["love.FrictionJoint"] = { "love.Joint", "love.Object" },
  ["love.GearJoint"] = { "love.Joint", "love.Object" },
  ["love.GlyphData"] = { "love.Data", "love.Object" },
  ["love.ImageData"] = { "love.Data", "love.Object" },
  image = { "love.Texture", "love.Drawable", "love.Object" },
  ["love.Joint"] = { "love.Object" },
  ["love.Joystick"] = { "love.Object" },
  ["love.Mesh"] = { "love.Drawable", "love.Object" },
  ["love.MotorJoint"] = { "love.Joint", "love.Object" },
  ["love.MouseJoint"] = { "love.Joint", "love.Object" },
  ["love.ParticleSystem"] = { "love.Drawable", "love.Object" },
  ["love.PolygonShape"] = { "love.Shape", "love.Object" },
  ["love.PrismaticJoint"] = { "love.Joint", "love.Object" },
  ["love.PulleyJoint"] = { "love.Joint", "love.Object" },
  ["love.Quad"] = { "love.Object" },
  ["love.RandomGenerator"] = { "love.Object" },
  ["love.Rasterizer"] = { "love.Object" },
  ["love.RecordingDevice"] = { "love.Object" },
  ["love.RevoluteJoint"] = { "love.Joint", "love.Object" },
  ["love.RopeJoint"] = { "love.Joint", "love.Object" },
  ["love.Shader"] = { "love.Object" },
  ["love.Shape"] = { "love.Object" },
  ["love.SoundData"] = { "love.Data", "love.Object" },
  ["love.Source"] = { "love.Object" },
  ["love.SpriteBatch"] = { "love.Drawable", "love.Object" },
  ["love.Text"] = { "love.Drawable", "love.Object" },
  ["love.Texture"] = { "love.Drawable", "love.Object" },
  ["love.Thread"] = { "love.Object" },
  ["love.Transform"] = { "love.Object" },
  ["love.Video"] = { "love.Drawable", "love.Object" },
  ["love.VideoStream"] = { "love.Object" },
  ["love.WeldJoint"] = { "love.Joint", "love.Object" },
  ["love.WheelJoint"] = { "love.Joint", "love.Object" },
  ["love.World"] = { "love.Object" },
}

-- The kinds that meet in an ira-shader, by their numbers: a number and the vectors of any size (DESIGN 6.8).
local SIZES = { number = 1, vector = 2, vector3 = 3, color = 4 }

-- The classes of what a script gets for a file of these kinds, which LÖVE's functions take (DESIGN 6.2); an image's is the kind image.
local FILES = { sound = "love.Source", font = "love.Font", shader = "love.Shader" }

---The kind of a pin that gets a property's value, by the property's kind (DESIGN 6.2): a choice is its chosen text, a file and a
---node file their paths, a sound, a font and a shader LÖVE's own objects, which its functions take, and a list and a group tables.
---In an ira-shader an integer is a float, as GLSL's numbers are.
---@param kind string
---@param graphKind "script"|"shader"
---@return string
function wires.propertyKind(kind, graphKind)
  if kind == "choice" or kind == "file" or kind == "nodeFile" then
    return "string"
  elseif kind == "list" or kind == "group" then
    return "table"
  elseif kind == "integer" and graphKind == "shader" then
    return "number"
  end
  return graphKind == "script" and FILES[kind] or kind
end

local function contains(list, value)
  for _, item in ipairs(list or {}) do
    if item == value then
      return true
    end
  end
  return false
end

-- The types of each kind of graph, whose pins are those that the kind shows: a pin with graphs, as Get's component, is left out
-- of the others (wires.typesFor). Weak, so they go with the types that they come from.
local typesOf = setmetatable({}, { __mode = "k" })
local filtered = setmetatable({}, { __mode = "k" })

---The types as a kind of graph has them (DESIGN 6.8): without the pins that another kind alone shows, as Get's component,
---an ira-script's only. Every function of wires.lua that takes a graph's kind reads its types so; the editor reads them so too.
---@param types table<string, onlr.BlockType>
---@param graphKind "script"|"shader"
---@return table<string, onlr.BlockType>
function wires.typesFor(types, graphKind)
  if filtered[types] then
    return types
  end
  local cache = typesOf[types] or {}
  typesOf[types] = cache
  if cache[graphKind] then
    return cache[graphKind]
  end
  local out = {}
  for name, t in pairs(types) do
    local copy = t ---@type table
    for _, side in ipairs({ "inputs", "outputs" }) do
      for _, pin in ipairs(t[side] or {}) do
        if pin.graphs and not contains(pin.graphs, graphKind) then
          if copy == t then
            copy = {}
            for k, v in pairs(t) do
              copy[k] = v
            end
          end
          local kept = {}
          for _, p in ipairs(t[side]) do
            if not p.graphs or contains(p.graphs, graphKind) then
              kept[#kept + 1] = p
            end
          end
          copy[side] = kept
          break
        end
      end
    end
    out[name] = copy
  end
  filtered[out] = true
  cache[graphKind] = out
  return out
end

-- What a pin of a kind starts at when no wire feeds it and no value is typed: a function's input and output (DESIGN 6.8).
local ZERO = { bool = false, integer = 0, number = 0, string = "", vector = { 0, 0 }, vector3 = { 0, 0, 0 }, color = { 1, 1, 1, 1 } }

---The value that a pin of a kind starts at, a copy: 0, false, "", a vector of 0s or white; nil for a kind of none, as a node.
---@param kind string
---@return any
function wires.zero(kind)
  local v = ZERO[kind]
  if type(v) == "table" then
    local copy = {}
    for i, n in ipairs(v) do
      copy[i] = n
    end
    return copy
  end
  return v
end

-- A function's pins, its inputs' or its outputs', as a type's: each of its kind, an input with its default (DESIGN 6.8).
local function functionPins(list, defaults)
  local pins = {}
  for _, pin in ipairs(type(list) == "table" and list or {}) do
    if type(pin) == "table" and type(pin.name) == "string" then
      local kind = type(pin.kind) == "string" and pin.kind or "value"
      local default = nil
      if defaults then
        default = pin.default
        if default == nil then
          default = wires.zero(kind)
        end
      end
      pins[#pins + 1] = { name = pin.name, kind = kind, default = default }
    end
  end
  return pins
end

---The words of a property that is a choice, or nil for another (DESIGN 6.2).
---@param property table? one of a graph's properties, or a declaration
---@return string[]?
function wires.choices(property)
  if type(property) == "table" and property.kind == "choice" and type(property.options) == "table"
    and type(property.options.choices) == "table" then
    return property.options.choices
  end
end

---Whether a Set Property block of a graph's own choice holds a word, typed or chosen, that the choice does not have.
---@param property table?
---@param block table
---@return boolean
function wires.strange(property, block)
  local words = wires.choices(property)
  local value = block.values and block.values.value
  local wired = block.inputs and (block.inputs.value ~= nil or block.inputs.component ~= nil)
  return words ~= nil and value ~= nil and not wired and not contains(words, value)
end

---The types of a graph's blocks with those of its functions (DESIGN 6.8): a block that uses a function is of the type
---function.<its id>, whose pins are the function's, and in the function that is edited, inside, its Inputs block gives the
---function's inputs and its Outputs block takes its outputs. A function with flow runs in a flow, in and out.
---@param types table<string, onlr.BlockType>
---@param graph onlr.Graph?
---@param inside onlr.GraphFunction? the function whose blocks are shown, which has its Inputs and Outputs
---@param graphKind "script"|"shader"
---@return table<string, onlr.BlockType>
function wires.withFunctions(types, graph, inside, graphKind)
  types = wires.typesFor(types, graphKind)
  local functions = graph and type(graph.functions) == "table" and graph.functions or {}
  if not functions[1] and not inside then
    return types
  end
  local out = {}
  for name, t in pairs(types) do
    out[name] = t
  end
  for _, f in ipairs(functions) do
    if type(f) == "table" and type(f.id) == "string" then
      local flow = graphKind == "script" and f.flow == true
      out["function." .. f.id] = { name = "function." .. f.id, label = type(f.name) == "string" and f.name or "Function",
        family = "function", graphs = { graphKind }, inputs = functionPins(f.inputs, true), outputs = functionPins(f.outputs),
        flowIn = flow or nil, flowOuts = flow and { "out" } or nil, func = f.id, order = 1e6,
        doc = "A function of this graph: double-click it to edit its blocks" }
    end
  end
  if inside then
    local flow = graphKind == "script" and inside.flow == true
    out["function.in"] = { name = "function.in", label = "Inputs", family = "function", graphs = { graphKind },
      inputs = {}, outputs = functionPins(inside.inputs), flowOuts = flow and { "out" } or nil, entry = true, listed = false,
      doc = "What the function is given: each of its inputs, and its flow in" }
    out["function.out"] = { name = "function.out", label = "Outputs", family = "function", graphs = { graphKind },
      inputs = functionPins(inside.outputs, true), outputs = {}, flowIn = flow or nil, listed = false,
      doc = "What the function gives: each of its outputs, and its flow out" }
  end
  filtered[out] = true
  return out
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

-- The kind of a property block's pins: the graph's property's, or, when a wire gives the block another component, the kind of
-- that component's property, which the block keeps in its values' kind as the editor chose it (DESIGN 6.8); "value", which
-- joins any pin, when it keeps none. "none" when it names no property.
local function propertyKindOf(graph, block, t, graphKind)
  if not t.property then
    return "none"
  elseif block.inputs and block.inputs.component ~= nil then
    local kind = block.values and block.values.kind
    return type(kind) == "string" and kind ~= "" and wires.propertyKind(kind, graphKind) or "value"
  end
  local property = propertyOf(graph, block)
  return property and wires.propertyKind(property.kind, graphKind) or "none"
end

-- The kinds whose values are no tables in Lua, beside LÖVE's classes: a pin of any other, as a vector, a node or a component,
-- joins a table's, and a table's joins it (wires.meet).
local NO_TABLES = { bool = true, integer = true, number = true, string = true, image = true, sound = true, font = true, shader = true,
  file = true, nodeFile = true, choice = true }

local function isTable(kind)
  return not NO_TABLES[kind] and not kind:match("^love%.")
end

---Whether an output of one kind joins an input of another: the same kind, an integer into a number, a toggle into a number,
---a number into a vector or a colour, and in an ira-shader a number and the vectors of any size (DESIGN 6.8). Neither kind is "any": wires.canJoin weighs those.
---@param from string the output's kind
---@param to string the input's kind
---@param graphKind "script"|"shader"
---@param parents string[]? the classes that the output's own class comes from, which a call's pin and Get Component's give: a
---project's class, a component type, comes from onlr.Component (DESIGN 6.8)
---@return boolean
function wires.meet(from, to, graphKind, parents)
  if from == "none" or to == "none" then
    return false
  end
  if from == to or (from == "integer" and to == "number") then
    return true
  end
  -- a toggle into a number is 1 or 0, as an ira-shader's toggles are (DESIGN 6.8)
  if from == "bool" and (to == "number" or to == "integer") then
    return true
  end
  -- a call's value of no kind of a graph's, such as a union, joins any pin, as Lua takes it (DESIGN 6.8)
  if from == "value" or to == "value" then
    return true
  end
  -- a table joins whatever is a table in Lua: a color is a list of four numbers, and a vector has the fields x and y
  if (from == "table" and isTable(to)) or (to == "table" and isTable(from)) then
    return true
  end
  -- an object joins a pin of a class that its own class comes from: an image a love.Drawable
  for _, list in ipairs({ wires.CLASSES[from] or {}, parents or {} }) do
    for _, class in ipairs(list) do
      if class == to then
        return true
      end
    end
  end
  if graphKind == "shader" then
    return SIZES[from] ~= nil and SIZES[to] ~= nil
  end
  -- in an ira-script a number goes into each number of a vector or a colour, as GLSL repeats it (DESIGN 6.8)
  return (from == "number" or from == "integer") and (to == "vector" or to == "color")
end

-- The kinds that a type's any pins may take in a kind of graph: its accepts, in the order of the graph's kinds.
local function accepted(t, graphKind)
  local out = {}
  local accepts = t.accepts and (t.accepts[graphKind] or t.accepts)
  for _, kind in ipairs(wires.KINDS[graphKind] or {}) do
    if not accepts or contains(accepts, kind) then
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

-- The kind that two kinds which an any block's inputs give make together: an integer and a number make a number, a number
-- and a vector or a colour the vector or the colour, and in an ira-shader the larger of two sizes of vector. Nil when they
-- do not go together, so the first stays and its wire is refused.
local function together(a, b, graphKind)
  if a == b then
    return a
  elseif (a == "integer" and b == "number") or (a == "number" and b == "integer") then
    return "number"
  elseif graphKind == "shader" and SIZES[a] and SIZES[b] then
    return SIZES[a] >= SIZES[b] and a or b
  elseif (a == "number" or a == "integer") and (b == "vector" or b == "color") then
    return b -- in an ira-script a number goes into each number of a vector or a colour
  elseif (b == "number" or b == "integer") and (a == "vector" or a == "color") then
    return a
  end
end

-- The kind among those that a block takes that a wire's kind gives it: the kind itself, or a number for an integer or a
-- toggle. Nil when the block does not take it, so the wire is weighed as one that meets the block's kind, as an ira-shader's
-- sizes meet.
local function fit(kind, allowed)
  if contains(allowed, kind) then
    return kind
  elseif (kind == "integer" or kind == "bool") and contains(allowed, "number") then
    return "number"
  end
end

-- Resolves the kinds of every block's pins (wires.kinds), on a graph and its index.
local function resolve(graph, byId, types, graphKind)
  ---@type table<string, onlr.BlockKinds>
  local kinds = {}
  local open = {} -- the blocks whose any pins no wire has decided yet, in the graph's order
  for _, block in ipairs(graph.blocks or {}) do
    local t = wires.typeOf(types, block)
    if t and type(block.id) == "string" then
      local k = { any = "any", inputs = {}, outputs = {}, parents = {} }
      local propKind = propertyKindOf(graph, block, t, graphKind)
      for _, list in ipairs({ { t.inputs, k.inputs }, { t.outputs, k.outputs } }) do
        for _, pin in ipairs(list[1] or {}) do
          local kind = pin.kind == "property" and propKind or pin.kind
          -- an ira-shader has no bool: a toggle is a number, 1 or 0, as GLSL's step gives (DESIGN 6.8)
          list[2][pin.name] = kind == "bool" and graphKind == "shader" and "number" or kind
          if list[2] == k.outputs then
            k.parents[pin.name] = pin.parents
          end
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
      local ot = wires.typeOf(types, other)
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
        local kind = forward(block, wires.typeOf(types, block))
        if kind then
          settle(block, kind)
          changed = true
        end
      end
    end
    if not changed then
      for _, block in ipairs(open) do
        if kinds[block.id].any == "any" then
          local kind = backward(block, wires.typeOf(types, block))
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
  types = wires.typesFor(types, graphKind)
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
  types = wires.typesFor(types, graphKind)
  kinds = kinds or wires.kinds(graph, types, graphKind)
  local block = index(graph)[id]
  local t = block and wires.typeOf(types, block)
  if not t then
    return {}
  end
  local k = kinds[id]
  if k and k.any ~= "any" then
    return { k.any }
  end
  local out = accepted(t, graphKind)
  if t.objects then
    out[#out + 1] = "value" -- which joins any pin, so an object of a class goes into a list, and out of it
  end
  return out
end

-- Whether an output and an input can meet, each "any" weighed by what its block may still take.
local function pinsMeet(fromKind, fromAllowed, toKind, toAllowed, graphKind, parents)
  local froms = fromKind == "any" and fromAllowed or { fromKind }
  local tos = toKind == "any" and toAllowed or { toKind }
  for _, a in ipairs(froms) do
    for _, b in ipairs(tos) do
      if wires.meet(a, b, graphKind, parents) then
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
  local t = wires.typeOf(types, block)
  local ref = block.inputs[pinName]
  local id, out = wires.parse(ref)
  local from = id and byId[id]
  if not from then
    return ("input %s: no block %s feeds it"):format(pinName, tostring(id or ref))
  end
  local ft = wires.typeOf(types, from)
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
  if not pinsMeet(fk, wires.allowed(graph, types, graphKind, id, kinds), tk, wires.allowed(graph, types, graphKind, block.id, kinds), graphKind, kinds[id].parents[out]) then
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

-- Flow (DESIGN 6.8): an ira-script's events start flows, and each block's flow outputs lead on to the blocks that run next.

local KEYWORDS = {}
for word in ([[and break do else elseif end false for function goto if in local nil not or repeat return then true until while]]):gmatch("%a+") do
  KEYWORDS[word] = true
end

---A text as built Lua writes it, on one line whatever its new lines, as each line of the built code names its block (DESIGN 6.8).
---@param text string
---@return string
function wires.quoted(text)
  return (("%q"):format(text):gsub("\\\n", "\\n"))
end

---Whether a text is a name in Lua, as a property's, a message's and each part of a type's name are (DESIGN 6.1).
---@param text any
---@return boolean
function wires.isName(text)
  return type(text) == "string" and text:match("^[%a_][%w_]*$") ~= nil and not KEYWORDS[text]
end

-- The names that a property of an ira-shader cannot have: effect's arguments, the engine's time and dpiscale, LÖVE's words and GLSL's.
local RESERVED = {}
for word in ([[color tex uv screen time dpiscale effect extern number Image Texel attribute const uniform varying break continue do
  for while if else in out inout float int void bool true false lowp mediump highp precision invariant discard return mat2
  mat3 mat4 vec2 vec3 vec4 ivec2 ivec3 ivec4 bvec2 bvec3 bvec4 sampler2D samplerCube struct]]):gmatch("%S+") do
  RESERVED[word] = true
end

-- What a component or its type has, which a property would stand in the place of, as component.lua refuses at load (DESIGN 6.2).
local COMPONENT = { enabled = true, node = true, description = true, editorIcon = true, editorStates = true, editorAnimations = true, editorSounds = true,
  editorMixer = true, editorHolds = true, editorSets = true,
  needs = true, conflicts = true, isEnabled = true, setEnabled = true }

---Why a graph's property cannot have a name, or nil when it can (DESIGN 6.7, 6.8): in an ira-script a name in Lua, and in an
---ira-shader one that its extern may have. nodes is the engine's picture of the nodes, so only an image may be named so.
---@param name any
---@param graphKind "script"|"shader"
---@param kind string? the property's kind
---@return string?
function wires.propertyProblem(name, graphKind, kind)
  if type(name) ~= "string" or not name:match("^[%a_][%w_]*$") then
    return ("%s is no name: letters, digits and _, and no digit first"):format(tostring(name))
  elseif graphKind == "script" then
    return KEYWORDS[name] and ("%s is a word of Lua"):format(name)
      or COMPONENT[name] and ("every component has a %s of its own"):format(name) or nil
  elseif RESERVED[name] or name:match("^gl_") or name:match("^love_") or name:find("__", 1, true) then
    return ("%s is a name that GLSL or the engine takes"):format(name)
  elseif name == "nodes" and kind ~= "image" then
    return "nodes is the picture of the nodes, so only an image has that name"
  end
end

-- The functions that an expression may call (DESIGN 6.8): Lua's math in an ira-script, without math., and GLSL's built-in
-- functions of numbers and vectors in an ira-shader. A name followed by ( is a call; any other name is an input.
local CALLS = {
  script = {
    "abs", "acos", "asin", "atan", "atan2", "ceil", "cos", "cosh", "deg", "exp", "floor", "fmod", "log", "log10", "max", "min",
    "pow", "rad", "sin", "sinh", "sqrt", "tan", "tanh",
  },
  shader = {
    "radians", "degrees", "sin", "cos", "tan", "asin", "acos", "atan", "pow", "exp", "log", "exp2", "log2", "sqrt",
    "inversesqrt", "abs", "sign", "floor", "ceil", "fract", "mod", "min", "max", "clamp", "mix", "step", "smoothstep",
    "length", "distance", "dot", "cross", "normalize", "reflect", "refract", "faceforward",
  },
}
for kind, list in pairs(CALLS) do
  local set = {}
  for _, name in ipairs(list) do
    set[name] = true
  end
  CALLS[kind] = set
end

-- The names that an expression knows without an input: pi, in both kinds of graph.
wires.CONSTANTS = { pi = "3.14159265358979" }

---Whether a text is a component type's name, each part of it a name in Lua: door, bump.body (DESIGN 6.1).
---@param text any
---@return boolean
function wires.isTypeName(text)
  if type(text) ~= "string" or text == "" then
    return false
  end
  for piece in (text .. "."):gmatch("([^%.]*)%.") do
    if not wires.isName(piece) then
      return false
    end
  end
  return true
end

---The names of a Message's or a Send's arguments (DESIGN 6.8), and their kinds: "other, nx, ny" gives other, nx and ny, of
---no kind of a graph's, and "other: node, nx: number" gives each the kind that it names, one of an ira-script's pins'; an
---empty text gives none. Nil and why when a name is not a name in Lua, comes twice, or names no kind.
---@param text any
---@return string[]? names
---@return string|table<string, string>? why the kinds of the names that give one, else why the text is wrong
function wires.arguments(text)
  local names, seen, kinds = {}, {}, {}
  if text == nil then
    return names, kinds
  end
  for piece in tostring(text):gmatch("[^,]+") do
    local name, kind = piece:match("^%s*(.-)%s*:%s*(.-)%s*$")
    name = name or piece:match("^%s*(.-)%s*$")
    if name ~= "" or kind then
      if not wires.isName(name) then
        return nil, ("%s is not a name in Lua"):format(name)
      elseif seen[name] then
        return nil, ("%s is named twice"):format(name)
      elseif kind and not contains(wires.KINDS.script, kind) then
        return nil, ("%s is no kind of a pin: one of %s"):format(kind, table.concat(wires.KINDS.script, ", "))
      end
      seen[name] = true
      names[#names + 1] = name
      kinds[name] = kind
    end
  end
  return names, kinds
end

---Reads an expression into its tokens (DESIGN 6.8): each a table of its kind, "name", "call", "number" or "symbol", and its
---text; and the names of its inputs, in the order that they first come. Nil and why, for a text that is no expression.
---@param text any
---@return {kind: string, text: string}[]? tokens
---@return string[]|string inputs the names of its inputs; else why the text is no expression
function wires.expression(text)
  if type(text) ~= "string" or not text:find("%S") then
    return nil, "the expression is empty"
  end
  local tokens, inputs, seen = {}, {}, {}
  local at, depth = 1, 0
  while at <= #text do
    local space = text:match("^%s+", at)
    local name = text:match("^[%a_][%w_]*", at)
    local number = text:match("^%d+%.?%d*[eE][%+%-]?%d+", at) or text:match("^%d+%.?%d*", at) or text:match("^%.%d+", at)
    if space then
      at = at + #space
    elseif name then
      if KEYWORDS[name] then
        return nil, ("%s is a word of Lua, and an expression holds only maths"):format(name)
      end
      local call = text:match("^%s*%(", at + #name) ~= nil
      tokens[#tokens + 1] = { kind = call and "call" or "name", text = name }
      if not call and not wires.CONSTANTS[name] and not seen[name] then
        seen[name] = true
        inputs[#inputs + 1] = name
      end
      at = at + #name
    elseif number then
      tokens[#tokens + 1] = { kind = "number", text = number }
      at = at + #number
    else
      local symbol = text:sub(at, at)
      if not ("+-*/%^(),"):find(symbol, 1, true) then
        return nil, ("%q is not a sign of maths: an expression holds numbers, names, + - * / %% ^, calls and brackets")
          :format(symbol)
      end
      depth = depth + (symbol == "(" and 1 or symbol == ")" and -1 or 0)
      if depth < 0 then
        return nil, "a ) closes no ("
      end
      tokens[#tokens + 1] = { kind = "symbol", text = symbol }
      at = at + 1
    end
  end
  if depth > 0 then
    return nil, "a ( is not closed"
  end
  return tokens, inputs
end

---What is wrong with an expression in a kind of graph, or nil (DESIGN 6.8): a call of a function that the kind lacks, and in
---an ira-shader % and ^, which GLSL writes as mod and pow.
---@param text any
---@param graphKind "script"|"shader"
---@return string?
function wires.expressionProblem(text, graphKind)
  local tokens, why = wires.expression(text)
  if not tokens then
    return why --[[@as string]]
  end
  for _, token in ipairs(tokens) do
    if token.kind == "call" and not CALLS[graphKind][token.text] then
      return ("%s is not a function of %s"):format(token.text, graphKind == "shader" and "GLSL" or "Lua's math")
    elseif graphKind == "shader" and (token.text == "%" or token.text == "^") then
      return ("GLSL has no %s: an ira-shader's expression writes %s"):format(token.text,
        token.text == "%" and "mod(a, b)" or "pow(a, b)")
    end
  end
end

---The captures of a pattern of Lua's, each the kind of what it gives: a "string", or a "number" for (), which gives a place
---(DESIGN 6.8). Nil and why for a text that is no pattern.
---@param pattern any
---@return string[]? kinds
---@return string? why
function wires.captures(pattern)
  if type(pattern) ~= "string" or pattern == "" then
    return nil, "the pattern is empty"
  end
  local ok, why = pcall(string.find, "", pattern)
  if not ok then
    return nil, ("the pattern is wrong: %s"):format(tostring(why):gsub("^.-:%d+: ", ""))
  end
  local kinds, at, set, open = {}, 1, false, 0
  while at <= #pattern do
    local c = pattern:sub(at, at)
    if c == "%" then
      if at == #pattern then
        return nil, "the pattern ends with %"
      end
      at = at + 1
    elseif set then
      set = c ~= "]"
    elseif c == "[" then
      set = true
      if pattern:sub(at + 1, at + 1) == "^" then
        at = at + 1
      end
      if pattern:sub(at + 1, at + 1) == "]" then
        at = at + 1
      end
    elseif c == "(" then
      open = open + 1
      kinds[#kinds + 1] = pattern:sub(at + 1, at + 1) == ")" and "number" or "string"
    elseif c == ")" then
      open = open - 1
      if open < 0 then
        return nil, "a ) in the pattern closes no ("
      end
    end
    at = at + 1
  end
  if set then
    return nil, "a [ in the pattern is not closed"
  elseif open > 0 then
    return nil, "a ( in the pattern is not closed"
  end
  return kinds
end

-- The types that a block's values change the pins of, by their type and the text that they read: an expression's inputs
-- and a match's captures. Weak, so the types that graph.types copies go with their graphs.
local derived = setmetatable({}, { __mode = "k" })

-- What a call's code may be: a path of names, or a module's function, so a graph's file never builds other Lua (DESIGN 6.8).
local CODE = { "^[%a_][%w_]*$", "^[%a_][%w_%.]*[%w_]$", '^require%("[%w_%./]+"%)%.[%a_][%w_]*$' }

---Whether a path is a GLSL file of the project's shared/, whose functions an ira-shader calls (DESIGN 6.8): shared/noise.glsl.
---@param path any
---@return boolean
function wires.isGlslFile(path)
  return type(path) == "string" and path:match("^shared/[%w_/]+%.glsl$") ~= nil and not path:find("//", 1, true)
end

---Whether a call's code is one that a graph may build (DESIGN 6.8): love.audio.play, play for a method, or
---require("shared.maths").lerp.
---@param code any
---@return boolean
function wires.isCode(code)
  if type(code) ~= "string" then
    return false
  end
  for _, pattern in ipairs(CODE) do
    if code:match(pattern) then
      return true
    end
  end
  return false
end

-- A call's block's type (DESIGN 6.8): its call's pins and label, a flow block, or a value block for a pure call; a call
-- that is wrong, such as code that is no function's path, gives no pins and is the block's problem.
local calls = setmetatable({}, { __mode = "k" })

local function callType(t, call, form)
  local cache = calls[t] or {}
  calls[t] = cache
  local parts = {}
  local function key(value)
    if type(value) == "table" then
      local names = {}
      for k in pairs(value) do
        names[#names + 1] = tostring(k)
      end
      table.sort(names)
      parts[#parts + 1] = "{"
      for _, k in ipairs(names) do
        parts[#parts + 1] = k .. "="
        key(value[k] ~= nil and value[k] or value[tonumber(k)])
      end
      parts[#parts + 1] = "}"
    else
      parts[#parts + 1] = tostring(value) .. ";"
    end
  end
  key(call)
  key(form)
  local k = table.concat(parts)
  if cache[k] then
    return cache[k]
  end
  local d = {}
  for name, v in pairs(t) do
    d[name] = v
  end
  d.inputs, d.outputs = {}, {}
  if type(call) ~= "table" or not wires.isCode(call.code) or type(call.inputs) ~= "table"
    or type(call.outputs) ~= "table" then
    d.problem = "the block names no function that a graph can call"
  elseif call.file ~= nil and not (wires.isName(call.code) and wires.isGlslFile(call.file)) then
    d.problem = "the block names no GLSL file of shared/ and function of it"
  else
    -- an ira-shader's call holds its GLSL file of shared/, which the built shader holds once (DESIGN 6.8)
    d.include = call.file
    d.label = type(call.label) == "string" and call.label or call.code
    -- a function of several forms: a dropdown of them, its option form, whose pins are the chosen one's (DESIGN 6.8)
    local pins = call
    if type(call.forms) == "table" and call.forms[1] then
      local labels = {}
      for i, f in ipairs(call.forms) do
        labels[i] = type(f) == "table" and tostring(f.label) or "?"
        if labels[i] == form then
          pins = f
        end
      end
      if pins == call then
        pins = call.forms[1]
        if form ~= nil and form ~= labels[1] then
          d.problem = ("%s has no form %s"):format(d.label, tostring(form))
        end
      end
      d.options = { { name = "form", choices = labels, default = labels[1] } }
      if type(pins.inputs) ~= "table" or type(pins.outputs) ~= "table" then
        pins = { inputs = {}, outputs = {} }
        d.problem = "a form of the call has no pins"
      end
    end
    for _, side in ipairs({ "inputs", "outputs" }) do
      for _, pin in ipairs(pins[side]) do
        if type(pin) == "table" and wires.isName(pin.name) and type(pin.kind) == "string" then
          d[side][#d[side] + 1] = { name = pin.name, kind = pin.kind, choices = pin.choices, optional = pin.optional,
            parents = type(pin.parents) == "table" and pin.parents or nil,
            default = not pin.optional and ((pin.kind == "number" or pin.kind == "integer") and 0
              or type(pin.choices) == "table" and pin.choices[1]) or nil }
        else
          d.problem = "a pin of the call has no name or kind"
        end
      end
    end
    if call.pure and d.outputs[1] then
      d.flowIn, d.flowOuts, d.scope = nil, nil, nil
    end
  end
  d.call = call
  d.form = type(call) == "table" and type(call.forms) == "table" and call.forms[1] and d.problem == nil and {
    inputs = d.inputs, outputs = d.outputs } or nil
  cache[k] = d
  return d
end

---A block's type, with the pins that its values give it (DESIGN 6.8). Most types' pins are fixed, and this is the type
---itself. A type whose pinsOf names one of its options reads that option: an expression's names are its inputs, and a
---match's captures its outputs, before its own. Such a type also says, as problem, why its option gives no pins.
---@param types table<string, onlr.BlockType>
---@param block table?
---@return onlr.BlockType type nil when the graph names no type that is there, as types[block.type] is
function wires.typeOf(types, block)
  local t = block and types[block.type]
  if not (t and t.pinsOf) then
    return t --[[@as onlr.BlockType]]
  end
  ---@cast block table
  if t.pinsOf.rule == "call" then
    return callType(t, block.call, block.values and block.values.form)
  end
  local text = block.values and block.values[t.pinsOf.option]
  if text == nil then
    for _, option in ipairs(t.options or {}) do
      if option.name == t.pinsOf.option then
        text = option.default
      end
    end
  end
  local cache = derived[t] or {}
  derived[t] = cache
  local key = tostring(text)
  if cache[key] then
    return cache[key]
  end
  local d = {}
  for k, v in pairs(t) do
    d[k] = v
  end
  local inputs, outputs = {}, {}
  for _, pin in ipairs(t.inputs or {}) do
    inputs[#inputs + 1] = pin
  end
  if t.pinsOf.rule == "expression" then
    local tokens, names = wires.expression(text)
    if tokens then
      for _, name in ipairs(names --[[@as string[] ]]) do
        if name == t.pinsOf.option then
          d.problem = ("%s is the block's own text, so no input is named so"):format(name)
        end
        inputs[#inputs + 1] = { name = name, kind = "any", default = 0 }
      end
    else
      d.problem = names
    end
  elseif t.pinsOf.rule == "pattern" then
    local _, why = wires.captures(text)
    d.problem = why
  elseif t.pinsOf.rule == "arguments" then
    -- a Message's arguments are its outputs, and a Send's its inputs, of the kinds that its text names, else of no kind of a
    -- graph's, as Lua passes them (DESIGN 6.8)
    local names, why = wires.arguments(text)
    local kinds = names and why or {}
    local side = t.pinsOf.side == "inputs" and inputs or outputs
    for _, name in ipairs(names or {}) do
      side[#side + 1] = { name = name, kind = kinds[name] or "value", optional = t.pinsOf.side == "inputs" or nil }
    end
    d.arguments = names
    d.problem = not names and why or nil
  elseif t.pinsOf.rule == "field" then
    -- Get Node Field's value and Set Node Field's: a vector of pos and scl, a number of the others (DESIGN 6.8)
    local vector = text == "pos" or text == "scl"
    local side = t.pinsOf.side == "inputs" and inputs or outputs
    local scale = text == "scl" or text == "sclX" or text == "sclY"
    side[#side + 1] = { name = "value", kind = vector and "vector" or "number",
      default = t.pinsOf.side == "inputs" and (vector and (scale and { 1, 1 } or { 0, 0 }) or (scale and 1 or 0)) or nil }
  elseif t.pinsOf.rule == "items" then
    -- Make List's items, as many as its count says (DESIGN 6.8)
    local count = tonumber(text)
    for i = 1, count or 0 do
      inputs[#inputs + 1] = { name = "item" .. i, kind = "any", default = 0 }
    end
    d.problem = not count and ("%s is no count of items"):format(tostring(text)) or nil
  elseif t.pinsOf.rule == "component" then
    -- Get Component's component is of its type's class, which comes from onlr.Component (DESIGN 6.8)
    if wires.isTypeName(text) then
      outputs[#outputs + 1] = { name = "component", kind = text, parents = { "onlr.Component" } }
    else
      d.problem = text == "" and "names no component type" or ("%s is no type's name"):format(tostring(text))
    end
  elseif t.pinsOf.rule == "captures" then
    local kinds, why = wires.captures(text)
    for i, kind in ipairs(kinds or {}) do
      outputs[#outputs + 1] = { name = "capture" .. i, kind = kind }
    end
    -- For Each Match gives the whole match when the pattern captures nothing, as string.gmatch does
    if kinds and not kinds[1] and t.pinsOf.whole then
      outputs[#outputs + 1] = { name = "match", kind = "string" }
    end
    d.problem = why
  end
  for _, pin in ipairs(t.outputs or {}) do
    outputs[#outputs + 1] = pin
  end
  d.inputs, d.outputs = inputs, outputs
  cache[key] = d
  return d
end

-- Whether a type runs in a flow: a flow leads into it, or on from it, as an event's and a branch's.
local function flows(t)
  return t ~= nil and (t.flowIn == true or t.flowOuts ~= nil)
end

-- The function that an event's block is, which a graph has one block of: its event, or a message's name; nil for a block of
-- another type, for a message that names none yet, and for an Every, which is no function, so a graph holds many.
local function eventOf(t, values)
  if not t or not t.event or t.event == "every" then
    return nil
  elseif t.event == "message" then
    local name = values and values.name
    return type(name) == "string" and name ~= "" and name or nil
  end
  return t.event
end

---What a person finds a block by (DESIGN 8.1, 13.9): its title, or a call's own name, and what it names, a property, a message, a
---node's field or a component type.
---@param block table a block of a graph's file
---@param types table<string, onlr.BlockType>?
---@return string label such as "Get Property"
---@return string? named such as "speed"
function wires.blockLabel(block, types)
  local t = types and types[block.type]
  local label = type(block.call) == "table" and block.call.label or t and t.label or tostring(block.type)
  local values = type(block.values) == "table" and block.values or {}
  local named = values.name or values.type
  return label, type(named) == "string" and named ~= "" and named or nil
end

-- What a block is called in a message: its type's label, and a message's name.
local function labelOf(t, block)
  if t.event == "message" and eventOf(t, block.values) then
    return ("%s %s"):format(t.label, block.values.name)
  end
  return t.label or block.type
end

-- The blocks that a flow reaches from a block's flow outputs, each with the tag given, never going along the flow output skip
-- of the block skipId. A block already in out is not walked again.
local function reach(byId, fromId, out, tag, skipId, skip)
  local stack = { fromId }
  while stack[1] do
    local id = table.remove(stack)
    local block = byId[id]
    local names = {}
    for name in pairs(block and block.flow or {}) do
      names[#names + 1] = name
    end
    table.sort(names)
    for _, name in ipairs(names) do
      local to = block.flow[name]
      if not (id == skipId and name == skip) and byId[to] and out[to] == nil then
        out[to] = tag
        stack[#stack + 1] = to
      end
    end
  end
  return out
end

-- Whether a flow from a block reaches another, or is that block.
local function flowReaches(byId, fromId, toId)
  return fromId == toId or reach(byId, fromId, {}, true)[toId] ~= nil
end

-- The problems of the values that flows carry (DESIGN 6.8): a value that a block gives with its flow, as an event's key or a
-- For Each Child's child, reaches only the blocks that its scope's flow runs. A flow block that needs such a value, through its
-- inputs and the blocks without flow that feed them, and that an event's flow runs apart from that scope, is a problem: each
-- names the flow block, and has a key of the block, the giver and its output.
local function scopeProblems(graph, byId, types)
  local events = {}
  for _, block in ipairs(graph.blocks or {}) do
    local t = wires.typeOf(types, block)
    if t and t.event and type(block.id) == "string" then
      events[#events + 1] = block
    end
  end
  local cache = {}
  -- the blocks that the events' flows run apart from a giver's scope, each tagged with the first event that runs it
  local function apartFrom(giver)
    if not cache[giver.id] then
      local scope = wires.typeOf(types, giver).scope
      local apart = {}
      for _, event in ipairs(events) do
        if event ~= giver then
          reach(byId, event.id, apart, event.id, giver.id, scope)
        end
      end
      cache[giver.id] = apart
    end
    return cache[giver.id]
  end
  local problems = {}
  for _, x in ipairs(graph.blocks or {}) do
    local xt = wires.typeOf(types, x)
    if xt and xt.flowIn and type(x.id) == "string" then
      local seen, given = {}, {}
      local function walk(block)
        for _, pin in ipairs(wires.typeOf(types, block).inputs or {}) do
          local id, out = wires.parse(block.inputs and block.inputs[pin.name])
          local from = id and byId[id]
          local ft = from and wires.typeOf(types, from)
          -- a wire from nothing is its own problem
          if id and out and ft and ft.scope and not given[id .. "." .. out] then
            given[id .. "." .. out] = true
            local runner = apartFrom(from)[x.id]
            if runner then
              problems[#problems + 1] = {
                block = x.id,
                key = x.id .. " " .. id .. "." .. out,
                message = ("%s is given by %s, and %s runs apart from it"):format(out, labelOf(ft, from),
                  labelOf(wires.typeOf(types, byId[runner]), byId[runner])),
              }
            end
          elseif id and ft and not ft.scope and not flows(ft) and not seen[id] then
            seen[id] = true
            walk(from)
          end
        end
      end
      walk(x)
    end
  end
  return problems
end

-- The first problem of the values that flows carry that a changed graph has and the graph had not, or nil.
local function newScopeProblem(graph, byId, trial, trialById, types)
  local before = {}
  for _, p in ipairs(scopeProblems(graph, byId, types)) do
    before[p.key] = true
  end
  for _, p in ipairs(scopeProblems(trial, trialById, types)) do
    if not before[p.key] then
      return p.message
    end
  end
end

-- A copy of a graph whose one block is replaced by a copy that change changes: the graph as it would be with a new wire.
local function withChanged(graph, target, change)
  local trial = { properties = graph.properties, needs = graph.needs, blocks = {} }
  local changed
  for i, block in ipairs(graph.blocks or {}) do
    if block == target then
      changed = {}
      for k, v in pairs(block) do
        changed[k] = v
      end
      changed.inputs, changed.flow = {}, {}
      for k, v in pairs(block.inputs or {}) do
        changed.inputs[k] = v
      end
      for k, v in pairs(block.flow or {}) do
        changed.flow[k] = v
      end
      change(changed)
      trial.blocks[i] = changed
    else
      trial.blocks[i] = block
    end
  end
  return trial, changed
end

---Says whether a block of a type can be added to a graph, and why not (DESIGN 6.8): a type that the graph's kind offers, and
---an event that the graph has no block of yet, as an ira-script holds one block of each event: two jobs at one event are two
---outputs of a Sequence after it. A Message is weighed by the name in its values, and one that names none yet is added.
---@param graph onlr.Graph
---@param types table<string, onlr.BlockType>
---@param graphKind "script"|"shader"
---@param typeName string the type's full name, such as "event.update"
---@param values table? the new block's values, such as a Message's name
---@return boolean ok
---@return string? why what the editor shows when it refuses the block
function wires.canAdd(graph, types, graphKind, typeName, values)
  types = wires.typesFor(types, graphKind)
  local t = types[typeName]
  if not t then
    return false, "no type of block " .. tostring(typeName)
  elseif not contains(t.graphs, graphKind) then
    return false, ("%s is not a block of an ira-%s"):format(typeName, graphKind)
  end
  local event = eventOf(t, values)
  for _, block in ipairs(graph.blocks or {}) do
    local bt = wires.typeOf(types, block)
    if event and eventOf(bt, block.values) == event then
      return false, ("an ira-script has one %s block: a Sequence after it runs two jobs"):format(labelOf(bt, block))
    elseif t.result and bt and bt.result then
      return false, ("an ira-%s has one %s block"):format(graphKind, t.label)
    end
  end
  return true
end

---Says whether a wire can join an output to an input, and why not (DESIGN 6.8, 13.9), as the graph would be with it: a wire to
---an input that has one replaces it. A value wire joins pins whose kinds meet (wires.meet), an any pin to a kind that its
---block may take, and leaves every other wire joinable, makes no loop, and does not join a block to itself. A flow wire, whose
---input is nil, joins a flow output of an ira-script's block to a block that a flow leads into, and makes no loop of flow.
---In an ira-script neither leaves a value that a flow gives reaching a block that another flow runs apart from it:
---"key is given by Key Pressed, and Update runs apart from it" (DESIGN 6.8).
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
  types = wires.typesFor(types, graphKind)
  local byId = index(graph)
  local from, to = byId[fromId], byId[toId]
  if not from or not to then
    return false, "no block " .. tostring(not from and fromId or toId)
  end
  local ft, tt = wires.typeOf(types, from), wires.typeOf(types, to)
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
    elseif from.flow and from.flow[output] == toId then
      return true -- the wire is there
    elseif flowReaches(byId, toId, fromId) then
      return false, "the flow would make a loop"
    end
    local trial = withChanged(graph, from, function(changed)
      changed.flow[output] = toId
    end)
    local why = newScopeProblem(graph, byId, trial, index(trial), types)
    if why then
      return false, why
    end
    return true
  end

  if not pinOf(ft.outputs, output) then
    return false, ("%s has no output %s"):format(ft.label, tostring(output))
  elseif not pinOf(tt.inputs, input) then
    return false, ("%s has no input %s"):format(tt.label, tostring(input))
  elseif pinOf(tt.inputs, input).fixed then
    return false, ("%s's %s is typed in its field, and takes no wire"):format(tt.label, tostring(input))
  elseif fromId == toId then
    return false, "a block cannot feed itself"
  elseif feeds(byId, toId, fromId) then
    return false, "the wire would make a loop"
  end

  -- the graph as it would be: the same blocks, but the input's new wire
  local before = resolve(graph, byId, types, graphKind)
  local trial, joined = withChanged(graph, to, function(changed)
    changed.inputs[input] = fromId .. "." .. output
  end)
  local trialById = index(trial)
  local after = resolve(trial, trialById, types, graphKind)
  local why = wireProblem(trial, trialById, types, graphKind, after, joined, input)
  if why then
    return false, why
  end
  -- every other wire that could join still can: a block that the new wire decides may no longer take what it fed
  for _, block in ipairs(trial.blocks) do
    for name in pairs(block.inputs or {}) do
      if not (block == joined and name == input) and wires.typeOf(types, block)
        and not wireProblem(graph, byId, types, graphKind, before, byId[block.id], name) then
        if wireProblem(trial, trialById, types, graphKind, after, block, name) then
          local id, out = wires.parse(block.inputs[name])
          return false, ("%s would then give %s, which %s's input %s cannot take"):format(
            wires.typeOf(types, trialById[id]).label, article(after[id].outputs[out]), wires.typeOf(types, block).label, name)
        end
      end
    end
  end
  -- a value that a flow gives reaches only the blocks of its scope
  if graphKind == "script" then
    local why2 = newScopeProblem(graph, byId, trial, trialById, types)
    if why2 then
      return false, why2
    end
  end
  return true
end

---What is likely wrong in a graph that builds (DESIGN 6.8), each naming its block, which the editor marks amber and the game
---still runs: in an ira-script, an event, or an Every, that nothing runs after, and a block of flow that no event runs, as
---the owner chose on 2026-12-22. The problems of wires.check are not warnings: they keep the graph from being built.
---@param graph onlr.Graph
---@param types table<string, onlr.BlockType>
---@param graphKind "script"|"shader"
---@return onlr.GraphError[] in the graph's order of blocks
function wires.warnings(graph, types, graphKind)
  local warnings = {}
  if graphKind ~= "script" then
    return warnings
  end
  types = wires.typesFor(types, graphKind)
  local byId = index(graph)
  local run = {}
  for _, block in ipairs(graph.blocks or {}) do
    local t = types[block.type]
    if t and (t.event or t.entry) and t.flowOuts then
      reach(byId, block.id, run, true)
      if next(block.flow or {}) == nil then
        warnings[#warnings + 1] = { block = block.id, message = "Nothing runs after it: wire its out to a block" }
      end
    end
  end
  for _, block in ipairs(graph.blocks or {}) do
    local t = wires.typeOf(types, block)
    -- a pure call has no flow, which its call says, so typeOf reads the type; a function's Outputs need not be run: its flow may end
    -- before it, as a function may return early
    if t and t.flowIn and not run[block.id] and block.type ~= "function.out" then
      warnings[#warnings + 1] = { block = block.id, message = "No event runs it: wire a flow into it from an event" }
    end
  end
  return warnings
end

---Every problem of a graph that keeps it from being built (DESIGN 6.8), each naming its block: a type that is not known, or
---that the graph's kind does not offer, a second block of a type that is the graph's result, as an ira-shader's output, a
---second block of an event, a Message that names no function, a property that a block names and the graph lacks, a wire from
---a block or an output that is not there, one whose kinds cannot meet, a loop of wires, a flow wire that cannot join, a loop
---of flow, and a value that a flow gives that reaches a block run apart from it.
---@param graph onlr.Graph
---@param types table<string, onlr.BlockType>
---@param graphKind "script"|"shader"
---@return onlr.GraphError[] in the graph's order of blocks
function wires.check(graph, types, graphKind)
  types = wires.typesFor(types, graphKind)
  local problems = {}
  local function say(id, message)
    problems[#problems + 1] = { block = id, message = message }
  end
  local byId = index(graph)
  local result
  local events = {}
  for _, block in ipairs(graph.blocks or {}) do
    local t = wires.typeOf(types, block)
    local event = eventOf(t, block.values)
    if type(block.id) ~= "string" then
      say(nil, "a block has no id")
    elseif not t then
      say(block.id, "no type of block " .. tostring(block.type))
    elseif not contains(t.graphs, graphKind) then
      say(block.id, ("%s is not a block of an ira-%s"):format(block.type, graphKind))
    elseif t.result and result then
      say(block.id, ("an ira-%s has one %s block, and %s is another"):format(graphKind, t.label, block.id))
    elseif t.event == "message" and not wires.isName(block.values and block.values.name) then
      say(block.id, ("%s names no function: the name that node:send sends, a name in Lua"):format(t.label))
    elseif event and events[event] then
      say(block.id, ("an ira-script has one %s block, and %s is another"):format(labelOf(wires.typeOf(types, events[event]),
        events[event]), block.id))
    elseif t.problem then
      say(block.id, ("%s: %s"):format(t.label, t.problem))
    elseif t.call and (t.include ~= nil) ~= (graphKind == "shader") then
      say(block.id, ("%s: an ira-%s calls %s"):format(t.label, graphKind,
        graphKind == "shader" and "the GLSL functions of shared/" or "Lua's functions"))
    elseif t.pinsOf and t.pinsOf.rule == "expression"
      and wires.expressionProblem(block.values and block.values[t.pinsOf.option], graphKind) then
      say(block.id, ("%s: %s"):format(t.label,
        wires.expressionProblem(block.values and block.values[t.pinsOf.option], graphKind)))
    elseif t.property and not propertyOf(graph, block) and not (block.inputs and block.inputs.component ~= nil
      and wires.isName(block.values and block.values.name)) then
      local name = block.values and block.values.name
      say(block.id, name and ("the graph has no property " .. tostring(name)) or (t.label or block.type) .. " names no property")
    elseif t.property and wires.strange(propertyOf(graph, block), block) then
      say(block.id, ("%s: %s has no choice %q"):format(t.label or block.type, block.values.name, block.values.value))
    end
    result = result or (t and t.result and block.id)
    if event and not events[event] then
      events[event] = block
    end
  end
  if problems[1] then
    return problems
  end

  local kinds = resolve(graph, byId, types, graphKind)
  for _, block in ipairs(graph.blocks) do
    local t = wires.typeOf(types, block)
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
  if problems[1] or graphKind ~= "script" then
    return problems
  end

  -- a loop of flow: a block that the flow from it runs again
  for _, block in ipairs(graph.blocks) do
    if reach(byId, block.id, {}, true)[block.id] then
      say(block.id, "a loop of flow: the flow from the block runs it again")
      return problems
    end
  end

  -- a value that a flow gives reaches only the blocks of its scope
  for _, problem in ipairs(scopeProblems(graph, byId, types)) do
    say(problem.block, problem.message)
  end
  return problems
end

return wires
