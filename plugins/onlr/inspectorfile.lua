-- Inspector node-file subject (DESIGN 13.4, 13.5): node fields, tags, instance override banner, component cards, needs/conflicts and Add component.

local ecs = require("ecs")
local ui = require("ui")
local fs = require("fs")
local project = require("project")
local services = require("services")
local nodeview = require("nodeview")
local console = require("console")
local shared = require("shared")
local fields = require("fields")
local format = require("format")
local resolve = require("resolve")
local runners = require("runners")
local tags = require("tags")
local applybase = require("applybase")
local rows = require("inspectorrows")

local STYLES = ui.styles()
local MIXED, FIELDS = rows.MIXED, rows.FIELDS
local typeHeading, typeTooltip, needsIt, openType = rows.typeHeading, rows.typeTooltip, rows.needsIt, rows.openType
local common, property, disable, atEnd = rows.common, rows.property, rows.disable, rows.atEnd
local number, labelled, inDegrees, matchesWhen = rows.number, rows.labelled, rows.inDegrees, rows.matchesWhen
local settleAngles, text, lockOf = rows.settleAngles, rows.text, rows.lockOf
local shortLabel, matchPair, markButtons, resetMark = rows.shortLabel, rows.matchPair, rows.markButtons, rows.resetMark

-- The values that Copy Values kept, with their component's type, for Paste Values.
---@type { type: string, values: table }?
local copied

local inspectorfile = {}

-- Add component, at the inspector's end: a button that opens a core menu of the types that the nodes lack (DESIGN 13.4), with a
-- submenu for where each comes from, Engine, Packages › bump and My components, and its folders as submenus of their own, as
-- My components › enemies; typing searches every submenu, as every core menu does (OpenECS DESIGN 6.8).
local function addComponent(self, out, key, file, paths, offered, conflictsMap)
  local id = key .. ":addComponent"
  -- a script or an ira-script of its own, named by what is typed into the menu's search, made and added, then opened where it is edited
  local function make(kind)
    return function()
      local path, why = project.newComponent(kind, ecs.menu.search(), file, paths)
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
      table.insert(entries, 1, { label = "New Lua script", named = true, onClick = make("script"),
        tooltip = "Make a script in components/, named as you type, and add it" })
      table.insert(entries, 2, { label = "New ira-script", named = true, onClick = make("graph"),
        tooltip = "Make an ira-script in ira-scripts/, named as you type, and add it" })
      table.insert(entries, 3, { line = true })
      self.panel:openMenu(entries)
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
  ---@type onlr.editor.Subject
  local subject = { file = file, paths = paths, nodes = nodes, tree = tree }
  self.showing = { file = file, paths = paths }
  local key = table.concat(paths, ",")
  local first = nodes[1]

  out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
    ui.text(#nodes == 1 and (first.name or "(no name)") or (#nodes .. " nodes"), { style = STYLES.title, grow = 1 }),
    self:lockToggle(file, paths),
  })
  if lock and file ~= shared.file() then
    out[#out + 1] = ui.text("Of " .. file, { style = STYLES.note })
  end
  local singleInst = #nodes == 1 and not first.own and first.holder and first.key and first.holder.instance.base or nil
  local instInfo = singleInst and applybase.info(file, first.path) or nil
  local baseInPackage = instInfo ~= nil and instInfo.baseInPackage == true
  local canApplyInst = singleInst ~= nil and not baseInPackage
  local instImpact
  local function getImpact()
    if canApplyInst and singleInst and not instImpact then
      instImpact = applybase.impact(file, singleInst, first.holder.id)
    end
    return instImpact
  end
  if singleInst then
    local act = applybase.action(file, first.path)
    local isRoot = instInfo ~= nil and instInfo.isRoot
    local baseName = singleInst:match("[^/]+$") or singleInst
    local bannerText, bannerTip
    if isRoot then
      bannerText = "Instance of " .. baseName
      bannerTip = "Instance of " .. singleInst
    elseif first.instanceOf then
      local innerName = first.instanceOf:match("[^/]+$") or first.instanceOf
      bannerText = ("%s (in %s)"):format(innerName, baseName)
      bannerTip = ("Instance of %s (in %s)"):format(first.instanceOf, singleInst)
    else
      bannerText = "Part of " .. baseName
      bannerTip = "Part of " .. singleInst
    end
    local btnId = isRoot and "applyBase" or "applyNode"
    out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
      ui.text(bannerText, { style = STYLES.note, grow = 1, tooltip = bannerTip }),
      ui.button(act.label, { id = btnId, disabled = not act.enabled, tooltip = act.tooltip, onClick = act.run }),
      ui.button("Open base", { id = "openBase", tooltip = "Open base node file", onClick = function()
        nodeview.openFile(first.instanceOf or singleInst)
      end }),
    })
  elseif #nodes == 1 and first.instanceOf then
    out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
      ui.text("Instance of " .. first.instanceOf, { style = STYLES.note, grow = 1 }),
      ui.button("Open base", { id = "openBase", tooltip = "Open base node file", onClick = function()
        nodeview.openFile(first.instanceOf)
      end }),
    })
  elseif #nodes == 1 and not first.own then
    out[#out + 1] = ui.text("Part of an instance's base; edits here are stored on the instance.", { style = STYLES.note, wrap = true })
  end
  for _, node in ipairs(nodes) do
    for _, message in ipairs(node.errors) do
      out[#out + 1] = ui.notice("error", message)
    end
  end
  -- A change of an instance that names no node is marked, and can be cleared (DESIGN 13.6).
  if #nodes == 1 and first.holder and first.path == first.holder.id then
    for _, unused in ipairs(tree.unused[first.path] or {}) do
      out[#out + 1] = ui.notice("error", ("Override targets missing node %s."):format(unused), nil, {
        ui.button("Clear", { id = "unused:" .. unused, tooltip = "Remove unused override", onClick = function()
          project.dropChange(file, first.path, unused)
        end }),
      })
    end
  end

  -- the mark of a row whose field, or one of whose fields, an instance changes: apply to base beside reset to base (DESIGN 13.5)
  local function fieldMark(field)
    local names = type(field) == "table" and field or { field }
    for _, node in ipairs(nodes) do
      for _, name in ipairs(names) do
        if node.changed[name] then
          local apply, tip
          if canApplyInst and singleInst then
            local base = singleInst
            local imp = getImpact()
            tip = ("Apply to %s (%s)"):format(base, applybase.impactText(imp))
            apply = function()
              if not applybase.confirm(base, imp, table.concat(names, ", ")) then
                return
              end
              applybase.report(applybase.applyFields(file, first.path, names))
            end
          end
          return resetMark(key .. ":" .. names[1], function()
            local changes = {}
            for _, other in ipairs(nodes) do
              if not other.own then
                changes[other.path] = {}
                for _, each in ipairs(names) do
                  changes[other.path][each] = other.base[each]
                end
              end
            end
            project.setFields(file, changes, "Put back " .. table.concat(names, ", "))
          end, apply, tip)
        end
      end
    end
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
        services.setField(file, paths, field, value)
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
    local mark = fieldMark(field)
    local differs = false
    for i in ipairs(names) do
      differs = differs or (defaults[i] ~= nil and values[i] ~= MIXED and values[i] ~= defaults[i])
    end
    local reset = not mark and not rowLock.on and differs and fields.reset(key .. ":" .. names[1], "Reset: back to the default", function()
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
      rowLock.element, control, atEnd(mark), reset or false,
    })
  end
  local active = common(nodes, function(n)
    return n.active
  end)
  ownRow("active", "Active", ui.toggle(active == true, { id = key .. ":active", onChange = setField("active") }), active, true)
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
        scaleLinked = sx ~= MIXED and sy ~= MIXED and sx == sy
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
      local control = number(key .. ":" .. name, value, set, decl)
      parts[#parts + 1] = row[i][3] and labelled(row[i][3], row[i][4], control) or control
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
  for typeName in pairs(first.components) do
    local all = true
    for _, node in ipairs(nodes) do
      all = all and node.components[typeName] ~= nil
    end
    if all then
      types[#types + 1] = typeName
    end
  end
  types = resolve.ordered(first.componentOrder, types)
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
    local function setProperty(name)
      return function(value, live)
        if live then
          for _, path in ipairs(paths) do
            runners.change(file, path, nil, { [typeName] = { [name] = value } })
          end
          nodeview.showValues(file, typeName, name, value)
        else
          nodeview.showValues(nil)
          services.setProperty(file, paths, typeName, name, value)
        end
      end
    end
    local function valueOf(name, default)
      return common(nodes, function(n)
        local value = n.components[typeName].values[name]
        if value == nil then
          return default
        end
        return value
      end)
    end
    local function propertyMark(name, slot)
      for _, node in ipairs(nodes) do
        local c = node.components[typeName]
        if not node.own and c.base and c.changed[name] then
          local apply, tip
          if canApplyInst and singleInst then
            local base = singleInst
            local imp = getImpact()
            tip = ("Apply to %s (%s)"):format(base, applybase.impactText(imp))
            apply = function()
              if not applybase.confirm(base, imp, typeName .. "." .. name) then
                return
              end
              applybase.report(applybase.applyProperties(file, first.path, typeName, { name }))
            end
          end
          local reset = function()
            services.setProperty(file, paths, typeName, name, nil)
          end
          if slot == "heading" then
            return markButtons(cid .. ":" .. name, reset, apply, tip, slot)
          end
          return resetMark(cid .. ":" .. name, reset, apply, tip)
        end
      end
    end

    -- A component is a section on a card, which the user folds, and whose menu removes it; Enabled, Needs, Needed by, and Open sit in
    -- the heading row at its right, matching running-game mode (DESIGN 6.6, 13.4).
    local neededBy = project.neededBy(first, typeName, file)
    local on = valueOf("enabled", true) == true
    local body = {}
    local needLines, needTargets, needSeverity = {}, {}, nil
    local function jumpTo(name)
      self.folded[name] = nil
      self.panel:redraw()
      ui.reveal(self.panel, "inspector", key .. ":" .. name)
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
            if not linked or aVal == MIXED or bVal == MIXED then
              setProperty(changedName)(newA, live)
              return
            end
            if live then
              for _, node in ipairs(nodes) do
                local vals = node.components[typeName].values
                local oldA = vals[changedName] ~= nil and vals[changedName] or changedDecl.default
                local oldB = vals[otherName] ~= nil and vals[otherName] or otherDecl.default
                local partner = fields.scalePartner(oldA, oldB, newA, otherMin, otherInt)
                runners.change(file, node.path, nil, { [typeName] = { [changedName] = newA, [otherName] = partner } })
              end
              nodeview.showValues(file, typeName, changedName, newA)
            else
              nodeview.showValues(nil)
              local oldA = changedName == aName and aVal or bVal
              local oldB = changedName == aName and bVal or aVal
              local partner = fields.scalePartner(oldA, oldB, newA, otherMin, otherInt)
              project.setValues(file, paths, typeName, { [changedName] = newA, [otherName] = partner }, "Set " .. spec.label)
            end
          end
        end
        local parts = {
          labelled(shortLabel(aName), opts.description or shared.words(aName),
            number(cid .. ":" .. aName, aVal, setPair(aName), decl)),
          labelled(shortLabel(bName), nextOpts.description or shared.words(bName),
            number(cid .. ":" .. bName, bVal, setPair(bName), nextDecl)),
        }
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
        local aChanged, bChanged = false, false
        for _, node in ipairs(nodes) do
          local c = node.components[typeName]
          if not node.own and c.base then
            aChanged = aChanged or c.changed[aName] == true
            bChanged = bChanged or c.changed[bName] == true
          end
        end
        local mark
        if aChanged or bChanged then
          local apply, tip
          if canApplyInst and singleInst then
            local base = singleInst
            local imp = getImpact()
            local changedPair = {}
            if aChanged then changedPair[#changedPair + 1] = aName end
            if bChanged then changedPair[#changedPair + 1] = bName end
            tip = ("Apply to %s (%s)"):format(base, applybase.impactText(imp))
            apply = function()
              if not applybase.confirm(base, imp, typeName .. "." .. spec.label) then
                return
              end
              applybase.report(applybase.applyProperties(file, first.path, typeName, changedPair))
            end
          end
          mark = resetMark(cid .. ":" .. aName, function()
            if #nodes == 1 then
              local base = nodes[1].components[typeName].base
              if base[aName] ~= nil and base[bName] ~= nil then
                project.setValues(file, paths, typeName, { [aName] = base[aName], [bName] = base[bName] }, "Put back " .. spec.label)
                return
              end
            end
            if aChanged then
              services.setProperty(file, paths, typeName, aName, nil)
            end
            if bChanged then
              services.setProperty(file, paths, typeName, bName, nil)
            end
          end, apply, tip)
        end
        local reset = false ---@type ui.Element|false
        local aDiffers = aVal ~= MIXED and decl.default ~= nil and not format.same(aVal, decl.default)
        local bDiffers = bVal ~= MIXED and nextDecl.default ~= nil and not format.same(bVal, nextDecl.default)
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
          pairLock.element, control, atEnd(mark), reset or false,
        })
        i = i + 2
      else
        declared[decl.name] = true
        if holds(opts.when or {}) then
          local settled = settleAngles(decl, holds) --[[@as table]]
          local propLockKey = typeName .. "." .. decl.name
          local isContainer = settled.kind == "group" or settled.kind == "list"
          rows.rows(self, subject, body, cid .. ":" .. decl.name, settled, valueOf(decl.name, decl.default),
            setProperty(decl.name), nil, propertyMark(decl.name), nil,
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
        if not declared[name] and name ~= "enabled" then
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
      local shown = value == MIXED and "" or type(value) == "table" and "(a table)" or tostring(value)
      body[#body + 1] = property(name, nil, {
        ui.text(shown, { grow = 1, color = info and info.properties and "error" or nil }),
        (#targets > 0 and ui.dropdown(0, targets, { id = cid .. ":give:" .. name, slot = "end", tooltip = "Assign value to a property", onChange = function(choice)
          project.giveValues(file, paths, typeName, typeName, name, targets[choice])
        end })) --[[@as ui.Element]],
      })
    end
    local enabledMarks = propertyMark("enabled", "heading")
    local compSum = canApplyInst and applybase.summaryComponent(file, first.path, typeName) or nil
    local headingControls = {}
    if canApplyInst and singleInst and compSum and compSum.added then
      local base = singleInst
      local imp = getImpact()
      local compText = applybase.componentSummaryText(typeName, compSum)
      local tip = #(compSum.needs or {}) > 0
        and ("Add %s and needed %s to %s (%s)"):format(typeName, table.concat(compSum.needs, ", "), base, applybase.impactText(imp))
        or ("Add %s to %s (%s)"):format(typeName, base, applybase.impactText(imp))
      headingControls[#headingControls + 1] = ui.button({ { icon = "onlr.apply", color = "accent" } }, {
        id = cid .. ":applyComp", slot = "heading",
        tooltip = tip,
        onClick = function()
          if not applybase.confirm(base, imp, compText) then
            return
          end
          applybase.report(applybase.applyComponent(file, first.path, typeName))
        end,
      })
    end
    if #neededBy > 0 then
      headingControls[#headingControls + 1] = headerIcon(cid .. ":neededBy", "onlr.neededBy", "textDim", "Needed by: " .. table.concat(neededBy, ", "), neededBy)
    end
    if #needLines > 0 then
      headingControls[#headingControls + 1] = headerIcon(cid .. ":needs", "onlr.needs", needSeverity or "textDim", "Needs: " .. table.concat(needLines, ", "), needTargets)
    end
    local openBtn = openType(cid, typeName)
    if openBtn then
      headingControls[#headingControls + 1] = openBtn
    end
    if enabledMarks then
      for _, btn in ipairs(enabledMarks) do
        headingControls[#headingControls + 1] = btn
      end
    end
    headingControls[#headingControls + 1] = ui.toggle(on, { id = cid .. ":enabled", slot = "heading", disabled = on and #neededBy > 0,
      tooltip = on and #neededBy > 0 and needsIt(neededBy) or "Enable or disable this component", onChange = setProperty("enabled") })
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
        return dataType == "onlr.component" and movesHere(value, where)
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
        local entries = {
          -- The order is the node file's, in which the components run too (DESIGN 5).
          { label = "Move up", enabled = at > 1, onClick = function()
            project.moveComponent(file, paths, typeName, "before", types[at - 1])
          end },
          { label = "Move down", enabled = at < #types, onClick = function()
            project.moveComponent(file, paths, typeName, "after", types[at + 1])
          end },
          { label = "Put back the base's order", enabled = orderChanged, onClick = function()
            local changes = {}
            for _, node in ipairs(nodes) do
              if not node.own then
                changes[node.path] = { componentOrder = node.base.componentOrder }
              end
            end
            project.setFields(file, changes, "Put back the order")
          end },
          { label = "Apply order to base", enabled = canApplyInst and orderChanged,
            tooltip = baseInPackage and instInfo and instInfo.error or nil,
            onClick = function()
              if not (canApplyInst and singleInst) then
                return
              end
              local imp = getImpact()
              if not applybase.confirm(singleInst, imp, "component order") then
                return
              end
              applybase.report(applybase.applyFields(file, first.path, { "componentOrder" }))
            end },
        }
        if singleInst then
          local base = singleInst
          local addedHere = first.components[typeName] and first.components[typeName].base == nil
          local hasCompChanges = compSum and compSum.hasChanges or false
          entries[#entries + 1] = { line = true }
          entries[#entries + 1] = { label = addedHere and "Add component to base" or "Apply to base",
            enabled = canApplyInst and hasCompChanges,
            tooltip = baseInPackage and instInfo and instInfo.error or (compSum and compSum.needs and ("Includes needed " .. table.concat(compSum.needs, ", ")) or nil),
            onClick = function()
              if not (canApplyInst and compSum) then
                return
              end
              local imp = getImpact()
              if not applybase.confirm(base, imp, applybase.componentSummaryText(typeName, compSum)) then
                return
              end
              applybase.report(applybase.applyComponent(file, first.path, typeName))
            end }
          local hasResetChanges = false
          if not addedHere and first.components[typeName] then
            hasResetChanges = next(first.components[typeName].changed) ~= nil
          end
          entries[#entries + 1] = { label = "Reset to base", enabled = hasResetChanges,
            onClick = function()
              applybase.report(applybase.resetComponent(file, first.path, typeName))
            end }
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
          local res = services.removeComponent(file, paths, typeName)
          if res.error then
            console.add(res.error, "warn", nil, "onlr")
          end
        end }
        self.panel:openMenu(entries)
      end }, body)
  end

  -- Adding a component offers the project's types that the nodes lack (DESIGN 13.4).
  local offered, conflictsMap = {}, {}
  for _, name in ipairs(project.typeNames()) do
    if not first.components[name] then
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
