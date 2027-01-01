-- The project's layers (DESIGN 3.2, 7.2, 13.2): the names that manifest.lua declares, and its matrices of which of them meet, such as
-- collisions. What the packages say of the matrices, which nodes use a layer, and the changes, each one record of the history.

local ecs = require("ecs")
local format = require("format")
local resolve = require("resolve")
local model = require("graphmodel")
local cache = require("projectfiles")
local assets = require("projectassets")
local uses = require("projectuses")
local packaging = require("projectpackages")

local checks = assert(loadfile(ecs.plugin.folder .. "../../packages/onlr/library/checks.lua"))()

local layers = {}

---The most layers that a project may have, as the engine takes them.
layers.MAX = checks.LAYERS

---The layer that a project has without declaring any, on which a new component starts.
layers.DEFAULT = "default"

-- The matrices that the engine checks as the game starts, whether or not a package that reads them is there.
local OWN = { { name = "collisions", symmetric = true }, { name = "shadows" } } ---@type onlr.PackageMatrix[]

local LINES = 10 -- the most lines of scripts and blocks that a rename names as still having the old name

---The project's layers in the order that its manifest declares them. A project that declares none has one, default, as in the engine.
---@return string[]
function layers.list()
  local file = cache.P and cache.getFile("manifest.lua")
  local manifest = file and file.data
  local names = {}
  for _, name in ipairs(manifest and type(manifest.layers) == "table" and manifest.layers or {}) do
    if type(name) == "string" and name ~= "" then
      names[#names + 1] = name
    end
  end
  return #names > 0 and names or { layers.DEFAULT }
end

---The number of a layer in the project's list, or nil when the project has none of the name.
---@param name string?
---@return integer?
function layers.index(name)
  for i, each in ipairs(layers.list()) do
    if each == name then
      return i
    end
  end
end

-- Matrices

local declared ---@type onlr.PackageMatrix[]? what the project's packages declare, read again once they may have changed
for _, name in ipairs({ "onlr.opened", "onlr.closed", "onlr.packages", "onlr.disk" }) do
  ecs.event.subscribe(name, function()
    declared = nil
  end)
end

---The matrices of layers that the project's packages read, as their manifests declare them (DESIGN 11.2), by name: one that two packages
---read, as physics and bump read collisions, is one.
---@return onlr.PackageMatrix[]
function layers.matrices()
  if not declared then
    declared = {}
    local seen = {}
    for _, entry in ipairs(packaging.manifests()) do
      local list = entry.manifest.matrices
      for _, matrix in ipairs(type(list) == "table" and list or {}) do
        if type(matrix) == "table" and format.isName(matrix.name) and not seen[matrix.name] then
          seen[matrix.name] = true
          declared[#declared + 1] = matrix
        end
      end
    end
    table.sort(declared, function(a, b)
      return a.name < b.name
    end)
  end
  return declared
end

-- A matrix by its name, as a package of the project declares it, or the engine's own; nil when there is none.
---@param name string
---@return onlr.PackageMatrix?
local function matrixOf(name)
  for _, list in ipairs({ layers.matrices(), OWN }) do
    for _, matrix in ipairs(list) do
      if matrix.name == name then
        return matrix
      end
    end
  end
end

-- What a matrix says of a row's layer and a column's: true, false, or nil when it says nothing, which the engine takes for true.
local function written(manifest, name, row, column)
  local matrix = manifest[name]
  local values = type(matrix) == "table" and matrix[row] or nil
  if type(values) == "table" then
    return values[column]
  end
end

---Whether two layers meet in a matrix of the manifest, as they do unless it says false. In a symmetric one either way round says it.
---@param name string the matrix's, such as "collisions"
---@param row string
---@param column string
---@return boolean
function layers.meet(name, row, column)
  local matrix = matrixOf(name)
  local file = cache.P and cache.getFile("manifest.lua")
  local manifest = file and file.data or {}
  return written(manifest, name, row, column) ~= false
    and not (matrix ~= nil and matrix.symmetric and written(manifest, name, column, row) == false)
end

-- Sets what a matrix says of two layers, and takes the tables away that hold nothing more, so the manifest has only what differs.
local function write(manifest, name, row, column, value)
  local matrix = type(manifest[name]) == "table" and manifest[name] or {}
  local values = type(matrix[row]) == "table" and matrix[row] or {}
  values[column] = value
  matrix[row] = next(values) ~= nil and values or nil
  manifest[name] = next(matrix) ~= nil and matrix or nil
end

---Sets whether two layers meet in a matrix, as one change. Those that do not are written once: under the layer that the manifest has them
---under, else under the first of the two.
---@param name string the matrix's
---@param row string
---@param column string
---@param on boolean
---@return boolean ok
---@return string? why
function layers.setMeet(name, row, column, on)
  local matrix, first, second = matrixOf(name), layers.index(row), layers.index(column)
  if not matrix then
    return false, ("No package of the project reads %s."):format(name)
  elseif not (first and second) then
    return false, ("There is no layer named %s."):format(first and column or row)
  elseif layers.meet(name, row, column) == on then
    return true
  end
  cache.edit("Change " .. name, function(touch)
    local manifest = assert(touch("manifest.lua"))
    if on then
      write(manifest, name, row, column, nil)
      if matrix.symmetric then
        write(manifest, name, column, row, nil)
      end
      return
    end
    if matrix.symmetric and (written(manifest, name, column, row) ~= nil
      or written(manifest, name, row, column) == nil and second < first) then
      row, column = column, row
    end
    write(manifest, name, row, column, false)
  end)
  return true
end

-- Uses

-- Goes through the texts of a property's value that name a layer, as its declaration says, at any depth of a list or a group. What a node
-- file does not write has its default when useDefaults is not false (partial instance overrides skip omitted group fields).
---@param decl table
---@param value any
---@param visit fun(layer: string)
---@param useDefaults boolean?
local function eachLayer(decl, value, visit, useDefaults)
  if value == nil then
    if useDefaults == false then
      return
    end
    value = decl.default
  end
  if type(value) == "table" then
    for _, item in ipairs(decl.item and value or {}) do
      eachLayer(decl.item, item, visit, true)
    end
    for _, field in ipairs(decl.fields or {}) do
      eachLayer(field, value[field.name], visit, useDefaults)
    end
  elseif type(value) == "string" and decl.options and decl.options.pick == "layer" and (value ~= "" or decl.default ~= "") then
    visit(value)
  end
end

---The first layer that a property's value names and the manifest does not declare, which stops the game, at any depth of a list or a group;
---nil when there is none. An empty text names none where the property's default is empty.
---@param decl table the property's declaration
---@param value any
---@return string?
function layers.unknown(decl, value)
  local found
  eachLayer(decl, value, function(name)
    found = found or not layers.index(name) and name or nil
  end)
  return found
end

-- Every text of a value, at any depth.
local function eachText(value, visit)
  if type(value) == "string" then
    visit(value)
  elseif type(value) == "table" then
    for _, each in pairs(value) do
      eachText(each, visit)
    end
  end
end

---What a node file says of layers itself: how many nodes use each, and a component's type for each text that may be one, as the preview has
---not read the type.
---@class onlr.editor.LayersOfFile
---@field nodes table<string, integer>
---@field unread table<string, string>

-- They are kept for as long as the editor keeps the file's tree, which a change of the file or an answer of the preview makes anew.
local counted = setmetatable({}, { __mode = "k" }) ---@type table<onlr.editor.Tree, onlr.editor.LayersOfFile>

---@param path string
---@return onlr.editor.LayersOfFile
local function ofFile(path)
  local t = cache.tree(path)
  if counted[t] then
    return counted[t]
  end
  local found = { nodes = {}, unread = {} } ---@type onlr.editor.LayersOfFile
  for _, node in ipairs(t.order) do
    local held = {}
    for typeName in pairs(node.components) do
      local values, own = uses.written(node, typeName)
      local info = assert(cache.P).types[typeName]
      if info and not info.error then
        for _, decl in ipairs(info.properties or {}) do
          -- a value that an instance's change leaves out is its base's, which the base's own file says
          if own or values[decl.name] ~= nil then
            eachLayer(decl, values[decl.name], function(layer)
              held[layer] = true
            end, own)
          end
        end
      else
        -- a type that is not there, as one of a package that was removed, is never read
        local coming = assert(cache.P).typeFiles[typeName] and typeName or nil
        eachText(values, function(text)
          held[text], found.unread[text] = true, coming or found.unread[text]
        end)
      end
    end
    for layer in pairs(held) do
      found.nodes[layer] = (found.nodes[layer] or 0) + 1
    end
  end
  counted[t] = found
  return found
end

---Which nodes use a layer: how many, and the node files that say so, by name. A node of an instance counts in the file of its base, unless
---the instance gives it the layer. unread names a component's type of theirs that the preview has not read, so its text may be no layer.
---@param name string
---@return { count: integer, files: string[], unread: string? }
function layers.uses(name)
  local out = { count = 0, files = {} }
  for _, path in ipairs(assets.nodeFiles()) do
    local found = ofFile(path)
    if found.nodes[name] then
      out.count = out.count + found.nodes[name]
      out.files[#out.files + 1] = path
      out.unread = out.unread or found.unread[name]
    end
  end
  return out
end

-- Changes

-- A name as it is kept, without the spaces around it.
local function trimmed(name)
  return (name:match("^%s*(.-)%s*$"))
end

---What is wrong with a layer's name; nil when nothing is.
---@param name string
---@param own string? the layer that gets the name, which may keep its own
---@return string?
function layers.problem(name, own)
  name = trimmed(name)
  if name == "" then
    return "Type a name."
  elseif name ~= own and layers.index(name) then
    return ("There is a layer named %s already."):format(name)
  end
end

---Adds a layer after the others, as one change. It meets every layer.
---@param name string
---@return boolean ok
---@return string? why
function layers.add(name)
  name = trimmed(name)
  local list = layers.list()
  local problem = layers.problem(name) or #list >= layers.MAX and ("A project has at most %d layers."):format(layers.MAX)
  if problem then
    return false, problem
  end
  cache.edit("Add layer " .. name, function(touch)
    list[#list + 1] = name
    assert(touch("manifest.lua")).layers = list
  end)
  return true
end

-- Changes a layer's name in the matrices of a manifest, or takes it out with none: those that the packages declare, and the engine's own,
-- which it checks also when no package reads them.
local function renameInMatrices(manifest, from, to)
  local names = {}
  for _, list in ipairs({ OWN, layers.matrices() }) do
    for _, matrix in ipairs(list) do
      names[matrix.name] = true
    end
  end
  for name in pairs(names) do
    local matrix = manifest[name]
    if type(matrix) == "table" then
      local renamed = {}
      for row, values in pairs(matrix) do
        if type(values) == "table" then
          local into = {}
          for column, value in pairs(values) do
            if column ~= from then
              into[column] = value
            elseif to then
              into[to] = value
            end
          end
          values = next(into) ~= nil and into or nil
        end
        if row ~= from then
          renamed[row] = values
        elseif to then
          renamed[to] = values
        end
      end
      manifest[name] = next(renamed) ~= nil and renamed or nil
    end
  end
end

-- Which nodes use a layer, in words: 3 nodes use it, in nodes/enemy.lua and nodes/level.lua.
---@param used { count: integer, files: string[] }
---@return string
local function told(used)
  local files = {}
  for i = 1, math.min(#used.files, #used.files > 4 and 3 or 4) do
    files[i] = used.files[i]
  end
  local more = #used.files - #files
  if more > 0 then
    files[#files + 1] = ("%d more files"):format(more)
  end
  local last = table.remove(files)
  return ("%s, in %s"):format(used.count == 1 and "1 node uses it" or ("%d nodes use it"):format(used.count),
    #files > 0 and table.concat(files, ", ") .. " and " .. last or last)
end

---Why a layer cannot be removed: new components start on it, or nodes use it, as a node on a layer that is not there stops the game; nil when
---it can be.
---@param name string
---@return string?
function layers.whyStays(name)
  if name == layers.DEFAULT then
    return "New components start on it"
  end
  local used = layers.uses(name)
  return used.count > 0 and told(used) or nil
end

---Removes a layer that no node uses, and what the matrices say of it, as one change.
---@param name string
---@return boolean ok
---@return string? why
function layers.remove(name)
  local index = layers.index(name)
  local why = not index and ("There is no layer named %s."):format(name) or layers.whyStays(name)
  if why then
    return false, why
  end
  cache.edit("Remove layer " .. name, function(touch)
    local manifest = assert(touch("manifest.lua"))
    local list = layers.list()
    table.remove(list, index)
    -- a project that declares no layers has default
    manifest.layers = not (#list == 1 and list[1] == layers.DEFAULT) and #list > 0 and list or nil
    renameInMatrices(manifest, name)
  end)
  return true
end

-- Whether a text of a block says that it is about layers, such as the name of a property or a function: layer, bulletLayer or onlr.layers.
local function aboutLayers(text)
  return text:find("%f[%a]layer") ~= nil or text:find("Layer", 1, true) ~= nil
end

-- What still has a layer's old name after a rename: the lines of the project's scripts with it in quotes that are about layers, and the
-- blocks of its graphs. A script is its author's, and a block's text may be another thing's name, so the editor changes neither.
---@param name string
---@return { file: string, line: integer?, block: string? }[]
local function left(name)
  local found = {}
  uses.eachScript(function(path, package)
    local text, number = not package and format.readFile(cache.absolute(path)) or "", 0
    for line in (text .. "\n"):gmatch("(.-)\n") do
      number = number + 1
      local rest = line:gsub("[\"']" .. name:gsub("%p", "%%%0") .. "[\"']", "")
      if rest ~= line and not line:match("^%s*%-%-") and aboutLayers(rest) then
        found[#found + 1] = { file = path, line = number }
      end
    end
  end)
  uses.eachDataFile(function(path)
    local file = cache.graphKind(path) and not path:match("^packages/") and cache.getFile(path)
    for _, holder in ipairs(file and file.data and model.holders(file.data) or {}) do
      for _, block in ipairs(type(holder.blocks) == "table" and holder.blocks or {}) do
        local named, about = false, false
        eachText(block.values, function(text)
          named, about = named or text == name, about or aboutLayers(text)
        end)
        eachText(block.call, function(text)
          about = about or aboutLayers(text)
        end)
        if named and about then
          found[#found + 1] = { file = path, block = block.id }
        end
      end
    end
  end)
  return found
end

---Renames a layer in the manifest, its matrices and every node file, as one change. The console says which lines of scripts and which
---blocks still have the old name.
---@param from string
---@param to string
---@return boolean ok
---@return string? why
function layers.rename(from, to)
  to = trimmed(to)
  if to == from then
    return true
  end
  local index = layers.index(from)
  local problem = not index and ("There is no layer named %s."):format(from) or layers.problem(to, from)
    or from == layers.DEFAULT and "New components start on it, so it keeps its name."
  if problem then
    return false, problem
  end
  local used = layers.uses(from)
  if used.unread then
    -- a text of such a type may be a layer or not, so nothing is renamed
    return false, ("The component %s is not read yet, and its nodes may be on this layer. Try again once it loads."):format(used.unread)
  end
  cache.edit(("Rename layer %s to %s"):format(from, to), function(touch)
    local manifest = assert(touch("manifest.lua"))
    local list = layers.list()
    list[assert(index)] = to
    manifest.layers = list
    renameInMatrices(manifest, from, to)
    for _, path in ipairs(used.files) do
      uses.renameLayer(assert(touch(path)), from, to)
    end
  end)
  local places = left(from)
  for i = 1, math.min(#places, LINES) do
    local place = places[i]
    if place.line then
      cache.say(("%s:%d still names the layer %s, which is %s now."):format(place.file, place.line, from, to), nil, "warn")
    else
      cache.say(("A block of %s still names the layer %s, which is %s now."):format(place.file, from, to),
        { { graph = { file = place.file, block = place.block, text = ("The layer %s is %s now"):format(from, to) } } }, "warn")
    end
  end
  if #places > LINES then
    cache.say(("%d more places still name the layer %s, which is %s now."):format(#places - LINES, from, to), nil, "warn")
  end
  return true
end

return layers
