-- What the user changes in a node of the running game, in the inspector and in a node view (DESIGN 12.6). The game gets every step of a drag;
-- its end alone is noted here, as what the inspector's Keep writes into the node file.

local format = require("format")
local project = require("project")
local resolve = require("resolve")
local runners = require("runners")
local tags = require("tags")

local changes = {}

---What the user changed in a running node.
---@class onlr.editor.RunningChange
---@field fields table<string, any>
---@field tags table<string, boolean> those that the user put on it as true, and those taken off as false, as a script may have changed others
---@field values table<string, table<string, onlr.editor.RunningNote>> its components', by type and key (resolve.keyOf)

---@class onlr.editor.RunningNote
---@field path (string|integer)[]
---@field value any
---@field from table[]? of a list that the user added an item to, or took one out of, which is kept as a whole: the lists of the node file that it
---may take the place of, the one that it was made of and those that Keep wrote since
---@field why string? why it cannot be kept

---A drag that changes a running node, as long as it goes on.
---@class onlr.editor.RunningDrag
---@field key string what changes it, a control or a view
---@field node table
---@field starts table<string, { target: onlr.editor.RunningTarget, value: any }> what each value that it changed was as it began

---What a control or a handle changes in a running node, as project.setNodes takes it of a node file's.
---@class onlr.editor.RunningSet
---@field fields table<string, any>?
---@field values table<string, table<string, any>>? its components' properties, each whole, by type and name

---The node of a node file that a running node was made of, where Keep writes, or why there is none.
---@param node table what the game sent of the running node
---@return onlr.editor.Node? held
---@return string? why
function changes.heldBy(node)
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

-- A component's properties as a group's fields.
---@param typeName string
---@return table
local function declOf(typeName)
  return { fields = (project.typeInfo(typeName) or {}).properties }
end

-- What a value of a shader starts with, which a node file leaves out; nil for one that the shader does not have.
---@param path string?
---@param name string
---@return any
local function startOf(path, name)
  for _, value in ipairs(path and (project.shaderInfo(path) or {}).values or {}) do
    if value.name == name then
      return value.start
    end
  end
end

---What a component has where a path of names and items' numbers leads, with the default of a property, a group's field or a shader's value
---that a node file leaves out (DESIGN 4.2); nil for an item that its list lacks.
---@param typeName string
---@param values table<string, any> the component's
---@param path (string|integer)[]
---@return any
function changes.valueAt(typeName, values, path)
  local decl, held, shader = declOf(typeName), values, nil ---@type table, any, string?
  for _, step in ipairs(path) do
    local holder, inside = type(held) == "table" and held or {}, declInside(decl, step)
    held = holder[step]
    if held == nil and decl.kind == "values" then
      held = startOf(shader, step --[[@as string]])
    elseif held == nil and decl.kind ~= "list" then
      held = inside.default
    end
    shader = inside.kind == "values" and resolve.shaderBeside(decl, function(name) return holder[name] end) or nil
    decl = inside
  end
  return held
end

-- What the user changed in a running node so far.
---@param node table
---@return onlr.editor.RunningChange
local function changeOf(node)
  local running, id = runners.running, tostring(node.n)
  running.changed = running.changed or {}
  running.changed[id] = running.changed[id] or { fields = {}, tags = {}, values = {} }
  return running.changed[id]
end

-- A part of a path: its steps from first to last.
local function steps(path, first, last)
  local out = {}
  for i = first, last do
    out[#out + 1] = path[i]
  end
  return out
end

-- How many items a component's list has.
local function countOf(typeName, values, path)
  return #(changes.valueAt(typeName, values, path) or {})
end

-- Why a list's items, which are known by their numbers, are not the node file's any more.
local function otherItems(node)
  return ("The game changed this list, so its items are not those of %s"):format(node.file)
end

-- Notes a list that the user adds an item to, takes one out of, or changes after that. From then on Keep writes the list as a whole: the node
-- file's with what the user changed in it, and not the game's, which a script may have changed too. Its items are known by their numbers, so
-- it cannot be kept once a script gave the game's list another count.
---@param node table
---@param notes table<string, onlr.editor.RunningNote> the component's
---@param path (string|integer)[] to the list
---@param edit fun(list: table) makes the change in the list to keep
---@param why string? why the change cannot be kept
local function noteList(node, notes, typeName, path, edit, why)
  local key, held = resolve.keyOf(path), changes.heldBy(node)
  local component = held and held.components[typeName]
  local has = component and changes.valueAt(typeName, component.values, path) or {}
  local note = notes[key]
  if not (note and note.from) or format.same(note.value, has) then
    local from = note and note.from or {}
    from[#from + 1] = format.copy(has)
    note = { path = path, value = format.copy(has), from = from, why = note and note.why }
    notes[key] = note
    -- what the user set in it before is kept with it
    for other, inner in pairs(notes) do
      if #inner.path > #path and resolve.keyOf(steps(inner.path, 1, #path)) == key then
        resolve.put(note.value, {}, steps(inner.path, #path + 1, #inner.path), inner.value)
        note.why = note.why or inner.why
        notes[other] = nil
      end
    end
  end
  for _, now in ipairs(runners.running.values or {}) do
    node = now.n == node.n and now or node -- with what it got since the control that changes it showed
  end
  if #note.value ~= countOf(typeName, node.components[typeName] or {}, path) then
    why = otherItems(node)
  end
  note.why = note.why or why
  if not note.why then
    edit(note.value)
  end
end

-- Notes what the user set, which Keep writes, before the game gets it.
---@param node table
---@param target onlr.editor.RunningTarget
---@param value any
local function note(node, target, value)
  local change = changeOf(node)
  if target.component then
    local path = assert(target.path)
    local notes = change.values[target.component] or {}
    change.values[target.component] = notes
    -- a translated text's node file holds a key, such as menu.start, where the game has the language's text (DESIGN 7.4)
    local decl, why = declOf(target.component), nil
    for _, step in ipairs(path) do
      decl = declInside(decl, step)
    end
    if decl.options and decl.options.translate then
      why = ("%s has a translation key here, not a text"):format(node.file)
    end
    for i = 1, #path - 1 do
      local list = steps(path, 1, i)
      local whole = notes[resolve.keyOf(list)]
      if whole and whole.from then
        noteList(node, notes, target.component, list, function(items)
          resolve.put(items, {}, steps(path, i + 1, #path), format.copy(value))
        end, why)
        return
      end
    end
    notes[resolve.keyOf(path)] = { path = path, value = value, why = why }
  elseif target.field == "tags" then
    local had, has = {}, {}
    for _, tag in ipairs(node.tags or {}) do
      had[tag] = true
    end
    for _, tag in ipairs(value) do
      has[tag] = true
      if not had[tag] then
        change.tags[tag] = true
      end
    end
    for tag in pairs(had) do
      if not has[tag] then
        change.tags[tag] = false
      end
    end
  else
    change.fields[target.field] = value
  end
end

-- Calls fn for each value inside one that a control or a handle gives whole, with its path, what it was and what it is now.
local function eachInside(decl, was, is, path, fn)
  if type(is) ~= "table" or decl.kind ~= "group" and decl.kind ~= "list" and decl.kind ~= "values" then
    fn(path, was, is)
    return
  end
  for step, value in pairs(is) do
    local inside, had = steps(path, 1, #path), nil
    inside[#inside + 1] = step
    if type(was) == "table" then
      had = was[step]
    end
    eachInside(declInside(decl, step), had, value, inside, fn)
  end
end

---Sets values of a running node: the game gets each one that the user changed, so what a script changed beside it stays. While a drag goes on,
---live, the game follows it, and what each value was as the drag began is kept, for changes.cancel; its end notes those that came out other,
---so Keep comes up at the release, and moves no control in mid-drag.
---@param key string what changes them, a control or a view, so a drag that never ended is not taken for another's
---@param node table what the game sent of the node
---@param set onlr.editor.RunningSet
---@param live boolean?
function changes.set(key, node, set, live)
  local running = runners.running
  if not running.drag or running.drag.key ~= key then
    running.drag = { key = key, node = node, starts = {} }
  end
  local starts = running.drag.starts
  local function pass(id, target, was, is)
    if not starts[id] then
      if format.same(was, is) then
        return
      end
      starts[id] = { target = target, value = was }
    end
    if not live and not format.same(starts[id].value, is) then
      note(node, target, is)
    end
    runners.set(node.n, target, is)
  end
  for field, value in pairs(set.fields or {}) do
    pass(field, { field = field }, node[field], value)
  end
  for typeName, values in pairs(set.values or {}) do
    local has, decl = node.components[typeName] or {}, declOf(typeName)
    for name, value in pairs(values) do
      eachInside(declInside(decl, name), has[name], value, { name }, function(path, was, is)
        pass(typeName .. "." .. resolve.keyOf(path), { component = typeName, path = path }, was, is)
      end)
    end
  end
  if not live then
    running.drag = nil
  end
end

---Takes back what a drag gave the game, when Escape ends it.
function changes.cancel()
  local drag = runners.running.drag
  if drag then
    runners.running.drag = nil
    for _, start in pairs(drag.starts) do
      runners.set(drag.node.n, start.target, start.value)
    end
  end
end

-- Puts an item into a list of a running component, or takes one out, in the game and in what Keep writes.
---@param path (string|integer)[] to the item
---@param edit "add"|"remove"
---@param item any
local function editList(node, typeName, path, edit, item)
  local change, place = changeOf(node), path[#path] --[[@as integer]]
  change.values[typeName] = change.values[typeName] or {}
  noteList(node, change.values[typeName], typeName, steps(path, 1, #path - 1), function(list)
    if edit == "add" then
      table.insert(list, place, format.copy(item))
    else
      table.remove(list, place)
    end
  end)
  runners.set(node.n, { component = typeName, path = path }, item, edit)
end

---Adds an item to a list of a running component, at the place that its path ends in.
---@param node table what the game sent of the node
---@param typeName string
---@param path (string|integer)[]
---@param item any as a node file holds it
function changes.addItem(node, typeName, path, item)
  editList(node, typeName, path, "add", item)
end

---Takes an item out of a list of a running component.
---@param node table
---@param typeName string
---@param path (string|integer)[] to the item
function changes.removeItem(node, typeName, path)
  editList(node, typeName, path, "remove")
end

---What the user changed in a running node and its node file does not have: fields, as project.setNodes takes them, and components' values by
---type and key.
---@param node table
---@param held onlr.editor.Node? changes.heldBy's
---@return { fields: table<string, any>, values: table<string, table<string, onlr.editor.RunningNote>> }
function changes.unkept(node, held)
  local out = { fields = {}, values = {} }
  local change = (runners.running.changed or {})[tostring(node.n)]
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
    for key, one in pairs(notes) do
      local kept = false
      if component and key == "enabled" then
        kept = one.value == (component.values.enabled ~= false)
      elseif component then
        kept = not one.why and format.same(one.value, changes.valueAt(typeName, component.values, one.path))
      end
      if not kept then
        out.values[typeName] = out.values[typeName] or {}
        out.values[typeName][key] = one
      end
    end
  end
  return out
end

---Why Keep cannot write a value that the user set in a component, a lock aside; nil when it can.
---@param node table
---@param typeName string
---@param values table<string, any> the component's in the node file
---@param one onlr.editor.RunningNote
---@return string?
function changes.refusal(node, typeName, values, one)
  for i, step in ipairs(one.path) do
    local list = steps(one.path, 1, i - 1)
    if type(step) == "number" and countOf(typeName, values, list) ~= countOf(typeName, node.components[typeName], list) then
      return one.why or otherItems(node)
    end
  end
  local has = one.from and changes.valueAt(typeName, values, one.path)
  for _, list in ipairs(one.from or {}) do
    if format.same(list, has) then
      return one.why
    end
  end
  return one.why or one.from and ("This list changed in %s since you changed it here"):format(node.file) or nil
end

return changes
