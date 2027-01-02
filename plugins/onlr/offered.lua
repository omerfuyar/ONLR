-- What a script or an AI agent can do in a project, without a window (DESIGN 13.15): the functions of ONLR that are offered outside the tool. They
-- call the actions that the panels call, so each does what a click does. offeredgame.lua has those that play the game and take pictures.
-- What a project keeps as text that people write, such as a script, needs no function: an agent changes the file, and the next call finds it.

local ecs = require("ecs")
local fs = require("fs")
local format = require("format")
local project = require("project")
local menus = require("graphmenus")
local applybase = require("applybase")
local changes = require("changes")
local export = require("export")
local outside = require("outside")
local parts = require("parts")
local resolve = require("resolve")
local runners = require("runners")
local runtimes = require("runtimes")
local android = require("android")
local services = require("services")
local tileimport = require("tileimport")

local hint = services.checks.hint

-- A package that the project has, or ONLR; or why there is none.
---@return table? entry
---@return string? why
local function packageOf(name)
  local names = {}
  for i, entry in ipairs(project.packages()) do
    if entry.name == name then
      return entry
    end
    names[i] = entry.name
  end
  return nil, ("There is no package %s"):format(tostring(name)) .. hint(name, names)
end

-- The project

local function describe()
  local open, why = outside.look()
  if not open then
    return nil, ecs.fail(why)
  end
  local packages, scripts, graphs = {}, {}, {}
  for _, entry in ipairs(project.packages()) do
    packages[entry.name] = entry.theirs and (entry.theirs.version or "") or nil
  end
  for _, name in ipairs(project.typeNames()) do
    local file = project.typeFile(name)
    if not file:find("^packages/") then
      table.insert(project.graphKind(file) and graphs or scripts, file)
    end
  end
  for _, path in ipairs(project.filesEnding({ "lua" })) do
    if project.graphKind(path) == "shader" then
      graphs[#graphs + 1] = path
    end
  end
  return {
    folder = project.folder(), manifest = format.copy(project.manifest()), layers = project.layerNames(), nodeFiles = project.nodeFiles(),
    scripts = scripts, graphs = graphs, packages = packages,
  }
end

local function create(folder, settings)
  local wrong = outside.optionProblem(settings, { name = "string", width = "integer", height = "integer", packages = "any" })
  local wanted = settings and settings.packages or {}
  if type(wanted) ~= "table" then
    wrong = ("The option packages: it takes a list of names, not %s."):format(services.checks.told(wanted))
  end
  if wrong then
    return nil, wrong
  end
  for _, name in ipairs(wanted) do
    local entry, why = packageOf(name)
    if not entry or not (entry.ours or entry.user) then
      return nil, why or ("ONLR has no package %s."):format(name)
    end
  end
  return project.create(folder, settings)
end

-- What is wrong with the project's graphs and scripts that no node uses, which a check of the node files alone would not tell.
---@param result table the check's, which gets the errors
---@param done fun(result: table)
local function checkCode(result, done)
  for _, name in ipairs(project.typeNames()) do
    local info = project.typeInfo(name)
    -- a package's component that needs a package the project lacks is no error of the project's, which may not use it (DESIGN 13.4)
    if info and info.error and not (info.lacks and project.typeFile(name):find("^packages/")) then
      result.errors[#result.errors + 1] = { file = project.typeFile(name), component = name, message = tostring(info.error) }
    end
  end
  local shaders = {}
  for _, path in ipairs(project.filesEnding({ "lua" })) do
    shaders[#shaders + 1] = project.graphKind(path) == "shader" and path or nil
  end
  local function nextShader()
    local path = table.remove(shaders)
    if not path then
      result.ok = #result.errors == 0
      return done(result)
    end
    runners.askBuild(path, function(answer)
      if answer.error then
        result.errors[#result.errors + 1] = { file = path, block = answer.error.block, message = tostring(answer.error.message or answer.error) }
      end
      nextShader()
    end)
  end
  nextShader()
end

local function check(file, done)
  outside.whenKnown(function(known, why)
    if not known then
      return done(nil, ecs.fail(why))
    end
    file = outside.nodeFile(file)
    services.check(file, function(result, problem)
      if not result then
        return done(nil, ecs.fail(problem))
      elseif file ~= "" then
        return done(result)
      end
      checkCode(result, done)
    end)
  end)
end

-- Nodes and their components

-- A node as a list gives it: its fields that differ from a new node's, and its components' values as the file and its bases write them.
local function told(node)
  local out = {
    path = node.path, name = node.name, parent = node.parent and node.parent.path or nil, instance = node.instanceOf, components = {},
    errors = node.errors and node.errors[1] and node.errors or nil,
  }
  for _, field in ipairs(resolve.FIELDS) do
    local value = node[field]
    local isScale = field == "sclX" or field == "sclY"
    local plain = value == nil or isScale and value == 1 or value == 0 or field == "active" and value == true
      or type(value) == "table" and value[1] == nil
    out[field] = not plain and value or out[field]
  end
  if node.active == false then
    out.active = false
  end
  for name, component in pairs(node.components) do
    out.components[name] = format.copy(component.values)
  end
  return out
end

local function listNodes(file)
  local tree, why = outside.tree(file)
  if not tree then
    return nil, why
  end
  local list = {}
  for i, node in ipairs(tree.order) do
    list[i] = told(node)
  end
  return list
end

-- A declaration of a property, whose options stand beside its kind.
local function declared(decl)
  local out = { name = decl.name, kind = decl.kind, default = decl.default }
  for name, value in pairs(decl.options or {}) do
    out[name] = value
  end
  out.item = decl.item and declared(decl.item) or nil
  if decl.fields then
    out.fields = {}
    for i, field in ipairs(decl.fields) do
      out.fields[i] = declared(field)
    end
  end
  return out
end

-- The types that ONLR's packages would bring, each with its package, and what its file says of it.
local function lackingTypes()
  local list = {}
  for i, entry in ipairs(project.missingPackageTypes()) do
    local text = format.readFile(entry.file) or ""
    list[i] = { type = entry.name, package = entry.package, description = text:match('\n[%w_]+%.description = "([^"]*)"') }
  end
  return list
end

local function listComponents(search)
  local list = {}
  for _, name in ipairs(project.typeNames()) do
    local info = project.typeInfo(name) or {}
    if outside.matches(search, name, info.description or "") then
      list[#list + 1] = { type = name, description = info.description, error = info.error }
    end
  end
  for _, entry in ipairs(lackingTypes()) do
    if outside.matches(search, entry.type, entry.description or "") then
      list[#list + 1] = { type = entry.type, description = entry.description, addsPackage = entry.package }
    end
  end
  return list
end

local function isType(name)
  for _, each in ipairs(project.typeNames()) do
    if each == name then
      return true
    end
  end
  return false
end

-- Why there is no component type of a name, with the names that it may mean, and the package that would bring it.
local function noType(name)
  local names = {}
  for i, each in ipairs(project.typeNames()) do
    names[i] = each
  end
  for _, entry in ipairs(lackingTypes()) do
    if entry.type == name then
      return ("The project lacks the package %s, which has %s. Add it with onlr.addPackage."):format(entry.package, name)
    end
    names[#names + 1] = entry.type
  end
  return "Unknown component type: " .. name .. hint(name, names)
end

local function describeComponent(name)
  local info = project.typeInfo(name)
  if not isType(name) or not info then
    return nil, noType(name)
  elseif info.error then
    return nil, tostring(info.error)
  end
  local properties = {}
  for i, decl in ipairs(info.properties or {}) do
    properties[i] = declared(decl)
  end
  return { type = name, description = info.description, file = project.typeFile(name), properties = properties, needs = info.needs, conflicts = info.conflicts }
end

-- Calls an action on nodes of a node file, named as outside.node takes them.
---@param action fun(file: string, paths: string[], ...): any, string?
local function onNodes(action)
  return function(file, nodes, ...)
    local tree, where = outside.tree(file)
    if not tree then
      return nil, where
    end
    local paths, why = outside.nodes(tree, nodes)
    if not paths then
      return nil, why
    end
    return action(where, paths, ...)
  end
end

-- What each component of new nodes needs beside it, as Add component adds it (DESIGN 6.6).
local function addNeeds(file, path)
  local node = project.tree(file).index[path]
  local names = {}
  for name in pairs(node and node.components or {}) do
    names[#names + 1] = name
  end
  table.sort(names)
  for _, name in ipairs(names) do
    services.addComponent(file, path, name)
  end
  for _, child in ipairs(project.tree(file).index[path].children) do
    addNeeds(file, child.path)
  end
end

-- The new node's components, and those of the nodes under it, with their values as outside.value gives them.
---@return table? node
---@return string? why
local function newNode(tree, node)
  local out = {}
  for name, value in pairs(node) do
    out[name] = value
  end
  if type(node.components) == "table" then
    out.components = {}
    for typeName, values in pairs(node.components) do
      local info = project.typeInfo(typeName)
      if not info and tostring(typeName):find(".", 1, true) then
        return nil, noType(typeName)
      end
      out.components[typeName] = values
      if info and info.properties and type(values) == "table" then
        local settled = {}
        for name, value in pairs(values) do
          settled[name] = value
          for _, decl in ipairs(info.properties) do
            if decl.name == name then
              local why
              settled[name], why = outside.value(tree, decl, value, name)
              if why then
                return nil, ("%s: %s"):format(typeName, why)
              end
            end
          end
        end
        out.components[typeName] = settled
      end
    end
  end
  out.instance = type(node.instance) == "string" and outside.nodeFile(node.instance) or node.instance
  if type(node.children) == "table" then
    out.children = {}
    for i, child in ipairs(node.children) do
      local why
      out.children[i], why = child, nil
      if type(child) == "table" then
        out.children[i], why = newNode(tree, child)
      end
      if why then
        return nil, ("children[%d]: %s"):format(i, why)
      end
    end
  end
  return out
end

local function addNode(file, parent, node)
  if node ~= nil and type(node) ~= "table" then
    return nil, ("The node is a table of its fields, not %s."):format(services.checks.told(node))
  end
  local tree, where = outside.tree(file)
  if not tree then
    return nil, where
  end
  local under, why
  if parent ~= nil and parent ~= "" then
    under, why = outside.node(tree, parent)
    if not under then
      return nil, why
    end
  end
  if node then
    node, why = newNode(tree, node)
    if not node then
      return nil, why
    end
  end
  local id, problem = services.addNode(where, under, node or {})
  if id and not (node and node.instance) then
    addNeeds(where, id)
  end
  return id, problem
end

-- The parts that packages give (DESIGN 13.16): a click in the Parts panel for an agent, which names the node that the part goes under.

local function listParts()
  local list = {}
  for _, group in ipairs(parts.groups()) do
    for _, part in ipairs(group.parts) do
      list[#list + 1] = { part = part.owner .. "." .. part.name, description = part.doc, addsPackage = part.lacking and part.owner or nil }
    end
  end
  return list
end

local function addPart(file, parent, name)
  local tree, where = outside.tree(file)
  if not tree then
    return nil, where
  end
  local part, names = parts.find(tostring(name))
  if not part then
    return nil, ("There is no part %s"):format(tostring(name)) .. services.ending(name, names, "The parts are")
  end
  local under, why = tree.first.path, nil
  if parent ~= "" then
    under, why = outside.node(tree, parent)
    if not under then
      return nil, why
    end
  end
  return parts.add(where, part, tree.index[under])
end

local function addComponent(file, nodes, typeName)
  if not isType(typeName) then
    return nil, noType(typeName)
  end
  local info = project.typeInfo(typeName)
  if info and info.lacks then
    return nil, info.error .. ". Add it with onlr.addPackage."
  end
  return onNodes(services.addComponent)(file, nodes, typeName)
end

local setProperty = onNodes(function(file, paths, typeName, property, value)
  for _, decl in ipairs((project.typeInfo(typeName) or {}).properties or {}) do
    if decl.name == property and value ~= nil then
      local why
      value, why = outside.value(project.tree(file), decl, value, property)
      if why then
        return nil, why
      end
    end
  end
  return services.setProperty(file, paths, typeName, property, value)
end)

local moveNodes = onNodes(function(file, paths, parent, index)
  local under, why
  if parent ~= "" then
    under, why = outside.node(project.tree(file), parent)
    if not under then
      return nil, why
    end
  end
  index = index ~= nil and (tonumber(index) or 0) or nil
  if index and (index < 1 or index % 1 ~= 0) then
    return nil, "The index is a whole number from 1."
  end
  local changed, message = project.moveNodes(file, paths, under, index)
  return changed and not message, message
end)

local duplicateNodes = onNodes(function(file, paths)
  local made = project.duplicate(file, paths)
  return made[1] and made, "The first node of a node file, and a node of an instance's base, cannot be duplicated."
end)

local makeNodeFile = onNodes(function(file, paths, newFile)
  if #paths ~= 1 then
    return nil, "A node file holds one node, with those under it."
  end
  local changed, message = project.saveAsNodeFile(file, paths, { outside.newPath("nodes/", newFile) })
  return changed and not message, message
end)

-- What all changes of each of some instances do, as its menus' items do it: all of what changes.lua gives for one, run.
---@param all fun(file: string, path: string): { enabled: boolean, tooltip: string?, note: string?, why: string?, run: fun(): boolean? }
local function onInstances(all)
  return onNodes(function(file, paths)
    local count = 0
    for _, path in ipairs(paths) do
      if not applybase.info(file, path) then
        return nil, ("The node %s is no instance."):format(path)
      end
      local each = all(file, path)
      if not each.enabled then
        return nil, each.tooltip == "As in the base" and ("%s is as its base."):format(path) or each.note or each.why or each.tooltip
      end
      count = count + (each.run() and 1 or 0)
    end
    return count > 0
  end)
end

-- Graphs

local function listBlocks(kind, search)
  if kind ~= "script" and kind ~= "shader" then
    return nil, "The kind is script, for the blocks of ira-scripts, or shader, for those of ira-shaders."
  end
  local list = {}
  for _, offer in ipairs(menus.offersOf(kind, project.blockTypes())) do
    local type, call = offer.t, offer.call
    local doc = call and call.doc or offer.tooltip or type.doc
    -- the calls of functions, LÖVE's among them, are many hundreds, so only a search gives them
    if (search and search ~= "" or not call) and outside.matches(search, offer.name, offer.label, call and call.code or "", doc or "") then
      list[#list + 1] = {
        type = offer.name, label = offer.label, doc = doc, call = call, values = offer.values, inputs = not call and type.inputs or nil,
        outputs = not call and type.outputs or nil, options = type.options, flowIn = type.flowIn, flowOuts = type.flowOuts,
      }
    end
  end
  table.sort(list, function(a, b)
    return a.type .. a.label < b.type .. b.label
  end)
  return list
end

-- Files, packages and export

local function importMap(path)
  if not fs.info(path) then
    return nil, "There is no file " .. path .. "."
  end
  local from = outside.newestLine()
  local file = tileimport.importMap(path)
  if file then
    return file
  end
  local lines = outside.lines(from)
  return nil, lines[#lines] and lines[#lines].text or "The map could not be read."
end

local function listPackages()
  local open, why = outside.look()
  if not open then
    return nil, ecs.fail(why)
  end
  local list = {}
  for i, entry in ipairs(project.packages()) do
    local manifest = entry.ours or entry.user or entry.theirs
    list[i] = {
      name = entry.name, description = manifest.description, version = manifest.version, inProject = entry.theirs ~= nil,
      projectVersion = entry.theirs and entry.theirs.version or nil, types = entry.types[1] and entry.types or nil,
      canUpdate = (entry.older or entry.changed) or nil,
    }
  end
  return list
end

local function exportGame(target, options, done)
  local open, why = outside.look()
  if not open then
    return done(nil, ecs.fail(why))
  end
  options = options or {}
  local wrong = outside.optionProblem(options, { folder = "string", format = "string" })
  if options.format and not wrong then
    local names, known = {}, false
    for i, each in ipairs(export.LINUX_FORMATS) do
      names[i], known = each.id, known or each.id == options.format
    end
    wrong = not known and ("There is no Linux format %s. The formats are %s."):format(options.format, table.concat(names, " and ")) or nil
  end
  if wrong then
    return done(nil, ecs.fail(wrong))
  end
  export.run(target, options, function(path, message)
    if path then
      return done(path)
    end
    done(nil, ecs.fail(message or "The export failed."))
  end)
end

-- What onlr.download gets, each with what starts it.
local DOWNLOADS = {
  love = function(done)
    runtimes.download(runtimes.OWN, done)
  end,
  linux = function(done)
    runtimes.download("linux-x86_64", done)
  end,
  windows = function(done)
    runtimes.download("windows-x86_64", done)
  end,
  appimage = runtimes.downloadAppImage,
  android = function(done)
    android.download(done)
  end,
}

local function download(what, done)
  local start = DOWNLOADS[what]
  if not start then
    return done(nil, ecs.fail(("There is no download %s. They are love, linux, windows, appimage and android."):format(what)))
  end
  start(function(folder, message)
    if folder then
      return done(folder)
    end
    done(nil, ecs.fail(message or "The download failed."))
  end)
end

local FILE = "@param file The node file, such as nodes/player.lua\n"
local NODE = "@param node The node's name, such as Player, or Player/Gun where the name alone means more than one, or its path as onlr.listNodes gives it; "
  .. "a list of them for several nodes at once"
local ERROR = "\n@param error Why nothing changed; nothing if it did"

local functions = {
  describeProject = { sig = "value(out string error)", outside = true, fn = describe,
    doc = "What the project holds: its folder, its manifest, its layers, its node files, its scripts, its graphs, and its packages with their versions\n"
      .. "@param error Why there is none, such as when no project is open" },
  open = { sig = "bool(string<path> folder, out string error)", outside = true, doc = "Open a project's folder; a call from inside a project's folder has it open already\n"
    .. "@param error Why it does not open; nothing if it does",
    fn = function(folder)
      local opened = project.open(folder)
      return opened, not opened and ecs.fail(project.refusal() or "The project is not opened.") or nil
    end },
  create = { sig = "bool(string<path> folder, value<table?> settings, out string error)", outside = true,
    doc = "Make a new project in an empty folder, and open it\n@param settings name, width and height of the window, and packages, a list of the names of ONLR's packages, "
      .. "such as { \"bump\", \"baton\" }\n@param error Why there is none; nothing if it is made",
    fn = function(folder, settings)
      local made, why = create(folder, settings)
      return made, not made and ecs.fail(why or "The project is not made.") or nil
    end },
  check = { sig = "void(value<string?> file, keep fn<void(value result, string error)> done)", outside = true, fn = check,
    doc = "Check the project without playing it: whether each node file loads, its components' values, what they need, and the errors of scripts and graphs\n"
      .. "@param file A node file, to check it alone; the whole project when it is left out\n"
      .. "@param done Gets ok, the checked node files, and errors and warnings, each with its file, its node, its component and its message" },

  listNodes = { sig = "value(string file, out string error)", outside = true,
    doc = "The nodes of a node file in their order, those of instances too: each its path, its name, its parent, the node file that it is an instance of, "
      .. "the fields that differ from a new node's, and its components with the values that differ from their defaults\n" .. FILE
      .. "@param error Why there are none",
    fn = function(file)
      local open, closed = outside.look()
      if not open then
        return nil, ecs.fail(closed)
      end
      local list, why = listNodes(file)
      return list, not list and ecs.fail(why or "") or nil
    end },
  listComponents = { sig = "void(value<string?> search, keep fn<void(value result, string error)> done)", outside = true, fn = outside.withTypes(listComponents, true),
    doc = "The component types that nodes can have, each with what it is; one with addsPackage comes with a package that the project lacks\n"
      .. "@param search Words that the type or what it is must have, such as sound; all types when it is left out\n@param done Gets the list" },
  describeComponent = { sig = "void(string type, keep fn<void(value result, string error)> done)", outside = true, fn = outside.withTypes(describeComponent, true),
    doc = "What a component type takes: its properties, each with its kind, its default, its limits or choices and what it is for, and the types that it needs\n"
      .. "@param type Such as onlr.sprite, or player for the project's components/player.lua\n@param done Gets the description" },

  newNodeFile = { sig = "bool(string path, value<string?> base, out string error)", outside = true,
    doc = "Make a node file with one node\n@param path Such as nodes/enemy.lua\n@param base A node file, to make a variant of it, which follows it" .. ERROR,
    fn = outside.atOnce(function(path, base)
      return project.newNodeFile(outside.newPath("nodes/", path), outside.nodeFile(base))
    end) },
  newTileset = { sig = "bool(string path, value<table?> settings, out string error)", outside = true,
    doc = "Make a tileset, which an onlr.grid draws its tiles from\n@param path Such as tilesets/forest.lua\n"
      .. "@param settings image, a picture of the project, tileWidth and tileHeight in pixels, 16 when left out, and margin and spacing, the pixels around and between tiles; left out for one whose image is named later" .. ERROR,
    fn = outside.atOnce(function(path, settings)
      local wrong = outside.optionProblem(settings, { image = "string", tileWidth = "integer", tileHeight = "integer", margin = "integer", spacing = "integer" })
      local _, why = outside.value(nil, { kind = "image" }, settings and not wrong and settings.image or nil, "image")
      if wrong or why then
        return nil, wrong or why
      end
      return project.newTileset(outside.newPath("tilesets/", path), settings)
    end) },
  addNode = { sig = "void(string file, string parent, value<table?> node, keep fn<void(string path, string error)> done)", outside = true, fn = outside.withTypes(addNode),
    doc = "Add a node, with its components and the nodes under it, and what its components need beside them\n" .. FILE
      .. "@param parent The node that it goes under, by its name or path; an empty text for the first node\n"
      .. "@param node Its fields, such as { name = \"Coin\", posX = 40, components = { [\"onlr.sprite\"] = { image = \"images/coin.png\" } }, children = { ... } }: "
      .. "name, posX, posY, rot in radians, sclX, sclY, z, active, tags, components, children, and instance, a node file such as nodes/coin.lua that it is made of, "
      .. "whose first node the other fields then change\n@param done Gets the new node's path" },
  listParts = { sig = "value(out string error)", outside = true,
    doc = "The parts that packages give, such as a button, a row and a panel for a menu, each with what it is; one with addsPackage brings a package that the project lacks\n@param error Why there are none",
    fn = function()
      local open, closed = outside.look()
      if not open then
        return nil, ecs.fail(closed)
      end
      return listParts()
    end },
  addPart = { sig = "void(string file, string parent, string part, keep fn<void(string path, string error)> done)", outside = true, fn = outside.withTypes(addPart),
    doc = "Add a part, such as a button, as nodes of the node file, ready to change\n" .. FILE
      .. "@param parent The node that it goes under, by its name or path, such as a row, which lines it up; an empty text for the first node, where it stands in the middle of the screen until its onlr.anchor and its position say another place\n"
      .. "@param part Such as suit.Button; onlr.listParts gives them\n@param done Gets the new node's path" },
  removeNode = { sig = "void(string file, value node, keep fn<void(bool result, string error)> done)", outside = true, fn = outside.withTypes(onNodes(services.removeNode)),
    doc = "Remove a node, with those under it, or a list of nodes\n" .. FILE .. NODE },
  moveNode = { sig = "void(string file, value node, string parent, value<integer?> index, keep fn<void(bool result, string error)> done)", outside = true, fn = outside.withTypes(moveNodes),
    doc = "Move a node under another, or to another place among its parent's children, which are drawn in their order\n" .. FILE .. NODE
      .. "\n@param parent The node that it goes under; an empty text for the first node\n@param index Its place among the parent's children, from 1; the last when it is left out" },
  duplicateNode = { sig = "void(string file, value node, keep fn<void(value paths, string error)> done)", outside = true, fn = outside.withTypes(duplicateNodes),
    doc = "Duplicate a node, with those under it, beside it\n" .. FILE .. NODE .. "\n@param done Gets the copies' paths" },
  makeNodeFile = { sig = "void(string file, value node, string newFile, keep fn<void(bool result, string error)> done)", outside = true, fn = outside.withTypes(makeNodeFile),
    doc = "Move a node, with those under it, to a node file of its own, and put an instance of it in its place, so it can be used many times\n" .. FILE .. NODE
      .. "\n@param newFile The node file to make, such as nodes/coin.lua" },
  applyToBase = { sig = "void(string file, value node, keep fn<void(bool result, string error)> done)", outside = true, fn = outside.withTypes(onInstances(changes.all)),
    doc = "Give an instance's changes to its base, the node file that it is made of, so every instance has them; its place and its name stay its own\n" .. FILE .. NODE },
  revertToBase = { sig = "void(string file, value node, keep fn<void(bool result, string error)> done)", outside = true, fn = outside.withTypes(onInstances(changes.revertAll)),
    doc = "Take an instance's changes away, so it is as the node file that it is made of; its place and its name stay its own\n" .. FILE .. NODE },
  setField = { sig = "void(string file, value node, string field, value value, keep fn<void(bool result, string error)> done)", outside = true, fn = outside.withTypes(onNodes(services.setField)),
    doc = "Set a field of a node, or of a list of nodes\n" .. FILE .. NODE
      .. "\n@param field name, posX, posY, rot in radians, sclX, sclY, z, active, tags or componentOrder\n@param value Its value; nil for the default" },
  addComponent = { sig = "void(string file, value node, string type, keep fn<void(value added, string error)> done)", outside = true, fn = outside.withTypes(addComponent),
    doc = "Add a component to a node, or to a list of nodes, with those that it needs beside it\n" .. FILE .. NODE
      .. "\n@param type Such as onlr.sprite; onlr.listComponents finds one\n@param done Gets the types that were added" },
  removeComponent = { sig = "void(string file, value node, string type, keep fn<void(bool result, string error)> done)", outside = true, fn = outside.withTypes(onNodes(services.removeComponent)),
    doc = "Remove a component from a node, or from a list of nodes\n" .. FILE .. NODE .. "\n@param type Such as onlr.sprite" },
  setProperty = { sig = "void(string file, value node, string type, string property, value value, keep fn<void(bool result, string error)> done)", outside = true,
    fn = outside.withTypes(setProperty),
    doc = "Set a property of a component of a node, or of a list of nodes\n" .. FILE .. NODE
      .. "\n@param type The component's type, such as onlr.sprite\n@param property One that onlr.describeComponent names, or enabled\n"
      .. "@param value Its value, as its kind takes it: a file by its path in the project, a node by its name or path, a colour as { r, g, b, a } from 0 to 1; nil for the default" },

  listBlocks = { sig = "void(string kind, value<string?> search, keep fn<void(value result, string error)> done)", outside = true, fn = outside.withTypes(listBlocks, true),
    doc = "The types of blocks that a graph's file can hold, each with its inputs, its outputs and its values\n"
      .. "@param kind script, for ira-scripts, or shader, for ira-shaders\n@param search Words that the type or what it does must have, such as random; when it is left out, all but the calls of functions, which are many\n"
      .. "@param done Gets the list" },

  renameFile = { sig = "void(string from, string to, keep fn<void(bool result, string error)> done)", outside = true,
    fn = outside.withTypes(function(from, to)
      return project.renameFile(outside.path(from), outside.path(to))
    end),
    doc = "Rename or move a file or a folder of the project, and change what names it in every node file, graph and tileset\n"
      .. "@param from Such as images/coin.png\n@param to Such as images/items/coin.png" },
  usesOf = { sig = "void(string path, keep fn<void(value result, string error)> done)", outside = true, fn = outside.withTypes(function(path)
      return project.usesOf(outside.path(path))
    end, true),
    doc = "Every place of the project that names a file, or a file in a folder: before a file is deleted, for example\n@param path Such as images/coin.png\n"
      .. "@param done Gets a list, each with its file, and the node, the block or the line" },
  importMapFile = { sig = "string(string<path> path, out string error)", outside = true, fn = outside.atOnce(importMap),
    doc = "Bring in a map that Tiled saved, a .tmj, a .tmx or a .lua, as a node file of grids with its tilesets\n@param error Why nothing came\n@return The node file that was made" },

  addLayer = { sig = "bool(string name, out string error)", outside = true, fn = outside.atOnce(project.addLayer),
    doc = "Add a layer after the others, which collisions and shadows go by\n@param name Such as enemies" .. ERROR },
  renameLayer = { sig = "bool(string from, string to, out string error)", outside = true, fn = outside.atOnce(project.renameLayer),
    doc = "Rename a layer in the manifest and in every node that uses it" .. ERROR },
  removeLayer = { sig = "bool(string name, out string error)", outside = true, fn = outside.atOnce(project.removeLayer), doc = "Remove a layer that no node uses" .. ERROR },
  setLayersMeet = { sig = "bool(string matrix, string row, string column, bool on, out string error)", outside = true, fn = outside.atOnce(project.setLayersMeet),
    doc = "Set whether two layers meet\n@param matrix What they meet in, such as collisions, or shadows, where the row is the light's layer\n@param on Whether they do" .. ERROR },

  listPackages = { sig = "value(out string error)", outside = true, fn = listPackages,
    doc = "The packages that ONLR ships and those of the project, each with what it gives, whether the project has it, and whether ONLR has a newer one\n@param error Why there are none" },
  addPackage = { sig = "bool(string name, out string error)", outside = true, doc = "Copy a package into the project, such as bump for collisions, with those that it needs" .. ERROR,
    fn = outside.atOnce(function(name)
      local entry, unknown = packageOf(name)
      if not entry then
        return nil, unknown
      end
      local added, why = project.addPackage(name)
      if added then
        ecs.event.emit("onlr.packages")
      end
      return added, why
    end) },
  updatePackage = { sig = "bool(string name, out string error)", outside = true, fn = outside.atOnce(function(name)
      local entry, why = packageOf(name)
      if not entry or not entry.theirs then
        return nil, why or ("The project has no package %s."):format(name)
      end
      return project.updatePackage(name)
    end),
    doc = "Replace a package of the project with the version that ONLR ships" .. ERROR },
  removePackage = { sig = "bool(string name, out string error)", outside = true, fn = outside.atOnce(function(name)
      local entry, why = packageOf(name)
      if not entry or not entry.theirs then
        return nil, why or ("The project has no package %s."):format(name)
      end
      return project.removePackage(name)
    end),
    doc = "Remove a package from the project, unless something uses it" .. ERROR },

  exportGame = { sig = "void(string target, value<table?> options, keep fn<void(string path, string error)> done)", outside = true, fn = exportGame,
    doc = "Export the game, for people to play it\n@param target love, for a .love file, linux, windows, or android, for an .apk to try on a phone\n"
      .. "@param options folder, where the file goes, from the project's folder, the one that the user chose or out when it is left out; and for linux format, appimage or targz\n"
      .. "@param done Gets the file that was written" },
  download = { sig = "void(string what, keep fn<void(string path, string error)> done)", outside = true, fn = download,
    doc = "Download what ONLR needs and this computer lacks\n@param what love, to read components, play and take pictures; linux, windows, appimage or android, to export for them\n"
      .. "@param done Gets where it is" },
}

return { functions = functions }
