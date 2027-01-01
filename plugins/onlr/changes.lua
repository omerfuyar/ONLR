-- What an instance changes of its base (DESIGN 13.5): the two buttons of a changed value, which its row in the inspector and in the list has;
-- the list of all the changes, which a button of the inspector counts and opens; and the nodes that the node hierarchy marks as changed.

local ecs = require("ecs")
local ui = require("ui")
local project = require("project")
local nodeview = require("nodeview")
local shared = require("shared")
local fields = require("fields")
local format = require("format")
local resolve = require("resolve")
local applybase = require("applybase")
local rows = require("inspectorrows")

local STYLES = ui.styles()
local WIDTH, HEIGHT = 600, 480 -- the list's width, and the height that it scrolls beyond
local PADDING, GAP = 8, 8
local ROW_PADDING, INDENT = 2, 6 -- the room around a row's buttons, and before its label
local LABEL_WIDTH, LABEL_LETTERS = 214, 25
local VALUE_LETTERS = 28 -- of the base's value and the instance's together, in the room beside a label

local changes = {}

-- What Apply all and Revert leave on the instance's first node, so that one instance moved, turned, renamed or turned off takes no other with it,
-- and stays where it is. Each goes by the buttons of its own row.
local KEPT = { active = true, name = true, posX = true, posY = true, z = true, rot = true }

---A row of the list of an instance's changes.
---@class onlr.editor.ChangeRow : onlr.editor.Change
---@field id string the id of its value in the inspector, such as "t1r6bz:posX"
---@field folds string? the inspector's name of the section that shows the value, a group's or a list's
---@field texts fun(): string, string, string?, string? the base's value and the instance's, and the colours that they are, if they are

-- Texts of values

local function numberText(n)
  local text = ("%.3f"):format(tonumber(n) or 0):gsub("%.?0+$", "")
  return text == "-0" and "0" or text
end

local function fileText(path)
  return type(path) == "string" and path ~= "" and path:match("[^/]*$") or "none"
end

-- A value in few words, as its row in the inspector shows it, and the colour that it is, if it is one.
---@return string text
---@return string? color
local function textOf(decl, value, tree)
  local kind, options = decl and decl.kind, decl and decl.options or {}
  if value == nil then
    return "none"
  elseif type(value) == "boolean" then
    return value and "on" or "off"
  elseif type(value) == "number" then
    return options.angle == true and numberText(math.deg(value)) .. "\u{00B0}" or numberText(value)
  elseif kind == "node" or kind == "component" then
    local node = tree.index[value]
    return node and (node.name or "(no name)") or value ~= "" and value .. " (no such node)" or "none"
  elseif kind == "image" or kind == "shader" or kind == "tileset" or kind == "file" or kind == "nodeFile" then
    return fileText(value)
  elseif kind == "sound" then
    local stream = options.stream or false
    if type(value) == "table" and value.stream ~= nil then
      stream = value.stream
    end
    return fileText(type(value) == "table" and value.path or value) .. (stream and ", streamed" or "")
  elseif type(value) == "string" then
    return value == "" and '""' or (value:gsub("%s*\n%s*", " "))
  elseif kind == "font" then
    return ("%s, %s"):format(value.path and fileText(value.path) or "default font", numberText(value.size or options.size or 12))
  elseif kind == "color" then
    local hex = fields.hex(value)
    return (hex:gsub("FF$", "", 1)), hex
  elseif kind == "vector" or kind == "vector3" then
    return numberText(value.x) .. ", " .. numberText(value.y) .. (kind == "vector3" and ", " .. numberText(value.z) or "")
  elseif kind == "list" then
    local item, items = decl.item and decl.item.kind, {}
    for i, each in ipairs(value) do
      items[i] = textOf(decl.item, each, tree)
    end
    local text = table.concat(items, ", ")
    if item ~= "group" and item ~= "list" and #text <= VALUE_LETTERS / 2 then
      return items[1] and text or "none"
    end
    return ("%d item%s"):format(#items, #items == 1 and "" or "s")
  end
  return "a table"
end

---A value of a component in few words, as its row in the inspector shows it.
---@param typeName string the component's type
---@param property string
---@param value any
---@param nodes table<string, { name: string? }> the nodes that a property may name, by their ids
---@return string
function changes.valueText(typeName, property, value, nodes)
  local info = project.typeInfo(typeName)
  for _, decl in ipairs(info and info.properties or {}) do
    if decl.name == property then
      if value == nil then
        value = decl.default
      end
      return (textOf(decl, value, { index = nodes }))
    end
  end
  return (textOf(nil, value, { index = nodes }))
end

-- A value of the base's and the instance's own: of a group, the fields that differ.
---@return string from
---@return string to
---@return string? fromColor
---@return string? toColor
local function bothTexts(decl, from, to, tree)
  if decl and decl.kind == "group" and type(from) == "table" and type(to) == "table" then
    local before, after = {}, {}
    for _, field in ipairs(decl.fields or {}) do
      local was, is = from[field.name], to[field.name]
      if was == nil then
        was = field.default
      end
      if is == nil then
        is = field.default
      end
      if not format.same(was, is) then
        local old, new = bothTexts(field, was, is, tree)
        before[#before + 1] = rows.shortLabel(field.name) .. " " .. old
        after[#after + 1] = rows.shortLabel(field.name) .. " " .. new
      end
    end
    return table.concat(before, ", "), table.concat(after, ", ")
  end
  local old, oldColor = textOf(decl, from, tree)
  local new, newColor = textOf(decl, to, tree)
  -- a curve, a long list, or digits that do not show
  return old, new ~= old and new or "changed", oldColor, newColor
end

-- The rows of the changes

-- The rows of a node's own fields, as the inspector's: a change of one of a vector's numbers is a change of its row.
local function fieldRows(list, node)
  local function add(label, names, text)
    local changed = {}
    for _, name in ipairs(names) do
      changed[#changed + 1] = node.changed[name] and name or nil
    end
    if changed[1] then
      list[#list + 1] = { path = node.path, id = node.path .. ":" .. names[1], label = label, fields = changed, texts = function()
        return text(node.base), text(node)
      end }
    end
  end
  add("Active", { "active" }, function(of)
    return of.active and "on" or "off"
  end)
  add("Name", { "name" }, function(of)
    return of.name and of.name ~= "" and of.name or "none"
  end)
  add("Tags", { "tags" }, function(of)
    return of.tags and of.tags[1] and table.concat(of.tags, ", ") or "none"
  end)
  for _, row in ipairs(rows.FIELDS) do
    local names = {}
    for i = 2, #row do
      names[i - 1] = row[i][1]
    end
    add(row[1], names, function(of)
      local texts = {}
      for _, name in ipairs(names) do
        -- the order of drawing is a part of the place that few nodes change
        if name ~= "z" or node.changed.z then
          texts[#texts + 1] = name == "rot" and numberText(math.deg(of.rot)) .. "\u{00B0}" or numberText(of[name])
        end
      end
      return table.concat(texts, ", ")
    end)
  end
end

-- The rows of a component's changed properties: Enabled, those that its type declares, in their order, two numbers of a pair as one, and
-- then those that it does not.
local function propertyRows(list, tree, node, typeName)
  local component, info = node.components[typeName], project.typeInfo(typeName)
  local before, after = resolve.withDefaults(component.base, info), resolve.withDefaults(component.values, info)
  local listed = {}
  local function add(label, names, texts, folds)
    local changed = {}
    for _, name in ipairs(names) do
      listed[name] = true
      changed[#changed + 1] = component.changed[name] and name or nil
    end
    if changed[1] then
      list[#list + 1] = { path = node.path, id = ("%s:%s:%s"):format(node.path, typeName, names[1]),
        label = typeName .. " " .. label, type = typeName, names = changed, texts = texts, folds = folds and typeName .. ":" .. names[1] or nil }
    end
  end
  local function holds(conditions)
    return resolve.matchesWhen(conditions, function(name)
      return after[name]
    end)
  end
  add("Enabled", { "enabled" }, function()
    return before.enabled ~= false and "on" or "off", after.enabled ~= false and "on" or "off"
  end)
  local declared = info and info.properties or {}
  local i = 1
  while declared[i] do
    local decl, other = declared[i], declared[i + 1]
    local pair = rows.matchPair(decl, other, holds)
    if pair then
      local d1, d2 = rows.settleAngles(decl, holds), rows.settleAngles(other, holds)
      add(pair.label, { decl.name, other.name }, function()
        return textOf(d1, before[decl.name], tree) .. ", " .. textOf(d2, before[other.name], tree),
          textOf(d1, after[decl.name], tree) .. ", " .. textOf(d2, after[other.name], tree)
      end)
    else
      add(format.words(decl.name), { decl.name }, function()
        return bothTexts(rows.settleAngles(decl, holds), before[decl.name], after[decl.name], tree)
      end, decl.kind == "group" or decl.kind == "list")
    end
    i = i + (pair and 2 or 1)
  end
  local rest = {}
  for name in pairs(component.changed) do
    rest[#rest + 1] = not listed[name] and name or nil
  end
  table.sort(rest)
  for _, name in ipairs(rest) do
    add(name, { name }, function()
      return bothTexts(nil, before[name], after[name], tree)
    end)
  end
end

---What an instance changes of its base, or what it changes of one node: a row for each, as the inspector has a row for a value, by the nodes in
---the order of the tree.
---@param file string
---@param path string the instance's first node, or one of its others
---@return onlr.editor.ChangeRow[] rows empty for a node of the file's own, and for one whose base does not load
function changes.of(file, path)
  local tree = project.tree(file)
  local chosen, list = tree.index[path], {} ---@type onlr.editor.Node?, onlr.editor.ChangeRow[]
  local holder = chosen and not chosen.own and not chosen.broken and chosen.key and chosen.holder
  if not holder then
    return list
  end
  local changed = holder.instance.changes or {}
  for _, node in ipairs(path == holder.id and tree.order or { chosen }) do
    local change = node.holder == holder and changed[node.key]
    if change then
      fieldRows(list, node)
      for _, typeName in ipairs(project.ordered(node.components, node.componentOrder)) do
        local component = node.components[typeName]
        if component.base and next(component.changed) then
          propertyRows(list, tree, node, typeName)
        elseif not component.base then
          list[#list + 1] = { path = node.path, id = node.path .. ":" .. typeName, label = typeName, type = typeName,
            texts = function()
              return "", "added"
            end }
        end
      end
      if node.changed.componentOrder then
        list[#list + 1] = { path = node.path, id = node.path .. ":order", label = "Component order", fields = { "componentOrder" },
          texts = function()
            return "", "changed"
          end }
      end
      for _, child in ipairs(change.children or {}) do
        local added = tree.index[child.id]
        if added then
          list[#list + 1] = { path = node.path, id = child.id, label = added.name or "(no name)", added = child.id, texts = function()
            return "", "added node"
          end }
        end
      end
    end
  end
  return list
end

---The nodes that an instance of a node file changes, by their paths, which the node hierarchy marks (DESIGN 13.5): each that the list names, the
---nodes that it adds among them, and the first node of an instance that changes any of its nodes. An instance's own place, name, turn and Active
---are no change of what it is.
---@param tree onlr.editor.Tree
---@return table<string, true>
function changes.marked(tree)
  local marked = {} ---@type table<string, true>
  for _, node in ipairs(tree.order) do
    local isRoot = node.holder and node.path == node.holder.id
    if not node.own and node.key then
      local changed = false
      for name in pairs(node.changed) do
        changed = changed or not (isRoot and KEPT[name])
      end
      for _, component in pairs(node.components) do
        changed = changed or component.base == nil or next(component.changed) ~= nil
      end
      if changed then
        marked[node.path], marked[node.holder.id] = true, true
      end
    end
    -- what the file itself writes under a node of an instance
    local parent = node.parent
    if (node.own or isRoot) and parent and not parent.own then
      marked[node.path], marked[parent.path], marked[parent.holder.id] = true, true, true
    end
  end
  return marked
end

-- The buttons

-- Names in a sentence: A, B and C, at most six of them.
local function joined(names)
  local some = {}
  for i = 1, math.min(#names, 6) do
    some[i] = names[i]
  end
  local last = #names > 6 and ("%d more"):format(#names - 6) or #names > 1 and table.remove(some) or nil
  return table.concat(some, ", ") .. (last and " and " .. last or "")
end

-- What else an apply of a component does, as sentences for its button and for the question.
local function alsoDoes(typeName, needs, stays)
  local also = { needs[1] and ("This also adds %s, which %s needs."):format(joined(needs), typeName) or nil }
  for _, one in ipairs(stays) do
    also[#also + 1] = one
  end
  return also
end

---The button that applies a change to the base, dimmed with why when the base cannot take it.
---@param file string
---@param change onlr.editor.Change
---@param id string
---@param reach string what an apply reaches, as applybase.info says it
---@param props { slot: string?, color: string?, locked: string? } locked says why the change stays
---@return ui.Element
function changes.applyButton(file, change, id, reach, props)
  local refusal, needs, stays = applybase.about(file, change)
  refusal = props.locked or refusal
  local also = table.concat(alsoDoes(change.type, needs, stays), " ")
  local info = applybase.info(file, change.path)
  return ui.button({ { icon = "onlr.apply", color = props.color } }, {
    id = id, slot = props.slot, disabled = refusal ~= nil,
    tooltip = refusal or ("Apply to %s (%s)"):format(info and info.base or "", reach) .. (also ~= "" and ". " .. also or ""),
    onClick = function()
      applybase.apply(file, change.path, { change }, change.label, also ~= "" and also or nil)
    end,
  })
end

---The same change of each of some nodes, as project.revert takes them.
---@param paths string[]
---@param change onlr.editor.Change
---@return onlr.editor.Change[]
function changes.ofEach(paths, change)
  local list = {}
  for i, path in ipairs(paths) do
    list[i] = { path = path, label = change.label, fields = change.fields, type = change.type, names = change.names }
  end
  return list
end

---The mark of a value that an instance changes: apply it to the base, and revert it to the base's value. With several nodes chosen, only the second,
---for all of them.
---@param file string
---@param paths string[] the chosen nodes
---@param change onlr.editor.Change
---@param id string the value's id, which the buttons' add `:apply` and `:reset` to
---@param reach fun(): string
---@param slot string? where the buttons stand
---@return ui.Element[]
function changes.mark(file, paths, change, id, reach, slot)
  local buttons = {}
  if #paths == 1 then
    buttons[1] = changes.applyButton(file, change, id .. ":apply", reach(), { slot = slot, color = "accent" })
  end
  buttons[#buttons + 1] = ui.button({ { icon = "reset", color = "accent" } }, {
    id = id .. ":reset", slot = slot, tooltip = "Revert to the base's value", onClick = function()
      project.revert(file, changes.ofEach(paths, change), change.label)
    end,
  })
  return buttons
end

-- Why a row's value stays when it (or any field, item, component property, or child inside it) is locked in the inspector (DESIGN 13.4);
-- nil when nothing inside it is locked.
local function lockedRow(file, row)
  if row.added then
    local tree = project.tree(file)
    local stack = { tree.index[row.added] }
    while #stack > 0 do
      local node = table.remove(stack)
      if node then
        if rows.hasAnyLock(file, node.path) then
          return "Locked in Inspector"
        end
        for _, child in ipairs(node.children or {}) do
          stack[#stack + 1] = child
        end
      end
    end
    return nil
  end
  if row.type and not row.names then
    return rows.hasLockedAtOrInside(file, { row.path }, row.type) and "Locked in Inspector" or nil
  end
  for _, name in ipairs(row.fields or row.names or {}) do
    local key = row.type and row.type .. "." .. name or name
    if rows.hasLockedAtOrInside(file, { row.path }, key) then
      return "Locked in Inspector"
    end
  end
  return nil
end

-- Whether a row is of what an instance keeps as its own.
local function ownRow(info, path, row)
  local own = info.isRoot and row.path == path and row.fields ~= nil
  for _, field in ipairs(row.fields or {}) do
    own = own and KEPT[field] == true
  end
  return own
end

-- What a row is called beside those of other nodes.
local function nameOf(file, path, row)
  local of = project.tree(file).index[row.path]
  return row.path == path and row.label or ("%s of %s"):format(row.label, of and of.name or "(no name)")
end

local function countText(list)
  return ("%d change%s"):format(#list, #list == 1 and "" or "s")
end

---What applies changes of an instance together: all of them, for the list's button and the node hierarchy's menu, or one component's.
---@param file string
---@param path string
---@param list onlr.editor.ChangeRow[]? all that changes.of gives when it is left out
---@param what string? what the question calls them, such as a type; their number when it is left out
---@return { enabled: boolean, tooltip: string?, run: fun(), note: string?, why: string? } all note says what stays on the instance, and why the reasons
function changes.all(file, path, list, what)
  list = list or changes.of(file, path)
  local info = applybase.info(file, path)
  if not info or not list[1] then
    return { enabled = false, tooltip = info and "As in the base" or nil, run = function() end }
  end
  local go, goes = {}, {} ---@type onlr.editor.ChangeRow[], table<string, boolean>
  local kept, reasons, also, ownKept = {}, {}, {}, false
  -- the nodes that the instance adds, which the other rows may name, as they go along
  local nodes = {}
  for _, row in ipairs(list) do
    goes[row.path .. ":" .. (row.type or "")] = true
    nodes[#nodes + 1] = row.added and not applybase.about(file, row) and row or nil
  end
  for _, row in ipairs(list) do
    local own = ownRow(info, path, row)
    local refusal, needs, stays = lockedRow(file, row), {}, {}
    if not own and not refusal then
      refusal, needs, stays = applybase.about(file, row, nodes)
    end
    if own or refusal then
      local name = nameOf(file, path, row)
      kept[#kept + 1] = name
      ownKept = ownKept or own
      reasons[#reasons + 1] = refusal and name .. ": " .. refusal or nil
    else
      go[#go + 1] = row
      local lacked = {}
      for _, need in ipairs(needs) do
        -- one that the instance adds too goes by its own row
        lacked[#lacked + 1] = not goes[row.path .. ":" .. need] and need or nil
      end
      for _, one in ipairs(alsoDoes(row.type, lacked, stays)) do
        also[#also + 1] = one
      end
    end
  end
  local note = kept[1] and ("This instance keeps %s."):format(joined(kept)) or nil ---@type string?
  if info.base:find("^packages/") then
    note, reasons = applybase.about(file, { path = path, label = "" }), {}
  elseif ownKept then
    table.insert(reasons, 1, "An instance keeps its own Active, Name, Position and Rotation. A row's button applies one.")
  end
  local said = { note }
  for _, one in ipairs(also) do
    said[#said + 1] = one
  end
  return {
    enabled = go[1] ~= nil,
    tooltip = go[1] and ("Apply %s to %s (%s)"):format(what or countText(go), info.base, info.reach())
      .. (also[1] and ". " .. table.concat(also, " ") or "") or note,
    note = note,
    why = reasons[1] and table.concat(reasons, "\n") or nil,
    run = function()
      return applybase.apply(file, path, go, what or countText(go), said[1] and table.concat(said, " ") or nil)
    end,
  }
end

---What reverts an instance to its base, for the list's button and the node hierarchy's menu: all of its changes, or one component's, go as one change of
---the history, but for what the instance keeps as its own and what is locked.
---@param file string
---@param path string
---@param list onlr.editor.ChangeRow[]? all that changes.of gives when it is left out
---@param what string? what the history calls them, such as a type; their number when it is left out
---@return { enabled: boolean, tooltip: string?, note: string?, run: fun(): boolean? }
function changes.revertAll(file, path, list, what)
  list = list or changes.of(file, path)
  local info = applybase.info(file, path)
  if not info or not list[1] then
    return { enabled = false, tooltip = info and "As in the base" or nil, run = function() end }
  end
  local go, kept = {}, {}
  for _, row in ipairs(list) do
    if ownRow(info, path, row) or lockedRow(file, row) then
      kept[#kept + 1] = nameOf(file, path, row)
    else
      go[#go + 1] = row
    end
  end
  local note = kept[1] and ("This instance keeps %s."):format(joined(kept)) or nil
  local reverts = go[1] and ("Revert %s to %s"):format(what or countText(go), info.base)
  return {
    enabled = go[1] ~= nil,
    tooltip = reverts and reverts .. (note and ". " .. note or "") or note,
    run = function()
      return project.revert(file, go, what or countText(go))
    end,
  }
end

-- The list

---The open list of an instance's changes.
---@class onlr.editor.ChangeList
---@field inspector onlr.editor.Inspector whose button opened it
---@field file string
---@field path string
---@field rows onlr.editor.ChangeRow[]
---@field selected integer
---@field line number the height of a button, in layout units
---@field popup ecs.Popup
local List = {}
List.__index = List

local shown ---@type onlr.editor.ChangeList? the open one: a popup is a menu, of which one is open

-- The room that the list's rows take, with a heading for each node.
function List:height()
  local lines, node = 0, nil
  for _, row in ipairs(self.rows) do
    lines = lines + (row.path ~= node and 2 or 1)
    node = row.path
  end
  return math.min(HEIGHT, lines * (self.line + 2 * ROW_PADDING) + 2 * PADDING + GAP + self.line)
end

-- A value's text, behind a square of the colour that it is.
local function withColor(text, color)
  return color and { { icon = "stop", color = color }, " " .. text } or text
end

-- Goes to a change's node, whose inspector shows its row.
function List:go(row)
  local inspector = self.inspector
  self.popup:close()
  if row.type then
    inspector.folded[row.type] = nil
  end
  if row.folds then
    -- a group's and a list's section starts folded
    inspector.folded[row.folds] = false
  end
  inspector.reveal = (row.names or row.fields) and row.id .. ":reset" or row.id
  local paths = { row.added or row.path }
  if self.file == shared.file() then
    project.choose(self.file, paths)
  else
    -- a file that a locked inspector shows
    nodeview.showNodes(self.file, paths)
  end
  inspector.panel:redraw()
end

-- The button of a row that takes the change out of the instance.
function List:revertButton(row, locked)
  local why, tooltip = locked, "Revert to the base's value"
  if row.added then
    tooltip = "Remove the node"
  elseif row.type and not row.names then
    local node = project.tree(self.file).index[row.path]
    local neededBy = node and project.neededBy(node, row.type, self.file) or {}
    tooltip = "Remove the component"
    why = locked or (#neededBy > 0 and rows.needsIt(neededBy) or nil)
  end
  return ui.button({ { icon = "reset" } }, { id = row.id .. ":reset", disabled = why ~= nil, tooltip = why or tooltip, onClick = function()
    project.revert(self.file, { row }, row.label)
  end })
end

function List:view()
  local tree = project.tree(self.file)
  local info = applybase.info(self.file, self.path)
  local reach = info and info.reach() or ""
  local items, node, height = {}, nil, self.line + 2 * ROW_PADDING
  for _, row in ipairs(self.rows) do
    if row.path ~= node then
      node = row.path
      local of = tree.index[node]
      items[#items + 1] = ui.row({ height = height, align = "center", selectable = false }, {
        ui.text(of and of.name or "(no name)", { style = STYLES.heading, grow = 1 }),
      })
    end
    local from, to, fromColor, toColor = row.texts()
    local label = row.type and row.names and { { text = row.type .. " ", color = "textDim" }, row.label:sub(#row.type + 2) } or row.label
    -- the base's value leaves half of the room to the instance's, which ui cuts to what is left
    local fromLetters = math.max(VALUE_LETTERS / 2, VALUE_LETTERS - fields.letters(to))
    local whole = fields.letters(from) + fields.letters(to) > VALUE_LETTERS and fields.cut(from, 200) .. " \u{2192} " .. fields.cut(to, 200) or nil
    local locked = lockedRow(self.file, row)
    items[#items + 1] = ui.row({ height = height, gap = GAP, align = "center", padding = ROW_PADDING }, {
      ui.space({ grow = 0, width = INDENT }),
      ui.text(label, { width = LABEL_WIDTH, tooltip = fields.letters(row.label) > LABEL_LETTERS and row.label or nil }),
      from ~= "" and ui.text(withColor(fields.cut(from, fromLetters), fromColor), { color = "textDim", tooltip = whole }) or false,
      from ~= "" and ui.text("\u{2192}", { color = "textDim" }) or false,
      ui.text(withColor(to, toColor), { grow = 1, width = 0, tooltip = whole }),
      changes.applyButton(self.file, row, row.id .. ":apply", reach, { locked = locked }),
      self:revertButton(row, locked),
    })
  end
  local all, revert = changes.all(self.file, self.path, self.rows), changes.revertAll(self.file, self.path, self.rows)
  local out = ui.column({ padding = PADDING, gap = GAP, grow = 1 }, {
    ui.list({ id = "changes", grow = 1, selected = self.selected, onSelect = function(i)
      self.selected = i
    end, onClick = function(i)
      if self.rows[i] then
        self:go(self.rows[i])
      end
    end }, items),
    ui.row({ height = self.line, gap = GAP, align = "center" }, {
      ui.text(all.note or "", { style = STYLES.note, grow = 1, width = 0, tooltip = all.why or all.note }),
      ui.button("Revert", { id = "revertAll", disabled = not revert.enabled, tooltip = revert.tooltip, onClick = revert.run }),
      ui.button("Apply all to base", { id = "applyAll", disabled = not all.enabled, tooltip = all.tooltip, onClick = all.run }),
    }),
  })
  self.ids = fields.ids(out)
  return out
end

-- The changes after an edit: the list stays while there are any, so what stays on the instance after an apply shows.
function List:update()
  self.rows = project.folder() ~= "" and changes.of(self.file, self.path) or {}
  if not self.rows[1] then
    self.popup:close()
    return
  end
  self.selected = math.min(self.selected, #self.rows)
  self.popup:setSize(WIDTH, self:height())
  self.popup:redraw()
end

for _, name in ipairs({ "onlr.changed", "onlr.types", "onlr.disk", "onlr.renamed", "onlr.closed" }) do
  ecs.event.subscribe(name, function()
    if shown then
      shown:update()
    end
  end)
end

-- Undo and redo work in the list too, by the keys that run them, as a popup holds the keys while it is open.
local function historyKey(event)
  if event.type ~= "keyDown" then
    return
  end
  local parts = {}
  for _, modifier in ipairs({ "Ctrl", "Shift", "Alt", "Super" }) do
    parts[#parts + 1] = event[modifier:lower()] and modifier or nil
  end
  parts[#parts + 1] = event.key
  -- a modifier alone is no key combination
  local ok, uses = pcall(ecs.key.uses, nil, table.concat(parts, "+"))
  for _, use in ipairs(ok and uses or {}) do
    if use["function"] == "history.undo" or use["function"] == "history.redo" then
      ecs.service.get(use["function"])()
      return
    end
  end
end

---The button that says how many changes an instance has, or the instance has of a node, and opens their list below it (DESIGN 13.5).
---@param inspector onlr.editor.Inspector
---@param file string
---@param path string
---@return ui.Element
function changes.button(inspector, file, path)
  local list = changes.of(file, path)
  local info = applybase.info(file, path)
  local label = #list == 0 and "No changes" or ("%d change%s"):format(#list, #list == 1 and "" or "s")
  return ui.button(label, { id = "changes", disabled = not list[1],
    tooltip = not list[1] and "Everything here is as in the base"
      or ("What this instance changes of %s: apply it to the base, or revert it"):format(info and info.isRoot and info.base or "this node"),
    onClick = function()
      local place = ui.rect(inspector.panel, "changes")
      if not place then
        return
      end
      local scale = inspector.scale
      local self = setmetatable({ inspector = inspector, file = file, path = path, rows = list, selected = 1, line = place.height }, List)
      local popup = ui.popup(inspector.panel, {
        anchor = { x = place.x * scale, y = place.y * scale, height = place.height * scale },
        width = WIDTH, height = self:height(), edit = "changes",
        view = function()
          return self:view()
        end,
        event = historyKey,
        closed = function()
          shown = nil
        end,
      })
      if popup then
        self.popup, shown = popup, self
      end
    end })
end

---What the open list shows, as a test reads it: a line for each row, and the elements' rectangles; nil when none is open.
---@return { rows: string[], rects: table }?
function changes.shown()
  if not shown then
    return nil
  end
  local lines = {}
  for i, row in ipairs(shown.rows) do
    local from, to = row.texts()
    lines[i] = ("%s: %s"):format(row.label, from ~= "" and from .. " -> " .. to or to)
  end
  return { rows = lines, rects = fields.rects(shown.popup --[[@as ecs.Panel]], shown.ids or {}) }
end

return changes
