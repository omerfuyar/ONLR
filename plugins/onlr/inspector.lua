-- The inspector (DESIGN 13.4): the chosen nodes' own fields, then each of their components under its type's name,
-- with one row for each property and the control of its kind (DESIGN 6.2).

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
local tilepanels = require("tilepanels")
local tags = require("tags")
local applybase = require("applybase")

local STYLES = ui.styles()
local STATE_VERSION = 1

-- The values that Copy Values kept, with their component's type, for Paste Values.
---@type { type: string, values: table }?
local copied

-- A value that differs among the chosen nodes: its control shows empty.
local MIXED = {}

-- A card holds a component or the node's own fields: ui's section, a box that folds, or for the node's fields its look alone, as a box
-- that has no heading (DESIGN 13.4). The room between two cards.
local CARD_GAP = 8

-- A component's heading: a picture of where its type comes from, its file's in the files panel, then its name; and the tooltip that
-- names its file (DESIGN 13.4). A type that the project does not have shows its name alone.
local function typeHeading(typeName)
  local source = shared.typeSource(typeName)
  return source and { { icon = source.icon, color = source.color }, " " .. typeName } or typeName
end
local function typeTooltip(typeName)
  local source = shared.typeSource(typeName)
  local info = project.typeInfo(typeName)
  local from = source and ("From " .. source.file) or nil
  if info and info.description then
    return from and (info.description .. " " .. from) or info.description
  end
  return from
end

-- Why a component stays on its node, and on: the components that need it (DESIGN 6.6, 13.4).
local function needsIt(neededBy)
  return table.concat(neededBy, ", ") .. (#neededBy > 1 and " need it" or " needs it")
end

-- The Open button in a component's heading, which opens its type's script or graph where it is edited, as the files panel's double
-- click does (DESIGN 13.4); a type with no file of the project's has none.
local function openType(cid, typeName)
  local file = project.typeFile(typeName)
  if file == "" then
    return false
  end
  return fields.openButton(cid, file, "script", "heading")
end

local same, copy = format.same, format.copy

-- The one value that every node gives, or MIXED.
local function common(nodes, get)
  local value = get(nodes[1])
  for i = 2, #nodes do
    if not same(get(nodes[i]), value) then
      return MIXED
    end
  end
  return value
end

-- A row of a value: ui's property, its name, then its controls at the row's right edge, the names of a card sharing one width, a lock in
-- the slot at its start and a mark or a button in the slot at its end (DESIGN 13.4).
-- drop: the row's onDragOver and onDrop, when it takes a dragged file or node (Inspector:dropProps); ui marks it while data that it takes
-- is dragged over it (OpenECS-std DESIGN 5)
local function property(name, tooltip, children, drop)
  return ui.property(name, {
    tooltip = tooltip,
    onDragOver = drop and drop.onDragOver,
    onDrop = drop and drop.onDrop,
  }, children)
end

-- Dims a made control and all in it, as ui's disabled does for a container's children when it is made: a locked value's control keeps
-- its place, so locking moves nothing (DESIGN 13.4).
local function disable(element)
  element.disabled = true
  for _, child in ipairs(element.children or {}) do
    disable(child)
  end
  return element
end

-- An element that goes in a property's slot at its end, such as a value's Reset; false for none.
local function atEnd(element)
  if element then
    element.slot = "end"
  end
  return element or false
end

-- A number field fills its part of the row, as every field of a property does, sharing it with a vector's or a colour's others, with its
-- number at its left and at most 3 digits after the point; typing in one shows the whole number (DESIGN 13.4). Beside a slider it keeps a
-- width, so the slider takes the room.
local SLIDER_NUMBER_WIDTH, NUMBER_DIGITS = 64, 3

-- A number's control: a number field, or an empty text field while the nodes differ. A drag sideways gives set each number with live
-- true, which the preview shows at once, and its release the one the history keeps, or Escape the one it started from; a typed number
-- waits for Return (DESIGN 13.4).
local function number(id, value, set, decl, width)
  local options = decl and decl.options or {}
  local grow = width and 0 or 1
  if value == MIXED or type(value) ~= "number" then
    return ui.field("", { id = id, width = width, grow = grow, tooltip = "Selected nodes have different values; Enter sets all", onSubmit = function(text)
      local n = tonumber(text)
      if n then
        set(n)
      end
    end })
  end
  return ui.number(value, {
    id = id, grow = grow, width = width, digits = NUMBER_DIGITS, min = options.min, max = options.max,
    step = decl and decl.kind == "integer" and 1 or nil,
    unit = options.degrees and "°" or options.unit,
    tooltip = (options.degrees and "Shown in degrees (stored as radians). " or "") .. "Enter confirms, Up/Down steps, drag to scrub",
    onChange = function(n, dragging)
      if dragging then
        set(n, true)
      end
    end,
    onSubmit = function(n)
      set(n)
    end,
  })
end

local function round(n)
  return n and math.floor(n * 1000 + 0.5) / 1000
end

-- An angle's field: the inspector shows and takes degrees, and the file and scripts keep LÖVE's radians (DESIGN 6.2). Gives the
-- declaration, the value and the setter in degrees.
local function inDegrees(decl, value, set)
  local options = {}
  for k, v in pairs(decl.options or {}) do
    options[k] = v
  end
  options.angle, options.degrees = nil, true
  options.min, options.max = round(options.min and math.deg(options.min)), round(options.max and math.deg(options.max))
  if type(value) == "number" then
    value = round(math.deg(value))
  end
  return { kind = decl.kind, name = decl.name, default = decl.default, options = options }, value, function(degrees, live)
    set(math.rad(degrees), live)
  end
end

local function isList(t)
  return type(t) == "table" and t[1] ~= nil
end

local function matchesScalarOrList(value, wanted)
  if type(wanted) == "table" then
    for _, each in ipairs(wanted) do
      if each == value then
        return true
      end
    end
    return false
  end
  return wanted == value
end

-- Whether values from getValue(name) satisfy every condition in `conditions` (DESIGN 6.2).
-- A condition value is a scalar, a list of scalars, or an operator table { not, set, min, max }.
local function matchesWhen(conditions, getValue)
  for other, wanted in pairs(conditions or {}) do
    local value = getValue(other)
    if value ~= MIXED then
      if isList(wanted) or type(wanted) ~= "table" then
        if not matchesScalarOrList(value, wanted) then
          return false
        end
      else
        if wanted["not"] ~= nil and matchesScalarOrList(value, wanted["not"]) then
          return false
        end
        if wanted.set ~= nil then
          local isSet = value ~= nil and value ~= ""
          if isSet ~= wanted.set then
            return false
          end
        end
        if wanted.min ~= nil and (type(value) ~= "number" or value < wanted.min) then
          return false
        end
        if wanted.max ~= nil and (type(value) ~= "number" or value > wanted.max) then
          return false
        end
      end
    end
  end
  return true
end

-- A declaration whose angle option in when's form is made true or false by the component's values (DESIGN 6.2), with its
-- group's fields and its list's item; holds tells whether the component's values have the ones that a table names.
local function settleAngles(decl, holds)
  if not decl then
    return nil
  end
  local settled = {}
  for k, v in pairs(decl) do
    settled[k] = v
  end
  if decl.options and type(decl.options.angle) == "table" then
    settled.options = {}
    for k, v in pairs(decl.options) do
      settled.options[k] = v
    end
    settled.options.angle = holds(decl.options.angle)
  end
  if decl.fields then
    settled.fields = {}
    for i, field in ipairs(decl.fields) do
      settled.fields[i] = settleAngles(field, holds)
    end
  end
  settled.item = settleAngles(decl.item, holds)
  return settled
end

local function text(id, value, set, valid, tooltip)
  return ui.field(value ~= MIXED and type(value) == "string" and value or "", { id = id, grow = 1, valid = valid, tooltip = tooltip or "Press Enter to apply", onSubmit = function(new)
    set(new)
  end })
end

-- A dropdown of the properties of the first chosen node's components, as type.property, that a save keeps, as the preview says (DESIGN
-- 7.3, 12.5).
local function propertyPick(subject, id, value, set)
  local names = {}
  local node = subject.nodes[1]
  local types = {}
  for typeName in pairs(node and node.components or {}) do
    if typeName ~= "onlr.saved" then
      types[#types + 1] = typeName
    end
  end
  table.sort(types)
  for _, typeName in ipairs(types) do
    local info = project.typeInfo(typeName)
    for _, decl in ipairs(info and info.properties or {}) do
      if decl.kept then
        names[#names + 1] = typeName .. "." .. decl.name
      end
    end
  end
  local selected = 0
  for i, name in ipairs(names) do
    if name == value then
      selected = i
    end
  end
  if selected == 0 and type(value) == "string" and value ~= "" and value ~= MIXED then
    table.insert(names, 1, value)
    selected = 1
  end
  return ui.dropdown(selected, names, { id = id, grow = 1,
    tooltip = #names == 0 and "No saveable properties on this node"
      or "Serializable component property on this node", onChange = function(i)
      set(names[i])
    end })
end

-- The values that the user locked, an editor's setting of the project kept in .onlr/editor.lua as the eye and the lock are (DESIGN 13.3,
-- 13.4): by node file, then node, then the property's key, such as onlr.sprite.color, or posX for a node's own field.
local function lockedValues()
  local all = project.setting("lockedValues")
  return type(all) == "table" and all or {}
end

-- Whether a value is locked on one of the nodes; key is one value's, or a list of a row's values, such as a node's Position's.
local function isLocked(file, paths, key)
  local byNode = lockedValues()[file]
  for _, path in ipairs(type(byNode) == "table" and paths or {}) do
    for _, each in ipairs(type(key) == "table" and key or { key }) do
      if type(byNode[path]) == "table" and byNode[path][each] then
        return true
      end
    end
  end
  return false
end

-- Whether lock key k belongs to a field or item strictly inside prefix (using "." for group fields and "#" for list items).
local function isDescendantKey(k, prefix)
  local n = #prefix
  if #k <= n + 1 or k:sub(1, n) ~= prefix then
    return false
  end
  local sep = k:sub(n + 1, n + 1)
  return sep == "." or sep == "#"
end

-- Counts distinct locked keys strictly inside prefix across the given node paths.
local function countLockedInside(file, paths, prefix)
  local byNode = lockedValues()[file]
  local seen, count = {}, 0
  for _, path in ipairs(type(byNode) == "table" and paths or {}) do
    local keys = type(byNode[path]) == "table" and byNode[path] or nil
    for k, on in pairs(keys or {}) do
      if on and isDescendantKey(k, prefix) and not seen[k] then
        seen[k] = true
        count = count + 1
      end
    end
  end
  return count
end

-- Whether prefix itself or any field/item inside it is locked on any of paths.
local function hasLockedAtOrInside(file, paths, prefix)
  return isLocked(file, paths, prefix) or countLockedInside(file, paths, prefix) > 0
end

-- Shifts list-item lock keys down when item removedIndex is deleted from listKey (DESIGN 13.4).
local function shiftListLocks(file, paths, listKey, removedIndex)
  local all = format.copy(lockedValues())
  local byNode = type(all[file]) == "table" and all[file] or nil
  if not byNode then
    return
  end
  local prefix = listKey .. "#"
  local n = #prefix
  local changed = false
  for _, path in ipairs(paths) do
    local keys = type(byNode[path]) == "table" and byNode[path] or nil
    if keys then
      local updated, nodeChanged = {}, false
      for k, on in pairs(keys) do
        if on then
          if #k > n and k:sub(1, n) == prefix then
            local numStr, rest = k:sub(n + 1):match("^(%d+)(.*)$")
            local idx = numStr and tonumber(numStr)
            if idx and (rest == "" or rest:sub(1, 1) == "." or rest:sub(1, 1) == "#") then
              if idx == removedIndex then
                nodeChanged = true
              elseif idx > removedIndex then
                updated[prefix .. (idx - 1) .. rest] = true
                nodeChanged = true
              else
                updated[k] = true
              end
            else
              updated[k] = true
            end
          else
            updated[k] = true
          end
        end
      end
      if nodeChanged then
        changed = true
        byNode[path] = next(updated) and updated or nil
      end
    end
  end
  if changed then
    all[file] = next(byNode) and byNode or nil
    project.setSetting("lockedValues", all)
  end
end

-- Locks the value, or each of a row's, on every node, or unlocks them on every node while one has one locked.
local function toggleLock(file, paths, key)
  local all = format.copy(lockedValues())
  local byNode = type(all[file]) == "table" and all[file] or {}
  local on = not isLocked(file, paths, key)
  for _, path in ipairs(paths) do
    local keys = type(byNode[path]) == "table" and byNode[path] or {}
    for _, each in ipairs(type(key) == "table" and key or { key }) do
      keys[each] = on or nil
    end
    byNode[path] = next(keys) and keys or nil
  end
  all[file] = next(byNode) and byNode or nil
  project.setSetting("lockedValues", all)
end

---A value's lock, the small lock at its row's start: shut, in the accent colour, while locked, and open and dimmed otherwise.
---@class onlr.editor.Lock
---@field on boolean
---@field element ui.Element

---@param containerPrefix? string
---@return onlr.editor.Lock
local function lockOf(id, file, paths, key, containerPrefix)
  local on = isLocked(file, paths, key)
  local inside = (not on and containerPrefix) and countLockedInside(file, paths, containerPrefix) or 0
  local tip = on and "Locked in Inspector (click to unlock)"
    or inside > 0 and ("Lock value in Inspector (%d locked inside)"):format(inside)
    or "Lock value in Inspector"
  return { on = on, element = ui.row({ id = id .. ":lock", slot = "start", padding = 2, stretch = false, hoverBackground = "buttonHover", onClick = function()
    toggleLock(file, paths, key)
  end, tooltip = tip },
    { ui.icon(on and "lock" or "lockOpen", { color = on and "accent" or "textDim" }) }) }
end

---A panel of the inspector.
---@class onlr.editor.Inspector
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

-- A file's field, with the button of its list beside it: ONLR's reference row (DESIGN 13.4).
function Inspector:fileRow(id, value, kind, extensions, set, valid)
  return fields.reference(self.panel, id, value ~= MIXED and value or nil, { kind = kind, extensions = extensions, set = set, valid = valid })
end

-- The control of a property's kind. set gets the new value; drops notes the rows that take a dragged file or node.
function Inspector:control(subject, id, decl, value, set)
  local kind = decl.kind
  local options = decl.options or {}
  if kind == "number" and options.angle == true then
    decl, value, set = inDegrees(decl, value, set)
    options = decl.options
  end
  if kind == "bool" then
    return ui.toggle(value == true, { id = id, tooltip = "Toggle on/off", onChange = set })
  elseif (kind == "integer" or kind == "number") and type(options.min) == "number" and type(options.max) == "number" and type(value) == "number" then
    -- A number with a range shows a slider beside its field (similar to Unity's Range); the preview follows its drag, and its release is one
    -- change.
    local field = number(id, value, set, decl, SLIDER_NUMBER_WIDTH)
    return ui.row({ gap = 4, grow = 1, align = "center" }, {
      ui.slider(value, { id = id .. ":slide", grow = 1, min = options.min, max = options.max, step = kind == "integer" and 1 or nil,
        tooltip = ("Range: %s to %s"):format(options.min, options.max), onChange = function(v, dragging)
          if dragging then
            set(v, true)
          end
        end, onSubmit = function(v)
          set(v)
        end }),
      field,
    })
  elseif kind == "integer" or kind == "number" then
    return number(id, value, set, decl)
  elseif kind == "string" and options.pick == "name" then
    -- the names of the files of a folder of the project, without their endings, such as a language's (DESIGN 6.2, 11.16)
    local names = {}
    for _, entry in ipairs(project.folder() ~= "" and format.list(project.folder() .. options.folder) or {}) do
      local name = entry.type ~= "folder" and entry.name:match("^(.+)%.[^.]+$")
      if name then
        names[#names + 1] = name
      end
    end
    table.sort(names)
    local selected = 0
    for i, name in ipairs(names) do
      if name == value then
        selected = i
      end
    end
    if selected == 0 and type(value) == "string" and value ~= "" then
      table.insert(names, 1, value)
      selected = 1
    end
    return ui.dropdown(selected, names, { id = id, grow = 1,
      tooltip = #names == 0 and ("Folder %s/ is empty"):format(options.folder)
        or ("File in %s/"):format(options.folder), onChange = function(i)
        set(names[i])
      end })
  elseif kind == "string" and options.pick == "property" then
    -- the properties of the chosen nodes' components that a save keeps, as type.property, such as onlr.saved's list (DESIGN 10, 13.4):
    -- those of the first node, as a dropdown; a name that it lacks shows as it is, at the top
    return propertyPick(subject, id, value, set)
  elseif kind == "string" and options.translate == true then
    -- a translated text holds an id, such as menu.start, which the game shows in its language (DESIGN 7.4, 13.4)
    local missing = options.required == true and (value == "" or value == nil)
    return ui.field(value ~= MIXED and type(value) == "string" and value or "", { id = id, grow = 1,
      valid = not missing,
      tooltip = missing and "Required: translation key in languages/ files (e.g. menu.start)" or "Translation key in languages/ files (e.g. menu.start)",
      onSubmit = function(new)
        set(new)
      end })
  elseif kind == "string" then
    local missing = options.required == true and (value == "" or value == nil)
    return text(id, value, set, not missing, missing and "Required: enter a value" or nil)
  elseif kind == "choice" then
    local choices = options.choices or {}
    local selected = 0
    for i, choice in ipairs(choices) do
      if choice == value then
        selected = i
      end
    end
    return ui.dropdown(selected, choices, { id = id, grow = 1, tooltip = "Select an option", onChange = function(choice)
      set(choices[choice])
    end })
  elseif kind == "color" then
    -- the swatch alone fills the row, as its picker has the numbers and a hex field; nodes whose colours differ show it empty, as a
    -- number field shows empty, and a pick gives each of them the colour (DESIGN 13.4)
    local shown = value ~= MIXED and fields.hex(type(value) == "table" and value or {}) or ""
    return ui.color(shown, { id = id .. ":pick", alpha = true, grow = 1,
      tooltip = (value == MIXED and "Selected nodes differ. " or "") .. "Click to open color picker",
      onChange = function(picked)
        set(fields.rgba(picked))
      end })
  elseif kind == "curve" then
    -- a curve is shaped with the pointer (similar to Unity's and Godot's curves), and drawn as the game's onlr.Curve computes it (DESIGN 6.2,
    -- 13.4); while the nodes differ it shows the default, and a change gives every node the same points
    local points = type(value) == "table" and value or decl.default
    return ui.curve(points, { id = id, height = 72, grow = 1, smooth = true, min = options.min, max = options.max, columns = options.columns,
      tooltip = (value == MIXED and "Selected nodes differ. " or "") .. "Click to add a point, drag to move, double-click or Delete to remove, right-click to change mode",
      onChange = function(new, dragging)
        if dragging then
          set(new, true)
        end
      end,
      onSubmit = function(new)
        set(new)
      end })
  elseif kind == "gradient" then
    -- a colour ramp, edited as OpenECS-std's ui.gradient draws it, as the game's onlr.Gradient computes it (DESIGN 6.2, 13.4); while
    -- the nodes differ it shows the default, and a change gives every node the same stops
    return fields.gradient(id, type(value) == "table" and value or decl.default, set, {
      tooltip = (value == MIXED and "Selected nodes differ. " or "") .. "Click to add a stop, drag to move, drag off or Delete to remove" })
  elseif kind == "vector" or kind == "vector3" then
    local fields = kind == "vector" and { "x", "y" } or { "x", "y", "z" }
    local vector = type(value) == "table" and value or {}
    local parts = {}
    for i, field in ipairs(fields) do
      parts[i] = number(id .. ":" .. field, value ~= MIXED and (vector[field] or 0) or MIXED, function(n, live)
        local new = {}
        for _, other in ipairs(fields) do
          new[other] = other == field and n or vector[other] or 0
        end
        set(new, live)
      end)
    end
    return ui.row({ gap = 4, grow = 1 }, parts)
  elseif kind == "sound" then
    -- A sound is a file and whether LÖVE streams it. The node file keeps a path alone while stream is the type's.
    local path, stream = value, options.stream or false
    if type(value) == "table" then
      path = value.path
      if value.stream ~= nil then
        stream = value.stream
      end
    end
    local function write(newPath, newStream)
      if newStream == (options.stream or false) then
        set(newPath)
      else
        set({ path = newPath, stream = newStream })
      end
    end
    local known = path == nil or path == MIXED or path == "" or fs.info(project.folder() .. tostring(path)) ~= nil
    self.rowDrop = { id = id, type = "file-list", set = function(new)
      write(new, stream)
    end }
    return ui.row({ gap = 4, grow = 1, align = "center" }, {
      self:fileRow(id, value ~= MIXED and path or MIXED, "sound", nil, function(new)
        write(new ~= "" and new or nil, stream)
      end, known),
      ui.toggle(value ~= MIXED and stream == true, { id = id .. ":stream", look = "switch", label = "Stream",
        tooltip = "Stream from disk (good for music); off loads whole sound into memory",
        onChange = function(on)
          write(path, on)
        end }),
    })
  elseif kind == "image" or kind == "shader" or kind == "tileset" or kind == "file" or kind == "nodeFile" then
    -- A file is set by dragging it from the files panel onto the row, by the system's dialog, or by typing its path.
    local known = value == nil or value == MIXED or value == "" or fs.info(project.folder() .. tostring(value)) ~= nil
    self.rowDrop = { id = id, type = "file-list", set = set, extensions = options.extensions, nodeFile = kind == "nodeFile" }
    return self:fileRow(id, value, kind, options.extensions, function(new)
      set(new ~= "" and new or nil)
    end, known)
  elseif kind == "font" then
    local font = type(value) == "table" and value or {}
    local known = not font.path or fs.info(project.folder() .. tostring(font.path)) ~= nil
    self.rowDrop = { id = id, type = "file-list", set = function(path)
      set({ path = path, size = font.size or options.size or 12 })
    end }
    return ui.row({ gap = 4, grow = 1 }, {
      self:fileRow(id, value ~= MIXED and font.path or MIXED, "font", nil, function(new)
        set({ path = new ~= "" and new or nil, size = font.size or options.size or 12 })
      end, known),
      number(id .. ":size", value ~= MIXED and (font.size or options.size or 12) or MIXED, function(n, live)
        set({ path = font.path, size = n }, live)
      end),
    })
  elseif kind == "node" or kind == "component" then
    -- A node is set by dragging it from the node hierarchy onto the row, or by Pick and a click on it in a node view or the nodes
    -- panel (similar to Unity's round button) (DESIGN 13.4).
    local named = type(value) == "string" and subject.tree.index[value]
    local shown = value == MIXED and "" or named and (named.name or value) or value and (tostring(value) .. " (no such node)") or "(none)"
    local needs = kind == "component" and decl.type or nil
    self.rowDrop = { id = id, type = "onlr.node", set = set, needs = needs, tree = subject.tree, file = subject.file }
    local waiting = nodeview.picking()
    local mine = waiting ~= nil and waiting.id == id
    return ui.row({ id = id, gap = 4, grow = 1, align = "center" }, {
      ui.text(mine and "Click a node..." or shown, { grow = 1, color = mine and "accent" or value and value ~= MIXED and not named and "error" or nil }),
      fields.pickButton(self.panel, id, function()
        local current = value ~= MIXED and value or nil
        return fields.pickEntries(current, set, fields.nodeItems(subject.tree, needs, current, set))
      end),
      -- Open, as a file's reference has it (DESIGN 13.4): it chooses the node that the reference names, in its file
      ui.button({ ui.icon("fileNode", { color = named and "accent" or nil }) }, {
        id = id .. ":open", disabled = not named,
        tooltip = named and ("Select " .. (named.name or value) .. " in Hierarchy") or "No node selected",
        onClick = function()
          project.choose(subject.file, { value })
        end,
      }),
      ui.button(mine and "Cancel" or "Pick", {
        id = id .. ":pick",
        tooltip = mine and "Cancel node pick" or "Click a node in Node view or Hierarchy to assign", keys = mine and "Escape" or nil,
        onClick = function()
          if mine then
            nodeview.startPick(nil)
          else
            nodeview.startPick({ id = id, file = subject.file, label = decl.name and shared.words(decl.name) or "the reference", needs = needs, set = set })
          end
        end,
      }),
      (value ~= nil and ui.button("Clear", { id = id .. ":clear", tooltip = "Clear value", onClick = function()
        set(nil)
      end })) --[[@as ui.Element]],
    })
  end
  return ui.text(type(value) == "table" and "(a table)" or tostring(value), { grow = 1 })
end

-- A list's small square button, × at an item's end and + below its items, alike in size and look.
local function listButton(id, glyph, tooltip, onClick, disabled)
  return ui.button(glyph, { id = id, width = 28, disabled = disabled, tooltip = tooltip, onClick = onClick })
end

-- Short inline label for compact numeric tuples (quad, ranges, attenuation, pairs).
local SHORT_LABELS = {
  x = "X", y = "Y", z = "Z", w = "W",
  r = "R", g = "G", b = "B", a = "A",
  width = "W", height = "H",
  frameWidth = "W", frameHeight = "H",
  left = "L", top = "T",
  dx = "dX", dy = "dY",
  min = "Min", max = "Max",
  reference = "Ref",
  columns = "Col", rows = "Row",
  lower = "Lo", upper = "Hi",
}

local function shortLabel(name)
  return SHORT_LABELS[name] or shared.words(name)
end

-- Distinguishing label for a list-of-group item header (falls back to 1-based index).
local function listItemTitle(decl, item, index)
  if decl.item and decl.item.kind == "group" and type(item) == "table" then
    if type(item.name) == "string" and item.name ~= "" then
      return item.name
    elseif type(item.shader) == "string" and item.shader ~= "" then
      return item.shader:match("[^/]*$")
    end
  end
  return tostring(index)
end

-- Inline numeric pairs: linked sizes get a proportional link button; others sit cleanly side by side.
local PAIR_SPECS = {
  { "width", "height", label = "Size", link = true },
  { "frameWidth", "frameHeight", label = "Frame size", link = true },
  { "left", "top", label = "Offset", link = false },
  { "dx", "dy", label = "Half size", link = false },
  { "columns", "rows", label = "Grid size", link = false },
  { "min", "max", label = "Range", link = false },
  { "lower", "upper", label = "Limits", link = false },
}

local function matchPair(decl, nextDecl, holds)
  if not nextDecl then
    return nil
  end
  local o1, o2 = decl.options or {}, nextDecl.options or {}
  if (decl.kind ~= "number" and decl.kind ~= "integer") or (nextDecl.kind ~= "number" and nextDecl.kind ~= "integer") then
    return nil
  end
  if (type(o1.min) == "number" and type(o1.max) == "number") or (type(o2.min) == "number" and type(o2.max) == "number") then
    return nil
  end
  if not holds(o1.when or {}) or not holds(o2.when or {}) then
    return nil
  end
  for _, spec in ipairs(PAIR_SPECS) do
    if decl.name == spec[1] and nextDecl.name == spec[2] then
      return spec
    end
  end
  return nil
end

-- Whether a group can render on one compact inline numeric row (2-4 visible plain numbers/integers, no sliders).
local function isCompactNumericGroup(visible)
  if #visible < 2 or #visible > 4 then
    return false
  end
  for _, f in ipairs(visible) do
    local opts = f.options or {}
    if (f.kind ~= "number" and f.kind ~= "integer") or (type(opts.min) == "number" and type(opts.max) == "number") or opts.angle == true then
      return false
    end
  end
  return true
end

-- The rows of a property: one row, or for a group and a list a heading with rows under it. remove, a list's item's ×, ends its row.
-- lock: the value's lock, at the row's start, for a component's property and a node's own field; a locked value's controls are dimmed
-- and take nothing, nor a drop (DESIGN 13.4).
---@param lock onlr.editor.Lock?
---@param lockKey? string
function Inspector:rows(subject, out, id, decl, value, set, title, mark, remove, lock, lockKey)
  local name = title or shared.words(decl.name or "")
  local description = decl.options and decl.options.description
  if decl.kind == "group" or decl.kind == "list" then
    -- a group and a list fold, as a component does, under a heading whose click unfolds them, folded until the user opens them; the
    -- inspector keeps what is open by the property's place in its type, such as onlr.shape:points, so it stays open for every node
    -- (DESIGN 13.4)
    local foldKey = id:gsub("^[^:]*:", "")
    local inner = {}
    -- the rows of a locked group or list take no drop, as their controls are dimmed
    local wasLocked = self.locked
    self.locked = wasLocked or (lock and lock.on) or nil
    if mark then
      inner[1] = ui.row({}, { ui.space(), mark })
    end
    if decl.kind == "group" then
      local group = type(value) == "table" and value or {}
      local groupDefaults = {}
      for _, f in ipairs(decl.fields or {}) do
        groupDefaults[f.name] = f.default
      end
      local function groupValue(other)
        if value == MIXED then
          return MIXED
        end
        local v = group[other]
        if v == nil then
          return groupDefaults[other]
        end
        return v
      end
      local visible = {}
      for _, field in ipairs(decl.fields or {}) do
        if matchesWhen(field.options and field.options.when, groupValue) then
          visible[#visible + 1] = field
        end
      end
      -- a group of 2-4 plain numeric fields renders on one compact inline row (like a vector)
      if isCompactNumericGroup(visible) and not remove then
        local parts, differs = {}, false
        for _, field in ipairs(visible) do
          local fieldValue = value == MIXED and MIXED or group[field.name]
          if fieldValue == nil then
            fieldValue = field.default
          end
          if fieldValue ~= MIXED and field.default ~= nil and not format.same(fieldValue, field.default) then
            differs = true
          end
          parts[#parts + 1] = ui.text(shortLabel(field.name), { color = "textDim", tooltip = (field.options and field.options.description) or shared.words(field.name) })
          parts[#parts + 1] = number(id .. "." .. field.name, fieldValue, function(new, live)
            local whole = copy(group)
            whole[field.name] = new
            set(whole, live)
          end, field)
        end
        local control = ui.row({ gap = 4, grow = 1, align = "center" }, parts)
        if lock and lock.on then
          disable(control)
        end
        local reset = false ---@type ui.Element|false
        if not mark and not (lock and lock.on) and differs and decl.default ~= nil then
          local default = decl.default
          reset = fields.reset(id, "Reset: back to the type's default", function()
            set(format.copy(default))
          end)
        end
        self.locked = wasLocked
        local label = reset and { { text = name, color = "accent" } } or name
        out[#out + 1] = property(label, description, { lock and lock.element or false, control, atEnd(mark), reset })
        return
      end
      local fi = 1
      while fi <= #visible do
        local field = visible[fi]
        local nextField = visible[fi + 1]
        local spec = matchPair(field, nextField, function() return true end)
        if spec then
          local v1 = value == MIXED and MIXED or group[field.name]
          if v1 == nil then v1 = field.default end
          local v2 = value == MIXED and MIXED or group[nextField.name]
          if v2 == nil then v2 = nextField.default end
          local pairLock = lockKey and lockOf(id .. "." .. field.name, subject.file, subject.paths, { lockKey .. "." .. field.name, lockKey .. "." .. nextField.name })
          local linkKey = subject.file .. ":" .. id .. ":" .. spec.label
          local linked = spec.link and self.links[linkKey] == true
          local function setPairField(changed, other)
            local otherMin = type(other.options and other.options.min) == "number" and other.options.min or nil
            local otherInt = other.kind == "integer"
            return function(newA, live)
              local whole = copy(group)
              whole[changed.name] = newA
              if linked and type(v1) == "number" and type(v2) == "number" then
                local oldA = changed == field and v1 or v2
                local oldB = changed == field and v2 or v1
                whole[other.name] = fields.scalePartner(oldA, oldB, newA, otherMin, otherInt)
              end
              set(whole, live)
            end
          end
          local parts = {
            ui.text(shortLabel(field.name), { color = "textDim", tooltip = (field.options and field.options.description) or shared.words(field.name) }),
            number(id .. "." .. field.name, v1, setPairField(field, nextField), field),
            ui.text(shortLabel(nextField.name), { color = "textDim", tooltip = (nextField.options and nextField.options.description) or shared.words(nextField.name) }),
            number(id .. "." .. nextField.name, v2, setPairField(nextField, field), nextField),
          }
          if spec.link then
            parts[#parts + 1] = fields.linkButton(id .. ":" .. spec.label .. "Link", linked, function()
              self.links[linkKey] = not linked
              self.panel:redraw()
            end)
          end
          local control = ui.row({ gap = 4, grow = 1, align = "center" }, parts)
          if (pairLock and pairLock.on) or self.locked then
            disable(control)
          end
          local pairTip = (field.options and field.options.description) or (nextField.options and nextField.options.description)
          inner[#inner + 1] = property(spec.label, pairTip, { pairLock and pairLock.element or false, control })
          fi = fi + 2
        else
          local fieldValue = value == MIXED and MIXED or group[field.name]
          if fieldValue == nil then
            fieldValue = field.default
          end
          local function setField(new, live)
            local whole = copy(group)
            whole[field.name] = new
            set(whole, live)
          end
          if field.kind == "values" then
            -- a shader's values are those that the group's shader declares (DESIGN 6.7)
            local shaderPath
            for _, other in ipairs(decl.fields) do
              if other.kind == "shader" and type(group[other.name]) == "string" then
                shaderPath = group[other.name]
              end
            end
            self:shaderValues(subject, inner, id .. "." .. field.name, shaderPath, fieldValue, setField)
          else
            local fieldLockKey = lockKey and (lockKey .. "." .. field.name)
            local isContainer = field.kind == "group" or field.kind == "list"
            local fieldLock = fieldLockKey and lockOf(id .. "." .. field.name, subject.file, subject.paths, fieldLockKey, isContainer and fieldLockKey or nil)
            self:rows(subject, inner, id .. "." .. field.name, field, fieldValue, setField, nil, nil, nil, fieldLock, fieldLockKey)
          end
          fi = fi + 1
        end
      end
    else
      local list = type(value) == "table" and value or {}
      for i, item in ipairs(list) do
        -- an item's id has # and its number, as ui names an element without an id by its parent's and a dot and its place
        local itemId = id .. "#" .. i
        local itemTitle = listItemTitle(decl, item, i)
        local itemLockKey = lockKey and (lockKey .. "#" .. i)
        local isItemContainer = decl.item and (decl.item.kind == "group" or decl.item.kind == "list")
        local itemLock = itemLockKey and lockOf(itemId, subject.file, subject.paths, itemLockKey, isItemContainer and itemLockKey or nil)
        local itemBlocked = itemLockKey and hasLockedAtOrInside(subject.file, subject.paths, itemLockKey) or false
        self:rows(subject, inner, itemId, decl.item or { kind = "string" }, item, function(new, live)
          local whole = copy(list)
          if new == nil then
            if lockKey then
              shiftListLocks(subject.file, subject.paths, lockKey, i)
            end
            table.remove(whole, i)
          else
            whole[i] = new
          end
          set(whole, live)
        end, itemTitle, nil, listButton(itemId .. ":remove", "\u{00D7}",
          itemBlocked and "Unlock this item before removing" or "Remove", function()
            if lockKey then
              shiftListLocks(subject.file, subject.paths, lockKey, i)
            end
            local whole = copy(list)
            table.remove(whole, i)
            set(whole)
          end, itemBlocked), itemLock, itemLockKey)
      end
      -- a list that takes presets has a button that adds those of the packages' manifests, each its items at once (DESIGN 6.2, 11.11)
      local presets = decl.options and decl.options.presets
      ---@type ui.Element|false
      local presetButton = false
      if type(presets) == "table" and type(presets.field) == "string" then
        presetButton = ui.button(tostring(presets.label), { id = id .. ":presets", tooltip = "Add what the project's packages offer", onClick = function()
          local groups = {}
          for _, entry in ipairs(project.manifests()) do
            local entries = {}
            for _, preset in ipairs(type(entry.manifest[presets.field]) == "table" and entry.manifest[presets.field] or {}) do
              if type(preset) == "table" and type(preset.name) == "string" and type(preset.items) == "table" then
                entries[#entries + 1] = { label = preset.name, tooltip = type(preset.description) == "string" and preset.description or nil,
                  onClick = function()
                    local whole = copy(list)
                    for _, item in ipairs(preset.items) do
                      whole[#whole + 1] = copy(item)
                    end
                    set(whole)
                  end }
              end
            end
            if #entries > 0 then
              groups[#groups + 1] = { label = entry.name, entries = entries }
            end
          end
          if #groups == 0 then
            self.panel:openMenu({ { label = "No package of the project offers any", enabled = false } })
          else
            self.panel:openMenu(#groups == 1 and groups[1].entries or groups)
          end
        end })
      end
      inner[#inner + 1] = ui.row({ gap = 6 }, { ui.space(), presetButton, listButton(id .. ":add", "+", "Add", function()
        local whole = copy(list)
        local item = decl.item and decl.item.default
        if item == nil then
          item = decl.item and (decl.item.kind == "string" and "" or (decl.item.kind == "number" or decl.item.kind == "integer") and 0) or ""
        end
        whole[#whole + 1] = copy(item)
        set(whole)
      end) })
    end
    self.locked = wasLocked
    if lock and lock.on then
      inner = { ui.column({ gap = 6, stretch = true, disabled = true }, inner) }
    end
    local section = ui.section(name, { id = id, gap = 6, grow = (remove or lock) and 1 or nil, tooltip = description, open = self.folded[foldKey] == false,
      onChange = function(open)
        self.folded[foldKey] = not open
        self.panel:redraw()
      end }, inner)
    -- an item that is a group or a list has its × beside its heading, and a property its lock before it
    out[#out + 1] = (remove or lock) and ui.row({ gap = 6, align = "start" }, { lock and lock.element or false, section, remove or false }) or section
  else
    self.rowDrop = nil
    local control = self:control(subject, id, decl, value, set)
    local drop = self.rowDrop
    self.rowDrop = nil
    -- a locked value's control is dimmed and takes nothing, a drop neither, in its own place, so locking moves nothing
    if (lock and lock.on) or self.locked then
      if lock and lock.on then
        disable(control)
      end
      drop = nil
    end
    -- a value that differs from its type's default shows its name in the accent and a reset after its control, which gives it the
    -- default again, as OpenECS-std's Settings window does (DESIGN 13.4); an instance's change has its own mark instead, which puts back
    -- the base's value, and a list's item has none
    local reset = false ---@type ui.Element|false
    if not mark and not remove and not (lock and lock.on) and value ~= MIXED and decl.default ~= nil and not format.same(value, decl.default) then
      local default = decl.default
      reset = fields.reset(id, "Reset: back to the type's default", function()
        set(format.copy(default))
      end)
    end
    local label = reset and { { text = name, color = "accent" } } or name
    out[#out + 1] = property(label, description, { lock and lock.element or false, control, atEnd(mark), reset, atEnd(remove) },
      drop and self:dropProps(drop))
  end
end

-- The vector types of GLSL, by the count of their numbers.
local SIZES = { vec2 = 2, vec3 = 3, vec4 = 4 }

-- A value's own declaration, as a property's, from what the preview read of its shader (DESIGN 6.7): its note's range and
-- description; a colour of a vec3 or vec4 with color; an image of a sampler; a gradient and a curve of their arrays.
local function valueDecl(v)
  local options = { min = v.min, max = v.max, description = v.description }
  if v.type == "bool" then
    return { name = v.name, kind = "bool", options = options }
  elseif v.type == "int" then
    return { name = v.name, kind = "integer", options = options }
  elseif v.type == "float" or v.type == "number" then
    return { name = v.name, kind = "number", options = options }
  elseif v.type == "Image" or v.type == "sampler2D" then
    return { name = v.name, kind = "image", options = options }
  elseif v.type == "gradient" then
    return { name = v.name, kind = "gradient", default = v.default, options = options }
  elseif v.type == "curve" then
    return { name = v.name, kind = "curve", default = v.default or { { x = 0, y = 0 }, { x = 1, y = 1 } }, options = options }
  elseif v.color then
    return { name = v.name, kind = "color", options = options }
  end
  return { name = v.name, kind = "numbers", size = SIZES[v.type], options = options }
end

-- What a value starts with when the node file sets none, as the engine's shader.start gives it.
local function startOf(v)
  if v.type == "gradient" then
    return copy(v.default or { stops = { { position = 0, color = { 0, 0, 0, 1 } }, { position = 1, color = { 1, 1, 1, 1 } } }, blend = "smooth" })
  elseif v.type == "curve" then
    return copy(v.default or { { x = 0, y = 0 }, { x = 1, y = 1 } })
  elseif v.default ~= nil then
    return copy(v.default)
  end
  local size = SIZES[v.type]
  if size then
    local list = {}
    for i = 1, size do
      list[i] = v.color and 1 or 0
    end
    return list
  end
  return v.type == "bool" and false or (v.type == "Image" or v.type == "sampler2D") and nil or 0
end

-- The rows of a shader's values: one for each value that its file declares, as the preview read them, with its note's range,
-- colour and default. The node file keeps the values that the user set; the others show what they start with.
function Inspector:shaderValues(subject, out, id, path, values, set)
  if not path then
    return
  end
  local info = project.shaderInfo(path)
  if not info then
    runners.askShader(path)
    out[#out + 1] = ui.text("Reading the shader...", { style = STYLES.note })
    return
  end
  if info.error then
    out[#out + 1] = ui.notice("error", info.error, { id = id .. ":error" })
  elseif info.warning then
    out[#out + 1] = ui.notice("warning", info.warning, { id = id .. ":warning" })
  end
  local own = values ~= MIXED and type(values) == "table" and values or {}
  for _, v in ipairs(info.values or {}) do
    local decl = valueDecl(v)
    ---@type any
    local value = values == MIXED and MIXED or own[v.name]
    if value == nil then
      value = startOf(v)
    end
    local function setValue(new, live)
      local whole = copy(own)
      whole[v.name] = new
      set(whole, live)
    end
    local name = shared.words(v.name)
    local control
    if decl.kind == "numbers" then
      local parts = {}
      for i = 1, decl.size do
        parts[i] = number(id .. "." .. v.name .. ":" .. i, value ~= MIXED and type(value) == "table" and (value[i] or 0) or MIXED, function(n, live)
          local list = type(value) == "table" and copy(value) or {}
          for j = 1, decl.size do
            list[j] = list[j] or 0
          end
          list[i] = n
          setValue(list, live)
        end)
      end
      control = ui.row({ gap = 4, grow = 1 }, parts)
    elseif decl.kind == "color" and v.type == "vec3" then
      -- a vec3's colour has no alpha: the colour's control shows it as 1, and the file keeps three numbers
      local four = type(value) == "table" and { value[1], value[2], value[3], 1 } or value
      control = self:control(subject, id .. "." .. v.name, decl, four, function(new, live)
        setValue({ new[1], new[2], new[3] }, live)
      end)
    else
      control = self:control(subject, id .. "." .. v.name, decl, value, setValue)
    end
    out[#out + 1] = property(name, v.description, { control })
  end
end

-- The mark of a value that an instance's change sets: an apply button (when one node is chosen) beside the reset button that puts
-- back the base's value (DESIGN 13.5).
local function markButtons(id, reset, apply, applyTip, slot)
  local list = {}
  if apply then
    list[#list + 1] = ui.button({ { icon = "onlr.apply", color = "accent" } }, {
      id = id .. ":apply", slot = slot, tooltip = applyTip or "Apply override to base", onClick = apply,
    })
  end
  list[#list + 1] = ui.button({ { icon = "reset", color = "accent" } }, {
    id = id .. ":reset", slot = slot, tooltip = "Reset override to base value", onClick = reset,
  })
  return list
end
local function resetMark(id, reset, apply, applyTip)
  local list = markButtons(id, reset, apply, applyTip)
  if #list == 1 then
    return list[1]
  end
  return ui.row({ gap = 2, align = "center" }, list)
end

-- the node's own numbers as rows of one to three fields, a vector's parts side by side, each field with its default, which a reset
-- gives back (DESIGN 13.4)
local FIELDS = {
  { "Position", { "posX", 0, "X", "Horizontal position" }, { "posY", 0, "Y", "Vertical position" }, { "z", 0, "Z", "Drawing order (higher draws in front)" } },
  { "Rotation", { "rot", 0 } },
  { "Scale", { "sclX", 1, "X", "Horizontal scale" }, { "sclY", 1, "Y", "Vertical scale" } },
}

-- The inspector's lock (DESIGN 13.4): a toggle that keeps the nodes that it shows while others are chosen.
function Inspector:lockToggle(file, paths)
  return ui.toggle(self.lock ~= nil, { id = "lock", label = "Lock", tooltip = "Lock Inspector to current selection",
    onChange = function(on)
      self.lock = on and { file = file, paths = format.copy(paths) } or nil
      self.panel:redraw()
    end })
end

function Inspector:fileSubject(out)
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
  -- field is a field's name, or for a row of a vector's parts, such as Position, the list of its fields, with their values and defaults
  -- in lists: the row has one lock, one mark and one reset, for all of its fields
  local function ownRow(field, title, control, value, default)
    local names = type(field) == "table" and field or { field }
    local values = type(field) == "table" and value or { value }
    local defaults = type(field) == "table" and default or { default }
    local lock = lockOf(key .. ":" .. names[1], file, paths, field)
    if lock.on then
      disable(control)
    end
    local mark = fieldMark(field)
    local differs = false
    for i in ipairs(names) do
      differs = differs or (defaults[i] ~= nil and values[i] ~= MIXED and values[i] ~= defaults[i])
    end
    local reset = not mark and not lock.on and differs and fields.reset(key .. ":" .. names[1], "Reset: back to the default", function()
      local changes = {}
      for _, path in ipairs(paths) do
        changes[path] = {}
        for i, name in ipairs(names) do
          changes[path][name] = defaults[i]
        end
      end
      project.setFields(file, changes, "Reset " .. title)
    end)
    own[#own + 1] = property(reset and { { text = title, color = "accent" } } or title, nil, {
      lock.element, control, atEnd(mark), reset or false,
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
      if row[i][3] then
        parts[#parts + 1] = ui.text(row[i][3], { color = "textDim", tooltip = row[i][4] })
      end
      parts[#parts + 1] = number(key .. ":" .. name, value, set, decl)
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
    local allNeeds = info and info.needs or {}
    local needLines, needTargets, needSeverity = {}, {}, nil
    local function jumpTo(name)
      self.folded[name] = nil
      self.panel:redraw()
      ui.reveal(self.panel, "inspector", key .. ":" .. name)
    end
    -- one unified loop for all dependency scopes: "node", "above", and "tree" (DESIGN 6.6, 13.4)
    for _, rawNeed in ipairs(allNeeds) do
      local need = type(rawNeed) == "table" and rawNeed.types and rawNeed or { types = type(rawNeed) == "table" and rawNeed or { rawNeed }, where = "node" }
      local names, where = need.types, need.where or "node"
      local label = table.concat(names, " or ")
      local firstType = names[1]
      local lacking = {}
      for i, path in ipairs(paths) do
        local own = (nodes[i].components[typeName] or {}).values or {}
        local needed = matchesWhen(need.when, function(propName)
          local v = own[propName]
          if v == nil then
            for _, decl in ipairs(info and info.properties or {}) do
              if decl.name == propName then
                v = decl.default
                break
              end
            end
          end
          return v
        end)
        if needed then
          local met = false
          if where == "node" then
            for _, one in ipairs(names) do
              met = met or nodes[i].components[one] ~= nil
            end
          elseif where == "above" then
            met = project.above(file, path, names)
          else
            met = project.inTree(file, names)
          end
          if not met then
            lacking[#lacking + 1] = path
          end
        end
      end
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
          body[#body + 1] = ui.notice("error", ("The node has no %s, which %s needs. The game stops until it is added."):format(label, typeName),
            { id = cid .. ":need:" .. firstType }, {
            ui.button("Add", { id = cid .. ":addNeeds:" .. firstType, tooltip = "Add " .. firstType .. " to selected nodes", onClick = function()
              services.addComponent(file, lacking, firstType)
            end }),
          })
        elseif where == "tree" and tree.first then
          needSeverity = needSeverity or "warning"
          local rootOnly = #lacking == 1 and lacking[1] == tree.first.path
          body[#body + 1] = ui.notice("warning", ("No node has a %s, which %s needs."):format(label, typeName),
            { id = cid .. ":tree:" .. firstType }, {
            ui.button(rootOnly and "Add" or "Add on root", { id = cid .. ":addTree:" .. firstType,
              tooltip = ("Add %s to %s"):format(firstType, tree.first.name or "the root node"),
              onClick = function()
                services.addComponent(file, { tree.first.path }, firstType)
              end }),
          })
        elseif where == "above" and tree.first then
          needSeverity = needSeverity or "warning"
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
          body[#body + 1] = ui.notice("warning", ("Neither this node nor one above it has a %s, which %s needs."):format(label, typeName),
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
    if typeName == "physics.body" and known["physics.collider"] then
      local missingCollider = false
      for _, node in ipairs(nodes) do
        missingCollider = missingCollider or not project.hasPhysicsCollider(node)
      end
      if missingCollider then
        body[#body + 1] = ui.notice("warning", "Add a physics.collider on this node or a child for it to collide.", nil, {
          ui.button("Add collider", { id = cid .. ":addCollider", tooltip = "Add physics.collider to selected nodes", onClick = function()
            services.addComponent(file, paths, "physics.collider")
          end }),
        })
      end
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
          ui.text(shortLabel(aName), { color = "textDim", tooltip = opts.description or shared.words(aName) }),
          number(cid .. ":" .. aName, aVal, setPair(aName), decl),
          ui.text(shortLabel(bName), { color = "textDim", tooltip = nextOpts.description or shared.words(bName) }),
          number(cid .. ":" .. bName, bVal, setPair(bName), nextDecl),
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
        body[#body + 1] = property(reset and { { text = spec.label, color = "accent" } } or spec.label, description, {
          pairLock.element, control, atEnd(mark), reset or false,
        })
        i = i + 2
      else
        declared[decl.name] = true
        if holds(opts.when or {}) then
          local settled = settleAngles(decl, holds) --[[@as table]]
          local propLockKey = typeName .. "." .. decl.name
          local isContainer = settled.kind == "group" or settled.kind == "list"
          self:rows(subject, body, cid .. ":" .. decl.name, settled, valueOf(decl.name, decl.default),
            setProperty(decl.name), nil, propertyMark(decl.name), nil,
            lockOf(cid .. ":" .. decl.name, file, paths, propLockKey, isContainer and propLockKey or nil), propLockKey)
        end
        i = i + 1
      end
    end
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
      local tip = # (compSum.needs or {}) > 0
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
    out[#out + 1] = ui.section(typeHeading(typeName), { id = cid, open = not folded,
      tooltip = typeTooltip(typeName),
      onChange = function(open)
        self.folded[typeName] = not open or nil
        self.panel:redraw()
      end,
      onMenu = function(x, y)
        -- the type's file opens from the heading's Open button, so the menu holds only what no button shows (DESIGN 13.4)
        local entries = {
          -- The order is the node file's, in which the components run too (DESIGN 5).
          { label = "Move up", enabled = at > 1, onClick = function()
            project.moveComponent(file, paths, typeName, -1)
          end },
          { label = "Move down", enabled = at < #types, onClick = function()
            project.moveComponent(file, paths, typeName, 1)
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
  self:addComponent(out, key, file, paths, offered, conflictsMap)
end


-- Add component, at the inspector's end: a button that opens a core menu of the types that the nodes lack (DESIGN 13.4), with a
-- submenu for where each comes from, Engine, Packages › bump and My components, and its folders as submenus of their own, as
-- My components › enemies; typing searches every submenu, as every core menu does (OpenECS DESIGN 6.8).
function Inspector:addComponent(out, key, file, paths, offered, conflictsMap)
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
      if row[i][3] then
        parts[#parts + 1] = ui.text(row[i][3], { color = "textDim", tooltip = row[i][4] })
      end
      parts[#parts + 1] = number(key .. ":" .. name, value, set, decl)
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
          self:control({ tree = { index = {} } }, cid .. ":" .. decl.name, decl, value, function(new, live)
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
  local rows = { { "Path", path }, { "Kind", kind } }
  if info and info.type == "file" then
    rows[#rows + 1] = { "Size", info.size < 1024 and ("%d bytes"):format(info.size) or ("%.1f KB"):format(info.size / 1024) }
  end
  if kind == "Node file" and project.file(path) then
    local count = 0
    for _ in pairs(project.tree(path).index) do
      count = count + 1
    end
    rows[#rows + 1] = { "Nodes", tostring(count) }
  end
  for _, row in ipairs(rows) do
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
    self:fileSubject(out)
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
    self:fileSubject(out)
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
