-- The nodes of a node file as the game makes them (DESIGN 5 and 9): plain nodes, and instances with their changes laid over
-- their bases. The engine's build.lua does the same for the game; here no component is made, and each node remembers
-- where the editor writes a change of it.

local ecs = require("ecs")
local format = require("format")
-- The walk over instances and the rules of a value are the engine's own, from ONLR's engine beside the plugin (DESIGN 13.1).
local LIBRARY = ecs.plugin.folder .. "../../packages/onlr/library/"
local instances = assert(loadfile(LIBRARY .. "instances.lua"))()
local checks = assert(loadfile(LIBRARY .. "checks.lua"))()

local resolve = {}

---What the resolver asks of the project.
---@class onlr.editor.Source
---@field file fun(path: string): table?, string? a node file's table, or nil and why it does not load
---@field space table the names that components can hold: true for a type, a table for a folder or a package
---@field properties fun(type: string): table[]? a type's properties, as the preview answers them, when known

---A node of a node file, as the panels show it.
---@class onlr.editor.Node
---@field path string its path of ids, from the file that is shown: an id, or an instance's id, a slash and the rest
---@field id string its id in the file that writes it
---@field file string the node file that writes it
---@field own boolean a plain node of the shown file. Any other comes from an instance's base, and is changed by a change
---@field raw table? an own node's table in the file
---@field holder table? the table, in the shown file, of the instance that a node comes from, or of the instance itself
---@field key string? the key of the node's change in that instance
---@field instanceOf string? the base, when the node is the first node of an instance
---@field broken string? the base that does not load, that one or one that its base is an instance of, so the node shows none of its values, and
---none can change (DESIGN 13.6)
---@field name string?
---@field posX number
---@field posY number
---@field rot number
---@field sclX number
---@field sclY number
---@field z number
---@field active boolean
---@field tags string[] never nil: an empty list for none
---@field componentOrder string[]? the types that its components show and run in the order of, the rest after by their names (cache.ordered)
---@field base table<string, any> the fields without the shown file's change, which a change that is taken out goes back to
---@field changed table<string, boolean> the fields that the shown file's change sets
---@field components table<string, onlr.editor.Component> by type name
---@field children onlr.editor.Node[]
---@field parent onlr.editor.Node?
---@field errors string[]

---A component of such a node.
---@class onlr.editor.Component
---@field values table<string, any> its values, as the files write them, but that a node is named by its path from the shown file
---@field base table<string, any>? the values without the shown file's change. Nil when that change adds the component
---@field changed table<string, boolean> the values that the shown file's change sets

local FIELDS = { "name", "posX", "posY", "rot", "sclX", "sclY", "z", "active", "tags", "componentOrder" }

-- Whether a value is the wanted one, or one of a list of them.
local function isOneOf(value, wanted)
  if type(wanted) ~= "table" then
    return value == wanted
  end
  for _, each in ipairs(wanted) do
    if value == each then
      return true
    end
  end
  return false
end

---Whether properties' values satisfy the conditions of an option when, or of a need's (DESIGN 6.2, 6.6): for each property, a value, a
---list of values, or a table with not, set, min and max.
---@param conditions table<string, any>?
---@param get fun(name: string): any a property's value
---@param any any a value that satisfies every condition, as the inspector's of chosen nodes whose values differ; none when left out
---@return boolean
function resolve.matchesWhen(conditions, get, any)
  for name, wanted in pairs(conditions or {}) do
    local value = get(name)
    if any ~= nil and value == any then
      -- it may be the wanted one
    elseif type(wanted) ~= "table" or wanted[1] ~= nil then
      if not isOneOf(value, wanted) then
        return false
      end
    elseif wanted["not"] ~= nil and isOneOf(value, wanted["not"])
      or wanted.set ~= nil and (value ~= nil and value ~= "") ~= wanted.set
      or wanted.min ~= nil and (type(value) ~= "number" or value < wanted.min)
      or wanted.max ~= nil and (type(value) ~= "number" or value > wanted.max) then
      return false
    end
  end
  return true
end

---A component's values, with its type's defaults for those that it lacks.
---@param values table<string, any>?
---@param info table? what the preview answered of its type
---@return table<string, any>
function resolve.withDefaults(values, info)
  local whole = {}
  for _, decl in ipairs(info and info.properties or {}) do
    whole[decl.name] = decl.default
  end
  for name, value in pairs(values or {}) do
    whole[name] = value
  end
  return whole
end

---The key of a component's value: the names that lead to it, and the numbers of a list's items, such as emission.lifetime or points#2. A lock
---has it after its type's name (DESIGN 13.4), and a change of the running game after its node's (12.6).
---@param path (string|integer)[] at least the property's name
---@return string
function resolve.keyOf(path)
  local key = path[1] --[[@as string]]
  for i = 2, #path do
    key = key .. (type(path[i]) == "number" and "#" or ".") .. path[i]
  end
  return key
end

---The path that a value's key says.
---@param key string
---@return (string|integer)[]
function resolve.pathOf(key)
  local path = {}
  for mark, step in ("." .. key):gmatch("([.#])([^.#]+)") do
    path[#path + 1] = mark == "#" and tonumber(step) or step
  end
  return path
end

---The shader whose values a group holds: the one that a property beside them names (DESIGN 6.7).
---@param decl table the group's declaration
---@param get fun(name: string): any a field's value
---@return string? path
function resolve.shaderBeside(decl, get)
  for _, field in ipairs(decl.fields or {}) do
    local path = field.kind == "shader" and get(field.name)
    if type(path) == "string" then
      return path
    end
  end
end

---Sets a value in what a change gives a component, which holds each property whole: as the component has it, with the new value where its
---path leads, such as to a group's field (project.setNodes).
---@param values table<string, any> the change's
---@param had table<string, any> the component's
---@param path (string|integer)[]
---@param new any
function resolve.put(values, had, path, new)
  local holder = values
  for i = 1, #path - 1 do
    holder[path[i]] = holder[path[i]] or i == 1 and format.copy(had[path[1]]) or {}
    holder = holder[path[i]]
  end
  holder[path[#path]] = new
end

---Splits a node file's components, tables in tables by the dots of their names, into tables by type name.
---A name that the project does not know is taken for a type, so its values are kept.
---@param components table
---@param space table
---@param prefix string?
---@param out table<string, table>?
---@return table<string, table>
function resolve.flatten(components, space, prefix, out)
  out = out or {}
  prefix = prefix or ""
  for key, value in pairs(components) do
    if type(value) == "table" and type(key) == "string" then
      local entry = space[key]
      if type(entry) == "table" then
        resolve.flatten(value, entry, prefix .. key .. ".", out)
      else
        out[prefix .. key] = value
      end
    end
  end
  return out
end

---The table of a component's values in a node's entry or in a change, by its type's name.
---@param entry table the node's entry, or the change
---@param typeName string such as "onlr.sprite"
---@param create boolean? makes the tables that are missing
---@return table values nil when a table is missing and none is made
function resolve.component(entry, typeName, create)
  local t = entry.components
  if not t then
    if not create then
      ---@diagnostic disable-next-line: return-type-mismatch
      return nil
    end
    t = {}
    entry.components = t
  end
  for part in typeName:gmatch("[^.]+") do
    if type(t[part]) ~= "table" then
      if not create then
        ---@diagnostic disable-next-line: return-type-mismatch
        return nil
      end
      t[part] = {}
    end
    t = t[part]
  end
  return t
end

---Takes a component's table out of a node's entry or a change, with the tables that it leaves empty.
---@param entry table
---@param typeName string
function resolve.dropComponent(entry, typeName)
  local chain = { entry }
  local t = entry.components
  local names = { "components" }
  for part in typeName:gmatch("[^.]+") do
    if type(t) ~= "table" then
      return
    end
    chain[#chain + 1] = t
    names[#names + 1] = part
    t = t[part]
  end
  for i = #chain, 1, -1 do
    chain[i][names[i]] = nil
    if next(chain[i]) ~= nil or i == 1 then
      break
    end
  end
end

local function kinds(source, typeName)
  local properties = source.properties(typeName)
  local byName = {}
  for _, p in ipairs(properties or {}) do
    byName[p.name] = p
  end
  return byName
end

---Calls fn for each value of a property that names a node: the value itself, or the items of a list and the fields of a group.
---Without a declaration, a text is taken for one.
---@param container table what holds the value, under key
---@param key any
---@param decl table? the property's declaration
---@param fn fun(container: table, key: any, value: string, decl: table?)
function resolve.references(container, key, decl, fn)
  local value = container[key]
  if decl == nil or decl.kind == "node" or decl.kind == "component" then
    if type(value) == "string" then
      fn(container, key, value, decl)
    end
  elseif decl.kind == "list" and type(value) == "table" then
    for i = #value, 1, -1 do
      resolve.references(value, i, decl.item, fn)
    end
  elseif decl.kind == "group" and type(value) == "table" then
    for _, field in ipairs(decl.fields or {}) do
      resolve.references(value, field.name, field, fn)
    end
  end
end

-- Whether a property's values can name a node, in a list or a group too.
local function namesNodes(decl)
  local kind = decl and decl.kind
  if kind == "list" then
    return namesNodes(decl.item)
  elseif kind == "group" then
    for _, field in ipairs(decl.fields or {}) do
      if namesNodes(field) then
        return true
      end
    end
  end
  return kind == "node" or kind == "component"
end

-- A value that a base writes, with each node that it names by its path from the shown file, as the shown file names it: an id is read in
-- the file that writes it, and the base's first node is named by the instance's id alone (DESIGN 9).
local function fromHere(value, decl, scope, source)
  if scope.top or not namesNodes(decl) then
    return value
  end
  local data = source.file(scope.file)
  local holder = { format.copy(value) }
  resolve.references(holder, 1, decl, function(container, key, id)
    if id ~= "" then
      container[key] = id == (data and data.id) and scope.prefix:sub(1, -2) or scope.prefix .. id
    end
  end)
  return holder[1]
end

---Whether a value of a property names no file, node or component: there is none, or it is an empty text, which an instance's change writes to
---take away what the base names (DESIGN 9). Never so without a declaration, as the value may be a text.
---@param decl table? the property's declaration
---@param value any
---@return boolean
function resolve.isNone(decl, value)
  return decl ~= nil and checks.isNone(decl.kind, value)
end

---Lays a value over another: whole, apart from a group, which is laid field by field (DESIGN 9).
---@param decl table? the property's declaration
---@param under any
---@param value any
---@return any value nil for one that names none
function resolve.over(decl, under, value)
  if resolve.isNone(decl, value) then
    return nil
  elseif decl and decl.kind == "group" and type(under) == "table" and type(value) == "table" then
    local merged = format.copy(under)
    for _, field in ipairs(decl.fields or {}) do
      if value[field.name] ~= nil then
        merged[field.name] = resolve.over(field, under[field.name], value[field.name])
      end
    end
    return merged
  end
  return value
end

---What a node file writes of a value: what differs from its type's default, or for an instance's change what resolve.over lays over the base's
---value to give it. So of a group only the fields that differ, and a change of the others' defaults, or of the base's, still reaches the
---node; and an empty text for none where the base names one (DESIGN 4.2, 9). Nil when it is the default, or the base's.
---@param decl table?
---@param under any the base's value, or the type's default
---@param value any whole: a field that a group lacks has its default
---@return any
function resolve.beyond(decl, under, value)
  if resolve.isNone(decl, value) then
    return not resolve.isNone(decl, under) and "" or nil
  elseif format.same(value, under) then
    return nil
  elseif not decl and under == nil and type(value) == "table" and next(value) == nil then
    -- an empty table that no property declares says nothing, as the places of states that stand where ONLR puts them (DESIGN 13.13)
    return nil
  elseif decl and decl.kind == "group" and type(under) == "table" and type(value) == "table" then
    local differing = {}
    for _, field in ipairs(decl.fields or {}) do
      local was, is = under[field.name], value[field.name]
      if was == nil then
        was = field.default
      end
      if is == nil then
        is = field.default
      end
      differing[field.name] = resolve.beyond(field, was, is)
    end
    return next(differing) and differing or nil
  end
  return format.copy(value)
end

-- The editor's maker of nodes for the walk over a file's instances, which the engine's build shares (instances.lua): the nodes
-- that the panels show, each with where the editor writes a change of it.
local function maker(ctx)
  return {
    file = function(path)
      -- a file that does not load is one of the tree's files too, so the tree is made again when it changes
      ctx.files[path] = true
      local data, err = ctx.source.file(path)
      if not data then
        error(err or (path .. ": no such file"), 0)
      end
      return data
    end,
    node = function(entry, scope)
      ---@type onlr.editor.Node
      local node = {
        path = scope.prefix .. entry.id, id = entry.id, file = scope.file, own = scope.top,
        posX = 0, posY = 0, rot = 0, sclX = 1, sclY = 1, z = 0, active = true, tags = {},
        -- the base starts with format.DEFAULTS, and the file's layers that are no change are laid over it
        base = { posX = 0, posY = 0, rot = 0, sclX = 1, sclY = 1, z = 0, active = true, tags = {} },
        changed = {}, components = {}, children = {}, errors = {},
      }
      if node.own then
        node.raw = entry
      end
      ctx.index[node.path] = node
      ctx.order[#ctx.order + 1] = node
      return node
    end,
    -- A change that the shown file writes is the node's change; the others are its base.
    lay = function(node, e, scope, change)
      change = change and scope.top
      for _, field in ipairs(FIELDS) do
        if e[field] ~= nil then
          node[field] = e[field]
          if change then
            node.changed[field] = true
          else
            node.base[field] = e[field]
          end
        end
      end
      if type(e.components) == "table" then
        for typeName, values in pairs(resolve.flatten(e.components, ctx.source.space)) do
          local c = node.components[typeName]
          if not c then
            c = { values = {}, changed = {}, base = not change and {} or nil }
            node.components[typeName] = c
          end
          local decls = kinds(ctx.source, typeName)
          for name, written in pairs(values) do
            local value = fromHere(written, decls[name], scope, ctx.source)
            c.values[name] = resolve.over(decls[name], c.values[name], value)
            if change then
              c.changed[name] = true
            elseif c.base then
              c.base[name] = resolve.over(decls[name], c.base[name], value)
            end
          end
        end
      end
    end,
    attach = function(child, parent)
      child.parent = parent
      parent.children[#parent.children + 1] = child
    end,
    first = function(node, path)
      ctx.index[node.path] = nil
      node.path = path
      ctx.index[path] = node
    end,
    instance = function(node, entry, scope, unused)
      node.instanceOf = entry.instance.base
      if scope.top then
        ctx.instances[entry.id] = entry
        for _, key in ipairs(unused) do
          node.errors[#node.errors + 1] = ("the instance changes %s, which names no node"):format(tostring(key))
        end
        ctx.unused[entry.id] = unused
      end
    end,
    -- A base that does not load, such as a deleted node file, makes this instance a node with an error, and the rest of the file
    -- still loads, so the user can delete the instance or give it its file back.
    failed = function(entry, scope, message)
      if scope.top then
        ctx.instances[entry.id] = entry
      end
      ---@type onlr.editor.Node
      local broken = {
        path = scope.prefix .. entry.id, id = entry.id, file = scope.file, own = false, instanceOf = entry.instance.base,
        broken = entry.instance.base,
        posX = 0, posY = 0, rot = 0, sclX = 1, sclY = 1, z = 0, active = true, tags = {},
        base = {}, changed = {}, components = {}, children = {}, errors = { message },
      }
      ctx.index[broken.path] = broken
      ctx.order[#ctx.order + 1] = broken
      return broken
    end,
  }
end

---The nodes of a node file.
---@class onlr.editor.Tree
---@field file string the node file
---@field first onlr.editor.Node? its first node. Nil when the file does not load
---@field error string? why it does not load
---@field index table<string, onlr.editor.Node> every node, by its path
---@field order onlr.editor.Node[] every node, in the order of the tree
---@field instances table<string, table> the file's own instances, by id: their tables in the file
---@field unused table<string, string[]> for each of them, the keys of its changes that name no node
---@field files table<string, boolean> the node files that it is made of

---Makes the nodes of a node file.
---@param path string the node file
---@param source onlr.editor.Source
---@return onlr.editor.Tree
function resolve.tree(path, source)
  local ctx = { source = source, index = {}, order = {}, instances = {}, unused = {}, files = {} }
  local ok, first = pcall(instances.walk, path, maker(ctx))
  ---@type onlr.editor.Tree
  local tree = { file = path, index = ctx.index, order = ctx.order, instances = ctx.instances, unused = ctx.unused, files = ctx.files }
  if not ok then
    tree.error = tostring(first)
    tree.index, tree.order = {}, {}
    return tree
  end
  tree.first = first
  -- A node that comes from an instance is changed in the shown file's instance that holds it.
  for _, node in ipairs(ctx.order) do
    if not node.own then
      local holderId, rest = node.path:match("^([^/]+)/(.*)$")
      holderId = holderId or node.path
      node.holder = ctx.instances[holderId]
      if rest then
        node.key = rest
      else
        local base = node.holder and source.file(node.holder.instance.base)
        node.key = base and base.id
      end
    end
  end
  return tree
end

---Calls a function for every value that a file writes itself: those of its own nodes' components, and of its instances' changes.
---@param tree onlr.editor.Tree
---@param source onlr.editor.Source
---@param visit fun(values: table, name: string, decl: table?, typeName: string, entry: table) the table that holds the value, its property's name and declaration, and the entry that writes it
function resolve.values(tree, source, visit)
  local function entry(e)
    if type(e.components) == "table" then
      for typeName, values in pairs(resolve.flatten(e.components, source.space)) do
        local decls = kinds(source, typeName)
        for name in pairs(values) do
          visit(values, name, decls[name], typeName, e)
        end
      end
    end
    for _, child in ipairs(type(e.children) == "table" and e.children or {}) do
      if type(child.instance) == "table" then
        for _, change in pairs(child.instance.changes or {}) do
          entry(change)
        end
      else
        entry(child)
      end
    end
  end
  local data = source.file(tree.file)
  if not data then
    return
  end
  if type(data.instance) == "table" then
    for _, change in pairs(data.instance.changes or {}) do
      entry(change)
    end
  else
    entry(data)
  end
end

resolve.FIELDS = FIELDS

return resolve
