-- The inspector (DESIGN 13.4): the panel lifecycle, running-game and file subjects, and drag-and-drop handlers.
-- Node-file subjects live in inspectorfile.lua, and property controls, locks and rows in inspectorrows.lua.

local ecs = require("ecs")
local ui = require("ui")
local fs = require("fs")
local project = require("project")
local nodeview = require("nodeview")
local console = require("console")
local shared = require("shared")
local fields = require("fields")
local format = require("format")
local tilepanels = require("tilepanels")
local tags = require("tags")
local rows = require("inspectorrows")
local inspectorfile = require("inspectorfile")

local STYLES = ui.styles()
local STATE_VERSION = 1
local CARD_GAP = 8

local FIELDS = rows.FIELDS
local typeHeading, typeTooltip, needsIt, openType = rows.typeHeading, rows.typeTooltip, rows.needsIt, rows.openType
local property, number, labelled, inDegrees, text = rows.property, rows.number, rows.labelled, rows.inDegrees, rows.text
local shortLabel, matchPair = rows.shortLabel, rows.matchPair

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
---@field shown ui.Element? the elements of the last draw
local Inspector = {}
Inspector.__index = Inspector

---What an inspector shows: the chosen nodes of a node file.
---@class onlr.editor.Subject
---@field file string
---@field paths string[]
---@field nodes onlr.editor.Node[]
---@field tree onlr.editor.Tree

-- The inspector's lock (DESIGN 13.4): a toggle that keeps the nodes that it shows while others are chosen.
function Inspector:lockToggle(file, paths)
  return ui.toggle(self.lock ~= nil, { id = "lock", label = "Lock", tooltip = "Lock Inspector to current selection",
    onChange = function(on)
      self.lock = on and { file = file, paths = format.copy(paths) } or nil
      self.panel:redraw()
    end })
end

-- The running game's chosen node: a change is sent to the game, and is gone at Stop (DESIGN 12.6).
function Inspector:runningSubject(out)
  local running = nodeview.running()
  local node
  for _, n in ipairs(running.values or {}) do
    if n.n == shared.runningNode then
      node = n
    end
  end
  out[#out + 1] = ui.notice("info", "Inspecting running game (changes are discarded on Stop).")
  if not node then
    out[#out + 1] = fields.empty("No running node selected.")
    return
  end
  local key = "run" .. node.n
  -- the running game takes a value at its release or Return, as before the preview followed drags (DESIGN 13.4)
  local function setField(field)
    return function(value, live)
      if not live then
        nodeview.set({ node = node.n, field = field, value = value })
      end
    end
  end
  out[#out + 1] = ui.text(node.name or "(no name)", { style = STYLES.title })
  -- the node's own fields and each component are cards, as a node file's are
  local own = {}
  own[#own + 1] = property("Active", nil, {
    ui.toggle(node.active == true, { id = key .. ":active", tooltip = "Enable or disable this node", onChange = setField("active") }),
  })
  own[#own + 1] = property("Name", nil, { text(key .. ":name", node.name, setField("name")) })
  own[#own + 1] = property("Tags", nil, { tags.control(self.panel, key .. ":tags", { node }, function(tag, on)
    nodeview.set({ node = node.n, field = "tags", value = tags.with(node, tag, on) })
  end) })
  -- each row of FIELDS, its label and its fields side by side, as a node file's (DESIGN 13.4)
  for _, row in ipairs(FIELDS) do
    local parts = {}
    for i = 2, #row do
      local name = row[i][1]
      local decl, value, set = nil, node[name], setField(name)
      if name == "rot" then
        decl, value, set = inDegrees({ kind = "number" }, value, set)
      end
      local control = number(key .. ":" .. name, value, set, decl)
      parts[#parts + 1] = row[i][3] and labelled(row[i][3], row[i][4], control) or control
    end
    own[#own + 1] = property(row[1], nil, { #parts > 1 and ui.row({ gap = 4, grow = 1, align = "center" }, parts) or parts[1] })
  end
  out[#out + 1] = ui.column({ id = key .. ":own", gap = 6 }, own)
  local types = {}
  for typeName in pairs(node.components or {}) do
    types[#types + 1] = typeName
  end
  table.sort(types)
  local VALUES = { bool = true, integer = true, number = true, string = true, choice = true, color = true, vector = true, vector3 = true }
  for _, typeName in ipairs(types) do
    local values = node.components[typeName]
    local info = project.typeInfo(typeName)
    local cid = key .. ":" .. typeName
    -- the component's on and off is in its heading, at the right
    local neededBy = values.enabled == true and project.neededBy(node, typeName) or {}
    local body = {
      ui.toggle(values.enabled == true, { id = cid .. ":enabled", slot = "heading", disabled = #neededBy > 0,
        tooltip = #neededBy > 0 and needsIt(neededBy) or "Enable or disable this component", onChange = function(on)
        nodeview.set({ node = node.n, component = typeName, property = "enabled", value = on })
      end }),
    }
    local props = info and info.properties or {}
    local i = 1
    while i <= #props do
      local decl = props[i]
      local value = values[decl.name]
      -- a pair, such as width and height, shares one row, as in a node file's card (DESIGN 13.4); no link, as each value goes alone
      local spec = matchPair(decl, props[i + 1], function() return true end)
      if spec then
        local parts = {}
        for _, one in ipairs({ decl, props[i + 1] }) do
          parts[#parts + 1] = ui.text(shortLabel(one.name), { color = "textDim" })
          parts[#parts + 1] = number(cid .. ":" .. one.name, values[one.name], function(new, live)
            if not live then
              nodeview.set({ node = node.n, component = typeName, property = one.name, value = new })
            end
          end, one)
        end
        body[#body + 1] = property(spec.label, nil, { ui.row({ gap = 4, grow = 1, align = "center" }, parts) })
        i = i + 1
      elseif VALUES[decl.kind] then
        body[#body + 1] = property(shared.words(decl.name), nil, {
          rows.control(self, { tree = { index = {} } }, cid .. ":" .. decl.name, decl, value, function(new, live)
            if not live then
              nodeview.set({ node = node.n, component = typeName, property = decl.name, value = new })
            end
          end),
        })
      else
        local shown = type(value) == "table" and (value.path or "(a table)") or value == nil and "(none)" or tostring(value)
        body[#body + 1] = property(shared.words(decl.name), nil, { ui.text(shown, { grow = 1 }) })
      end
      i = i + 1
    end
    table.insert(body, 1, openType(cid, typeName))
    out[#out + 1] = ui.section(typeHeading(typeName), { id = cid, tooltip = typeTooltip(typeName) }, body)
  end
end

-- What a kind of file is called, by its extension.
local KINDS = {
  png = "Image", jpg = "Image", jpeg = "Image", bmp = "Image", tga = "Image",
  ogg = "Sound", wav = "Sound", mp3 = "Sound", flac = "Sound", ttf = "Font", otf = "Font",
}

-- A file that the files panel chose: its name, its kind, its size, and a node file's nodes (DESIGN 13.7).
local function chosenFileSubject(out)
  local path = assert(shared.chosenFile)
  local kind = path:match("^nodes/.+%.lua$") and "Node file" or path:match("%.lua$") and "Script"
    or KINDS[(path:match("%.([^./]+)$") or ""):lower()] or "File"
  local info = fs.info(project.folder() .. path)
  out[#out + 1] = ui.text(path:match("[^/]*$"), { style = STYLES.title })
  local items = { { "Path", path }, { "Kind", kind } }
  if info and info.type == "file" then
    items[#items + 1] = { "Size", info.size < 1024 and ("%d bytes"):format(info.size) or ("%.1f KB"):format(info.size / 1024) }
  end
  if kind == "Node file" and project.file(path) then
    local count = 0
    for _ in pairs(project.tree(path).index) do
      count = count + 1
    end
    items[#items + 1] = { "Nodes", tostring(count) }
  end
  for _, row in ipairs(items) do
    out[#out + 1] = property(row[1], nil, { ui.text(row[2], { grow = 1, wrap = true }) })
  end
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
    self:runningSubject(out)
  elseif shared.chosenFiles and #shared.chosenFiles > 1 then
    chosenFilesSubject(out)
  elseif shared.chosenFile then
    local file = project.file(shared.chosenFile)
    if file and file.kind == "tileset" then
      tilepanels.inspect(out, self, shared.chosenFile)
    else
      chosenFileSubject(out)
    end
  else
    inspectorfile.build(self, out)
  end
  local shown = ui.scroll({ id = "inspector", padding = 8, gap = CARD_GAP }, out)
  -- the ids, not the elements, which ui uses again after the show (OpenECS-std DESIGN 5)
  self.ids = fields.ids(shown)
  return shown
end

-- The rectangles of the elements that have ids, as the last show laid them out, for a test (DESIGN 16).
function Inspector:rects()
  return fields.rects(self.panel, self.ids or {})
end

-- A file dropped on a file's row: its path in the project, or nil and why the row does not take it (DESIGN 13.4). A file from the
-- files panel is one of the project's; one from another application, which a drag over names not yet, is copied in at its drop.
local function droppedFile(row, value, dropping)
  local path = type(value) == "table" and tostring(value[1] or ""):gsub("\\", "/") or ""
  if path == "" then
    -- from another application, whose paths come with the drop alone (OpenECS DESIGN 7.9)
    return nil, not row.nodeFile and "" or nil
  end
  local ending = (path:match("%.(%w+)$") or ""):lower()
  local fits = not row.extensions
  for _, extension in ipairs(row.extensions or {}) do
    fits = fits or extension:lower() == ending
  end
  if not fits then
    return nil, ("%s is not a file that this row takes."):format(path)
  end
  if row.nodeFile then
    -- a node file must be one of the project's already
    local folder = project.folder()
    local inside = path:sub(1, #folder) == folder and path:sub(#folder + 1) or nil
    if not (inside and project.isNodeFile(inside)) then
      return nil, ("%s is no node file of the project's nodes/ folder, or a package's."):format(path)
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
  panel:acceptDrops({ "file-list", "onlr.node" })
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
    rects = self:rects() }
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
    "onlr.opened", "onlr.closed", "onlr.changed", "onlr.chosen", "onlr.tool", "onlr.types", "onlr.saved", "onlr.settings", "onlr.state",
    "onlr.runningTree", "onlr.runningValues", "onlr.picking", "onlr.shown", "onlr.tile", "onlr.disk",
  },
  create = Inspector.create,
  view = Inspector.view,
  event = Inspector.event,
  saveState = Inspector.saveState, testState = Inspector.testState,
  destroy = Inspector.destroy,
})

ecs.panel.registerType(panelType)
