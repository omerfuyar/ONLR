-- The changes of the open project's node files (DESIGN 13.1, 13.4, 13.6), each one an edit of projectfiles.lua's history.

local ecs = require("ecs")
local fs = require("fs")
local format = require("format")
local resolve = require("resolve")
local cache = require("projectfiles")
local absolute, isNodeFile = cache.absolute, cache.isNodeFile
local getFile, source, dropTrees, tree = cache.getFile, cache.source, cache.dropTrees, cache.tree
local edit = cache.edit
local eachReference = resolve.references

-- Changing nodes

-- The table that a node's change is written to: an own node's entry, or its change in the instance that holds it.
---@return table change nil when the instance has no such change and none is made
local function target(node, create)
  if node.own then
    return node.raw
  end
  local holder = node.holder
  local changes = holder.instance.changes
  if not changes then
    if not create then
      ---@diagnostic disable-next-line: return-type-mismatch
      return nil
    end
    changes = {}
    holder.instance.changes = changes
  end
  if not changes[node.key] and create then
    changes[node.key] = {}
  end
  return changes[node.key]
end

-- Takes out a change that is left empty, and the changes table with it.
local function prune(node)
  local holder = node.holder
  if node.own or not holder or not holder.instance.changes then
    return
  end
  local change = holder.instance.changes[node.key]
  if change and next(change) == nil then
    holder.instance.changes[node.key] = nil
  end
  if next(holder.instance.changes) == nil then
    holder.instance.changes = nil
  end
end

-- The nodes at paths of a node file's tree, which is made again only after the file changed: an edit's touch forgets it.
local function nodesOf(file, paths)
  local t = tree(file)
  if t.error then
    error(t.error, 0)
  end
  local list = {}
  for _, path in ipairs(paths) do
    local node = t.index[path]
    if node then
      list[#list + 1] = node
    end
  end
  return list, t
end

-- The nodes among them whose values can change: all but an instance whose base does not load, as its changes are written by the ids that the
-- nodes have in that file (DESIGN 13.6).
local function changeable(file, paths)
  local list = {}
  for _, node in ipairs((nodesOf(file, paths))) do
    list[#list + 1] = not node.broken and node or nil
  end
  return list
end

-- The node that new nodes go under: the one at a path, or the file's first when none is there.
---@param path string?
---@return onlr.editor.Node
local function parentAt(file, path)
  local list, t = nodesOf(file, { path })
  return list[1] or t.first --[[@as onlr.editor.Node]]
end

-- Why nothing goes into a node, a node under it or a component, or nil when it does.
---@param parent onlr.editor.Node
---@return string?
local function closed(parent)
  return parent.broken and ("Nothing goes into this instance while %s does not load."):format(parent.broken) or nil
end

-- The topmost of the nodes: those that no other of them holds, so a group whose children are chosen too, as Shift+A chooses them,
-- moves, is duplicated and is copied once, with its children (DESIGN 13.4).
local function topmost(list)
  local listed = {}
  for _, node in ipairs(list) do
    listed[node] = true
  end
  local kept = {}
  for _, node in ipairs(list) do
    local parent, held = node.parent, false
    while parent and not held do
      held = listed[parent] == true
      parent = parent.parent
    end
    if not held then
      kept[#kept + 1] = node
    end
  end
  return kept
end

---The nodes of a node file that no other of them holds.
---@param file string
---@param paths string[]
---@return string[]
local function topmostPaths(file, paths)
  local kept = {}
  for i, node in ipairs(topmost((nodesOf(file, paths)))) do
    kept[i] = node.path
  end
  return kept
end

local function declOf(typeName, name)
  for _, p in ipairs(source.properties(typeName) or {}) do
    if p.name == name then
      return p
    end
  end
end

local function clear(container, key)
  if type(key) == "number" then
    table.remove(container, key)
  else
    container[key] = nil
  end
end

-- What each node file that is made of a file names today, so a change can tell what it breaks.
local function namesBefore(file)
  local p = assert(cache.P)
  local before = {}
  for path, other in pairs(p.files) do
    if other.kind == "node" and other.data then
      local t = resolve.tree(path, source)
      if not t.error and t.files[file] then
        local unused = {}
        for id, keys in pairs(t.unused) do
          unused[id] = {}
          for _, key in ipairs(keys) do
            unused[id][key] = true
          end
        end
        before[path] = { index = t.index, unused = unused }
      end
    end
  end
  return before
end

-- After a change that took nodes away: clears every property that names one of them, and drops every change of an
-- instance that names one, in every node file (DESIGN 13.6). remap may give a name that still finds its node.
local function clearNames(before, touch, remap)
  for path, was in pairs(before) do
    local t = resolve.tree(path, source)
    if not t.error then
      for id, keys in pairs(t.unused) do
        for _, key in ipairs(keys) do
          if not (was.unused[id] and was.unused[id][key]) then
            touch(path)
            local entry = t.instances[id]
            local change = entry.instance.changes[key]
            entry.instance.changes[key] = nil
            local to = remap and remap(key)
            if to and to ~= key then
              entry.instance.changes[to] = change
            end
            if next(entry.instance.changes) == nil then
              entry.instance.changes = nil
            end
          end
        end
      end
      resolve.values(t, source, function(values, name, decl)
        eachReference(values, name, decl, function(container, key, value)
          if was.index[value] and not t.index[value] then
            touch(path)
            local to = remap and remap(value)
            if to and to ~= value then
              container[key] = to
            else
              clear(container, key)
            end
          end
        end)
      end)
    end
  end
end

-- Calls fn for the entry of a node, and for those of all the nodes under it that its file writes, the ones that an instance's changes add among
-- them.
local function eachNode(entry, fn)
  fn(entry)
  for _, child in ipairs(type(entry.children) == "table" and entry.children or {}) do
    eachNode(child, fn)
  end
  for _, change in pairs(type(entry.instance) == "table" and entry.instance.changes or {}) do
    for _, child in ipairs(type(change.children) == "table" and change.children or {}) do
      eachNode(child, fn)
    end
  end
end

-- Takes out of a node, and of all under it, the values that its new file cannot hold, as they name a node that the file does not have, and gives
-- them as the changes of an instance of that file, by the key of each node there (DESIGN 9). held gives a value as the new file writes it, or nil for
-- one that stays outside; its key is the path of the value's node.
---@param entry table
---@param held fun(key: string, typeName: string, name: string, value: any): any
---@return table<string, table>
local function leaveOutside(entry, held)
  local changes = {}
  -- under is the node that a change of an instance is laid over
  local function values(e, key, under)
    for typeName, written in pairs(type(e.components) == "table" and resolve.flatten(e.components, source.space) or {}) do
      for name, value in pairs(written) do
        written[name] = held(key, typeName, name, value)
        if written[name] == nil then
          changes[key] = changes[key] or {}
          resolve.component(changes[key], typeName, true)[name] = value
        end
      end
      -- a change that sets nothing of a base's component any more leaves no table of it, as in setValue
      if next(written) == nil and under and under.components[typeName] then
        resolve.dropComponent(e, typeName)
      end
    end
  end
  eachNode(entry, function(e)
    local instance = type(e.instance) == "table" and e.instance
    if not instance then
      values(e, e.id)
      return
    end
    local base = tree(instance.base)
    for key, change in pairs(instance.changes or {}) do
      values(change, base.first and key == base.first.path and e.id or e.id .. "/" .. key, base.index[key])
      if next(change) == nil then
        instance.changes[key] = nil
      end
    end
    if instance.changes and next(instance.changes) == nil then
      instance.changes = nil
    end
  end)
  return changes
end

-- How a name of a node reads after nodes moved to another file, which the instance that holds them there names; nil for one that names none of them.
---@param moved table<string, string> what each id is now, by the ids that the nodes had: the instance's, a slash and the rest, or the instance's alone
---@return fun(name: string): string?
local function renamer(moved)
  return function(name)
    local before, id, after = "", name:match("^([^/]*)(.*)$")
    while id ~= "" do
      if moved[id] then
        return before .. moved[id] .. after
      end
      before = before .. id .. after:sub(1, 1)
      id, after = after:sub(2):match("^([^/]*)(.*)$")
    end
  end
end

-- Keeps the chosen nodes that a change left in the file, by the path that remap gives one that has another now. The change's record holds the choice
-- before it, so undo chooses the others again (DESIGN 13.6).
---@param remap? fun(path: string): string?
local function keepChosen(remap)
  local p = assert(cache.P)
  local index = p.chosen.file and tree(p.chosen.file).index or {}
  local paths = {}
  for _, path in ipairs(p.chosen.paths) do
    local now = index[path] and path or remap and remap(path)
    paths[#paths + 1] = now and index[now] and now or nil
  end
  if not format.same(paths, p.chosen.paths) then
    p.chosen = { file = p.chosen.file, paths = paths }
    if p.joinable then
      p.joinable.chosen.after = p.chosen
    end
    ecs.event.emit("onlr.chosen", p.chosen)
  end
end

-- The list that holds a node's entry in its file, and its place there.
local function locate(data, entry)
  local function search(e)
    local lists = {}
    if type(e.children) == "table" then
      lists[#lists + 1] = e.children
    end
    if type(e.instance) == "table" then
      for _, change in pairs(e.instance.changes or {}) do
        if type(change.children) == "table" then
          lists[#lists + 1] = change.children
        end
      end
    end
    for _, list in ipairs(lists) do
      for i, child in ipairs(list) do
        if child == entry then
          return list, i
        end
        local found, at = search(child)
        if found then
          return found, at
        end
      end
    end
  end
  return search(data)
end

-- The entry, in the shown file, of a node that the file holds itself: a plain node, or an instance.
local function entryOf(node)
  if node.own then
    return node.raw
  elseif node.holder and node.path == node.holder.id then
    return node.holder
  end
end

-- Takes the entry of a node that the file holds itself out of its parent's children, inside an edit. The last one takes the list with it,
-- and the change of an instance that held nothing else.
local function takeOut(node)
  local holder, entry = target(node.parent, false), entryOf(node)
  for i, child in ipairs(holder.children) do
    if child == entry then
      table.remove(holder.children, i)
      break
    end
  end
  if not holder.children[1] then
    holder.children = nil
    prune(node.parent)
  end
end

-- The fields that a node's place, turn, scale and z are, which nothing in a tree but the node's own fields hold, so an edit of
-- them changes the file's tree in place, and the tree is not made again (DESIGN 13.1). A name or active shows in the lists, which
-- keep their rows while the tree is the same, so a change of them makes the tree again; so does the first change of a field in an
-- instance, and putting it back, as the node hierarchy marks the nodes that an instance changes (DESIGN 13.5).
local IN_PLACE = { posX = true, posY = true, rot = true, sclX = true, sclY = true, z = true }

-- Sets a node's field, or its default when value is it, inside an edit; returns whether the tree is changed in step.
local function setNodeField(node, field, value)
  local t = target(node, true)
  local default = format.DEFAULTS[field]
  if not node.own then
    default = node.base[field]
  end
  if value == nil or format.same(value, default) then
    t[field] = nil
  else
    -- a copy, as a list, such as the tags, given to many nodes is each node's own
    t[field] = format.copy(value)
  end
  if not IN_PLACE[field] then
    return false
  end
  -- as resolve lays the layers: an own node's field is its base, and an instance's node takes its change over its base
  if value == nil then
    value = default
  end
  node[field] = value
  if node.own then
    node.base[field] = value
    return true
  end
  local was = node.changed[field]
  node.changed[field] = t[field] ~= nil or nil
  return node.changed[field] == was
end

-- The key that merges quick changes of the same field or property of the same nodes into one record (DESIGN 13.6).
local function mergeKey(file, paths, ...)
  local sorted = format.copy(paths)
  table.sort(sorted)
  return table.concat({ file, table.concat(sorted, ","), ... }, "|")
end

local function setField(file, paths, field, value)
  return edit("Change " .. field, function(touch, keep)
    touch(file)
    local inPlace = true
    for _, node in ipairs(changeable(file, paths)) do
      inPlace = setNodeField(node, field, value) and inPlace
      prune(node)
    end
    if inPlace then
      keep(file)
    end
  end, mergeKey(file, paths, field))
end

-- A property's default, by its declaration; every component starts enabled.
local function defaultOf(decl, name)
  if name == "enabled" then
    return true
  end
  return decl and decl.default
end

-- Sets a value of a node's component, inside an edit: nil gives it its default, or the base's value in an instance, and an empty text is none
-- for what names a file, a node or a component. What is written is what differs from that default or that value, so of a group only the
-- fields that do (DESIGN 4.2, 9).
local function setValue(node, typeName, name, value)
  local c = node.components[typeName]
  if c then
    local decl = declOf(typeName, name)
    local default = defaultOf(decl, name)
    local change = not node.own and c.base ~= nil
    if change and c.base[name] ~= nil then
      default = c.base[name]
    end
    local entry = target(node, true)
    local values = resolve.component(entry, typeName, true)
    if value == nil then
      values[name] = nil
    else
      values[name] = resolve.beyond(decl, default, value)
    end
    -- A change that sets nothing of a base's component any more leaves no table of it.
    if change and next(values) == nil then
      resolve.dropComponent(entry, typeName)
    end
    prune(node)
  end
end

-- Sets fields and components' values of many nodes as one change, such as the places and sizes of the nodes that the Shape tool sizes as
-- one (DESIGN 13.3): changes holds for each node's path its fields, and its values by their components' types.
local function setNodes(file, changes, label, merge)
  local paths = {}
  for path in pairs(changes) do
    paths[#paths + 1] = path
  end
  return edit(label or "Change", function(touch, keep)
    touch(file)
    local inPlace = true
    for _, node in ipairs(changeable(file, paths)) do
      local change = changes[node.path]
      for field, value in pairs(change.fields or {}) do
        inPlace = setNodeField(node, field, value) and inPlace
      end
      for typeName, values in pairs(change.values or {}) do
        for name, value in pairs(values) do
          setValue(node, typeName, name, value)
          inPlace = false
        end
      end
      prune(node)
    end
    if inPlace then
      keep(file)
    end
  end, merge)
end

-- Sets fields of many nodes as one change, such as the places of the nodes that a drag moved.
local function setFields(file, changes, label)
  local nodes = {}
  for path, fields in pairs(changes) do
    nodes[path] = { fields = fields }
  end
  return setNodes(file, nodes, label)
end

-- Sets a property of the nodes' components of a type as one change: value is every node's, or a function that gives each node's from its own
-- (DESIGN 13.4).
local function setProperty(file, paths, typeName, name, value)
  return edit("Change " .. name, function(touch)
    touch(file)
    for _, node in ipairs(changeable(file, paths)) do
      local new = value
      if type(value) == "function" then
        local c = node.components[typeName]
        local own = c and c.values[name]
        if own == nil then
          own = defaultOf(declOf(typeName, name), name)
        end
        new = value(own)
      end
      setValue(node, typeName, name, new)
    end
  end, mergeKey(file, paths, typeName, name))
end

-- Sets some values of the nodes' components of a type as one change, such as the points of a list that the Shape tool changes
-- (DESIGN 13.3).
local function setValues(file, paths, typeName, values, label, merge)
  return edit(label or ("Change " .. typeName), function(touch)
    touch(file)
    for _, node in ipairs(changeable(file, paths)) do
      for name, value in pairs(values) do
        setValue(node, typeName, name, value)
      end
    end
  end, merge)
end

-- Gives the nodes' components of a type the values of another, as one change: each value that it has, and the type's default for each
-- that it lacks, which an instance writes where its base has another (DESIGN 13.4).
local function pasteValues(file, paths, typeName, values)
  return edit("Paste " .. typeName, function(touch)
    touch(file)
    for _, node in ipairs(changeable(file, paths)) do
      local c = node.components[typeName]
      if c then
        local names = {}
        for name in pairs(values) do
          names[name] = true
        end
        for name in pairs(c.values) do
          names[name] = true
        end
        for name in pairs(names) do
          local value = values[name]
          if value == nil then
            local decl = declOf(typeName, name)
            value = defaultOf(decl, name)
            if resolve.isNone(decl, value) then
              value = ""
            end
          end
          setValue(node, typeName, name, value)
        end
      end
    end
  end)
end

-- Whether a need holds for a node's component, by its option when (DESIGN 6.6).
local function needApplies(node, typeName, info, need)
  local comp = node and node.components and node.components[typeName]
  local raw = type(comp) == "table" and (type(comp.values) == "table" and type(comp.changed) == "table" and comp.values or comp) or nil
  local values = need.when and resolve.withDefaults(raw, info)
  return resolve.matchesWhen(need.when, function(name)
    return values[name]
  end)
end

-- Whether any ancestor strictly above node (in the file, top node, or running tree) holds any of types.
local function hasStrictAncestor(node, types, file, runningTree)
  if runningTree and node and node.n then
    local byN = {}
    for _, item in ipairs(runningTree) do
      byN[item.n] = item
    end
    local cur = byN[node.n]
    local parent = cur and byN[cur.parent]
    while parent do
      for _, compName in ipairs(parent.components or {}) do
        for _, one in ipairs(types) do
          if compName == one then
            return true
          end
        end
      end
      parent = byN[parent.parent]
    end
    return false
  end
  local parent = node and node.parent
  while parent do
    for _, one in ipairs(types) do
      if parent.components and parent.components[one] ~= nil then
        return true
      end
    end
    parent = parent.parent
  end
  if file then
    local manifest = getFile("manifest.lua")
    local top = manifest and manifest.data and manifest.data.topNode
    if type(top) == "string" and top ~= file and getFile(top) then
      local first = tree(top).first
      if first and first.components then
        for _, one in ipairs(types) do
          if first.components[one] ~= nil then
            return true
          end
        end
      end
    end
  end
  return false
end

-- The node's components whose types need a type on this node (or above it when no ancestor provides it), in the order of their names (DESIGN 6.6).
local function neededBy(node, typeName, file, runningTree)
  local list, seen = {}, {}
  for name in pairs(node and node.components or {}) do
    local info = cache.P and cache.P.types[name]
    for _, need in ipairs(info and info.needs or {}) do
      local where = need.where or "node"
      if (where == "node" or where == "above") and name ~= typeName and not seen[name] and needApplies(node, name, info, need) then
        local types = need.types or (type(need) == "table" and need or { need })
        -- a need of one of many names it only while the node has no other of them (DESIGN 6.6)
        local named, others = false, false
        for _, one in ipairs(types) do
          if one == typeName then
            named = true
          elseif node.components[one] then
            others = true
          end
        end
        if named and not others then
          if where == "node" or not hasStrictAncestor(node, types, file, runningTree) then
            seen[name] = true
            list[#list + 1] = name
          end
        end
      end
    end
  end
  table.sort(list)
  return list
end

-- Returns sorted component type names on node (other than typeName) that conflict symmetrically with typeName.
local function conflictsOf(node, typeName)
  if not (cache.P and node) then
    return {}
  end
  local info = cache.P.types[typeName]
  local listed = {}
  for _, clash in ipairs(info and info.conflicts or {}) do
    listed[clash] = true
  end
  local out = {}
  for other in pairs(node.components or {}) do
    if other ~= typeName then
      local clash = listed[other] == true
      if not clash then
        local otherInfo = cache.P.types[other]
        for _, name in ipairs(otherInfo and otherInfo.conflicts or {}) do
          if name == typeName then
            clash = true
            break
          end
        end
      end
      if clash then
        out[#out + 1] = other
      end
    end
  end
  table.sort(out)
  return out
end

-- Adds components, and those that they need on their node, to nodes, inside an edit (DESIGN 6.6).
---@param nodes onlr.editor.Node[]
---@param typeNames string[]
---@return string[] added the types that came in, those that were needed too
local function addTypes(nodes, typeNames)
  local added, listed = {}, {}
  local function add(node, name, seen)
    if seen[name] then
      return
    end
    seen[name] = true
    local info = cache.P and cache.P.types[name]
    for _, need in ipairs(info and info.needs or {}) do
      -- only node-level needs are added automatically; above and tree needs show an Inspector notice (DESIGN 6.6)
      if (need.where or "node") == "node" and needApplies(node, name, info, need) then
        local names, has = need.types or (type(need) == "table" and need or { need }), false
        for _, one in ipairs(names) do
          has = has or node.components[one] ~= nil
        end
        if not has or #names == 1 then
          add(node, names[1], seen)
        end
      end
    end
    if not node.components[name] then
      resolve.component(target(node, true), name, true)
      if not listed[name] then
        listed[name] = true
        added[#added + 1] = name
      end
    end
  end
  for _, node in ipairs(nodes) do
    for _, typeName in ipairs(typeNames) do
      add(node, typeName, {})
    end
  end
  return added
end

-- Says in the console what the editor added on its own, for the components that were asked for (DESIGN 6.6, 13.6).
---@param typeNames string[] what was asked for
---@param added string[] what came in
local function sayNeeded(typeNames, added)
  local asked, needed = {}, {}
  for _, name in ipairs(typeNames) do
    asked[name] = true
  end
  for _, name in ipairs(added) do
    needed[#needed + 1] = not asked[name] and name or nil
  end
  if #needed > 0 then
    cache.say(("Added %s with %s, which %s %s."):format(table.concat(needed, ", "), #typeNames == 1 and typeNames[1] or "them",
      #typeNames == 1 and "needs" or "need", #needed > 1 and "them" or "it"))
  end
end

-- What the history names a change that adds components.
local function addLabel(typeNames)
  return #typeNames == 1 and "Add " .. typeNames[1] or ("Add %d components"):format(#typeNames)
end

-- Adds one or more components (and their node-level needs) to nodes as one atomic history record (DESIGN 6.6, 13.4).
---@param typeNames string[]
---@param before (fun(make: onlr.editor.Make): boolean)?
---@param values table<string, any>? what the first one's properties have in place of their defaults
---@return boolean changed
---@return string[] added
local function addComponents(file, paths, typeNames, before, values)
  if #typeNames == 0 then
    return false, {}
  end
  local added = {}
  local changed = edit(addLabel(typeNames), function(touch, _, make)
    touch(file)
    if before and not before(make) then
      return
    end
    local nodes = changeable(file, paths)
    added = addTypes(nodes, typeNames)
    for name, value in pairs(values or {}) do
      local decl = declOf(typeNames[1], name)
      for _, node in ipairs(nodes) do
        resolve.component(target(node, true), typeNames[1], true)[name] = resolve.beyond(decl, defaultOf(decl, name), value)
      end
    end
  end)
  if changed then
    sayNeeded(typeNames, added)
  end
  return changed, added
end

-- Adds a component to nodes, and those that its type needs and the nodes lack, each with its defaults, as the engine does at
-- node:addComponent (DESIGN 6.6), so far as the preview answered the types' needs.
---@param before (fun(make: onlr.editor.Make): boolean)? makes the type's own file first, in the same change, and tells whether it did
---@param values table<string, any>? what its properties have in place of their defaults
---@return boolean changed
---@return string[] added
local function addComponent(file, paths, typeName, before, values)
  return addComponents(file, paths, { typeName }, before, values)
end

-- Takes a component out of a node, inside an edit, and clears the properties of the file that name it (DESIGN 13.6).
local function dropComponent(file, node, typeName)
  local t = target(node, true)
  resolve.dropComponent(t, typeName)
  if type(t.componentOrder) == "table" then
    local kept = {}
    for _, name in ipairs(t.componentOrder) do
      if name ~= typeName then
        kept[#kept + 1] = name
      end
    end
    t.componentOrder = #kept > 0 and kept or nil
  end
  prune(node)
  resolve.values(tree(file), source, function(values, name, decl)
    eachReference(values, name, decl or {}, function(container, key, value, d)
      if d and d.kind == "component" and d.type == typeName and value == node.path then
        clear(container, key)
      end
    end)
  end)
end

---@return boolean changed
---@return string? message why a component stays
local function removeComponent(file, paths, typeName)
  local message
  local changed = edit("Remove " .. typeName, function(touch)
    touch(file)
    for _, node in ipairs(changeable(file, paths)) do
      local c = node.components[typeName]
      local needing = neededBy(node, typeName, file)
      if c and #needing > 0 then
        -- a component that another of the node's needs stays (DESIGN 6.6)
        message = ("%s stays: %s %s it."):format(typeName, table.concat(needing, ", "), #needing > 1 and "need" or "needs")
      elseif c and c.base and not node.own then
        message = "A component of the base cannot be removed in the instance. It can be turned off."
      elseif c then
        dropComponent(file, node, typeName)
      end
    end
  end)
  return changed, message
end

-- The order of a node's components with one of them moved to before or after another; nil when the node lacks one of the two, and when the
-- game would not run them so, with why: a component runs after those that it needs (DESIGN 5).
---@return string[]? order
---@return string? refusal
local function moved(node, typeName, where, other)
  if typeName == other or not (node.components[typeName] and node.components[other]) then
    return nil
  end
  local order = {}
  for _, name in ipairs(cache.ordered(node.components, node.componentOrder)) do
    if name == other then
      order[#order + 1] = where == "after" and other or typeName
      order[#order + 1] = where == "after" and typeName or other
    elseif name ~= typeName then
      order[#order + 1] = name
    end
  end
  for i, name in ipairs(cache.ordered(node.components, order)) do
    if name ~= order[i] then
      return nil, ("%s needs %s, which runs first"):format(order[i], name)
    end
  end
  return order
end

-- Why a component of the nodes cannot move to before or after another of them, or nil when it can.
---@return string?
local function moveRefusal(file, paths, typeName, where, other)
  for _, node in ipairs(changeable(file, paths)) do
    local _, refusal = moved(node, typeName, where, other)
    if refusal then
      return refusal
    end
  end
end

-- Moves a component of the nodes to before or after another of them in their order, as one change (DESIGN 13.4). Each node writes its
-- whole order, or none when it is the order that it would have without one: by the names, or its base's.
local function moveComponent(file, paths, typeName, where, other)
  return edit("Move " .. typeName, function(touch)
    touch(file)
    for _, node in ipairs(changeable(file, paths)) do
      local order = moved(node, typeName, where, other)
      if order then
        local default = cache.ordered(node.components, not node.own and node.base.componentOrder or nil)
        local t = target(node, true)
        t.componentOrder = table.concat(order, ",") ~= table.concat(default, ",") and order or nil
        prune(node)
      end
    end
  end)
end

-- Gives a component's values to another type, or one value to another property, such as after a script was renamed
-- outside the editor (DESIGN 13.4).
local function giveValues(file, paths, typeName, toType, name, toName)
  return edit("Give values", function(touch)
    touch(file)
    for _, node in ipairs(changeable(file, paths)) do
      local entry = target(node, false)
      local values = entry and resolve.component(entry, typeName)
      if values and name then
        if values[name] ~= nil then
          resolve.component(entry, toType, true)[toName] = values[name]
          values[name] = nil
        end
      elseif values then
        local into = resolve.component(entry, toType, true)
        for key, value in pairs(values) do
          if into[key] == nil then
            into[key] = value
          end
        end
        resolve.dropComponent(entry, typeName)
      end
    end
  end)
end

-- Drops a change of an instance that names no node (DESIGN 13.6).
local function dropChange(file, instanceId, key)
  return edit("Clear a change", function(touch)
    touch(file)
    local t = resolve.tree(file, source)
    local entry = t.instances[instanceId]
    if entry and entry.instance.changes then
      entry.instance.changes[key] = nil
      if next(entry.instance.changes) == nil then
        entry.instance.changes = nil
      end
    end
  end)
end

local function ids(data)
  local taken = {}
  eachNode(data, function(e)
    if type(e.id) == "string" then
      taken[e.id] = true
    end
  end)
  return taken
end

-- The list of children that a new node of a parent is written to.
local function childrenOf(parent)
  local t = target(parent, true)
  t.children = t.children or {}
  return t.children
end

-- Puts an entry into a parent's own list of children: at a place, which counts that list alone, or at its end.
local function putIn(parent, entry, index)
  local to = childrenOf(parent)
  table.insert(to, index and math.max(1, math.min(index, #to + 1)) or #to + 1, entry)
end

---Whether a node takes what is put on it (DESIGN 6.5): true for one with a component that arranges the nodes under it, such as suit.layout,
---false for one that is whole by itself, such as a button, and nil for any other, so far as the preview answered of its types.
---@param node onlr.editor.Node
---@return boolean? holds
---@return string? way "row" or "column", for a type that says which
local function holds(node)
  local says
  for name, component in pairs(node.components) do
    local info = cache.P and cache.P.types[name]
    if info and info.holds and component.values.enabled ~= false then
      return true, type(info.holds) == "string" and resolve.withDefaults(component.values, info)[info.holds] or nil
    elseif info and info.holds == false then
      says = false
    end
  end
  return says
end

-- Whether a child is written in its parent's own list of children: one of the file's own, or an instance's first node. The children of a
-- base come first, and stay where they are.
---@param child onlr.editor.Node
---@return boolean
local function written(child)
  return child.own or (child.holder ~= nil and child.path == child.holder.id)
end

---The place beside a node among those that its parent's own list writes, as moveNodes and addNode take it.
---@param node onlr.editor.Node
---@param after boolean? after it, in place of before it
---@param moving table<string, true>? the paths of nodes that move there, which leave their places first
---@return integer
local function placeBeside(node, after, moving)
  local index = 1
  for _, child in ipairs(node.parent.children) do
    if child == node then
      return after and written(child) and index + 1 or index
    elseif written(child) and not (moving and moving[child.path]) then
      index = index + 1
    end
  end
  return index
end

local ANCHOR = "onlr.anchor"

---Takes the onlr.anchor out of an entry that goes under a node that arranges what is under it, which would pass an anchored node over (DESIGN
---10, 11.13): what is put into a row lines up in it. One that an instance has of its base is turned off.
---@param parent onlr.editor.Node
---@param entry table
---@return boolean? changed
local function unanchor(parent, entry)
  if not holds(parent) then
    return nil
  end
  local own = entry
  if type(entry.instance) == "table" then
    local base = type(entry.instance.base) == "string" and getFile(entry.instance.base)
    local first = base and base.data and base.data.id
    local there = first and tree(entry.instance.base).first
    if not first or not there then
      return nil
    end
    local changes = entry.instance.changes or {}
    own = changes[first] or {}
    local values, of = resolve.component(own, ANCHOR), there.components[ANCHOR]
    if of then
      local on = of.values.enabled
      if values and values.enabled ~= nil then
        on = values.enabled
      end
      if on == false then
        return nil
      end
      resolve.component(own, ANCHOR, true).enabled = false
      changes[first], entry.instance.changes = own, changes
      return true
    end
  end
  if not resolve.component(own, ANCHOR) then
    return nil
  end
  resolve.dropComponent(own, ANCHOR)
  return true
end

-- Says in the console that nodes lost their anchors as they went under one that arranges them, as the editor says what it does by itself
-- (DESIGN 13.6).
---@param parent onlr.editor.Node
---@param names string[] the nodes'
local function sayUnanchored(parent, names)
  if names[1] then
    cache.say(#names == 1 and ("%s arranges %s now, so its onlr.anchor is off."):format(parent.name, names[1])
      or ("%s arranges %d nodes now, so their onlr.anchor is off."):format(parent.name, #names))
  end
end

-- Gives a new entry and those under it ids of their own, and a name.
---@param entry table
---@param taken table<string, true> the ids of the file, which the new ones join
local function complete(entry, taken)
  entry.id = format.newId(taken)
  taken[entry.id] = true
  entry.name = entry.name or (not entry.instance and "Node" or nil)
  for _, child in ipairs(entry.children or {}) do
    complete(child, taken)
  end
end

---@param index integer? its place among the nodes that the parent's own list writes; nil for the end
---@return string? id the new node's id
---@return string? message why there is none
local function addNode(file, parentPath, entry, index)
  local id
  local parent = parentAt(file, parentPath)
  local message = closed(parent)
  if message then
    return nil, message
  end
  edit("Add a node", function(touch)
    local data = touch(file)
    entry = format.copy(entry or {})
    complete(entry, ids(data))
    id = entry.id
    putIn(parent, entry, index)
  end)
  return id
end

-- The entry of an instance of a node file, which stands at a place of the node that it goes under, where its base has it or not.
---@param file string the node file that it goes into
---@param base string
---@param x number?
---@param y number?
---@return table? entry
---@return string? message why it cannot go there
---@return string name the base's first node's
local function instanceEntry(file, base, x, y)
  local made = resolve.tree(base, source)
  if made.error then
    return nil, made.error, base
  elseif made.files[file] then
    return nil, "A node file cannot hold itself.", base
  end
  local change = {}
  change.posX = x and x ~= made.first.posX and x or nil
  change.posY = y and y ~= made.first.posY and y or nil
  local changes = next(change) and { [getFile(base).data.id] = change } or nil
  return { instance = { base = base, changes = changes } }, nil, made.first.name
end

---@param index integer? as addNode's
---@return string? id the instance's id
---@return string? message
local function addInstance(file, parentPath, base, x, y, index)
  local entry, problem, name = instanceEntry(file, base, x, y)
  if not entry then
    return nil, problem
  end
  local parent = parentAt(file, parentPath)
  local unanchored = unanchor(parent, entry)
  local id, message = addNode(file, parentPath, entry, index)
  if id and unanchored then
    sayUnanchored(parent, { name })
  end
  return id, message
end

---Where a drop of files puts what they make (DESIGN 13.3, 13.4).
---@class onlr.editor.FilesTo
---@field node string? the path of the node that takes the scripts as its components; nil for none
---@field parent string the path of the node that the node files and the images go under
---@field index integer? the place of the first of them, as addNode's
---@field x number? where they stand in that node; 0 if missing
---@field y number?

---Puts what dropped files make into a node file as one change (DESIGN 13.3, 13.4): components of a node, and nodes.
---@param file string
---@param to onlr.editor.FilesTo
---@param typeNames string[] the components
---@param entries { entry: table, name: string }[] the nodes, and what the console calls each
---@return string[] ids the new nodes'
---@return string? message why some are not added
local function addDropped(file, to, typeNames, entries)
  local made, added, unanchored = {}, {}, {}
  local parent = parentAt(file, to.parent)
  local node = to.node and parentAt(file, to.node)
  local message = #entries > 0 and closed(parent) or #typeNames > 0 and node and closed(node) or nil
  if #entries > 0 and closed(parent) then
    entries = {}
  end
  if #entries == 0 and (#typeNames == 0 or not node) then
    return made, message
  end
  local label = #entries == 0 and addLabel(typeNames) or #typeNames > 0 and "Drop files"
    or #entries == 1 and "Add a node" or ("Add %d nodes"):format(#entries)
  edit(label, function(touch)
    local taken = ids(touch(file))
    added = node and addTypes(changeable(file, { to.node }), typeNames) or added
    for i, each in ipairs(entries) do
      if unanchor(parent, each.entry) then
        unanchored[#unanchored + 1] = each.name
      end
      complete(each.entry, taken)
      putIn(parent, each.entry, to.index and to.index + i - 1)
      made[i] = each.entry.id
    end
  end)
  sayNeeded(typeNames, added)
  sayUnanchored(parent, unanchored)
  return made, message
end

---@return boolean changed
---@return string? message why a node stays
local function deleteNodes(file, paths)
  local message
  local changed = edit("Delete", function(touch)
    touch(file)
    local before = namesBefore(file)
    local list, t = nodesOf(file, paths)
    for _, node in ipairs(list) do
      if node == t.first then
        message = "A node file's first node cannot be deleted."
      elseif not entryOf(node) then
        message = "A node of the base cannot be deleted in the instance. It can be turned off."
      else
        takeOut(node)
      end
    end
    dropTrees({ file })
    clearNames(before, touch)
  end)
  if changed then
    keepChosen()
  end
  return changed, message
end

---Takes changes out of an instance, as one change of the history, so that the base's show again (DESIGN 13.5): values, components that the instance adds,
---also ones that another component needs, as the base is without them, and nodes that it adds, whose names are cleared as Delete does.
---@param file string
---@param changes onlr.editor.Change[]
---@param label string what they are together, such as "Position" or "3 changes"
---@return boolean changed
local function revert(file, changes, label)
  local changed = edit("Revert " .. label, function(touch, keep)
    touch(file)
    local _, t = nodesOf(file, {})
    local before, inPlace = nil, true
    for _, change in ipairs(changes) do
      before = before or change.added and namesBefore(file) or nil
    end
    for _, change in ipairs(changes) do
      local node, added = t.index[change.path], t.index[change.added]
      local component = node and change.type and node.components[change.type]
      if added and entryOf(added) then
        takeOut(added)
        inPlace = false
      elseif node and not node.own and not node.broken then
        for _, field in ipairs(change.fields or {}) do
          inPlace = setNodeField(node, field, nil) and inPlace
        end
        if component and not component.base and not change.names then
          dropComponent(file, node, change.type)
          inPlace = false
        elseif component and component.base then
          for _, name in ipairs(change.names or {}) do
            setValue(node, change.type, name, nil)
          end
          inPlace = false
        end
        prune(node)
      end
    end
    if before then
      dropTrees({ file })
      clearNames(before, touch)
    elseif inPlace then
      keep(file)
    end
  end)
  if changed then
    keepChosen()
  end
  return changed
end

-- Copies of entries with new ids. A value of a copy that names another node of the copies names that node's copy (DESIGN 13.4).
local function clones(entries, taken)
  local map = {}
  local function rename(value)
    if type(value) == "string" then
      local head, rest = value:match("^([^/]+)(.*)$")
      if head and map[head] then
        return map[head] .. rest
      end
    elseif type(value) == "table" then
      for key, item in pairs(value) do
        value[key] = rename(item)
      end
    end
    return value
  end
  local function values(e)
    if type(e.components) == "table" then
      rename(e.components)
    end
    for _, child in ipairs(type(e.children) == "table" and e.children or {}) do
      values(child)
    end
    if type(e.instance) == "table" then
      for _, change in pairs(e.instance.changes or {}) do
        values(change)
      end
    end
  end
  local copies = {}
  for i, entry in ipairs(entries) do
    copies[i] = format.copy(entry)
    eachNode(copies[i], function(e)
      if type(e.id) == "string" then
        local id = format.newId(taken)
        taken[id] = true
        map[e.id] = id
        e.id = id
      end
    end)
  end
  for _, copy in ipairs(copies) do
    values(copy)
  end
  return copies
end

---@return string[] ids the copies' ids
local function duplicate(file, paths)
  local made = {}
  edit("Duplicate", function(touch)
    local data = touch(file)
    local taken = ids(data)
    for _, node in ipairs(topmost((nodesOf(file, paths)))) do
      local entry = entryOf(node)
      local children, at = locate(data, entry or {})
      if entry and children then
        local copy = clones({ entry }, taken)[1]
        table.insert(children, at + 1, copy)
        made[#made + 1] = copy.id
      end
    end
  end)
  return made
end

local clipboard = {} ---@type table[] the copied nodes' entries

local function copyNodes(file, paths)
  clipboard = {}
  for _, node in ipairs(topmost((nodesOf(file, paths)))) do
    local entry = entryOf(node)
    if entry then
      clipboard[#clipboard + 1] = format.copy(entry)
    end
  end
  return #clipboard
end

---Puts copies of nodes into a node file as its own nodes, with ids of their own, as one change: those that were copied, or a package's part
---(DESIGN 13.16).
---@param parentPath string?
---@param entries table[]
---@param label string the change's name in the history
---@param index integer? the first one's place, as addNode's
---@return string[] ids the copies' ids
---@return string? message why there are none
local function addCopies(file, parentPath, entries, label, index)
  local made = {}
  -- a file that does not load has no node to put them under (DESIGN 4.2)
  if #entries == 0 or not tree(file).first then
    return made
  end
  local parent = parentAt(file, parentPath)
  local message = closed(parent)
  if message then
    return made, message
  end
  local unanchored = {}
  edit(label, function(touch)
    local data = touch(file)
    for i, copy in ipairs(clones(entries, ids(data))) do
      copy.format = nil
      if unanchor(parent, copy) then
        unanchored[#unanchored + 1] = copy.name or "the instance"
      end
      putIn(parent, copy, index and index + i - 1)
      made[#made + 1] = copy.id
    end
  end)
  sayUnanchored(parent, unanchored)
  return made
end

---@return string[] ids the pasted nodes' ids
---@return string? message why there are none
local function paste(file, parentPath)
  return addCopies(file, parentPath, clipboard, "Paste")
end

---@return boolean changed
---@return string? message
local function moveNodes(file, paths, parentPath, index)
  local message
  local into, unanchored ---@type onlr.editor.Node?, string[]
  local changed = edit("Move in the tree", function(touch)
    touch(file)
    local list, t = nodesOf(file, paths)
    local parent = t.index[parentPath] or t.first
    into, unanchored = parent, {}
    for _, node in ipairs(topmost(list)) do
      local entry = entryOf(node)
      local inside = parent
      while inside and inside ~= node do
        inside = inside.parent
      end
      if not entry or node == t.first then
        message = "A node of the base cannot be moved in the instance."
      elseif inside then
        message = "A node cannot be moved under itself."
      elseif parent.broken then
        message = closed(parent)
      else
        -- one that moves within its row keeps the anchor that the user gave it there
        if node.parent ~= parent and unanchor(parent, entry) then
          unanchored[#unanchored + 1] = node.name
        end
        takeOut(node)
        putIn(parent, entry, index)
        index = index and index + 1
      end
    end
  end)
  if changed and into then
    sayUnanchored(into, unanchored)
  end
  return changed, message
end

---Writes nodes, each with all under it, to new node files, and puts an instance of each in its place, as one change (DESIGN 13.5):
---paths[i] goes to newFiles[i]. A node inside another of them goes with that one.
---@param paths string[]
---@param newFiles string[]
---@return boolean changed
---@return string? message
local function saveAsNodeFile(file, paths, newFiles)
  for i, path in ipairs(paths) do
    local newFile = newFiles[i]
    if type(newFile) ~= "string" or not isNodeFile(newFile) then
      return false, "A node file is a Lua file in nodes/, the project's or a package's."
    elseif fs.info(absolute(newFile)) then
      return false, newFile .. " is there already."
    end
    for j = 1, i - 1 do
      if newFiles[j] == newFile then
        return false, newFile .. " is given twice."
      end
    end
    ecs.check(type(path) == "string", "A node's path is a string.")
  end
  local message
  local remaps = {} ---@type (fun(name: string): string?)[] where each saved node's names went
  local changed = edit("Save as node file", function(touch, _, make)
    local data = touch(file)
    -- A node, with all under it, goes to newFile, and an instance takes its place.
    local function save(path, newFile)
      local before = namesBefore(file)
      local t = tree(file)
      local node = t.index[path]
      if not node.own or node == t.first then
        message = "Only a node of this file's own, other than its first, is saved as a node file."
        return
      end
      local entry = assert(node.raw)
      local children, at = locate(data, entry)
      -- What the nodes that move, the node and all under it, are now, through the instance.
      local instanceId = format.newId(ids(data))
      local moved = {}
      eachNode(entry, function(e)
        moved[e.id] = e == entry and instanceId or instanceId .. "/" .. e.id
      end)
      local made = format.copy(entry)
      made.format = format.FORMAT
      -- A value among them that names a node outside them is set by a change of the instance.
      local changes = leaveOutside(made, function(_, typeName, name, value)
        local leaves, holder = false, { value }
        eachReference(holder, 1, declOf(typeName, name), function(_, _, path)
          leaves = leaves or t.index[path] ~= nil and not moved[path:match("^[^/]+")]
        end)
        if not leaves then
          return value
        end
      end)
      -- the change makes the new file, so its undo takes it away (DESIGN 13.5)
      local ok, why = make(newFile, format.write(made, "node"))
      if not ok then
        message = why
        return
      end
      children[at] = { id = instanceId, instance = { base = newFile, changes = next(changes) and changes or nil } }
      dropTrees({ file, newFile })
      -- What named one of the nodes names it through the instance.
      local remap = renamer(moved)
      remaps[#remaps + 1] = remap
      clearNames(before, touch, remap)
    end
    local goesTo = {}
    for i, path in ipairs(paths) do
      goesTo[path] = newFiles[i]
    end
    for _, path in ipairs(topmostPaths(file, paths)) do
      save(path, goesTo[path])
    end
  end)
  if changed then
    keepChosen(function(path)
      local to
      for _, remap in ipairs(remaps) do
        to = remap(to or path) or to
      end
      return to
    end)
  end
  return changed, message
end

local edits = {
  closed = closed,
  topmost = topmostPaths,
  target = target,
  prune = prune,
  entryOf = entryOf,
  takeOut = takeOut,
  childrenOf = childrenOf,
  eachNode = eachNode,
  renamer = renamer,
  ids = ids,
  leaveOutside = leaveOutside,
  namesBefore = namesBefore,
  clearNames = clearNames,
  keepChosen = keepChosen,
  declOf = declOf,
  setNodeField = setNodeField,
  setValue = setValue,
  mergeKey = mergeKey,
  setField = setField,
  setFields = setFields,
  setNodes = setNodes,
  setProperty = setProperty,
  setValues = setValues,
  revert = revert,
  pasteValues = pasteValues,
  neededBy = neededBy,
  needApplies = needApplies,
  conflictsOf = conflictsOf,
  addComponent = addComponent,
  addComponents = addComponents,
  instanceEntry = instanceEntry,
  addDropped = addDropped,
  removeComponent = removeComponent,
  moveComponent = moveComponent,
  moveRefusal = moveRefusal,
  giveValues = giveValues,
  dropChange = dropChange,
  written = written,
  placeBeside = placeBeside,
  holds = holds,
  unanchor = unanchor,
  addCopies = addCopies,
  addNode = addNode,
  addInstance = addInstance,
  deleteNodes = deleteNodes,
  duplicate = duplicate,
  copyNodes = copyNodes,
  paste = paste,
  moveNodes = moveNodes,
  saveAsNodeFile = saveAsNodeFile,
}
return edits
