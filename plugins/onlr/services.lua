-- The editor's actions on the project (DESIGN 13.1), which the panels and what is outside the editor share (outside.lua), so a click and a
-- call run one code path, and each edit is one change that Ctrl+Z undoes. Each gives its result, or nil and why it did nothing.

local ecs = require("ecs")
local project = require("project")
local source = require("projectfiles").source
local edits = require("projectedits")
local resolve = require("resolve")
local runners = require("runners")
local layers = require("projectlayers")

local FIELDS, NEW_FIELDS = {}, { "components", "children", "instance" } -- a node's fields by their names, and those of a new one in their order
for i, field in ipairs(resolve.FIELDS) do
  FIELDS[field] = true
  table.insert(NEW_FIELDS, i, field)
end

-- What a node file may hold, by the engine's own rules (DESIGN 6.2).
local checks = assert(loadfile(ecs.plugin.folder .. "../../packages/onlr/library/checks.lua"))()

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

-- The paths of nodes that a service gets, or nil and why it does not take them.
---@param values boolean? whether the service changes their values, which an instance whose base does not load does not show (DESIGN 13.6)
local function checkNodes(t, node, values)
  local paths, err = normalizePaths(node)
  if not paths then
    return nil, err
  end
  for _, path in ipairs(paths) do
    local found = t.index[path]
    if not found then
      return nil, "Node not found: " .. path
    elseif values and found.broken then
      return nil, ("Node %s cannot be changed: %s, its base, does not load."):format(path, found.broken)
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

---How a sentence ends that says a name is none of these: with the one that it may mean, or else with all of them.
---@param name any
---@param names string[]
---@param what string what they are, such as "The options are"
---@return string
local function ending(name, names, what)
  local meant = checks.hint(name, names)
  if meant ~= "" or #names == 0 then
    return meant ~= "" and meant or "."
  end
  return (". %s %s%s."):format(what, #names > 1 and table.concat(names, ", ", 1, #names - 1) .. " and " or "", names[#names])
end

-- A declaration of a list by its name, or nil and what an error says of the name, with the names that it may mean.
local function findDecl(list, name, owner)
  local names = {}
  for i, decl in ipairs(list or {}) do
    if decl.name == name then
      return decl
    end
    names[i] = decl.name
  end
  return nil, ("%s has no property %s"):format(owner, tostring(name)) .. ending(name, names, "It has")
end

-- What is wrong with a layer that a property's value names, at any depth of it; nil when the manifest declares each (DESIGN 3.2).
local function layerProblem(decl, value, path)
  local name = layers.unknown(decl, value)
  return name and ("Property %s: manifest.lua declares no layer named %s"):format(path, name) .. ending(name, layers.list(), "It declares") or nil
end

-- What is wrong with a value of a property, at every depth of it; nil when nothing is. A number stays between its least and most value,
-- as the inspector keeps it (DESIGN 6.2).
local function valueProblem(decl, value, path)
  local wrong, at = checks.value(decl, value)
  if wrong then
    return ("Property %s%s: %s."):format(path, at or "", wrong)
  end
  local kind, options = decl.kind, decl.options or {}
  if kind == "number" or kind == "integer" then
    if options.min and value < options.min or options.max and value > options.max then
      return ("Property %s: %s is not between %s and %s."):format(path, value, options.min or "any number", options.max or "any number")
    end
  elseif kind == "string" then
    return layerProblem(decl, value, path)
  elseif kind == "list" then
    for i, item in ipairs(value) do
      local problem = valueProblem(decl.item, item, ("%s[%d]"):format(path, i))
      if problem then
        return problem
      end
    end
  elseif kind == "group" then
    for name, item in pairs(value) do
      local field, unknown = findDecl(decl.fields, name, "Property " .. path)
      local problem = field and valueProblem(field, item, path .. "." .. name) or unknown
      if problem then
        return problem
      end
    end
  elseif kind == "values" then
    for name, item in pairs(value) do
      local problem = checks.shaderValue(item)
      if problem then
        return ("Property %s.%s: %s."):format(path, tostring(name), problem)
      end
    end
  end
end

---What is wrong with a node's field, or nil when nothing is.
---@param name any
---@param value any nil for its default
---@return string? problem
local function fieldProblem(name, value)
  if type(name) ~= "string" or not FIELDS[name] then
    return "Unknown node field: " .. tostring(name) .. ending(name, resolve.FIELDS, "The fields are")
  end
  local wrong = value ~= nil and checks.field(name, value)
  return wrong and ("The %s."):format(wrong) or nil
end

-- What is wrong with a value for a property of a component type; nil when nothing is, or with nil, which takes the property's value away.
local function propertyProblem(typeName, name, value)
  if name == "enabled" then
    return value ~= nil and type(value) ~= "boolean" and ("Property enabled: it takes true or false, not %s."):format(checks.told(value)) or nil
  end
  local info = project.typeInfo(typeName)
  if not info then
    return ("The component %s is not read yet. Try again."):format(typeName)
  elseif info.error then
    return tostring(info.error)
  end
  local decl, unknown = findDecl(info.properties, name, "The component " .. typeName)
  if not decl then
    return unknown
  end
  return value ~= nil and valueProblem(decl, value, name) or nil
end

-- What is wrong with a new node's components, tables in tables by the dots of their names, as a node file holds them; nil when nothing is.
local function componentsProblem(components, space, prefix)
  for key, values in pairs(components) do
    local typeName, entry = prefix .. tostring(key), space[key]
    if entry == nil then
      return "Unknown component type: " .. typeName .. checks.hint(typeName, project.typeNames())
    elseif type(values) ~= "table" then
      return ("%s: it takes a table, not %s."):format(typeName, checks.told(values))
    elseif type(entry) == "table" then
      local problem = componentsProblem(values, entry, typeName .. ".")
      if problem then
        return problem
      end
    else
      for name, value in pairs(values) do
        local problem = propertyProblem(typeName, name, value)
        if problem then
          return ("%s: %s"):format(typeName, problem)
        end
      end
    end
  end
end

-- What is wrong with the fields of a new node, its components and its children; nil when nothing is. As instance it may name a node file, of
-- which it is made; its other fields are then what differs there.
---@param entry table
---@param file string the node file that it goes into
local function nodeProblem(entry, file)
  local base = entry.instance
  if base ~= nil then
    if type(base) ~= "string" or not project.isNodeFile(base) or not project.file(base) then
      return ("Node file not found: %s"):format(tostring(base))
    end
    local made = project.tree(base)
    if made.error then
      return tostring(made.error)
    elseif base == file or made.files[file] then
      return "A node file cannot hold itself."
    end
  end
  for name, value in pairs(entry) do
    if name == "id" then
      return "A new node gets its id from the editor."
    elseif not FIELDS[name] and name ~= "components" and name ~= "children" and name ~= "instance" then
      return "Unknown node field: " .. tostring(name) .. ending(name, NEW_FIELDS, "The fields are")
    end
    local wrong = checks.field(name, value)
    if wrong then
      return ("The %s."):format(wrong)
    end
  end
  local problem = componentsProblem(entry.components or {}, source.space, "")
  if problem then
    return problem
  end
  for i, child in ipairs(entry.children or {}) do
    problem = type(child) == "table" and nodeProblem(child, file) or type(child) ~= "table" and "it takes a table of a node's fields"
    if problem then
      return ("children[%d]: %s"):format(i, problem)
    end
  end
end

-- A new node's own copy, with each component as a node file nests it: "onlr.sprite" is sprite in onlr. What is wrong stays, for nodeProblem.
local function nested(node)
  local out = {}
  for name, value in pairs(node) do
    out[name] = value
  end
  if type(node.components) == "table" then
    out.components = {}
    for typeName, values in pairs(node.components) do
      local at, last = out.components, nil
      for part in tostring(typeName):gmatch("[^.]+") do
        if last then
          at[last] = type(at[last]) == "table" and at[last] or {}
          at = at[last]
        end
        last = part
      end
      if type(at[last]) == "table" and type(values) == "table" then
        for name, value in pairs(values) do
          at[last][name] = value
        end
      else
        at[last or typeName] = values
      end
    end
  end
  if type(node.children) == "table" then
    out.children = {}
    for i, child in ipairs(node.children) do
      out.children[i] = type(child) == "table" and nested(child) or child
    end
  end
  return out
end

-- A new node as a node file writes it: an instance holds what differs as a change of its base's first node (DESIGN 9).
local function entryOf(node)
  local entry = {}
  for name, value in pairs(node) do
    entry[name] = value
  end
  if node.children then
    entry.children = {}
    for i, child in ipairs(node.children) do
      entry.children[i] = entryOf(child)
    end
  end
  if node.instance then
    entry.instance = nil
    local first = project.file(node.instance).data.id
    return { instance = { base = node.instance, changes = next(entry) and { [first] = entry } or nil } }
  end
  return entry
end

-- Adds to the preview's errors what the editor alone knows of node files, and gives the warnings (DESIGN 6.6): needs that nothing above a
-- node or in its tree meets, components that conflict, and layers that the manifest does not declare, which stop the game once it plays
-- (DESIGN 3.2). What a node itself lacks is among the preview's errors already.
local function collectIssues(files, errors)
  local warnings = {}
  local manifest = project.file("manifest.lua")
  local startNode = manifest and type(manifest.data) == "table" and manifest.data.startNode or nil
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
          for _, decl in ipairs(info and info.properties or {}) do
            local value = node.components[typeName].values[decl.name]
            local problem = layerProblem(decl, value == nil and decl.default or value, decl.name)
            if problem then
              errors[#errors + 1] = { file = file, node = node.path, component = typeName, kind = "layer", message = problem }
            end
          end
          for _, entry in ipairs(project.componentNeeds(file, { node }, typeName)) do
            if #entry.lacking > 0 and entry.where ~= "node" then
              local target = entry.where == "tree" and file == startNode and errors or warnings
              target[#target + 1] = {
                file = file,
                node = node.path,
                component = typeName,
                kind = "need",
                where = entry.where,
                message = entry.message,
              }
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
        end
      end
    end
  end
  return warnings
end

---Checks every node file of the project, or one node file, in the preview and collects Inspector warnings.
---@param file string? node file path, or empty/nil to check every node file
---@param onDone fun(result: table?, why: string?) gets { ok, checked, errors, warnings }, or nil and why nothing was checked
local function check(file, onDone)
  if project.folder() == "" then
    return onDone(nil, "No project is open.")
  end
  local files
  if file and file ~= "" then
    if not project.isNodeFile(file) or not project.file(file) then
      return onDone(nil, "Node file not found: " .. file)
    end
    files = { file }
  else
    files = project.nodeFiles()
  end
  runners.askCheck(files, function(answer)
    local checked = answer.checked or files
    local errors = {}
    for _, err in ipairs(answer.errors or {}) do
      errors[#errors + 1] = err
    end
    local warnings = collectIssues(checked, errors)
    onDone({ ok = #errors == 0, checked = checked, errors = errors, warnings = warnings })
  end)
end

---Adds a node, with its components and children when props gives them, under a parent (or the root when parent is empty/nil).
---@param file string
---@param parent string?
---@param props table?
---@param index integer? its place among the parent's own nodes; nil for the end
---@return string? id
---@return string? message
local function addNode(file, parent, props, index)
  local t, err = openTree(file)
  if not t then
    return nil, err
  end
  local parentPath = nil
  if parent and parent ~= "" then
    if not t.index[parent] then
      return nil, "Node not found: " .. parent
    end
    parentPath = parent
  end
  if props ~= nil then
    if type(props) ~= "table" then
      return nil, "Node properties must be a table."
    end
    props = nested(props)
    local problem = nodeProblem(props, file)
    if problem then
      return nil, problem
    end
    props = entryOf(props)
  end
  local id, message = edits.addNode(file, parentPath, props, index)
  if not id then
    return nil, message or "Could not add node."
  end
  return id
end

---Removes one node or a list of nodes from a node file.
---@param file string
---@param node string|string[]
---@return true? done
---@return string? message
local function removeNode(file, node)
  local t, err = openTree(file)
  if not t then
    return nil, err
  end
  local paths, pathErr = checkNodes(t, node)
  if not paths then
    return nil, pathErr
  end
  local changed, message = edits.deleteNodes(file, paths)
  if message or not changed then
    return nil, message or "Nothing was removed."
  end
  return true
end

---Adds a component (and its node-level needs) to one node or a list of nodes.
---@param file string
---@param node string|string[]
---@param typeName string
---@return string[]? added the types that came with it, as it needs them
---@return string? message
local function addComponent(file, node, typeName)
  local t, err = openTree(file)
  if not t then
    return nil, err
  end
  local paths, pathErr = checkNodes(t, node, true)
  if not paths then
    return nil, pathErr
  end
  if type(typeName) ~= "string" or typeName == "" then
    return nil, "No component type was given."
  end
  if not knownType(typeName) then
    return nil, "Unknown component type: " .. typeName .. checks.hint(typeName, project.typeNames())
  end
  local _, added = edits.addComponent(file, paths, typeName)
  return added or {}
end

---Removes a component from one node or a list of nodes.
---@param file string
---@param node string|string[]
---@param typeName string
---@return true? done
---@return string? message
local function removeComponent(file, node, typeName)
  local t, err = openTree(file)
  if not t then
    return nil, err
  end
  local paths, pathErr = checkNodes(t, node, true)
  if not paths then
    return nil, pathErr
  end
  if type(typeName) ~= "string" or typeName == "" then
    return nil, "No component type was given."
  end
  local hasAny = false
  for _, path in ipairs(paths) do
    if t.index[path].components[typeName] then
      hasAny = true
      break
    end
  end
  if not hasAny then
    return nil, "Component not found: " .. typeName
  end
  local changed, message = edits.removeComponent(file, paths, typeName)
  if message or not changed then
    return nil, message or "Nothing was removed."
  end
  return true
end

---Sets a node field on one node or a list of nodes.
---@param file string
---@param node string|string[]
---@param field string
---@param value any
---@return true? done
---@return string? message
local function setField(file, node, field, value)
  local t, err = openTree(file)
  if not t then
    return nil, err
  end
  local paths, pathErr = checkNodes(t, node, true)
  if not paths then
    return nil, pathErr
  end
  local wrong = fieldProblem(field, value)
  if wrong then
    return nil, wrong
  end
  edits.setField(file, paths, field, value)
  return true
end

---Sets a component property on one node or a list of nodes (nil resets to default or base).
---@param file string
---@param node string|string[]
---@param typeName string
---@param property string
---@param value any
---@return true? done
---@return string? message
local function setProperty(file, node, typeName, property, value)
  local t, err = openTree(file)
  if not t then
    return nil, err
  end
  local paths, pathErr = checkNodes(t, node, true)
  if not paths then
    return nil, pathErr
  end
  if type(typeName) ~= "string" or typeName == "" then
    return nil, "No component type was given."
  end
  local hasAny = false
  for _, path in ipairs(paths) do
    if t.index[path].components[typeName] then
      hasAny = true
      break
    end
  end
  if not hasAny then
    return nil, "Component not found: " .. typeName
  end
  if type(property) ~= "string" or property == "" then
    return nil, "No property name was given."
  end
  local problem = propertyProblem(typeName, property, value)
  if problem then
    return nil, problem
  end
  edits.setProperty(file, paths, typeName, property, value)
  return true
end

---@class onlr.editor.Services
return {
  openTree = openTree,
  checks = checks,
  ending = ending,
  fieldProblem = fieldProblem,
  propertyProblem = propertyProblem,
  check = check,
  addNode = addNode,
  removeNode = removeNode,
  addComponent = addComponent,
  removeComponent = removeComponent,
  setField = setField,
  setProperty = setProperty,
}
