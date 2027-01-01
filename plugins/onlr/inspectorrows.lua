-- Inspector property rows, controls, locks, compact numeric pairs/groups, lists and shader values (DESIGN 6.2, 6.7, 13.4).

local ui = require("ui")
local fs = require("fs")
local project = require("project")
local nodeview = require("nodeview")
local shared = require("shared")
local fields = require("fields")
local format = require("format")
local resolve = require("resolve")
local runners = require("runners")
local layerrows = require("layerrows")
local translations = require("translations")
local tags = require("tags")

local STYLES = ui.styles()
local same, copy = format.same, format.copy

local rows = {}

-- A value that differs among the chosen nodes: each node's, in the nodes' order. Its control shows empty; a part of it, such as a vector's x,
-- shows while it is the same on all of them, and a change of a part leaves each node the other parts of its own (DESIGN 13.4).
---@class onlr.editor.Differing
---@field each any[]
---@field count integer some of each may be nil
local Differing = {}

---@param value any
---@return boolean
local function differs(value)
  return getmetatable(value) == Differing
end
rows.differs = differs

-- What get gives for each number up to count: the one value when all are the same, else a Differing.
local function commonOf(count, get)
  local each, all = {}, true
  for i = 1, count do
    each[i] = get(i)
    all = all and same(each[i], each[1])
  end
  if all then
    return each[1]
  end
  return setmetatable({ each = each, count = count }, Differing)
end

-- What of makes of a value, such as one of its parts, and of values that differ.
local function derive(value, of)
  if differs(value) then
    return commonOf(value.count, function(i)
      return of(value.each[i])
    end)
  end
  return of(value)
end

-- Sets what make gives of the value. Where the nodes' values differ, set gets make itself, which gives each node's from its own.
local function change(set, value, make, live)
  if differs(value) then
    set(make, live)
  else
    set(make(value), live)
  end
end

---The value that a setter got: a value for every node, or what a function makes of a node's own.
---@param new any
---@param own any
---@return any
function rows.valueFor(new, own)
  if type(new) == "function" then
    return new(own)
  end
  return new
end

-- A part of a value, a field of a group or an item of numbers, and the setter of it alone. decl is the part's declaration, if it has one.
---@return any shown
---@return fun(new: any, live: boolean?) set
local function part(value, set, name, default, decl)
  local function of(whole)
    local held = nil
    if type(whole) == "table" then
      held = whole[name]
    end
    if held == nil then
      return default
    end
    return held
  end
  return derive(value, of), function(new, live)
    change(set, value, function(whole)
      local made = type(whole) == "table" and copy(whole) or {}
      made[name] = rows.valueFor(new, of(whole))
      if resolve.isNone(decl, made[name]) then
        made[name] = nil -- a group leaves out what names none, and an instance's change says so (resolve.beyond)
      end
      return made
    end, live)
  end
end

-- the node's own numbers as rows of one to three fields, a vector's parts side by side, each field with its default, which a reset
-- gives back (DESIGN 13.4)
rows.FIELDS = {
  { "Position", { "posX", 0, "X", "Horizontal position" }, { "posY", 0, "Y", "Vertical position" }, { "z", 0, "Z", "Drawing order (higher draws in front)" } },
  { "Rotation", { "rot", 0 } },
  { "Scale", { "sclX", 1, "X", "Horizontal scale" }, { "sclY", 1, "Y", "Vertical scale" } },
}

-- A component's heading: a picture of where its type comes from, its file's in the files panel, then its name; and the tooltip that
-- names its file (DESIGN 13.4). A type that the project does not have shows its name alone.
function rows.typeHeading(typeName)
  local source = shared.typeSource(typeName)
  return source and { { icon = source.icon, color = source.color }, " " .. typeName } or typeName
end

function rows.typeTooltip(typeName)
  local source = shared.typeSource(typeName)
  local info = project.typeInfo(typeName)
  local from = source and ("From " .. source.file) or nil
  if info and info.description then
    return from and (info.description .. " " .. from) or info.description
  end
  return from
end

-- Why a component stays on its node, and on: the components that need it (DESIGN 6.6, 13.4).
function rows.needsIt(neededBy)
  return table.concat(neededBy, ", ") .. (#neededBy > 1 and " need it" or " needs it")
end

-- The Open button in a component's heading, which opens its type's script or graph where it is edited, as the files panel's double
-- click does (DESIGN 13.4); a type with no file of the project's has none.
function rows.openType(cid, typeName)
  local file = project.typeFile(typeName)
  if file == "" then
    return false
  end
  return fields.openButton(cid, file, "script", "heading")
end

-- The one value that every node gives, or theirs that differ.
function rows.common(nodes, get)
  return commonOf(#nodes, function(i)
    return get(nodes[i])
  end)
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
rows.property = property

-- Dims a made control and all in it, as ui's disabled does for a container's children when it is made: a locked value's control keeps
-- its place, so locking moves nothing (DESIGN 13.4).
local function disable(element)
  element.disabled = true
  for _, child in ipairs(element.children or {}) do
    disable(child)
  end
  return element
end
rows.disable = disable

-- Dims the control of a value that something else sets, such as an anchor the width of a shape, whose tooltip then says what.
function rows.setElsewhere(element, why)
  element.tooltip = why
  return disable(element)
end

-- An element in a slot of its row, at its end or in its heading, such as an instance's two buttons, which rest with the control while the
-- value (or a field/item inside it) is locked, as one of them changes it; false for none.
local function inSlot(element, slot, lock)
  if element then
    element.slot = slot
    if lock and (lock.on or (lock.inside or 0) > 0) then
      disable(element)
    end
  end
  return element or false
end
rows.inSlot = inSlot

-- A number field fills its part of the row, as every field of a property does, sharing it with a vector's or a colour's others, with its
-- number at its left and at most 3 digits after the point; typing in one shows the whole number (DESIGN 13.4). Beside a slider it keeps a
-- width, so the slider takes the room.
local SLIDER_NUMBER_WIDTH, NUMBER_DIGITS = 64, 3

-- What a tooltip says first while the chosen nodes' values differ, and their control shows none of them (DESIGN 13.4).
local function differing(value)
  return differs(value) and "Selected nodes differ. " or ""
end

-- A value's toggle: one that is on for some of the chosen nodes and off for others shows a dash, and a click turns it on for all, as the
-- owner chose on 2026-12-28 (DESIGN 13.4).
---@param value any
---@param props ui.ToggleProps with a tooltip
---@return ui.Element
local function toggle(value, props)
  props.mixed, props.tooltip = differs(value), differing(value) .. props.tooltip
  return ui.toggle(value == true, props)
end
rows.toggle = toggle

-- A number's control: a number field, empty while the nodes differ. A drag sideways gives set each number with live true, which the
-- preview shows at once, and its release the one the history keeps; Escape takes the drag's back, with the subject's cancel. A typed
-- number waits for Return (DESIGN 13.4).
---@param subject { cancel: fun()? }
local function number(subject, id, value, set, decl, width)
  local options = decl and decl.options or {}
  local shown = type(value) == "number" and value or nil
  return ui.number(shown, {
    id = id, grow = width and 0 or 1, width = width, digits = NUMBER_DIGITS, min = options.min, max = options.max,
    step = decl and decl.kind == "integer" and 1 or nil,
    unit = options.degrees and "°" or options.unit,
    tooltip = differing(value) .. (options.degrees and "Shown in degrees (stored as radians). " or "")
      .. (shown and "Enter confirms, Up/Down steps, drag to scrub" or "Type a number and press Enter to set all"),
    onCancel = subject.cancel,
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
rows.number = number

-- A number of a row of several with its label, such as X, which stay beside each other when the row goes on to a next line (DESIGN 13.4).
local function labelled(label, tooltip, control)
  return ui.row({ gap = 4, grow = 1, align = "center" }, { ui.text(label, { color = "textDim", tooltip = tooltip }), control })
end
rows.labelled = labelled

local function round(n)
  return n and math.floor(n * 1000 + 0.5) / 1000
end

-- An angle's field: the inspector shows and takes degrees, and the file and scripts keep LÖVE's radians (DESIGN 6.2). Gives the
-- declaration, the value and the setter in degrees, clamping converted radians back into the original bounds.
local function inDegrees(decl, value, set)
  local origOpts = decl.options or {}
  local origMin, origMax = origOpts.min, origOpts.max
  local options = {}
  for k, v in pairs(origOpts) do
    options[k] = v
  end
  options.angle, options.degrees = nil, true
  options.min, options.max = round(origMin and math.deg(origMin)), round(origMax and math.deg(origMax))
  if type(value) == "number" then
    value = round(math.deg(value))
  end
  return { kind = decl.kind, name = decl.name, default = decl.default, options = options }, value, function(degrees, live)
    local rad = math.rad(degrees)
    if type(origMin) == "number" and rad < origMin then
      rad = origMin
    elseif type(origMax) == "number" and rad > origMax then
      rad = origMax
    end
    set(rad, live)
  end
end
rows.inDegrees = inDegrees

-- A number field inside a paired row: wraps angle declarations with inDegrees so pairs show degrees like single rows (DESIGN 6.2, 13.4).
local function pairNumber(subject, id, value, set, decl)
  if decl and decl.kind == "number" and decl.options and decl.options.angle == true then
    decl, value, set = inDegrees(decl, value, set)
  end
  return number(subject, id, value, set, decl)
end
rows.pairNumber = pairNumber

local ANY = {}

-- Whether values from getValue(name) satisfy an option when (DESIGN 6.2); with chosen nodes of other values, they do.
local function matchesWhen(conditions, getValue)
  return resolve.matchesWhen(conditions, function(name)
    local value = getValue(name)
    if differs(value) then
      return ANY
    end
    return value
  end, ANY)
end
rows.matchesWhen = matchesWhen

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
rows.settleAngles = settleAngles

local function text(id, value, set, valid, tooltip, wrap)
  return ui.field(type(value) == "string" and value or "", { id = id, grow = 1, valid = valid, wrap = wrap, tooltip = tooltip or "Press Enter to apply", onSubmit = function(new)
    set(new)
  end })
end
rows.text = text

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
  if selected == 0 and type(value) == "string" and value ~= "" then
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

-- A value's key (resolve.keyOf), which its lock is kept by: one for every chosen node, or a function that gives each node's, for what is in an item
-- of a list that stands at another place in each node's.
---@alias onlr.editor.Key string|fun(path: string): string

---@param key onlr.editor.Key
---@param path string a node's
---@return string
local function keyOn(key, path)
  return type(key) == "function" and key(path) or key --[[@as string]]
end

-- The key of what is inside a value: a field's, `.` and its name, or an item's, `#` and its number.
---@param key onlr.editor.Key?
---@param inside string
---@return onlr.editor.Key?
local function keyInside(key, inside)
  if type(key) == "function" then
    return function(path)
      return key(path) .. inside
    end
  end
  return key and key .. inside
end

-- The keys of a row, which holds one value or more, such as a node's Position.
---@param key onlr.editor.Key|onlr.editor.Key[]
---@return onlr.editor.Key[]
local function keysOf(key)
  if type(key) == "table" then
    return key
  end
  return { key }
end

-- Whether a value is locked on one of the nodes; key is one value's, or a list of a row's.
---@param key onlr.editor.Key|onlr.editor.Key[]
local function isLocked(file, paths, key)
  local byNode = lockedValues()[file]
  for _, path in ipairs(type(byNode) == "table" and paths or {}) do
    for _, each in ipairs(keysOf(key)) do
      if type(byNode[path]) == "table" and byNode[path][keyOn(each, path)] then
        return true
      end
    end
  end
  return false
end

rows.isLocked = isLocked

-- Whether lock key k belongs to a field or item strictly inside prefix (using "." for group fields and "#" for list items).
local function isDescendantKey(k, prefix)
  local n = #prefix
  if #k <= n + 1 or k:sub(1, n) ~= prefix then
    return false
  end
  local sep = k:sub(n + 1, n + 1)
  return sep == "." or sep == "#"
end

-- Counts distinct locked keys strictly inside a value across the given node paths.
---@param key onlr.editor.Key the value's
local function countLockedInside(file, paths, key)
  local byNode = lockedValues()[file]
  local seen, count = {}, 0
  for _, path in ipairs(type(byNode) == "table" and paths or {}) do
    local keys = type(byNode[path]) == "table" and byNode[path] or nil
    local prefix = keyOn(key, path)
    for k, on in pairs(keys or {}) do
      local inside = on and isDescendantKey(k, prefix) and k:sub(#prefix + 1)
      if inside and not seen[inside] then
        seen[inside] = true
        count = count + 1
      end
    end
  end
  return count
end

-- Whether a value itself or any field/item inside it is locked on any of paths.
---@param key onlr.editor.Key
local function hasLockedAtOrInside(file, paths, key)
  return isLocked(file, paths, key) or countLockedInside(file, paths, key) > 0
end
rows.hasLockedAtOrInside = hasLockedAtOrInside

-- Whether any value on a node is locked in the inspector.
local function hasAnyLock(file, path)
  local byNode = lockedValues()[file]
  local keys = type(byNode) == "table" and type(byNode[path]) == "table" and byNode[path] or nil
  for _, on in pairs(keys or {}) do
    if on then
      return true
    end
  end
  return false
end
rows.hasAnyLock = hasAnyLock

-- Shifts list-item lock keys down when an item is deleted from each node's list (DESIGN 13.4).
---@param listKey onlr.editor.Key
---@param places integer[] where the item stood in the list of each of paths
local function shiftListLocks(file, paths, listKey, places)
  local all = format.copy(lockedValues())
  local byNode = type(all[file]) == "table" and all[file] or nil
  if not byNode then
    return
  end
  local changed = false
  for i, path in ipairs(paths) do
    local prefix, removedIndex = keyOn(listKey, path) .. "#", places[i]
    local n = #prefix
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

-- Moves list-item lock keys when an item is reordered within each node's list (DESIGN 13.4).
---@param listKey onlr.editor.Key
---@param fromPlaces integer[]
---@param destPlaces integer[]
local function moveListLocks(file, paths, listKey, fromPlaces, destPlaces)
  local all = format.copy(lockedValues())
  local byNode = type(all[file]) == "table" and all[file] or nil
  if not byNode then
    return
  end
  local changed = false
  for i, path in ipairs(paths) do
    local fromIdx, destIdx = fromPlaces[i], destPlaces[i]
    local keys = type(byNode[path]) == "table" and byNode[path] or nil
    if keys and fromIdx and destIdx and fromIdx ~= destIdx then
      local prefix = keyOn(listKey, path) .. "#"
      local n = #prefix
      local updated, nodeChanged = {}, false
      for k, on in pairs(keys) do
        if on then
          if #k > n and k:sub(1, n) == prefix then
            local numStr, rest = k:sub(n + 1):match("^(%d+)(.*)$")
            local idx = numStr and tonumber(numStr)
            if idx and (rest == "" or rest:sub(1, 1) == "." or rest:sub(1, 1) == "#") then
              local newIdx = idx
              if idx == fromIdx then
                newIdx = destIdx
              elseif fromIdx < destIdx and idx > fromIdx and idx <= destIdx then
                newIdx = idx - 1
              elseif destIdx < fromIdx and idx >= destIdx and idx < fromIdx then
                newIdx = idx + 1
              end
              updated[prefix .. newIdx .. rest] = true
              if newIdx ~= idx then
                nodeChanged = true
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
---@param key onlr.editor.Key|onlr.editor.Key[]
local function toggleLock(file, paths, key)
  local all = format.copy(lockedValues())
  local byNode = type(all[file]) == "table" and all[file] or {}
  local on = not isLocked(file, paths, key)
  for _, path in ipairs(paths) do
    local keys = type(byNode[path]) == "table" and byNode[path] or {}
    for _, each in ipairs(keysOf(key)) do
      keys[keyOn(each, path)] = on or nil
    end
    byNode[path] = next(keys) and keys or nil
  end
  all[file] = next(byNode) and byNode or nil
  project.setSetting("lockedValues", all)
end

---A value's lock, the small lock at its row's start: shut, in the accent colour, while locked, and open and dimmed otherwise.
---@class onlr.editor.Lock
---@field on boolean
---@field inside integer
---@field element ui.Element

---@param key onlr.editor.Key|onlr.editor.Key[]
---@param container? onlr.editor.Key the key of a group or a list, whose locked fields and items the tooltip counts
---@return onlr.editor.Lock
local function lockOf(id, file, paths, key, container)
  local on = isLocked(file, paths, key)
  local inside = (not on and container) and countLockedInside(file, paths, container) or 0
  local tip = on and "Locked in Inspector (click to unlock)"
    or inside > 0 and ("Lock value in Inspector (%d locked inside)"):format(inside)
    or "Lock value in Inspector"
  return { on = on, inside = inside, element = ui.row({ id = id .. ":lock", slot = "start", padding = 2, stretch = false, hoverBackground = "buttonHover", onClick = function()
    toggleLock(file, paths, key)
  end, tooltip = tip },
    { ui.icon(on and "lock" or "lockOpen", { color = on and "accent" or "textDim" }) }) }
end
rows.lockOf = lockOf

-- The lock of a value inside a group or a list, by its key; none in the running game, whose values have none.
local function lockInside(subject, id, key, decl)
  if not key or subject.running then
    return nil
  end
  local holds = decl and (decl.kind == "group" or decl.kind == "list")
  return lockOf(id, subject.file, subject.paths, key, holds and key or nil)
end

-- A file's field, with the button of its list beside it: ONLR's reference row (DESIGN 13.4).
local function fileRow(self, id, value, kind, extensions, set, valid)
  return fields.reference(self.panel, id, not differs(value) and value or nil, { kind = kind, extensions = extensions, set = set, valid = valid })
end

-- The control of a property's kind. set gets the new value, and an empty text for a file, a node or a component when none is chosen
-- (DESIGN 9); self.rowDrop notes a row that takes a dragged file or node.
function rows.control(self, subject, id, decl, value, set)
  local kind = decl.kind
  local options = decl.options or {}
  if subject.running and resolve.isNone(decl, "") then
    -- a file, a node or a component, which only the game's scripts change while it runs (DESIGN 12.6)
    return ui.text(subject.running.shown(decl, value), { grow = 1 })
  end
  if kind == "number" and options.angle == true then
    decl, value, set = inDegrees(decl, value, set)
    options = decl.options
  end
  if kind == "bool" then
    return toggle(value, { id = id, tooltip = "Toggle on/off", onChange = set })
  elseif (kind == "integer" or kind == "number") and type(options.min) == "number" and type(options.max) == "number" then
    -- A number with a range shows a slider beside its field (similar to Unity's Range), without a knob while the nodes differ; the preview
    -- follows its drag, and its release is one change.
    local field = number(subject, id, value, set, decl, SLIDER_NUMBER_WIDTH)
    return ui.row({ gap = 4, grow = 1, align = "center" }, {
      ui.slider(type(value) == "number" and value or nil, { id = id .. ":slide", grow = 1, min = options.min, max = options.max,
        step = kind == "integer" and 1 or nil, tooltip = differing(value) .. ("Range: %s to %s"):format(options.min, options.max),
        onCancel = subject.cancel,
        onChange = function(v, dragging)
          if dragging then
            set(v, true)
          end
        end, onSubmit = function(v)
          set(v)
        end }),
      field,
    })
  elseif kind == "integer" or kind == "number" then
    return number(subject, id, value, set, decl)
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
  elseif kind == "string" and options.pick == "tag" then
    -- one of the project's tags, or a new one, from the menu that the Tags row has (DESIGN 5, 6.2, 13.4)
    return tags.pick(self.panel, id, not differs(value) and (type(value) == "string" and value or "") or nil, set, options.required)
  elseif kind == "string" and options.pick == "layer" then
    -- one of the layers that the manifest declares (DESIGN 3.2, 6.2, 13.4)
    return layerrows.pick(id, not differs(value) and (type(value) == "string" and value or "") or nil, set, decl.default == "")
  elseif kind == "string" and options.translate == true and not subject.running then
    -- a translated text holds an id, such as menu.start, which the game shows in its language (DESIGN 7.4, 13.4)
    return translations.control(self.panel, id, not differs(value) and (type(value) == "string" and value or "") or nil, set, options)
  elseif kind == "string" then
    local missing = options.required == true and (value == "" or value == nil)
    return text(id, value, set, not missing, missing and "Required: enter a value" or nil, options.multiline == true)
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
    local shown = not differs(value) and fields.hex(type(value) == "table" and value or {}) or ""
    return ui.color(shown, { id = id .. ":pick", alpha = true, grow = 1,
      tooltip = differing(value) .. "Click to open color picker",
      onChange = function(picked)
        set(fields.rgba(picked))
      end })
  elseif kind == "curve" then
    -- a curve is shaped with the pointer (similar to Unity's and Godot's curves), and drawn as the game's onlr.Curve computes it (DESIGN 6.2,
    -- 13.4); while the nodes differ it shows the default, and a change gives every node the same points
    local points = type(value) == "table" and not differs(value) and value or decl.default
    return ui.curve(points, { id = id, height = 72, grow = 1, smooth = true, min = options.min, max = options.max, columns = options.columns,
      tooltip = differing(value) .. "Click to add a point, drag to move, double-click or Delete to remove, right-click to change mode",
      onCancel = subject.cancel,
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
    return fields.gradient(id, type(value) == "table" and not differs(value) and value or decl.default, set, {
      tooltip = differing(value) .. "Click to add a stop, drag to move, drag off or Delete to remove", onCancel = subject.cancel })
  elseif kind == "vector" or kind == "vector3" then
    local axes = kind == "vector" and { "x", "y" } or { "x", "y", "z" }
    local parts = {}
    for i, field in ipairs(axes) do
      parts[i] = labelled(field:upper(), nil, number(subject, id .. ":" .. field, derive(value, function(vector)
        return type(vector) == "table" and vector[field] or 0
      end), function(n, live)
        change(set, value, function(vector)
          local new = {}
          for _, other in ipairs(axes) do
            new[other] = other == field and n or type(vector) == "table" and vector[other] or 0
          end
          return new
        end, live)
      end))
    end
    return ui.row({ gap = 4, grow = 1, align = "center" }, parts)
  elseif kind == "sound" then
    -- A sound is a file and whether LÖVE streams it. The node file keeps a path alone while stream is the type's.
    local streams = options.stream or false
    local function pathOf(sound)
      if type(sound) == "table" then
        return sound.path
      end
      return sound
    end
    local function streamOf(sound)
      if type(sound) == "table" and sound.stream ~= nil then
        return sound.stream
      end
      return streams
    end
    -- sets the path or whether it streams, and leaves the other, which is nil
    local function write(newPath, newStream)
      change(set, value, function(sound)
        local path, stream = newPath or pathOf(sound) or "", newStream
        if stream == nil then
          stream = streamOf(sound)
        end
        if stream == streams then
          return path
        end
        return { path = path ~= "" and path or nil, stream = stream }
      end)
    end
    local path = derive(value, pathOf)
    local known = path == nil or differs(path) or path == "" or fs.info(project.folder() .. tostring(path)) ~= nil
    self.rowDrop = { id = id, type = "file-list", kind = "sound", set = write }
    return ui.row({ gap = 4, grow = 1, align = "center" }, {
      fileRow(self, id, path, "sound", nil, write, known),
      toggle(derive(value, streamOf), { id = id .. ":stream", look = "switch", label = "Stream",
        tooltip = "Stream from disk (good for music); off loads whole sound into memory",
        onChange = function(on)
          write(nil, on)
        end }),
    })
  elseif kind == "image" or kind == "shader" or kind == "tileset" or kind == "file" or kind == "nodeFile" then
    -- A file is set by dragging it from the files panel onto the row, by the system's dialog, or by typing its path.
    local known = value == nil or differs(value) or value == "" or fs.info(project.folder() .. tostring(value)) ~= nil
    self.rowDrop = { id = id, type = "file-list", kind = kind, set = set, extensions = options.extensions, nodeFile = kind == "nodeFile" }
    return fileRow(self, id, value, kind, options.extensions, set, known)
  elseif kind == "font" then
    local function pathOf(font)
      return type(font) == "table" and font.path or nil
    end
    local function sizeOf(font)
      return type(font) == "table" and font.size or options.size or 12
    end
    local function setPath(new)
      change(set, value, function(font)
        return { path = new ~= "" and new or nil, size = sizeOf(font) }
      end)
    end
    local path = derive(value, pathOf)
    local known = path == nil or differs(path) or fs.info(project.folder() .. tostring(path)) ~= nil
    self.rowDrop = { id = id, type = "file-list", kind = "font", set = setPath }
    return ui.row({ gap = 4, grow = 1 }, {
      fileRow(self, id, path, "font", nil, setPath, known),
      number(subject, id .. ":size", derive(value, sizeOf), function(n, live)
        change(set, value, function(font)
          return { path = pathOf(font), size = n }
        end, live)
      end),
    })
  elseif kind == "node" or kind == "component" then
    -- A node is set by dragging it from the node hierarchy onto the row, or by Pick and a click on it in a node view or the nodes
    -- panel (similar to Unity's round button) (DESIGN 13.4).
    if value == "" then
      value = nil -- a list's new item names no node yet
    end
    local named = type(value) == "string" and subject.tree.index[value]
    local mixed = differs(value)
    local shown = mixed and "" or named and (named.name or value) or value and (tostring(value) .. " (no such node)") or "(none)"
    local needs = kind == "component" and decl.type or nil
    local function setNone()
      set("")
    end
    self.rowDrop = { id = id, type = "onlr.node", set = set, needs = needs, tree = subject.tree, file = subject.file }
    local waiting = nodeview.picking()
    local mine = waiting ~= nil and waiting.id == id
    return ui.row({ id = id, gap = 4, grow = 1, align = "center" }, {
      ui.text(mine and "Click a node..." or shown, { grow = 1, color = mine and "accent" or value and not mixed and not named and "error" or nil }),
      fields.pickButton(self.panel, id, function()
        local current = not mixed and value or nil
        return fields.pickEntries(current, setNone, fields.nodeItems(subject.tree, needs, current, set))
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
        tooltip = mine and "Cancel node pick" or "Click a node in Node view or Hierarchy to assign", keys = mine and "{onlr.cancelPick}" or nil,
        onClick = function()
          if mine then
            nodeview.startPick(nil)
          else
            nodeview.startPick({ id = id, file = subject.file, label = decl.name and format.words(decl.name) or "the reference", needs = needs, set = set })
          end
        end,
      }),
      (value ~= nil and ui.button("Clear", { id = id .. ":clear", tooltip = "Clear value", onClick = setNone })) --[[@as ui.Element]],
    })
  end
  return ui.text(type(value) == "table" and "(a table)" or tostring(value), { grow = 1 })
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
  return SHORT_LABELS[name] or format.words(name)
end
rows.shortLabel = shortLabel

-- The name of an item of a list of groups, such as an animation's, or its shader's file's, which heads it; nil for one without, which its number heads.
---@param decl table the list's declaration
---@return string?
local function itemName(decl, item)
  if decl.item and decl.item.kind == "group" and type(item) == "table" then
    if type(item.name) == "string" and item.name ~= "" then
      return item.name
    elseif type(item.shader) == "string" and item.shader ~= "" then
      return item.shader:match("[^/]*$")
    end
  end
end

-- What each item of a list is, to find it in another node's list: its name and which one of that name, or its number when it has none (DESIGN 13.4).
---@return (string|integer)[]
local function itemMarks(decl, list)
  local marks, count = {}, {}
  for i, item in ipairs(type(list) == "table" and list or {}) do
    local name = itemName(decl, item)
    if name then
      count[name] = (count[name] or 0) + 1
    end
    marks[i] = name and name .. "\n" .. count[name] or i
  end
  return marks
end

-- The key of an item that stands at places in the lists of the nodes of paths.
---@param key onlr.editor.Key the list's
---@param places integer[]
---@return onlr.editor.Key?
local function itemKeyOf(paths, key, places)
  local moves, placeOn = false, {}
  for n, path in ipairs(paths) do
    placeOn[path] = places[n]
    moves = moves or places[n] ~= places[1]
  end
  if not moves then
    return keyInside(key, "#" .. places[1])
  end
  return function(path)
    return keyOn(key, path) .. "#" .. placeOn[path]
  end
end

---An item that the list of every chosen node has.
---@class onlr.editor.Item
---@field mark string|integer what it is (itemMarks)
---@field title string
---@field value any or theirs that differ
---@field places integer[] where it stands in the list of each node

-- The items of the chosen nodes' lists that every one has, in the first one's order, and how many more there are.
---@param value any the list, or the nodes' that differ
---@param count integer how many nodes are chosen
---@return onlr.editor.Item[] items
---@return integer others
local function itemsOf(decl, value, count)
  local lists, placeOf = {}, {}
  for n = 1, count do
    lists[n], placeOf[n] = value, placeOf[1]
    if differs(value) then
      lists[n], placeOf[n] = value.each[n], nil
    end
    if not placeOf[n] then
      placeOf[n] = {}
      for i, mark in ipairs(itemMarks(decl, lists[n])) do
        placeOf[n][mark] = i
      end
    end
  end
  local items, others, seen = {}, 0, {}
  for n = 1, count do
    for i, mark in ipairs(itemMarks(decl, lists[n])) do
      if not seen[mark] then
        seen[mark] = true
        local places, every = {}, true
        for other = 1, count do
          places[other] = placeOf[other][mark]
          every = every and places[other] ~= nil
        end
        if every then
          items[#items + 1] = { mark = mark, title = itemName(decl, lists[n][i]) or tostring(i), places = places, value = commonOf(count, function(other)
            return lists[other][places[other]]
          end) }
        else
          others = others + 1
        end
      end
    end
  end
  return items, others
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
rows.matchPair = matchPair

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
    return { name = v.name, kind = "gradient", default = v.start, options = options }
  elseif v.type == "curve" then
    return { name = v.name, kind = "curve", default = v.start, options = options }
  elseif v.color then
    return { name = v.name, kind = "color", options = options }
  end
  return { name = v.name, kind = "numbers", size = SIZES[v.type], options = options }
end

-- The rows of a shader's values: one for each value that its file declares, as the preview read them, with its note's range,
-- colour and default. The node file keeps the values that the user set; the others show what they start with.
local function shaderValues(self, subject, out, id, path, values, set, key)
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
  for _, v in ipairs(info.values or {}) do
    local decl = valueDecl(v)
    local value, setValue = part(values, set, v.name, v.start, decl)
    local name = format.words(v.name)
    local fieldId = id .. "." .. v.name
    local fieldKey = keyInside(key, "." .. v.name)
    local lock = lockInside(subject, fieldId, fieldKey, decl)
    self.rowDrop = nil
    local control
    if decl.kind == "numbers" then
      local parts = {}
      for i = 1, decl.size do
        parts[i] = number(subject, fieldId .. ":" .. i, derive(value, function(list)
          return type(list) == "table" and list[i] or 0
        end), function(n, live)
          change(setValue, value, function(list)
            local new = {}
            for j = 1, decl.size do
              new[j] = j == i and n or type(list) == "table" and list[j] or 0
            end
            return new
          end, live)
        end)
      end
      control = ui.row({ gap = 4, grow = 1 }, parts)
    elseif decl.kind == "color" and v.type == "vec3" then
      -- a vec3's colour has no alpha: the colour's control shows it as 1, and the file keeps three numbers
      local four = derive(value, function(color)
        return type(color) == "table" and { color[1], color[2], color[3], 1 } or color
      end)
      control = rows.control(self, subject, fieldId, decl, four, function(new, live)
        setValue({ new[1], new[2], new[3] }, live)
      end)
    else
      control = rows.control(self, subject, fieldId, decl, value, setValue)
    end
    local drop = self.rowDrop
    self.rowDrop = nil
    if (lock and lock.on) or self.locked then
      if lock and lock.on then
        disable(control)
      end
      drop = nil
    end
    local title, keep = name, false
    if subject.running then
      title, keep = subject.running.keep(fieldId, name, { key .. "." .. v.name })
    end
    out[#out + 1] = property(title, v.description, { lock and lock.element or false, control, keep }, drop and self:dropProps(drop))
  end
end

-- The rows of a property: one row, or for a group and a list a heading with rows under it. title is a list's item's, whose × is remove.
-- lock: the value's lock, at the row's start, for a component's property and a node's own field; a locked value's controls are dimmed
-- and take nothing, nor a drop (DESIGN 13.4). key is the value's (resolve.keyOf), after its type's name in a node file.
-- A node of the running game has the same rows, with a Keep in place of the locks, the marks and the resets (12.6).
---@class onlr.editor.ListReorder
---@field dragId string
---@field rowId string
---@field onDrag fun(): string?, any
---@field onDragOver fun(dataType: string, value: any, x: number, y: number, where: "before"|"after"|nil): boolean?
---@field onDrop fun(dataType: string, value: any, x: number, y: number, where: "before"|"after"|nil)
---@field onMenu fun()

---@param lock onlr.editor.Lock?
---@param key onlr.editor.Key?
---@param reorder onlr.editor.ListReorder?
function rows.rows(self, subject, out, id, decl, value, set, title, mark, remove, lock, key, reorder)
  local running = subject.running
  local name = title or format.words(decl.name or "")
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
    if decl.kind == "group" then
      local groupDefaults = {}
      for _, f in ipairs(decl.fields or {}) do
        groupDefaults[f.name] = f.default
      end
      local function groupValue(other)
        return (part(value, set, other, groupDefaults[other]))
      end
      local visible = {}
      for _, field in ipairs(decl.fields or {}) do
        if matchesWhen(field.options and field.options.when, groupValue) then
          visible[#visible + 1] = field
        end
      end
      -- a group of 2-4 plain numeric fields renders on one compact inline row (like a vector)
      if isCompactNumericGroup(visible) and not title then
        local parts, keys, changed = {}, {}, false
        for _, field in ipairs(visible) do
          keys[#keys + 1] = keyInside(key, "." .. field.name)
          local fieldValue, setField = part(value, set, field.name, field.default)
          if not differs(fieldValue) and field.default ~= nil and not same(fieldValue, field.default) then
            changed = true
          end
          local tip = field.options and field.options.description or format.words(field.name)
          parts[#parts + 1] = labelled(shortLabel(field.name), tip, number(subject, id .. "." .. field.name, fieldValue, setField, field))
        end
        local four = #parts == 4
        if four then
          -- where four do not fit, they stand as two pairs, such as a part's place over its size
          parts = { ui.row({ gap = 4, grow = 1, align = "center" }, { parts[1], parts[2] }), ui.row({ gap = 4, grow = 1, align = "center" }, { parts[3], parts[4] }) }
        end
        local control = ui.row({ gap = 4, grow = 1, align = "center", wrap = four or nil }, parts)
        if running then
          local shown, keep = running.keep(id, name, keys)
          out[#out + 1] = property(shown, description, { control, keep })
          return
        end
        if lock and lock.on then
          disable(control)
        end
        local reset = false ---@type ui.Element|false
        if not mark and not (lock and (lock.on or (lock.inside or 0) > 0)) and changed and decl.default ~= nil then
          local default = decl.default
          reset = fields.reset(id, "Reset: back to the type's default", function()
            set(format.copy(default))
          end)
        end
        self.locked = wasLocked
        local highlight = mark ~= nil or (not self.inBase and reset ~= false)
        local label = highlight and { { text = name, color = "accent" } } or name
        -- a sprite's part is picked on its sheet (DESIGN 13.14)
        local sheet = key == "onlr.sprite.quad" and ui.button({ ui.icon("onlr.cut") }, { id = id .. ":sheet", slot = "end", tooltip = "Pick the part on the image, in the Animation workspace",
          onClick = function()
            require("animationpanels").openSheet(subject.file, subject.paths)
          end })
        out[#out + 1] = property(label, description, { lock and lock.element or false, control, sheet, inSlot(mark, "end", lock), reset })
        return
      end
      local fi = 1
      while fi <= #visible do
        local field = visible[fi]
        local nextField = visible[fi + 1]
        local spec = matchPair(field, nextField, function() return true end)
        if spec then
          local v1, v2 = groupValue(field.name), groupValue(nextField.name)
          local keys = key and { keyInside(key, "." .. field.name), keyInside(key, "." .. nextField.name) }
          local pairLock = lockInside(subject, id .. "." .. field.name, keys)
          -- each of the running game's two goes to it alone
          local links = spec.link and not running
          local linkKey = (subject.file or "") .. ":" .. id .. ":" .. spec.label
          local linked = links and self.links[linkKey] == true
          local function setPairField(changed, other)
            local otherMin = type(other.options and other.options.min) == "number" and other.options.min or nil
            local otherInt = other.kind == "integer"
            return function(newA, live)
              change(set, value, function(group)
                local whole = type(group) == "table" and copy(group) or {}
                local oldA, oldB = whole[changed.name] or changed.default, whole[other.name] or other.default
                whole[changed.name] = newA
                if linked and type(oldA) == "number" and type(oldB) == "number" then
                  whole[other.name] = fields.scalePartner(oldA, oldB, newA, otherMin, otherInt)
                end
                return whole
              end, live)
            end
          end
          local parts = {
            labelled(shortLabel(field.name), field.options and field.options.description or format.words(field.name),
              pairNumber(subject, id .. "." .. field.name, v1, setPairField(field, nextField), field)),
            labelled(shortLabel(nextField.name), nextField.options and nextField.options.description or format.words(nextField.name),
              pairNumber(subject, id .. "." .. nextField.name, v2, setPairField(nextField, field), nextField)),
          }
          if links then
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
          local shown, keep = spec.label, false
          if running then
            shown, keep = running.keep(id .. "." .. field.name, spec.label, keys)
          end
          inner[#inner + 1] = property(shown, pairTip, { pairLock and pairLock.element or false, control, keep })
          fi = fi + 2
        else
          local fieldValue, setField = part(value, set, field.name, field.default, field)
          local fieldId, fieldKey = id .. "." .. field.name, keyInside(key, "." .. field.name)
          if field.kind == "values" then
            shaderValues(self, subject, inner, fieldId, resolve.shaderBeside(decl, groupValue), fieldValue, setField, fieldKey)
          else
            rows.rows(self, subject, inner, fieldId, field, fieldValue, setField, nil, nil, nil, lockInside(subject, fieldId, fieldKey, field), fieldKey)
          end
          fi = fi + 1
        end
      end
    else
      -- where the chosen nodes' lists differ, the items that all of them have, each at its own place in each list, as the owner chose on
      -- 2026-12-28 (DESIGN 13.4)
      local items, others = itemsOf(decl, value, running and 1 or #subject.paths)
      local canReorder = not running and not self.locked and #items > 1
      local function moveListItem(fromItem, toItem, where)
        if not fromItem or not toItem or fromItem.mark == toItem.mark then
          return
        end
        if key then
          local fromPlaces, destPlaces = {}, {}
          for ni = 1, #subject.paths do
            local f, t = fromItem.places[ni], toItem.places[ni]
            if f and t then
              local d = where == "after" and t + 1 or t
              if f < d then
                d = d - 1
              end
              fromPlaces[ni], destPlaces[ni] = f, d
            end
          end
          moveListLocks(subject.file, subject.paths, key, fromPlaces, destPlaces)
        end
        change(set, value, function(own)
          local marks = itemMarks(decl, own)
          local fromPlace, toPlace
          for place, m in ipairs(marks) do
            if m == fromItem.mark then
              fromPlace = place
            elseif m == toItem.mark then
              toPlace = place
            end
          end
          if not fromPlace or not toPlace then
            return copy(own)
          end
          local dest = where == "after" and toPlace + 1 or toPlace
          if fromPlace < dest then
            dest = dest - 1
          end
          if dest == fromPlace or dest < 1 or dest > #own then
            return copy(own)
          end
          local whole = copy(own)
          local moved = table.remove(whole, fromPlace)
          table.insert(whole, dest, moved)
          return whole
        end)
      end
      for idx, item in ipairs(items) do
        -- an item's id has # and its number, as ui names an element without an id by its parent's and a dot and its place
        local itemId = id .. "#" .. item.places[1]
        local itemKey = key and itemKeyOf(subject.paths, key, item.places)
        local itemLock = lockInside(subject, itemId, itemKey, decl.item)
        local itemBlocked = itemKey and itemLock and hasLockedAtOrInside(subject.file, subject.paths, itemKey) or false
        -- Changes the item in each node's list, or takes it out when it gets none.
        local function setItem(new, live)
          local goes = type(new) ~= "function" and (new == nil or resolve.isNone(decl.item, new))
          if goes and running then
            running.removeItem(key, item.places[1])
            return
          elseif goes and key then
            shiftListLocks(subject.file, subject.paths, key, item.places)
          end
          change(set, value, function(own)
            local whole = copy(own)
            for place, mark in ipairs(itemMarks(decl, own)) do
              if mark == item.mark then
                if goes then
                  table.remove(whole, place)
                else
                  whole[place] = rows.valueFor(new, own[place])
                end
                break
              end
            end
            return whole
          end, live)
        end
        local itemReorder
        if canReorder then
          itemReorder = {
            dragId = itemId .. ":drag",
            rowId = itemId .. ":row",
            onDrag = function()
              return "onlr.listItem", { listId = id, index = idx }
            end,
            onDragOver = function(dataType, v, _, _, where)
              return dataType == "onlr.listItem" and type(v) == "table" and v.listId == id
                and v.index ~= idx and v.index ~= (where == "before" and idx - 1 or idx + 1)
            end,
            onDrop = function(_, v, _, _, where)
              if type(v) == "table" and v.listId == id and items[v.index] then
                moveListItem(items[v.index], item, where)
              end
            end,
            onMenu = function()
              self.panel:openMenu({
                { label = "Move up", enabled = idx > 1, onClick = function() moveListItem(item, items[idx - 1], "before") end },
                { label = "Move down", enabled = idx < #items, onClick = function() moveListItem(item, items[idx + 1], "after") end },
              })
            end,
          }
        end
        rows.rows(self, subject, inner, itemId, decl.item or { kind = "string" }, item.value, setItem, item.title, nil,
          fields.listButton(itemId .. ":remove", "\u{00D7}", itemBlocked and "Unlock this item before removing"
            or differs(value) and "Remove from each node's list" or "Remove", function()
              setItem(nil)
            end, itemBlocked), itemLock, itemKey, itemReorder)
      end
      if others > 0 then
        inner[#inner + 1] = ui.text(("%d %s %s not on every node."):format(others, (items[1] and "more " or "") .. (others == 1 and "item" or "items"),
          others == 1 and "is" or "are"), { style = STYLES.note, wrap = true })
      end
      -- a file or a node is not chosen in the running game, so its list gets no item that would name none
      local fixed = running ~= nil and resolve.isNone(decl.item, "")
      local tip = fixed and "Add files and nodes in the node file, not while playing" or differs(value) and "Add an item to each node's list" or "Add"
      inner[#inner + 1] = ui.row({ gap = 6 }, { ui.space(), fields.listButton(id .. ":add", "+", tip, function()
        local item = decl.item and decl.item.default
        if item == nil then
          -- a kind without a default names a file or a node, none yet; a font needs no file
          item = decl.item and decl.item.kind == "font" and { size = decl.item.options.size or 12 } or ""
        end
        if running then
          running.addItem(key, #items + 1, item)
          return
        end
        change(set, value, function(own)
          local whole = type(own) == "table" and copy(own) or {}
          whole[#whole + 1] = copy(item)
          return whole
        end)
      end, fixed) })
    end
    self.locked = wasLocked
    if lock and lock.on then
      inner = { ui.column({ gap = 6, stretch = true, disabled = true }, inner) }
    end
    -- an instance's buttons are in the heading, so a closed group shows them too, and the Keep of a running list whose items the user added
    -- or took out
    local heading, keep = name, false ---@type string|table, ui.Element|false
    if running and decl.kind == "list" then
      heading, keep = running.keep(id, name, { key })
    end
    table.insert(inner, 1, inSlot(mark or keep, "heading", lock))
    local section = ui.section(heading, { id = id, gap = 6, grow = (remove or lock) and 1 or nil, tooltip = description, open = self.folded[foldKey] == false,
      onDrag = reorder and reorder.onDrag or nil,
      dropBeside = reorder ~= nil,
      onDragOver = reorder and reorder.onDragOver or nil,
      onDrop = reorder and reorder.onDrop or nil,
      onMenu = reorder and reorder.onMenu or nil,
      onChange = function(open)
        self.folded[foldKey] = not open
        self.panel:redraw()
      end }, inner)
    -- an item that is a group or a list has its × beside its heading, and a property its lock before it
    out[#out + 1] = (remove or lock) and ui.row({ gap = 6, align = "start" }, { lock and lock.element or false, section, remove or false }) or section
  elseif running then
    local shown, keep = running.keep(id, name, { key })
    out[#out + 1] = property(shown, description, { rows.control(self, subject, id, decl, value, set), keep, inSlot(remove, "end") })
  else
    self.rowDrop = nil
    local control = rows.control(self, subject, id, decl, value, set)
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
    -- default again, as OpenECS-std's Settings window does (DESIGN 13.4); an instance's change has its own mark instead, which reverts
    -- it to the base's value, and a list's item has none
    local reset = false ---@type ui.Element|false
    if not mark and not remove and not (lock and lock.on) and not differs(value) and decl.default ~= nil and not same(value, decl.default) then
      local default = decl.default
      reset = fields.reset(id, "Reset: back to the type's default", function()
        set(format.copy(default))
      end)
    end
    local highlight = mark ~= nil or (not self.inBase and reset ~= false)
    local label = highlight and { { text = name, color = "accent" } } or name
    local grip = reorder and ui.row({ id = reorder.dragId, slot = "start", padding = 2, tooltip = "Drag to reorder", onDrag = reorder.onDrag }, {
      ui.icon("onlr.grip", { color = "textDim" }),
    }) or false
    local prop = property(label, description, { lock and lock.element or false, grip, control, inSlot(mark, "end", lock), reset, inSlot(remove, "end") },
      drop and self:dropProps(drop))
    out[#out + 1] = reorder and ui.column({
      id = reorder.rowId, stretch = true, dropBeside = true,
      onDragOver = reorder.onDragOver, onDrop = reorder.onDrop, onMenu = reorder.onMenu,
    }, { prop }) or prop
  end
end

return rows
