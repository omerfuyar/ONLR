-- Making nodes from node files (DESIGN 5 and 9): plain nodes, instances with their changes, and variants.
-- It works in steps. First it makes every node, and notes for each component the values that the file
-- and each change of an instance give it. Then it makes every component, and then gives them their values,
-- so a property that names a node finds it, wherever in the file that node is.
---@diagnostic disable: invisible -- the engine reads the fields of its nodes that a script does not see

local data = require("onlr.library.data")
local life = require("onlr.library.life")
local component = require("onlr.library.component")
local property = require("onlr.library.property")
local checks = require("onlr.library.checks")
local nodes = require("onlr.library.node")
local instances = require("onlr.library.instances")
local translate = require("onlr.library.translate")

local build = {}

---What one build shares.
---@class onlr.BuildContext
---@field lenient boolean? in the node view: a problem is noted on its node, and the rest is made
---@field todo onlr.Node[] the nodes whose components wait for the next steps

local function note(node, ctx, message)
  if ctx.lenient then
    node._errors = node._errors or {}
    node._errors[#node._errors + 1] = message
    return
  end
  life.building = node
  error(message, 0)
end

local function nodeLabel(node)
  if node.name and node.name ~= "" then
    return node.name
  end
  return tostring(node._id or "")
end

local function sortedKeys(t)
  local keys = {}
  for k in pairs(t) do
    keys[#keys + 1] = k
  end
  table.sort(keys, function(a, b)
    return tostring(a) < tostring(b)
  end)
  return keys
end

local ENTRY_ALLOWED = {
  id = true, format = true, name = true, posX = true, posY = true, rot = true, sclX = true, sclY = true,
  z = true, active = true, tags = true, componentOrder = true, components = true, children = true,
}
local ENTRY_CANDIDATES = {
  "id", "format", "name", "posX", "posY", "rot", "sclX", "sclY",
  "z", "active", "tags", "componentOrder", "components", "children",
}
local CHANGE_ALLOWED = {
  name = true, posX = true, posY = true, rot = true, sclX = true, sclY = true,
  z = true, active = true, tags = true, componentOrder = true, components = true, children = true,
}
local CHANGE_CANDIDATES = {
  "name", "posX", "posY", "rot", "sclX", "sclY",
  "z", "active", "tags", "componentOrder", "components", "children",
}
local INSTANCE_ALLOWED = { id = true, instance = true, format = true }
local INSTANCE_CANDIDATES = { "id", "instance", "format" }
-- a node's field for each of a file's, in the order that errors name them
local NODE_FIELDS = {
  { "name", "name" }, { "posX", "posX" }, { "posY", "posY" }, { "rot", "rot" }, { "sclX", "sclX" }, { "sclY", "sclY" }, { "z", "_z" },
  { "active", "_active" }, { "componentOrder", "_componentOrder" },
}

-- Whether a node's entry has a field that a node can hold; one that it cannot is noted.
local function has(node, entry, field, scope, ctx)
  local value = entry[field]
  if value == nil then
    return false
  end
  local wrong = checks.field(field, value)
  if wrong then
    note(node, ctx, ("%s, node %s: %s"):format(scope.file, nodeLabel(node), wrong))
  end
  return not wrong
end

-- Lays the fields of a node's entry, or of a change, over a node, and notes its components' values.
local function lay(node, entry, scope, change, ctx)
  local label = nodeLabel(node)
  if type(entry) ~= "table" then
    note(node, ctx, ("%s, node %s: a node entry must be a table, not %s"):format(scope.file, label, type(entry)))
    return
  end
  local allowed = change and CHANGE_ALLOWED or ENTRY_ALLOWED
  local candidates = change and CHANGE_CANDIDATES or ENTRY_CANDIDATES
  for _, k in ipairs(sortedKeys(entry)) do
    if not allowed[k] then
      note(node, ctx, ("%s, node %s: unknown field %s%s"):format(scope.file, label, tostring(k), checks.hint(k, candidates)))
    end
  end
  for _, field in ipairs(NODE_FIELDS) do
    if has(node, entry, field[1], scope, ctx) then
      node[field[2]] = entry[field[1]]
    end
  end
  if has(node, entry, "tags", scope, ctx) then
    -- a list of the node's own, as every instance shares the file's; a change's takes the place of the base's (DESIGN 9)
    node._tags = property.copy(entry.tags)
  end
  if has(node, entry, "components", scope, ctx) then
    node._layers[#node._layers + 1] = { components = entry.components, scope = scope }
  end
  has(node, entry, "children", scope, ctx)
end

-- The engine's maker of nodes for the walk over a file's instances (instances.lua): nodes with their fields, whose components
-- wait in ctx.todo for the next steps.
---@param ctx onlr.BuildContext
---@return onlr.Maker
local function maker(ctx)
  return {
    file = function(path)
      return data.load("node", path)
    end,
    node = function(entry, scope)
      local node = nodes.new(type(entry.name) == "string" and entry.name or "")
      node._id = entry.id
      node._path = scope.prefix .. entry.id
      node._layers = {}
      node._file = scope.file
      ctx.todo[#ctx.todo + 1] = node
      return node
    end,
    lay = function(node, entry, scope, change)
      lay(node, entry, scope, change, ctx)
    end,
    attach = nodes.attach,
    first = function(node, path)
      node._path = path
    end,
    instance = function(node, entry, scope, unused)
      local label = nodeLabel(node)
      for _, k in ipairs(sortedKeys(entry)) do
        if not INSTANCE_ALLOWED[k] then
          note(node, ctx, ("%s, instance %s: unknown field %s%s"):format(scope.file, tostring(entry.id), tostring(k), checks.hint(k, INSTANCE_CANDIDATES)))
        end
      end
      if entry.instance.changes ~= nil and type(entry.instance.changes) ~= "table" then
        note(node, ctx, ("%s, instance %s: changes must be a table, not %s"):format(scope.file, label, type(entry.instance.changes)))
      end
      for _, key in ipairs(unused) do
        note(node, ctx, ("%s: the instance %s changes %s, which names no node"):format(scope.file, entry.id, tostring(key)))
      end
    end,
    -- In the node view, an instance whose base does not load, such as a deleted node file, is an empty node with the error, as the
    -- editor's tree shows it, and the rest of the file is made; in a game, the error goes on (DESIGN 9)
    failed = ctx.lenient and function(entry, scope, message)
      local node = nodes.new(type(entry.name) == "string" and entry.name or entry.id)
      node._id = entry.id
      node._path = scope.prefix .. entry.id
      node._layers = {}
      node._file, node._base = scope.file, entry.instance.base
      node._errors = { message }
      lay(node, { posX = entry.posX, posY = entry.posY, rot = entry.rot, sclX = entry.sclX, sclY = entry.sclY, z = entry.z, active = entry.active }, scope, false, ctx)
      ctx.todo[#ctx.todo + 1] = node
      return node
    end or nil,
  }
end

-- Splits a node file's components, tables in tables by the dots of their names, into entries by type name.
local function flatten(components, space, prefix, out, node, ctx, file)
  for key, value in pairs(components) do
    local entry = space.names[key]
    if type(value) ~= "table" then
      note(node, ctx, ("%s, node %s: the component %s%s is not a table"):format(file, node.name, prefix, tostring(key)))
    elseif type(entry) == "table" then
      flatten(value, entry, prefix .. key .. ".", out, node, ctx, file)
    elseif entry == true then
      out[prefix .. key] = value
    elseif type(entry) == "string" then
      note(node, ctx, ("%s, node %s: %s"):format(file, node.name, entry))
    else
      note(node, ctx, ("%s, node %s: %s"):format(file, node.name, component.unknown(prefix .. tostring(key))))
    end
  end
end

---Goes over the files that a node file needs, without making its nodes: itself, its instances' bases, what its values name, and the
---node files of its properties with preload, with theirs (DESIGN 6.2).
---@param path string
---@param visit fun(kind: "image"|"font"|"sound"|"shader"|"tileset"|"node", path: string?, option: any): any gets each file; for a node file it gives the file's table, or nil to pass it over
---@param seen? table<string, boolean> the node files that it has been to
function build.files(path, visit, seen)
  seen = seen or {}
  if seen[path] then
    return
  end
  seen[path] = true
  local fileData = visit("node", path)
  if not fileData then
    return
  end
  local function values(decl, value, isChange)
    local kind = decl.kind
    if value == "" then
      value = nil -- it names no file (DESIGN 9)
    end
    if kind == "list" and type(value) == "table" then
      for _, item in ipairs(value) do
        values(decl.item, item, false)
      end
    elseif kind == "group" and type(value) == "table" then
      for field, fieldDecl in pairs(decl.fields) do
        if not isChange or value[field] ~= nil then
          values(fieldDecl, value[field], isChange)
        end
      end
    elseif kind == "image" and value then
      visit("image", value)
    elseif kind == "sound" and value then
      local soundPath, stream = property.soundOf(decl, value)
      if soundPath then
        visit("sound", soundPath, stream)
      end
    elseif kind == "font" then
      visit("font", type(value) == "table" and value.path ~= "" and value.path or nil,
        type(value) == "table" and value.size or decl.options.size or 12)
    elseif kind == "shader" and value then
      for _, img in ipairs(require("onlr.library.shader").defaultImagePathsOf(value)) do
        visit("image", img)
      end
      visit("shader", value)
    elseif kind == "tileset" and value then
      visit(kind, value)
    elseif kind == "values" and type(value) == "table" then
      -- a text among a shader's values is an image's path
      for _, item in pairs(value) do
        if type(item) == "string" and item ~= "" then
          visit("image", item)
        end
      end
    elseif kind == "nodeFile" and value and decl.options.preload then
      build.files(value, visit, seen)
    end
  end
  local function entries(entry, isChange)
    if type(entry.instance) == "table" then
      build.files(entry.instance.base, visit, seen)
      for _, change in pairs(entry.instance.changes or {}) do
        entries(change, true)
      end
    end
    local flat = {}
    pcall(flatten, entry.components or {}, component.space(), "", flat, {}, { lenient = true }, path)
    for typeName, held in pairs(flat) do
      local ok, info = pcall(component.type, typeName)
      if ok then
        for _, p in ipairs(info.properties) do
          if not isChange or held[p.name] ~= nil then
            values(p.decl, held[p.name], isChange)
          end
        end
      end
    end
    for _, child in ipairs(entry.children or {}) do
      entries(child, false)
    end
  end
  entries(fileData, false)
end

-- The second step: makes a node's components. Their values wait for the third step, since a property may name a component of a
-- node that comes later. A node that lacks a type that one of its components needs is an error, so a game fails where the file is
-- wrong; in the node view it is noted on the node, and the need is added with its defaults, so the view still draws it (DESIGN 6.6).
local function make(node, ctx)
  local layers = node._layers
  node._layers = nil
  -- For each type, the values that each layer gives it, the file's own first.
  local byType, order = {}, {}
  for _, layer in ipairs(layers) do
    local flat = {}
    flatten(layer.components, component.space(), "", flat, node, ctx, layer.scope.file)
    for name, values in pairs(flat) do
      if not byType[name] then
        byType[name] = {}
        order[#order + 1] = name
      end
      local scope = layer.scope
      byType[name][#byType[name] + 1] = {
        values = values,
        resolve = function(id)
          return scope.nodes[id]
        end,
      }
    end
  end
  table.sort(order)

  local names = {}
  for _, name in ipairs(order) do
    local ok, err = pcall(component.type, name)
    if ok then
      names[#names + 1] = name
    else
      note(node, ctx, ("%s, node %s: %s"):format(node._file, node.name, tostring(err)))
    end
  end
  node._layers = byType
  local missing = component.missingNeeds(node, names)
  if #missing > 0 then
    note(node, ctx, ("%s, node %s: %s"):format(node._file, node.name, component.lacking(node, names)))
    for _, need in ipairs(missing) do
      names[#names + 1] = need
      byType[need] = {}
    end
  end

  local types = {}
  for i, name in ipairs(names) do
    types[i] = component.type(name)
  end
  component.make(node, types)
end

-- The third step: gives a node's components their values.
local function assign(node, ctx)
  local byType = node._layers
  node._layers = nil
  for _, r in ipairs(node._records) do
    local info, name = r.type, r.type.name
    local c = r.component
    ---@type onlr.ValueContext
    local vctx = { file = node._file, node = node.name, component = name, holds = r.holds, lenient = ctx.lenient }
    vctx.preload = function(path, propName)
      build.files(path, function(kind, file, option)
        return property.load(vctx, propName, kind, file, option)
      end)
    end
    for _, p in ipairs(info.properties) do
      local propLayers = {}
      for _, layer in ipairs(byType[name]) do
        if layer.values[p.name] ~= nil then
          propLayers[#propLayers + 1] = { value = layer.values[p.name], resolve = layer.resolve }
        end
      end
      local value, set = property.merge(p.decl, propLayers, vctx, p.name)
      if set then
        c[p.name] = value
      end
      -- a translated property holds ids, which become the language's texts (DESIGN 7.4)
      if translate.has(p.decl) then
        translate.give(c, p.name, p.decl)
      end
    end
    for _, layer in ipairs(byType[name]) do
      if layer.values.enabled ~= nil then
        r.enabled = layer.values.enabled and true or false
      end
    end
    for _, message in ipairs(vctx.errors or {}) do
      note(node, ctx, message)
    end
  end
end

---Makes the nodes of a node file, with their components and values. The nodes are not in the tree yet.
---@param path string a node file, such as "nodes/coin.lua"
---@param lenient boolean? in the node view: problems are noted on their nodes as _errors, and the rest is made
---@return onlr.Node first the file's first node
---@return onlr.Scope scope the file's nodes by their ids
function build.file(path, lenient)
  if type(path) ~= "string" then
    error("a node file is named by its path", 0)
  end
  ---@type onlr.BuildContext
  local ctx = { lenient = lenient or life.mode == "preview", todo = {} }
  local first, scope = instances.walk(path, maker(ctx))
  -- the node that is made is known, so an error in its entry leads to it (errors.lua)
  for _, node in ipairs(ctx.todo) do
    node._from = path
    life.building = node
    make(node, ctx)
  end
  for _, node in ipairs(ctx.todo) do
    life.building = node
    assign(node, ctx)
  end
  life.building = nil
  return first, scope
end

return build
