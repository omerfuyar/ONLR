-- Component types (DESIGN 6.1): finding a type's file by its name, loading it, and reading its properties and needs. A type is
-- a script in components/, an ira-script in ira-scripts/, which graph.lua builds into a script's Lua (DESIGN 6.8), or a
-- package's.
-- And a node's components: the table components, which holds them by their types' names, and the order they run in.
---@diagnostic disable: invisible -- the engine reads the fields of its nodes that a script does not see

local life = require("onlr.library.life")
local property = require("onlr.library.property")
local checks = require("onlr.library.checks")
local order = require("onlr.library.order")

local component = {}

-- Whether a file is an ira-script. graph.lua is required only for a graph's file, so a game that holds no graphs runs without
-- the graph compiler, which its export leaves out (DESIGN 14.1).
local function isScript(file)
  local inner = file:match("^packages/[%w_]+/(.*)$") or file
  return inner:match("^ira%-scripts/") ~= nil
end

---What every component has. A type also defines the functions it wants called, here in the order
---of a component's life: load(), enable(), start(), then each frame any callback of LÖVE,
---fixedUpdate(dt), update(dt), lateUpdate(dt) and draw(), and at its end disable() and destroy(). nodePaused() and nodeResumed() are
---called when its node, or a node above it, is paused or resumed while it runs (node:setPaused).
---A type that has drawTree(draw) draws its node and all under it as a group: the engine calls it
---in place of drawing them, and draw draws them, so it sets up before and ends after.
---For the editor: loadEditor(), which the node view calls once a node's components are made and after each change of
---their values, updateEditor(dt), which it calls on the chosen nodes, so they move there, resetEditor(), which it calls when they stop
---moving, to put back what updateEditor changed on the node, bounds(), drawBounds(), which gives the area that drawEditor or draw
---covers when it reaches past bounds (or nil when unbounded), drawEditor(chosen), which draws how it looks, and drawMarks(chosen),
---which draws what only the editor shows, such as a camera's frame. One that scrolls its nodes has cutsTree(), true while it cuts them at its
---node's bounds, and revealEditor(node), which scrolls to a node under it that was chosen.
---A type names the types that it needs on its node: Type.needs = { "bump.body" }.
---Its properties are plain fields, which other components read and set too: other.components.coin.worth.
---A type does not inherit another: the colon in a type's annotation only tells a code editor
---that its components have these fields.
---@class onlr.Component
---@field node onlr.Node
---@field description? string short summary shown in the inspector heading tooltip (DESIGN 6.2)
---@field editorIcon? string the icon that the node view shows for its node when the node has nothing to see, such as "onlr.sound" (DESIGN 6.5)
---@field editorStates? boolean true for a state machine, whose states and events the editor's States workspace draws and edits (DESIGN 6.5)
---@field editorAnimations? boolean true for animations of a sheet's frames, which the editor's Animation workspace draws and edits (DESIGN 6.5)
---@field editorSounds? boolean true for a sound at its node, which the editor's Sound workspace lists, draws and plays (DESIGN 6.5)
---@field editorMixer? boolean true for the volumes of the game's kinds of sound, which the Sound workspace's mixer sets (DESIGN 6.5)
---@field editorHolds? boolean|string true for a type that arranges the nodes under its own, such as a row of buttons, so what is dropped on its node in the editor goes under it, or the name of its choice property that says "row" or "column", so the editor knows which; false for one that is whole by itself, such as a button, so what is added to it goes beside it (DESIGN 6.5)
---@field editorSets? {[1]: string, [2]: string, when?: table<string, any>}[] the properties of other types on its node that its components set while they run, such as a shape's width, which the editor shows as they set them and does not let change (DESIGN 6.5)
---@field needs? (string|string[]|{[1]: string|string[], where?: "node"|"above"|"tree", when?: table<string, any>})[] the types that its components need on their node, on their node or above it, or somewhere in the tree (DESIGN 6.6)
---@field conflicts? string[] the types that conflict with its type on a node (DESIGN 6.6)
---@field isEnabled fun(self: onlr.Component): boolean whether the component is on. It runs when it is on and its node is active.
---@field setEnabled fun(self: onlr.Component, enabled: boolean) turns the component on or off, at once: enable or disable is called before it returns

---A node's components, by their types' names. The editor writes a field for each component type of the project
---into .onlr/, so a code editor knows what node.components.player is.
---In the game, the engine's name, each package's and each folder of components/ are always tables, empty on a node
---without their types: node.components.bump.body is nil on a node without a body, and components.bmup.body is an error.
---@class onlr.Components
---@field onlr {sprite: onlr.sprite?, text: onlr.text?, shape: onlr.shape?, anchor: onlr.anchor?, grid: onlr.grid?, paint: onlr.paint?, camera: {view: onlr.camera.view?, follow: onlr.camera.follow?, limits: onlr.camera.limits?, shake: onlr.camera.shake?}}
---@field [string] any a script's component, or the table of a package or of a folder

---A component type, as the engine keeps it.
---A normalized dependency entry on a component type (DESIGN 6.6).
---@class onlr.Need
---@field types string[] one type name, or several of which one meets the need
---@field where "node"|"above"|"tree" where the needed type must live
---@field when? table<string, any> property conditions under which the need applies

---@class onlr.Type
---@field name string such as "bump.body"
---@field table table the table that the type's file returns
---@field file string the type's file
---@field description string? short summary shown in the inspector heading tooltip (DESIGN 6.2)
---@field icon string? the icon that its editorIcon names for the node view (DESIGN 6.5)
---@field states true? whether its editorStates says that it is a state machine (DESIGN 6.5)
---@field animations true? whether its editorAnimations says that it plays the frames of a sheet (DESIGN 6.5)
---@field sounds true? whether its editorSounds says that it plays a sound (DESIGN 6.5)
---@field mixer true? whether its editorMixer says that it holds the volumes of the kinds of sound (DESIGN 6.5)
---@field holds boolean|string? what its editorHolds says: whether its node takes what is put on it in the editor; nil for a type that says nothing
---@field sets {type: string, property: string, when: table<string, any>?}[]? what its editorSets says that its components set of others (DESIGN 6.5)
---@field properties {name: string, decl: onlr.Declaration}[] in the order its file declares them
---@field needs onlr.Need[] the normalized needs of its components: { types, where, when? } (DESIGN 6.6)
---@field conflicts string[] the types that conflict with it on a node (DESIGN 6.6)
---@field meta table the metatable that its components share
---@field walked string[]? the frame functions that it has, which the lists keep
---@field walkedVersion integer?

-- Names that a property cannot have, since a component or its type has them (DESIGN 6.2).
local RESERVED = { enabled = true, node = true, description = true, editorIcon = true, editorStates = true, editorAnimations = true, editorSounds = true,
  editorMixer = true, editorHolds = true, editorSets = true,
  needs = true, conflicts = true, isEnabled = true, setEnabled = true }

-- Names that the engine calls: a property's default would stand where the engine looks for a function (DESIGN 6.2, 6.3).
local CALLED = {}
for name in ([[load enable start fixedUpdate update lateUpdate draw drawTree disable destroy nodePaused nodeResumed bounds drawBounds drawEditor drawMarks
  drawTreeEditor cutsTree loadEditor updateEditor resetEditor revealEditor quit]]):gmatch("%a+") do
  CALLED[name] = true
end

---Why a property cannot have a name, or nil when it can.
---@param name string
---@return string?
local function refused(name)
  if RESERVED[name] then
    return "a component has it"
  end
  -- LÖVE's table of events, which its definitions do not declare
  local handlers = love and rawget(love, "handlers")
  if CALLED[name] or handlers and rawget(handlers, name) then
    return "the engine calls a function of that name"
  end
end

local KEYWORDS = {}
for word in ([[and break do else elseif end false for function goto if in local nil not or repeat return then true until while]]):gmatch("%a+") do
  KEYWORDS[word] = true
end

-- Why a type cannot be a state machine that the States workspace draws, or nil when it can: what the workspace edits and what it asks of
-- the running game (DESIGN 6.5, 13.13).
local function refusesStates(t, properties)
  local kinds = {}
  for _, p in ipairs(properties) do
    kinds[p.name] = p.decl
  end
  local item = kinds.events and kinds.events.item
  local fields = item and item.fields or {}
  if not (kinds.initial and kinds.initial.kind == "string") then
    return "the property initial, a string"
  elseif not (fields.name and fields.name.kind == "string" and fields.from and fields.from.kind == "string" and fields.to and fields.to.kind == "string") then
    return "the property events, a list of groups with the strings name, from and to"
  end
  for _, name in ipairs({ "getState", "getLastChange", "can", "fire" }) do
    if type(t[name]) ~= "function" then
      return "the function " .. name
    end
  end
end

-- Whether a declaration's fields are there, each of its kind: kinds has each's, and a "number" may be an integer too.
local function hasFields(fields, kinds)
  for name, kind in pairs(kinds) do
    local field = fields and fields[name]
    if not field or not (field.kind == kind or kind == "number" and field.kind == "integer") then
      return false
    end
  end
  return true
end

-- Why a type cannot be one whose animations the Animation workspace draws, or nil when it can: what the workspace edits (DESIGN 6.5, 13.14).
local function refusesAnimations(t, properties)
  local kinds = {}
  for _, p in ipairs(properties) do
    kinds[p.name] = p.decl
  end
  local fields = kinds.animations and kinds.animations.item and kinds.animations.item.fields
  local runs = fields and fields.frames and fields.frames.item and fields.frames.item.fields
  local sprite = false
  for _, need in ipairs(type(t.needs) == "table" and t.needs or {}) do
    sprite = sprite or need == "onlr.sprite"
  end
  if not sprite then
    return "onlr.sprite in its needs, whose image is the sheet"
  elseif not hasFields(kinds.grid and kinds.grid.fields, { frameWidth = "number", frameHeight = "number", left = "number", top = "number", border = "number" }) then
    return "the property grid, a group with the numbers frameWidth, frameHeight, left, top and border"
  elseif not hasFields(fields, { name = "string", loop = "bool" }) or not hasFields(runs, { columns = "string", rows = "string", duration = "number", mark = "string" }) then
    return "the property animations, a list of groups with name, loop and frames, a list of groups with columns, rows, duration and mark"
  elseif not hasFields(kinds, { first = "string" }) then
    return "the property first, a string"
  end
end

-- What a type's editorSets says, as the editor gets it (DESIGN 6.5); nil for a type without it.
---@param t table
---@param file string
---@return {type: string, property: string, when: table<string, any>?}[]?
local function setsOf(t, file)
  local says = rawget(t, "editorSets")
  if says == nil then
    return nil
  end
  local out = {}
  for i, entry in ipairs(type(says) == "table" and says or {}) do
    if type(entry) ~= "table" or type(entry[1]) ~= "string" or type(entry[2]) ~= "string" then
      out = {}
      break
    end
    local why = entry.when ~= nil and property.validateWhen(entry.when, ("editorSets %s %s when"):format(entry[1], entry[2]), function(name)
      return property.isDeclaration(rawget(t, name))
    end)
    if why then
      error(("%s: %s"):format(file, why), 0)
    end
    out[i] = { type = entry[1], property = entry[2], when = entry.when }
  end
  if not out[1] then
    error(('%s: editorSets is a list of a type\'s name and its property\'s, such as { { "onlr.shape", "width", when = { fit = true } } }'):format(file), 0)
  end
  return out
end

-- Why a type cannot be a sound of the Sound workspace, or nil when it can: what the workspace edits, and what it asks of a sound that it plays
-- and of the running game's (DESIGN 6.5, 13.17).
local function refusesSounds(t, properties)
  local kinds = {}
  for _, p in ipairs(properties) do
    kinds[p.name] = p.decl
  end
  local variation = kinds.variation and kinds.variation.fields
  if not hasFields(kinds, { sound = "sound", kind = "string", volume = "number", looping = "bool" }) then
    return "the properties sound, kind, a string, volume, a number, and looping, a bool"
  elseif not hasFields(kinds.part and kinds.part.fields, { from = "number", to = "number", loopFrom = "number" }) then
    return "the property part, a group with the numbers from, to and loopFrom"
  elseif not hasFields(variation, { more = "list", order = "choice" }) or not hasFields(variation.more.item.fields, { sound = "sound", chance = "number" }) then
    return "the property variation, a group with the choice order and the list more, whose items are groups with a sound and the number chance"
  end
  for _, name in ipairs({ "load", "update", "play", "stop", "seek", "getPlaying" }) do
    if type(t[name]) ~= "function" then
      return "the function " .. name
    end
  end
end

-- Why a type cannot hold the volumes that the Sound workspace's mixer sets, or nil when it can.
local function refusesMixer(t, properties)
  local kinds = {}
  for _, p in ipairs(properties) do
    kinds[p.name] = p.decl
  end
  local item = kinds.kinds and kinds.kinds.item
  if not hasFields(kinds, { master = "number" }) then
    return "the property master, a number"
  elseif not hasFields(item and item.fields, { name = "string", volume = "number", single = "bool" }) then
    return "the property kinds, a list of groups with the string name, the number volume and the bool single"
  end
  for _, name in ipairs({ "enable", "update", "disable" }) do
    if type(t[name]) ~= "function" then
      return "the function " .. name
    end
  end
end

-- What a type says for a workspace of the editor's that draws its values (DESIGN 6.5): the name that says it, what it is true for, the
-- field of the type's info, and what refuses a type that lacks what the workspace needs.
local EDITORS = {
  { name = "editorStates", what = "a state machine", info = "states", refuses = refusesStates },
  { name = "editorAnimations", what = "animations of a sheet's frames", info = "animations", refuses = refusesAnimations },
  { name = "editorSounds", what = "a sound", info = "sounds", refuses = refusesSounds },
  { name = "editorMixer", what = "the volumes of kinds of sound", info = "mixer", refuses = refusesMixer },
}

---Whether a text is a name in Lua, as each part of a type's name must be (DESIGN 6.1).
---@param text string
---@return boolean
function component.isName(text)
  return type(text) == "string" and text:match("^[%a_][%w_]*$") ~= nil and not KEYWORDS[text]
end

-- The names that components can hold: the types and the folders that group them, as a tree of spaces.
-- A space's names map to true for a type, to a space for a folder or a package, and to a text for a name that is refused.
---@class onlr.Space
---@field names table<string, true|onlr.Space|string>
---@field path string the names before it, with their dots, such as "bump."
---@field owner string? the package whose components it holds
---@field meta table? the metatable of its tables in components
---@field empty table? the empty table that stands for it on a node without its types

local root
local known = {}

local function newSpace(path, package)
  return { names = {}, path = path, owner = package }
end

-- Reads a folder's types into a space. The project's ira-scripts/ is read into the same spaces as its components/ (graphs),
-- so a script and an ira-script of one name are refused (DESIGN 6.1).
local function scan(dir, space, graphs)
  for _, item in ipairs(love.filesystem.getDirectoryItems(dir)) do
    local full = dir .. "/" .. item
    local info = love.filesystem.getInfo(full)
    local name = item:match("^(.*)%.lua$")
    if info and info.type == "file" and name and component.isName(name) then
      if type(space.names[name]) == "table" then
        space.names[name] = ("both %s.lua and the folder %s/ are in %s"):format(name, name, dir)
        known[space.path .. name] = space.names[name]
      elseif graphs and space.names[name] == true then
        space.names[name] = ("a script and an ira-script cannot have one name: %s%s"):format(space.path, name)
        known[space.path .. name] = space.names[name]
      elseif space.names[name] == nil then
        space.names[name] = true
        known[space.path .. name] = true
      end
    elseif info and info.type == "directory" and component.isName(item) then
      if love.filesystem.getInfo(full .. "/init.lua", "file") and not graphs then
        space.names[item] = true
        known[space.path .. item] = true
      elseif space.names[item] == true then
        space.names[item] = ("both %s.lua and the folder %s/ are in %s"):format(item, item, dir)
        known[space.path .. item] = space.names[item]
      elseif space.names[item] == nil then
        local inner = newSpace(space.path .. item .. ".", space.owner)
        space.names[item] = inner
        scan(full, inner, graphs)
      elseif type(space.names[item]) == "table" then
        scan(full, space.names[item], graphs)
      end
    end
  end
end

---The tree of names, read from components/ and from each package's components/ the first time it is needed.
---@return onlr.Space
function component.space()
  if root then
    return root
  end
  root = newSpace("")
  known = {}
  if love.filesystem.getInfo("components", "directory") then
    scan("components", root)
  end
  if love.filesystem.getInfo("ira-scripts", "directory") then
    scan("ira-scripts", root, true)
  end
  -- a package's components/ and ira-scripts/, beside each other, into one space of its name (DESIGN 11.2)
  for _, package in ipairs(love.filesystem.getDirectoryItems("packages")) do
    local dir = "packages/" .. package .. "/components"
    local graphs = "packages/" .. package .. "/ira-scripts"
    local hasDir, hasGraphs = love.filesystem.getInfo(dir, "directory"), love.filesystem.getInfo(graphs, "directory")
    if component.isName(package) and (hasDir or hasGraphs) then
      if root.names[package] ~= nil then
        root.names[package] = ("a script has the name of the package %s"):format(package)
        known[package] = root.names[package]
      else
        local space = newSpace(package .. ".", package)
        root.names[package] = space
        if hasDir then
          scan(dir, space)
        end
        if hasGraphs then
          scan(graphs, space, true)
        end
      end
    end
  end
  return root
end

local function split(name)
  local parts = {}
  for part in (name .. "."):gmatch("([^.]*)%.") do
    parts[#parts + 1] = part
  end
  return parts
end

-- The types that a name that is none may mean, by their names' order: those of its last name in a folder or a package, as
-- bump.body for body, else the nearest by their letters. A name that says its package means a type of that package, so
-- bump.body in a project without bump never means physics.body.
local function meant(name)
  local own = name:lower()
  local ownLast = own:match("[^.]*$")
  local first = name:match("^([^.]*)%.")
  local most = #ownLast <= 3 and 1 or 2
  local same, near, best = {}, {}, most + 1
  local function walk(space)
    for key, entry in pairs(space.names) do
      if type(entry) == "table" then
        walk(entry)
      elseif entry == true then
        local last, full = key:lower(), space.path .. key
        local inside = not first or full:sub(1, #first + 1) == first .. "."
        if inside and last == ownLast then
          same[#same + 1] = full
        else
          local d = checks.distance(own, full:lower())
          if inside then
            d = math.min(d, checks.distance(ownLast, last))
          end
          if d < best then
            near, best = {}, d
          end
          if d == best and d <= most then
            near[#near + 1] = full
          end
        end
      end
    end
  end
  walk(component.space())
  local found = #same > 0 and same or near
  table.sort(found)
  return found
end

---Why a name is no component type, with the types that it may mean, or where its file would be (DESIGN 6.1).
---@param name string
---@return string
function component.unknown(name)
  local text = "no component type " .. name
  local found = meant(name)
  for _, full in ipairs(found) do
    if full == name then
      -- written as one key, such as components["onlr.shape"]
      return ("the component %s is written by the parts of its name: components.%s, or in a node file %s { } %s"):format(name, name,
        (name:gsub("%.", " = { ")) .. " =", ("}"):rep(select(2, name:gsub("%.", ""))))
    end
  end
  local hint = checks.meant(found)
  if hint ~= "" then
    return text .. hint
  end
  local first, rest = name:match("^([^.]*)%.(.+)$")
  local entry = component.space().names[first or name]
  if first and entry == nil then
    return ("%s: the project has no package %s, and no folder components/%s"):format(text, first, first)
  elseif first and type(entry) == "table" and entry.owner then
    return ("%s: there is no file packages/%s/components/%s.lua"):format(text, first, (rest:gsub("%.", "/")))
  end
  return ("%s: there is no file components/%s.lua"):format(text, (name:gsub("%.", "/")))
end

-- The empty table that stands for a space on a node without its types, and that cannot be changed.
local function emptyOf(space)
  if not space.empty then
    space.empty = setmetatable({}, component.metaOf(space))
  end
  return space.empty
end

---The metatable of a space's tables in components: reading a name that is no type is an error, and nothing changes them but the engine.
---@param space onlr.Space
---@return table
function component.metaOf(space)
  if not space.meta then
    space.meta = {
      __index = function(_, key)
        local entry = space.names[key]
        if entry == true then
          return nil
        elseif type(entry) == "table" then
          return emptyOf(entry)
        elseif type(entry) == "string" then
          error(entry, 2)
        end
        error(component.unknown(space.path .. tostring(key)), 2)
      end,
      __newindex = function()
        error("components cannot be changed: a script adds a component with node:addComponent", 2)
      end,
    }
  end
  return space.meta
end

---A new, empty components table for a node.
---@return onlr.Components
function component.newTable()
  return setmetatable({}, component.metaOf(component.space()))
end

-- Makes sure the tree of names holds a type, such as one whose file was made after the engine read the folders.
local function know(name)
  local space = component.space()
  local parts = split(name)
  for i = 1, #parts - 1 do
    local entry = space.names[parts[i]]
    if type(entry) ~= "table" then
      entry = newSpace(space.path .. parts[i] .. ".", space.owner)
      space.names[parts[i]] = entry
    end
    space = entry
  end
  space.names[parts[#parts]] = true
  known[name] = true
end

---Whether a component type name exists in the project or its packages.
---@param name string
---@return boolean exists
---@return string? conflict error message when a script and folder or package clash
function component.isKnown(name)
  if type(name) ~= "string" then
    return false
  end
  component.space()
  local entry = known[name]
  if entry == true then
    return true
  end
  if type(entry) == "string" then
    return false, entry
  end
  return false
end

-- Whether a file is there under its name's own capitals. Windows and macOS also find log.lua as Log.lua, and a game that names it so
-- would fail on Linux, on Android and in a .love file, so the engine refuses it everywhere (DESIGN 6.1).
local function isFile(file)
  if not love.filesystem.getInfo(file, "file") then
    return false
  end
  local dir = ""
  for part in file:gmatch("[^/]+") do
    local found = false
    for _, item in ipairs(love.filesystem.getDirectoryItems(dir)) do
      found = found or item == part
    end
    if not found then
      return false
    end
    dir = dir == "" and part or dir .. "/" .. part
  end
  return true
end

-- Finds a type's file: in the project's components/ and ira-scripts/ first, then in a package's (DESIGN 6.1).
local function find(name)
  local parts = split(name)
  for _, part in ipairs(parts) do
    if not component.isName(part) then
      error(("%s is no type's name: each part of it is a name in Lua, of letters, digits and _, with no digit first, and no word of Lua's, such as end"):format(name), 0)
    end
  end
  local space = component.space()
  for i, part in ipairs(parts) do
    local entry = space.names[part]
    if type(entry) == "string" then
      error(name .. ": " .. entry, 0)
    end
    if type(entry) ~= "table" or i == #parts then
      break
    end
    space = entry
  end
  local first = component.space().names[parts[1]]
  local candidates
  if type(first) == "table" and first.owner and #parts > 1 then
    local rest = table.concat(parts, "/", 2)
    local dir = "packages/" .. parts[1] .. "/components/"
    candidates = { dir .. rest .. ".lua", dir .. rest .. "/init.lua", "packages/" .. parts[1] .. "/ira-scripts/" .. rest .. ".lua" }
  else
    local rest = table.concat(parts, "/")
    candidates = { "components/" .. rest .. ".lua", "components/" .. rest .. "/init.lua", "ira-scripts/" .. rest .. ".lua" }
  end
  local found
  for _, file in ipairs(candidates) do
    if isFile(file) then
      if found and isScript(file) then
        error(("a script and an ira-script cannot have one name: %s"):format(name), 0)
      end
      found = found or file
    end
  end
  if found then
    return found
  end
  error(component.unknown(name), 0)
end

---@type table<string, onlr.Type>
local types = {}
local loading = {}

local function isEnabled(self)
  local r = life.records[self]
  return r ~= nil and r.enabled
end

local function setEnabled(self, enabled)
  life.guard("component:setEnabled")
  local r = life.records[self]
  if r then
    life.setEnabled(r, enabled)
  end
end

---What a type's file returned, read as a type: its properties, needs and conflicts. It changes nothing, so a type that is refused keeps
---its declarations, and loads again as it was. A type is refused when its file does not return a table, when a property has a reserved name,
---or when types need each other in a circle (DESIGN 6.6).
---@param name string
---@param file string
---@param t any
---@return onlr.Type
function component.read(name, file, t)
  if type(t) ~= "table" then
    -- most often the line was forgotten, and require then gives true: the error names the file's end, where the line goes
    local own, lines = name:match("[^.]*$"):gsub("^%l", string.upper), 0
    for _ in love.filesystem.lines(file) do
      lines = lines + 1
    end
    error(("%s:%d: the file does not return its component type: its last line returns the type's table, such as return %s"):format(file, math.max(1, lines), own), 0)
  end
  if rawget(t, "isEnabled") and t.isEnabled ~= isEnabled or rawget(t, "setEnabled") and t.setEnabled ~= setEnabled then
    error(file .. ": isEnabled and setEnabled are the engine's", 0)
  end

  local desc = rawget(t, "description")
  if desc ~= nil and type(desc) ~= "string" then
    error(("%s: description must be a string"):format(file), 0)
  end
  local icon = rawget(t, "editorIcon")
  if icon ~= nil and type(icon) ~= "string" then
    error(('%s: editorIcon is an icon\'s name, such as "onlr.sound"'):format(file), 0)
  end
  local holds = rawget(t, "editorHolds")
  local says = type(holds) == "string" and rawget(t, holds) or nil
  local isChoice = property.isDeclaration(says) and says.kind == "choice"
  if holds ~= nil and type(holds) ~= "boolean" and not isChoice then
    error(('%s: editorHolds is true for a type that arranges the nodes under its own, or the name of its choice property that says "row" or "column"; false for one that holds none; or left out'):format(file), 0)
  end
  local info = {
    name = name, table = t, file = file, description = (desc ~= "" and desc or nil), icon = (icon ~= "" and icon or nil), holds = holds,
    sets = setsOf(t, file), properties = {}, needs = {}, conflicts = {}, meta = { __index = t },
  }
  for _, editor in ipairs(EDITORS) do
    local says = rawget(t, editor.name)
    if says ~= nil and type(says) ~= "boolean" then
      error(("%s: %s is true for %s, or left out"):format(file, editor.name, editor.what), 0)
    end
    info[editor.info] = says or nil
  end
  for key, value in pairs(t) do
    if property.isDeclaration(value) then
      local why = refused(key)
      if why then
        error(("%s: a property cannot be named %s: %s"):format(file, key, why), 0)
      end
      info.properties[#info.properties + 1] = { name = key, decl = value }
    end
  end
  table.sort(info.properties, function(a, b)
    return a.decl.order < b.decl.order
  end)
  for _, p in ipairs(info.properties) do
    local why = property.refusesBeside(p.decl, t, "type")
    if why then
      error(("%s: the property %s %s"):format(file, p.name, why), 0)
    end
  end
  for _, editor in ipairs(EDITORS) do
    local lacks = info[editor.info] and editor.refuses(t, info.properties)
    if lacks then
      error(("%s: a type with %s needs %s"):format(file, editor.name, lacks), 0)
    end
  end
  loading[name] = true
  local ok2, err = pcall(function()
    -- a need is a type name, a list of names of which one is needed, or { "type" | { "a", "b" }, where = "node"|"above"|"tree", when = { ... } } (DESIGN 6.6)
    local NEEDS_ERR = file .. ': needs entries are a type name, a list of names, or { typeOrList, where = "node"|"above"|"tree", when = { ... } }'
    local NEED_WHERE = { node = true, above = true, tree = true }
    local function isStringList(v)
      if type(v) ~= "table" or #v == 0 then
        return false
      end
      for k, one in pairs(v) do
        if type(k) ~= "number" or k < 1 or k > #v or k % 1 ~= 0 or type(one) ~= "string" or one == "" then
          return false
        end
      end
      return true
    end
    for _, entry in ipairs(t.needs or {}) do
      local names, where, when
      if type(entry) == "string" and entry ~= "" then
        names, where = { entry }, "node"
      elseif isStringList(entry) then
        names, where = {}, "node"
        for i, one in ipairs(entry) do
          names[i] = one
        end
      elseif type(entry) == "table" then
        for k in pairs(entry) do
          if k ~= 1 and k ~= "where" and k ~= "when" then
            error(("%s: unknown key %s in needs entry"):format(file, tostring(k)), 0)
          end
        end
        if type(entry[1]) == "string" and entry[1] ~= "" then
          names = { entry[1] }
        elseif isStringList(entry[1]) then
          names = {}
          for i, one in ipairs(entry[1]) do
            names[i] = one
          end
        else
          error(NEEDS_ERR, 0)
        end
        where = entry.where == nil and "node" or entry.where
        if type(where) ~= "string" or not NEED_WHERE[where] then
          error(("%s: needs where must be \"node\", \"above\", or \"tree\", not %s"):format(file, tostring(where)), 0)
        end
        if entry.when ~= nil then
          local why = property.validateWhen(entry.when, ("needs %s when"):format(table.concat(names, " or ")), function(propName)
            return property.isDeclaration(rawget(t, propName))
          end)
          if why then
            error(("%s: %s"):format(file, why), 0)
          end
          when = entry.when
        end
      else
        error(NEEDS_ERR, 0)
      end
      -- only node-level needs are loaded and checked for cycles here; above/tree are metadata (so packages can name each other without cycles)
      if where == "node" then
        for _, one in ipairs(names) do
          if one == name then
            error(("the types %s need each other in a circle"):format(name), 0)
          end
          component.type(one)
        end
      end
      info.needs[#info.needs + 1] = { types = names, where = where, when = when }
    end
    for _, clash in ipairs(t.conflicts or {}) do
      if type(clash) ~= "string" or clash == "" then
        error(file .. ": conflicts is a list of types' names", 0)
      end
      info.conflicts[#info.conflicts + 1] = clash
    end
  end)
  loading[name] = nil
  if not ok2 then
    error(err, 0)
  end
  return info
end

---Puts the defaults of a type's properties into its table, in the place of their declarations, with what every component has.
---@param info onlr.Type
function component.fill(info)
  local t = info.table
  for _, p in ipairs(info.properties) do
    local default = p.decl.default
    t[p.name] = type(default) == "table" and property.copy(default) or default
  end
  t.isEnabled = isEnabled
  t.setEnabled = setEnabled
end

---The type of that name, loaded the first time it is asked for.
---@param name string such as "bump.body"
---@return onlr.Type
function component.type(name)
  local info = types[name]
  if info then
    return info
  end
  if type(name) ~= "string" then
    error("a type's name is a text", 0)
  end
  if loading[name] then
    error(("the types %s need each other in a circle"):format(name), 0)
  end
  local file = find(name)
  local ok, t
  if isScript(file) then
    -- an ira-script's Lua is built from its graph, not required (DESIGN 6.8)
    ok, t = pcall(require("onlr.library.graph").loadScript, file, name)
  else
    local module = file:gsub("%.lua$", ""):gsub("/init$", ""):gsub("/", ".")
    ok, t = pcall(require, module)
  end
  if not ok then
    error(t, 0)
  end
  info = component.read(name, file, t)
  component.fill(info)
  know(name)
  types[name] = info
  return info
end

---Every type that was loaded, by name, for the preview's answers.
---@return table<string, onlr.Type>
function component.loaded()
  return types
end

---Puts a component into a node's components, under its type's name.
---@param node onlr.Node
---@param name string
---@param c onlr.Component
function component.put(node, name, c)
  local parts = split(name)
  local t = node.components
  local space = component.space()
  for i = 1, #parts - 1 do
    space = space.names[parts[i]] --[[@as onlr.Space]]
    local inner = rawget(t, parts[i])
    if not inner then
      inner = setmetatable({}, component.metaOf(space))
      rawset(t, parts[i], inner)
    end
    t = inner
  end
  rawset(t, parts[#parts], c)
  node._byType[name] = c
end

---Takes a component out of a node's components.
---@param node onlr.Node
---@param name string
function component.take(node, name)
  local parts = split(name)
  local t = node.components
  for i = 1, #parts - 1 do
    t = rawget(t, parts[i])
    if not t then
      return
    end
  end
  rawset(t, parts[#parts], nil)
  node._byType[name] = nil
end

-- Puts a node's records in the order that they run in (DESIGN 5).
local function sort(node)
  local names, byName, records = {}, {}, {}
  for i, r in ipairs(node._records) do
    names[i], byName[r.type.name] = r.type.name, r
  end
  local function needsOf(name)
    return byName[name].type.needs
  end
  for i, name in ipairs(order.of(names, node._componentOrder, needsOf)) do
    records[i] = byName[name]
  end
  node._records = records
end

---Makes components on a node, with no values yet, and their records. They do not enter the tree's life here.
---@param node onlr.Node
---@param infos onlr.Type[] their types
---@return onlr.Record[] records one for each, as the types are given
function component.make(node, infos)
  local records = {}
  for i, info in ipairs(infos) do
    if node._byType[info.name] then
      error(("the node %s already has a %s"):format(tostring(node.name), info.name), 0)
    end
    local c = setmetatable({ node = node }, info.meta)
    ---@type onlr.Record
    local r = {
      component = c, node = node, type = info, enabled = true, running = false, alive = true, loaded = false, started = false,
      live = false, drawn = false, pending = false, removing = false, removed = false, holds = {},
    }
    life.records[c] = r
    records[i], node._records[#node._records + 1] = r, r
    component.put(node, info.name, c)
  end
  sort(node)
  return records
end

---The names of a need: a normalized need entry, a type's name alone, or a list of names (DESIGN 6.6).
---@param need onlr.Need|string|string[]
---@return string[]
function component.oneOf(need)
  if type(need) == "table" then
    return need.types or need
  end
  return { need }
end

---Whether a need is met by the types that a node has, given as a set of names.
---@param need onlr.Need|string|string[]
---@param have table<string, any>
---@return boolean
function component.met(need, have)
  for _, one in ipairs(component.oneOf(need)) do
    if have[one] then
      return true
    end
  end
  return false
end

---Whether a need of a component's type holds for the component as it is now, on its own node: a need of a node above it or of the tree
---is checked when it loads alone (DESIGN 6.6).
---@param r onlr.Record
---@param need onlr.Need
---@return boolean
function component.needsNow(r, need)
  return need.where == "node" and (need.when == nil or property.matchesWhen(need.when, function(name)
    return r.component[name]
  end))
end

-- Whether a need's optional when holds for a node's raw component values (or type defaults). given holds the values that a component gets
-- as it is added, by its type.
local function needApplies(node, info, need, given)
  if not need.when then
    return true
  end
  local layers = given and given[info.name] and { { values = given[info.name] } } or node._layers and node._layers[info.name]
  local raw = {}
  for _, layer in ipairs(layers or {}) do
    for k, v in pairs(layer.values or {}) do
      raw[k] = v
    end
  end
  return property.matchesWhen(need.when, function(propName)
    if raw[propName] ~= nil then
      return raw[propName]
    end
    for _, p in ipairs(info.properties) do
      if p.name == propName then
        return p.decl.default
      end
    end
  end)
end

---The types that a node lacks among those that the given types need on their node, with what they need in turn.
---@param node onlr.Node
---@param names string[]
---@param given table<string, table?>? the values that a component gets as it is added, by its type
---@return string[]
function component.missingNeeds(node, names, given)
  local have, out = {}, {}
  for _, name in ipairs(names) do
    have[name] = true
  end
  for name in pairs(node._byType) do
    have[name] = true
  end
  local function add(name)
    local info = component.type(name)
    for _, need in ipairs(info.needs) do
      if need.where == "node" and needApplies(node, info, need, given) and not component.met(need, have) then
        local first = need.types[1]
        have[first] = true
        out[#out + 1] = first
        add(first)
      end
    end
  end
  for _, name in ipairs(names) do
    add(name)
  end
  return out
end

---What a node lacks among the node-level needs of the given types, for an error: "player needs bump.body, which the node lacks".
---@param node onlr.Node
---@param names string[]
---@return string
function component.lacking(node, names)
  local have = {}
  for _, name in ipairs(names) do
    have[name] = true
  end
  for name in pairs(node._byType) do
    have[name] = true
  end
  local parts = {}
  for _, name in ipairs(names) do
    local info = component.type(name)
    for _, need in ipairs(info.needs) do
      if need.where == "node" and needApplies(node, info, need) and not component.met(need, have) then
        parts[#parts + 1] = ("%s needs %s, which the node lacks"):format(name, table.concat(need.types, " or "))
      end
    end
  end
  return table.concat(parts, "; ")
end

return component
