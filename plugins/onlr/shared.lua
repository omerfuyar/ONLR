-- What the panels share: which nodes they show, the project's or the running game's (DESIGN 12.6).

local ecs = require("ecs")
local project = require("project")
local fs = require("fs")
local process = require("process")
local console = require("console")
local runners = require("runners")
local model = require("graphmodel")
local drawings = require("drawings")
local wires = model.wires

local shared = {}

---Whether the node hierarchy and the inspector show the running game in place of a node file.
shared.running = false
---The chosen running node's number.
---@type integer?
shared.runningNode = nil
---How many times a running node was chosen, as a choice of the same one is another one (DESIGN 13.4).
shared.runningChoice = 0
---The file that a click chose in the files panel, which the inspector shows until nodes are chosen (DESIGN 13.7).
---@type string?
shared.chosenFile = nil
---All files chosen together in the files panel (primary first), when one or more files are chosen.
---@type string[]?
shared.chosenFiles = nil

-- What the node hierarchy and the inspector show changed: the running game or a node file, the chosen running node, or the file chosen
-- in the files panel. Their panel types redraw on it (redrawOn).
ecs.event.declare("shown", "What the node hierarchy and the inspector show changed: the running game or the node file, or the chosen file")

shared.inspectors = {} ---@type table<ecs.Panel, true> the open inspectors, beside which shown panels open

---Gives the focus to an open panel of a set, or opens one of the type, for an entry of the title bar's menus that shows a panel
---(DESIGN 13.2).
---@param typeName string
function shared.show(typeName)
  -- the one in the current workspace; one in another workspace is left there, and one opens here (DESIGN 13.2)
  local here = ecs.workspace.getCurrent()
  local panel = ecs.layout.findByType(typeName)
  if panel and panel.workspace == here then
    ecs.layout.focus(panel)
    return
  end
  -- as a tab beside an inspector of this workspace, where the project's details are; else beside the focused panel
  local beside
  for inspector in pairs(shared.inspectors) do
    if inspector.workspace == here then
      beside = inspector
      break
    end
  end
  local made, message = ecs.layout.open(typeName, nil, beside, beside and "center" or nil)
  if not made then
    require("console").add(message or (typeName .. " cannot open."), "warn", nil, "onlr")
  end
end

-- links.lua, which shared's own parts need, shows a panel through this
ecs.event.subscribe("onlr.showPanel", function(_, typeName)
  shared.show(typeName)
end)

---Shows the running game, or the node file again.
---@param running boolean
function shared.setRunning(running)
  shared.running = running
  ecs.event.emit("onlr.shown")
end

---@param n integer?
function shared.chooseRunning(n)
  shared.runningNode, shared.runningChoice = n, shared.runningChoice + 1
  ecs.event.emit("onlr.shown")
end

---Whether the project has no such file any more, such as one that a link of the console names, or no project is open; the console
---then says so.
---@param path string
---@return boolean
function shared.isGone(path)
  if project.folder() == "" then
    console.add(path .. ": no project is open", "warn", nil, "onlr")
    return true
  end
  local file = project.file(path)
  -- a file that just came back is there before its folder's watch tells it
  if file and file.missing and not fs.info(project.folder() .. path) then
    console.add(path .. ": no such file", "warn", nil, "onlr")
    return true
  end
  return false
end

-- Where ONLR's kinds of file open, by the kind that panels.lua gives fs with an opener (DESIGN 13.7). A script is code, as any Lua file.
local PLACES = { ["onlr.node"] = "Node", ["onlr.irascript"] = "Script", ["onlr.irashader"] = "Shader", ["onlr.tileset"] = "Tile" }

-- The place in ONLR that edits a file, or nil for a file that ONLR does not edit, such as a script.
local function editorOf(path)
  local kind = fs.kindOf(path)
  if kind and kind.name == "onlr.manifest" then
    return path == "manifest.lua" and "Project settings" or path:match("^packages/[^/]+/manifest%.lua$") and "Packages" or nil
  end
  return kind and PLACES[kind.name]
end

---Whether a file is code, a Lua or a GLSL file, which the user's code editor opens.
---@param path string
---@return boolean
function shared.isCode(path)
  return path:match("%.lua$") ~= nil or path:match("%.glsl$") ~= nil
end

---Names the place where shared.openFile opens a file, such as Node or the code editor, for a tooltip.
---@param path string
---@return string
function shared.placeOf(path)
  local place = editorOf(path)
  local program = not place and process.words(process.programOf(path))[1]
  return place or program and program:match("[^/\\]*$") or drawings.is(path) and "the system's program for it" or shared.isCode(path) and "the code editor" or "the asset viewer"
end

---Opens a file that ONLR does not edit: with the program that the user chose for its ending (OpenECS-std DESIGN 20), else a Lua or GLSL
---file in the user's code editor, an Aseprite file in the system's program for it, which draws it, and any other file in the asset viewer
---(DESIGN 13.7).
---@param path string
function shared.openOther(path)
  if process.programOf(path) ~= "" or drawings.is(path) then
    local opened, why = process.openPath(project.folder() .. path)
    if not opened then
      console.add(("%s did not open: %s"):format(path, tostring(why)), "warn", nil, "onlr")
    end
  elseif shared.isCode(path) then
    console.open(path, 1)
  else
    require("viewer").open(project.folder() .. path)
  end
end

---Opens a project's file where it is edited, as a double click in the files panel does, and as every other place that opens one: a
---file that ONLR edits with its kind's opener, which panels.lua gives fs (a node file in a node view, a graph in a graph panel, a tileset
---in the palette, a manifest where it is edited), so a package's nodes/ and ira-scripts/ open as the project's do; and any other as
---shared.openOther does (DESIGN 13.7).
---@param path string The file's path in the project, such as ira-scripts/door.lua.
function shared.openFile(path)
  if editorOf(path) then
    fs.openFile(path)
  else
    shared.openOther(path)
  end
end

---Switches to the workspace of a name, as the preset names them (DESIGN 13.1), and gives whether there is one.
---@param name string
---@return boolean
function shared.switchWorkspace(name)
  for _, workspace in ipairs(ecs.workspace.list()) do
    if workspace.name == name then
      ecs.workspace.switch(workspace.number)
      return true
    end
  end
  return false
end

---Shows a file or multi-file selection in the inspector, by path(s) in the project.
---@param path string?
---@param paths string[]?
function shared.chooseFile(path, paths)
  shared.chosenFile = path
  if type(paths) == "table" and #paths > 0 then
    shared.chosenFiles = paths
  elseif path then
    shared.chosenFiles = { path }
  else
    shared.chosenFiles = nil
  end
  ecs.event.emit("onlr.shown")
end

---Whether a file is there for the panels of a kind: false for one that is gone, until it comes back, as at the undo of a delete, and for one
---that is of that kind no more, as a node file that moved out of nodes/ (DESIGN 13.7).
---@param path string?
---@param kind "node"|"script"|"shader"
---@return boolean
function shared.isThere(path, kind)
  local file = path and project.file(path)
  return file ~= nil and not file.missing and (project.graphKind(file.path) or file.kind) == kind
end

---The node file that the panels show: that of the chosen nodes, while it is there.
---@return string?
function shared.file()
  local path = project.chosen().file
  return shared.isThere(path, "node") and path or nil
end

---Shows no file in a panel whose file is gone, and the file again once it comes back, as at the undo of a delete, unless the panel showed
---another one since (DESIGN 13.6).
---@param panel onlr.editor.View|onlr.editor.Graph with the file that it shows, or the one that it lost, which its show forgets
---@param kind "node"|"script"|"shader" what the panel shows
---@param renamed { from: string, to: string }? a rename or a move, which the panel's file goes along with
function shared.followFile(panel, kind, renamed)
  local path = panel.file or panel.lost
  if renamed and path and (path == renamed.from or path:sub(1, #renamed.from + 1) == renamed.from .. "/") then
    path = renamed.to .. path:sub(#renamed.from + 1)
    panel[panel.file and "file" or "lost"] = path
  end
  local there = shared.isThere(path, kind)
  if panel.file and not there then
    panel:show(nil)
    panel.lost = path
  elseif panel.lost and there then
    panel:show(path)
  end
end

-- Choosing nodes, or another project, takes the file out of the inspector.
for _, name in ipairs({ "onlr.chosen", "onlr.opened", "onlr.closed" }) do
  ecs.event.subscribe(name, function()
    shared.chosenFile = nil
    shared.chosenFiles = nil
  end)
end

-- So does its going, as a delete does.
ecs.event.subscribe("onlr.disk", function(_, value)
  local chosen = shared.chosenFiles
  if value.kind ~= "files" or not chosen then
    return
  end
  local kept = {}
  for _, path in ipairs(chosen) do
    if fs.info(project.folder() .. path) then
      kept[#kept + 1] = path
    end
  end
  if #kept < #chosen then
    shared.chooseFile(kept[1], kept)
  end
end)

ecs.event.subscribe("onlr.state", function()
  if not runners.running.playing and (shared.running or shared.runningNode) then
    shared.running, shared.runningNode = false, nil
    ecs.event.emit("onlr.shown")
  end
end)

-- The functions that show the editor's panels (DESIGN 13.2): each gives the focus to the open one of the shown workspace, or opens one
-- there, beside its inspector. ONLR's panel types name theirs as their `open`, which the core's Panel menu runs.
local PANELS = {
  showNodeView = { "onlr.view", "the node view" },
  showHierarchy = { "onlr.hierarchy", "the node hierarchy" },
  showInspector = { "onlr.inspector", "the inspector" },
  showTransform = { "onlr.transform", "the Transform bar" },
  showGame = { "onlr.game", "the Game bar" },
  showOverlays = { "onlr.overlays", "the Overlays bar of the node view" },
  showAction = { "onlr.action", "the Action bar" },
  showPreview = { "onlr.preview", "the Preview panel of ira-shaders" },
  showPalette = { "onlr.palette", "the palette of tiles" },
  showTileTools = { "onlr.tiletools", "the Tiles bar, of the tile tools" },
  showTilesets = { "onlr.tilesets", "the Tileset bar of the palette" },
  showStates = { "onlr.states", "the States panel, of the chosen node's state machine" },
  showSheet = { "onlr.sheet", "the Sheet panel, of the image that the chosen node's sprite shows, to pick its part or its animations' frames" },
  showFrames = { "onlr.frames", "the Frames panel, of the chosen node's animations in time" },
  showScreens = { "onlr.screens", "the Screens panel, of the node file on several screens" },
  showParts = { "onlr.parts", "the Parts panel, of the packages' ready nodes, such as a button" },
  showPackages = { "onlr.packages", "the Packages panel, of the project's packages" },
}
shared.functions = {
  openProjectFile = { sig = "void(string path)", doc = "Open a file of the project where it is edited, as a double click in the files panel does", fn = function(path)
    shared.openFile(path)
  end },
}
for name, panel in pairs(PANELS) do
  shared.functions[name] = { sig = "void()", doc = "Show " .. panel[2], fn = function()
    shared.show(panel[1])
  end }
end

---What a search finds a block by (DESIGN 13.9): its title, a call's own name, and what it names, a property, a message, a
---node's field or a component type: "Get Property  speed", "Message  contact", "input:get".
---@param block table a block of a graph's file
---@param types table<string, onlr.BlockType>?
---@return string
function shared.blockLabel(block, types)
  local label, named = wires.blockLabel(block, types)
  return named and label .. "  " .. named or label
end

---The blocks of a graph's file, those of its functions too, as a search lists them (DESIGN 13.7, 13.8).
---@param path string
---@return { id: string, label: string, inside: string?, place: string, values: table? }[] each with its label (shared.blockLabel), the name of
---the function that holds it, its place in words, the graph and the function, and the values that it holds
function shared.graphBlocks(path)
  local out = {}
  local file, kind = project.file(path), project.graphKind(path)
  local data, types = file and file.data, project.blockTypes()
  if not (data and kind) then
    return out
  end
  for i, holder in ipairs(model.holders(data)) do
    local f = i > 1 and holder or nil
    -- a block that uses a function is called by the function's name, which the graph's own file gives (DESIGN 6.8)
    local known = types and wires.withFunctions(types, data, f, kind)
    for _, block in ipairs(type(holder.blocks) == "table" and holder.blocks or {}) do
      local inside = f and tostring(f.name) or nil
      out[#out + 1] = { id = block.id, label = shared.blockLabel(block, known), inside = inside, place = inside and path .. "  " .. inside or path,
        values = block.values }
    end
  end
  return out
end

---Where a component type comes from (DESIGN 13.4): its file, the picture that the inspector shows before its name, which is that of
---its file in the files panel (13.7), and the word that the type menus show at an entry's end. A script of the project's
---components/ is a page of code in green and an ira-script one in cyan, as the files panel draws them; a package's type is a folder
---with a box in it, in the accent, as the files panel draws a package; and the engine's is a page of code, dimmed, as the files panel
---draws the engine's files. Nothing for a type that the project does not have.
---@param name string
---@return {file: string, icon: string, color: string, word: string}?
function shared.typeSource(name)
  local path = project.typeFile(name)
  local package = path:match("^packages/([^/]+)/")
  if path == "" then
    return nil
  elseif package == "onlr" then
    return { file = path, icon = "fileCode", color = "textDim", word = "engine" }
  elseif package then
    return { file = path, icon = "folderPackage", color = "accent", word = package }
  elseif path:match("^ira%-scripts/") then
    return { file = path, icon = "fileCode", color = "#56b6c2", word = "ira-script" }
  end
  return { file = path, icon = "fileCode", color = "#98c379", word = "script" }
end

---A menu of component types, by where each comes from, for Add component, Give values to and Get Component (DESIGN 13.4, 13.9):
---Engine, the engine's, as onlr.camera.view under camera; Packages › bump, each package's; and My components, the project's own of
---components/ and ira-scripts/, under their folders.
---Each entry is its type's last name, with its whole name and its file as its tooltip, and at its end, dimmed where keys show, where it
---comes from: script, ira-script, the package's name or engine, as a core menu's entry holds no picture (OpenECS DESIGN 4.7);
---choose gets the type's name. The types of packages that the project lacks, when given, stand among the packages', marked as not in the
---project, and choose gets their package too, to add it first (DESIGN 11.2, 13.4).
---@param names string[]
---@param choose fun(name: string, package: string?)
---@param conflicts? table<string, string[]>
---@param missing? { name: string, package: string }[]
---@return ecs.MenuEntry[]
function shared.componentMenu(names, choose, conflicts, missing)
  local roots = { Engine = { entries = {} }, Packages = { entries = {} }, ["My components"] = { entries = {} } }
  -- the submenu of a path under a root, made as it is first needed
  local function submenu(root, parts)
    local menu = roots[root]
    for _, part in ipairs(parts) do
      menu.subs = menu.subs or {}
      if not menu.subs[part] then
        menu.subs[part] = { label = part, entries = {} }
        menu.entries[#menu.entries + 1] = menu.subs[part]
      end
      menu = menu.subs[part]
    end
    return menu
  end
  for _, name in ipairs(names) do
    local path = project.typeFile(name)
    local package = path:match("^packages/([^/]+)/")
    local parts = {}
    for part in name:gmatch("[^.]+") do
      parts[#parts + 1] = part
    end
    local last = table.remove(parts)
    local menu
    if package == "onlr" then
      table.remove(parts, 1)
      menu = submenu("Engine", parts)
    elseif package then
      menu = submenu("Packages", parts)
    else
      menu = submenu("My components", parts)
    end
    local source = shared.typeSource(name)
    local clashes, info = conflicts and conflicts[name], project.typeInfo(name)
    local tip = name .. (source and (", " .. source.file) or "")
    if clashes and #clashes > 0 then
      tip = tip .. " — Conflicts with " .. table.concat(clashes, ", ")
    end
    -- a component beside which another package's goes cannot be used while the project lacks that package, as the owner chose on 2027-01-02
    local lacks = info and info.lacks
    if lacks then
      tip = ("Needs the package %s."):format(table.concat(lacks, " or "))
    end
    menu.entries[#menu.entries + 1] = { label = last, keys = source and source.word, tooltip = tip, enabled = not lacks, onClick = function()
      choose(name)
    end }
  end
  for _, lacking in ipairs(missing or {}) do
    local parts = {}
    for part in lacking.name:gmatch("[^.]+") do
      parts[#parts + 1] = part
    end
    local last = table.remove(parts)
    local menu = submenu("Packages", parts)
    menu.entries[#menu.entries + 1] = { label = last, keys = lacking.package .. " \u{B7} not in project",
      tooltip = ("%s, which adds the %s package to the project"):format(lacking.name, lacking.package), onClick = function()
        choose(lacking.name, lacking.package)
      end }
  end
  -- each menu's submenus first, then its types, each in the order of their labels
  local function sorted(menu)
    table.sort(menu.entries, function(a, b)
      if (a.entries ~= nil) ~= (b.entries ~= nil) then
        return a.entries ~= nil
      end
      return a.label < b.label
    end)
    for _, entry in ipairs(menu.entries) do
      entry.subs = nil
      if entry.entries then
        sorted(entry)
      end
    end
    return menu.entries
  end
  local entries = {}
  for _, root in ipairs({ "My components", "Engine", "Packages" }) do
    if #roots[root].entries > 0 then
      entries[#entries + 1] = { label = root, entries = sorted(roots[root]) }
    end
  end
  if #entries == 0 then
    entries[1] = { label = "The nodes have every type", enabled = false }
  end
  return entries
end

---A free path for a node file named after a node, in a folder of the project's that ends with a slash, `nodes/` when it is left out or is
---not in `nodes/`, as a node file is there (DESIGN 3.1): the name in lower case, with `_` for what is not a letter, a digit, `_` or `-`,
---and a number after it when that name is taken, on disk or in taken, as `nodes/ring_2.lua` (DESIGN 13.5).
---@param name string? the node's name
---@param dir string? the folder
---@param taken table<string, true>? paths given already, to files not yet written
---@return string path
function shared.freeNodeFile(name, dir, taken)
  dir = dir and dir:match("^nodes/") and dir or "nodes/"
  local base = (name or ""):gsub("[^%w_%-]+", "_"):lower()
  base = base ~= "" and base or "node"
  local path, number = dir .. base .. ".lua", 1
  while (taken and taken[path]) or fs.info(project.folder() .. path) do
    number = number + 1
    path = ("%s%s_%d.lua"):format(dir, base, number)
  end
  return path
end

return shared
