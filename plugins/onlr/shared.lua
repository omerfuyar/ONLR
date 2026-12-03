-- What the panels share: which nodes they show, the project's or the running game's (DESIGN 12.6).

local ecs = require("ecs")
local project = require("project")
local nodeview = require("nodeview")

local shared = {}

---Whether the node hierarchy and the inspector show the running game in place of a node file.
shared.running = false
---The chosen running node's number.
---@type integer?
shared.runningNode = nil
---The file that a click chose in the files panel, which the inspector shows until nodes are chosen (DESIGN 13.7).
---@type string?
shared.chosenFile = nil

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

---Shows the running game, or the node file again.
---@param running boolean
function shared.setRunning(running)
  shared.running = running
  nodeview.watch(running, running and shared.runningNode and { shared.runningNode } or {})
  nodeview.followRunning()
  ecs.event.emit("onlr.shown")
end

---@param n integer?
function shared.chooseRunning(n)
  shared.runningNode = n
  nodeview.watch(true, n and { n } or {})
  nodeview.followRunning()
  ecs.event.emit("onlr.shown")
end

---Shows a file in the inspector, by its path in the project.
---@param path string?
function shared.chooseFile(path)
  shared.chosenFile = path
  ecs.event.emit("onlr.shown")
end

---The node file that the panels show: that of the chosen nodes.
---@return string?
function shared.file()
  local file = project.chosen().file
  if file and project.file(file) then
    return file
  end
end

-- Choosing nodes, or another project, takes the file out of the inspector.
for _, name in ipairs({ "onlr.chosen", "onlr.opened", "onlr.closed" }) do
  ecs.event.subscribe(name, function()
    shared.chosenFile = nil
  end)
end

ecs.event.subscribe("onlr.state", function()
  if shared.running and not nodeview.running().playing then
    shared.running, shared.runningNode = false, nil
    ecs.event.emit("onlr.shown")
  end
end)

---A name in words, as the inspector shows a property: cellSize as "Cell size".
---@param name string
---@return string
function shared.words(name)
  local text = name:gsub("(%l)(%u)", function(a, b)
    return a .. " " .. b:lower()
  end):gsub("_", " ")
  return text:sub(1, 1):upper() .. text:sub(2)
end

-- The title bar's Panel menu (DESIGN 13.2): a function for each panel of the editor, which gives the focus to the open one of the
-- shown workspace, or opens one there, beside its inspector. The menu's labels are the preset's.
local PANELS = {
  showNodeView = { "onlr.view", "the node view" },
  showHierarchy = { "onlr.hierarchy", "the node hierarchy" },
  showInspector = { "onlr.inspector", "the inspector" },
  showTransform = { "onlr.transform", "the Transform bar" },
  showGame = { "onlr.game", "the Game bar" },
  showAction = { "onlr.action", "the Action bar" },
  showFiles = { "files.tree", "the files panel" },
  showConsole = { "console.log", "the console" },
  showViewer = { "viewer.file", "the asset viewer" },
  showHistory = { "history.list", "the History panel" },
  showPreview = { "onlr.preview", "the Preview panel of ira-shaders" },
}
shared.functions = {}
for name, panel in pairs(PANELS) do
  shared.functions[name] = { sig = "void()", doc = "Show " .. panel[2], fn = function()
    shared.show(panel[1])
  end }
end

return shared
