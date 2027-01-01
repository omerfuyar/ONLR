-- The node hierarchy (DESIGN 13.4): the tree of the node file whose view has the focus, from its first node.
-- An instance's nodes show from its base, and those that it changes are marked (DESIGN 13.5). It keeps the rows it shows until the tree,
-- the open nodes, the marks or the search change, and builds only those in view.

local ecs = require("ecs")
local ui = require("ui")
local fs = require("fs")
local fields = require("fields")
local project = require("project")
local format = require("format")
local services = require("services")
local edits = require("projectedits")
local parts = require("parts")
local nodeview = require("nodeview")
local console = require("console")
local shared = require("shared")
local instanceChanges = require("changes")

local STYLES = ui.styles()
local STATE_VERSION = 2

---The open nodes of a tree, by path, or by number in the running game: those that the user opened, and the closed ones above what is chosen,
---which open while it is chosen, so that its row shows and the tree stays as the user left it (DESIGN 13.4).
---@class onlr.editor.OpenNodes
---@field own table<string, true> those that the user opened
---@field lent table<string, true> the closed ones that are open for what is chosen
---@field staying table<string, true>? those of the choice before a click in the tree, which close when the pointer leaves it
---@field closed table<string, true> those that the user closed since the choice, which stay closed
---@field chosen string[] what was chosen last
---@field choice integer? the number of that choice, as a choice of the same nodes is another one
---@field reveal string? the chosen node to scroll to at the next show
---@field changes integer how many times what is open changed, which the kept rows compare
local OpenNodes = {}
OpenNodes.__index = OpenNodes

---@param own table<string, true>
---@return onlr.editor.OpenNodes
function OpenNodes.new(own)
  return setmetatable({ own = own, lent = {}, closed = {}, chosen = {}, changes = 0 }, OpenNodes)
end

---Opens or closes a node, as its arrow does.
---@param id string
---@param open boolean
function OpenNodes:set(id, open)
  self.own[id], self.closed[id] = open or nil, not open or nil
  self.lent[id] = nil
  if self.staying then
    self.staying[id] = nil
  end
  self.changes = self.changes + 1
end

---Opens the closed nodes above what is chosen, and closes those of the choice before; after a click in the tree they stay until settle, so
---no row moves under the pointer. A choice made elsewhere is scrolled to: the first node that was not chosen before. A choice of the same
---nodes again, such as a click on the chosen one in the node view, shows them as a new one does: those that the user closed above them open.
---@param chosen string[]
---@param parents fun(id: string): string? the node above a node
---@param choice integer? the number of the choice
---@param clicked boolean? whether a click in the tree chose them
function OpenNodes:follow(chosen, parents, choice, clicked)
  local again = choice ~= self.choice and not clicked and format.same(self.chosen, chosen)
  self.choice = choice
  if again then
    self.closed, self.reveal = {}, chosen[1]
  elseif not format.same(self.chosen, chosen) then
    local before = {}
    for _, id in ipairs(self.chosen) do
      before[id] = true
    end
    self.reveal = nil
    for _, id in ipairs(clicked and {} or chosen) do
      if not before[id] then
        self.reveal = id
        break
      end
    end
    self.staying = clicked and self.lent or nil
    self.chosen, self.closed = chosen, {}
  end
  local lent, seen = {}, {}
  for id in pairs(self.staying or {}) do
    lent[id] = true
  end
  for _, id in ipairs(chosen) do
    local parent = parents(id)
    while parent and not seen[parent] do
      seen[parent] = true
      lent[parent] = not self.own[parent] and not self.closed[parent] or nil
      parent = parents(parent)
    end
  end
  if not format.same(self.lent, lent) then
    self.lent, self.changes = lent, self.changes + 1
  end
end

---Closes the nodes that stayed open after a click in the tree, once the pointer left it. True when there were some.
---@return boolean
function OpenNodes:settle()
  local some = self.staying ~= nil
  self.staying = nil
  return some
end

---Every open node, as ui's trees take them.
---@return table<string, true>
function OpenNodes:all()
  local open = {}
  for id in pairs(self.own) do
    open[id] = true
  end
  for id in pairs(self.lent) do
    open[id] = true
  end
  return open
end

---A panel of the node hierarchy.
---@class onlr.editor.Hierarchy
---@field panel ecs.Panel
---@field open table<string, onlr.editor.OpenNodes> the open nodes of each node file that it showed, by the file's whole path
---@field openRunning onlr.editor.OpenNodes the open nodes of the running game, by number
---@field seenRunning table<string, true> the running game's nodes shown once, which open the first time
---@field file string? the node file whose nodes it shows, if it does
---@field tree { id: string, open: onlr.editor.OpenNodes }? the tree that it shows, the node file's or the running game's
---@field over boolean whether the pointer is over the panel
---@field clicked boolean? whether a click in the tree chose the nodes, since the last show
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

-- The running game's nodes, as the game sent them, and the one above each, by their numbers as text, as the node view has them.
local function runningNodes(list, open, seen)
  local byNumber, tops, parents = {}, {}, {}
  for _, n in ipairs(list or {}) do
    local name = n.name ~= nil and n.name ~= "" and n.name or (n.parent and "(no name)" or "(top)")
    local id = tostring(n.n)
    byNumber[n.n] = { id = id, label = name .. (n.root and "  (root)" or ""), color = not n.active and "textDim" or nil }
    parents[id] = n.parent and tostring(n.parent)
    -- a node shows open the first time it is seen
    if not seen[id] then
      seen[id], open[id] = true, true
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
  return tops, parents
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

-- Where a drop on a node of the tree puts what it brings: into the node, or before or after it among its parent's nodes, which a line shows.
---@param target onlr.editor.Node
---@param where "before"|"into"|"after"|nil
---@param moving table<string, true>? the nodes that move there
---@return onlr.editor.Node parent
---@return integer? index nil for the end
local function placeOf(target, where, moving)
  if (where == "before" or where == "after") and target.parent then
    return target.parent, edits.placeBeside(target, where == "after", moving)
  end
  return target, nil
end

-- Whether dragged files are scripts alone, which become components of the node that they land on.
local function areScripts(paths)
  for _, path in ipairs(type(paths) == "table" and paths or {}) do
    if not project.typeOfFile(path) then
      return false
    end
  end
  return type(paths) == "table" and #paths > 0
end

-- Whether dragged data lands on a node of the tree, and why not, which ui says by the pointer (OpenECS-std's onDragOver). The tree asks at
-- each move, so it marks only a landing that a drop takes: a node never lands on itself or inside itself, nor in another node file, and
-- nothing goes into an instance whose base does not load (DESIGN 13.4, 13.6).
local function lands(file, id, where, dataType, value)
  local node = id and project.tree(file).index[id]
  local scripts = dataType == "file-list" and areScripts(value)
  local closed = node and (where == "into" or scripts or not node.parent) and edits.closed(node)
  if closed then
    return false, closed
  end
  if dataType ~= "onlr.node" then
    return scripts and node and "into" or true
  end
  if type(value) ~= "table" or value.file ~= file then
    return false, "A node moves only within its own node file"
  end
  local _, moving = movingOf(file, value)
  while node do
    if moving[node.path] then
      return false, "A node cannot go inside itself"
    end
    node = node.parent
  end
  return true
end

-- A drop on the tree (DESIGN 13.4), before, into or after the node that it lands on. Dragged nodes move there: the chosen nodes when the dragged
-- one is chosen, or else the dragged one. A node file, an image, a picture of the Sheet panel or a part becomes a node there, as in the node
-- view, and a script or an ira-script becomes a component of the node, as Add component makes it.
local function dropped(file, id, where, dataType, value)
  local tree = project.tree(file)
  local target = id and tree.index[id] or tree.first
  if not target or type(value) ~= "table" then
    return
  end
  if dataType == "onlr.part" then
    local part = parts.find(value.owner .. "." .. value.name)
    if part then
      local parent, index = placeOf(target, where)
      local _, message = parts.add(file, part, parent, index)
      say(nil, message)
    end
    return
  end
  if dataType == "onlr.picture" then
    local parent, index = placeOf(target, where)
    local made = project.dropPicture(file, value, { parent = parent.path, index = index, x = 0, y = 0 })
    if #made > 0 then
      project.choose(file, made)
    end
    return
  end
  if dataType == "file-list" then
    -- scripts go to the node itself, wherever on its row they land, and the other files to the place
    local parent, index = placeOf(target, where)
    local made = project.dropFiles(file, value, { node = id and target.path or nil, parent = parent.path, index = index })
    if #made > 0 then
      project.choose(file, made)
    end
    return
  end
  if dataType ~= "onlr.node" or value.file ~= file then
    return
  end
  local paths, moving = movingOf(file, value)
  if moving[target.path] or not lands(file, id, where, dataType, value) then
    return
  end
  local parent, index = placeOf(target, where, moving)
  say(project.moveNodes(file, paths, parent.path, index))
end

-- The open nodes of a node file, which at first are its first node.
function Hierarchy:openIn(file)
  local path = project.folder() .. file
  if not self.open[path] then
    self.open[path] = OpenNodes.new({ [project.tree(file).first.path] = true })
  end
  return self.open[path]
end

-- Asks for the chosen node's new name in its row, and ends a search that hides it. An instance whose base does not load has none to change
-- (DESIGN 13.6).
function Hierarchy:rename(file, path)
  local node = project.tree(file).index[path]
  if not node or node.broken then
    return
  end
  local shown = false
  for _, id in ipairs(self.rows and self.rows.shown or {}) do
    shown = shown or id == path
  end
  if not shown then
    self.search = nil
  end
  self.renaming = { file = file, path = path }
  self.panel:redraw()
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
    local id, why = services.addNode(file, parent, {})
    if id then
      self:openIn(file):set(parent, true)
      project.choose(file, { id })
    else
      say(false, why)
    end
  end
  -- a part goes where a click on it in the Parts panel puts it (DESIGN 13.16)
  local offered = parts.menu(function(part)
    parts.click(file, part)
  end)
  local addPart = { label = "Add part", enabled = #offered > 0 and (not node or one and not node.broken), entries = #offered > 0 and offered or nil,
    tooltip = #offered == 0 and "No package here has parts" or nil }
  if not node then
    self.panel:openMenu({
      { label = "Add node", onClick = function() add(first.path) end },
      addPart,
      { line = true },
      { label = "New variant", onClick = function()
        local path = shared.freeNodeFile(file:match("([^/]*)%.lua$") .. "_variant")
        local ok, message = project.newNodeFile(path, file)
        say(ok, message)
        if ok then
          nodeview.openFile(path)
          -- the file that the panels show belongs to the change, so a redo shows it again (DESIGN 13.6)
          project.choose(path, {})
        end
      end },
    })
    return
  end
  local isFirst = node == first
  local base = node.instanceOf or not node.own and node.holder and node.holder.instance.base or nil
  -- all that an instance changes, or what it changes of the node, as the list in the inspector applies and reverts it (DESIGN 13.5)
  local changed = one and instanceChanges.of(file, id) or nil
  local all, revert = changed and instanceChanges.all(file, id, changed), changed and instanceChanges.revertAll(file, id, changed)
  -- where the node is among its parent's children, for the moves, which take one node
  local siblings = node.parent and node.parent.children or {}
  local at = 0
  for i, child in ipairs(siblings) do
    if child == node then
      at = i
    end
  end
  self.panel:openMenu({
    { label = "Add child", enabled = one and not node.broken, onClick = function() add(id) end },
    addPart,
    { label = "Rename", keys = "{onlr.renameNode}", enabled = one and not node.broken, onClick = function() self:rename(file, id) end },
    { label = "Duplicate", keys = "{onlr.duplicateChosen}", enabled = not isFirst, onClick = function()
      local made = project.duplicate(file, paths)
      if #made > 0 then
        project.choose(file, made)
      end
    end },
    { label = "Copy", keys = "{onlr.copyChosen}", onClick = nodeview.copyChosen },
    { label = "Paste", keys = "{onlr.pasteChosen}", enabled = one and not node.broken, onClick = nodeview.pasteChosen },
    { label = "Delete", keys = "{onlr.deleteChosen}", enabled = not isFirst, onClick = function()
      say(services.removeNode(file, paths))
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
    { label = "Revert to base", enabled = revert ~= nil and revert.enabled, tooltip = revert and revert.tooltip, onClick = revert and revert.run },
    { label = "Open base", enabled = one and base ~= nil and fs.info(project.folder() .. base) ~= nil,
      tooltip = one and base ~= nil and not fs.info(project.folder() .. base) and "Missing file: " .. base or nil, onClick = function()
      nodeview.openFile(base --[[@as string]])
    end },
  })
end

-- The rows of the file's tree, kept until the tree, the open nodes, the marks or the search change: the tree element's nodes, and the
-- paths of the shown ones, in order.
function Hierarchy:rowsOf(file, tree)
  local hidden, locked, dim, rows = project.setting("hidden"), project.setting("locked"), dimAccent(), self.rows
  local changes = self:openIn(file).changes
  if rows and rows.tree == tree and rows.hidden == hidden and rows.locked == locked and rows.dim == dim and rows.search == self.search
    and rows.changes == changes then
    return rows
  end
  local search = self.search
  local open = search and {} or self:openIn(file):all()
  local changed = instanceChanges.marked(tree)
  local top = treeNodes(tree.first, open, search, open, { hidden = nodeview.marks("hidden", file), locked = nodeview.marks("locked", file),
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
  rows = { tree = tree, hidden = hidden, locked = locked, dim = dim, search = search, changes = changes, nodes = { top }, open = open, shown = shown,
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
  self.clicked = true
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
  local open = self:openIn(file)
  self.file, self.tree = file, { id = "tree", open = open }
  local paths = chosen.file == file and chosen.paths or {}
  open:follow(paths, function(path)
    local node = tree.index[path]
    return node and node.parent and node.parent.path
  end, chosen.n, self.clicked and self.over)
  self.clicked = nil
  children[#children + 1] = ui.search(self.search or "", {
    placeholder = "Search nodes", tooltip = "Filter by node name, t:type for components, or #tag for tags", keys = "{ui.find}",
    onChange = function(text)
      self.search = text ~= "" and text or nil
      -- the whole tree shows again where the chosen node is
      open.reveal = not self.search and paths[1] or open.reveal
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
        say(services.setField(file, { id }, "name", name))
      end
    end,
    onToggle = function(id, on)
      if not self.search then
        open:set(id, on)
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
    onDragOver = function(id, where, dataType, value)
      return lands(file, id, where, dataType, value)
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
  self.file, self.tree = nil, nil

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
    local open, chosen = self.openRunning, { shared.runningNode and tostring(shared.runningNode) }
    self.tree = { id = "running", open = open }
    local nodes, parents = runningNodes(running.tree, open.own, self.seenRunning)
    open:follow(chosen, function(id)
      return parents[id]
    end, shared.runningChoice, self.clicked and self.over)
    self.clicked = nil
    children[#children + 1] = ui.tree(nodes, {
      id = "running", open = open:all(), selected = chosen, grow = 1,
      onSelect = function(id)
        self.clicked = true
        shared.chooseRunning(tonumber(id))
      end,
      onToggle = function(id, on)
        open:set(id, on)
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

-- Scrolls to the node that was chosen elsewhere, now that the nodes above it are laid out open; a search shows its own rows, and stays where
-- it is.
function Hierarchy:afterShow()
  local tree = self.tree
  if tree and tree.open.reveal and not (self.search and tree.id == "tree") then
    ui.reveal(self.panel, tree.id, tree.open.reveal)
    tree.open.reveal = nil
  end
end

function Hierarchy.create(panel, saved, version)
  local self = setmetatable({ panel = panel, open = {}, openRunning = OpenNodes.new({}), seenRunning = {}, over = false }, Hierarchy)
  if version == STATE_VERSION and type(saved) == "table" then
    for path, own in pairs(saved.open or {}) do
      self.open[path] = OpenNodes.new(own)
    end
  end
  panel:acceptDrops({ "onlr.node", "file-list", "onlr.part", "onlr.picture" })
  return self
end

-- Keeps whether the pointer is over the panel. When it leaves, the nodes that stayed open under it close.
function Hierarchy:beforeEvent(event)
  if event.type == "pointerLeave" then
    self.over = false
    if self.tree and self.tree.open:settle() then
      self.panel:redraw()
    end
  elseif event.type == "pointerMove" then
    self.over = true
  end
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
  local open = {}
  for path, nodes in pairs(self.open) do
    open[path] = nodes.own
  end
  return { open = open }
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Hierarchy:testState()
  -- What is chosen is the project's, and is not read back; a test reads it, and the rectangles of the built rows' arrows and marks, here.
  local chosen = project.chosen()
  local marks = {}
  for _, path in ipairs(self.rows and self.rows.shown or {}) do
    for _, mark in ipairs({ "hidden", "locked" }) do
      marks[path .. ":" .. mark] = ui.rect(self.panel, "tree:" .. path .. ":" .. mark)
    end
  end
  for id in pairs(self.seenRunning) do
    marks[id .. ":arrow"] = ui.rect(self.panel, "running:" .. id .. ":arrow")
  end
  local open = self.file and self.open[project.folder() .. self.file]
  return { open = open and open.own or {}, lent = self.tree and self.tree.open.lent or {}, shown = self.rows and self.rows.shown or {}, file = self.file,
    chosen = chosen.file == self.file and chosen.paths or {}, marks = marks,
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
  view = Hierarchy.view, afterShow = Hierarchy.afterShow,
  beforeEvent = Hierarchy.beforeEvent, event = Hierarchy.event,
  saveState = Hierarchy.saveState, testState = Hierarchy.testState,
  destroy = Hierarchy.destroy,
}))

-- The plugin's functions of the node hierarchy, which init.lua registers as the other parts' (DESIGN 13.1).
return {
  functions = {
    renameNode = { sig = "void()", doc = "Rename the selected node, state or animation in its place", fn = function()
      local diagram = nodeview.focusedDiagram()
      if diagram then
        diagram:renameChosen()
        return
      end
      local chosen = project.chosen()
      -- the row of a node that the panel's own file holds, and not one of the running game's tree
      if focused and not shared.running and #chosen.paths == 1 and chosen.file == focused.file then
        focused:rename(chosen.file, chosen.paths[1])
      end
    end },
  },
}
