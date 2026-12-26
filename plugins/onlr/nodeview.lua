-- The node view (DESIGN 13.3), and the functions Play, Play this node, Pause, Step and Stop.
-- A node view shows a view of a node file: the preview draws the nodes into a frame, and the panel draws over it
-- the grid, the window's frame, the outlines of the chosen nodes and the handles of the tool (DESIGN 12.3).
-- It draws with gpu: the frame is a texture on the graphics card, which each frame replaces, so drawing the panel copies no pixels (DESIGN 12.4).

local ecs = require("ecs")
local draw = require("draw")
local gpu = require("gpu")
local project = require("project")
local services = require("services")
local format = require("format")
local console = require("console")
local runners = require("runners")
local ui = require("ui")
local fields = require("fields")
local tile = require("tile")
local shared = require("shared")

-- The graph panel's queries, which graph.lua gives as it loads, as it requires this file: the graph of a kind shown last, and the
-- focused graph panel (DESIGN 13.9). Until then, there is none.
local graphs = {
  lastGraph = function(_) return nil end,
  focused = function() return nil end,
}

local STATE_VERSION = 1

ecs.event.declare("overlays", "The node view that had the focus last, or what it shows, changed: the Overlays bar shows it")
local IMAGES = { png = true, jpg = true, jpeg = true, bmp = true, tga = true }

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
---@field pickerKind "script"|"tile"? what its dropdown lists: the node files that use the ira-script, or those that hold a grid (DESIGN 13.10)
---@field follow boolean? while it has the dropdown: whether it follows the Node workspace, the node file of the node view without one that had the focus last
---@field pickerHover true? whether the pointer is over the dropdown
---@field pickerPress true? whether the first button was pressed on the dropdown
---@field overlays table<string, false> what the view leaves out, of OVERLAYS by id; what it does not name shows (DESIGN 13.3)
local View = {}
View.__index = View

local views = {} ---@type table<ecs.Panel, onlr.editor.View>
-- the component value that the inspector drags, which the chosen node's handles show until the release (DESIGN 13.4)
local inspected ---@type { file: string, type: string, name: string, value: any }?
local focused ---@type onlr.editor.View? the node view that had the focus last
-- the node view without a dropdown that had the focus last, the Node workspace's, whose node file a view that follows it shows (DESIGN 13.9)
local main ---@type onlr.editor.View?

-- The height of the bar at the top of a node view with a dropdown, which holds it (DESIGN 13.9), in layout units.
local HEADER = 32

local NO_MARKS = {}

---What a node view shows over the nodes, or of them (similar to Blender's overlays), each of which the Overlays bar turns for the node view that
---had the focus last (DESIGN 13.3): the grid, the window's frame, the tool's handles with the chosen nodes' outlines, the components'
---marks (drawMarks), the shaders (drawTreeEditor) and what moves while chosen (updateEditor). Each view keeps its own, all on at first.
local OVERLAYS = {
  { id = "grid", icon = "grid", label = "Grid" },
  { id = "frame", icon = "window", label = "Window frame" },
  { id = "gizmos", icon = "axes", label = "Handles and outlines of selected nodes" },
  { id = "marks", icon = "target", label = "Marks (such as camera bounds or light range)" },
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

-- Whether a drag snaps: the project's Snap, which Ctrl held in the drag flips (similar to Unity) (DESIGN 13.3).
local function snapping(flip)
  local on = project.setting("snap") == true
  if flip then
    return not on
  end
  return on
end

-- The grid's cell along an axis, "x" or "y": its size times that axis's multiplier (DESIGN 13.3).
local function cell(axis)
  local size = (project.setting("grid") or 32) * (project.setting(axis == "y" and "gridY" or "gridX") or 1)
  return size > 0 and size or 32
end

-- The eye and the lock (DESIGN 13.3): the nodes of a node file that the user hid in the node view, or locked against being chosen
-- there, kept in the project's settings by the file and the node's path. A mark holds for the nodes under the node too.
---@param kind "hidden"|"locked"
---@return table<string, boolean>
local function marks(kind, file)
  local all = project.setting(kind)
  return type(all) == "table" and type(all[file]) == "table" and all[file] or NO_MARKS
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
  if not self.file or self.width < 1 then
    return
  end
  runners.setView(self.id, {
    path = self.file, x = self.x, y = self.y, zoom = self.zoom * self.scale,
    width = math.floor(self.width * self.scale), height = math.floor(self.height * self.scale), chosen = self.chosen,
    hidden = hiddenList(self.file), overlays = self:drawnOverlays(), fresh = fresh,
  })
end

function View:title()
  local file = self.file and project.file(self.file)
  local name = self.file and self.file:match("[^/]*$") or "Node view"
  self.panel.title = self.live and "Running game" or self.follow and ("Follow Node workspace: " .. name) or name
  -- a view that follows the Node workspace shows its changes, which the Node workspace's view marks
  self.panel.unsaved = file ~= nil and file.dirty and not self.follow
end

-- Frees the view's last frame, which the graphics card holds.
function View:dropImage()
  if self.image then
    self.image:free()
    self.image = nil
  end
end

local refollow

function View:show(file)
  self.file = file
  self.chosen = {}
  self:dropImage()
  self.nodes, self.byPath, self.error = {}, {}, nil
  self:title()
  self:sync(true)
  self.panel:redraw()
  if not self.picker then
    refollow()
  end
end

-- Whether the node views show the running game: while it plays, with the node hierarchy and the inspector (DESIGN 12.6).
local function live()
  return runners.running.playing == true and shared.running == true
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
  self:dropImage()
  self.frame, self.nodes, self.byPath, self.error = nil, {}, {}, nil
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

-- The Node workspace's node file: of the node view without a dropdown that had the focus last, else of any such view (DESIGN 13.9).
local function mainFile()
  local view = main and views[main.panel] and main or nil
  if not view then
    for _, other in pairs(views) do
      if not other.picker and other.file and (not view or other.id < view.id) then
        view = other
      end
    end
  end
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
  if file ~= self.file then
    self:show(file)
    -- the new file's nodes come from the preview a moment later, and the view frames them all then, as F does (13.3), so a file
    -- that is not where the view looked shows at once
    self.frameNext = true
  else
    self:title()
  end
  if file and not self.live then
    project.choose(file, self.chosen, true)
  end
  self.panel:redraw()
end

-- The dropdown of a view's title: Follow Node workspace, then the node files that use the ira-script of the graph panel that had the focus
-- last, or, in the Tile workspace, those that hold a grid, the shown one checked (DESIGN 13.9, 13.10). graph.lua requires this file, so it is required when the dropdown opens.
function View:openPicker()
  local entries = {
    { label = "Follow Node workspace", checked = self.follow == true, tooltip = "Show the node file that the Node workspace shows",
      onClick = function()
        self:choosePicked(true, nil)
      end },
    { line = true },
  }
  if self.pickerKind == "tile" then
    entries[#entries + 1] = { label = "Node files with a grid", heading = true }
    local holders = project.nodeFilesWith("onlr.grid")
    for _, path in ipairs(holders) do
      entries[#entries + 1] = { label = path, checked = not self.follow and self.file == path, onClick = function()
        self:choosePicked(false, path)
      end }
    end
    if not holders[1] then
      entries[#entries + 1] = { label = "No node file has a grid", enabled = false,
        tooltip = "Add an onlr.grid component to a node to paint tiles" }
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
---gets the focus.
---@param file string
---@param paths string[]?
local function openFile(file, paths)
  local view = viewOf(file, true)
  if not view then
    -- A node view that shows no file takes it; a view with a dropdown shows what it chooses (DESIGN 13.9).
    for _, other in pairs(views) do
      if not other.file and not other.picker and not view then
        other:show(file)
        view = other
      end
    end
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
  local target = main and views[main.panel] and main.panel or nil
  for panel, other in pairs(views) do
    if not target and not other.picker then
      target = panel
    end
  end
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

-- Places

function View:toScreen(wx, wy)
  return (wx - self.x) * self.zoom, (wy - self.y) * self.zoom
end

function View:toWorld(sx, sy)
  return sx / self.zoom + self.x, sy / self.zoom + self.y
end

-- How long the Shape tool waits for a double click's second press before an empty click clears the choice: SDL's double click
-- time, half a second (OpenECS DESIGN 8).
local DOUBLE_CLICK = 0.5

-- The move tool's arrows: their length on the screen, and their colours (similar to Unity).
local HANDLE = 60
-- the axes are red and green in every theme (similar to Unity), so x and y read the same everywhere
local AXIS_X, AXIS_Y = "#e06c75", "#98c379"
-- The square between the arrows: where it starts from the node's place, and its size.
local SQUARE, SQUARE_SIZE = 10, 18

local function nodeToWorld(node, x, y)
  local p = node.place
  return p[1] * x + p[3] * y + p[5], p[2] * x + p[4] * y + p[6]
end

local function worldToNode(place, x, y)
  local a, b, c, d = place[1], place[2], place[3], place[4]
  local det = a * d - b * c
  if det == 0 then
    return 0, 0
  end
  x, y = x - place[5], y - place[6]
  return (d * x - c * y) / det, (a * y - b * x) / det
end

local IDENTITY = { 1, 0, 0, 1, 0, 0 }

-- The middle of a node's bounds in the world, or its place for a node without bounds.
local function boundsMiddle(node)
  local r = node.rect
  if r then
    return nodeToWorld(node, r[1] + r[3] / 2, r[2] + r[4] / 2)
  end
  return node.place[5], node.place[6]
end

-- The middle of the rectangle in the world that holds every chosen node: their bounds' corners, or their places.
function View:selectionMiddle()
  local x1, y1, x2, y2
  local function add(x, y)
    x1, y1 = math.min(x1 or x, x), math.min(y1 or y, y)
    x2, y2 = math.max(x2 or x, x), math.max(y2 or y, y)
  end
  for _, path in ipairs(self.chosen) do
    local node = self.byPath[path]
    if node and node.rect then
      local r = node.rect
      add(nodeToWorld(node, r[1], r[2]))
      add(nodeToWorld(node, r[1] + r[3], r[2]))
      add(nodeToWorld(node, r[1], r[2] + r[4]))
      add(nodeToWorld(node, r[1] + r[3], r[2] + r[4]))
    elseif node then
      add(node.place[5], node.place[6])
    end
  end
  if x1 then
    return (x1 + x2) / 2, (y1 + y2) / 2
  end
end

-- What the chosen nodes are, and their places, turns and scales in the node file, to tell whether anything changed them since a
-- turn. It reads the file, which a change writes at once, not the places that the preview sends back a frame later.
function View:placesKey()
  local index = self.live and self.byPath or project.file(self.file) and project.tree(self.file).index or {}
  local parts = {}
  for _, path in ipairs(self.chosen) do
    local n = index[path] or {}
    parts[#parts + 1] = ("%s %s %s %s %s %s"):format(path, n.posX, n.posY, n.rot, n.sclX, n.sclY)
  end
  return table.concat(parts, "\n")
end

-- The pivot that the chosen nodes turn and scale around, a setting of the project (DESIGN 13.3): each node's own place,
-- the middle of each node's bounds, or the middle of the whole choice.
local function pivotMode()
  local pivot = project.setting("pivot")
  return (pivot == "own" or pivot == "selection") and pivot or "bounds"
end

-- The one gizmo of the chosen nodes: its place in the world, and the node that leads, the one chosen last. It is at the lead's
-- place, the middle of the lead's bounds, or the middle of the choice, by the pivot.
function View:gizmo()
  local lead
  for i = #self.chosen, 1, -1 do
    lead = lead or self.byPath[self.chosen[i]]
  end
  if not lead then
    return nil
  end
  local mode = pivotMode()
  if mode == "own" then
    return lead.place[5], lead.place[6], lead
  elseif mode == "bounds" then
    local x, y = boundsMiddle(lead)
    return x, y, lead
  end
  -- A turn or a scale goes around the point it started from, and the gizmo stays there, though the box around the turned bounds
  -- changes; after it, the point is kept while the chosen nodes are where it left them, so a second turn goes around the same one.
  local d = self.drag
  if d and d.kind == "tool" and d.tool ~= "move" then
    return d.centerX, d.centerY, lead
  end
  local kept = self.keptPivot
  if kept and kept.key == self:placesKey() then
    return kept.x, kept.y, lead
  end
  self.keptPivot = nil
  local x, y = self:selectionMiddle()
  return x, y, lead
end

-- The directions of a node's own x and y in the world, of length 1, which the scale tool's grips follow (DESIGN 13.3); the world's
-- for an axis that a scale of 0 flattens.
local function ownAxes(node)
  local p = node.place
  local xl, yl = math.sqrt(p[1] ^ 2 + p[2] ^ 2), math.sqrt(p[3] ^ 2 + p[4] ^ 2)
  local ux, uy = 1, 0
  local vx, vy = 0, 1
  if xl > 1e-9 then
    ux, uy = p[1] / xl, p[2] / xl
  end
  if yl > 1e-9 then
    vx, vy = p[3] / yl, p[4] / yl
  end
  return ux, uy, vx, vy
end

-- The scale tool's grip on an axis: whether a point of the panel is on the line from the gizmo along the direction, or on its box.
local function onGrip(x, y, dx, dy, sx, sy)
  local along = (sx - x) * dx + (sy - y) * dy
  local across = math.abs((sx - x) * -dy + (sy - y) * dx)
  return along >= 14 and along <= HANDLE + 6 and across <= 6
end

-- The nodes under a point of the view, the one that draws last first.
function View:hits(sx, sy)
  local wx, wy = self:toWorld(sx, sy)
  local found = {}
  for i = #self.nodes, 1, -1 do
    local node = self.nodes[i]
    local hit
    if self:isMarked("hidden", node.path) or self:isMarked("locked", node.path) then
      hit = false
    elseif node.rect then
      local x, y = worldToNode(node.place, wx, wy)
      hit = x >= node.rect[1] and y >= node.rect[2] and x <= node.rect[1] + node.rect[3] and y <= node.rect[2] + node.rect[4]
    else
      -- A node without bounds shows as a marker at its place.
      local mx, my = self:toScreen(node.place[5], node.place[6])
      hit = math.abs(sx - mx) <= 7 and math.abs(sy - my) <= 7
    end
    if hit then
      found[#found + 1] = node.path
    end
  end
  return found
end

-- The gizmo's handle under a point of the panel (DESIGN 13.3): the leading node's path and the axis, "x" or "y" for an arrow of the
-- move tool and the scale tool's grips, and "both" for the square between the arrows, the turn tool's ring or the scale tool's square; or nil.
function View:handleAt(sx, sy)
  local gx, gy, lead = self:gizmo()
  if not gx or not lead then
    return nil
  end
  local x, y = self:toScreen(gx, gy)
  local tool = project.tool()
  if tool == "move" then
    if sx >= x + SQUARE and sx <= x + SQUARE + SQUARE_SIZE and sy >= y + SQUARE and sy <= y + SQUARE + SQUARE_SIZE then
      return lead.path, "both"
    elseif math.abs(sy - y) <= 6 and sx >= x + 8 and sx <= x + HANDLE + 4 then
      return lead.path, "x"
    elseif math.abs(sx - x) <= 6 and sy >= y + 8 and sy <= y + HANDLE + 4 then
      return lead.path, "y"
    end
  elseif tool == "scale" then
    local ux, uy, vx, vy = ownAxes(lead)
    if math.abs(sx - x) <= 12 and math.abs(sy - y) <= 12 then
      return lead.path, "both"
    elseif onGrip(x, y, ux, uy, sx, sy) then
      return lead.path, "x"
    elseif onGrip(x, y, vx, vy, sx, sy) then
      return lead.path, "y"
    end
  elseif tool == "turn" and math.abs(sx - x) <= 16 and math.abs(sy - y) <= 16 then
    return lead.path, "both"
  end
end

-- The Shape tool (DESIGN 13.3): handles of the one chosen node, in its own space. Each property that its type marks with the option
-- handles, a vector or a list of vectors, has one at each point; onlr.shape's rectangle has one at each corner and at each edge's
-- middle, and its circle one on its edge, to the right of its middle.

local POINT = 5 -- half a handle's size, in the panel

-- Whether a property shows by its option when, with the component's values (DESIGN 6.2), so a polygon's points have no handles
-- while the shape is a rectangle.
local function shownWith(decl, values)
  for other, wanted in pairs(decl.options and decl.options.when or {}) do
    local found = false
    for _, each in ipairs(type(wanted) == "table" and wanted or { wanted }) do
      found = found or each == values[other]
    end
    if not found then
      return false
    end
  end
  return true
end

---A handle of the Shape tool: a point of a property, an edge or a corner of a rectangle, or a circle's radius.
---@class onlr.editor.Handle
---@field type string the component's type
---@field name string? the property of a point
---@field index integer? the point's place in a list
---@field edges {x: "l"|"r"|nil, y: "t"|"b"|nil}? a rectangle's edges that it moves
---@field radius boolean? a circle's
---@field x number in the node's space
---@field y number
---@field values table the component's values, its defaults for those that it lacks
---@field scales boolean? the Shape tool's on a node's bounds, which scales the node
---@field rect number[]? the bounds that such a handle is on, in the node's space

-- The handles of the one chosen node, and its lists of points, to which a double click adds one. Nothing while more are chosen.
---@return onlr.editor.Handle[] handles, table[] lists, table? placed, string? path
function View:shapeHandles()
  local path = #self.chosen == 1 and self.chosen[1] or nil
  local placed = path and self.byPath[path]
  local node = placed and self.file and project.tree(self.file).index[path]
  if not node then
    return {}, {}
  end
  local handles, lists = {}, {}
  local typeNames = {}
  for typeName in pairs(node.components) do
    typeNames[#typeNames + 1] = typeName
  end
  table.sort(typeNames)
  for _, typeName in ipairs(typeNames) do
    local info = project.typeInfo(typeName)
    local own = node.components[typeName].values or {}
    local values = {}
    for _, decl in ipairs(info and info.properties or {}) do
      local value = own[decl.name]
      if value == nil then
        value = decl.default
      end
      values[decl.name] = value
    end
    -- while a handle is dragged, its component's handles show the dragged values, which the history gets at the release
    local d = self.drag
    if d and d.kind == "handle" and d.handle.type == typeName then
      for name, value in pairs(d.changed) do
        values[name] = value
      end
    end
    -- and while the inspector drags one of its values (DESIGN 13.4)
    if inspected and inspected.file == self.file and inspected.type == typeName then
      values[inspected.name] = inspected.value
    end
    for _, decl in ipairs(info and info.properties or {}) do
      local value = values[decl.name]
      if decl.options and decl.options.handles and type(value) == "table" and shownWith(decl, values) then
        if decl.kind == "vector" then
          handles[#handles + 1] = { type = typeName, name = decl.name, x = value.x or 0, y = value.y or 0, values = values }
        elseif decl.kind == "list" then
          for i, point in ipairs(value) do
            handles[#handles + 1] = { type = typeName, name = decl.name, index = i, x = point.x or 0, y = point.y or 0, values = values }
          end
          lists[#lists + 1] = { type = typeName, name = decl.name, points = value, values = values }
        end
      end
    end
    local origin = type(values.origin) == "table" and values.origin or { x = 0, y = 0 }
    if typeName == "onlr.shape" and values.kind == "rectangle" then
      local l, t = -origin.x, -origin.y
      local at = { l = l, r = l + (values.width or 0), t = t, b = t + (values.height or 0) }
      for _, e in ipairs({ { "l", "t" }, { "r", "t" }, { "r", "b" }, { "l", "b" }, { "l" }, { "r" }, { nil, "t" }, { nil, "b" } }) do
        handles[#handles + 1] = {
          type = typeName, edges = { x = e[1], y = e[2] }, values = values,
          x = e[1] and at[e[1]] or (at.l + at.r) / 2, y = e[2] and at[e[2]] or (at.t + at.b) / 2,
        }
      end
    elseif typeName == "onlr.shape" and values.kind == "circle" then
      handles[#handles + 1] = { type = typeName, radius = true, x = -origin.x + (values.radius or 0), y = -origin.y, values = values }
    end
  end
  return handles, lists, placed, path
end

-- The Shape tool (DESIGN 13.3): the handles of the one chosen node, the last drawn first. A node with onlr.shape uses only the
-- shape's own handles (even while a polygon has no points yet, so stale bounds never catch a double click); a node without one has
-- handles at its bounds' corners and edges' middles too, which scale it, under its points.
---@return onlr.editor.Handle[] handles, table[] lists, table? placed, string? path
function View:toolHandles()
  local all, lists, placed, path = self:shapeHandles()
  if not placed then
    return {}, {}
  end
  local node = self.file and path and project.tree(self.file).index[path]
  if node and node.components["onlr.shape"] ~= nil then
    return all, lists, placed, path
  end
  for _, h in ipairs(all) do
    if h.type == "onlr.shape" then
      return all, lists, placed, path
    end
  end
  local handles = {}
  if placed.rect then
    local r = placed.rect
    local at = { l = r[1], r = r[1] + r[3], t = r[2], b = r[2] + r[4] }
    for _, e in ipairs({ { "l", "t" }, { "r", "t" }, { "r", "b" }, { "l", "b" }, { "l" }, { "r" }, { nil, "t" }, { nil, "b" } }) do
      handles[#handles + 1] = {
        type = "", scales = true, edges = { x = e[1], y = e[2] }, values = {}, rect = r,
        x = e[1] and at[e[1]] or (at.l + at.r) / 2, y = e[2] and at[e[2]] or (at.t + at.b) / 2,
      }
    end
  end
  for _, h in ipairs(all) do
    handles[#handles + 1] = h
  end
  return handles, lists, placed, path
end

-- The Shape tool's handle under a point of the panel: the nearest, since a small node's handles are near each other, and of two as
-- near, the one drawn last.
---@return onlr.editor.Handle?
function View:toolHandleAt(sx, sy)
  if project.tool() ~= "shape" then
    return nil
  end
  local handles, _, placed = self:toolHandles()
  local best, distance
  for _, h in ipairs(handles) do
    local x, y = self:toScreen(nodeToWorld(placed, h.x, h.y))
    local far = math.max(math.abs(sx - x), math.abs(sy - y))
    if far <= POINT + 3 and (not distance or far <= distance) then
      best, distance = h, far
    end
  end
  return best
end

-- Whether two handles are one: the same point, edges or radius of the same component.
local function sameHandle(a, b)
  if not a or not b or a.type ~= b.type or a.name ~= b.name or a.index ~= b.index or a.radius ~= b.radius then
    return false
  end
  return (a.edges and a.edges.x) == (b.edges and b.edges.x) and (a.edges and a.edges.y) == (b.edges and b.edges.y)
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

-- Drawing

-- A rectangle's edges, inside it, as draw.outline draws them; gpu fills only.
-- The game's frame in the node view (DESIGN 13.3): the manifest's window, or, with an onlr.screen on the top node, the game's screen at the
-- size that it gives the game for that window. The size is onlr.screen's Screen.sizeFor, which runs in the game, found again here from
-- the top node's values and the type's defaults, as the editor runs no game code (DESIGN 11.10).
local function screenSize(mode, width, height, divide, windowWidth, windowHeight)
  local w, h = width, height
  if mode == "window" then
    w, h = windowWidth / math.max(1, divide), windowHeight / math.max(1, divide)
  elseif mode == "keepWidth" or (mode == "expand" and windowWidth * height < windowHeight * width) then
    h = width * windowHeight / windowWidth
  elseif mode == "keepHeight" or mode == "expand" then
    w = height * windowWidth / windowHeight
  end
  return math.max(1, math.floor(w + 0.5)), math.max(1, math.floor(h + 0.5))
end

---@return string name, number width, number height
local function gameFrame()
  local manifest = project.manifest()
  local window = manifest and type(manifest.window) == "table" and manifest.window or {}
  local ww, wh = tonumber(window.width) or 800, tonumber(window.height) or 600
  local top = manifest and type(manifest.topNode) == "string" and project.file(manifest.topNode) and project.tree(manifest.topNode).first
  local screen = top and top.components["onlr.screen"]
  if not screen then
    return "Window", ww, wh
  end
  local defaults = {}
  local info = project.typeInfo("onlr.screen")
  for _, decl in ipairs(info and info.properties or {}) do
    defaults[decl.name] = decl.default
  end
  local function value(name, fallback)
    local v = screen.values[name]
    if v == nil then
      v = defaults[name]
    end
    return v == nil and fallback or v
  end
  local w, h = screenSize(value("mode", "fixed"), tonumber(value("width", 320)) or 320, tonumber(value("height", 180)) or 180,
    tonumber(value("divide", 1)) or 1, ww, wh)
  return "Screen", w, h
end

local function frameRect(surface, x, y, w, h, thickness, color)
  gpu.fill(surface, x, y, w, thickness, color)
  gpu.fill(surface, x, y + h - thickness, w, thickness, color)
  gpu.fill(surface, x, y + thickness, thickness, h - thickness * 2, color)
  gpu.fill(surface, x + w - thickness, y + thickness, thickness, h - thickness * 2, color)
end

-- A circle's edge, of 32 lines.
local function circle(surface, x, y, radius, thickness, color)
  local step = math.pi * 2 / 32
  for i = 0, 31 do
    local a, b = i * step, (i + 1) * step
    gpu.line(surface, x + math.cos(a) * radius, y + math.sin(a) * radius, x + math.cos(b) * radius, y + math.sin(b) * radius, thickness, color)
  end
end

local function outline(surface, view, node, color, thickness)
  local r = node.rect
  local left, top, right, bottom = r[1], r[2], r[1] + r[3], r[2] + r[4]
  local ax, ay = view:toScreen(nodeToWorld(node, left, top))
  local bx, by = view:toScreen(nodeToWorld(node, right, top))
  local cx, cy = view:toScreen(nodeToWorld(node, right, bottom))
  local dx, dy = view:toScreen(nodeToWorld(node, left, bottom))
  gpu.line(surface, ax, ay, bx, by, thickness, color)
  gpu.line(surface, bx, by, cx, cy, thickness, color)
  gpu.line(surface, cx, cy, dx, dy, thickness, color)
  gpu.line(surface, dx, dy, ax, ay, thickness, color)
end

-- A message's lines at a width, in layout units: each of its own lines, split between words where the next word does not fit, so a
-- long message is read whole in a narrow view (DESIGN 13.3). A word wider than the view keeps a line of its own.
---@param font draw.font
---@param text string
---@param size number
---@param width number
---@param scale number the surface's
---@return string[]
local function wrapped(font, text, size, width, scale)
  local lines = {}
  for own in (text .. "\n"):gmatch("(.-)\n") do
    local line = ""
    for gap, word in own:gmatch("(%s*)(%S+)") do
      if line ~= "" and font:measure(line .. gap .. word, size, scale) > width then
        lines[#lines + 1], line = line, word
      else
        line = line .. gap .. word
      end
    end
    lines[#lines + 1] = line
  end
  return lines
end

function View:draw(surface)
  local w, h = surface.width / surface.scale, surface.height / surface.scale
  if w ~= self.width or h ~= self.height or surface.scale ~= self.scale then
    self.width, self.height, self.scale = w, h, surface.scale
    self:sync()
  end
  gpu.clear(surface, "background")

  -- The panel draws a whole picture only: the grid, the outlines and the handles from the place and zoom of the frame
  -- that it has, not from where the view wants to be, so nothing shows that the frame does not hold yet (DESIGN 12.4).
  local wantX, wantY, wantZoom = self.x, self.y, self.zoom
  if (self.file or self.live) and self.image and self.frame and not self.error and (self.live or not runners.down) then
    self.x, self.y, self.zoom = self.frame.x, self.frame.y, self.frame.zoom
  end

  -- The grid, at the cell where nodes snap, on each axis whose lines are far enough apart to be told from each other (DESIGN 13.3).
  local stepX, stepY = cell("x") * self.zoom, cell("y") * self.zoom
  if not self:shows("grid") then
    stepX, stepY = 0, 0
  end
  if stepX >= 8 then
    for x = (-self.x * self.zoom) % stepX, w, stepX do
      gpu.fill(surface, x, 0, 1, h, "tab")
    end
  end
  if stepY >= 8 then
    for y = (-self.y * self.zoom) % stepY, h, stepY do
      gpu.fill(surface, 0, y, w, 1, "tab")
    end
  end

  -- The last frame, placed by where it was drawn from, so it follows the view until the next one comes.
  local f = self.frame
  if self.image and f then
    local ratio = self.zoom / f.zoom
    local x, y = self:toScreen(f.x, f.y)
    gpu.image(surface, self.image, x, y, f.width * ratio, f.height * ratio)
  end

  -- The window's frame: where the nodes that no camera holds show, such as a score, named above its top left; with an onlr.screen on the
  -- top node, the game's screen in its place, at the size that it gives the game for the manifest's window (DESIGN 13.3, 11.10).
  local x0, y0 = self:toScreen(0, 0)
  if self:shows("frame") then
    local name, fw, fh = gameFrame()
    frameRect(surface, x0, y0, fw * self.zoom, fh * self.zoom, 1, "textDim")
    gpu.text(surface, draw.font("ui"), ("%s %d × %d"):format(name, fw, fh), x0, y0 - 16, select(2, fields.textSizes()), "textDim")
  end

  -- the handles and the outlines go with the gizmos, though a drag on them still works; a node that failed keeps its red outline
  local gizmos = self:shows("gizmos")
  self:isChosen("")
  local chosenSet = self.chosenSet
  for _, node in ipairs(self.nodes) do
    local chosen = chosenSet[node.path] == true
    local color = node.errors and "error" or chosen and "accent" or nil
    if node.rect and not color then
      -- a node with bounds that is neither chosen nor failed has no outline, so a view of thousands of nodes asks little of each
    elseif not gizmos and not node.errors then
      -- the gizmos are off
    elseif self:isMarked("hidden", node.path) then
      -- a hidden node draws nothing, not even its outline or its marker
    elseif node.rect then
      if color then
        outline(surface, self, node, color, chosen and 2 or 1)
      end
    else
      local x, y = self:toScreen(node.place[5], node.place[6])
      frameRect(surface, x - 4, y - 4, 8, 8, 1, color or "textDim")
    end
  end

  -- The one gizmo of the chosen nodes, at the pivot's place (DESIGN 13.3).
  local tool = project.tool()
  local gx, gy, lead = self:gizmo()
  if gx and lead and gizmos then
    local x, y = self:toScreen(gx, gy)
    if tool == "move" then
      -- the arrows along the world's x and y, which a drag moves along their axis alone (similar to Unity); y grows down, as in LÖVE
      local axis = self.drag and self.drag.kind == "tool" and (self.drag.shiftAxis or self.drag.axis)
      local xColor, yColor = axis == "x" and "accent" or AXIS_X, axis == "y" and "accent" or AXIS_Y
      -- the axis that a move keeps to, by its arrow or by Shift, a line across the view through the gizmo (similar to Blender)
      if axis == "x" then
        gpu.fill(surface, 0, y, w, 1, AXIS_X)
      elseif axis == "y" then
        gpu.fill(surface, x, 0, 1, h, AXIS_Y)
      end
      gpu.line(surface, x, y, x + HANDLE, y, 2, xColor)
      gpu.line(surface, x + HANDLE, y, x + HANDLE - 8, y - 5, 2, xColor)
      gpu.line(surface, x + HANDLE, y, x + HANDLE - 8, y + 5, 2, xColor)
      gpu.line(surface, x, y, x, y + HANDLE, 2, yColor)
      gpu.line(surface, x, y + HANDLE, x - 5, y + HANDLE - 8, 2, yColor)
      gpu.line(surface, x, y + HANDLE, x + 5, y + HANDLE - 8, 2, yColor)
      -- the square between them moves on both axes, above whatever node is under it
      if axis == "both" then
        gpu.fill(surface, x + SQUARE, y + SQUARE, SQUARE_SIZE, SQUARE_SIZE, "accent")
      end
      frameRect(surface, x + SQUARE, y + SQUARE, SQUARE_SIZE, SQUARE_SIZE, 2, "accent")
    elseif tool == "turn" then
      circle(surface, x, y, 14, 2, "accent")
      local ox, oy = self:toScreen(lead.place[5], lead.place[6])
      local ax, ay = self:toScreen(nodeToWorld(lead, 1, 0))
      local length = math.max(1e-6, math.sqrt((ax - ox) ^ 2 + (ay - oy) ^ 2))
      gpu.line(surface, x, y, x + (ax - ox) / length * 14, y + (ay - oy) / length * 14, 2, "accent")
    elseif tool == "scale" then
      -- a grip along each of the leading node's own axes scales that axis alone (similar to Unity); the square scales both
      local axis = self.drag and self.drag.kind == "tool" and self.drag.axis
      local ux, uy, vx, vy = ownAxes(lead)
      for _, grip in ipairs({ { "x", ux, uy, AXIS_X }, { "y", vx, vy, AXIS_Y } }) do
        local color = axis == grip[1] and "accent" or grip[4]
        local ex, ey = x + grip[2] * HANDLE, y + grip[3] * HANDLE
        gpu.line(surface, x + grip[2] * 14, y + grip[3] * 14, ex, ey, 2, color)
        gpu.fill(surface, ex - 5, ey - 5, 10, 10, color)
      end
      if axis == "both" then
        gpu.fill(surface, x - 12, y - 12, 24, 24, "accent")
      end
      frameRect(surface, x - 12, y - 12, 24, 24, 2, "accent")
      gpu.fill(surface, x + 8, y + 8, 8, 8, "accent")
    end
  end

  -- The Shape tool's handles: squares, filled while dragged and for the point that Delete removes. A list's points are joined in their
  -- order, so a path shows; a polygon's outline is the shape's own.
  if tool == "shape" and gizmos then
    local handles, lists, placed = self:toolHandles()
    for _, list in ipairs(lists) do
      for i = 2, #list.points do
        local a, b = list.points[i - 1], list.points[i]
        local ax, ay = self:toScreen(nodeToWorld(placed, a.x or 0, a.y or 0))
        local bx, by = self:toScreen(nodeToWorld(placed, b.x or 0, b.y or 0))
        gpu.line(surface, ax, ay, bx, by, 1, "textDim")
      end
    end
    local dragged = self.drag and self.drag.kind == "handle" and self.drag.handle
    for _, h in ipairs(handles) do
      local x, y = self:toScreen(nodeToWorld(placed, h.x, h.y))
      if sameHandle(h, dragged) or h.index and sameHandle(h, self.point) then
        gpu.fill(surface, x - POINT, y - POINT, POINT * 2, POINT * 2, "accent")
      else
        gpu.fill(surface, x - POINT, y - POINT, POINT * 2, POINT * 2, "background")
      end
      frameRect(surface, x - POINT, y - POINT, POINT * 2, POINT * 2, 1, "accent")
    end
  end

  local d = self.drag
  if d and d.kind == "rectangle" then
    local x, y = math.min(d.startX, d.x), math.min(d.startY, d.y)
    frameRect(surface, x, y, math.abs(d.x - d.startX), math.abs(d.y - d.startY), 1, "accent")
  end
  self:drawTiles(surface)

  self.x, self.y, self.zoom = wantX, wantY, wantZoom

  if picking and self.file == picking.file then
    gpu.text(surface, draw.font("ui"), ("Click the node for %s, here or in the node hierarchy. Escape ends it."):format(picking.label), 12, h - 22, fields.textSizes(), "accent")
  end

  if self.live then
    gpu.text(surface, draw.font("ui"), "The running game. A change here is gone at Stop.", 12, h - 22, fields.textSizes(), "accent")
  end

  local message = self.error or (not self.live and runners.down) or nil
  if self.file and not self.live and runners.loveMissing() then
    -- with no LÖVE, the preview cannot draw the nodes (DESIGN 15.2)
    message = "The nodes show once LÖVE is downloaded: the Game bar's button downloads it."
  end
  if not self.file and not self.live then
    message = project.folder() == "" and "No project is open." or "No node file is open."
  end
  if self.picker then
    self:drawPicker(surface, w)
  end
  if message then
    local font = draw.font("ui")
    local y = self.picker and HEADER + 12 or 12
    local lines = wrapped(font, message, (fields.textSizes()), w - 24, surface.scale)
    -- a view of a file may show its screen's frame and marks here, which would run through the text
    if self.file then
      gpu.fill(surface, 0, y - 6, w, #lines * 18 + 10, "panel")
    end
    for _, line in ipairs(lines) do
      gpu.text(surface, font, line, 12, y, (fields.textSizes()), self.file and "error" or "textDim")
      y = y + 18
    end
  end
  if self.externalDrop then
    frameRect(surface, 1, 1, w - 2, h - 2, 3, "accent")
    local font = draw.font("ui")
    local bannerH = 28
    local bannerY = h - bannerH - 12
    local bannerW = math.max(120, w - 24)
    gpu.fill(surface, 12, bannerY, bannerW, bannerH, "panel")
    frameRect(surface, 12, bannerY, bannerW, bannerH, 1, "accent")
    gpu.text(surface, font, "Drop images to copy into images/ and add sprites", 22, bannerY + 7, (fields.textSizes()), "accent")
  end
end

-- The bar at the top of a view with a dropdown, which chooses what it shows (DESIGN 13.9): its title, Follow Node workspace and the file, or the
-- file of its own, and an arrow, as a dropdown looks.
function View:drawPicker(surface, w)
  gpu.fill(surface, 0, 0, w, HEADER, "tabRow")
  local box = math.min(w - 12, 360)
  gpu.fill(surface, 6, 4, box, HEADER - 8, self.pickerHover and "buttonHover" or "button")
  frameRect(surface, 6, 4, box, HEADER - 8, 1, "frame")
  local name = self.file or "No node file"
  local text = self.follow and ("Follow Node workspace · " .. name) or name
  local font = draw.font("ui")
  gpu.text(surface, font, text, 14, 9, (fields.textSizes()), "text")
  -- the arrow of a dropdown, a small triangle that points down
  local ax, ay = 6 + box - 18, HEADER / 2 - 2
  for i = 0, 4 do
    gpu.fill(surface, ax + i, ay + i, 9 - i * 2, 1, "textDim")
  end
end

-- The link's messages for the views

runners.viewListeners[#runners.viewListeners + 1] = function(kind, message, block, size)
  for _, view in pairs(views) do
    if kind == "down" then
      view.panel:redraw()
    elseif view.id == message.view and (message.live == true) == (view.live == true) then
      if kind == "frame" then
        -- gpu copies exactly 4 bytes for each pixel from where the block lies, so a block of another size is not read.
        if not block or type(message.width) ~= "number" or type(message.height) ~= "number" or size ~= message.width * message.height * 4 then
          return
        end
        if view.image then
          local iw, ih = view.image:size()
          if iw ~= message.width or ih ~= message.height then
            view:dropImage()
          end
        end
        local failure
        if view.image then
          local _, why = view.image:update(block)
          failure = why
        else
          view.image, failure = gpu.texture(message.width, message.height, block)
        end
        -- Without a graphics card that gpu can use, the view says so in place of the nodes.
        if failure and failure ~= "" then
          view.error = "The node view cannot show the frame: " .. failure
          view.panel:redraw()
          return
        end
        -- The frame says where it was drawn from, which is not where the view is now while the user moves it.
        view.frame = {
          x = message.x, y = message.y, zoom = message.zoom / view.scale,
          width = message.width / view.scale, height = message.height / view.scale,
        }
        view.error = nil
        view.panel:redraw()
      elseif kind == "bounds" and message.order then
        -- a view of the running game: the nodes whose bounds changed, and the order of all of them, as it changed (DESIGN 12.6)
        for _, node in ipairs(message.changed or {}) do
          view.byPath[node.path] = node
        end
        local nodes, byPath, indexOf, missing = {}, {}, {}, false
        for _, path in ipairs(message.order) do
          local node = view.byPath[path]
          if node then
            nodes[#nodes + 1] = node
            byPath[path], indexOf[path] = node, #nodes
          else
            missing = true
          end
        end
        view.nodes, view.byPath, view.indexOf = nodes, byPath, indexOf
        if missing then
          view:sync(true)
        end
        view.panel:redraw()
      elseif kind == "bounds" and message.changed then
        -- after an edit, the bounds of the edited nodes and of those under them, each in place of what the view had (DESIGN 12.3); in a
        -- view of the running game, those that moved (12.6)
        local missing = false
        for _, node in ipairs(message.changed) do
          local at = view.indexOf[node.path]
          if at then
            view.nodes[at], view.byPath[node.path] = node, node
          else
            missing = true
          end
        end
        if missing and view.live then
          view:sync(true)
        end
        view.panel:redraw()
      elseif kind == "bounds" then
        view.nodes = message.nodes or {}
        view.byPath, view.indexOf = {}, {}
        for i, node in ipairs(view.nodes) do
          view.byPath[node.path], view.indexOf[node.path] = node, i
        end
        if view.frameNext and #view.nodes > 0 then
          view.frameNext = nil
          view:fit()
        end
        view.panel:redraw()
      elseif kind == "error" then
        view.error = tostring(message.message)
        view:dropImage()
        view.nodes, view.byPath, view.indexOf = {}, {}, {}
        view.panel:redraw()
      end
    end
  end
end

-- Dragging the chosen nodes with the tool

-- Snaps a value along an axis, "x" when left out, to the grid's cell while the drag snaps.
local function snap(value, flip, axis)
  if snapping(flip) then
    local size = cell(axis)
    return math.floor(value / size + 0.5) * size
  end
  return value
end

-- A value on the nearest step, which is never 0, so a scale that snaps never flattens its node.
local function onStep(value, step)
  local snapped = math.floor(value / step + 0.5) * step
  if snapped == 0 then
    return value < 0 and -step or step
  end
  return snapped
end

function View:startToolDrag(sx, sy)
  -- in the running game, the places that the game sent with the bounds; in a node file, the file's own
  local index = self.live and self.byPath or project.tree(self.file).index
  local nodes = {}
  for _, path in ipairs(self.chosen) do
    local node, placed = index[path], self.byPath[path]
    -- A node whose parent is dragged too moves with it.
    local carried = false
    if self.live then
      local parent = placed and placed.parent and self.byPath[placed.parent]
      while parent do
        carried = carried or self:isChosen(parent.path)
        parent = parent.parent and self.byPath[parent.parent]
      end
    else
      local parent = node and node.parent
      while parent do
        carried = carried or self:isChosen(parent.path)
        parent = parent.parent
      end
    end
    if node and placed and not carried then
      local parentPlace = placed.parent and self.byPath[placed.parent] and self.byPath[placed.parent].place or IDENTITY
      nodes[#nodes + 1] = {
        path = path, posX = node.posX, posY = node.posY, rot = node.rot, sclX = node.sclX, sclY = node.sclY,
        parentPlace = parentPlace, originX = placed.place[5], originY = placed.place[6],
      }
    end
  end
  -- Each node turns and scales around its pivot, a setting of the project (DESIGN 13.3): its own place, the middle of its bounds, or
  -- the middle of the choice. The pointer's turn and distance are seen from the gizmo, so every node turns and scales by one amount.
  local mode = pivotMode()
  local centerX, centerY = self:gizmo()
  for _, n in ipairs(nodes) do
    if mode == "own" then
      n.pivotX, n.pivotY = n.originX, n.originY
    elseif mode == "bounds" then
      n.pivotX, n.pivotY = boundsMiddle(self.byPath[n.path])
    else
      n.pivotX, n.pivotY = centerX, centerY
    end
  end
  local wx, wy = self:toWorld(sx, sy)
  local lead = select(3, self:gizmo())
  local ux, uy, vx, vy = 1, 0, 0, 1
  if lead then
    ux, uy, vx, vy = ownAxes(lead)
  end
  -- the leading node, whose angle or scale lands on a step when the drag snaps; the others follow by the same amount
  local leading = nodes[1]
  for _, n in ipairs(nodes) do
    if lead and n.path == lead.path then
      leading = n
    end
  end
  self.drag = {
    kind = "tool", tool = project.tool() == "shape" and "move" or project.tool(), nodes = nodes, startX = wx, startY = wy, centerX = centerX, centerY = centerY, fields = {},
    axes = { x = { ux, uy }, y = { vx, vy } }, lead = leading,
  }
end

function View:toolDrag(sx, sy, ctrl, shift)
  local d = self.drag --[[@as table]]
  local wx, wy = self:toWorld(sx, sy)
  -- Shift keeps a move to the world's axis that the pointer went farther along (similar to Unity and Godot), with the middle square or a
  -- node too; the axis stays while Shift is held (similar to Blender), and a new press of Shift chooses again (DESIGN 13.3)
  local free = d.tool == "move" and (d.axis == nil or d.axis == "both")
  if not (shift and free) then
    d.shiftAxis = nil
  elseif not d.shiftAxis and (wx ~= d.startX or wy ~= d.startY) then
    d.shiftAxis = math.abs(wx - d.startX) >= math.abs(wy - d.startY) and "x" or "y"
  end
  local axis = d.shiftAxis or d.axis
  local cx, cy = d.centerX, d.centerY
  local angle = math.atan2(wy - cy, wx - cx) - math.atan2(d.startY - cy, d.startX - cx)
  local from = math.sqrt((d.startX - cx) ^ 2 + (d.startY - cy) ^ 2)
  local factor = from > 0 and math.sqrt((wx - cx) ^ 2 + (wy - cy) ^ 2) / from or 1
  -- a grip scales along the leading node's axis alone, by how far the pointer goes along it from the gizmo
  local u = (d.axis == "x" or d.axis == "y") and d.axes[d.axis]
  if u then
    local along = (d.startX - cx) * u[1] + (d.startY - cy) * u[2]
    factor = math.abs(along) > 1e-9 and ((wx - cx) * u[1] + (wy - cy) * u[2]) / along or 1
  end
  -- Snapping puts the leading node's angle, or its scale, on a step, and the others turn or scale by the same amount (DESIGN 13.3).
  local lead = d.lead
  if lead and snapping(ctrl) then
    if d.tool == "turn" then
      local step = math.rad(project.setting("turnStep") or 15)
      if step > 0 then
        angle = math.floor((lead.rot + angle) / step + 0.5) * step - lead.rot
      end
    elseif d.tool == "scale" then
      local step = project.setting("scaleStep") or 0.1
      local scale = d.axis == "y" and lead.sclY or lead.sclX
      if step > 0 and scale ~= 0 then
        factor = onStep(scale * factor, step) / scale
      end
    end
  end
  for _, n in ipairs(d.nodes) do
    local fields = {}
    local p = n.parentPlace
    local linear = { p[1], p[2], p[3], p[4], 0, 0 }
    -- Where the node's place goes in the world, from the pivot that it turns and scales around.
    local offX, offY = n.originX - n.pivotX, n.originY - n.pivotY
    local toX, toY
    if d.tool == "move" then
      toX, toY = axis ~= "y" and wx - d.startX or 0, axis ~= "x" and wy - d.startY or 0
    elseif d.tool == "turn" then
      local cos, sin = math.cos(angle), math.sin(angle)
      toX, toY = offX * cos - offY * sin - offX, offX * sin + offY * cos - offY
      fields.rot = n.rot + angle
    elseif u then
      -- each node scales its own x or y by the grip's amount
      local along = offX * u[1] + offY * u[2]
      toX, toY = (factor - 1) * along * u[1], (factor - 1) * along * u[2]
      fields.sclX = d.axis == "x" and n.sclX * factor or n.sclX
      fields.sclY = d.axis == "y" and n.sclY * factor or n.sclY
    else
      toX, toY = offX * factor - offX, offY * factor - offY
      fields.sclX, fields.sclY = n.sclX * factor, n.sclY * factor
    end
    -- The move in the world, as the node's parent sees it.
    local moveX, moveY = worldToNode(linear, toX, toY)
    if d.tool == "move" and axis then
      -- with a handle, or Shift, only what moves snaps, so a node moved along one axis keeps its place on the other
      fields.posX = moveX ~= 0 and snap(n.posX + moveX, ctrl, "x") or n.posX
      fields.posY = moveY ~= 0 and snap(n.posY + moveY, ctrl, "y") or n.posY
    elseif d.tool == "move" then
      fields.posX, fields.posY = snap(n.posX + moveX, ctrl, "x"), snap(n.posY + moveY, ctrl, "y")
    elseif offX ~= 0 or offY ~= 0 then
      fields.posX, fields.posY = n.posX + moveX, n.posY + moveY
    end
    d.fields[n.path] = fields
    if self.live then
      for field, value in pairs(fields) do
        runners.set({ node = tonumber(n.path), field = field, value = value })
      end
    else
      runners.change(self.file, n.path, fields)
    end
  end
end

-- The Shape tool's drag: the values that a handle moved to a point of its node's space gives its component. A point snaps to the grid
-- cell in the node's space, and a radius in steps of the cell's width; a rectangle's edge stops at the edge across from it.
---@param h onlr.editor.Handle
local function handleValues(h, nx, ny, ctrl)
  local v = h.values
  local origin = type(v.origin) == "table" and v.origin or { x = 0, y = 0 }
  if h.radius then
    return { radius = snap(math.sqrt((nx + origin.x) ^ 2 + (ny + origin.y) ^ 2), ctrl, "x") }
  end
  nx, ny = snap(nx, ctrl, "x"), snap(ny, ctrl, "y")
  if h.edges then
    local l, t = -origin.x, -origin.y
    local r, b = l + (v.width or 0), t + (v.height or 0)
    if h.edges.x == "l" then
      l = math.min(nx, r)
    elseif h.edges.x == "r" then
      r = math.max(nx, l)
    end
    if h.edges.y == "t" then
      t = math.min(ny, b)
    elseif h.edges.y == "b" then
      b = math.max(ny, t)
    end
    return { origin = { x = -l, y = -t }, width = r - l, height = b - t }
  elseif h.index then
    local list = {}
    for i, point in ipairs(v[h.name]) do
      list[i] = { x = point.x, y = point.y }
    end
    list[h.index] = { x = nx, y = ny }
    return { [h.name] = list }
  end
  return { [h.name] = { x = nx, y = ny } }
end

-- The Shape tool's drag on a node's bounds: the scale and place that put the dragged edges at a point of the node's space, as it
-- was at the press, while the edges across stay where they were. An edge stops just before the one across from it.
local function boundsFields(d, nx, ny, ctrl)
  local h, r = d.handle, d.handle.rect
  local kx, ky, ax, ay = 1, 1, 0, 0
  if h.edges.x and r[3] > 0 then
    if h.edges.x == "r" then
      kx, ax = math.max(snap(nx, ctrl) - r[1], r[3] / 100) / r[3], r[1]
    else
      kx, ax = math.max(r[1] + r[3] - snap(nx, ctrl), r[3] / 100) / r[3], r[1] + r[3]
    end
  end
  if h.edges.y and r[4] > 0 then
    if h.edges.y == "b" then
      ky, ay = math.max(snap(ny, ctrl, "y") - r[2], r[4] / 100) / r[4], r[2]
    else
      ky, ay = math.max(r[2] + r[4] - snap(ny, ctrl, "y"), r[4] / 100) / r[4], r[2] + r[4]
    end
  end
  -- the edge across, at ax and ay, stays: the place moves by what the new scale would move it, turned by the node's angle
  local lx, ly = d.sclX * ax * (1 - kx), d.sclY * ay * (1 - ky)
  local cos, sin = math.cos(d.rot), math.sin(d.rot)
  return {
    posX = d.posX + lx * cos - ly * sin, posY = d.posY + lx * sin + ly * cos, sclX = d.sclX * kx, sclY = d.sclY * ky,
  }
end

-- A double click with the Shape tool adds a point to a list: between the two neighbouring points whose line is under the pointer,
-- or after the last, which closes a polygon between its last corner and its first.
function View:addPoint(sx, sy, ctrl)
  local _, lists, placed, path = self:shapeHandles()
  if #lists == 0 or not placed then
    return false
  end
  local list, at = lists[1], #lists[1].points + 1
  for _, each in ipairs(lists) do
    for i = 2, #each.points do
      local ax, ay = self:toScreen(nodeToWorld(placed, each.points[i - 1].x or 0, each.points[i - 1].y or 0))
      local bx, by = self:toScreen(nodeToWorld(placed, each.points[i].x or 0, each.points[i].y or 0))
      local dx, dy = bx - ax, by - ay
      local length = dx * dx + dy * dy
      local f = length > 0 and math.max(0, math.min(1, ((sx - ax) * dx + (sy - ay) * dy) / length)) or 0
      if math.sqrt((ax + dx * f - sx) ^ 2 + (ay + dy * f - sy) ^ 2) <= 6 then
        list, at = each, i
      end
    end
  end
  local nx, ny = worldToNode(placed.place, self:toWorld(sx, sy))
  local points = {}
  for i, point in ipairs(list.points) do
    points[i] = { x = point.x, y = point.y }
  end
  table.insert(points, at, { x = snap(nx, ctrl, "x"), y = snap(ny, ctrl, "y") })
  project.setValues(self.file, { path }, list.type, { [list.name] = points }, "Add a point")
  self.point = { type = list.type, name = list.name, index = at }
  return true
end

-- Delete with the Shape tool removes the point that the user clicked last.
function View:removePoint()
  local p = self.point
  local _, lists, _, path = self:shapeHandles()
  for _, list in ipairs(lists) do
    if p and list.type == p.type and list.name == p.name and list.points[p.index] then
      local points = {}
      for i, point in ipairs(list.points) do
        if i ~= p.index then
          points[#points + 1] = { x = point.x, y = point.y }
        end
      end
      project.setValues(self.file, { path }, list.type, { [list.name] = points }, "Remove a point")
      self.point = nil
      return true
    end
  end
  return false
end

-- Drops: an image makes a node with a sprite of it, and a node file an instance (DESIGN 13.3).
-- The place where dropped files land, in the first node's space, snapped as a moved node is (DESIGN 13.3).
function View:dropPlace(event, tree)
  local first = self.byPath[tree.first.path]
  local wx, wy = self:toWorld(event.x / self.scale, event.y / self.scale)
  local x, y = worldToNode(first and first.place or IDENTITY, wx, wy)
  return snap(math.floor(x + 0.5), false, "x"), snap(math.floor(y + 0.5), false, "y")
end

-- Shows, while files are dragged over the view, what their drop makes: each image a sprite and each node file an instance, at the place
-- where they land, half seen, which the preview draws as a node file of their nodes (DESIGN 13.3). A file from outside the project, which a
-- drop asks to copy in first, shows nothing; nil, at the drag's leave, takes the ghost away.
function View:ghostAt(event)
  local external = event ~= nil and not self.live and self.file ~= nil and event.dataType == "file-list"
    and type(event.value) == "table" and #event.value == 0
  if (external or nil) ~= self.externalDrop then
    self.externalDrop = external or nil
    self.panel:redraw()
  end
  local tree = event and not self.live and self.file and type(event.value) == "table" and project.tree(self.file)
  local children = {}
  if tree and tree.first then
    local x, y = self:dropPlace(event, tree)
    local folder = project.folder()
    for i, path in ipairs(event.value) do
      local inside = path:sub(1, #folder) == folder and path:sub(#folder + 1) or (not path:match("^/") and not path:match("^%a:[/\\]") and path)
      local ending = inside and (inside:match("%.(%w+)$") or ""):lower()
      if inside and project.isNodeFile(inside) and inside ~= self.file then
        -- the instance's first node lands at the place, keeping its own turn and scale, as addInstance sets its place
        local base = project.file(inside)
        local data = base and base.data or {}
        children[#children + 1] = { id = "g" .. i, name = "Ghost", posX = x - (data.posX or 0), posY = y - (data.posY or 0),
          children = { { id = "i" .. i, instance = { base = inside } } } }
      elseif inside and IMAGES[ending] then
        children[#children + 1] = { id = "g" .. i, name = "Ghost", posX = x, posY = y, components = { onlr = { sprite = { image = inside } } } }
      end
    end
  end
  runners.setGhost(self.id, #children > 0 and format.write({ format = 1, id = "ghost", name = "Ghost", children = children }, "node") or false)
end

function View:drop(event)
  if self.externalDrop then
    self.externalDrop = nil
    self.panel:redraw()
  end
  if self.live then
    console.add("The node view shows the running game; drop files on it after Stop.", "warn", nil, "onlr")
    return
  end
  if not self.file or type(event.value) ~= "table" then
    return
  end
  local tree = project.tree(self.file)
  if not tree.first then
    return
  end
  local x, y = self:dropPlace(event, tree)
  -- a script or an ira-script becomes a component of the node under the pointer, as Add component makes it (DESIGN 13.4)
  local under = self:hits(event.x / self.scale, event.y / self.scale)[1]
  local made = {}
  for _, path in ipairs(event.value) do
    -- a file from outside the project is copied in first, after asking (DESIGN 13.4)
    local scripted = project.typeOfFile(path)
    local inside = not scripted and project.bringIn(path)
    if scripted then
      if under then
        project.addScripts(self.file, { under }, { path })
      else
        console.add(("Drop %s on a node to add it."):format(scripted), "warn", nil, "onlr")
      end
    elseif inside then
      local ending = (inside:match("%.(%w+)$") or ""):lower()
      local id, message
      if project.isNodeFile(inside) then
        id, message = project.addInstance(self.file, tree.first.path, inside, x, y)
      elseif IMAGES[ending] then
        local name = inside:match("([^/]*)%.%w+$")
        local res = services.addNode(self.file, tree.first.path, {
          name = name:sub(1, 1):upper() .. name:sub(2),
          posX = x ~= 0 and x or nil, posY = y ~= 0 and y or nil,
          components = { onlr = { sprite = { image = inside } } },
        })
        id, message = res.id, res.error
      end
      if message then
        console.add(message, "error", nil, "onlr")
      end
      made[#made + 1] = id
    end
  end
  if #made > 0 then
    self:choose(made)
  end
end

-- The menu of a right click (DESIGN 13.3): about the chosen nodes when the click was on one, which it chose when it was not chosen,
-- or else about the point. The core opens it at the pointer (OpenECS DESIGN 6.8).
local functions
local playedFile
-- Moves and zooms the view so that the chosen nodes fill it, or every node when none is chosen (similar to Unity's F).
-- A lone node without bounds is centred at the zoom the view has.
function View:fit()
  local minX, minY, maxX, maxY
  local function add(x, y)
    minX, maxX = math.min(minX or x, x), math.max(maxX or x, x)
    minY, maxY = math.min(minY or y, y), math.max(maxY or y, y)
  end
  local all = #self.chosen == 0
  for _, node in ipairs(self.nodes) do
    if all or self:isChosen(node.path) then
      local r = node.rect
      if r then
        add(nodeToWorld(node, r[1], r[2]))
        add(nodeToWorld(node, r[1] + r[3], r[2]))
        add(nodeToWorld(node, r[1], r[2] + r[4]))
        add(nodeToWorld(node, r[1] + r[3], r[2] + r[4]))
      else
        add(node.place[5], node.place[6])
      end
    end
  end
  if not minX or self.width < 1 then
    return
  end
  local w, h = maxX - minX, maxY - minY
  local zoom = self.zoom
  if w > 0 or h > 0 then
    -- A margin of a fifth of the view on each side.
    zoom = math.max(0.05, math.min(32, math.min(self.width / math.max(w, 1e-3), self.height / math.max(h, 1e-3)) * 0.6))
  end
  self:glideTo((minX + maxX) / 2, (minY + maxY) / 2, zoom)
end

-- The glide of a frame (DESIGN 13.3): GLIDE_STEPS steps of GLIDE_STEP seconds, a quarter of a second, easing out.
local GLIDE_STEP, GLIDE_STEPS = 1 / 60, 15

-- Moves the view's middle to a point of the world at a zoom over a quarter of a second, so the user sees where it went from; the zoom
-- changes by the same factor at each step, and the middle in a straight line. A press, a drag or the wheel stops it where it is.
function View:glideTo(cx, cy, zoom)
  self:stopGlide()
  local fromX, fromY = self.x + self.width / 2 / self.zoom, self.y + self.height / 2 / self.zoom
  local fromZoom, step = self.zoom, 0
  local function place(t)
    local e = 1 - (1 - t) ^ 3
    self.zoom = fromZoom * (zoom / fromZoom) ^ e
    self.x = fromX + (cx - fromX) * e - self.width / 2 / self.zoom
    self.y = fromY + (cy - fromY) * e - self.height / 2 / self.zoom
    self:sync()
    self.panel:redraw()
  end
  self.glide = ecs.timer.start(GLIDE_STEP, true, function()
    step = step + 1
    place(step / GLIDE_STEPS)
    if step >= GLIDE_STEPS then
      self:stopGlide()
    end
  end)
end

function View:stopGlide()
  if self.glide then
    self.glide:stop()
    self.glide = nil
  end
end

function View:menu(event, x, y)
  local found = self:hits(x, y)
  local wx, wy = self:toWorld(x, y)
  if #found == 0 then
    -- a file that does not load, such as one with git's conflict marks, has no top node to add to (DESIGN 4.2)
    local top = self.file and project.tree(self.file).first
    local first = top and self.byPath[top.path]
    local nx, ny = worldToNode(first and first.place or IDENTITY, wx, wy)
    nx, ny = snap(math.floor(nx + 0.5), false, "x"), snap(math.floor(ny + 0.5), false, "y")
    self.panel:openMenu({
      { label = "Add node here", enabled = top ~= nil, onClick = function()
        ---@cast top -?
        local res = services.addNode(self.file, top.path, { posX = nx ~= 0 and nx or nil, posY = ny ~= 0 and ny or nil })
        if res.ok and res.id then
          self:choose({ res.id })
        elseif res.error then
          console.add(res.error, "warn", nil, "onlr")
        end
      end },
      { label = "Paste", keys = "Ctrl+V", onClick = functions.pasteChosen.fn },
      { line = true },
      { label = "Frame all", keys = "F", onClick = function()
        self:fit()
      end },
    })
    return
  end
  self.panel:openMenu({
    { label = "Duplicate", keys = "Ctrl+D", onClick = functions.duplicateChosen.fn },
    { label = "Delete", keys = "Delete", onClick = functions.deleteChosen.fn },
    { line = true },
    { label = "Copy", keys = "Ctrl+C", onClick = functions.copyChosen.fn },
    { label = "Paste", keys = "Ctrl+V", onClick = functions.pasteChosen.fn },
    { line = true },
    { label = "Select with children", keys = "Shift+A", onClick = functions.selectWithChildren.fn },
    { label = "Select all", keys = "Ctrl+A", onClick = functions.selectAll.fn },
    { line = true },
    { label = "Frame selected", keys = "F", onClick = function()
      self:fit()
    end },
    { line = true },
    { label = "Hide in Node view", keys = "H", onClick = functions.hideChosen.fn },
    { label = "Lock in the view", keys = "L", onClick = functions.lockChosen.fn },
  })
end

-- Painting tiles (DESIGN 13.10)

-- Whether a view paints tiles: the Tile workspace's view, while a tile tool is chosen. The Node and Script workspaces' views never
-- paint; there a tile tool chooses as the move tool does, and E, R and F are the turn and scale tools and Frame.
local function paints(view)
  return tile.tool() ~= nil and view ~= nil and view.pickerKind == "tile"
end

-- The grid that the tile tools paint in this view, its node's bounds and its tileset, or nil: while it paints, the one chosen node of the
-- view's file with onlr.grid.
function View:tileTarget()
  if not paints(self) or not self.file or self.live then
    return nil
  end
  local grid = tile.chosenGrid()
  if not grid or grid.file ~= self.file then
    return nil
  end
  local placed = self.byPath[grid.path]
  local ts = placed and tile.tileset(grid.tileset)
  if not ts then
    return nil
  end
  return grid, placed, ts
end

-- The cell of a grid under a point of the view, its column and row from 1, inside the grid or not.
function View:cellAt(placed, ts, sx, sy)
  local lx, ly = worldToNode(placed.place, self:toWorld(sx, sy))
  return math.floor(lx / ts.tileWidth) + 1, math.floor(ly / ts.tileHeight) + 1
end

-- The rectangle of cells from one cell to another, its top left and its size.
local function span(a, b)
  local c0, r0 = math.min(a[1], b[1]), math.min(a[2], b[2])
  return c0, r0, math.abs(a[1] - b[1]) + 1, math.abs(a[2] - b[2]) + 1
end

-- What a tool does at a cell while its stroke goes on: the Brush puts the stamp with its top left there, and Erase takes the tile.
function View:tileAct(c, r)
  local grid = tile.chosenGrid()
  if not grid then
    return
  end
  local t = tile.tool()
  local stamp = tile.stamp()
  if t == "brush" and stamp then
    tile.paint(grid, tile.stampCells(stamp, c, r), "Paint tiles")
  elseif t == "erase" then
    tile.paint(grid, { { c, r, "0" } }, "Erase tiles")
  end
end

-- The tile tools' pointer: a stroke of the Brush or Erase, a click of Fill, a drag of Rectangle or Pick, and Pick with a right drag at
-- every tool. The middle button and Alt still move the view, and a click with no grid chosen chooses as the move tool does.
---@return boolean handled
function View:tilePointer(event, x, y)
  local grid, placed, ts = self:tileTarget()
  if not grid or not placed or not ts then
    return false
  end
  local c, r = self:cellAt(placed, ts, x, y)
  local d = self.tileDrag
  if event.type == "pointerDown" and (event.button == 1 and not event.alt or event.button == 3) then
    tile.newStroke()
    local t = event.button == 3 and "pick" or tile.tool()
    self.tileDrag = { tool = t, from = { c, r }, to = { c, r } }
    if t == "fill" then
      tile.paint(grid, tile.fillCells(grid, c, r, tile.stamp()), "Fill tiles")
      self.tileDrag = nil
    elseif t == "brush" or t == "erase" then
      self:tileAct(c, r)
    end
  elseif event.type == "pointerMove" then
    -- the hovered cell shows at every move, and a move that is not a tile's stroke, such as the middle button's pan, goes on to the view
    self.hoverCell = { c, r }
    if not d then
      self.panel:redraw()
      return false
    end
    if d.to[1] ~= c or d.to[2] ~= r then
      d.to = { c, r }
      if d.tool == "brush" or d.tool == "erase" then
        self:tileAct(c, r)
      end
    end
  elseif event.type == "pointerUp" and d then
    self.tileDrag = nil
    local c0, r0, w, h = span(d.from, d.to)
    if d.tool == "rectangle" then
      local stamp = tile.stamp()
      if stamp then
        tile.paint(grid, tile.stampCells(stamp, c0, r0, w, h), "Fill a rectangle")
      end
    elseif d.tool == "pick" then
      tile.setStamp(tile.pickStamp(grid, c0, r0, w, h))
    end
  else
    return false
  end
  self.panel:redraw()
  return true
end

-- The tile tools' marks: the cells that a click would change, the stamp's tiles over them, and the rectangle of a drag, each cell's
-- outline in the accent (similar to Tiled).
function View:drawTiles(surface)
  local grid, placed, ts = self:tileTarget()
  if not grid or not placed or not ts then
    return
  end
  local d, hover = self.tileDrag, self.hoverCell
  local c0, r0, w, h
  local stamp = tile.stamp()
  if d and (d.tool == "rectangle" or d.tool == "pick") then
    c0, r0, w, h = span(d.from, d.to)
  elseif hover then
    c0, r0 = hover[1], hover[2]
    w, h = 1, 1
    if stamp and tile.tool() == "brush" then
      w, h = stamp.width, stamp.height
    end
  else
    return
  end
  local tw, th = ts.tileWidth, ts.tileHeight
  local function corner(cc, rr)
    return self:toScreen(nodeToWorld(placed, (cc - 1) * tw, (rr - 1) * th))
  end
  -- the stamp's tiles, drawn where the grid is neither turned nor flipped, as the image's tiles are straight rectangles
  local p = placed.place
  if stamp and tile.tool() == "brush" and not d and stamp.tileset == grid.tileset and p[2] == 0 and p[3] == 0 and p[1] > 0 and p[4] > 0 then
    local t = ts.texture
    for i, word in ipairs(stamp.cells) do
      local n = tile.split(word)
      if n > 0 and n <= ts.count then
        local cc, rr = c0 + (i - 1) % stamp.width, r0 + math.floor((i - 1) / stamp.width)
        local x, y = corner(cc, rr)
        local x2, y2 = corner(cc + 1, rr + 1)
        local sx, sy = tile.tileRect(ts, n)
        local kx, ky = (x2 - x) / tw, (y2 - y) / th
        gpu.clip(surface, x, y, x2 - x, y2 - y, function()
          gpu.imageTransformed(surface, t.texture, x - sx * kx, y - sy * ky, t.width * kx, t.height * ky, 0, "#ffffff")
        end)
      end
    end
  end
  local ax, ay = corner(c0, r0)
  local bx, by = corner(c0 + w, r0)
  local cx, cy = corner(c0 + w, r0 + h)
  local dx, dy = corner(c0, r0 + h)
  for _, l in ipairs({ { ax, ay, bx, by }, { bx, by, cx, cy }, { cx, cy, dx, dy }, { dx, dy, ax, ay } }) do
    gpu.line(surface, l[1], l[2], l[3], l[4], 2, "accent")
  end
end

function View:pointer(event)
  local x, y = event.x / self.scale, event.y / self.scale
  if self:tilePointer(event, x, y) then
    return
  end
  if event.type == "pointerDown" and event.button == 3 and (self.file or self.live) then
    local top = self:hits(x, y)[1]
    if top and not self:isChosen(top) then
      self:choose({ top })
    end
  elseif event.type == "pointerUp" and event.button == 3 and self.file and not self.drag and not self.live then
    self:menu(event, x, y)
  elseif event.type == "pointerDown" and event.button == 1 and not event.alt and picking and not self.live then
    -- a pick waits: the node under the pointer is the reference's, and a click beside the nodes ends the pick
    pick(self.file, self:hits(x, y)[1])
  elseif event.type == "pointerDown" then
    -- any press ends the Shape tool's wait to clear the choice: a double click keeps it, and another press chooses anew
    if self.clearing then
      self.clearing:stop()
      self.clearing = nil
    end
    if event.button == 2 or (event.button == 1 and event.alt) then
      self.drag = { kind = "pan", startX = x, startY = y, viewX = self.x, viewY = self.y }
    elseif event.button == 1 and self.file and not self.live and self:toolHandleAt(x, y) then
      -- a handle of the Shape tool is above the nodes, and drags its point, edge or radius
      local h = assert(self:toolHandleAt(x, y))
      self.press = { x = x, y = y, found = {}, handle = h, wasChosen = true }
      self.point = h.index and h or nil
      self.panel:redraw()
    elseif event.button == 1 and self.file and not self.live and project.tool() == "shape" and self.lastDown
      and (event.clicks or 1) >= 2 and math.abs(self.lastDown.x - x) <= 3 and math.abs(self.lastDown.y - y) <= 3 and self:addPoint(x, y, event.ctrl) then
      -- a second press there, which the system counts as a double click (OpenECS DESIGN 8), added a point
      self.lastDown = nil
    elseif event.button == 1 and (self.file or self.live) and self:handleAt(x, y) then
      -- a handle of the move or scale tool is above the nodes, and drags the chosen nodes along its axis, or both
      local path, axis = self:handleAt(x, y)
      self.press = { x = x, y = y, found = { path }, axis = axis, wasChosen = true }
    elseif event.button == 1 and (self.file or self.live) then
      if project.tool() == "shape" and not self.live then
        self.point = nil
        self.lastDown = { x = x, y = y }
      end
      local found = self:hits(x, y)
      local top = found[1]
      self.press = { x = x, y = y, found = found, shift = event.shift, wasChosen = top ~= nil and self:isChosen(top) }
      if top and not event.shift and not self:isChosen(top) then
        self:choose({ top })
      end
    end
  elseif event.type == "pointerMove" then
    local d, press = self.drag, self.press
    if press and not d and (math.abs(x - press.x) > 3 or math.abs(y - press.y) > 3) then
      if press.handle and press.handle.scales then
        -- the Shape tool on a node's bounds scales it from where the node was at the press
        local path = self.chosen[1]
        local node, placed = project.tree(self.file).index[path], self.byPath[path]
        self.drag = {
          kind = "bounds", handle = press.handle, path = path, fields = nil, place = { table.unpack(placed.place) },
          posX = node.posX, posY = node.posY, rot = node.rot, sclX = node.sclX, sclY = node.sclY,
        }
      elseif press.handle then
        self.drag = { kind = "handle", handle = press.handle, path = self.chosen[1], changed = {} }
      elseif press.found[1] and (not press.shift or press.wasChosen) then
        -- Shift on a chosen node drags it on one axis; on another node, or on empty space, it adds a rectangle to the choice (DESIGN 13.3)
        self:startToolDrag(press.x, press.y)
        self.drag.axis = press.axis
      else
        self.drag = { kind = "rectangle", startX = press.x, startY = press.y, x = x, y = y, shift = press.shift }
      end
      d = self.drag
    end
    if d and d.kind == "pan" then
      self.x = d.viewX - (x - d.startX) / self.zoom
      self.y = d.viewY - (y - d.startY) / self.zoom
      self:sync()
    elseif d and d.kind == "tool" then
      self:toolDrag(x, y, event.ctrl, event.shift)
    elseif d and d.kind == "bounds" then
      local nx, ny = worldToNode(d.place, self:toWorld(x, y))
      d.fields = boundsFields(d, nx, ny, event.ctrl)
      runners.change(self.file, d.path, d.fields)
    elseif d and d.kind == "handle" and self.byPath[d.path] then
      local nx, ny = worldToNode(self.byPath[d.path].place, self:toWorld(x, y))
      d.changed = handleValues(d.handle, nx, ny, event.ctrl)
      runners.change(self.file, d.path, nil, { [d.handle.type] = d.changed })
    elseif d and d.kind == "rectangle" then
      d.x, d.y = x, y
    end
    if d then
      self.panel:redraw()
    end
  elseif event.type == "pointerUp" then
    local d, press = self.drag, self.press
    self.drag, self.press = nil, nil
    if d and d.kind == "tool" then
      -- in the running game a drag set each step already, and nothing goes into the history (DESIGN 12.6)
      if next(d.fields) and not self.live then
        local label = d.tool == "move" and "Move" or d.tool == "turn" and "Turn" or "Scale"
        project.setFields(self.file, d.fields, label)
        if d.tool ~= "move" and pivotMode() == "selection" then
          self.keptPivot = { key = self:placesKey(), x = d.centerX, y = d.centerY }
        end
      end
    elseif d and d.kind == "bounds" then
      if d.fields then
        project.setFields(self.file, { [d.path] = d.fields }, "Size")
      end
    elseif d and d.kind == "handle" then
      if next(d.changed) then
        project.setValues(self.file, { d.path }, d.handle.type, d.changed, d.handle.index and "Move a point" or "Change " .. d.handle.type)
      end
    elseif d and d.kind == "rectangle" then
      -- Every node whose place or bounds' middle is in the rectangle.
      local x1, y1 = math.min(d.startX, d.x), math.min(d.startY, d.y)
      local x2, y2 = math.max(d.startX, d.x), math.max(d.startY, d.y)
      local paths = d.shift and format.copy(self.chosen) or {}
      local taken = {}
      for _, path in ipairs(paths) do
        taken[path] = true
      end
      for _, node in ipairs(self.nodes) do
        local cx, cy = 0, 0
        if node.rect then
          cx, cy = node.rect[1] + node.rect[3] / 2, node.rect[2] + node.rect[4] / 2
        end
        local sx, sy = self:toScreen(nodeToWorld(node, cx, cy))
        local free = not self:isMarked("hidden", node.path) and not self:isMarked("locked", node.path)
        if free and sx >= x1 and sx <= x2 and sy >= y1 and sy <= y2 and not taken[node.path] then
          paths[#paths + 1] = node.path
          taken[node.path] = true
        end
      end
      self:choose(paths)
    elseif press and not d and not press.axis and not press.handle then
      local found = press.found
      if press.shift then
        -- Shift adds the node to the choice, or takes it out.
        local paths = {}
        local had = false
        for _, path in ipairs(self.chosen) do
          if path == found[1] then
            had = true
          else
            paths[#paths + 1] = path
          end
        end
        if found[1] and not had then
          paths[#paths + 1] = found[1]
        end
        self:choose(paths)
      elseif #found == 0 then
        -- a click on empty space clears the choice, with every tool (DESIGN 13.3); the Shape tool clears it once the time of a double
        -- click has passed without a second press, which adds a point beside the shape in its place
        if project.tool() == "shape" and not self.live and #self.chosen > 0 then
          self.clearing = ecs.timer.start(DOUBLE_CLICK, false, function()
            self.clearing = nil
            self:choose({})
            self.panel:redraw()
          end)
        else
          self:choose({})
        end
      else
        -- Another click at the same place chooses the node under the chosen one.
        local last = self.lastClick
        local pick = found[1]
        if last and press.wasChosen and math.abs(last.x - x) <= 3 and math.abs(last.y - y) <= 3 then
          for i, path in ipairs(found) do
            if path == last.path then
              pick = found[i % #found + 1]
            end
          end
        end
        self.lastClick = { x = x, y = y, path = pick }
        self:choose({ pick })
      end
    end
    self.panel:redraw()
  elseif event.type == "wheel" then
    -- The wheel zooms around the pointer; across, as Shift gives it, it moves the view sideways, as a graph's board does (DESIGN 13.3).
    local across, down = event.scrollX or 0, event.scrollY or 0
    if down ~= 0 then
      local wx, wy = self:toWorld(x, y)
      self.zoom = math.max(0.05, math.min(32, self.zoom * (down > 0 and 1.25 or 0.8)))
      self.x, self.y = wx - x / self.zoom, wy - y / self.zoom
    elseif across ~= 0 then
      self.x = self.x + across * fields.wheelStep() / self.zoom
    else
      return
    end
    self:sync()
    self.panel:redraw()
  end
end

function View.create(panel, saved, version)
  local self = setmetatable({
    panel = panel, id = runners.newViewId(), x = -40, y = -40, zoom = 1, width = 0, height = 0, scale = 1, chosen = {},
    visible = true, nodes = {}, byPath = {}, indexOf = {}, overlays = {},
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
    -- the Tile workspace's lists the node files that hold a grid, the Script workspace's those that use its ira-script (DESIGN 13.10)
    self.pickerKind = saved.kind == "tile" and "tile" or "script"
    -- its world starts below the bar, so the window's frame and its name show whole
    if saved.y == nil then
      self.y = self.y - HEADER
    end
  end
  if self.file and not project.file(self.file) then
    self.file = nil
  end
  if self.follow then
    self.file = mainFile()
  elseif not self.file and not self.picker and project.folder() ~= "" and next(views) == nil then
    self.file = project.manifest() and project.manifest().startNode
  end
  views[panel] = self
  panel:acceptDrops({ "file-list" })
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
    if self.file and not self.live then
      project.choose(self.file, self.chosen, true)
    end
  elseif kind == "shown" then
    self.visible = true
  elseif kind == "hidden" then
    self.visible = false
  elseif kind == "dragOver" then
    self:ghostAt(event)
  elseif kind == "dragLeave" then
    self:ghostAt(nil)
  elseif kind == "drop" then
    self:drop(event)
  elseif self.picker and not self.drag and (kind == "pointerDown" or kind == "pointerMove" or kind == "pointerUp")
    and (event.y or 0) / self.scale < HEADER then
    -- the bar at the top holds the dropdown, which a press opens (DESIGN 13.9)
    local over = (event.x or 0) / self.scale < 6 + math.min(self.width - 12, 360)
    if over ~= (self.pickerHover == true) then
      self.pickerHover = over or nil
      self.panel:redraw()
    end
    -- at the release, as the core's menus open, so the press and its release both reach the view
    if kind == "pointerDown" and event.button == 1 and over then
      self.pickerPress = true
    elseif kind == "pointerUp" and event.button == 1 and over and self.pickerPress then
      self.pickerPress = nil
      self:openPicker()
    end
  elseif kind == "pointerDown" or kind == "pointerMove" or kind == "pointerUp" or kind == "wheel" then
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
  local state = { file = not self.follow and self.file or nil, x = self.x, y = self.y, zoom = self.zoom }
  if next(self.overlays) then
    state.overlays = format.copy(self.overlays)
  end
  if self.picker then
    state.follow = self.follow == true
    state.kind = self.pickerKind
  end
  return state
end

-- what a test reads of the view, which no session keeps: why it cannot show its file, whether the preview drew it, and a drop from another application that hovers
-- (OpenECS DESIGN 4.1)
function View:testState()
  local state = self:saveState()
  state.error, state.drawn, state.externalDrop = self.error, self.frame ~= nil, self.externalDrop or nil
  return state
end

function View:save()
  if self.file and not project.saveFile(self.file) then
    return nil, self.file .. " is not saved"
  end
  return true
end

function View:destroy()
  if self.clearing then
    self.clearing:stop()
  end
  ui.forget(self.panel)
  runners.setView(self.id, nil)
  runners.setGameView(self.id, nil)
  self:dropImage()
  if focused == self then
    focused = nil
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

ecs.event.subscribe("onlr.opened", function()
  console.setFolder(project.folder())
  runners.restartPreview()
  local manifest = project.manifest()
  for _, view in pairs(views) do
    if not view.file or not project.file(view.file) then
      view:show(nil)
    end
  end
  -- The start node opens: in a node view that shows no file, or in a new one.
  local start = manifest and manifest.startNode
  if start and project.file(start) and not viewOf(start, true) then
    openFile(start)
    project.choose(start, {}, true)
  end
  refollow()
end)

ecs.event.subscribe("onlr.closed", function()
  runners.stop()
  runners.stopPreview()
  for _, view in pairs(views) do
    view:show(nil)
  end
end)

ecs.event.subscribe("onlr.changed", function(_, value)
  runners.filesChanged(value and value.files or {})
  for _, view in pairs(views) do
    -- A node view of a file that is gone shows no file.
    local file = view.file and project.file(view.file)
    if view.file and (not file or file.missing) then
      view:show(nil)
    end
    view:title()
  end
  -- Undoing or redoing a change made in a file that no node view shows opens a view of it; the files that it changed only to keep
  -- their names right stay as they are (DESIGN 13.6).
  local file = value and value.history and value.shows and project.file(value.shows)
  if file and file.kind == "node" and file.data and file.dirty and not viewOf(value.shows) then
    openFile(value.shows)
  end
end)

-- A node view of a file that was renamed or moved shows it under its new path.
ecs.event.subscribe("onlr.renamed", function(_, value)
  for _, view in pairs(views) do
    if view.file and (view.file == value.from or view.file:sub(1, #value.from + 1) == value.from .. "/") then
      view.file = value.to .. view.file:sub(#value.from + 1)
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

-- The node views show the running game while it plays, with the node hierarchy and the inspector, and follow its chosen node
-- (DESIGN 12.6).
local function followRunning()
  local on = live()
  local n = shared.runningNode
  for _, view in pairs(views) do
    view:setLive(on)
    if on then
      local chosen = n and { tostring(n) } or {}
      if not format.same(view.chosen, chosen) then
        view.chosen = chosen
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

ecs.event.subscribe("onlr.disk", function(_, value)
  if value.kind == "code" then
    -- A script or the manifest changed: the preview starts again, so nothing of the old code stays in it (DESIGN 12.5).
    runners.restartPreview()
  elseif value.kind == "asset" then
    runners.reload(value.path)
  end
end)

-- The functions

-- What Play plays (DESIGN 13.9): the node file of the shown workspace's view with a dropdown while it shows one of its own, as the
-- game's only root; else the game from its start.
function playedFile()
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

local function onChosen(fn)
  return function()
    local chosen = project.chosen()
    if chosen.file and #chosen.paths > 0 then
      fn(chosen.file, chosen.paths)
    end
  end
end

-- Delete, Copy, Paste and Duplicate act on the graph whose panel has the focus, on the same keys and menu entries (DESIGN 13.9): gives
-- whether one did.
local function graphFocused(action)
  local graph = graphs.focused()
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
  if file and project.file(file) then
    return file
  end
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
  openFile = { sig = "void(string file)", doc = "Open a node file in a node view", fn = function(file)
    openFile(file)
  end },
  showNodes = { sig = "void(string file, value paths)", doc = "Open a node file in a node view, and choose nodes of it", fn = openFile },
  play = { sig = "void()", doc = "Play", fn = function()
    if runners.play(playedFile()) then
      shared.setRunning(true)
    end
  end },
  playFile = { sig = "void()", doc = "Play this node", fn = function()
    local view = current()
    if runners.play(view and view.file) then
      shared.setRunning(true)
    end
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
  set = { sig = "void(value message)", doc = "Set a value of a running node", fn = runners.set },
  previewReady = { sig = "bool()", doc = "Whether the preview runs", fn = runners.previewReady },
  view = { sig = "value(string file)", doc = "The node view of a node file: its place, zoom and the nodes' bounds", fn = viewOf },
  deleteChosen = { sig = "void()", doc = "Delete selected nodes (or active Shape point)", fn = function()
    if graphFocused("deleteChosen") then
      return
    end
    local view = current()
    if view and project.tool() == "shape" and view.point and view:removePoint() then
      return
    end
    onChosen(function(file, paths)
      local res = services.removeNode(file, paths)
      say(res.ok, res.error)
    end)()
  end },
  duplicateChosen = { sig = "void()", doc = "Duplicate selected nodes", fn = onGraph("duplicateChosen", function(file, paths)
    local made = project.duplicate(file, paths)
    if #made > 0 then
      project.choose(file, made)
    end
  end) },
  copyChosen = { sig = "void()", doc = "Copy selected nodes", fn = onGraph("copyChosen", project.copyNodes) },
  pasteChosen = { sig = "void()", doc = "Paste the copied nodes", fn = function()
    if graphFocused("paste") then
      return
    end
    local chosen = project.chosen()
    if chosen.file then
      local made = project.paste(chosen.file, chosen.paths[1] or "")
      if #made > 0 then
        project.choose(chosen.file, made)
      end
    end
  end },
  frame = { sig = "void()", doc = "Frame selected nodes (or all nodes when none are selected)", fn = function()
    local view = current()
    if view then
      view:fit()
    end
  end },
  cancelPick = { sig = "void()", doc = "End a pick of a node for a reference, setting nothing, and painting, which gives the move tool", fn = function()
    if tile.tool() then
      tile.setTool(nil)
    end
    startPick(nil)
  end },
  selectAll = { sig = "void()", doc = "Choose every node of the node file, or every block of the focused graph", fn = function()
    if graphFocused("selectAll") then
      return
    end
    local file = shownFile()
    local top = file and project.tree(file).first
    if top then
      project.choose(file, withChildren(top, {}, {}))
    end
  end },
  selectWithChildren = { sig = "void()", doc = "Select nodes along with all their children", fn = onGraph("selectWithChildren", function(file, paths)
    local tree, out, seen = project.tree(file), {}, {}
    for _, path in ipairs(paths) do
      local node = tree.index[path]
      if node then
        withChildren(node, out, seen)
      end
    end
    project.choose(file, out)
  end) },
  hideChosen = { sig = "void()", doc = "Toggle visibility of selected nodes in Node view", fn = onChosen(function(file, paths)
    toggleMarks("hidden", file, paths)
  end) },
  lockChosen = { sig = "void()", doc = "Toggle selection lock on selected nodes in Node view", fn = onChosen(function(file, paths)
    toggleMarks("locked", file, paths)
  end) },
  toggleOverlay = { sig = "void(string id)", doc = "Show or hide an overlay of the node view that had the focus last: grid, frame, gizmos, marks, shaders or motion",
    fn = function(id)
      local view = overlaid()
      if view then
        setOverlay(id, not view:shows(id))
      end
    end },
  toolMove = { sig = "void()", doc = "The move tool", fn = function()
    project.setTool("move")
  end },
  -- the node view's B and I, which start painting in the Tile workspace's view only, and E, R and F, which are the tile tools Erase,
  -- Rectangle and Fill while it paints (DESIGN 13.10)
  keyB = { sig = "void()", doc = "In the Tile workspace's node view: the tile tool Brush", fn = function()
    if focused and focused.pickerKind == "tile" then
      tile.setTool("brush")
    end
  end },
  keyI = { sig = "void()", doc = "In the Tile workspace's node view: the tile tool Pick", fn = function()
    if focused and focused.pickerKind == "tile" then
      tile.setTool("pick")
    end
  end },
  keyE = { sig = "void()", doc = "In the node view: the rotate tool, or Erase while a tile tool is selected in the Tile workspace", fn = function()
    project.setTool(paints(focused) and "erase" or "turn")
  end },
  keyR = { sig = "void()", doc = "In the node view: the scale tool, or Rectangle while a tile tool is selected in the Tile workspace", fn = function()
    project.setTool(paints(focused) and "rectangle" or "scale")
  end },
  keyF = { sig = "void()", doc = "Frame selected nodes (or Fill with a tile tool active in the Tile workspace)", fn = function()
    if paints(focused) then
      project.setTool("fill")
    else
      functions.frame.fn()
    end
  end },
  toolTurn = { sig = "void()", doc = "The rotate tool", fn = function()
    project.setTool("turn")
  end },
  toolScale = { sig = "void()", doc = "The scale tool", fn = function()
    project.setTool("scale")
  end },
  toolShape = { sig = "void()", doc = "The Shape tool, which drags a shape's corners and edges, a node's bounds and the points of a property", fn = function()
    project.setTool("shape")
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
  ["Delete"] = "onlr.deleteChosen", ["Backspace"] = "onlr.deleteChosen", ["Ctrl+D"] = "onlr.duplicateChosen", ["Ctrl+C"] = "onlr.copyChosen",
  ["Ctrl+V"] = "onlr.pasteChosen", ["W"] = "onlr.toolMove", ["E"] = "onlr.keyE",
  ["R"] = "onlr.keyR", ["T"] = "onlr.toolShape", ["F"] = "onlr.keyF", ["H"] = "onlr.hideChosen",
  ["L"] = "onlr.lockChosen", ["Ctrl+A"] = "onlr.selectAll", ["Shift+A"] = "onlr.selectWithChildren",
  -- the tile tools (DESIGN 13.10): B and I start painting, and E, R and F above are Erase, Rectangle and Fill while it goes on
  ["B"] = "onlr.keyB", ["I"] = "onlr.keyI", ["X"] = "onlr.flipStampX", ["Y"] = "onlr.flipStampY", ["Z"] = "onlr.turnStamp",
}) do
  ecs.key.bind("onlr.view", key, name)
end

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
  picking = function()
    return picking
  end,
}
for name, entry in pairs(functions) do
  part[name] = entry.fn
end
part.followRunning = followRunning

---Gives the node view the graph panel's queries, which graph.lua calls as it loads, so this file does not require it (DESIGN 13.9).
---@param lastGraph fun(kind: "script"|"shader"): string?
---@param focused fun(): onlr.editor.Graph?
function part.useGraphs(lastGraph, focused)
  graphs.lastGraph, graphs.focused = lastGraph, focused
end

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
  inspected = file and { file = file, type = typeName, name = name, value = value } or nil
  for _, view in pairs(views) do
    if view.file == file or not file then
      view.panel:redraw()
    end
  end
end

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
