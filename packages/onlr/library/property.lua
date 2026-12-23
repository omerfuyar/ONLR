-- onlr.property: each function declares a property of a component type (DESIGN 6.2),
-- and its annotation says what the component reads.
-- When the engine loads a type, it puts each property's default in the declaration's place.
-- A component holds the values that its node file gives, and finds the others in its type.
-- Each function takes the default, then a table of options. A kind that names a file, a node or a component
-- has no default and takes the options only.
-- This file also turns a node file's values into what a component gets, such as a path into a LÖVE image.
---@diagnostic disable: invisible -- the engine reads the fields of its nodes that a script does not see

local data = require("onlr.library.data")
local curve = require("onlr.library.curve")
local gradient = require("onlr.library.gradient")
local tileset = require("onlr.library.tileset")
local life = require("onlr.library.life")

---The options that every kind takes. An option that a kind does not take is an error when the type loads.
---@class onlr.PropertyOptions
---@field description? string shown in the inspector with the property
---@field when? table<string, any> the inspector shows the property only while other properties of the type (or of its group) satisfy
---each entry: a value, { kind = "circle" }; a list, { kind = { "line", "polygon" } }; or operators { ["not"] = v, set = bool, min = n, max = n }.
---the component has the property all the same

---@class onlr.GradientOptions : onlr.PropertyOptions
---@field blend? "smooth"|"steps" how the colours go between the stops: smooth, or each held to the next

---@class onlr.NumberOptions : onlr.PropertyOptions
---@field min? number the least value; the inspector keeps the value between min and max, and with both shows a slider
---@field max? number the most value
---@field angle? boolean|table<string, any> a number only: the value is an angle in radians, or radians a second, which the
---inspector shows and takes in degrees (DESIGN 6.2). A table in when's form, { kind = "hinge" }, makes it an angle only while
---the properties that it names have one of their values

---@class onlr.CurveOptions : onlr.PropertyOptions
---@field min? number the y at the bottom of the inspector's curve, 0 when left out; its points stay between min and max
---@field max? number the y at its top, 1 when left out
---@field columns? integer how many equal parts the lines of the curve's grid cut it into across, 4 when left out, as an emitter's 7
---puts a line at each of the 8 places where LÖVE reads it

---@class onlr.PointOptions : onlr.PropertyOptions
---@field handles? boolean the node view's Shape tool drags the point, or each point of a list, in the node's space

---@class onlr.ListOptions : onlr.PointOptions
---@field presets? {field: string, label: string} a list only: the field of the packages' manifests whose entries the inspector's
---button of that label adds, each a name and the items that it adds at once, as onlr.shader's Add effect adds a glow's four passes
---(DESIGN 6.2, 11.11)

---@class onlr.ChoiceOptions : onlr.PropertyOptions
---@field choices string[] the texts to choose from

---@class onlr.SoundOptions : onlr.PropertyOptions
---@field stream? boolean what the property starts with: LÖVE streams the file while it plays, as music needs, and does not decode
---it whole; the user may change it for each component

---@class onlr.FontOptions : onlr.PropertyOptions
---@field size? number the size that the property starts with; 12, LÖVE's own, when left out

---@class onlr.FileOptions : onlr.PropertyOptions
---@field extensions? string[] the endings of the files that the inspector offers, such as { "json", "lua" }

---@class onlr.StringOptions : onlr.PropertyOptions
---@field required? boolean marks a string as required: the inspector flags it when empty
---@field pick? "property"|"name" the inspector offers what to choose: "property", the properties of its node's components, as
---player.coins; "name", the names of the files of folder, without their endings, as de for languages/de.lua
---@field folder? string the project's folder whose files pick = "name" offers, such as "languages"
---@field translate? boolean the node file keeps an id, such as menu.start, and the component gets its text in the game's language,
---from the translator that a package gives, set again when the language changes (DESIGN 7.4)

---@class onlr.NodeFileOptions : onlr.PropertyOptions
---@field preload? boolean the node file, and the files that it names, load with the component's own node file,
---so a spawn of it reads nothing from disk

---A declaration, as the engine keeps it, and as the preview sends it to the editor (DESIGN 12.5).
---@class onlr.Declaration
---@field kind string the function's name, such as "number"
---@field default any the default value, as a node file holds it
---@field options table the options
---@field order integer the order of declaration
---@field fields? table<string, onlr.Declaration> a group's properties
---@field item? onlr.Declaration a list's property
---@field type? string a component property's type

---@class onlr.property
local property = {}

local Declaration = {}
Declaration.__index = Declaration

local count = 0

-- The kinds that take each option.
local TAKEN = {
  description = true,
  when = true,
  min = { integer = true, number = true, curve = true },
  max = { integer = true, number = true, curve = true },
  angle = { number = true },
  choices = { choice = true },
  stream = { sound = true },
  size = { font = true },
  extensions = { file = true },
  handles = { vector = true, list = true },
  presets = { list = true },
  blend = { gradient = true },
  columns = { curve = true },
  preload = { nodeFile = true },
  pick = { string = true },
  folder = { string = true },
  translate = { string = true },
  required = { string = true },
}

-- The kinds that name something else of the project (DESIGN 6.2).
property.REFERENCES = { image = true, tileset = true, sound = true, font = true, shader = true, file = true, nodeFile = true, node = true, component = true }

local function fail(message)
  error(message, 4)
end

local WHEN_OPS = { ["not"] = true, set = true, min = true, max = true }

local function isScalar(v)
  local t = type(v)
  return t == "boolean" or t == "number" or t == "string"
end

local function isScalarList(t)
  if type(t) ~= "table" or #t == 0 then
    return false
  end
  for k, item in pairs(t) do
    if type(k) ~= "number" or k < 1 or k > #t or k % 1 ~= 0 or not isScalar(item) then
      return false
    end
  end
  return true
end

local function validCondition(option, kind, v)
  if isScalar(v) or isScalarList(v) then
    return
  end
  if type(v) ~= "table" or next(v) == nil then
    fail(("the option %s of a %s expects a value, a list, or an operator table"):format(option, kind))
  end
  for op, arg in pairs(v) do
    if type(op) ~= "string" or not WHEN_OPS[op] then
      fail(("the option %s of a %s has an unknown operator %s"):format(option, kind, tostring(op)))
    end
    if op == "not" and not isScalar(arg) and not isScalarList(arg) then
      fail(("the operator not in %s of a %s expects a value or a list"):format(option, kind))
    elseif op == "set" and type(arg) ~= "boolean" then
      fail(("the operator set in %s of a %s expects a boolean"):format(option, kind))
    elseif (op == "min" or op == "max") and type(arg) ~= "number" then
      fail(("the operator %s in %s of a %s expects a number"):format(op, option, kind))
    end
  end
end

---Validates a when-style condition table and returns an error message when invalid.
---@param value any
---@param label string
---@param declared? fun(name: string): boolean
---@return string?
function property.validateWhen(value, label, declared)
  if type(value) ~= "table" or next(value) == nil then
    return label .. " is a table of properties' names and their conditions"
  end
  for name, cond in pairs(value) do
    if type(name) ~= "string" then
      return label .. " is a table of properties' names and their conditions"
    end
    local ok, err = pcall(validCondition, label, "when", cond)
    if not ok then
      return (tostring(err):gsub("^.-:%d+: ", ""))
    end
    if declared and not declared(name) then
      return ("%s names %s, which the type does not declare"):format(label, name)
    end
  end
end

---Whether a value satisfies a when-style condition table (DESIGN 6.2).
---@param conditions? table<string, any>
---@param get fun(name: string): any
---@return boolean
function property.matchesWhen(conditions, get)
  for name, want in pairs(conditions or {}) do
    local have = get(name)
    if isScalar(want) then
      if have ~= want then
        return false
      end
    elseif isScalarList(want) then
      local found = false
      for _, v in ipairs(want) do
        if have == v then
          found = true
          break
        end
      end
      if not found then
        return false
      end
    elseif type(want) == "table" then
      if want["not"] ~= nil then
        local banned = want["not"]
        if isScalarList(banned) then
          for _, v in ipairs(banned) do
            if have == v then
              return false
            end
          end
        elseif have == banned then
          return false
        end
      end
      if want.set ~= nil then
        local isSet = have ~= nil and have ~= ""
        if isSet ~= want.set then
          return false
        end
      end
      if want.min ~= nil and (type(have) ~= "number" or have < want.min) then
        return false
      end
      if want.max ~= nil and (type(have) ~= "number" or have > want.max) then
        return false
      end
    end
  end
  return true
end

---@return any
local function declare(kind, default, options, extra)
  if options ~= nil and type(options) ~= "table" then
    fail(("the options of a %s are a table"):format(kind))
  end
  options = options or {}
  for name in pairs(options) do
    local kinds = TAKEN[name]
    if kinds ~= true and not (kinds and kinds[kind]) then
      fail(("a %s takes no option %s"):format(kind, tostring(name)))
    end
  end
  if options.columns ~= nil and (type(options.columns) ~= "number" or options.columns < 1 or options.columns % 1 ~= 0) then
    fail(("the option columns of a %s is a whole number of 1 or more"):format(kind))
  end
  for _, option in ipairs({ "when", "angle" }) do
    local value = options[option]
    if value ~= nil and not (option == "angle" and value == true) then
      local named = type(value) == "table" and next(value) ~= nil
      for name, cond in pairs(type(value) == "table" and value or {}) do
        if type(name) ~= "string" then
          named = false
        else
          validCondition(option, kind, cond)
        end
      end
      if not named then
        fail(("the option %s of a %s is %sa table of properties' names and their conditions"):format(option, kind,
          option == "angle" and "true, or " or ""))
      end
    end
  end
  count = count + 1
  local d = setmetatable({ kind = kind, default = default, options = options, order = count }, Declaration)
  for k, v in pairs(extra or {}) do
    d[k] = v
  end
  if options.handles ~= nil and (options.handles ~= true or kind == "list" and d.item.kind ~= "vector") then
    fail("the option handles is true, on a vector or a list of vectors")
  end
  return d
end

local function expect(kind, value, luaType)
  if value ~= nil and type(value) ~= luaType then
    fail(("the default of a %s is a %s"):format(kind, luaType))
  end
end

---Whether a value is a declaration, which a type's field holds before the engine loads the type.
---@param value any
---@return boolean
function property.isDeclaration(value)
  return getmetatable(value) == Declaration
end

---@param default? boolean false when left out
---@param options? onlr.PropertyOptions
---@return boolean
function property.bool(default, options)
  expect("bool", default, "boolean")
  return declare("bool", default or false, options)
end

---@param default? integer 0 when left out
---@param options? onlr.NumberOptions
---@return integer
function property.integer(default, options)
  expect("integer", default, "number")
  if default and default ~= math.floor(default) then
    fail("the default of an integer is a whole number")
  end
  return declare("integer", default or 0, options)
end

---@param default? number 0 when left out
---@param options? onlr.NumberOptions
---@return number
function property.number(default, options)
  expect("number", default, "number")
  return declare("number", default or 0, options)
end

---@param default? string empty when left out
---@param options? onlr.StringOptions
---@return string
function property.string(default, options)
  expect("string", default, "string")
  if options and options.pick ~= nil and options.pick ~= "property" and options.pick ~= "name" then
    fail("the option pick of a string is \"property\" or \"name\"")
  end
  if options and (options.pick == "name") ~= (type(options.folder) == "string") then
    fail("a string whose pick is \"name\" names its folder, and only such a string")
  end
  if options and options.required ~= nil and options.required ~= true then
    fail("the option required of a string is true")
  end
  return declare("string", default or "", options)
end

---@param default? string one of options.choices; the first when left out
---@param options onlr.ChoiceOptions
---@return string
function property.choice(default, options)
  if type(options) ~= "table" or type(options.choices) ~= "table" or #options.choices == 0 then
    fail("a choice needs its choices")
  end
  default = default or options.choices[1]
  local found = false
  for _, choice in ipairs(options.choices) do
    found = found or choice == default
  end
  if not found then
    fail(("the default %s is not one of the choices"):format(tostring(default)))
  end
  return declare("choice", default, options)
end

---A colour: red, green, blue and alpha, from 0 to 1, as love.graphics.setColor takes it. A node file keeps it as a list of four numbers.
---@param default? number[] white when left out
---@param options? onlr.PropertyOptions
---@return number[]
function property.color(default, options)
  default = default or { 1, 1, 1, 1 }
  if type(default) ~= "table" or #default < 3 then
    fail("the default of a color is a list of red, green, blue and alpha")
  end
  return declare("color", { default[1], default[2], default[3], default[4] or 1 }, options)
end

---Two numbers. A node file keeps them as { x = 1, y = 2 }, and the component gets the same.
---@param x? number 0 when left out
---@param y? number 0 when left out
---@param options? onlr.PointOptions
---@return {x: number, y: number}
function property.vector(x, y, options)
  expect("vector", x, "number")
  expect("vector", y, "number")
  return declare("vector", { x = x or 0, y = y or 0 }, options)
end

---Three numbers, such as a direction or a colour without its alpha for a shader's vec3. A node file keeps them as
---{ x = 1, y = 2, z = 3 }, and the component gets the same.
---@param x? number 0 when left out
---@param y? number 0 when left out
---@param z? number 0 when left out
---@param options? onlr.PropertyOptions
---@return {x: number, y: number, z: number}
function property.vector3(x, y, z, options)
  expect("vector3", x, "number")
  expect("vector3", y, "number")
  expect("vector3", z, "number")
  return declare("vector3", { x = x or 0, y = y or 0, z = z or 0 }, options)
end

---A curve: points from x 0 to 1, each { x = , y = }, with y from options.min to options.max, 0 and 1 when left out, which the
---inspector shapes with the pointer. A point may have blend, the way to the next point, "smooth", the default, "linear" or "steps", and
---slope, its own slope in place of the automatic one. The component gets an onlr.Curve, whose at(x) gives the y at an x:
---self.fade:at(time / duration). A node file keeps the points as a list of { x = 0, y = 1 }, with blend and slope when they are set.
---@param points? onlr.CurvePoint[] a line from min to max when left out
---@param options? onlr.CurveOptions
---@return onlr.Curve
function property.curve(points, options)
  local min, max = options and options.min or 0, options and options.max or 1
  points = points or { { x = 0, y = min }, { x = 1, y = max } }
  if type(points) ~= "table" or #points < 2 then
    fail("the default of a curve is a list of two points or more, each { x = , y = }")
  end
  local copied = {}
  for i, point in ipairs(points) do
    if type(point) ~= "table" or type(point.x) ~= "number" or type(point.y) ~= "number" then
      fail("each point of a curve is { x = , y = }")
    end
    if point.blend ~= nil and point.blend ~= "smooth" and point.blend ~= "linear" and point.blend ~= "steps" then
      fail("a curve point's blend is \"smooth\", \"linear\" or \"steps\"")
    end
    if point.slope ~= nil and type(point.slope) ~= "number" then
      fail("a curve point's slope is a number")
    end
    copied[i] = curve.point(point)
  end
  return declare("curve", copied, options)
end

---A colour ramp: stops from 0 to 1, each { position = , color = { r, g, b, a } }, blended smooth between them, or with blend = "steps"
---held to the next, which the inspector shapes as a bar of the colours with a marker for each stop. The component gets an onlr.Gradient,
---whose at(t) gives the colour at a place: self.ramp:at(age / life). A node file keeps { stops = { ... }, blend = }.
---@param stops? {position: number, color: number[]}[] black to white when left out
---@param options? onlr.GradientOptions
---@return onlr.Gradient
function property.gradient(stops, options)
  stops = stops or { { position = 0, color = { 0, 0, 0, 1 } }, { position = 1, color = { 1, 1, 1, 1 } } }
  if type(stops) ~= "table" or #stops < 2 then
    fail("the default of a gradient is a list of two stops or more, each { position = , color = { r, g, b, a } }")
  end
  for _, stop in ipairs(stops) do
    if type(stop) ~= "table" or type(stop.position) ~= "number" or type(stop.color) ~= "table" then
      fail("each stop of a gradient is { position = , color = { r, g, b, a } }")
    end
  end
  local blend = options and options.blend
  if blend ~= nil and blend ~= "smooth" and blend ~= "steps" then
    fail("a gradient's blend is \"smooth\" or \"steps\"")
  end
  return declare("gradient", gradient.plain({ stops = stops, blend = blend }), options)
end

---An image file of the project. The component gets a LÖVE image, which every component that names the file shares.
---@param options? onlr.PropertyOptions
---@return love.Image?
function property.image(options)
  return declare("image", nil, options)
end

---A tileset of the project, a data file of tilesets/ (DESIGN 11.7). The component gets it loaded, with its image cut into tiles and
---each tile's properties, which every component that names the file shares.
---@param options? onlr.PropertyOptions
---@return onlr.Tileset?
function property.tileset(options)
  return declare("tileset", nil, options)
end

---A sound file of the project, and whether LÖVE streams it. Each component gets a LÖVE source of its own, so two can play at
---once. A node file keeps it as its path, decoded whole, or as { path = "sounds/song.ogg", stream = true }.
---@param options? onlr.SoundOptions
---@return love.Source?
function property.sound(options)
  return declare("sound", nil, options)
end

---A sound's path and whether it streams, from a node file's value: a path, or a table of its path and stream. A value without
---stream takes the declaration's.
---@param decl onlr.Declaration
---@param value any
---@return string? path
---@return boolean stream
function property.soundOf(decl, value)
  if type(value) == "table" then
    local stream = value.stream
    if stream == nil then
      stream = decl.options.stream or false
    end
    return value.path, stream
  end
  return value, decl.options.stream or false
end

---A font file and a size. A node file keeps it as { path = "fonts/main.ttf", size = 16 }.
---Without a path, the component gets LÖVE's default font at that size.
---@param options? onlr.FontOptions
---@return love.Font
function property.font(options)
  if options and options.size ~= nil and type(options.size) ~= "number" then
    fail("the size of a font is a number")
  end
  return declare("font", nil, options)
end

---A shader of the project: a GLSL file, in LÖVE's own form, or an ira-shader (DESIGN 6.7, 6.8). The component gets a LÖVE
---shader, which every component that names the file shares; a script that draws through it calls love.graphics.setShader and
---shader:send itself.
---@param options? onlr.PropertyOptions
---@return love.Shader?
function property.shader(options)
  return declare("shader", nil, options)
end

---The values of a shader, by their names: the engine's own kind, which onlr.shader holds (DESIGN 10). A node file keeps those
---that the user set, as { amount = 0.5 }, and an instance's change lays them over name by name. A number, a bool and a list of
---numbers are kept as they are, and a text is an image file of the project, which the component gets as a LÖVE image.
---@param options? onlr.PropertyOptions
---@return table<string, any>
function property.values(options)
  return declare("values", {}, options)
end

---A file of the project. The component gets its path.
---@param options? onlr.FileOptions
---@return string? path
function property.file(options)
  return declare("file", nil, options)
end

---A node file of the project. The component gets its path, for onlr.tree.loadRoot and onlr.tree.spawn.
---@param options? onlr.NodeFileOptions
---@return string? path
function property.nodeFile(options)
  return declare("nodeFile", nil, options)
end

---A node of the same file. A node file keeps its id, or a path of ids inside an instance (DESIGN 9).
---@param options? onlr.PropertyOptions
---@return onlr.Node?
function property.node(options)
  return declare("node", nil, options)
end

---A node of the same file that has a component of the type. The component gets that component.
---@generic T
---@param type `T` a type's name, dots and all: "bump.body"
---@param options? onlr.PropertyOptions
---@return T?
function property.component(type, options)
  if _G.type(type) ~= "string" then
    fail("a component property names its type")
  end
  return declare("component", nil, options, { type = type })
end

---Properties under one heading. The component gets a table with a field for each: self.box.width.
---A node file keeps the fields that differ from their defaults, and an instance's change lays them over field by field.
---@generic T
---@param fields T a table of properties
---@param options? onlr.PropertyOptions
---@return T
function property.group(fields, options)
  if type(fields) ~= "table" then
    fail("a group holds a table of properties")
  end
  local default = {}
  for name, field in pairs(fields) do
    if not property.isDeclaration(field) then
      fail(("the field %s of a group is not a property"):format(tostring(name)))
    end
    for other in pairs(field.options.when or {}) do
      if not property.isDeclaration(fields[other]) then
        fail(("the field %s of a group is shown when %s has a value, which the group does not declare"):format(tostring(name), tostring(other)))
      end
    end
    default[name] = field.default
  end
  return declare("group", default, options, { fields = fields })
end

---Rows of one kind, which the user adds and removes. The component gets a list: self.frames[1].
---@generic T
---@param item T a property
---@param options? onlr.ListOptions handles only for a list of vectors
---@return T[]
function property.list(item, options)
  if not property.isDeclaration(item) then
    fail("a list holds one property")
  end
  local presets = options and options.presets
  if presets ~= nil and (type(presets) ~= "table" or type(presets.field) ~= "string" or type(presets.label) ~= "string") then
    fail("a list's presets is a table of a field of the packages' manifests and a button's label")
  end
  return declare("list", {}, options, { item = item })
end

-- Turning a node file's values into a component's.

---What a conversion needs: where the value is, to name it in an error, and what to do with what it loads.
---@class onlr.ValueContext
---@field file string the node file
---@field node string the node's name
---@field holds string[] the keys of the files that the component holds
---@field lenient boolean? in the node view: a missing file gives nil, and is noted in errors
---@field errors string[]? the problems found, when lenient
---@field preload fun(path: string)? loads a preloaded node file, with the files that it names
---@field live boolean? from node:addComponent: already-made LÖVE and engine objects pass, and unknown group fields are errors
---@field isNode (fun(value: any): boolean)? passed by node.lua to verify live node references

---How many letters must be added, taken out, changed or swapped with the next to turn one text into another.
---@param a string
---@param b string
---@return integer
function property.distance(a, b)
  local before, last, row = {}, {}, {}
  for j = 0, #b do
    last[j] = j
  end
  for i = 1, #a do
    row = { [0] = i }
    for j = 1, #b do
      local cost = a:byte(i) == b:byte(j) and 0 or 1
      row[j] = math.min(last[j] + 1, row[j - 1] + 1, last[j - 1] + cost)
      if i > 1 and j > 1 and a:byte(i) == b:byte(j - 1) and a:byte(i - 1) == b:byte(j) then
        row[j] = math.min(row[j], before[j - 2] + 1)
      end
    end
    before, last = last, row
  end
  return last[#b]
end

---The names in candidates closest to name (case-insensitive Damerau-Levenshtein).
---@param name string
---@param candidates string[]
---@return string[]
function property.closest(name, candidates)
  local own = name:lower()
  local most = #own <= 3 and 1 or 2
  local near, best = {}, most + 1
  for _, candidate in ipairs(candidates) do
    local d = property.distance(own, candidate:lower())
    if d < best then
      near, best = {}, d
    end
    if d == best and d <= most then
      near[#near + 1] = candidate
    end
  end
  table.sort(near)
  return near
end

local function isFiniteNumber(v)
  return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function isList(t)
  if type(t) ~= "table" then
    return false
  end
  local n = #t
  for k in pairs(t) do
    if type(k) ~= "number" or k < 1 or k > n or k % 1 ~= 0 then
      return false
    end
  end
  return true
end

local function isValidColor(v)
  if not isList(v) or (#v ~= 3 and #v ~= 4) then
    return false
  end
  for i = 1, #v do
    if not isFiniteNumber(v[i]) then
      return false
    end
  end
  return true
end

local function hasOnlyKeys(t, allowed)
  for k in pairs(t) do
    if not allowed[k] then
      return false, k
    end
  end
  return true
end

local VECTOR_KEYS = { x = true, y = true }
local VECTOR3_KEYS = { x = true, y = true, z = true }
local SOUND_KEYS = { path = true, stream = true }
local FONT_KEYS = { path = true, size = true }
local CURVE_POINT_KEYS = { x = true, y = true, blend = true, slope = true }
local CURVE_BLENDS = { smooth = true, linear = true, steps = true }
local GRADIENT_KEYS = { stops = true, blend = true }
local GRADIENT_STOP_KEYS = { position = true, color = true }
local GRADIENT_BLENDS = { smooth = true, steps = true }

local function copyValue(value)
  if type(value) ~= "table" then
    return value
  end
  local c = {}
  for k, v in pairs(value) do
    c[k] = copyValue(v)
  end
  return c
end
property.copy = copyValue

local LUA_TYPES = {
  bool = "boolean", integer = "number", number = "number", string = "string", choice = "string",
  color = "table", vector = "table", vector3 = "table", list = "table", group = "table", values = "table", curve = "table", gradient = "table",
}

-- What each kind takes, as an error says it.
local TAKES = {
  bool = "true or false", integer = "a whole number", number = "a number", string = "a text", choice = "one of its choices, a text",
  color = "a colour, such as { 1, 0.5, 0, 1 }", vector = "a vector, such as { x = 0, y = 0 }",
  vector3 = "a vector, such as { x = 0, y = 0, z = 0 }", list = "a list", group = "a table of its fields",
  values = "a table of a shader's values", curve = "a curve's list of points", gradient = "a gradient's table of stops",
}

-- A value as an error names it, such as the text "many".
local function told(value)
  if type(value) == "string" then
    return ('the text "%s"'):format(#value > 40 and value:sub(1, 40) .. "..." or value)
  elseif type(value) == "number" then
    return "the number " .. value
  end
  return type(value) == "table" and "a table" or tostring(value)
end

local function problem(ctx, name, message)
  local text = ("%s, node %s, property %s: %s"):format(ctx.file, ctx.node, name, message)
  if ctx.lenient then
    ctx.errors = ctx.errors or {}
    ctx.errors[#ctx.errors + 1] = text
    return
  end
  error(text, 0)
end

---Loads a file for a component, and holds it in the component's name.
---@param ctx onlr.ValueContext
---@param name string the property's name, for errors
---@param kind "image"|"font"|"sound"|"shader"|"tileset"|"node"
---@param path string?
---@param option any
---@return any
function property.load(ctx, name, kind, path, option)
  local ok, value, key = pcall(data.load, kind, path, option)
  if not ok then
    problem(ctx, name, value)
    return nil
  end
  data.hold(key)
  ctx.holds[#ctx.holds + 1] = key
  if kind == "shader" and value then
    for _, img in ipairs(require("onlr.library.shader").defaultImages(value)) do
      local imgOk, _, imgKey = pcall(data.load, "image", img)
      if imgOk and imgKey then
        data.hold(imgKey)
        ctx.holds[#ctx.holds + 1] = imgKey
      end
    end
  end
  return value
end

local function isLoveObject(v, kind)
  if type(v) ~= "userdata" then
    return false
  end
  local obj = v --[[@as any]]
  return obj.typeOf ~= nil and obj:typeOf(kind)
end

---Turns one value of a node file into what the component gets. A node or a component is found through resolve.
---@param decl onlr.Declaration
---@param value any as the node file holds it
---@param ctx onlr.ValueContext
---@param name string the property's name, for errors
---@param resolve fun(id: string): onlr.Node? finds a node by an id of the file that wrote the value
---@return any
function property.convert(decl, value, ctx, name, resolve)
  local kind = decl.kind
  if ctx.live and value ~= nil then
    if kind == "image" and isLoveObject(value, "Texture") then
      return value
    elseif kind == "shader" and isLoveObject(value, "Shader") then
      return value
    elseif kind == "tileset" and tileset.isTileset(value) then
      return value
    elseif kind == "sound" and isLoveObject(value, "Source") then
      return value
    elseif kind == "font" and isLoveObject(value, "Font") then
      return value
    elseif kind == "curve" and curve.isCurve(value) then
      return value
    elseif kind == "gradient" and gradient.isGradient(value) then
      return value
    elseif kind == "node" then
      if ctx.isNode and ctx.isNode(value) then
        return value
      end
      problem(ctx, name, ("it takes a node, not %s"):format(told(value)))
      return nil
    elseif kind == "component" then
      local rec = life.records[value]
      if rec and rec.type.name == decl.type then
        return value
      end
      problem(ctx, name, ("it takes a %s component, not %s"):format(decl.type, told(value)))
      return nil
    end
  end
  local luaType = LUA_TYPES[kind]
  if luaType and type(value) ~= luaType then
    problem(ctx, name, ("it takes %s, not %s"):format(TAKES[kind], told(value)))
    return copyValue(decl.default)
  end
  if kind == "number" then
    if not isFiniteNumber(value) then
      problem(ctx, name, ("it takes a finite number, not %s"):format(told(value)))
      return decl.default
    end
    return value
  elseif kind == "integer" then
    if not isFiniteNumber(value) or value ~= math.floor(value) then
      problem(ctx, name, ("it takes a whole number, not %s"):format(told(value)))
      return decl.default
    end
    return value
  elseif kind == "choice" then
    for _, choice in ipairs(decl.options.choices) do
      if value == choice then
        return value
      end
    end
    problem(ctx, name, ('"%s" is not one of its choices (%s)'):format(value, table.concat(decl.options.choices, ", ")))
    return decl.default
  elseif kind == "list" then
    if not isList(value) then
      problem(ctx, name, ("it takes a list, not %s"):format(told(value)))
      return copyValue(decl.default)
    end
    local list = {}
    for i, item in ipairs(value) do
      list[i] = property.convert(decl.item, item, ctx, name .. "[" .. i .. "]", resolve)
    end
    return list
  elseif kind == "group" then
    if ctx.live then
      local candidates
      for k in pairs(value) do
        if decl.fields[k] == nil then
          if not candidates then
            candidates = {}
            for fieldName in pairs(decl.fields) do
              candidates[#candidates + 1] = fieldName
            end
          end
          local found = property.closest(tostring(k), candidates)
          local hint = (#found > 0 and #found <= 3) and (": did you mean %s?"):format(table.concat(found, " or ")) or ""
          problem(ctx, name, ("no field %s%s"):format(tostring(k), hint))
        end
      end
    end
    local group = copyValue(decl.default)
    for field, fieldDecl in pairs(decl.fields) do
      if value[field] ~= nil then
        group[field] = property.convert(fieldDecl, value[field], ctx, name .. "." .. field, resolve)
      else
        group[field] = property.convert(fieldDecl, fieldDecl.default, ctx, name .. "." .. field, resolve)
      end
    end
    return group
  elseif kind == "color" then
    if not isValidColor(value) then
      problem(ctx, name, ("it takes %s, not %s"):format(TAKES.color, told(value)))
      return copyValue(decl.default)
    end
    return { value[1], value[2], value[3], value[4] or 1 }
  elseif kind == "vector" then
    local okKeys, badKey = hasOnlyKeys(value, VECTOR_KEYS)
    if not okKeys then
      problem(ctx, name, ("a vector has only x and y, not %s"):format(tostring(badKey)))
      return copyValue(decl.default)
    end
    if not isFiniteNumber(value.x) or not isFiniteNumber(value.y) then
      problem(ctx, name, ("it takes %s, not %s"):format(TAKES.vector, told(value)))
      return copyValue(decl.default)
    end
    return { x = value.x, y = value.y }
  elseif kind == "vector3" then
    local okKeys, badKey = hasOnlyKeys(value, VECTOR3_KEYS)
    if not okKeys then
      problem(ctx, name, ("a vector3 has only x, y and z, not %s"):format(tostring(badKey)))
      return copyValue(decl.default)
    end
    if not isFiniteNumber(value.x) or not isFiniteNumber(value.y) or not isFiniteNumber(value.z) then
      problem(ctx, name, ("it takes %s, not %s"):format(TAKES.vector3, told(value)))
      return copyValue(decl.default)
    end
    return { x = value.x, y = value.y, z = value.z }
  elseif kind == "curve" then
    if not isList(value) or #value < 2 then
      problem(ctx, name, ("it takes %s (two points or more), not %s"):format(TAKES.curve, told(value)))
      return curve.new(decl.default)
    end
    for i, pt in ipairs(value) do
      if type(pt) ~= "table" or not isFiniteNumber(pt.x) or not isFiniteNumber(pt.y) then
        problem(ctx, name .. "[" .. i .. "]", "each point needs numeric x and y")
        return curve.new(decl.default)
      end
      local okKeys, badKey = hasOnlyKeys(pt, CURVE_POINT_KEYS)
      if not okKeys then
        problem(ctx, name .. "[" .. i .. "]", ("unknown point field %s"):format(tostring(badKey)))
        return curve.new(decl.default)
      end
      if pt.blend ~= nil and not CURVE_BLENDS[pt.blend] then
        problem(ctx, name .. "[" .. i .. "]", ('point blend must be "smooth", "linear" or "steps", not %s'):format(told(pt.blend)))
        return curve.new(decl.default)
      end
      if pt.slope ~= nil and not isFiniteNumber(pt.slope) then
        problem(ctx, name .. "[" .. i .. "]", ("point slope must be a finite number, not %s"):format(told(pt.slope)))
        return curve.new(decl.default)
      end
    end
    return curve.new(value)
  elseif kind == "gradient" then
    local okKeys, badKey = hasOnlyKeys(value, GRADIENT_KEYS)
    if not okKeys then
      problem(ctx, name, ("a gradient has only stops and blend, not %s"):format(tostring(badKey)))
      return gradient.new(decl.default)
    end
    if value.blend ~= nil and not GRADIENT_BLENDS[value.blend] then
      problem(ctx, name, ('gradient blend must be "smooth" or "steps", not %s'):format(told(value.blend)))
      return gradient.new(decl.default)
    end
    if not isList(value.stops) or #value.stops < 2 then
      problem(ctx, name, ("it takes %s (two stops or more), not %s"):format(TAKES.gradient, told(value)))
      return gradient.new(decl.default)
    end
    for i, stop in ipairs(value.stops) do
      if type(stop) ~= "table" then
        problem(ctx, name .. ".stops[" .. i .. "]", "each stop must be a table of position and color")
        return gradient.new(decl.default)
      end
      local okStopKeys, badStopKey = hasOnlyKeys(stop, GRADIENT_STOP_KEYS)
      if not okStopKeys then
        problem(ctx, name .. ".stops[" .. i .. "]", ("unknown stop field %s"):format(tostring(badStopKey)))
        return gradient.new(decl.default)
      end
      if not isFiniteNumber(stop.position) or not isValidColor(stop.color) then
        problem(ctx, name .. ".stops[" .. i .. "]", "each stop needs numeric position and a color list")
        return gradient.new(decl.default)
      end
    end
    return gradient.new(value)
  elseif kind == "values" then
    local values = {}
    for field, v in pairs(value) do
      local tv = type(v)
      if tv == "string" then
        values[field] = property.load(ctx, name .. "." .. tostring(field), "image", v)
      elseif tv == "table" then
        values[field] = copyValue(v)
      elseif tv == "boolean" or isFiniteNumber(v) then
        values[field] = v
      elseif ctx.live and (curve.isCurve(v) or gradient.isGradient(v) or isLoveObject(v, "Texture")) then
        values[field] = v
      else
        problem(ctx, name .. "." .. tostring(field), ("a shader value cannot be %s"):format(told(v)))
      end
    end
    return values
  elseif kind == "image" or kind == "shader" or kind == "tileset" then
    if value == nil then
      return nil
    end
    if type(value) ~= "string" then
      problem(ctx, name, ("it takes a file path, a text, not %s"):format(told(value)))
      return nil
    end
    return property.load(ctx, name, kind, value)
  elseif kind == "sound" then
    if value == nil then
      return nil
    end
    if type(value) == "table" then
      local okKeys, badKey = hasOnlyKeys(value, SOUND_KEYS)
      if not okKeys then
        problem(ctx, name, ("a sound has only path and stream, not %s"):format(tostring(badKey)))
        return nil
      end
      if value.path ~= nil and type(value.path) ~= "string" then
        problem(ctx, name, ("a sound path is a text, not %s"):format(told(value.path)))
        return nil
      end
      if value.stream ~= nil and type(value.stream) ~= "boolean" then
        problem(ctx, name, ("a sound stream is true or false, not %s"):format(told(value.stream)))
        return nil
      end
    elseif type(value) ~= "string" then
      problem(ctx, name, ("it takes a sound path or { path, stream }, not %s"):format(told(value)))
      return nil
    end
    local path, stream = property.soundOf(decl, value)
    local source = path and property.load(ctx, name, "sound", path, stream)
    if not source then
      return nil
    end
    local clone = source:clone()
    data.paths[clone] = value
    return clone
  elseif kind == "font" then
    local path, size = nil, decl.options.size or 12
    if value ~= nil then
      if type(value) ~= "table" then
        problem(ctx, name, ("it takes { path, size }, not %s"):format(told(value)))
        return property.load(ctx, name, "font", nil, size)
      end
      local okKeys, badKey = hasOnlyKeys(value, FONT_KEYS)
      if not okKeys then
        problem(ctx, name, ("a font has only path and size, not %s"):format(tostring(badKey)))
        return property.load(ctx, name, "font", nil, size)
      end
      if value.path ~= nil and type(value.path) ~= "string" then
        problem(ctx, name, ("a font path is a text, not %s"):format(told(value.path)))
        return property.load(ctx, name, "font", nil, size)
      end
      if value.size ~= nil and (not isFiniteNumber(value.size) or value.size <= 0) then
        problem(ctx, name, ("a font size is a positive number, not %s"):format(told(value.size)))
        return property.load(ctx, name, "font", value.path, size)
      end
      path, size = value.path, value.size or size
    end
    return property.load(ctx, name, "font", path, size)
  elseif kind == "file" or kind == "nodeFile" then
    if value == nil then
      return nil
    end
    if type(value) ~= "string" then
      problem(ctx, name, ("it takes a file path, a text, not %s"):format(told(value)))
      return nil
    end
    if not data.exists(value) then
      problem(ctx, name, tostring(value) .. ": no such file")
      return nil
    end
    if kind == "nodeFile" and decl.options.preload and ctx.preload then
      ctx.preload(value)
    end
    return value
  elseif kind == "node" or kind == "component" then
    if value == nil then
      return nil
    end
    if type(value) ~= "string" then
      problem(ctx, name, ("it takes a node id, a text, not %s"):format(told(value)))
      return nil
    end
    local target = resolve(value)
    if not target then
      problem(ctx, name, ("the id %s names no node: the node was deleted, or its id changed"):format(tostring(value)))
      return nil
    end
    if kind == "node" then
      return target
    end
    local c = target._byType[decl.type]
    if not c then
      problem(ctx, name, ("the node %s has no component %s, which it takes"):format(target.name, decl.type))
    end
    return c
  end
  return value
end

---The value of one property from layers of values, each laid over the one before: a node file's own,
---then each change of an instance (DESIGN 9). A group is laid over field by field; any other value is replaced whole.
---Gives nil when no layer holds the property and its default is not a table, so the component finds the default in its type.
---@param decl onlr.Declaration
---@param layers {value: any, resolve: fun(id: string): onlr.Node?}[]
---@param ctx onlr.ValueContext
---@param name string
---@return any value
---@return boolean set whether the component holds a value of its own
function property.merge(decl, layers, ctx, name)
  if decl.kind == "group" then
    local group = {}
    for field, fieldDecl in pairs(decl.fields) do
      local fieldLayers = {}
      for _, layer in ipairs(layers) do
        if type(layer.value) == "table" and layer.value[field] ~= nil then
          fieldLayers[#fieldLayers + 1] = { value = layer.value[field], resolve = layer.resolve }
        end
      end
      local value, set = property.merge(fieldDecl, fieldLayers, ctx, name .. "." .. field)
      if set then
        group[field] = value
      else
        group[field] = copyValue(fieldDecl.default)
      end
    end
    return group, true
  end
  if decl.kind == "values" then
    -- laid over name by name, as a group's fields are, but the names are the node file's
    local merged = {}
    for _, layer in ipairs(layers) do
      if type(layer.value) == "table" then
        for field, v in pairs(layer.value) do
          merged[field] = v
        end
      end
    end
    return property.convert(decl, merged, ctx, name, function() return nil end), true
  end
  local last = layers[#layers]
  if last then
    return property.convert(decl, last.value, ctx, name, last.resolve), true
  end
  if decl.kind == "font" then
    return property.convert(decl, nil, ctx, name, function() return nil end), true
  end
  if decl.kind == "curve" or decl.kind == "gradient" then
    -- a curve is an onlr.Curve, and a gradient an onlr.Gradient, also with the default's, so at() is always there
    return property.convert(decl, decl.default, ctx, name, function() return nil end), true
  end
  if type(decl.default) == "table" then
    return copyValue(decl.default), true
  end
  return nil, false
end

return property
