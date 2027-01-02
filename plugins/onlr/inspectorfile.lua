-- Inspector node-file subject (DESIGN 13.4, 13.5): node fields, tags, an instance's banner, component cards, needs/conflicts and Add component.

local ecs = require("ecs")
local ui = require("ui")
local fs = require("fs")
local project = require("project")
local edits = require("projectedits")
local services = require("services")
local nodeview = require("nodeview")
local console = require("console")
local shared = require("shared")
local fields = require("fields")
local format = require("format")
local runners = require("runners")
local tags = require("tags")
local applybase = require("applybase")
local instanceChanges = require("changes")
local rows = require("inspectorrows")
local anchors = require("anchors")
local setby = require("setby")
local drawn = require("drawn")
local scripttemplates = require("scripttemplates")

local STYLES = ui.styles()
local FIELDS, differs = rows.FIELDS, rows.differs
local typeHeading, typeTooltip, needsIt, openType = rows.typeHeading, rows.typeTooltip, rows.needsIt, rows.openType
local common, property, disable, inSlot = rows.common, rows.property, rows.disable, rows.inSlot
local number, pairNumber, labelled, inDegrees, matchesWhen = rows.number, rows.pairNumber, rows.labelled, rows.inDegrees, rows.matchesWhen
local settleAngles, text, lockOf = rows.settleAngles, rows.text, rows.lockOf
local shortLabel, matchPair = rows.shortLabel, rows.matchPair

-- The values that Copy Values kept, with their component's type, for Paste Values.
---@type { type: string, values: table }?
local copied

-- the order of a node's components, as a change of an instance
local ORDER = { label = "Component order", fields = { "componentOrder" } }

local inspectorfile = {}

-- Add component, at the inspector's end: a button that opens a core menu of the types that the nodes lack (DESIGN 13.4), with a
-- submenu for where each comes from, Engine, Packages › bump and My components, and its folders as submenus of their own, as
-- My components › enemies; typing searches every submenu, as every core menu does (OpenECS DESIGN 6.8).
local function addComponent(self, out, key, file, paths, offered, conflictsMap)
  local id = key .. ":addComponent"
  -- a script or an ira-script of its own, named by what is typed into the menu's search, made and added, then opened where it is edited
  local function make(kind, template)
    return function()
      local path, why = project.newComponent(kind, ecs.menu.search(), file, paths, template)
      if path then
        shared.openFile(path)
      else
        ecs.log.warn(why)
      end
      self.panel:redraw()
    end
  end
  out[#out + 1] = ui.button("Add component", { id = id, stretch = true, tooltip = "Add a component to selected nodes",
    onClick = function()
      -- the types of packages that the project lacks too, which bring their package (DESIGN 11.2)
      local entries = shared.componentMenu(offered, function(name, package)
        if package then
          project.addPackageComponent(file, paths, name, package)
        else
          services.addComponent(file, paths, name)
        end
        self.panel:redraw()
      end, conflictsMap, project.missingPackageTypes())
      -- from the project's own templates when it has some (DESIGN 13.7)
      local templates = scripttemplates.list()
      for i, template in ipairs(templates) do
        templates[i] = { label = ("New Lua script: %s"):format(template.label), named = true, onClick = make("script", template.path),
          tooltip = ("Make a script in components/ from %s, named as you type, and add it"):format(template.path or "an empty one") }
      end
      table.insert(entries, 1, templates[1] and { label = "New Lua script", entries = templates } or { label = "New Lua script", named = true,
        onClick = make("script"), tooltip = "Make a script in components/, named as you type, and add it" })
      table.insert(entries, 2, { label = "New ira-script", named = true, onClick = make("graph"),
        tooltip = "Make an ira-script in ira-scripts/, named as you type, and add it" })
      table.insert(entries, 3, { line = true })
      self.panel:openMenu(entries)
    end })
end

-- The button that opens an instance's base, dimmed while the file is not there, as a reference's Open is (fields.openButton).
local function openBase(base)
  local exists = fs.info(project.folder() .. base) ~= nil
  return ui.button("Open base", { id = "openBase", disabled = not exists, tooltip = exists and "Open base node file" or "Missing file: " .. base,
    onClick = function()
      nodeview.openFile(base)
    end })
end

function inspectorfile.build(self, out)
  local lock = self.lock
  local file = lock and lock.file or shared.file()
  local chosenPaths = lock and lock.paths or project.chosen().paths
  if lock and (project.folder() == "" or not fs.info(project.folder() .. lock.file)) then
    out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
      ui.text("Locked node file no longer exists.", { style = STYLES.note, grow = 1, wrap = true }), self:lockToggle(file, chosenPaths),
    })
    return
  end
  if not file or #chosenPaths == 0 then
    out[#out + 1] = project.folder() == "" and fields.noProject() or fields.empty("No node selected.")
    return
  end
  local tree = project.tree(file)
  local nodes, paths = {}, {}
  for _, path in ipairs(chosenPaths) do
    if tree.index[path] then
      nodes[#nodes + 1] = tree.index[path]
      paths[#paths + 1] = path
    end
  end
  if #nodes == 0 then
    out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
      ui.text(tree.error or (lock and "Locked nodes no longer exist." or "No node selected."), { style = STYLES.note, wrap = true, grow = 1 }),
      lock and self:lockToggle(file, chosenPaths) or nil,
    })
    return
  end
  local first = nodes[1]

  out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
    ui.text(#nodes == 1 and (first.name or "(no name)") or (#nodes .. " nodes"), { style = STYLES.title, grow = 1 }),
    self:lockToggle(file, paths),
  })
  if lock and file ~= shared.file() then
    out[#out + 1] = ui.text("Of " .. file, { style = STYLES.note })
  end
  -- the instance that a change of the node is a change of, with one node chosen, and how many others follow its base (DESIGN 13.5)
  local instance, reached = #nodes == 1 and applybase.info(file, first.path) or nil, nil
  local function reach()
    reached = reached or instance and instance.reach() or ""
    return reached
  end
  if #nodes == 1 and (instance or first.instanceOf) then
    local base = instance and instance.base or first.instanceOf --[[@as string]]
    local function banner(of, inside)
      if instance and not instance.isRoot then
        return first.instanceOf and ("Instance of %s, in %s"):format(of, inside) or "Part of " .. inside
      end
      return "Instance of " .. inside
    end
    out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
      ui.text(banner((first.instanceOf or ""):match("[^/]*$"), base:match("[^/]*$")), { style = STYLES.note, grow = 1, width = 0,
        tooltip = banner(first.instanceOf, base) }),
      instance and instanceChanges.button(self, file, first.path) or false,
      openBase(first.instanceOf or base),
    })
  end
  local said = {} -- several instances of one file that does not load have one error
  for _, node in ipairs(nodes) do
    for _, message in ipairs(node.errors) do
      if not said[message] then
        said[message] = true
        out[#out + 1] = ui.notice("error", message)
      end
    end
  end
  -- An instance whose base does not load shows no values, as the base's are not known, and none of them can change (DESIGN 13.6): the rows are the
  -- other nodes'.
  local whole, wholePaths = {}, {}
  for i, node in ipairs(nodes) do
    if not node.broken then
      whole[#whole + 1], wholePaths[#wholePaths + 1] = node, paths[i]
    end
  end
  local broken = #nodes - #whole
  if broken > 0 then
    out[#out + 1] = ui.notice("info", #nodes == 1 and "Its values show again once its base loads."
      or ("%d of these nodes %s no values until %s base loads."):format(broken, broken == 1 and "shows" or "show", broken == 1 and "its" or "their"))
  end
  nodes, paths, first = whole, wholePaths, whole[1]
  if not first then
    return
  end
  ---@type onlr.editor.Subject
  local subject = { file = file, paths = paths, nodes = nodes, tree = tree }
  self.showing = { file = file, paths = paths }
  local key = table.concat(paths, ",")
  -- A change of an instance that names no node is marked, and can be cleared (DESIGN 13.6).
  if #nodes == 1 and first.holder and first.path == first.holder.id then
    for _, unused in ipairs(tree.unused[first.path] or {}) do
      out[#out + 1] = ui.notice("error", ("A change of this instance names a missing node, %s."):format(unused), nil, {
        ui.button("Clear", { id = "unused:" .. unused, tooltip = "Remove the change", onClick = function()
          project.dropChange(file, first.path, unused)
        end }),
      })
    end
  end

  -- the mark of a row of which an instance changes a value: apply it to the base, and revert it to the base's (DESIGN 13.5)
  local function inRow(buttons)
    return #buttons == 1 and buttons[1] or ui.row({ gap = 2, align = "center" }, buttons)
  end
  local function fieldMark(names, title)
    local changed = {}
    for _, name in ipairs(names) do
      for _, node in ipairs(nodes) do
        if node.changed[name] then
          changed[#changed + 1] = name
          break
        end
      end
    end
    return changed[1] and inRow(instanceChanges.mark(file, paths, { path = first.path, label = title, fields = changed }, key .. ":" .. names[1], reach)) or nil
  end
  -- Escape ends a drag without a change, so the handles and the preview show the file's values again (DESIGN 13.4)
  function subject.cancel()
    nodeview.showValues(nil)
    runners.dropChanges(file)
  end
  -- A live value, which a drag gives, goes to the preview alone, for each chosen node; the release's goes into the file and the history
  -- (DESIGN 13.4).
  local function setField(field)
    return function(value, live)
      if live then
        for _, path in ipairs(paths) do
          runners.change(file, path, { [field] = value })
        end
      else
        local _, why = services.setField(file, paths, field, value)
        if why then
          console.add(why, "warn", nil, "onlr")
        end
      end
    end
  end

  -- the node's own fields are a card, as each component is
  local own = {}
  -- a field's row, with its lock at its start, as a property's (DESIGN 13.4); a value that differs from its default shows its name in
  -- the accent and a reset, as a component's property does, unless an instance's mark is there or the nodes differ
  local function ownRow(field, title, control, value, default)
    local names = type(field) == "table" and field or { field }
    local values = type(field) == "table" and value or { value }
    local defaults = type(field) == "table" and default or { default }
    local rowLock = lockOf(key .. ":" .. names[1], file, paths, field)
    if rowLock.on then
      disable(control)
    end
    local mark = fieldMark(names, title)
    local moved = false -- from its default
    for i in ipairs(names) do
      moved = moved or (defaults[i] ~= nil and not differs(values[i]) and values[i] ~= defaults[i])
    end
    local reset = not mark and not rowLock.on and moved and fields.reset(key .. ":" .. names[1], "Reset: back to the default", function()
      local changes = {}
      for _, path in ipairs(paths) do
        changes[path] = {}
        for i, name in ipairs(names) do
          changes[path][name] = defaults[i]
        end
      end
      project.setFields(file, changes, "Reset " .. title)
    end)
    local inBase = false
    for _, other in ipairs(nodes) do
      if not other.own then
        inBase = true
        break
      end
    end
    local highlight = mark ~= nil or (not inBase and reset ~= false)
    own[#own + 1] = property(highlight and { { text = title, color = "accent" } } or title, nil, {
      rowLock.element, control, inSlot(mark, "end", rowLock), reset or false,
    })
  end
  local active = common(nodes, function(n)
    return n.active
  end)
  ownRow("active", "Active", rows.toggle(active, { id = key .. ":active", tooltip = "Enable or disable this node", onChange = setField("active") }), active, true)
  ownRow("name", "Name", text(key .. ":name", common(nodes, function(n)
    return n.name
  end), setField("name")))
  -- the tags change on each node beside its others, as one change of all the chosen nodes (DESIGN 13.4)
  ownRow("tags", "Tags", tags.control(self.panel, key .. ":tags", nodes, function(tag, on)
    local changes = {}
    for _, node in ipairs(nodes) do
      changes[node.path] = { tags = tags.with(node, tag, on) }
    end
    project.setFields(file, changes, (on and "Add tag " or "Remove tag ") .. tag)
    self.panel:redraw()
  end))
  for _, row in ipairs(FIELDS) do
    local names, stored, defaults, parts = {}, {}, {}, {}
    local isScale = row[1] == "Scale"
    local scaleLinkKey, scaleLinked
    if isScale then
      scaleLinkKey = file .. ":" .. key .. ":scale"
      local sx = common(nodes, function(n)
        return n.sclX
      end)
      local sy = common(nodes, function(n)
        return n.sclY
      end)
      scaleLinked = self.links[scaleLinkKey]
      if scaleLinked == nil then
        scaleLinked = not differs(sx) and sx == sy
      end
    end
    for i = 2, #row do
      local name = row[i][1]
      local value = common(nodes, function(n)
        return n[name]
      end)
      local set, decl = setField(name), nil
      if isScale and scaleLinked then
        set = function(n, live)
          if live then
            for _, node in ipairs(nodes) do
              local oldA = name == "sclX" and (node.sclX or 1) or (node.sclY or 1)
              local oldB = name == "sclX" and (node.sclY or 1) or (node.sclX or 1)
              local partner = fields.scalePartner(oldA, oldB, n)
              runners.change(file, node.path, name == "sclX" and { sclX = n, sclY = partner } or { sclX = partner, sclY = n })
            end
          else
            local changes = {}
            for _, node in ipairs(nodes) do
              local oldA = name == "sclX" and (node.sclX or 1) or (node.sclY or 1)
              local oldB = name == "sclX" and (node.sclY or 1) or (node.sclX or 1)
              local partner = fields.scalePartner(oldA, oldB, n)
              changes[node.path] = name == "sclX" and { sclX = n, sclY = partner } or { sclX = partner, sclY = n }
            end
            project.setFields(file, changes, "Set Scale")
          end
        end
      end
      names[#names + 1], stored[#stored + 1], defaults[#defaults + 1] = name, value, row[i][2]
      if name == "rot" then
        decl, value, set = inDegrees({ kind = "number" }, value, set)
      end
      local control = number(subject, key .. ":" .. name, value, set, decl)
      parts[#parts + 1] = row[i][3] and labelled(row[i][3], anchors.describe(nodes, name) or row[i][4], control) or control
    end
    if isScale then
      parts[#parts + 1] = fields.linkButton(key .. ":scaleLink", scaleLinked, function()
        self.links[scaleLinkKey] = not scaleLinked
        self.panel:redraw()
      end)
    end
    ownRow(names, row[1], #parts > 1 and ui.row({ gap = 4, grow = 1, align = "center" }, parts) or parts[1], stored, defaults)
  end
  out[#out + 1] = ui.column({ id = key .. ":own", gap = 6 }, own)
  -- The components that all of the chosen nodes have, in the first node's order (DESIGN 5).
  local types = {}
  for _, typeName in ipairs(project.ordered(first.components, first.componentOrder)) do
    local all = true
    for _, node in ipairs(nodes) do
      all = all and node.components[typeName] ~= nil
    end
    if all then
      types[#types + 1] = typeName
    end
  end
  local orderChanged = false
  for _, node in ipairs(nodes) do
    orderChanged = orderChanged or node.changed.componentOrder == true
  end
  local known = {}
  for _, name in ipairs(project.typeNames()) do
    known[name] = true
  end

  for at, typeName in ipairs(types) do
    local info = project.typeInfo(typeName)
    local folded = self.folded[typeName]
    local cid = key .. ":" .. typeName
    local function held(node, name, default)
      local value = node.components[typeName].values[name]
      if value == nil then
        return default
      end
      return value
    end
    -- another side of the nodes' anchors leaves each node where it is: its position changes in the same step
    local function setSide(name, side)
      local changes = {}
      for _, node in ipairs(nodes) do
        local placed = nodeview.placed(file, node.path)
        local field, position = anchors.kept(placed and placed.anchor, name, side)
        changes[node.path] = { fields = field and { [field] = position }, values = { [typeName] = { [name] = side } } }
      end
      project.setNodes(file, changes, "Change " .. name)
    end
    -- a setter gets a value for every node, or a function that gives each node's from its own, as a part of values that differ needs
    local function setProperty(name, default)
      return function(value, live)
        if live then
          for i, node in ipairs(nodes) do
            local shown = rows.valueFor(value, held(node, name, default))
            runners.change(file, node.path, nil, { [typeName] = { [name] = shown } })
            if i == 1 then
              nodeview.showValues(file, typeName, name, shown)
            end
          end
        else
          nodeview.showValues(nil)
          if typeName == "onlr.anchor" and (name == "align" or name == "valign") then
            setSide(name, value)
          elseif type(value) == "function" then
            edits.setProperty(file, paths, typeName, name, value)
          else
            local _, why = services.setProperty(file, paths, typeName, name, value)
            if why then
              console.add(why, "warn", nil, "onlr")
            end
          end
        end
      end
    end
    local function valueOf(name, default)
      return common(nodes, function(n)
        return held(n, name, default)
      end)
    end
    -- the mark of a row of one property or of a pair, or a heading's two buttons
    local function propertyMark(title, names, slot)
      local changed = {}
      for _, name in ipairs(names) do
        for _, node in ipairs(nodes) do
          local c = node.components[typeName]
          if not node.own and c.base and c.changed[name] then
            changed[#changed + 1] = name
            break
          end
        end
      end
      if not changed[1] then
        return nil
      end
      local buttons = instanceChanges.mark(file, paths, { path = first.path, label = typeName .. " " .. title, type = typeName, names = changed },
        cid .. ":" .. names[1], reach, slot)
      return slot and buttons or inRow(buttons)
    end

    -- A component is a section on a card, which the user folds, and whose menu removes it; Enabled, Needs, Needed by, and Open sit in
    -- the heading row at its right, matching running-game mode (DESIGN 6.6, 13.4).
    local neededBy, seenNeeded = {}, {}
    for _, node in ipairs(nodes) do
      for _, other in ipairs(project.neededBy(node, typeName, file)) do
        if not seenNeeded[other] then
          seenNeeded[other] = true
          neededBy[#neededBy + 1] = other
        end
      end
    end
    table.sort(neededBy)
    local enabled = valueOf("enabled", true)
    local body = {}
    local needLines, needTargets, needSeverity = {}, {}, nil
    local function jumpTo(name)
      self.folded[name], self.reveal = nil, key .. ":" .. name
      self.panel:redraw()
    end
    -- one unified loop for all dependency scopes: "node", "above", and "tree" (DESIGN 6.6, 13.4)
    for _, entry in ipairs(project.componentNeeds(file, nodes, typeName)) do
      local names, where, label, lacking = entry.types, entry.where, entry.label, entry.lacking
      local firstType = names[1]
      local scope = where ~= "node" and (" (" .. where .. ")") or ""
      needLines[#needLines + 1] = label .. scope .. (#lacking > 0 and " (missing)" or "")
      for _, one in ipairs(names) do
        if first.components[one] then
          needTargets[#needTargets + 1] = one
        end
      end
      if #lacking > 0 then
        if where == "node" then
          needSeverity = "error"
          body[#body + 1] = ui.notice(entry.severity, entry.message,
            { id = cid .. ":need:" .. firstType }, {
            ui.button("Add", { id = cid .. ":addNeeds:" .. firstType, tooltip = "Add " .. firstType .. " to selected nodes", onClick = function()
              services.addComponent(file, lacking, firstType)
            end }),
          })
        elseif where == "tree" and tree.first then
          needSeverity = needSeverity or entry.severity
          local rootOnly = #lacking == 1 and lacking[1] == tree.first.path
          body[#body + 1] = ui.notice(entry.severity, entry.message,
            { id = cid .. ":tree:" .. firstType }, {
            ui.button(rootOnly and "Add" or "Add on root", { id = cid .. ":addTree:" .. firstType,
              tooltip = ("Add %s to %s"):format(firstType, tree.first.name or "the root node"),
              onClick = function()
                services.addComponent(file, { tree.first.path }, firstType)
              end }),
          })
        elseif where == "above" and tree.first then
          needSeverity = needSeverity or entry.severity
          local nonRoot = false
          for _, pth in ipairs(lacking) do
            if pth ~= tree.first.path then
              nonRoot = true
              break
            end
          end
          local buttons = {}
          if nonRoot then
            buttons[#buttons + 1] = ui.button("Add here", { id = cid .. ":addHere:" .. firstType,
              tooltip = ("Add %s to selected nodes"):format(firstType),
              onClick = function()
                services.addComponent(file, lacking, firstType)
              end })
            buttons[#buttons + 1] = ui.button("Add on root", { id = cid .. ":addRoot:" .. firstType,
              tooltip = ("Add %s to %s"):format(firstType, tree.first.name or "the root node"),
              onClick = function()
                services.addComponent(file, { tree.first.path }, firstType)
              end })
          else
            buttons[#buttons + 1] = ui.button("Add", { id = cid .. ":addHere:" .. firstType,
              tooltip = ("Add %s to %s"):format(firstType, tree.first.name or "the root node"),
              onClick = function()
                services.addComponent(file, { tree.first.path }, firstType)
              end })
          end
          body[#body + 1] = ui.notice(entry.severity, entry.message,
            { id = cid .. ":above:" .. firstType }, buttons)
        end
      end
    end
    local function headerIcon(id, icon, color, tip, targets)
      return ui.button({ ui.icon(icon, { color = color }) }, {
        id = id, slot = "heading", tooltip = tip,
        onClick = function()
          if #targets == 1 then
            jumpTo(targets[1])
          elseif #targets > 1 then
            local entries = {}
            for _, target in ipairs(targets) do
              entries[#entries + 1] = { label = target, onClick = function() jumpTo(target) end }
            end
            self.panel:openMenu(entries)
          end
        end,
      })
    end
    local clashes, seenClash = {}, {}
    for _, node in ipairs(nodes) do
      for _, other in ipairs(project.conflictsOf(node, typeName)) do
        if not seenClash[other] then
          seenClash[other] = true
          clashes[#clashes + 1] = other
        end
      end
    end
    if #clashes > 0 then
      table.sort(clashes)
      body[#body + 1] = ui.notice("warning", ("Conflicts with %s on this node."):format(table.concat(clashes, ", ")), { id = cid .. ":conflicts" })
    end
    local declared = {}
    if not known[typeName] then
      -- A type that the editor does not find shows as the node file writes it, and its values can be given to another.
      body[#body + 1] = ui.notice("error", "Component type not found in project; existing values preserved.")
      -- the types to give them to, as a menu of the types by where each comes from, as Add component's (DESIGN 13.4)
      body[#body + 1] = ui.button("Give values to…", { id = cid .. ":give", stretch = true, tooltip = "Reassign stored values to another component type",
        onClick = function()
          self.panel:openMenu(shared.componentMenu(project.typeNames(), function(name)
            project.giveValues(file, paths, typeName, name)
          end))
        end })
    elseif info and info.error then
      body[#body + 1] = ui.notice("error", tostring(info.error))
    elseif not info then
      body[#body + 1] = ui.notice("warning", "Preview link is stopped; property types are unavailable.")
    elseif runners.down and not project.typeAnswered(typeName) then
      -- the last answer, kept while the preview answers again (DESIGN 12.5); only a preview that is down says so, as one that starts
      -- again answers within a moment
      body[#body + 1] = ui.notice("warning", "Preview link is stopped; property definitions may be outdated.")
    end
    -- A property with when shows only while the properties that it names satisfy its conditions (DESIGN 6.2); with chosen nodes
    -- of other values, it shows.
    local defaults = {}
    for _, decl in ipairs(info and info.properties or {}) do
      defaults[decl.name] = decl.default
    end
    local function holds(conditions)
      return matchesWhen(conditions, function(other)
        return valueOf(other, defaults[other])
      end)
    end
    local props = info and info.properties or {}
    local compInBase = false
    for _, node in ipairs(nodes) do
      local c = node.components[typeName]
      if c and c.base ~= nil then
        compInBase = true
        break
      end
    end
    local wasInBase = self.inBase
    self.inBase = compInBase
    local i = 1
    while i <= #props do
      local decl = props[i]
      local nextDecl = props[i + 1]
      local opts = decl.options or {}
      local nextOpts = nextDecl and nextDecl.options or {}
      local spec = matchPair(decl, nextDecl, holds)
      if spec then
        local aName, bName = decl.name, nextDecl.name
        declared[aName] = true
        declared[bName] = true
        local aVal = valueOf(aName, decl.default)
        local bVal = valueOf(bName, nextDecl.default)
        local pairLock = lockOf(cid .. ":" .. aName, file, paths, { typeName .. "." .. aName, typeName .. "." .. bName })
        local linkKey = file .. ":" .. cid .. ":" .. spec.label
        local linked = spec.link and self.links[linkKey] == true
        local function setPair(changedName)
          local otherName = changedName == aName and bName or aName
          local changedDecl = changedName == aName and decl or nextDecl
          local otherDecl = changedName == aName and nextDecl or decl
          local otherOpts = otherDecl.options or {}
          local otherMin = type(otherOpts.min) == "number" and otherOpts.min or nil
          local otherInt = otherDecl.kind == "integer"
          return function(newA, live)
            if not linked then
              setProperty(changedName)(newA, live)
              return
            end
            -- the other number of each node follows by that node's own ratio, as its scale's does
            local changes = {}
            for _, node in ipairs(nodes) do
              local oldA, oldB = held(node, changedName, changedDecl.default), held(node, otherName, otherDecl.default)
              local both = { [typeName] = { [changedName] = newA, [otherName] = fields.scalePartner(oldA, oldB, newA, otherMin, otherInt) } }
              changes[node.path] = { values = both }
              if live then
                runners.change(file, node.path, nil, both)
              end
            end
            if live then
              nodeview.showValues(file, typeName, changedName, newA)
            else
              nodeview.showValues(nil)
              project.setNodes(file, changes, "Set " .. spec.label)
            end
          end
        end
        local function sized(name, value, of)
          local why = setby.why(nodes, typeName, name)
          if why then
            -- as large as the component that sets it makes it, where the node view shows it
            local placed = #paths == 1 and nodeview.placed(file, paths[1])
            value = placed and anchors.boxOf(placed)[name == "width" and 3 or 4] or value
          end
          local settled = settleAngles(of, holds)
          local control = pairNumber(subject, cid .. ":" .. name, value, setPair(name), settled)
          return labelled(shortLabel(name), why or (of.options or {}).description or format.words(name), why and rows.setElsewhere(control, why) or control)
        end
        local parts = { sized(aName, aVal, decl), sized(bName, bVal, nextDecl) }
        if spec.link then
          parts[#parts + 1] = fields.linkButton(cid .. ":" .. spec.label:lower() .. "Link", linked, function()
            self.links[linkKey] = not linked
            self.panel:redraw()
          end)
        end
        local control = ui.row({ gap = 4, grow = 1, align = "center" }, parts)
        if pairLock.on then
          disable(control)
        end
        local mark = propertyMark(spec.label, { aName, bName })
        local reset = false ---@type ui.Element|false
        local aDiffers = not differs(aVal) and decl.default ~= nil and not format.same(aVal, decl.default)
        local bDiffers = not differs(bVal) and nextDecl.default ~= nil and not format.same(bVal, nextDecl.default)
        if not mark and not pairLock.on and (aDiffers or bDiffers) then
          reset = fields.reset(cid .. ":" .. aName, "Reset: back to the type's default", function()
            if decl.default ~= nil and nextDecl.default ~= nil then
              project.setValues(file, paths, typeName, { [aName] = decl.default, [bName] = nextDecl.default }, "Reset " .. spec.label)
            else
              if aDiffers then
                setProperty(aName)(format.copy(decl.default))
              end
              if bDiffers then
                setProperty(bName)(format.copy(nextDecl.default))
              end
            end
          end)
        end
        local description = opts.description or nextOpts.description
        local highlight = mark ~= nil or (not compInBase and reset ~= false)
        body[#body + 1] = property(highlight and { { text = spec.label, color = "accent" } } or spec.label, description, {
          pairLock.element, control, inSlot(mark, "end", pairLock), reset or false,
        })
        i = i + 2
      else
        declared[decl.name] = true
        if holds(opts.when or {}) then
          local settled = settleAngles(decl, holds) --[[@as table]]
          local propLockKey = typeName .. "." .. decl.name
          local isContainer = settled.kind == "group" or settled.kind == "list"
          rows.rows(self, subject, body, cid .. ":" .. decl.name, settled, valueOf(decl.name, decl.default),
            setProperty(decl.name, decl.default), nil, propertyMark(format.words(decl.name), { decl.name }), nil,
            lockOf(cid .. ":" .. decl.name, file, paths, propLockKey, isContainer and propLockKey or nil), propLockKey)
        end
        i = i + 1
      end
    end
    self.inBase = wasInBase
    -- Values of properties that the type does not declare, as the node file writes them.
    local extra = {}
    for _, node in ipairs(nodes) do
      for name in pairs(node.components[typeName].values) do
        -- where the States workspace's boxes stand is the diagram's own (DESIGN 13.13)
        if not declared[name] and name ~= "enabled" and not (typeName == drawn.STATES and name == "places") then
          extra[name] = true
        end
      end
    end
    local names = {}
    for name in pairs(extra) do
      names[#names + 1] = name
    end
    table.sort(names)
    local targets = {}
    for _, decl in ipairs(info and info.properties or {}) do
      targets[#targets + 1] = decl.name
    end
    for _, name in ipairs(names) do
      local value = valueOf(name)
      local shown = differs(value) and "" or type(value) == "table" and "(a table)" or tostring(value)
      body[#body + 1] = property(name, nil, {
        ui.text(shown, { grow = 1, color = info and info.properties and "error" or nil }),
        (#targets > 0 and ui.dropdown(0, targets, { id = cid .. ":give:" .. name, slot = "end", tooltip = "Assign value to a property", onChange = function(choice)
          project.giveValues(file, paths, typeName, typeName, name, targets[choice])
        end })) --[[@as ui.Element]],
      })
    end
    local headingControls = {}
    local added = instance ~= nil and first.components[typeName].base == nil
    if added then
      local compLocked = rows.hasLockedAtOrInside(file, { first.path }, typeName) and "Locked in Inspector" or nil
      headingControls[1] = instanceChanges.applyButton(file, { path = first.path, label = typeName, type = typeName }, cid .. ":applyComp", reach(),
        { slot = "heading", color = "accent", locked = compLocked })
    end
    if #neededBy > 0 then
      headingControls[#headingControls + 1] = headerIcon(cid .. ":neededBy", "onlr.neededBy", "textDim", "Needed by: " .. table.concat(neededBy, ", "), neededBy)
    end
    if #needLines > 0 then
      headingControls[#headingControls + 1] = headerIcon(cid .. ":needs", "onlr.needs", needSeverity or "textDim", "Needs: " .. table.concat(needLines, ", "), needTargets)
    end
    -- a state machine opens in the States workspace, which draws it (DESIGN 13.13)
    if typeName == drawn.STATES and #paths == 1 then
      headingControls[#headingControls + 1] = ui.button({ ui.icon("onlr.states") }, { id = cid .. ":states", slot = "heading",
        tooltip = "Show the states in the States workspace", onClick = function()
          require("statespanel").open(file, paths[1])
        end })
    end
    -- and a sheet's animations in the Animation workspace (DESIGN 13.14)
    if typeName == drawn.ANIMATION and #paths == 1 then
      headingControls[#headingControls + 1] = ui.button({ ui.icon("onlr.animations") }, { id = cid .. ":openAnimations", slot = "heading",
        tooltip = "Show the frames in the Animation workspace", onClick = function()
          require("animationpanels").open(file, paths[1])
        end })
    end
    -- and a sound, or the volumes of the kinds of sound, in the Sound workspace (DESIGN 13.17)
    if (typeName == drawn.SOUND or typeName == drawn.MIXER) and #paths == 1 then
      headingControls[#headingControls + 1] = ui.button({ ui.icon("onlr.sound") }, { id = cid .. ":openSound", slot = "heading",
        tooltip = typeName == drawn.SOUND and "Show the wave in the Sound workspace" or "Show the faders in the Sound workspace", onClick = function()
          require("soundpanels").open(file, paths[1])
        end })
    end
    local openBtn = openType(cid, typeName)
    if openBtn then
      headingControls[#headingControls + 1] = openBtn
    end
    for _, button in ipairs(propertyMark("Enabled", { "enabled" }, "heading") or {}) do
      headingControls[#headingControls + 1] = button
    end
    headingControls[#headingControls + 1] = rows.toggle(enabled, { id = cid .. ":enabled", slot = "heading", disabled = enabled == true and #neededBy > 0,
      tooltip = enabled == true and #neededBy > 0 and needsIt(neededBy) or "Enable or disable this component", onChange = setProperty("enabled") })
    for hi = #headingControls, 1, -1 do
      table.insert(body, 1, headingControls[hi])
    end
    -- a component of the same nodes whose drag over this one would move it: not where it is already
    local function movesHere(dragged, where)
      return type(dragged) == "table" and dragged.file == file and dragged.nodes == key and dragged.type ~= typeName
        and dragged.type ~= types[where == "before" and at - 1 or at + 1]
    end
    out[#out + 1] = ui.section(typeHeading(typeName), { id = cid, open = not folded,
      tooltip = typeTooltip(typeName),
      -- a drag of the heading moves the component among the others, as the menu's Move up and Move down do
      onDrag = #types > 1 and function()
        return "onlr.component", { file = file, nodes = key, type = typeName }
      end or nil,
      dropBeside = true,
      onDragOver = function(dataType, value, _, _, where)
        local moves = dataType == "onlr.component" and movesHere(value, where)
        local refusal = moves and project.moveRefusal(file, paths, value.type, where, typeName) or nil
        return moves and not refusal, refusal
      end,
      onDrop = function(_, value, _, _, where)
        project.moveComponent(file, paths, value.type, where, typeName)
      end,
      onChange = function(open)
        self.folded[typeName] = not open or nil
        self.panel:redraw()
      end,
      onMenu = function()
        -- the type's file opens from the heading's Open button, so the menu holds only what no button shows (DESIGN 13.4)
        -- The order is the one that the components run in (DESIGN 5), so one that another needs stays above it.
        local function move(label, where, other)
          local refusal = other and project.moveRefusal(file, paths, typeName, where, other) or nil
          return { label = label, enabled = other ~= nil and not refusal, tooltip = refusal, onClick = function()
            project.moveComponent(file, paths, typeName, where, other)
          end }
        end
        local entries = {
          move("Move up", "before", types[at - 1]),
          move("Move down", "after", types[at + 1]),
          { label = "Revert order to base", enabled = orderChanged, onClick = function()
            project.revert(file, instanceChanges.ofEach(paths, ORDER), ORDER.label)
          end },
        }
        if instance then
          local order = instanceChanges.ofEach({ first.path }, ORDER)[1]
          local refusal = orderChanged and applybase.about(file, order) or nil
          entries[#entries + 1] = { label = "Apply order to base", enabled = orderChanged and not refusal, tooltip = refusal, onClick = function()
            applybase.apply(file, first.path, { order }, order.label)
          end }
          -- what the instance changes of the component, as its rows' buttons do for one value (DESIGN 13.5)
          local list = {}
          for _, row in ipairs(instanceChanges.of(file, first.path)) do
            list[#list + 1] = row.path == first.path and row.type == typeName and row or nil
          end
          local all, back = instanceChanges.all(file, first.path, list, typeName), instanceChanges.revertAll(file, first.path, list, typeName)
          entries[#entries + 1] = { line = true }
          entries[#entries + 1] = { label = added and "Add component to base" or "Apply to base", enabled = all.enabled, tooltip = all.tooltip, onClick = all.run }
          entries[#entries + 1] = { label = "Revert to base", enabled = not added and back.enabled, tooltip = back.tooltip, onClick = back.run }
        end
        entries[#entries + 1] = { line = true }
        -- Copy keeps the first chosen node's values of the component, which Paste gives to a component of the same type.
        entries[#entries + 1] = { label = "Copy values", enabled = #nodes == 1, onClick = function()
          copied = { type = typeName, values = format.copy(first.components[typeName].values) }
        end }
        entries[#entries + 1] = { label = "Paste values", enabled = copied ~= nil and copied.type == typeName, onClick = function()
          if copied then
            project.pasteValues(file, paths, typeName, copied.values)
          end
        end }
        entries[#entries + 1] = { line = true }
        entries[#entries + 1] = { label = "Remove component", enabled = #neededBy == 0,
          tooltip = #neededBy > 0 and needsIt(neededBy) or nil, onClick = function()
          local _, why = services.removeComponent(file, paths, typeName)
          if why then
            console.add(why, "warn", nil, "onlr")
          end
        end }
        self.panel:openMenu(entries)
      end }, body)
  end

  -- Adding a component offers the project's types that at least one selected node lacks (DESIGN 13.4).
  local offered, conflictsMap = {}, {}
  for _, name in ipairs(project.typeNames()) do
    local anyLacks = false
    for _, node in ipairs(nodes) do
      if not node.components[name] then
        anyLacks = true
        break
      end
    end
    if anyLacks then
      offered[#offered + 1] = name
      local clashes, seen = {}, {}
      for _, node in ipairs(nodes) do
        for _, other in ipairs(project.conflictsOf(node, name)) do
          if not seen[other] then
            seen[other] = true
            clashes[#clashes + 1] = other
          end
        end
      end
      if #clashes > 0 then
        table.sort(clashes)
        conflictsMap[name] = clashes
      end
    end
  end
  addComponent(self, out, key, file, paths, offered, conflictsMap)
end

return inspectorfile
