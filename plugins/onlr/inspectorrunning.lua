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
local changes = require("runningchanges")
local rows = require("inspectorrows")
local anchors = require("anchors")
local setby = require("setby")

local STYLES = ui.styles()
local FIELDS = rows.FIELDS
local property, number, pairNumber, labelled, inDegrees, text = rows.property, rows.number, rows.pairNumber, rows.labelled, rows.inDegrees, rows.text
local shortLabel, matchPair, needsIt = rows.shortLabel, rows.matchPair, rows.needsIt

---What the rows of a running component have in place of a node file's locks, marks, resets and lists (inspectorrows.lua).
---@class onlr.editor.RunningRows
---@field keep fun(id: string, title: string, keys: string[]): string|table, ui.Element|false a row's title and its Keep
---@field shown fun(decl: table, value: any): string what a value that the user cannot change shows
---@field addItem fun(key: string, place: integer, item: any) adds an item to the list of that key, at its place in it
---@field removeItem fun(key: string, place: integer)

local inspectorrunning = {}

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

---What Keep writes of a running component's values that the user changed, by their keys (resolve.keyOf), as project.setNodes takes it, and why it
---cannot, if it cannot; nil when none of them changed.
---@param node table what the game sent of the node
---@param held onlr.editor.Node? changes.heldBy's
---@param unkept { values: table<string, table<string, onlr.editor.RunningNote>> } changes.unkept's
---@param typeName string
---@param keys string[]
---@param why string? why nothing of the node can be kept
---@return table<string, any>? kept
---@return string? refusal
function inspectorrunning.kept(node, held, unkept, typeName, keys, why)
  local component, kept = held and held.components[typeName], {}
  local values = component and component.values or {}
  local function lockedIn(key)
    return rows.isLocked(node.file, { node.path }, key) and ("Locked in %s"):format(node.file) or nil
  end
  if held and not component then
    why = ("Added while playing, so %s has no %s on this node"):format(node.file, typeName)
  end
  for _, key in ipairs(keys) do
    local note = (unkept.values[typeName] or {})[key]
    if note then
      why = why or changes.refusal(node, typeName, values, note)
      local path = {} -- to the groups and the lists that hold the value, and to itself
      for i, step in ipairs(note.path) do
        path[i] = step
        why = why or lockedIn(typeName .. "." .. resolve.keyOf(path))
      end
      if note.from and rows.hasLockedAtOrInside(node.file, { node.path }, typeName .. "." .. key) then
        why = why or ("A value in it is locked in %s"):format(node.file)
      end
      resolve.put(kept, values, note.path, note.value)
    end
  end
  return next(kept) and kept or nil, why
end

---The running game's chosen node: a change is sent to the game (DESIGN 12.6).
---@param self onlr.editor.Inspector
---@param out ui.Element[]
function inspectorrunning.build(self, out)
  local running = nodeview.running()
  local runningTree = running.tree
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
  local held, noFile = changes.heldBy(node)
  local unkept = changes.unkept(node, held)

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
      kept[name] = unkept.fields[name]
      why = why or unkept.fields[name] ~= nil and lockedIn(name) or nil
    end
    return keep(id, title, next(kept) and { fields = kept } or nil, why)
  end
  -- the same of a component's values, by their keys (resolve.keyOf)
  local function keepValues(typeName, id, title, keys, slot)
    local kept, why = inspectorrunning.kept(node, held, unkept, typeName, keys, noFile)
    return keep(id, title, kept and { values = { [typeName] = kept } } or nil, why, slot)
  end

  -- the game follows a drag, as the preview does in a node file (DESIGN 13.4)
  local function setField(field)
    return function(value, live)
      changes.set(key .. ":" .. field, node, { fields = { [field] = value } }, live)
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
    setField("tags")(tags.with(node, tag, on))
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
      local control = number({ cancel = changes.cancel }, key .. ":" .. name, value, set, decl)
      names[#names + 1] = name
      parts[#parts + 1] = row[i][3] and labelled(row[i][3], anchors.describe({ node }, name, true) or row[i][4], control) or control
    end
    ownRow(row[1], names, #parts > 1 and ui.row({ gap = 4, grow = 1, align = "center" }, parts) or parts[1])
  end
  out[#out + 1] = ui.column({ id = key .. ":own", gap = 6 }, own)

  for _, typeName in ipairs(node.order or {}) do
    local values = node.components[typeName]
    local info = project.typeInfo(typeName)
    local cid = key .. ":" .. typeName
    local function setProperty(name)
      return function(value, live)
        -- another side of its anchor leaves the node where it is, as in a node file
        local field, position = anchors.kept(typeName == "onlr.anchor" and node.anchor or nil, name, value)
        changes.set(cid .. ":" .. name, node, { fields = field and { [field] = position }, values = { [typeName] = { [name] = value } } }, live)
      end
    end
    -- the path to an item of the list of that key
    local function itemPath(key, place)
      local path = resolve.pathOf(key)
      path[#path + 1] = place
      return path
    end
    ---@type onlr.editor.RunningRows
    local running = {
      shown = shownAs,
      keep = function(id, title, keys)
        return keepValues(typeName, id, title, keys)
      end,
      addItem = function(key, place, item)
        changes.addItem(node, typeName, itemPath(key, place), item)
      end,
      removeItem = function(key, place)
        changes.removeItem(node, typeName, itemPath(key, place))
      end,
    }
    local subject = { file = node.file, paths = {}, nodes = { node }, tree = { index = {} }, running = running, cancel = changes.cancel }
    -- the component's on and off is in its heading, at the right, with its Keep
    local neededBy = values.enabled == true and project.neededBy(node, typeName, nil, runningTree) or {}
    local _, keepEnabled = keepValues(typeName, cid .. ":enabled", "Enabled", { "enabled" }, "heading")
    local body = {
      rows.openType(cid, typeName),
      keepEnabled,
      ui.toggle(values.enabled == true, { id = cid .. ":enabled", slot = "heading", disabled = #neededBy > 0,
        tooltip = #neededBy > 0 and needsIt(neededBy) or "Enable or disable this component", onChange = setProperty("enabled") }),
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
          local why = setby.why({ node }, typeName, one.name, true)
          local settled = rows.settleAngles(one, holds)
          local control = pairNumber(subject, cid .. ":" .. one.name, values[one.name], setProperty(one.name), settled)
          parts[#parts + 1] = labelled(shortLabel(one.name), why or (one.options or {}).description or format.words(one.name),
            why and rows.setElsewhere(control, why) or control)
        end
        local title, kept = keepValues(typeName, id, spec.label, { decl.name, other.name })
        body[#body + 1] = property(title, nil, { ui.row({ gap = 4, grow = 1, align = "center" }, parts), kept })
      elseif holds((decl.options or {}).when) then
        rows.rows(self, subject, body, id, rows.settleAngles(decl, holds), values[decl.name], setProperty(decl.name), nil, nil, nil, nil, decl.name)
      end
      i = i + (spec and 2 or 1)
    end
    out[#out + 1] = ui.section(rows.typeHeading(typeName), { id = cid, tooltip = rows.typeTooltip(typeName) }, body)
  end
end

return inspectorrunning
