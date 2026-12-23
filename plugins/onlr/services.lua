-- The editor's project services (DESIGN 13.1): plain-value actions that panels and outside callers share, so a click and a call run
-- one code path and each edit is one change that Ctrl+Z undoes.

local project = require("project")
local edits = require("projectedits")
local resolve = require("resolve")
local runners = require("runners")

local FIELDS = {}
for _, field in ipairs(resolve.FIELDS) do
  FIELDS[field] = true
end

local NUMBER_FIELDS = { posX = true, posY = true, rot = true, sclX = true, sclY = true, z = true }
local LIST_STRING_FIELDS = { tags = true, componentOrder = true }
local VECTOR_KEYS = { x = true, y = true }
local VECTOR3_KEYS = { x = true, y = true, z = true }
local SOUND_KEYS = { path = true, stream = true }
local FONT_KEYS = { path = true, size = true }
local CURVE_POINT_KEYS = { x = true, y = true, blend = true, slope = true }
local CURVE_BLENDS = { smooth = true, linear = true, steps = true }
local GRADIENT_KEYS = { stops = true, blend = true }
local GRADIENT_STOP_KEYS = { position = true, color = true }
local GRADIENT_BLENDS = { smooth = true, steps = true }

local function isFiniteNumber(v)
  return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function isList(t)
  if type(t) ~= "table" then
    return false
  end
  local n = #t
  for k in pairs(t) do
    if type(k) ~= "number" or k < 1 or k > n or k % 1 ~= 0 then
      return false
    end
  end
  return true
end

local function isValidColor(v)
  if not isList(v) or (#v ~= 3 and #v ~= 4) then
    return false
  end
  for i = 1, #v do
    if not isFiniteNumber(v[i]) then
      return false
    end
  end
  return true
end

local function hasOnlyKeys(t, allowed)
  for k in pairs(t) do
    if not allowed[k] then
      return false, k
    end
  end
  return true
end

local function validateField(field, value)
  if value == nil then
    return true
  end
  if field == "name" then
    if type(value) ~= "string" then
      return false, "Field name expects a string."
    end
  elseif NUMBER_FIELDS[field] then
    if not isFiniteNumber(value) then
      return false, ("Field %s expects a finite number."):format(field)
    end
  elseif field == "active" then
    if type(value) ~= "boolean" then
      return false, "Field active expects a boolean."
    end
  elseif LIST_STRING_FIELDS[field] then
    if not isList(value) then
      return false, ("Field %s expects a list of non-empty strings."):format(field)
    end
    for i = 1, #value do
      if type(value[i]) ~= "string" or value[i] == "" then
        return false, ("Field %s expects a list of non-empty strings."):format(field)
      end
    end
  end
  return true
end

local function findGroupField(decl, key)
  for _, field in ipairs(decl.fields or {}) do
    if field.name == key then
      return field
    end
  end
end

local function validateProperty(decl, value, path)
  local kind = decl.kind
  if kind == "bool" then
    if type(value) ~= "boolean" then
      return false, ("Property %s expects a boolean."):format(path)
    end
  elseif kind == "integer" then
    if not isFiniteNumber(value) or value ~= math.floor(value) then
      return false, ("Property %s expects an integer."):format(path)
    end
  elseif kind == "number" then
    if not isFiniteNumber(value) then
      return false, ("Property %s expects a finite number."):format(path)
    end
  elseif kind == "string" then
    if type(value) ~= "string" then
      return false, ("Property %s expects a string."):format(path)
    end
  elseif kind == "choice" then
    if type(value) ~= "string" then
      return false, ("Property %s expects a choice string."):format(path)
    end
    local choices = decl.options and decl.options.choices or {}
    for _, choice in ipairs(choices) do
      if value == choice then
        return true
      end
    end
    return false, ("Property %s value %q is not one of: %s."):format(path, value, table.concat(choices, ", "))
  elseif kind == "color" then
    if not isValidColor(value) then
      return false, ("Property %s expects a color list of 3 or 4 finite numbers."):format(path)
    end
  elseif kind == "vector" then
    if type(value) ~= "table" then
      return false, ("Property %s expects a vector { x, y }."):format(path)
    end
    local okKeys, badKey = hasOnlyKeys(value, VECTOR_KEYS)
    if not okKeys then
      return false, ("Property %s has unknown vector field %s."):format(path, tostring(badKey))
    end
    if not isFiniteNumber(value.x) or not isFiniteNumber(value.y) then
      return false, ("Property %s expects numeric x and y."):format(path)
    end
  elseif kind == "vector3" then
    if type(value) ~= "table" then
      return false, ("Property %s expects a vector3 { x, y, z }."):format(path)
    end
    local okKeys, badKey = hasOnlyKeys(value, VECTOR3_KEYS)
    if not okKeys then
      return false, ("Property %s has unknown vector3 field %s."):format(path, tostring(badKey))
    end
    if not isFiniteNumber(value.x) or not isFiniteNumber(value.y) or not isFiniteNumber(value.z) then
      return false, ("Property %s expects numeric x, y and z."):format(path)
    end
  elseif kind == "curve" then
    if not isList(value) or #value < 2 then
      return false, ("Property %s expects a curve list with at least 2 points."):format(path)
    end
    for i, pt in ipairs(value) do
      if type(pt) ~= "table" or not isFiniteNumber(pt.x) or not isFiniteNumber(pt.y) then
        return false, ("Property %s[%d] expects numeric x and y."):format(path, i)
      end
      local okKeys, badKey = hasOnlyKeys(pt, CURVE_POINT_KEYS)
      if not okKeys then
        return false, ("Property %s[%d] has unknown point field %s."):format(path, i, tostring(badKey))
      end
      if pt.blend ~= nil and not CURVE_BLENDS[pt.blend] then
        return false, ("Property %s[%d] blend must be smooth, linear or steps."):format(path, i)
      end
      if pt.slope ~= nil and not isFiniteNumber(pt.slope) then
        return false, ("Property %s[%d] slope must be a finite number."):format(path, i)
      end
    end
  elseif kind == "gradient" then
    if type(value) ~= "table" then
      return false, ("Property %s expects a gradient table { stops, blend }."):format(path)
    end
    local okKeys, badKey = hasOnlyKeys(value, GRADIENT_KEYS)
    if not okKeys then
      return false, ("Property %s has unknown gradient field %s."):format(path, tostring(badKey))
    end
    if value.blend ~= nil and not GRADIENT_BLENDS[value.blend] then
      return false, ("Property %s blend must be smooth or steps."):format(path)
    end
    if not isList(value.stops) or #value.stops < 2 then
      return false, ("Property %s expects at least 2 gradient stops."):format(path)
    end
    for i, stop in ipairs(value.stops) do
      if type(stop) ~= "table" then
        return false, ("Property %s.stops[%d] expects a table."):format(path, i)
      end
      local okStopKeys, badStopKey = hasOnlyKeys(stop, GRADIENT_STOP_KEYS)
      if not okStopKeys then
        return false, ("Property %s.stops[%d] has unknown field %s."):format(path, i, tostring(badStopKey))
      end
      if not isFiniteNumber(stop.position) or not isValidColor(stop.color) then
        return false, ("Property %s.stops[%d] expects numeric position and a color list."):format(path, i)
      end
    end
  elseif kind == "image" or kind == "shader" or kind == "tileset" or kind == "file" or kind == "nodeFile" or kind == "node" or kind == "component" then
    if type(value) ~= "string" then
      return false, ("Property %s expects a string."):format(path)
    end
  elseif kind == "sound" then
    if type(value) == "table" then
      local okKeys, badKey = hasOnlyKeys(value, SOUND_KEYS)
      if not okKeys then
        return false, ("Property %s has unknown sound field %s."):format(path, tostring(badKey))
      end
      if value.path ~= nil and type(value.path) ~= "string" then
        return false, ("Property %s.path expects a string."):format(path)
      end
      if value.stream ~= nil and type(value.stream) ~= "boolean" then
        return false, ("Property %s.stream expects a boolean."):format(path)
      end
    elseif type(value) ~= "string" then
      return false, ("Property %s expects a sound path string or { path, stream }."):format(path)
    end
  elseif kind == "font" then
    if type(value) ~= "table" then
      return false, ("Property %s expects a font table { path, size }."):format(path)
    end
    local okKeys, badKey = hasOnlyKeys(value, FONT_KEYS)
    if not okKeys then
      return false, ("Property %s has unknown font field %s."):format(path, tostring(badKey))
    end
    if value.path ~= nil and type(value.path) ~= "string" then
      return false, ("Property %s.path expects a string."):format(path)
    end
    if value.size ~= nil and (not isFiniteNumber(value.size) or value.size <= 0) then
      return false, ("Property %s.size expects a positive finite number."):format(path)
    end
  elseif kind == "values" then
    if type(value) ~= "table" then
      return false, ("Property %s expects a table of shader values."):format(path)
    end
    for k, v in pairs(value) do
      local tv = type(v)
      if tv == "table" then
        if not isList(v) then
          return false, ("Property %s.%s expects a list of finite numbers."):format(path, tostring(k))
        end
        for i = 1, #v do
          if not isFiniteNumber(v[i]) then
            return false, ("Property %s.%s[%d] expects a finite number."):format(path, tostring(k), i)
          end
        end
      elseif tv ~= "string" and tv ~= "boolean" and not isFiniteNumber(v) then
        return false, ("Property %s.%s expects a finite number, boolean, string or number list."):format(path, tostring(k))
      end
    end
  elseif kind == "list" then
    if not isList(value) then
      return false, ("Property %s expects a list."):format(path)
    end
    for i = 1, #value do
      local ok, err = validateProperty(decl.item, value[i], ("%s[%d]"):format(path, i))
      if not ok then
        return false, err
      end
    end
  elseif kind == "group" then
    if type(value) ~= "table" then
      return false, ("Property %s expects a table."):format(path)
    end
    for k, v in pairs(value) do
      local fieldDecl = findGroupField(decl, k)
      if not fieldDecl then
        return false, ("Unknown field %s in property %s."):format(tostring(k), path)
      end
      local ok, err = validateProperty(fieldDecl, v, ("%s.%s"):format(path, tostring(k)))
      if not ok then
        return false, err
      end
    end
  end
  return true
end

local function fail(message)
  return { ok = false, error = message }
end

local function normalizeNeed(rawNeed)
  if type(rawNeed) == "table" and rawNeed.types then
    return rawNeed
  end
  local types = type(rawNeed) == "table" and rawNeed or { rawNeed }
  return { types = types, where = "node" }
end

local function normalizePaths(node)
  if type(node) == "string" then
    if node == "" then
      return nil, "No node was given."
    end
    return { node }
  elseif type(node) == "table" then
    local list = {}
    for _, path in ipairs(node) do
      if type(path) ~= "string" or path == "" then
        return nil, "Each node must be a non-empty id or path."
      end
      list[#list + 1] = path
    end
    if #list == 0 then
      return nil, "No node was given."
    end
    return list
  end
  return nil, "No node was given."
end

local function openTree(file)
  if project.folder() == "" then
    return nil, "No project is open."
  end
  if type(file) ~= "string" or file == "" then
    return nil, "No node file was given."
  end
  if not project.isNodeFile(file) or not project.file(file) then
    return nil, "Node file not found: " .. file
  end
  local t = project.tree(file)
  if not t then
    return nil, "Node file not found: " .. file
  end
  if t.error then
    return nil, tostring(t.error)
  end
  return t
end

local function checkNodes(t, node)
  local paths, err = normalizePaths(node)
  if not paths then
    return nil, err
  end
  for _, path in ipairs(paths) do
    if not t.index[path] then
      return nil, "Node not found: " .. path
    end
  end
  return paths
end

local function knownType(typeName)
  for _, name in ipairs(project.typeNames()) do
    if name == typeName then
      return true
    end
  end
  return false
end

local function collectWarnings(files)
  local warnings = {}
  local hasColliderType = knownType("physics.collider")
  for _, file in ipairs(files) do
    local t = project.tree(file)
    if t and not t.error then
      for _, node in ipairs(t.order or {}) do
        local names = {}
        for typeName in pairs(node.components or {}) do
          names[#names + 1] = typeName
        end
        table.sort(names)
        local seenClashes = {}
        for _, typeName in ipairs(names) do
          local info = project.typeInfo(typeName)
          for _, rawNeed in ipairs(info and info.needs or {}) do
            local need = normalizeNeed(rawNeed)
            local where = need.where or "node"
            if edits.needApplies(node, typeName, info, need) then
              local met = false
              if where == "node" then
                for _, one in ipairs(need.types) do
                  if node.components[one] ~= nil then
                    met = true
                    break
                  end
                end
              elseif where == "above" then
                met = project.above(file, node.path, need.types)
              else
                met = project.inTree(file, need.types)
              end
              if not met then
                local label = table.concat(need.types, " or ")
                local message
                if where == "node" then
                  message = ("The node has no %s, which %s needs."):format(label, typeName)
                elseif where == "above" then
                  message = ("Neither this node nor one above it has a %s, which %s needs."):format(label, typeName)
                else
                  message = ("No node has a %s, which %s needs."):format(label, typeName)
                end
                warnings[#warnings + 1] = {
                  file = file,
                  node = node.path,
                  component = typeName,
                  kind = "need",
                  where = where,
                  message = message,
                }
              end
            end
          end
          for _, other in ipairs(project.conflictsOf(node, typeName)) do
            local a, b = typeName, other
            if a > b then
              a, b = b, a
            end
            local pair = a .. "\0" .. b
            if not seenClashes[pair] then
              seenClashes[pair] = true
              warnings[#warnings + 1] = {
                file = file,
                node = node.path,
                component = typeName,
                kind = "conflict",
                message = ("Conflicts with %s on this node."):format(other),
              }
            end
          end
          if typeName == "physics.body" and hasColliderType and not project.hasPhysicsCollider(node) then
            warnings[#warnings + 1] = {
              file = file,
              node = node.path,
              component = typeName,
              kind = "collider",
              message = "Add a physics.collider on this node or a child for it to collide.",
            }
          end
        end
      end
    end
  end
  return warnings
end

---Checks every node file of the project, or one node file, in the preview and collects Inspector warnings.
---@param file string? node file path, or empty/nil to check every node file
---@param onDone fun(result: table)
local function check(file, onDone)
  if project.folder() == "" then
    onDone({ ok = false, checked = {}, errors = { { message = "No project is open." } }, warnings = {} })
    return
  end
  local files
  if file and file ~= "" then
    if not project.isNodeFile(file) or not project.file(file) then
      onDone({ ok = false, checked = {}, errors = { { file = file, message = "Node file not found: " .. file } }, warnings = {} })
      return
    end
    files = { file }
  else
    files = project.nodeFiles()
  end
  runners.askCheck(files, function(answer)
    local checked = answer.checked or files
    local errors = answer.errors or {}
    local warnings = collectWarnings(checked)
    onDone({ ok = #errors == 0, checked = checked, errors = errors, warnings = warnings })
  end)
end

---Adds a node under a parent (or the root when parent is empty/nil).
---@param file string
---@param parent string?
---@param props table?
---@return table
local function addNode(file, parent, props)
  local t, err = openTree(file)
  if not t then
    return fail(err)
  end
  local parentPath = nil
  if parent and parent ~= "" then
    if not t.index[parent] then
      return fail("Node not found: " .. parent)
    end
    parentPath = parent
  end
  if props ~= nil then
    if type(props) ~= "table" then
      return fail("Node properties must be a table.")
    end
    for k, v in pairs(props) do
      if FIELDS[k] then
        local ok, fieldErr = validateField(k, v)
        if not ok then
          return fail(fieldErr)
        end
      elseif k == "components" then
        if type(v) ~= "table" then
          return fail("Field components expects a table.")
        end
      elseif k == "children" then
        if type(v) ~= "table" then
          return fail("Field children expects a list of nodes.")
        end
      else
        return fail("Unknown node field: " .. tostring(k))
      end
    end
  end
  local id = edits.addNode(file, parentPath, props)
  if not id then
    return fail("Could not add node.")
  end
  return { ok = true, id = id }
end

---Removes one node or a list of nodes from a node file.
---@param file string
---@param node string|string[]
---@return table
local function removeNode(file, node)
  local t, err = openTree(file)
  if not t then
    return fail(err)
  end
  local paths, pathErr = checkNodes(t, node)
  if not paths then
    return fail(pathErr)
  end
  local changed, message = edits.deleteNodes(file, paths)
  if message or not changed then
    return fail(message or "Nothing was removed.")
  end
  return { ok = true }
end

---Adds a component (and its node-level needs) to one node or a list of nodes.
---@param file string
---@param node string|string[]
---@param typeName string
---@return table
local function addComponent(file, node, typeName)
  local t, err = openTree(file)
  if not t then
    return fail(err)
  end
  local paths, pathErr = checkNodes(t, node)
  if not paths then
    return fail(pathErr)
  end
  if type(typeName) ~= "string" or typeName == "" then
    return fail("No component type was given.")
  end
  if not knownType(typeName) then
    return fail("Unknown component type: " .. typeName)
  end
  local _, added = edits.addComponent(file, paths, typeName)
  return { ok = true, added = added or {} }
end

---Removes a component from one node or a list of nodes.
---@param file string
---@param node string|string[]
---@param typeName string
---@return table
local function removeComponent(file, node, typeName)
  local t, err = openTree(file)
  if not t then
    return fail(err)
  end
  local paths, pathErr = checkNodes(t, node)
  if not paths then
    return fail(pathErr)
  end
  if type(typeName) ~= "string" or typeName == "" then
    return fail("No component type was given.")
  end
  local hasAny = false
  for _, path in ipairs(paths) do
    if t.index[path].components[typeName] then
      hasAny = true
      break
    end
  end
  if not hasAny then
    return fail("Component not found: " .. typeName)
  end
  local changed, message = edits.removeComponent(file, paths, typeName)
  if message or not changed then
    return fail(message or "Nothing was removed.")
  end
  return { ok = true }
end

---Sets a node field on one node or a list of nodes.
---@param file string
---@param node string|string[]
---@param field string
---@param value any
---@return table
local function setField(file, node, field, value)
  local t, err = openTree(file)
  if not t then
    return fail(err)
  end
  local paths, pathErr = checkNodes(t, node)
  if not paths then
    return fail(pathErr)
  end
  if type(field) ~= "string" or not FIELDS[field] then
    return fail("Unknown node field: " .. tostring(field))
  end
  local ok, fieldErr = validateField(field, value)
  if not ok then
    return fail(fieldErr)
  end
  edits.setField(file, paths, field, value)
  return { ok = true }
end

---Sets a component property on one node or a list of nodes (nil resets to default or base).
---@param file string
---@param node string|string[]
---@param typeName string
---@param property string
---@param value any
---@return table
local function setProperty(file, node, typeName, property, value)
  local t, err = openTree(file)
  if not t then
    return fail(err)
  end
  local paths, pathErr = checkNodes(t, node)
  if not paths then
    return fail(pathErr)
  end
  if type(typeName) ~= "string" or typeName == "" then
    return fail("No component type was given.")
  end
  local hasAny = false
  for _, path in ipairs(paths) do
    if t.index[path].components[typeName] then
      hasAny = true
      break
    end
  end
  if not hasAny then
    return fail("Component not found: " .. typeName)
  end
  if type(property) ~= "string" or property == "" then
    return fail("No property name was given.")
  end
  if property == "enabled" then
    if value ~= nil and type(value) ~= "boolean" then
      return fail("Property enabled expects a boolean.")
    end
  else
    local info = project.typeInfo(typeName)
    if not info then
      return fail("Component type info is not loaded yet: " .. typeName)
    end
    if info.error then
      return fail(tostring(info.error))
    end
    local decl
    for _, p in ipairs(info.properties or {}) do
      if p.name == property then
        decl = p
        break
      end
    end
    if not decl then
      return fail(("Unknown property %s on %s."):format(property, typeName))
    end
    if value ~= nil then
      local ok, propErr = validateProperty(decl, value, property)
      if not ok then
        return fail(propErr)
      end
    end
  end
  edits.setProperty(file, paths, typeName, property, value)
  return { ok = true }
end

local functions = {
  check = {
    sig = "void(string file, keep fn<void(value)> onDone)",
    doc = "Load node files in the preview and return errors and Inspector warnings\n@param file A node file path, or empty for every node file\n@param onDone Receives { ok, checked, errors, warnings }",
    fn = check,
  },
  addNode = {
    sig = "value(string file, string parent, value props)",
    doc = "Add a node under a parent node\n@param file Node file path\n@param parent Parent node id or path, or empty for the root\n@param props Optional node entry fields\n@return { ok, id } or { ok = false, error }",
    fn = addNode,
  },
  removeNode = {
    sig = "value(string file, value node)",
    doc = "Remove one node or a list of nodes\n@param file Node file path\n@param node Node id/path or list of them\n@return { ok } or { ok = false, error }",
    fn = removeNode,
  },
  addComponent = {
    sig = "value(string file, value node, string type)",
    doc = "Add a component and its node-level needs to nodes\n@param file Node file path\n@param node Node id/path or list of them\n@param type Component type name\n@return { ok, added } or { ok = false, error }",
    fn = addComponent,
  },
  removeComponent = {
    sig = "value(string file, value node, string type)",
    doc = "Remove a component from nodes\n@param file Node file path\n@param node Node id/path or list of them\n@param type Component type name\n@return { ok } or { ok = false, error }",
    fn = removeComponent,
  },
  setField = {
    sig = "value(string file, value node, string field, value value)",
    doc = "Set a node field on nodes\n@param file Node file path\n@param node Node id/path or list of them\n@param field Field name (name, posX, posY, rot, sclX, sclY, z, active, tags, componentOrder)\n@param value New field value, or nil for default\n@return { ok } or { ok = false, error }",
    fn = setField,
  },
  setProperty = {
    sig = "value(string file, value node, string type, string property, value value)",
    doc = "Set a component property on nodes\n@param file Node file path\n@param node Node id/path or list of them\n@param type Component type name\n@param property Property name\n@param value New value, or nil to reset\n@return { ok } or { ok = false, error }",
    fn = setProperty,
  },
}

return {
  functions = functions,
  check = check,
  addNode = addNode,
  removeNode = removeNode,
  addComponent = addComponent,
  removeComponent = removeComponent,
  setField = setField,
  setProperty = setProperty,
}
