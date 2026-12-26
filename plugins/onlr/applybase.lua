-- Applying an instance's changes back to its base node file (DESIGN 13.5): one value, one component, one node, or the whole instance.
-- Each apply changes both files as one history record so a single Ctrl+Z puts both back. Node fields are read generically from
-- resolve.FIELDS so new fields work without changes here.

local ecs = require("ecs")
local console = require("console")
local format = require("format")
local resolve = require("resolve")
local cache = require("projectfiles")
local edits = require("projectedits")
local assets = require("projectassets")

local applybase = {}

-- Fields on the instance's root node that Apply to base (whole instance) skips so moving, turning off, rotating, or renaming one
-- instance does not affect every other instance. Each can still be applied on its own from its row's button (DESIGN 13.5).
local ROOT_SKIP = { active = true, name = true, posX = true, posY = true, z = true, rot = true }

local function isPackageFile(path)
  return type(path) == "string" and path:match("^packages/") ~= nil
end

local function packageRefusal(baseFile)
  return ("Cannot apply to %s: it is inside packages/. Copy it into nodes/ first."):format(baseFile)
end

local impactCache = nil ---@type { project: table, heldBy: table<string, table<string, integer>> }?

local function clearImpactCache()
  impactCache = nil
end

ecs.event.subscribe("onlr.opened", clearImpactCache)
ecs.event.subscribe("onlr.closed", clearImpactCache)
ecs.event.subscribe("onlr.renamed", clearImpactCache)
ecs.event.subscribe("onlr.packages", clearImpactCache)
ecs.event.subscribe("onlr.changed", function(_, ev)
  if not ev or not ev.files then
    clearImpactCache()
    return
  end
  for _, path in ipairs(ev.files) do
    if cache.isNodeFile(path) then
      clearImpactCache()
      return
    end
  end
end)
ecs.event.subscribe("onlr.disk", function(_, ev)
  if not ev or ev.kind == "files" or (ev.path and cache.isNodeFile(ev.path)) then
    clearImpactCache()
  end
end)

local function declOf(typeName, name)
  for _, decl in ipairs(cache.source.properties(typeName) or {}) do
    if decl.name == name then
      return decl
    end
  end
end

-- Removes an empty change table and the instance's changes table when nothing remains in it.
local function pruneNode(node)
  local holder = node.holder
  if node.own or not holder or not holder.instance.changes then
    return
  end
  local change = holder.instance.changes[node.key]
  if change and next(change) == nil then
    holder.instance.changes[node.key] = nil
  end
  if next(holder.instance.changes) == nil then
    holder.instance.changes = nil
  end
end

local function nodeLabel(node, fallback)
  if node and node.name and node.name ~= "" then
    return node.name
  end
  return fallback or (node and node.id) or "node"
end

-- Names of any children added under a raw change table.
local function childNames(change)
  local names = {}
  for _, child in ipairs(type(change) == "table" and type(change.children) == "table" and change.children or {}) do
    names[#names + 1] = (type(child.name) == "string" and child.name ~= "" and child.name) or child.id or "node"
  end
  return names
end

local function addedChildrenInHolder(holder, onlyKey)
  local out = {}
  local changes = holder and holder.instance and holder.instance.changes
  if type(changes) ~= "table" then
    return out
  end
  if onlyKey ~= nil then
    for _, name in ipairs(childNames(changes[onlyKey])) do
      out[#out + 1] = name
    end
  else
    local keys = {}
    for k in pairs(changes) do
      keys[#keys + 1] = k
    end
    table.sort(keys, function(a, b)
      return tostring(a) < tostring(b)
    end)
    for _, k in ipairs(keys) do
      for _, name in ipairs(childNames(changes[k])) do
        out[#out + 1] = name
      end
    end
  end
  return out
end

-- Whether a node is a child added inside an instance (so it is owned by the shown file while sitting under an instance node).
local function isAddedChild(node)
  if not node or not node.own then
    return false
  end
  local p = node.parent
  while p do
    if not p.own then
      return true
    end
    p = p.parent
  end
  return false
end

-- Rewrites a single reference value if it points inside holderId, or returns an error describing why the base cannot hold it.
local function rewriteRef(value, holderId, fileTree, baseTree, baseRootId, strict)
  if type(value) ~= "string" or value == "" then
    return value
  end
  if not strict and not fileTree.index[value] then
    return value
  end
  if value == holderId then
    return baseRootId
  end
  local prefix = holderId .. "/"
  if value:sub(1, #prefix) == prefix then
    local rest = value:sub(#prefix + 1)
    if baseTree.index[rest] then
      return rest
    end
  end
  local target = fileTree.index[value]
  local label = target and nodeLabel(target, value) or value
  return nil, label
end

-- Recursively copies a property value, rewriting internal node/component references and refusing external ones.
local function rewriteValue(value, decl, holderId, fileTree, baseTree, baseRootId, propLabel)
  local kind = decl and decl.kind
  if kind == "node" or kind == "component" then
    local rewritten, bad = rewriteRef(value, holderId, fileTree, baseTree, baseRootId, true)
    if bad then
      return nil, ("%s points to %s outside this instance"):format(propLabel, bad)
    end
    return rewritten
  elseif kind == "list" and type(value) == "table" then
    local out = {}
    for i, item in ipairs(value) do
      local rewritten, err = rewriteValue(item, decl.item, holderId, fileTree, baseTree, baseRootId, ("%s[%d]"):format(propLabel, i))
      if err then
        return nil, err
      end
      out[i] = rewritten
    end
    return out
  elseif kind == "group" and type(value) == "table" then
    local byName = {}
    for _, field in ipairs(decl.fields or {}) do
      byName[field.name] = field
    end
    local out = {}
    for k, v in pairs(value) do
      local rewritten, err = rewriteValue(v, byName[k], holderId, fileTree, baseTree, baseRootId, ("%s.%s"):format(propLabel, tostring(k)))
      if err then
        return nil, err
      end
      out[k] = rewritten
    end
    return out
  elseif decl == nil then
    if type(value) == "string" then
      local rewritten, bad = rewriteRef(value, holderId, fileTree, baseTree, baseRootId, false)
      if bad then
        return nil, ("%s points to %s outside this instance"):format(propLabel, bad)
      end
      return rewritten
    elseif type(value) == "table" then
      local out = {}
      for k, v in pairs(value) do
        local rewritten, err = rewriteValue(v, nil, holderId, fileTree, baseTree, baseRootId, ("%s.%s"):format(propLabel, tostring(k)))
        if err then
          return nil, err
        end
        out[k] = rewritten
      end
      return out
    end
  end
  return format.copy(value)
end

local function buildHeldBy()
  local heldBy = {} ---@type table<string, table<string, integer>> base -> { parentFile -> count }
  local function scanEntry(file, e)
    if type(e) ~= "table" then
      return
    end
    if type(e.instance) == "table" and type(e.instance.base) == "string" then
      local b = e.instance.base
      heldBy[b] = heldBy[b] or {}
      heldBy[b][file] = (heldBy[b][file] or 0) + 1
      for _, change in pairs(type(e.instance.changes) == "table" and e.instance.changes or {}) do
        for _, child in ipairs(type(change) == "table" and type(change.children) == "table" and change.children or {}) do
          scanEntry(file, child)
        end
      end
      return
    end
    for _, child in ipairs(type(e.children) == "table" and e.children or {}) do
      scanEntry(file, child)
    end
  end
  for _, path in ipairs(assets.nodeFiles()) do
    local f = cache.getFile(path)
    if f and f.data then
      scanEntry(path, f.data)
    end
  end
  return heldBy
end

-- Computes how many other instances of baseFile exist across the project (including transitive uses through variants and parent
-- node files), excluding the single occurrence (srcFile, holderId) being applied. Cached until a node file changes.
---@param srcFile string
---@param baseFile string
---@param holderId string?
---@return { instances: integer, files: string[] }
function applybase.impact(srcFile, baseFile, holderId)
  if not impactCache or impactCache.project ~= cache.P then
    impactCache = { project = cache.P --[[@as table]], heldBy = buildHeldBy() }
  end
  local heldBy = impactCache.heldBy

  -- Exclude only the single occurrence (srcFile, holderId) in srcFile itself, while still counting srcFile when instantiated
  -- inside a parent file such as outer.lua.
  local perFile = {} ---@type table<string, integer>
  local function addParents(file, count, visiting)
    for parentFile, times in pairs(heldBy[file] or {}) do
      if not visiting[parentFile] then
        local total = count * times
        perFile[parentFile] = (perFile[parentFile] or 0) + total
        visiting[parentFile] = true
        addParents(parentFile, total, visiting)
        visiting[parentFile] = nil
      end
    end
  end
  for holderFile, times in pairs(heldBy[baseFile] or {}) do
    local selfCount = times
    if holderFile == srcFile and holderId then
      selfCount = math.max(0, times - 1)
    end
    if selfCount > 0 then
      perFile[holderFile] = (perFile[holderFile] or 0) + selfCount
    end
    addParents(holderFile, times, { [baseFile] = true, [holderFile] = true })
  end

  local total, files = 0, {}
  for path, count in pairs(perFile) do
    if count > 0 then
      total = total + count
      files[#files + 1] = path
    end
  end
  table.sort(files)
  return { instances = total, files = files }
end

---Short summary of an impact table, such as "2 other instances in 1 file" or "no other instances".
---@param imp { instances: integer, files: string[] }
---@return string
function applybase.impactText(imp)
  if imp.instances == 0 then
    return "no other instances"
  end
  local nInst = imp.instances
  local nFiles = #imp.files
  return ("%d other %s in %d %s"):format(nInst, nInst == 1 and "instance" or "instances", nFiles, nFiles == 1 and "file" or "files")
end

local function fileListText(files)
  local max = 4
  if #files <= max then
    return table.concat(files, ", ")
  end
  local head = {}
  for i = 1, max do
    head[i] = files[i]
  end
  return table.concat(head, ", ") .. (" and %d more"):format(#files - max)
end

---Asks confirmation before applying when other instances are affected (DESIGN 13.5).
---@param baseFile string
---@param imp { instances: integer, files: string[] }
---@param summary string?
---@param note string?
---@return boolean confirmed
function applybase.confirm(baseFile, imp, summary, note)
  if not imp or imp.instances == 0 then
    return true
  end
  local lines = {}
  if summary and summary ~= "" then
    lines[#lines + 1] = ("Apply %s to %s?"):format(summary, baseFile)
  else
    lines[#lines + 1] = ("Apply changes to %s?"):format(baseFile)
  end
  lines[#lines + 1] = ("This affects %s: %s."):format(applybase.impactText(imp), fileListText(imp.files))
  if note and note ~= "" then
    lines[#lines + 1] = note
  end
  local answer = ecs.dialog.showMessage("Apply to base", table.concat(lines, "\n\n"), { "Apply", "Cancel" })
  return answer == 1
end

---Logs the result of an apply operation to the console (DESIGN 13.5, 13.6).
---@param res table
function applybase.report(res)
  if not res then
    return
  end
  if not res.ok then
    if res.error then
      console.add(res.error, "warn", nil, "onlr")
    end
    return
  end
  if not res.base then
    return
  end
  local what = res.count and (res.count .. (res.count == 1 and " change" or " changes")) or "changes"
  local reach = res.impact and applybase.impactText(res.impact) or "no other instances"
  cache.say(("Applied %s to %s (%s)."):format(what, res.base, reach))
  for _, line in ipairs(res.kept or {}) do
    console.add("Kept on instance: " .. line, "warn", nil, "onlr")
  end
end

-- Returns { holder, base, fileTree, node, baseTree, baseNode, baseData, isRoot } or nil and an error message.
local function context(file, path, allowPackage)
  local fileTree = cache.tree(file)
  if fileTree.error then
    return nil, fileTree.error
  end
  local node = fileTree.index[path]
  if not node then
    return nil, "Node not found: " .. tostring(path)
  end
  if node.own then
    if isAddedChild(node) then
      return nil, ("Cannot apply %s: added children cannot be moved to the base."):format(nodeLabel(node, path))
    end
    return nil, "Not part of an instance."
  end
  local holder = node.holder
  if not holder or not node.key then
    return nil, ("Cannot apply %s: its base does not load."):format(nodeLabel(node, path))
  end
  local baseFile = holder.instance.base
  if not allowPackage and isPackageFile(baseFile) then
    return nil, packageRefusal(baseFile)
  end
  local baseDataObj = cache.getFile(baseFile)
  if not baseDataObj or not baseDataObj.data then
    return nil, baseDataObj and baseDataObj.error or (baseFile .. ": cannot load base file")
  end
  local baseTree = cache.tree(baseFile)
  if baseTree.error then
    return nil, baseTree.error
  end
  local baseNode = baseTree.index[node.key]
  if not baseNode then
    return nil, ("%s: node %s is missing from %s"):format(file, tostring(node.key), baseFile)
  end
  return {
    file = file,
    base = baseFile,
    holder = holder,
    fileTree = fileTree,
    node = node,
    baseTree = baseTree,
    baseNode = baseNode,
    baseData = baseDataObj.data,
    isRoot = node.path == holder.id,
  }
end

---Instance information for a single node, used by the Inspector and Node hierarchy.
---@param file string
---@param path string
---@return table?
function applybase.info(file, path)
  local fileTree = cache.tree(file)
  if fileTree.error then
    return nil
  end
  local node = fileTree.index[path]
  if not node then
    return nil
  end
  if node.own then
    if isAddedChild(node) then
      return { isAddedChild = true, error = "Added children cannot be moved to the base." }
    end
    return nil
  end
  local holder = node.holder
  if not holder or not node.key then
    return nil
  end
  local baseFile = holder.instance.base
  local isRoot = node.path == holder.id
  local inPkg = isPackageFile(baseFile)
  return {
    holder = holder,
    base = baseFile,
    isRoot = isRoot,
    isAddedChild = false,
    baseInPackage = inPkg,
    error = inPkg and packageRefusal(baseFile) or nil,
    addedChildren = addedChildrenInHolder(holder, isRoot and nil or node.key),
  }
end

-- Collects all base-backed nodes belonging to holderId in fileTree.
local function holderNodes(fileTree, holderId)
  local list = {}
  local prefix = holderId .. "/"
  for _, node in ipairs(fileTree.order) do
    if not node.own and (node.path == holderId or node.path:sub(1, #prefix) == prefix) and node.holder and node.holder.id == holderId then
      list[#list + 1] = node
    end
  end
  return list
end

-- Component names on a node table (resolved or with pending additions/removals).
local function componentNamesOf(node)
  local names = {}
  for typeName in pairs(node.components or {}) do
    names[#names + 1] = typeName
  end
  table.sort(names)
  return names
end

-- Default value of a component property on baseNode, respecting variant inheritance (DESIGN 9, 13.5).
local function basePropDefault(baseNode, typeName, propName, decl)
  local default = propName == "enabled" and true or (decl and decl.default)
  local baseComp = baseNode.components[typeName]
  if not baseNode.own and baseComp and baseComp.base and baseComp.base[propName] ~= nil then
    default = baseComp.base[propName]
  end
  return default
end

-- Prunes a group table against a base default table when baseNode is a variant, leaving only differing fields.
local function pruneGroupForVariant(value, default, decl)
  if type(value) ~= "table" or type(default) ~= "table" then
    return value
  end
  local byName = {}
  for _, field in ipairs(decl and decl.fields or {}) do
    byName[field.name] = field
  end
  local out = {}
  for k, v in pairs(value) do
    local d = default[k]
    if byName[k] and byName[k].kind == "group" and type(v) == "table" and type(d) == "table" then
      local sub = pruneGroupForVariant(v, d, byName[k])
      if sub ~= nil and next(sub) ~= nil then
        out[k] = sub
      end
    elseif not format.same(v, d) then
      out[k] = format.copy(v)
    end
  end
  return next(out) ~= nil and out or nil
end

-- Count of changes represented by an added component (matches planComponent's writes, at least 1 for the component itself).
local function addedCompChangeCount(node, typeName)
  local comp = node.components[typeName]
  if not comp then
    return 1
  end
  local count = 0
  for _ in pairs(comp.values or {}) do
    count = count + 1
  end
  return math.max(1, count)
end

-- Count of changes represented by a planned component write.
local function planChangeCount(plan)
  if plan.added or plan.ensureBase then
    return math.max(1, #plan.writes)
  end
  return #plan.writes
end

-- Returns missing node-level dependencies of typeName on baseNode, in dependency-first order (DESIGN 6.6, 13.5).
-- Each entry is { typeName = string, onInstance = boolean }.
local function missingBaseNeeds(node, baseNode, typeName)
  local out, seen = {}, {}
  local function hasOnBase(names)
    for _, one in ipairs(names) do
      if baseNode.components[one] ~= nil then
        return true
      end
    end
    return false
  end
  local function pick(names)
    for _, one in ipairs(names) do
      if node.components[one] ~= nil then
        return one
      end
    end
    return names[1]
  end
  local function visit(name, isRoot)
    if seen[name] then
      return
    end
    seen[name] = true
    local info = cache.P and cache.P.types[name]
    for _, need in ipairs(info and info.needs or {}) do
      if (need.where or "node") == "node" and edits.needApplies(node, name, info, need) then
        local names = need.types or (type(need) == "table" and need or { need })
        if not hasOnBase(names) then
          visit(pick(names), false)
        end
      end
    end
    if not isRoot and baseNode.components[name] == nil then
      out[#out + 1] = { typeName = name, onInstance = node.components[name] ~= nil }
    end
  end
  visit(typeName, true)
  return out
end

-- Counts overridden fields and properties on a single node (skipping ROOT_SKIP when skipRoot is true).
-- Matches planChangeCount so tooltips, confirmation dialogs, and console logs report the same number.
local function countNodeChanges(node, skipRoot, baseNode)
  local count = 0
  local skippedRoot = 0
  for _, field in ipairs(resolve.FIELDS) do
    if node.changed[field] then
      if skipRoot and ROOT_SKIP[field] then
        skippedRoot = skippedRoot + 1
      else
        count = count + 1
      end
    end
  end
  local extraEnsured = {}
  for typeName, comp in pairs(node.components) do
    if comp.base == nil then
      count = count + addedCompChangeCount(node, typeName)
      if baseNode then
        for _, m in ipairs(missingBaseNeeds(node, baseNode, typeName)) do
          if not m.onInstance and not extraEnsured[m.typeName] then
            extraEnsured[m.typeName] = true
            count = count + 1
          end
        end
      end
    else
      for _ in pairs(comp.changed) do
        count = count + 1
      end
    end
  end
  return count, skippedRoot
end

---Short description of a component apply action, naming any needed components brought along.
---@param typeName string
---@param compSum table
---@return string
function applybase.componentSummaryText(typeName, compSum)
  if compSum and compSum.added then
    local needs = compSum.needs or {}
    if #needs > 0 then
      return ("added component %s (and needed %s)"):format(typeName, table.concat(needs, ", "))
    end
    return "added component " .. typeName
  end
  return typeName .. " changes"
end

---Summary of applicable changes on a component override.
---@param file string
---@param nodePath string
---@param typeName string
---@return { hasChanges: boolean, added: boolean, count: integer, needs: string[]?, base: string? }
function applybase.summaryComponent(file, nodePath, typeName)
  local ctx = context(file, nodePath)
  if not ctx then
    return { hasChanges = false, added = false, count = 0 }
  end
  local comp = ctx.node.components[typeName]
  if not comp then
    return { hasChanges = false, added = false, count = 0, base = ctx.base }
  end
  if comp.base == nil then
    local count = addedCompChangeCount(ctx.node, typeName)
    local needs = {}
    for _, m in ipairs(missingBaseNeeds(ctx.node, ctx.baseNode, typeName)) do
      needs[#needs + 1] = m.typeName
      count = count + (m.onInstance and addedCompChangeCount(ctx.node, m.typeName) or 1)
    end
    return { hasChanges = true, added = true, count = count, needs = #needs > 0 and needs or nil, base = ctx.base }
  end
  local count = 0
  for _ in pairs(comp.changed) do
    count = count + 1
  end
  return { hasChanges = count > 0, added = false, count = count, base = ctx.base }
end

---Summary of applicable changes on a single node inside an instance.
---@param file string
---@param nodePath string
---@return { hasChanges: boolean, count: integer, addedChildren: string[], base: string? }
function applybase.summaryNode(file, nodePath)
  local ctx = context(file, nodePath)
  if not ctx then
    return { hasChanges = false, count = 0, addedChildren = {} }
  end
  local count = countNodeChanges(ctx.node, false, ctx.baseNode)
  local added = addedChildrenInHolder(ctx.holder, ctx.node.key)
  return { hasChanges = count > 0, count = count, addedChildren = added, base = ctx.base }
end

---Summary of applicable changes on a whole instance (excluding root active, name, posX, posY, z, rot).
---@param file string
---@param holderPath string
---@return { hasChanges: boolean, count: integer, skippedRoot: integer, addedChildren: string[], base: string? }
function applybase.summaryInstance(file, holderPath)
  local ctx = context(file, holderPath)
  if not ctx or not ctx.isRoot then
    return { hasChanges = false, count = 0, skippedRoot = 0, addedChildren = {} }
  end
  local total, skipped = 0, 0
  for _, node in ipairs(holderNodes(ctx.fileTree, ctx.holder.id)) do
    local c, s = countNodeChanges(node, node.path == ctx.holder.id, ctx.baseTree.index[node.key])
    total = total + c
    skipped = skipped + s
  end
  local added = addedChildrenInHolder(ctx.holder, nil)
  return { hasChanges = total > 0, count = total, skippedRoot = skipped, addedChildren = added, base = ctx.base }
end

---Unified action description for applying a node or whole instance (shared by Inspector and Node hierarchy).
---@param file string
---@param path string
---@return { info: table?, sum: table?, impact: table?, enabled: boolean, label: string, tooltip: string?, run: (fun())? }
function applybase.action(file, path)
  local info = applybase.info(file, path)
  if not info then
    return { enabled = false, label = "Apply to base" }
  end
  local label = info.isRoot and "Apply to base" or "Apply node"
  if info.isAddedChild or info.baseInPackage then
    return { info = info, enabled = false, label = label, tooltip = info.error }
  end
  local sum = info.isRoot and applybase.summaryInstance(file, path) or applybase.summaryNode(file, path)
  if not sum.hasChanges then
    local tip
    if #sum.addedChildren > 0 then
      tip = ("Only added children (%s) exist here; they stay on the instance."):format(table.concat(sum.addedChildren, ", "))
    elseif info.isRoot and (sum.skippedRoot or 0) > 0 then
      tip = "Only Active, Name, Position, or Rotation changed; apply them from their rows"
    else
      tip = "No overrides to apply"
    end
    return { info = info, sum = sum, enabled = false, label = label, tooltip = tip }
  end
  local imp = applybase.impact(file, info.base, info.holder.id)
  local countText = ("%d %s"):format(sum.count, sum.count == 1 and "change" or "changes")
  local tip = ("Apply %s to %s (%s)"):format(countText, info.base, applybase.impactText(imp))
  local keptNote
  if #sum.addedChildren > 0 then
    keptNote = ("Added children stay on the instance: %s."):format(table.concat(sum.addedChildren, ", "))
    tip = tip .. ". " .. keptNote
  end
  return {
    info = info,
    sum = sum,
    impact = imp,
    enabled = true,
    label = label,
    tooltip = tip,
    run = function()
      if not applybase.confirm(info.base, imp, countText, keptNote) then
        return
      end
      local res = info.isRoot and applybase.applyInstance(file, path) or applybase.applyNode(file, path)
      applybase.report(res)
    end,
  }
end

-- Applies a single non-componentOrder node field from node to baseNode inside an active edit.
local function writeNodeField(node, baseNode, field)
  local instEntry = edits.target(node, false)
  if not instEntry or instEntry[field] == nil then
    return false
  end
  local val = instEntry[field]
  local baseEntry = edits.target(baseNode, true)
  local default = baseNode.own and format.DEFAULTS[field] or baseNode.base[field]
  if val == nil or format.same(val, default) then
    baseEntry[field] = nil
  else
    baseEntry[field] = format.copy(val)
  end
  instEntry[field] = nil
  pruneNode(baseNode)
  pruneNode(node)
  return true
end

-- Applies componentOrder from node to baseNode, filtering to components that exist on baseNode after component edits.
local function writeComponentOrder(node, baseNode, extraBaseNames, remainingInstNames)
  local instEntry = edits.target(node, false)
  if not instEntry or instEntry.componentOrder == nil then
    return false
  end
  local instOrder = instEntry.componentOrder
  local baseSet = {}
  for _, name in ipairs(componentNamesOf(baseNode)) do
    baseSet[name] = true
  end
  for name in pairs(extraBaseNames or {}) do
    baseSet[name] = true
  end
  local baseNames = {}
  for name in pairs(baseSet) do
    baseNames[#baseNames + 1] = name
  end
  table.sort(baseNames)

  local filtered = {}
  for _, name in ipairs(instOrder) do
    if baseSet[name] then
      filtered[#filtered + 1] = name
    end
  end
  local baseEntry = edits.target(baseNode, true)
  local defaultOrder = resolve.ordered(not baseNode.own and baseNode.base.componentOrder or nil, baseNames)
  if table.concat(resolve.ordered(filtered, baseNames), ",") == table.concat(defaultOrder, ",") then
    baseEntry.componentOrder = nil
  else
    baseEntry.componentOrder = filtered
  end

  -- Clear the instance's componentOrder only if removing it keeps the instance's effective order unchanged.
  local instNames = remainingInstNames or componentNamesOf(node)
  local newInstBaseOrder = baseEntry.componentOrder or (not baseNode.own and baseNode.base.componentOrder) or nil
  local beforeOrd = table.concat(resolve.ordered(instOrder, instNames), ",")
  local afterOrd = table.concat(resolve.ordered(newInstBaseOrder, instNames), ",")
  if beforeOrd == afterOrd then
    instEntry.componentOrder = nil
  end
  pruneNode(baseNode)
  pruneNode(node)
  return true
end

-- Prepares property writes for a component, checking references first without mutating anything.
-- Returns { writes = { { name, value }... }, kept = { { name, reason }... }, added = bool, err = string? }.
local function planComponent(ctx, node, baseNode, typeName, propFilter, allowPartial)
  local comp = node.components[typeName]
  if not comp then
    return nil
  end
  local added = comp.base == nil
  local instEntry = edits.target(node, false)
  local rawValues = instEntry and resolve.component(instEntry, typeName) or nil
  local propNames = {}
  if propFilter then
    for _, name in ipairs(propFilter) do
      if comp.changed[name] or (added and comp.values[name] ~= nil) then
        propNames[#propNames + 1] = name
      end
    end
  elseif added then
    for name in pairs(comp.values) do
      propNames[#propNames + 1] = name
    end
  else
    for name in pairs(comp.changed) do
      propNames[#propNames + 1] = name
    end
  end
  table.sort(propNames)

  if not added and #propNames == 0 then
    return nil
  end

  local writes, kept = {}, {}
  local holderId = ctx.holder.id
  local baseRootId = ctx.baseData.id
  for _, name in ipairs(propNames) do
    local decl = declOf(typeName, name)
    local val
    if decl and decl.kind == "group" then
      val = comp.values[name]
    elseif rawValues and rawValues[name] ~= nil then
      val = rawValues[name]
    else
      val = comp.values[name]
    end
    local rewritten, err = rewriteValue(val, decl, holderId, ctx.fileTree, ctx.baseTree, baseRootId, typeName .. "." .. name)
    if err then
      if not allowPartial then
        return { err = err }
      end
      kept[#kept + 1] = { name = name, reason = err }
    else
      writes[#writes + 1] = { name = name, value = rewritten, decl = decl }
    end
  end
  return { added = added, writes = writes, kept = kept }
end

-- Executes a planned component write inside an active edit and returns the number of applied changes.
local function executeComponentPlan(node, baseNode, typeName, plan)
  local baseEntry = edits.target(baseNode, true)
  local baseValues = resolve.component(baseEntry, typeName, true)
  if plan.ensureBase then
    pruneNode(baseNode)
    return 1
  end
  local instEntry = edits.target(node, false)
  local instValues = instEntry and resolve.component(instEntry, typeName) or nil
  local comp = node.components[typeName]

  for _, w in ipairs(plan.writes) do
    local default = basePropDefault(baseNode, typeName, w.name, w.decl)
    local value = w.value
    if not baseNode.own and w.decl and w.decl.kind == "group" and type(default) == "table" then
      value = pruneGroupForVariant(value, default, w.decl)
    end
    if value == nil or format.same(value, default) then
      baseValues[w.name] = nil
    else
      baseValues[w.name] = format.copy(value)
    end
    if instValues then
      instValues[w.name] = nil
    end
  end

  local baseComp = baseNode.components[typeName]
  if not plan.added and not baseNode.own and baseComp and baseComp.base and next(baseValues) == nil then
    resolve.dropComponent(baseEntry, typeName)
  end

  if instEntry and instValues then
    if plan.added then
      if #plan.kept == 0 then
        resolve.dropComponent(instEntry, typeName)
      end
    elseif comp.base and next(instValues) == nil then
      resolve.dropComponent(instEntry, typeName)
    end
  end

  pruneNode(baseNode)
  pruneNode(node)
  return planChangeCount(plan)
end

---Applies one or more fields from resolve.FIELDS on a single node to its direct base.
---@param file string
---@param nodePath string
---@param fieldNames string[]
---@return table res { ok, error?, base?, count?, impact? }
function applybase.applyFields(file, nodePath, fieldNames)
  local ctx, err = context(file, nodePath)
  if not ctx then
    return { ok = false, error = err }
  end
  local changed = {}
  for _, field in ipairs(fieldNames) do
    if ctx.node.changed[field] then
      changed[#changed + 1] = field
    end
  end
  if #changed == 0 then
    return { ok = false, error = "No override to apply." }
  end
  local imp = applybase.impact(file, ctx.base, ctx.holder.id)
  local count = 0
  cache.edit("Apply " .. table.concat(changed, ", ") .. " to base", function(touch)
    touch(file)
    touch(ctx.base)
    for _, field in ipairs(changed) do
      if field == "componentOrder" then
        if writeComponentOrder(ctx.node, ctx.baseNode) then
          count = count + 1
        end
      elseif writeNodeField(ctx.node, ctx.baseNode, field) then
        count = count + 1
      end
    end
  end)
  return { ok = count > 0, base = ctx.base, count = count, impact = imp }
end

---Applies one or more properties of a component on a single node to its direct base.
---@param file string
---@param nodePath string
---@param typeName string
---@param propNames string[]
---@return table res
function applybase.applyProperties(file, nodePath, typeName, propNames)
  local ctx, err = context(file, nodePath)
  if not ctx then
    return { ok = false, error = err }
  end
  local plan = planComponent(ctx, ctx.node, ctx.baseNode, typeName, propNames, false)
  if not plan then
    return { ok = false, error = "No override to apply." }
  end
  if plan.err then
    return { ok = false, error = ("Cannot apply to %s: %s."):format(ctx.base, plan.err) }
  end
  local imp = applybase.impact(file, ctx.base, ctx.holder.id)
  cache.edit("Apply " .. table.concat(propNames, ", ") .. " to base", function(touch)
    touch(file)
    touch(ctx.base)
    executeComponentPlan(ctx.node, ctx.baseNode, typeName, plan)
  end)
  return { ok = true, base = ctx.base, count = #plan.writes, impact = imp }
end

---Applies a whole component override (or moves an added component, with any missing node-level needs) to its direct base.
---@param file string
---@param nodePath string
---@param typeName string
---@return table res
function applybase.applyComponent(file, nodePath, typeName)
  local ctx, err = context(file, nodePath)
  if not ctx then
    return { ok = false, error = err }
  end
  local plan = planComponent(ctx, ctx.node, ctx.baseNode, typeName, nil, false)
  if not plan then
    return { ok = false, error = "No override to apply on " .. typeName .. "." }
  end
  if plan.err then
    return { ok = false, error = ("Cannot apply %s to %s: %s."):format(typeName, ctx.base, plan.err) }
  end
  local toRun = {} ---@type { typeName: string, plan: table }[]
  local needNames = {}
  if plan.added then
    for _, m in ipairs(missingBaseNeeds(ctx.node, ctx.baseNode, typeName)) do
      local needPlan
      if m.onInstance then
        needPlan = planComponent(ctx, ctx.node, ctx.baseNode, m.typeName, nil, false)
        if needPlan and needPlan.err then
          return { ok = false, error = ("Cannot apply %s to %s: %s."):format(m.typeName, ctx.base, needPlan.err) }
        end
      else
        needPlan = { added = true, ensureBase = true, writes = {}, kept = {} }
      end
      if needPlan then
        toRun[#toRun + 1] = { typeName = m.typeName, plan = needPlan }
        needNames[#needNames + 1] = m.typeName
      end
    end
  end
  toRun[#toRun + 1] = { typeName = typeName, plan = plan }

  local imp = applybase.impact(file, ctx.base, ctx.holder.id)
  local applied = 0
  local label = #needNames > 0 and ("Apply " .. typeName .. " and " .. table.concat(needNames, ", ") .. " to base") or ("Apply " .. typeName .. " to base")
  cache.edit(label, function(touch)
    touch(file)
    touch(ctx.base)
    for _, item in ipairs(toRun) do
      applied = applied + executeComponentPlan(ctx.node, ctx.baseNode, item.typeName, item.plan)
    end
  end)
  return { ok = true, base = ctx.base, count = applied, needs = #needNames > 0 and needNames or nil, impact = imp }
end

---Resets every overridden property of a base component on a single node back to its base values.
---@param file string
---@param nodePath string
---@param typeName string
---@return table res
function applybase.resetComponent(file, nodePath, typeName)
  local ctx, err = context(file, nodePath, true)
  if not ctx then
    return { ok = false, error = err }
  end
  local comp = ctx.node.components[typeName]
  if not comp then
    return { ok = false, error = "Component not found." }
  end
  if comp.base == nil then
    return { ok = false, error = "Added components cannot be reset; remove it instead." }
  end
  local changed = cache.edit("Reset " .. typeName .. " to base", function(touch)
    touch(file)
    local instEntry = edits.target(ctx.node, false)
    if instEntry then
      resolve.dropComponent(instEntry, typeName)
      pruneNode(ctx.node)
    end
  end)
  return { ok = changed }
end

-- Applies a list of nodes to their direct base inside one edit (skipRoot skips ROOT_SKIP on the instance root node).
local function applyNodeList(ctx, targetNodes, label, skipRoot, extraKept)
  local plans = {} ---@type { node: onlr.editor.Node, baseNode: onlr.editor.Node, fields: string[], order: boolean, comps: { typeName: string, plan: table }[], extraBaseNames: table<string, boolean> }[]
  local kept, totalWrites = {}, 0
  for _, node in ipairs(targetNodes) do
    local baseNode = ctx.baseTree.index[node.key]
    if baseNode then
      local isRoot = skipRoot and node.path == ctx.holder.id
      local fields, order = {}, false
      for _, field in ipairs(resolve.FIELDS) do
        if node.changed[field] and not (isRoot and ROOT_SKIP[field]) then
          if field == "componentOrder" then
            order = true
          else
            fields[#fields + 1] = field
            totalWrites = totalWrites + 1
          end
        end
      end
      local comps, extraBaseNames, planned = {}, {}, {}
      local function addCompPlan(typeName, forceEnsure)
        if planned[typeName] then
          return
        end
        planned[typeName] = true
        local plan
        if forceEnsure then
          plan = { added = true, ensureBase = true, writes = {}, kept = {} }
        else
          plan = planComponent(ctx, node, baseNode, typeName, nil, true)
        end
        if not plan then
          return
        end
        if plan.added then
          for _, m in ipairs(missingBaseNeeds(node, baseNode, typeName)) do
            addCompPlan(m.typeName, not m.onInstance)
          end
          extraBaseNames[typeName] = true
        end
        comps[#comps + 1] = { typeName = typeName, plan = plan }
        totalWrites = totalWrites + planChangeCount(plan)
        for _, item in ipairs(plan.kept) do
          kept[#kept + 1] = item.reason
        end
      end
      for _, typeName in ipairs(componentNamesOf(node)) do
        addCompPlan(typeName, false)
      end
      if order then
        totalWrites = totalWrites + 1
      end
      if #fields > 0 or #comps > 0 or order then
        plans[#plans + 1] = {
          node = node,
          baseNode = baseNode,
          fields = fields,
          order = order,
          comps = comps,
          extraBaseNames = extraBaseNames,
        }
      end
    end
  end

  if totalWrites == 0 then
    if #kept > 0 then
      return { ok = false, error = ("Cannot apply to %s: %s."):format(ctx.base, table.concat(kept, "; ")) }
    end
    if extraKept and #extraKept > 0 then
      return { ok = false, error = ("Only %s exist here; they stay on the instance."):format(table.concat(extraKept, ", ")) }
    end
    return { ok = false, error = "No overrides to apply." }
  end

  for _, line in ipairs(extraKept or {}) do
    kept[#kept + 1] = line
  end

  local imp = applybase.impact(ctx.file, ctx.base, ctx.holder.id)
  local applied = 0
  cache.edit(label, function(touch)
    touch(ctx.file)
    touch(ctx.base)
    for _, p in ipairs(plans) do
      for _, field in ipairs(p.fields) do
        if writeNodeField(p.node, p.baseNode, field) then
          applied = applied + 1
        end
      end
      for _, c in ipairs(p.comps) do
        applied = applied + executeComponentPlan(p.node, p.baseNode, c.typeName, c.plan)
      end
      if p.order then
        if writeComponentOrder(p.node, p.baseNode, p.extraBaseNames) then
          applied = applied + 1
        end
      end
    end
  end)
  return { ok = applied > 0, base = ctx.base, count = applied, impact = imp, kept = #kept > 0 and kept or nil }
end

local function addedChildReasons(names)
  local out = {}
  for _, name in ipairs(names) do
    out[#out + 1] = "added child " .. name
  end
  return #out > 0 and out or nil
end

---Applies all overrides of a single node inside an instance to its direct base (added children stay on the instance).
---@param file string
---@param nodePath string
---@return table res
function applybase.applyNode(file, nodePath)
  local ctx, err = context(file, nodePath)
  if not ctx then
    return { ok = false, error = err }
  end
  local added = addedChildrenInHolder(ctx.holder, ctx.node.key)
  return applyNodeList(ctx, { ctx.node }, "Apply node to base", false, addedChildReasons(added))
end

---Applies all overrides of an instance (skipping root active, name, posX, posY, z, rot) to its direct base.
---Added children stay on the instance and are reported as warnings.
---@param file string
---@param holderPath string
---@return table res
function applybase.applyInstance(file, holderPath)
  local ctx, err = context(file, holderPath)
  if not ctx then
    return { ok = false, error = err }
  end
  if not ctx.isRoot then
    return { ok = false, error = "Select the instance's root node to apply the whole instance." }
  end
  local added = addedChildrenInHolder(ctx.holder, nil)
  return applyNodeList(ctx, holderNodes(ctx.fileTree, ctx.holder.id), "Apply to base", true, addedChildReasons(added))
end

return applybase
