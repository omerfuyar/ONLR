-- onlr.save: what a save keeps of the game, as onlr.saved components say, as a plain table, and putting it back (DESIGN 7.3).
-- The engine writes no file and knows no library: a package, such as binser's save, turns the table into bytes and keeps them.
---@diagnostic disable: invisible -- the engine reads the fields of its nodes that a script does not see

local component = require("onlr.library.component")
local property = require("onlr.library.property")
local life = require("onlr.library.life")

local save = {}

-- The format of a snapshot, which restore checks.
local FORMAT = 1

-- The kinds of property that a save keeps: values, and the paths of a file and of a node file (DESIGN 6.2).
local KEPT = {
  bool = true, integer = true, number = true, string = true, choice = true, color = true, vector = true, vector3 = true,
  group = true, list = true, file = true, nodeFile = true,
}

-- The destroyed nodes whose saved component has exists, by the node file that they came from: the top node, the root, or a
-- spawned node, which is the scope of every node of its file. A scope that ends is let go with its notes.
local goneIn = setmetatable({}, { __mode = "k" })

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

-- What a node's onlr.saved keeps of it now.
local function stateOf(node, saved)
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
  local values = {}
  for _, name in ipairs(saved.properties) do
    local c, prop, decl = named(node, name, "onlr.save.snapshot")
    if not kept(decl) then
      error(("onlr.save.snapshot: the property %s of the node %s is of the kind %s, which a save does not keep: only values and paths"):format(name, node.name, decl.kind), 0)
    end
    values[name] = property.copy(c[prop])
  end
  if next(values) then
    state.values = values
  end
  return state
end

-- Every node of a scope by its path, not those of a spawned node under it, which is a scope of its own.
local function index(scope, out, order)
  local function walk(n)
    if n._path then
      out[n._path] = n
      if order then
        order[#order + 1] = n._path
      end
    end
    for _, child in ipairs(n._children) do
      if not child._spawned and not child._destroyed then
        walk(child)
      end
    end
  end
  walk(scope)
  return out
end

-- The spawned nodes whose parent is a node of the scope: each is a scope of its own.
local function spawnedIn(scope, out)
  local function walk(n)
    for _, child in ipairs(n._children) do
      if not child._destroyed then
        if child._spawned then
          out[#out + 1] = child
        elseif child._path then
          walk(child)
        end
      end
    end
  end
  walk(scope)
  return out
end

-- A scope's part of a snapshot: its saved nodes, those destroyed, and its spawned nodes that are saved.
local function snapScope(scope)
  local part = { nodes = {}, gone = {}, spawned = {} }
  for path, node in pairs(index(scope, {})) do
    local saved = node._byType["onlr.saved"]
    if saved then
      part.nodes[path] = stateOf(node, saved)
    end
  end
  for path in pairs(goneIn[scope] or {}) do
    part.gone[#part.gone + 1] = path
  end
  table.sort(part.gone)
  for _, child in ipairs(spawnedIn(scope, {})) do
    local saved = child._byType["onlr.saved"]
    if saved and saved.exists then
      local inner = snapScope(child)
      inner.file = child._spawned
      inner.parent = child._parent._path
      part.spawned[#part.spawned + 1] = inner
    end
  end
  return part
end

---What the game's onlr.saved components keep now, as a plain table of numbers, texts, booleans and tables, which a library
---such as binser turns into bytes: the root's node file, and for the top node and the root, each saved node's place, whether it
---is on, its tags and its properties, the nodes that were destroyed, and the spawned nodes that are saved (DESIGN 7.3).
---@return table
function save.snapshot()
  local tree = require("onlr.library.tree")
  if not tree.root then
    error("onlr.save.snapshot: the root is not loaded yet", 2)
  end
  return { format = FORMAT, root = tree.root._file, top = snapScope(tree.top), main = snapScope(tree.root) }
end

-- Lays a saved state over a node, as a script would set it.
local function apply(node, state, file)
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
    c[prop] = property.convert(decl, value, ctx, prop, function()
      return nil
    end)
  end
  if state.active ~= nil and saved then
    node:setActive(state.active)
  end
end

local function restoreScope(scope, part, file)
  local tree = require("onlr.library.tree")
  local order = {}
  local nodes = index(scope, {}, order)
  -- what is saved of this scope replaces what the scope spawned and saves, so nothing is there twice
  for _, child in ipairs(spawnedIn(scope, {})) do
    local saved = child._byType["onlr.saved"]
    if saved and saved.exists then
      child:destroy()
    end
  end
  -- in the tree's order, a parent before its children, so each restore calls enable and disable in the same order (DESIGN 7.3)
  local states = part.nodes or {}
  for _, path in ipairs(order) do
    if states[path] then
      apply(nodes[path], states[path], file)
    end
  end
  for _, path in ipairs(part.gone or {}) do
    local node = nodes[path]
    if node and node ~= scope then
      node:destroy()
      goneIn[scope] = goneIn[scope] or {}
      goneIn[scope][path] = true
    end
  end
  for _, inner in ipairs(part.spawned or {}) do
    local parent = nodes[inner.parent]
    if parent and not parent._destroyed then
      local node = tree.spawn(inner.file, nil, nil, parent)
      restoreScope(node, inner, inner.file)
    end
  end
end

-- The snapshot that restore waits to put back when the new root loads.
local waiting

---Puts a snapshot back: loads its root's node file in place of the root when the frame ends, as onlr.tree.loadRoot does, then
---sets each saved node's place, whether it is on, its tags and its properties, destroys the nodes that were destroyed and spawns the saved
---spawned nodes again, before any of them starts. The top node stays, and gets what the snapshot keeps of it (DESIGN 7.3).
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
  restoreScope(tree.top, snapshot.top or {}, tree.top._file or "the top node")
  restoreScope(tree.root, snapshot.main or {}, snapshot.root)
end

return save
