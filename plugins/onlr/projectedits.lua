-- The changes of the open project's node files, graphs, tilesets and scripts (DESIGN 13.1, 13.4, 13.6, 13.7), each one an edit of
-- projectfiles.lua's history, and what the node files say of the nodes, such as the nodes that use a graph.

local ecs = require("ecs")
local fs = require("fs")
local format = require("format")
local resolve = require("resolve")
local cache = require("projectfiles")
local absolute, makeFolder, writeFile, isNodeFile = cache.absolute, cache.makeFolder, cache.writeFile, cache.isNodeFile
local graphKind, graphType, walk, eachNodeFile = cache.graphKind, cache.graphType, cache.walk, cache.eachNodeFile
local refresh, getFile, source, dropTrees, tree = cache.refresh, cache.getFile, cache.source, cache.dropTrees, cache.tree
local forgetTypes, scanTypes, emitChanged, dropHistory = cache.forgetTypes, cache.scanTypes, cache.emitChanged, cache.dropHistory
local edit, saveFile, saveAll = cache.edit, cache.saveFile, cache.saveAll

local SCRIPT = [[
-- %s
local onlr = require("onlr")

---@class %s : onlr.Component
local %s = {}

function %s:load()
end

function %s:update(dt)
end

function %s:draw()
end

return %s
]]

local function scriptText(path)
  local name = path:match("^components/(.*)%.lua$") or path:match("([^/]*)%.lua$") or "script"
  name = name:gsub("/init$", ""):gsub("/", ".")
  local short = name:match("[^.]*$")
  local class = short:sub(1, 1):upper() .. short:sub(2)
  return SCRIPT:format(path, name, class, class, class, class, class)
end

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

-- Calls fn for each value of a property that names a node: the value itself, or the items of a list and the fields of a group.
-- Without a declaration, every text is taken for one.
local function eachReference(container, key, decl, fn)
  local value = container[key]
  if decl == nil or decl.kind == "node" or decl.kind == "component" then
    if type(value) == "string" then
      fn(container, key, value, decl)
    end
  elseif decl.kind == "list" and type(value) == "table" then
    for i = #value, 1, -1 do
      eachReference(value, i, decl.item, fn)
    end
  elseif decl.kind == "group" and type(value) == "table" then
    for _, field in ipairs(decl.fields or {}) do
      eachReference(value, field.name, field, fn)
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

-- The fields that a node's place, turn, scale and z are, which nothing in a tree but the node's own fields hold, so an edit of
-- them changes the file's tree in place, and the tree is not made again (DESIGN 13.1). A name or active shows in the lists, which
-- keep their rows while the tree is the same, so a change of them makes the tree again.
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
  else
    node.changed[field] = t[field] ~= nil or nil
  end
  return true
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

-- Sets fields of many nodes as one change, such as the places of the nodes that a drag moved.
local function setFields(file, changes, label)
  local paths = {}
  for path in pairs(changes) do
    paths[#paths + 1] = path
  end
  return edit(label or "Change", function(touch, keep)
    touch(file)
    local inPlace = true
    for _, node in ipairs((nodesOf(file, paths))) do
      for field, value in pairs(changes[node.path]) do
        inPlace = setNodeField(node, field, value) and inPlace
      end
      prune(node)
    end
    if inPlace then
      keep(file)
    end
  end)
end

-- Sets a value of a node's component, or its default with nil, inside an edit.
local function setValue(node, typeName, name, value)
  local c = node.components[typeName]
  if c then
    local decl = declOf(typeName, name)
    local default = decl and decl.default
    if name == "enabled" then
      default = true
    end
    if not node.own and c.base and c.base[name] ~= nil then
      default = c.base[name]
    end
    local entry = target(node, true)
    local values = resolve.component(entry, typeName, true)
    if value == nil or format.same(value, default) then
      values[name] = nil
    else
      values[name] = format.copy(value)
    end
    -- A change that sets nothing of a base's component any more leaves no table of it.
    if not node.own and c.base and next(values) == nil then
      resolve.dropComponent(entry, typeName)
    end
    prune(node)
  end
end

local function setProperty(file, paths, typeName, name, value)
  return edit("Change " .. name, function(touch)
    touch(file)
    for _, node in ipairs((nodesOf(file, paths))) do
      setValue(node, typeName, name, value)
    end
  end, mergeKey(file, paths, typeName, name))
end

-- Sets some values of the nodes' components of a type as one change, such as a rectangle's origin and width that the Shape tool's
-- drag of its left edge changes (DESIGN 13.3).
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

-- Gives the nodes' components of a type the values of another, as one change: each value that it has, and the default
-- for each that it lacks (DESIGN 13.4).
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
          setValue(node, typeName, name, values[name])
        end
      end
    end
  end)
end

-- Evaluates a need's when table against a component's values and type defaults (DESIGN 6.2, 6.6).
local function needApplies(node, typeName, info, need)
  if not need.when then
    return true
  end
  local comp = node and node.components and node.components[typeName]
  local own = comp and comp.values or {}
  local function valueOf(propName)
    if own[propName] ~= nil then
      return own[propName]
    end
    for _, decl in ipairs(info and info.properties or {}) do
      if decl.name == propName then
        return decl.default
      end
    end
  end
  for propName, want in pairs(need.when) do
    local have = valueOf(propName)
    local wt = type(want)
    if wt == "boolean" or wt == "number" or wt == "string" then
      if have ~= want then
        return false
      end
    elseif wt == "table" then
      if want[1] ~= nil then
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
      else
        if want["not"] ~= nil then
          local banned = want["not"]
          if type(banned) == "table" then
            for _, v in ipairs(banned) do
              if have == v then
                return false
              end
            end
          elseif have == banned then
            return false
          end
        end
        if want.set ~= nil and ((have ~= nil and have ~= "") ~= want.set) then
          return false
        end
        if want.min ~= nil and (type(have) ~= "number" or have < want.min) then
          return false
        end
        if want.max ~= nil and (type(have) ~= "number" or have > want.max) then
          return false
        end
      end
    end
  end
  return true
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

-- True when node has physics.collider on itself or on any child before another physics.body.
local function hasPhysicsCollider(node)
  if not node then
    return false
  end
  if node.components and node.components["physics.collider"] ~= nil then
    return true
  end
  for _, child in ipairs(node.children or {}) do
    if not (child.components and child.components["physics.body"] ~= nil) and hasPhysicsCollider(child) then
      return true
    end
  end
  return false
end

-- Adds a component to nodes, and those that its type needs and the nodes lack, each with its defaults, as the engine does at
-- node:addComponent (DESIGN 6.6), so far as the preview answered the types' needs. Also attaches physics.collider to a new physics.body
-- when neither the node nor its children already have one.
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
      if typeName == "physics.body" and cache.P and cache.P.types["physics.collider"] ~= nil and not hasPhysicsCollider(node) then
        add("physics.collider", seen)
      end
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

-- Moves a component of the nodes up or down in their order, by steps, as one change (DESIGN 13.4). Each node writes its whole
-- order, or none when it is the order that it would have without one: by the names, or its base's.
local function moveComponent(file, paths, typeName, steps)
  return edit("Move " .. typeName, function(touch)
    touch(file)
    for _, node in ipairs((nodesOf(file, paths))) do
      local names = {}
      for name in pairs(node.components) do
        names[#names + 1] = name
      end
      local order = resolve.ordered(node.componentOrder, names)
      local at
      for i, name in ipairs(order) do
        if name == typeName then
          at = i
        end
      end
      if at then
        table.remove(order, at)
        table.insert(order, math.max(1, math.min(#order + 1, at + steps)), typeName)
        local default = resolve.ordered(not node.own and node.base.componentOrder or nil, names)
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
    entry.id = format.newId(ids(data))
    entry.name = entry.name or (not entry.instance and "Node" or nil)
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
    local data = touch(file)
    local before = namesBefore(file)
    local list, t = nodesOf(file, paths)
    for _, node in ipairs(list) do
      local entry = entryOf(node)
      if node == t.first then
        message = "A node file's first node cannot be deleted."
      elseif not entry then
        message = "A node of the base cannot be deleted in the instance. It can be turned off."
      else
        local children, at = locate(data, entry)
        if children then
          table.remove(children, at)
        end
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
    local data = touch(file)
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
        local from, at = locate(data, entry)
        table.remove(from, at)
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

local function newNodeFile(path, base)
  if not isNodeFile(path) then
    return false, "A node file is a Lua file in nodes/."
  elseif fs.info(absolute(path)) then
    return false, path .. " is there already."
  end
  local name = path:match("([^/]*)%.lua$")
  local data = { format = format.FORMAT, id = format.newId({}) }
  if base then
    -- A variant: a node file whose first node is an instance of another (DESIGN 9).
    data.instance = { base = base }
  else
    data.name = name:sub(1, 1):upper() .. name:sub(2)
  end
  local folder = path:match("^(.*)/[^/]*$")
  makeFolder(folder)
  writeFile(path, format.write(data, "node"))
  getFile(path)
  assert(cache.P).nodeFiles = nil
  emitChanged({ path }, true)
  return true
end

-- Makes a graph, empty but for an ira-shader's output block, when the preview has told of its type (DESIGN 13.9).
local function newGraph(path)
  local kind = graphKind(path)
  if not kind then
    return false, "A graph is a Lua file in ira-scripts/ or ira-shaders/."
  elseif fs.info(absolute(path)) then
    return false, path .. " is there already."
  end
  local data = { format = format.FORMAT, properties = {}, blocks = {} }
  local types = assert(cache.P).blockTypes
  if kind == "shader" and types and types["output.color"] then
    data.blocks[1] = { id = format.newId({}), type = "output.color", x = 480, y = 0 }
  end
  makeFolder(path:match("^(.*)/[^/]*$"))
  writeFile(path, format.write(data, "graph"))
  getFile(path)
  emitChanged({ path }, true)
  return true
end

-- Makes a tileset in tilesets/ (DESIGN 11.7, 13.10): of an image and its tiles' size, margin and spacing when they are given, as the
-- palette's New tileset gives them, else tiles of 16 pixels of an image that its author names in a code editor.
local function newTileset(path, settings)
  local inner = path:match("^packages/[%w_]+/(.*)$") or path
  if not inner:match("^tilesets/.+%.lua$") then
    return false, "A tileset is a Lua file in tilesets/."
  elseif fs.info(absolute(path)) then
    return false, path .. " is there already."
  end
  local text = "-- A tileset (DESIGN 11.7): image names a picture of the project, such as images/tiles.png, cut into tiles of tileWidth by\n" ..
    "-- tileHeight, numbered from 1 along its rows. tiles gives a tile properties, such as collidable and cost, and an animation.\n" ..
    format.write({ format = 1, image = "", tileWidth = 16, tileHeight = 16, tiles = {} }, "tileset")
  if type(settings) == "table" then
    local t = { format = 1, image = settings.image or "", tileWidth = settings.tileWidth or 16, tileHeight = settings.tileHeight or 16 }
    t.margin = (settings.margin or 0) ~= 0 and settings.margin or nil
    t.spacing = (settings.spacing or 0) ~= 0 and settings.spacing or nil
    text = format.write(t, "tileset")
  end
  makeFolder(path:match("^(.*)/[^/]*$"))
  writeFile(path, text)
  emitChanged({ path }, true)
  return true
end

local function newScript(path)
  if fs.info(absolute(path)) then
    return false, path .. " is there already."
  end
  local folder = path:match("^(.*)/[^/]*$")
  if folder then
    makeFolder(folder)
  end
  writeFile(path, scriptText(path))
  return true
end

-- Makes a script or an ira-script for a component of its own and adds it to nodes, as Add component's New Lua script and New ira-script
-- do (DESIGN 13.4): named from what was typed, in small letters with _, script when nothing was, and a number after it when a file or a
-- type of that name is there, as an ira-script's type and a script's share their names (6.1, 6.8).
---@param kind "script"|"graph"
---@param name string? what was typed
---@return string? path the file made, or nil
---@return string? why it was not
local function newComponent(kind, name, file, paths)
  local base = (name or ""):lower():gsub("[^%w_]+", "_"):gsub("^_+", ""):gsub("_+$", "")
  base = base == "" and "script" or base:match("^%d") and ("script_" .. base) or base
  local function taken(candidate)
    return fs.info(absolute("components/" .. candidate .. ".lua")) or fs.info(absolute("components/" .. candidate))
      or fs.info(absolute("ira-scripts/" .. candidate .. ".lua")) or (cache.P and cache.P.types[candidate] ~= nil)
  end
  local free, number = base, 1
  while taken(free) do
    number = number + 1
    free = base .. "_" .. number
  end
  local path = (kind == "graph" and "ira-scripts/" or "components/") .. free .. ".lua"
  local ok, why = (kind == "graph" and newGraph or newScript)(path)
  if not ok then
    return nil, why
  end
  scanTypes()
  addComponent(file, paths, free)
  return path
end

-- Files: renaming, moving and deleting (DESIGN 13.7)

local function typeOfScript(path)
  local name = path:match("^components/(.*)%.lua$")
  return name and name:gsub("/init$", ""):gsub("/", ".")
end

-- Changes every path and type name that names a file, in every node file and in the manifest.
local function renameNames(from, to)
  local p = assert(cache.P)
  local isFolder = fs.info(absolute(to)) and fs.info(absolute(to)).type == "folder"
  local function renamed(value)
    if value == from then
      return to
    elseif isFolder and value:sub(1, #from + 1) == from .. "/" then
      return to .. value:sub(#from + 1)
    end
  end
  local oldType, newType = typeOfScript(from), typeOfScript(to)
  local changed = {}
  local function strings(t)
    local any = false
    for key, value in pairs(t) do
      if type(value) == "string" then
        local new = renamed(value)
        if new then
          t[key] = new
          any = true
        end
      elseif type(value) == "table" then
        any = strings(value) or any
      end
    end
    return any
  end
  local function entries(e)
    local any = false
    if oldType and newType and oldType ~= newType then
      for i, name in ipairs(type(e.componentOrder) == "table" and e.componentOrder or {}) do
        if name == oldType then
          e.componentOrder[i] = newType
          any = true
        end
      end
      local values = resolve.component(e, oldType)
      if values then
        resolve.dropComponent(e, oldType)
        local into = resolve.component(e, newType, true)
        for key, value in pairs(values) do
          into[key] = value
        end
        any = true
      end
    end
    for _, child in ipairs(type(e.children) == "table" and e.children or {}) do
      any = entries(child) or any
    end
    if type(e.instance) == "table" then
      for _, change in pairs(e.instance.changes or {}) do
        any = entries(change) or any
      end
    end
    return any
  end
  for path, file in pairs(p.files) do
    if file.data then
      local any = strings(file.data)
      if file.kind == "node" then
        any = entries(file.data) or any
      end
      if any then
        changed[#changed + 1] = path
        dropHistory(path)
        refresh(file)
      end
    end
  end
  return changed
end

---@return boolean ok
---@return string? message
local function renameFile(from, to)
  local p = assert(cache.P)
  if fs.info(absolute(to)) then
    return false, to .. " is there already."
  end
  -- Every file with changes is saved first: the rename writes the files that name the renamed one on disk, and the files panel's
  -- record of it renames back through here (DESIGN 13.7).
  if not saveAll() then
    return false, "The project is not saved."
  end
  -- fs makes the folders above the new path
  local ok, err = fs.move(absolute(from), absolute(to))
  if not ok then
    return false, err
  end
  -- The node files that moved are read again under their new paths.
  local movedFiles = {}
  for path in pairs(p.files) do
    if path == from or path:sub(1, #from + 1) == from .. "/" then
      movedFiles[#movedFiles + 1] = path
    end
  end
  for _, path in ipairs(movedFiles) do
    dropHistory(path)
    p.files[path] = nil
    getFile(to .. path:sub(#from + 1))
  end
  p.nodeFiles = nil
  local changed = renameNames(from, to)
  saveAll()
  scanTypes()
  forgetTypes(p)
  if p.chosen.file and (p.chosen.file == from or p.chosen.file:sub(1, #from + 1) == from .. "/") then
    p.chosen = { file = to .. p.chosen.file:sub(#from + 1), paths = p.chosen.paths }
  end
  ecs.event.emit("onlr.renamed", { from = from, to = to })
  emitChanged(changed, true)
  ecs.event.emit("onlr.types")
  return true
end

-- The paths of the project's node files, in order.
---@return string[]
local function nodeFiles()
  if not cache.P then
    return {}
  end
  -- kept until the watcher sees a file under nodes/ come or go, or the editor makes or renames one
  if cache.P.nodeFiles then
    return cache.P.nodeFiles
  end
  local list = {}
  eachNodeFile(function(path)
    list[#list + 1] = path
  end)
  table.sort(list)
  cache.P.nodeFiles = list
  return list
end

-- The project's files whose endings are among these, such as png, in order, for the inspector's list of what a property takes (DESIGN
-- 13.4); the packages' own files and the build's are not the project's to pick.
---@param endings string[]
---@return string[]
local function filesEnding(endings)
  local wanted, list = {}, {}
  for _, ending in ipairs(endings) do
    wanted[ending:lower()] = true
  end
  if cache.P then
    walk("", function(path)
      local ending = path:match("%.([^./]+)$")
      if ending and wanted[ending:lower()] and not path:match("^packages/") and not path:match("^build/") then
        list[#list + 1] = path
      end
    end)
  end
  table.sort(list)
  return list
end

-- The node files whose nodes use a graph, which the Script workspace's node view offers (DESIGN 13.9): an ira-script as a component,
-- an ira-shader by its path in a value, as onlr.shader's passes name it. A node of an instance counts, so a level that holds a door
-- uses the door's ira-script; each node file is read, as the list of node files is.
-- Whether a node uses a graph: an ira-script as its component, an ira-shader by its path in a value.
local function usesGraph(node, path)
  local typeName = graphType(path)
  local function names(value)
    if value == path then
      return true
    elseif type(value) == "table" then
      for _, v in pairs(value) do
        if names(v) then
          return true
        end
      end
    end
    return false
  end
  for name, component in pairs(node.components) do
    if name == typeName or names(component.values) then
      return true
    end
  end
  return false
end

---@param path string
---@return string[]
local function nodeFilesUsing(path)
  local list = {}
  for _, file in ipairs(nodeFiles()) do
    for _, node in ipairs(tree(file).order or {}) do
      if usesGraph(node, path) then
        list[#list + 1] = file
        break
      end
    end
  end
  return list
end

-- The node files whose nodes, their instances' among them, have a component of a type, such as the grids that the Tile workspace's
-- node view lists (DESIGN 13.10).
---@param typeName string
---@return string[]
local function nodeFilesWith(typeName)
  local list = {}
  for _, file in ipairs(nodeFiles()) do
    for _, node in ipairs(tree(file).order or {}) do
      if node.components[typeName] then
        list[#list + 1] = file
        break
      end
    end
  end
  return list
end

-- The node that holds a graph, which the inspector and the views go to when the graph is edited (DESIGN 13.9): one of the chosen nodes
-- when one uses it, else the first node of the chosen file that does, else of the first node file that does.
---@param path string
---@return string? file
---@return string? node its path
local function holderOf(path)
  local chosen = assert(cache.P).chosen
  if chosen.file and getFile(chosen.file) then
    local t = tree(chosen.file)
    for _, nodePath in ipairs(chosen.paths) do
      if t.index[nodePath] and usesGraph(t.index[nodePath], path) then
        return chosen.file, nodePath
      end
    end
  end
  local files = nodeFilesUsing(path)
  for i, name in ipairs(files) do
    if name == chosen.file then
      table.insert(files, 1, table.remove(files, i))
    end
  end
  for _, name in ipairs(files) do
    for _, node in ipairs(tree(name).order or {}) do
      if usesGraph(node, path) then
        return name, node.path
      end
    end
  end
end

---The node files that name a file, for the question before it is deleted.
---@return string[]
local function usersOf(path)
  local users = {}
  local function names(t)
    for _, value in pairs(t) do
      if value == path or (type(value) == "string" and value:sub(1, #path + 1) == path .. "/") then
        return true
      elseif type(value) == "table" and names(value) then
        return true
      end
    end
    return false
  end
  local typeName = typeOfScript(path)
  for other, file in pairs(assert(cache.P).files) do
    if other ~= path and file.data then
      local uses = names(file.data)
      if not uses and typeName and file.kind == "node" then
        local t = tree(other)
        for _, node in ipairs(t.order) do
          uses = uses or node.components[typeName] ~= nil
        end
      end
      if uses then
        users[#users + 1] = other
      end
    end
  end
  table.sort(users)
  return users
end

local edits = {
  target = target,
  mergeKey = mergeKey,
  setField = setField,
  setFields = setFields,
  setProperty = setProperty,
  setValues = setValues,
  pasteValues = pasteValues,
  neededBy = neededBy,
  needApplies = needApplies,
  conflictsOf = conflictsOf,
  hasPhysicsCollider = hasPhysicsCollider,
  addComponent = addComponent,
  removeComponent = removeComponent,
  moveComponent = moveComponent,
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
  newNodeFile = newNodeFile,
  newGraph = newGraph,
  newTileset = newTileset,
  newScript = newScript,
  newComponent = newComponent,
  renameFile = renameFile,
  nodeFiles = nodeFiles,
  filesEnding = filesEnding,
  nodeFilesUsing = nodeFilesUsing,
  nodeFilesWith = nodeFilesWith,
  holderOf = holderOf,
  usersOf = usersOf,
}
return edits
