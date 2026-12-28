-- The inspector's running node (DESIGN 12.6, 13.4): the fields and the components of the running game's chosen node. A change goes to
-- the game alone, and is gone at Stop, unless the Keep of its row writes it into the node file.

local ui = require("ui")
local project = require("project")
local nodeview = require("nodeview")
local shared = require("shared")
local fields = require("fields")
local format = require("format")
local resolve = require("resolve")
local tags = require("tags")
local rows = require("inspectorrows")

local STYLES = ui.styles()
local FIELDS = rows.FIELDS
local property, number, labelled, inDegrees, text = rows.property, rows.number, rows.labelled, rows.inDegrees, rows.text
local shortLabel, matchPair, needsIt = rows.shortLabel, rows.matchPair, rows.needsIt

---What the rows of a running component have in place of a node file's locks, marks and resets (inspectorrows.lua).
---@class onlr.editor.RunningRows
---@field keep fun(id: string, title: string, keys: string[], decl: table?): string|table, ui.Element|false a row's title and its Keep
---@field shown fun(decl: table, value: any): string what a value that the user cannot change shows

local inspectorrunning = {}

-- The node of a node file that a running node was made of, where Keep writes, or why there is none (DESIGN 12.6).
---@param node table what the game sent of the running node
---@return onlr.editor.Node? held
---@return string? why
local function heldBy(node)
  if not node.file then
    return nil, "Made while playing, so no node file has this node"
  end
  local tree = project.tree(node.file)
  local held = tree.index[node.path]
  return held, not held and (tree.error and "%s does not load" or "%s has this node no more"):format(node.file) or nil
end

-- The declaration of what is inside a value: a group's field or a list's item, or an empty one, as of a shader's value.
---@param decl table
---@param step string|integer
---@return table
local function declInside(decl, step)
  for _, field in ipairs(decl.fields or {}) do
    if field.name == step then
      return field
    end
  end
  return decl.item or {}
end

-- What a component has where a path of names and items' numbers leads, with the default of a property, a group's field or a shader's value
-- that a node file leaves out (DESIGN 4.2); nil for an item that its list lacks.
---@param typeName string
---@param values table<string, any> the component's
---@param path (string|integer)[]
---@return any
local function valueAt(typeName, values, path)
  local decl, held, shader = { fields = (project.typeInfo(typeName) or {}).properties }, values, nil ---@type table, any, string?
  for _, step in ipairs(path) do
    local holder, inside = type(held) == "table" and held or {}, declInside(decl, step)
    held = holder[step]
    if held == nil and decl.kind == "values" then
      held = rows.startOf(shader, step --[[@as string]])
    elseif held == nil and decl.kind ~= "list" then
      held = inside.default
    end
    shader = inside.kind == "values" and rows.shaderBeside(decl, function(name) return holder[name] end) or nil
    decl = inside
  end
  return held
end

-- What the user changed in a running node and its node file does not have (DESIGN 12.6): fields, as project.setNodes takes them, and
-- components' values by type and key, as the running change notes them.
---@param node table
---@param held onlr.editor.Node?
---@return { fields: table<string, any>, values: table<string, table<string, {path: (string|integer)[], value: any}>> }
local function unkept(node, held)
  local out = { fields = {}, values = {} }
  local change = (nodeview.running().changed or {})[tostring(node.n)]
  if not change then
    return out
  end
  for name, value in pairs(change.fields) do
    if not held or not format.same(value, held[name]) then
      out.fields[name] = value
    end
  end
  -- only the tags that the user put on or took off, as a script may have changed others
  local has = {}
  for _, tag in ipairs(held and held.tags or {}) do
    has[tag] = true
  end
  for tag, on in pairs(change.tags) do
    if on ~= (has[tag] == true) then
      out.fields.tags = tags.with({ tags = out.fields.tags or held and held.tags }, tag, on)
    end
  end
  for typeName, notes in pairs(change.values) do
    local component = held and held.components[typeName]
    for key, note in pairs(notes) do
      local kept = false
      if component and key == "enabled" then
        kept = note.value == (component.values.enabled ~= false)
      elseif component then
        kept = format.same(note.value, valueAt(typeName, component.values, note.path))
      end
      if not kept then
        out.values[typeName] = out.values[typeName] or {}
        out.values[typeName][key] = note
      end
    end
  end
  return out
end

-- What a value that names a file, a node or a component shows, as only the game's scripts change it (DESIGN 12.6): a node, or a component's,
-- by the node's name, and a file by its path.
---@param decl table
---@param value any what the game sent: a node's number, a path, or a table with one; nil or false for none
---@return string
local function shownAs(decl, value)
  if not value then
    return "(none)"
  elseif decl.kind == "font" then
    return ("%s, %s"):format(value.path or "default font", value.size)
  elseif type(value) == "table" then
    return value.path or "(none)"
  elseif decl.kind == "node" or decl.kind == "component" then
    for _, other in ipairs(nodeview.running().tree or {}) do
      if other.n == value then
        return other.name ~= "" and other.name or "(no name)"
      end
    end
  end
  return tostring(value)
end

-- Gives set each value that differs, by its path: a control inside a group or a list gives the whole property, and the game gets the one
-- value that the user changed (DESIGN 12.6).
---@param decl table
---@param was any what the game has
---@param is any
---@param path (string|integer)[]
---@param set fun(path: (string|integer)[], value: any)
local function setChanged(decl, was, is, path, set)
  if format.same(was, is) then
    return
  elseif decl.kind ~= "group" and decl.kind ~= "list" and decl.kind ~= "values" then
    set(path, is)
    return
  end
  for step, value in pairs(is) do
    local inside = format.copy(path)
    inside[#inside + 1] = step
    setChanged(declInside(decl, step), (was or {})[step], value, inside, set)
  end
end

---The running game's chosen node: a change is sent to the game (DESIGN 12.6).
---@param self onlr.editor.Inspector
---@param out ui.Element[]
function inspectorrunning.build(self, out)
  local running = nodeview.running()
  local node
  for _, n in ipairs(running.values or {}) do
    if n.n == shared.runningNode then
      node = n
    end
  end
  out[#out + 1] = ui.notice("info", fields.RUNNING)
  if not node then
    out[#out + 1] = fields.empty("No running node selected.")
    return
  end
  local key = "run" .. node.n
  local held, noFile = heldBy(node)
  local changes = unkept(node, held)

  -- A row's title and its Keep (DESIGN 12.6): while the user changed one of its values and the node file has another, the title is in the
  -- accent, as a changed value's is in a node file's card, and Keep writes what the user set into the node file, as one change of the
  -- history. A Keep that cannot is dimmed, and says why.
  ---@param id string the row's id, which Keep's adds `:keep` to
  ---@param title string
  ---@param kept table? the node's change that Keep writes, as project.setNodes takes it; nil when nothing changed
  ---@param refusal string? why it cannot be kept, if it cannot
  ---@param slot string? where Keep stands, the row's end when left out
  ---@return string|table title, ui.Element|false keep
  local function keep(id, title, kept, refusal, slot)
    if not kept then
      return title, false
    end
    return { { text = title, color = "accent" } }, ui.button("Keep", { id = id .. ":keep", slot = slot or "end", disabled = refusal ~= nil,
      tooltip = refusal or ("Write the value you set into %s"):format(node.file), onClick = function()
        project.setNodes(node.file, { [node.path] = kept }, "Keep " .. title)
      end })
  end
  local function lockedIn(key)
    return rows.isLocked(node.file, { node.path }, key) and ("Locked in %s"):format(node.file) or nil
  end
  local function keepFields(id, title, names)
    local kept, why = {}, noFile
    for _, name in ipairs(names) do
      kept[name] = changes.fields[name]
      why = why or changes.fields[name] ~= nil and lockedIn(name) or nil
    end
    return keep(id, title, next(kept) and { fields = kept } or nil, why)
  end
  -- the same of a component's values, by their keys (resolve.keyOf)
  local function keepValues(typeName, id, title, keys, decl, slot)
    local component, kept, why = held and held.components[typeName], {}, noFile
    local values = component and component.values or {}
    if held and not component then
      why = ("Added while playing, so %s has no %s on this node"):format(node.file, typeName)
    end
    for _, key in ipairs(keys) do
      local note = (changes.values[typeName] or {})[key]
      local path = {} -- to the groups and the lists that hold the value, and to itself
      for i, step in ipairs(note and note.path or {}) do
        if type(step) == "number" and #(valueAt(typeName, values, path) or {}) ~= #(valueAt(typeName, node.components[typeName], path) or {}) then
          why = why or ("The game changed this list, so its items are not those of %s"):format(node.file)
        end
        path[i] = step
        why = why or lockedIn(typeName .. "." .. resolve.keyOf(path))
      end
      if note then
        resolve.put(kept, values, note.path, note.value)
      end
    end
    if next(kept) and decl and (decl.options or {}).translate then
      -- a translated text's node file holds a key, such as menu.start, where the game has the language's text (DESIGN 7.4)
      why = why or ("%s has a translation key here, not a text"):format(node.file)
    end
    return keep(id, title, next(kept) and { values = { [typeName] = kept } } or nil, why, slot)
  end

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
  local function ownRow(title, names, control)
    local shown, kept = keepFields(key .. ":" .. names[1], title, names)
    own[#own + 1] = property(shown, nil, { control, kept })
  end
  ownRow("Active", { "active" },
    ui.toggle(node.active == true, { id = key .. ":active", tooltip = "Enable or disable this node", onChange = setField("active") }))
  ownRow("Name", { "name" }, text(key .. ":name", node.name, setField("name")))
  ownRow("Tags", { "tags" }, tags.control(self.panel, key .. ":tags", { node }, function(tag, on)
    nodeview.set({ node = node.n, field = "tags", value = tags.with(node, tag, on) })
  end))
  -- each row of FIELDS, its label and its fields side by side, as a node file's (DESIGN 13.4)
  for _, row in ipairs(FIELDS) do
    local parts, names = {}, {}
    for i = 2, #row do
      local name = row[i][1]
      local decl, value, set = nil, node[name], setField(name)
      if name == "rot" then
        decl, value, set = inDegrees({ kind = "number" }, value, set)
      end
      local control = number({}, key .. ":" .. name, value, set, decl)
      names[#names + 1] = name
      parts[#parts + 1] = row[i][3] and labelled(row[i][3], row[i][4], control) or control
    end
    ownRow(row[1], names, #parts > 1 and ui.row({ gap = 4, grow = 1, align = "center" }, parts) or parts[1])
  end
  out[#out + 1] = ui.column({ id = key .. ":own", gap = 6 }, own)

  for _, typeName in ipairs(node.order or {}) do
    local values = node.components[typeName]
    local info = project.typeInfo(typeName)
    local cid = key .. ":" .. typeName
    local function setValue(path, value)
      nodeview.set({ node = node.n, component = typeName, path = path, value = value })
    end
    local function setProperty(decl)
      return function(value, live)
        if not live then
          setChanged(decl, values[decl.name], value, { decl.name }, setValue)
        end
      end
    end
    ---@type onlr.editor.RunningRows
    local running = {
      shown = shownAs,
      keep = function(id, title, keys, decl)
        return keepValues(typeName, id, title, keys, decl)
      end,
    }
    local subject = { file = node.file, paths = {}, nodes = { node }, tree = { index = {} }, running = running }
    -- the component's on and off is in its heading, at the right, with its Keep
    local neededBy = values.enabled == true and project.neededBy(node, typeName) or {}
    local _, keepEnabled = keepValues(typeName, cid .. ":enabled", "Enabled", { "enabled" }, nil, "heading")
    local body = {
      rows.openType(cid, typeName),
      keepEnabled,
      ui.toggle(values.enabled == true, { id = cid .. ":enabled", slot = "heading", disabled = #neededBy > 0,
        tooltip = #neededBy > 0 and needsIt(neededBy) or "Enable or disable this component", onChange = function(on)
          setValue({ "enabled" }, on)
        end }),
    }
    -- the rows of a node file's card (DESIGN 13.4): those whose when holds, an angle in degrees, and a pair, such as width and height, on
    -- one row, here with no link, as each value goes alone
    local function holds(conditions)
      return rows.matchesWhen(conditions, function(name) return values[name] end)
    end
    local props = info and info.properties or {}
    local i = 1
    while i <= #props do
      local decl, other = props[i], props[i + 1]
      local id = cid .. ":" .. decl.name
      local spec = matchPair(decl, other, holds)
      if spec then
        local parts = {}
        for _, one in ipairs({ decl, other }) do
          parts[#parts + 1] = labelled(shortLabel(one.name), (one.options or {}).description or format.words(one.name),
            number(subject, cid .. ":" .. one.name, values[one.name], setProperty(one), one))
        end
        local title, kept = keepValues(typeName, id, spec.label, { decl.name, other.name })
        body[#body + 1] = property(title, nil, { ui.row({ gap = 4, grow = 1, align = "center" }, parts), kept })
      elseif holds((decl.options or {}).when) then
        rows.rows(self, subject, body, id, rows.settleAngles(decl, holds), values[decl.name], setProperty(decl), nil, nil, nil, nil, decl.name)
      end
      i = i + (spec and 2 or 1)
    end
    out[#out + 1] = ui.section(rows.typeHeading(typeName), { id = cid, tooltip = rows.typeTooltip(typeName) }, body)
  end
end

return inspectorrunning
