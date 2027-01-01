-- Nodes and their functions, as a script sees them (DESIGN 7).
-- A node's name, its place and its components are plain fields: node.posX = 10.
-- The engine does not watch them: it compares the place when it uses the node's place in the world.
-- What the engine must act on when it changes is read and changed through functions,
-- as the values of LÖVE's own objects are: node:setActive(false) calls disable of the node's
-- components before it returns. So a change that does more than set a value is always a call.
-- The fields whose names start with an underscore are the engine's.

local data = require("onlr.library.data")
local life = require("onlr.library.life")
local component = require("onlr.library.component")
local property = require("onlr.library.property")
local checks = require("onlr.library.checks")
local translate = require("onlr.library.translate")

---@class onlr.Node
---@field name string
---@field posX number its position in its parent, in pixels
---@field posY number
---@field rot number its angle in its parent, in radians, clockwise
---@field sclX number its scale in its parent
---@field sclY number
---@field components onlr.Components the node's components, by their types' names: node.components.bump.body
---@field package _parent onlr.Node? the engine's, as every field below: read them through the node's functions
---@field package _children onlr.Node[]
---@field package _records onlr.Record[] its components' records, in the order they run in
---@field package _byType table<string, onlr.Component> its components by their types' names, dots and all
---@field package _active boolean its own active
---@field package _paused boolean its own paused
---@field package _z number
---@field package _tags string[]? its tags, a list of its own; nil for none (DESIGN 5)
---@field package _activeIn boolean it and every node above it are active
---@field package _pausedIn boolean it or a node above it is paused
---@field package _destroyed boolean
---@field package _gone boolean? it was taken out of the tree
---@field package _id string? its id in its node file
---@field package _path string? its path of ids from the node file that was loaded
---@field package _from string? the node file that was loaded, which _path starts in: the editor's Keep writes there (DESIGN 12.6)
---@field package _file string? the node file that wrote it
---@field package _base string? in the node view, the base of an instance that does not load
---@field package _spawned string? the node file that onlr.tree.spawn made it of, as a whole: a save's scope (DESIGN 7.3)
---@field package _componentOrder string[]? the types that its components run in the order of, from its node file (DESIGN 5)
---@field package _layers table? its components' values, while its node file is made
---@field package _errors string[]? what was wrong with it, in the node view
---@field package _anchor onlr.anchor|false its onlr.anchor, from whose side its position counts (DESIGN 10), or false for none
---@field package _a number the place in the world, as a matrix
---@field package _b number
---@field package _c number
---@field package _d number
---@field package _tx number
---@field package _ty number
---@field package _wv integer the version of that matrix
---@field package _ws integer? the draw that worked it out last
---@field package _tv integer? the version that _transform holds
---@field package _transform love.Transform?
---@field package _px number? the place that the matrix was worked out from
---@field package _py number?
---@field package _pr number?
---@field package _psx number?
---@field package _psy number?
---@field package _ppv integer?
local Node = {}

local meta = { __index = Node }

local nodes = {}

---Whether a value is a node.
---@param value any
---@return boolean
function nodes.isNode(value)
  return getmetatable(value) == meta
end

---A new node, not yet in the tree.
---@param name string?
---@return onlr.Node
function nodes.new(name)
  return setmetatable({
    name = name or "",
    posX = 0,
    posY = 0,
    rot = 0,
    sclX = 1,
    sclY = 1,
    components = component.newTable(),
    _children = {},
    _records = {},
    _byType = {},
    _active = true,
    _paused = false,
    _z = 0,
    _activeIn = true,
    _pausedIn = false,
    _destroyed = false,
    _anchor = false,
    _wv = 0,
  }, meta)
end

---Puts a node under a parent, at the end of its children or at index, without calling anything.
---Under the top node, the end is before the root, which runs as the top node's last child (DESIGN 5).
---@param node onlr.Node
---@param parent onlr.Node
---@param index integer?
function nodes.attach(node, parent, index)
  life.version = life.version + 1
  node._parent = parent
  local children = parent._children
  local tree = package.loaded["onlr.library.tree"]
  if not index and parent == life.top and tree and tree.root and children[#children] == tree.root then
    index = #children
  end
  if index then
    table.insert(children, math.max(1, math.min(index, #children + 1)), node)
  else
    children[#children + 1] = node
  end
  life.inherit(node)
end

---Whether a node is in the tree that runs: under the top node, and not taken out.
---@param node onlr.Node
---@return boolean
local function inTree(node)
  local up = node
  while up do
    if up == life.top then
      return true
    end
    up = up._parent
  end
  return false
end
nodes.inTree = inTree

local function check(self, what)
  life.guard(what)
  if self._gone then
    error(what .. ": the node was destroyed", 3)
  end
end

-- Validates and converts a script's values table for a component type before making/attaching anything.
local function prepareValues(nodeName, info, values)
  if values ~= nil then
    local declared, candidates = { enabled = true }, { "enabled" }
    for _, p in ipairs(info.properties) do
      declared[p.name] = true
      candidates[#candidates + 1] = p.name
    end
    for k in pairs(values) do
      if not declared[k] then
        return nil, nil, ("node %s, component %s: no property %s%s"):format(tostring(nodeName), info.name, tostring(k), checks.hint(k, candidates))
      end
    end
    if values.enabled ~= nil and _G.type(values.enabled) ~= "boolean" then
      return nil, nil, ("node %s, component %s, property enabled: it takes true or false, not %s"):format(tostring(nodeName), info.name, tostring(values.enabled))
    end
  end
  local holds, converted = {}, {}
  local ctx = { file = "a script", node = tostring(nodeName), component = info.name, holds = holds, live = true, isNode = nodes.isNode }
  local ok, err = pcall(function()
    for _, p in ipairs(info.properties) do
      local decl, raw = p.decl, values and values[p.name]
      if raw ~= nil then
        converted[p.name] = { value = property.convert(decl, raw, ctx, p.name, function() return nil end), set = true }
      else
        local value, set = property.merge(decl, {}, ctx, p.name)
        converted[p.name] = { value = value, set = set }
      end
    end
  end)
  if not ok then
    for _, key in ipairs(holds) do
      data.release(key)
    end
    return nil, nil, tostring(err)
  end
  return converted, holds
end

---Gives the node a component of a type that it lacks, and returns it.
---Giving it a second of a type is an error. The types that it needs are added first, with their defaults.
---Its load and enable are called before addComponent returns (DESIGN 6.4).
---values are checked and converted like a node file's; already-made LÖVE and engine objects pass too.
---@generic T
---@param type `T` a type's name, dots and all: "bump.world"
---@param values? table
---@return T
function Node:addComponent(type, values)
  check(self, "node:addComponent")
  if _G.type(type) ~= "string" then
    error("node:addComponent takes a component type's name", 2)
  end
  if values ~= nil and _G.type(values) ~= "table" then
    error("node:addComponent's values must be a table", 2)
  end
  local info = component.type(type)
  if self._byType[type] then
    error(("the node %s already has a %s"):format(self.name, type), 2)
  end
  local converted, holds, err = prepareValues(self.name, info, values)
  if not converted or not holds then
    error(err, 2)
  end
  local names = component.missingNeeds(self, { type }, { [type] = values })
  local types = {}
  for i = #names, 1, -1 do
    types[#types + 1] = component.type(names[i])
  end
  types[#types + 1] = info
  local made = component.make(self, types)
  local r = made[#made]
  for _, m in ipairs(made) do
    if m == r then
      for _, key in ipairs(holds) do
        m.holds[#m.holds + 1] = key
      end
      local c = m.component
      for _, p in ipairs(info.properties) do
        local entry = converted[p.name]
        if entry.set and entry.value ~= nil then
          c[p.name] = entry.value
        end
        if translate.has(p.decl) then
          translate.give(c, p.name, p.decl)
        end
      end
      if values and values.enabled == false then
        m.enabled = false
      end
    else
      nodes.assign(m, nil)
    end
  end
  if inTree(self) then
    life.enter(made)
  end
  return r.component
end

---Sets a new component's properties from values that a script gives, and the defaults for the others.
---@param r onlr.Record
---@param values table?
function nodes.assign(r, values)
  local converted, holds, err = prepareValues(r.node.name, r.type, values)
  if not converted or not holds then
    error(err, 2)
  end
  for _, key in ipairs(holds) do
    r.holds[#r.holds + 1] = key
  end
  local c = r.component
  for _, p in ipairs(r.type.properties) do
    local entry = converted[p.name]
    if entry.set and entry.value ~= nil then
      c[p.name] = entry.value
    end
    -- a translated property's ids, a script's as a node file's, become the language's texts (DESIGN 7.4)
    if translate.has(p.decl) then
      translate.give(c, p.name, p.decl)
    end
  end
  if values and values.enabled == false then
    r.enabled = false
  end
end

---Takes the node's component of a type off it when the frame ends (DESIGN 6.4):
---until then it stays, and its functions are called; then its disable and destroy are called.
---Removing a component that another of the node needs there is an error.
---@param type string a type's name, dots and all: "shield"
function Node:removeComponent(type)
  check(self, "node:removeComponent")
  local c = self._byType[type]
  if not c then
    error(("the node %s has no %s"):format(self.name, type), 2)
  end
  for _, r in ipairs(self._records) do
    if not r.removing then
      for _, need in ipairs(r.type.needs) do
        -- a need of one of many is met while the node keeps another of them (DESIGN 6.6)
        local others = false
        local named = false
        for _, one in ipairs(component.oneOf(need)) do
          if one == type and component.needsNow(r, need) then
            named = true
          elseif self._byType[one] and not life.records[self._byType[one]].removing then
            -- another that this frame already takes off meets nothing after the frame ends
            others = true
          end
        end
        if named and not others then
          error(("the node %s's %s needs its %s"):format(self.name, r.type.name, type), 2)
        end
      end
    end
  end
  life.remove(life.records[c])
end

---Calls the function of that name in each of the node's components that runs and has it, in their order,
---as a direct call would: a paused component is called too (DESIGN 7.2).
---@param name string
---@param ... any
function Node:send(name, ...)
  life.guard("node:send")
  if _G.type(name) ~= "string" or name == "" then
    error("node:send takes an event name, a non-empty text", 2)
  end
  for _, r in ipairs(self._records) do
    if r.running then
      local fn = r.component[name]
      if fn then
        local outer = life.current
        life.current = r
        fn(r.component, ...)
        life.current = outer
      end
    end
  end
end

---Whether the node runs: it and every node above it are active.
---@return boolean
---@pure
function Node:isActive()
  return self._activeIn
end

---Turns the node, with all under it, on or off, at once:
---enable or disable of the components that start or stop is called before it returns.
---@param active boolean
function Node:setActive(active)
  check(self, "node:setActive")
  active = active and true or false
  if self._active ~= active then
    self._active = active
    if inTree(self) then
      life.changed(self)
    else
      life.inherit(self)
    end
  end
end

---Whether the node, or a node above it, is paused.
---@return boolean
---@pure
function Node:isPaused()
  return self._pausedIn
end

---Pauses or resumes the node, with all under it. A paused node still draws, and its components get
---no start, events, fixedUpdate, update or lateUpdate. Pausing calls neither enable nor disable: each running component gets
---nodePaused, and nodeResumed when it is resumed, so it holds what runs by itself, such as a sound (DESIGN 6.4).
---A node file does not hold it: every node starts unpaused.
---@param paused boolean
function Node:setPaused(paused)
  check(self, "node:setPaused")
  paused = paused and true or false
  if self._paused ~= paused then
    self._paused = paused
    life.paused(self)
  end
end

---The node's order in drawing, added to its parent's.
---@return number
---@pure
function Node:getZ()
  return self._z
end

---Changes the node's z. The frame's next draw uses it.
---@param z number
function Node:setZ(z)
  check(self, "node:setZ")
  if _G.type(z) ~= "number" then
    error("z is a number", 2)
  end
  self._z = z
  life.zChanged()
end

---Turns the group that the drawTree of one of the node's components draws on or off: while it is off, the node and all under it draw as if the
---component had no drawTree, so a group costs nothing while it has nothing to do, as a list that fits whole (DESIGN 5). It is on at first.
---@param component onlr.Component one of the node's, with a drawTree
---@param on boolean
function Node:setGroup(component, on)
  local r = life.records[component]
  if not r or r.node ~= self or not r.type.table.drawTree then
    error("node:setGroup takes a component of the node that has drawTree", 2)
  end
  life.setGroup(r, on and true or false)
end

local function tagName(tag, what)
  if _G.type(tag) ~= "string" or tag == "" then
    error(what .. " takes a tag, a text such as \"enemy\"", 3)
  end
end

---Whether the node has a tag. No node has an empty one, as a tag property set to None gives.
---@param tag string such as "enemy"
---@return boolean
---@pure
function Node:hasTag(tag)
  if tag ~= "" then
    tagName(tag, "node:hasTag")
  end
  for _, one in ipairs(self._tags or {}) do
    if one == tag then
      return true
    end
  end
  return false
end

---Gives the node a tag. One that it has already stays as it is.
---@param tag string such as "enemy"
function Node:addTag(tag)
  check(self, "node:addTag")
  tagName(tag, "node:addTag")
  if not self:hasTag(tag) then
    self._tags = self._tags or {}
    self._tags[#self._tags + 1] = tag
  end
end

---Takes a tag off the node, if it has it.
---@param tag string such as "enemy"
function Node:removeTag(tag)
  check(self, "node:removeTag")
  tagName(tag, "node:removeTag")
  for i, one in ipairs(self._tags or {}) do
    if one == tag then
      table.remove(self._tags, i)
      return
    end
  end
end

---The node's tags, as a list of its own to change as you like.
---@return string[]
---@pure
function Node:getTags()
  local tags = {}
  for i, tag in ipairs(self._tags or {}) do
    tags[i] = tag
  end
  return tags
end

---The node's parent: nil for the top node.
---@return onlr.Node?
---@pure
function Node:getParent()
  return self._parent
end

---The node's children, in their order, as a list of its own to change as you like.
---@return onlr.Node[]
---@pure
function Node:getChildren()
  local children = {}
  for i, child in ipairs(self._children) do
    children[i] = child
  end
  return children
end

---Moves the node, with all that is under it, to the end of another node's children, or to index among them.
---It keeps its own place, so it moves with its new parent; setWorldPosition after keeps it where it is.
---Components that it starts or stops get enable or disable at once.
---A node of the root that is moved under the top node, or under one of the top node's own nodes, stays when the root changes.
---The top node and the root cannot be moved.
---@param parent onlr.Node not the node itself, nor one under it
---@param index? integer
function Node:setParent(parent, index)
  check(self, "node:setParent")
  -- a destroyed node goes when the frame ends, with its branch: it cannot be taken out of it, nor can a node join it
  if self._destroyed then
    error("node:setParent: the node was destroyed", 2)
  end
  if not nodes.isNode(parent) or parent._gone or parent._destroyed then
    error("node:setParent takes a node that is in the tree, and not destroyed", 2)
  end
  if index ~= nil and (_G.type(index) ~= "number" or index ~= math.floor(index)) then
    error("node:setParent: index must be a whole number", 2)
  end
  local tree = require("onlr.library.tree")
  if self == tree.top or self == tree.root then
    error("the top node and the root cannot be moved", 2)
  end
  local up = parent
  while up do
    if up == self then
      error("a node cannot be moved under itself", 2)
    end
    up = up._parent
  end
  local old = self._parent
  local wasIn = inTree(self)
  if old then
    for i, child in ipairs(old._children) do
      if child == self then
        table.remove(old._children, i)
        break
      end
    end
  end
  nodes.attach(self, parent, index)
  local nowIn = inTree(self)
  if nowIn and not wasIn then
    life.enter(life.collect(self, {}), self)
  elseif wasIn then
    life.changed(self, true)
  end
end

---Marks the node and every node under it: their isDestroyed() is true from now on.
---They are destroyed when the frame ends: disable and destroy of their components are called, children first.
---The top node and the root are not destroyed: onlr.tree.loadRoot ends the root.
function Node:destroy()
  check(self, "node:destroy")
  local tree = require("onlr.library.tree")
  if self == tree.top or self == tree.root then
    error("the top node and the root are not destroyed: onlr.tree.loadRoot ends the root", 2)
  end
  if inTree(self) then
    life.destroy(self)
  else
    -- a node outside the tree marks every node under it too, as one in the tree does
    local function mark(n)
      n._destroyed = true
      for _, child in ipairs(n._children) do
        mark(child)
      end
    end
    mark(self)
  end
end

---Whether node:destroy() was called on the node or on one above it,
---so a component that holds the node knows that it is gone.
---@return boolean
---@pure
function Node:isDestroyed()
  return self._destroyed
end

-- The fields of a node's place, each a number that a script may set to anything.
local PLACE = { "posX", "posY", "rot", "sclX", "sclY" }

-- Raises an error that names the node and the field of its place that is no number.
local function checkPlace(n)
  for _, field in ipairs(PLACE) do
    if _G.type(n[field]) ~= "number" then
      error(("node %s: %s must be a number, not %s"):format(tostring(n.name), field, tostring(n[field])), 0)
    end
  end
end

-- The place in the world: a matrix of six numbers, from the node's place and its parent's (DESIGN 8.2).
-- It is worked out again only when the node's place, or its parent's matrix, differs from the one used last. A node with an onlr.anchor is
-- asked each time where its position counts from, which changes with the screen, the box that it is in and its own size (DESIGN 10).
local version = 0

local function world(n, stamp)
  if stamp and n._ws == stamp then
    return
  end
  local p = n._parent
  local pv = 0
  if p then
    world(p, stamp)
    pv = p._wv
  end
  local x, y, r, sx, sy = n.posX, n.posY, n.rot, n.sclX, n.sclY
  local anchor = n._anchor
  if anchor then
    checkPlace(n)
    local dx, dy = anchor:_offset()
    x, y = x + dx, y + dy
  end
  if x ~= n._px or y ~= n._py or r ~= n._pr or sx ~= n._psx or sy ~= n._psy or pv ~= n._ppv or n._wv == 0 then
    if _G.type(x) ~= "number" or _G.type(y) ~= "number" or _G.type(r) ~= "number" or _G.type(sx) ~= "number" or _G.type(sy) ~= "number" then
      checkPlace(n)
    end
    n._px, n._py, n._pr, n._psx, n._psy, n._ppv = x, y, r, sx, sy, pv
    local cos, sin = math.cos(r), math.sin(r)
    local a, b, c, d = cos * sx, sin * sx, -sin * sy, cos * sy
    if p then
      local pa, pb, pc, pd = p._a, p._b, p._c, p._d
      n._a, n._b = pa * a + pc * b, pb * a + pd * b
      n._c, n._d = pa * c + pc * d, pb * c + pd * d
      n._tx, n._ty = pa * x + pc * y + p._tx, pb * x + pd * y + p._ty
    else
      n._a, n._b, n._c, n._d, n._tx, n._ty = a, b, c, d, x, y
    end
    version = version + 1
    n._wv = version
  end
  n._ws = stamp
end

---The node's place in the world as a LÖVE transform, which the engine applies around its components' draw.
---@param stamp integer? the draw that asks, which works out each node once
---@return love.Transform
function Node:_drawTransform(stamp)
  world(self, stamp)
  local t = self._transform
  if not t then
    t = love.math.newTransform()
    self._transform = t
  end
  if self._tv ~= self._wv then
    t:setMatrix(self._a, self._c, 0, self._tx, self._b, self._d, 0, self._ty, 0, 0, 1, 0, 0, 0, 0, 1)
    self._tv = self._wv
  end
  return t
end

---The node's place in the world as six numbers: x and y of the x axis, x and y of the y axis, and the origin.
---@return number a, number b, number c, number d, number tx, number ty
function Node:_world()
  world(self)
  return self._a, self._b, self._c, self._d, self._tx, self._ty
end

---Turns a point of the node's space into the world's.
---@param x? number 0 when left out
---@param y? number 0 when left out
---@return number x, number y
---@pure
function Node:toWorld(x, y)
  if (x ~= nil and _G.type(x) ~= "number") or (y ~= nil and _G.type(y) ~= "number") then
    error("node:toWorld takes numbers x and y", 2)
  end
  world(self)
  x, y = x or 0, y or 0
  return self._a * x + self._c * y + self._tx, self._b * x + self._d * y + self._ty
end

---Turns a point of the world into the node's space. Under a scale of 0, on the node or one above it, many points of its space are
---one point of the world, and it gives the nearest to its place (DESIGN 7): its place itself under a scale of 0 on both axes.
---@param x number
---@param y number
---@return number x, number y
---@pure
function Node:toLocal(x, y)
  if _G.type(x) ~= "number" or _G.type(y) ~= "number" then
    error("node:toLocal takes numbers x and y", 2)
  end
  world(self)
  local a, b, c, d = self._a, self._b, self._c, self._d
  local det = a * d - b * c
  local dx, dy = x - self._tx, y - self._ty
  local size = a * a + b * b + c * c + d * d
  if math.abs(det) <= 1e-12 * size then
    -- the matrix flattens the space onto a line or a point: its pseudo-inverse, the transpose over the squared size, gives finite numbers
    if size == 0 then
      return 0, 0
    end
    return (a * dx + b * dy) / size, (c * dx + d * dy) / size
  end
  return (d * dx - c * dy) / det, (a * dy - b * dx) / det
end

---Moves the node to a point of the world, whatever its parents' places are.
---@param x number
---@param y number
function Node:setWorldPosition(x, y)
  if _G.type(x) ~= "number" or _G.type(y) ~= "number" then
    error("node:setWorldPosition takes numbers x and y", 2)
  end
  local parent = self._parent
  if parent then
    x, y = parent:toLocal(x, y)
  end
  local anchor = self._anchor
  if anchor then
    checkPlace(self)
    local dx, dy = anchor:_offset()
    x, y = x - dx, y - dy
  end
  self.posX, self.posY = x, y
end

nodes.Node = Node
return nodes
