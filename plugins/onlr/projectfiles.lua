-- The open project's files (DESIGN 13.1): the project that is open, the files that the editor holds of it, read, written and saved,
-- their history, the copies that recovery keeps, the editor's settings for the project and the watch of its folder. The other parts of
-- the project, project.lua, projectedits.lua and projectpackages.lua, build on it, and it requires none of them.

local ecs = require("ecs")
local fs = require("fs")
local paths = require("paths")
local format = require("format")
local resolve = require("resolve")
local history = require("history")
-- the order that a node's components run in, by the engine's own rule, from ONLR's engine beside the plugin (DESIGN 13.1)
local order = assert(loadfile(ecs.plugin.folder .. "../../packages/onlr/library/order.lua"))()

---A data file of the project, as the editor holds it.
---@class onlr.editor.File
---@field path string its path in the project, such as "nodes/level.lua"
---@field kind "node"|"manifest"|"graph"|"tileset"
---@field data table? its table. Nil when the file does not load
---@field error string? why it does not load
---@field disk string? the file's text on disk, as the editor last read or wrote it
---@field saved string? what the editor writes for the table on disk
---@field dirty boolean it has changes that are not saved
---@field handwritten boolean a person wrote its text, so a save asks first (DESIGN 4.2)
---@field kept true? the user answered that save with Keep the file, so a rename does not ask again (DESIGN 13.7)
---@field text string? its table as the editor writes it now, made again at each change; nil when it does not load
---@field missing boolean? the project has no such file
---@field recovered string? the text of its copy in .onlr/recovery/, while it has changes that are not saved (DESIGN 13.6)

---A change that can be undone: the texts of the files that it changed, before and after, as the editor writes them, and the
---chosen nodes, before and after, when it chose nodes (DESIGN 13.6). Lua keeps one copy of each text, however many hold it.
---@class onlr.editor.Record
---@field label string
---@field files table<string, {before: string?, after: string?}>
---@field chosen {before: onlr.editor.Chosen, after: onlr.editor.Chosen}?
---@field shows string? the file that the change was made in, which its undo and redo show (DESIGN 13.6)

---@class onlr.editor.Chosen
---@field file string?
---@field paths string[]
---@field n integer? the number of the choice, counted from the project's opening

---The texts of the data files before and after a rename, by the path that each has once it is done.
---@alias onlr.editor.Turns table<string, { was: string, now: string }>

---@class onlr.editor.Project
---@field folder string the project's folder, ending with a slash
---@field files table<string, onlr.editor.File>
---@field history history.history OpenECS-std's history of the project, which every record goes to (DESIGN 13.6)
---@field last onlr.editor.Record? the record pushed last, while no undo or redo came after it
---@field chosen onlr.editor.Chosen
---@field choices integer? how many choices were made
---@field joinable onlr.editor.Record? the change just made, which a choice that follows it in the same frame joins
---@field tool "move"|"turn"|"scale"|"shape"
---@field settings table what the editor keeps for the project in .onlr/
---@field space table the names that components can hold
---@field typeNames string[]
---@field typeFiles table<string, string>
---@field types table<string, table> what the preview answered of each type
---@field answered table<string, boolean> the types that the preview answered since they last changed; the others are asked again
---@field shaders table<string, table> what the preview answered of each shader, by its path (DESIGN 12.5)
---@field texts table<string, string>? the ids that the game's translator knows, each with its text (DESIGN 7.4)
---@field blockTypes table<string, table>? what the preview answered of the types of blocks, by their names, such as math.add (DESIGN 12.5)
---@field trees table<string, onlr.editor.Tree> the trees made since their files last changed
---@field nodeFiles string[]? the paths of the node files, in order, until a file under nodes/ comes or goes
---@field formerNames table<string, table<string, true>> the names that a renamed file had before, by the name that it has now (DESIGN 13.6)
---@field renames table<any, table<string, onlr.editor.Turns>> what each rename did, by the change that it is part of and its two paths, for its undo and its redo (DESIGN 13.6)
---@field aside table<integer, table<string, onlr.editor.File>> the files that each change of the files panel's took away, by their paths, as the editor held them (DESIGN 13.6)
---@field watch fs.watch? the watch of the project's folder and the folders in it
---@field gone true? the project's folder is gone, and the project closes
---@field touch (fun(path: string))?

---The open project, which the other parts of the project read and project.lua opens and closes, and what this file gives them.
---@class onlr.editor.Cache
---@field P onlr.editor.Project? the open project
local cache = {}

ecs.event.declare("opened", "A project opened")
ecs.event.declare("closed", "The project closed")
ecs.event.declare("changed", "Node files or graphs changed, by an edit, an undo or a redo")
ecs.event.declare("chosen", "The chosen nodes changed")
ecs.event.declare("tool", "The node view's tool changed")
ecs.event.declare("types", "The project's component types changed")
ecs.event.declare("texts", "The texts that the game's translator knows changed")
ecs.event.declare("packages", "A package came into the project, went or was updated (DESIGN 11.2)")
ecs.event.declare("restartPreview", "The preview must start again, as it loads the packages' types when it starts (DESIGN 12.5)")
ecs.event.declare("saved", "Node files were saved")
ecs.event.declare("disk", "A file of the project changed on disk")
ecs.event.declare("said", "The project has a line for the console")
ecs.event.declare("settings", "A setting of the project changed")
ecs.event.declare("renamed", "A file of the project was renamed")
ecs.event.declare("picking", "A row of the inspector started or ended picking a node")

-- A line for the console, with links to what it names; one that says what went wrong is a warning.
---@param text string
---@param targets onlr.editor.Target[]? as links.lua takes them
---@param level "info"|"warn"|nil "info" when nil
local function say(text, targets, level)
  -- a headless run has no console panel, so its line goes to the log
  if ecs.app.isHeadless() then
    return ecs.log[level or "info"](text)
  end
  ecs.event.emit("onlr.said", { text = text, targets = targets, level = level or "info" })
end

local function absolute(path)
  return assert(cache.P).folder .. path
end

local closeGone -- below, with forget

-- Whether the project's folder is still there. Once it is gone, moved or deleted outside the editor, the editor writes nothing into it, so
-- it makes none of its folders again, and the project closes (DESIGN 13.2).
local function there()
  local p = assert(cache.P)
  if fs.info(p.folder) then
    return true
  end
  if not p.gone then
    p.gone = true
    ecs.timer.start(0, false, function()
      if cache.P == p then
        closeGone()
      end
    end)
  end
  return false
end

-- Makes a folder of the project, and the folders above it, while the project's folder is there.
local function makeFolder(path)
  return there() and fs.makeFolder(absolute(path))
end

-- Writes a file of the project, while the project's folder is there.
---@return boolean ok
---@return string? message
local function writeFile(path, text)
  if not there() then
    return false, "The project's folder is gone."
  end
  return format.writeFile(absolute(path), text)
end

-- The folder that a file from outside the project is copied into, by its kind (DESIGN 13.4).
local KIND_FOLDERS = {
  png = "images/", jpg = "images/", jpeg = "images/", bmp = "images/", tga = "images/", aseprite = "images/", ase = "images/",
  ogg = "sounds/", wav = "sounds/", mp3 = "sounds/", flac = "sounds/",
  ttf = "fonts/", otf = "fonts/", fnt = "fonts/",
}

local function contents(path)
  return (fs.read(path))
end

-- A path with / for \\, and without the . and .. that it passes through, so a path that leaves the project is not taken for one in it.
local normal = paths.normal

-- A path's place in the project, from its folder: a path in the project as it is, and a file from outside it copied in,
-- into a folder by its kind, after asking, since a game reads only its own folder (DESIGN 3.1). nil when the user declines,
-- or the copy fails.
local function bringIn(path)
  path = normal(path)
  local folder = normal(assert(cache.P).folder) .. "/"
  if not path:match("^/") and not path:match("^%a:/") then
    return path
  elseif fs.isInside(path, folder) then
    return path:sub(#folder + 1)
  end
  local name = path:match("([^/]+)$")
  local info = name and fs.info(path)
  if not info or info.type ~= "file" then
    say(path .. " is not a file.")
    return nil
  end
  local dir = KIND_FOLDERS[(name:match("%.(%w+)$") or ""):lower()] or ""
  local base, ending = name:match("^(.+)(%.[^.]*)$")
  base, ending = base or name, base and ending or ""
  local to, n = dir .. name, 1
  local bytes = contents(path)
  while fs.info(absolute(to)) do
    -- the same file is there already: it is used
    if contents(absolute(to)) == bytes then
      say(("%s is in the project already, as %s"):format(path, to))
      return to
    end
    n = n + 1
    to = ("%s%s %d%s"):format(dir, base, n, ending)
  end
  local answer = ecs.dialog.showMessage("Copy into the project",
    ("%s is outside the project, and a game reads only its own folder. Copy it into the project as %s?"):format(path, to), { "Copy", "Cancel" })
  if answer ~= 1 then
    return nil
  end
  local ok, why = fs.copy(path, absolute(to))
  if not ok then
    say(("%s could not be copied: %s"):format(path, tostring(why)))
    return nil
  end
  say(("%s is copied into the project as %s"):format(path, to))
  return to
end

local function isNodeFile(path)
  -- a package's nodes/ holds node files as the project's does (DESIGN 11.2), as its tilesets/ holds tilesets
  local inner = path:match("^packages/[%w_]+/(.*)$") or path
  return inner:match("^nodes/.+%.lua$") ~= nil
end

-- A tileset, a data file in tilesets/, the project's or a package's, as a graph is in its folder (DESIGN 3.1, 11.7, 13.10).
local function isTilesetFile(path)
  local inner = path:match("^packages/[%w_]+/(.*)$") or path
  return inner:match("^tilesets/.+%.lua$") ~= nil
end

-- A graph's kind by its folder (DESIGN 6.8, 11.2): "script" in ira-scripts/, "shader" in ira-shaders/, the project's or a package's,
-- packages/bump/ira-scripts/, or nil for another file.
local function graphKind(path)
  local inner = path:match("^packages/[%w_]+/(.*)$") or path
  if inner:match("^ira%-scripts/.+%.lua$") then
    return "script"
  elseif inner:match("^ira%-shaders/.+%.lua$") then
    return "shader"
  end
end

-- The component type of an ira-script's file, as the engine names it: door for ira-scripts/door.lua, bump.door for
-- packages/bump/ira-scripts/door.lua (DESIGN 6.8, 11.2); nil for another file.
local function graphType(path)
  local package, inner = path:match("^packages/([%w_]+)/ira%-scripts/(.+)%.lua$")
  if package then
    return package .. "." .. inner:gsub("/", ".")
  end
  local own = path:match("^ira%-scripts/(.+)%.lua$")
  return own and (own:gsub("/", "."))
end

-- The files that the editor reads, writes and keeps a history of: the manifest, the node files, the graphs and the tilesets (DESIGN 4, 13.6).
local function isEditorsFile(path)
  return path == "manifest.lua" or isNodeFile(path) or graphKind(path) ~= nil or isTilesetFile(path)
end

-- Every file under a folder of the project, apart from what starts with a dot.
local function walk(dir, visit, folders)
  for _, entry in ipairs(format.list(absolute(dir))) do
    if entry.name:sub(1, 1) ~= "." then
      local path = dir == "" and entry.name or (dir .. "/" .. entry.name)
      if entry.type == "folder" then
        if folders then
          folders(path)
        end
        walk(path, visit, folders)
      else
        visit(path)
      end
    end
  end
end

-- Every node file of the project: those of nodes/ and of each package's nodes/ (DESIGN 3.1, 11.2).
local function eachNodeFile(visit)
  local function each(path)
    if isNodeFile(path) then
      visit(path)
    end
  end
  walk("nodes", each)
  for _, entry in ipairs(format.list(absolute("packages"))) do
    if entry.type == "folder" and entry.name:sub(1, 1) ~= "." then
      walk("packages/" .. entry.name .. "/nodes", each)
    end
  end
end

-- Files

-- Writes a file's table again, after a change: its text, kept for the history and the preview, and whether it is saved.
local function refresh(file)
  file.text = file.data and format.write(file.data, file.kind) or nil
  file.dirty = file.text ~= nil and file.text ~= file.saved
end

-- Gives one of two nodes that share an id a new one (DESIGN 4.2).
local function fixIds(file)
  local taken, twice = {}, {}
  local function entry(e)
    if type(e) ~= "table" then
      return
    end
    if type(e.id) == "string" then
      if taken[e.id] then
        twice[#twice + 1] = e
      end
      taken[e.id] = true
    end
    for _, child in ipairs(type(e.children) == "table" and e.children or {}) do
      entry(child)
    end
    if type(e.instance) == "table" and type(e.instance.changes) == "table" then
      for _, change in pairs(e.instance.changes) do
        for _, child in ipairs(type(change) == "table" and type(change.children) == "table" and change.children or {}) do
          entry(child)
        end
      end
    end
  end
  entry(file.data)
  for _, e in ipairs(twice) do
    local old = e.id
    e.id = format.newId(taken)
    taken[e.id] = true
    say(("%s: the id %s was there twice, so one node is now %s"):format(file.path, old, e.id),
      { { node = { file = file.path, id = e.id, name = type(e.name) == "string" and e.name or nil }, tooltip = "Select the node with the new id" } }, "warn")
  end
end

-- A file of the editor's by its kind, which its path tells (DESIGN 4.1).
local function kindOf(path)
  return path == "manifest.lua" and "manifest" or graphKind(path) and "graph" or isTilesetFile(path) and "tileset" or "node"
end

local function readFile(path)
  local kind = kindOf(path)
  ---@type onlr.editor.File
  local file = { path = path, kind = kind, dirty = false, handwritten = false }
  -- fs is not asked to read a file that is not there, as it would warn of it in the console: the file's own error says so where it is shown
  local text = fs.info(absolute(path)) and format.readFile(absolute(path))
  if not text then
    file.error = path .. ": no such file"
    file.missing = true
    return file
  end
  file.disk = text
  local data, err = format.read(text, path)
  if not data then
    -- git's marks are no mistake in the file, and the Git panel is where they go (DESIGN 4.4)
    file.error = ("\n" .. text):find("\n<<<<<<< ", 1, true) and path .. " has a conflict from git: resolve it in the Git panel." or err
    return file
  end
  file.data = data
  file.saved = format.write(data, kind)
  file.handwritten = format.handwritten(text, file.saved)
  if kind == "node" then
    fixIds(file)
  end
  refresh(file)
  return file
end

---@return onlr.editor.File?
local function getFile(path)
  if not cache.P then
    return nil
  end
  local file = cache.P.files[path]
  if not file and isEditorsFile(path) then
    file = readFile(path)
    cache.P.files[path] = file
  end
  return file
end

---@type onlr.editor.Source
local source = {
  file = function(path)
    local file = getFile(path)
    if not file then
      return nil, path .. ": not a node file"
    end
    return file.data, file.error
  end,
  space = {},
  properties = function(typeName)
    local info = cache.P and cache.P.types[typeName]
    return info and info.properties
  end,
}

-- Forgets the trees that are made of any of the files, so they are made again when next asked, but those of kept, which an edit
-- changed in place.
---@param paths string[]
---@param kept table<string, boolean>?
local function dropTrees(paths, kept)
  local p = assert(cache.P)
  for key, t in pairs(p.trees) do
    for _, path in ipairs(kept and kept[key] and {} or paths) do
      if key == path or t.files[path] then
        p.trees[key] = nil
        break
      end
    end
  end
end

local function tree(path)
  local p = assert(cache.P)
  local t = p.trees[path]
  if not t then
    t = resolve.tree(path, source)
    p.trees[path] = t
  end
  return t
end

-- Component types

-- The types of a node's components in the order that the game runs them in, which the inspector shows (DESIGN 5), so far as the preview
-- answered the types' needs.
---@param components table<string, any> by their types' names
---@param first string[]? the node's componentOrder
---@return string[]
local function ordered(components, first)
  local names = {}
  for name in pairs(components) do
    names[#names + 1] = name
  end
  return order.of(names, first, function(name)
    local info = cache.P and cache.P.types[name]
    return info and info.needs
  end)
end

-- What the preview answered of the types may be old, as after a script changed: each is asked again, and the old answer stays
-- until the new one comes, so the inspector keeps its rows instead of showing them without their kinds for a moment (DESIGN 12.5).
local function forgetTypes(p)
  p.answered = {}
end

local function scanTypes()
  local p = assert(cache.P)
  local space, names, files = {}, {}, {}
  -- graphs: an ira-script's folder, read into the same names as components/, as the engine reads it (DESIGN 6.1, 6.8): files only,
  -- and a name that a script already has stays the script's, which the engine refuses with an error
  local function scan(dir, into, prefix, graphs)
    -- a project need not have the folder, as one without graphs has no ira-scripts/, so fs is not asked to list it and warn
    local listed = format.list(absolute(dir))
    for _, entry in ipairs(listed) do
      local name = entry.name:match("^(.*)%.lua$")
      if entry.type == "file" and name and format.isName(name) then
        if into[name] == nil then
          into[name] = true
          names[#names + 1] = prefix .. name
          files[prefix .. name] = dir .. "/" .. entry.name
        end
      elseif entry.type == "folder" and format.isName(entry.name) then
        if not graphs and fs.info(absolute(dir .. "/" .. entry.name .. "/init.lua")) then
          into[entry.name] = true
          names[#names + 1] = prefix .. entry.name
          files[prefix .. entry.name] = dir .. "/" .. entry.name .. "/init.lua"
        elseif into[entry.name] == nil or type(into[entry.name]) == "table" then
          into[entry.name] = into[entry.name] or {}
          scan(dir .. "/" .. entry.name, into[entry.name], prefix .. entry.name .. ".", graphs)
        end
      end
    end
  end
  scan("components", space, "")
  scan("ira-scripts", space, "", true)
  -- a package's components/ and ira-scripts/, beside each other, in one space of its name, as the engine reads them (DESIGN 11.2)
  for _, entry in ipairs(format.list(absolute("packages"))) do
    local dir = "packages/" .. entry.name
    if entry.type == "folder" and format.isName(entry.name) and space[entry.name] == nil
      and (fs.info(absolute(dir .. "/components")) or fs.info(absolute(dir .. "/ira-scripts"))) then
      space[entry.name] = {}
      scan(dir .. "/components", space[entry.name], entry.name .. ".")
      scan(dir .. "/ira-scripts", space[entry.name], entry.name .. ".", true)
    end
  end
  table.sort(names)
  local changed = not format.same(names, p.typeNames)
  p.space, p.typeNames, p.typeFiles = space, names, files
  source.space = space
  p.trees = {}
  if changed then
    -- A definition of node.components, so a code editor knows what node.components.player is (DESIGN 4.3).
    local lines = { "---@meta", "-- The project's component types. The editor writes this file.", "", "---@class onlr.Components" }
    local function fields(t, prefix)
      local keys = {}
      for key in pairs(t) do
        keys[#keys + 1] = key
      end
      table.sort(keys)
      local parts = {}
      for _, key in ipairs(keys) do
        if t[key] == true then
          parts[#parts + 1] = ("%s: %s?"):format(key, prefix .. key)
        else
          parts[#parts + 1] = ("%s: {%s}"):format(key, fields(t[key], prefix .. key .. "."))
        end
      end
      return table.concat(parts, ", "), keys
    end
    local _, keys = fields(space, "")
    for _, key in ipairs(keys) do
      if key ~= "onlr" then
        if space[key] == true then
          lines[#lines + 1] = ("---@field %s %s?"):format(key, key)
        else
          lines[#lines + 1] = ("---@field %s {%s}"):format(key, (fields(space[key], key .. ".")))
        end
      end
    end
    makeFolder(".onlr")
    writeFile(".onlr/components.lua", table.concat(lines, "\n") .. "\n")
  end
  return changed
end

-- Why files and folders cannot come to the project's folder as component types, or nil: a part of the path that the user names is no name in Lua, or
-- another script, ira-script, folder or package has the name, when the engine refuses both (DESIGN 6.1). What is beside a script's init.lua is the
-- script's own, such as a module, and no type (3.1).
---@param to string the path that the user names
---@param coming table<string, string> what comes, "file" or "folder" by its path: at that path, and for a folder what is in it
---@param from string? what a rename takes away for it
---@return string? why
local function typeRefused(to, coming, from)
  -- what is at a path once the change is made
  local function at(path)
    local leaves = from and (path == from or path:sub(1, #from + 1) == from .. "/")
    local info = not leaves and fs.info(absolute(path)) or nil
    return coming[path] or info and info.type
  end
  -- a package's types are in a space of its name
  local function hasTypes(package)
    return at("packages/" .. package .. "/components") or at("packages/" .. package .. "/ira-scripts")
  end
  -- what else than a path has a name in the components/ and ira-scripts/ of a place, "" or a package's folder: a file, or a folder when asked for
  local function holder(place, name, path, folders)
    local script, graph = place .. "components/" .. name, place .. "ira-scripts/" .. name
    for _, file in ipairs({ script .. ".lua", script .. "/init.lua", graph .. ".lua" }) do
      if file ~= path and at(file) == "file" then
        return file
      end
    end
    for _, folder in ipairs(folders and { script, graph } or {}) do
      if folder .. "/init.lua" ~= path and at(folder) == "folder" then
        return "The folder " .. folder .. "/"
      end
    end
  end
  local function taken(held, name)
    return held and ("%s has the name %s already."):format(held, (name:gsub("/", "."))) or nil
  end
  local function refused(path, kind)
    local package = kind == "folder" and path:match("^packages/([^/]+)$")
    if package then
      return hasTypes(package) and taken(holder("", package, path, true), package) or nil
    end
    local place = path:match("^packages/[^/]+/") or ""
    local dir, inner = path:sub(#place + 1):match("^([^/]+)/(.+)$")
    if inner and kind == "file" then
      inner = inner:match("^(.+)%.lua$")
      inner = inner and dir == "components" and inner:gsub("(.)/init$", "%1") or inner
    end
    if not inner or dir ~= "components" and dir ~= "ira-scripts" then
      return nil
    end
    local name
    for part in inner:gmatch("[^/]+") do
      if not format.isName(part) then
        -- a file of a folder that moves is no more a type than before
        return path == to and (part:match("^[%a_][%w_]*$") and ("%s is a word of Lua, so it cannot be a component's name."):format(part)
          or ("%s cannot be a component's name: it takes letters, digits and _, and no digit first."):format(part)) or nil
      end
      name = name and name .. "/" .. part or part
      local whole = kind == "file" and name == inner
      if not whole and dir == "components" and at(place .. "components/" .. name .. "/init.lua") then
        return nil
      end
      local held = holder(place, name, path, whole) or place == "" and name == part and hasTypes(part) and "The package " .. part
      if held then
        return taken(held, place:gsub("^packages/", "") .. name)
      end
    end
  end
  local paths = {}
  for path in pairs(coming) do
    paths[#paths + 1] = path
  end
  table.sort(paths)
  for _, path in ipairs(paths) do
    local why = refused(path, coming[path])
    if why then
      return why
    end
  end
end

-- The history

-- Tells that files changed: their texts are written again, unless fresh says an edit did it, and only the trees made of them
-- are made again. An undo or a redo names the file that its change was made in as shows, which a panel opens when none shows it, and
-- tells with made that the change made that file (DESIGN 13.6).
local function emitChanged(paths, history, fresh, kept, shows, made)
  local p = assert(cache.P)
  for _, path in ipairs(paths) do
    local file = p.files[path]
    if file and not fresh then
      refresh(file)
    end
  end
  dropTrees(paths, kept)
  ecs.event.emit("onlr.changed", { files = paths, history = history or false, shows = shows, made = made or false })
end

-- Takes out of the history every record that changed a file, when the file goes back to what is on disk (DESIGN 13.6). A record's
-- tags are the paths of the files that it changed, as they were then, so the records under the file's names before a rename go too.
local function dropHistory(path)
  local p = assert(cache.P)
  local names = p.formerNames[path] or {}
  p.formerNames[path] = nil
  history.drop(p.history, path)
  for name in pairs(names) do
    history.drop(p.history, name)
  end
end

-- Writes a new file of the project, a node file, a graph, a tileset or a script, and reads it as the editor reads it.
---@return boolean ok
---@return string? why
local function writeNew(path, text)
  local p = assert(cache.P)
  local folder = path:match("^(.*)/[^/]*$")
  if folder then
    makeFolder(folder)
  end
  local ok, why = writeFile(path, text)
  if not ok then
    return false, ("%s is not made: %s"):format(path, tostring(why))
  end
  -- what was kept of a file that had this path before is let go
  p.files[path], p.nodeFiles = nil, nil
  getFile(path)
  return true
end

-- Makes a file that no record of ONLR's holds: the files panel records what its New makes (DESIGN 13.7).
---@return boolean ok
---@return string? why
local function makeFile(path, text)
  local ok, why = writeNew(path, text)
  if ok and isEditorsFile(path) then
    emitChanged({ path }, true)
  end
  return ok, why
end

local step

-- Gives a record to the history, after the done ones: its undo and redo step through it. A record with a merge key joins the
-- last one when it has the same key and came within history.mergeTime, so the first one's undo and this one's redo stay
-- (OpenECS-std DESIGN 34).
local function push(record, merge)
  local p = assert(cache.P)
  local tags = {}
  for path in pairs(record.files) do
    tags[#tags + 1] = path
  end
  table.sort(tags)
  p.last = record
  history.push(p.history, record.label, merge or "", tags, function()
    step(record, "before")
  end, function()
    step(record, "after")
  end, nil)
end

---Makes one change of the history: fn changes the files' tables, after telling which with touch.
---@param label string what the change is, such as "Move"
---@param merge string? the key that merges it into the last record, such as the file, nodes and property that it changed
---@param fn fun(touch: (fun(path: string): table?), keep: fun(path: string), make: fun(path: string, text: string): boolean, string?)
---touch gives a file's table, and notes how it was; keep tells that fn changed the file's own tree as it changed the file, so the tree is
---kept; make writes a new file, which an undo of the change takes away (DESIGN 13.6)
---@return boolean changed whether anything changed
local function edit(label, fn, merge)
  local p = assert(cache.P)
  local before = {} ---@type table<string, string|false> each touched file's text before the change
  local made = {} ---@type table<string, string> the files that the change made, and their texts
  local kept = {} ---@type table<string, boolean>
  local first ---@type string? the file that the change is made in, the first that it touches; the others keep their names right
  local function touch(path)
    local file = getFile(path)
    if before[path] == nil then
      before[path] = file and file.text or false
      first = first or path
    end
    return file and file.data
  end
  local function keep(path)
    kept[path] = true
  end
  local function make(path, text)
    local ok, why = writeNew(path, text)
    if ok then
      made[path], before[path] = text, false
      first = first or path
    end
    return ok, why
  end
  -- A change reads the trees of the files that it touches before it changes them, so they are forgotten at its end; one that
  -- reads a tree after changing its file forgets it first, as Delete does. A tree that the change kept in step stays.
  local ok, err = pcall(fn, touch, keep, make)
  local touched = {}
  for path in pairs(before) do
    touched[#touched + 1] = path
  end
  dropTrees(touched, ok and kept or nil)
  if not ok then
    for path, old in pairs(before) do
      local file = p.files[path]
      if made[path] then
        p.files[path], p.nodeFiles = nil, nil
        fs.remove(absolute(path))
      elseif old and file then
        file.data = format.read(old, path)
        refresh(file)
      end
    end
    error(err, 0)
  end
  ---@type onlr.editor.Record
  local record = { label = label, files = {}, shows = first }
  local paths = {}
  for path, old in pairs(before) do
    local file = p.files[path]
    if file then
      refresh(file)
    end
    -- comparing two texts is one check, and the new text is the snapshot (DESIGN 13.6); a script that the change made is no file of the
    -- editor's, so its text is the one that was written
    local after = file and file.text or made[path]
    if (old or nil) ~= after then
      record.files[path] = { before = old or nil, after = after }
      paths[#paths + 1] = file and path or nil
    end
  end
  if not next(record.files) then
    return false
  end
  table.sort(paths)
  record.chosen = { before = p.chosen, after = p.chosen }
  push(record, merge)
  -- Nodes that the code chooses right after a change, such as a copy after Duplicate, are chosen by the same record.
  p.joinable = record
  ecs.timer.start(0, false, function()
    if cache.P and cache.P.joinable == record then
      cache.P.joinable = nil
    end
  end)
  emitChanged(paths, false, true, kept)
  return true
end

-- Crash recovery (DESIGN 13.6): while a file has changes that are not saved, the editor keeps a copy of its text in .onlr/recovery/,
-- under the file's own path, and the project's files are written only by a save. A file that is saved or discarded loses its copy, and
-- a clean close takes the folder away; so a project that opens with copies there was left by an editor that ended without a close.
local RECOVERY = ".onlr/recovery/"

local function dropRecovery(file)
  if file and file.recovered then
    fs.remove(absolute(RECOVERY .. file.path))
    file.recovered = nil
  end
end

-- Takes away a file that a change made, for its undo, or writes it again, for its redo, so the files on disk are as they were (DESIGN 13.5,
-- 13.6). The record holds its text. A script is its author's: it stays when something was written in it since, and is not written over.
local function stepMade(path, text, field)
  local exists = fs.info(absolute(path)) ~= nil
  if field == "after" then
    if not exists then
      local ok, why = writeNew(path, text)
      if not ok then
        say(tostring(why), nil, "warn")
      end
    end
    return
  end
  if exists and (isEditorsFile(path) or format.readFile(absolute(path)) == text) then
    fs.remove(absolute(path))
  elseif exists then
    say(("%s stays, as something was written in it since it was made."):format(path))
  end
  local p = assert(cache.P)
  dropRecovery(p.files[path])
  p.files[path], p.nodeFiles = nil, nil
end

function step(record, field)
  local p = assert(cache.P)
  -- a choice after an undo or a redo is a record of its own
  p.last, p.joinable = nil, nil
  local paths, types = {}, false
  for path, change in pairs(record.files) do
    if change.before == nil then
      stepMade(path, change.after, field)
      if isEditorsFile(path) then
        paths[#paths + 1] = path
      end
      types = types or not isEditorsFile(path) or graphKind(path) == "script"
    elseif change[field] then
      local file = getFile(path)
      if file then
        local packages = path == "manifest.lua" and file.data and file.data.packages or nil
        file.data = format.read(change[field], path)
        file.error = nil
        -- The record's text is the one that the editor wrote for that table, so it is not written again.
        file.text = change[field]
        if path == "manifest.lua" then
          -- a package comes and goes outside the history, so the list of packages stays as it is (DESIGN 13.11)
          file.data.packages = packages
          file.text = format.write(file.data, file.kind)
        end
        file.dirty = file.text ~= file.saved
        paths[#paths + 1] = path
      end
    end
  end
  -- a script or an ira-script that came or went is a type that did (DESIGN 6.1)
  if types then
    scanTypes()
  end
  table.sort(paths)
  local shown = record.shows and record.files[record.shows]
  emitChanged(paths, true, true, nil, record.shows, shown ~= nil and shown.before == nil)
  -- The nodes that were chosen then are chosen again; one that the change took away is not.
  -- A choice is a value: the records keep theirs, and the live one is a copy, which a later change replaces and never changes.
  if record.chosen then
    local chosen = record.chosen[field]
    p.chosen = { file = chosen.file, paths = format.copy(chosen.paths) }
    ecs.event.emit("onlr.chosen", p.chosen)
  end
  if p.chosen.file then
    local t = tree(p.chosen.file)
    local kept = {}
    for _, path in ipairs(p.chosen.paths) do
      if t.index[path] then
        kept[#kept + 1] = path
      end
    end
    if #kept ~= #p.chosen.paths then
      p.chosen = { file = p.chosen.file, paths = kept }
      ecs.event.emit("onlr.chosen", p.chosen)
    end
  end
end

-- Saving

-- Files in a question, each on a line of its own, and how many more there are, as a box of many lines would not fit the window.
local NAMED = 10
local function listed(paths)
  local left = #paths - NAMED
  return table.concat(paths, "\n", 1, math.min(#paths, NAMED)) .. (left > 0 and ("\nand %d more"):format(left) or "")
end

-- Why a run without windows leaves a file as it is that a person wrote in (DESIGN 13.15).
---@param file onlr.editor.File
---@return string
local function keptText(file)
  return file.path .. " holds comments or code, which ONLR would lose, as it writes values only. Change the text of the file instead, or take them out first."
end
cache.keptText = keptText

-- Writes a file with changes, and gives false when it is not written. The save of one that a person wrote asks first (DESIGN 4.2).
---@param file onlr.editor.File
---@param sure boolean? the user has said already that it may be written over
---@return boolean saved
---@return string? message why it is not
local function saveFile(file, sure)
  if not file.dirty or not file.data then
    return true
  end
  -- a run without windows has nobody to ask (DESIGN 13.15)
  if file.handwritten and not sure and ecs.app.isHeadless() then
    return false, keptText(file)
  end
  if file.handwritten and not sure then
    local answer = ecs.dialog.showMessage("Save " .. file.path,
      file.path .. " holds code or comments that a person wrote. Saving writes its values only, and they are lost.",
      { "Replace", "Keep the file" })
    if answer ~= 1 then
      file.kept = true
      local message = ("%s is not saved, so its code and comments stay."):format(file.path)
      say(message)
      return false, message
    end
  end
  local text = format.write(file.data, file.kind)
  local folder = file.path:match("^(.*)/[^/]*$")
  if folder then
    makeFolder(folder)
  end
  local ok, err = writeFile(file.path, text)
  if not ok then
    local message = ("%s is not saved: %s"):format(file.path, tostring(err))
    say(message, { { save = true } }, "warn")
    return false, message
  end
  file.disk, file.saved, file.dirty, file.handwritten, file.kept, file.text = text, text, false, false, nil, text
  dropRecovery(file)
  return true
end

-- Writes the copies of the files whose changes are not saved and changed since, and takes away those of the files that have none now.
local function keepRecovery()
  local p = cache.P
  if not p or not fs.info(p.folder) then
    return
  end
  for path, file in pairs(p.files) do
    if file.dirty and file.text then
      if file.recovered ~= file.text then
        local folder = (RECOVERY .. path):match("^(.*)/[^/]*$")
        makeFolder(folder)
        if writeFile(RECOVERY .. path, file.text) then
          file.recovered = file.text
        end
      end
    elseif file.recovered then
      dropRecovery(file)
    end
  end
end
ecs.timer.start(20, true, keepRecovery)

-- The paths of the files that .onlr/recovery/ holds copies of.
local function recoveredPaths()
  local paths = {}
  walk(RECOVERY:sub(1, -2), function(path)
    local inner = path:sub(#RECOVERY + 1)
    if isEditorsFile(inner) then
      paths[#paths + 1] = inner
    end
  end)
  table.sort(paths)
  return paths
end

-- When the project holds copies of changes that an editor did not save before it ended, asks whether to restore them, as changes that
-- are not saved, for the user to look at and save, or to delete them (DESIGN 13.6).
local function offerRecovery()
  -- the copies are of the editor that the user has open, or closed last, which a run without windows leaves alone (DESIGN 13.15)
  if ecs.app.isHeadless() then
    return
  end
  local paths = recoveredPaths()
  if #paths == 0 then
    fs.remove(absolute(RECOVERY))
    return
  end
  local answer = ecs.dialog.showMessage("Restore changes that were not saved",
    "The editor ended without saving changes of these files, and kept a copy of them:\n\n" .. listed(paths)
      .. "\n\nRestore opens them as changes that are not saved, to look at and save. Discard deletes the copies.", { "Restore", "Discard" })
  local p = assert(cache.P)
  local restored = {}
  if answer == 1 then
    for _, path in ipairs(paths) do
      local text = format.readFile(absolute(RECOVERY .. path))
      local data = text and format.read(text, path)
      if data then
        local file = getFile(path)
        if not file or file.missing then
          ---@type onlr.editor.File
          file = { path = path, kind = kindOf(path), dirty = false, handwritten = false, saved = "" }
          p.files[path] = file
        end
        file.data, file.error, file.missing = data, nil, nil
        refresh(file)
        file.recovered = file.dirty and file.text or nil
        restored[#restored + 1] = path
      end
    end
  end
  for _, path in ipairs(paths) do
    local file = p.files[path]
    if not (file and file.recovered) then
      fs.remove(absolute(RECOVERY .. path))
    end
  end
  if #restored > 0 then
    emitChanged(restored)
    say(("Restored the changes that were not saved of %s."):format(table.concat(restored, ", ")))
  end
end

-- Saves files with changes, every one of the project when none are named, and gives false when one is not saved. Several files that a person
-- wrote are one question, as a rename changes every file that names the renamed one (DESIGN 4.2, 13.7).
---@param files onlr.editor.File[]?
---@param unasked boolean? leaves out the files that a person wrote, whose save asks
---@return boolean saved
---@return string? message why the first that is not saved is not
local function saveAll(files, unasked)
  local p = cache.P
  if not p then
    return true
  end
  local dirty, written = {}, {}
  for _, file in pairs(files or p.files) do
    if file.dirty and not (unasked and file.handwritten) then
      dirty[#dirty + 1] = file
    end
  end
  table.sort(dirty, function(a, b) return a.path < b.path end)
  for _, file in ipairs(dirty) do
    written[#written + 1] = file.handwritten and file.data and file.path or nil
  end
  local answer = #written > 1 and not ecs.app.isHeadless() and ecs.dialog.showMessage(("Save %d files"):format(#written),
    "These files hold code or comments that a person wrote. Saving writes their values only, and the code and comments are lost.\n\n"
      .. listed(written), { "Replace all", "Ask for each", "Keep the files" }) or 2
  local paths, all, message = {}, true, nil
  for _, file in ipairs(dirty) do
    if answer == 3 and file.handwritten and file.data then
      file.kept, all = true, false
    else
      local saved, why = saveFile(file, answer == 1)
      if saved then
        paths[#paths + 1] = file.path
      else
        all, message = false, message or why
      end
    end
  end
  if answer == 3 then
    say(("%d files are not saved, so their code and comments stay."):format(#written))
  end
  if #paths > 0 then
    table.sort(paths)
    ecs.event.emit("onlr.saved", { files = paths })
  end
  return all, message
end

-- the paths of the files with changes that are not saved, by name, which the Git panel asks before a commit or a switch (DESIGN 13.12)
local function unsavedFiles()
  local paths = {}
  for path, file in pairs(cache.P and cache.P.files or {}) do
    if file.dirty then
      paths[#paths + 1] = path
    end
  end
  table.sort(paths)
  return paths
end

local function isDirty()
  for _, file in pairs(cache.P and cache.P.files or {}) do
    if file.dirty then
      return true
    end
  end
  return false
end

-- The editor's own settings for the project, kept in .onlr/ (DESIGN 13.3): the pivot, Own middle at first, snapping, whether a drag goes onto
-- lines with what is near, the grid's size and its multiplier on each axis, the turn's step in degrees and the scale's step.
local SETTINGS = { grid = 32, gridX = 1, gridY = 1, lines = true, pivot = "bounds", snap = false, turnStep = 15, scaleStep = 0.1 }

local function readSettings()
  local p = assert(cache.P)
  p.settings = format.copy(SETTINGS)
  -- a project that the editor has not kept anything of has no such file, which is no problem, so fs is not asked to read it and warn
  local text = fs.info(absolute(".onlr/editor.lua")) and format.readFile(absolute(".onlr/editor.lua"))
  local data = text and format.read(text, ".onlr/editor.lua")
  for key, value in pairs(data or {}) do
    p.settings[key] = value
  end
  p.settings.format = nil
end

local function writeSettings()
  local p = assert(cache.P)
  local data = format.copy(p.settings)
  data.format = format.FORMAT
  makeFolder(".onlr")
  writeFile(".onlr/editor.lua", format.write(data, "data"))
end

-- Watching the folder

local pending = {} ---@type table<string, string> the paths that changed on disk, and how
local came = {} ---@type table<string, true> the paths that came since the project opened, until they go or show to be folders
local pendingTimer

-- Keeps the editor's changes of a file over what is on disk now, its new text or nil when it is gone. The file is unsaved against that
-- text, and a save asks first when a person wrote it, as when it was read (DESIGN 4.2).
local function keepEditors(file, text)
  file.disk, file.saved, file.handwritten = text, nil, false
  if text then
    local data = format.read(text, file.path)
    file.saved = data and format.write(data, file.kind)
    file.handwritten = format.handwritten(text, file.saved)
  end
  file.dirty = file.text ~= file.saved
end

-- Follows a change of the files panel's, or an undo or a redo of one (OpenECS-std DESIGN 29), which tells the paths that it took away and brought,
-- and the number that the change, its undo and its redo have. A file that it takes away is set aside as the editor holds it, with its changes that are
-- not saved, and is taken up again when the same change brings it back. So its records stay, as the history brings it back before it comes to them, and
-- the editor asks nothing, as it does of a file that goes outside it (DESIGN 13.6).
local function touchesTypePath(path)
  return path == "components" or path:match("^components/") ~= nil
    or path == "ira-scripts" or path:match("^ira%-scripts/") ~= nil
    or path == "packages" or path:match("^packages/") ~= nil
end

---@param gone string[]
---@param came string[]
---@param change integer
local function followPanel(gone, came, change)
  local p = cache.P
  if not p then
    return
  end
  local aside, changed, typesChanged = p.aside[change] or {}, {}, false
  p.aside[change] = aside
  for _, away in ipairs(gone) do
    typesChanged = typesChanged or touchesTypePath(away)
  end
  for path, file in pairs(p.files) do
    for _, away in ipairs(gone) do
      if path == away or path:sub(1, #away + 1) == away .. "/" then
        aside[path], p.files[path] = not file.missing and file or nil, nil
        dropRecovery(file)
        changed[#changed + 1] = path
        break
      end
    end
  end
  -- one that was not set aside is read, so the disk's news, which come later, find what is on disk
  local function bring(path)
    if aside[path] or isEditorsFile(path) and (not p.files[path] or p.files[path].missing) then
      p.files[path], aside[path] = aside[path], nil
      getFile(path)
      changed[#changed + 1] = path
    end
  end
  for _, path in ipairs(came) do
    typesChanged = typesChanged or touchesTypePath(path)
    local info = fs.info(absolute(path))
    if info and info.type == "folder" then
      walk(path, bring)
    else
      bring(path)
    end
  end
  p.nodeFiles = nil
  if #changed > 0 then
    table.sort(changed)
    emitChanged(changed, true)
  end
  if typesChanged then
    scanTypes()
    forgetTypes(p)
    ecs.event.emit("onlr.types")
  end
end

local function diskChanged()
  pendingTimer = nil
  local p = cache.P
  local changes = pending
  pending = {}
  if not p or not there() then
    return
  end
  local code, reread = false, {}
  -- the files that are types now: an ira-script that comes or goes changes the types, as a script does (DESIGN 6.1, 13.6)
  local typeFile = {}
  for _, file in pairs(p.typeFiles) do
    typeFile[file] = true
  end
  -- A folder that is gone, deleted or moved away, took all in it along, of which fs's watch tells nothing (OpenECS-std DESIGN 10): the files
  -- that the editor holds of it are gone, and the preview starts again without its scripts and images. A name without an ending is taken for a
  -- folder's, unless it came while the project is open and was none, as the file that Vim tries a folder with at each save.
  local along = {} ---@type table<string, string>
  for path, change in pairs(changes) do
    local info = fs.info(absolute(path))
    if not info then
      for held in pairs(p.files) do
        if held:sub(1, #path + 1) == path .. "/" then
          along[held] = "removed"
        end
      end
      code = code or (change == "removed" and not path:find("%.[^/]*$") and not came[path])
    end
    if change == "removed" or (info and info.type == "folder") then
      came[path] = nil
    end
  end
  for held, change in pairs(along) do
    changes[held] = change
  end
  for path, change in pairs(changes) do
    if path == "nodes" or path:match("^nodes/") or path:match("^packages/[%w_]+/nodes") or path:match("^packages/[%w_]+$") then
      p.nodeFiles = nil
    end
    local info = fs.info(absolute(path))
    if info and info.type == "folder" then
      code = code or path:match("^components") ~= nil or path:match("^packages") ~= nil or path:match("^ira%-scripts") ~= nil
    elseif isEditorsFile(path) then
      local file = p.files[path]
      -- fs is not asked for a file that is gone, as one that was renamed or deleted, so it does not warn of it in the console
      local text = info and format.readFile(absolute(path)) or nil
      if graphKind(path) == "script" and (text ~= nil) ~= (typeFile[path] == true) then
        code = true
      end
      if not text then
        -- The file is gone. Changes that are not saved are the user's to keep, and a save writes the file again (DESIGN 13.6).
        local keep = file and file.dirty and ecs.dialog.showMessage(path .. " was deleted",
          path .. " was deleted outside the editor, and the editor holds changes of it that are not saved.",
          { "Keep the editor's", "Let it go" }) == 1
        if file and keep then
          keepEditors(file, nil)
        elseif file and not file.missing then
          dropRecovery(file)
          dropHistory(path)
          p.files[path] = nil
          reread[#reread + 1] = path
        end
      elseif not file or text ~= file.disk then
        local keep = false
        if file and file.dirty then
          -- The editor's copy has changes too: the user says which to keep (DESIGN 13.6).
          keep = ecs.dialog.showMessage(path .. " changed on disk",
            path .. " changed outside the editor, and the editor holds changes of it that are not saved.",
            { "Keep the editor's", "Read the file" }) == 1
        end
        if keep and file then
          keepEditors(file, text)
        else
          dropRecovery(file)
          dropHistory(path)
          p.files[path] = nil
          getFile(path)
          reread[#reread + 1] = path
          -- an ira-script is a component type, as a script is, and the preview keeps the types that it loaded (DESIGN 13.9)
          code = code or graphKind(path) == "script"
        end
      end
      if path == "manifest.lua" then
        code = true
      end
    elseif path:match("%.lua$") then
      code = true
    else
      ecs.event.emit("onlr.disk", { path = path, kind = "asset" })
    end
  end
  if #reread > 0 then
    table.sort(reread)
    emitChanged(reread, true)
  end
  if code then
    -- A script changed: what the preview answered of the types is old (DESIGN 12.5).
    scanTypes()
    forgetTypes(p)
    ecs.event.emit("onlr.disk", { kind = "code" })
    ecs.event.emit("onlr.types")
  end
  local paths = {}
  for path in pairs(changes) do
    paths[#paths + 1] = path
  end
  table.sort(paths)
  ecs.event.emit("onlr.disk", { kind = "files", paths = paths })
end

-- Marks each file of a folder, and of the folders in it, as changed, so they are read again, as after an overflow.
local function changedAll(dir)
  for _, entry in ipairs(format.list(absolute(dir))) do
    local path = dir == "" and entry.name or (dir .. "/" .. entry.name)
    if entry.name:sub(1, 1) == "." then
      -- what starts with a dot is the editor's own, or a tool's, such as git's
    elseif entry.type == "folder" then
      changedAll(path)
    else
      pending[path] = "changed"
    end
  end
end

-- When each file of the project changed last, and its size, as a run without windows last looked.
local stamps = {} ---@type table<string, string>

local function stampsNow()
  local now = {}
  local function visit(dir)
    for _, entry in ipairs(format.list(absolute(dir))) do
      local path = dir == "" and entry.name or (dir .. "/" .. entry.name)
      if entry.name:sub(1, 1) == "." or entry.name:match("%.new$") then
        -- the editor's own, or a tool's
      elseif entry.type == "folder" then
        visit(path)
      else
        local info = fs.info(absolute(path))
        now[path] = info and ("%d %.17g"):format(info.size, info.modified) or nil
      end
    end
  end
  visit("")
  return now
end

---Reads what changed on disk since the last look, in a run without windows, which looks before each call from outside (DESIGN 13.15): an agent
---that writes a file and calls at once finds it, where a watch would tell of it a moment later.
local function catchUp()
  if not cache.P or not ecs.app.isHeadless() then
    return
  end
  local before = stamps
  stamps = stampsNow()
  for path, stamp in pairs(stamps) do
    if before[path] ~= stamp then
      pending[path] = before[path] and "changed" or "added"
    end
  end
  for path in pairs(before) do
    if not stamps[path] then
      pending[path] = "removed"
    end
  end
  if next(pending) then
    diskChanged()
  end
end

-- Watches the project's folder and the folders in it with fs's recursive watch, which watches a folder that comes, such as one that git
-- makes again when it changes branches, and tells what it holds already; a watch that lost changes reads its folder again
-- (OpenECS-std DESIGN 10).
local function watchProject()
  local p = assert(cache.P)
  pending, came = {}, {}
  if ecs.app.isHeadless() then
    stamps = stampsNow()
    return
  end
  local folder = absolute("")
  -- the folder that a change comes with is the project's folder and the path in it, ending with a slash
  local root = #folder:match("^(.-)[/\\]*$") + 2
  local watch, err = fs.watch(folder, function(at, name, change)
    local dir = at:sub(root, -2)
    if name == "" then
      if change == "overflow" then
        pending[dir] = "changed"
        changedAll(dir)
        -- a file that went meanwhile is in no folder's list
        for held in pairs(p.files) do
          if dir == "" or held:sub(1, #dir + 1) == dir .. "/" then
            pending[held] = "changed"
          end
        end
      end
    elseif name:sub(1, 1) == "." or name:match("%.new$") then
      return
    else
      local path = dir == "" and name or (dir .. "/" .. name)
      pending[path] = change
      came[path] = came[path] or change == "added" or nil
    end
    if not pendingTimer then
      pendingTimer = ecs.timer.start(0.05, false, diskChanged)
    end
  end, true)
  if not watch then
    say(("The editor does not see changes in the project's folder: %s"):format(tostring(err)))
  end
  p.watch = watch
end

-- Folders, and letting the project go

-- fs copies a folder with all in it, and removes one (OpenECS-std DESIGN 10)
local function copyFolder(from, to)
  return fs.copy(from, to)
end

local function removeFolder(path)
  return fs.remove(path)
end

-- Puts a copy of the folder from in place of the folder to, whole or not at all (DESIGN 3.3, 11.2): it copies into a hidden folder
-- beside to, which the editor's watch passes by, and only once the copy is whole does the old folder go, so a copy that fails, such as
-- on a full disk, leaves the project's folder as it was.
---@return boolean done
---@return string? why
local function replaceFolder(from, to)
  local parent, name = to:match("^(.*/)([^/]+)/?$")
  local staging, old = parent .. "." .. name .. ".new", parent .. "." .. name .. ".old"
  removeFolder(staging)
  removeFolder(old)
  local done, why = copyFolder(from, staging)
  if not done then
    removeFolder(staging)
    return false, why
  end
  if fs.info(to) then
    done, why = fs.move(to, old)
    if not done then
      removeFolder(staging)
      return false, why
    end
  end
  done, why = fs.move(staging, to)
  if not done then
    fs.move(old, to)
    removeFolder(staging)
    return false, why
  end
  removeFolder(old)
  return true
end

-- A path from its root, without "." and ".." in it: a relative one from the folder that the editor was started in, since fs reads a
-- relative path from the executable's folder (DESIGN 13.1).
local whole = paths.whole

-- ONLR's own folder, which holds packages/, with the engine in it, and the runner's files beside plugins/.
local function home()
  return whole(ecs.plugin.folder .. "../../")
end

local function engineVersion(folder)
  local text = format.readFile(folder .. "manifest.lua")
  local data = text and format.read(text, "manifest.lua")
  return data and data.version
end

-- Lets the open project go: its watch, its history and the editor's copies of its files.
local function forget(p)
  if p.watch then
    p.watch:stop()
  end
  history.close(p.history)
  cache.P = nil
  ecs.event.emit("onlr.closed")
end

-- The project's folder is gone, moved or deleted outside the editor: the editor says so once, and closes the project without saving, as
-- a save would make its folder again (DESIGN 13.2).
closeGone = function()
  local p = assert(cache.P)
  ecs.log.warn(("The project's folder %s is gone: it was moved or deleted outside the editor, so the editor closed the project%s."):format(
    p.folder, isDirty() and ", and lost its changes that were not saved" or ""))
  forget(p)
end

cache.say = say
cache.absolute = absolute
cache.there = there
cache.makeFolder = makeFolder
cache.writeFile = writeFile
cache.bringIn = bringIn
cache.isNodeFile = isNodeFile
cache.isEditorsFile = isEditorsFile
cache.graphKind = graphKind
cache.kindOf = kindOf
cache.graphType = graphType
cache.walk = walk
cache.eachNodeFile = eachNodeFile
cache.refresh = refresh
cache.getFile = getFile
cache.source = source
cache.dropTrees = dropTrees
cache.tree = tree
cache.ordered = ordered
cache.forgetTypes = forgetTypes
cache.scanTypes = scanTypes
cache.typeRefused = typeRefused
cache.emitChanged = emitChanged
cache.dropHistory = dropHistory
cache.push = push
cache.makeFile = makeFile
cache.edit = edit
cache.RECOVERY = RECOVERY
cache.saveFile = saveFile
cache.offerRecovery = offerRecovery
cache.saveAll = saveAll
cache.unsavedFiles = unsavedFiles
cache.isDirty = isDirty
cache.readSettings = readSettings
cache.writeSettings = writeSettings
cache.watchProject = watchProject
cache.catchUp = catchUp
cache.followPanel = followPanel
-- Whether two directories hold the same non-hidden files with identical bytes (DESIGN 3.3, 11.2, 13.11).
---@param dirA string
---@param dirB string
---@return boolean
local function foldersMatch(dirA, dirB)
  if dirA:sub(-1) ~= "/" then
    dirA = dirA .. "/"
  end
  if dirB:sub(-1) ~= "/" then
    dirB = dirB .. "/"
  end
  if not fs.info(dirA) or not fs.info(dirB) then
    return false
  end
  local function listFiles(root)
    local out = {}
    local function visit(prefix)
      for _, entry in ipairs(format.list(root .. prefix)) do
        if entry.name:sub(1, 1) ~= "." then
          local rel = prefix .. entry.name
          if entry.type == "folder" then
            visit(rel .. "/")
          elseif entry.type == "file" then
            out[#out + 1] = rel
          end
        end
      end
    end
    visit("")
    table.sort(out)
    return out
  end
  local filesA, filesB = listFiles(dirA), listFiles(dirB)
  if #filesA ~= #filesB then
    return false
  end
  for i, rel in ipairs(filesA) do
    if rel ~= filesB[i] then
      return false
    end
    local infoA, infoB = fs.info(dirA .. rel), fs.info(dirB .. rel)
    if not infoA or not infoB or infoA.size ~= infoB.size then
      return false
    end
    if format.readFile(dirA .. rel) ~= format.readFile(dirB .. rel) then
      return false
    end
  end
  return true
end

cache.copyFolder = copyFolder
cache.removeFolder = removeFolder
cache.replaceFolder = replaceFolder
cache.foldersMatch = foldersMatch
cache.whole = whole
cache.home = home
cache.engineVersion = engineVersion
cache.forget = forget
return cache
