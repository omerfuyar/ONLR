-- The open project (DESIGN 13.1): its manifest, its node files, the chosen nodes, the chosen tool and the history.
-- It reads and writes the files, and watches the folder. Panels show the project, change it through these functions,
-- and hear of changes through its events. No panel is here.

local ecs = require("ecs")
local fs = require("fs")
local paths = require("paths")
local process = require("process")
local format = require("format")
local resolve = require("resolve")
local history = require("history")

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

---@class onlr.editor.Project
---@field folder string the project's folder, ending with a slash
---@field files table<string, onlr.editor.File>
---@field history history.history OpenECS-std's history of the project, which every record goes to (DESIGN 13.6)
---@field last onlr.editor.Record? the record pushed last, while no undo or redo came after it
---@field chosen onlr.editor.Chosen
---@field joinable onlr.editor.Record? the change just made, which a choice that follows it in the same frame joins
---@field tool "move"|"turn"|"scale"|"shape"
---@field settings table what the editor keeps for the project in .onlr/
---@field space table the names that components can hold
---@field typeNames string[]
---@field typeFiles table<string, string>
---@field types table<string, table> what the preview answered of each type
---@field answered table<string, boolean> the types that the preview answered since they last changed; the others are asked again
---@field shaders table<string, table> what the preview answered of each shader, by its path (DESIGN 12.5)
---@field blockTypes table<string, table>? what the preview answered of the types of blocks, by their names, such as math.add (DESIGN 12.5)
---@field trees table<string, onlr.editor.Tree> the trees made since their files last changed
---@field nodeFiles string[]? the paths of the node files, in order, until a file under nodes/ comes or goes
---@field watch fs.watch? the watch of the project's folder and the folders in it
---@field gone true? the project's folder is gone, and the project closes
---@field touch (fun(path: string))?

---@type onlr.editor.Project?
local P

-- The folders of the projects opened last, newest first: the tool's own, in its data folder, which every version shares, so a restart in a
-- project's session, which holds that project's state alone, keeps them (DESIGN 13.2).
-- A project's own session, in its .onlr/ (DESIGN 13.2).
local SESSION_FILE = ".onlr/session.lua"

local RECENT_FILE = ecs.path.data() and (ecs.path.data() .. "recent.lua")
local recent = {} ---@type string[]

ecs.event.declare("opened", "A project opened")
ecs.event.declare("closed", "The project closed")
ecs.event.declare("changed", "Node files or graphs changed, by an edit, an undo or a redo")
ecs.event.declare("chosen", "The chosen nodes changed")
ecs.event.declare("tool", "The node view's tool changed")
ecs.event.declare("types", "The project's component types changed")
ecs.event.declare("packages", "A package came into the project, went or was updated (DESIGN 11.2)")
ecs.event.declare("saved", "Node files were saved")
ecs.event.declare("disk", "A file of the project changed on disk")
ecs.event.declare("said", "The project has a line for the console")
ecs.event.declare("settings", "A setting of the project changed")
ecs.event.declare("renamed", "A file of the project was renamed")
ecs.event.declare("picking", "A row of the inspector started or ended picking a node")

local function say(text)
  ecs.log.info(text)
  ecs.event.emit("onlr.said", text)
end

local function absolute(path)
  return assert(P).folder .. path
end

local closeGone -- below, with close

-- Whether the project's folder is still there. Once it is gone, moved or deleted outside the editor, the editor writes nothing into it, so
-- it makes none of its folders again, and the project closes (DESIGN 13.2).
local function there()
  local p = assert(P)
  if fs.info(p.folder) then
    return true
  end
  if not p.gone then
    p.gone = true
    ecs.timer.start(0, false, function()
      if P == p then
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
  png = "images/", jpg = "images/", jpeg = "images/", bmp = "images/", tga = "images/",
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
  local folder = normal(assert(P).folder) .. "/"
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
    say(("%s: the id %s was there twice, so one node is now %s"):format(file.path, old, e.id))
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
  local text = format.readFile(absolute(path))
  if not text then
    file.error = path .. ": no such file"
    file.missing = true
    return file
  end
  file.disk = text
  local data, err = format.read(text, path)
  if not data then
    file.error = err
    return file
  end
  file.data = data
  file.saved = format.write(data, kind)
  file.handwritten = text:gsub("\r\n", "\n") ~= file.saved
  if kind == "node" then
    fixIds(file)
  end
  refresh(file)
  return file
end

---@return onlr.editor.File?
local function getFile(path)
  if not P then
    return nil
  end
  local file = P.files[path]
  if not file and isEditorsFile(path) then
    file = readFile(path)
    P.files[path] = file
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
    local info = P and P.types[typeName]
    return info and info.properties
  end,
}

-- Forgets the trees that are made of any of the files, so they are made again when next asked, but those of kept, which an edit
-- changed in place.
---@param paths string[]
---@param kept table<string, boolean>?
local function dropTrees(paths, kept)
  local p = assert(P)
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
  local p = assert(P)
  local t = p.trees[path]
  if not t then
    t = resolve.tree(path, source)
    p.trees[path] = t
  end
  return t
end

-- Component types

-- What the preview answered of the types may be old, as after a script changed: each is asked again, and the old answer stays
-- until the new one comes, so the inspector keeps its rows instead of showing them without their kinds for a moment (DESIGN 12.5).
local function forgetTypes(p)
  p.answered = {}
end

local function scanTypes()
  local p = assert(P)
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

-- The history

-- Tells that files changed: their texts are written again, unless fresh says an edit did it, and only the trees made of them
-- are made again. An undo or a redo names the file that its change was made in as shows, which a panel opens when none shows it
-- (DESIGN 13.6).
local function emitChanged(paths, history, fresh, kept, shows)
  local p = assert(P)
  for _, path in ipairs(paths) do
    local file = p.files[path]
    if file and not fresh then
      refresh(file)
    end
  end
  dropTrees(paths, kept)
  ecs.event.emit("onlr.changed", { files = paths, history = history or false, shows = shows })
end

-- Takes out of the history every record that changed a file, when the file goes back to what is on disk (DESIGN 13.6). A record's
-- tags are the paths of the files that it changed.
local function dropHistory(path)
  history.drop(assert(P).history, path)
end

local step

-- Gives a record to the history, after the done ones: its undo and redo step through it. A record with a merge key joins the
-- last one when it has the same key and came within history.mergeTime, so the first one's undo and this one's redo stay
-- (OpenECS-std DESIGN 34).
local function push(record, merge)
  local p = assert(P)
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
---@param fn fun(touch: (fun(path: string): table?), keep: fun(path: string)) touch gives a file's table, and notes how it was;
---keep tells that fn changed the file's own tree as it changed the file, so the tree is kept
---@return boolean changed whether anything changed
local function edit(label, fn, merge)
  local p = assert(P)
  local before = {} ---@type table<string, string|false> each touched file's text before the change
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
  -- A change reads the trees of the files that it touches before it changes them, so they are forgotten at its end; one that
  -- reads a tree after changing its file forgets it first, as Delete does. A tree that the change kept in step stays.
  local ok, err = pcall(fn, touch, keep)
  local touched = {}
  for path in pairs(before) do
    touched[#touched + 1] = path
  end
  dropTrees(touched, ok and kept or nil)
  if not ok then
    for path, old in pairs(before) do
      local file = p.files[path]
      if old and file then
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
    -- comparing two texts is one check, and the new text is the snapshot (DESIGN 13.6)
    local after = file and file.text
    if (old or nil) ~= after then
      record.files[path] = { before = old or nil, after = after }
      paths[#paths + 1] = path
    end
  end
  if #paths == 0 then
    return false
  end
  table.sort(paths)
  record.chosen = { before = p.chosen, after = p.chosen }
  push(record, merge)
  -- Nodes that the code chooses right after a change, such as a copy after Duplicate, are chosen by the same record.
  p.joinable = record
  ecs.timer.start(0, false, function()
    if P and P.joinable == record then
      P.joinable = nil
    end
  end)
  emitChanged(paths, false, true, kept)
  return true
end

function step(record, field)
  local p = assert(P)
  -- a choice after an undo or a redo is a record of its own
  p.last, p.joinable = nil, nil
  local paths = {}
  for path, change in pairs(record.files) do
    -- A change that made a file, as Save as node file does, wrote it at once: its undo deletes it, and its redo writes it again, so
    -- the files on disk are as they were (DESIGN 13.5). The record holds its text.
    if change[field] == nil and change.before == nil then
      p.files[path] = nil
      p.nodeFiles = nil
      fs.remove(absolute(path))
      paths[#paths + 1] = path
    elseif field == "after" and change.before == nil then
      local file = { path = path, kind = "node", data = format.read(change.after, path), dirty = false, handwritten = false,
        text = change.after, saved = change.after, disk = change.after }
      p.files[path] = file
      p.nodeFiles = nil
      local folder = path:match("^(.*)/[^/]*$")
      if folder then
        makeFolder(folder)
      end
      writeFile(path, change.after)
      paths[#paths + 1] = path
    elseif change[field] then
      local file = getFile(path)
      if file then
        file.data = format.read(change[field], path)
        file.error = nil
        -- The record's text is the one that the editor wrote for that table, so it is not written again.
        file.text = change[field]
        file.dirty = file.text ~= file.saved
        paths[#paths + 1] = path
      end
    end
  end
  table.sort(paths)
  emitChanged(paths, true, true, nil, record.shows)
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

-- Crash recovery (DESIGN 13.6): while a file has changes that are not saved, the editor keeps a copy of its text in .onlr/recovery/,
-- under the file's own path, and the project's files are written only by a save. A file that is saved or discarded loses its copy, and
-- a clean close takes the folder away; so a project that opens with copies there was left by an editor that ended without a close.
local RECOVERY = ".onlr/recovery/"

local function saveFile(file)
  if not file.dirty or not file.data then
    return true
  end
  if file.handwritten then
    local answer = ecs.dialog.showMessage("Save " .. file.path,
      file.path .. " holds code or comments that a person wrote. Saving writes its values only, and they are lost.",
      { "Replace", "Keep the file" })
    if answer ~= 1 then
      return false
    end
  end
  local text = format.write(file.data, file.kind)
  local folder = file.path:match("^(.*)/[^/]*$")
  if folder then
    makeFolder(folder)
  end
  local ok, err = writeFile(file.path, text)
  if not ok then
    say(("%s is not saved: %s"):format(file.path, tostring(err)))
    return false
  end
  file.disk, file.saved, file.dirty, file.handwritten, file.text = text, text, false, false, text
  if file.recovered then
    fs.remove(absolute(RECOVERY .. file.path))
    file.recovered = nil
  end
  return true
end

-- Writes the copies of the files whose changes are not saved and changed since, and takes away those of the files that have none now.
local function keepRecovery()
  local p = P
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
      fs.remove(absolute(RECOVERY .. path))
      file.recovered = nil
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
  local paths = recoveredPaths()
  if #paths == 0 then
    fs.remove(absolute(RECOVERY))
    return
  end
  local answer = ecs.dialog.showMessage("Restore changes that were not saved",
    "The editor ended without saving changes of these files, and kept a copy of them:\n\n" .. table.concat(paths, "\n")
      .. "\n\nRestore opens them as changes that are not saved, to look at and save. Discard deletes the copies.", { "Restore", "Discard" })
  local p = assert(P)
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

local function saveAll()
  local p = P
  if not p then
    return true
  end
  local paths, all = {}, true
  for path, file in pairs(p.files) do
    if file.dirty then
      if saveFile(file) then
        paths[#paths + 1] = path
      else
        all = false
      end
    end
  end
  if #paths > 0 then
    table.sort(paths)
    ecs.event.emit("onlr.saved", { files = paths })
  end
  return all
end

-- the paths of the files with changes that are not saved, by name, which the Git panel asks before a commit or a switch (DESIGN 13.12)
local function unsavedFiles()
  local paths = {}
  for path, file in pairs(P and P.files or {}) do
    if file.dirty then
      paths[#paths + 1] = path
    end
  end
  table.sort(paths)
  return paths
end

local function isDirty()
  for _, file in pairs(P and P.files or {}) do
    if file.dirty then
      return true
    end
  end
  return false
end

-- The editor's own settings for the project, kept in .onlr/ (DESIGN 13.3): the pivot, Own middle at first, snapping, the grid's size
-- and its multiplier on each axis, the turn's step in degrees and the scale's step.
local SETTINGS = { grid = 32, gridX = 1, gridY = 1, pivot = "bounds", snap = false, turnStep = 15, scaleStep = 0.1 }

local function readSettings()
  local p = assert(P)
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
  local p = assert(P)
  local data = format.copy(p.settings)
  data.format = format.FORMAT
  makeFolder(".onlr")
  writeFile(".onlr/editor.lua", format.write(data, "data"))
end

-- Watching the folder

local pending = {} ---@type table<string, string> the paths that changed on disk, and how
local pendingTimer

-- Keeps the editor's changes of a file over what is on disk now, its new text or nil when it is gone. The file is unsaved against that
-- text, and a save asks first when a person wrote it, as when it was read (DESIGN 4.2).
local function keepEditors(file, text)
  file.disk, file.saved, file.handwritten = text, nil, false
  if text then
    local data = format.read(text, file.path)
    file.saved = data and format.write(data, file.kind)
    file.handwritten = text:gsub("\r\n", "\n") ~= file.saved
  end
  file.dirty = file.text ~= file.saved
end

local function diskChanged()
  pendingTimer = nil
  local p = P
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
  for path, change in pairs(changes) do
    if path == "nodes" or path:match("^nodes/") or path:match("^packages/[%w_]+/nodes") or path:match("^packages/[%w_]+$") then
      p.nodeFiles = nil
    end
    local info = fs.info(absolute(path))
    if info and info.type == "folder" then
      code = code or path:match("^components") ~= nil or path:match("^packages") ~= nil or path:match("^ira%-scripts") ~= nil
    elseif isEditorsFile(path) then
      local file = p.files[path]
      local text = format.readFile(absolute(path))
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
          dropHistory(path)
          p.files[path] = nil
          getFile(path)
          reread[#reread + 1] = path
        end
      end
      if path == "manifest.lua" then
        code = true
      end
    elseif path:match("%.lua$") then
      code = true
    else
      ecs.event.emit("onlr.disk", { path = path, kind = "asset", change = change })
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
  ecs.event.emit("onlr.disk", { kind = "files" })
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

-- Watches the project's folder and the folders in it with fs's recursive watch, which watches a folder that comes, such as one that git
-- makes again when it changes branches, and tells what it holds already; a watch that lost changes reads its folder again
-- (OpenECS-std DESIGN 10).
local function watchProject()
  local p = assert(P)
  local folder = absolute("")
  -- the folder that a change comes with is the project's folder and the path in it, ending with a slash
  local root = #folder:match("^(.-)[/\\]*$") + 2
  local watch, err = fs.watch(folder, function(at, name, change)
    local dir = at:sub(root, -2)
    if name == "" then
      if change == "overflow" then
        pending[dir] = "changed"
        changedAll(dir)
      end
    elseif name:sub(1, 1) == "." or name:match("%.new$") then
      return
    else
      pending[dir == "" and name or (dir .. "/" .. name)] = change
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

-- Opening and closing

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
  P = nil
  ecs.event.emit("onlr.closed")
end

local function close()
  local p = P
  if not p then
    return true
  end
  if isDirty() then
    local answer = ecs.dialog.showMessage("Close the project", "The project has changes that are not saved.",
      { "Save", "Do not save", "Cancel" })
    if answer == 1 then
      if not saveAll() then
        return false
      end
    elseif answer ~= 2 then
      return false
    end
  end
  -- a clean close keeps no copies of changes (DESIGN 13.6)
  if fs.info(p.folder) then
    fs.remove(absolute(RECOVERY))
  end
  forget(p)
  return true
end

-- The project's folder is gone, moved or deleted outside the editor: the editor says so once, and closes the project without saving, as
-- a save would make its folder again (DESIGN 13.2).
closeGone = function()
  local p = assert(P)
  ecs.log.warn(("The project's folder %s is gone: it was moved or deleted outside the editor, so the editor closed the project%s."):format(
    p.folder, isDirty() and ", and lost its changes that were not saved" or ""))
  forget(p)
end

-- Gives a project LÖVE's own definitions, for a code editor (DESIGN 4.3), when its .onlr/ lacks them, as a project that was
-- just made or cloned does.
local function addLove(folder)
  local definitions = home() .. "dependencies/love2d/library"
  if fs.info(definitions) and not fs.info(folder .. ".onlr/love2d") then
    fs.makeFolder(folder .. ".onlr")
    copyFolder(definitions, folder .. ".onlr/love2d")
  end
end

-- Where user-added packages live outside projects, when OpenECS has a tool folder.
local function userPackagesFolder()
  local tool = ecs.path.known("tool")
  return tool and (tool .. "packages/") or nil
end

-- Resolves the upstream folder of a package by name (ONLR's built-in/first-party first, then the user's packages folder).
local function packageSource(name)
  if type(name) ~= "string" or name == "onlr" or not name:match("^[%w_]+$") then
    return nil
  end
  if fs.info(home() .. "packages/" .. name .. "/manifest.lua") then
    return home() .. "packages/" .. name
  end
  local user = userPackagesFolder()
  if user and fs.info(user .. name .. "/manifest.lua") then
    return user .. name
  end
end

-- Offers to copy ONLR packages declared in manifest.packages when their folders are missing from packages/, e.g. in a freshly cloned git repo.
local function restoreMissingPackages(folder)
  local manifestText = format.readFile(folder .. "manifest.lua")
  local okRead, manifest = pcall(format.read, manifestText or "", folder .. "manifest.lua")
  if not okRead or type(manifest) ~= "table" or type(manifest.packages) ~= "table" then
    return
  end
  local missing = {}
  for _, name in ipairs(manifest.packages) do
    if type(name) == "string" and name ~= "onlr" and not fs.info(folder .. "packages/" .. name .. "/manifest.lua") and packageSource(name) then
      missing[#missing + 1] = name
    end
  end
  if #missing == 0 then
    return
  end
  local answer = ecs.dialog.showMessage("Restore packages",
    ("The project lists %s in manifest.lua, which %s missing from packages/. Restore from ONLR?"):format(
      table.concat(missing, ", "), #missing == 1 and "is" or "are"),
    { "Restore", "Skip" })
  if answer ~= 1 then
    return
  end
  for _, name in ipairs(missing) do
    local src = assert(packageSource(name))
    local ok, why = copyFolder(src, folder .. "packages/" .. name)
    if not ok then
      ecs.dialog.showMessage("Restore packages",
        ("The package %s could not be copied: %s"):format(name, tostring(why)), { "OK" })
    end
  end
end

---Opens the project that holds a file or a folder.
---@param folder string
---@param restoring boolean? true while the editor restores its own session, whose layout is the project's already
local function open(folder, restoring)
  folder = whole(folder)
  local info = fs.info(folder)
  if info and info.type ~= "folder" then
    folder = folder:match("^(.*)/[^/]*$") or "."
  end
  if folder:sub(-1) ~= "/" then
    folder = folder .. "/"
  end
  -- A file inside a project opens the project: the folder above that holds the manifest.
  local at = folder
  while not fs.info(at .. "manifest.lua") do
    local up = at:match("^(.*/)[^/]+/$")
    if not up then
      say(folder .. " is not a project of ONLR: it has no manifest.lua")
      return false
    end
    at = up
  end
  folder = at

  -- The project that is left keeps its layout and what the editor remembers of it, in its own session, written while it is still open, so
  -- the session names it (DESIGN 13.2). A fresh run of OpenECS keeps nothing, so it neither writes a project's session nor opens one.
  local fresh = ecs.app.isFresh()
  local leaving = not fresh and P and P.folder ~= folder and P.folder
  if leaving then
    local saved, message = ecs.session.save(leaving .. SESSION_FILE)
    if not saved then
      say(message or "The project's session is not saved.")
    end
  end
  if not close() then
    return false
  end

  -- A project that kept a session opens in it: the editor starts again there, about a second, and that session opens the project. Only a
  -- project opened while the editor restores its own session opens in the layout it has; so does one without a session, and one whose session
  -- does not open, such as in a test, which cannot start again.
  if not restoring and not fresh and fs.info(folder .. SESSION_FILE) then
    local opened, message = ecs.session.open(folder .. SESSION_FILE)
    if opened then
      return true
    end
    ecs.log.info((message or "The project's session is not opened") .. ", so the project opens in this layout.")
  end

  -- The editor works on a project that holds its own version of the engine (DESIGN 3.3).
  local ours, theirs = engineVersion(home() .. "packages/onlr/"), engineVersion(folder .. "packages/onlr/")
  if ours and theirs ~= ours then
    -- A project without the engine, such as one that was just cloned, gets it without a question about versions.
    local title = theirs and "Update the engine" or "Add the engine"
    local message = theirs
      and ("The project holds the engine %s, and this editor works with %s. Updating replaces packages/onlr/."):format(theirs, ours)
      or ("The project holds no engine. The editor adds its engine, %s, as packages/onlr/."):format(ours)
    local answer = ecs.dialog.showMessage(title, message, { theirs and "Update" or "Add", "Cancel" })
    if answer ~= 1 then
      return false
    end
    local done, why = replaceFolder(home() .. "packages/onlr", folder .. "packages/onlr")
    if not done then
      ecs.dialog.showMessage(title, ("The engine could not be copied, so the project stays as it was: %s"):format(tostring(why)), { "OK" })
      return false
    end
  end
  addLove(folder)
  restoreMissingPackages(folder)

  P = {
    folder = folder, files = {}, history = history.open("onlr"), chosen = { paths = {} }, tool = "move", settings = {},
    space = {}, typeNames = {}, typeFiles = {}, types = {}, answered = {}, shaders = {}, trees = {},
  }
  -- Ctrl+Z acts on the project's history in every panel, the console's and the files' too (DESIGN 13.6)
  history.useDefault(P.history)
  readSettings()
  scanTypes()
  getFile("manifest.lua")
  eachNodeFile(getFile)
  watchProject()

  for i = #recent, 1, -1 do
    if recent[i] == folder then
      table.remove(recent, i)
    end
  end
  table.insert(recent, 1, folder)
  recent[9] = nil
  if RECENT_FILE then
    format.writeFile(RECENT_FILE, format.write({ format = format.FORMAT, folders = recent }, "data"))
  end
  ecs.event.emit("onlr.opened", { folder = folder })
  offerRecovery()
  return true
end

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

-- What a new project's export leaves out (DESIGN 3.2, 14.1): ONLR's files that a game never reads, each package's ONLR.md and every
-- Lua file of ONLR's packages that starts with ---@meta, definitions for a code editor, whether the project holds the package yet or not
local function defaultExclude()
  local root, found = home() .. "packages/", {}
  local function visit(dir)
    for _, entry in ipairs(format.list(root .. dir)) do
      local path = dir .. entry.name
      if entry.type == "folder" then
        visit(path .. "/")
      elseif path:match("%.lua$") and (format.readFile(root .. path) or ""):match("^%-%-%-@meta") then
        found[#found + 1] = "packages/" .. path
      end
    end
  end
  visit("")
  table.sort(found)
  table.insert(found, 1, "packages/*/library/ONLR.md")
  return found
end

-- settings, from the Start panel (DESIGN 13.2): the game's name, the window's width and height and the names of ONLR's packages to copy
-- in; nil for the folder's name, 1280 by 720 and no package. A new project's filter is nearest, which keeps pixel art sharp (DESIGN 3.2)
local function new(folder, settings)
  settings = settings or {}
  local packagesList = {}
  for _, pkg in ipairs(settings.packages or {}) do
    if pkg ~= "onlr" then
      packagesList[#packagesList + 1] = pkg
    end
  end
  table.sort(packagesList)
  folder = whole(folder)
  if folder:sub(-1) ~= "/" then
    folder = folder .. "/"
  end
  fs.makeFolder(folder)
  if #format.list(folder) > 0 then
    say(folder .. " is not empty, so no project is made in it")
    return false
  end
  local name = settings.name and settings.name ~= "" and settings.name or folder:match("([^/]+)/$") or "game"
  local function write(path, text)
    format.writeFile(folder .. path, text)
  end
  write("main.lua", '-- Code outside functions runs in the editor too, when it draws the node view.\n'
    .. '-- The game\'s own start goes in love.load.\nrequire("packages.onlr").start()\n')
  write("conf.lua", 'function love.conf(t)\n  require("packages.onlr").conf(t)\nend\n')
  write("manifest.lua", format.write({
    format = format.FORMAT, name = name, id = name:lower():gsub("[^%w]", ""), gameVersion = "0.1.0", loveVersion = "11.5",
    startNode = "nodes/start.lua", window = { width = settings.width or 1280, height = settings.height or 720 },
    defaultFilter = "nearest", packages = #packagesList > 0 and packagesList or nil, exclude = defaultExclude(),
  }, "manifest"))
  write(".gitignore", ".onlr/\nout/\npackages/\n")
  write(".luarc.json", '{\n  "runtime.version": "LuaJIT",\n'
    .. '  "runtime.path": ["?.lua", "?/init.lua", "packages/?.lua", "packages/?/init.lua"],\n'
    .. '  "workspace.library": [".onlr"],\n'
    .. '  "diagnostics.disable": ["different-requires"]\n}\n')
  -- ira-scripts/ and ira-shaders/ are there for the Script and Shader workspaces' files panels, which start in them (DESIGN 13.1)
  for _, dir in ipairs({ "components", "shared", "nodes", "ira-scripts", "ira-shaders", "packages", ".onlr" }) do
    fs.makeFolder(folder .. dir)
  end
  write("nodes/start.lua", format.write({ format = format.FORMAT, id = format.newId({}), name = "Start" }, "node"))
  copyFolder(home() .. "packages/onlr", folder .. "packages/onlr")
  for _, package in ipairs(settings.packages or {}) do
    local src = packageSource(package)
    if src then
      copyFolder(src, folder .. "packages/" .. package)
    end
  end
  addLove(folder)
  restoreMissingPackages(folder)
  return open(folder)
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
  local p = assert(P)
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
  if value == default then
    t[field] = nil
  else
    t[field] = value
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

-- The node's components whose types need a type, in the order of their names, as the preview answered their needs (DESIGN 6.6).
local function neededBy(node, typeName)
  local list = {}
  for name in pairs(node and node.components or {}) do
    local info = P and P.types[name]
    for _, need in ipairs(info and info.needs or {}) do
      -- a need of one of many names it only while the node has no other of them (DESIGN 6.6)
      local named, others = false, false
      for _, one in ipairs(type(need) == "table" and need or { need }) do
        if one == typeName then
          named = true
        elseif node.components[one] then
          others = true
        end
      end
      if named and not others and name ~= typeName then
        list[#list + 1] = name
      end
    end
  end
  table.sort(list)
  return list
end

-- Returns sorted component type names on node (other than typeName) that conflict symmetrically with typeName.
local function conflictsOf(node, typeName)
  if not (P and node) then
    return {}
  end
  local info = P.types[typeName]
  local listed = {}
  for _, clash in ipairs(info and info.conflicts or {}) do
    listed[clash] = true
  end
  local out = {}
  for other in pairs(node.components or {}) do
    if other ~= typeName then
      local clash = listed[other] == true
      if not clash then
        local otherInfo = P.types[other]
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
local function addComponent(file, paths, typeName)
  return edit("Add " .. typeName, function(touch)
    touch(file)
    for _, node in ipairs((nodesOf(file, paths))) do
      local function add(name, seen)
        if seen[name] then
          return
        end
        seen[name] = true
        local info = P and P.types[name]
        for _, need in ipairs(info and info.needs or {}) do
          -- of a need of one of many, the first, when the node has none of them (DESIGN 6.6)
          local names, has = type(need) == "table" and need or { need }, false
          for _, one in ipairs(names) do
            has = has or node.components[one] ~= nil
          end
          if not has or #names == 1 then
            add(names[1], seen)
          end
        end
        if not node.components[name] then
          resolve.component(target(node, true), name, true)
        end
      end
      local seen = {}
      add(typeName, seen)
      if typeName == "physics.body" and P and P.types["physics.collider"] ~= nil and not hasPhysicsCollider(node) then
        add("physics.collider", seen)
      end
    end
  end)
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
      local needing = neededBy(node, typeName)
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
  local p = assert(P)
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
      local p = assert(P)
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
  assert(P).nodeFiles = nil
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
  local types = assert(P).blockTypes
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

local function syncManifestPackages(addName, removeName)
  local file = getFile("manifest.lua")
  if not (file and file.data) then
    return
  end
  local list, has = {}, {}
  for _, name in ipairs(type(file.data.packages) == "table" and file.data.packages or {}) do
    if name ~= "onlr" and name ~= removeName and not has[name] then
      has[name] = true
      list[#list + 1] = name
    end
  end
  if addName and addName ~= "onlr" and not has[addName] then
    list[#list + 1] = addName
  end
  table.sort(list)
  local nextList = #list > 0 and list or nil
  if format.same(file.data.packages, nextList) then
    return
  end
  file.data.packages = nextList
  local text = format.write(file.data, "manifest")
  file.text = text
  if not file.dirty then
    writeFile("manifest.lua", text)
    file.saved, file.disk = text, text
  end
end

-- Copies a package of ONLR's into the project when the project lacks it, as Scale to window does push (DESIGN 11.2,
-- 11.10, 13.10), and makes its types known.
---@param name string such as "push"
---@return boolean done
---@return string? message why it is not
local function addPackage(name)
  if fs.info(absolute("packages/" .. name .. "/manifest.lua")) then
    syncManifestPackages(name, nil)
    return true
  end
  local src = packageSource(name)
  if not src then
    return false, ("ONLR's %s package is not in %spackages/."):format(name, home())
  end
  copyFolder(src, absolute("packages/" .. name))
  syncManifestPackages(name, nil)
  scanTypes()
  forgetTypes(assert(P))
  -- the preview loads the packages' types when it starts, so it starts again before the panels ask it of the new ones
  require("runners").restartPreview()
  ecs.event.emit("onlr.types")
  return true
end

-- Scales the game to the window, as one click of the project settings does (DESIGN 11.10): the push package, copied from ONLR's
-- own when the project lacks it, and a push.screen of the window's size on the top node, which is made when there is none.
---@return boolean done
---@return string? message why it is not
local function scaleToWindow()
  local manifest = getFile("manifest.lua")
  local data = manifest and manifest.data
  if not data then
    return false, "The manifest does not load."
  end
  local added, why = addPackage("push")
  if not added then
    return false, why
  end
  -- the top node that the manifest names, else nodes/top.lua, the one there or a new one, as a reset of Top node leaves the file
  local named = type(data.topNode) == "string" and data.topNode or nil
  local top = named and fs.info(absolute(named)) and named or "nodes/top.lua"
  if not fs.info(absolute(top)) then
    local ok, message = newNodeFile(top)
    if not ok then
      return false, message
    end
  end
  local file = getFile(top)
  if not (file and file.data) then
    return false, top .. " is not a node file that loads."
  end
  local window = type(data.window) == "table" and data.window or {}
  local changed = edit("Scale the game to the window", function(touch)
    touch("manifest.lua").topNode = top
    touch(top)
    local first = tree(top).first
    local screen = resolve.component(target(first, true), "push.screen", true)
    screen.width, screen.height = window.width or 800, window.height or 600
  end)
  return changed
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

-- Files: renaming, moving and deleting (DESIGN 13.7)

local function typeOfScript(path)
  local name = path:match("^components/(.*)%.lua$")
  return name and name:gsub("/init$", ""):gsub("/", ".")
end

-- Changes every path and type name that names a file, in every node file and in the manifest.
local function renameNames(from, to)
  local p = assert(P)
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
  local p = assert(P)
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
  if not P then
    return {}
  end
  -- kept until the watcher sees a file under nodes/ come or go, or the editor makes or renames one
  if P.nodeFiles then
    return P.nodeFiles
  end
  local list = {}
  eachNodeFile(function(path)
    list[#list + 1] = path
  end)
  table.sort(list)
  P.nodeFiles = list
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
  if P then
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

-- The Packages panel (DESIGN 11.2, 13.11): ONLR's packages beside the project's, and what of the project uses one.

-- A package's manifest, read as data, or nil.
local function packageManifest(folder)
  local text = format.readFile(folder .. "manifest.lua")
  local ok, data = pcall(format.read, text or "", "manifest.lua")
  return ok and type(data) == "table" and data or nil
end

-- Whether a version, "1.2.3", is older than another.
local function older(a, b)
  local x, y = {}, {}
  for n in tostring(a):gmatch("%d+") do
    x[#x + 1] = tonumber(n)
  end
  for n in tostring(b):gmatch("%d+") do
    y[#y + 1] = tonumber(n)
  end
  for i = 1, math.max(#x, #y) do
    if (x[i] or 0) ~= (y[i] or 0) then
      return (x[i] or 0) < (y[i] or 0)
    end
  end
  return false
end

-- What packages() found last, kept until a package or the project's files change, as the panels that show it draw it again on each
-- hover, and finding it reads every package's folder and manifest (DESIGN 13.11).
local packagesFound

-- The folders of a folder, or none when it is not there, as the user's packages folder is until the user makes it.
local function folders(dir)
  local out = {}
  for _, entry in ipairs(format.list(dir)) do
    if entry.type == "folder" then
      out[#out + 1] = entry.name
    end
  end
  return out
end

-- The packages that ONLR ships, but the engine, and the project's, by name: each with ONLR's manifest, the project's, whether
-- the project's is older than ONLR's, and the component types that the project's holds.
---@return { name: string, group: "builtin"|"firstParty"|"user", ours: table?, user: table?, theirs: table?, older: boolean, types: string[] }[]
local function packages()
  if packagesFound then
    return packagesFound
  end
  local byName, list = {}, {}
  local function add(name, key, manifest)
    if name == "onlr" or not manifest then
      return
    end
    if not byName[name] then
      byName[name] = { name = name, older = false, group = "user" }
      list[#list + 1] = byName[name]
    end
    byName[name][key] = manifest
  end
  for _, name in ipairs(folders(home() .. "packages")) do
    add(name, "ours", packageManifest(home() .. "packages/" .. name .. "/"))
  end
  local user = userPackagesFolder()
  if user then
    for _, name in ipairs(folders(user)) do
      if not (byName[name] and byName[name].ours) then
        add(name, "user", packageManifest(user .. name .. "/"))
      end
    end
  end
  if P then
    for _, name in ipairs(folders(absolute("packages"))) do
      add(name, "theirs", packageManifest(absolute("packages/" .. name .. "/")) or { name = name })
    end
  end
  for _, entry in ipairs(list) do
    entry.types = {}
    if entry.theirs then
      local components = absolute("packages/" .. entry.name .. "/components")
      for _, file in ipairs(format.list(components)) do
        if file.type == "file" and file.name:match("%.lua$") then
          entry.types[#entry.types + 1] = entry.name .. "." .. file.name:gsub("%.lua$", "")
        end
      end
      table.sort(entry.types)
    end
    local upstream = entry.ours or entry.user
    if entry.ours then
      entry.group = type(entry.ours.library) == "table" and "firstParty" or "builtin"
    else
      entry.group = "user"
    end
    entry.older = upstream ~= nil and entry.theirs ~= nil and older(entry.theirs.version, upstream.version)
  end
  table.sort(list, function(a, b)
    return a.name < b.name
  end)
  packagesFound = list
  return list
end

for _, name in ipairs({ "onlr.packages", "onlr.opened", "onlr.closed", "onlr.disk" }) do
  ecs.event.subscribe(name, function()
    packagesFound = nil
  end)
end

-- What of the project uses a package, each a file and how: a node of a node file with one of its component types, or a file of the
-- project's own, outside packages/, that requires it, a graph that names one of its types, or one that names one of its files.
---@param name string
---@return { file: string, how: string }[]
local function packageUses(name)
  local uses = {}
  if not P then
    return uses
  end
  local prefix, own = name .. ".", "packages/" .. name .. "/"
  local seen = {}
  local function use(file, how)
    if not seen[file] then
      seen[file] = true
      uses[#uses + 1] = { file = file, how = how }
    end
  end
  for _, file in ipairs(nodeFiles()) do
    -- a package's own node files use its types, as its components do, and are not the project's uses
    for _, node in ipairs(file:sub(1, #own) ~= own and tree(file).order or {}) do
      for typeName in pairs(node.components) do
        if typeName:sub(1, #prefix) == prefix then
          use(file, typeName .. " on " .. (node.name or node.path))
        end
      end
    end
  end
  local quoted = name:gsub("%p", "%%%0")
  walk("", function(path)
    -- the packages' own files, the engine's too, are not the project's uses: they name one another in their comments and definitions
    if seen[path] or not path:match("%.lua$") or path:match("^packages/") or path:match("^build/") then
      return
    end
    local text = format.readFile(absolute(path)) or ""
    if path == "manifest.lua" then
      -- the manifest names a package's file as a node or an icon; its exclude, which leaves the package's definitions out, is no use
      local manifest = getFile("manifest.lua")
      local fields = format.copy(manifest and manifest.data or {})
      fields.exclude = nil
      text = format.write(fields, "data")
    end
    if text:match("require%s*%(?%s*[\"']" .. quoted .. "[\"'.]") then
      use(path, "requires " .. name)
    elseif text:match("[\"']" .. quoted .. "%.[%w_]+[\"']") and (path:match("ira%-scripts/") or path:match("ira%-shaders/")) then
      use(path, "names a type of " .. name)
    elseif text:find(own, 1, true) then
      use(path, "names a file of " .. name)
    end
  end)
  table.sort(uses, function(a, b)
    return a.file < b.file
  end)
  return uses
end

-- After a package came, went or changed: its types known again, and the preview started again, as it loads them when it starts.
local function packagesChanged()
  scanTypes()
  forgetTypes(assert(P))
  require("runners").restartPreview()
  ecs.event.emit("onlr.types")
  ecs.event.emit("onlr.packages")
end

-- Replaces a package of ONLR's in the project with ONLR's version, edits in its folder lost (DESIGN 11.2).
---@return boolean done
---@return string? message
local function updatePackage(name)
  if not P or not name:match("^[%w_]+$") or name == "onlr" then
    return false, "No such package."
  end
  local src = packageSource(name)
  if not src then
    return false, ("ONLR has no package %s; it is the project's own."):format(name)
  end
  local done, why = replaceFolder(src, absolute("packages/" .. name))
  if not done then
    return false, ("%s could not be copied, so the project keeps its own: %s"):format(name, tostring(why))
  end
  packagesChanged()
  return true
end

-- Removes a package from the project, refused while anything uses it (DESIGN 11.2).
---@return boolean done
---@return string? message
local function removePackage(name)
  if not P or not name:match("^[%w_]+$") or name == "onlr" then
    return false, "No such package."
  end
  if not fs.info(absolute("packages/" .. name)) then
    return true
  end
  local uses = packageUses(name)
  if #uses > 0 then
    return false, ("%s is used by %d file%s, such as %s."):format(name, #uses, #uses == 1 and "" or "s", uses[1].file)
  end
  removeFolder(absolute("packages/" .. name))
  syncManifestPackages(nil, name)
  packagesChanged()
  return true
end

-- The project's packages that nothing uses, which Remove unused takes away.
---@return string[]
local function unusedPackages()
  local list = {}
  for _, entry in ipairs(packages()) do
    if entry.theirs and #packageUses(entry.name) == 0 then
      list[#list + 1] = entry.name
    end
  end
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
  local chosen = assert(P).chosen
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
  for other, file in pairs(assert(P).files) do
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

-- The functions

-- Whether two choices are the same nodes, in the same order.
local function sameChoice(a, b)
  if a.file ~= b.file or #a.paths ~= #b.paths then
    return false
  end
  for i, path in ipairs(a.paths) do
    if b.paths[i] ~= path then
      return false
    end
  end
  return true
end

---Chooses nodes. Choosing is a record of the history, between the changes, and never marks a file unsaved (DESIGN 13.6).
---A choice right after a change, in the same frame, belongs to the change's record. A choice that the user did not make,
---such as a node view's own when it gets the focus, is no record.
---@param file string?
---@param paths string[]?
---@param unrecorded boolean?
---@param held boolean? the node that holds a graph, which the graph chose: the files panel stays where it is (DESIGN 13.7, 13.9)
local function choose(file, paths, unrecorded, held)
  local p = assert(P)
  -- A copy, so that the caller's list does not change a record.
  local chosen = { file = file, paths = format.copy(paths or {}), held = held or nil }
  if not unrecorded and not sameChoice(p.chosen, chosen) then
    if p.joinable and p.joinable == p.last then
      p.joinable.chosen.after = chosen
    else
      push({ label = "Choose", files = {}, chosen = { before = p.chosen, after = chosen } })
      p.joinable = nil
    end
  end
  p.chosen = chosen
  ecs.event.emit("onlr.chosen", p.chosen)
end

-- Where the dialogs of New project and Open project start: in the folder that holds the open project, or the one opened last, so a
-- project beside it is a click away; nil, the system's choice, when there is none (DESIGN 13.2).
local function besideProject()
  local last = P and P.folder or recent[1]
  return last and last:match("^(.*[/\\])[^/\\]+[/\\]?$") or nil
end

-- Puts a file back as it is on disk, and takes its records out of the history: when a panel that showed it closes with its changes
-- unsaved, as OpenECS closes it only after the user chose Discard (DESIGN 13.6).
local function discard(path)
  local p = P
  local file = p and p.files[path]
  if not p or not file or not file.dirty then
    return
  end
  dropHistory(path)
  if file.recovered then
    fs.remove(absolute(RECOVERY .. path))
  end
  p.files[path] = nil
  getFile(path)
  emitChanged({ path }, true)
end

local functions = {
  open = { sig = "void(string folder)", doc = "Open a project's folder", fn = function(folder)
    open(folder)
  end },
  create = { sig = "bool(string folder, value settings)", doc = "Make a new project in an empty folder, and open it\n@param settings name, width, height and packages, a list of ONLR's packages' names", fn = function(folder, settings)
    return new(folder, settings)
  end },
  close = { sig = "bool()", doc = "Close the project, after asking about unsaved work", fn = close },
  discard = { sig = "void(string path)", doc = "Put a file back as it is on disk, without the editor's changes that are not saved", fn = discard },
  openProject = { sig = "void()", doc = "Open project", fn = function()
    ecs.dialog.show({ type = "openFolder", location = besideProject() }, function(files)
      if files and files[1] then
        open(files[1])
      end
    end)
  end },
  recent = { sig = "value()", doc = "The folders of the projects opened last that are still there", fn = function()
    local there = {}
    for _, folder in ipairs(recent) do
      if fs.info(folder .. "manifest.lua") then
        there[#there + 1] = folder
      end
    end
    return there
  end },
  bringIn = { sig = "value(string path)", doc = "A file's path in the project: a file from outside it is copied in, by its kind, after asking\n@param path A path in the project or anywhere\n@return The path from the project's folder, or nil when the user declines", fn = function(path)
    return P and bringIn(path) or nil
  end },
  folder = { sig = "string()", doc = "The open project's folder, ending with a slash, or an empty text", fn = function()
    return P and P.folder or ""
  end },
  home = { sig = "string()", doc = "ONLR's own folder, which holds packages/ and plugins/", fn = home },
  file = { sig = "value(string path)", doc = "A data file of the project, as the editor holds it", fn = getFile },
  text = { sig = "string(string path)", doc = "A data file's text, as the editor would write it now", fn = function(path)
    local file = getFile(path)
    return file and file.text or ""
  end },
  manifest = { sig = "value()", doc = "The manifest's table", fn = function()
    local file = getFile("manifest.lua")
    return file and file.data
  end },
  setManifest = { sig = "void(string field, value value)", doc = "Set a field of the manifest; a dot names a field of a table, as window.width", fn = function(field, value)
    edit("Change " .. field, function(touch)
      local t = touch("manifest.lua")
      if not t then
        return
      end
      local last
      for part in field:gmatch("[^.]+") do
        if last then
          t[last] = type(t[last]) == "table" and t[last] or {}
          t = t[last]
        end
        last = part
      end
      t[last] = value
    end, mergeKey("manifest.lua", {}, field))
  end },
  setManifestFields = { sig = "void(value fields, string label, value unset)", doc = "Set or unset several fields of the manifest as one change", fn = function(changes, label, unset)
    edit(label or "Change manifest", function(touch)
      local t = touch("manifest.lua")
      if not t then
        return
      end
      local function setAt(field, value)
        local at, last = t, nil
        for part in field:gmatch("[^.]+") do
          if last then
            at[last] = type(at[last]) == "table" and at[last] or {}
            at = at[last]
          end
          last = part
        end
        if last then
          at[last] = value
        end
      end
      for field, value in pairs(changes or {}) do
        setAt(field, value)
      end
      for _, field in ipairs(unset or {}) do
        setAt(field, nil)
      end
    end)
  end },
  heldFiles = { sig = "value(string kind)", doc = "The paths of the files of a kind that the editor holds, such as graph, in order", fn = function(kind)
    local list = {}
    for path, file in pairs(P and P.files or {}) do
      if file.kind == kind then
        list[#list + 1] = path
      end
    end
    table.sort(list)
    return list
  end },
  nodeFiles = { sig = "value()", doc = "The paths of the project's node files, in order", fn = nodeFiles },
  filesEnding = { sig = "value(value endings)", doc = "The project's files whose endings are among these, such as { \"png\" }, in order, without the packages' and the build's", fn = filesEnding },
  holderOf = { sig = "value(string path)", doc = "The node file and the node that hold a graph, or nil", fn = function(path)
    local name, node = holderOf(path)
    return name and { file = name, node = node } or nil
  end },
  nodeFilesUsing = { sig = "value(string path)", doc = "The node files whose nodes use a graph: an ira-script as their component, an ira-shader by its path in a value", fn = function(path)
    return P and nodeFilesUsing(path) or {}
  end },
  nodeFilesWith = { sig = "value<string[]>(string type)", doc = "The node files whose nodes, their instances' among them, have a component of a type", fn = function(typeName)
    return P and nodeFilesWith(typeName) or {}
  end },
  tree = { sig = "value(string path)", doc = "The nodes of a node file, with its instances' nodes", fn = function(path)
    return P and tree(path)
  end },
  typeNames = { sig = "value()", doc = "The names of the project's component types, in order", fn = function()
    return P and P.typeNames or {}
  end },
  typeFile = { sig = "string(string type)", doc = "The file of a component type", fn = function(name)
    return P and P.typeFiles[name] or ""
  end },
  typeInfo = { sig = "value(string type)", doc = "What the preview answered of a type: its properties, or nil; after a change, the old answer until the new one comes", fn = function(name)
    return P and P.types[name]
  end },
  shaderInfo = { sig = "value(string path)", doc = "What the preview answered of a shader: its values, and its error or warning; nil until it answers", fn = function(path)
    return P and P.shaders[path]
  end },
  setShaderInfo = { sig = "void(string path, value info)", doc = "Keep what the preview answered of a shader; nil forgets it, so it is asked again", fn = function(path, info)
    if P then
      P.shaders[path] = info
      ecs.event.emit("onlr.types")
    end
  end },
  forgetShaders = { sig = "void()", doc = "Forget what the preview answered of every shader, so each is asked again", fn = function()
    if P then
      P.shaders = {}
      ecs.event.emit("onlr.types")
    end
  end },
  typeAnswered = { sig = "bool(string type)", doc = "Whether the preview answered of a type since the types last changed", fn = function(name)
    return P ~= nil and P.answered[name] == true
  end },
  setTypeInfo = { sig = "void(string type, value info)", doc = "Keep what the preview answered of a type; nil asks it again, and the old answer stays until then", fn = function(name, info)
    if P then
      P.types[name] = info or P.types[name]
      P.answered[name] = info ~= nil or nil
      P.trees = {}
      ecs.event.emit("onlr.types")
    end
  end },
  chosen = { sig = "value()", doc = "The chosen nodes: their file, and their paths", fn = function()
    return P and P.chosen or { paths = {} }
  end },
  choose = { sig = "void(string file, value paths, bool unrecorded, bool held)", doc = "Choose nodes of a node file; unrecorded keeps it out of the history, for a choice that the user did not make; held is the holder of a graph, which the files panel does not follow", fn = choose },
  tool = { sig = "string()", doc = "The chosen tool: move, turn, scale or shape", fn = function()
    return P and P.tool or "move"
  end },
  setTool = { sig = "void(string tool)", doc = "Choose a tool", fn = function(tool)
    if P then
      P.tool = tool
      ecs.event.emit("onlr.tool", tool)
    end
  end },
  setting = { sig = "value(string name)", doc = "A setting that the editor keeps for the project, such as grid or snap", fn = function(name)
    return P and P.settings[name]
  end },
  setSetting = { sig = "void(string name, value value)", doc = "Set such a setting", fn = function(name, value)
    if P then
      P.settings[name] = value
      writeSettings()
      ecs.event.emit("onlr.settings", name)
    end
  end },
  setField = { sig = "bool(string file, value paths, string field, value value)", doc = "Set a field of nodes", fn = setField },
  setFields = { sig = "bool(string file, value changes, string label)",
    doc = "Set fields of many nodes as one change: changes holds each node's fields by its path", fn = setFields },
  pasteValues = { sig = "bool(string file, value paths, string type, value values)", doc = "Give the nodes' components of a type the values of another, as one change", fn = pasteValues },
  setProperty = { sig = "bool(string file, value paths, string type, string property, value value)",
    doc = "Set a value of the nodes' components; nil puts back the default, or the base's value", fn = setProperty },
  setValues = { sig = "bool(string file, value paths, string type, value values, string label, string merge)",
    doc = "Set some values of the nodes' components of a type, as one change; the changes of one merge, such as a stroke of the Brush, are one", fn = setValues },
  addComponent = { sig = "bool(string file, value paths, string type)", doc = "Add a component to nodes", fn = addComponent },
  moveComponent = { sig = "bool(string file, value paths, string type, int steps)",
    doc = "Move the nodes' component of a type up, with negative steps, or down in their order", fn = moveComponent },
  removeComponent = { sig = "bool(string file, value paths, string type)", doc = "Remove a component from nodes", fn = removeComponent },
  neededBy = { sig = "value(value node, string type)", doc = "The node's components whose types need a type (DESIGN 6.6)", fn = neededBy },
  conflictsOf = { sig = "value(value node, string type)", doc = "The node's components that conflict with a type (DESIGN 6.6)", fn = conflictsOf },
  hasPhysicsCollider = { sig = "bool(value node)", doc = "Whether a node or its children hold physics.collider", fn = hasPhysicsCollider },
  giveValues = { sig = "bool(string file, value paths, string type, string toType, string property, string toProperty)",
    doc = "Give a component's values to another type, or one value to another property", fn = giveValues },
  dropChange = { sig = "bool(string file, string instance, string key)", doc = "Drop a change of an instance", fn = dropChange },
  addNode = { sig = "string(string file, string parent, value entry)", doc = "Add a node under another; gives its id", fn = addNode },
  addInstance = { sig = "string(string file, string parent, string base, double x, double y)",
    doc = "Add an instance of a node file under a node; gives its id", fn = addInstance },
  deleteNodes = { sig = "bool(string file, value paths)", doc = "Delete nodes, with all under them", fn = deleteNodes },
  duplicate = { sig = "value(string file, value paths)", doc = "Duplicate nodes; gives the copies' ids", fn = duplicate },
  copyNodes = { sig = "int(string file, value paths)", doc = "Copy nodes", fn = copyNodes },
  paste = { sig = "value(string file, string parent)", doc = "Paste the copied nodes under a node; gives their ids", fn = paste },
  moveNodes = { sig = "bool(string file, value paths, string parent, int index)", doc = "Move nodes under another node", fn = moveNodes },
  saveAsNodeFile = { sig = "bool(string file, value paths, value newFiles)",
    doc = "Write nodes to new node files, paths[i] to newFiles[i], and put an instance of each in its place, as one change", fn = saveAsNodeFile },
  scaleToWindow = { sig = "void()", doc = "Scale the game to the window: a push.screen of the window's size on the top node", fn = function()
    local _, message = scaleToWindow()
    if message then
      say(message)
    end
  end },
  newNodeFile = { sig = "bool(string path, string base)", doc = "Make a node file; with a base, a variant of it", fn = newNodeFile },
  newTileset = { sig = "bool(string path, value settings)", doc = "Make a tileset in tilesets/: with settings, of their image, tileWidth, tileHeight, margin and spacing; else one whose image a code editor names", fn = newTileset },
  newScript = { sig = "bool(string path)", doc = "Make a script from the template", fn = newScript },
  addPackage = { sig = "bool(string name)", doc = "Copy a package of ONLR's, such as push, into the project when it lacks it", fn = function(name)
    local ok, why = addPackage(name)
    if ok then
      ecs.event.emit("onlr.packages")
    end
    return ok, why
  end },
  packages = { sig = "value()", doc = "ONLR's packages and the project's: name, ours and theirs, their manifests, and whether the project's is older", fn = packages },
  packageUses = { sig = "value(string name)", doc = "What of the project uses a package: a list of file and how", fn = packageUses },
  updatePackage = { sig = "bool(string name)", doc = "Replace a package of the project with ONLR's version", fn = updatePackage },
  removePackage = { sig = "bool(string name)", doc = "Remove a package from the project, refused while anything uses it", fn = removePackage },
  unusedPackages = { sig = "value()", doc = "The project's packages that nothing uses", fn = unusedPackages },
  added = { sig = "void(string path)", doc = "Tell that a part of the editor wrote a new data file, such as a node file or a tileset that Import made, so it is read and shown", fn = function(path)
    getFile(path)
    emitChanged({ path }, true)
  end },
  newGraph = { sig = "bool(string path)", doc = "Make a graph: an ira-script in ira-scripts/, an ira-shader in ira-shaders/", fn = newGraph },
  graphKind = { sig = "value(string path)", doc = "A graph's kind by its folder: script or shader, or nil for another file", fn = graphKind },
  isNodeFile = { sig = "bool(string path)", doc = "Whether a path of the project is a node file: a Lua file of nodes/, or of a package's nodes/", fn = isNodeFile },
  graphType = { sig = "value(string path)", doc = "The component type of an ira-script's file, such as door or bump.door, or nil", fn = graphType },
  blockTypes = { sig = "value()", doc = "What the preview answered of the types of blocks, by their names, or nil until it answers", fn = function()
    return P and P.blockTypes
  end },
  setBlockTypes = { sig = "void(value types)", doc = "Keep what the preview answered of the types of blocks; nil forgets it", fn = function(types)
    if P then
      P.blockTypes = types
      ecs.event.emit("onlr.types")
    end
  end },
  renameFile = { sig = "bool(string from, string to)", doc = "Rename or move a file, and change what names it", fn = renameFile },
  usersOf = { sig = "value(string path)", doc = "The data files that name a file", fn = usersOf },
  isDirty = { sig = "bool()", doc = "Whether a file has changes that are not saved", fn = isDirty },
  unsavedFiles = { sig = "value<string[]>()", doc = "The files with changes that are not saved\n@return Their paths in the project's folder, by name", fn = unsavedFiles },
  save = { sig = "void()", doc = "Save", fn = function()
    saveAll()
  end },
  saveAll = { sig = "bool()", doc = "Save every file with changes; false when one is not saved", fn = saveAll },
  saveFile = { sig = "bool(string path)", doc = "Save one data file", fn = function(path)
    local file = P and P.files[path]
    if not file then
      return true
    end
    local ok = saveFile(file)
    if ok then
      ecs.event.emit("onlr.saved", { files = { path } })
    end
    return ok
  end },
  undo = { sig = "void()", doc = "Undo the project's last change or choice", fn = function()
    if P then
      history.undoIn(P.history)
    end
  end },
  redo = { sig = "void()", doc = "Redo the project's last change or choice that was undone", fn = function()
    if P then
      history.redoIn(P.history)
    end
  end },
  historyState = { sig = "value()", doc = "The project's history: how many records are done, and how many it holds", fn = function()
    local state = P and history.state(P.history)
    return { position = state and state.position or 0, count = state and #state.records or 0 }
  end },
  openPath = { sig = "void(string path)", doc = "Open the project that holds a file or a folder", fn = function(path)
    open(path)
  end },
}

-- The projects opened last, as the tool's data folder keeps them; a file that cannot be read, or that another editor writes now, gives none.
if RECENT_FILE and fs.info(RECENT_FILE) then
  local kept = format.read(format.readFile(RECENT_FILE) or "", RECENT_FILE)
  recent = type(kept) == "table" and type(kept.folders) == "table" and kept.folders or {}
end

-- A session, the tool's own or a project's, names the project that was open, which opens again in its layout (DESIGN 13.2).
ecs.plugin.register({
  stateVersion = 2,
  saveState = function()
    return { folder = P and P.folder }
  end,
  restoreState = function(saved, version)
    if version == 2 and type(saved) == "table" and saved.folder and fs.info(saved.folder .. "manifest.lua") then
      open(saved.folder, true)
    end
  end,
})

-- The other parts call the functions themselves; init.lua registers them as the plugin's (DESIGN 13.1).
---@type table<string, any>
local part = { functions = functions }
-- One change of the history, for a part that edits a file of its own kind, as the graph panel does its graph (DESIGN 13.6, 13.9).
part.edit = edit
for name, entry in pairs(functions) do
  part[name] = entry.fn
end
return part
