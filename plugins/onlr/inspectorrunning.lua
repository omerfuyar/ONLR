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

-- The kinds whose values the user can change while the game plays; a value of another kind is only shown.
local VALUES = { bool = true, integer = true, number = true, string = true, choice = true, color = true, vector = true, vector3 = true }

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

-- What the user changed in a running node and its node file does not have (DESIGN 12.6): fields, and components' values by type, as
-- project.setNodes takes them.
---@param node table
---@param held onlr.editor.Node?
---@return { fields: table<string, any>, values: table<string, table<string, any>> }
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
  for typeName, values in pairs(change.values) do
    local component = held and held.components[typeName]
    local whole = component and resolve.withDefaults(component.values, project.typeInfo(typeName)) or {}
    whole.enabled = whole.enabled ~= false
    for name, value in pairs(values) do
      if not component or not format.same(value, whole[name]) then
        out.values[typeName] = out.values[typeName] or {}
        out.values[typeName][name] = value
      end
    end
  end
  return out
end

-- What a value that the user cannot change shows: a node, or a component's, by the node's name, and a file by its path (DESIGN 12.6).
---@param decl table
---@param value any what the game sent: a node's number, a path, or a table
---@return string
local function shownAs(decl, value)
  if value == nil then
    return "(none)"
  elseif type(value) == "table" then
    return value.path or "(a table)"
  elseif decl.kind == "node" or decl.kind == "component" then
    for _, other in ipairs(nodeview.running().tree or {}) do
      if other.n == value then
        return other.name ~= "" and other.name or "(no name)"
      end
    end
  end
  return tostring(value)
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
  ---@param names string[] the row's fields, or its properties of the component typeName
  ---@param typeName string?
  ---@param refusal string? why the row's value cannot be kept, if it cannot
  ---@return string|table title, ui.Element|false keep
  local function keep(id, title, names, typeName, refusal)
    local from = (typeName and changes.values[typeName] or not typeName and changes.fields) or {}
    local why = noFile or refusal
    if held and typeName and not held.components[typeName] then
      why = ("Added while playing, so %s has no %s on this node"):format(node.file, typeName)
    end
    local kept = {}
    for _, name in ipairs(names) do
      kept[name] = from[name]
      if from[name] ~= nil and held and rows.isLocked(node.file, { node.path }, typeName and typeName .. "." .. name or name) then
        why = why or ("Locked in %s"):format(node.file)
      end
    end
    if next(kept) == nil then
      return title, false
    end
    return { { text = title, color = "accent" } }, ui.button("Keep", {
      -- a component's on and off is in its heading
      id = id .. ":keep", slot = names[1] == "enabled" and "heading" or "end", disabled = why ~= nil,
      tooltip = why or ("Write the value you set into %s"):format(node.file), onClick = function()
        project.setNodes(node.file, { [node.path] = typeName and { values = { [typeName] = kept } } or { fields = kept } }, "Keep " .. title)
      end })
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
    local shown, kept = keep(key .. ":" .. names[1], title, names)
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
      local control = number(key .. ":" .. name, value, set, decl)
      names[#names + 1] = name
      parts[#parts + 1] = row[i][3] and labelled(row[i][3], row[i][4], control) or control
    end
    ownRow(row[1], names, #parts > 1 and ui.row({ gap = 4, grow = 1, align = "center" }, parts) or parts[1])
  end
  out[#out + 1] = ui.column({ id = key .. ":own", gap = 6 }, own)

  local types = {}
  for typeName in pairs(node.components or {}) do
    types[#types + 1] = typeName
  end
  table.sort(types)
  for _, typeName in ipairs(types) do
    local values = node.components[typeName]
    local info = project.typeInfo(typeName)
    local cid = key .. ":" .. typeName
    local function setProperty(name)
      return function(value, live)
        if not live then
          nodeview.set({ node = node.n, component = typeName, property = name, value = value })
        end
      end
    end
    -- the component's on and off is in its heading, at the right, with its Keep
    local neededBy = values.enabled == true and project.neededBy(node, typeName) or {}
    local _, keepEnabled = keep(cid .. ":enabled", "Enabled", { "enabled" }, typeName)
    local body = {
      rows.openType(cid, typeName),
      keepEnabled,
      ui.toggle(values.enabled == true, { id = cid .. ":enabled", slot = "heading", disabled = #neededBy > 0,
        tooltip = #neededBy > 0 and needsIt(neededBy) or "Enable or disable this component", onChange = setProperty("enabled") }),
    }
    local props = info and info.properties or {}
    local i = 1
    while i <= #props do
      local decl = props[i]
      local id, value = cid .. ":" .. decl.name, values[decl.name]
      local description = (decl.options or {}).description
      -- a pair, such as width and height, shares one row, as in a node file's card (DESIGN 13.4); no link, as each value goes alone
      local spec = matchPair(decl, props[i + 1], function() return true end)
      if spec then
        local parts, names = {}, {}
        for _, one in ipairs({ decl, props[i + 1] }) do
          names[#names + 1] = one.name
          parts[#parts + 1] = labelled(shortLabel(one.name), (one.options or {}).description or shared.words(one.name),
            number(cid .. ":" .. one.name, values[one.name], setProperty(one.name), one))
        end
        local title, kept = keep(id, spec.label, names, typeName)
        body[#body + 1] = property(title, nil, { ui.row({ gap = 4, grow = 1, align = "center" }, parts), kept })
        i = i + 1
      elseif VALUES[decl.kind] then
        -- a translated text's node file holds a key, such as menu.start, where the game has the language's text (DESIGN 7.4)
        local title, kept = keep(id, shared.words(decl.name), { decl.name }, typeName,
          (decl.options or {}).translate and node.file and ("%s has a translation key here, not a text"):format(node.file) or nil)
        body[#body + 1] = property(title, description, {
          rows.control(self, { tree = { index = {} } }, id, decl, value, setProperty(decl.name)), kept,
        })
      else
        body[#body + 1] = property(shared.words(decl.name), description, { ui.text(shownAs(decl, value), { grow = 1 }) })
      end
      i = i + 1
    end
    out[#out + 1] = ui.section(rows.typeHeading(typeName), { id = cid, tooltip = rows.typeTooltip(typeName) }, body)
  end
end

return inspectorrunning
