-- The changes of the open project's node files (DESIGN 13.1, 13.4, 13.6), each one an edit of projectfiles.lua's history.

local ecs = require("ecs")
local fs = require("fs")
local format = require("format")
local resolve = require("resolve")
local cache = require("projectfiles")
local absolute, isNodeFile = cache.absolute, cache.isNodeFile
local getFile, source, dropTrees, tree = cache.getFile, cache.source, cache.dropTrees, cache.tree
local edit, saveFile = cache.edit, cache.saveFile
local eachReference = resolve.references

-- Changing nodes

-- The table that a node's change is written to: an own node's entry, or its change in the instance that holds it.
---@return table change nil when the instance has no such change and none is made
local function target(node, create)
  if node.own then
    return node.raw
  end
  local holder = node.holder
  if not holder or not node.key then
    error(("the node %s cannot be changed: its base does not load"):format(node.path), 0)
  end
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
    for _, node in ipairs((nodesOf(file, paths))) do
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

-- Sets a value of a node's component, inside an edit: nil puts back its default, or the base's value in an instance, and an empty text is none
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
local function setNodes(file, changes, label)
  local paths = {}
  for path in pairs(changes) do
    paths[#paths + 1] = path
  end
  return edit(label or "Change", function(touch, keep)
    touch(file)
    local inPlace = true
    for _, node in ipairs((nodesOf(file, paths))) do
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
  end)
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
    for _, node in ipairs((nodesOf(file, paths))) do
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
    for _, node in ipairs((nodesOf(file, paths))) do
      for name, value in pairs(values) do
        setValue(node, typeName, name, value)
      end
    end
  end, merge)
end

-- Takes values out of an instance's changes, as one change, so that the base's show again (DESIGN 13.5): what holds fields, the nodes'
-- own, or names, the properties of their components of a type. label names them in the history, such as "Position".
local function putBack(file, paths, what, label)
  return edit("Put back " .. label, function(touch, keep)
    touch(file)
    local inPlace = what.fields ~= nil
    for _, node in ipairs((nodesOf(file, paths))) do
      if not node.own then
        for _, field in ipairs(what.fields or {}) do
          inPlace = setNodeField(node, field, nil) and inPlace
        end
        -- a component that the instance adds has no base's values
        local component = what.type and node.components[what.type]
        for _, name in ipairs(component and component.base and what.names or {}) do
          setValue(node, what.type, name, nil)
        end
        prune(node)
      end
    end
    if inPlace then
      keep(file)
    end
  end)
end

-- Gives the nodes' components of a type the values of another, as one change: each value that it has, and the type's default for each
-- that it lacks, which an instance writes where its base has another (DESIGN 13.4).
local function pasteValues(file, paths, typeName, values)
  return edit("Paste " .. typeName, function(touch)
    touch(file)
    for _, node in ipairs((nodesOf(file, paths))) do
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
  local values = need.when and resolve.withDefaults(comp and comp.values, info)
  return resolve.matchesWhen(need.when, function(name)
    return values[name]
  end)
end

-- Whether any ancestor strictly above node (in the file or top node) holds any of types.
local function hasStrictAncestor(node, types, file)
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
local function neededBy(node, typeName, file)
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
          if where == "node" or not hasStrictAncestor(node, types, file) then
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

-- Adds a component to nodes, and those that its type needs and the nodes lack, each with its defaults, as the engine does at
-- node:addComponent (DESIGN 6.6), so far as the preview answered the types' needs.
---@return boolean changed
---@return string[] added
local function addComponent(file, paths, typeName)
  local extra, listed = {}, {}
  local added, seenAdded = {}, {}
  local changed = edit("Add " .. typeName, function(touch)
    touch(file)
    for _, node in ipairs((nodesOf(file, paths))) do
      local function add(name, seen)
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
              add(names[1], seen)
            end
          end
        end
        if not node.components[name] then
          resolve.component(target(node, true), name, true)
          if not seenAdded[name] then
            seenAdded[name] = true
            added[#added + 1] = name
          end
          if name ~= typeName and not listed[name] then
            listed[name] = true
            extra[#extra + 1] = name
          end
        end
      end
      local seen = {}
      add(typeName, seen)
    end
  end)
  -- what the editor adds on its own, it says in the console (DESIGN 6.6, 13.6)
  if changed and #extra > 0 then
    cache.say(("Added %s with %s, which needs %s."):format(table.concat(extra, ", "), typeName, #extra > 1 and "them" or "it"))
  end
  return changed, added
end

---@return boolean changed
---@return string? message why a component stays
local function removeComponent(file, paths, typeName)
  local message
  local changed = edit("Remove " .. typeName, function(touch)
    touch(file)
    local list, whole = nodesOf(file, paths)
    for _, node in ipairs(list) do
      local c = node.components[typeName]
      local needing = neededBy(node, typeName, file)
      if c and #needing > 0 then
        -- a component that another of the node's needs stays (DESIGN 6.6)
        message = ("%s stays: %s %s it."):format(typeName, table.concat(needing, ", "), #needing > 1 and "need" or "needs")
      elseif c and c.base and not node.own then
        message = "A component of the base cannot be removed in the instance. It can be turned off."
      elseif c then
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
        -- The properties of the file that name the component are cleared (DESIGN 13.6).
        resolve.values(whole, source, function(values, name, decl)
          eachReference(values, name, decl or {}, function(container, key, value, d)
            if d and d.kind == "component" and d.type == typeName and value == node.path then
              clear(container, key)
            end
          end)
        end)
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
  for _, node in ipairs((nodesOf(file, paths))) do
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
    for _, node in ipairs((nodesOf(file, paths))) do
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
    for _, node in ipairs((nodesOf(file, paths))) do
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
  local function entry(e)
    if type(e.id) == "string" then
      taken[e.id] = true
    end
    for _, child in ipairs(type(e.children) == "table" and e.children or {}) do
      entry(child)
    end
    if type(e.instance) == "table" then
      for _, change in pairs(e.instance.changes or {}) do
        for _, child in ipairs(type(change.children) == "table" and change.children or {}) do
          entry(child)
        end
      end
    end
  end
  entry(data)
  return taken
end

-- The list of children that a new node of a parent is written to.
local function childrenOf(parent)
  local t = target(parent, true)
  t.children = t.children or {}
  return t.children
end

---@return string? id the new node's id
local function addNode(file, parentPath, entry)
  local id
  edit("Add a node", function(touch)
    local data = touch(file)
    local list, t = nodesOf(file, { parentPath })
    local parent = list[1] or t.first
    entry = format.copy(entry or {})
    local taken = ids(data)
    local function complete(e) -- the node and its children get ids of their own, and a name
      e.id = format.newId(taken)
      taken[e.id] = true
      e.name = e.name or (not e.instance and "Node" or nil)
      for _, child in ipairs(e.children or {}) do
        complete(child)
      end
    end
    complete(entry)
    id = entry.id
    table.insert(childrenOf(parent), entry)
  end)
  return id
end

---@return string? id the instance's id
---@return string? message
local function addInstance(file, parentPath, base, x, y)
  local made = resolve.tree(base, source)
  if made.error then
    return nil, made.error
  elseif made.files[file] then
    return nil, "A node file cannot hold itself."
  end
  local first = getFile(base).data.id
  local change = {}
  if x and x ~= made.first.posX then
    change.posX = x
  end
  if y and y ~= made.first.posY then
    change.posY = y
  end
  return addNode(file, parentPath, { instance = { base = base, changes = next(change) and { [first] = change } or nil } })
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
  local p = assert(cache.P)
  -- the deleted nodes are not chosen after it, and the record's choice before it keeps them, so undo chooses them again (DESIGN 13.6)
  if changed and p.chosen.file == file then
    p.chosen = { file = file, paths = {} }
    if p.joinable then
      p.joinable.chosen.after = p.chosen
    end
    ecs.event.emit("onlr.chosen", p.chosen)
  end
  return changed, message
end

-- Copies of entries with new ids. A value of a copy that names another node of the copies names that node's copy (DESIGN 13.4).
local function clones(entries, taken)
  local map = {}
  local function renew(e)
    if type(e.id) == "string" then
      local id = format.newId(taken)
      taken[id] = true
      map[e.id] = id
      e.id = id
    end
    for _, child in ipairs(type(e.children) == "table" and e.children or {}) do
      renew(child)
    end
    if type(e.instance) == "table" then
      for _, change in pairs(e.instance.changes or {}) do
        for _, child in ipairs(type(change.children) == "table" and change.children or {}) do
          renew(child)
        end
      end
    end
  end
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
    renew(copies[i])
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

---@return string[] ids the pasted nodes' ids
local function paste(file, parentPath)
  local made = {}
  -- a file that does not load has no node to paste under (DESIGN 4.2)
  if #clipboard == 0 or not tree(file).first then
    return made
  end
  edit("Paste", function(touch)
    local data = touch(file)
    local list, t = nodesOf(file, { parentPath })
    local children = childrenOf(list[1] or t.first)
    for _, copy in ipairs(clones(clipboard, ids(data))) do
      copy.format = nil
      children[#children + 1] = copy
      made[#made + 1] = copy.id
    end
  end)
  return made
end

---@return boolean changed
---@return string? message
local function moveNodes(file, paths, parentPath, index)
  local message
  local changed = edit("Move in the tree", function(touch)
    touch(file)
    local list, t = nodesOf(file, paths)
    local parent = t.index[parentPath] or t.first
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
      else
        takeOut(node)
        local to = childrenOf(parent)
        local place = index and math.max(1, math.min(index, #to + 1)) or (#to + 1)
        table.insert(to, place, entry)
        if index then
          index = place + 1
        end
      end
    end
  end)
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
      return false, "A node file is a Lua file in nodes/."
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
  local changed = edit("Save as node file", function(touch)
    local data = touch(file)
    -- A node, with all under it, goes to newFile, and an instance takes its place.
    local function save(path, newFile)
      local before = namesBefore(file)
      local list, t = nodesOf(file, { path })
      local node = list[1]
      if not node or not node.own or node == t.first then
        message = "Only a node of this file's own, other than its first, is saved as a node file."
        return
      end
      local entry = node.raw
      local children, at = locate(data, entry)
      -- The nodes that move: the node and all under it.
      local moved = {}
      local function mark(n)
        moved[n.path] = n
        for _, child in ipairs(n.children) do
          mark(child)
        end
      end
      mark(node)
      local instanceId = format.newId(ids(data))
      local changes = {}
      -- A value among them that names a node outside them is set by a change of the instance.
      local function outside(e, key)
        if type(e.components) == "table" then
          for typeName, values in pairs(resolve.flatten(e.components, source.space)) do
            for name in pairs(values) do
              local leaves = false
              eachReference(values, name, declOf(typeName, name), function(_, _, value)
                local head = value:match("^[^/]+")
                if t.index[value] and not moved[head] then
                  leaves = true
                end
              end)
              if leaves then
                changes[key] = changes[key] or {}
                resolve.component(changes[key], typeName, true)[name] = values[name]
                values[name] = nil
              end
            end
          end
        end
        for _, child in ipairs(type(e.children) == "table" and e.children or {}) do
          if not child.instance then
            outside(child, child.id)
          end
        end
      end
      outside(entry, entry.id)
      local made = format.copy(entry)
      made.format = format.FORMAT
      local p = assert(cache.P)
      ---@type onlr.editor.File
      local new = { path = newFile, kind = "node", data = made, dirty = true, handwritten = false, saved = "" }
      p.files[newFile] = new
      -- the record holds the new file, with no text before, so its undo deletes it (DESIGN 13.5)
      touch(newFile)
      saveFile(new)
      children[at] = { id = instanceId, instance = { base = newFile, changes = next(changes) and changes or nil } }
      p.nodeFiles = nil
      dropTrees({ file, newFile })
      -- What named one of the nodes names it through the instance.
      clearNames(before, touch, function(name)
        local parts = {}
        for part in name:gmatch("[^/]+") do
          parts[#parts + 1] = part
        end
        for i, part in ipairs(parts) do
          if part == entry.id then
            parts[i] = instanceId
            return table.concat(parts, "/")
          elseif moved[part] then
            table.insert(parts, i, instanceId)
            return table.concat(parts, "/")
          end
        end
      end)
    end
    for i, path in ipairs(paths) do
      local inside = false
      for j, other in ipairs(paths) do
        inside = inside or (j ~= i and path:sub(1, #other + 1) == other .. "/")
      end
      if not inside then
        save(path, newFiles[i])
      end
    end
  end)
  return changed, message
end

local edits = {
  target = target,
  prune = prune,
  declOf = declOf,
  setNodeField = setNodeField,
  setValue = setValue,
  mergeKey = mergeKey,
  setField = setField,
  setFields = setFields,
  setNodes = setNodes,
  setProperty = setProperty,
  setValues = setValues,
  putBack = putBack,
  pasteValues = pasteValues,
  neededBy = neededBy,
  needApplies = needApplies,
  conflictsOf = conflictsOf,
  addComponent = addComponent,
  removeComponent = removeComponent,
  moveComponent = moveComponent,
  moveRefusal = moveRefusal,
  giveValues = giveValues,
  dropChange = dropChange,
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
