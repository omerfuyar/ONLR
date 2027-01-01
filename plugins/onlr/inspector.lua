-- The inspector (DESIGN 13.4): the panel lifecycle, the files' subjects, and drag-and-drop handlers.
-- Node-file subjects live in inspectorfile.lua, a running node in inspectorrunning.lua, and property controls, locks and rows in
-- inspectorrows.lua.

local ecs = require("ecs")
local ui = require("ui")
local fs = require("fs")
local paths = require("paths")
local project = require("project")
local nodeview = require("nodeview")
local console = require("console")
local shared = require("shared")
local fields = require("fields")
local format = require("format")
local tilepanels = require("tilepanels")
local rows = require("inspectorrows")
local inspectorfile = require("inspectorfile")
local inspectorrunning = require("inspectorrunning")
local instanceChanges = require("changes")
local usedby = require("usedby")

local STYLES = ui.styles()
local STATE_VERSION = 1
local CARD_GAP = 8

local property = rows.property

---A panel of the inspector.
---@class onlr.editor.Inspector
---@field inBase boolean?
---@field showing {file: string, paths: string[]}? the node file and the nodes that the inspector shows, where a dropped script goes
---@field panel ecs.Panel
---@field folded table<string, boolean> the folded components and sections, by type and by row: true folded and false open, and
---without either a component and a heading's section open and a group's and a list's folded
---@field links table<string, boolean> proportional link states for the session alone, by node/component key
---@field drops table[] the rows of the last draw that take a dragged file or node
---@field scale number the surface's pixels for each layout unit, at the last draw
---@field lock { file: string, paths: string[] }? the nodes that it keeps showing while others are chosen
---@field reveal string? the id of an element that the next show scrolls to
---@field shown ui.Element? the elements of the last draw
local Inspector = {}
Inspector.__index = Inspector

---What an inspector shows: the chosen nodes of a node file, or a component of the running game's chosen node.
---@class onlr.editor.Subject
---@field file string
---@field paths string[]
---@field nodes onlr.editor.Node[]
---@field tree onlr.editor.Tree
---@field running onlr.editor.RunningRows? what the rows of a running component have in place of a node file's
---@field cancel fun()? takes back the values that a drag showed, when Escape ends it

-- The inspector's lock (DESIGN 13.4): a toggle that keeps the nodes that it shows while others are chosen.
function Inspector:lockToggle(file, paths)
  return ui.toggle(self.lock ~= nil, { id = "lock", label = "Lock", tooltip = "Lock Inspector to current selection",
    onChange = function(on)
      self.lock = on and { file = file, paths = format.copy(paths) } or nil
      self.panel:redraw()
    end })
end

-- A file that the files panel chose: its name, its kind, as the files panel's icon and its New menu tell it, its size, a node file's nodes,
-- and how many places use it (DESIGN 13.7).
local function chosenFileSubject(self, out)
  local path = assert(shared.chosenFile)
  local isNode = project.isNodeFile(path)
  local known = fs.kindOf(path)
  local kind = isNode and "Node file" or known and known.label or "File"
  local info = fs.info(project.folder() .. path)
  out[#out + 1] = ui.text(path:match("[^/]*$"), { style = STYLES.title })
  local items = { { "Path", path }, { "Kind", kind } }
  if info and info.type == "file" then
    items[#items + 1] = { "Size", info.size < 1024 and ("%d bytes"):format(info.size) or ("%.1f KB"):format(info.size / 1024) }
  end
  if isNode and project.file(path) then
    local count = 0
    for _ in pairs(project.tree(path).index) do
      count = count + 1
    end
    items[#items + 1] = { "Nodes", tostring(count) }
  end
  for _, row in ipairs(items) do
    out[#out + 1] = property(row[1], nil, { ui.text(row[2], { grow = 1, wrap = true }) })
  end
  out[#out + 1] = usedby.row(self.panel, path)
  out[#out + 1] = ui.notice("info", "Double-click in Files to open.")
end

-- Multi-file selection in the files panel: shows count, total size, and the selected file names until a single file or node is chosen.
local function chosenFilesSubject(out)
  local list = assert(shared.chosenFiles)
  local total = 0
  for _, path in ipairs(list) do
    local info = fs.info(project.folder() .. path)
    if info and info.type == "file" then
      total = total + (info.size or 0)
    end
  end
  out[#out + 1] = ui.text(("%d files selected"):format(#list), { style = STYLES.title })
  out[#out + 1] = property("Size", nil, {
    ui.text(total < 1024 and ("%d bytes"):format(total) or ("%.1f KB"):format(total / 1024), { grow = 1 }),
  })
  local shown = math.min(#list, 10)
  for i = 1, shown do
    out[#out + 1] = ui.text(list[i], { color = "textDim", wrap = true })
  end
  if #list > shown then
    out[#out + 1] = ui.text(("… and %d more"):format(#list - shown), { color = "textDim" })
  end
  out[#out + 1] = ui.notice("info", "Drag onto a folder to move, or press Delete to remove.")
end

function Inspector:view(surface)
  self.scale = surface.scale
  self.showing = nil
  local out = {}
  if self.lock then
    inspectorfile.build(self, out)
  elseif shared.running and nodeview.running().playing then
    inspectorrunning.build(self, out)
  elseif shared.chosenFiles and #shared.chosenFiles > 1 then
    chosenFilesSubject(out)
  elseif shared.chosenFile then
    local file = project.file(shared.chosenFile)
    if file and file.kind == "tileset" then
      tilepanels.inspect(out, self, shared.chosenFile)
      out[#out + 1] = usedby.row(self.panel, shared.chosenFile)
    else
      chosenFileSubject(self, out)
    end
  else
    inspectorfile.build(self, out)
  end
  local shown = ui.scroll({ id = "inspector", padding = 8, gap = CARD_GAP }, out)
  -- the ids, not the elements, which ui uses again after the show (OpenECS-std DESIGN 5)
  self.ids = fields.ids(shown)
  return shown
end

-- Scrolls to what something asked for, such as the row of a change that the list of an instance's changes goes to (DESIGN 13.5), once the
-- show has laid it out; what does not show is not looked for again.
function Inspector:afterShow()
  local id = self.reveal
  self.reveal = nil
  if id then
    ui.reveal(self.panel, "inspector", id)
  end
end

-- The rectangles of the elements that have ids, as the last show laid them out, for a test (DESIGN 16).
function Inspector:rects()
  return fields.rects(self.panel, self.ids or {})
end

-- A file dropped on a file's row: its path in the project, or nil and why the row does not take it (DESIGN 13.4). A file from the
-- files panel is one of the project's; one from another application, which a drag over names not yet, is copied in at its drop.
local function droppedFile(row, value, dropping)
  local raw = type(value) == "table" and tostring(value[1] or "") or ""
  local kind = row.kind or (row.nodeFile and "nodeFile" or nil)
  if raw == "" then
    -- from another application, whose paths come with the drop alone (OpenECS DESIGN 7.9)
    return nil, (kind ~= "nodeFile" and kind ~= "tileset") and "" or nil
  end
  local path = paths.normal(raw)
  local ending = (path:match("%.(%w+)$") or ""):lower()
  local allowed = row.extensions
  if not allowed and kind and fields.PATTERNS[kind] then
    allowed = {}
    for ext in fields.PATTERNS[kind]:gmatch("[^;]+") do
      allowed[#allowed + 1] = ext
    end
  end
  local fits = not allowed
  for _, extension in ipairs(allowed or {}) do
    fits = fits or extension:lower() == ending
  end
  if not fits then
    return nil, ("%s is not a file that this row takes."):format(path)
  end
  local folder = project.folder()
  local normFolder = folder ~= "" and (paths.normal(folder) .. "/") or ""
  local inside = normFolder ~= "" and fs.isInside(path, normFolder) and path:sub(#normFolder + 1) or nil
  if kind == "nodeFile" then
    -- a node file must be one of the project's already
    if not (inside and project.isNodeFile(inside)) then
      return nil, ("%s is no node file of the project's nodes/ folder, or a package's."):format(path)
    end
    return inside
  elseif kind == "tileset" then
    if not (inside and (inside:match("^packages/[%w_]+/(.*)$") or inside):match("^tilesets/")) then
      return nil, ("%s is no tileset of the project's tilesets/ folder, or a package's."):format(path)
    end
    return inside
  elseif kind == "shader" and ending == "lua" then
    if not (inside and project.graphKind(inside) == "shader") then
      return nil, ("%s is not an ira-shader of the project."):format(path)
    end
    return inside
  end
  -- a file from outside the project is copied in first, after asking, as a drop on a node view does (DESIGN 13.4)
  return dropping and project.bringIn(path) or path
end

-- The props that make a row take a dragged file or node (DESIGN 13.4): onDragOver says whether it lands, so ui marks the row while it
-- would, and onDrop sets the value. A reference names a node of the file of the inspector's nodes, also while the inspector is locked
-- on another file. dropHover names the row that a drag is over, for a test.
---@param row table what control gave as the row's drop: its type, set, and what it takes
function Inspector:dropProps(row)
  -- whether the row takes the data, and why not, which ui says by the pointer (OpenECS-std's onDragOver)
  local function takes(dataType, value)
    if dataType ~= row.type then
      return false
    elseif row.type == "file-list" then
      local path, why = droppedFile(row, value, false)
      return path ~= nil or why == "", why ~= "" and why or nil
    end
    if type(value) ~= "table" or value.file ~= row.file then
      return false, "The node is in another node file"
    end
    local node = row.tree.index[value.path]
    if node and row.needs and node.components[row.needs] == nil then
      return false, ("The node has no %s"):format(row.needs)
    end
    return node ~= nil
  end
  return {
    onDragOver = function(dataType, value)
      local ok, why = takes(dataType, value)
      local hover = ok and row.id or nil
      if hover ~= self.dropHover then
        self.dropHover = hover
      end
      return ok, not ok and why or nil
    end,
    onDrop = function(dataType, value)
      self.dropHover = nil
      if row.type == "file-list" then
        local inside, why = droppedFile(row, value, true)
        if inside then
          row.set(inside)
        elseif why and why ~= "" then
          console.add(why, "warn", nil, "onlr")
        end
      elseif type(value) == "table" and dataType == "onlr.node" then
        row.set(value.path)
      end
    end,
  }
end

function Inspector.create(panel, saved, version)
  local self = setmetatable({ panel = panel, folded = {}, links = {}, scale = 1 }, Inspector)
  shared.inspectors[panel] = true
  if version == STATE_VERSION and type(saved) == "table" then
    self.folded = saved.folded or {}
    self.lock = type(saved.lock) == "table" and type(saved.lock.file) == "string" and type(saved.lock.paths) == "table" and saved.lock or nil
  end
  panel:acceptDrops({ "file-list", "onlr.node", "onlr.component", "onlr.listItem" })
  return self
end

-- ui gives the elements the events that reach them, the rows' drops among them; a drag that no row takes, or that leaves, comes here
function Inspector:event(event)
  if event.type == "dragOver" or event.type == "dragLeave" or event.type == "drop" then
    self.dropHover = nil
  end
  -- a script or an ira-script dropped beside the rows becomes a component of the nodes shown, as Add component makes it (DESIGN 13.4)
  if event.type == "drop" and event.dataType == "file-list" and type(event.value) == "table" and self.showing then
    project.addScripts(self.showing.file, self.showing.paths, event.value)
  end
end

-- what the panel reads back when it opens again (DESIGN 13.1)
function Inspector:saveState()
  return { folded = self.folded, lock = self.lock }
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Inspector:testState()
  -- The file that it shows is not read back; a test reads it here.
  return { folded = self.folded, lock = self.lock, file = shared.chosenFile, files = shared.chosenFiles, dropHover = self.dropHover,
    rects = self:rects(), changes = instanceChanges.shown(), note = ui.dropNote(self.panel) }
end

function Inspector:destroy()
  shared.inspectors[self.panel] = nil
end

local panelType = ui.panelType({
  name = "inspector",
  title = "Inspector",
  category = "Node",
  open = "onlr.showInspector",
  stateVersion = STATE_VERSION,
  -- the events whose change the panel shows (DESIGN 13.1); a row's Pick shows that it waits, until a node is clicked (onlr.picking)
  redrawOn = {
    "onlr.opened", "onlr.closed", "onlr.changed", "onlr.chosen", "onlr.tool", "onlr.types", "onlr.texts", "onlr.saved", "onlr.settings", "onlr.state",
    "onlr.runningTree", "onlr.runningValues", "onlr.picking", "onlr.shown", "onlr.tile", "onlr.disk",
  },
  create = Inspector.create,
  view = Inspector.view, afterShow = Inspector.afterShow,
  event = Inspector.event,
  saveState = Inspector.saveState, testState = Inspector.testState,
  destroy = Inspector.destroy,
})

ecs.panel.registerType(panelType)
