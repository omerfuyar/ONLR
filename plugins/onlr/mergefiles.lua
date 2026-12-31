-- Merges the files that the editor writes when git finds that both sides changed them (DESIGN 4.4, 13.12): merge.lua puts the tables
-- together, and this gives the Git panel the text, and in words what both sides changed in different ways.

local project = require("project")
local cache = require("projectfiles")
local format = require("format")
local merge = require("merge")
local changes = require("changes")
local shared = require("shared")

local mergefiles = {}

-- What a node's fields are called, as in the inspector (DESIGN 13.4).
local FIELDS = { posX = "Position X", posY = "Position Y", rot = "Rotation", sclX = "Scale X", sclY = "Scale Y", componentOrder = "Order of components" }

-- The data of a node file that is in the project, or nil.
local function nodeFile(path)
  local file = type(path) == "string" and project.isNodeFile(path) and project.file(path)
  return file and file.data
end

-- The name of a node, of its own or of its base.
---@return string
local function nodeName(node)
  local depth = 0
  while node and not node.name and type(node.instance) == "table" and depth < 32 do
    node, depth = nodeFile(node.instance.base), depth + 1
  end
  return node and node.name or "(no name)"
end

-- The node with an id in a node file's tree.
local function find(node, id)
  if node.id == id then
    return node
  end
  local lists = { node.children }
  for _, change in pairs(type(node.instance) == "table" and node.instance.changes or {}) do
    lists[#lists + 1] = change.children
  end
  for _, list in pairs(lists) do
    for _, child in ipairs(list) do
      local found = find(child, id)
      if found then
        return found
      end
    end
  end
end

-- The name of a node that an instance changes, which its path says from the instance's base: ids, each in the file that the one before it
-- is an instance of.
local function changedName(instance, path)
  local node = instance
  for id in path:gmatch("[^/]+") do
    local base = node and type(node.instance) == "table" and nodeFile(node.instance.base)
    node = base and find(base, id) or nil
  end
  return node and nodeName(node) or path
end

-- What an item of a file is called: a node's name, a block's label, or the name of a graph's property or function.
local function itemName(item, kind, types)
  if kind == "graph" and item.type then
    return shared.blockLabel(item, types)
  end
  return kind == "node" and nodeName(item) or tostring(item.name or item.id)
end

-- A value in few words.
local function valueText(value)
  if type(value) ~= "table" then
    return value == nil and "default" or type(value) == "boolean" and (value and "on" or "off") or tostring(value)
  end
  local parts = {}
  for _, item in ipairs(value) do
    parts[#parts + 1] = type(item) ~= "table" and tostring(item) or "a table"
  end
  return parts[1] and table.concat(parts, ", ") or next(value) == nil and "none" or "a table"
end

-- What became of a node, a component or another table of fields that both sides changed.
local function wholeText(value)
  return value == nil and "deleted" or "changed"
end

-- The type of a component that a path names, and where the names after it start: a type of the project's own, or one of a package's, which the
-- file holds in a table of the package's.
local function typeAt(path, at)
  if project.typeInfo(path[at]) or not path[at + 1] then
    return path[at], at + 1
  end
  return path[at] .. "." .. path[at + 1], at + 2
end

-- The value that a conflict in a node, an item of a list or the file itself is of: the names that lead to it, and both sides' in words.
local function valueOf(conflict, kind, nodes)
  local names, path, at = {}, conflict.path, 1
  local mine, theirs = conflict.mine, conflict.theirs
  local typeName, property
  if kind == "node" then
    if path[1] == "instance" and path[2] == "changes" and path[3] then
      -- a node of the instance's base, whose change is the node's
      names[1], at = changedName(conflict.items[#conflict.items], path[3]), 4
    end
    if path[at] == "components" and path[at + 1] then
      typeName, at = typeAt(path, at + 1)
      names[#names + 1], property = typeName, path[at]
    end
  end
  for i = at, #path do
    names[#names + 1] = kind == "node" and not typeName and FIELDS[path[i]] or format.words(path[i])
  end
  if property and at == #path then
    return names, changes.valueText(typeName, property, mine, nodes), changes.valueText(typeName, property, theirs, nodes)
  elseif type(mine) == "table" and next(mine) and not mine[1] or type(theirs) == "table" and next(theirs) and not theirs[1] then
    return names, wholeText(mine), wholeText(theirs)
  end
  return names, valueText(mine), valueText(theirs)
end

-- A conflict as the Git panel shows it: where it is in words, and both values.
---@param conflict onlr.editor.MergeConflict
---@param kind string the file's
---@param nodes table<string, table> the nodes of both sides, by their ids
---@return git.Clash
local function clashOf(conflict, kind, nodes)
  local names, types = {}, kind == "graph" and project.blockTypes() or nil
  for i, item in ipairs(conflict.items) do
    names[i] = itemName(item, kind, types)
  end
  local more, mine, theirs
  if conflict.what == "deleted" then
    more, mine, theirs = {}, wholeText(conflict.mine), wholeText(conflict.theirs)
  elseif conflict.what == "parent" then
    more, mine, theirs = { "Parent" }, nodeName(conflict.mine), nodeName(conflict.theirs)
  else
    more, mine, theirs = valueOf(conflict, kind, nodes)
  end
  for _, name in ipairs(more) do
    names[#names + 1] = name
  end
  return { key = conflict.key, label = table.concat(names, " \u{203A} "), mine = mine, theirs = theirs }
end

-- Every node of a file's tree, by its id.
local function gather(node, into)
  into[node.id] = node
  local function each(list)
    for _, child in ipairs(list or {}) do
      gather(child, into)
    end
  end
  each(node.children)
  for _, change in pairs(type(node.instance) == "table" and node.instance.changes or {}) do
    each(change.children)
  end
end

---Merges a file that git found changed on both sides (git.setMerger).
---@param path string from the project's folder
---@param base string? its text before; nil when each side made it
---@param mine string
---@param theirs string
---@param picks git.Picks
---@return string? text nil for a file that the editor does not write, or that a person wrote in, whose code and comments a merge would lose
---@return git.Clash[]? clashes
function mergefiles.merge(path, base, mine, theirs, picks)
  if not cache.isEditorsFile(path) then
    return nil
  end
  local kind = cache.kindOf(path)
  local function own(text)
    local data = format.read(text, path)
    return data and not format.handwritten(text, format.write(data, kind)) and data or nil
  end
  local mineData, theirsData = own(mine), own(theirs)
  if not mineData or not theirsData then
    return nil
  end
  local merged, conflicts = merge.merge(base and format.read(base, path) or nil, mineData, theirsData, picks)
  local clashes, nodes = {}, {}
  if kind == "node" then
    gather(theirsData, nodes)
    gather(mineData, nodes)
  end
  for i, conflict in ipairs(conflicts) do
    clashes[i] = clashOf(conflict, kind, nodes)
  end
  return format.write(merged, kind), clashes
end

return mergefiles
