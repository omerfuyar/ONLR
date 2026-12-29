-- onlr.tree: the top node, the root, which is the node that the game runs, and the tree (DESIGN 5 and 7).
-- The tree is the top node, which the manifest names and the game keeps, with all under it.
-- The root runs as the top node's last child, so the tree's order is the top node's own nodes, then the root's.
---@diagnostic disable: invisible -- the engine reads the fields of its nodes that a script does not see

local data = require("onlr.library.data")
local life = require("onlr.library.life")
local component = require("onlr.library.component")
local nodes = require("onlr.library.node")
local build = require("onlr.library.build")
local ahead = require("onlr.library.ahead")

---@class onlr.tree
---@field top onlr.Node the top node: the node of the manifest's topNode, or an empty node
---@field root onlr.Node the root: the node of the node file that was loaded last. nil while the top node loads.
---@field rootFile string the root's node file, such as "nodes/level1.lua": loadRoot of it starts the level again. nil while the top node loads.
local tree = {}

-- The node file that loadRoot asked for, which loads when the frame ends.
local nextRoot

-- The node file that Play this node names in place of the manifest's start node (DESIGN 12.1).
---@type string?
tree._startNode = nil

-- Walks the tree in its order, and stops when visit returns true.
local function walk(node, visit)
  if visit(node) then
    return true
  end
  for _, child in ipairs(node._children) do
    if walk(child, visit) then
      return true
    end
  end
  return false
end

local function makeRoot(path, index)
  local root = ahead.take(path) or build.file(path)
  ahead.used(path)
  nodes.attach(root, tree.top, index)
  tree.root, tree.rootFile = root, path
  life.enter(life.collect(root, {}))
end

---Loads the top node and the first root. onlr.loop.load calls it.
function tree._load()
  local manifest = data.manifest()
  local top
  if manifest.topNode then
    top = build.file(manifest.topNode)
  else
    top = nodes.new("")
  end
  tree.top = top
  life.top = top
  life.inherit(top)
  life.enter(life.collect(top, {}))
  local start = tree._startNode or manifest.startNode
  if type(start) ~= "string" then
    error("manifest.lua: startNode names no node file", 0)
  end
  if start == manifest.topNode then
    start = manifest.startNode
  end
  makeRoot(start)
  life.startWaiting()
end

---Ends the frame for the tree: takes out what was destroyed, loads a new root if a script asked for one,
---and calls start of the components that started to run. onlr.loop.endFrame calls it.
function tree._endFrame()
  life.takeOut(data)
  while nextRoot do
    local path = nextRoot
    nextRoot = nil
    local old = tree.root
    local index
    for i, child in ipairs(tree.top._children) do
      if child == old then
        index = i
      end
    end
    if old then
      life.finish(old, data)
    end
    tree.root, tree.rootFile = nil, nil
    makeRoot(path, index)
    -- a snapshot that onlr.save.restore put back sets the new root's nodes before they start (DESIGN 7.3)
    require("onlr.library.save")._rootLoaded()
    life.takeOut(data)
    data.collect()
  end
  life.startWaiting()
  ahead.update()
end

---Ends the root and loads another node file as the root, when the current frame ends.
---The new root takes the old one's place among the top node's children. The top node and its own nodes stay.
---@param path string a node file, such as "nodes/menu.lua"
function tree.loadRoot(path)
  life.guard("onlr.tree.loadRoot")
  if type(path) ~= "string" then
    error("onlr.tree.loadRoot takes a node file's path", 2)
  end
  if not data.texts[path] and not data.exists(path) then
    error("onlr.tree.loadRoot: " .. path .. ": no such file", 2)
  end
  nextRoot = path
end

---A node file that loads while the game runs, as onlr.tree.loadAhead gives it (DESIGN 7.5).
---@class onlr.LoadAhead
---@field package _job onlr.AheadJob
local LoadAhead = {}
LoadAhead.__index = LoadAhead

---Loads a node file's images, sounds and other files while the game runs, so onlr.tree.loadRoot or onlr.tree.spawn of it later
---does not stop the game to read them (DESIGN 7.5). They stay loaded until then, or until cancel.
---@param path string a node file, such as "nodes/forest.lua"
---@return onlr.LoadAhead
function tree.loadAhead(path)
  life.guard("onlr.tree.loadAhead")
  if type(path) ~= "string" then
    error("onlr.tree.loadAhead takes a node file's path", 2)
  end
  if not data.texts[path] and not data.exists(path) then
    error("onlr.tree.loadAhead: " .. path .. ": no such file", 2)
  end
  return setmetatable({ _job = ahead.start(path) }, LoadAhead)
end

---Whether every file is loaded.
---@return boolean
---@pure
function LoadAhead:isReady()
  return ahead.ready(self._job)
end

---How much is loaded, from 0 to 1.
---@return number
---@pure
function LoadAhead:getProgress()
  return ahead.progress(self._job)
end

---Stops the load and lets go of its files, when the game does not need them after all.
function LoadAhead:cancel()
  ahead.cancel(self._job)
end

---Gives the tree's first node of that name, in the tree's order.
---@param name string
---@return onlr.Node?
---@pure
function tree.find(name)
  if type(name) ~= "string" then
    error("onlr.tree.find takes a node's name, a text", 2)
  end
  local found
  walk(tree.top, function(node)
    if node.name == name then
      found = node
      return true
    end
  end)
  return found
end

---Gives a list of the tree's nodes of that name, in the tree's order.
---@param name string
---@return onlr.Node[]
---@pure
function tree.findAll(name)
  if type(name) ~= "string" then
    error("onlr.tree.findAll takes a node's name, a text", 2)
  end
  local found = {}
  walk(tree.top, function(node)
    if node.name == name then
      found[#found + 1] = node
    end
  end)
  return found
end

-- An empty tag, as a tag property set to None gives, is one that no node has (DESIGN 5).
local function tagName(tag, what)
  if type(tag) ~= "string" then
    error(what .. " takes a tag, a text such as \"enemy\"", 3)
  end
end

---Gives the tree's first node that has a tag, in the tree's order.
---@param tag string such as "enemy"
---@return onlr.Node?
---@pure
function tree.findByTag(tag)
  tagName(tag, "onlr.tree.findByTag")
  local found
  walk(tree.top, function(node)
    if node._tags and node:hasTag(tag) then
      found = node
      return true
    end
  end)
  return found
end

---Gives a list of the tree's nodes that have a tag, in the tree's order.
---@param tag string such as "enemy"
---@return onlr.Node[]
---@pure
function tree.findAllByTag(tag)
  tagName(tag, "onlr.tree.findAllByTag")
  local found = {}
  walk(tree.top, function(node)
    if node._tags and node:hasTag(tag) then
      found[#found + 1] = node
    end
  end)
  return found
end

local function checkComponentType(typeName, what)
  if type(typeName) ~= "string" then
    error(what .. " takes a component type's name, a text", 3)
  end
  local ok, conflict = component.isKnown(typeName)
  if not ok then
    error(conflict or component.unknown(typeName), 3)
  end
end

---Gives the tree's first component of a type, in the tree's order.
---@generic T
---@param type `T` a type's name, dots and all: "bump.world"
---@return T?
---@pure
function tree.findComponent(type)
  checkComponentType(type, "onlr.tree.findComponent")
  local found
  walk(tree.top, function(node)
    found = node._byType[type]
    return found ~= nil
  end)
  return found
end

---Gives a list of the tree's components of a type, in the tree's order.
---@generic T
---@param type `T`
---@return T[]
---@pure
function tree.findAllComponents(type)
  checkComponentType(type, "onlr.tree.findAllComponents")
  local found = {}
  walk(tree.top, function(node)
    local c = node._byType[type]
    if c then
      found[#found + 1] = c
    end
  end)
  return found
end

local function parentOf(parent, what)
  if parent == nil and tree.root == nil then
    error(what .. ": the root is not loaded yet, so give a parent, such as onlr.tree.top", 3)
  end
  parent = parent or tree.root
  if not nodes.isNode(parent) or parent._gone then
    error(what .. ": the parent is no node of the tree", 3)
  end
  return parent
end

---Makes an instance of a node file in the tree, and returns it (DESIGN 9).
---It exists at once: load and enable of its components are called before spawn returns.
---Their start is called when the frame ends, so it finds the values that the script sets after spawn.
---@param path string a node file, such as "nodes/coin.lua"
---@param x? number in its parent; the file's own when left out
---@param y? number
---@param parent? onlr.Node the root when left out
---@return onlr.Node
function tree.spawn(path, x, y, parent)
  life.guard("onlr.tree.spawn")
  if type(path) ~= "string" then
    error("onlr.tree.spawn takes a node file's path", 2)
  end
  if x ~= nil and type(x) ~= "number" then
    if nodes.isNode(x) then
      error("onlr.tree.spawn takes x and y before the parent: spawn(path, x, y, parent)", 2)
    end
    error("onlr.tree.spawn: x must be a number", 2)
  end
  if y ~= nil and type(y) ~= "number" then
    if nodes.isNode(y) then
      error("onlr.tree.spawn takes x and y before the parent: spawn(path, x, y, parent)", 2)
    end
    error("onlr.tree.spawn: y must be a number", 2)
  end
  parent = parentOf(parent, "onlr.tree.spawn")
  local node = ahead.take(path) or build.file(path)
  ahead.used(path)
  -- a spawned node is a scope of its own, whose nodes a save finds by their ids in its file (DESIGN 7.3)
  node._spawned = path
  node.posX, node.posY = x or node.posX, y or node.posY
  nodes.attach(node, parent)
  if nodes.inTree(node) then
    life.enter(life.collect(node, {}), node)
  end
  return node
end

---Makes an empty node, and returns it.
---@param name string
---@param parent? onlr.Node the root when left out
---@return onlr.Node
function tree.newNode(name, parent)
  life.guard("onlr.tree.newNode")
  if name ~= nil and type(name) ~= "string" then
    error("onlr.tree.newNode takes a node's name, a text", 2)
  end
  parent = parentOf(parent, "onlr.tree.newNode")
  local node = nodes.new(name)
  nodes.attach(node, parent)
  return node
end

return tree
