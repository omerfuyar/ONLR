-- Creating, renaming and finding the open project's files (DESIGN 13.1, 13.7, 13.9, 13.10): new node files, graphs, tilesets and
-- scripts, renaming with reference updates, and queries over node files and assets.

local ecs = require("ecs")
local fs = require("fs")
local format = require("format")
local resolve = require("resolve")
local cache = require("projectfiles")
local edits = require("projectedits")
local absolute, makeFolder, writeFile, isNodeFile = cache.absolute, cache.makeFolder, cache.writeFile, cache.isNodeFile
local graphKind, graphType, walk, eachNodeFile = cache.graphKind, cache.graphType, cache.walk, cache.eachNodeFile
local refresh, getFile, tree = cache.refresh, cache.getFile, cache.tree
local forgetTypes, scanTypes, emitChanged, dropHistory = cache.forgetTypes, cache.scanTypes, cache.emitChanged, cache.dropHistory
local saveAll = cache.saveAll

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

local function newNodeFile(path, base)
  if not isNodeFile(path) then
    return false, "A node file is a Lua file in nodes/."
  elseif fs.info(absolute(path)) then
    return false, path .. " is there already."
  end
  local name = path:match("([^/]*)%.lua$")
  local data = { format = format.FORMAT, id = format.newId({}) }
  if base and base ~= "" then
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
  edits.addComponent(file, paths, free)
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

-- The node files whose nodes use a graph, which the Script workspace's node view offers (DESIGN 13.9).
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

return {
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
