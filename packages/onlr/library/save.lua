-- onlr.save: what a save keeps of the game, as onlr.saved components say, as a plain table, and putting it back (DESIGN 7.3).
-- The engine writes no file and knows no library: a package, such as binser's save, turns the table into bytes and keeps them.
---@diagnostic disable: invisible -- the engine reads the fields of its nodes that a script does not see

local component = require("onlr.library.component")
local curve = require("onlr.library.curve")
local data = require("onlr.library.data")
local gradient = require("onlr.library.gradient")
local life = require("onlr.library.life")
local nodes = require("onlr.library.node")
local property = require("onlr.library.property")
local translate = require("onlr.library.translate")

local save = {}

-- The format of a snapshot, which restore checks.
local FORMAT = 1

-- The kinds of property that onlr.saved.properties keeps: values, paths, curves, gradients, and node/component references (DESIGN 6.2, 7.3).
local KEPT = {
  bool = true, integer = true, number = true, string = true, choice = true, color = true, vector = true, vector3 = true,
  group = true, list = true, file = true, nodeFile = true,
  curve = true, gradient = true, node = true, component = true,
}

-- Asset property kinds whose source path data.paths remembers, used when recreating runtime newNode components (DESIGN 7.3).
local ASSET = {
  image = true, shader = true, tileset = true, sound = true, font = true, values = true,
}

-- The destroyed nodes whose saved component has exists, by the node file that they came from: the top node, the root, or a
-- spawned node, which is the scope of every node of its file. A scope that ends is let go with its notes.
local goneIn = setmetatable({}, { __mode = "k" })

local function warn(text)
  require("onlr").warn(text)
end

-- The scope of a node: the nearest node above it, or itself, that a file made as a whole, the top node, the root or a node that
-- onlr.tree.spawn made. nil for a node that onlr.tree.newNode made, or one under it, which no file names.
local function scopeOf(node)
  local tree = require("onlr.library.tree")
  local n = node
  while n do
    if n == tree.top or n == tree.root or n._spawned then
      return n
    end
    if n._path == nil then
      return nil
    end
    n = n._parent
  end
  return nil
end

-- The engine calls it for each node that is being destroyed, while it still has its parents: one whose onlr.saved has exists is
-- noted in its scope, so a taken coin stays taken, also in a save of the same frame (DESIGN 7.3).
---@param node onlr.Node
function save._destroyed(node)
  local saved = node._byType["onlr.saved"] --[[@as onlr.saved?]]
  if saved and saved.exists and node._path then
    local scope = scopeOf(node)
    if scope then
      goneIn[scope] = goneIn[scope] or {}
      goneIn[scope][node._path] = true
    end
  end
end

-- The type's declaration of a property that a saved component names, such as "player.coins", and the component.
local function named(node, name, what)
  local typeName, prop = name:match("^(.+)%.([^.]+)$")
  local c = typeName and node._byType[typeName]
  if not c then
    error(("%s: the node %s has no component %s, whose property %s its onlr.saved names"):format(what, node.name, tostring(typeName), name), 0)
  end
  local decl
  for _, p in ipairs(component.type(typeName).properties) do
    if p.name == prop then
      decl = p.decl
    end
  end
  if not decl then
    error(("%s: %s declares no property %s, which the onlr.saved of the node %s names"):format(what, typeName, prop, node.name), 0)
  end
  return c, prop, decl
end

-- Whether a save keeps a property of this declaration: of a kind that it keeps, with every field and item so too. The preview tells the
-- editor, whose inspector offers onlr.saved only these (DESIGN 7.3, 12.5).
local function kept(decl)
  if not KEPT[decl.kind] then
    return false
  end
  for _, field in pairs(decl.fields or {}) do
    if not kept(field) then
      return false
    end
  end
  return decl.item == nil or kept(decl.item)
end

save._kept = kept

-- Whether a declaration holds a node or component reference anywhere inside it.
local function hasRef(decl)
  if decl.kind == "node" or decl.kind == "component" then
    return true
  end
  for _, field in pairs(decl.fields or {}) do
    if hasRef(field) then
      return true
    end
  end
  return decl.item ~= nil and hasRef(decl.item)
end

-- Encodes a curve into a plain array of point tables with no metatable.
local function plainCurve(value)
  local out = {}
  for i, p in ipairs(value) do
    out[i] = curve.point(p)
  end
  return out
end

-- Encodes one component property value into plain tables/values for a snapshot.
-- References encode as { ref = address } (or { ref = false } when nil/missing).
local function encodeValue(decl, value, nodeToRef, where, allowAssets)
  local kind = decl.kind
  if kind == "node" then
    if value == nil then
      return { ref = false }
    end
    local addr = nodeToRef[value]
    if not addr then
      warn(("onlr.save.snapshot: %s points to an unsaved or destroyed node, so it is saved as nil"):format(where))
      return { ref = false }
    end
    return { ref = addr }
  elseif kind == "component" then
    if value == nil then
      return { ref = false }
    end
    local target = type(value) == "table" and value.node or nil
    local addr = target and nodeToRef[target] or nil
    if not addr then
      warn(("onlr.save.snapshot: %s points to a component on an unsaved or destroyed node, so it is saved as nil"):format(where))
      return { ref = false }
    end
    return { ref = addr }
  end
  if value == nil then
    if kind == "file" or kind == "nodeFile" then
      return ""
    end
    return nil
  end
  if kind == "curve" then
    return plainCurve(value)
  elseif kind == "gradient" then
    return gradient.plain(value)
  elseif kind == "group" then
    local out = {}
    for field, fieldDecl in pairs(decl.fields) do
      local encoded = encodeValue(fieldDecl, value[field], nodeToRef, where .. "." .. field, allowAssets)
      if encoded ~= nil then
        out[field] = encoded
      end
    end
    return out
  elseif kind == "list" then
    local out = {}
    for i = 1, #value do
      if value[i] ~= nil then
        local encoded = encodeValue(decl.item, value[i], nodeToRef, where .. "[" .. i .. "]", allowAssets)
        if encoded ~= nil then
          out[#out + 1] = encoded
        end
      end
    end
    return out
  elseif allowAssets and ASSET[kind] then
    if kind == "values" then
      local out = {}
      for field, v in pairs(value) do
        if curve.isCurve(v) then
          out[field] = plainCurve(v)
        elseif gradient.isGradient(v) then
          out[field] = gradient.plain(v)
        elseif type(v) == "userdata" then
          local path = data.paths[v]
          if path then
            out[field] = property.copy(path)
          else
            warn(("onlr.save.snapshot: %s.%s holds a runtime asset with no project file path and is not saved"):format(where, tostring(field)))
          end
        else
          out[field] = property.copy(v)
        end
      end
      return out
    end
    local path = data.paths[value]
    if path == nil then
      warn(("onlr.save.snapshot: %s holds a runtime %s with no project file path and is not saved"):format(where, kind))
      return nil
    end
    return property.copy(path)
  end
  return property.copy(value)
end

-- The value of a component's property that a save keeps: its own, or the ids of a translated one, so it shows in the language of the game that
-- loads it. own gets the names of the translated properties whose texts a script has set, which are kept as they are (DESIGN 7.3, 7.4).
local function valueOf(c, prop, decl, name, own)
  if not translate.has(decl) then
    return c[prop]
  end
  local value, scripts = translate.source(c, prop)
  own[name] = scripts or nil
  return value
end

-- Decodes one saved value containing node/component references (top-level or nested in group/list) after all nodes exist.
local function decodeRefValue(decl, raw, refToNode, ctx, prop, where)
  local kind = decl.kind
  if kind == "node" then
    if type(raw) ~= "table" or raw.ref == false or raw.ref == nil then
      return nil
    end
    local target = refToNode[raw.ref]
    if not target or target._destroyed then
      warn(("onlr.save.restore: %s refers to a node that is no longer in the tree, restored as nil"):format(where))
      return nil
    end
    return target
  elseif kind == "component" then
    if type(raw) ~= "table" or raw.ref == false or raw.ref == nil then
      return nil
    end
    local target = refToNode[raw.ref]
    if not target or target._destroyed then
      warn(("onlr.save.restore: %s refers to a node that is no longer in the tree, restored as nil"):format(where))
      return nil
    end
    local comp = target._byType[decl.type]
    if not comp then
      warn(("onlr.save.restore: %s expects %s on node %s, which lacks it, restored as nil"):format(where, decl.type, target.name))
      return nil
    end
    return comp
  elseif kind == "group" then
    local out = property.copy(decl.default)
    raw = type(raw) == "table" and raw or {}
    for field, fieldDecl in pairs(decl.fields) do
      local v = raw[field]
      if hasRef(fieldDecl) then
        out[field] = decodeRefValue(fieldDecl, v, refToNode, ctx, prop .. "." .. field, where .. "." .. field)
      elseif v ~= nil then
        out[field] = property.convert(fieldDecl, v, ctx, prop .. "." .. field, function() return nil end)
      else
        out[field] = property.convert(fieldDecl, fieldDecl.default, ctx, prop .. "." .. field, function() return nil end)
      end
    end
    return out
  elseif kind == "list" then
    local out = {}
    for i = 1, type(raw) == "table" and #raw or 0 do
      local item = decodeRefValue(decl.item, raw[i], refToNode, ctx, prop .. "[" .. i .. "]", where .. "[" .. i .. "]")
      if item ~= nil then
        out[#out + 1] = item
      end
    end
    return out
  end
  return property.convert(decl, raw, ctx, prop, function() return nil end)
end

-- Whether a node is a direct runtime node created by onlr.tree.newNode (no file path and not spawned from a file).
local function isCreated(node)
  return node._path == nil and node._spawned == nil
end

-- The scope-local key of a node: its file path, or "" for a scope root with no file path (empty top node or newNode).
local function keyOf(scope, node)
  return node._path or (node == scope and "" or nil)
end

-- Every static node of a scope by its scope-local key (skipping tree.root when walking tree.top, and skipping spawned/newNode children).
local function index(scope, out, order)
  local tree = require("onlr.library.tree")
  local root = scope == tree.top and tree.root or nil
  local function walk(n)
    local key = keyOf(scope, n)
    if key ~= nil then
      out[key] = n
      if order then
        order[#order + 1] = key
      end
    end
    for _, child in ipairs(n._children) do
      if child ~= root and not child._spawned and not isCreated(child) and not child._destroyed then
        walk(child)
      end
    end
  end
  walk(scope)
  return out
end

-- Direct dynamic children (spawned or newNode) under any static node of a scope, in tree order.
local function dynamicIn(scope)
  local tree = require("onlr.library.tree")
  local root = scope == tree.top and tree.root or nil
  local spawned, created = {}, {}
  local function walk(n)
    for _, child in ipairs(n._children) do
      if child ~= root and not child._destroyed then
        if child._spawned then
          spawned[#spawned + 1] = child
        elseif isCreated(child) then
          created[#created + 1] = child
        elseif child._path then
          walk(child)
        end
      end
    end
  end
  walk(scope)
  return spawned, created
end

-- Pass 1 of snapshot: discovers every node that will survive restore and records its canonical snapshot address in nodeToRef.
local function discoverScope(scope, prefix, nodeToRef)
  local nodesMap = index(scope, {})
  for key, node in pairs(nodesMap) do
    nodeToRef[node] = prefix .. "|" .. key
  end
  local spawned, created = dynamicIn(scope)
  local keptSpawned, keptCreated = {}, {}
  for _, child in ipairs(spawned) do
    local saved = child._byType["onlr.saved"] --[[@as onlr.saved?]]
    if saved and saved.exists then
      keptSpawned[#keptSpawned + 1] = child
      discoverScope(child, prefix .. "|s" .. #keptSpawned, nodeToRef)
    end
  end
  for _, child in ipairs(created) do
    local saved = child._byType["onlr.saved"] --[[@as onlr.saved?]]
    if saved and saved.exists then
      keptCreated[#keptCreated + 1] = child
      discoverScope(child, prefix .. "|n" .. #keptCreated, nodeToRef)
    end
  end
  return keptSpawned, keptCreated
end

-- What a file or spawned node's onlr.saved keeps of it now.
local function stateOf(node, saved, nodeToRef)
  local state = {}
  if saved.place then
    state.place = { node.posX, node.posY, node.rot, node.sclX, node.sclY, node._z }
  end
  if saved.active then
    state.active = node._active
  end
  if saved.tags then
    state.tags = node:getTags()
  end
  local values, own = {}, {}
  for _, name in ipairs(saved.properties) do
    local c, prop, decl = named(node, name, "onlr.save.snapshot")
    if not kept(decl) then
      error(("onlr.save.snapshot: the property %s of the node %s is of the kind %s, which a save does not keep: only values, paths, curves, gradients and references"):format(name, node.name, decl.kind), 0)
    end
    local where = ("property %s of node %s"):format(name, node.name)
    values[name] = encodeValue(decl, valueOf(c, prop, decl, name, own), nodeToRef, where, false)
  end
  if next(values) then
    state.values = values
  end
  if next(own) then
    state.own = own
  end
  return state
end

-- Serializes all non-removing components of a runtime newNode so restore recreates it whole (DESIGN 7.3).
local function componentsOf(node, nodeToRef)
  local list = {}
  for _, r in ipairs(node._records) do
    if not r.removing then
      local info = r.type
      local c = r.component
      local values, refs, own = {}, {}, {}
      for _, p in ipairs(info.properties) do
        local where = ("property %s.%s of node %s"):format(info.name, p.name, node.name)
        local encoded = encodeValue(p.decl, valueOf(c, p.name, p.decl, p.name, own), nodeToRef, where, true)
        if encoded ~= nil then
          if hasRef(p.decl) then
            refs[p.name] = encoded
          else
            values[p.name] = encoded
          end
        end
      end
      local entry = { type = info.name }
      if r.enabled == false then
        entry.enabled = false
      end
      if next(values) then
        entry.values = values
      end
      if next(refs) then
        entry.refs = refs
      end
      if next(own) then
        entry.own = own
      end
      list[#list + 1] = entry
    end
  end
  return list
end

-- Pass 2 of snapshot: builds the plain-table snapshot for a scope using the full nodeToRef map.
local function snapScope(scope, nodeToRef)
  local part = { nodes = {}, gone = {}, spawned = {}, created = {} }
  if not isCreated(scope) then
    for key, node in pairs(index(scope, {})) do
      local saved = node._byType["onlr.saved"] --[[@as onlr.saved?]]
      if saved then
        part.nodes[key] = stateOf(node, saved, nodeToRef)
      end
    end
    for path in pairs(goneIn[scope] or {}) do
      part.gone[#part.gone + 1] = path
    end
    table.sort(part.gone)
  end
  local spawned, created = dynamicIn(scope)
  for _, child in ipairs(spawned) do
    local saved = child._byType["onlr.saved"] --[[@as onlr.saved?]]
    if saved and saved.exists then
      local inner = snapScope(child, nodeToRef)
      inner.file = child._spawned
      inner.parent = keyOf(scope, child._parent)
      part.spawned[#part.spawned + 1] = inner
    end
  end
  for _, child in ipairs(created) do
    local saved = child._byType["onlr.saved"] --[[@as onlr.saved?]]
    if saved and saved.exists then
      local inner = snapScope(child, nodeToRef)
      inner.name = child.name
      inner.parent = keyOf(scope, child._parent)
      if saved.place then
        inner.place = { child.posX, child.posY, child.rot, child.sclX, child.sclY, child._z }
      end
      if saved.active then
        inner.active = child._active
      end
      if saved.tags then
        inner.tags = child:getTags()
      end
      inner.components = componentsOf(child, nodeToRef)
      part.created[#part.created + 1] = inner
    end
  end
  if #part.created == 0 then
    part.created = nil
  end
  return part
end

---What the game's onlr.saved components keep now, as a plain table of numbers, texts, booleans and tables, which a library
---such as binser turns into bytes: the root's node file, and for the top node and the root, each saved node's place, whether it
---is on, its tags and its properties (including curves, gradients and node/component references), the nodes that were destroyed,
---the spawned nodes that are saved, and runtime nodes made with onlr.tree.newNode that are saved (DESIGN 7.3).
---@return table
function save.snapshot()
  local tree = require("onlr.library.tree")
  if not tree.root then
    error("onlr.save.snapshot: the root is not loaded yet", 2)
  end
  local nodeToRef = {}
  discoverScope(tree.top, "top", nodeToRef)
  discoverScope(tree.root, "main", nodeToRef)
  return {
    format = FORMAT,
    root = tree.rootFile,
    top = snapScope(tree.top, nodeToRef),
    main = snapScope(tree.root, nodeToRef),
  }
end

-- Lays a saved state over a static or spawned node; queues any reference-bearing properties into pendingRefs for Pass 2.
local function apply(node, state, file, pendingRefs)
  local saved = node._byType["onlr.saved"]
  if state.place then
    local p = state.place
    node.posX, node.posY, node.rot, node.sclX, node.sclY = p[1], p[2], p[3], p[4], p[5]
    if p[6] ~= nil and p[6] ~= node._z then
      node:setZ(p[6])
    end
  end
  if state.tags then
    node._tags = property.copy(state.tags)
  end
  -- the values by their names' order, so a component whose setter reads another value finds it the same at each restore
  local names = {}
  for name in pairs(state.values or {}) do
    names[#names + 1] = name
  end
  table.sort(names)
  for _, name in ipairs(names) do
    local value = state.values[name]
    local c, prop, decl = named(node, name, "onlr.save.restore")
    local ctx = { file = file, node = node.name, component = name:match("^(.+)%.[^.]+$"), holds = {} }
    local ids = translate.has(decl) and not (state.own and state.own[name])
    if hasRef(decl) then
      pendingRefs[#pendingRefs + 1] = {
        node = node, component = c, prop = prop, decl = decl, raw = value, ctx = ctx, ids = ids,
        where = ("property %s of node %s"):format(name, node.name),
      }
    else
      c[prop] = property.convert(decl, value, ctx, prop, function()
        return nil
      end)
      if ids then
        translate.give(c, prop, decl)
      end
    end
  end
  if state.active ~= nil and saved then
    node:setActive(state.active)
  end
end

-- Builds one runtime newNode detached (components assigned without calling life.enter yet). If its parent is
-- already in the live tree, attaching is deferred to Pass 3 so nested spawned/newNode children stay detached until
-- Pass 2 resolves references and enter together in one life.enter call (DESIGN 6.3, 7.3).
local restoreScope
local function restoreCreated(parent, entry, prefix, refToNode, pendingRefs, pendingSubtrees)
  local node = nodes.new(entry.name or "")
  if entry.place then
    local p = entry.place
    node.posX, node.posY, node.rot, node.sclX, node.sclY = p[1], p[2], p[3], p[4], p[5]
    node._z = p[6] or 0
  end
  if entry.tags then
    node._tags = property.copy(entry.tags)
  end
  if entry.active ~= nil then
    node._active = entry.active and true or false
  end
  local types = {}
  for i, compEntry in ipairs(entry.components or {}) do
    types[i] = component.type(compEntry.type)
  end
  local made = component.make(node, types)
  for i, compEntry in ipairs(entry.components or {}) do
    local info, r = types[i], made[i]
    local vals = compEntry.values and property.copy(compEntry.values) or {}
    local own = compEntry.own or {}
    local texts = {} -- a script's own, which are set after the ids of the others became texts
    for name in pairs(own) do
      texts[name], vals[name] = vals[name], nil
    end
    if compEntry.enabled == false then
      vals.enabled = false
    end
    nodes.assign(r, vals)
    local c = r.component
    for _, p in ipairs(next(texts) and info.properties or {}) do
      if texts[p.name] ~= nil then
        local ctx = { file = "a save", node = node.name, component = info.name, holds = r.holds }
        c[p.name] = property.convert(p.decl, texts[p.name], ctx, p.name, function()
          return nil
        end)
      end
    end
    if compEntry.refs then
      for _, p in ipairs(info.properties) do
        local rawRef = compEntry.refs[p.name]
        if rawRef ~= nil then
          local ctx = { file = "a save", node = node.name, component = info.name, holds = r.holds }
          pendingRefs[#pendingRefs + 1] = {
            node = node, component = c, prop = p.name, decl = p.decl, raw = rawRef, ctx = ctx,
            ids = translate.has(p.decl) and not own[p.name],
            where = ("property %s.%s of node %s"):format(info.name, p.name, node.name),
          }
        end
      end
    end
  end
  if nodes.inTree(parent) then
    pendingSubtrees[#pendingSubtrees + 1] = { node = node, parent = parent }
  else
    nodes.attach(node, parent)
  end
  refToNode[prefix .. "|"] = node
  restoreScope(node, entry, "a save", prefix, refToNode, pendingRefs, pendingSubtrees)
end

-- Pass 1 of restore: applies static states, removes destroyed nodes, recreates saved spawned and newNode children,
-- and registers every surviving node in refToNode.
function restoreScope(scope, part, file, prefix, refToNode, pendingRefs, pendingSubtrees)
  local tree = require("onlr.library.tree")
  local order = {}
  local nodesMap = index(scope, {}, order)
  for key, node in pairs(nodesMap) do
    refToNode[prefix .. "|" .. key] = node
  end
  -- what is saved of this scope replaces what the scope dynamically created and saves, so nothing is there twice;
  -- take out doomed dynamic children immediately so their disable/destroy finishes before replacements enter (DESIGN 7.3)
  local oldSpawned, oldCreated = dynamicIn(scope)
  local destroyedOld = false
  for _, child in ipairs(oldSpawned) do
    local saved = child._byType["onlr.saved"] --[[@as onlr.saved?]]
    if saved and saved.exists then
      child:destroy()
      destroyedOld = true
    end
  end
  for _, child in ipairs(oldCreated) do
    local saved = child._byType["onlr.saved"] --[[@as onlr.saved?]]
    if saved and saved.exists then
      child:destroy()
      destroyedOld = true
    end
  end
  if destroyedOld and nodes.inTree(scope) then
    life.takeOut(data)
  end
  -- in the tree's order, a parent before its children, so each restore calls enable and disable in the same order (DESIGN 7.3)
  if not isCreated(scope) then
    local states = part.nodes or {}
    for _, key in ipairs(order) do
      if states[key] then
        apply(nodesMap[key], states[key], file, pendingRefs)
      end
    end
    for _, path in ipairs(part.gone or {}) do
      local node = nodesMap[path]
      if node and node ~= scope then
        node:destroy()
        goneIn[scope] = goneIn[scope] or {}
        goneIn[scope][path] = true
      end
    end
  end
  for i, inner in ipairs(part.spawned or {}) do
    local parentKey = inner.parent ~= nil and inner.parent or ""
    local parent = nodesMap[parentKey]
    if parent and not parent._destroyed then
      local node = tree.spawn(inner.file, nil, nil, parent)
      restoreScope(node, inner, inner.file, prefix .. "|s" .. i, refToNode, pendingRefs, pendingSubtrees)
    end
  end
  for i, inner in ipairs(part.created or {}) do
    local parentKey = inner.parent ~= nil and inner.parent or ""
    local parent = nodesMap[parentKey]
    if parent and not parent._destroyed then
      restoreCreated(parent, inner, prefix .. "|n" .. i, refToNode, pendingRefs, pendingSubtrees)
    end
  end
end

-- Removes detached nodes marked destroyed during Pass 1 (such as part.gone inside a spawned child of a recreated newNode).
local function pruneDestroyed(node)
  for i = #node._children, 1, -1 do
    local child = node._children[i]
    if child._destroyed then
      life.finish(child, data)
    else
      pruneDestroyed(child)
    end
  end
end

-- The snapshot that restore waits to put back when the new root loads.
local waiting

---Puts a snapshot back: loads its root's node file in place of the root when the frame ends, as onlr.tree.loadRoot does, then
---sets each saved node's place, whether it is on, its tags and its properties, destroys the nodes that were destroyed, spawns the saved
---spawned nodes and recreates saved newNode nodes again, before any of them starts. The top node stays, and gets what the snapshot keeps of it (DESIGN 7.3).
---@param snapshot table what onlr.save.snapshot gave
function save.restore(snapshot)
  life.guard("onlr.save.restore")
  if type(snapshot) ~= "table" or snapshot.format ~= FORMAT or type(snapshot.root) ~= "string" then
    error("onlr.save.restore takes what onlr.save.snapshot gave", 2)
  end
  waiting = snapshot
  require("onlr.library.tree").loadRoot(snapshot.root)
end

-- The tree calls it when a new root has loaded, before the root's components start.
function save._rootLoaded()
  local snapshot = waiting
  if not snapshot then
    return
  end
  waiting = nil
  local tree = require("onlr.library.tree")
  local refToNode, pendingRefs, pendingSubtrees = {}, {}, {}
  restoreScope(tree.top, snapshot.top or {}, tree.top._file or "the top node", "top", refToNode, pendingRefs, pendingSubtrees)
  restoreScope(tree.root, snapshot.main or {}, snapshot.root, "main", refToNode, pendingRefs, pendingSubtrees)
  -- Pass 2: resolve every node/component reference now that all file, spawned, and newNode nodes exist
  for _, item in ipairs(pendingRefs) do
    item.component[item.prop] = decodeRefValue(item.decl, item.raw, refToNode, item.ctx, item.prop, item.where)
    if item.ids then
      translate.give(item.component, item.prop, item.decl)
    end
  end
  -- Pass 3: attach recreated newNode subtrees and enter all their components together so all load() run before any enable() (DESIGN 6.3)
  local entered = {}
  for _, sub in ipairs(pendingSubtrees) do
    if not sub.node._destroyed and not sub.parent._destroyed then
      pruneDestroyed(sub.node)
      nodes.attach(sub.node, sub.parent)
      life.collect(sub.node, entered)
    elseif not sub.node._gone then
      life.finish(sub.node, data)
    end
  end
  if #entered > 0 then
    life.enter(entered)
  end
end

return save
