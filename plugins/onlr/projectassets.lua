-- Creating, renaming and finding the open project's files (DESIGN 13.1, 13.7, 13.9, 13.10): new node files, graphs, tilesets and
-- scripts, renaming with reference updates, and queries over node files and assets.

local ecs = require("ecs")
local fs = require("fs")
local format = require("format")
local history = require("history")
local cache = require("projectfiles")
local edits = require("projectedits")
local uses = require("projectuses")
local scripttemplates = require("scripttemplates")
local absolute, isNodeFile = cache.absolute, cache.isNodeFile
local graphKind, graphType, walk, eachNodeFile = cache.graphKind, cache.graphType, cache.walk, cache.eachNodeFile
local refresh, getFile, tree = cache.refresh, cache.getFile, cache.tree
local forgetTypes, scanTypes, emitChanged, dropHistory = cache.forgetTypes, cache.scanTypes, cache.emitChanged, cache.dropHistory
local saveAll = cache.saveAll

local LINES = 10 -- the most lines of scripts that a rename names, one by one, as still naming the file by its old name

-- Each of the four makers below makes a file with make, which writes it: a change's own (cache.edit), so an undo of the change takes the file
-- away, or makeFile for the files panel, which records what its New makes itself (DESIGN 13.6, 13.7).
---@alias onlr.editor.Make fun(path: string, text: string): boolean, string?

---@param make onlr.editor.Make
---@param path string
---@param base string? the node file that the new one is a variant of
local function newNodeFile(make, path, base)
  if not isNodeFile(path) then
    return false, "A node file is a Lua file in nodes/, the project's or a package's."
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
  return make(path, format.write(data, "node"))
end

-- Makes a graph, empty but for an ira-shader's output block, when the preview has told of its type (DESIGN 13.9).
---@param make onlr.editor.Make
---@param path string
local function newGraph(make, path)
  local kind = graphKind(path)
  if not kind then
    return false, "A graph is a Lua file in ira-scripts/ or ira-shaders/, the project's or a package's."
  elseif fs.info(absolute(path)) then
    return false, path .. " is there already."
  end
  local why = cache.typeRefused(path, { [path] = "file" })
  if why then
    return false, why
  end
  local data = { format = format.FORMAT, properties = {}, blocks = {} }
  local types = assert(cache.P).blockTypes
  if kind == "shader" and types and types["output.color"] then
    data.blocks[1] = { id = format.newId({}), type = "output.color", x = 480, y = 0 }
  end
  return make(path, format.write(data, "graph"))
end

-- Makes a tileset in tilesets/ (DESIGN 11.7, 13.10): of an image and its tiles' size, margin and spacing when they are given, as the
-- palette's New tileset gives them, else tiles of 16 pixels of an image that its author names in a code editor.
---@param make onlr.editor.Make
---@param path string
---@param settings table?
local function newTileset(make, path, settings)
  local inner = path:match("^packages/[%w_]+/(.*)$") or path
  if not inner:match("^tilesets/.+%.lua$") then
    return false, "A tileset is a Lua file in tilesets/, the project's or a package's."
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
  return make(path, text)
end

---@param make onlr.editor.Make
---@param path string
---@param template string? the path of the project's template that it starts from; ONLR's own when left out
local function newScript(make, path, template)
  local inner = path:match("^packages/[%w_]+/(.*)$") or path
  if not inner:match("^components/.+%.lua$") then
    return false, "A script is a Lua file in components/, the project's or a package's."
  elseif fs.info(absolute(path)) then
    return false, path .. " is there already."
  end
  local why = cache.typeRefused(path, { [path] = "file" })
  if why then
    return false, why
  end
  local text, missing = scripttemplates.text(path, template)
  if not text then
    return false, missing
  end
  return make(path, text)
end

-- Makes a file with one of the makers above as a change of its own (DESIGN 13.6).
---@param label string what the change is, such as "New variant"
---@param maker fun(make: onlr.editor.Make, path: string, settings: any): boolean, string?
---@param path string
---@param settings any
---@return boolean ok
---@return string? why
local function newFile(label, maker, path, settings)
  local ok, why
  cache.edit(label, function(_, _, make)
    ok, why = maker(make, path, settings)
  end)
  return ok, why
end

-- Makes a script or an ira-script for a component of its own and adds it to nodes, as one change, as Add component's New Lua script and New
-- ira-script do (DESIGN 13.4): named from what was typed, in small letters with _, script when nothing was, and a number after it when the
-- name is taken, or is a word of Lua (6.1).
---@param kind "script"|"graph"
---@param name string? what was typed
---@param template string? the path of the project's template that a script starts from
---@return string? path the file made, or nil
---@return string? why it was not
local function newComponent(kind, name, file, paths, template)
  local base = (name or ""):lower():gsub("[^%w_]+", "_"):gsub("^_+", ""):gsub("_+$", "")
  base = base == "" and "script" or base:match("^%d") and ("script_" .. base) or base
  local folder = kind == "graph" and "ira-scripts/" or "components/"
  local function taken(candidate)
    local path = folder .. candidate .. ".lua"
    return fs.info(absolute(path)) or cache.typeRefused(path, { [path] = "file" }) or (cache.P and cache.P.types[candidate] ~= nil)
  end
  local free, number = base, 1
  while taken(free) do
    number = number + 1
    free = base .. "_" .. number
  end
  local path = folder .. free .. ".lua"
  local ok, why
  edits.addComponent(file, paths, free, function(make)
    ok, why = (kind == "graph" and newGraph or newScript)(make, path, template)
    -- the type is known before the nodes get it
    scanTypes()
    return ok
  end)
  return ok and path or nil, why
end

-- Files: renaming, moving and deleting (DESIGN 13.7)

-- What a rename of one path to another did in a change, by the change's key (renames), and its two paths, for its undo and its redo
local function turnKey(from, to)
  return from .. "\n" .. to
end

-- Renames a file or a folder, and changes what names it in every data file. No record is dropped: the rename is a record too, the files
-- panel's or renameAsChange's, whose undo renames back before an older one is undone. An undo and a redo come through here too, with the key of
-- their change, and give each data file the very text that it had: its names alone do not tell which of them the rename changed, as a node may have
-- named the new path before it, such as a script that is gone (DESIGN 13.6).
---@param from string
---@param to string
---@param change any the key of the change that it is part of: the files panel's number of it, or a table of its own
---@return boolean ok
---@return string? message
local function renameFile(from, to, change)
  local p = assert(cache.P)
  if fs.info(absolute(to)) then
    return false, to .. " is there already."
  end
  local function moves(path)
    return path == from or path:sub(1, #from + 1) == from .. "/"
  end
  local function after(path)
    return moves(path) and to .. path:sub(#from + 1) or path
  end
  local done = p.renames[change] or {}
  local turns, info = done[turnKey(from, to)], fs.info(absolute(from))
  -- an undo gives back what was there, so only a new rename is refused
  if info and not turns then
    local coming = { [to] = info.type }
    if info.type == "folder" then
      walk(from, function(path)
        coming[after(path)] = "file"
      end, function(path)
        coming[after(path)] = "folder"
      end)
    end
    local why = cache.typeRefused(to, coming, from)
    if why then
      return false, why
    end
  end
  -- Every file with changes is saved first, but for those that a person wrote, whose save asks: they keep their changes in the editor. So an undo of
  -- a rename, which renames back through here, never fails for an answer (DESIGN 13.7).
  if not saveAll(nil, true) then
    return false, "The project is not saved."
  end
  local leaving = {}
  for path, file in pairs(p.files) do
    local now = after(path)
    if moves(path) and file.dirty and not (cache.isEditorsFile(now) and cache.kindOf(now) == file.kind) then
      -- the editor holds it no more, as a node file that leaves nodes/
      leaving[#leaving + 1] = file
    end
  end
  if #leaving > 0 then
    local saved, why = saveAll(leaving)
    if not saved then
      return false, why or "The project is not saved."
    end
  end
  -- the types are those on disk now, as an undo before this one may have brought a script back
  scanTypes()
  local names = uses.namesOf(from)
  -- fs makes the folders above the new path
  local ok, err = fs.move(absolute(from), absolute(to))
  if not ok then
    return false, err
  end
  -- The files that moved are read again under their new paths, and what was kept of a file that had such a path before is let go.
  local moved, before = {}, {}
  for path in pairs(p.files) do
    if moves(path) then
      moved[#moved + 1] = path
    elseif path == to or path:sub(1, #to + 1) == to .. "/" then
      before[#before + 1] = path
    end
  end
  for _, path in ipairs(before) do
    if not p.files[path].missing then
      dropHistory(path)
    end
    p.files[path] = nil
  end
  for _, path in ipairs(moved) do
    local now = after(path)
    -- its records are tagged with the name that it had when each was made
    local names = p.formerNames[path] or {}
    names[path], names[now] = true, nil
    p.formerNames[path], p.formerNames[now] = nil, names
    local was = p.files[path]
    p.files[path] = nil
    local file = getFile(now)
    if file then
      file.kept = was.kept
      if was.dirty and was.kind == file.kind then
        file.data = was.data
        refresh(file)
      end
    end
    if was.recovered then
      fs.remove(absolute(cache.RECOVERY .. path))
    end
  end
  p.nodeFiles = nil
  -- a choice after the rename is a record of its own
  p.last, p.joinable = nil, nil
  scanTypes()
  local changed, unsaved, back = {}, {}, {}
  local files, made = uses.rename(names, to, turns)
  for _, file in ipairs(files) do
    changed[#changed + 1] = file.path
    if not file.kept then
      unsaved[#unsaved + 1] = file
    end
  end
  for path, turn in pairs(made) do
    local moved = path == to or path:sub(1, #to + 1) == to .. "/"
    back[moved and from .. path:sub(#to + 1) or path] = { was = turn.now, now = turn.was }
  end
  done[turnKey(from, to)], done[turnKey(to, from)], p.renames[change] = made, back, done
  forgetTypes(p)
  if p.chosen.file and (p.chosen.file == from or p.chosen.file:sub(1, #from + 1) == from .. "/") then
    p.chosen = { file = to .. p.chosen.file:sub(#from + 1), paths = p.chosen.paths }
  end
  -- the panels follow the file before anything else happens, as a panel of a file that is gone would ask for it at the save
  ecs.event.emit("onlr.renamed", { from = from, to = to })
  saveAll(unsaved)
  emitChanged(changed, true)
  ecs.event.emit("onlr.types")
  -- a script is its author's, so the editor changes none, and says which lines still name the file as it was, each a link of the console's
  local left = uses.inScripts(names)
  for i = 1, math.min(#left, LINES) do
    cache.say(("%s:%d still names %s, which is %s now."):format(left[i].file, left[i].line, from, to), nil, "warn")
  end
  if #left > LINES then
    cache.say(("%d more lines of scripts still name %s, which is %s now."):format(#left - LINES, from, to), nil, "warn")
  end
  return true
end

-- Renames a file as a change of its own, for a script or an agent; what the files panel renames is the panel's to record.
---@return boolean ok
---@return string? message
local function renameAsChange(from, to)
  local change = {}
  local ok, why = renameFile(from, to, change)
  if not ok then
    return false, why
  end
  local function step(a, b)
    return function()
      local done, problem = renameFile(a, b, change)
      if not done then
        error(problem, 0)
      end
    end
  end
  history.push(assert(cache.P).history, ("Rename %s to %s"):format(from, to), "", {}, step(to, from), step(from, to), nil)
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

-- The node files whose nodes, their instances' among them, have a component of one of some types, such as the grids that the Tile workspace's
-- node view lists (DESIGN 13.10).
---@param ... string the types
---@return string[]
local function nodeFilesWith(...)
  local list, types = {}, { ... }
  local function has(node)
    for _, name in ipairs(types) do
      if node.components[name] then
        return true
      end
    end
    return false
  end
  for _, file in ipairs(nodeFiles()) do
    for _, node in ipairs(tree(file).order or {}) do
      if has(node) then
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

return {
  makeFile = cache.makeFile,
  newFile = newFile,
  newNodeFile = newNodeFile,
  newGraph = newGraph,
  newTileset = newTileset,
  newScript = newScript,
  newComponent = newComponent,
  renameFile = renameFile,
  renameAsChange = renameAsChange,
  followPanel = cache.followPanel,
  nodeFiles = nodeFiles,
  filesEnding = filesEnding,
  nodeFilesUsing = nodeFilesUsing,
  nodeFilesWith = nodeFilesWith,
  holderOf = holderOf,
}
