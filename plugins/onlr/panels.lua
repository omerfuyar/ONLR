-- The panels of ONLR's own, apart from the node view (DESIGN 13.1): the node hierarchy, the inspector, the tools' bars,
-- the project settings, the search and the graph panel. Each shows the project that project.lua holds, and changes it through its functions.

local ecs = require("ecs")
local project = require("project")
local assets = require("projectassets")
local scripttemplates = require("scripttemplates")
local nodeview = require("nodeview")
local fs = require("fs")
local files = require("files")
local git = require("git")
local links = require("links")
local viewer = require("viewer")
local shared = require("shared")
local graph = require("graph")

require("hierarchy")
require("inspector")
require("tools")
require("settings")

-- What the project says shows in the console.
ecs.event.subscribe("onlr.said", function(_, line)
  links.say(line.text, line.level, line.targets, "onlr")
end)

-- Save, the search and the game's keys act on the whole project, so the plugin binds them for the whole editor, below the preset and
-- the user's keys, and OpenECS-std's history binds undo and redo, which act on the project's history from every panel (DESIGN 13.1,
-- 13.6, OpenECS DESIGN 7.8).
for key, name in pairs({
  ["Ctrl+K"] = "onlr.palette", ["Ctrl+S"] = "onlr.save",
  F5 = "onlr.play", F6 = "onlr.playFile", F7 = "onlr.pause", F8 = "onlr.step", ["Shift+F5"] = "onlr.stop",
}) do
  ecs.key.bind(nil, key, name)
end
-- Backspace deletes as Delete does, for a keyboard without Delete, as on a Mac (DESIGN 13.9)
ecs.key.bind("onlr.hierarchy", "Delete", "onlr.deleteChosen")
ecs.key.bind("onlr.hierarchy", "Backspace", "onlr.deleteChosen")
ecs.key.bind("onlr.hierarchy", "Ctrl+D", "onlr.duplicateChosen")
ecs.key.bind("onlr.hierarchy", "Ctrl+C", "onlr.copyChosen")
ecs.key.bind("onlr.hierarchy", "Ctrl+V", "onlr.pasteChosen")
ecs.key.bind("onlr.hierarchy", "H", "onlr.hideChosen")
ecs.key.bind("onlr.hierarchy", "F2", "onlr.renameNode")
-- Escape ends a pick of a node in every panel of ONLR's, wherever the focus went while it waits (DESIGN 13.4)
ecs.key.bind("onlr", "Escape", "onlr.cancelPick")
ecs.key.bind("onlr.hierarchy", "L", "onlr.lockChosen")
ecs.key.bind("onlr.hierarchy", "Shift+A", "onlr.selectWithChildren")
-- F frames the nodes chosen in the hierarchy in their node view, as it does in the node view (DESIGN 13.4)
ecs.key.bind("onlr.hierarchy", "F", "onlr.frame")
-- the tools' keys work in the Transform bar that shows them, as in the node view
for key, name in pairs({ W = "onlr.toolMove", E = "onlr.toolTurn", R = "onlr.toolScale", T = "onlr.toolShape" }) do
  ecs.key.bind("onlr.transform", key, name)
end

-- The files panel and the Git panel show the project's folder, and the editor says what its files are (DESIGN 13.7, 13.12).
local function showFolder()
  files.setFolder(project.folder())
  -- a call from outside shows no Git panel, so git need not read the repository for it, nor merge what waits (DESIGN 13.15)
  if not ecs.app.isHeadless() then
    git.setFolder(project.folder())
  end
end

-- The Git panel asks the project which files are not saved before a commit or a switch, saves them all on Save and commit, and opens a
-- file of no kind of ONLR's where it is edited, as the files panel does (DESIGN 13.12)
git.setHandlers(project.unsavedFiles, function()
  local saved = project.saveAll()
  return saved, saved and "" or "A file could not be saved; the console says why."
end, shared.openFile)
-- and it merges the node files, the graphs, the tilesets and the manifest that both sides of a pull or a switch changed (DESIGN 4.4)
git.setMerger(require("mergefiles").merge)

-- ONLR's kinds of file, which fs keeps, so the files panel shows their icons, opens them at a double click and makes them in its New
-- menu, and the viewer knows them (DESIGN 13.7, OpenECS-std DESIGN 10). A kind with a folder holds the files under such a folder alone,
-- wherever it is, so a .lua in nodes/ is a node file, one in a package's components/ a script, and one elsewhere is syntax's Lua source;
-- a kind with names holds the files of those names before any other, so manifest.lua is the manifest in every folder. The files panel asks
-- for a new file's name in the kind's folder, wherever New was chosen (OpenECS-std DESIGN 29), so a maker adds the ending only.
---@param maker fun(make: onlr.editor.Make, path: string, settings: any): boolean, string?
---@param open? fun(path: string) opens the new file where it is edited; a script has none, as its author opens it in a code editor
---@return fun(path: string, settings: any): boolean, string make makes a file at the path that the user named
local function newLua(maker, open)
  return function(path, settings)
    path = path:gsub("%.lua$", "") .. ".lua"
    -- what New makes is the files panel's to record, so it is written with makeFile (DESIGN 13.7)
    local ok, message = maker(assets.makeFile, path, settings)
    if ok then
      if open then
        open(path)
      end
      -- in its folder, which may have come with it
      files.reveal(path)
    end
    return ok, message or ""
  end
end
-- Each kind opens its files with its own opener, so a package's node files, graphs and tilesets open as the project's do (DESIGN 13.7).
local function openTileset(path)
  -- a tileset shows in the Tile workspace's palette, whose inspector edits it (DESIGN 13.10)
  shared.switchWorkspace("Tile")
  require("tile").setPaletteTileset(path)
  shared.show("onlr.palette")
end
local function openManifest(path)
  -- a manifest opens where it is edited: the project's in Project settings, a package's in the Packages panel (DESIGN 13.7)
  local package = path:match("^packages/([^/]+)/manifest%.lua$")
  if path == "manifest.lua" then
    shared.show("onlr.settings")
  elseif package then
    require("packagepanel").choose(package)
  else
    shared.openOther(path)
  end
end
fs.registerKind({ name = "onlr.node", label = "Node", extensions = { "lua" }, folder = "nodes/", icon = "fileNode", color = "accent" },
  nodeview.openFile, newLua(assets.newNodeFile, nodeview.openFile))
-- no opener: a script opens as every Lua file does, with shared.openFile
fs.registerKind({ name = "onlr.script", label = "Script", extensions = { "lua" }, folder = "components/", icon = "fileCode", color = "#98c379", view = "text" },
  nil, newLua(assets.newScript))
-- New › Script lists the project's own templates, when it has any (DESIGN 13.7)
local function showTemplates()
  local labels, paths = {}, {}
  for i, template in ipairs(scripttemplates.list()) do
    labels[i], paths[template.label] = template.label, template.path
  end
  files.setTemplates("onlr.script", labels, labels[1] and function(path, label)
    return newLua(assets.newScript)(path, paths[label])
  end or nil)
end
-- graphs, each in its kind's folder, the project's or a package's, which open in a graph panel (DESIGN 13.9)
fs.registerKind({ name = "onlr.irascript", label = "Ira-Script", extensions = { "lua" }, folder = "ira-scripts/", icon = "fileCode", color = "#56b6c2" },
  graph.openFile, newLua(assets.newGraph, graph.openFile))
fs.registerKind({ name = "onlr.irashader", label = "Ira-Shader", extensions = { "lua" }, folder = "ira-shaders/", icon = "fileShader", color = "#c678dd" },
  graph.openFile, newLua(assets.newGraph, graph.openFile))
-- tilesets, data files in tilesets/, the project's or a package's, whose tiles grids paint (DESIGN 11.7); a code editor edits them
fs.registerKind({ name = "onlr.tileset", label = "Tileset", extensions = { "lua" }, folder = "tilesets/", icon = "grid", color = "#e5c07b", view = "text" },
  openTileset, newLua(assets.newTileset, openTileset))
-- LÖVE's shaders, .glsl, are OpenECS-std syntax's GLSL source, which the viewer highlights; a double click opens them in a code editor,
-- with the files panel's open (DESIGN 6.8, 13.7)
-- the fonts that LÖVE loads, which a font property takes (DESIGN 6.2)
fs.registerKind({ name = "onlr.font", label = "Font", extensions = { "ttf", "otf" }, icon = "fileFont" })
-- each package of packages/ (DESIGN 11.2)
fs.registerKind({ name = "onlr.package", label = "Package", folders = true, folder = "packages/", icon = "folderPackage", color = "accent" })
-- the manifests, the project's and each package's, by their name in any folder, which a code editor edits (DESIGN 3.2, 11.2)
fs.registerKind({ name = "onlr.manifest", label = "Manifest", names = { "manifest.lua" }, icon = "fileSettings", view = "text" }, openManifest)

-- A click on a file shows it without opening it: in the asset viewer when one is open, and in the inspector.
local function showFile(path, paths)
  viewer.show(project.folder() .. path)
  shared.chooseFile(path, paths)
end

-- What the question before a delete adds: the files that name the file.
local function usersNote(path)
  local users = project.usersOf(path)
  local shown, left = table.concat(users, ", ", 1, math.min(#users, 10)), #users - 10
  return #users > 0 and ("These files name it: %s%s."):format(shown, left > 0 and (" and %d more"):format(left) or "") or ""
end

-- A double click opens a file of no kind of ONLR's where it is edited (shared.openFile), and a rename goes on in what names the file; the files
-- panel records it (DESIGN 13.7), and the project keeps what the panel takes away for its undo (DESIGN 13.6).
files.setHandlers(showFile, shared.openFile, assets.renameFile, usersNote, assets.followPanel)

-- A node dragged from the node hierarchy onto a folder is saved as a node file there, as its Save as node file does, under its name
-- or a free one, and an instance takes its place; a folder outside nodes/ gives it to nodes/. When the dragged node is among the chosen
-- ones, each chosen node that no other of them holds is saved so, as one change (DESIGN 13.5).
files.acceptDrops("onlr.node", function(value, dir)
  local t = type(value) == "table" and project.tree(value.file)
  if not (t and t.index[value.path]) then
    return false, "The dragged node is not there any more."
  end
  local chosen = project.chosen()
  local paths = { value.path }
  if chosen.file == value.file then
    for _, path in ipairs(chosen.paths) do
      if path == value.path then
        paths = chosen.paths
      end
    end
  end
  local saved, newFiles, taken = project.topmost(value.file, paths), {}, {}
  for i, path in ipairs(saved) do
    newFiles[i] = shared.freeNodeFile(t.index[path].name, dir, taken)
    taken[newFiles[i]] = true
  end
  local ok, message = project.saveAsNodeFile(value.file, saved, newFiles)
  if ok then
    files.reveal(newFiles[1])
  end
  return ok, message
end)

-- Unlocked, the files panel follows what is chosen (similar to Unity's Project window): the node file of the node view that has the
-- focus, or the base of a chosen instance (DESIGN 13.7); not the node that holds a graph, which the graph chose, so the files panel stays
-- at the graph's file.
ecs.event.subscribe("onlr.chosen", function(_, chosen)
  if not chosen.file or chosen.held then
    return
  end
  local path = chosen.file
  if #chosen.paths == 1 and project.file(chosen.file) then
    local node = project.tree(chosen.file).index[chosen.paths[1]]
    path = node and node.instanceOf or path
  end
  files.reveal(path)
end)

-- The Tile workspace, when it shows, goes to a grid, as the Script workspace goes to a node that uses its ira-script (DESIGN 13.10):
-- with no grid chosen, the first grid node of the chosen node file, else of the first node file that has one, is chosen, and the
-- Tile workspace's node view shows its file.
ecs.event.subscribe("ecs.workspaceSwitched", function(_, value)
  if ecs.workspace.getName(value.workspace) ~= "Tile" or project.folder() == "" or require("tile").chosenGrid() then
    return
  end
  local chosenFile = project.chosen().file
  local files = project.nodeFilesWith("onlr.grid")
  for i, file in ipairs(files) do
    if file == chosenFile then
      table.remove(files, i)
      table.insert(files, 1, file)
    end
  end
  for _, file in ipairs(files) do
    for _, node in ipairs(project.tree(file).order or {}) do
      if node.components["onlr.grid"] then
        return nodeview.showHolder(file, node.path, "tile")
      end
    end
  end
end)

ecs.event.subscribe("onlr.opened", showFolder)
ecs.event.subscribe("onlr.closed", showFolder)
ecs.event.subscribe("onlr.opened", showTemplates)
ecs.event.subscribe("onlr.closed", showTemplates)
-- The viewer shows a file as it is on disk, so it reads each one that changed there again, as a script that a code editor saved.
ecs.event.subscribe("onlr.disk", function(_, value)
  local templates = false
  for _, path in ipairs(value.paths or {}) do
    viewer.reload(project.folder() .. path)
    templates = templates or path:match("^templates") ~= nil
  end
  if templates then
    showTemplates()
  end
end)
showFolder()
showTemplates()
