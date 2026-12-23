-- The editor's project services (DESIGN 13.1): plain-value actions that panels and outside callers share, so a click and a call run
-- one code path and each edit is one change that Ctrl+Z undoes.

local project = require("project")
local edits = require("projectedits")
local runners = require("runners")

local FIELDS = {
  name = true,
  posX = true,
  posY = true,
  rot = true,
  sclX = true,
  sclY = true,
  z = true,
  active = true,
  tags = true,
  componentOrder = true,
}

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
  if props ~= nil and type(props) ~= "table" then
    return fail("Node properties must be a table.")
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
