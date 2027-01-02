-- The open project (DESIGN 13.1): opening, making and closing one, and the functions that the panels call, which the parts below give:
-- projectfiles.lua, its files, history, saving and watch; projectedits.lua, the changes of its files; projectpackages.lua, its packages.
-- Panels show the project, change it through these functions, and hear of changes through its events. No panel is here.

local ecs = require("ecs")
local fs = require("fs")
local format = require("format")
local history = require("history")
local cache = require("projectfiles")
local edits = require("projectedits")
local assets = require("projectassets")
local packaging = require("projectpackages")
local uses = require("projectuses")
local layers = require("projectlayers")
local drawings = require("drawings")
local say, absolute, there, bringIn, isNodeFile = cache.say, cache.absolute, cache.there, cache.bringIn, cache.isNodeFile
local graphKind, graphType, eachNodeFile, getFile = cache.graphKind, cache.graphType, cache.eachNodeFile, cache.getFile
local tree, scanTypes, emitChanged, dropHistory = cache.tree, cache.scanTypes, cache.emitChanged, cache.dropHistory
local push, edit, RECOVERY, saveFile, offerRecovery = cache.push, cache.edit, cache.RECOVERY, cache.saveFile, cache.offerRecovery
local saveAll, unsavedFiles, isDirty, readSettings = cache.saveAll, cache.unsavedFiles, cache.isDirty, cache.readSettings
local writeSettings, watchProject, copyFolder = cache.writeSettings, cache.watchProject, cache.copyFolder
local replaceFolder, whole, home, engineVersion = cache.replaceFolder, cache.whole, cache.home, cache.engineVersion
local forget = cache.forget
local mergeKey, setFields, setNodes = edits.mergeKey, edits.setFields, edits.setNodes
local revert, setValues, pasteValues = edits.revert, edits.setValues, edits.pasteValues
local neededBy, conflictsOf = edits.neededBy, edits.conflictsOf
local addComponent, moveComponent = edits.addComponent, edits.moveComponent
local giveValues, dropChange, addInstance = edits.giveValues, edits.dropChange, edits.addInstance
local duplicate, copyNodes = edits.duplicate, edits.copyNodes
local paste, moveNodes, saveAsNodeFile = edits.paste, edits.moveNodes, edits.saveAsNodeFile
local newFile = assets.newFile
local nodeFiles, filesEnding, nodeFilesUsing = assets.nodeFiles, assets.filesEnding, assets.nodeFilesUsing
local nodeFilesWith, holderOf = assets.nodeFilesWith, assets.holderOf
local packageSource, restoreMissingPackages = packaging.packageSource, packaging.restoreMissingPackages
local addPackage, scaleToWindow = packaging.addPackage, packaging.scaleToWindow
local packages, packageUses, updatePackage = packaging.packages, packaging.packageUses, packaging.updatePackage
local removePackage, changePackages, unusedPackages = packaging.removePackage, packaging.changePackages, packaging.unusedPackages
local usesOfPackages = packaging.usesOfPackages
local missingPackageTypes, addPackageComponent = packaging.missingPackageTypes, packaging.addPackageComponent

-- The folders of the projects opened last, newest first: the tool's own, in its data folder, which every version shares, so a restart in a
-- project's session, which holds that project's state alone, keeps them (DESIGN 13.2).
-- A project's own session, in its .onlr/ (DESIGN 13.2).
local SESSION_FILE = ".onlr/session.lua"

local RECENT_FILE = ecs.path.data() and (ecs.path.data() .. "recent.lua")
local recent = {} ---@type string[]

local function close()
  local p = cache.P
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
  if fs.info(p.folder) and not ecs.app.isHeadless() then
    fs.remove(absolute(RECOVERY))
  end
  forget(p)
  return true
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

-- Why the last folder that was to open did not, which a call from outside gives (DESIGN 13.15).
local refused ---@type string?

---Says in a message box why a folder does not open, as nothing else would show it to the user who named it in a dialog or on the command
---line: the console may be behind another panel (DESIGN 13.2). A headless run has no box, and says it in the log.
---@param why string
---@return false
local function refuse(why)
  refused = why
  if ecs.app.isHeadless() then
    ecs.log.error(why)
  else
    ecs.dialog.showMessage("Open project", why, { "OK" })
  end
  return false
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
      local named = folder:gsub("(.)/$", "%1")
      return refuse(info and ("%s is not an ONLR project: it has no manifest.lua."):format(named) or ("There is no folder %s."):format(named))
    end
    at = up
  end
  folder = at

  -- The project that is open stays as it is, such as the one of the editor's kept session when the command line names it too: opened again, it
  -- would go back to the older layout of its own session (DESIGN 13.2). The news of it closes the Start panel, as ever.
  if cache.P and cache.P.folder == folder then
    ecs.event.emit("onlr.opened", { folder = folder, already = true })
    return true
  end

  -- The project that is left keeps its layout and what the editor remembers of it, in its own session, written while it is still open, so
  -- the session names it (DESIGN 13.2). A fresh run of OpenECS keeps nothing, so it neither writes a project's session nor opens one.
  -- A run without windows has no layout, and leaves the user's alone (DESIGN 13.15).
  local fresh = ecs.app.isFresh() or ecs.app.isHeadless()
  local leaving = not fresh and cache.P and cache.P.folder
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

  -- The editor works on a project that holds its own copy of the engine (DESIGN 3.3).
  local ours, theirs = engineVersion(home() .. "packages/onlr/"), engineVersion(folder .. "packages/onlr/")
  local engineChanged = ours ~= nil and theirs == ours and not cache.foldersMatch(home() .. "packages/onlr", folder .. "packages/onlr")
  if ours and theirs and (theirs ~= ours or engineChanged) and ecs.app.isHeadless() then
    -- which engine a project runs is the user's to say (DESIGN 13.15)
    return refuse(("%s holds another version of ONLR's engine in packages/onlr/. Open the project in ONLR, which updates it."):format(folder))
  elseif ours and (theirs ~= ours or engineChanged) then
    -- A project without the engine, such as one that was just cloned, gets it without a question about versions.
    local title = theirs and "Update the engine" or "Add the engine"
    local message
    if not theirs then
      message = ("The project holds no engine. The editor adds its engine, %s, as packages/onlr/."):format(ours)
    elseif engineChanged then
      message = ("The project's packages/onlr/ differs from this editor's engine (%s). Updating replaces packages/onlr/."):format(ours)
    else
      message = ("The project holds the engine %s, and this editor works with %s. Updating replaces packages/onlr/."):format(theirs, ours)
    end
    -- a project without one, such as one that was cloned, cannot do without, so nobody is asked where there is nobody to ask
    local answer = ecs.app.isHeadless() and 1 or ecs.dialog.showMessage(title, message, { theirs and "Update" or "Add", "Cancel" })
    if answer ~= 1 then
      return false
    end
    local done, why = replaceFolder(home() .. "packages/onlr", folder .. "packages/onlr")
    if not done then
      local problem = ("The engine could not be copied, so the project stays as it was: %s"):format(tostring(why))
      if ecs.app.isHeadless() then
        return refuse(problem)
      end
      ecs.dialog.showMessage(title, problem, { "OK" })
      return false
    end
    say(theirs and ("Updated packages/onlr/ to %s."):format(ours) or ("Added ONLR's engine %s to packages/onlr/."):format(ours))
  end
  addLove(folder)
  restoreMissingPackages(folder)

  cache.P = {
    folder = folder, files = {}, history = history.open("onlr"), chosen = { paths = {} }, tool = "move", settings = {},
    space = {}, typeNames = {}, typeFiles = {}, types = {}, answered = {}, shaders = {}, trees = {}, formerNames = {},
    renames = {}, aside = {},
  }
  -- Ctrl+Z acts on the project's history in every panel, the console's and the files' too (DESIGN 13.6)
  history.useDefault(cache.P.history)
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
  if RECENT_FILE and not ecs.app.isHeadless() then
    format.writeFile(RECENT_FILE, format.write({ format = format.FORMAT, folders = recent }, "data"))
  end
  ecs.event.emit("onlr.opened", { folder = folder, restored = restoring })
  offerRecovery()
  return true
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
  table.insert(found, 1, "packages/**/ONLR.md")
  return found
end

-- What starts the game in every project (DESIGN 3.1), and LÖVE runs: without them it shows nothing of the project.
local STARTS = {
  ["main.lua"] = '-- Code outside functions runs in the editor too, when it draws the node view.\n'
    .. '-- The game\'s own start goes in love.load.\nrequire("packages.onlr").start()\n',
  ["conf.lua"] = 'function love.conf(t)\n  require("packages.onlr").conf(t)\nend\n',
}

local starts = {}

---The files that start the game and that the project lacks, such as after someone deleted main.lua (DESIGN 12.1).
---@return string[]
function starts.missing()
  local folder, missing = cache.P and cache.P.folder, {}
  for _, name in ipairs({ "main.lua", "conf.lua" }) do
    if folder and not fs.info(folder .. name) then
      missing[#missing + 1] = name
    end
  end
  return missing
end

---Writes the files that start the game and that the project lacks, as a new project has them.
function starts.make()
  for _, name in ipairs(starts.missing()) do
    format.writeFile(cache.P.folder .. name, STARTS[name])
  end
end

-- settings, from the Start panel (DESIGN 13.2): the game's name, the window's width and height and the names of ONLR's packages to copy
-- in; nil for the folder's name, 1280 by 720 and no package. A new project's filter is nearest, which keeps pixel art sharp (DESIGN 3.2)
---@return boolean made
---@return string? message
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
    local message = folder .. " is not empty, so no project is made in it."
    say(message)
    return false, message
  end
  local name = settings.name and settings.name ~= "" and settings.name or folder:match("([^/]+)/$") or "game"
  local function write(path, text)
    format.writeFile(folder .. path, text)
  end
  for path, text in pairs(STARTS) do
    write(path, text)
  end
  write("manifest.lua", format.write({
    format = format.FORMAT, name = name, id = name:lower():gsub("[^%w]", ""), gameVersion = "0.1.0", loveVersion = "11.5",
    startNode = "nodes/start.lua", window = { width = settings.width or 1280, height = settings.height or 720 },
    defaultFilter = "nearest", packages = packaging.manifestPackagesFor(packagesList), exclude = defaultExclude(),
  }, "manifest"))
  write(".gitignore", ".onlr/\nout/\npackages/\n")
  write(".luarc.json", '{\n  "runtime.version": "LuaJIT",\n'
    .. '  "runtime.path": ["?.lua", "?/init.lua", "packages/?.lua", "packages/?/init.lua"],\n'
    .. '  "workspace.library": [".onlr"],\n'
    .. '  "workspace.ignoreDir": [".vscode", "templates"],\n'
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
  local opened = open(folder)
  return opened, not opened and refused or nil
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
  local p = cache.P
  -- a node view that is shown or gets the focus asks this just after the project closed too, before the news of that comes to it
  if not p then
    return
  end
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
  -- its number: a choice of what is chosen already is a new one too, so the hierarchy shows its row again (DESIGN 13.4), but a view's own
  -- choice is not
  p.choices = (p.choices or 0) + (unrecorded and 0 or 1)
  chosen.n = p.choices
  p.chosen = chosen
  ecs.event.emit("onlr.chosen", p.chosen)
end

-- Where the dialogs of New project and Open project start: in the folder that holds the open project, or the one opened last, so a
-- project beside it is a click away; nil, the system's choice, when there is none (DESIGN 13.2).
local function besideProject()
  local last = cache.P and cache.P.folder or recent[1]
  return last and last:match("^(.*[/\\])[^/\\]+[/\\]?$") or nil
end

-- Puts a file back as it is on disk, and takes its records out of the history: when a panel that showed it closes with its changes
-- unsaved, as OpenECS closes it only after the user chose Discard (DESIGN 13.6).
local function discard(path)
  local p = cache.P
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

-- The component type of a script or an ira-script, by its path in the project or anywhere; nil for another file (DESIGN 13.4)
local function typeOfFile(path)
  local p = cache.P
  if not p then
    return nil
  end
  -- a dropped path may have Windows' \ or a doubled /
  path = path:gsub("\\", "/"):gsub("//+", "/")
  local inside = path:sub(1, #p.folder) == p.folder and path:sub(#p.folder + 1) or path
  for name, file in pairs(p.typeFiles) do
    if file == inside then
      return name
    end
  end
end

-- The endings of the images that a sprite shows.
local IMAGES = { png = true, jpg = true, jpeg = true, bmp = true, tga = true, aseprite = true, ase = true }

---Whether a file is an image, which makes a sprite when it is dropped on a node (DESIGN 13.3, 13.4).
---@param path string
---@return boolean
local function isImage(path)
  return IMAGES[(path:match("%.(%w+)$") or ""):lower()] == true
end

-- A node with a sprite of an image, named after its file, as a drop makes it. An Aseprite file with frames or tags brings its animations along
-- (DESIGN 6.9).
---@param image string
---@param to onlr.editor.FilesTo
---@param quad table? the part of the image
---@param origin table?
---@return { entry: table, name: string }
local function spriteEntry(image, to, quad, origin)
  local name = image:match("([^/]*)%.%w+$")
  name = name:sub(1, 1):upper() .. name:sub(2)
  local drawing = not quad and drawings.read(assert(cache.P).folder .. image)
  return { name = name, entry = { name = name, posX = to.x ~= 0 and to.x or nil, posY = to.y ~= 0 and to.y or nil,
    components = { onlr = { sprite = { image = image, quad = quad, origin = origin },
      animation = drawing and drawings.plays(drawing) and {} or nil } } } }
end

---Puts dropped files into a node file as one change (DESIGN 13.3, 13.4): a script or an ira-script becomes a component of a node, as Add component
---makes it, a node file an instance, and an image a node with a sprite of it. A file from outside the project is copied in first, after asking.
---What is not added, the console says.
---@param file string
---@param paths string[] the files'
---@param to onlr.editor.FilesTo
---@return string[] ids the new nodes'
local function dropFiles(file, paths, to)
  local typeNames, entries, listed = {}, {}, {}
  for _, path in ipairs(paths) do
    local typeName = typeOfFile(path)
    local inside = not typeName and bringIn(path)
    if typeName and not listed[typeName] then
      listed[typeName] = true
      typeNames[#typeNames + 1] = typeName
    elseif inside and isNodeFile(inside) then
      local entry, problem, name = edits.instanceEntry(file, inside, to.x or 0, to.y or 0)
      entries[#entries + 1] = entry and { entry = entry, name = name }
      if problem then
        say(problem, nil, "warn")
      end
    elseif inside and isImage(inside) then
      entries[#entries + 1] = spriteEntry(inside, to)
    end
  end
  if #typeNames > 0 and not to.node then
    say(#typeNames == 1 and ("Drop %s on a node to add it."):format(typeNames[1]) or "Drop scripts on a node to add them.", nil, "warn")
  end
  local made, message = edits.addDropped(file, to, typeNames, entries)
  if message then
    say(message, nil, "warn")
  end
  return made
end

---What a drag out of the Sheet panel holds (DESIGN 13.14): a part of an image, and the origin that its sprite gets.
---@alias onlr.editor.Picture { image: string, quad: { x: number, y: number, width: number, height: number }, origin: { x: number, y: number }? }

---Puts a picture of a sheet into a node file, as a node with a sprite of it.
---@param file string
---@param value onlr.editor.Picture
---@param to onlr.editor.FilesTo
---@return string[] ids the new node's
local function dropPicture(file, value, to)
  local made, message = edits.addDropped(file, to, {}, { spriteEntry(value.image, to, value.quad, value.origin) })
  if message then
    say(message, nil, "warn")
  end
  return made
end

local function inTree(file, types)
  local list = type(types) == "table" and types or { types }
  -- the tree that plays is the top node file's nodes and the node file's (DESIGN 5), so a world on either counts
  local manifest = getFile("manifest.lua")
  local top = manifest and manifest.data and manifest.data.topNode
  for _, path in ipairs({ file, type(top) == "string" and getFile(top) and top or nil }) do
    for _, node in pairs(tree(path).index or {}) do
      if node.components then
        for _, typeName in ipairs(list) do
          if node.components[typeName] ~= nil then
            return true
          end
        end
      end
    end
  end
  return false
end

local function above(file, path, types)
  local list = type(types) == "table" and types or { types }
  -- the root runs as the top node's last child (DESIGN 5), so above a node of the node file are its parents there, then the top node
  local node = tree(file).index[path]
  while node do
    if node.components then
      for _, typeName in ipairs(list) do
        if node.components[typeName] ~= nil then
          return true
        end
      end
    end
    node = node.parent
  end
  local manifest = getFile("manifest.lua")
  local top = manifest and manifest.data and manifest.data.topNode
  local first = type(top) == "string" and top ~= file and getFile(top) and tree(top).first
  if first and first.components then
    for _, typeName in ipairs(list) do
      if first.components[typeName] ~= nil then
        return true
      end
    end
  end
  return false
end

-- Evaluates every declared need of typeName on the given resolved nodes in file (DESIGN 6.6, 13.4).
-- Shared by the Inspector and services.check so both report the same scopes, severities, and messages.
local function componentNeeds(file, nodes, typeName)
  local out = {}
  local info = cache.P and cache.P.types[typeName]
  for _, rawNeed in ipairs(info and info.needs or {}) do
    local need = type(rawNeed) == "table" and rawNeed.types and rawNeed or { types = type(rawNeed) == "table" and rawNeed or { rawNeed }, where = "node" }
    local types, where = need.types, need.where or "node"
    local lacking = {}
    for _, node in ipairs(nodes) do
      if edits.needApplies(node, typeName, info, need) then
        local met = false
        if where == "node" then
          for _, one in ipairs(types) do
            if node.components and node.components[one] ~= nil then
              met = true
              break
            end
          end
        elseif where == "above" then
          met = above(file, node.path, types)
        else
          met = inTree(file, types)
        end
        if not met then
          lacking[#lacking + 1] = node.path
        end
      end
    end
    local label = table.concat(types, " or ")
    local severity = where == "node" and "error" or "warning"
    local message
    if where == "node" then
      message = ("The node has no %s, which %s needs. The game stops until it is added."):format(label, typeName)
    elseif where == "above" then
      message = ("Neither this node nor one above it has a %s, which %s needs."):format(label, typeName)
    else
      message = ("No node has a %s, which %s needs."):format(label, typeName)
    end
    out[#out + 1] = { types = types, where = where, label = label, lacking = lacking, severity = severity, message = message }
  end
  return out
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
    return cache.P and bringIn(path) or nil
  end },
  folder = { sig = "string()", doc = "The open project's folder, ending with a slash, or an empty text", fn = function()
    return cache.P and cache.P.folder or ""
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
  windowSize = { sig = "value()", doc = "The size of the game's window that the manifest gives, as width and height: LÖVE's own 800 × 600 where it gives none", fn = function()
    local file = getFile("manifest.lua")
    local window = file and file.data and type(file.data.window) == "table" and file.data.window or {}
    return { width = tonumber(window.width) or 800, height = tonumber(window.height) or 600 }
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
  layerNames = { sig = "value<string[]>()", doc = "The names of the project's layers, in the order that the manifest declares them", fn = layers.list },
  layerUses = { sig = "value(string name)", doc = "Which nodes use a layer: count, and files, the node files that say so", fn = layers.uses },
  whyLayerStays = { sig = "value(string name)", doc = "Why a layer cannot be removed, such as the nodes that use it, or nil when it can be", fn = layers.whyStays },
  addLayer = { sig = "bool(string name, out string error)", doc = "Add a layer after the others", fn = layers.add },
  renameLayer = { sig = "bool(string from, string to, out string error)",
    doc = "Rename a layer in the manifest and in every node that uses it, as one change", fn = layers.rename },
  removeLayer = { sig = "bool(string name, out string error)", doc = "Remove a layer that no node uses", fn = layers.remove },
  layerMatrices = { sig = "value()", doc = "The tables of which layers meet that the project's packages read, such as collisions: each its name, and whether it is symmetric", fn = layers.matrices },
  layersMeet = { sig = "bool(string matrix, string row, string column)", doc = "Whether two layers meet in a matrix, such as collisions; in shadows the row is the light's layer", fn = layers.meet },
  setLayersMeet = { sig = "bool(string matrix, string row, string column, bool on, out string error)", doc = "Set whether two layers meet in a matrix", fn = layers.setMeet },
  heldFiles = { sig = "value(string kind)", doc = "The paths of the files of a kind that the editor holds, such as graph, in order", fn = function(kind)
    local list = {}
    for path, file in pairs(cache.P and cache.P.files or {}) do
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
    return cache.P and nodeFilesUsing(path) or {}
  end },
  nodeFilesWith = { sig = "value<string[]>(string type)", doc = "The node files whose nodes, their instances' among them, have a component of a type", fn = function(typeName)
    return cache.P and nodeFilesWith(typeName) or {}
  end },
  tree = { sig = "value(string path)", doc = "The nodes of a node file, with its instances' nodes", fn = function(path)
    return cache.P and tree(path)
  end },
  typeNames = { sig = "value()", doc = "The names of the project's component types, in order", fn = function()
    return cache.P and cache.P.typeNames or {}
  end },
  typeFile = { sig = "string(string type)", doc = "The file of a component type", fn = function(name)
    return cache.P and cache.P.typeFiles[name] or ""
  end },
  typeOfFile = { sig = "value(string path)", doc = "The component type of a script or an ira-script, by its path in the project or anywhere; nil for another file",
    fn = typeOfFile },
  addScripts = { sig = "value(string file, value paths, value dropped)",
    doc = "Add the component types of dropped scripts and ira-scripts to nodes as one atomic change; returns how many types were added",
    fn = function(file, paths, dropped)
      local names, seen = {}, {}
      for _, path in ipairs(dropped) do
        local name = typeOfFile(path)
        if name and not seen[name] then
          seen[name] = true
          names[#names + 1] = name
        end
      end
      if #names > 0 then
        edits.addComponents(file, paths, names)
        for _, path in ipairs(paths) do
          local node = tree(file).index[path]
          local closed = node and edits.closed(node)
          if closed then
            say(closed, nil, "warn")
          end
        end
      end
      return #names
    end },
  typeInfo = { sig = "value(string type)", doc = "What the preview answered of a type: its properties, or nil; after a change, the old answer until the new one comes", fn = function(name)
    return cache.P and cache.P.types[name]
  end },
  shaderInfo = { sig = "value(string path)", doc = "What the preview answered of a shader: its values, and its error or warning; nil until it answers", fn = function(path)
    return cache.P and cache.P.shaders[path]
  end },
  setShaderInfo = { sig = "void(string path, value info)", doc = "Keep what the preview answered of a shader; nil forgets it, so it is asked again", fn = function(path, info)
    if cache.P then
      cache.P.shaders[path] = info
      ecs.event.emit("onlr.types")
    end
  end },
  forgetShaders = { sig = "void()", doc = "Forget what the preview answered of every shader, so each is asked again", fn = function()
    if cache.P then
      cache.P.shaders = {}
      ecs.event.emit("onlr.types")
    end
  end },
  typeAnswered = { sig = "bool(string type)", doc = "Whether the preview answered of a type since the types last changed", fn = function(name)
    return cache.P ~= nil and cache.P.answered[name] == true
  end },
  setTypeInfo = { sig = "void(string type, value info)", doc = "Keep what the preview answered of a type; nil asks it again, and the old answer stays until then", fn = function(name, info)
    if cache.P then
      cache.P.types[name] = info or cache.P.types[name]
      cache.P.answered[name] = info ~= nil or nil
      cache.P.trees = {}
      ecs.event.emit("onlr.types")
    end
  end },
  chosen = { sig = "value()", doc = "The chosen nodes: their file, and their paths", fn = function()
    return cache.P and cache.P.chosen or { paths = {} }
  end },
  choose = { sig = "void(string file, value paths, bool unrecorded, bool held)", doc = "Choose nodes of a node file; unrecorded keeps it out of the history, for a choice that the user did not make; held is the holder of a graph, which the files panel does not follow", fn = choose },
  tool = { sig = "string()", doc = "The chosen tool: move, turn, scale or shape", fn = function()
    return cache.P and cache.P.tool or "move"
  end },
  setTool = { sig = "void(string tool)", doc = "Choose a tool", fn = function(tool)
    if cache.P then
      cache.P.tool = tool
      ecs.event.emit("onlr.tool", tool)
    end
  end },
  setting = { sig = "value(string name)", doc = "A setting that the editor keeps for the project, such as grid or snap", fn = function(name)
    return cache.P and cache.P.settings[name]
  end },
  setSetting = { sig = "void(string name, value value)", doc = "Set such a setting", fn = function(name, value)
    if cache.P then
      cache.P.settings[name] = value
      writeSettings()
      ecs.event.emit("onlr.settings", name)
    end
  end },
  setFields = { sig = "bool(string file, value changes, string label)",
    doc = "Set fields of many nodes as one change: changes holds each node's fields by its path", fn = setFields },
  setNodes = { sig = "bool(string file, value changes, string label)",
    doc = "Set fields and components' values of many nodes as one change: changes holds for each node's path its fields, and its values by type", fn = setNodes },
  pasteValues = { sig = "bool(string file, value paths, string type, value values)", doc = "Give the nodes' components of a type the values of another, as one change", fn = pasteValues },
  setValues = { sig = "bool(string file, value paths, string type, value values, string label, string merge)",
    doc = "Set some values of the nodes' components of a type, as one change; the changes of one merge, such as a stroke of the Brush, are one", fn = setValues },
  revert = { sig = "bool(string file, value changes, string label)",
    doc = "Take changes out of an instance, as one change, so its base's show again: each holds the path of its node, and fields, a type with names, a type that the instance adds, or added, the path of a node that it adds",
    fn = revert },
  moveComponent = { sig = "bool(string file, value paths, string type, string where, string other)",
    doc = "Move the nodes' component of a type to \"before\" or \"after\" another in their order", fn = moveComponent },
  neededBy = { sig = "value(value node, string type, string file)", doc = "The node's components whose types need a type on this node or above it", fn = neededBy },
  conflictsOf = { sig = "value(value node, string type)", doc = "The node's components that conflict with a type", fn = conflictsOf },
  inTree = { sig = "bool(string file, value types)", doc = "Whether a node file, or the top node file, has a component of a type (or any of a list) on any node", fn = inTree },
  above = { sig = "bool(string file, string path, value types)",
    doc = "Whether a node, a node above it in its node file, or the top node, has a component of a type (or any of a list)", fn = above },
  giveValues = { sig = "bool(string file, value paths, string type, string toType, string property, string toProperty)",
    doc = "Give a component's values to another type, or one value to another property", fn = giveValues },
  dropChange = { sig = "bool(string file, string instance, string key)", doc = "Drop a change of an instance", fn = dropChange },
  addInstance = { sig = "value<string>(string file, string parent, string base, double x, double y, value<integer?> index)",
    doc = "Add an instance of a node file under a node; gives its id, or nil when the base does not load or holds the file itself", fn = addInstance },
  duplicate = { sig = "value(string file, value paths)", doc = "Duplicate nodes; gives the copies' ids", fn = duplicate },
  copyNodes = { sig = "int(string file, value paths)", doc = "Copy nodes", fn = copyNodes },
  paste = { sig = "value(string file, string parent)", doc = "Paste the copied nodes under a node; gives their ids", fn = paste },
  moveNodes = { sig = "bool(string file, value paths, string parent, int index)", doc = "Move nodes under another node", fn = moveNodes },
  saveAsNodeFile = { sig = "bool(string file, value paths, value newFiles)",
    doc = "Write nodes to new node files, paths[i] to newFiles[i], and put an instance of each in its place, as one change", fn = saveAsNodeFile },
  scaleToWindow = { sig = "void()", doc = "Scale the game to the window: an onlr.screen of the window's size on the top node", fn = function()
    local _, message = scaleToWindow()
    if message then
      say(message)
    end
  end },
  newNodeFile = { sig = "bool(string path, string base, out string error)", doc = "Make a node file; with a base, a variant of it", fn = function(path, base)
    return newFile(base and base ~= "" and "New variant" or "New node file", assets.newNodeFile, path, base)
  end },
  newTileset = { sig = "bool(string path, value settings, out string error)", doc = "Make a tileset in tilesets/: with settings, of their image, tileWidth, tileHeight, margin and spacing; else one whose image a code editor names", fn = function(path, settings)
    return newFile("New tileset", assets.newTileset, path, settings)
  end },
  newScript = { sig = "bool(string path, string template, out string error)",
    doc = "Make a script from a template of the project's, such as templates/enemy.lua, or from ONLR's own, \"\"",
    fn = function(path, template)
      return newFile("New script", assets.newScript, path, template)
    end },
  newComponent = { sig = "value(string kind, string name, string file, value paths, string template)",
    doc = "Make a script, kind \"script\", from a template of the project's or ONLR's own, or an ira-script, \"graph\", named from a name, and add it to nodes; gives its path, or nil and why",
    fn = assets.newComponent },
  addPackage = { sig = "bool(string name, out string error)", doc = "Copy a package of ONLR's, such as bump, into the project when it lacks it", fn = function(name)
    local ok, why = addPackage(name)
    if ok then
      ecs.event.emit("onlr.packages")
    end
    return ok, why
  end },
  missingPackageTypes = { sig = "value()", doc = "The types of ONLR's and the user's packages that the project lacks, each with its package", fn = missingPackageTypes },
  addPackageComponent = { sig = "bool(string file, value paths, string type, string package)",
    doc = "Add a component of a package that the project lacks: the package, then the component", fn = addPackageComponent },
  packages = { sig = "value()", doc = "ONLR's packages and the project's: name, ours and theirs, their manifests, and whether the project's is older", fn = packages },
  packageUses = { sig = "value(string name)", doc = "Every place of the project that uses a package, as usesOf gives them", fn = packageUses },
  updatePackage = { sig = "bool(string name, out string error)", doc = "Replace a package of the project with ONLR's version", fn = updatePackage },
  removePackage = { sig = "bool(string name, out string error)", doc = "Remove a package from the project, refused while anything uses it", fn = removePackage },
  changePackages = { sig = "bool(value adds, value removes, out string error)",
    doc = "Add packages of ONLR's to the project and move others to the trash, in one step; a package that anything uses stays", fn = changePackages },
  unusedPackages = { sig = "value()", doc = "The project's packages that nothing uses", fn = unusedPackages },
  usesOfPackages = { sig = "value()", doc = "Every place of the project that uses each of its packages, by name, as usesOf gives them", fn = usesOfPackages },
  declared = { sig = "value(string field)", doc = "What the project's packages list in a field of their manifests, such as tileProperties, by name", fn = packaging.declared },
  manifests = { sig = "value()", doc = "The manifests of the project's packages, each with its folder's name, by name", fn = packaging.manifests },
  added = { sig = "void(string path)", doc = "Tell that a part of the editor wrote a new data file, such as a node file or a tileset that Import made, so it is read and shown", fn = function(path)
    getFile(path)
    emitChanged({ path }, true)
  end },
  newGraph = { sig = "bool(string path, out string error)", doc = "Make a graph: an ira-script in ira-scripts/, an ira-shader in ira-shaders/", fn = function(path)
    return newFile(graphKind(path) == "shader" and "New ira-shader" or "New ira-script", assets.newGraph, path)
  end },
  graphKind = { sig = "value(string path)", doc = "A graph's kind by its folder: script or shader, or nil for another file", fn = graphKind },
  isNodeFile = { sig = "bool(string path)", doc = "Whether a path of the project is a node file: a Lua file of nodes/, or of a package's nodes/", fn = isNodeFile },
  graphType = { sig = "value(string path)", doc = "The component type of an ira-script's file, such as door or bump.door, or nil", fn = graphType },
  blockTypes = { sig = "value()", doc = "What the preview answered of the types of blocks, by their names, or nil until it answers", fn = function()
    return cache.P and cache.P.blockTypes
  end },
  setBlockTypes = { sig = "void(value types)", doc = "Keep what the preview answered of the types of blocks; nil forgets it", fn = function(types)
    if cache.P then
      cache.P.blockTypes = types
      ecs.event.emit("onlr.types")
    end
  end },
  texts = { sig = "value()", doc = "The ids that the game's translator knows, each with its text, or an empty one where the language has none; nil without a translator", fn = function()
    return cache.P and cache.P.texts
  end },
  setTexts = { sig = "void(value texts)", doc = "Keep the ids that the preview's translator knows; nil for none", fn = function(texts)
    if cache.P and not format.same(cache.P.texts, texts) then
      cache.P.texts = texts
      ecs.event.emit("onlr.texts")
    end
  end },
  renameFile = { sig = "bool(string from, string to, out string error)", doc = "Rename or move a file, and change what names it", fn = assets.renameAsChange },
  usesOf = { sig = "value(string path)",
    doc = "Every place of the project that names a file, or a file in a folder: its file, how it names it, and the node, the block or the line",
    fn = uses.of },
  usersOf = { sig = "value<string[]>(string path)", doc = "The files that name a file, or a file in a folder", fn = uses.files },
  isDirty = { sig = "bool()", doc = "Whether a file has changes that are not saved", fn = isDirty },
  unsavedFiles = { sig = "value<string[]>()", doc = "The files with changes that are not saved\n@return Their paths in the project's folder, by name", fn = unsavedFiles },
  save = { sig = "void()", doc = "Save", fn = function()
    saveAll()
  end },
  saveAll = { sig = "bool()", doc = "Save every file with changes; false when one is not saved", fn = saveAll },
  saveFile = { sig = "bool(string path)", doc = "Save one data file", fn = function(path)
    local file = cache.P and cache.P.files[path]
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
    if cache.P then
      history.undoIn(cache.P.history)
    end
  end },
  redo = { sig = "void()", doc = "Redo the project's last change or choice that was undone", fn = function()
    if cache.P then
      history.redoIn(cache.P.history)
    end
  end },
  historyState = { sig = "value()", doc = "The project's history: how many records are done, and how many it holds", fn = function()
    local state = cache.P and history.state(cache.P.history)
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
    return { folder = cache.P and cache.P.folder }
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
---Why the last folder that was to open did not.
---@return string?
function part.refusal()
  return refused
end
part.starts = starts
part.componentNeeds = componentNeeds
part.ordered = cache.ordered
part.moveRefusal = edits.moveRefusal
part.topmost = edits.topmost
part.isImage = isImage
part.dropFiles = dropFiles
part.dropPicture = dropPicture
for name, entry in pairs(functions) do
  part[name] = entry.fn
end
return part

