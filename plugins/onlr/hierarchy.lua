-- The node hierarchy (DESIGN 13.4): the tree of the node file whose view has the focus, from its first node.
-- An instance's nodes show from its base, and those that it changes are marked (DESIGN 13.5). It keeps the rows it shows until the tree,
-- the open nodes, the marks or the search change, and builds only those in view.

local ecs = require("ecs")
local ui = require("ui")
local fields = require("fields")
local project = require("project")
local services = require("services")
local nodeview = require("nodeview")
local console = require("console")
local fs = require("fs")
local shared = require("shared")
local instanceChanges = require("changes")

local STYLES = ui.styles()
local STATE_VERSION = 1

---A panel of the node hierarchy.
---@class onlr.editor.Hierarchy
---@field panel ecs.Panel
---@field open table<string, true> the open nodes of the node file, by path
---@field openFile string? the node file whose nodes open holds
---@field opened integer how many times open changed, which the kept rows compare
---@field openRunning table<integer, true> the open nodes of the running game, by number
---@field seenRunning table<integer, true> the running game's nodes shown once, which open the first time
---@field search string? the search's text
---@field renaming { file: string, path: string }? the node whose name is typed in its row
---@field rows table? the kept rows: the tree's nodes, the shown ones' paths, those that an instance changes, and what they were made from
local Hierarchy = {}
Hierarchy.__index = Hierarchy

local focused ---@type onlr.editor.Hierarchy?


local function say(_, message)
  if message then
    console.add(message, "warn", nil, "onlr")
  end
end

-- Whether a node matches a search: its name holds each word of the text, as every search of the tool matches
-- (ui.matches); with "t:" first, one of its components' types holds them; with "#" first, one of its tags holds them.
-- Case does not count.
local function matches(node, search)
  local typeName = search:match("^t:%s*(.*)$")
  if typeName then
    for name in pairs(node.components or {}) do
      if ui.matches(typeName, name) then
        return true
      end
    end
    return false
  end
  local tagName = search:match("^#%s*(.*)$")
  if tagName then
    for _, tag in ipairs(node.tags or {}) do
      if ui.matches(tagName, tag) then
        return true
      end
    end
    return false
  end
  return ui.matches(search, node.name or "")
end

-- The accent for a node that an instance changes and that is off or hidden, dimmed as the text of another such node is.
local function dimAccent()
  local accent = ecs.setting.get("ecs.colorAccent")
  local color = type(accent) == "string" and accent:match("^#%x%x%x%x%x%x")
  return color and color .. "99" or "accent"
end

-- The nodes of the tree element, from a node of the file: a closed node's children are not made, as they do not show. With a search,
-- only the nodes that match and those above them show, all open; nil when none under the node matches.
local function treeNodes(node, open, search, opened, marked)
  local label = node.name or "(no name)"
  if node.instanceOf then
    label = label .. "  (" .. node.instanceOf:match("[^/]*$") .. ")"
  end
  -- the eye and the lock of the node view (DESIGN 13.4): icons at the row's end, which a click turns; a hidden node is dimmed
  local hidden, locked = marked.hidden[node.path] == true, marked.locked[node.path] == true
  local marks = {
    { id = "hidden", label = { ui.icon(hidden and "eyeClosed" or "eye") }, on = hidden, tooltip = hidden and "Show in Node view" or "Hide in Node view", keys = "{onlr.hideChosen}" },
    { id = "locked", label = { ui.icon(locked and "lock" or "lockOpen") }, on = locked, tooltip = locked and "Unlock in Node view" or "Lock in Node view", keys = "{onlr.lockChosen}" },
  }
  local children
  if #node.children > 0 then
    children = {}
    if search or open[node.path] then
      for _, child in ipairs(node.children) do
        children[#children + 1] = treeNodes(child, open, search, opened, marked)
      end
      if search and #children == 0 then
        children = nil
      end
    end
  end
  if search then
    if not children and not matches(node, search) then
      return nil
    end
    opened[node.path] = true
  end
  local dimmed = not node.active or hidden
  local color = #node.errors > 0 and "error" or marked.changed[node.path] and (dimmed and marked.dimAccent or "accent") or dimmed and "textDim" or nil
  return { id = node.path, label = label, name = node.name or "", color = color, children = children, marks = marks }
end

-- The running game's nodes, as the game sent them.
local function runningNodes(list, open, seen)
  local byNumber, tops = {}, {}
  for _, n in ipairs(list or {}) do
    local name = n.name ~= nil and n.name ~= "" and n.name or (n.parent and "(no name)" or "(top)")
    byNumber[n.n] = { id = n.n, label = name .. (n.root and "  (root)" or ""), color = not n.active and "textDim" or nil }
    -- a node shows open the first time it is seen
    if not seen[n.n] then
      seen[n.n], open[n.n] = true, true
    end
  end
  for _, n in ipairs(list or {}) do
    local parent = n.parent and byNumber[n.parent]
    if parent then
      parent.children = parent.children or {}
      parent.children[#parent.children + 1] = byNumber[n.n]
    else
      tops[#tops + 1] = byNumber[n.n]
    end
  end
  return tops
end

local function chosenNodes(file)
  local chosen = project.chosen()
  local tree = project.tree(file)
  local nodes = {}
  for _, path in ipairs(chosen.file == file and chosen.paths or {}) do
    nodes[#nodes + 1] = tree.index[path]
  end
  return nodes, tree
end

-- Moves the chosen node among its parent's children, out of its parent, or into the node before it.
local function reorder(file, how)
  local nodes, tree = chosenNodes(file)
  local node = nodes[1]
  local parent = node and node.parent
  if not parent then
    return
  end
  local at
  for i, child in ipairs(parent.children) do
    if child == node then
      at = i
    end
  end
  -- The place counts the parent's own children: those of its base come first, and stay.
  local base = 0
  for _, child in ipairs(parent.children) do
    if not child.own and not (child.holder and child.path == child.holder.id) then
      base = base + 1
    end
  end
  if how == "up" and at > 1 then
    say(project.moveNodes(file, { node.path }, parent.path, at - 1 - base))
  elseif how == "down" and at < #parent.children then
    say(project.moveNodes(file, { node.path }, parent.path, at + 1 - base))
  elseif how == "out" and parent.parent then
    say(project.moveNodes(file, { node.path }, parent.parent.path))
  elseif how == "in" and at > 1 then
    say(project.moveNodes(file, { node.path }, parent.children[at - 1].path))
  end
  local _ = tree
end

-- Whether a child is written in its parent's own list of children: one of the file's own, or an instance's first node. The children of a
-- base come first, and stay where they are.
local function written(child)
  return child.own or (child.holder ~= nil and child.path == child.holder.id)
end

local IMAGES = { png = true, jpg = true, jpeg = true, bmp = true, tga = true }

-- The nodes that a drag of a node moves: the chosen ones when the dragged one is chosen, or else the dragged one, as a set of paths.
local function movingOf(file, value)
  local paths = { value.path }
  for _, path in ipairs(project.chosen().file == file and project.chosen().paths or {}) do
    if path == value.path then
      paths = project.chosen().paths
    end
  end
  local moving = {}
  for _, path in ipairs(paths) do
    moving[path] = true
  end
  return paths, moving
end

-- Whether dragged nodes may land on a node, which the tree asks at each move, so it marks only a landing that a drop takes: a node never
-- lands on itself or inside itself, nor in another node file (DESIGN 13.4).
-- Whether dragged data lands on a node of the tree, and why not, which ui says by the pointer (OpenECS-std's onDragOver).
local function lands(file, id, dataType, value)
  if dataType ~= "onlr.node" then
    return true
  end
  if type(value) ~= "table" or value.file ~= file then
    return false, "A node moves only within its own node file"
  end
  local _, moving = movingOf(file, value)
  local node = id and project.tree(file).index[id]
  while node do
    if moving[node.path] then
      return false, "A node cannot go inside itself"
    end
    node = node.parent
  end
  return true
end

-- A drop on the tree (DESIGN 13.4). Dragged nodes move before, into or after the node that they land on: the chosen nodes when the dragged
-- one is chosen, or else the dragged one. A node file or an image from the files panel becomes a child of the node, as in the node view, and
-- a script or an ira-script becomes a component of the node, as Add component makes it.
local function dropped(file, id, where, dataType, value)
  local tree = project.tree(file)
  local target = id and tree.index[id] or tree.first
  if not target or type(value) ~= "table" then
    return
  end
  if dataType == "file-list" then
    -- scripts are the node's components; the other files are its children
    if id and project.addScripts(file, { target.path }, value) > 0 then
      local rest = {}
      for _, path in ipairs(value) do
        rest[#rest + 1] = not project.typeOfFile(path) and path or nil
      end
      value = rest
    end
    local made = {}
    for _, path in ipairs(value) do
      -- a file from outside the project is copied in first, after asking (DESIGN 13.4)
      local inside = project.bringIn(path)
      local ending = inside and (inside:match("%.(%w+)$") or ""):lower()
      local madeId, message
      if inside and project.isNodeFile(inside) then
        madeId, message = project.addInstance(file, target.path, inside, 0, 0)
      elseif inside and IMAGES[ending] then
        local name = inside:match("([^/]*)%.%w+$")
        local res = services.addNode(file, target.path, { name = name:sub(1, 1):upper() .. name:sub(2), components = { onlr = { sprite = { image = inside } } } })
        madeId, message = res.id, res.error
      end
      say(nil, message)
      made[#made + 1] = madeId
    end
    if #made > 0 then
      project.choose(file, made)
    end
    return
  end
  if dataType ~= "onlr.node" or value.file ~= file then
    return
  end
  local paths, moving = movingOf(file, value)
  if moving[target.path] or not lands(file, id, dataType, value) then
    return
  end
  if where == "into" or not id or not target.parent then
    return say(project.moveNodes(file, paths, target.path))
  end
  -- the place among the parent's own children, without the nodes that move, which leave their places first
  local index = 1
  for _, child in ipairs(target.parent.children) do
    if child == target then
      break
    end
    if written(child) and not moving[child.path] then
      index = index + 1
    end
  end
  if where == "after" then
    index = index + 1
  end
  say(project.moveNodes(file, paths, target.parent.path, index))
end

-- Asks for a node's new name in its row, whose parents open and whose search ends when they hide it.
function Hierarchy:rename(file, path)
  local node = project.tree(file).index[path]
  if not node then
    return
  end
  local shown = false
  for _, id in ipairs(self.rows and self.rows.shown or {}) do
    shown = shown or id == path
  end
  local parent = not shown and node.parent or nil
  if not shown then
    self.search = nil
  end
  while parent do
    self:setOpen(parent.path, true)
    parent = parent.parent
  end
  self.renaming = { file = file, path = path }
  self.panel:redraw()
end

-- Opens or closes a node of the file.
function Hierarchy:setOpen(path, open)
  self.open[path] = open or nil
  self.opened = self.opened + 1
end

-- The menu of a right click on the tree (DESIGN 13.4): about the chosen nodes, which the click chose when it was on a node that was not
-- chosen, or, beside the nodes, about the file.
function Hierarchy:menu(file, id, x, y)
  local tree = project.tree(file)
  local first = tree.first
  local paths = id and project.chosen().paths or {}
  local node = id and tree.index[id]
  local one = #paths == 1
  local function add(parent)
    local res = services.addNode(file, parent, {})
    if res.ok and res.id then
      self:setOpen(parent, true)
      project.choose(file, { res.id })
    else
      say(false, res.error)
    end
  end
  if not node then
    self.panel:openMenu({
      { label = "Add node", onClick = function() add(first.path) end },
      { line = true },
      { label = "New variant", onClick = function()
        local path = shared.freeNodeFile(file:match("([^/]*)%.lua$") .. "_variant")
        local ok, message = project.newNodeFile(path, file)
        say(ok, message)
        if ok then
          nodeview.openFile(path)
        end
      end },
    })
    return
  end
  local isFirst = node == first
  -- all that an instance changes, or what it changes of the node, as the list in the inspector applies it (DESIGN 13.5)
  local all = one and instanceChanges.all(file, id) or nil
  -- where the node is among its parent's children, for the moves, which take one node
  local siblings = node.parent and node.parent.children or {}
  local at = 0
  for i, child in ipairs(siblings) do
    if child == node then
      at = i
    end
  end
  self.panel:openMenu({
    { label = "Add child", enabled = one, onClick = function() add(id) end },
    { label = "Rename", keys = "{onlr.renameNode}", enabled = one, onClick = function() self:rename(file, id) end },
    { label = "Duplicate", keys = "{onlr.duplicateChosen}", enabled = not isFirst, onClick = function()
      local made = project.duplicate(file, paths)
      if #made > 0 then
        project.choose(file, made)
      end
    end },
    { label = "Delete", keys = "{onlr.deleteChosen}", enabled = not isFirst, onClick = function()
      local res = services.removeNode(file, paths)
      say(res.ok, res.error)
    end },
    { line = true },
    { label = "Select with children", keys = "{onlr.selectWithChildren}", onClick = nodeview.selectWithChildren },
    { label = "Select all", keys = "Ctrl+A", onClick = nodeview.selectAll },
    { line = true },
    { label = "Hide in Node view", keys = "{onlr.hideChosen}", onClick = nodeview.hideChosen },
    { label = "Lock in Node view", keys = "{onlr.lockChosen}", onClick = nodeview.lockChosen },
    { line = true },
    -- the moves take one node, in a submenu as OpenECS's panel menu has its Move (DESIGN 13.4)
    { label = "Move", enabled = one, entries = {
      { label = "Up", enabled = one and at > 1, onClick = function() reorder(file, "up") end },
      { label = "Down", enabled = one and at > 0 and at < #siblings, onClick = function() reorder(file, "down") end },
      { label = "Out of its parent", enabled = one and node.parent ~= nil and node.parent.parent ~= nil, onClick = function() reorder(file, "out") end },
      { label = "Into the node above", enabled = one and at > 1, onClick = function() reorder(file, "in") end },
    } },
    { line = true },
    { label = "Save as node file", enabled = one, onClick = function()
      say(project.saveAsNodeFile(file, { id }, { shared.freeNodeFile(node.name) }))
    end },
    { label = "Apply all to base", enabled = all ~= nil and all.enabled, tooltip = all and all.tooltip, onClick = all and all.run },
    { label = "Open base", enabled = one and (node.instanceOf ~= nil or (not node.own and node.holder ~= nil)), onClick = function()
      nodeview.openFile(node.instanceOf or node.holder.instance.base)
    end },
  })
end

-- The rows of the file's tree, kept until the tree, the open nodes, the marks or the search change: the tree element's nodes, and the
-- paths of the shown ones, in order.
function Hierarchy:rowsOf(file, tree)
  local hidden, locked, dim, rows = project.setting("hidden"), project.setting("locked"), dimAccent(), self.rows
  if rows and rows.tree == tree and rows.hidden == hidden and rows.locked == locked and rows.dim == dim and rows.search == self.search
    and rows.opened == self.opened then
    return rows
  end
  local search = self.search
  local open = search and {} or self.open
  local changed = instanceChanges.marked(tree)
  local top = treeNodes(tree.first, self.open, search, open, { hidden = nodeview.marks("hidden", file), locked = nodeview.marks("locked", file),
    changed = changed, dimAccent = dim })
  local shown = {}
  local function note(node)
    shown[#shown + 1] = node.id
    for _, child in ipairs(open[node.id] and node.children or {}) do
      note(child)
    end
  end
  if top then
    note(top)
  end
  rows = { tree = tree, hidden = hidden, locked = locked, dim = dim, search = search, opened = self.opened, nodes = { top }, open = open, shown = shown,
    changed = changed }
  self.rows = rows
  return rows
end

-- What a press on a node does: chooses it alone, adds it or takes it out with Ctrl, or chooses the shown ones from the last with Shift;
-- or, while the inspector waits for a pick, gives it to the pick (DESIGN 13.4).
function Hierarchy:select(file, paths, id, how, between)
  if nodeview.picking() then
    nodeview.pick(file, id)
    return
  end
  if how == "toggle" then
    local kept = {}
    for _, path in ipairs(paths) do
      if path ~= id then
        kept[#kept + 1] = path
      end
    end
    if #kept == #paths then
      table.insert(kept, 1, id)
    end
    project.choose(file, kept)
  elseif how == "range" then
    project.choose(file, between)
  else
    project.choose(file, { id })
  end
end


-- The tree of the node file, of which only the rows in view are built.
function Hierarchy:fileTree(file, children)
  local tree = project.tree(file)
  local chosen = project.chosen()
  children[#children + 1] = ui.text(file, { style = STYLES.heading })
  if tree.error then
    children[#children + 1] = ui.notice("error", tree.error)
    return
  end
  if self.openFile ~= file then
    self.openFile, self.open = file, { [tree.first.path] = true }
    self.opened = self.opened + 1
  end
  local paths = chosen.file == file and chosen.paths or {}
  children[#children + 1] = ui.search(self.search or "", {
    placeholder = "Search nodes", tooltip = "Filter by node name, t:type for components, or #tag for tags", keys = "{ui.find}",
    onChange = function(text)
      self.search = text ~= "" and text or nil
    end,
  })
  local rows = self:rowsOf(file, tree)
  -- a node that is gone, or another file, ends the typing of a name
  local renaming = self.renaming
  if renaming and (renaming.file ~= file or not tree.index[renaming.path]) then
    self.renaming, renaming = nil, nil
  end
  -- the tree builds only the rows in view
  children[#children + 1] = ui.tree(rows.nodes, {
    id = "tree", open = rows.open, selected = paths, grow = 1,
    tooltip = "Drag to reorder or reparent nodes; right-click for actions",
    onSelect = function(id, how, between)
      self:select(file, paths, id, how, between)
    end,
    -- a click on a node's eye or lock turns that mark alone, and chooses nothing
    onMark = function(id, mark)
      nodeview.toggleMarks(mark, file, { id })
    end,
    renaming = renaming and renaming.path or nil,
    onRename = function(id, name)
      self.renaming = nil
      if name then
        local res = services.setField(file, { id }, "name", name)
        say(res.ok, res.error)
      end
    end,
    onToggle = function(id, open)
      if not self.search then
        self:setOpen(id, open)
      end
    end,
    -- as in every tree (OpenECS-std DESIGN 5): a double click on a node, or Return, frames it in the node view, as F does (DESIGN 13.3)
    onOpen = function()
      nodeview.frame()
    end,
    onMenu = function(id, x, y)
      self:menu(file, id, x, y)
    end,
    -- a node is dragged to another place in the tree, or to a reference's row of the inspector (DESIGN 13.4)
    onDrag = function(id)
      return "onlr.node", { file = file, path = id }
    end,
    onDragOver = function(id, _, dataType, value)
      return lands(file, id, dataType, value)
    end,
    onDrop = function(id, where, dataType, value)
      dropped(file, id, where, dataType, value)
    end,
  })
end

function Hierarchy:view()
  local file = shared.file()
  local running = nodeview.running()
  local children = {}

  if running.playing then
    children[#children + 1] = ui.selector(shared.running and 2 or 1, { "Node file", "Running game" }, {
      id = "mode", tooltip = "Switch between the saved node file and the running game tree",
      onChange = function(choice)
        nodeview.showRunning(choice == 2)
      end,
    })
  end

  if shared.running and running.playing then
    children[#children + 1] = ui.notice("info", fields.RUNNING)
    children[#children + 1] = ui.tree(runningNodes(running.tree, self.openRunning, self.seenRunning), {
      id = "running", open = self.openRunning, selected = shared.runningNode, grow = 1,
      onSelect = shared.chooseRunning,
      onToggle = function(id, open)
        self.openRunning[id] = open or nil
      end,
      -- a double click, or Return, frames the running node, as in the node file's tree
      onOpen = function()
        nodeview.frame()
      end,
    })
  elseif not file then
    children[#children + 1] = project.folder() == "" and fields.noProject() or fields.empty("Open a node file from Files to view its hierarchy.")
  else
    self:fileTree(file, children)
  end
  return ui.column({ padding = 8, gap = 6 }, children)
end

function Hierarchy.create(panel, saved, version)
  local self = setmetatable({ panel = panel, open = {}, opened = 0, openRunning = {}, seenRunning = {} }, Hierarchy)
  if version == STATE_VERSION and type(saved) == "table" then
    self.open, self.openFile = saved.open or {}, saved.file
  end
  panel:acceptDrops({ "onlr.node", "file-list" })
  return self
end

function Hierarchy:event(event)
  if event.type == "focused" then
    focused = self
  elseif event.type == "unfocused" and focused == self then
    focused = nil
  end
  -- Ctrl+A chooses every node, unless a field being edited takes it to select its text, as ui takes it first: a binding would win over
  -- the field
  if event.type == "keyDown" and event.key == "A" and event.ctrl and not event.shift then
    nodeview.selectAll()
  end
end

function Hierarchy:destroy()
  if focused == self then
    focused = nil
  end
end

-- what the panel reads back when it opens again (DESIGN 13.1)
function Hierarchy:saveState()
  return { open = self.open, file = self.openFile }
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Hierarchy:testState()
  -- What is chosen is the project's, and is not read back; a test reads it, and the marks' rectangles of the rows built, here.
  local chosen = project.chosen()
  local marks = {}
  for _, path in ipairs(self.rows and self.rows.shown or {}) do
    for _, mark in ipairs({ "hidden", "locked" }) do
      marks[path .. ":" .. mark] = ui.rect(self.panel, "tree:" .. path .. ":" .. mark)
    end
  end
  return { open = self.open, file = self.openFile, chosen = chosen.file == self.openFile and chosen.paths or {}, marks = marks,
    changed = self.rows and self.rows.changed or {}, running = shared.running and nodeview.running().playing }
end

ecs.panel.registerType(ui.panelType({
  name = "hierarchy",
  title = "Node hierarchy",
  category = "Node",
  open = "onlr.showHierarchy",
  -- the events whose change the panel shows (DESIGN 13.1)
  redrawOn = {
    "onlr.opened", "onlr.closed", "onlr.changed", "onlr.chosen", "onlr.state", "onlr.runningTree", "onlr.settings", "onlr.shown",
  },
  stateVersion = STATE_VERSION,
  create = Hierarchy.create,
  view = Hierarchy.view,
  event = Hierarchy.event,
  saveState = Hierarchy.saveState, testState = Hierarchy.testState,
  destroy = Hierarchy.destroy,
}))

-- The plugin's functions of the node hierarchy, which init.lua registers as the other parts' (DESIGN 13.1).
return {
  functions = {
    renameNode = { sig = "void()", doc = "Rename the selected node in its row", fn = function()
      local chosen = project.chosen()
      -- the row of a node that the panel's own file holds, and not one of the running game's tree
      if focused and not shared.running and #chosen.paths == 1 and chosen.file == focused.openFile then
        focused:rename(chosen.file, chosen.paths[1])
      end
    end },
  },
}
