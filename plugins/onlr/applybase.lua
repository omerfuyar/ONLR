-- Applying an instance's changes to its base node file (DESIGN 13.5): one value, one component, or all of them, as changes.lua lists them.
-- An apply changes both files as one record of the history, so a single Ctrl+Z puts both back.

local ecs = require("ecs")
local format = require("format")
local resolve = require("resolve")
local cache = require("projectfiles")
local edits = require("projectedits")
local assets = require("projectassets")

local applybase = {}

---What an instance changes of its base, as one row of the inspector or of the list of changes.
---@class onlr.editor.Change
---@field path string the path of its node in the instance's file
---@field label string what the question, the history and the console call it, such as "Position" or "coin Worth"
---@field fields string[]? the node's own fields, as resolve.FIELDS names them
---@field type string? the type of the component
---@field names string[]? the component's properties; nil for a component that the instance adds, whole

-- How many instances of a node file each other one holds, by the base, kept until a node file changes.
local heldBy ---@type table<string, table<string, integer>>?

local function forgetHeld()
  heldBy = nil
end

for _, name in ipairs({ "onlr.opened", "onlr.closed", "onlr.renamed", "onlr.packages" }) do
  ecs.event.subscribe(name, forgetHeld)
end
ecs.event.subscribe("onlr.changed", function(_, ev)
  if not ev or not ev.files then
    forgetHeld()
    return
  end
  for _, path in ipairs(ev.files) do
    if cache.isNodeFile(path) then
      forgetHeld()
      return
    end
  end
end)
ecs.event.subscribe("onlr.disk", function(_, ev)
  if not ev or ev.kind == "files" or (ev.path and cache.isNodeFile(ev.path)) then
    forgetHeld()
  end
end)

local function countHeld()
  local counts = {} ---@type table<string, table<string, integer>>
  local function entry(file, e)
    if type(e) ~= "table" then
      return
    end
    if type(e.instance) == "table" and type(e.instance.base) == "string" then
      local base = e.instance.base
      counts[base] = counts[base] or {}
      counts[base][file] = (counts[base][file] or 0) + 1
      for _, change in pairs(type(e.instance.changes) == "table" and e.instance.changes or {}) do
        for _, child in ipairs(type(change) == "table" and type(change.children) == "table" and change.children or {}) do
          entry(file, child)
        end
      end
      return
    end
    for _, child in ipairs(type(e.children) == "table" and e.children or {}) do
      entry(file, child)
    end
  end
  for _, path in ipairs(assets.nodeFiles()) do
    local file = cache.getFile(path)
    if file and file.data then
      entry(path, file.data)
    end
  end
  return counts
end

-- The other instances that a change of the base reaches: those in every node file, through variants and through the files that hold them
-- too, but for the one in the file srcFile whose changes are applied.
---@return integer instances
---@return string[] files
local function reached(srcFile, base)
  local held = heldBy or countHeld()
  heldBy = held
  local perFile = {} ---@type table<string, integer>
  local function addParents(file, count, visiting)
    for parent, times in pairs(held[file] or {}) do
      if not visiting[parent] then
        local total = count * times
        perFile[parent] = (perFile[parent] or 0) + total
        visiting[parent] = true
        addParents(parent, total, visiting)
        visiting[parent] = nil
      end
    end
  end
  for file, times in pairs(held[base] or {}) do
    -- the instance itself is one of its file's, which other files may hold
    local others = file == srcFile and times - 1 or times
    if others > 0 then
      perFile[file] = (perFile[file] or 0) + others
    end
    addParents(file, times, { [base] = true, [file] = true })
  end
  local total, files = 0, {}
  for path, count in pairs(perFile) do
    total = total + count
    files[#files + 1] = path
  end
  table.sort(files)
  return total, files
end

local function reachText(count, files)
  if count == 0 then
    return "no other instances"
  end
  return ("%d other instance%s in %d file%s"):format(count, count == 1 and "" or "s", #files, #files == 1 and "" or "s")
end

local function nameOf(node)
  return node.name and node.name ~= "" and node.name or "(no name)"
end

-- What an apply reads of an instance's node: the instance, and the same node in its base's tree. Nil for a node of the file's own, and for
-- one whose base does not load.
local function context(file, path)
  local tree = cache.tree(file)
  local node = tree.index[path]
  if not node or node.own or not node.holder or not node.key then
    return nil
  end
  local base = node.holder.instance.base
  local baseTree = cache.tree(base)
  local baseNode = baseTree.index[node.key]
  return baseNode and { file = file, tree = tree, node = node, holder = node.holder, base = base, baseTree = baseTree, baseNode = baseNode }
end

-- A value of the instance as its base's file writes it, which names the nodes by the base's ids; or nil, and the name of a node that the
-- base does not have.
local function forBase(ctx, decl, value)
  local inside = ctx.holder.id .. "/"
  local holder, missing = { format.copy(value) }, nil
  resolve.references(holder, 1, decl, function(container, key, path)
    local id = path == ctx.holder.id and ctx.baseTree.first.path or path:sub(1, #inside) == inside and path:sub(#inside + 1)
    local target = ctx.tree.index[path]
    if id and ctx.baseTree.index[id] then
      container[key] = id
    elseif target or decl and path ~= "" then
      -- a text of a property that the type does not declare names a node only when there is one
      missing = target and nameOf(target) or path
    end
  end)
  if missing then
    return nil, missing
  end
  return holder[1]
end

-- What the instance writes of a node's component, or of some of its properties, as the base's file writes it; and those that stay, by their
-- names, each with the name of the node that it names and the base does not have.
---@param names string[]?
---@return table<string, any> values
---@return table<string, string> outside
local function written(ctx, typeName, names)
  local change = edits.target(ctx.node, false)
  local raw = change and resolve.component(change, typeName) or {}
  local listed = {}
  for _, name in ipairs(names or {}) do
    listed[name] = true
  end
  local values, outside = {}, {}
  for name, value in pairs(raw) do
    if not names or listed[name] then
      values[name], outside[name] = forBase(ctx, edits.declOf(typeName, name), value)
    end
  end
  return values, outside
end

-- The types that a component needs on its node and that the base's node lacks, each after those that it needs itself (DESIGN 6.6): of a
-- choice of types, the one that the instance has.
local function lackedNeeds(ctx, typeName)
  local list, seen = {}, { [typeName] = true }
  local function visit(name)
    local info = cache.P and cache.P.types[name]
    for _, need in ipairs(info and info.needs or {}) do
      if (need.where or "node") == "node" and edits.needApplies(ctx.node, name, info, need) then
        local has, mine = false, nil
        local types = need.types or (type(need) == "table" and need or { need })
        for _, one in ipairs(types) do
          has = has or ctx.baseNode.components[one] ~= nil
          mine = mine or ctx.node.components[one] and one
        end
        mine = mine or types[1]
        if not has and not seen[mine] then
          seen[mine] = true
          visit(mine)
          list[#list + 1] = mine
        end
      end
    end
  end
  visit(typeName)
  return list
end

---The instance that a node of a node file comes from.
---@param file string
---@param path string
---@return { base: string, isRoot: boolean, reach: fun(): string }? info nil for a node of the file's own, and for one whose base does not load; reach says how many other instances follow the base
function applybase.info(file, path)
  local ctx = context(file, path)
  return ctx and {
    base = ctx.base,
    isRoot = path == ctx.holder.id,
    reach = function()
      return reachText(reached(file, ctx.base))
    end,
  } or nil
end

---What an apply of a change would do, which its button says before (DESIGN 13.5).
---@param file string
---@param change onlr.editor.Change
---@return string? refusal why the base cannot take it, if it cannot
---@return string[] needs the types that go along, as the component needs them and the base lacks them
---@return string[] stays a sentence for each value of an added component that stays on the instance
function applybase.about(file, change)
  local ctx = context(file, change.path)
  if not ctx then
    return "The base does not load.", {}, {}
  elseif ctx.base:find("^packages/") then
    return ("%s is a package's. Copy it into nodes/ to change it."):format(ctx.base), {}, {}
  elseif not change.type then
    return nil, {}, {}
  elseif change.names then
    local _, outside = written(ctx, change.type, change.names)
    local _, missing = next(outside)
    return missing and ("It names %s, which %s does not have."):format(missing, ctx.base) or nil, {}, {}
  end
  local needs, stays = lackedNeeds(ctx, change.type), {}
  for i = 0, #needs do
    local typeName = needs[i] or change.type
    local _, outside = written(ctx, typeName)
    for name, missing in pairs(outside) do
      stays[#stays + 1] = ("%s %s stays on the instance: it names %s, which %s does not have."):format(typeName, format.words(name), missing, ctx.base)
    end
  end
  table.sort(stays)
  return nil, needs, stays
end

-- Gives the base's node a component of the instance's, or some of its properties, inside an edit. The trees of both files are made again
-- after it, so the base's node has here what it has got so far.
local function giveComponent(ctx, typeName, names)
  local node, baseNode = ctx.node, ctx.baseNode
  if not baseNode.components[typeName] then
    resolve.component(edits.target(baseNode, true), typeName, true)
    baseNode.components[typeName] = { values = {}, changed = {} }
  end
  local held = baseNode.components[typeName].values
  for name, value in pairs((written(ctx, typeName, names))) do
    local decl = edits.declOf(typeName, name)
    local under = held[name]
    if under == nil then
      under = decl and decl.default
    end
    local whole = resolve.over(decl, under, value)
    if whole == nil then
      whole = "" -- the instance has none, so the base gets none, also where it is an instance itself
    end
    edits.setValue(baseNode, typeName, name, whole)
    edits.setValue(node, typeName, name, nil)
  end
  -- a component that the instance adds is there with no values too
  local change = edits.target(node, false)
  local left = change and resolve.component(change, typeName)
  if left and next(left) == nil then
    resolve.dropComponent(change, typeName)
  end
end

-- Gives the base's node the instance's order of the components that the base has, inside an edit. The instance keeps its own while one that
-- it adds stands among them.
local function giveOrder(ctx)
  local node, baseNode = ctx.node, ctx.baseNode
  local change = edits.target(node, false)
  if not change or not change.componentOrder then
    return
  end
  local function shown(of, order)
    local names = {}
    for name in pairs(of.components) do
      names[#names + 1] = name
    end
    return table.concat(resolve.ordered(order, names), ",")
  end
  local order = {}
  for _, name in ipairs(change.componentOrder) do
    if baseNode.components[name] then
      order[#order + 1] = name
    end
  end
  local under = not baseNode.own and baseNode.base.componentOrder or nil
  local entry = edits.target(baseNode, true)
  entry.componentOrder = shown(baseNode, order) ~= shown(baseNode, under) and order or nil
  if shown(node, entry.componentOrder or under) == shown(node, change.componentOrder) then
    change.componentOrder = nil
  end
end

-- Moves a change from the instance to its base, inside an edit.
local function give(ctx, change)
  local mine = edits.target(ctx.node, false) or {}
  for _, field in ipairs(change.fields or {}) do
    if field == "componentOrder" then
      giveOrder(ctx)
    elseif mine[field] ~= nil then
      edits.setNodeField(ctx.baseNode, field, mine[field])
      edits.setNodeField(ctx.node, field, nil)
    end
  end
  if change.type then
    for _, typeName in ipairs(not change.names and lackedNeeds(ctx, change.type) or {}) do
      giveComponent(ctx, typeName)
    end
    giveComponent(ctx, change.type, change.names)
  end
  edits.prune(ctx.baseNode)
  edits.prune(ctx.node)
end

---Applies changes of an instance to its base, as one change of the history, after asking when other instances follow the base, and says in
---the console what it did (DESIGN 13.5).
---@param file string
---@param path string the node that the question and the console name
---@param list onlr.editor.Change[] an order of components after the components
---@param what string what they are together, such as "Position" or "3 changes"
---@param note string? a line more, such as what the instance keeps
function applybase.apply(file, path, list, what, note)
  local ctx = context(file, path)
  if not ctx then
    return
  end
  local count, files = reached(file, ctx.base)
  local reach = reachText(count, files)
  local whose = ("%s of %s"):format(what, nameOf(ctx.node))
  if count > 0 then
    local named = table.concat(files, ", ", 1, math.min(#files, 4)) .. (#files > 4 and (" and %d more"):format(#files - 4) or "")
    local lines = { ("Apply %s to %s?"):format(whose, ctx.base), ("This affects %s: %s."):format(reach, named), note }
    if ecs.dialog.showMessage("Apply to base", table.concat(lines, "\n\n"), { "Apply", "Cancel" }) ~= 1 then
      return
    end
  end
  local changed = cache.edit(("Apply %s to base"):format(what), function(touch)
    touch(file)
    touch(ctx.base)
    for _, change in ipairs(list) do
      local its = context(file, change.path)
      if its then
        give(its, change)
      end
    end
  end)
  if changed then
    cache.say(("Applied %s to %s (%s).%s"):format(whose, ctx.base, reach, note and " " .. note or ""))
  end
end

return applybase
