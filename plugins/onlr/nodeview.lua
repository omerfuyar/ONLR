-- The node view (DESIGN 13.3), and the functions Play, Play this node, Pause, Step and Stop.
-- A node view shows a view of a node file: the preview draws the nodes into a frame, and the panel draws over it
-- the grid, the window's frame, the outlines of the chosen nodes and the handles of the tool (DESIGN 12.3).
-- Drawing lives in nodeviewdraw.lua, the icons of nodes with nothing to see in nodeviewicons.lua, the tools in nodeviewtools.lua and
-- shapetool.lua, pointer input and drops in nodeviewinput.lua.

local ecs = require("ecs")
local fs = require("fs")
local project = require("project")
local services = require("services")
local format = require("format")
local console = require("console")
local runners = require("runners")
local gamepanel = require("gamepanel")
local ui = require("ui")
local tile = require("tile")
local shared = require("shared")
local tools = require("nodeviewtools")
local shapetool = require("shapetool")
local viewdraw = require("nodeviewdraw")
local viewinput = require("nodeviewinput")
local viewdrop = require("nodeviewdrop")
local viewicons = require("nodeviewicons")
local screens = require("screens")
local parts = require("parts")

-- The graph panel's queries, which graph.lua gives as it loads, as it requires this file: the graph of a kind shown last, and the
-- focused graph panel (DESIGN 13.9). Until then, there is none. diagrams are queries of the focused panel that draws a component's values:
-- statespanel.lua gives the States panel's (13.13), and animationpanels.lua the Animation workspace's (13.14).
local graphs = {
  lastGraph = function(_) return nil end,
  focused = function() return nil end,
  diagrams = {}, ---@type (fun(): onlr.editor.Diagram?)[]
}

---What the keys and the menu Edit do in a panel that draws a component's values.
---@class onlr.editor.Diagram
---@field deleteChosen fun(self)
---@field copyChosen fun(self)
---@field paste fun(self)
---@field duplicateChosen fun(self)
---@field selectAll fun(self)
---@field selectWithChildren fun(self)
---@field renameChosen fun(self)
---@field cancelDrag (fun(): boolean)? ends the drag that Escape ends, and gives whether there was one

local STATE_VERSION = 1

ecs.event.declare("overlays", "The node view that had the focus last, or what it shows, changed: the Overlays bar shows it")

---A node view.
---@class onlr.editor.View
---@field panel ecs.Panel
---@field id integer the view's number on the link
---@field file string? the node file that it shows
---@field frameNext boolean? frame every node when the next nodes come, after the dropdown chose another file (13.9)
---@field x number the point of the world at its top left
---@field y number
---@field zoom number layout units for each pixel of the game
---@field width number its size, in layout units
---@field height number
---@field scale number the surface's pixels for each layout unit
---@field chosen string[] the chosen nodes of its file, kept while another view has the focus
---@field clearing ecs.Timer? the Shape tool's wait to clear the choice after a click on empty space (DESIGN 13.3)
---@field image gpu.texture? the last frame
---@field frame table? where the last frame was drawn from: x, y, zoom, width and height
---@field cameraImage gpu.texture? the picture of the game's screen, while a camera is chosen (DESIGN 13.3)
---@field visible boolean
---@field nodes table[] the nodes' bounds, in the order of drawing
---@field byPath table<string, table>
---@field indexOf table<string, integer> where each node is in nodes, by its path, so the bounds that changed go in place (DESIGN 12.3)
---@field error string? why the view shows no nodes
---@field drag table? what the pointer drags
---@field lastClick table? where the last click was, and which node it chose
---@field lastDown table? where the Shape tool's last press was, so a second one there, which the system counts as a double click, adds a point
---@field point { type: string, name: string?, index: integer? }? the point that the Shape tool clicked last, which Delete removes
---@field picker boolean? whether its title's dropdown chooses what it shows, as the Script workspace's does (DESIGN 13.9)
---@field pickerKind "script"|"tile"|"ui"? what its dropdown lists: the node files that use the ira-script, those that hold a grid (DESIGN 13.10), or those that hold an interface (13.16)
---@field follow boolean? while it has the dropdown: whether it follows the Node workspace, the node file of the node view without one that had the focus last
---@field pickerHover true? whether the pointer is over the dropdown
---@field pickerPress true? whether the first button was pressed on the dropdown
---@field lost string? the node file that it showed until the file went, which it shows again once it comes back (DESIGN 13.6)
---@field overlays table<string, false> what the view leaves out, of OVERLAYS by id; what it does not name shows (DESIGN 13.3)
---@field externalDrop true? whether files from outside the project are hovering over the view
---@field landing onlr.editor.Landing? where what is dragged over the view goes when it drops (DESIGN 13.3)
---@field glide ecs.Timer? active framing glide timer
---@field tileDrag table? active tile tool stroke or drag
---@field hoverPos number[]? hovered pointer position for tile preview, in layout units
---@field stampBuffer gpu.buffer? vertex buffer for tile stamp preview quads
---@field keptPivot table? remembered selection pivot after a turn or scale drag
---@field press table? active pointer press before a drag begins
---@field live boolean? whether the view shows the running game
---@field background string? the project's background, as "#rrggbb", from the last frame; black until one came
---@field screen onlr.GameScreen? the game's screen, from the last frame: the running game's, or the one that the chosen window gives it
---@field screenNext boolean? show the whole of the chosen screen once a frame has it, as when one was just chosen in the Screens panel
---@field markers table? the nodes without bounds, by their icons, which nodeviewicons.lua keeps
---@field pointerX number? where the pointer is over the view, in layout units; nil while it is not
---@field pointerY number?
---@field pointed string[]? the names under the pointer that the last draw showed
local View = {}
View.__index = View

local views = {} ---@type table<ecs.Panel, onlr.editor.View>
local focused ---@type onlr.editor.View? the node view that had the focus last
-- the node view without a dropdown that had the focus last, or that was seen first, while none had it: the Node workspace's, whose node file a
-- view that follows it shows (DESIGN 13.9)
local main ---@type onlr.editor.View?
-- the node view that shows the running game while it plays, the one that had the focus last at Play; the others keep their files (DESIGN 12.6)
local gameView ---@type onlr.editor.View?
local HEADER = viewdraw.HEADER
local NO_MARKS = {}

---What a node view shows over the nodes, or of them (similar to Blender's overlays), each of which the Overlays bar turns for the node view that
---had the focus last (DESIGN 13.3): the grid, the window's frame, the tool's handles with the chosen nodes' outlines, the icons of nodes
---with nothing to see, the components' marks (drawMarks), the shaders (drawTreeEditor) and what moves while chosen (updateEditor). Each
---view keeps its own, all on at first.
local OVERLAYS = {
  { id = "grid", icon = "grid", label = "Grid" },
  { id = "frame", icon = "window", label = "Window frame" },
  { id = "gizmos", icon = "axes", label = "Handles and outlines of selected nodes" },
  { id = "icons", icon = "onlr.place", label = "Icons of nodes that draw nothing (such as sounds)" },
  { id = "marks", icon = "target", label = "Marks (such as a camera's frame and picture, or a light's range)" },
  { id = "shaders", icon = "sparkle", label = "Shaders" },
  { id = "motion", icon = "motion", label = "Animate sprites, particles, and shaders while their node is selected" },
}

-- Whether a view shows an overlay.
function View:shows(id)
  return self.overlays[id] ~= false
end

-- What the preview, or the running game, leaves out of a view's frame: the marks, the shaders and the motion (DESIGN 13.3).
function View:drawnOverlays()
  return { marks = self:shows("marks"), shaders = self:shows("shaders"), motion = self:shows("motion") }
end

-- The eye and the lock (DESIGN 13.3): the nodes of a node file that the user hid in the node view, or locked against being chosen
-- there, kept in the project's settings by the file and the node's path. A mark holds for the nodes under the node too.
---@param kind "hidden"|"locked"
---@return table<string, boolean>
local function marks(kind, file)
  local all = project.setting(kind)
  return type(all) == "table" and type(all[file]) == "table" and all[file] or NO_MARKS
end

-- Whether a node above one cuts it away at a point of the world, as a list does with what the player has to scroll to (DESIGN 6.5).
---@param node table the view's
---@param wx number
---@param wy number
---@return boolean
function View:isCut(node, wx, wy)
  local above = self.byPath[node.parent]
  while above do
    local r = above.cuts and above.rect
    if r then
      local x, y = tools.worldToNode(above.place, wx, wy)
      if x < r[1] or y < r[2] or x > r[1] + r[3] or y > r[2] + r[4] then
        return true
      end
    end
    above = self.byPath[above.parent]
  end
  return false
end

-- Whether the middle of a node shows, or its place for one without bounds: the user did not hide it, and no node above cuts it away.
---@param node table the view's
---@return boolean
function View:isSeen(node)
  local r = node.rect
  return not self:isMarked("hidden", node.path)
    and not self:isCut(node, tools.nodeToWorld(node, r and r[1] + r[3] / 2 or 0, r and r[2] + r[4] / 2 or 0))
end

-- Whether a node of a view, or a node above it, has the mark. The answers for the view's nodes are kept, and made again
-- when the marks or the nodes change, so a draw and a click ask each node once, not each node's parents (DESIGN 13.3).
function View:isMarked(kind, path)
  if self.live then
    return false
  end
  local set = marks(kind, self.file)
  self.marked = self.marked or {}
  local kept = self.marked[kind]
  if not kept or kept.set ~= set or kept.byPath ~= self.byPath then
    local answers = {}
    local function ask(at)
      local answer = answers[at]
      if answer == nil then
        local node = self.byPath[at]
        answer = set[at] == true or (node ~= nil and node.parent ~= nil and self.byPath[node.parent] ~= nil and ask(node.parent))
        answers[at] = answer
      end
      return answer
    end
    for _, node in ipairs(self.nodes) do
      ask(node.path)
    end
    kept = { set = set, byPath = self.byPath, answers = answers }
    self.marked[kind] = kept
  end
  local answer = kept.answers[path]
  if answer == nil then
    return set[path] == true
  end
  return answer
end

-- Marks the nodes, or takes the mark off when each has it already (similar to Unity's eye).
local function toggleMarks(kind, file, paths)
  local all = format.copy(type(project.setting(kind)) == "table" and project.setting(kind) or {})
  local set = type(all[file]) == "table" and all[file] or {}
  local every = #paths > 0
  for _, path in ipairs(paths) do
    every = every and set[path] == true
  end
  for _, path in ipairs(paths) do
    set[path] = not every or nil
  end
  all[file] = next(set) and set or nil
  project.setSetting(kind, all)
end

-- Picking a node for a reference (DESIGN 13.4): the inspector's Pick button waits for the next click on a node, in a node view or in
-- the node hierarchy, which sets the reference in place of choosing the node.
---@class onlr.editor.Picking
---@field id string the inspector's row
---@field file string the node file whose nodes it takes
---@field label string the property's name, for the node view's line
---@field needs string? for a reference to a component, the type that the node must have
---@field set fun(path: string)
local picking ---@type onlr.editor.Picking?

local function redrawViews()
  for _, view in pairs(views) do
    view.panel:redraw()
  end
end

---@param p onlr.editor.Picking?
local function startPick(p)
  picking = p
  redrawViews()
  ecs.event.emit("onlr.picking", p and p.id or false)
end

-- Gives the waiting reference the node clicked; true when a pick was waiting, so the click chooses nothing.
local function pick(file, path)
  local p = picking
  if not p then
    return false
  end
  startPick(nil)
  local node = path and file == p.file and project.tree(file).index[path]
  if node and p.needs and not node.components[p.needs] then
    console.add(("The node %s has no component %s."):format(node.name or node.path, p.needs), "warn", nil, "onlr")
  elseif node then
    p.set(path)
  elseif path then
    console.add("A reference names a node of its own node file.", "warn", nil, "onlr")
  end
  return true
end

local function hiddenList(file)
  local list = {}
  for path in pairs(marks("hidden", file)) do
    list[#list + 1] = path
  end
  table.sort(list)
  return list
end

---@param fresh boolean? the view dropped its nodes, so it asks the bounds of all of them again, as the preview and the game send only
---those that changed since (DESIGN 12.3, 12.6)
function View:sync(fresh)
  if self.live and self.width >= 1 then
    runners.setGameView(self.id, {
      fresh = fresh,
      x = self.x, y = self.y, zoom = self.zoom * self.scale,
      width = math.floor(self.width * self.scale), height = math.floor(self.height * self.scale), chosen = self.chosen,
      overlays = self:drawnOverlays(),
    })
    return
  end
  if not self.file then
    -- the preview draws nothing for a view without a file, as when its file was deleted (DESIGN 12.3)
    runners.setView(self.id, nil)
    return
  end
  if self.width < 1 then
    return
  end
  runners.setView(self.id, {
    path = self.file, x = self.x, y = self.y, zoom = self.zoom * self.scale,
    width = math.floor(self.width * self.scale), height = math.floor(self.height * self.scale), chosen = self.chosen,
    hidden = hiddenList(self.file), overlays = self:drawnOverlays(), camera = viewdraw.pictureRoom(self), fresh = fresh,
  })
end

function View:title()
  local file = self.file and project.file(self.file)
  local name = self.file and self.file:match("[^/]*$") or "Node view"
  self.panel.title = self.live and "Running game" or self.follow and ("Follow Node workspace: " .. name) or name
  -- a view that follows the Node workspace shows its changes, which the Node workspace's view marks
  self.panel.unsaved = file ~= nil and file.dirty and not self.follow
end

local refollow

---Turns the view to another node file, or to none, with the nodes that are chosen in it. A view of the running game goes on showing it, and
---has the file after (DESIGN 12.6).
---@param file string?
function View:show(file)
  -- an interface is laid out on the whole screen, so the UI workspace's view shows all of it at first (DESIGN 13.16)
  if self.pickerKind == "ui" and file and file ~= self.file then
    self.screenNext = true
  end
  self.file, self.lost = file, nil
  local chosen = project.chosen()
  local paths = file and chosen.file == file and chosen.paths or {}
  if self.live then
    self.fileChosen = paths
  else
    self.chosen = paths
    self:empty()
    self:sync(true)
  end
  self:title()
  self.panel:redraw()
  if not self.picker then
    refollow()
  end
end

-- The view that Play turns to the game: one that the user sees, the one that had the focus last before the others (DESIGN 12.6).
local function viewForGame()
  local here, best, rank = ecs.workspace.getCurrent(), nil, 0
  for _, view in pairs(views) do
    local seen = view.visible and view.width >= 1 and view.panel.workspace == here
    local r = (seen and 4 or 0) + (view == focused and 2 or 0) + (view == main and 1 or 0)
    if not best or r > rank or r == rank and view.id < best.id then
      best, rank = view, r
    end
  end
  return best
end

---Shows the running game in the view, or its node file again (DESIGN 12.6). The view keeps the file's chosen nodes for after,
---and shows the running node that the node hierarchy chose.
---@param on boolean
function View:setLive(on)
  if on == (self.live == true) then
    return
  end
  if on then
    self.fileChosen = self.chosen
    local n = shared.runningNode
    self.chosen = n and { tostring(n) } or {}
  else
    self.chosen = self.fileChosen or {}
    self.fileChosen = nil
    runners.setGameView(self.id, nil)
  end
  self.live = on
  self.drag, self.press, self.point, self.keptPivot = nil, nil, nil, nil
  self:empty()
  self:title()
  -- the view dropped the nodes that it had, of the game or of the file, so it asks all of them again (DESIGN 12.3)
  self:sync(true)
  self.panel:redraw()
end

-- The node view of a file: one without a dropdown first, as a view that follows the Node workspace shows its file too (DESIGN 13.9);
-- with mainOnly, only such a one.
local function viewOf(file, mainOnly)
  local found
  for _, view in pairs(views) do
    if view.file == file and not view.picker then
      return view
    elseif view.file == file and not mainOnly then
      found = found or view
    end
  end
  return found
end

-- Of the node views without a dropdown that fit, the one made first.
---@param fits fun(view: onlr.editor.View): boolean
---@return onlr.editor.View?
local function firstView(fits)
  local found
  for _, view in pairs(views) do
    if not view.picker and fits(view) and (not found or view.id < found.id) then
      found = view
    end
  end
  return found
end

-- The Node workspace's node file: of the main node view, else of the first one that shows a file (DESIGN 13.9).
local function mainFile()
  local view = main and views[main.panel] and main.file and main or firstView(function(other) return other.file ~= nil end)
  return view and view.file
end

-- The views that follow the Node workspace show its node file.
function refollow()
  local file = mainFile()
  for _, view in pairs(views) do
    if view.picker and view.follow and view.file ~= file then
      view:show(file)
    end
  end
end

---Chooses what a view with a dropdown shows: the Node workspace's node file while it follows it, or a node file of its own (DESIGN 13.9).
---@param follow boolean
---@param file string?
function View:choosePicked(follow, file)
  self.follow = follow
  if follow then
    file = mainFile()
  end
  -- a file chosen here opens in this view, in the place of the running game (DESIGN 12.6)
  if gameView == self then
    gameView = nil
    self:setLive(false)
    shared.setRunning(false)
  end
  if file ~= self.file then
    self:show(file)
    -- the new file's nodes come from the preview a moment later, and the view frames them all then, as F does (13.3), so a file
    -- that is not where the view looked shows at once; the UI workspace's shows the whole screen in place of them (13.16)
    self.frameNext = self.pickerKind ~= "ui" or nil
  else
    self:title()
  end
  if file then
    project.choose(file, self.chosen, true)
  end
  self.panel:redraw()
end

-- What the dropdown of the Tile and the UI workspace's view lists, each by its view's kind (DESIGN 13.10, 13.16).
local HOLDERS = {
  tile = { heading = "Node files with a grid", none = "No node file has a grid", tip = "Add an onlr.grid component to a node to paint tiles",
    files = function()
      return project.nodeFilesWith("onlr.grid")
    end },
  ui = { heading = "Node files with an interface", none = "No node file has an interface", tip = "Add a part, such as a button, from Parts",
    files = parts.nodeFiles },
}

-- The dropdown of a view's title: Follow Node workspace, then the node files that use the ira-script of the graph panel that had the focus
-- last, or, in the Tile and the UI workspace, those that hold a grid or an interface, the shown one checked (DESIGN 13.9, 13.10, 13.16).
function View:openPicker()
  local entries = {
    { label = "Follow Node workspace", checked = self.follow == true, tooltip = "Show the node file that the Node workspace shows",
      onClick = function()
        self:choosePicked(true, nil)
      end },
    { line = true },
  }
  local holders = HOLDERS[self.pickerKind]
  if holders then
    entries[#entries + 1] = { label = holders.heading, heading = true }
    local files = holders.files()
    for _, path in ipairs(files) do
      entries[#entries + 1] = { label = path, checked = not self.follow and self.file == path, onClick = function()
        self:choosePicked(false, path)
      end }
    end
    if not files[1] then
      entries[#entries + 1] = { label = holders.none, enabled = false, tooltip = holders.tip }
    end
    return self.panel:openMenu(entries)
  end
  local graphFile = graphs.lastGraph("script")
  if not graphFile then
    entries[#entries + 1] = { label = "Node files", heading = true }
    entries[#entries + 1] = { label = "No ira-script is open", enabled = false, tooltip = "Open an ira-script to preview it on a node file" }
  else
    local name = graphFile:match("([^/]+)%.lua$") or graphFile
    entries[#entries + 1] = { label = "Node files that use " .. name, heading = true }
    local users = project.nodeFilesUsing(graphFile)
    for _, path in ipairs(users) do
      entries[#entries + 1] = { label = path, checked = not self.follow and self.file == path, onClick = function()
        self:choosePicked(false, path)
      end }
    end
    if not users[1] then
      entries[#entries + 1] = { label = "No node file uses " .. name, enabled = false,
        tooltip = "Add " .. name .. " to a node in the Node workspace to preview it here" }
    end
  end
  self.panel:openMenu(entries)
end

---Opens a node file in a node view, or shows the view that has it. With paths, the view chooses those nodes, which it keeps when it
---gets the focus. The node hierarchy and the inspector turn from the running game to the node file, and so does its view if it showed the
---game (DESIGN 12.6).
---@param file string
---@param paths string[]?
local function openFile(file, paths)
  local view = viewOf(file, true)
  if not view and shared.isGone(file) then
    return
  end
  -- the UI workspace's view is the large one there, so it takes a node file that is opened in that workspace (DESIGN 13.16)
  local here = ecs.workspace.getCurrent()
  for _, own in pairs(views) do
    if own.pickerKind == "ui" and own.visible and own.panel.workspace == here then
      if paths then
        project.choose(file, paths)
      end
      own:choosePicked(own.follow == true and mainFile() == file, file)
      ecs.layout.focus(own.panel)
      return
    end
  end
  -- A node view that shows no file takes it; a view with a dropdown shows what it chooses (DESIGN 13.9).
  local empty = not view and firstView(function(other) return not other.file end) or nil
  if gameView and gameView == (view or empty) then
    gameView = nil
  end
  if runners.running.playing then
    shared.setRunning(false)
  end
  if empty then
    empty:show(file)
    view = empty
  end
  if view then
    if paths then
      view.chosen = paths
      project.choose(file, paths)
    end
    ecs.layout.focus(view.panel)
    return
  end
  -- a headless run, as a script's, has no panels (OpenECS DESIGN 13.6)
  if ecs.app.isHeadless() then
    if paths then
      project.choose(file, paths)
    end
    return
  end
  local beside = main and views[main.panel] and main or firstView(function() return true end)
  local target = beside and beside.panel or nil
  -- A node file opens in the Node workspace's views, and their workspace shows first, as a panel opens beside a target of the shown
  -- workspace: so a file opened from the Script workspace, whose view follows its dropdown, shows in the Node workspace, and the
  -- Script workspace stays as it was (DESIGN 13.3). With no view without a dropdown, the new one opens in the workspace named Node, as
  -- the preset names it (DESIGN 13.1).
  if target then
    ecs.workspace.switch(target.workspace)
  else
    shared.switchWorkspace("Node")
  end
  local made = ecs.layout.open("onlr.view", { file = file, chosen = paths }, target, target and "center" or nil)
  if made then
    ecs.layout.focus(made)
  end
end

-- Coordinates and selection

function View:toScreen(wx, wy)
  return (wx - self.x) * self.zoom, (wy - self.y) * self.zoom
end

function View:toWorld(sx, sy)
  return sx / self.zoom + self.x, sy / self.zoom + self.y
end

-- The chosen paths as a set, made again when the view's list is another one; the list is replaced, never changed in place.
function View:isChosen(path)
  if self.chosenFor ~= self.chosen then
    local set = {}
    for _, chosen in ipairs(self.chosen) do
      set[chosen] = true
    end
    self.chosenFor, self.chosenSet = self.chosen, set
  end
  return self.chosenSet[path] == true
end

function View:choose(paths)
  if self.live then
    -- one running node is chosen, as in the node hierarchy, which follows it
    local last = paths[#paths]
    self.chosen = last and { last } or {}
    self:sync()
    shared.chooseRunning(last and tonumber(last))
    return
  end
  self.chosen = paths
  project.choose(self.file, paths)
end

-- Methods from nodeviewtools.lua, nodeviewdraw.lua and nodeviewinput.lua
View.selectionMiddle = tools.selectionMiddle
View.placesKey = tools.placesKey
View.gizmo = tools.gizmo
View.hits = tools.hits
View.handleAt = tools.handleAt
View.startToolDrag = tools.startToolDrag
View.toolDrag = tools.toolDrag
View.tileTargets = tools.tileTargets
View.cellAt = tools.cellAt
View.tileAct = tools.tileAct
View.tilePointer = tools.tilePointer
View.dropImages = viewdraw.dropImages
View.empty = viewdraw.empty
View.dragOver = viewdrop.over
View.drop = viewdrop.drop
View.fit = viewinput.fit
View.fitScreen = viewinput.fitScreen
View.glideTo = viewinput.glideTo
View.stopGlide = viewinput.stopGlide
View.cancelDrag = viewinput.cancelDrag

local functions

function View:draw(surface)
  viewdraw.draw(self, surface, picking)
end

function View:menu(event, x, y)
  viewinput.menu(self, event, x, y, functions)
end

function View:pointer(event)
  viewinput.pointer(self, event, picking, pick)
end

-- The link's messages for the views
runners.viewListeners[#runners.viewListeners + 1] = function(kind, message, block, size)
  for _, view in pairs(views) do
    if kind == "down" then
      view.panel:redraw()
    elseif view.id == message.view and (message.live == true) == (view.live == true) and (view.live or message.path == view.file) then
      -- what the preview sent of the file that the view showed before is passed over (DESIGN 12.3)
      viewdraw.applyMessage(view, kind, message, block, size)
    end
  end
end

function View.create(panel, saved, version)
  local self = setmetatable({
    panel = panel, id = runners.newViewId(), x = -40, y = -40, zoom = 1, width = 0, height = 0, scale = 1, chosen = {},
    visible = false, nodes = {}, byPath = {}, indexOf = {}, overlays = {},
  }, View)
  if version == STATE_VERSION and type(saved) == "table" then
    self.file = saved.file
    self.x, self.y, self.zoom = saved.x or self.x, saved.y or self.y, saved.zoom or 1
    self.chosen = type(saved.chosen) == "table" and saved.chosen or self.chosen
    for _, overlay in ipairs(OVERLAYS) do
      if type(saved.overlays) == "table" and saved.overlays[overlay.id] == false then
        self.overlays[overlay.id] = false
      end
    end
  end
  -- a view whose state names follow has the dropdown, as the preset gives the Script workspace's (DESIGN 13.9)
  if type(saved) == "table" and type(saved.follow) == "boolean" then
    self.picker, self.follow = true, saved.follow
    -- the Tile workspace's lists the node files that hold a grid, the UI workspace's those that hold an interface, and the others' those that
    -- use the Script workspace's ira-script (DESIGN 13.10, 13.16)
    self.pickerKind = HOLDERS[saved.kind] and saved.kind or "script"
    self.screenNext = self.pickerKind == "ui" and not saved.zoom or nil
    -- its world starts below the bar, so the window's frame and its name show whole
    if saved.y == nil then
      self.y = self.y - HEADER
    end
  end
  -- a kept view may show a file that is gone since (DESIGN 13.2)
  local shown = self.file and project.file(self.file)
  if not shown or shown.missing then
    self.file = nil
  end
  if self.follow then
    self.file = mainFile()
  elseif not self.file and not self.picker and project.folder() ~= "" and next(views) == nil then
    self.file = project.manifest() and project.manifest().startNode
  end
  views[panel] = self
  panel:acceptDrops({ "file-list", "onlr.part", "onlr.picture" })
  self:title()
  return self
end

function View:event(event)
  local kind = event.type
  if kind == "focused" then
    if focused ~= self then
      focused = self
      -- the Overlays bar shows this view's (DESIGN 13.3)
      ecs.event.emit("onlr.overlays")
    end
    if not self.picker and main ~= self then
      main = self
      refollow()
    end
    -- while the game plays, the node hierarchy and the inspector show what the focused view shows, the game or its file (DESIGN 12.6);
    -- gameView says so at once, and live only once the event onlr.shown came
    if runners.running.playing and shared.running ~= (gameView == self) then
      shared.setRunning(gameView == self)
    end
    if self.file and not self.live then
      project.choose(self.file, self.chosen, true)
    end
  elseif kind == "shown" then
    self.visible = true
    -- until a node view gets the focus, as in a kept layout that had it in another panel, the first one seen is the main one, and the
    -- hierarchy and the inspector show its file (DESIGN 13.2)
    if not main and not self.picker and self.file then
      main = self
      refollow()
      if not project.chosen().file then
        project.choose(self.file, self.chosen, true)
      end
    end
  elseif kind == "hidden" then
    self.visible = false
  elseif kind == "pointerLeave" then
    -- nothing is under the pointer any more: neither an icon, whose name shows, nor the dropdown, nor a tile stamp preview
    viewicons.follow(self, nil)
    self.pickerPress = nil
    if self.pickerHover or self.hoverPos then
      self.pickerHover, self.hoverPos = nil, nil
      self.panel:redraw()
    end
  elseif kind == "dragOver" then
    self:dragOver(event)
  elseif kind == "dragLeave" then
    self:dragOver(nil)
  elseif kind == "drop" then
    self:drop(event)
  elseif self.picker and not self.drag and not self.tileDrag and not self.press
    and (kind == "pointerDown" or kind == "pointerMove" or kind == "pointerUp")
    and (event.y or 0) / self.scale < HEADER then
    viewicons.follow(self, nil)
    -- the bar at the top holds the dropdown, which a press opens (DESIGN 13.9)
    local over = (event.x or 0) / self.scale < 6 + math.min(self.width - 12, 360)
    if over ~= (self.pickerHover == true) then
      self.pickerHover = over or nil
      self.panel:redraw()
    end
    -- at the release, as the core's menus open, so the press and its release both reach the view
    if kind == "pointerDown" and event.button == 1 and over then
      self.pickerPress = true
    elseif kind == "pointerUp" and event.button == 1 then
      local open = self.pickerPress and over
      self.pickerPress = nil
      if open then
        self:openPicker()
      end
    end
  elseif kind == "pointerDown" or kind == "pointerMove" or kind == "pointerUp" or kind == "wheel" then
    if kind == "pointerUp" and event.button == 1 then
      self.pickerPress = nil
    end
    if self.pickerHover and kind == "pointerMove" then
      self.pickerHover = nil
      self.panel:redraw()
    end
    if kind == "pointerDown" or kind == "wheel" then
      self:stopGlide()
    end
    self:pointer(event)
  end
end

-- what the view reads back when it opens again: its file, place, zoom, overlays and, in a picker, what it follows (DESIGN 13.3)
function View:saveState()
  local state = { file = not self.follow and self.file or nil }
  -- one that waits for the screen that it shows, as one that was not seen yet, has no place of its own to keep
  if not self.screenNext then
    state.x, state.y, state.zoom = self.x, self.y, self.zoom
  end
  if next(self.overlays) then
    state.overlays = format.copy(self.overlays)
  end
  if self.picker then
    state.follow = self.follow == true
    state.kind = self.pickerKind
  end
  return state
end

-- what a test reads of the view, which no session keeps: why it cannot show its file, whether the preview drew it, a drop from another
-- application that hovers, where what is dragged over it goes, what a drag is in line with, the Shape tool's handles, the icons with the names under the pointer, and where
-- the picture of the game's screen is (OpenECS DESIGN 4.1)
function View:testState()
  local state = self:saveState()
  state.icons, state.names = viewicons.testState(self)
  state.handles = project.tool() == "shape" and shapetool.places(self) or nil
  state.noHandles = project.tool() == "shape" and shapetool.whyNone(self) or nil
  state.error, state.drawn, state.externalDrop = self.error, self.frame ~= nil, self.externalDrop or nil
  state.gliding = self.glide ~= nil or nil
  local landing = self.landing
  state.landing = landing and { parent = landing.parent.path, index = landing.index, holds = landing.holder ~= nil, line = landing.line, box = landing.box } or nil
  state.lines = self.drag and self.drag.lines or landing and landing.lines or nil
  local x, y, width, height = viewdraw.pictureRect(self)
  state.camera = x and { x = x, y = y, width = width, height = height } or nil
  return state
end

function View:save()
  if self.file and not project.saveFile(self.file) then
    return nil, self.file .. " is not saved"
  end
  return true
end

function View:destroy()
  -- the timers of a glide and of a click hold the view, whose panel is gone
  self:stopGlide()
  if self.clearing then
    self.clearing:stop()
  end
  ui.forget(self.panel)
  runners.setView(self.id, nil)
  runners.setGameView(self.id, nil)
  self:dropImages()
  if focused == self then
    focused = nil
  end
  if gameView == self then
    gameView = nil
  end
  views[self.panel] = nil
  if main == self then
    main = nil
    refollow()
  end
  -- a node file still unsaved when its view closes was discarded, as OpenECS asks first (DESIGN 13.6): the editor reads it back from
  -- disk, unless another view that marks it shows it. A view that follows the Node workspace, or shows the running game, asked nothing.
  if self.file and not self.follow and not self.live then
    for _, other in pairs(views) do
      if other.file == self.file and not other.follow and not other.live then
        return
      end
    end
    project.discard(self.file)
  end
end

ecs.panel.registerType({
  name = "view",
  title = "Node view",
  category = "Node",
  open = "onlr.showNodeView",
  surface = "gpu",
  -- the tool and the settings, such as the grid, change every view; other events draw again only the views of their file
  redrawOn = { "onlr.tool", "onlr.settings" },
  stateVersion = STATE_VERSION,
  create = View.create,
  draw = View.draw,
  event = View.event,
  saveState = View.saveState,
  testState = View.testState,
  save = View.save,
  destroy = View.destroy,
})

-- The project's events

ecs.event.subscribe("onlr.opened", function(_, value)
  -- The project that was open already keeps its views. As the editor starts, the command line's project may have taken the place of the kept
  -- session's, whose news comes only now (DESIGN 13.2).
  if value.already or value.folder ~= project.folder() then
    return
  end
  console.setFolder(project.folder())
  runners.restartPreview()
  -- The start node opens when no node view shows a file: in one of them, or in a new one, which a kept layout goes without.
  local manifest = project.manifest()
  local start = manifest and manifest.startNode
  if start and not mainFile() and (not value.restored or firstView(function() return true end)) then
    openFile(start)
    project.choose(start, {}, true)
  end
  refollow()
end)

ecs.event.subscribe("onlr.closed", function()
  runners.close()
  for _, view in pairs(views) do
    view:show(nil)
  end
end)

ecs.event.subscribe("onlr.changed", function(_, value)
  runners.filesChanged(value and value.files or {})
  for _, view in pairs(views) do
    shared.followFile(view, "node")
    view:title()
  end
  -- Undoing or redoing a change made in a file that no node view shows opens a view of it; the files that it changed only to keep
  -- their names right stay as they are (DESIGN 13.6).
  local file = value and value.history and value.shows and project.file(value.shows)
  if file and file.kind == "node" and file.data and (file.dirty or value.made) and not viewOf(value.shows) then
    openFile(value.shows)
  end
end)

-- A node view of a file that was renamed or moved shows it under its new path, while it is a node file there.
ecs.event.subscribe("onlr.renamed", function(_, value)
  for _, view in pairs(views) do
    local was = view.file
    shared.followFile(view, "node", value)
    if view.file and view.file ~= was then
      view:title()
      view:sync()
    end
  end
end)

ecs.event.subscribe("onlr.saved", function()
  for _, view in pairs(views) do
    view:title()
  end
end)

ecs.event.subscribe("onlr.chosen", function(_, chosen)
  for _, view in pairs(views) do
    if view.file == chosen.file and view.live then
      -- the file's choice waits for after the running game
      view.fileChosen = chosen.paths
    elseif view.file == chosen.file then
      if not format.same(view.chosen, chosen.paths) then
        view.point = nil
      end
      view.chosen = chosen.paths
      view:sync()
      view.panel:redraw()
    end
  end
end)

-- One node view shows the running game while it plays, as the node hierarchy and the inspector do, and follows its chosen node; the others
-- keep their files (DESIGN 12.6).
local function followRunning()
  if not runners.running.playing then
    gameView = nil
  elseif shared.running and not gameView then
    gameView = viewForGame()
  end
  local n = shared.runningNode
  -- the hierarchy shows the tree, and the chosen node's values show in the inspector and as the handles in the game's own view, which stays
  -- beside a view of a file
  runners.watch(shared.running, n and (shared.running or gameView) and { n } or {})
  for _, view in pairs(views) do
    view:setLive(view == gameView)
    if view == gameView then
      local chosen = n and { tostring(n) } or {}
      if not format.same(view.chosen, chosen) then
        view.chosen, view.point = chosen, nil
        view:sync()
        view.panel:redraw()
      end
    end
  end
end
-- the running game or its chosen node shown or chosen (onlr.shown), or a game that starts or ends (onlr.state), changes what the views show
ecs.event.subscribe("onlr.state", followRunning)
ecs.event.subscribe("onlr.shown", followRunning)

-- A node hidden or shown again changes what each view draws; the views draw again after, at the setting (redrawOn).
ecs.event.subscribe("onlr.settings", function(_, setting)
  if setting == "hidden" then
    for _, view in pairs(views) do
      view:sync()
    end
  end
end)

-- Makes the nodes' icons of every open view again (DESIGN 13.3).
local function renewMarkers()
  for _, view in pairs(views) do
    view.markers = nil
    view.panel:redraw()
  end
end

-- a type may name another icon now
ecs.event.subscribe("onlr.types", renewMarkers)

ecs.event.subscribe("onlr.disk", function(_, value)
  if value.kind == "code" then
    -- A script or the manifest changed: the preview starts again, so nothing of the old code stays in it (DESIGN 12.5).
    runners.restartPreview()
  elseif value.kind == "asset" then
    runners.reload(value.path)
    if value.path:find("%.svg$") then
      viewicons.forgetPicture(value.path)
      renewMarkers()
    end
  elseif value.kind == "files" then
    -- the running game goes on, with its files as they are now (DESIGN 12.7)
    runners.swapFiles(value.paths)
  end
end)

-- The functions

---Turns the node hierarchy, the inspector and a node view to the running game, or back to the node file that the hierarchy shows (DESIGN 12.6).
---@param on boolean
local function showRunning(on)
  -- another file's view goes on showing the game beside the file
  if not on and gameView and gameView.file == shared.file() then
    gameView = nil
  end
  shared.setRunning(on)
end

-- At Play, the view that had the focus last turns to the game, also when another one showed the game before.
local function showPlaying()
  gameView = viewForGame()
  shared.setRunning(true)
end

-- Plays the game, or a node file alone, in the Game panel, or in a window of its own (DESIGN 12.10, 13.18).
---@param file string?
local function play(file)
  local size, seen
  if not gamepanel.inWindow() then
    local view = viewForGame()
    seen = view and view.visible and view.panel.workspace == ecs.workspace.getCurrent() and view or nil
    local width, height = gamepanel.size(seen and seen.width * seen.scale or nil, seen and seen.height * seen.scale or nil)
    size = ("%dx%d"):format(width, height)
  end
  if runners.play(file, nil, size) then
    showPlaying()
    if size then
      gamepanel.bringUp(seen and seen.panel)
    end
  end
end

-- What Play plays (DESIGN 13.9): the node file of the shown workspace's view with a dropdown while it shows one of its own, as the
-- game's only root; else the game from its start.
local function playedFile()
  local panel = ecs.layout.findByType("onlr.view")
  local view = panel and views[panel]
  if view and view.picker and not view.follow and view.visible and view.file then
    return view.file
  end
end

local function current()
  if focused and views[focused.panel] and focused.file then
    return focused
  end
  local chosen = project.chosen()
  return chosen.file and viewOf(chosen.file) or nil
end

-- Whether the panels show the running game, whose nodes these actions do not change: the project's chosen nodes, which nobody sees then,
-- stay as they are, and the console says so (DESIGN 12.6).
local function refuseRunning()
  if shared.running and runners.running.playing then
    console.add("The panels show the running game. Choose Node file in Node hierarchy to change the project's nodes.", "warn", nil, "onlr")
    return true
  end
  return false
end

local function onChosen(fn)
  return function()
    if refuseRunning() then
      return
    end
    local chosen = project.chosen()
    if chosen.file and #chosen.paths > 0 then
      fn(chosen.file, chosen.paths)
    end
  end
end

---The focused panel that draws a component's values.
---@return onlr.editor.Diagram?
local function focusedDiagram()
  for _, query in ipairs(graphs.diagrams) do
    local diagram = query()
    if diagram then
      return diagram
    end
  end
end

-- Delete, Copy, Paste and Duplicate act on the graph, the state machine or the frames whose panel has the focus, on the same keys and menu
-- entries (DESIGN 13.9, 13.13, 13.14): gives whether one did.
local function graphFocused(action)
  local graph = graphs.focused() or focusedDiagram()
  if graph then
    graph[action](graph)
    return true
  end
  return false
end

-- onChosen, but for the graph that has the focus.
local function onGraph(action, fn)
  local nodes = onChosen(fn)
  return function()
    if not graphFocused(action) then
      nodes()
    end
  end
end

local function say(_, message)
  if message then
    console.add(message, "warn", nil, "onlr")
  end
end

-- The node file that the selections act on: the focused node view's, or the chosen nodes'.
local function shownFile()
  local view = current()
  local file = view and view.file or project.chosen().file
  return shared.isThere(file, "node") and file or nil
end

-- A node and every node under it, in the tree's order, once each, after what `out` holds.
local function withChildren(node, out, seen)
  if not seen[node.path] then
    seen[node.path] = true
    out[#out + 1] = node.path
  end
  for _, child in ipairs(node.children or {}) do
    withChildren(child, out, seen)
  end
  return out
end

-- The node view that the Overlays bar acts on: the one that had the focus last, or another (DESIGN 13.3).
local function overlaid()
  return focused and views[focused.panel] and focused or select(2, next(views))
end

---Shows the whole of the chosen screen in the node view of a workspace, at once, or when the preview drew it (DESIGN 13.16).
---@param workspace integer
local function showScreen(workspace)
  local view
  for _, each in pairs(views) do
    if each.visible and not each.live and each.panel.workspace == workspace and (each == focused or not view) then
      view = each
    end
  end
  if not view then
    return
  end
  local wanted, screen = screens.chosen(), view.screen
  if screen and screen.window.width == wanted.width and screen.window.height == wanted.height then
    view:fitScreen()
  else
    view.screenNext = true
  end
end

---Shows an overlay in the node view that had the focus last, or leaves it out (DESIGN 13.3).
---@param id string
---@param on boolean
local function setOverlay(id, on)
  local view = overlaid()
  if view then
    -- an overlay that shows is left out of the table, so a view that shows them all saves none
    if on then
      view.overlays[id] = nil
    else
      view.overlays[id] = false
    end
    view:sync()
    view.panel:redraw()
    ecs.event.emit("onlr.overlays")
  end
end

functions = {
  openFile = { sig = "void(string file)", doc = "Open a project file where it is edited (node files in a node view, other files in their editor)", fn = function(file)
    if type(file) ~= "string" or file == "" then
      return
    end
    if not project.isNodeFile(file) then
      if shared.isGone(file) then
        return
      end
      if not project.file(file) and not fs.info(project.folder() .. file) then
        console.add(file .. ": no such file", "warn", nil, "onlr")
        return
      end
      local kind = fs.kindOf(file)
      if kind and kind.name == "onlr.node" then
        shared.openOther(file)
      else
        shared.openFile(file)
      end
      return
    end
    openFile(file)
  end },
  showNodes = { sig = "void(string file, value paths)", doc = "Open a node file in a node view, and choose nodes of it", fn = openFile },
  play = { sig = "void()", doc = "Play", fn = function()
    play(playedFile())
  end },
  playFile = { sig = "void()", doc = "Play this node", fn = function()
    local view = current()
    play(view and view.file)
  end },
  pause = { sig = "void()", doc = "Pause or resume", fn = function()
    runners.pause(not runners.running.paused)
  end },
  step = { sig = "void()", doc = "Step", fn = runners.step },
  stop = { sig = "void()", doc = "Stop", fn = runners.stop },
  restart = { sig = "void()", doc = "Restart LÖVE link", fn = runners.restartPreview },
  downloadLove = { sig = "void()", doc = "Download LÖVE for this system, which plays the game and draws the node views", fn = runners.downloadLove },
  running = { sig = "value()", doc = "The running game: whether it plays and is paused, its tree and the watched values", fn = function()
    return runners.running
  end },
  watch = { sig = "void(bool tree, value nodes)", doc = "Ask the running game for its tree, and for the values of nodes", fn = runners.watch },
  previewReady = { sig = "bool()", doc = "Whether the preview runs", fn = runners.previewReady },
  view = { sig = "value(string file)", doc = "The node view of a node file: its place, zoom and the nodes' bounds", fn = function(file)
    local view = viewOf(file)
    return view and { x = view.x, y = view.y, zoom = view.zoom, nodes = view.nodes } or nil
  end },
  deleteChosen = { sig = "void()", doc = "Delete the selected nodes, blocks or Shape point", fn = function()
    if graphFocused("deleteChosen") then
      return
    end
    local view = shared.running and gameView or current()
    if view and project.tool() == "shape" and view.point and shapetool.removePoint(view) then
      return
    end
    if refuseRunning() then
      return
    end
    onChosen(function(file, paths)
      say(services.removeNode(file, paths))
    end)()
  end },
  duplicateChosen = { sig = "void()", doc = "Duplicate the selected nodes or blocks", fn = onGraph("duplicateChosen", function(file, paths)
    local made = project.duplicate(file, paths)
    if #made > 0 then
      project.choose(file, made)
    end
  end) },
  copyChosen = { sig = "void()", doc = "Copy the selected nodes or blocks", fn = onGraph("copyChosen", project.copyNodes) },
  pasteChosen = { sig = "void()", doc = "Paste the copied nodes or blocks", fn = function()
    if graphFocused("paste") or refuseRunning() then
      return
    end
    local chosen = project.chosen()
    if chosen.file then
      local made, message = project.paste(chosen.file, chosen.paths[1] or "")
      say(nil, message)
      if #made > 0 then
        project.choose(chosen.file, made)
      end
    end
  end },
  frame = { sig = "void()", doc = "Frame the selected nodes, or all nodes when none is selected", fn = function()
    local view = shared.running and gameView or current()
    if view then
      view:fit()
    end
  end },
  cancelPick = { sig = "void()", doc = "End a drag in the node view and put its nodes back, or stop picking a node, tile animation frames, or painting tiles", fn = function()
    local diagram = focusedDiagram()
    if focused and views[focused.panel] and focused:cancelDrag() or diagram and diagram.cancelDrag and diagram.cancelDrag() then
      return
    end
    if tile.pickingAnimation() then
      tile.setPickingAnimation(nil)
      return
    end
    if tile.tool() then
      tile.setTool(nil)
    end
    startPick(nil)
  end },
  selectAll = { sig = "void()", doc = "Select every node of the node file, or every block of the graph", fn = function()
    if graphFocused("selectAll") or refuseRunning() then
      return
    end
    local file = shownFile()
    local top = file and project.tree(file).first
    if top then
      project.choose(file, withChildren(top, {}, {}))
    end
  end },
  selectWithChildren = { sig = "void()", doc = "Select the children of the selected nodes too", fn = onGraph("selectWithChildren", function(file, paths)
    local tree, out, seen = project.tree(file), {}, {}
    for _, path in ipairs(paths) do
      local node = tree.index[path]
      if node then
        withChildren(node, out, seen)
      end
    end
    project.choose(file, out)
  end) },
  hideChosen = { sig = "void()", doc = "Hide or show the selected nodes in the node view", fn = onChosen(function(file, paths)
    toggleMarks("hidden", file, paths)
  end) },
  lockChosen = { sig = "void()", doc = "Lock or unlock the selected nodes in the node view", fn = onChosen(function(file, paths)
    toggleMarks("locked", file, paths)
  end) },
  toggleOverlay = { sig = "void(string id)", doc = "Show or hide an overlay of the node view that had the focus last: grid, frame, gizmos, icons, marks, shaders or motion",
    fn = function(id)
      local view = overlaid()
      if view then
        setOverlay(id, not view:shows(id))
      end
    end },
  toolMove = { sig = "void()", doc = "Move tool", fn = function()
    project.setTool("move")
  end },
  -- the node view's B and I, which start painting in the Tile workspace's view only, and E, R and F, which are the tile tools Erase,
  -- Rectangle and Fill while it paints (DESIGN 13.10)
  keyB = { sig = "void()", doc = "Brush tool, in the Tile workspace", fn = function()
    if focused and focused.pickerKind == "tile" then
      tile.setTool("brush")
    end
  end },
  keyI = { sig = "void()", doc = "Pick tool, in the Tile workspace", fn = function()
    if focused and focused.pickerKind == "tile" then
      tile.setTool("pick")
    end
  end },
  keyE = { sig = "void()", doc = "Rotate tool, or Erase while painting tiles", fn = function()
    project.setTool(tools.paints(focused) and "erase" or "turn")
  end },
  keyR = { sig = "void()", doc = "Scale tool, or Rectangle while painting tiles", fn = function()
    project.setTool(tools.paints(focused) and "rectangle" or "scale")
  end },
  keyF = { sig = "void()", doc = "Frame the selected nodes, or the Fill tool while painting tiles", fn = function()
    if tools.paints(focused) then
      project.setTool("fill")
    else
      functions.frame.fn()
    end
  end },
  toolTurn = { sig = "void()", doc = "Rotate tool", fn = function()
    project.setTool("turn")
  end },
  toolScale = { sig = "void()", doc = "Scale tool", fn = function()
    project.setTool("scale")
  end },
  toolShape = { sig = "void()", doc = "Shape tool, which drags a shape's corners and edges, and a property's points", fn = function()
    project.setTool("shape")
  end },
  toggleLines = { sig = "void()", doc = "Turn lining nodes up with others while you drag them on or off", fn = function()
    project.setSetting("lines", project.setting("lines") ~= true)
  end },
  pivotOwn = { sig = "void()", doc = "Rotate and scale each node around its own origin", fn = function()
    project.setSetting("pivot", "own")
  end },
  pivotBounds = { sig = "void()", doc = "Rotate and scale each node around its own center", fn = function()
    project.setSetting("pivot", "bounds")
  end },
  pivotSelection = { sig = "void()", doc = "Rotate and scale selected nodes around their combined center", fn = function()
    project.setSetting("pivot", "selection")
  end },
}

for key, name in pairs({
  ["Delete"] = "onlr.deleteChosen", ["Ctrl+D"] = "onlr.duplicateChosen", ["Ctrl+C"] = "onlr.copyChosen",
  ["Ctrl+V"] = "onlr.pasteChosen", ["W"] = "onlr.toolMove", ["E"] = "onlr.keyE",
  ["R"] = "onlr.keyR", ["T"] = "onlr.toolShape", ["F"] = "onlr.keyF", ["H"] = "onlr.hideChosen",
  ["L"] = "onlr.lockChosen", ["Ctrl+A"] = "onlr.selectAll", ["Shift+A"] = "onlr.selectWithChildren",
  -- the tile tools (DESIGN 13.10): B and I start painting, and E, R and F above are Erase, Rectangle and Fill while it goes on
  ["B"] = "onlr.keyB", ["I"] = "onlr.keyI", ["X"] = "onlr.flipStampX", ["Y"] = "onlr.flipStampY", ["Z"] = "onlr.turnStamp",
}) do
  ecs.key.bind("onlr.view", key, name)
end
-- after Delete, which the menus so show
ecs.key.bind("onlr.view", "Backspace", "onlr.deleteChosen")

if project.folder() ~= "" then
  console.setFolder(project.folder())
  runners.ensurePreview()
end

-- The other parts call the functions themselves; init.lua registers them as the plugin's (DESIGN 13.1).
---@type table<string, any>
local part = {
  functions = functions,
  marks = marks,
  toggleMarks = toggleMarks,
  startPick = startPick,
  pick = pick,
  showScreen = showScreen,
  picking = function()
    return picking
  end,
}
for name, entry in pairs(functions) do
  part[name] = entry.fn
end
part.showRunning = showRunning

---Gives the node view the graph panel's queries, which graph.lua calls as it loads, so this file does not require it (DESIGN 13.9).
---@param lastGraph fun(kind: "script"|"shader"): string?
---@param focused fun(): onlr.editor.Graph?
function part.useGraphs(lastGraph, focused)
  graphs.lastGraph, graphs.focused = lastGraph, focused
end

---Gives the node view a query of the panel that has the focus among those that draw a component's values, the States panel's (DESIGN 13.13) and
---the Animation workspace's (13.14), which each file calls as it loads.
---@param focused fun(): onlr.editor.Diagram?
function part.useDiagram(focused)
  graphs.diagrams[#graphs.diagrams + 1] = focused
end

part.focusedDiagram = focusedDiagram

---The overlays of the node view that had the focus last, which the Overlays bar shows (DESIGN 13.3): each one's id, icon, label and
---whether it shows; nil when no node view is open.
---@return { id: string, icon: string, label: string, on: boolean }[]?
function part.overlays()
  local view = overlaid()
  if not view then
    return nil
  end
  local list = {}
  for i, overlay in ipairs(OVERLAYS) do
    list[i] = { id = overlay.id, icon = overlay.icon, label = overlay.label, on = view:shows(overlay.id) }
  end
  return list
end

part.setOverlay = setOverlay

---A node view's panel, the focused one's first, beside which a graph panel opens (DESIGN 13.9); nil when none is open.
---@return ecs.Panel?
function part.panel()
  local view = focused and views[focused.panel] and focused or select(2, next(views))
  return view and view.panel
end

-- The inspector's dragged value of a component's property, which the views of its file show on the chosen node's handles; nil when the
-- drag is over (DESIGN 13.4).
---@param file string?
---@param typeName string?
---@param name string?
---@param value any
function part.showValues(file, typeName, name, value)
  shapetool.setInspected(file, typeName, name, value)
  for _, view in pairs(views) do
    if view.file == file or not file then
      view.panel:redraw()
    end
  end
end

---What a node view has of a node of a node file, as the preview sent it (runner/treeview.lua); nil while no view shows the file, or before the
---preview answered.
---@param file string
---@param path string
---@return table?
function part.placed(file, path)
  local view = viewOf(file)
  return view and not view.live and view.byPath[path] or nil
end
parts.setPlaced(part.placed)

---Goes to the node that holds a graph being edited (DESIGN 13.9), or a grid (13.10): the node views with a dropdown of the kind, the
---Script workspace's or the Tile workspace's, show the node's
---file, following the Node workspace when it shows it, and frames the node when its bounds come; the node is chosen, so the inspector
---shows it. A view that shows the running game stays on it.
---@param file string
---@param nodePath string
---@param kind "script"|"tile"? the views' kind, "script" if missing
function part.showHolder(file, nodePath, kind)
  for _, view in pairs(views) do
    if view.picker and view.pickerKind == (kind or "script") and not view.live then
      local follow = view.follow == true and mainFile() == file
      if view.file ~= file or view.follow ~= follow then
        view:choosePicked(follow, file)
      else
        view.frameNext = true
      end
    end
  end
  project.choose(file, { nodePath }, true, true)
  for _, view in pairs(views) do
    if view.picker and view.pickerKind == (kind or "script") and view.frameNext and view.file == file and #view.nodes > 0 then
      view.frameNext = nil
      view:fit()
    end
  end
end

return part
