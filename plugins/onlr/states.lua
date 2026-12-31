-- The States panel (DESIGN 13.13): the state machine of the chosen node, drawn with ui's board, a box for each state and an arrow for each
-- event (OpenECS-std DESIGN 5, Boards). A machine is a component of a type that declares editorStates (DESIGN 6.5), and the diagram changes its
-- values as the inspector does, so each change is one of the project's history. While the game plays, the state that the running machine is in
-- is lit, and a click on an arrow fires its event. The states and the arrows as data are in statesmodel.lua.

local ecs = require("ecs")
local ui = require("ui")
local fs = require("fs")
local project = require("project")
local format = require("format")
local runners = require("runners")
local console = require("console")
local shared = require("shared")
local fields = require("fields")
local rows = require("inspectorrows")
local nodeview = require("nodeview")
local services = require("services")
local model = require("statesmodel")

local STYLES = ui.styles()
local ANY = model.ANY
-- what a block's id has before its state's name, which an arrow's has not
local BOX = "state:"
-- the grid that a new box stands on, as far apart as a dragged block moves
local GRID = 16

---@class onlr.editor.States
---@field panel ecs.Panel
---@field file string? the node file, and the path of the node in it, whose machine it shows
---@field path string?
---@field chosen table<string, true> the chosen boxes' and arrows' ids
---@field placed table<string, { x: number, y: number }> where the boxes are, so an edit moves none but its own (statesmodel.lua)
---@field placedOf string? the machine that they are of
---@field naming { state: string, merge: string?, text: string? }? the state whose name is typed in its box
---@field asked table? what it asked of the running game last
---@field scale number
local States = {}
States.__index = States

local panels = {} ---@type table<ecs.Panel, onlr.editor.States>
local focused ---@type onlr.editor.States?
local asking ---@type onlr.editor.States? the panel whose machine the running game was asked for last, as it is asked for one
local made = 0 -- how many states were made here, so a new state and the name typed for it are one change

-- The first component of a node that is a state machine: its type's name, and what the preview answered of it.
---@param node onlr.editor.Node?
---@return string? typeName
---@return table? info
local function machineOf(node)
  local names = {}
  for name in pairs(node and node.components or {}) do
    names[#names + 1] = name
  end
  table.sort(names)
  for _, name in ipairs(names) do
    local info = project.typeInfo(name)
    if info and info.states then
      return name, info
    end
  end
end

---@param file string?
---@param path string?
---@return onlr.editor.Node?
local function nodeAt(file, path)
  local tree = file and shared.isThere(file, "node") and project.tree(file)
  return tree and tree.index and tree.index[path] or nil
end

function States.create(panel, saved)
  local self = setmetatable({ panel = panel, chosen = {}, placed = {}, scale = 1 }, States)
  if type(saved) == "table" and type(saved.file) == "string" and type(saved.path) == "string" then
    self.file, self.path = saved.file, saved.path
  end
  panels[panel] = self
  self:follow()
  return self
end

---Shows the machine of a node.
---@param file string?
---@param path string?
function States:show(file, path)
  if self.file ~= file or self.path ~= path then
    self.file, self.path = file, path
    self.chosen, self.naming = {}, nil
    ui.fit(self.panel, "board", nil)
  end
  self.panel:redraw()
end

-- Follows the chosen node, or while the game plays, the running node that the user chose: the first of the chosen nodes that has a machine. No
-- chosen node leaves the panel as it is.
function States:follow()
  if shared.running and shared.runningNode then
    local running = runners.running.machine
    if running and running.node == shared.runningNode and not running.same and running.file then
      self:show(running.file, running.path)
    end
    return
  end
  local chosen = project.chosen()
  if not chosen.file or #chosen.paths == 0 then
    return
  end
  local path = chosen.paths[1]
  for i = #chosen.paths, 1, -1 do
    path = machineOf(nodeAt(chosen.file, chosen.paths[i])) and chosen.paths[i] or path
  end
  self:show(chosen.file, path)
end

-- The machine that it shows, with its node and its type; nil when the node has none.
---@return onlr.editor.Machine? machine
---@return onlr.editor.Node? node
---@return string? typeName
function States:machine()
  local node = nodeAt(self.file, self.path)
  local typeName, info = machineOf(node)
  if not (node and typeName) then
    return nil, node
  end
  return model.read(node.components[typeName].values, info), node, typeName
end

-- The running machine that is made of the shown one, or nil.
---@return onlr.editor.RunningMachine?
function States:running()
  local machine = runners.running.playing and runners.running.machine or nil
  return machine and machine.node and machine.same and machine or nil
end

---Makes one change of the machine: its values that became others, as one record of the project's history.
---@param label string
---@param change fun(machine: onlr.editor.Machine)
---@param merge string? a key that joins changes, as of a new state and its name
---@return boolean
function States:change(label, change, merge)
  local machine, node, typeName = self:machine()
  if not (machine and node and typeName) then
    return false
  end
  local before, values = self:machine(), {}
  model.change(machine, self.placed, change)
  for _, name in ipairs({ "initial", "events", "places" }) do
    if not format.same(machine[name], assert(before)[name]) then
      values[name] = machine[name]
      if rows.hasLockedAtOrInside(self.file, { self.path }, typeName .. "." .. name) then
        console.add(("%s of %s is locked in the inspector, so the diagram does not change."):format(format.words(name), node.name), "warn", nil, "onlr")
        return false
      end
    end
  end
  return next(values) ~= nil and project.setValues(self.file, { self.path }, typeName, values, label, merge)
end

-- States

---Types a state's name in its box.
---@param state string
---@param merge string?
function States:rename(state, merge)
  if state ~= ANY then
    self.naming = { state = state, merge = merge }
    self.panel:redraw()
    ui.edit(self.panel, "name")
  end
end

-- Gives a state the name that was typed; false keeps typing, when the name cannot be.
---@param text string
---@return boolean?
function States:named(text)
  local naming = self.naming
  local name = model.stateName(text)
  if not naming or name == naming.state then
    self.naming = nil
    self.panel:redraw()
    return
  end
  if not name or not self:change("Rename State", function(m)
    model.renameState(m, naming.state, name)
  end, naming.merge) then
    return false
  end
  self.placed[name], self.placed[naming.state] = self.placed[naming.state], nil
  if self.chosen[BOX .. naming.state] then
    self.chosen = { [BOX .. name] = true }
  end
  self.naming = nil
  self.panel:redraw()
end

-- The place of a new box whose middle is about at a place of the board: its top left corner, on the grid.
---@param x number
---@param y number
---@return number x
---@return number y
local function boxAt(x, y)
  return math.floor((x - 40) / GRID + 0.5) * GRID, math.floor((y - 18) / GRID + 0.5) * GRID
end

-- The middle of the panel, as a place of the board.
function States:middle()
  local rect = ui.rect(self.panel, "board")
  if not rect then
    return 0, 0
  end
  return ui.boardPoint(self.panel, "board", rect.x + rect.width / 2, rect.y + rect.height / 2)
end

---Adds a state at a place of the board, whose name is typed next unless it is given; without a place, near the middle of the view.
---@param x number?
---@param y number?
---@param name string?
function States:addState(x, y, name)
  made = made + 1
  local left, top
  if x and y then
    left, top = boxAt(x, y)
  else
    local machine = self:machine()
    left, top = boxAt(self:middle())
    left, top = model.freePlace(self.placed, machine and model.arrows(machine) or {}, left, top)
  end
  local merge, state = "onlr.states" .. made, nil
  local added = self:change(name == ANY and "Add Any State" or "New State", function(m)
    state = model.addState(m, left, top, name)
  end, merge)
  if added and state then
    self.chosen = { [BOX .. state] = true }
    if not name then
      self:rename(state, merge)
    end
  elseif name and not state then
    console.add(("There is a state named %s already."):format(name), "warn", nil, "onlr")
  end
  self.panel:redraw()
end

-- Arrows

---The arrow of an id, as the diagram shows it now.
---@param machine onlr.editor.Machine
---@param id any
---@return onlr.editor.MachineArrow?
local function arrowOf(machine, id)
  for _, arrow in ipairs((model.arrows(machine))) do
    if arrow.id == id then
      return arrow
    end
  end
end

---A drag from a box's edge ended on a box, or beside them, where a new state comes: a list asks for the arrow's event, one that the machine has
---or a new one, whose name is what is typed.
---@param from string
---@param to string?
---@param x number
---@param y number
function States:connect(from, to, x, y)
  local machine = self:machine()
  if not machine then
    return
  elseif to == ANY then
    console.add("An event goes to one state, so no arrow ends at Any state.", "warn", nil, "onlr")
    return
  end
  local function choose(name)
    made = made + 1
    local merge, state = "onlr.states" .. made, to
    if not self:change("New Event", function(m)
      local left, top = boxAt(x, y)
      state = state or model.addState(m, left, top)
      model.connect(m, name, from, assert(state))
    end, merge) then
      return
    end
    self.chosen = { [("%s: %s > %s"):format(name, from, state)] = true }
    self.panel:redraw()
    if not to and state then
      self:rename(state, merge)
    end
  end
  local entries = { { label = "New event", named = true, tooltip = "Type the event's name, which scripts fire, then choose this", onClick = function()
    local name = ecs.menu.search():match("^%s*(.-)%s*$")
    choose(name ~= "" and name or model.freeEvent(machine))
  end } }
  for i, name in ipairs(model.eventNames(machine)) do
    entries[#entries + 1] = i == 1 and { line = true } or nil
    entries[#entries + 1] = { label = name, tooltip = "Fire this event from here too", onClick = function() choose(name) end }
  end
  self.panel:openMenu(entries)
end

-- Fires an arrow's event in the running game; false when it cannot be fired now.
---@param arrow onlr.editor.MachineArrow
---@param machine onlr.editor.Machine
---@return boolean
function States:fire(arrow, machine)
  local running = self:running()
  if running and not runners.running.halted and model.ready((model.arrows(machine)), running.state)[arrow.id] then
    runners.fire(running.node, arrow.name)
    return true
  end
  return false
end

-- Menus

---The menu of an arrow: its event's name, and which event it is.
---@param arrow onlr.editor.MachineArrow
---@param machine onlr.editor.Machine
function States:arrowMenu(arrow, machine)
  self:choose({ arrow.id })
  local count, others = 0, {}
  for _, other in ipairs((model.arrows(machine))) do
    count = count + (other.name == arrow.name and 1 or 0)
  end
  -- gives this arrow alone another event
  local function give(name)
    if name ~= "" and name ~= arrow.name then
      self:change("Change Event", function(m)
        model.disconnect(m, arrow.name, arrow.from, arrow.to)
        model.connect(m, name, arrow.from, arrow.to)
      end)
      self:choose({ ("%s: %s > %s"):format(name, arrow.from, arrow.to) })
    end
  end
  for _, name in ipairs(model.eventNames(machine)) do
    if name ~= arrow.name then
      others[#others + 1] = { label = name, onClick = function() give(name) end }
    end
  end
  local entries = {
    { label = "Rename to", named = true, onClick = function()
      local name = ecs.menu.search():match("^%s*(.-)%s*$")
      if name ~= "" and name ~= arrow.name then
        self:change("Rename Event", function(m)
          model.renameEvent(m, arrow.name, name)
        end)
        self:choose({ ("%s: %s > %s"):format(name, arrow.from, arrow.to) })
      end
    end, tooltip = count > 1 and ("Type the event's new name, then choose this; its %d arrows all take it"):format(count)
      or "Type the event's new name, then choose this" },
  }
  if count > 1 then
    entries[#entries + 1] = { label = "Rename this arrow to", named = true, tooltip = "Type an event's name, then choose this; the event's other arrows stay",
      onClick = function() give(ecs.menu.search():match("^%s*(.-)%s*$")) end }
  end
  if others[1] then
    entries[#entries + 1] = { label = "Use event", entries = others }
  end
  local running = self:running()
  if running then
    local ready = not runners.running.halted and model.ready((model.arrows(machine)), running.state)[arrow.id] == true
    entries[#entries + 1] = { line = true }
    entries[#entries + 1] = { label = "Fire", enabled = ready, tooltip = ready and "Fire the event in the running game, as a click does"
      or ("The game is in %s, where this arrow does not start"):format(tostring(running.state)), onClick = function() self:fire(arrow, machine) end }
  end
  entries[#entries + 1] = { line = true }
  entries[#entries + 1] = { label = "Delete", keys = "{onlr.deleteChosen}", onClick = function() self:deleteChosen() end }
  self.panel:openMenu(entries)
end

---@param state string
---@param machine onlr.editor.Machine
function States:stateMenu(state, machine)
  if not self.chosen[BOX .. state] then
    self:choose({ BOX .. state })
  end
  local entries = {}
  if state ~= ANY then
    entries = {
      { label = "Start here", enabled = state ~= machine.initial, tooltip = "Make this the state that the machine starts in", onClick = function()
        self:change("Change Initial State", function(m)
          m.initial = state
        end)
      end },
      { label = "Rename", keys = "{onlr.renameNode}", onClick = function() self:rename(state) end },
      { line = true },
    }
  end
  entries[#entries + 1] = { label = "Delete", keys = "{onlr.deleteChosen}", tooltip = "Delete the state and its arrows", onClick = function() self:deleteChosen() end }
  self.panel:openMenu(entries)
end

---The menu beside the boxes: a new state there, and where the boxes stand.
---@param x number a place of the board
---@param y number
---@param machine onlr.editor.Machine
function States:boardMenu(x, y, machine)
  local states, any = model.states(machine), false
  for _, state in ipairs(states) do
    any = any or state == ANY
  end
  self.panel:openMenu({
    -- what is typed names it; without a name, it is typed in the new box
    { label = "New state", named = true, tooltip = "Add a state here", onClick = function()
      self:addState(x, y, (model.stateName(ecs.menu.search() or "")))
    end },
    { label = "Any state", enabled = not any, tooltip = any and "The diagram has it already" or "Add a box whose events are fired from every state", onClick = function()
      self:addState(x, y, ANY)
    end },
    { line = true },
    { label = "Select all", keys = "{onlr.selectAll}", onClick = function() self:selectAll() end },
    { label = "Arrange", enabled = next(machine.places) ~= nil, tooltip = "Place every box anew, also those that you moved", onClick = function() self:arrange() end },
  })
end

-- What the keys and the menu Edit do, as they do in a graph (nodeview.lua)

function States:choose(ids)
  self.chosen = {}
  for _, id in ipairs(ids) do
    self.chosen[id] = true
  end
  self.panel:redraw()
end

---Deletes the chosen arrows, then the chosen states with theirs, as one change.
function States:deleteChosen()
  local machine = self:machine()
  local arrows, states = {}, {}
  for id in pairs(self.chosen) do
    local arrow = machine and arrowOf(machine, id)
    if arrow then
      arrows[#arrows + 1] = arrow
    elseif id:sub(1, #BOX) == BOX then
      states[#states + 1] = id:sub(#BOX + 1)
    end
  end
  if #arrows + #states == 0 then
    return
  end
  self:change(#states > 1 and "Delete States" or #states == 1 and "Delete State" or #arrows > 1 and "Delete Events" or "Delete Event", function(m)
    for _, arrow in ipairs(arrows) do
      model.disconnect(m, arrow.name, arrow.from, arrow.to)
    end
    for _, state in ipairs(states) do
      model.removeState(m, state)
    end
  end)
  self:choose({})
end

function States:selectAll()
  local machine, ids = self:machine(), {}
  for _, state in ipairs(machine and model.states(machine) or {}) do
    ids[#ids + 1] = BOX .. state
  end
  for _, arrow in ipairs(machine and model.arrows(machine) or {}) do
    ids[#ids + 1] = arrow.id
  end
  self:choose(ids)
end

-- A state is a name, so there is nothing to copy; the keys leave the nodes alone while the diagram has them.
function States:copyChosen() end
function States:paste() end
function States:duplicateChosen() end
function States:selectWithChildren() end

---Renames the chosen state, as F2 does a node in the hierarchy.
function States:renameChosen()
  local id = next(self.chosen)
  if id and next(self.chosen, id) == nil and id:sub(1, #BOX) == BOX then
    self:rename(id:sub(#BOX + 1))
  end
end

---Places every box anew, also those that the user moved.
function States:arrange()
  self:change("Arrange States", model.arrange)
  self.placed = {}
  self.panel:redraw()
  ui.fit(self.panel, "board", nil)
end

-- What it shows

-- The types that give a node a state machine: the project's, and those of the packages that it lacks, each with its package, whose files say it
-- as the engine reads it (DESIGN 6.5, 11.2).
---@return { name: string, package: string? }[]
local function machineTypes()
  local list = {}
  for _, name in ipairs(project.typeNames()) do
    local info = project.typeInfo(name)
    if info and info.states then
      list[#list + 1] = { name = name }
    end
  end
  for _, lacking in ipairs(#list == 0 and project.missingPackageTypes() or {}) do
    local text = fs.read(lacking.file)
    if text and text:find("%.editorStates%s*=%s*true") then
      list[#list + 1] = lacking
    end
  end
  return list
end

-- The panel without a machine: why there is none, and what gives the node one.
---@param node onlr.editor.Node?
---@return ui.Element
function States:nothing(node)
  if project.folder() == "" then
    return fields.noProject()
  elseif not node then
    return fields.empty("Choose a node with a state machine in the hierarchy.")
  end
  local types = machineTypes()
  local function add(each)
    if each.package then
      project.addPackageComponent(self.file, { self.path }, each.name, each.package)
    else
      services.addComponent(self.file, self.path, each.name)
    end
  end
  return fields.empty(("%s has no state machine."):format(node.name ~= "" and node.name or "The node"), types[1] and {
    label = "Add a state machine", id = "add",
    tooltip = types[2] and "Choose a component that is a state machine"
      or types[1].package and ("Add %s, which adds the %s package to the project"):format(types[1].name, types[1].package) or ("Add %s to the node"):format(types[1].name),
    onClick = function()
      if not types[2] then
        add(types[1])
        return
      end
      local entries = {}
      for i, each in ipairs(types) do
        entries[i] = { label = each.name, onClick = function() add(each) end }
      end
      self.panel:openMenu(entries)
    end,
  } or nil)
end

-- Asks the running game for the machine that is shown, or for the running node's that the user chose, when that changed.
function States:ask()
  local asked = runners.running.playing and self.shown and self.file
    and { node = shared.running and shared.runningNode or nil, file = self.file, path = self.path } or nil
  if format.same(asked or false, self.asked or false) then
    return
  end
  self.asked = asked
  if asked or asking == self then
    asking = asked and self or nil
    runners.askMachine(asked)
    -- another panel that is still seen asks again
    for _, other in pairs(asked and {} or panels) do
      if other ~= self and other.shown then
        other.asked = nil
        other.panel:redraw()
      end
    end
  end
end

-- An arrow that the running machine cannot take now is dimmed: the dimmed text's colour, a third as strong.
local function faint()
  local color = ecs.setting.get("ecs.colorTextDim")
  color = type(color) == "string" and color:match("^#%x%x%x%x%x%x")
  return color and color .. "55" or "textDim"
end

---@param machine onlr.editor.Machine
---@param states string[]
---@param running onlr.editor.RunningMachine?
---@return ui.Element[]
function States:boxes(machine, states, running)
  local boxes, there = {}, {}
  for _, state in ipairs(states) do
    there[state] = true
  end
  for i, state in ipairs(states) do
    local place, now = self.placed[state], running ~= nil and running.state == state
    local name
    if self.naming and self.naming.state == state then
      local typed = model.stateName(self.naming.text or state)
      local taken = typed ~= state and there[typed or ""]
      name = ui.field(self.naming.text or state, { id = "name", width = 120, selectTo = #state, onChange = function(text)
        self.naming.text = text
        self.panel:redraw()
      end, valid = typed ~= nil and not taken, tooltip = taken and ("There is a state named %s already"):format(typed) or nil, onSubmit = function(text)
        return self:named(text)
      end, onCancel = function()
        self.naming = nil
        self.panel:redraw()
      end })
    else
      name = ui.text(state == ANY and "Any state" or state, { color = now and "background" or state == ANY and "textDim" or nil })
    end
    boxes[i] = ui.block({ id = BOX .. state, x = place.x, y = place.y, padding = 10, background = now and "info" or nil,
      tooltip = now and "The running game is in this state" or state == machine.initial and "The machine starts here" or state == ANY and "Its events are fired from every state" or nil }, {
      ui.row({ gap = 6, align = "center" }, { state == machine.initial and ui.icon("play", { color = now and "background" or "accent" }) or false, name }),
    })
  end
  return boxes
end

function States:view(surface)
  self.scale = surface.scale
  self:ask()
  local machine, node, typeName = self:machine()
  self.panel.title = node and machine and ("States: " .. node.name) or "States"
  if not machine or not node then
    self.arrowIds, self.stateIds = {}, {}
    return ui.column({ id = "root", grow = 1, padding = 8 }, { self:nothing(node) })
  end
  local states, arrows, loose = model.states(machine), model.arrows(machine)
  -- the boxes that ONLR placed stay where they are as long as the panel shows the machine
  local key = self.file .. "\0" .. self.path .. "\0" .. typeName
  self.placed = model.places(machine, states, arrows, self.placedOf == key and self.placed or nil)
  self.placedOf = key
  local running = self:running()
  local ready, dimmed = running and model.ready(arrows, running.state), faint()
  local shown, selected, there = {}, {}, {}
  self.arrowIds, self.stateIds = {}, states
  for i, arrow in ipairs(arrows) do
    local last = running and running.event == arrow.name and running.to == arrow.to and (running.from == arrow.from or arrow.from == ANY)
    there[arrow.id], self.arrowIds[i] = true, arrow.id
    shown[i] = {
      id = arrow.id, from = BOX .. arrow.from, to = BOX .. arrow.to, label = arrow.name,
      color = arrow.hidden and "warning" or last and "info" or ready and (ready[arrow.id] and "text" or dimmed) or nil,
      tooltip = arrow.hidden and ("Never taken: a later %s leaves %s too"):format(arrow.name, arrow.from) or ready and ready[arrow.id] and "Click to fire it" or nil,
    }
  end
  for _, state in ipairs(states) do
    there[BOX .. state] = true
  end
  for id in pairs(self.chosen) do
    if there[id] then
      selected[#selected + 1] = id
    else
      self.chosen[id] = nil
    end
  end
  local board = ui.board({
    id = "board",
    grow = 1,
    selected = selected,
    arrows = shown,
    onConnect = function(from, to, x, y)
      self:connect(from:sub(#BOX + 1), to and to:sub(#BOX + 1), x, y)
    end,
    -- choosing is the graph panel's; while the game plays, a click on an arrow that starts at its state fires it
    onSelect = function(id, how, between)
      local arrow = id and how ~= "toggle" and how ~= "range" and arrowOf(machine, id)
      if arrow and self:fire(arrow, machine) then
        return
      elseif how == "toggle" then
        self.chosen[id] = not self.chosen[id] or nil
        self.panel:redraw()
      else
        self:choose(how == "range" and between or { id })
      end
    end,
    onMove = function(moved)
      local count = 0
      for id, place in pairs(moved) do
        count = count + 1
        self.placed[id:sub(#BOX + 1)] = { x = math.floor(place.x + 0.5), y = math.floor(place.y + 0.5) }
      end
      self:change(count == 1 and "Move State" or "Move States", function(m)
        for id in pairs(moved) do
          m.places[id:sub(#BOX + 1)] = self.placed[id:sub(#BOX + 1)]
        end
      end)
      self.panel:redraw()
    end,
    onOpen = function(id)
      local arrow = arrowOf(machine, id)
      if arrow and not self:running() then
        self:arrowMenu(arrow, machine)
      elseif not arrow then
        self:rename(id:sub(#BOX + 1))
      end
    end,
    onMenu = function(x, y, id)
      local arrow = id and arrowOf(machine, id)
      if arrow then
        self:arrowMenu(arrow, machine)
      elseif id then
        self:stateMenu(id:sub(#BOX + 1), machine)
      else
        local bx, by = ui.boardPoint(self.panel, "board", x, y)
        self:boardMenu(bx, by, machine)
      end
    end,
  }, self:boxes(machine, states, running))
  local now
  if runners.running.playing then
    now = running and ("%s is in %s. Click a bright arrow to fire its event."):format(running.name ~= "" and running.name or "The node", running.state)
      or "No node of the running game has this machine."
  end
  return ui.column({ id = "root", grow = 1 }, {
    ui.row({ padding = 4, gap = 8, align = "center" }, {
      now and ui.text(now, { grow = 1, color = running and "info" or "textDim" })
        or ui.text(arrows[1] and "Drag from a box's edge to another box to make an event." or "Drag from the box's edge to make an event and its state.", { grow = 1, style = STYLES.note }),
      ui.button("New state", { id = "new", tooltip = "Add a state; a right click on the diagram adds it there", onClick = function()
        self:addState()
      end }),
    }),
    loose[1] and ui.notice("warning", ("These events have no From or no To, so no arrow shows them: %s."):format(table.concat(loose, ", "))) or false,
    ui.separator(),
    board,
  })
end

function States:event(event)
  if event.type == "focused" then
    focused = self
  elseif event.type == "unfocused" then
    focused = focused ~= self and focused or nil
  elseif event.type == "shown" or event.type == "hidden" then
    self.shown = event.type == "shown"
    self:ask()
  elseif event.type == "keyDown" and event.key == "A" and event.shift and not event.ctrl and not event.alt then
    -- Shift+A adds to the middle of the view, as in a graph (DESIGN 13.9)
    if self:machine() then
      self:addState()
    end
    return true
  elseif event.type == "keyDown" and event.key == "A" and event.ctrl and not event.shift and not event.alt then
    self:selectAll()
    return true
  elseif event.type == "keyDown" and event.key == "F" and not event.ctrl and not event.alt then
    local ids = {}
    for id in pairs(self.chosen) do
      ids[#ids + 1] = id:sub(1, #BOX) == BOX and id or nil
    end
    ui.fit(self.panel, "board", #ids > 0 and ids or nil)
    return true
  end
end

function States:saveState()
  return { file = self.file, path = self.path }
end

-- what a test reads of the panel: its elements' rectangles, in layout units
function States:testState()
  local rects, chosen = {}, {}
  local function save(id)
    local r = ui.rect(self.panel, id)
    rects[id] = r and { x = r.x, y = r.y, width = r.width, height = r.height }
  end
  for _, id in ipairs({ "board", "new", "add", "name" }) do
    save(id)
  end
  for _, state in ipairs(self.stateIds or {}) do
    save(BOX .. state)
  end
  for _, id in ipairs(self.arrowIds or {}) do
    save(id)
  end
  for id in pairs(self.chosen) do
    chosen[#chosen + 1] = id
  end
  table.sort(chosen)
  local running = self:running()
  return { file = self.file, path = self.path, states = self.stateIds, arrows = self.arrowIds, chosen = chosen, rects = rects, placed = self.placed,
    naming = self.naming and self.naming.state, running = running and { state = running.state, event = running.event, name = running.name } }
end

function States:destroy()
  panels[self.panel] = nil
  if focused == self then
    focused = nil
  end
  self.shown = false
  self:ask()
end

ecs.panel.registerType(ui.panelType({
  name = "states",
  title = "States",
  category = "Graphs",
  open = "onlr.showStates",
  redrawOn = { "onlr.changed", "onlr.types", "onlr.saved", "onlr.settings", "onlr.opened", "onlr.closed", "onlr.state", "onlr.runningMachine" },
  stateVersion = 1,
  create = States.create,
  view = States.view,
  event = States.event,
  saveState = States.saveState,
  testState = States.testState,
  destroy = States.destroy,
}))

ecs.key.bind("onlr.states", "Delete", "onlr.deleteChosen")
ecs.key.bind("onlr.states", "Backspace", "onlr.deleteChosen")
ecs.key.bind("onlr.states", "F2", "onlr.renameNode")

-- The project's events

local function followAll()
  for _, self in pairs(panels) do
    self:follow()
    self.panel:redraw()
  end
end
for _, name in ipairs({ "onlr.chosen", "onlr.shown", "onlr.runningMachine" }) do
  ecs.event.subscribe(name, followAll)
end

ecs.event.subscribe("onlr.renamed", function(_, value)
  for _, self in pairs(panels) do
    if self.file == value.from or self.file and self.file:sub(1, #value.from + 1) == value.from .. "/" then
      self.file = value.to .. self.file:sub(#value.from + 1)
      self.panel:redraw()
    end
  end
end)

ecs.event.subscribe("onlr.closed", function()
  for _, self in pairs(panels) do
    self:show(nil, nil)
  end
end)

nodeview.useStates(function()
  return focused
end)

local part = {}

part.functions = {
  openStates = { sig = "void(string file, string path)", doc = "Show the state machine of a node in the States workspace", fn = function(file, path)
    part.open(file, path)
  end },
}

---Shows the machine of a node in the States workspace, where the node is chosen, so the inspector shows it beside the diagram.
---@param file string
---@param path string
function part.open(file, path)
  shared.switchWorkspace("States")
  shared.show("onlr.states")
  project.choose(file, { path })
end

return part
